import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/audio/kokoro_voice_catalog.dart';
import '../../core/database/database.dart';
import '../../core/markdown/markdown.dart';
import 'look_ahead_audio_cache.dart';
import 'media_session_bridge.dart';

enum PlayerStatus { idle, paused, playing, buffering, ended, error }

@immutable
class PlayerState {
  const PlayerState({
    this.status = PlayerStatus.idle,
    this.itemId,
    this.sentenceIndex = 0,
    this.sentenceCount = 0,
    this.speed = 1.0,
    this.volume = 1.0,
    this.hasHeadings = false,
    this.errorMessage,
  });

  final PlayerStatus status;
  final int? itemId;

  /// The shared cursor.
  final int sentenceIndex;
  final int sentenceCount;
  final double speed;
  final double volume;

  /// When false, the section buttons are disabled.
  final bool hasHeadings;
  final String? errorMessage;

  PlayerState copyWith({
    PlayerStatus? status,
    int? sentenceIndex,
    double? speed,
    double? volume,
    String? errorMessage,
  }) =>
      PlayerState(
        status: status ?? this.status,
        itemId: itemId,
        sentenceIndex: sentenceIndex ?? this.sentenceIndex,
        sentenceCount: sentenceCount,
        speed: speed ?? this.speed,
        volume: volume ?? this.volume,
        hasHeadings: hasHeadings,
        errorMessage: errorMessage,
      );
}

/// The single playback state machine. It owns the shared cursor, persists
/// every cursor change in order, and drives the native player and the
/// look-ahead cache. Notification, lock-screen and earphone commands arrive
/// through [MediaSessionBridge] and are handled here.
class PlaybackController {
  PlaybackController({
    required ItemRepository items,
    required PlaybackStateRepository playbackStates,
    required MarkerRepository markers,
    required SettingsRepository settings,
    required MediaSessionBridge bridge,
    required LookAheadAudioCache cache,
    DateTime Function() clock = DateTime.now,
  })  : _items = items,
        _playbackStates = playbackStates,
        _markers = markers,
        _settings = settings,
        _bridge = bridge,
        _cache = cache,
        _clock = clock {
    _subscriptions = [
      _bridge.events.listen(_onEvent),
      _cache.onReady.listen((_) => _topUp()),
    ];
  }

  final ItemRepository _items;
  final PlaybackStateRepository _playbackStates;
  final MarkerRepository _markers;
  final SettingsRepository _settings;
  final MediaSessionBridge _bridge;
  final LookAheadAudioCache _cache;
  final DateTime Function() _clock;
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// From this far into a sentence, "previous" restarts it. Before this
  /// point, "previous" steps back one sentence.
  static const Duration restartThreshold = Duration(milliseconds: 1500);

  /// A second "previous" within this window always steps back one more.
  static const Duration doubleTapWindow = Duration(milliseconds: 600);

  /// Ready segments kept queued in the native playlist past the current one.
  static const int queueLead = 2;

  static const double minSpeed = 0.5;
  static const double maxSpeed = 3.0;

  final ValueNotifier<PlayerState> _state = ValueNotifier(const PlayerState());
  ValueListenable<PlayerState> get state => _state;

  CompiledDocument? _document;
  CompiledDocument? get document => _document;

  int? _itemId;
  String _title = '';
  String? _voiceId;
  List<SentenceSegment> _segments = const [];
  bool _wantPlaying = false;
  bool _sourceLoaded = false;
  int _lastEnqueued = -1;
  int _sourceToken = -1;
  int _generation = 0;
  DateTime? _lastPreviousTap;
  bool _resumeAfterInterruption = false;
  Future<void> _persistence = Future.value();

  int get _cursor => _state.value.sentenceIndex;

  /// The open item's title, or an empty string if nothing is open.
  String get title => _title;

  /// Loads an item at its saved cursor, paused.
  Future<void> open(int itemId) async {
    await close();
    final item = await _items.get(itemId);
    if (item == null) throw ArgumentError.value(itemId, 'itemId', 'no such item');
    final segments = await _items.segments(itemId);
    final saved = await _playbackStates.get(itemId);
    final voice = KokoroVoiceCatalog.byId(await _settings.selectedKokoroVoice());
    final cursor = saved.sentenceIndex.clamp(0, segments.length - 1);

    _itemId = itemId;
    _voiceId = voice.id;
    _title = item.title;
    _segments = segments;
    _document = const MarkdownCompiler().compile(item.markdown);
    _state.value = PlayerState(
      status: PlayerStatus.paused,
      itemId: itemId,
      sentenceIndex: cursor,
      sentenceCount: segments.length,
      speed: saved.speed,
      volume: saved.volume,
      hasHeadings: _document!.hasHeadings,
    );

    await _bridge.connect();
    await _bridge.setSpeed(saved.speed);
    await _bridge.setVolume(saved.volume);
    _cache.start(itemId: itemId, segments: segments, voice: voice, from: cursor);
    await _startAt(cursor, play: false);
  }

  /// Switches to the voice now selected in settings. Audio is regenerated
  /// from the current cursor, and playback continues if it was playing.
  Future<void> reloadVoice() async {
    final itemId = _itemId;
    if (itemId == null) return;
    final voice = KokoroVoiceCatalog.byId(await _settings.selectedKokoroVoice());
    if (voice.id == _voiceId) return;
    final segments = await _items.segments(itemId); // Fresh cached paths.
    if (_itemId != itemId) return;
    _voiceId = voice.id;
    _segments = segments;
    _cache.start(itemId: itemId, segments: segments, voice: voice, from: _cursor);
    await _startAt(_cursor, play: _wantPlaying);
  }

  /// Stops playback and unloads the item. The cursor is already saved.
  Future<void> close() async {
    if (_itemId == null) return;
    _generation++;
    _wantPlaying = false;
    _sourceLoaded = false;
    _itemId = null;
    _voiceId = null;
    _title = '';
    _document = null;
    _cache.stop();
    await _bridge.stop();
    await _persistence;
    _state.value = const PlayerState();
  }

  Future<void> dispose() async {
    await close();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _state.dispose();
  }

  Future<void> play() async {
    if (_itemId == null) return;
    if (_state.value.status == PlayerStatus.ended) return _startAt(0, play: true);
    if (!_sourceLoaded) return _startAt(_cursor, play: true);
    _wantPlaying = true;
    _emit(status: PlayerStatus.playing);
    await _bridge.play();
  }

  Future<void> pause() async {
    if (_itemId == null) return;
    _wantPlaying = false;
    _emit(status: PlayerStatus.paused);
    await _bridge.pause();
  }

  Future<void> togglePlay() => _wantPlaying ? pause() : play();

  Future<void> nextSentence() async {
    if (_itemId == null || _cursor >= _segments.length - 1) return;
    await _startAt(_cursor + 1, play: _wantPlaying);
  }

  /// From at least [restartThreshold] into the sentence, restarts it.
  /// Otherwise, or on a quick double-tap, steps back one sentence.
  Future<void> previousSentence() async {
    if (_itemId == null) return;
    final now = _clock();
    final quick = _lastPreviousTap != null && now.difference(_lastPreviousTap!) < doubleTapWindow;
    _lastPreviousTap = now;
    final position = _sourceLoaded ? await _bridge.position() : Duration.zero;
    final restart = !quick && position >= restartThreshold;
    await _startAt(math.max(0, restart ? _cursor : _cursor - 1), play: _wantPlaying);
  }

  Future<void> nextSection() async {
    final target = _document?.nextSectionStart(_cursor);
    if (target != null) await _startAt(target, play: _wantPlaying);
  }

  Future<void> previousSection() async {
    final target = _document?.previousSectionStart(_cursor);
    if (target != null) await _startAt(target, play: _wantPlaying);
  }

  /// Jumps to a sentence: a tap in the reader, the heading list or a marker.
  Future<void> jumpTo(int sentenceIndex) async {
    if (_itemId == null || sentenceIndex < 0 || sentenceIndex >= _segments.length) return;
    await _startAt(sentenceIndex, play: _wantPlaying);
  }

  /// Sets a pitch-preserved rate, clamped to [minSpeed]–[maxSpeed].
  Future<void> setSpeed(double speed) async {
    final itemId = _itemId;
    if (itemId == null) return;
    final value = speed.clamp(minSpeed, maxSpeed);
    _emit(speed: value);
    await _bridge.setSpeed(value);
    await _playbackStates.saveSpeed(itemId, value);
  }

  /// Sets the speech volume, clamped to 0.0–1.0.
  Future<void> setVolume(double volume) async {
    final itemId = _itemId;
    if (itemId == null) return;
    final value = volume.clamp(0.0, 1.0);
    _emit(volume: value);
    await _bridge.setVolume(value);
    await _playbackStates.saveVolume(itemId, value);
  }

  /// Saves a marker at the current sentence (the notification's one-tap
  /// action).
  Future<Marker?> saveMarker() async {
    final itemId = _itemId;
    if (itemId == null) return null;
    return _markers.add(itemId, _cursor);
  }

  /// Moves the cursor to [index] and loads its audio, waiting through
  /// "buffering" if it isn't generated yet. Text is never skipped.
  Future<void> _startAt(int index, {required bool play}) async {
    final generation = ++_generation;
    _wantPlaying = play;
    _sourceLoaded = false;
    _setCursor(index);
    _cache.prioritize(index);

    var path = _cache.readyPath(index);
    if (path == null) {
      if (!play) {
        _emit(status: PlayerStatus.paused);
        return; // Loaded lazily by play().
      }
      _emit(status: PlayerStatus.buffering);
      await _bridge.buffer();
      try {
        path = await _cache.ready(index);
      } catch (e) {
        if (generation == _generation) _fail('$e');
        return;
      }
      if (generation != _generation) return;
    }

    // Set these before the call. Channel calls run in order, so a later
    // enqueue always lands after this setSource.
    _sourceToken = generation;
    _lastEnqueued = index;
    _sourceLoaded = true;
    final playNow = _wantPlaying;
    _emit(status: playNow ? PlayerStatus.playing : PlayerStatus.paused);
    await _bridge.setSource(
      token: generation,
      index: index,
      isLast: index == _segments.length - 1,
      path: path,
      title: _title,
      subtitle: _segments[index].cleanSpokenText,
      play: playNow,
    );
    await _topUp();
  }

  /// Keeps up to [queueLead] ready segments queued after the cursor.
  Future<void> _topUp() async {
    while (_sourceLoaded &&
        _lastEnqueued < _segments.length - 1 &&
        _lastEnqueued < _cursor + queueLead) {
      final next = _lastEnqueued + 1;
      final path = _cache.readyPath(next);
      if (path == null) return;
      _lastEnqueued = next;
      await _bridge.enqueue(
        token: _sourceToken,
        index: next,
        isLast: next == _segments.length - 1,
        path: path,
        title: _title,
        subtitle: _segments[next].cleanSpokenText,
      );
    }
  }

  void _onEvent(PlayerEvent event) {
    if (_itemId == null) return;
    switch (event) {
      case SegmentStarted(:final token) || PlaylistEnded(:final token)
          when token != _sourceToken || !_sourceLoaded:
        return; // From a replaced playlist.
      case SegmentStarted(:final index):
        if (index != _cursor) {
          _setCursor(index);
          _cache.prioritize(index);
        }
        unawaited(_topUp());
      case PlaylistEnded():
        if (_cursor >= _segments.length - 1) {
          _wantPlaying = false;
          _sourceLoaded = false;
          _emit(status: PlayerStatus.ended);
        } else {
          unawaited(_startAt(_cursor + 1, play: _wantPlaying));
        }
      case PlayingChanged(:final isPlaying, :final playWhenReady):
        if (!_sourceLoaded) return;
        if (!playWhenReady && _wantPlaying) {
          _wantPlaying = false; // Paused natively, e.g. earphones unplugged.
          _emit(status: PlayerStatus.paused);
        } else if (isPlaying) {
          _emit(status: PlayerStatus.playing);
        }
      case RemoteCommand(:final action):
        unawaited(switch (action) {
          RemoteAction.play => play(),
          RemoteAction.pause => pause(),
          RemoteAction.next => nextSentence(),
          RemoteAction.previous => previousSentence(),
          RemoteAction.saveMarker => saveMarker(),
        });
      case InterruptionChanged(active: true):
        _resumeAfterInterruption = _wantPlaying || _resumeAfterInterruption;
        unawaited(_startAt(math.max(0, _cursor - 1), play: false));
      case InterruptionChanged(active: false):
        if (_resumeAfterInterruption) {
          _resumeAfterInterruption = false;
          unawaited(play());
        }
      case PlayerFailed(:final message):
        _fail(message);
    }
  }

  /// Updates the shared cursor and queues a save. Saves run one after
  /// another, so the last write is always the latest cursor.
  void _setCursor(int index) {
    final itemId = _itemId!;
    if (index != _cursor) _emit(sentenceIndex: index);
    _persistence = _persistence.then((_) => _playbackStates.saveSentenceIndex(itemId, index));
  }

  void _fail(String message) {
    _wantPlaying = false;
    _sourceLoaded = false;
    _emit(status: PlayerStatus.error, errorMessage: message);
  }

  void _emit({PlayerStatus? status, int? sentenceIndex, double? speed, double? volume, String? errorMessage}) {
    _state.value = _state.value.copyWith(
      status: status,
      sentenceIndex: sentenceIndex,
      speed: speed,
      volume: volume,
      errorMessage: errorMessage,
    );
  }
}

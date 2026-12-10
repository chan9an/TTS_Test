import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/audio/audio_encoder.dart';
import '../../core/audio/kokoro_engine.dart';
import '../../core/audio/kokoro_voice_catalog.dart';
import '../../core/database/database.dart';
import '../../core/markdown/markdown.dart';

/// A producer-consumer cache. A single worker synthesizes and encodes
/// segments from the playback cursor up to [lookAhead] ahead, always picking
/// the lowest missing index first. Moving the cursor ([prioritize]) makes the
/// new position the next job. The job already running finishes and stays
/// cached. Segments are never skipped.
class LookAheadAudioCache {
  LookAheadAudioCache({
    required ItemRepository items,
    required KokoroEngine engine,
    required Directory cacheRoot,
    AudioEncoder encoder = const AudioEncoder(),
  })  : _items = items,
        _engine = engine,
        _cacheRoot = cacheRoot,
        _encoder = encoder;

  final ItemRepository _items;
  final KokoroEngine _engine;
  final Directory _cacheRoot;
  final AudioEncoder _encoder;

  /// How many segments past the cursor to prepare.
  static const int lookAhead = 8;

  int _generation = 0;
  int? _itemId;
  List<SentenceSegment> _segments = const [];
  KokoroVoice? _voice;
  int _cursor = 0;
  final Map<int, String> _ready = {};
  final Map<int, Object> _failed = {};
  final Map<int, List<Completer<String>>> _waiters = {};
  Completer<void>? _wake;
  final StreamController<int> _onReady = StreamController.broadcast();

  /// Emits a segment index each time that segment's audio becomes ready.
  Stream<int> get onReady => _onReady.stream;

  /// Starts preparing the audio for [segments] with [voice], from [from].
  void start({
    required int itemId,
    required List<SentenceSegment> segments,
    required KokoroVoice voice,
    required int from,
  }) {
    _reset();
    _itemId = itemId;
    _segments = segments;
    _voice = voice;
    _cursor = from;
    final suffix = '_${voice.id}.m4a';
    for (final s in segments) {
      final path = s.cachedAudioPath;
      if (path != null && path.endsWith(suffix) && File(path).existsSync()) {
        _ready[s.segmentIndex] = path;
      }
    }
    unawaited(_run(_generation));
  }

  /// Moves the cursor (play or jump). Clears earlier failures so they retry.
  void prioritize(int index) {
    _cursor = index;
    _failed.clear();
    _wake?.complete();
    _wake = null;
  }

  /// The cached path, if the segment is ready now.
  String? readyPath(int index) => _ready[index];

  /// Completes when [index] is cached. Fails if generating it fails.
  Future<String> ready(int index) {
    final path = _ready[index];
    if (path != null) return Future.value(path);
    final failure = _failed[index];
    if (failure != null) return Future.error(failure);
    final c = Completer<String>();
    (_waiters[index] ??= []).add(c);
    prioritize(_cursor); // Wake the worker in case it is idle.
    return c.future;
  }

  /// Stops producing work for the current item.
  void stop() => _reset();

  void _reset() {
    _generation++;
    for (final list in _waiters.values) {
      for (final c in list) {
        c.completeError(StateError('Audio cache stopped'));
      }
    }
    _waiters.clear();
    _ready.clear();
    _failed.clear();
    _itemId = null;
    _wake?.complete();
    _wake = null;
  }

  int? _nextMissing() {
    final waited = _waiters.keys.where((i) => !_ready.containsKey(i) && !_failed.containsKey(i));
    if (waited.isNotEmpty) return waited.reduce((a, b) => a < b ? a : b);
    final end = (_cursor + lookAhead).clamp(0, _segments.length - 1);
    for (var i = _cursor; i <= end; i++) {
      if (!_ready.containsKey(i) && !_failed.containsKey(i)) return i;
    }
    return null;
  }

  Future<void> _run(int generation) async {
    while (generation == _generation) {
      final index = _nextMissing();
      if (index == null) {
        await (_wake = Completer<void>()).future;
        continue;
      }
      try {
        final path = await _produce(index);
        if (generation != _generation) return;
        _ready[index] = path;
        for (final c in _waiters.remove(index) ?? const <Completer<String>>[]) {
          c.complete(path);
        }
        _onReady.add(index);
      } catch (e) {
        if (generation != _generation) return;
        _failed[index] = e;
        for (final c in _waiters.remove(index) ?? const <Completer<String>>[]) {
          c.completeError(e);
        }
      }
    }
  }

  Future<String> _produce(int index) async {
    final itemId = _itemId!;
    final voice = _voice!;
    final segment = _segments[index];
    final dir = Directory(p.join(_cacheRoot.path, '$itemId'));
    await dir.create(recursive: true);
    final pcm = File(p.join(dir.path, '$index.pcm'));
    final out = p.join(dir.path, _fileName(index, voice));

    final sampleRate = await _engine.synthesizeToPcm(
        text: segment.cleanSpokenText, voice: voice, pcmPath: pcm.path);
    try {
      await _encoder.encodeM4a(pcmPath: pcm.path, sampleRate: sampleRate, outPath: out);
    } finally {
      if (await pcm.exists()) await pcm.delete();
    }

    final previous = segment.cachedAudioPath;
    if (previous != null && previous != out && await File(previous).exists()) {
      await File(previous).delete(); // Audio left over from another voice.
    }
    await _items.setCachedAudioPath(itemId, index, out);
    return out;
  }

  static String _fileName(int index, KokoroVoice voice) => '${index}_${voice.id}.m4a';
}

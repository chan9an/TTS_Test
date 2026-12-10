import 'package:flutter/services.dart';

/// An action from the notification, lock screen or earphones, forwarded by
/// the native MediaSession so the Dart controller stays the single state
/// machine.
enum RemoteAction { play, pause, next, previous, saveMarker }

sealed class PlayerEvent {
  const PlayerEvent();
}

/// The native player started playing segment [index] (gaplessly or after
/// a new source). [token] identifies the `setSource` call this playlist came
/// from, so events from a replaced playlist can be ignored.
class SegmentStarted extends PlayerEvent {
  const SegmentStarted({required this.index, required this.token});
  final int index;
  final int token;
}

/// The native playlist ran out: either the document ended, or the next
/// segment wasn't enqueued yet.
class PlaylistEnded extends PlayerEvent {
  const PlaylistEnded({required this.token});
  final int token;
}

/// [playWhenReady] false means a pause, from the user or because the earphones
/// were unplugged. [playWhenReady] true with [isPlaying] false means the
/// player is stalled or at the end.
class PlayingChanged extends PlayerEvent {
  const PlayingChanged({required this.isPlaying, required this.playWhenReady});
  final bool isPlaying;
  final bool playWhenReady;
}

class RemoteCommand extends PlayerEvent {
  const RemoteCommand(this.action);
  final RemoteAction action;
}

/// A phone or VoIP call started ([active] true) or ended. The native side has
/// already paused the player.
class InterruptionChanged extends PlayerEvent {
  const InterruptionChanged({required this.active});
  final bool active;
}

class PlayerFailed extends PlayerEvent {
  const PlayerFailed(this.message);
  final String message;
}

/// The Dart side of the native Media3 `PlaybackService`. Commands go straight
/// to ExoPlayer. Session commands come back as [RemoteCommand] events.
class MediaSessionBridge {
  const MediaSessionBridge();

  static const MethodChannel _methods = MethodChannel('tts/player');
  static const EventChannel _events = EventChannel('tts/player/events');

  Stream<PlayerEvent> get events => _events.receiveBroadcastStream().map(_parse);

  /// Binds the foreground `MediaSessionService`. Completes when the player
  /// exists.
  Future<void> connect() => _methods.invokeMethod<void>('connect');

  /// Replaces the playlist with segment [index] and prepares it. [token]
  /// comes back on events from this playlist. [isLast] marks the document's
  /// final segment. Until that segment ends, the service stays in the
  /// foreground.
  Future<void> setSource({
    required int token,
    required int index,
    required bool isLast,
    required String path,
    required String title,
    required String subtitle,
    required bool play,
  }) =>
      _methods.invokeMethod<void>('setSource', {
        'token': token,
        'index': index,
        'isLast': isLast,
        'path': path,
        'title': title,
        'subtitle': subtitle,
        'play': play,
      });

  /// Appends the next segment for gapless playback.
  Future<void> enqueue({
    required int token,
    required int index,
    required bool isLast,
    required String path,
    required String title,
    required String subtitle,
  }) =>
      _methods.invokeMethod<void>('enqueue', {
        'token': token,
        'index': index,
        'isLast': isLast,
        'path': path,
        'title': title,
        'subtitle': subtitle,
      });

  Future<void> play() => _methods.invokeMethod<void>('play');

  Future<void> pause() => _methods.invokeMethod<void>('pause');

  /// Silences the current playlist while the next segment generates. The
  /// session stays "playing" and the service stays in the foreground, so
  /// playback can resume from the background.
  Future<void> buffer() => _methods.invokeMethod<void>('buffer');

  /// Stops playback, clears the playlist and removes the notification.
  Future<void> stop() => _methods.invokeMethod<void>('stop');

  /// Sets the playback rate. Pitch stays at 1.0.
  Future<void> setSpeed(double speed) =>
      _methods.invokeMethod<void>('setSpeed', {'speed': speed});

  /// Sets the speech gain (0.0–1.0). The system media volume and other apps
  /// are unaffected.
  Future<void> setVolume(double volume) =>
      _methods.invokeMethod<void>('setVolume', {'volume': volume});

  /// The position within the current segment.
  Future<Duration> position() async =>
      Duration(milliseconds: await _methods.invokeMethod<int>('position') ?? 0);

  static PlayerEvent _parse(dynamic raw) {
    final e = Map<String, Object?>.from(raw as Map);
    return switch (e['type']) {
      'segmentStarted' => SegmentStarted(index: e['index']! as int, token: e['token']! as int),
      'ended' => PlaylistEnded(token: e['token']! as int),
      'playing' => PlayingChanged(
          isPlaying: e['isPlaying']! as bool,
          playWhenReady: e['playWhenReady']! as bool,
        ),
      'command' => RemoteCommand(RemoteAction.values.byName(e['action']! as String)),
      'interruption' => InterruptionChanged(active: e['active']! as bool),
      'error' => PlayerFailed(e['message']! as String),
      final type => PlayerFailed('Unknown player event: $type'),
    };
  }
}

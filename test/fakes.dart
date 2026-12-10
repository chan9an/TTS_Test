import 'dart:async';

import 'package:tts/core/audio/kokoro_voice_catalog.dart';
import 'package:tts/core/haptics/haptic_service.dart';
import 'package:tts/core/markdown/markdown.dart';
import 'package:tts/features/player/look_ahead_audio_cache.dart';
import 'package:tts/features/player/media_session_bridge.dart';

class FakeBridge implements MediaSessionBridge {
  final StreamController<PlayerEvent> controller = StreamController.broadcast();
  final List<String> calls = [];
  Duration currentPosition = Duration.zero;
  int lastToken = -1;

  @override
  Stream<PlayerEvent> get events => controller.stream;
  @override
  Future<void> connect() async => calls.add('connect');
  @override
  Future<void> setSource({
    required int token,
    required int index,
    required bool isLast,
    required String path,
    required String title,
    required String subtitle,
    required bool play,
  }) async {
    lastToken = token;
    calls.add('setSource $index play=$play');
  }

  @override
  Future<void> enqueue({
    required int token,
    required int index,
    required bool isLast,
    required String path,
    required String title,
    required String subtitle,
  }) async =>
      calls.add('enqueue $index');
  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> buffer() async => calls.add('buffer');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> setSpeed(double speed) async => calls.add('speed $speed');
  @override
  Future<void> setVolume(double volume) async => calls.add('volume $volume');
  @override
  Future<Duration> position() async => currentPosition;
}

class FakeCache implements LookAheadAudioCache {
  final StreamController<int> _ready = StreamController.broadcast();
  final Map<int, String> paths = {};
  final Map<int, Completer<String>> waiting = {};
  int? prioritized;
  final List<(String voice, int from)> starts = [];

  void complete(int index) {
    paths[index] = '/a/$index.m4a';
    waiting.remove(index)?.complete(paths[index]);
    _ready.add(index);
  }

  @override
  Stream<int> get onReady => _ready.stream;
  @override
  void start({
    required int itemId,
    required List<SentenceSegment> segments,
    required KokoroVoice voice,
    required int from,
  }) =>
      starts.add((voice.id, from));
  @override
  void prioritize(int index) => prioritized = index;
  @override
  String? readyPath(int index) => paths[index];
  @override
  Future<String> ready(int index) =>
      paths.containsKey(index) ? Future.value(paths[index]) : (waiting[index] ??= Completer()).future;
  @override
  void stop() {}
}

class FakeHaptics implements HapticService {
  final List<String> played = [];

  @override
  Future<void> lowTick() async => played.add('lowTick');
  @override
  Future<void> click() async => played.add('click');
  @override
  Future<void> thud() async => played.add('thud');
  @override
  Future<void> doublePulse() async => played.add('doublePulse');
}

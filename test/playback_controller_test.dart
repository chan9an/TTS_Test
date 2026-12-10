import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tts/core/audio/kokoro_voice_catalog.dart';
import 'package:tts/core/database/database.dart';
import 'package:tts/features/player/media_session_bridge.dart';
import 'package:tts/features/player/playback_controller.dart';

import 'fakes.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase db;
  late FakeBridge bridge;
  late FakeCache cache;
  late PlaybackController controller;
  late PlaybackStateRepository states;
  late int itemId;
  var now = DateTime(2026);

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    final items = ItemRepository(db, deleteAudioFiles: (_) async {});
    states = PlaybackStateRepository(db);
    itemId = await items.create('# One\nAlpha. Beta. Gamma.\n\n# Two\nDelta. Epsilon.');
    bridge = FakeBridge();
    cache = FakeCache();
    for (var i = 0; i < 7; i++) {
      cache.paths[i] = '/a/$i.m4a';
    }
    controller = PlaybackController(
      items: items,
      playbackStates: states,
      markers: MarkerRepository(db),
      settings: SettingsRepository(db),
      bridge: bridge,
      cache: cache,
      clock: () => now,
    );
    await controller.open(itemId);
  });

  tearDown(() async {
    await controller.dispose();
    await db.close();
  });

  PlayerState s() => controller.state.value;

  test('open restores the saved cursor, paused, with section info', () async {
    expect(s().status, PlayerStatus.paused);
    expect(s().sentenceIndex, 0);
    expect(s().sentenceCount, 7);
    expect(s().hasHeadings, isTrue);
    expect(bridge.calls, containsAllInOrder(['connect', 'setSource 0 play=false', 'enqueue 1', 'enqueue 2']));
  });

  test('previous restarts after 1.5 s, steps back before, double tap steps back', () async {
    await controller.jumpTo(3);
    bridge.currentPosition = const Duration(milliseconds: 1600);
    await controller.previousSentence();
    expect(s().sentenceIndex, 3, reason: 'restart current sentence');

    now = now.add(const Duration(milliseconds: 300));
    await controller.previousSentence();
    expect(s().sentenceIndex, 2, reason: 'quick double tap steps back');

    now = now.add(const Duration(seconds: 2));
    bridge.currentPosition = const Duration(milliseconds: 500);
    await controller.previousSentence();
    expect(s().sentenceIndex, 1, reason: 'early in sentence steps back');
  });

  test('cursor changes are persisted', () async {
    await controller.nextSentence();
    await controller.nextSection();
    expect(s().sentenceIndex, 4);
    await controller.close();
    expect((await states.get(itemId)).sentenceIndex, 4);
  });

  test('section navigation restarts the current section and stops at bounds', () async {
    await controller.jumpTo(6);
    await controller.previousSection();
    expect(s().sentenceIndex, 4);
    await controller.previousSection();
    expect(s().sentenceIndex, 0);
    await controller.nextSection();
    await controller.nextSection();
    expect(s().sentenceIndex, 4);
  });

  test('buffers when audio is not ready and never skips', () async {
    cache.paths.remove(5);
    await controller.play();
    unawaited(controller.jumpTo(5));
    await settle();
    expect(s().status, PlayerStatus.buffering);
    expect(s().sentenceIndex, 5);
    expect(bridge.calls.last, 'buffer');
    cache.complete(5);
    await settle();
    await settle();
    expect(s().status, PlayerStatus.playing);
    expect(bridge.calls, contains('setSource 5 play=true'));
  });

  test('gapless transitions move the cursor; stale playlists are ignored', () async {
    await controller.play();
    bridge.controller.add(SegmentStarted(index: 1, token: bridge.lastToken));
    await settle();
    expect(s().sentenceIndex, 1);
    bridge.controller.add(SegmentStarted(index: 6, token: bridge.lastToken - 1));
    await settle();
    expect(s().sentenceIndex, 1);
  });

  test('call interruption pauses, rewinds one sentence and resumes', () async {
    await controller.jumpTo(3);
    await controller.play();
    bridge.controller.add(const InterruptionChanged(active: true));
    await settle();
    await settle();
    expect(s().sentenceIndex, 2);
    expect(s().status, PlayerStatus.paused);
    bridge.controller.add(const InterruptionChanged(active: false));
    await settle();
    expect(s().status, PlayerStatus.playing);
    expect(bridge.calls.last, 'play');
  });

  test('notification save-marker command adds a marker at the cursor', () async {
    await controller.jumpTo(2);
    bridge.controller.add(const RemoteCommand(RemoteAction.saveMarker));
    await settle();
    await settle();
    final markers = await MarkerRepository(db).forItem(itemId);
    expect(markers.single.sentenceIndex, 2);
  });

  test('end of document stops; play restarts from the top', () async {
    await controller.jumpTo(6);
    await controller.play();
    bridge.controller.add(PlaylistEnded(token: bridge.lastToken));
    await settle();
    expect(s().status, PlayerStatus.ended);
    await controller.play();
    expect(s().sentenceIndex, 0);
  });

  test('speed and volume clamp and persist', () async {
    await controller.setSpeed(5);
    await controller.setVolume(-1);
    final saved = await states.get(itemId);
    expect((saved.speed, saved.volume), (PlaybackController.maxSpeed, 0.0));
  });

  test('voice switch regenerates from the cursor and keeps playing', () async {
    await controller.jumpTo(3);
    await controller.play();
    await SettingsRepository(db).setSelectedKokoroVoice('bm_george');
    await controller.reloadVoice();
    expect(cache.starts.last, ('bm_george', 3));
    expect(bridge.calls, contains('setSource 3 play=true'));
    expect(s().sentenceIndex, 3);

    final count = cache.starts.length;
    await controller.reloadVoice(); // Same voice: no reload.
    expect(cache.starts.length, count);
  });

  test('voice catalog has 54 voices with af_heart default', () {
    expect(KokoroVoiceCatalog.all, hasLength(54));
    expect(KokoroVoiceCatalog.all.map((v) => v.id).toSet(), hasLength(54));
    expect(KokoroVoiceCatalog.byId('nope').id, 'af_heart');
    expect(KokoroVoiceCatalog.byId('af_heart').sid, 3);
    expect(KokoroVoiceCatalog.byId('em_santa').sid, 53);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tts/core/database/database.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase database;
  late ItemRepository items;
  late List<String> deletedFiles;

  setUp(() async {
    database = await AppDatabase.open(
        factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    deletedFiles = [];
    items = ItemRepository(database, deleteAudioFiles: (paths) async {
      deletedFiles.addAll(paths);
    });
  });

  tearDown(() => database.close());

  test('create stores item, segments and default playback state', () async {
    final id = await items.create('# My Title\nHello there. General Kenobi.');
    final summary = (await items.list()).single;
    expect((summary.title, summary.sentenceIndex, summary.sentenceCount), ('My Title', 0, 3));
    expect((await items.get(id))!.markdown, contains('Kenobi'));
    final segs = await items.segments(id);
    expect(segs.map((s) => s.cleanSpokenText), ['My Title', 'Hello there.', 'General Kenobi.']);

    final state = await PlaybackStateRepository(database).get(id);
    expect((state.sentenceIndex, state.speed, state.volume), (0, 1.0, 1.0));
  });

  test('create uses an explicit title when given', () async {
    await items.create('# Heading\nText.', title: '  Mine  ');
    await items.create('# Heading\nText.', title: '   ');
    expect((await items.list()).map((i) => i.title), ['Heading', 'Mine']);
  });

  test('create rejects markdown without speakable text', () async {
    await expectLater(items.create('---\n***'), throwsArgumentError);
  });

  test('cursor, speed and volume persist', () async {
    final id = await items.create('One. Two. Three.');
    final repo = PlaybackStateRepository(database);
    await repo.saveSentenceIndex(id, 2);
    await repo.saveSpeed(id, 1.25);
    await repo.saveVolume(id, 0.5);
    final s = await repo.get(id);
    expect((s.sentenceIndex, s.speed, s.volume), (2, 1.25, 0.5));
  });

  test('markers save, order and normalize one-line notes', () async {
    final id = await items.create('One. Two. Three.');
    final repo = MarkerRepository(database);
    final second = await repo.add(id, 2);
    await repo.add(id, 0);
    await repo.updateNote(second.id, '  first line\nsecond  ');
    final list = await repo.forItem(id);
    expect(list.map((m) => m.sentenceIndex), [0, 2]);
    expect(list.last.note, 'first line second');
    await repo.updateNote(second.id, '   ');
    expect((await repo.forItem(id)).last.note, isNull);
    await repo.delete(second.id);
    expect((await repo.forItem(id)).map((m) => m.sentenceIndex), [0]);
  });

  test('settings default and update the Kokoro voice', () async {
    final repo = SettingsRepository(database);
    expect(await repo.selectedKokoroVoice(), defaultKokoroVoice);
    await repo.setSelectedKokoroVoice('bm_george');
    expect(await repo.selectedKokoroVoice(), 'bm_george');
  });

  test('delete cascades and removes cached audio files', () async {
    final keep = await items.create('Keep me.');
    final id = await items.create('# T\nAlpha. Beta.');
    await items.setCachedAudioPath(id, 0, '/cache/$id/0.ogg');
    await items.setCachedAudioPath(id, 2, '/cache/$id/2.ogg');
    await MarkerRepository(database).add(id, 1);

    await items.delete(id);

    expect(deletedFiles, unorderedEquals(['/cache/$id/0.ogg', '/cache/$id/2.ogg']));
    expect(await items.get(id), isNull);
    expect(await items.segments(id), isEmpty);
    expect(await MarkerRepository(database).forItem(id), isEmpty);
    await expectLater(PlaybackStateRepository(database).get(id), throwsStateError);
    expect((await items.list()).single.id, keep);
  });

  test('deriveTitle truncates long first sentences', () async {
    final id = await items.create('${'x' * 120}.');
    final title = (await items.list()).single.title;
    expect(title.length, ItemRepository.maxTitleChars);
    expect(title.endsWith('…'), isTrue);
    expect((await items.get(id))!.title, title);
  });
}

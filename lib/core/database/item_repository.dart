import 'dart:io';

import '../markdown/markdown.dart';
import 'app_database.dart';

/// Deletes cached audio files. Injected so that tests don't touch the disk.
typedef AudioFileDeleter = Future<void> Function(List<String> paths);

/// The default [AudioFileDeleter]: removes each file and ignores files that
/// are already gone.
Future<void> deleteAudioFilesFromDisk(List<String> paths) async {
  for (final path in paths) {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}

class ItemSummary {
  const ItemSummary({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.sentenceIndex,
    required this.sentenceCount,
  });

  final int id;
  final String title;
  final DateTime createdAt;

  /// The saved shared cursor.
  final int sentenceIndex;
  final int sentenceCount;
}

class Item {
  const Item({
    required this.id,
    required this.title,
    required this.markdown,
    required this.createdAt,
  });

  final int id;
  final String title;

  /// The original pasted Markdown. Recompile it with [MarkdownCompiler] to
  /// get the display blocks.
  final String markdown;
  final DateTime createdAt;
}

class ItemRepository {
  ItemRepository(
    this._database, {
    MarkdownCompiler compiler = const MarkdownCompiler(),
    AudioFileDeleter deleteAudioFiles = deleteAudioFilesFromDisk,
  })  : _compiler = compiler,
        _deleteAudioFiles = deleteAudioFiles;

  final AppDatabase _database;
  final MarkdownCompiler _compiler;
  final AudioFileDeleter _deleteAudioFiles;

  static const int maxTitleChars = 80;

  /// Compiles [markdown] and stores the item, its segments and a fresh
  /// playback state, all in one transaction. Returns the new item id. A blank
  /// [title] is derived with [deriveTitle].
  ///
  /// Throws [ArgumentError] if the Markdown contains no speakable text.
  Future<int> create(String markdown, {String? title}) async {
    final document = _compiler.compile(markdown);
    if (document.segments.isEmpty) {
      throw ArgumentError.value(markdown, 'markdown', 'contains no speakable text');
    }
    return _database.db.transaction((txn) async {
      final id = await txn.insert(Tables.items, {
        'title': (title == null || title.trim().isEmpty) ? deriveTitle(document) : title.trim(),
        'markdown': markdown,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      final batch = txn.batch();
      for (final s in document.segments) {
        batch.insert(Tables.segments, {
          'item_id': id,
          'segment_index': s.segmentIndex,
          'block_index': s.blockIndex,
          'heading_level': s.headingLevel,
          'section_index': s.sectionIndex,
          'spoken_text': s.cleanSpokenText,
        });
      }
      batch.insert(Tables.playbackState, {'item_id': id});
      await batch.commit(noResult: true);
      return id;
    });
  }

  /// Lists all items, newest first, with their reading progress.
  Future<List<ItemSummary>> list() async {
    final rows = await _database.db.rawQuery('''
      SELECT i.id, i.title, i.created_at, p.sentence_index,
             (SELECT COUNT(*) FROM ${Tables.segments} s WHERE s.item_id = i.id) AS sentence_count
      FROM ${Tables.items} i
      JOIN ${Tables.playbackState} p ON p.item_id = i.id
      ORDER BY i.created_at DESC, i.id DESC''');
    return [
      for (final r in rows)
        ItemSummary(
          id: r['id']! as int,
          title: r['title']! as String,
          createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
          sentenceIndex: r['sentence_index']! as int,
          sentenceCount: r['sentence_count']! as int,
        ),
    ];
  }

  Future<Item?> get(int id) async {
    final rows = await _database.db.query(Tables.items, where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final r = rows.single;
    return Item(
      id: id,
      title: r['title']! as String,
      markdown: r['markdown']! as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
    );
  }

  /// The item's segments ordered by `segment_index`, including cached audio
  /// paths.
  Future<List<SentenceSegment>> segments(int itemId) async {
    final rows = await _database.db.query(Tables.segments,
        where: 'item_id = ?', whereArgs: [itemId], orderBy: 'segment_index');
    return [
      for (final r in rows)
        SentenceSegment(
          segmentIndex: r['segment_index']! as int,
          blockIndex: r['block_index']! as int,
          headingLevel: r['heading_level']! as int,
          sectionIndex: r['section_index']! as int,
          cleanSpokenText: r['spoken_text']! as String,
          cachedAudioPath: r['cached_audio_path'] as String?,
        ),
    ];
  }

  /// Records where a segment's compressed audio is cached.
  Future<void> setCachedAudioPath(int itemId, int segmentIndex, String path) {
    return _database.db.update(Tables.segments, {'cached_audio_path': path},
        where: 'item_id = ? AND segment_index = ?', whereArgs: [itemId, segmentIndex]);
  }

  /// Deletes the item. ON DELETE CASCADE removes its segments, playback
  /// state and markers. Then its cached audio files are deleted from disk.
  Future<void> delete(int id) async {
    final rows = await _database.db.query(Tables.segments,
        columns: ['cached_audio_path'],
        where: 'item_id = ? AND cached_audio_path IS NOT NULL',
        whereArgs: [id]);
    await _database.db.delete(Tables.items, where: 'id = ?', whereArgs: [id]);
    await _deleteAudioFiles([for (final r in rows) r['cached_audio_path']! as String]);
  }

  /// The title is the first heading, or the first sentence if there are no
  /// headings, truncated to [maxTitleChars].
  static String deriveTitle(CompiledDocument document) {
    final text = document.hasHeadings
        ? document.headings.first.text
        : document.segments.first.cleanSpokenText;
    return text.length <= maxTitleChars
        ? text
        : '${text.substring(0, maxTitleChars - 1).trimRight()}…';
  }
}

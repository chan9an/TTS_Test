import 'app_database.dart';

class Marker {
  const Marker({
    required this.id,
    required this.itemId,
    required this.sentenceIndex,
    required this.note,
    required this.createdAt,
  });

  final int id;
  final int itemId;
  final int sentenceIndex;

  /// An optional one-line note.
  final String? note;
  final DateTime createdAt;
}

/// Collapses [raw] to a single trimmed line. Blank input becomes null.
String? normalizeNote(String? raw) {
  final line = raw?.replaceAll(RegExp(r'\s+'), ' ').trim();
  return (line == null || line.isEmpty) ? null : line;
}

class MarkerRepository {
  MarkerRepository(this._database);

  final AppDatabase _database;

  /// Saves a marker at [sentenceIndex] with no note. This backs the one-tap
  /// notification action.
  Future<Marker> add(int itemId, int sentenceIndex) async {
    final createdAt = DateTime.now();
    final id = await _database.db.insert(Tables.markers, {
      'item_id': itemId,
      'sentence_index': sentenceIndex,
      'created_at': createdAt.millisecondsSinceEpoch,
    });
    return Marker(
      id: id,
      itemId: itemId,
      sentenceIndex: sentenceIndex,
      note: null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdAt.millisecondsSinceEpoch),
    );
  }

  /// The item's markers in reading order.
  Future<List<Marker>> forItem(int itemId) async {
    final rows = await _database.db.query(Tables.markers,
        where: 'item_id = ?', whereArgs: [itemId], orderBy: 'sentence_index, id');
    return [
      for (final r in rows)
        Marker(
          id: r['id']! as int,
          itemId: itemId,
          sentenceIndex: r['sentence_index']! as int,
          note: r['note'] as String?,
          createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
        ),
    ];
  }

  /// Adds, edits or clears the marker's one-line note.
  Future<void> updateNote(int markerId, String? note) => _database.db.update(
      Tables.markers, {'note': normalizeNote(note)},
      where: 'id = ?', whereArgs: [markerId]);

  /// Removes the marker and its note.
  Future<void> delete(int markerId) =>
      _database.db.delete(Tables.markers, where: 'id = ?', whereArgs: [markerId]);
}

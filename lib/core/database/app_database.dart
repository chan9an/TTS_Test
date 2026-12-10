import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Table names.
abstract final class Tables {
  static const items = 'items';
  static const segments = 'segments';
  static const playbackState = 'playback_state';
  static const markers = 'markers';
  static const settings = 'settings';
}

/// The single SQLite database. Foreign keys are enabled, so deleting an item
/// cascades to its segments, playback state and markers.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = 1;
  static const String fileName = 'app.db';

  /// Opens the database. [factory] and [path] are overridable for tests.
  static Future<AppDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path ?? p.join(await f.getDatabasesPath(), fileName),
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => _createSchema(db),
      ),
    );
    return AppDatabase._(db);
  }

  Future<void> close() => db.close();

  static Future<void> _createSchema(Database db) async {
    final batch = db.batch()
      ..execute('''
        CREATE TABLE ${Tables.items} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          markdown TEXT NOT NULL,
          created_at INTEGER NOT NULL
        )''')
      ..execute('''
        CREATE TABLE ${Tables.segments} (
          item_id INTEGER NOT NULL REFERENCES ${Tables.items}(id) ON DELETE CASCADE,
          segment_index INTEGER NOT NULL,
          block_index INTEGER NOT NULL,
          heading_level INTEGER NOT NULL,
          section_index INTEGER NOT NULL,
          spoken_text TEXT NOT NULL,
          cached_audio_path TEXT,
          PRIMARY KEY (item_id, segment_index)
        )''')
      ..execute('''
        CREATE TABLE ${Tables.playbackState} (
          item_id INTEGER PRIMARY KEY REFERENCES ${Tables.items}(id) ON DELETE CASCADE,
          sentence_index INTEGER NOT NULL DEFAULT 0,
          speed REAL NOT NULL DEFAULT 1.0,
          volume REAL NOT NULL DEFAULT 1.0
        )''')
      ..execute('''
        CREATE TABLE ${Tables.markers} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          item_id INTEGER NOT NULL REFERENCES ${Tables.items}(id) ON DELETE CASCADE,
          sentence_index INTEGER NOT NULL,
          note TEXT,
          created_at INTEGER NOT NULL
        )''')
      ..execute(
          'CREATE INDEX idx_markers_item ON ${Tables.markers}(item_id, sentence_index)')
      ..execute('''
        CREATE TABLE ${Tables.settings} (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )''');
    await batch.commit(noResult: true);
  }
}

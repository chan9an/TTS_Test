import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// The Kokoro-82M default voice, used until the user picks another.
const String defaultKokoroVoice = 'af_heart';

class SettingsRepository {
  SettingsRepository(this._database);

  final AppDatabase _database;

  static const String _selectedKokoroVoiceKey = 'selectedKokoroVoice';

  Future<String> selectedKokoroVoice() async {
    final rows = await _database.db.query(Tables.settings,
        columns: ['value'], where: 'key = ?', whereArgs: [_selectedKokoroVoiceKey]);
    return rows.isEmpty ? defaultKokoroVoice : rows.single['value']! as String;
  }

  Future<void> setSelectedKokoroVoice(String voiceId) => _database.db.insert(
      Tables.settings, {'key': _selectedKokoroVoiceKey, 'value': voiceId},
      conflictAlgorithm: ConflictAlgorithm.replace);
}

import 'app_database.dart';

/// The shared cursor plus the playback settings for one item.
class PlaybackState {
  const PlaybackState({
    required this.itemId,
    required this.sentenceIndex,
    required this.speed,
    required this.volume,
  });

  final int itemId;

  /// The shared reader/player cursor (a `SentenceSegment.segmentIndex`).
  final int sentenceIndex;

  /// The playback rate. Pitch is preserved by the player.
  final double speed;

  /// The speech volume, from 0.0 to 1.0.
  final double volume;
}

class PlaybackStateRepository {
  PlaybackStateRepository(this._database);

  final AppDatabase _database;

  /// Every item gets a row when it is created, so a missing row is a bug.
  Future<PlaybackState> get(int itemId) async {
    final rows = await _database.db.query(Tables.playbackState,
        where: 'item_id = ?', whereArgs: [itemId]);
    if (rows.isEmpty) throw StateError('No playback state for item $itemId');
    final r = rows.single;
    return PlaybackState(
      itemId: itemId,
      sentenceIndex: r['sentence_index']! as int,
      speed: (r['speed']! as num).toDouble(),
      volume: (r['volume']! as num).toDouble(),
    );
  }

  /// Called on every cursor change, so the position survives an app kill or
  /// a reboot.
  Future<void> saveSentenceIndex(int itemId, int sentenceIndex) =>
      _update(itemId, {'sentence_index': sentenceIndex});

  Future<void> saveSpeed(int itemId, double speed) => _update(itemId, {'speed': speed});

  Future<void> saveVolume(int itemId, double volume) => _update(itemId, {'volume': volume});

  Future<void> _update(int itemId, Map<String, Object> values) => _database.db
      .update(Tables.playbackState, values, where: 'item_id = ?', whereArgs: [itemId]);
}

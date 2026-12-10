import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/audio/kokoro_engine.dart';
import 'core/audio/kokoro_model_files.dart';
import 'core/audio/kokoro_model_importer.dart';
import 'core/database/database.dart';
import 'core/haptics/haptic_service.dart';
import 'features/player/look_ahead_audio_cache.dart';
import 'features/player/media_session_bridge.dart';
import 'features/player/playback_controller.dart';

/// The composition root: every long-lived service, created once at startup
/// and passed down through constructors.
class AppServices {
  AppServices({
    required this.items,
    required this.markers,
    required this.settings,
    required this.controller,
    required this.haptics,
    required this.modelFiles,
    required this.modelImporter,
  });

  final ItemRepository items;
  final MarkerRepository markers;
  final SettingsRepository settings;
  final PlaybackController controller;
  final HapticService haptics;
  final KokoroModelFiles modelFiles;
  final KokoroModelImporter modelImporter;

  static Future<AppServices> create() async {
    final database = await AppDatabase.open();
    final items = ItemRepository(database);
    final markers = MarkerRepository(database);
    final settings = SettingsRepository(database);
    final modelFiles = await KokoroModelFiles.locate();
    final support = await getApplicationSupportDirectory();
    final controller = PlaybackController(
      items: items,
      playbackStates: PlaybackStateRepository(database),
      markers: markers,
      settings: settings,
      bridge: const MediaSessionBridge(),
      cache: LookAheadAudioCache(
        items: items,
        engine: KokoroEngine(modelFiles),
        cacheRoot: Directory(p.join(support.path, 'audio')),
      ),
    );
    return AppServices(
      items: items,
      markers: markers,
      settings: settings,
      controller: controller,
      haptics: const HapticService(),
      modelFiles: modelFiles,
      modelImporter: const KokoroModelImporter(),
    );
  }
}

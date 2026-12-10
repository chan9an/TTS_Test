import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the Kokoro model files live on the phone. See `SETUP_MODELS.md`.
///
/// - **Primary:** `<applicationSupport>/kokoro/`, app-internal storage. It is
///   readable and writable on every Android version with no permission, and
///   the in-app import ([KokoroModelImporter]) copies files here.
/// - **Fallback:** `/sdcard/Android/data/<applicationId>/files/kokoro/`, so a
///   complete set pushed there with `adb` keeps working.
class KokoroModelFiles {
  const KokoroModelFiles(this.directory);

  static const String folderName = 'kokoro';

  /// The top-level names the engine reads, in the order they're listed.
  static const List<String> entries = [
    'model.onnx',
    'voices.bin',
    'tokens.txt',
    'lexicon-us-en.txt',
    'lexicon-gb-en.txt',
    'espeak-ng-data',
  ];

  final String directory;

  String get model => p.join(directory, 'model.onnx');
  String get voices => p.join(directory, 'voices.bin');
  String get tokens => p.join(directory, 'tokens.txt');
  String get espeakData => p.join(directory, 'espeak-ng-data');
  String get lexiconUs => p.join(directory, 'lexicon-us-en.txt');
  String get lexiconGb => p.join(directory, 'lexicon-gb-en.txt');

  /// The internal folder, unless it is incomplete and a complete set exists
  /// in the adb fallback folder. When neither is complete, the internal
  /// folder is returned, because that is where an import lands.
  static Future<KokoroModelFiles> locate() async {
    final internal = KokoroModelFiles(p.join((await getApplicationSupportDirectory()).path, folderName));
    if (internal.missing().isEmpty) return internal;
    final external = await getExternalStorageDirectory();
    if (external != null) {
      final fallback = KokoroModelFiles(p.join(external.path, folderName));
      if (fallback.missing().isEmpty) return fallback;
    }
    return internal;
  }

  /// Required files and folders that are missing, as paths relative to
  /// [directory].
  List<String> missing() => [
        for (final file in [model, voices, tokens, lexiconUs, lexiconGb])
          if (!File(file).existsSync()) p.relative(file, from: directory),
        if (!Directory(espeakData).existsSync()) 'espeak-ng-data/',
      ];
}

class KokoroModelException implements Exception {
  const KokoroModelException(this.message);

  final String message;

  @override
  String toString() => 'KokoroModelException: $message';
}

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the Kokoro model files live on the phone. See `SETUP_MODELS.md`.
///
/// Directory: `/sdcard/Android/data/<applicationId>/files/kokoro/`. This is
/// app-specific external storage: `adb push` can write to it and the app
/// needs no storage permission.
class KokoroModelFiles {
  const KokoroModelFiles(this.directory);

  static const String folderName = 'kokoro';

  final String directory;

  String get model => p.join(directory, 'model.onnx');
  String get voices => p.join(directory, 'voices.bin');
  String get tokens => p.join(directory, 'tokens.txt');
  String get espeakData => p.join(directory, 'espeak-ng-data');
  String get lexiconUs => p.join(directory, 'lexicon-us-en.txt');
  String get lexiconGb => p.join(directory, 'lexicon-gb-en.txt');

  static Future<KokoroModelFiles> locate() async {
    final external = await getExternalStorageDirectory();
    if (external == null) {
      throw const KokoroModelException('External app storage is unavailable');
    }
    return KokoroModelFiles(p.join(external.path, folderName));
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

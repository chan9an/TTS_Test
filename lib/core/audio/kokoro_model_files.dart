import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One file the engine reads, with the size check that catches incomplete
/// copies before sherpa-onnx sees them. A truncated `model.onnx` makes
/// sherpa-onnx fail with only "Failed to create offline tts", and a truncated
/// `voices.bin` aborts the whole process natively.
class KokoroModelFile {
  const KokoroModelFile(this.name, {required this.minBytes, this.exactBytes});

  final String name;
  final int minBytes;

  /// When set, any other size is rejected.
  final int? exactBytes;
}

/// Where the `kokoro-multi-lang-v1_0` files live on the phone, and whether
/// they are usable. See `SETUP_MODELS.md`.
///
/// - **Primary:** `<applicationSupport>/kokoro/`, app-internal storage. It is
///   readable and writable on every Android version with no permission, and
///   the in-app import ([KokoroModelImporter]) copies files here.
/// - **Fallback:** `/sdcard/Android/data/<applicationId>/files/kokoro/`, so a
///   complete set pushed there with `adb` keeps working.
///
/// sherpa-onnx 2.x no longer uses espeak-ng: pronunciation comes only from the
/// lexicons, so `espeak-ng-data/` is not needed.
class KokoroModelFiles {
  const KokoroModelFiles(this.directory);

  static const String folderName = 'kokoro';

  /// 54 speakers × 510 tokens × 256 style floats × 4 bytes.
  static const int voicesBytes = 54 * 510 * 256 * 4;

  static const List<KokoroModelFile> required = [
    KokoroModelFile('model.onnx', minBytes: 325560556),
    KokoroModelFile('voices.bin', minBytes: voicesBytes, exactBytes: voicesBytes),
    KokoroModelFile('tokens.txt', minBytes: 500),
    KokoroModelFile('lexicon-us-en.txt', minBytes: 1000000),
    KokoroModelFile('lexicon-gb-en.txt', minBytes: 1000000),
  ];

  /// The file names an import copies.
  static List<String> get names => [for (final f in required) f.name];

  final String directory;

  String get model => p.join(directory, 'model.onnx');
  String get voices => p.join(directory, 'voices.bin');
  String get tokens => p.join(directory, 'tokens.txt');
  String get lexiconUs => p.join(directory, 'lexicon-us-en.txt');
  String get lexiconGb => p.join(directory, 'lexicon-gb-en.txt');

  /// The internal folder, unless it is unusable and the adb fallback folder
  /// is usable. When neither is, the internal folder is returned, because
  /// that is where an import lands.
  static Future<KokoroModelFiles> locate() async {
    final internal = KokoroModelFiles(p.join((await getApplicationSupportDirectory()).path, folderName));
    if (internal.problems().isEmpty) return internal;
    final external = await getExternalStorageDirectory();
    if (external != null) {
      final fallback = KokoroModelFiles(p.join(external.path, folderName));
      if (fallback.problems().isEmpty) return fallback;
    }
    return internal;
  }

  /// One readable line per missing or damaged file. Empty means usable.
  List<String> problems() => [
        for (final f in required)
          if (_problem(f) case final problem?) '${f.name}: $problem',
      ];

  String? _problem(KokoroModelFile f) {
    final file = File(p.join(directory, f.name));
    if (!file.existsSync()) return 'missing';
    final size = file.lengthSync();
    final exact = f.exactBytes;
    if (exact != null && size != exact) {
      return '${_bytes(size)} bytes, expected exactly ${_bytes(exact)}. Damaged or wrong model version.';
    }
    if (size < f.minBytes) {
      return '${_bytes(size)} bytes, expected at least ${_bytes(f.minBytes)}. Incomplete copy.';
    }
    return null;
  }

  static String _bytes(int n) =>
      n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}

class KokoroModelException implements Exception {
  const KokoroModelException(this.message);

  final String message;

  @override
  String toString() => 'KokoroModelException: $message';
}

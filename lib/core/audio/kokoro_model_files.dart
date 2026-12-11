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
/// The lexicons give the pronunciation of known words. sherpa-onnx 1.x hands
/// every other word, including numbers, to espeak-ng, which reads
/// `espeak-ng-data/`. Without that folder sherpa-onnx refuses to start
/// ("Please provide --kokoro-data-dir").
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

  static const String espeakFolder = 'espeak-ng-data';

  /// Files in `espeak-ng-data/` of kokoro-multi-lang-v1_0, counted recursively.
  static const int espeakFileCount = 355;

  /// The phoneme tables and the English dictionary, by exact size.
  static const List<KokoroModelFile> espeakRequired = [
    KokoroModelFile('phontab', minBytes: 55796, exactBytes: 55796),
    KokoroModelFile('phonindex', minBytes: 39074, exactBytes: 39074),
    KokoroModelFile('phondata', minBytes: 550424, exactBytes: 550424),
    KokoroModelFile('intonations', minBytes: 2040, exactBytes: 2040),
    KokoroModelFile('en_dict', minBytes: 166944, exactBytes: 166944),
  ];

  /// The top-level file names an import copies. It also copies
  /// [espeakFolder] with everything inside it.
  static List<String> get names => [for (final f in required) f.name];

  final String directory;

  String get model => p.join(directory, 'model.onnx');
  String get voices => p.join(directory, 'voices.bin');
  String get tokens => p.join(directory, 'tokens.txt');
  String get lexiconUs => p.join(directory, 'lexicon-us-en.txt');
  String get lexiconGb => p.join(directory, 'lexicon-gb-en.txt');
  String get espeakData => p.join(directory, espeakFolder);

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
          if (_problem(directory, f) case final problem?) '${f.name}: $problem',
        ..._espeakProblems(),
      ];

  List<String> _espeakProblems() {
    final folder = Directory(espeakData);
    if (!folder.existsSync()) return ['$espeakFolder/: missing'];
    final count = folder.listSync(recursive: true).whereType<File>().length;
    return [
      for (final f in espeakRequired)
        if (_problem(espeakData, f) case final problem?) '$espeakFolder/${f.name}: $problem',
      if (count < espeakFileCount) '$espeakFolder/: $count of $espeakFileCount files. Incomplete copy.',
    ];
  }

  static String? _problem(String folder, KokoroModelFile f) {
    final file = File(p.join(folder, f.name));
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

import 'dart:io';

import 'package:crypto/crypto.dart';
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
  const KokoroModelFiles(this.directory, {this.checksums = releaseChecksums});

  static const String folderName = 'kokoro';

  /// 54 speakers × 510 tokens × 256 style floats × 4 bytes.
  static const int voicesBytes = 54 * 510 * 256 * 4;

  static const List<KokoroModelFile> required = [
    KokoroModelFile('model.onnx', minBytes: 325560556),
    KokoroModelFile('voices.bin', minBytes: voicesBytes, exactBytes: voicesBytes),
    KokoroModelFile('tokens.txt', minBytes: 687, exactBytes: 687),
    KokoroModelFile('lexicon-us-en.txt', minBytes: 1000000),
    KokoroModelFile('lexicon-gb-en.txt', minBytes: 1000000),
  ];

  static const String espeakFolder = 'espeak-ng-data';

  /// Files in `espeak-ng-data/` of kokoro-multi-lang-v1_0, counted recursively.
  static const int espeakFileCount = 355;

  /// The phoneme tables, the English dictionary and the `en-us` voice that
  /// sherpa-onnx selects for this model, by exact size.
  static const List<KokoroModelFile> espeakRequired = [
    KokoroModelFile('phontab', minBytes: 55796, exactBytes: 55796),
    KokoroModelFile('phonindex', minBytes: 39074, exactBytes: 39074),
    KokoroModelFile('phondata', minBytes: 550424, exactBytes: 550424),
    KokoroModelFile('intonations', minBytes: 2040, exactBytes: 2040),
    KokoroModelFile('en_dict', minBytes: 166944, exactBytes: 166944),
    KokoroModelFile('lang/gmw/en', minBytes: 140, exactBytes: 140),
    KokoroModelFile('lang/gmw/en-US', minBytes: 257, exactBytes: 257),
  ];

  /// SHA-256 of the small files whose damage kills the app instead of
  /// raising an error: sherpa-onnx calls `exit()` on a malformed
  /// `tokens.txt`, and espeak-ng does the same on bad phoneme data (a
  /// zeroed `phontab` of the right size was reproduced to do this). Keys are
  /// paths relative to the model folder.
  static const Map<String, String> releaseChecksums = {
    'tokens.txt': '6ebb6bb288f20f3ae8d004d3c2ca27697da27c037d75e81a60e2a6a663f95425',
    'espeak-ng-data/phontab': '886f3fa402cb0ba73d483aa8ad000af47a6b7cc06293c75a97913fba68a530f6',
    'espeak-ng-data/phonindex': '3ca7b8fa3b42624e4b0f152707e7a39245fce569aa99ea47c055d9e622fcf0c4',
    'espeak-ng-data/phondata': '4e0288957874029a8c3c9f41a8f517ad4bf18127046decbdd4b9d1d6807ce3a3',
    'espeak-ng-data/intonations': '3f8af65fd3eda9759a10f021d61361c120871f463515229c925995c7f90918cc',
    'espeak-ng-data/en_dict': '71bd330ba8a2e3e8076e631508208ef49449d6147c17b7bd2b4b1e1468292e35',
    'espeak-ng-data/lang/gmw/en': '4605d5330801de3641c6e366d15f129ea1f5ffbce8722642aba01ace07ab9c83',
    'espeak-ng-data/lang/gmw/en-US': '41534c2a22df5dd4f1052ff9e1a33a3ea7bff5a26b5c02bdad5ba8ddb7524704',
  };

  /// The top-level file names an import copies. It also copies
  /// [espeakFolder] with everything inside it.
  static List<String> get names => [for (final f in required) f.name];

  final String directory;

  /// Expected SHA-256 by relative path. [releaseChecksums] except in tests.
  final Map<String, String> checksums;

  String get model => p.join(directory, 'model.onnx');
  String get voices => p.join(directory, 'voices.bin');
  String get tokens => p.join(directory, 'tokens.txt');
  String get lexiconUs => p.join(directory, 'lexicon-us-en.txt');
  String get lexiconGb => p.join(directory, 'lexicon-gb-en.txt');
  String get espeakData => p.join(directory, espeakFolder);

  /// What the engine isolate was doing in native code. Written before each
  /// sherpa-onnx call and deleted after it returns, so if the file is still
  /// there at the next start, that call killed the app (a native abort or
  /// `exit()` skips every Dart handler).
  File get engineStepFile => File(p.join(directory, '.engine-step'));

  /// The step that was running when the app last died in sherpa-onnx, or
  /// null if it didn't.
  String? lastEngineCrash() {
    final file = engineStepFile;
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  void clearEngineCrash() {
    final file = engineStepFile;
    if (file.existsSync()) file.deleteSync();
  }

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
          if (_problem(f.name, f) case final problem?) '${f.name}: $problem',
        ..._espeakProblems(),
      ];

  List<String> _espeakProblems() {
    final folder = Directory(espeakData);
    if (!folder.existsSync()) return ['$espeakFolder/: missing'];
    final count = folder.listSync(recursive: true).whereType<File>().length;
    return [
      for (final f in espeakRequired)
        if (_problem('$espeakFolder/${f.name}', f) case final problem?) '$espeakFolder/${f.name}: $problem',
      if (count < espeakFileCount) '$espeakFolder/: $count of $espeakFileCount files. Incomplete copy.',
    ];
  }

  String? _problem(String relativePath, KokoroModelFile f) {
    final file = File(p.join(directory, relativePath));
    if (!file.existsSync()) return 'missing';
    final size = file.lengthSync();
    final exact = f.exactBytes;
    if (exact != null && size != exact) {
      return '${_bytes(size)} bytes, expected exactly ${_bytes(exact)}. Damaged or wrong model version.';
    }
    if (size < f.minBytes) {
      return '${_bytes(size)} bytes, expected at least ${_bytes(f.minBytes)}. Incomplete copy.';
    }
    final expected = checksums[relativePath];
    if (expected != null && sha256.convert(file.readAsBytesSync()).toString() != expected) {
      return 'right size but damaged contents. Extract the archive again.';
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

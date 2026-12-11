import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tts/core/audio/kokoro_model_files.dart';

void main() {
  late Directory dir;
  late KokoroModelFiles files;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('kokoro_files_test');
    files = KokoroModelFiles(dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Sparse files, so the 325 MB model costs no disk space.
  void write(String name, int bytes) => (File('${dir.path}/$name')..createSync())
      .openSync(mode: FileMode.write)
    ..truncateSync(bytes)
    ..closeSync();

  void writeAllValid() {
    for (final f in KokoroModelFiles.required) {
      write(f.name, f.minBytes);
    }
  }

  test('an empty folder reports every file missing', () {
    expect(files.problems(), [for (final f in KokoroModelFiles.required) '${f.name}: missing']);
  });

  test('a complete set from kokoro-multi-lang-v1_0 has no problems; espeak-ng-data is not needed', () {
    writeAllValid();
    expect(files.problems(), isEmpty);
  });

  test('a truncated model.onnx is reported as an incomplete copy', () {
    writeAllValid();
    write('model.onnx', 100000000);
    expect(files.problems(),
        ['model.onnx: 100,000,000 bytes, expected at least 325,560,556. Incomplete copy.']);
  });

  test('voices.bin must hold exactly 54 voices', () {
    writeAllValid();
    write('voices.bin', KokoroModelFiles.voicesBytes + 4);
    expect(files.problems().single, startsWith('voices.bin: 28,200,964 bytes, expected exactly 28,200,960'));
  });

  test('an empty lexicon is reported', () {
    writeAllValid();
    write('lexicon-gb-en.txt', 0);
    expect(files.problems().single, startsWith('lexicon-gb-en.txt: 0 bytes'));
  });
}

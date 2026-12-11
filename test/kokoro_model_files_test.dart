import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tts/core/audio/kokoro_model_files.dart';

import 'kokoro_fixture.dart';

void main() {
  late Directory dir;
  late KokoroModelFiles files;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('kokoro_files_test');
    files = KokoroModelFiles(dir.path, checksums: fixtureChecksums);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  void write(String name, int bytes) => writeSparse('${dir.path}/$name', bytes);
  void writeAllValid() => writeKokoroSet(dir.path);

  test('an empty folder reports every file missing', () {
    expect(files.problems(), [
      for (final f in KokoroModelFiles.required) '${f.name}: missing',
      'espeak-ng-data/: missing',
    ]);
  });

  test('a complete set from kokoro-multi-lang-v1_0 has no problems', () {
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

  test('a missing espeak-ng-data folder is one line', () {
    writeAllValid();
    Directory('${dir.path}/espeak-ng-data').deleteSync(recursive: true);
    expect(files.problems(), ['espeak-ng-data/: missing']);
  });

  test('a partly copied espeak-ng-data folder is reported', () {
    writeAllValid();
    Directory('${dir.path}/espeak-ng-data/lang/family3').deleteSync(recursive: true);
    expect(files.problems().single, matches(RegExp(r'^espeak-ng-data/: \d+ of 355 files\. Incomplete copy\.$')));
  });

  test('a damaged espeak phoneme table is named', () {
    writeAllValid();
    write('espeak-ng-data/phontab', 100);
    expect(files.problems().single, startsWith('espeak-ng-data/phontab: 100 bytes, expected exactly 55,796'));
  });

  test('an engine step left behind is reported as a crash until cleared', () {
    expect(files.lastEngineCrash(), isNull);
    files.engineStepFile.writeAsStringSync('loading the voice model');
    expect(files.lastEngineCrash(), 'loading the voice model');
    files.clearEngineCrash();
    expect(files.lastEngineCrash(), isNull);
  });

  test('a file of the right size with damaged contents is named', () {
    writeAllValid();
    File('${dir.path}/espeak-ng-data/phontab').writeAsBytesSync(List.filled(55796, 7));
    expect(files.problems(), ['espeak-ng-data/phontab: right size but damaged contents. Extract the archive again.']);
  });

  test('release checksums cover tokens.txt and every espeak file checked by size', () {
    expect(KokoroModelFiles.releaseChecksums.keys, [
      'tokens.txt',
      for (final f in KokoroModelFiles.espeakRequired) 'espeak-ng-data/${f.name}',
    ]);
  });
}

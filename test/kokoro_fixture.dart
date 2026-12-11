import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:tts/core/audio/kokoro_model_files.dart';

/// Writes [bytes] as a sparse file, so the 325 MB model costs no disk space.
void writeSparse(String path, int bytes) => (File(path)..createSync(recursive: true))
    .openSync(mode: FileMode.write)
  ..truncateSync(bytes)
  ..closeSync();

/// A complete kokoro-multi-lang-v1_0 set in [dir]: every top-level file at
/// its minimum size and a full `espeak-ng-data/` tree.
void writeKokoroSet(String dir) {
  for (final f in KokoroModelFiles.required) {
    writeSparse(p.join(dir, f.name), f.minBytes);
  }
  final espeak = p.join(dir, KokoroModelFiles.espeakFolder);
  for (final f in KokoroModelFiles.espeakRequired) {
    writeSparse(p.join(espeak, f.name), f.minBytes);
  }
  for (var i = KokoroModelFiles.espeakRequired.length; i < KokoroModelFiles.espeakFileCount; i++) {
    writeSparse(p.join(espeak, 'lang', 'family${i % 7}', 'voice$i'), 10);
  }
}

/// The checksums of the zero-filled files [writeKokoroSet] writes, by the
/// same relative paths as [KokoroModelFiles.releaseChecksums].
final Map<String, String> fixtureChecksums = {
  for (final f in [
    ...KokoroModelFiles.required,
    for (final e in KokoroModelFiles.espeakRequired)
      KokoroModelFile('${KokoroModelFiles.espeakFolder}/${e.name}', minBytes: e.minBytes),
  ])
    if (KokoroModelFiles.releaseChecksums.containsKey(f.name))
      f.name: sha256.convert(Uint8List(f.minBytes)).toString(),
};

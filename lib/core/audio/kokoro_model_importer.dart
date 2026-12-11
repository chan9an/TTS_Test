import 'package:flutter/services.dart';

import 'kokoro_model_files.dart';

/// Native bridge: the user picks the `kokoro-multi-lang-v1_0` folder with the
/// Storage Access Framework, and Kotlin copies the model files and the whole
/// `espeak-ng-data/` tree into [KokoroModelFiles.directory]. No storage
/// permission is needed.
class KokoroModelImporter {
  const KokoroModelImporter();

  static const MethodChannel _channel = MethodChannel('tts/model_import');

  /// Returns the top-level names copied (files and folders), or null if the user cancelled the picker.
  /// A [startPath] such as `/storage/emulated/0/My github/kokoro-multi-lang-v1_0`
  /// opens the picker inside that folder.
  Future<List<String>?> importFolder(KokoroModelFiles target, {String? startPath}) =>
      _channel.invokeListMethod<String>('importFolder', {
        'dest': target.directory,
        'names': KokoroModelFiles.names,
        'folders': [KokoroModelFiles.espeakFolder],
        'startPath': startPath,
      });

  /// The newest sherpa-onnx and crash lines from this app's own logcat.
  Future<String> nativeLog() async => await _channel.invokeMethod<String>('nativeLog') ?? '';
}

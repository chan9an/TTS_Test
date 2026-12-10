import 'package:flutter/services.dart';

import 'kokoro_model_files.dart';

/// Native bridge: the user picks a folder (for example
/// `Download/kokoro-multi-lang-v1_0`) with the Storage Access Framework, and
/// Kotlin copies the model entries it contains into [KokoroModelFiles.directory].
/// No storage permission is needed.
class KokoroModelImporter {
  const KokoroModelImporter();

  static const MethodChannel _channel = MethodChannel('tts/model_import');

  /// Returns the entry names copied, or null if the user cancelled the picker.
  Future<List<String>?> importFolder(KokoroModelFiles target) =>
      _channel.invokeListMethod<String>('importFolder', {
        'dest': target.directory,
        'entries': KokoroModelFiles.entries,
      });
}

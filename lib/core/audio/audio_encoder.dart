import 'package:flutter/services.dart';

/// Native bridge: encodes raw mono PCM16 to AAC-LC in `.m4a` with Android's
/// MediaCodec. The output appears atomically: it is written to a temporary
/// file and then renamed.
class AudioEncoder {
  const AudioEncoder();

  static const MethodChannel _channel = MethodChannel('tts/encoder');

  Future<void> encodeM4a({
    required String pcmPath,
    required int sampleRate,
    required String outPath,
  }) =>
      _channel.invokeMethod<void>('encodeM4a', {
        'pcmPath': pcmPath,
        'sampleRate': sampleRate,
        'outPath': outPath,
      });
}

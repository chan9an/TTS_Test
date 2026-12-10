import 'package:flutter/services.dart';

/// All haptics go through here. Kotlin `HapticChannel` plays
/// `VibrationEffect.Composition` primitives, falling back to predefined or
/// one-shot effects on older APIs. It respects the system haptic setting.
class HapticService {
  const HapticService();

  static const MethodChannel _channel = MethodChannel('tts/haptics');

  /// Sentence steps and slider/speed detents (`PRIMITIVE_LOW_TICK`).
  Future<void> lowTick() => _play('lowTick');

  /// Play/pause and toggles (`PRIMITIVE_CLICK`).
  Future<void> click() => _play('click');

  /// Marker saved (`PRIMITIVE_THUD`).
  Future<void> thud() => _play('thud');

  /// Boundary reached or error: two clicks, 60 ms apart.
  Future<void> doublePulse() => _play('doublePulse');

  /// Haptics are best-effort. A device without a vibrator never surfaces an
  /// error.
  Future<void> _play(String effect) async {
    try {
      await _channel.invokeMethod<void>(effect);
    } on PlatformException {
      return;
    }
  }
}

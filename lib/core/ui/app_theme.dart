import 'package:material_ui/material_ui.dart';

/// The Material 3 theme. It uses the wallpaper's dynamic color when Android
/// provides it, and otherwise a seed-generated scheme. Widgets use only
/// [ColorScheme] tokens, never literal colors.
abstract final class AppTheme {
  /// The seed used only when the device has no dynamic palette.
  static const Color fallbackSeed = Colors.teal;

  static ThemeData light(ColorScheme? dynamicScheme) =>
      _build(dynamicScheme ?? ColorScheme.fromSeed(seedColor: fallbackSeed));

  static ThemeData dark(ColorScheme? dynamicScheme) => _build(dynamicScheme ??
      ColorScheme.fromSeed(seedColor: fallbackSeed, brightness: Brightness.dark));

  static ThemeData _build(ColorScheme scheme) => ThemeData(
        colorScheme: scheme,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        sliderTheme: const SliderThemeData(showValueIndicator: ShowValueIndicator.never),
      );
}

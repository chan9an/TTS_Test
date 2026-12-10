import 'package:material_ui/material_ui.dart';

/// Fixed-width digits for counters, speeds and volumes, so values don't
/// jitter as they change.
extension TabularFigures on TextStyle? {
  TextStyle get tabular =>
      (this ?? const TextStyle()).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

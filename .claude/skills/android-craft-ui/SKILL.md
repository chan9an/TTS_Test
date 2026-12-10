---
name: android-craft-ui
description: High-craft Flutter UI standard for this Android app — Material 3 dynamic color, dark mode tokens, edge-to-edge insets, thumb-zone layout, spring physics, press scale and a centralized HapticService on VibrationEffect.Composition. Use for any UI, animation or haptics work.
---

# Android Craft UI Standard (Flutter)

## 1. Color and theme
- Use **Material 3** with **dynamic color**. Read the wallpaper palette with `DynamicColorBuilder` (package `dynamic_color`). If no dynamic palette is available, fall back to `ColorScheme.fromSeed`.
- Provide a light and a dark `ColorScheme`, and follow `ThemeMode.system`.
- **Never hardcode** `#FFFFFF`, `#000000`, `Colors.white`, `Colors.black` or arbitrary hex grays. Always use scheme tokens: `surface`, `surfaceContainer*`, `onSurface`, `onSurfaceVariant`, `outlineVariant`, `primary`, `primaryContainer`, `tertiaryContainer`, and so on.
- Sentence highlight uses `primaryContainer` with `onPrimaryContainer`. Marker indicators use `tertiary`.

## 2. Typography
- Use the `TextTheme` scale only. Do not use ad-hoc font sizes.
- Timers, progress counts (`12 / 87`) and speed values (`1.25×`) **must** use
  `fontFeatures: const [FontFeature.tabularFigures()]` so digits don't jitter.

## 3. Layout and insets
- Use **edge-to-edge** layout: `SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)` with transparent system bars.
- Respect the system insets with `SafeArea` or `MediaQuery.viewPaddingOf(context)`. Pad scrolling content by the bottom inset. Don't clip it.
- Put primary playback controls in the **lower third** of the screen (thumb zone). Put secondary and destructive actions higher up or in menus.
- Every interactive target must be at least **48 × 48 dp**, with ≥ 8 dp spacing between targets.

## 4. Motion
- Use **physics-based springs**, not linear tweens. Drive them with `SpringSimulation` (or `AnimationController.animateWith`), using the M3 spring tokens in `material_ui`'s `Springs`: `standardFastSpatial` for small elements such as press scale, `standardDefaultSpatial` for most movement, and `*Effects` springs for color and opacity.
- Never use `Curves.linear` for UI motion. Fixed-duration motion that can't use a spring (scroll `animateTo`, implicit widgets) uses `AppMotion.fallbackCurve` (`Curves.easeOutCubic`).
- **Tactile press:** pressable surfaces scale to **0.97** while pressed and spring back on release.
- Auto-scroll to the active sentence must be animated and must stop the moment the user drags. Manual scroll never changes playback.
- Honor `MediaQuery.disableAnimationsOf(context)` by snapping instead of animating.

## 5. Haptics: the centralized `HapticService`
- **All** haptics go through `HapticService` (`lib/core/haptics/`). Widgets never call `HapticFeedback.*` directly.
- `HapticService` calls the Android `MethodChannel` to `VibrationEffect.Composition` (API 30+). On older APIs, or when a primitive isn't supported (`Vibrator.arePrimitivesSupported`), it falls back to `VibrationEffect.createPredefined` (API 29) and then to a short `createOneShot`.

| Event | Primitive |
|---|---|
| Sentence step, speed detent, slider detent | `PRIMITIVE_LOW_TICK` |
| Play/pause, toggles | `PRIMITIVE_CLICK` |
| Marker saved | `PRIMITIVE_THUD` |
| Boundary reached (first/last sentence, no section), error | double pulse: `CLICK` + `CLICK` with a 60 ms delay |

- Respect the system haptic setting. Never vibrate during background playback, unless the user triggers the action from the notification.

## 6. Review checklist
- [ ] No hardcoded colors; dark mode verified
- [ ] Tabular figures on all metrics
- [ ] Insets handled; controls in the lower third; targets ≥ 48 dp
- [ ] Springs plus 0.97 press scale; no linear tweens
- [ ] Haptics only through `HapticService`

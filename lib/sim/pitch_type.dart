import 'vec3.dart';

export 'vec3.dart';

/// Conversion factor from miles per hour (MPH) to feet per second (ft/s).
const double mphToFps = 5280.0 / 3600.0;

/// Conversion factor from feet per second (ft/s) to miles per hour (MPH).
const double fpsToMph = 3600.0 / 5280.0;

/// Pure-Dart Hitter's Eye color tell category for each pitch type.
///
/// Mapped to concrete rendering colors in `lib/game/` and `lib/ui/`:
/// - [red] = 4-Seam Fastball
/// - [blue] = Curveball
/// - [yellow] = Slider
/// - [green] = Changeup
enum HittersEyeColor {
  red,
  blue,
  yellow,
  green,
}

/// Supported pitch types with nominal release speed (MPH), 3D Magnus break
/// acceleration vectors (ft/s²), and Hitter's Eye color category.
///
/// Break vectors assume a right-handed pitcher by default:
/// - `+x`: arm-side run (toward 1B / right field)
/// - `-x`: glove-side break (toward 3B / left field)
/// - `+z`: upward backspin lift (opposes gravity)
/// - `-z`: downward topspin drop (adds to gravity)
enum PitchType {
  fourSeamFastball(
    displayName: '4-Seam Fastball',
    speedMph: 95.0,
    magnusAcceleration: Vec3(5.0, 0.0, 16.0),
    hittersEyeColor: HittersEyeColor.red,
  ),
  curveball(
    displayName: 'Curveball',
    speedMph: 79.0,
    magnusAcceleration: Vec3(-8.0, 0.0, -14.0),
    hittersEyeColor: HittersEyeColor.blue,
  ),
  slider(
    displayName: 'Slider',
    speedMph: 86.0,
    magnusAcceleration: Vec3(-15.0, 0.0, -4.0),
    hittersEyeColor: HittersEyeColor.yellow,
  ),
  changeup(
    displayName: 'Changeup',
    speedMph: 84.0,
    magnusAcceleration: Vec3(11.0, 0.0, 4.0),
    hittersEyeColor: HittersEyeColor.green,
  );

  const PitchType({
    required this.displayName,
    required this.speedMph,
    required this.magnusAcceleration,
    required this.hittersEyeColor,
  });

  /// Human-readable pitch name.
  final String displayName;

  /// Nominal pitch release velocity in miles per hour (MPH).
  final double speedMph;

  /// 3D Magnus spin-break acceleration vector in ft/s².
  final Vec3 magnusAcceleration;

  /// Hitter's Eye color tell category for this pitch.
  final HittersEyeColor hittersEyeColor;

  /// Nominal pitch release velocity in feet per second (ft/s).
  double get speedFps => speedMph * mphToFps;
}

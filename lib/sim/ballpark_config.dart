import 'dart:math' as math;

import 'vec3.dart';

export 'vec3.dart';

/// Outfield grass mowing pattern style.
enum MowPattern {
  verticalStripes,
  checkerboard,
  radial,
  diamond,
}

/// Stadium backdrop skyline theme.
enum SkylineTheme {
  downtown,
  warehouse,
  mountains,
  coastal,
}

/// Pure-Dart ballpark dimensions, visual palette, and home-run geometry.
///
/// Uses the world coordinate system in feet:
/// - `x`: left/right from home plate (`-x` = left field / 3B, `+x` = right field / 1B)
/// - `y`: distance toward center field (`0.0` = home plate, `60.5` = pitcher's mound)
/// - `z`: height above ground (`0.0` = field level)
class BallparkConfig {
  const BallparkConfig({
    this.name = 'Metro Classic Park',
    this.leftFieldDistance = 330.0,
    this.centerFieldDistance = 405.0,
    this.rightFieldDistance = 325.0,
    this.wallHeight = 10.0,
    this.leftWallHeight,
    this.warningTrackWidth = 15.0,
    this.mowPattern = MowPattern.verticalStripes,
    this.skylineTheme = SkylineTheme.downtown,
    this.turfPrimaryHex = 0xFF2B6E2F,
    this.turfSecondaryHex = 0xFF36823B,
    this.wallColorHex = 0xFF194534,
    this.infieldDirtHex = 0xFFC58D54,
    this.warningTrackHex = 0xFFA66B3E,
  }) : assert(leftFieldDistance > 0.0, 'leftFieldDistance must be positive'),
       assert(centerFieldDistance > 0.0, 'centerFieldDistance must be positive'),
       assert(rightFieldDistance > 0.0, 'rightFieldDistance must be positive'),
       assert(wallHeight > 0.0, 'wallHeight must be positive'),
       assert(
         leftWallHeight == null || leftWallHeight > 0.0,
         'leftWallHeight must be positive when specified',
       ),
       assert(warningTrackWidth >= 0.0, 'warningTrackWidth must be non-negative');

  /// Display name of the ballpark.
  final String name;

  /// Distance from home plate to the left-field foul pole (`-45°`) in feet.
  final double leftFieldDistance;

  /// Distance from home plate to straightaway center field (`0°`) in feet.
  final double centerFieldDistance;

  /// Distance from home plate to the right-field foul pole (`+45°`) in feet.
  final double rightFieldDistance;

  /// Standard outfield wall height in feet (center & right field, and left field
  /// when [leftWallHeight] is `null`).
  final double wallHeight;

  /// Optional dedicated left-field wall height (e.g. a tall 34-ft Green Monster
  /// wall spanning `-45°` to `-18°`). Falls back to [wallHeight] when `null`.
  final double? leftWallHeight;

  /// Width of the dirt warning track inside the outfield wall in feet.
  final double warningTrackWidth;

  /// Outfield grass mowing pattern.
  final MowPattern mowPattern;

  /// Stadium skyline backdrop theme.
  final SkylineTheme skylineTheme;

  /// Primary turf color as an ARGB hex integer (e.g. `0xFF2B6E2F`).
  final int turfPrimaryHex;

  /// Secondary alternating turf stripe color as an ARGB hex integer.
  final int turfSecondaryHex;

  /// Padded outfield wall color as an ARGB hex integer.
  final int wallColorHex;

  /// Tan infield dirt color as an ARGB hex integer.
  final int infieldDirtHex;

  /// Warning-track dirt color as an ARGB hex integer.
  final int warningTrackHex;

  /// Fair/foul angular boundary from center field in degrees.
  static const double foulLineAngleDeg = 45.0;

  /// Effective wall height in feet at horizontal [sprayAngleDeg].
  ///
  /// When [leftWallHeight] is configured, applies across left field (`<= -18°`)
  /// and steps cleanly down to [wallHeight] toward center field.
  double wallHeightAtAngle(double sprayAngleDeg) {
    final lfH = leftWallHeight;
    if (lfH == null) {
      return wallHeight;
    }
    if (sprayAngleDeg <= -18.0) {
      return lfH;
    }
    if (sprayAngleDeg < -12.0) {
      final t = (sprayAngleDeg + 18.0) / 6.0;
      return lfH + (wallHeight - lfH) * t;
    }
    return wallHeight;
  }

  /// Returns the outfield fence distance (feet from home plate) at horizontal
  /// [sprayAngleDeg], where `-45°` is the LF pole, `0°` is dead center, and
  /// `+45°` is the RF pole.
  ///
  /// Uses a smooth quarter-sine blend between each foul pole and center field
  /// so power alleys curve outward naturally. Angles outside `[-45°, +45°]`
  /// clamp to the nearest foul-pole distance.
  double fenceDistanceAtAngle(double sprayAngleDeg) {
    final clamped = sprayAngleDeg.clamp(-foulLineAngleDeg, foulLineAngleDeg);
    if (clamped <= 0.0) {
      // -45° -> t = 0 (LF), 0° -> t = 1 (CF)
      final t = (clamped + foulLineAngleDeg) / foulLineAngleDeg;
      final blend = math.sin(t * (math.pi * 0.5));
      return leftFieldDistance + (centerFieldDistance - leftFieldDistance) * blend;
    } else {
      // +45° -> t = 0 (RF), 0° -> t = 1 (CF)
      final t = (foulLineAngleDeg - clamped) / foulLineAngleDeg;
      final blend = math.sin(t * (math.pi * 0.5));
      return rightFieldDistance + (centerFieldDistance - rightFieldDistance) * blend;
    }
  }

  /// Returns the 3D world coordinate (feet) on the outfield wall at
  /// [sprayAngleDeg] and elevation [z] (default `0.0` at wall base).
  Vec3 fencePointAtAngle(double sprayAngleDeg, {double z = 0.0}) {
    final dist = fenceDistanceAtAngle(sprayAngleDeg);
    final rad = sprayAngleDeg * math.pi / 180.0;
    return Vec3(dist * math.sin(rad), dist * math.cos(rad), z);
  }

  /// Returns `true` if world coordinate `(x, y, z)` (in feet) is a fair home run:
  /// - in front of home plate (`y > 0`)
  /// - within fair territory (`|x| <= y`, i.e. within `[-45°, +45°]`)
  /// - horizontal distance from home plate meets or exceeds the fence distance
  ///   at that spray angle
  /// - height [z] meets or clears [wallHeightAtAngle]
  bool isHomeRun(double x, double y, double z) {
    if (y <= 0.0) {
      return false;
    }

    // Fair territory: between the 3rd-base (-45°) and 1st-base (+45°) foul lines.
    const eps = 1e-9;
    if (x.abs() > y + eps) {
      return false;
    }

    final sprayAngleDeg = math.atan2(x, y) * 180.0 / math.pi;
    final horizontalDistance = math.sqrt(x * x + y * y);
    final fenceDistance = fenceDistanceAtAngle(sprayAngleDeg);
    final localWallHeight = wallHeightAtAngle(sprayAngleDeg);

    return horizontalDistance + eps >= fenceDistance &&
        z + eps >= localWallHeight;
  }

  /// Convenience overload of [isHomeRun] accepting a [Vec3] in feet.
  bool isHomeRunVec(Vec3 position) =>
      isHomeRun(position.x, position.y, position.z);
}

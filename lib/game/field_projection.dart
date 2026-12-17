import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/vec3.dart';
import 'package:flame/components.dart';

/// 2.5D pinhole perspective projection with smooth camera interpolation
/// between a low behind-the-catcher batting view (`cameraBlend == 0.0`) and a
/// high broadcast fielding view (`cameraBlend == 1.0`) when `ballInPlay` is active.
///
/// In the batting view, the camera sits right behind the catcher (`y = -14.2 ft`,
/// `z = 5.4 ft`) with a tightened focal length so the pitcher's mound is framed
/// dead-center and the strike zone spans ~18–21% of screen height in the
/// lower-middle of the viewport.
///
/// All world coordinates are measured in **feet** (`x` left/right from home
/// plate, `y` distance toward center field with pitcher's mound at `60.5`,
/// `z` height above ground).
class FieldProjection {
  FieldProjection({
    required Vector2 viewportSize,
    double cameraY = -14.2,
    double cameraZ = 5.4,
    double horizonFraction = 0.37,
    this.fieldingCameraY = -66.0,
    this.fieldingCameraZ = 56.0,
    this.fieldingHorizonFraction = 0.16,
    this.fieldingFocalScale = 1.0,
    this.cameraTransitionSpeed = 4.2,
    this.minDepth = 1.0,
  }) : assert(cameraY < 0.0, 'cameraY must sit behind home plate (< 0)'),
       assert(cameraZ > 0.0, 'cameraZ must sit above ground (> 0)'),
       assert(minDepth > 0.0, 'minDepth must be positive'),
       battingCameraY = cameraY,
       battingCameraZ = cameraZ,
       battingHorizonFraction = horizonFraction,
       _viewportSize = viewportSize.clone();

  /// Low behind-the-catcher batting camera coordinates (feet) and horizon fraction.
  final double battingCameraY;
  final double battingCameraZ;
  final double battingHorizonFraction;

  /// High broadcast fielding camera coordinates (feet), horizon fraction, and focal scale.
  final double fieldingCameraY;
  final double fieldingCameraZ;
  final double fieldingHorizonFraction;
  final double fieldingFocalScale;

  /// Exponential damping speed for smooth batting <-> broadcast camera transitions.
  final double cameraTransitionSpeed;

  /// Minimum clamped depth in feet to prevent division-by-zero near the camera.
  final double minDepth;

  Vector2 _viewportSize;
  double _cameraBlend = 0.0;
  double _targetCameraBlend = 0.0;

  /// Current viewport size in logical pixels.
  Vector2 get viewportSize => _viewportSize.clone();

  /// Current camera interpolation factor (`0.0` = low batting, `1.0` = high broadcast fielding).
  double get cameraBlend => _cameraBlend;

  /// Target camera interpolation factor (`0.0` = low batting, `1.0` = high broadcast fielding).
  double get targetCameraBlend => _targetCameraBlend;

  /// Smoothstep-eased blend weight for silky camera motion.
  double get _easedBlend =>
      _cameraBlend * _cameraBlend * (3.0 - 2.0 * _cameraBlend);

  /// Active interpolated camera `y` distance behind home plate (feet).
  double get cameraY =>
      _lerp(battingCameraY, fieldingCameraY, _easedBlend);

  /// Active interpolated camera `z` elevation above ground (feet).
  double get cameraZ =>
      _lerp(battingCameraZ, fieldingCameraZ, _easedBlend);

  /// Active interpolated vertical horizon fraction (`0..1`).
  double get horizonFraction =>
      _lerp(battingHorizonFraction, fieldingHorizonFraction, _easedBlend);

  /// Sets whether the camera should smoothly transition to the high broadcast
  /// fielding view (`true`) or return to the low behind-the-catcher batting view (`false`).
  void setFieldingView(bool active) {
    _targetCameraBlend = active ? 1.0 : 0.0;
  }

  /// Immediately snaps the camera blend (`0.0` batting .. `1.0` fielding).
  void setCameraBlendImmediate(double blend) {
    final clamped = blend.clamp(0.0, 1.0);
    _cameraBlend = clamped;
    _targetCameraBlend = clamped;
  }

  /// Smoothly interpolates [cameraBlend] toward [targetCameraBlend] over [dt] seconds.
  ///
  /// Returns `true` if the camera moved this frame (so cached renderers can refresh).
  bool updateCamera(double dt) {
    if (dt <= 0.0) {
      return false;
    }
    final diff = _targetCameraBlend - _cameraBlend;
    if (diff.abs() <= 1e-4) {
      if (_cameraBlend != _targetCameraBlend) {
        _cameraBlend = _targetCameraBlend;
        return true;
      }
      return false;
    }

    final alpha = 1.0 - math.exp(-cameraTransitionSpeed * dt);
    _cameraBlend = (_cameraBlend + diff * alpha).clamp(0.0, 1.0);
    if ((_targetCameraBlend - _cameraBlend).abs() <= 1e-4) {
      _cameraBlend = _targetCameraBlend;
    }
    return true;
  }

  /// Updates the projection viewport dimensions when the game resizes.
  void updateViewport(Vector2 size) {
    _viewportSize = size.clone();
  }

  /// Perspective focal length in pixels, tightening during pitching/batting so
  /// the strike zone occupies ~18–22% of screen height, and widening smoothly
  /// in the high broadcast fielding camera to frame both foul poles.
  double get focalLength {
    final battingFocal = math.min(_viewportSize.x * 0.96, _viewportSize.y * 1.44);
    final fieldingFocal =
        math.min(_viewportSize.x * 0.48, _viewportSize.y * 0.88) *
        fieldingFocalScale;
    return _lerp(battingFocal, fieldingFocal, _easedBlend);
  }

  /// Screen `y` coordinate of the vanishing horizon line in pixels.
  double get horizonY => _viewportSize.y * horizonFraction;

  /// Forward depth in feet from the camera to world coordinate [y].
  double depthOf(double y) => y - cameraY;

  /// Whether world coordinate [y] is safely in front of the camera plane.
  bool isInFrontOfCamera(double y) => depthOf(y) > minDepth;

  /// Returns perspective scale in **pixels per foot** at world depth [y].
  double scaleAt(double y) {
    final depth = math.max(depthOf(y), minDepth);
    return focalLength / depth;
  }

  /// Projects a 3D world point `(x, y, z)` in feet to a 2D Flame [Vector2]
  /// screen position in pixels.
  Vector2 project(double x, double y, double z) {
    final scale = scaleAt(y);
    final screenX = _viewportSize.x * 0.5 + x * scale;
    final screenY = horizonY - (z - cameraZ) * scale;
    return Vector2(screenX, screenY);
  }

  /// Projects a pure-Dart [Vec3] (feet) to a 2D Flame [Vector2] screen position.
  Vector2 projectVec3(Vec3 worldPos) =>
      project(worldPos.x, worldPos.y, worldPos.z);

  /// Projects a 3D world point `(x, y, z)` in feet directly to a `dart:ui` [ui.Offset].
  ui.Offset projectOffset(double x, double y, double z) {
    final scale = scaleAt(y);
    return ui.Offset(
      _viewportSize.x * 0.5 + x * scale,
      horizonY - (z - cameraZ) * scale,
    );
  }

  /// Projects a [Vec3] (feet) directly to a `dart:ui` [ui.Offset].
  ui.Offset projectVec3Offset(Vec3 worldPos) =>
      projectOffset(worldPos.x, worldPos.y, worldPos.z);

  /// Inverse-projects a 2D screen coordinate onto the vertical plane at world
  /// depth [y] (defaults to `0.0`, the strike-zone plane over home plate).
  Vec3 unprojectToPlaneY(Vector2 screenPoint, {double y = 0.0}) {
    final scale = scaleAt(y);
    if (scale <= 0.0) {
      return Vec3(0.0, y, 0.0);
    }
    final worldX = (screenPoint.x - _viewportSize.x * 0.5) / scale;
    final worldZ = cameraZ - (screenPoint.y - horizonY) / scale;
    return Vec3(worldX, y, worldZ);
  }

  /// Inverse-projects a 2D screen coordinate below the horizon onto the ground
  /// plane (`z = 0.0`). Returns `null` if [screenPoint] is at or above the horizon.
  Vec3? unprojectToGround(Vector2 screenPoint) {
    final dy = screenPoint.y - horizonY;
    if (dy <= 1e-6 || focalLength <= 0.0) {
      return null;
    }
    final depth = (cameraZ * focalLength) / dy;
    final worldY = depth + cameraY;
    final scale = dy / cameraZ;
    final worldX = (screenPoint.x - _viewportSize.x * 0.5) / scale;
    return Vec3(worldX, worldY, 0.0);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

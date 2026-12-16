import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/vec3.dart';
import 'package:flame/components.dart';

/// 2.5D pinhole perspective projection from a behind-the-catcher camera.
///
/// Maps 3D world coordinates in **feet** (`x` left/right from home plate,
/// `y` distance toward center field with pitcher's mound at `60.5`,
/// `z` height above ground) to 2D Flame screen coordinates and perspective scale
/// (pixels per foot).
class FieldProjection {
  FieldProjection({
    required Vector2 viewportSize,
    this.cameraY = -24.0,
    this.cameraZ = 18.0,
    this.horizonFraction = 0.28,
    this.minDepth = 1.0,
  }) : assert(cameraY < 0.0, 'cameraY must sit behind home plate (< 0)'),
       assert(cameraZ > 0.0, 'cameraZ must sit above ground (> 0)'),
       assert(minDepth > 0.0, 'minDepth must be positive'),
       _viewportSize = viewportSize.clone();

  /// Camera distance behind home plate in feet (negative `y`).
  final double cameraY;

  /// Camera elevation above ground level in feet.
  final double cameraZ;

  /// Vertical fraction of viewport height (`0..1`) where the horizon sits.
  final double horizonFraction;

  /// Minimum clamped depth in feet to prevent division-by-zero near the camera.
  final double minDepth;

  Vector2 _viewportSize;

  /// Current viewport size in logical pixels.
  Vector2 get viewportSize => _viewportSize.clone();

  /// Updates the projection viewport dimensions when the game resizes.
  void updateViewport(Vector2 size) {
    _viewportSize = size.clone();
  }

  /// Perspective focal length in pixels, scaled so both foul poles fit cleanly
  /// across landscape and portrait viewports.
  double get focalLength =>
      math.min(_viewportSize.x * 0.48, _viewportSize.y * 0.90);

  /// Screen `y` coordinate of the vanishing horizon line in pixels.
  double get horizonY => _viewportSize.y * horizonFraction;

  /// Forward depth in feet from the camera to world coordinate [y].
  double depthOf(double y) => y - cameraY;

  /// Whether world coordinate [y] is safely in front of the camera plane.
  bool isInFrontOfCamera(double y) => depthOf(y) > minDepth;

  /// Returns perspective scale in **pixels per foot** at world depth [y].
  ///
  /// Closer objects (smaller `y`) yield larger positive scale; farther objects
  /// toward center field (larger `y`) shrink smoothly toward zero.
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
}

import 'dart:ui' as ui;

import 'package:diamond_chaos/game/ballpark_renderer.dart';
import 'package:diamond_chaos/game/field_projection.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

void _renderOnce(BallparkRenderer renderer) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0.0, 0.0, renderer.size.x, renderer.size.y),
  );
  renderer.render(canvas);
  final pic = recorder.endRecording();
  pic.dispose();
}

void main() {
  group('FieldProjection', () {
    test('projects 3D world coordinates with shrinking perspective scale toward CF', () {
      final proj = FieldProjection(viewportSize: Vector2(1280, 720));

      final scaleHome = proj.scaleAt(0.0);
      final scaleMound = proj.scaleAt(AtBatController.moundY);
      final scale2B = proj.scaleAt(127.28);
      final scaleCF = proj.scaleAt(405.0);

      expect(scaleHome, greaterThan(scaleMound));
      expect(scaleMound, greaterThan(scale2B));
      expect(scale2B, greaterThan(scaleCF));
      expect(scaleCF, greaterThan(0.0));

      final home = proj.project(0.0, 0.0, 0.0);
      final mound = proj.project(0.0, AtBatController.moundY, 0.0);
      final cfWall = proj.project(0.0, 405.0, 0.0);

      // Centerline points sit horizontally centered; farther points move upward toward horizon.
      expect(home.x, closeTo(640.0, 1e-6));
      expect(mound.x, closeTo(640.0, 1e-6));
      expect(cfWall.x, closeTo(640.0, 1e-6));
      expect(home.y, greaterThan(mound.y));
      expect(mound.y, greaterThan(cfWall.y));
      expect(cfWall.y, greaterThan(proj.horizonY));

      // Higher z projects upward (smaller screenY).
      final szBottom = proj.project(0.0, 0.0, 1.5);
      final szTop = proj.project(0.0, 0.0, 3.5);
      expect(szTop.y, lessThan(szBottom.y));

      // Left (-x) and right (+x) project symmetrically around center.
      final left = proj.project(-10.0, 60.5, 0.0);
      final right = proj.project(10.0, 60.5, 0.0);
      expect(left.x, lessThan(640.0));
      expect(right.x, greaterThan(640.0));
      expect(640.0 - left.x, closeTo(right.x - 640.0, 1e-6));
    });

    test('low behind-the-catcher batting camera frames strike zone at 18–22% screen height in lower-middle', () {
      const zone = StrikeZone();
      for (final viewport in [Vector2(1280, 720), Vector2(800, 600)]) {
        final proj = FieldProjection(viewportSize: viewport);
        expect(proj.cameraBlend, equals(0.0));

        final top = proj.project(0.0, 0.0, zone.topZ);
        final bottom = proj.project(0.0, 0.0, zone.bottomZ);
        final left = proj.project(-zone.halfWidth, 0.0, zone.centerZ);
        final right = proj.project(zone.halfWidth, 0.0, zone.centerZ);

        final heightRatio = (bottom.y - top.y) / viewport.y;
        final centerYRatio = ((top.y + bottom.y) * 0.5) / viewport.y;

        expect(heightRatio, inInclusiveRange(0.175, 0.225));
        expect(centerYRatio, inInclusiveRange(0.55, 0.72));
        expect((left.x + right.x) * 0.5, closeTo(viewport.x * 0.5, 1e-6));
        expect(right.x - left.x, greaterThan(60.0));
      }
    });

    test('fits LF and RF foul poles inside a 16:9 viewport in high broadcast view', () {
      const config = BallparkConfig();
      final proj = FieldProjection(viewportSize: Vector2(1280, 720))
        ..setCameraBlendImmediate(1.0);

      final lfPole = proj.projectVec3(config.fencePointAtAngle(-45.0));
      final rfPole = proj.projectVec3(config.fencePointAtAngle(45.0));

      expect(lfPole.x, greaterThan(0.0));
      expect(lfPole.x, lessThan(640.0));
      expect(rfPole.x, greaterThan(640.0));
      expect(rfPole.x, lessThan(1280.0));
    });

    test('unprojectToPlaneY and unprojectToGround invert projection accurately', () {
      final proj = FieldProjection(viewportSize: Vector2(1280, 720));

      const strikePoint = Vec3(-0.62, 0.0, 2.85);
      final screenStrike = proj.projectVec3(strikePoint);
      final roundTripStrike = proj.unprojectToPlaneY(screenStrike);
      expect(roundTripStrike.x, closeTo(strikePoint.x, 1e-3));
      expect(roundTripStrike.y, closeTo(0.0, 1e-6));
      expect(roundTripStrike.z, closeTo(strikePoint.z, 1e-3));

      const groundPoint = Vec3(45.0, 180.0, 0.0);
      final screenGround = proj.projectVec3(groundPoint);
      final roundTripGround = proj.unprojectToGround(screenGround);
      expect(roundTripGround, isNotNull);
      expect(roundTripGround!.x, closeTo(groundPoint.x, 1e-3));
      expect(roundTripGround.y, closeTo(groundPoint.y, 1e-3));
      expect(roundTripGround.z, equals(0.0));

      // Points above the horizon cannot intersect the ground plane.
      expect(proj.unprojectToGround(Vector2(640.0, proj.horizonY - 20.0)), isNull);
    });
  });

  group('BallparkRenderer', () {
    test('caches rendered stadium in ui.Picture and rebuilds only on invalidation/resize', () {
      final renderer = BallparkRenderer(size: Vector2(1280, 720));

      expect(renderer.hasCachedPicture, isFalse);
      expect(renderer.cacheBuildCount, equals(0));

      _renderOnce(renderer);
      expect(renderer.hasCachedPicture, isTrue);
      expect(renderer.cacheBuildCount, equals(1));

      // Repeated renders reuse the cached ui.Picture without rebuilding.
      _renderOnce(renderer);
      _renderOnce(renderer);
      expect(renderer.cacheBuildCount, equals(1));

      // Resizing invalidates cache and triggers a single rebuild on next render.
      renderer.onGameResize(Vector2(800, 600));
      expect(renderer.hasCachedPicture, isFalse);
      _renderOnce(renderer);
      expect(renderer.cacheBuildCount, equals(2));

      // Changing config invalidates cache.
      renderer.config = const BallparkConfig(
        mowPattern: MowPattern.checkerboard,
        skylineTheme: SkylineTheme.mountains,
      );
      expect(renderer.hasCachedPicture, isFalse);
      _renderOnce(renderer);
      expect(renderer.cacheBuildCount, equals(3));

      // Removing component disposes cached picture cleanly.
      renderer.onRemove();
      expect(renderer.hasCachedPicture, isFalse);
    });

    test('renders all MowPattern and SkylineTheme combinations without error', () {
      for (final mow in MowPattern.values) {
        for (final theme in SkylineTheme.values) {
          final renderer = BallparkRenderer(
            size: Vector2(960, 540),
            config: BallparkConfig(
              mowPattern: mow,
              skylineTheme: theme,
            ),
          );
          _renderOnce(renderer);
          expect(renderer.hasCachedPicture, isTrue);
          renderer.onRemove();
        }
      }
    });
  });
}

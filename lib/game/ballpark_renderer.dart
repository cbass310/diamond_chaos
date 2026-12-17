import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:flame/components.dart';
import 'package:flutter/painting.dart'
    show FontWeight, Shadow, TextDirection, TextPainter, TextSpan, TextStyle;

import 'field_projection.dart';

/// Flame component that renders a 5-layer 32-bit retro arcade baseball stadium
/// using [ui.PictureRecorder] caching for fast, allocation-free per-frame redraws.
///
/// Rendering layers (back to front):
/// - **(a)** Gradient dusk/arcade sky, layered textured skyline/mountains,
///   warm glowing stadium light towers, and center-field scoreboard
/// - **(b)** Tiered wrap-around grandstands with overhang depth shadows,
///   concourse tunnels, and deterministic seeded pixel crowd
/// - **(c)** Mowed grass pattern clipped cleanly to the outfield wall
/// - **(d)** Warning track, smooth 95-ft curved infield dirt arc, 13-ft
///   circular home-plate dirt cutout, rounded infield grass diamond, crisp
///   90-ft basepaths, shaded pitcher's mound, bases, and chalk lines
/// - **(e)** Darker padded outfield wall with bold distance numbers, yellow
///   foul poles, and crisp broadcast strike zone over home plate
class BallparkRenderer extends PositionComponent {
  BallparkRenderer({
    this._config = const BallparkConfig(),
    this._strikeZone = const StrikeZone(),
    this._crowdSeed = 1994,
    this._showStrikeZone = true,
    FieldProjection? projection,
    super.size,
    super.priority = -10,
  }) : projection =
           projection ?? FieldProjection(viewportSize: size ?? Vector2(1280, 720));

  /// Shared 2.5D camera projection.
  final FieldProjection projection;

  BallparkConfig _config;
  StrikeZone _strikeZone;
  int _crowdSeed;
  bool _showStrikeZone;

  ui.Picture? _cachedPicture;
  Vector2? _cachedSize;
  double? _cachedCameraBlend;
  int _cacheBuildCount = 0;

  BallparkConfig get config => _config;
  set config(BallparkConfig value) {
    if (_config == value) {
      return;
    }
    _config = value;
    invalidateCache();
  }

  StrikeZone get strikeZone => _strikeZone;
  set strikeZone(StrikeZone value) {
    if (_strikeZone == value) {
      return;
    }
    _strikeZone = value;
    invalidateCache();
  }

  int get crowdSeed => _crowdSeed;
  set crowdSeed(int value) {
    if (_crowdSeed == value) {
      return;
    }
    _crowdSeed = value;
    invalidateCache();
  }

  bool get showStrikeZone => _showStrikeZone;
  set showStrikeZone(bool value) {
    if (_showStrikeZone == value) {
      return;
    }
    _showStrikeZone = value;
    invalidateCache();
  }

  /// Number of times the offscreen [ui.Picture] cache has been rebuilt.
  int get cacheBuildCount => _cacheBuildCount;

  /// Whether a valid cached [ui.Picture] is currently held.
  bool get hasCachedPicture => _cachedPicture != null;

  /// Invalidates and disposes the cached stadium [ui.Picture].
  void invalidateCache() {
    _cachedPicture?.dispose();
    _cachedPicture = null;
    _cachedSize = null;
    _cachedCameraBlend = null;
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    this.size = size;
    projection.updateViewport(size);
    invalidateCache();
  }

  @override
  void onRemove() {
    invalidateCache();
    super.onRemove();
  }

  @override
  void render(ui.Canvas canvas) {
    if (size.x <= 0.0 || size.y <= 0.0) {
      return;
    }

    final cameraChanged =
        _cachedCameraBlend == null ||
        (projection.cameraBlend - _cachedCameraBlend!).abs() > 1e-4;

    if (_cachedPicture == null || _cachedSize != size || cameraChanged) {
      projection.updateViewport(size);
      _rebuildPictureCache();
    }

    final picture = _cachedPicture;
    if (picture != null) {
      canvas.drawPicture(picture);
    }
  }

  void _rebuildPictureCache() {
    _cachedPicture?.dispose();

    final recorder = ui.PictureRecorder();
    final bounds = ui.Rect.fromLTWH(0.0, 0.0, size.x, size.y);
    final canvas = ui.Canvas(recorder, bounds);

    // Layer (a): Gradient sky, skyline/mountains, glowing light towers, scoreboard.
    _drawSkyAndSkylineLayer(canvas);

    // Layer (b): Tiered wrap-around grandstands with overhang shadows & pixel crowd.
    _drawGrandstandsAndCrowdLayer(canvas);

    // Layer (c): Mowed outfield grass clipped cleanly to the outfield wall.
    _drawMowedGrassLayer(canvas);

    // Layer (d): Warning track, smooth 95-ft infield dirt arc, rounded infield grass,
    //            home-plate dirt circle, shaded mound, 90-ft basepaths & chalk.
    _drawInfieldAndFieldMarkingsLayer(canvas);

    // Layer (e): Darker padded outfield wall with bold distances, foul poles & strike zone.
    _drawWallPolesAndStrikeZoneLayer(canvas);

    _cachedPicture = recorder.endRecording();
    _cachedSize = size.clone();
    _cachedCameraBlend = projection.cameraBlend;
    _cacheBuildCount++;
  }

  // ---------------------------------------------------------------------------
  // Layer (a): 32-Bit Gradient Sky, Layered Skylines, Light Towers & Scoreboard
  // ---------------------------------------------------------------------------

  void _drawSkyAndSkylineLayer(ui.Canvas canvas) {
    final w = size.x;
    final h = size.y;
    final horizonY = projection.horizonY;
    final skyBottom = horizonY + h * 0.10;

    // Rich 32-bit arcade dusk/afternoon vertical gradient sky.
    final skyRect = ui.Rect.fromLTWH(0.0, 0.0, w, skyBottom);
    canvas.drawRect(
      skyRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          const ui.Offset(0.0, 0.0),
          ui.Offset(0.0, skyBottom),
          const [
            ui.Color(0xFF0E2352),
            ui.Color(0xFF1E488F),
            ui.Color(0xFF3B7BC2),
            ui.Color(0xFF7CB4DE),
            ui.Color(0xFFE3C8A8),
          ],
          const [0.0, 0.28, 0.58, 0.84, 1.0],
        ),
    );

    // Subtle warm sun-glow behind center-left horizon.
    canvas.drawCircle(
      ui.Offset(w * 0.26, horizonY * 0.72),
      w * 0.24,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          ui.Offset(w * 0.26, horizonY * 0.72),
          w * 0.24,
          const [ui.Color(0x38FFF1C2), ui.Color(0x00FFF1C2)],
        ),
    );

    // Deep stadium base fill below the sky so no gaps appear around sidelines.
    canvas.drawRect(
      ui.Rect.fromLTWH(0.0, skyBottom - 2.0, w, h - skyBottom + 2.0),
      ui.Paint()..color = const ui.Color(0xFF15291B),
    );

    // Layered 32-bit shaded clouds.
    _drawShadedClouds(canvas, w, horizonY);

    // Theme-specific rich layered skyline backdrop.
    switch (_config.skylineTheme) {
      case SkylineTheme.downtown:
        _drawDowntownSkyline(canvas, w, horizonY);
      case SkylineTheme.warehouse:
        _drawWarehouseSkyline(canvas, w, horizonY);
      case SkylineTheme.mountains:
        _drawMountainSkyline(canvas, w, horizonY);
      case SkylineTheme.coastal:
        _drawCoastalSkyline(canvas, w, horizonY);
    }

    // Soft atmospheric horizon haze tying skyline into stadium bowl.
    canvas.drawRect(
      ui.Rect.fromLTWH(0.0, horizonY - 26.0, w, 46.0),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(0.0, horizonY - 26.0),
          ui.Offset(0.0, horizonY + 20.0),
          const [ui.Color(0x00DCE9F5), ui.Color(0x45DCE9F5), ui.Color(0x001D2A38)],
          const [0.0, 0.55, 1.0],
        ),
    );

    // Warm glowing stadium light towers flanking the outfield sky.
    _drawLightTowers(canvas, w, horizonY);

    // Center-field retro scoreboard rising behind center field.
    _drawCenterFieldScoreboard(canvas, w, horizonY);
  }

  void _drawShadedClouds(ui.Canvas canvas, double w, double horizonY) {
    final rng = math.Random(_crowdSeed ^ 0x51A7);
    final topPaint = ui.Paint()..color = const ui.Color(0xD8FFF9EE);
    final midPaint = ui.Paint()..color = const ui.Color(0xC8DCEAF6);
    final underPaint = ui.Paint()..color = const ui.Color(0x888EAAC9);

    for (var i = 0; i < 6; i++) {
      final cx = w * (0.06 + i * 0.17) + (rng.nextDouble() - 0.5) * w * 0.04;
      final cy = horizonY * (0.16 + rng.nextDouble() * 0.32);
      final cw = w * (0.08 + rng.nextDouble() * 0.055);
      final ch = math.max(10.0, horizonY * 0.075);

      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(cx, cy + ch * 0.45, cw, ch * 0.52),
          ui.Radius.circular(ch * 0.25),
        ),
        underPaint,
      );
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(cx + cw * 0.05, cy + ch * 0.22, cw * 0.88, ch * 0.55),
          ui.Radius.circular(ch * 0.28),
        ),
        midPaint,
      );
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(cx + cw * 0.20, cy, cw * 0.56, ch * 0.46),
          ui.Radius.circular(ch * 0.23),
        ),
        topPaint,
      );
    }
  }

  void _drawDowntownSkyline(ui.Canvas canvas, double w, double horizonY) {
    final rng = math.Random(_crowdSeed ^ 0xD047);
    final baseY = horizonY + 18.0;

    // Far silhouette tier (cool atmospheric slate).
    var x = -6.0;
    while (x < w + 6.0) {
      final bw = w * (0.032 + rng.nextDouble() * 0.042);
      final bh = horizonY * (0.30 + rng.nextDouble() * 0.50);
      final rect = ui.Rect.fromLTWH(x, baseY - bh, bw + 1.0, bh);
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            rect.topLeft,
            rect.bottomRight,
            const [ui.Color(0xFF56739E), ui.Color(0xFF394E72)],
          ),
      );
      if (rng.nextDouble() > 0.58) {
        canvas.drawRect(
          ui.Rect.fromLTWH(x + bw * 0.22, baseY - bh - bh * 0.14, bw * 0.56, bh * 0.14),
          ui.Paint()..color = const ui.Color(0xFF47628A),
        );
      }
      x += bw * 0.84;
    }

    // Near shaded skyscraper tier with sunlit left edge & lit window grid.
    final warmWinPaint = ui.Paint()
      ..color = const ui.Color(0xFFFFE58F)
      ..isAntiAlias = false;
    final coolWinPaint = ui.Paint()
      ..color = const ui.Color(0xFF9ED8FF)
      ..isAntiAlias = false;
    final sunEdgePaint = ui.Paint()..color = const ui.Color(0x55FFDCA8);

    x = -10.0;
    while (x < w + 10.0) {
      final bw = w * (0.036 + rng.nextDouble() * 0.048);
      final bh = horizonY * (0.24 + rng.nextDouble() * 0.46);
      final topY = baseY - bh;
      final rect = ui.Rect.fromLTWH(x, topY, bw, bh);

      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            rect.topLeft,
            rect.bottomRight,
            const [ui.Color(0xFF2D456B), ui.Color(0xFF182740)],
          ),
      );
      // Warm sunlit western edge & rooftop cornice.
      canvas.drawRect(ui.Rect.fromLTWH(x, topY, 3.0, bh), sunEdgePaint);
      canvas.drawRect(
        ui.Rect.fromLTWH(x - 1.0, topY, bw + 2.0, 3.0),
        ui.Paint()..color = const ui.Color(0xFF435F8C),
      );

      if (rng.nextDouble() > 0.70) {
        canvas.drawRect(
          ui.Rect.fromLTWH(x + bw * 0.48, topY - 16.0, 2.0, 16.0),
          ui.Paint()..color = const ui.Color(0xFF1F324F),
        );
      }

      for (var wy = topY + 7.0; wy < baseY - 22.0; wy += 7.0) {
        for (var wx = x + 6.0; wx < x + bw - 6.0; wx += 6.0) {
          final roll = rng.nextDouble();
          if (roll < 0.30) {
            canvas.drawRect(
              ui.Rect.fromLTWH(wx, wy, 3.0, 3.2),
              roll < 0.21 ? warmWinPaint : coolWinPaint,
            );
          }
        }
      }
      x += bw + w * (0.005 + rng.nextDouble() * 0.015);
    }
  }

  void _drawWarehouseSkyline(ui.Canvas canvas, double w, double horizonY) {
    final baseY = horizonY + 18.0;

    // Distant industrial skyline silhouette.
    canvas.drawRect(
      ui.Rect.fromLTWH(0.0, baseY - horizonY * 0.26, w, horizonY * 0.26),
      ui.Paint()..color = const ui.Color(0xFF3E3545),
    );

    // Right-field iconic brick warehouse with gradient shading & mortar courses.
    final whRect = ui.Rect.fromLTWH(
      w * 0.56,
      baseY - horizonY * 0.52,
      w * 0.41,
      horizonY * 0.52,
    );
    canvas.drawRect(
      whRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          whRect.topLeft,
          whRect.bottomRight,
          const [ui.Color(0xFF944435), ui.Color(0xFF5D241C)],
        ),
    );
    // Roof cornice & subtle brick horizontal bands.
    canvas.drawRect(
      ui.Rect.fromLTWH(whRect.left - 3.0, whRect.top, whRect.width + 6.0, 5.0),
      ui.Paint()..color = const ui.Color(0xFF3B1A15),
    );
    final mortarPaint = ui.Paint()..color = const ui.Color(0x28000000);
    for (var y = whRect.top + 8.0; y < baseY - 12.0; y += 6.0) {
      canvas.drawRect(ui.Rect.fromLTWH(whRect.left, y, whRect.width, 1.0), mortarPaint);
    }
    // Warm lit arched warehouse windows.
    final sillPaint = ui.Paint()..color = const ui.Color(0xFF3A1A14);
    final winPaint = ui.Paint()..color = const ui.Color(0xFFFFE29A);
    for (var wy = whRect.top + 13.0; wy < baseY - 22.0; wy += 13.0) {
      for (var wx = whRect.left + 14.0; wx < whRect.right - 14.0; wx += 16.0) {
        canvas.drawRRect(
          ui.RRect.fromRectAndCorners(
            ui.Rect.fromLTWH(wx, wy, 7.5, 8.5),
            topLeft: const ui.Radius.circular(3.5),
            topRight: const ui.Radius.circular(3.5),
          ),
          winPaint,
        );
        canvas.drawRect(ui.Rect.fromLTWH(wx - 1.0, wy + 8.5, 9.5, 1.5), sillPaint);
      }
    }

    // Left-field factory & smokestacks.
    final leftFactory = ui.Rect.fromLTWH(
      w * 0.05,
      baseY - horizonY * 0.36,
      w * 0.28,
      horizonY * 0.36,
    );
    canvas.drawRect(
      leftFactory,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          leftFactory.topLeft,
          leftFactory.bottomRight,
          const [ui.Color(0xFF7D382E), ui.Color(0xFF4A1E18)],
        ),
    );
    for (final sx in [0.12, 0.19]) {
      canvas.drawRect(
        ui.Rect.fromLTWH(w * sx, baseY - horizonY * 0.66, 10.0, horizonY * 0.36),
        ui.Paint()..color = const ui.Color(0xFF4A231E),
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(w * sx - 1.5, baseY - horizonY * 0.66, 13.0, 3.0),
        ui.Paint()..color = const ui.Color(0xFF2E1512),
      );
    }
  }

  /// Layered, textured organic mountain ranges with sunlit & shaded ridgelines,
  /// contoured snowfields, and a conifer treeline along the foothills (no flat triangles).
  void _drawMountainSkyline(ui.Canvas canvas, double w, double horizonY) {
    final baseY = horizonY + 22.0;

    // Helper for organic multi-vertex mountain ridge paths.
    ui.Path buildRidgePath(List<(double, double)> pts) {
      final path = ui.Path()..moveTo(-4.0, baseY);
      for (final (fx, fh) in pts) {
        path.lineTo(w * fx, baseY - horizonY * fh);
      }
      path
        ..lineTo(w + 4.0, baseY)
        ..close();
      return path;
    }

    // 1. Far alpine range (cool atmospheric gradient).
    const farRidge = [
      (0.00, 0.34),
      (0.06, 0.50),
      (0.11, 0.44),
      (0.18, 0.68),
      (0.23, 0.76),
      (0.28, 0.62),
      (0.34, 0.50),
      (0.41, 0.57),
      (0.49, 0.72),
      (0.55, 0.80),
      (0.61, 0.66),
      (0.69, 0.55),
      (0.76, 0.68),
      (0.84, 0.75),
      (0.91, 0.58),
      (0.96, 0.62),
      (1.00, 0.44),
    ];
    final farPath = buildRidgePath(farRidge);
    canvas.drawPath(
      farPath,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(0.0, baseY - horizonY * 0.82),
          ui.Offset(0.0, baseY),
          const [ui.Color(0xFF6B84B0), ui.Color(0xFF3E5278)],
        ),
    );

    // Sunlit western ridge facets & contoured snowfields on high peaks.
    for (var i = 1; i < farRidge.length - 1; i++) {
      final (prevX, prevH) = farRidge[i - 1];
      final (px, ph) = farRidge[i];
      final (nextX, nextH) = farRidge[i + 1];
      if (ph > prevH && ph >= nextH && ph >= 0.64) {
        final peakPt = ui.Offset(w * px, baseY - horizonY * ph);
        // Warm sunlit left ridge face.
        final litFace = ui.Path()
          ..moveTo(peakPt.dx, peakPt.dy)
          ..lineTo(w * prevX, baseY - horizonY * prevH)
          ..lineTo(w * (px - 0.015), baseY - horizonY * (ph * 0.45))
          ..close();
        canvas.drawPath(litFace, ui.Paint()..color = const ui.Color(0x45FFE7C4));

        // Contoured alpine snow shelf along the summit crest.
        final snow = ui.Path()
          ..moveTo(peakPt.dx, peakPt.dy)
          ..lineTo(w * (px - 0.028), peakPt.dy + horizonY * 0.10)
          ..lineTo(w * (px - 0.010), peakPt.dy + horizonY * 0.08)
          ..lineTo(w * (px + 0.008), peakPt.dy + horizonY * 0.13)
          ..lineTo(w * (px + 0.026), peakPt.dy + horizonY * 0.09)
          ..close();
        canvas.drawPath(snow, ui.Paint()..color = const ui.Color(0xDCEFF6FF));
      }
    }

    // 2. Mid-ground rocky ridge (deeper slate-indigo with sunlit crests).
    const midRidge = [
      (0.00, 0.28),
      (0.09, 0.42),
      (0.16, 0.36),
      (0.25, 0.52),
      (0.32, 0.46),
      (0.40, 0.35),
      (0.48, 0.45),
      (0.57, 0.50),
      (0.66, 0.55),
      (0.73, 0.44),
      (0.82, 0.49),
      (0.90, 0.40),
      (1.00, 0.32),
    ];
    canvas.drawPath(
      buildRidgePath(midRidge),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(0.0, baseY - horizonY * 0.56),
          ui.Offset(0.0, baseY),
          const [ui.Color(0xFF3A5273), ui.Color(0xFF1F3047)],
        ),
    );

    // 3. Foreground pine-forested foothills silhouette.
    final rng = math.Random(_crowdSeed ^ 0x72EE);
    final treePaint = ui.Paint()..color = const ui.Color(0xFF1A342B);
    final treePath = ui.Path()..moveTo(0.0, baseY);
    for (var x = 0.0; x <= w; x += 9.0) {
      final hill = math.sin((x / w) * math.pi * 3.2) * horizonY * 0.05;
      final treeH = horizonY * (0.14 + rng.nextDouble() * 0.07) + hill;
      treePath.lineTo(x, baseY - treeH);
      treePath.lineTo(x + 4.5, baseY - treeH + 5.0);
    }
    treePath
      ..lineTo(w, baseY)
      ..close();
    canvas.drawPath(treePath, treePaint);
  }

  void _drawCoastalSkyline(ui.Canvas canvas, double w, double horizonY) {
    final baseY = horizonY + 18.0;

    // Distant coastal headlands across the bay.
    final headland = ui.Path()
      ..moveTo(0.0, horizonY - 4.0)
      ..quadraticBezierTo(w * 0.14, horizonY - horizonY * 0.24, w * 0.30, horizonY - 8.0)
      ..quadraticBezierTo(w * 0.44, horizonY - horizonY * 0.16, w * 0.58, horizonY - 5.0)
      ..lineTo(w, horizonY - 5.0)
      ..lineTo(w, baseY)
      ..lineTo(0.0, baseY)
      ..close();
    canvas.drawPath(headland, ui.Paint()..color = const ui.Color(0xFF3E5E7C));

    // Shaded sunlit bay water band.
    final bayRect = ui.Rect.fromLTWH(0.0, horizonY - 12.0, w, 32.0);
    canvas.drawRect(
      bayRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          bayRect.topCenter,
          bayRect.bottomCenter,
          const [ui.Color(0xFF2872A8), ui.Color(0xFF144269)],
        ),
    );

    final shimmerPaint = ui.Paint()..color = const ui.Color(0xAA9CE2FF);
    for (var sx = 10.0; sx < w - 12.0; sx += 22.0) {
      canvas.drawRect(ui.Rect.fromLTWH(sx, horizonY - 6.0, 11.0, 1.8), shimmerPaint);
      canvas.drawRect(ui.Rect.fromLTWH(sx + 8.0, horizonY - 1.0, 7.0, 1.4), shimmerPaint);
    }

    // Suspension bridge towers, main cables & vertical suspenders.
    final towerPaint = ui.Paint()..color = const ui.Color(0xFFC23F2B);
    final towerShade = ui.Paint()..color = const ui.Color(0xFF8C2719);
    final t1x = w * 0.67;
    final t2x = w * 0.87;
    final towerTop = horizonY - horizonY * 0.54;
    for (final tx in [t1x, t2x]) {
      canvas.drawRect(ui.Rect.fromLTWH(tx - 4.5, towerTop, 9.0, baseY - towerTop), towerPaint);
      canvas.drawRect(ui.Rect.fromLTWH(tx + 1.0, towerTop, 3.5, baseY - towerTop), towerShade);
      // Cross braces.
      canvas.drawRect(ui.Rect.fromLTWH(tx - 6.0, towerTop + 10.0, 12.0, 2.5), towerShade);
      canvas.drawRect(ui.Rect.fromLTWH(tx - 6.0, towerTop + 24.0, 12.0, 2.5), towerShade);
    }

    final cablePaint = ui.Paint()
      ..color = const ui.Color(0xFFC84530)
      ..strokeWidth = 2.4
      ..style = ui.PaintingStyle.stroke;
    final cable = ui.Path()
      ..moveTo(w * 0.54, horizonY - 6.0)
      ..quadraticBezierTo(t1x - (t1x - w * 0.54) * 0.3, horizonY - 12.0, t1x, towerTop + 4.0)
      ..quadraticBezierTo((t1x + t2x) * 0.5, horizonY - 10.0, t2x, towerTop + 4.0)
      ..quadraticBezierTo(w * 0.94, horizonY - 12.0, w, horizonY - 6.0);
    canvas.drawPath(cable, cablePaint);
  }

  void _drawLightTowers(ui.Canvas canvas, double w, double horizonY) {
    final polePaint = ui.Paint()..color = const ui.Color(0xFF2D3847);
    final poleHighlight = ui.Paint()..color = const ui.Color(0xFF56667D);
    final bankPaint = ui.Paint()..color = const ui.Color(0xFF171E29);
    final bulbPaint = ui.Paint()..color = const ui.Color(0xFFFFFAE0);

    for (final fx in [0.14, 0.32, 0.68, 0.86]) {
      final lx = w * fx;
      final topY = horizonY * 0.20;
      final bankW = math.max(22.0, w * 0.026);
      final bankH = math.max(14.0, horizonY * 0.12);
      final center = ui.Offset(lx, topY + bankH * 0.5);

      // Warm stadium light-tower atmospheric bloom.
      final glowRadius = math.max(42.0, bankW * 2.8);
      canvas.drawCircle(
        center,
        glowRadius,
        ui.Paint()
          ..shader = ui.Gradient.radial(
            center,
            glowRadius,
            const [
              ui.Color(0x70FFF6C8),
              ui.Color(0x28FFE49A),
              ui.Color(0x00FFE49A),
            ],
            const [0.0, 0.42, 1.0],
          ),
      );

      // Tapered steel stanchion & crossbeam.
      canvas.drawRect(
        ui.Rect.fromLTWH(lx - 2.5, topY + bankH, 5.0, horizonY - topY),
        polePaint,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(lx - 2.5, topY + bankH, 1.5, horizonY - topY),
        poleHighlight,
      );

      // Light bank frame.
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(lx - bankW * 0.5, topY, bankW, bankH),
          const ui.Radius.circular(2.0),
        ),
        bankPaint,
      );

      // Glowing 3x5 bulb array.
      for (var row = 0; row < 3; row++) {
        for (var col = 0; col < 5; col++) {
          final bx = lx - bankW * 0.42 + col * (bankW * 0.20);
          final by = topY + 2.2 + row * (bankH * 0.30);
          canvas.drawRect(ui.Rect.fromLTWH(bx, by, 3.0, 2.5), bulbPaint);
        }
      }
    }
  }

  void _drawCenterFieldScoreboard(ui.Canvas canvas, double w, double horizonY) {
    final boardW = math.min(w * 0.25, 290.0);
    final boardH = math.max(54.0, horizonY * 0.42);
    final left = (w - boardW) * 0.5;
    final bottom = horizonY + 8.0;
    final top = bottom - boardH;

    final framePaint = ui.Paint()..color = const ui.Color(0xFF16202C);
    final borderPaint = ui.Paint()
      ..color = const ui.Color(0xFF9FB4CC)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.0;

    // Support pillars.
    canvas.drawRect(
      ui.Rect.fromLTWH(left + boardW * 0.14, bottom, 7.0, 28.0),
      framePaint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(left + boardW * 0.86 - 7.0, bottom, 7.0, 28.0),
      framePaint,
    );

    // Main cabinet with subtle vertical gradient & bezel.
    final rect = ui.Rect.fromLTWH(left, top, boardW, boardH);
    canvas.drawRect(
      rect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const [ui.Color(0xFF233245), ui.Color(0xFF121B26)],
        ),
    );
    canvas.drawRect(rect, borderPaint);

    // Header banner strip.
    final headerH = boardH * 0.25;
    canvas.drawRect(
      ui.Rect.fromLTWH(left + 3.0, top + 3.0, boardW - 6.0, headerH),
      ui.Paint()..color = const ui.Color(0xFF1B5937),
    );

    // Dark LED display area.
    final displayTop = top + headerH + 6.0;
    final displayH = boardH - headerH - 10.0;
    canvas.drawRect(
      ui.Rect.fromLTWH(left + 5.0, displayTop, boardW - 10.0, displayH),
      ui.Paint()..color = const ui.Color(0xFF0B1119),
    );

    final amberLed = ui.Paint()..color = const ui.Color(0xFFFFC94A);
    final greenLed = ui.Paint()..color = const ui.Color(0xFF59E07A);
    final redLed = ui.Paint()..color = const ui.Color(0xFFFF5A4E);

    const cols = 9;
    final cellW = (boardW - 24.0) / cols;
    for (var c = 0; c < cols; c++) {
      final cx = left + 12.0 + c * cellW;
      canvas.drawRect(
        ui.Rect.fromLTWH(cx, displayTop + displayH * 0.16, cellW * 0.55, 3.0),
        greenLed,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(cx, displayTop + displayH * 0.46, cellW * 0.55, 3.0),
        amberLed,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(cx, displayTop + displayH * 0.72, cellW * 0.55, 3.0),
        amberLed,
      );
    }

    for (var i = 0; i < 3; i++) {
      canvas.drawRect(
        ui.Rect.fromLTWH(left + boardW - 26.0 + i * 7.0, top + headerH * 0.4, 4.0, 4.0),
        i == 0 ? greenLed : (i == 1 ? amberLed : redLed),
      );
    }

    final titlePainter = TextPainter(
      text: TextSpan(
        text: _config.name.toUpperCase(),
        style: TextStyle(
          color: const ui.Color(0xFFFFF4C2),
          fontSize: math.max(7.5, headerH * 0.62),
          fontWeight: FontWeight.w900,
          letterSpacing: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: boardW - 38.0);
    titlePainter.paint(
      canvas,
      ui.Offset(left + 8.0, top + 3.0 + (headerH - titlePainter.height) * 0.5),
    );
  }

  // ---------------------------------------------------------------------------
  // Layer (b): Tiered Grandstand Seating with Depth Shadows & Seeded Crowd
  // ---------------------------------------------------------------------------

  void _drawGrandstandsAndCrowdLayer(ui.Canvas canvas) {
    const startAngle = -68.0;
    const endAngle = 68.0;
    const segments = 52;

    final wallH = _config.wallHeight;

    ui.Offset standPoint(double angleDeg, double extraDist, double z) {
      final baseDist = _config.fenceDistanceAtAngle(angleDeg);
      final dist = baseDist + extraDist;
      final rad = angleDeg * math.pi / 180.0;
      return projection.projectOffset(dist * math.sin(rad), dist * math.cos(rad), z);
    }

    // Upper deck tier (shaded top-to-bottom).
    _drawGrandstandTier(
      canvas: canvas,
      startAngle: startAngle,
      endAngle: endAngle,
      segments: segments,
      frontDistOffset: 38.0,
      backDistOffset: 76.0,
      frontZ: wallH + 26.0,
      backZ: wallH + 56.0,
      topColor: const ui.Color(0xFF202B3D),
      bottomColor: const ui.Color(0xFF334359),
      fasciaColor: const ui.Color(0xFF9FB0C4),
      standPoint: standPoint,
    );

    // Deep cast overhang shadow under upper deck onto the lower concourse!
    _drawGrandstandTier(
      canvas: canvas,
      startAngle: startAngle,
      endAngle: endAngle,
      segments: segments,
      frontDistOffset: 24.0,
      backDistOffset: 38.0,
      frontZ: wallH + 17.0,
      backZ: wallH + 26.0,
      topColor: const ui.Color(0xFF0E141F),
      bottomColor: const ui.Color(0xFF1A2433),
      fasciaColor: const ui.Color(0xFF253245),
      standPoint: standPoint,
      drawAisles: false,
    );

    // Lower deck seating bowl.
    _drawGrandstandTier(
      canvas: canvas,
      startAngle: startAngle,
      endAngle: endAngle,
      segments: segments,
      frontDistOffset: 5.0,
      backDistOffset: 34.0,
      frontZ: math.max(0.0, wallH - 2.0),
      backZ: wallH + 21.0,
      topColor: const ui.Color(0xFF263447),
      bottomColor: const ui.Color(0xFF3D4F69),
      fasciaColor: const ui.Color(0xFFB3C0CF),
      standPoint: standPoint,
    );

    // Deterministic seeded pixel crowd dots across both decks.
    final rng = math.Random(_crowdSeed);
    const crowdPalette = [
      ui.Color(0xFFE63946),
      ui.Color(0xFF2B6CB0),
      ui.Color(0xFFF4D35E),
      ui.Color(0xFFF7F7F2),
      ui.Color(0xFF4ECDC4),
      ui.Color(0xFFE09F67),
      ui.Color(0xFF9B5DE5),
      ui.Color(0xFFFF9F1C),
    ];
    final dotPaint = ui.Paint()..isAntiAlias = false;

    void populateTierCrowd({
      required int rows,
      required double frontOffset,
      required double backOffset,
      required double frontZ,
      required double backZ,
      required double fillDensity,
    }) {
      for (var r = 0; r < rows; r++) {
        final t = (r + 0.5) / rows;
        final extraDist = frontOffset + (backOffset - frontOffset) * t;
        final z = frontZ + (backZ - frontZ) * t;

        const seatStepDeg = 1.5;
        for (var a = startAngle + 1.0; a <= endAngle - 1.0; a += seatStepDeg) {
          if (((a + 90.0) % 14.0) < 1.3) {
            continue;
          }
          if (rng.nextDouble() > fillDensity) {
            continue;
          }

          final jitterAngle = a + (rng.nextDouble() - 0.5) * 0.65;
          final baseDist = _config.fenceDistanceAtAngle(jitterAngle);
          final dist = baseDist + extraDist;
          final rad = jitterAngle * math.pi / 180.0;
          final worldX = dist * math.sin(rad);
          final worldY = dist * math.cos(rad);
          final pos = projection.projectOffset(worldX, worldY, z);

          final dotSize = (projection.scaleAt(worldY) * 1.45).clamp(1.8, 4.0);
          dotPaint.color = crowdPalette[rng.nextInt(crowdPalette.length)];
          canvas.drawRect(
            ui.Rect.fromLTWH(pos.dx - dotSize * 0.5, pos.dy - dotSize * 0.5, dotSize, dotSize),
            dotPaint,
          );
        }
      }
    }

    populateTierCrowd(
      rows: 5,
      frontOffset: 40.0,
      backOffset: 72.0,
      frontZ: wallH + 28.0,
      backZ: wallH + 52.0,
      fillDensity: 0.78,
    );
    populateTierCrowd(
      rows: 7,
      frontOffset: 7.0,
      backOffset: 30.0,
      frontZ: wallH + 0.5,
      backZ: wallH + 18.0,
      fillDensity: 0.90,
    );
  }

  void _drawGrandstandTier({
    required ui.Canvas canvas,
    required double startAngle,
    required double endAngle,
    required int segments,
    required double frontDistOffset,
    required double backDistOffset,
    required double frontZ,
    required double backZ,
    required ui.Color topColor,
    required ui.Color bottomColor,
    required ui.Color fasciaColor,
    required ui.Offset Function(double angleDeg, double extraDist, double z)
        standPoint,
    bool drawAisles = true,
  }) {
    final path = ui.Path();
    final step = (endAngle - startAngle) / segments;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;

    for (var i = 0; i <= segments; i++) {
      final a = startAngle + step * i;
      final pt = standPoint(a, backDistOffset, backZ);
      minY = math.min(minY, pt.dy);
      maxY = math.max(maxY, pt.dy);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    for (var i = segments; i >= 0; i--) {
      final a = startAngle + step * i;
      final pt = standPoint(a, frontDistOffset, frontZ);
      minY = math.min(minY, pt.dy);
      maxY = math.max(maxY, pt.dy);
      path.lineTo(pt.dx, pt.dy);
    }
    path.close();

    canvas.drawPath(
      path,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(0.0, minY),
          ui.Offset(0.0, maxY),
          [topColor, bottomColor],
        ),
    );

    // Subtle horizontal tier seating row lines for 32-bit depth.
    if (drawAisles) {
      final rowPaint = ui.Paint()
        ..color = const ui.Color(0x28000000)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.0;
      for (var r = 1; r <= 4; r++) {
        final t = r / 5.0;
        final d = frontDistOffset + (backDistOffset - frontDistOffset) * t;
        final z = frontZ + (backZ - frontZ) * t;
        final rowPath = ui.Path();
        for (var i = 0; i <= segments; i++) {
          final pt = standPoint(startAngle + step * i, d, z);
          if (i == 0) {
            rowPath.moveTo(pt.dx, pt.dy);
          } else {
            rowPath.lineTo(pt.dx, pt.dy);
          }
        }
        canvas.drawPath(rowPath, rowPaint);
      }
    }

    // Concrete fascia lip along front edge.
    final fasciaPath = ui.Path();
    for (var i = 0; i <= segments; i++) {
      final pt = standPoint(startAngle + step * i, frontDistOffset, frontZ);
      if (i == 0) {
        fasciaPath.moveTo(pt.dx, pt.dy);
      } else {
        fasciaPath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      fasciaPath,
      ui.Paint()
        ..color = fasciaColor
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    if (drawAisles) {
      final aislePaint = ui.Paint()
        ..color = const ui.Color(0x55B9C5D6)
        ..strokeWidth = 1.3;
      for (var a = startAngle + 6.0; a < endAngle; a += 14.0) {
        final frontPt = standPoint(a, frontDistOffset, frontZ);
        final backPt = standPoint(a, backDistOffset, backZ);
        canvas.drawLine(frontPt, backPt, aislePaint);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Layer (c): Mowed Grass Clipped to the Outfield Wall
  // ---------------------------------------------------------------------------

  void _drawMowedGrassLayer(ui.Canvas canvas) {
    final fieldClip = _buildFieldBoundaryPath();

    canvas.save();
    canvas.clipPath(fieldClip);

    // Base primary turf fill.
    final primaryPaint = ui.Paint()..color = ui.Color(_config.turfPrimaryHex);
    canvas.drawPath(fieldClip, primaryPaint);

    // Alternating secondary turf mow pattern projected in 3D world feet.
    final secondaryPaint = ui.Paint()
      ..color = ui.Color(_config.turfSecondaryHex);

    switch (_config.mowPattern) {
      case MowPattern.verticalStripes:
        _drawVerticalStripeMow(canvas, secondaryPaint);
      case MowPattern.checkerboard:
        _drawCheckerboardMow(canvas, secondaryPaint);
      case MowPattern.radial:
        _drawRadialMow(canvas, secondaryPaint);
      case MowPattern.diamond:
        _drawDiamondMow(canvas, secondaryPaint);
    }

    canvas.restore();
  }

  /// Builds the exact projected polygon of the playing field clipped cleanly
  /// along the outfield wall arc (`-45°`..`+45°`) and side foul aprons.
  ui.Path _buildFieldBoundaryPath() {
    final path = ui.Path();
    final nearY = projection.cameraY + projection.minDepth + 1.5;

    final nearLeft = projection.projectOffset(-110.0, nearY, 0.0);
    final nearRight = projection.projectOffset(110.0, nearY, 0.0);
    final sideLeft = _foulApronPoint(-58.0);
    final sideRight = _foulApronPoint(58.0);

    path
      ..moveTo(nearLeft.dx, nearLeft.dy)
      ..lineTo(sideLeft.dx, sideLeft.dy);

    const segments = 64;
    for (var i = 0; i <= segments; i++) {
      final angle = -45.0 + 90.0 * (i / segments);
      final pt = projection.projectVec3Offset(_config.fencePointAtAngle(angle));
      path.lineTo(pt.dx, pt.dy);
    }

    path
      ..lineTo(sideRight.dx, sideRight.dy)
      ..lineTo(nearRight.dx, nearRight.dy)
      ..close();

    return path;
  }

  ui.Offset _foulApronPoint(double angleDeg) {
    final dist = _config.fenceDistanceAtAngle(angleDeg);
    final rad = angleDeg * math.pi / 180.0;
    return projection.projectOffset(dist * math.sin(rad), dist * math.cos(rad), 0.0);
  }

  void _drawVerticalStripeMow(ui.Canvas canvas, ui.Paint stripePaint) {
    const stripeWidthFt = 18.0;
    const minX = -360.0;
    const maxX = 360.0;
    final nearY = projection.cameraY + projection.minDepth + 1.5;
    final farY = math.max(
          _config.centerFieldDistance,
          math.max(_config.leftFieldDistance, _config.rightFieldDistance),
        ) +
        40.0;

    var index = 0;
    for (var x = minX; x < maxX; x += stripeWidthFt, index++) {
      if (index.isOdd) {
        continue;
      }
      final xNext = x + stripeWidthFt;
      final p0 = projection.projectOffset(x, nearY, 0.0);
      final p1 = projection.projectOffset(xNext, nearY, 0.0);
      final p2 = projection.projectOffset(xNext, farY, 0.0);
      final p3 = projection.projectOffset(x, farY, 0.0);
      final quad = ui.Path()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..close();
      canvas.drawPath(quad, stripePaint);
    }
  }

  void _drawCheckerboardMow(ui.Canvas canvas, ui.Paint stripePaint) {
    const cellFt = 22.0;
    final nearY = projection.cameraY + projection.minDepth + 2.0;
    final maxY = _config.centerFieldDistance + 30.0;

    var row = 0;
    for (var y = nearY; y < maxY; y += cellFt, row++) {
      var col = 0;
      for (var x = -330.0; x < 330.0; x += cellFt, col++) {
        if ((row + col).isOdd) {
          continue;
        }
        final p0 = projection.projectOffset(x, y, 0.0);
        final p1 = projection.projectOffset(x + cellFt, y, 0.0);
        final p2 = projection.projectOffset(x + cellFt, y + cellFt, 0.0);
        final p3 = projection.projectOffset(x, y + cellFt, 0.0);
        final quad = ui.Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p1.dx, p1.dy)
          ..lineTo(p2.dx, p2.dy)
          ..lineTo(p3.dx, p3.dy)
          ..close();
        canvas.drawPath(quad, stripePaint);
      }
    }
  }

  void _drawRadialMow(ui.Canvas canvas, ui.Paint stripePaint) {
    const wedgeDeg = 7.5;
    final origin = projection.projectOffset(0.0, 0.0, 0.0);
    final farDist = _config.centerFieldDistance + 50.0;

    var idx = 0;
    for (var a = -52.5; a < 52.5; a += wedgeDeg, idx++) {
      if (idx.isOdd) {
        continue;
      }
      final r0 = a * math.pi / 180.0;
      final r1 = (a + wedgeDeg) * math.pi / 180.0;
      final p0 = projection.projectOffset(farDist * math.sin(r0), farDist * math.cos(r0), 0.0);
      final p1 = projection.projectOffset(farDist * math.sin(r1), farDist * math.cos(r1), 0.0);
      final wedge = ui.Path()
        ..moveTo(origin.dx, origin.dy)
        ..lineTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..close();
      canvas.drawPath(wedge, stripePaint);
    }
  }

  void _drawDiamondMow(ui.Canvas canvas, ui.Paint stripePaint) {
    const bandFt = 22.0;
    const minU = -420.0;
    const maxU = 420.0;
    const spanV = 520.0;

    var idx = 0;
    for (var u = minU; u < maxU; u += bandFt, idx++) {
      if (idx.isOdd) {
        continue;
      }
      ui.Offset uvToScreen(double uVal, double vVal) {
        final wx = (uVal + vVal) / math.sqrt2;
        final wy = (vVal - uVal) / math.sqrt2;
        return projection.projectOffset(wx, wy, 0.0);
      }

      final p0 = uvToScreen(u, -25.0);
      final p1 = uvToScreen(u + bandFt, -25.0);
      final p2 = uvToScreen(u + bandFt, spanV);
      final p3 = uvToScreen(u, spanV);
      final quad = ui.Path()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..close();
      canvas.drawPath(quad, stripePaint);
    }
  }

  // ---------------------------------------------------------------------------
  // Layer (d): Warning Track, Smooth 95-ft Infield Dirt Arc, Mound & Chalk
  // ---------------------------------------------------------------------------

  void _drawInfieldAndFieldMarkingsLayer(ui.Canvas canvas) {
    _drawWarningTrack(canvas);
    _drawSmoothInfieldDirtAndGrass(canvas);
    _drawPitchersMound(canvas);
    _drawFoulLinesAndBoxes(canvas);
    _drawBasesAndHomePlate(canvas);
  }

  void _drawWarningTrack(ui.Canvas canvas) {
    final trackWidth = _config.warningTrackWidth;
    if (trackWidth <= 0.0) {
      return;
    }

    const segments = 64;
    final path = ui.Path();
    for (var i = 0; i <= segments; i++) {
      final angle = -45.0 + 90.0 * (i / segments);
      final pt = projection.projectVec3Offset(_config.fencePointAtAngle(angle));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    for (var i = segments; i >= 0; i--) {
      final angle = -45.0 + 90.0 * (i / segments);
      final dist = math.max(10.0, _config.fenceDistanceAtAngle(angle) - trackWidth);
      final rad = angle * math.pi / 180.0;
      final pt = projection.projectOffset(dist * math.sin(rad), dist * math.cos(rad), 0.0);
      path.lineTo(pt.dx, pt.dy);
    }
    path.close();

    canvas.drawPath(path, ui.Paint()..color = ui.Color(_config.warningTrackHex));
  }

  /// Renders authentic smooth MLB infield dirt geometry:
  /// - Smooth 95-ft radius circular dirt arc centered on the pitcher's mound `(0, 60.5)`,
  ///   meeting the 1B and 3B foul lines cleanly with zero jagged wings.
  /// - Circular 13-ft radius dirt cutout around home plate `(0, 0)`.
  /// - Crisp 90-ft basepath lanes (`Home -> 1B -> 2B -> 3B -> Home`).
  /// - Smooth rounded-corner infield grass diamond inset cleanly inside the basepaths.
  void _drawSmoothInfieldDirtAndGrass(ui.Canvas canvas) {
    final baseDirtColor = ui.Color(_config.infieldDirtHex);
    final darkerDirtColor = _shiftColorBrightness(baseDirtColor, -0.07);
    final dirtLipPaint = ui.Paint()
      ..color = const ui.Color(0x454E2D12)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.0;

    const moundY = AtBatController.moundY; // 60.5 ft
    const arcRadius = 95.0; // Standard MLB 95-ft infield grass arc
    const arcSteps = 64;
    // Exact intersection angle of r=95ft around (0, 60.5) with 45° foul lines is ±71.8°.
    const foulIntersectDeg = 71.8;

    // 1. Build smooth outer infield dirt skin bounded cleanly by the 95-ft mound arc
    //    and subtle 3.5-ft foul-side baseline aprons down to home plate.
    final outerDirtPath = ui.Path();
    final homeBack = projection.projectOffset(0.0, -5.0, 0.0);
    outerDirtPath.moveTo(homeBack.dx, homeBack.dy);

    // 3B apron leading smoothly into the -71.8° arc start.
    const leftEdgeDeg = -foulIntersectDeg - 2.2;
    const rightEdgeDeg = foulIntersectDeg + 2.2;
    for (var i = 0; i <= arcSteps; i++) {
      final deg = leftEdgeDeg + (rightEdgeDeg - leftEdgeDeg) * (i / arcSteps);
      final rad = deg * math.pi / 180.0;
      final wx = arcRadius * math.sin(rad);
      final wy = moundY + arcRadius * math.cos(rad);
      final pt = projection.projectOffset(wx, wy, 0.0);
      outerDirtPath.lineTo(pt.dx, pt.dy);
    }
    outerDirtPath.close();

    final topArcScreen = projection.projectOffset(0.0, moundY + arcRadius, 0.0);
    final homeScreen = projection.projectOffset(0.0, 0.0, 0.0);
    canvas.drawPath(
      outerDirtPath,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          topArcScreen,
          homeScreen,
          [darkerDirtColor, baseDirtColor],
        ),
    );
    canvas.drawPath(outerDirtPath, dirtLipPaint);

    // 2. Smooth 13-ft radius circular dirt cutout around Home Plate (0, 0).
    final homeCircle = _projectedCirclePath(0.0, 0.0, 13.0, segments: 40);
    canvas.drawPath(homeCircle, ui.Paint()..color = baseDirtColor);
    canvas.drawPath(homeCircle, dirtLipPaint);
    // Darker worn clay inside the batter's box & catcher zone.
    canvas.drawPath(
      _projectedCirclePath(0.0, 0.5, 7.8, segments: 28),
      ui.Paint()..color = const ui.Color(0x2E5C3516),
    );

    // 3. Smooth rounded-corner inner infield grass diamond inset cleanly inside the
    //    90-ft basepaths (curves smoothly around Home, 1B, 2B, and 3B cutouts!).
    final infieldGrassPath = _buildRoundedInfieldGrassPath();
    canvas.save();
    canvas.clipPath(infieldGrassPath);

    final grassPrimary = ui.Color(_config.turfPrimaryHex);
    final grassSecondary = ui.Color(_config.turfSecondaryHex);
    canvas.drawPath(infieldGrassPath, ui.Paint()..color = grassPrimary);

    // Subtle crisp infield mowed stripes inside the diamond.
    final infieldStripePaint = ui.Paint()..color = grassSecondary;
    const stripeFt = 12.0;
    for (var x = -66.0, idx = 0; x < 66.0; x += stripeFt, idx++) {
      if (idx.isOdd) {
        continue;
      }
      _drawWorldQuad(
        canvas,
        Vec3(x, 8.0, 0.0),
        Vec3(x + stripeFt, 8.0, 0.0),
        Vec3(x + stripeFt, 124.0, 0.0),
        Vec3(x, 124.0, 0.0),
        infieldStripePaint,
      );
    }
    canvas.restore();

    // Subtle crisp dark edge around the infield grass cutout lip.
    canvas.drawPath(
      infieldGrassPath,
      ui.Paint()
        ..color = const ui.Color(0x552E4A1E)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // 4. Subtle compacted clay runner tracks along the exact 90-ft basepaths.
    final lanePaint = ui.Paint()
      ..color = const ui.Color(0x285B3414)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, projection.scaleAt(60.0) * 1.15)
      ..strokeCap = ui.StrokeCap.round;
    const baseDist = 90.0 / math.sqrt2; // 63.6396 ft
    final pHome = projection.projectOffset(0.0, 0.0, 0.0);
    final p1B = projection.projectOffset(baseDist, baseDist, 0.0);
    final p2B = projection.projectOffset(0.0, baseDist * 2.0, 0.0);
    final p3B = projection.projectOffset(-baseDist, baseDist, 0.0);
    canvas.drawLine(pHome, p1B, lanePaint);
    canvas.drawLine(p1B, p2B, lanePaint);
    canvas.drawLine(p2B, p3B, lanePaint);
    canvas.drawLine(p3B, pHome, lanePaint);
  }

  /// Builds a smooth rounded-corner diamond path in world feet `(u, v)` rotated 45°
  /// so the infield grass curves cleanly around Home (13ft cutout), 1B, 2B, and 3B.
  ui.Path _buildRoundedInfieldGrassPath() {
    // In diamond-aligned coordinates (u along Home->1B, v along Home->3B):
    // Home = (0, 0), 1B = (90, 0), 2B = (90, 90), 3B = (0, 90).
    // Inset cleanly by 6.0 ft from each 90-ft basepath, with 11.5 ft rounded corners!
    const double minCoord = 7.5;
    const double maxCoord = 82.5;
    const double homeCutout = 16.5; // Smoothly hugs the 13-ft home plate circle
    const double baseCutout = 10.5; // Smoothly hugs 1B, 2B, 3B dirt cutouts

    ui.Offset uvToScreen(double u, double v) {
      final wx = (u - v) / math.sqrt2;
      final wy = (u + v) / math.sqrt2;
      return projection.projectOffset(wx, wy, 0.0);
    }

    final pts = <ui.Offset>[];

    void addCornerArc(
      double cx,
      double cy,
      double rx,
      double ry,
      double startAngle,
      double endAngle,
      int steps,
    ) {
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        final a = startAngle + (endAngle - startAngle) * t;
        pts.add(uvToScreen(cx + rx * math.cos(a), cy + ry * math.sin(a)));
      }
    }

    // Home corner arc: from (minCoord, homeCutout) curving to (homeCutout, minCoord).
    addCornerArc(
      homeCutout,
      homeCutout,
      homeCutout - minCoord,
      homeCutout - minCoord,
      math.pi,
      math.pi * 1.5,
      10,
    );
    // 1B corner arc: near (maxCoord, minCoord).
    addCornerArc(
      maxCoord - baseCutout,
      minCoord + baseCutout,
      baseCutout,
      baseCutout,
      -math.pi * 0.5,
      0.0,
      8,
    );
    // 2B corner arc: near (maxCoord, maxCoord).
    addCornerArc(
      maxCoord - baseCutout,
      maxCoord - baseCutout,
      baseCutout,
      baseCutout,
      0.0,
      math.pi * 0.5,
      8,
    );
    // 3B corner arc: near (minCoord, maxCoord).
    addCornerArc(
      minCoord + baseCutout,
      maxCoord - baseCutout,
      baseCutout,
      baseCutout,
      math.pi * 0.5,
      math.pi,
      8,
    );

    final path = ui.Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    path.close();
    return path;
  }

  void _drawPitchersMound(ui.Canvas canvas) {
    const moundY = AtBatController.moundY;
    final baseDirt = ui.Color(_config.infieldDirtHex);
    final moundCenter = projection.projectOffset(0.0, moundY, 0.6);
    final moundRadiusPx = math.max(8.0, projection.scaleAt(moundY) * 9.5);

    // 9-ft radius circular dirt mound with 32-bit radial dome shading.
    final moundPath = _projectedCirclePath(0.0, moundY, 9.0, segments: 32);
    canvas.drawPath(
      moundPath,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          ui.Offset(moundCenter.dx, moundCenter.dy - moundRadiusPx * 0.14),
          moundRadiusPx * 1.15,
          [
            _shiftColorBrightness(baseDirt, 0.10),
            baseDirt,
            _shiftColorBrightness(baseDirt, -0.14),
          ],
          const [0.0, 0.58, 1.0],
        ),
    );
    // Subtle dark grass-collar rim around mound perimeter.
    canvas.drawPath(
      moundPath,
      ui.Paint()
        ..color = const ui.Color(0x553B2410)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    // Darker compacted landing spot on the front slope toward home plate.
    canvas.drawPath(
      _projectedCirclePath(0.0, moundY - 3.6, 2.8, segments: 18),
      ui.Paint()..color = const ui.Color(0x38573215),
    );

    // Shaded white pitching rubber (24" x 6" = 2.0 ft x 0.5 ft at z = 0.83 ft).
    _drawWorldQuad(
      canvas,
      const Vec3(-1.05, moundY - 0.35, 0.72),
      const Vec3(1.05, moundY - 0.35, 0.72),
      const Vec3(1.05, moundY + 0.25, 0.72),
      const Vec3(-1.05, moundY + 0.25, 0.72),
      ui.Paint()..color = const ui.Color(0x661C1208),
    );
    _drawWorldQuad(
      canvas,
      const Vec3(-1.0, moundY - 0.25, 0.83),
      const Vec3(1.0, moundY - 0.25, 0.83),
      const Vec3(1.0, moundY + 0.25, 0.83),
      const Vec3(-1.0, moundY + 0.25, 0.83),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
  }

  void _drawFoulLinesAndBoxes(ui.Canvas canvas) {
    final chalkPaint = ui.Paint()
      ..color = const ui.Color(0xF5FFFFFF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final home = projection.projectOffset(0.0, 0.0, 0.0);
    final lfPoleBase = projection.projectVec3Offset(_config.fencePointAtAngle(-45.0));
    final rfPoleBase = projection.projectVec3Offset(_config.fencePointAtAngle(45.0));

    canvas.drawLine(home, lfPoleBase, chalkPaint);
    canvas.drawLine(home, rfPoleBase, chalkPaint);

    // Crisp chalk batter's boxes on left and right of home plate.
    final boxPaint = ui.Paint()
      ..color = const ui.Color(0xD8FFFFFF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (final side in [-1.0, 1.0]) {
      final innerX = side * 1.15;
      final outerX = side * 5.0;
      final p0 = projection.projectOffset(innerX, -2.5, 0.0);
      final p1 = projection.projectOffset(outerX, -2.5, 0.0);
      final p2 = projection.projectOffset(outerX, 3.5, 0.0);
      final p3 = projection.projectOffset(innerX, 3.5, 0.0);
      final box = ui.Path()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..close();
      canvas.drawPath(box, boxPaint);
    }
  }

  void _drawBasesAndHomePlate(ui.Canvas canvas) {
    final basePaint = ui.Paint()..color = const ui.Color(0xFFFFFFFF);
    final baseEdge = ui.Paint()..color = const ui.Color(0xFFCCD4DF);
    final shadowPaint = ui.Paint()..color = const ui.Color(0x662B190B);

    const baseDist = 90.0 / math.sqrt2; // 63.6396 ft
    const bagHalf = 1.45;

    void drawBaseBag(double cx, double cy) {
      _drawWorldQuad(
        canvas,
        Vec3(cx, cy - bagHalf - 0.35, 0.0),
        Vec3(cx + bagHalf + 0.35, cy, 0.0),
        Vec3(cx, cy + bagHalf + 0.35, 0.0),
        Vec3(cx - bagHalf - 0.35, cy, 0.0),
        shadowPaint,
      );
      _drawWorldQuad(
        canvas,
        Vec3(cx, cy - bagHalf, 0.06),
        Vec3(cx + bagHalf, cy, 0.06),
        Vec3(cx, cy + bagHalf, 0.06),
        Vec3(cx - bagHalf, cy, 0.06),
        baseEdge,
      );
      _drawWorldQuad(
        canvas,
        Vec3(cx, cy - bagHalf * 0.9, 0.18),
        Vec3(cx + bagHalf * 0.9, cy, 0.18),
        Vec3(cx, cy + bagHalf * 0.9, 0.18),
        Vec3(cx - bagHalf * 0.9, cy, 0.18),
        basePaint,
      );
    }

    drawBaseBag(baseDist, baseDist); // 1B
    drawBaseBag(0.0, baseDist * 2.0); // 2B
    drawBaseBag(-baseDist, baseDist); // 3B

    // Pentagonal home plate with dark rubber border at (0, 0, 0).
    ui.Path buildHomePlate(double s) => ui.Path()
      ..moveTo(
        projection.projectOffset(0.0, -0.72 * s, 0.0).dx,
        projection.projectOffset(0.0, -0.72 * s, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(0.74 * s, 0.0, 0.0).dx,
        projection.projectOffset(0.74 * s, 0.0, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(0.74 * s, 0.74 * s, 0.0).dx,
        projection.projectOffset(0.74 * s, 0.74 * s, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(-0.74 * s, 0.74 * s, 0.0).dx,
        projection.projectOffset(-0.74 * s, 0.74 * s, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(-0.74 * s, 0.0, 0.0).dx,
        projection.projectOffset(-0.74 * s, 0.0, 0.0).dy,
      )
      ..close();

    canvas.drawPath(buildHomePlate(1.16), ui.Paint()..color = const ui.Color(0xFF1F2329));
    canvas.drawPath(buildHomePlate(1.0), basePaint);
  }

  // ---------------------------------------------------------------------------
  // Layer (e): Darker Padded Outfield Wall, Bold Distances, Foul Poles & Zone
  // ---------------------------------------------------------------------------

  void _drawWallPolesAndStrikeZoneLayer(ui.Canvas canvas) {
    _drawPaddedOutfieldWall(canvas);
    _drawYellowFoulPoles(canvas);
    if (_showStrikeZone && projection.cameraBlend < 0.35) {
      _drawBroadcastStrikeZone(canvas);
    }
  }

  void _drawPaddedOutfieldWall(ui.Canvas canvas) {
    const segments = 64;
    // Darker, richer padded wall tones for strong contrast against the bright ball.
    final baseColor = _shiftColorBrightness(ui.Color(_config.wallColorHex), -0.07);
    final altColor = _shiftColorBrightness(baseColor, 0.045);
    final shadowBase = _shiftColorBrightness(baseColor, -0.10);
    final seamPaint = ui.Paint()
      ..color = const ui.Color(0x88060D09)
      ..strokeWidth = 1.2;

    final topRailPath = ui.Path();
    final groundShadowPath = ui.Path();

    for (var i = 0; i < segments; i++) {
      final a0 = -45.0 + 90.0 * (i / segments);
      final a1 = -45.0 + 90.0 * ((i + 1) / segments);
      final h0 = _config.wallHeightAtAngle(a0);
      final h1 = _config.wallHeightAtAngle(a1);

      final b0 = projection.projectVec3Offset(_config.fencePointAtAngle(a0));
      final b1 = projection.projectVec3Offset(_config.fencePointAtAngle(a1));
      final t0 = projection.projectVec3Offset(_config.fencePointAtAngle(a0, z: h0));
      final t1 = projection.projectVec3Offset(_config.fencePointAtAngle(a1, z: h1));

      if (i == 0) {
        topRailPath.moveTo(t0.dx, t0.dy);
        groundShadowPath.moveTo(b0.dx, b0.dy);
      }
      topRailPath.lineTo(t1.dx, t1.dy);
      groundShadowPath.lineTo(b1.dx, b1.dy);

      final panel = ui.Path()
        ..moveTo(b0.dx, b0.dy)
        ..lineTo(b1.dx, b1.dy)
        ..lineTo(t1.dx, t1.dy)
        ..lineTo(t0.dx, t0.dy)
        ..close();

      final panelTop = i.isEven ? baseColor : altColor;
      canvas.drawPath(
        panel,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            t0,
            b0,
            [panelTop, shadowBase],
          ),
      );

      if (i % 3 == 0) {
        canvas.drawLine(b0, t0, seamPaint);
      }
    }

    // Ground contact shadow where wall meets the warning track.
    canvas.drawPath(
      groundShadowPath,
      ui.Paint()
        ..color = const ui.Color(0x880A0C0E)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );

    // Bright yellow home-run line along top padding rail with dark bevel underside.
    canvas.drawPath(
      topRailPath,
      ui.Paint()
        ..color = const ui.Color(0x993D2D00)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4.2,
    );
    canvas.drawPath(
      topRailPath,
      ui.Paint()
        ..color = const ui.Color(0xFFFFDE42)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // Bold high-contrast distance numbers painted on the wall (LF, LCF, CF, RCF, RF).
    _drawWallDistanceMarker(canvas, -39.0, _config.leftFieldDistance.round());
    _drawWallDistanceMarker(
      canvas,
      -20.0,
      _config.fenceDistanceAtAngle(-20.0).round(),
    );
    _drawWallDistanceMarker(canvas, 0.0, _config.centerFieldDistance.round());
    _drawWallDistanceMarker(
      canvas,
      20.0,
      _config.fenceDistanceAtAngle(20.0).round(),
    );
    _drawWallDistanceMarker(canvas, 39.0, _config.rightFieldDistance.round());
  }

  void _drawWallDistanceMarker(ui.Canvas canvas, double angleDeg, int feet) {
    final localH = _config.wallHeightAtAngle(angleDeg);
    final worldPt = _config.fencePointAtAngle(angleDeg, z: localH * 0.50);
    final pt = projection.projectVec3Offset(worldPt);
    final fontSize = (projection.scaleAt(worldPt.y) * 4.8).clamp(10.0, 15.0);

    final painter = TextPainter(
      text: TextSpan(
        text: '$feet',
        style: TextStyle(
          color: const ui.Color(0xFFFFF4B8),
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
          shadows: const [
            Shadow(
              color: ui.Color(0xE0050A08),
              offset: ui.Offset(1.2, 1.2),
              blurRadius: 1.5,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      ui.Offset(pt.dx - painter.width * 0.5, pt.dy - painter.height * 0.5),
    );
  }

  void _drawYellowFoulPoles(ui.Canvas canvas) {
    final outlinePaint = ui.Paint()
      ..color = const ui.Color(0xFF3E2D00)
      ..strokeWidth = 5.2
      ..strokeCap = ui.StrokeCap.square;
    final polePaint = ui.Paint()
      ..color = const ui.Color(0xFFFFE135)
      ..strokeWidth = 3.0
      ..strokeCap = ui.StrokeCap.square;
    final meshPaint = ui.Paint()
      ..color = const ui.Color(0xAAFFE135)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (final angle in [-45.0, 45.0]) {
      final poleHeight = _config.wallHeightAtAngle(angle) + 40.0;
      final base = projection.projectVec3Offset(_config.fencePointAtAngle(angle));
      final top = projection.projectVec3Offset(
        _config.fencePointAtAngle(angle, z: poleHeight),
      );

      canvas.drawLine(base, top, outlinePaint);
      canvas.drawLine(base, top, polePaint);

      final finDir = angle < 0.0 ? 1.0 : -1.0;
      final finTop = ui.Offset(top.dx + finDir * 5.0, top.dy + 2.0);
      final finMid = ui.Offset(
        base.dx + finDir * 5.0,
        base.dy - (base.dy - top.dy) * 0.35,
      );
      final finPath = ui.Path()
        ..moveTo(top.dx, top.dy + 2.0)
        ..lineTo(finTop.dx, finTop.dy)
        ..lineTo(finMid.dx, finMid.dy)
        ..lineTo(base.dx, finMid.dy);
      canvas.drawPath(finPath, meshPaint);
    }
  }

  /// Renders a large, crisp MVP/Super Mega Baseball-style broadcast strike zone
  /// with dark glass backing, subtle 3x3 inner grid, and bright corner brackets.
  void _drawBroadcastStrikeZone(ui.Canvas canvas) {
    final tl = projection.projectOffset(-_strikeZone.halfWidth, 0.0, _strikeZone.topZ);
    final br = projection.projectOffset(_strikeZone.halfWidth, 0.0, _strikeZone.bottomZ);
    final rect = ui.Rect.fromLTRB(tl.dx, tl.dy, br.dx, br.dy);

    // Subtle translucent tinted glass interior so pitches & Hitter's Eye tells pop.
    canvas.drawRect(
      rect,
      ui.Paint()..color = const ui.Color(0x22081626),
    );

    // Dark drop shadow behind wireframe border.
    canvas.drawRect(
      rect,
      ui.Paint()
        ..color = const ui.Color(0x99060E18)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4.2,
    );

    // Crisp 3x3 internal strike-zone grid dividers.
    final gridPaint = ui.Paint()
      ..color = const ui.Color(0x6CE0F4FF)
      ..strokeWidth = 1.2;
    for (var i = 1; i <= 2; i++) {
      final frac = i / 3.0;
      final gx = rect.left + rect.width * frac;
      final gy = rect.top + rect.height * frac;
      canvas.drawLine(ui.Offset(gx, rect.top), ui.Offset(gx, rect.bottom), gridPaint);
      canvas.drawLine(ui.Offset(rect.left, gy), ui.Offset(rect.right, gy), gridPaint);
    }

    // Clean outer frame.
    canvas.drawRect(
      rect,
      ui.Paint()
        ..color = const ui.Color(0xE8F4FAFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Bold glowing corner brackets for instant arcade readability.
    final bracketLen = math.min(rect.width, rect.height) * 0.16;
    final bracketPaint = ui.Paint()
      ..color = const ui.Color(0xFFFFF4B8)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = ui.StrokeCap.square;

    void drawCorner(ui.Offset corner, double dx, double dy) {
      final p = ui.Path()
        ..moveTo(corner.dx + dx * bracketLen, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy + dy * bracketLen);
      canvas.drawPath(p, bracketPaint);
    }

    drawCorner(rect.topLeft, 1.0, 1.0);
    drawCorner(rect.topRight, -1.0, 1.0);
    drawCorner(rect.bottomLeft, 1.0, -1.0);
    drawCorner(rect.bottomRight, -1.0, -1.0);
  }

  // ---------------------------------------------------------------------------
  // Geometry Helpers
  // ---------------------------------------------------------------------------

  ui.Path _projectedCirclePath(
    double cx,
    double cy,
    double radiusFt, {
    int segments = 24,
  }) {
    final path = ui.Path();
    for (var i = 0; i <= segments; i++) {
      final theta = (i / segments) * math.pi * 2.0;
      final pt = projection.projectOffset(
        cx + radiusFt * math.cos(theta),
        cy + radiusFt * math.sin(theta),
        0.0,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  void _drawWorldQuad(
    ui.Canvas canvas,
    Vec3 a,
    Vec3 b,
    Vec3 c,
    Vec3 d,
    ui.Paint paint,
  ) {
    final pa = projection.projectVec3Offset(a);
    final pb = projection.projectVec3Offset(b);
    final pc = projection.projectVec3Offset(c);
    final pd = projection.projectVec3Offset(d);
    final path = ui.Path()
      ..moveTo(pa.dx, pa.dy)
      ..lineTo(pb.dx, pb.dy)
      ..lineTo(pc.dx, pc.dy)
      ..lineTo(pd.dx, pd.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  static ui.Color _shiftColorBrightness(ui.Color color, double delta) {
    double clamp01(double v) => v.clamp(0.0, 1.0);
    return ui.Color.from(
      alpha: color.a,
      red: clamp01(color.r + delta),
      green: clamp01(color.g + delta),
      blue: clamp01(color.b + delta),
    );
  }
}

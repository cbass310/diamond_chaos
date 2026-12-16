import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import 'field_projection.dart';

/// Flame component that renders a 5-layer 16-bit retro baseball stadium using
/// [ui.PictureRecorder] caching for fast, allocation-free per-frame redraws.
///
/// Rendering layers (back to front):
/// - **(a)** Banded retro sky, skyline theme (default downtown), light towers,
///   and center-field scoreboard
/// - **(b)** Wrap-around grandstands with deterministic seeded pixel crowd dots
/// - **(c)** Mowed grass pattern (default vertical stripes) clipped to the
///   outfield wall
/// - **(d)** Warning track, tan infield dirt, pitcher's mound & rubber, bases,
///   batter's boxes, and white foul lines
/// - **(e)** Padded outfield wall with yellow foul poles and a wireframe strike
///   zone over home plate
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

  /// Shared 2.5D behind-the-catcher camera projection.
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

    // Layer (a): Retro sky, skyline theme, light towers, and center-field scoreboard.
    _drawSkyAndSkylineLayer(canvas);

    // Layer (b): Wrap-around grandstands with deterministic seeded pixel crowd dots.
    _drawGrandstandsAndCrowdLayer(canvas);

    // Layer (c): Mowed grass clipped to the outfield wall.
    _drawMowedGrassLayer(canvas);

    // Layer (d): Warning track, infield dirt, mound, bases, and white foul lines.
    _drawInfieldAndFieldMarkingsLayer(canvas);

    // Layer (e): Padded outfield wall, yellow foul poles, and wireframe strike zone.
    _drawWallPolesAndStrikeZoneLayer(canvas);

    _cachedPicture = recorder.endRecording();
    _cachedSize = size.clone();
    _cachedCameraBlend = projection.cameraBlend;
    _cacheBuildCount++;
  }

  // ---------------------------------------------------------------------------
  // Layer (a): Sky, Skyline Theme, Stadium Lights, and Center-Field Scoreboard
  // ---------------------------------------------------------------------------

  void _drawSkyAndSkylineLayer(ui.Canvas canvas) {
    final w = size.x;
    final h = size.y;
    final horizonY = projection.horizonY;

    // 16-bit stepped sky bands for authentic retro console shading.
    const skyBands = [
      ui.Color(0xFF1A3A7A),
      ui.Color(0xFF234E96),
      ui.Color(0xFF2E66B3),
      ui.Color(0xFF4383CC),
      ui.Color(0xFF66A5DE),
      ui.Color(0xFF9AC9EB),
      ui.Color(0xFFCDE3F2),
    ];

    final skyBottom = horizonY + h * 0.08;
    final bandHeight = skyBottom / skyBands.length;
    final paint = ui.Paint()..isAntiAlias = false;

    for (var i = 0; i < skyBands.length; i++) {
      paint.color = skyBands[i];
      canvas.drawRect(
        ui.Rect.fromLTWH(0.0, i * bandHeight, w, bandHeight + 1.0),
        paint,
      );
    }

    // Fill lower canvas base in deep stadium shadow so no background gaps appear.
    paint.color = const ui.Color(0xFF1C3522);
    canvas.drawRect(
      ui.Rect.fromLTWH(0.0, skyBottom, w, h - skyBottom),
      paint,
    );

    // Retro blocky pixel clouds.
    _drawPixelClouds(canvas, w, horizonY);

    // Theme-specific skyline backdrop.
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

    // Stadium light towers flanking the outfield sky.
    _drawLightTowers(canvas, w, horizonY);

    // Retro center-field scoreboard rising behind center field.
    _drawCenterFieldScoreboard(canvas, w, horizonY);
  }

  void _drawPixelClouds(ui.Canvas canvas, double w, double horizonY) {
    final rng = math.Random(_crowdSeed ^ 0x51A7);
    final cloudPaint = ui.Paint()
      ..color = const ui.Color(0xDDF2F8FF)
      ..isAntiAlias = false;
    final shadowPaint = ui.Paint()
      ..color = const ui.Color(0xA0B8D5EE)
      ..isAntiAlias = false;

    for (var i = 0; i < 6; i++) {
      final cx = w * (0.08 + i * 0.17) + (rng.nextDouble() - 0.5) * w * 0.04;
      final cy = horizonY * (0.18 + rng.nextDouble() * 0.34);
      final cw = w * (0.07 + rng.nextDouble() * 0.05);
      final ch = math.max(8.0, horizonY * 0.065);

      canvas.drawRect(ui.Rect.fromLTWH(cx, cy + ch * 0.55, cw, ch * 0.45), shadowPaint);
      canvas.drawRect(ui.Rect.fromLTWH(cx, cy + ch * 0.25, cw, ch * 0.55), cloudPaint);
      canvas.drawRect(
        ui.Rect.fromLTWH(cx + cw * 0.18, cy, cw * 0.62, ch * 0.45),
        cloudPaint,
      );
    }
  }

  void _drawDowntownSkyline(ui.Canvas canvas, double w, double horizonY) {
    final rng = math.Random(_crowdSeed ^ 0xD047);
    final baseY = horizonY + 18.0;

    // Distant silhouette layer.
    final farPaint = ui.Paint()
      ..color = const ui.Color(0xFF47628A)
      ..isAntiAlias = false;
    var x = 0.0;
    while (x < w) {
      final bw = w * (0.028 + rng.nextDouble() * 0.042);
      final bh = horizonY * (0.28 + rng.nextDouble() * 0.50);
      canvas.drawRect(ui.Rect.fromLTWH(x, baseY - bh, bw + 1.0, bh), farPaint);
      if (rng.nextDouble() > 0.62) {
        // Setback crown / spire.
        canvas.drawRect(
          ui.Rect.fromLTWH(x + bw * 0.25, baseY - bh - bh * 0.14, bw * 0.5, bh * 0.14),
          farPaint,
        );
      }
      x += bw * 0.85;
    }

    // Closer foreground skyscraper layer with lit 16-bit pixel windows.
    final nearPaint = ui.Paint()
      ..color = const ui.Color(0xFF263B5E)
      ..isAntiAlias = false;
    final trimPaint = ui.Paint()
      ..color = const ui.Color(0xFF3A547F)
      ..isAntiAlias = false;
    final warmWinPaint = ui.Paint()
      ..color = const ui.Color(0xFFFFE58F)
      ..isAntiAlias = false;
    final coolWinPaint = ui.Paint()
      ..color = const ui.Color(0xFF9ED8FF)
      ..isAntiAlias = false;

    x = -8.0;
    while (x < w + 8.0) {
      final bw = w * (0.032 + rng.nextDouble() * 0.048);
      final bh = horizonY * (0.22 + rng.nextDouble() * 0.44);
      final topY = baseY - bh;

      canvas.drawRect(ui.Rect.fromLTWH(x, topY, bw, bh), nearPaint);
      canvas.drawRect(ui.Rect.fromLTWH(x, topY, 2.0, bh), trimPaint);

      if (rng.nextDouble() > 0.72) {
        // Rooftop antenna.
        canvas.drawRect(
          ui.Rect.fromLTWH(x + bw * 0.48, topY - 14.0, 2.0, 14.0),
          nearPaint,
        );
      }

      // Deterministic pixel windows.
      const winW = 3.0;
      const winH = 3.0;
      const gapX = 6.0;
      const gapY = 7.0;
      for (var wy = topY + 6.0; wy < baseY - 22.0; wy += gapY) {
        for (var wx = x + 5.0; wx < x + bw - 6.0; wx += gapX) {
          final roll = rng.nextDouble();
          if (roll < 0.28) {
            canvas.drawRect(
              ui.Rect.fromLTWH(wx, wy, winW, winH),
              roll < 0.19 ? warmWinPaint : coolWinPaint,
            );
          }
        }
      }

      x += bw + w * (0.004 + rng.nextDouble() * 0.014);
    }
  }

  void _drawWarehouseSkyline(ui.Canvas canvas, double w, double horizonY) {
    final baseY = horizonY + 18.0;
    final brickDark = ui.Paint()
      ..color = const ui.Color(0xFF6B2D25)
      ..isAntiAlias = false;
    final brickLight = ui.Paint()
      ..color = const ui.Color(0xFF8A3E32)
      ..isAntiAlias = false;
    final winPaint = ui.Paint()
      ..color = const ui.Color(0xFFFFE29A)
      ..isAntiAlias = false;

    final whTop = baseY - horizonY * 0.48;
    canvas.drawRect(ui.Rect.fromLTWH(w * 0.56, whTop, w * 0.40, baseY - whTop), brickDark);
    canvas.drawRect(
      ui.Rect.fromLTWH(w * 0.56, whTop, w * 0.40, 5.0),
      brickLight,
    );

    // Repeating arched-style warehouse windows.
    for (var wy = whTop + 12.0; wy < baseY - 22.0; wy += 12.0) {
      for (var wx = w * 0.58; wx < w * 0.94; wx += 14.0) {
        canvas.drawRect(ui.Rect.fromLTWH(wx, wy, 6.0, 7.0), winPaint);
      }
    }

    // Left-field smokestack & factory roofs.
    canvas.drawRect(
      ui.Rect.fromLTWH(w * 0.08, baseY - horizonY * 0.34, w * 0.26, horizonY * 0.34),
      brickLight,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(w * 0.14, baseY - horizonY * 0.65, 10.0, horizonY * 0.35),
      brickDark,
    );
  }

  void _drawMountainSkyline(ui.Canvas canvas, double w, double horizonY) {
    final baseY = horizonY + 20.0;
    final farPath = ui.Path()..moveTo(0.0, baseY);
    final farPeaks = [
      (0.08, 0.48),
      (0.22, 0.72),
      (0.38, 0.52),
      (0.55, 0.78),
      (0.73, 0.60),
      (0.89, 0.74),
      (1.00, 0.45),
    ];
    for (final (fx, fh) in farPeaks) {
      farPath.lineTo(w * fx, baseY - horizonY * fh);
    }
    farPath
      ..lineTo(w, baseY)
      ..close();
    canvas.drawPath(farPath, ui.Paint()..color = const ui.Color(0xFF4C5E85));

    final nearPath = ui.Path()..moveTo(0.0, baseY);
    final nearPeaks = [
      (0.14, 0.36),
      (0.30, 0.50),
      (0.47, 0.34),
      (0.66, 0.52),
      (0.84, 0.42),
      (1.00, 0.30),
    ];
    for (final (fx, fh) in nearPeaks) {
      nearPath.lineTo(w * fx, baseY - horizonY * fh);
    }
    nearPath
      ..lineTo(w, baseY)
      ..close();
    canvas.drawPath(nearPath, ui.Paint()..color = const ui.Color(0xFF2D4363));

    // Snow caps on taller far peaks.
    final snowPaint = ui.Paint()..color = const ui.Color(0xFFEAF4FF);
    for (final (fx, fh) in farPeaks) {
      if (fh >= 0.70) {
        final px = w * fx;
        final py = baseY - horizonY * fh;
        final cap = ui.Path()
          ..moveTo(px, py)
          ..lineTo(px - w * 0.035, py + horizonY * 0.14)
          ..lineTo(px + w * 0.035, py + horizonY * 0.14)
          ..close();
        canvas.drawPath(cap, snowPaint);
      }
    }
  }

  void _drawCoastalSkyline(ui.Canvas canvas, double w, double horizonY) {
    final baseY = horizonY + 18.0;

    // Bay water band.
    canvas.drawRect(
      ui.Rect.fromLTWH(0.0, horizonY - 12.0, w, 30.0),
      ui.Paint()
        ..color = const ui.Color(0xFF1F5D8C)
        ..isAntiAlias = false,
    );

    // Water shimmer pixels.
    final shimmerPaint = ui.Paint()
      ..color = const ui.Color(0xAA88D4F5)
      ..isAntiAlias = false;
    for (var sx = 12.0; sx < w - 12.0; sx += 26.0) {
      canvas.drawRect(ui.Rect.fromLTWH(sx, horizonY - 6.0, 12.0, 2.0), shimmerPaint);
    }

    // Suspension bridge towers and deck on right-center horizon.
    final bridgePaint = ui.Paint()
      ..color = const ui.Color(0xFFB33B2A)
      ..strokeWidth = 2.5
      ..style = ui.PaintingStyle.stroke;
    final towerPaint = ui.Paint()
      ..color = const ui.Color(0xFFB33B2A)
      ..isAntiAlias = false;

    final t1x = w * 0.68;
    final t2x = w * 0.88;
    final towerTop = horizonY - horizonY * 0.52;
    canvas.drawRect(ui.Rect.fromLTWH(t1x - 4.0, towerTop, 8.0, baseY - towerTop), towerPaint);
    canvas.drawRect(ui.Rect.fromLTWH(t2x - 4.0, towerTop, 8.0, baseY - towerTop), towerPaint);

    final cable = ui.Path()
      ..moveTo(w * 0.56, horizonY - 6.0)
      ..quadraticBezierTo(t1x - (t1x - w * 0.56) * 0.3, horizonY - 12.0, t1x, towerTop + 4.0)
      ..quadraticBezierTo((t1x + t2x) * 0.5, horizonY - 10.0, t2x, towerTop + 4.0)
      ..quadraticBezierTo(w * 0.94, horizonY - 12.0, w, horizonY - 6.0);
    canvas.drawPath(cable, bridgePaint);
  }

  void _drawLightTowers(ui.Canvas canvas, double w, double horizonY) {
    final polePaint = ui.Paint()
      ..color = const ui.Color(0xFF394657)
      ..isAntiAlias = false;
    final bankPaint = ui.Paint()
      ..color = const ui.Color(0xFF1D2430)
      ..isAntiAlias = false;
    final bulbPaint = ui.Paint()
      ..color = const ui.Color(0xFFFFF8D6)
      ..isAntiAlias = false;

    for (final fx in [0.16, 0.34, 0.66, 0.84]) {
      final lx = w * fx;
      final topY = horizonY * 0.24;
      final bankW = math.max(18.0, w * 0.022);
      final bankH = math.max(12.0, horizonY * 0.11);

      // Steel stanchion.
      canvas.drawRect(ui.Rect.fromLTWH(lx - 2.0, topY + bankH, 4.0, horizonY - topY), polePaint);
      // Light bank frame.
      canvas.drawRect(
        ui.Rect.fromLTWH(lx - bankW * 0.5, topY, bankW, bankH),
        bankPaint,
      );
      // Pixel bulb matrix.
      for (var row = 0; row < 2; row++) {
        for (var col = 0; col < 4; col++) {
          final bx = lx - bankW * 0.42 + col * (bankW * 0.22);
          final by = topY + 2.5 + row * (bankH * 0.44);
          canvas.drawRect(ui.Rect.fromLTWH(bx, by, 3.0, 3.0), bulbPaint);
        }
      }
    }
  }

  void _drawCenterFieldScoreboard(ui.Canvas canvas, double w, double horizonY) {
    final boardW = math.min(w * 0.24, 280.0);
    final boardH = math.max(52.0, horizonY * 0.42);
    final left = (w - boardW) * 0.5;
    final bottom = horizonY + 8.0;
    final top = bottom - boardH;

    final framePaint = ui.Paint()
      ..color = const ui.Color(0xFF1B2430)
      ..isAntiAlias = false;
    final borderPaint = ui.Paint()
      ..color = const ui.Color(0xFF8EA1B8)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..isAntiAlias = false;
    final headerPaint = ui.Paint()
      ..color = const ui.Color(0xFF1E5C3A)
      ..isAntiAlias = false;
    final screenPaint = ui.Paint()
      ..color = const ui.Color(0xFF0D141C)
      ..isAntiAlias = false;

    // Support pillars.
    canvas.drawRect(
      ui.Rect.fromLTWH(left + boardW * 0.15, bottom, 6.0, 26.0),
      framePaint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(left + boardW * 0.85 - 6.0, bottom, 6.0, 26.0),
      framePaint,
    );

    // Main cabinet & bezel.
    final rect = ui.Rect.fromLTWH(left, top, boardW, boardH);
    canvas.drawRect(rect, framePaint);
    canvas.drawRect(rect, borderPaint);

    // Header banner strip.
    final headerH = boardH * 0.24;
    canvas.drawRect(
      ui.Rect.fromLTWH(left + 3.0, top + 3.0, boardW - 6.0, headerH),
      headerPaint,
    );

    // Dark LED display area.
    final displayTop = top + headerH + 6.0;
    final displayH = boardH - headerH - 10.0;
    canvas.drawRect(
      ui.Rect.fromLTWH(left + 5.0, displayTop, boardW - 10.0, displayH),
      screenPaint,
    );

    // Retro amber/green LED inning columns.
    final amberLed = ui.Paint()
      ..color = const ui.Color(0xFFFFC94A)
      ..isAntiAlias = false;
    final greenLed = ui.Paint()
      ..color = const ui.Color(0xFF59E07A)
      ..isAntiAlias = false;
    final redLed = ui.Paint()
      ..color = const ui.Color(0xFFFF5A4E)
      ..isAntiAlias = false;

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

    // Small B-S-O indicator lights along top-right of banner.
    for (var i = 0; i < 3; i++) {
      canvas.drawRect(
        ui.Rect.fromLTWH(left + boardW - 26.0 + i * 7.0, top + headerH * 0.4, 4.0, 4.0),
        i == 0 ? greenLed : (i == 1 ? amberLed : redLed),
      );
    }

    // Crisp retro stadium title on header.
    final titlePainter = TextPainter(
      text: TextSpan(
        text: _config.name.toUpperCase(),
        style: TextStyle(
          color: const ui.Color(0xFFFFF4C2),
          fontSize: math.max(7.0, headerH * 0.62),
          fontWeight: FontWeight.bold,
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
  // Layer (b): Wrap-Around Grandstands with Deterministic Seeded Pixel Crowd
  // ---------------------------------------------------------------------------

  void _drawGrandstandsAndCrowdLayer(ui.Canvas canvas) {
    const startAngle = -68.0;
    const endAngle = 68.0;
    const segments = 48;

    final wallH = _config.wallHeight;

    // Helper returning a point behind the outfield fence at distance offset & height.
    ui.Offset standPoint(double angleDeg, double extraDist, double z) {
      final baseDist = _config.fenceDistanceAtAngle(angleDeg);
      final dist = baseDist + extraDist;
      final rad = angleDeg * math.pi / 180.0;
      return projection.projectOffset(dist * math.sin(rad), dist * math.cos(rad), z);
    }

    // Draw upper deck concrete & seating bowl first (farther back).
    _drawGrandstandTier(
      canvas: canvas,
      startAngle: startAngle,
      endAngle: endAngle,
      segments: segments,
      frontDistOffset: 38.0,
      backDistOffset: 74.0,
      frontZ: wallH + 26.0,
      backZ: wallH + 54.0,
      bowlColor: const ui.Color(0xFF333F52),
      fasciaColor: const ui.Color(0xFF8A95A5),
      standPoint: standPoint,
    );

    // Draw lower deck concrete & seating bowl.
    _drawGrandstandTier(
      canvas: canvas,
      startAngle: startAngle,
      endAngle: endAngle,
      segments: segments,
      frontDistOffset: 5.0,
      backDistOffset: 36.0,
      frontZ: math.max(0.0, wallH - 2.0),
      backZ: wallH + 24.0,
      bowlColor: const ui.Color(0xFF3C4A5E),
      fasciaColor: const ui.Color(0xFFA0ABB8),
      standPoint: standPoint,
    );

    // Deterministic seeded pixel crowd dots across both tiers.
    final rng = math.Random(_crowdSeed);
    const crowdPalette = [
      ui.Color(0xFFE63946), // team red
      ui.Color(0xFF2B6CB0), // royal blue
      ui.Color(0xFFF4D35E), // gold cap
      ui.Color(0xFFF7F7F2), // white jersey
      ui.Color(0xFF4ECDC4), // retro teal
      ui.Color(0xFFE09F67), // warm jersey/skin
      ui.Color(0xFF9B5DE5), // purple jersey
      ui.Color(0xFFFF9F1C), // orange cap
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

        // Seat spacing in degrees (slightly denser in lower deck).
        const seatStepDeg = 1.6;
        for (var a = startAngle + 1.0; a <= endAngle - 1.0; a += seatStepDeg) {
          // Leave occasional vertical aisle gaps every ~14°.
          if (((a + 90.0) % 14.0) < 1.3) {
            continue;
          }
          if (rng.nextDouble() > fillDensity) {
            continue;
          }

          final jitterAngle = a + (rng.nextDouble() - 0.5) * 0.7;
          final baseDist = _config.fenceDistanceAtAngle(jitterAngle);
          final dist = baseDist + extraDist;
          final rad = jitterAngle * math.pi / 180.0;
          final worldX = dist * math.sin(rad);
          final worldY = dist * math.cos(rad);
          final pos = projection.projectOffset(worldX, worldY, z);

          final dotSize = (projection.scaleAt(worldY) * 1.45).clamp(1.8, 3.6);
          dotPaint.color = crowdPalette[rng.nextInt(crowdPalette.length)];
          canvas.drawRect(
            ui.Rect.fromLTWH(pos.dx - dotSize * 0.5, pos.dy - dotSize * 0.5, dotSize, dotSize),
            dotPaint,
          );
        }
      }
    }

    // Upper deck crowd (slightly sparser).
    populateTierCrowd(
      rows: 5,
      frontOffset: 40.0,
      backOffset: 70.0,
      frontZ: wallH + 28.0,
      backZ: wallH + 50.0,
      fillDensity: 0.76,
    );

    // Lower deck crowd (packed ballpark!).
    populateTierCrowd(
      rows: 7,
      frontOffset: 8.0,
      backOffset: 34.0,
      frontZ: wallH + 1.0,
      backZ: wallH + 22.0,
      fillDensity: 0.88,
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
    required ui.Color bowlColor,
    required ui.Color fasciaColor,
    required ui.Offset Function(double angleDeg, double extraDist, double z)
        standPoint,
  }) {
    final path = ui.Path();
    final step = (endAngle - startAngle) / segments;

    // Top/back rim left -> right.
    for (var i = 0; i <= segments; i++) {
      final a = startAngle + step * i;
      final pt = standPoint(a, backDistOffset, backZ);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    // Front/bottom rim right -> left.
    for (var i = segments; i >= 0; i--) {
      final a = startAngle + step * i;
      final pt = standPoint(a, frontDistOffset, frontZ);
      path.lineTo(pt.dx, pt.dy);
    }
    path.close();

    canvas.drawPath(path, ui.Paint()..color = bowlColor);

    // Horizontal concrete fascia band along the front edge of the tier.
    final fasciaPath = ui.Path();
    for (var i = 0; i <= segments; i++) {
      final a = startAngle + step * i;
      final pt = standPoint(a, frontDistOffset, frontZ);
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
        ..strokeWidth = 2.5,
    );

    // Radiating concrete aisle stair lines.
    final aislePaint = ui.Paint()
      ..color = const ui.Color(0x55B9C5D6)
      ..strokeWidth = 1.2;
    for (var a = startAngle + 6.0; a < endAngle; a += 14.0) {
      final frontPt = standPoint(a, frontDistOffset, frontZ);
      final backPt = standPoint(a, backDistOffset, backZ);
      canvas.drawLine(frontPt, backPt, aislePaint);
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

    // Start along the near foreground corners behind home plate.
    final nearLeft = projection.projectOffset(-95.0, -18.0, 0.0);
    final nearRight = projection.projectOffset(95.0, -18.0, 0.0);
    final sideLeft = _foulApronPoint(-58.0);
    final sideRight = _foulApronPoint(58.0);

    path
      ..moveTo(nearLeft.dx, nearLeft.dy)
      ..lineTo(sideLeft.dx, sideLeft.dy);

    // Trace the exact outfield wall curve from LF (-45°) through CF (0°) to RF (+45°).
    const segments = 60;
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
    const nearY = -18.0;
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
      final quad = ui.Path()
        ..moveTo(
          projection.projectOffset(x, nearY, 0.0).dx,
          projection.projectOffset(x, nearY, 0.0).dy,
        )
        ..lineTo(
          projection.projectOffset(xNext, nearY, 0.0).dx,
          projection.projectOffset(xNext, nearY, 0.0).dy,
        )
        ..lineTo(
          projection.projectOffset(xNext, farY, 0.0).dx,
          projection.projectOffset(xNext, farY, 0.0).dy,
        )
        ..lineTo(
          projection.projectOffset(x, farY, 0.0).dx,
          projection.projectOffset(x, farY, 0.0).dy,
        )
        ..close();
      canvas.drawPath(quad, stripePaint);
    }
  }

  void _drawCheckerboardMow(ui.Canvas canvas, ui.Paint stripePaint) {
    const cellFt = 22.0;
    final maxY = _config.centerFieldDistance + 30.0;

    var row = 0;
    for (var y = -16.0; y < maxY; y += cellFt, row++) {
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
    // Diagonal bands aligned parallel to the 1st- and 3rd-base lines.
    const bandFt = 22.0;
    const minU = -420.0;
    const maxU = 420.0;
    const spanV = 520.0;

    var idx = 0;
    for (var u = minU; u < maxU; u += bandFt, idx++) {
      if (idx.isOdd) {
        continue;
      }
      // Rotate by 45°: x = (u + v) / sqrt2, y = (v - u) / sqrt2.
      ui.Offset uvToScreen(double uVal, double vVal) {
        final wx = (uVal + vVal) / math.sqrt2;
        final wy = (vVal - uVal) / math.sqrt2;
        return projection.projectOffset(wx, wy, 0.0);
      }

      final p0 = uvToScreen(u, -40.0);
      final p1 = uvToScreen(u + bandFt, -40.0);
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
  // Layer (d): Warning Track, Tan Infield Dirt, Mound, Bases, and Foul Lines
  // ---------------------------------------------------------------------------

  void _drawInfieldAndFieldMarkingsLayer(ui.Canvas canvas) {
    // 1. Warning track curving along the inside of the outfield wall.
    _drawWarningTrack(canvas);

    // 2. Tan infield dirt skin arc, home-plate dirt circle, and basepath cutouts.
    _drawInfieldDirtAndGrassCutout(canvas);

    // 3. Pitcher's mound and pitching rubber at y = 60.5 ft.
    _drawPitchersMound(canvas);

    // 4. White foul lines from home plate to LF/RF foul poles + batter's boxes.
    _drawFoulLinesAndBoxes(canvas);

    // 5. White bases (1B, 2B, 3B) and pentagonal home plate.
    _drawBasesAndHomePlate(canvas);
  }

  void _drawWarningTrack(ui.Canvas canvas) {
    final trackWidth = _config.warningTrackWidth;
    if (trackWidth <= 0.0) {
      return;
    }

    const segments = 60;
    final path = ui.Path();

    // Outer edge (along the wall base from -45° to +45°).
    for (var i = 0; i <= segments; i++) {
      final angle = -45.0 + 90.0 * (i / segments);
      final pt = projection.projectVec3Offset(_config.fencePointAtAngle(angle));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }

    // Inner edge (offset inward by warningTrackWidth).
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

  void _drawInfieldDirtAndGrassCutout(ui.Canvas canvas) {
    final dirtPaint = ui.Paint()..color = ui.Color(_config.infieldDirtHex);

    // Classic MLB infield arc: 95 ft radius centered on pitcher's mound (0, 60.5).
    const moundY = AtBatController.moundY;
    const arcRadius = 95.0;
    const arcSteps = 44;

    // Find intersection angles of the 95 ft arc with the 45° foul lines (~±66° around mound).
    final dirtPath = ui.Path();
    final homePt = projection.projectOffset(0.0, 0.0, 0.0);
    dirtPath.moveTo(homePt.dx, homePt.dy);

    for (var i = 0; i <= arcSteps; i++) {
      final theta = (-62.0 + 124.0 * (i / arcSteps)) * math.pi / 180.0;
      final wx = arcRadius * math.sin(theta);
      final wy = moundY + arcRadius * math.cos(theta);
      final pt = projection.projectOffset(wx, wy, 0.0);
      dirtPath.lineTo(pt.dx, pt.dy);
    }
    dirtPath.close();
    canvas.drawPath(dirtPath, dirtPaint);

    // Home-plate dirt circle (13 ft radius around (0, 0)).
    canvas.drawPath(_projectedCirclePath(0.0, 0.0, 13.0, segments: 28), dirtPaint);

    // Basepath dirt strips from home toward 1B and 3B (slightly outside foul lines).
    const baseDist = 90.0 / math.sqrt2; // 63.6396 ft
    _drawWorldQuad(
      canvas,
      const Vec3(-4.5, -2.0, 0.0),
      const Vec3(4.5, -2.0, 0.0),
      const Vec3(baseDist + 5.0, baseDist - 5.0, 0.0),
      const Vec3(baseDist - 5.0, baseDist + 5.0, 0.0),
      dirtPaint,
    );
    _drawWorldQuad(
      canvas,
      const Vec3(-4.5, -2.0, 0.0),
      const Vec3(4.5, -2.0, 0.0),
      const Vec3(-baseDist + 5.0, baseDist + 5.0, 0.0),
      const Vec3(-baseDist - 5.0, baseDist - 5.0, 0.0),
      dirtPaint,
    );

    // Inner infield grass diamond inset inside the 90 ft basepaths.
    const grassInset = 6.5;
    final gBottom = projection.projectOffset(0.0, 15.0, 0.0);
    final gRight = projection.projectOffset(baseDist - grassInset * 1.4, baseDist, 0.0);
    final gTop = projection.projectOffset(0.0, baseDist * 2.0 - 15.0, 0.0);
    final gLeft = projection.projectOffset(-baseDist + grassInset * 1.4, baseDist, 0.0);

    final infieldGrass = ui.Path()
      ..moveTo(gBottom.dx, gBottom.dy)
      ..lineTo(gRight.dx, gRight.dy)
      ..lineTo(gTop.dx, gTop.dy)
      ..lineTo(gLeft.dx, gLeft.dy)
      ..close();

    canvas.drawPath(
      infieldGrass,
      ui.Paint()..color = ui.Color(_config.turfSecondaryHex),
    );
  }

  void _drawPitchersMound(ui.Canvas canvas) {
    const moundY = AtBatController.moundY;

    // 9 ft radius dirt mound centered at (0, 60.5).
    final moundDirt = ui.Paint()..color = ui.Color(_config.infieldDirtHex);
    final moundShadow = ui.Paint()..color = const ui.Color(0x445E3A1C);
    final moundHighlight = ui.Paint()..color = const ui.Color(0x38FFE0B5);

    canvas.drawPath(_projectedCirclePath(0.0, moundY, 9.0, segments: 24), moundDirt);
    canvas.drawPath(_projectedCirclePath(0.0, moundY - 1.2, 7.2, segments: 20), moundShadow);
    canvas.drawPath(_projectedCirclePath(0.0, moundY + 0.6, 5.4, segments: 18), moundHighlight);

    // White pitching rubber (24" x 6" = 2.0 ft x 0.5 ft at z = 0.83 ft).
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
      ..color = const ui.Color(0xF2FFFFFF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final home = projection.projectOffset(0.0, 0.0, 0.0);
    final lfPoleBase = projection.projectVec3Offset(_config.fencePointAtAngle(-45.0));
    final rfPoleBase = projection.projectVec3Offset(_config.fencePointAtAngle(45.0));

    canvas.drawLine(home, lfPoleBase, chalkPaint);
    canvas.drawLine(home, rfPoleBase, chalkPaint);

    // Batter's boxes (4 ft wide x 6 ft long on left and right of home plate).
    final boxPaint = ui.Paint()
      ..color = const ui.Color(0xCCFFFFFF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (final side in [-1.0, 1.0]) {
      final innerX = side * 1.2;
      final outerX = side * 5.2;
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
    final shadowPaint = ui.Paint()..color = const ui.Color(0x55332211);

    const baseDist = 90.0 / math.sqrt2; // 63.6396 ft
    const bagHalf = 1.45; // Slightly oversized for crisp 16-bit readability.

    void drawBaseBag(double cx, double cy) {
      // Subtle ground shadow.
      _drawWorldQuad(
        canvas,
        Vec3(cx, cy - bagHalf - 0.3, 0.0),
        Vec3(cx + bagHalf + 0.3, cy, 0.0),
        Vec3(cx, cy + bagHalf + 0.3, 0.0),
        Vec3(cx - bagHalf - 0.3, cy, 0.0),
        shadowPaint,
      );
      // White base bag.
      _drawWorldQuad(
        canvas,
        Vec3(cx, cy - bagHalf, 0.15),
        Vec3(cx + bagHalf, cy, 0.15),
        Vec3(cx, cy + bagHalf, 0.15),
        Vec3(cx - bagHalf, cy, 0.15),
        basePaint,
      );
    }

    drawBaseBag(baseDist, baseDist); // 1st Base
    drawBaseBag(0.0, baseDist * 2.0); // 2nd Base
    drawBaseBag(-baseDist, baseDist); // 3rd Base

    // Pentagonal home plate at (0, 0, 0) (17 in = 1.42 ft wide).
    final hp = ui.Path()
      ..moveTo(
        projection.projectOffset(0.0, -0.7, 0.0).dx,
        projection.projectOffset(0.0, -0.7, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(0.72, 0.0, 0.0).dx,
        projection.projectOffset(0.72, 0.0, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(0.72, 0.72, 0.0).dx,
        projection.projectOffset(0.72, 0.72, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(-0.72, 0.72, 0.0).dx,
        projection.projectOffset(-0.72, 0.72, 0.0).dy,
      )
      ..lineTo(
        projection.projectOffset(-0.72, 0.0, 0.0).dx,
        projection.projectOffset(-0.72, 0.0, 0.0).dy,
      )
      ..close();
    canvas.drawPath(hp, basePaint);
  }

  // ---------------------------------------------------------------------------
  // Layer (e): Padded Outfield Wall, Yellow Foul Poles, & Wireframe Strike Zone
  // ---------------------------------------------------------------------------

  void _drawWallPolesAndStrikeZoneLayer(ui.Canvas canvas) {
    _drawPaddedOutfieldWall(canvas);
    _drawYellowFoulPoles(canvas);
    if (_showStrikeZone && projection.cameraBlend < 0.35) {
      _drawWireframeStrikeZone(canvas);
    }
  }

  void _drawPaddedOutfieldWall(ui.Canvas canvas) {
    const segments = 60;
    final baseColor = ui.Color(_config.wallColorHex);
    final altColor = _shiftColorBrightness(baseColor, 0.08);
    final seamPaint = ui.Paint()
      ..color = const ui.Color(0x66091610)
      ..strokeWidth = 1.0;

    final topRailPath = ui.Path();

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
      }
      topRailPath.lineTo(t1.dx, t1.dy);

      final panel = ui.Path()
        ..moveTo(b0.dx, b0.dy)
        ..lineTo(b1.dx, b1.dy)
        ..lineTo(t1.dx, t1.dy)
        ..lineTo(t0.dx, t0.dy)
        ..close();

      canvas.drawPath(panel, ui.Paint()..color = i.isEven ? baseColor : altColor);

      // Vertical padding seam every 3 panels.
      if (i % 3 == 0) {
        canvas.drawLine(b0, t0, seamPaint);
      }
    }

    // Bright yellow home-run line along the top edge of the padded wall.
    canvas.drawPath(
      topRailPath,
      ui.Paint()
        ..color = const ui.Color(0xFFFFD83B)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // Distance markers painted on the wall in LF, CF, and RF.
    _drawWallDistanceMarker(canvas, -39.0, _config.leftFieldDistance.round());
    _drawWallDistanceMarker(canvas, 0.0, _config.centerFieldDistance.round());
    _drawWallDistanceMarker(canvas, 39.0, _config.rightFieldDistance.round());
  }

  void _drawWallDistanceMarker(ui.Canvas canvas, double angleDeg, int feet) {
    final localH = _config.wallHeightAtAngle(angleDeg);
    final pt = projection.projectVec3Offset(
      _config.fencePointAtAngle(angleDeg, z: localH * 0.52),
    );
    final painter = TextPainter(
      text: TextSpan(
        text: '$feet',
        style: const TextStyle(
          color: ui.Color(0xFFFFF1A8),
          fontSize: 9.0,
          fontWeight: FontWeight.bold,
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
      ..color = const ui.Color(0xFF4A3800)
      ..strokeWidth = 5.0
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
      final poleHeight = _config.wallHeightAtAngle(angle) + 38.0;
      final base = projection.projectVec3Offset(_config.fencePointAtAngle(angle));
      final top = projection.projectVec3Offset(
        _config.fencePointAtAngle(angle, z: poleHeight),
      );

      canvas.drawLine(base, top, outlinePaint);
      canvas.drawLine(base, top, polePaint);

      // Retro foul-pole fair-side mesh fin.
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

  void _drawWireframeStrikeZone(ui.Canvas canvas) {
    final tl = projection.projectOffset(-_strikeZone.halfWidth, 0.0, _strikeZone.topZ);
    final br = projection.projectOffset(_strikeZone.halfWidth, 0.0, _strikeZone.bottomZ);
    final rect = ui.Rect.fromLTRB(tl.dx, tl.dy, br.dx, br.dy);

    // Subtle dark backing stroke so the white wireframe pops on bright dirt/turf.
    canvas.drawRect(
      rect,
      ui.Paint()
        ..color = const ui.Color(0x8808141E)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 3.6,
    );

    // Translucent interior tint.
    canvas.drawRect(
      rect,
      ui.Paint()..color = const ui.Color(0x16E8F8FF),
    );

    // 3x3 internal strike-zone grid dividers.
    final gridPaint = ui.Paint()
      ..color = const ui.Color(0x88D8F3FF)
      ..strokeWidth = 1.0;
    for (var i = 1; i <= 2; i++) {
      final frac = i / 3.0;
      final gx = rect.left + rect.width * frac;
      final gy = rect.top + rect.height * frac;
      canvas.drawLine(ui.Offset(gx, rect.top), ui.Offset(gx, rect.bottom), gridPaint);
      canvas.drawLine(ui.Offset(rect.left, gy), ui.Offset(rect.right, gy), gridPaint);
    }

    // Crisp outer wireframe border.
    canvas.drawRect(
      rect,
      ui.Paint()
        ..color = const ui.Color(0xEEFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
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

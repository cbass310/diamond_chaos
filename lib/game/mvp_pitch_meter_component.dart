import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/pitch_meter.dart';
import 'package:flame/components.dart';

import 'baseball_component.dart';
import 'field_projection.dart';

/// On-field Flame component rendering the two core MVP Baseball 2005 pitching
/// visuals directly in world/screen space:
/// 1. **Strike-Zone Pitch Aim Cursor** with live break-direction preview while
///    aiming (`selectingPitch`).
/// 2. **Large Curved 3-Click MVP Pitch Meter** positioned right next to the
///    pitcher on the mound (Press 1 = rising power, Press 2 = lock power & drop
///    accuracy needle, Press 3 = stop in green accuracy zone).
class MvpPitchMeterComponent extends Component {
  MvpPitchMeterComponent({
    required this.projection,
    required this.pitchMeter,
    required this.selectedPitchCallback,
    required this.targetPositionCallback,
    required this.showAimCursorCallback,
    required this.showMeterCallback,
    super.priority = 24,
  });

  final FieldProjection projection;
  final MvpPitchMeter pitchMeter;
  final PitchType Function() selectedPitchCallback;
  final ({double x, double z}) Function() targetPositionCallback;
  final bool Function() showAimCursorCallback;
  final bool Function() showMeterCallback;

  double _pulseTime = 0.0;

  @override
  void update(double dt) {
    super.update(dt);
    _pulseTime += dt;
  }

  @override
  void render(ui.Canvas canvas) {
    if (showAimCursorCallback()) {
      _renderPitchAimCursor(canvas);
    }
    if (showMeterCallback()) {
      _renderCurvedPitchMeter(canvas);
    }
  }

  void _renderPitchAimCursor(ui.Canvas canvas) {
    final pitch = selectedPitchCallback();
    final target = targetPositionCallback();
    final center = projection.projectOffset(target.x, 0.0, target.z);
    final pxPerFt = projection.scaleAt(0.0);
    final cursorR = (pxPerFt * 0.16).clamp(9.0, 16.0);
    final accent = BaseballComponent.colorForHittersEye(pitch.hittersEyeColor);
    final pulse = 1.0 + 0.12 * math.sin(_pulseTime * 6.5);

    // Subtle break-preview arrow showing the pitch's Magnus break direction.
    final mag = pitch.magnusAcceleration;
    if (mag.x.abs() > 1.0 || mag.z.abs() > 1.0) {
      // Scale break vector into intuitive screen-space hint around the target.
      final bx = (mag.x * 0.045 * pxPerFt).clamp(-26.0, 26.0);
      final by = (-mag.z * 0.032 * pxPerFt).clamp(-24.0, 24.0);
      final origin = ui.Offset(center.dx - bx, center.dy - by);

      canvas.drawLine(
        origin,
        center,
        ui.Paint()
          ..color = ui.Color.from(
            alpha: 0.72,
            red: accent.r,
            green: accent.g,
            blue: accent.b,
          )
          ..strokeWidth = 2.4
          ..strokeCap = ui.StrokeCap.round,
      );
      canvas.drawCircle(
        origin,
        3.2,
        ui.Paint()..color = const ui.Color(0xCCFFFFFF),
      );
    }

    // Soft glowing outer halo.
    canvas.drawCircle(
      center,
      cursorR * 1.45 * pulse,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          center,
          cursorR * 1.45 * pulse,
          [
            ui.Color.from(
              alpha: 0.42,
              red: accent.r,
              green: accent.g,
              blue: accent.b,
            ),
            const ui.Color(0x00000000),
          ],
        ),
    );

    // Crisp outer ring with dark outline.
    canvas.drawCircle(
      center,
      cursorR * pulse,
      ui.Paint()
        ..color = const ui.Color(0xDD0A1220)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4.4,
    );
    canvas.drawCircle(
      center,
      cursorR * pulse,
      ui.Paint()
        ..color = accent
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // Inner baseball dot + hairline cross.
    canvas.drawCircle(
      center,
      3.8,
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    canvas.drawCircle(
      center,
      3.8,
      ui.Paint()
        ..color = const ui.Color(0xFF0C1524)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final tickPaint = ui.Paint()
      ..color = const ui.Color(0xEEFFFFFF)
      ..strokeWidth = 1.6
      ..strokeCap = ui.StrokeCap.round;
    final inner = cursorR * 0.55;
    final outer = cursorR * 1.32;
    canvas.drawLine(
      ui.Offset(center.dx - outer, center.dy),
      ui.Offset(center.dx - inner, center.dy),
      tickPaint,
    );
    canvas.drawLine(
      ui.Offset(center.dx + inner, center.dy),
      ui.Offset(center.dx + outer, center.dy),
      tickPaint,
    );
    canvas.drawLine(
      ui.Offset(center.dx, center.dy - outer),
      ui.Offset(center.dx, center.dy - inner),
      tickPaint,
    );
    canvas.drawLine(
      ui.Offset(center.dx, center.dy + inner),
      ui.Offset(center.dx, center.dy + outer),
      tickPaint,
    );
  }

  void _renderCurvedPitchMeter(ui.Canvas canvas) {
    final stage = pitchMeter.stage;
    if (stage == PitchMeterStage.idle) {
      return;
    }

    final vp = projection.viewportSize;
    final moundPos = projection.projectOffset(0.0, AtBatController.moundY, 3.8);

    // Classic MVP Baseball 2005 crescent arc positioned prominently right beside
    // the pitcher's mound, scaled cleanly to the 16:9 viewport.
    final arcRadius = (vp.y * 0.145).clamp(62.0, 128.0);
    final strokeW = (vp.y * 0.030).clamp(13.0, 24.0);

    // Center the crescent circle to the left of the arc so the right-side
    // vertical curve bows outward cleanly beside the pitcher.
    final arcCenterX = (moundPos.dx + vp.x * 0.025).clamp(
      vp.x * 0.30,
      vp.x - arcRadius - 74.0,
    );
    final arcCenterY = (moundPos.dy + vp.y * 0.015).clamp(
      arcRadius + 46.0,
      vp.y - arcRadius - 54.0,
    );
    final arcCenter = ui.Offset(arcCenterX, arcCenterY);
    final arcRect = ui.Rect.fromCircle(center: arcCenter, radius: arcRadius);

    // Map meter value t in [0.0, 1.0] to arc angle:
    // t = 0.0 (bottom red miss) -> +0.86 rad (lower right)
    // t = 1.0 (top max power)   -> -0.86 rad (upper right)
    const double bottomAngle = 0.88;
    const double topAngle = -0.88;
    double angleFor(double t) =>
        bottomAngle + (topAngle - bottomAngle) * t.clamp(0.0, 1.0);

    // 1. Dark beveled outer bezel & drop shadow behind the crescent meter.
    canvas.drawArc(
      arcRect,
      topAngle - 0.05,
      (bottomAngle - topAngle) + 0.10,
      false,
      ui.Paint()
        ..color = const ui.Color(0xD8070D18)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = strokeW + 10.0
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawArc(
      arcRect,
      topAngle - 0.04,
      (bottomAngle - topAngle) + 0.08,
      false,
      ui.Paint()
        ..color = const ui.Color(0x998BB4E0)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = strokeW + 4.5
        ..strokeCap = ui.StrokeCap.round,
    );

    // 2. Base dark track inside the arc.
    canvas.drawArc(
      arcRect,
      topAngle,
      bottomAngle - topAngle,
      false,
      ui.Paint()
        ..color = const ui.Color(0xFF132238)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = ui.StrokeCap.butt,
    );

    void drawBand(double tLow, double tHigh, ui.Color color) {
      final a1 = angleFor(tHigh);
      final a2 = angleFor(tLow);
      final sweep = a2 - a1;
      if (sweep <= 0.001) {
        return;
      }
      canvas.drawArc(
        arcRect,
        a1,
        sweep,
        false,
        ui.Paint()
          ..color = color
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = strokeW - 2.0
          ..strokeCap = ui.StrokeCap.butt,
      );
    }

    // 3. Color-coded zones:
    //    - Bottom Red miss (0.00 .. yellowMin)
    //    - Lower Yellow (yellowMin .. greenMin)
    //    - GREEN Pinpoint Sweet Spot (greenMin .. greenMax)
    //    - Upper Yellow (greenMax .. yellowMax)
    //    - Power zone (yellowMax .. 1.00): cool cyan -> gold -> fiery max gas!
    drawBand(0.0, pitchMeter.yellowMin, const ui.Color(0xFFE03131));
    drawBand(pitchMeter.yellowMin, pitchMeter.greenMin, const ui.Color(0xFFF5B81D));
    drawBand(pitchMeter.greenMin, pitchMeter.greenMax, const ui.Color(0xFF28E065));
    drawBand(pitchMeter.greenMax, pitchMeter.yellowMax, const ui.Color(0xFFF5B81D));
    drawBand(pitchMeter.yellowMax, 0.72, const ui.Color(0xFF2665A8));
    drawBand(0.72, 0.90, const ui.Color(0xFFE68A1E));
    drawBand(0.90, 1.00, const ui.Color(0xFFE03E36));

    // 4. Live filled power bar (during risingPower) or locked power highlight.
    final activePowerT = stage == PitchMeterStage.risingPower
        ? pitchMeter.cursor
        : (MvpPitchMeter.greenCenter +
              pitchMeter.lockedPower * (1.0 - MvpPitchMeter.greenCenter));
    if (activePowerT > MvpPitchMeter.greenCenter) {
      drawBand(
        MvpPitchMeter.greenCenter,
        activePowerT,
        stage == PitchMeterStage.risingPower
            ? const ui.Color(0x66FFFFFF)
            : const ui.Color(0x38FFE866),
      );
    }

    // 5. Crisp white pinpoint tick at exact center of the green accuracy zone.
    _drawRadialTick(
      canvas,
      center: arcCenter,
      radius: arcRadius,
      angle: angleFor(MvpPitchMeter.greenCenter),
      halfLen: strokeW * 0.62,
      color: const ui.Color(0xFFFFFFFF),
      width: 2.6,
    );

    // 6. Locked power notch marker once Press 2 locks velocity/break.
    if (stage == PitchMeterStage.fallingAccuracy ||
        stage == PitchMeterStage.locked) {
      _drawRadialTick(
        canvas,
        center: arcCenter,
        radius: arcRadius,
        angle: angleFor(activePowerT),
        halfLen: strokeW * 0.72,
        color: const ui.Color(0xFFFFE566),
        width: 3.4,
      );
    }

    // 7. Bold sweeping MVP needle!
    final needleAngle = angleFor(pitchMeter.cursor);
    final needleOuter = ui.Offset(
      arcCenter.dx + math.cos(needleAngle) * (arcRadius + strokeW * 0.80),
      arcCenter.dy + math.sin(needleAngle) * (arcRadius + strokeW * 0.80),
    );
    final needleInner = ui.Offset(
      arcCenter.dx + math.cos(needleAngle) * (arcRadius - strokeW * 0.78),
      arcCenter.dy + math.sin(needleAngle) * (arcRadius - strokeW * 0.78),
    );
    canvas.drawLine(
      needleInner,
      needleOuter,
      ui.Paint()
        ..color = const ui.Color(0xEE080D16)
        ..strokeWidth = 7.0
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawLine(
      needleInner,
      needleOuter,
      ui.Paint()
        ..color = const ui.Color(0xFFFFFFFF)
        ..strokeWidth = 3.8
        ..strokeCap = ui.StrokeCap.round,
    );

    // 8. Stage / Result arcade callout pill next to the arc.
    final (String label, ui.Color badgeColor) = switch (stage) {
      PitchMeterStage.risingPower => ('POWER!', const ui.Color(0xFFFFD84D)),
      PitchMeterStage.fallingAccuracy => (
        'ACCURACY!',
        const ui.Color(0xFF42F57E),
      ),
      PitchMeterStage.locked => switch (pitchMeter.lastResult?.zone) {
        PitchMeterAccuracyZone.greenPerfect => (
          'PERFECT!',
          const ui.Color(0xFF39F278),
        ),
        PitchMeterAccuracyZone.yellowOkay => (
          'GOOD',
          const ui.Color(0xFFFFD84D),
        ),
        PitchMeterAccuracyZone.redMiss => (
          pitchMeter.lastResult!.isHangingMeatball ? 'MEATBALL!' : 'WILD!',
          const ui.Color(0xFFFF4D4D),
        ),
        null => ('LOCKED', const ui.Color(0xFFFFFFFF)),
      },
      PitchMeterStage.idle => ('', const ui.Color(0xFFFFFFFF)),
    };

    if (label.isNotEmpty) {
      final labelPos = ui.Offset(
        arcCenter.dx + arcRadius + strokeW * 0.55,
        arcCenter.dy - 14.0,
      );
      _drawArcadePill(canvas, labelPos, label, badgeColor);
    }
  }

  void _drawRadialTick(
    ui.Canvas canvas, {
    required ui.Offset center,
    required double radius,
    required double angle,
    required double halfLen,
    required ui.Color color,
    required double width,
  }) {
    final p1 = ui.Offset(
      center.dx + math.cos(angle) * (radius - halfLen),
      center.dy + math.sin(angle) * (radius - halfLen),
    );
    final p2 = ui.Offset(
      center.dx + math.cos(angle) * (radius + halfLen),
      center.dy + math.sin(angle) * (radius + halfLen),
    );
    canvas.drawLine(
      p1,
      p2,
      ui.Paint()
        ..color = const ui.Color(0xCC0A111D)
        ..strokeWidth = width + 2.4
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawLine(
      p1,
      p2,
      ui.Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = ui.StrokeCap.round,
    );
  }

  void _drawArcadePill(
    ui.Canvas canvas,
    ui.Offset origin,
    String text,
    ui.Color accent,
  ) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(textAlign: ui.TextAlign.center),
    )
      ..pushStyle(
        ui.TextStyle(
          color: accent,
          fontSize: 11.5,
          fontWeight: ui.FontWeight.w900,
          letterSpacing: 0.7,
        ),
      )
      ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: 96));

    final pillW = math.max(58.0, paragraph.maxIntrinsicWidth + 14.0);
    final pillH = paragraph.height + 8.0;
    final vpW = projection.viewportSize.x;
    final left = origin.dx.clamp(8.0, math.max(8.0, vpW - pillW - 8.0)).toDouble();
    final rect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(left, origin.dy, pillW, pillH),
      const ui.Radius.circular(5),
    );

    canvas.drawRRect(rect, ui.Paint()..color = const ui.Color(0xEB0A1322));
    canvas.drawRRect(
      rect,
      ui.Paint()
        ..color = accent
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawParagraph(
      paragraph,
      ui.Offset(left + (pillW - paragraph.width) * 0.5, origin.dy + 4.0),
    );
  }
}

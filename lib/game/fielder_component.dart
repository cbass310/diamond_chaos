import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// 32-bit shaded 2.5D fielder sprite synced to a [FielderState] from
/// [FieldingController]. Scales smoothly with perspective depth across the
/// infield (`1B`, `2B`, `SS`, `3B`) and outfield (`LF`, `CF`, `RF`).
class FielderComponent extends Component {
  FielderComponent({
    required this.projection,
    required this.fieldingController,
    required this.position,
    this.jerseyColor = const ui.Color(0xFFD13434),
    this.jerseyShadowColor = const ui.Color(0xFF911E1E),
    this.capColor = const ui.Color(0xFF1A2E66),
    this.jerseyColorCallback,
    this.jerseyShadowColorCallback,
    this.capColorCallback,
    super.priority = 8,
  });

  final FieldProjection projection;
  final FieldingController fieldingController;
  final FielderPosition position;
  final ui.Color jerseyColor;
  final ui.Color jerseyShadowColor;
  final ui.Color capColor;
  final ui.Color Function()? jerseyColorCallback;
  final ui.Color Function()? jerseyShadowColorCallback;
  final ui.Color Function()? capColorCallback;

  FielderState get state => fieldingController.fielderAt(position);

  @override
  void render(ui.Canvas canvas) {
    final fielder = state;
    final worldPos = fielder.currentPosition;
    if (!projection.isInFrontOfCamera(worldPos.y)) {
      return;
    }

    final feetPos = projection.projectVec3Offset(worldPos);
    final scale = projection.scaleAt(worldPos.y);
    final u = (scale * 0.86).clamp(2.2, 10.5);

    final activeJersey = jerseyColorCallback?.call() ?? jerseyColor;
    final activeShadow = jerseyShadowColorCallback?.call() ?? jerseyShadowColor;
    final activeCap = capColorCallback?.call() ?? capColor;

    final outlinePaint = ui.Paint()
      ..color = const ui.Color(0xDD111622)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(0.85, u * 0.13)
      ..strokeJoin = ui.StrokeJoin.round;

    final isActive = fieldingController.activeFielder == position &&
        fieldingController.phase != FieldingPhase.idle;
    final isHolder = fieldingController.ballHolder == position;

    // 1. Active / ball-holder ground ring underfoot for clear visual feedback.
    if (isActive || isHolder) {
      final ringColor = isHolder
          ? const ui.Color(0xF0FFE047)
          : const ui.Color(0xD656E0FF);
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
          width: u * 6.4,
          height: u * 2.1,
        ),
        ui.Paint()
          ..color = ringColor
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.4, u * 0.32),
      );
    }

    // 2. Grounded elliptical drop shadow.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
        width: u * 4.8,
        height: u * 1.45,
      ),
      ui.Paint()..color = const ui.Color(0x6C0B140C),
    );

    final isRunning = fielder.actionState == FielderActionState.pursuing ||
        fielder.actionState == FielderActionState.coveringBase;
    final stride = isRunning ? math.sin(fielder.animTime * 16.0) * u * 0.90 : 0.0;
    final bob = isRunning ? math.sin(fielder.animTime * 32.0).abs() * u * 0.35 : 0.0;

    final cx = feetPos.dx;
    final baseY = feetPos.dy - bob;

    // 3. Cleats, white socks + team stirrups, and shaded baseball pants.
    final cleatPaint = ui.Paint()..color = const ui.Color(0xFF1A1F28);
    final leftFootX = cx - u * 0.80 - stride * 0.32;
    final rightFootX = cx + u * 0.80 + stride * 0.32;

    for (final fx in [leftFootX, rightFootX]) {
      final cleat = ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(fx - u * 0.50, baseY - u * 0.72, u * 1.00, u * 0.72),
        ui.Radius.circular(u * 0.18),
      );
      canvas.drawRRect(cleat, cleatPaint);
      // Stirrup sock band.
      canvas.drawRect(
        ui.Rect.fromLTWH(fx - u * 0.42, baseY - u * 1.38, u * 0.84, u * 0.68),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(fx - u * 0.42, baseY - u * 1.38, u * 0.24, u * 0.68),
        ui.Paint()..color = activeCap,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(fx + u * 0.18, baseY - u * 1.38, u * 0.24, u * 0.68),
        ui.Paint()..color = activeCap,
      );
    }

    final leftPant = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 1.30, baseY - u * 3.15, u * 1.02, u * 1.85),
      ui.Radius.circular(u * 0.18),
    );
    final rightPant = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx + u * 0.28, baseY - u * 3.15, u * 1.02, u * 1.85),
      ui.Radius.circular(u * 0.18),
    );
    canvas.drawRRect(leftPant, ui.Paint()..color = const ui.Color(0xFFF3F1E9));
    canvas.drawRRect(rightPant, ui.Paint()..color = const ui.Color(0xFFC8C5BC));
    canvas.drawRRect(leftPant, outlinePaint);
    canvas.drawRRect(rightPant, outlinePaint);

    // 4. Layered 32-bit shaded jersey torso & belt.
    final torsoRect = ui.Rect.fromLTWH(
      cx - u * 1.65,
      baseY - u * 5.85,
      u * 3.30,
      u * 2.80,
    );
    final torsoRRect = ui.RRect.fromRectAndRadius(
      torsoRect,
      ui.Radius.circular(u * 0.36),
    );
    canvas.drawRRect(
      torsoRRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          torsoRect.topLeft,
          torsoRect.bottomRight,
          [activeJersey, activeShadow],
        ),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.45, baseY - u * 5.75, u * 2.90, u * 0.40),
      ui.Paint()..color = const ui.Color(0x36FFFFFF),
    );
    canvas.drawRRect(torsoRRect, outlinePaint);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.55, baseY - u * 3.25, u * 3.10, u * 0.36),
      ui.Paint()..color = activeCap,
    );

    // 5. Sleeve-striped throwing arm & glove arm with two-tone leather mitt.
    final throwArmLift = fielder.actionState == FielderActionState.throwing
        ? u * 2.2 * math.max(0.0, 1.0 - fielder.animTime * 2.5)
        : (isHolder ? u * 0.95 : 0.0);

    final throwArm = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 2.50, baseY - u * 5.45 - throwArmLift, u * 0.92, u * 1.85),
      ui.Radius.circular(u * 0.25),
    );
    canvas.drawRRect(throwArm, ui.Paint()..color = activeJersey);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 2.48, baseY - u * 4.45 - throwArmLift, u * 0.88, u * 0.25),
      ui.Paint()..color = activeCap,
    );
    canvas.drawRRect(throwArm, outlinePaint);

    final gloveArm = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx + u * 1.58, baseY - u * 5.35, u * 0.92, u * 1.65),
      ui.Radius.circular(u * 0.25),
    );
    canvas.drawRRect(gloveArm, ui.Paint()..color = activeShadow);
    canvas.drawRRect(gloveArm, outlinePaint);

    // Leather glove with tan pocket highlight.
    final gloveCenter = ui.Offset(cx + u * 2.08, baseY - u * 3.55);
    final gloveR = math.max(1.6, u * 0.74);
    canvas.drawCircle(
      gloveCenter,
      gloveR,
      ui.Paint()..color = const ui.Color(0xFF7B441C),
    );
    canvas.drawCircle(
      gloveCenter + ui.Offset(-gloveR * 0.18, -gloveR * 0.18),
      gloveR * 0.45,
      ui.Paint()..color = const ui.Color(0xFFB3703B),
    );
    canvas.drawCircle(gloveCenter, gloveR, outlinePaint);

    // 6. Shaded skin head & fitted cap with angled bill.
    final headCenter = ui.Offset(cx, baseY - u * 6.75);
    final headR = math.max(2.0, u * 1.00);
    canvas.drawCircle(
      headCenter,
      headR,
      ui.Paint()..color = const ui.Color(0xFFF2C296),
    );
    canvas.drawCircle(headCenter, headR, outlinePaint);

    final capCrown = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 1.18, baseY - u * 8.00, u * 2.36, u * 1.02),
      ui.Radius.circular(u * 0.40),
    );
    canvas.drawRRect(capCrown, ui.Paint()..color = activeCap);
    canvas.drawRRect(capCrown, outlinePaint);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.35, baseY - u * 7.12, u * 2.70, u * 0.34),
      ui.Paint()
        ..color = ui.Color.lerp(activeCap, const ui.Color(0xFF060A14), 0.35)!,
    );

    // 7. On-Fielder MVP Hold-to-Throw Accuracy Meter floating directly above
    //    the fielder who scooped the ball!
    final showOnFieldMeter =
        isHolder &&
        (fieldingController.phase == FieldingPhase.chargingThrow ||
            fieldingController.phase == FieldingPhase.throwInFlight);
    if (showOnFieldMeter) {
      _renderOnFieldThrowMeter(canvas, cx, baseY - u * 9.3);
    }
  }

  void _renderOnFieldThrowMeter(ui.Canvas canvas, double cx, double anchorY) {
    final vp = projection.viewportSize;
    final barW = (vp.x * 0.072).clamp(66.0, 96.0).toDouble();
    const barH = 12.0;

    final left = (cx - barW * 0.5)
        .clamp(12.0, math.max(12.0, vp.x - barW - 12.0))
        .toDouble();
    final top = (anchorY - barH)
        .clamp(28.0, math.max(28.0, vp.y - barH - 24.0))
        .toDouble();
    final barRect = ui.Rect.fromLTWH(left, top, barW, barH);

    final greenStart = FieldingController.greenZoneMin;
    final greenEnd = FieldingController.greenZoneMax;
    final fillVal = fieldingController.throwMeterValue.clamp(0.0, 1.0);
    final isCharging = fieldingController.isChargingThrow;
    final targetLabel = fieldingController.targetThrowBase.label;

    // Dark drop shadow + outer frame.
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(barRect.inflate(2.5), const ui.Radius.circular(4)),
      ui.Paint()..color = const ui.Color(0xE8070D18),
    );

    // Left yellow/amber underthrow zone (0.0 .. greenStart).
    canvas.drawRect(
      ui.Rect.fromLTWH(left, top, barW * greenStart, barH),
      ui.Paint()..color = const ui.Color(0xFFD99A1E),
    );
    // Crisp GREEN laser throw zone (greenStart .. greenEnd).
    canvas.drawRect(
      ui.Rect.fromLTWH(
        left + barW * greenStart,
        top,
        barW * (greenEnd - greenStart),
        barH,
      ),
      ui.Paint()..color = const ui.Color(0xFF28E065),
    );
    // Right RED overthrow zone (greenEnd .. 1.0).
    canvas.drawRect(
      ui.Rect.fromLTWH(
        left + barW * greenEnd,
        top,
        barW * (1.0 - greenEnd),
        barH,
      ),
      ui.Paint()..color = const ui.Color(0xFFE03131),
    );

    // Live charge fill overlay + bright white indicator needle.
    if (fillVal > 0.0) {
      canvas.drawRect(
        ui.Rect.fromLTWH(left, top, barW * fillVal, barH),
        ui.Paint()..color = const ui.Color(0x8CFFFFFF),
      );
      final needleX = left + barW * fillVal;
      canvas.drawLine(
        ui.Offset(needleX, top - 3.0),
        ui.Offset(needleX, top + barH + 3.0),
        ui.Paint()
          ..color = const ui.Color(0xFF0A101A)
          ..strokeWidth = 4.2
          ..strokeCap = ui.StrokeCap.round,
      );
      canvas.drawLine(
        ui.Offset(needleX, top - 2.0),
        ui.Offset(needleX, top + barH + 2.0),
        ui.Paint()
          ..color = const ui.Color(0xFFFFFFFF)
          ..strokeWidth = 2.2
          ..strokeCap = ui.StrokeCap.round,
      );
    }

    // Crisp border around the meter bar.
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(barRect, const ui.Radius.circular(2.5)),
      ui.Paint()
        ..color = isCharging
            ? const ui.Color(0xFFFFE566)
            : const ui.Color(0xFFFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Compact target-base callout directly above the bar (`-> 1B`, `-> 2B`, etc.).
    final tagText = fieldingController.phase == FieldingPhase.throwInFlight
        ? 'TO $targetLabel!'
        : (isCharging ? 'RELEASE -> $targetLabel' : 'HOLD 1-4 -> $targetLabel');
    final pBuilder = ui.ParagraphBuilder(
      ui.ParagraphStyle(textAlign: ui.TextAlign.center),
    )
      ..pushStyle(
        ui.TextStyle(
          color: isCharging
              ? const ui.Color(0xFFFFE566)
              : const ui.Color(0xFFFFFFFF),
          fontSize: 9.5,
          fontWeight: ui.FontWeight.w900,
          letterSpacing: 0.5,
        ),
      )
      ..addText(tagText);
    final para = pBuilder.build()
      ..layout(const ui.ParagraphConstraints(width: 120));
    final pillW = math.max(barW, para.maxIntrinsicWidth + 10.0);
    final pillLeft = (cx - pillW * 0.5)
        .clamp(8.0, math.max(8.0, vp.x - pillW - 8.0))
        .toDouble();
    final pillTop = top - para.height - 6.0;
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(pillLeft, pillTop, pillW, para.height + 4.0),
        const ui.Radius.circular(4),
      ),
      ui.Paint()..color = const ui.Color(0xE00A1322),
    );
    canvas.drawParagraph(
      para,
      ui.Offset(pillLeft + (pillW - para.width) * 0.5, pillTop + 2.0),
    );
  }
}

/// 32-bit shaded batter-runner sprite sprinting down the 1st-base line during
/// active fielding plays so the player can visually judge the throw race to 1B.
class BatterRunnerComponent extends Component {
  BatterRunnerComponent({
    required this.projection,
    required this.fieldingController,
    this.jerseyColor = const ui.Color(0xFF1F5EAD),
    this.helmetColor = const ui.Color(0xFF112C59),
    this.jerseyColorCallback,
    this.helmetColorCallback,
    super.priority = 12,
  });

  final FieldProjection projection;
  final FieldingController fieldingController;
  final ui.Color jerseyColor;
  final ui.Color helmetColor;
  final ui.Color Function()? jerseyColorCallback;
  final ui.Color Function()? helmetColorCallback;

  double _runClock = 0.0;

  @override
  void update(double dt) {
    super.update(dt);
    if (fieldingController.phase == FieldingPhase.idle) {
      _runClock = 0.0;
    } else if (!fieldingController.runnerReachedFirst) {
      _runClock += dt;
    }
  }

  @override
  void render(ui.Canvas canvas) {
    if (fieldingController.phase == FieldingPhase.idle ||
        fieldingController.runnerProgress <= 0.01) {
      return;
    }

    final pos = fieldingController.runnerPosition;
    if (!projection.isInFrontOfCamera(pos.y)) {
      return;
    }

    final feetPos = projection.projectVec3Offset(pos);
    final scale = projection.scaleAt(pos.y);
    final u = (scale * 0.80).clamp(2.4, 10.0);

    final activeJersey = jerseyColorCallback?.call() ?? jerseyColor;
    final activeHelmet = helmetColorCallback?.call() ?? helmetColor;
    final outlinePaint = ui.Paint()
      ..color = const ui.Color(0xDD111622)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(0.9, u * 0.13);

    final stride = fieldingController.runnerReachedFirst
        ? 0.0
        : math.sin(_runClock * 18.0) * u * 0.95;

    // Ground drop shadow.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
        width: u * 4.8,
        height: u * 1.4,
      ),
      ui.Paint()..color = const ui.Color(0x6C120E08),
    );

    final cx = feetPos.dx;
    final baseY = feetPos.dy;

    // Legs, stirrups & pants.
    final leg1 = ui.Rect.fromLTWH(cx - u * 1.15 - stride * 0.35, baseY - u * 2.85, u * 0.95, u * 2.15);
    final leg2 = ui.Rect.fromLTWH(cx + u * 0.20 + stride * 0.35, baseY - u * 2.85, u * 0.95, u * 2.15);
    canvas.drawRect(leg1, ui.Paint()..color = const ui.Color(0xFFF4F2EA));
    canvas.drawRect(leg2, ui.Paint()..color = const ui.Color(0xFFC8C6BC));
    canvas.drawRect(
      ui.Rect.fromLTWH(leg1.left, baseY - u * 0.85, leg1.width, u * 0.45),
      ui.Paint()..color = activeHelmet,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(leg2.left, baseY - u * 0.85, leg2.width, u * 0.45),
      ui.Paint()..color = activeHelmet,
    );
    canvas.drawRect(leg1, outlinePaint);
    canvas.drawRect(leg2, outlinePaint);

    // Jersey & batting helmet.
    final torso = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 1.55, baseY - u * 5.55, u * 3.10, u * 2.75),
      ui.Radius.circular(u * 0.34),
    );
    canvas.drawRRect(torso, ui.Paint()..color = activeJersey);
    canvas.drawRRect(torso, outlinePaint);

    final headCenter = ui.Offset(cx, baseY - u * 6.45);
    final headR = math.max(1.9, u * 0.96);
    canvas.drawCircle(headCenter, headR, ui.Paint()..color = const ui.Color(0xFFF2C296));
    canvas.drawCircle(headCenter, headR, outlinePaint);

    final helmet = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 1.22, baseY - u * 7.65, u * 2.44, u * 1.12),
      ui.Radius.circular(u * 0.45),
    );
    canvas.drawRRect(helmet, ui.Paint()..color = activeHelmet);
    canvas.drawRRect(helmet, outlinePaint);
  }
}

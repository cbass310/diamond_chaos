import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// Animation state of the 32-bit shaded batter sprite.
enum BatterAnimState {
  idle,
  loading,
  swinging,
  followThrough,
}

/// 32-bit shaded 2.5D batter sprite positioned prominently in the foreground
/// batter's box beside home plate, synced to Load-and-Fire coiling and
/// Contact/Power swing animations.
class BatterComponent extends Component {
  BatterComponent({
    required this.projection,
    this.handedness = BatterHandedness.right,
    this.jerseyColor = const ui.Color(0xFF1F5EAD),
    this.jerseyShadowColor = const ui.Color(0xFF133A70),
    this.helmetColor = const ui.Color(0xFF112C59),
    this.jerseyColorCallback,
    this.jerseyShadowColorCallback,
    this.helmetColorCallback,
    super.priority = 15,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Batter handedness (places sprite in 3B box for righty, 1B box for lefty).
  final BatterHandedness handedness;

  /// Fallback primary batter jersey color.
  final ui.Color jerseyColor;

  /// Fallback darker shaded jersey tone for 32-bit depth.
  final ui.Color jerseyShadowColor;

  /// Fallback batting helmet & stirrup accent color.
  final ui.Color helmetColor;

  /// Optional dynamic callback for the active batting team's jersey color.
  final ui.Color Function()? jerseyColorCallback;

  /// Optional dynamic callback for the active batting team's jersey shadow.
  final ui.Color Function()? jerseyShadowColorCallback;

  /// Optional dynamic callback for the active batting team's helmet/accent.
  final ui.Color Function()? helmetColorCallback;

  BatterAnimState _animState = BatterAnimState.idle;
  bool _isPowerSwing = false;
  double _animTime = 0.0;
  double _swingDuration = 0.22;
  double _followThroughDuration = 0.36;
  double _idleTime = 0.0;

  BatterAnimState get animState => _animState;
  bool get isPowerSwing => _isPowerSwing;

  /// Normalized progress (`0..1`) of the current load/swing/follow-through phase.
  double get animProgress {
    switch (_animState) {
      case BatterAnimState.idle:
        return 0.0;
      case BatterAnimState.loading:
        return (_animTime / 0.25).clamp(0.0, 1.0);
      case BatterAnimState.swinging:
        return (_animTime / _swingDuration).clamp(0.0, 1.0);
      case BatterAnimState.followThrough:
        return (_animTime / _followThroughDuration).clamp(0.0, 1.0);
    }
  }

  /// Enters the coiled Load-and-Fire stride pose before firing the swing.
  void triggerLoad() {
    if (_animState == BatterAnimState.idle ||
        _animState == BatterAnimState.loading) {
      _animState = BatterAnimState.loading;
      _animTime = 0.0;
    }
  }

  /// Triggers a contact or power swing animation.
  void triggerSwing({bool powerSwing = false}) {
    _isPowerSwing = powerSwing;
    _swingDuration = powerSwing ? 0.14 : 0.16;
    _followThroughDuration = powerSwing ? 0.44 : 0.34;
    _animState = BatterAnimState.swinging;
    _animTime = 0.0;
  }

  /// Returns the batter immediately to the ready batting stance.
  void resetToIdle() {
    _animState = BatterAnimState.idle;
    _isPowerSwing = false;
    _animTime = 0.0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _idleTime += dt;

    switch (_animState) {
      case BatterAnimState.idle:
        break;
      case BatterAnimState.loading:
        _animTime += dt;
      case BatterAnimState.swinging:
        _animTime += dt;
        if (_animTime >= _swingDuration) {
          _animState = BatterAnimState.followThrough;
          _animTime = 0.0;
        }
      case BatterAnimState.followThrough:
        _animTime += dt;
        if (_animTime >= _followThroughDuration) {
          resetToIdle();
        }
    }
  }

  @override
  void render(ui.Canvas canvas) {
    final side = handedness == BatterHandedness.right ? -1.0 : 1.0;
    const worldY = -0.35;
    final worldX = side * 2.55;

    final feetPos = projection.projectOffset(worldX, worldY, 0.0);
    final scale = projection.scaleAt(worldY);
    // Large, crisp foreground scale in batting view; scales down smoothly on
    // high broadcast camera during ballInPlay.
    final u = (scale * 0.40).clamp(3.2, 30.0);

    final activeJersey = jerseyColorCallback?.call() ?? jerseyColor;
    final activeShadow = jerseyShadowColorCallback?.call() ?? jerseyShadowColor;
    final activeHelmet = helmetColorCallback?.call() ?? helmetColor;

    final outlinePaint = ui.Paint()
      ..color = const ui.Color(0xE6111622)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, u * 0.12)
      ..strokeJoin = ui.StrokeJoin.round;

    final cx = feetPos.dx;
    final baseY = feetPos.dy;

    final breathe = _animState == BatterAnimState.idle
        ? math.sin(_idleTime * 3.8) * u * 0.10
        : 0.0;
    final loadCoil = _animState == BatterAnimState.loading
        ? side * u * 0.52 * animProgress
        : 0.0;
    final loadCrouch = _animState == BatterAnimState.loading
        ? u * 0.38 * animProgress
        : 0.0;
    final swingTwist = switch (_animState) {
      BatterAnimState.idle => 0.0,
      BatterAnimState.loading => loadCoil,
      BatterAnimState.swinging =>
        -side * u * 0.65 * math.sin(animProgress * math.pi * 0.85),
      BatterAnimState.followThrough =>
        -side * u * 0.48 * (1.0 - animProgress * 0.65),
    };
    final strideForward = switch (_animState) {
      BatterAnimState.idle => 0.0,
      BatterAnimState.loading => -side * u * 0.22 * animProgress,
      BatterAnimState.swinging => -side * u * 0.45 * animProgress,
      BatterAnimState.followThrough => -side * u * 0.45,
    };

    // 1. Grounded elliptical drop shadow (layered soft penumbra + core).
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(cx, baseY + u * 0.25),
        width: u * 6.0,
        height: u * 1.65,
      ),
      ui.Paint()..color = const ui.Color(0x450B0E12),
    );
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(cx, baseY + u * 0.18),
        width: u * 4.5,
        height: u * 1.15,
      ),
      ui.Paint()..color = const ui.Color(0x780A0D11),
    );

    if (_animState == BatterAnimState.loading) {
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(cx, baseY + u * 0.20),
          width: u * (5.6 + animProgress * 1.1),
          height: u * 1.55,
        ),
        ui.Paint()
          ..color = const ui.Color(0xDDFFE14D)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.8, u * 0.14),
      );
    }

    // 2. Athletic batting stance legs: cleats, white sanitary socks, team stirrups,
    //    and tapered shaded baseball trousers.
    final backFootX = cx + side * u * 1.15;
    final frontFootX = cx - side * u * 1.05 + strideForward;

    _drawBatterLeg(
      canvas,
      footCenterX: backFootX,
      baseY: baseY,
      hipCenterX: cx + side * u * 0.72 + swingTwist * 0.4,
      hipY: baseY - u * 4.25 + loadCrouch * 0.65,
      u: u,
      stirrupColor: activeHelmet,
      outlinePaint: outlinePaint,
      isBackLeg: true,
    );
    _drawBatterLeg(
      canvas,
      footCenterX: frontFootX,
      baseY: baseY + u * 0.08,
      hipCenterX: cx - side * u * 0.68 + swingTwist * 0.4,
      hipY: baseY - u * 4.20 + loadCrouch * 0.65,
      u: u,
      stirrupColor: activeHelmet,
      outlinePaint: outlinePaint,
      isBackLeg: false,
    );

    // 3. Broad-shouldered athletic jersey torso with sleeve stripes & collar trim.
    final torsoTop = baseY - u * 8.15 + breathe + loadCrouch;
    final torsoBottom = baseY - u * 4.05 + loadCrouch * 0.65;
    final torsoCenterX = cx + swingTwist;

    final torsoPath = ui.Path()
      ..moveTo(torsoCenterX - u * 2.05, torsoTop + u * 0.55)
      ..quadraticBezierTo(
        torsoCenterX - u * 1.85,
        torsoTop,
        torsoCenterX - u * 1.15,
        torsoTop,
      )
      ..lineTo(torsoCenterX + u * 1.15, torsoTop)
      ..quadraticBezierTo(
        torsoCenterX + u * 1.85,
        torsoTop,
        torsoCenterX + u * 2.05,
        torsoTop + u * 0.55,
      )
      ..lineTo(torsoCenterX + u * 1.72, torsoBottom)
      ..lineTo(torsoCenterX - u * 1.72, torsoBottom)
      ..close();

    final torsoBounds = ui.Rect.fromLTRB(
      torsoCenterX - u * 2.05,
      torsoTop,
      torsoCenterX + u * 2.05,
      torsoBottom,
    );
    canvas.drawPath(
      torsoPath,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          torsoBounds.topLeft,
          torsoBounds.bottomRight,
          [activeJersey, activeShadow],
        ),
    );
    // Top shoulder specular sheen & collar trim.
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(
          torsoCenterX - u * 1.65,
          torsoTop + u * 0.12,
          u * 3.3,
          u * 0.46,
        ),
        ui.Radius.circular(u * 0.2),
      ),
      ui.Paint()..color = const ui.Color(0x38FFFFFF),
    );
    // Collar V-piping.
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(
          torsoCenterX - u * 0.65,
          torsoTop - u * 0.04,
          u * 1.3,
          u * 0.34,
        ),
        ui.Radius.circular(u * 0.15),
      ),
      ui.Paint()..color = activeHelmet,
    );
    // Gold-trimmed jersey back number block.
    final numRect = ui.Rect.fromLTWH(
      torsoCenterX - u * 0.72,
      torsoTop + u * 1.15,
      u * 1.44,
      u * 1.75,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(numRect, ui.Radius.circular(u * 0.18)),
      ui.Paint()..color = const ui.Color(0xFFFFD84D),
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        numRect.deflate(u * 0.16),
        ui.Radius.circular(u * 0.12),
      ),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    // Subtle jersey number split bar so it reads like a real 2-digit number.
    canvas.drawRect(
      ui.Rect.fromLTWH(
        torsoCenterX - u * 0.08,
        numRect.top + u * 0.2,
        u * 0.16,
        numRect.height - u * 0.4,
      ),
      ui.Paint()..color = activeShadow,
    );
    canvas.drawPath(torsoPath, outlinePaint);

    // Belt + buckle.
    final beltRect = ui.Rect.fromLTWH(
      torsoCenterX - u * 1.74,
      torsoBottom - u * 0.44,
      u * 3.48,
      u * 0.46,
    );
    canvas.drawRect(beltRect, ui.Paint()..color = activeHelmet);
    canvas.drawRect(
      ui.Rect.fromCenter(
        center: beltRect.center,
        width: u * 0.56,
        height: u * 0.36,
      ),
      ui.Paint()..color = const ui.Color(0xFFE7C25B),
    );
    canvas.drawRect(beltRect, outlinePaint);

    // 4. Shaded neck, skin head & glossy batting helmet with earflap & brim.
    canvas.drawRect(
      ui.Rect.fromCenter(
        center: ui.Offset(torsoCenterX, torsoTop - u * 0.18),
        width: u * 0.95,
        height: u * 0.55,
      ),
      ui.Paint()..color = const ui.Color(0xFFD59668),
    );

    final headRect = ui.Rect.fromLTWH(
      torsoCenterX - u * 1.05,
      torsoTop - u * 2.10,
      u * 2.10,
      u * 1.98,
    );
    final headRRect = ui.RRect.fromRectAndRadius(
      headRect,
      ui.Radius.circular(u * 0.62),
    );
    canvas.drawRRect(
      headRRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          headRect.topLeft,
          headRect.bottomRight,
          const [ui.Color(0xFFF6C69B), ui.Color(0xFFD19364)],
        ),
    );
    canvas.drawRRect(headRRect, outlinePaint);

    // Glossy helmet shell + protective earflap facing the pitcher.
    final helmetRect = ui.Rect.fromLTWH(
      torsoCenterX - u * 1.30,
      torsoTop - u * 2.82,
      u * 2.60,
      u * 1.52,
    );
    final helmetRRect = ui.RRect.fromRectAndRadius(
      helmetRect,
      ui.Radius.circular(u * 0.72),
    );
    canvas.drawRRect(
      helmetRRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          helmetRect.topCenter,
          helmetRect.bottomCenter,
          [
            ui.Color.lerp(activeHelmet, const ui.Color(0xFFFFFFFF), 0.16)!,
            activeHelmet,
          ],
        ),
    );
    // Earflap on pitcher-facing side (plate side).
    final earflapX = -side > 0 ? torsoCenterX + u * 0.65 : torsoCenterX - u * 1.25;
    final earflapRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(earflapX, torsoTop - u * 1.60, u * 0.62, u * 0.85),
      ui.Radius.circular(u * 0.25),
    );
    canvas.drawRRect(earflapRect, ui.Paint()..color = activeHelmet);
    canvas.drawRRect(earflapRect, outlinePaint);
    canvas.drawRRect(helmetRRect, outlinePaint);

    // Helmet gloss highlight.
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(
          torsoCenterX - u * 0.85,
          torsoTop - u * 2.58,
          u * 1.35,
          u * 0.30,
        ),
        ui.Radius.circular(u * 0.15),
      ),
      ui.Paint()..color = const ui.Color(0x66FFFFFF),
    );
    // Angled batting helmet brim facing home plate.
    final brimRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(
        torsoCenterX + (-side > 0 ? u * 0.72 : -u * 1.88),
        torsoTop - u * 1.72,
        u * 1.16,
        u * 0.42,
      ),
      ui.Radius.circular(u * 0.18),
    );
    canvas.drawRRect(
      brimRect,
      ui.Paint()
        ..color = ui.Color.lerp(activeHelmet, const ui.Color(0xFF05080F), 0.42)!,
    );
    canvas.drawRRect(brimRect, outlinePaint);

    // 5. Sleeves with contrast stripes, articulated forearms, batting gloves &
    //    tapered 32-bit shaded maple bat.
    final backShoulder = ui.Offset(
      torsoCenterX + side * u * 1.65,
      torsoTop + u * 0.92,
    );
    final frontShoulder = ui.Offset(
      torsoCenterX - side * u * 1.65,
      torsoTop + u * 0.92,
    );

    final ui.Offset handsOrigin;
    final double batAngle;
    switch (_animState) {
      case BatterAnimState.idle:
        final waggle = math.sin(_idleTime * 4.8) * 0.08;
        handsOrigin = ui.Offset(
          torsoCenterX + side * u * 0.95,
          torsoTop + u * 1.05 + math.sin(_idleTime * 4.8) * u * 0.08,
        );
        batAngle = side < 0 ? (-2.18 + waggle) : (-0.96 - waggle);
      case BatterAnimState.loading:
        final coil = animProgress * 0.36;
        handsOrigin = ui.Offset(
          torsoCenterX + side * u * (1.05 + 0.35 * animProgress),
          torsoTop + u * (1.00 - 0.15 * animProgress),
        );
        batAngle = side < 0 ? (-2.30 - coil) : (-0.84 + coil);
      case BatterAnimState.swinging:
        final p = animProgress;
        handsOrigin = ui.Offset(
          torsoCenterX + side * u * (1.15 - 2.65 * p),
          torsoTop + u * (1.10 + 0.45 * math.sin(p * math.pi)),
        );
        batAngle = side < 0 ? (-2.55 + p * 3.45) : (-0.59 - p * 3.45);
      case BatterAnimState.followThrough:
        final p = animProgress;
        handsOrigin = ui.Offset(
          torsoCenterX - side * u * (1.55 + 0.25 * p),
          torsoTop + u * (0.95 - 0.45 * p),
        );
        batAngle = side < 0 ? (0.90 + p * 0.55) : (-4.04 - p * 0.55);
    }

    _drawBatterArm(
      canvas,
      shoulder: backShoulder,
      hand: handsOrigin,
      u: u,
      sleeveColor: activeShadow,
      stripeColor: activeHelmet,
      outlinePaint: outlinePaint,
    );
    _drawBatterArm(
      canvas,
      shoulder: frontShoulder,
      hand: handsOrigin,
      u: u,
      sleeveColor: activeJersey,
      stripeColor: activeHelmet,
      outlinePaint: outlinePaint,
    );

    final batLength = u * 5.25;
    final batDir = ui.Offset(math.cos(batAngle), math.sin(batAngle));
    final batPerp = ui.Offset(-batDir.dy, batDir.dx);
    final batKnob = handsOrigin - batDir * (u * 0.36);
    final batTip = handsOrigin + batDir * batLength;

    // Fast, crisp multi-layered bat swing arc across home plate!
    if (_animState == BatterAnimState.swinging ||
        (_animState == BatterAnimState.followThrough && animProgress < 0.35)) {
      final fade = _animState == BatterAnimState.swinging
          ? (1.0 - animProgress * 0.45)
          : (1.0 - animProgress / 0.35) * 0.55;
      final outerColor = _isPowerSwing
          ? ui.Color.from(alpha: fade * 0.85, red: 1.0, green: 0.72, blue: 0.12)
          : ui.Color.from(alpha: fade * 0.72, red: 0.45, green: 0.92, blue: 1.0);
      final coreColor = ui.Color.from(
        alpha: fade * 0.95,
        red: 1.0,
        green: 0.99,
        blue: 0.92,
      );
      final sweepSpan = _animState == BatterAnimState.swinging ? 1.55 : 1.10;
      final startAngle = batAngle - (side < 0 ? sweepSpan : -sweepSpan);
      final sweep = side < 0 ? sweepSpan : -sweepSpan;

      // Outer glowing ribbon trail.
      canvas.drawArc(
        ui.Rect.fromCircle(center: handsOrigin, radius: batLength * 0.88),
        startAngle,
        sweep,
        false,
        ui.Paint()
          ..color = outerColor
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = _isPowerSwing ? u * 1.35 : u * 0.88
          ..strokeCap = ui.StrokeCap.round,
      );
      // Inner white-hot bat-barrel core streak.
      canvas.drawArc(
        ui.Rect.fromCircle(center: handsOrigin, radius: batLength * 0.92),
        batAngle - (side < 0 ? sweepSpan * 0.65 : -sweepSpan * 0.65),
        side < 0 ? sweepSpan * 0.65 : -sweepSpan * 0.65,
        false,
        ui.Paint()
          ..color = coreColor
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = _isPowerSwing ? u * 0.48 : u * 0.32
          ..strokeCap = ui.StrokeCap.round,
      );
    }

    // Tapered 32-bit shaded maple bat (thin handle -> thick sweet-spot barrel).
    final handleHalfW = math.max(1.2, u * 0.18);
    final barrelHalfW = math.max(2.3, u * 0.42);
    final batPath = ui.Path()
      ..moveTo(batKnob.dx - batPerp.dx * handleHalfW, batKnob.dy - batPerp.dy * handleHalfW)
      ..lineTo(batTip.dx - batPerp.dx * barrelHalfW, batTip.dy - batPerp.dy * barrelHalfW)
      ..quadraticBezierTo(
        batTip.dx + batDir.dx * u * 0.25,
        batTip.dy + batDir.dy * u * 0.25,
        batTip.dx + batPerp.dx * barrelHalfW,
        batTip.dy + batPerp.dy * barrelHalfW,
      )
      ..lineTo(batKnob.dx + batPerp.dx * handleHalfW, batKnob.dy + batPerp.dy * handleHalfW)
      ..close();

    canvas.drawPath(
      batPath,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          batKnob,
          batTip,
          const [
            ui.Color(0xFF282B33), // taped grip
            ui.Color(0xFFC98F49), // maple taper
            ui.Color(0xFFF0C67F), // sunlit barrel
          ],
          const [0.0, 0.28, 1.0],
        ),
    );
    // Specular streak along barrel edge.
    canvas.drawLine(
      handsOrigin + batDir * (batLength * 0.35) - batPerp * (barrelHalfW * 0.42),
      batTip - batDir * (u * 0.25) - batPerp * (barrelHalfW * 0.42),
      ui.Paint()
        ..color = const ui.Color(0x66FFFFFF)
        ..strokeWidth = math.max(1.0, u * 0.14)
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawPath(batPath, outlinePaint);

    // Batting gloves gripping handle.
    canvas.drawCircle(
      handsOrigin,
      math.max(2.0, u * 0.48),
      ui.Paint()..color = const ui.Color(0xFFF7F7FA),
    );
    canvas.drawCircle(
      handsOrigin,
      math.max(2.0, u * 0.48),
      outlinePaint,
    );
  }

  void _drawBatterLeg(
    ui.Canvas canvas, {
    required double footCenterX,
    required double baseY,
    required double hipCenterX,
    required double hipY,
    required double u,
    required ui.Color stirrupColor,
    required ui.Paint outlinePaint,
    required bool isBackLeg,
  }) {
    final sockTopY = baseY - u * 1.55;
    final legMidX = (footCenterX + hipCenterX) * 0.5;

    // Tapered trouser from hip to below knee.
    final pantPath = ui.Path()
      ..moveTo(hipCenterX - u * 0.74, hipY)
      ..lineTo(hipCenterX + u * 0.74, hipY)
      ..lineTo(legMidX + u * 0.58, sockTopY + u * 0.15)
      ..lineTo(legMidX - u * 0.58, sockTopY + u * 0.15)
      ..close();
    canvas.drawPath(
      pantPath,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(hipCenterX - u * 0.7, hipY),
          ui.Offset(hipCenterX + u * 0.7, sockTopY),
          isBackLeg
              ? const [ui.Color(0xFFE5E2D8), ui.Color(0xFFB7B4A8)]
              : const [ui.Color(0xFFF8F6EE), ui.Color(0xFFCBC8BE)],
        ),
    );
    canvas.drawPath(pantPath, outlinePaint);

    // White sanitary sock + classic colored baseball stirrup!
    final sockRect = ui.Rect.fromLTWH(
      footCenterX - u * 0.48,
      sockTopY,
      u * 0.96,
      u * 0.85,
    );
    canvas.drawRect(sockRect, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    // Team-colored stirrup straps framing the white sanitary sock.
    canvas.drawRect(
      ui.Rect.fromLTWH(sockRect.left, sockRect.top, u * 0.24, sockRect.height),
      ui.Paint()..color = stirrupColor,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(
        sockRect.right - u * 0.24,
        sockRect.top,
        u * 0.24,
        sockRect.height,
      ),
      ui.Paint()..color = stirrupColor,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(
        sockRect.left,
        sockRect.bottom - u * 0.24,
        sockRect.width,
        u * 0.24,
      ),
      ui.Paint()..color = stirrupColor,
    );
    canvas.drawRect(sockRect, outlinePaint);

    // Cleat with white sole accent.
    final cleatRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(
        footCenterX - u * 0.68,
        baseY - u * 0.72,
        u * 1.38,
        u * 0.72,
      ),
      ui.Radius.circular(u * 0.22),
    );
    canvas.drawRRect(cleatRect, ui.Paint()..color = const ui.Color(0xFF1A1F28));
    canvas.drawRect(
      ui.Rect.fromLTWH(
        footCenterX - u * 0.62,
        baseY - u * 0.16,
        u * 1.24,
        u * 0.14,
      ),
      ui.Paint()..color = const ui.Color(0xFFE0E4EC),
    );
    canvas.drawRRect(cleatRect, outlinePaint);
  }

  void _drawBatterArm(
    ui.Canvas canvas, {
    required ui.Offset shoulder,
    required ui.Offset hand,
    required double u,
    required ui.Color sleeveColor,
    required ui.Color stripeColor,
    required ui.Paint outlinePaint,
  }) {
    final elbow = ui.Offset.lerp(shoulder, hand, 0.48)! + ui.Offset(0, u * 0.32);

    // Jersey sleeve (shoulder -> elbow) with contrast stripe cuff.
    canvas.drawLine(
      shoulder,
      elbow,
      ui.Paint()
        ..color = const ui.Color(0xE6111622)
        ..strokeWidth = math.max(3.2, u * 1.18)
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawLine(
      shoulder,
      elbow,
      ui.Paint()
        ..color = sleeveColor
        ..strokeWidth = math.max(2.2, u * 0.94)
        ..strokeCap = ui.StrokeCap.round,
    );
    final cuffStart = ui.Offset.lerp(shoulder, elbow, 0.78)!;
    canvas.drawLine(
      cuffStart,
      elbow,
      ui.Paint()
        ..color = stripeColor
        ..strokeWidth = math.max(2.0, u * 0.92)
        ..strokeCap = ui.StrokeCap.butt,
    );

    // Forearm (elbow -> hand).
    canvas.drawLine(
      elbow,
      hand,
      ui.Paint()
        ..color = const ui.Color(0xE6111622)
        ..strokeWidth = math.max(2.6, u * 0.84)
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawLine(
      elbow,
      hand,
      ui.Paint()
        ..color = const ui.Color(0xFFEAB485)
        ..strokeWidth = math.max(1.8, u * 0.64)
        ..strokeCap = ui.StrokeCap.round,
    );
  }
}

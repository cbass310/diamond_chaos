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

/// 32-bit shaded 2.5D batter sprite positioned in the batter's box beside home
/// plate, synced to Load-and-Fire coiling and Contact/Power swing animations.
class BatterComponent extends Component {
  BatterComponent({
    required this.projection,
    this.handedness = BatterHandedness.right,
    this.jerseyColor = const ui.Color(0xFF1F5EAD),
    this.jerseyShadowColor = const ui.Color(0xFF133A70),
    this.helmetColor = const ui.Color(0xFF112C59),
    super.priority = 15,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Batter handedness (places sprite in 3B box for righty, 1B box for lefty).
  final BatterHandedness handedness;

  /// Primary batter jersey color.
  final ui.Color jerseyColor;

  /// Darker shaded jersey tone for 32-bit depth.
  final ui.Color jerseyShadowColor;

  /// Batting helmet color.
  final ui.Color helmetColor;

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
    if (_animState == BatterAnimState.idle || _animState == BatterAnimState.loading) {
      _animState = BatterAnimState.loading;
      _animTime = 0.0;
    }
  }

  /// Triggers a contact or power swing animation.
  void triggerSwing({bool powerSwing = false}) {
    _isPowerSwing = powerSwing;
    _swingDuration = powerSwing ? 0.20 : 0.22;
    _followThroughDuration = powerSwing ? 0.42 : 0.32;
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
    const worldY = -0.6;
    final worldX = side * 2.85;

    final feetPos = projection.projectOffset(worldX, worldY, 0.0);
    final scale = projection.scaleAt(worldY);
    final u = (scale * 0.42).clamp(4.0, 16.0);

    // 1. Ground drop shadow + subtle Load-and-Fire charge ring.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.28),
        width: u * 5.6,
        height: u * 1.6,
      ),
      ui.Paint()..color = const ui.Color(0x660D1014),
    );
    if (_animState == BatterAnimState.loading) {
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.22),
          width: u * (5.2 + animProgress * 1.0),
          height: u * 1.5,
        ),
        ui.Paint()
          ..color = const ui.Color(0xCCFFE14D)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    final cx = feetPos.dx;
    final baseY = feetPos.dy;
    final breathe = _animState == BatterAnimState.idle
        ? math.sin(_idleTime * 4.0) * u * 0.12
        : 0.0;
    final loadCoil = _animState == BatterAnimState.loading
        ? side * u * 0.55 * animProgress
        : 0.0;
    final loadCrouch = _animState == BatterAnimState.loading
        ? u * 0.35 * animProgress
        : 0.0;

    // 2. Shaded cleats & socks.
    final cleatPaint = ui.Paint()..color = const ui.Color(0xFF1A1E26);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx - u * 1.65, baseY - u * 0.9, u * 1.25, u * 0.9),
        ui.Radius.circular(u * 0.2),
      ),
      cleatPaint,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx + u * 0.4, baseY - u * 0.9, u * 1.25, u * 0.9),
        ui.Radius.circular(u * 0.2),
      ),
      cleatPaint,
    );

    // 3. Shaded trousers with highlight & shadow crease.
    final pantLight = ui.Paint()..color = const ui.Color(0xFFF4F2EA);
    final pantShadow = ui.Paint()..color = const ui.Color(0xFFC7C5BC);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.55, baseY - u * 4.2 + loadCrouch * 0.5, u * 1.2, u * 3.35),
      pantLight,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.7, baseY - u * 4.2 + loadCrouch * 0.5, u * 0.35, u * 3.35),
      pantShadow,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.35, baseY - u * 4.2 + loadCrouch * 0.5, u * 1.2, u * 3.35),
      pantLight,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 1.2, baseY - u * 4.2 + loadCrouch * 0.5, u * 0.35, u * 3.35),
      pantShadow,
    );

    // 4. Layered 32-bit shaded jersey torso & back number.
    final twist = _animState == BatterAnimState.swinging
        ? -side * u * 0.50 * math.sin(animProgress * math.pi)
        : loadCoil;
    final torsoRect = ui.Rect.fromLTWH(
      cx - u * 1.9 + twist,
      baseY - u * 8.1 + breathe + loadCrouch,
      u * 3.8,
      u * 4.0,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(torsoRect, ui.Radius.circular(u * 0.4)),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          torsoRect.topLeft,
          torsoRect.bottomRight,
          [jerseyColor, jerseyShadowColor],
        ),
    );
    // Shoulder specular trim.
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - u * 1.65 + twist,
        baseY - u * 8.0 + breathe + loadCrouch,
        u * 3.3,
        u * 0.5,
      ),
      ui.Paint()..color = const ui.Color(0x36FFFFFF),
    );
    // Gold-trimmed jersey number badge.
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - u * 0.65 + twist,
        baseY - u * 6.95 + breathe + loadCrouch,
        u * 1.3,
        u * 1.65,
      ),
      ui.Paint()..color = const ui.Color(0xFFFFD84D),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - u * 0.5 + twist,
        baseY - u * 6.8 + breathe + loadCrouch,
        u * 1.0,
        u * 1.35,
      ),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );

    // Belt.
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - u * 1.75 + twist,
        baseY - u * 4.35 + loadCrouch * 0.7,
        u * 3.5,
        u * 0.45,
      ),
      ui.Paint()..color = helmetColor,
    );

    // 5. Shaded skin head & glossy 2-tone batting helmet.
    final headRect = ui.Rect.fromLTWH(
      cx - u * 1.1 + twist,
      baseY - u * 10.1 + breathe + loadCrouch,
      u * 2.2,
      u * 2.05,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(headRect, ui.Radius.circular(u * 0.5)),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          headRect.topLeft,
          headRect.bottomRight,
          const [ui.Color(0xFFF3C094), ui.Color(0xFFD19364)],
        ),
    );
    final helmetRect = ui.Rect.fromLTWH(
      cx - u * 1.35 + twist,
      baseY - u * 10.8 + breathe + loadCrouch,
      u * 2.7,
      u * 1.4,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(helmetRect, ui.Radius.circular(u * 0.55)),
      ui.Paint()..color = helmetColor,
    );
    // Helmet gloss streak.
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - u * 0.9 + twist,
        baseY - u * 10.6 + breathe + loadCrouch,
        u * 1.35,
        u * 0.28,
      ),
      ui.Paint()..color = const ui.Color(0x55FFFFFF),
    );
    // Brim facing plate.
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx + (-side > 0 ? u * 0.75 : -u * 1.75) + twist,
        baseY - u * 9.75 + breathe + loadCrouch,
        u * 1.05,
        u * 0.45,
      ),
      ui.Paint()..color = const ui.Color(0xFF0A1D3D),
    );

    // 6. Hands & 32-bit shaded wooden bat arc.
    final handsOrigin = ui.Offset(
      cx - side * u * 1.1 + twist,
      baseY - u * 6.9 + breathe + loadCrouch,
    );

    final double batAngle;
    switch (_animState) {
      case BatterAnimState.idle:
        final waggle = math.sin(_idleTime * 5.0) * 0.08;
        batAngle = side < 0 ? (-2.25 + waggle) : (-0.89 - waggle);
      case BatterAnimState.loading:
        // Cocked further back during Load-and-Fire coil!
        final coil = animProgress * 0.35;
        batAngle = side < 0 ? (-2.35 - coil) : (-0.79 + coil);
      case BatterAnimState.swinging:
        final p = animProgress;
        batAngle = side < 0 ? (-2.55 + p * 3.35) : (-0.59 - p * 3.35);
      case BatterAnimState.followThrough:
        final p = animProgress;
        batAngle = side < 0 ? (0.80 + p * 0.55) : (-3.94 - p * 0.55);
    }

    final batLength = u * 4.9;
    final batTip = ui.Offset(
      handsOrigin.dx + math.cos(batAngle) * batLength,
      handsOrigin.dy + math.sin(batAngle) * batLength,
    );

    // Swing motion swoosh arc during active swing.
    if (_animState == BatterAnimState.swinging) {
      final swooshColor = _isPowerSwing
          ? ui.Color.from(
              alpha: (1.0 - animProgress) * 0.88,
              red: 1.0,
              green: 0.76,
              blue: 0.16,
            )
          : ui.Color.from(
              alpha: (1.0 - animProgress) * 0.68,
              red: 0.80,
              green: 0.96,
              blue: 1.0,
            );
      final arcRect = ui.Rect.fromCircle(center: handsOrigin, radius: batLength * 0.88);
      canvas.drawArc(
        arcRect,
        batAngle - (side < 0 ? 0.98 : -0.98),
        side < 0 ? 0.98 : -0.98,
        false,
        ui.Paint()
          ..color = swooshColor
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = _isPowerSwing ? u * 0.90 : u * 0.55,
      );
    }

    // Bat dark outline, shaded maple barrel, and top wood highlight.
    canvas.drawLine(
      handsOrigin,
      batTip,
      ui.Paint()
        ..color = const ui.Color(0xFF3A210D)
        ..strokeWidth = math.max(3.8, u * 0.72)
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawLine(
      handsOrigin,
      batTip,
      ui.Paint()
        ..color = const ui.Color(0xFFE3B26A)
        ..strokeWidth = math.max(2.2, u * 0.44)
        ..strokeCap = ui.StrokeCap.round,
    );
    // Batting gloves gripping handle.
    canvas.drawCircle(
      handsOrigin,
      math.max(2.0, u * 0.52),
      ui.Paint()..color = const ui.Color(0xFFF5F5F5),
    );
  }
}

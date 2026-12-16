import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// Animation state of the retro placeholder batter sprite.
enum BatterAnimState {
  idle,
  swinging,
  followThrough,
}

/// Retro 16-bit placeholder batter sprite positioned in the batter's box beside
/// home plate, playing contact and power swing animations synced to
/// [AtBatController].
class BatterComponent extends Component {
  BatterComponent({
    required this.projection,
    this.handedness = BatterHandedness.right,
    this.jerseyColor = const ui.Color(0xFF1E56A0),
    this.helmetColor = const ui.Color(0xFF143466),
    super.priority = 15,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Batter handedness (places sprite in 3B box for righty, 1B box for lefty).
  final BatterHandedness handedness;

  /// Batter uniform jersey color.
  final ui.Color jerseyColor;

  /// Batter helmet color.
  final ui.Color helmetColor;

  BatterAnimState _animState = BatterAnimState.idle;
  bool _isPowerSwing = false;
  double _animTime = 0.0;
  double _swingDuration = 0.22;
  double _followThroughDuration = 0.36;
  double _idleTime = 0.0;

  BatterAnimState get animState => _animState;
  bool get isPowerSwing => _isPowerSwing;

  /// Normalized progress (`0..1`) of the current swing or follow-through phase.
  double get animProgress {
    switch (_animState) {
      case BatterAnimState.idle:
        return 0.0;
      case BatterAnimState.swinging:
        return (_animTime / _swingDuration).clamp(0.0, 1.0);
      case BatterAnimState.followThrough:
        return (_animTime / _followThroughDuration).clamp(0.0, 1.0);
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
    final unit = (scale * 0.42).clamp(4.0, 16.0);

    final paint = ui.Paint()..isAntiAlias = false;

    // Ground shadow inside the batter's box.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + unit * 0.25),
        width: unit * 5.2,
        height: unit * 1.5,
      ),
      ui.Paint()..color = const ui.Color(0x55101418),
    );

    final cx = feetPos.dx;
    final baseY = feetPos.dy;
    final breathe = _animState == BatterAnimState.idle
        ? math.sin(_idleTime * 4.0) * unit * 0.12
        : 0.0;

    // Cleats.
    paint.color = const ui.Color(0xFF1B1F27);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - unit * 1.6, baseY - unit * 0.9, unit * 1.2, unit * 0.9),
      paint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + unit * 0.4, baseY - unit * 0.9, unit * 1.2, unit * 0.9),
      paint,
    );

    // Pants.
    paint.color = const ui.Color(0xFFF1EFE7);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - unit * 1.5, baseY - unit * 4.2, unit * 1.2, unit * 3.3),
      paint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + unit * 0.3, baseY - unit * 4.2, unit * 1.2, unit * 3.3),
      paint,
    );

    // Jersey torso (slight twist during swing).
    final twist = _animState == BatterAnimState.swinging
        ? -side * unit * 0.45 * math.sin(animProgress * math.pi)
        : 0.0;
    paint.color = jerseyColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.85 + twist,
        baseY - unit * 8.0 + breathe,
        unit * 3.7,
        unit * 3.9,
      ),
      paint,
    );

    // Retro back jersey number accent.
    paint.color = const ui.Color(0xFFFFFFFF);
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 0.55 + twist,
        baseY - unit * 6.9 + breathe,
        unit * 1.1,
        unit * 1.5,
      ),
      paint,
    );

    // Belt.
    paint.color = helmetColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.7 + twist,
        baseY - unit * 4.35,
        unit * 3.4,
        unit * 0.45,
      ),
      paint,
    );

    // Head & batting helmet.
    paint.color = const ui.Color(0xFFEBB68A);
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.1 + twist,
        baseY - unit * 10.0 + breathe,
        unit * 2.2,
        unit * 2.0,
      ),
      paint,
    );
    paint.color = helmetColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.3 + twist,
        baseY - unit * 10.7 + breathe,
        unit * 2.6,
        unit * 1.3,
      ),
      paint,
    );
    // Ear flap & brim facing home plate.
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx + (-side > 0 ? unit * 0.7 : -unit * 1.7) + twist,
        baseY - unit * 9.7 + breathe,
        unit * 1.0,
        unit * 0.45,
      ),
      paint,
    );

    // Hands & wooden bat arc.
    final handsOrigin = ui.Offset(
      cx - side * unit * 1.1 + twist,
      baseY - unit * 6.9 + breathe,
    );

    // Bat angle (0 rad = pointing right toward plate for RHB; mirrored for LHB).
    final double batAngle;
    switch (_animState) {
      case BatterAnimState.idle:
        final waggle = math.sin(_idleTime * 5.0) * 0.08;
        batAngle = side < 0 ? (-2.25 + waggle) : (-0.89 - waggle);
      case BatterAnimState.swinging:
        // Sweeps sharply from cocked-back through the strike zone!
        final p = animProgress;
        batAngle = side < 0 ? (-2.35 + p * 3.15) : (-0.79 - p * 3.15);
      case BatterAnimState.followThrough:
        final p = animProgress;
        batAngle = side < 0 ? (0.80 + p * 0.55) : (-3.94 - p * 0.55);
    }

    final batLength = unit * 4.8;
    final batTip = ui.Offset(
      handsOrigin.dx + math.cos(batAngle) * batLength,
      handsOrigin.dy + math.sin(batAngle) * batLength,
    );

    // Swing motion swoosh arc during active swing.
    if (_animState == BatterAnimState.swinging) {
      final swooshColor = _isPowerSwing
          ? ui.Color.from(
              alpha: (1.0 - animProgress) * 0.85,
              red: 1.0,
              green: 0.78,
              blue: 0.18,
            )
          : ui.Color.from(
              alpha: (1.0 - animProgress) * 0.65,
              red: 0.85,
              green: 0.96,
              blue: 1.0,
            );
      final arcRect = ui.Rect.fromCircle(center: handsOrigin, radius: batLength * 0.88);
      canvas.drawArc(
        arcRect,
        batAngle - (side < 0 ? 0.95 : -0.95),
        side < 0 ? 0.95 : -0.95,
        false,
        ui.Paint()
          ..color = swooshColor
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = _isPowerSwing ? unit * 0.85 : unit * 0.55,
      );
    }

    // Bat outline & wood grain barrel.
    canvas.drawLine(
      handsOrigin,
      batTip,
      ui.Paint()
        ..color = const ui.Color(0xFF3E2610)
        ..strokeWidth = math.max(3.5, unit * 0.68)
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.drawLine(
      handsOrigin,
      batTip,
      ui.Paint()
        ..color = const ui.Color(0xFFE0B06A)
        ..strokeWidth = math.max(2.0, unit * 0.42)
        ..strokeCap = ui.StrokeCap.round,
    );
  }
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// Animation state of the retro placeholder pitcher sprite.
enum PitcherAnimState {
  idle,
  windup,
  followThrough,
}

/// Retro 16-bit placeholder pitcher sprite positioned on the mound (`y = 60.5`)
/// with windup and follow-through animations synced to [AtBatController].
class PitcherComponent extends Component {
  PitcherComponent({
    required this.projection,
    this.jerseyColor = const ui.Color(0xFFD63232),
    this.capColor = const ui.Color(0xFF1D2F6F),
    super.priority = 10,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Pitcher jersey color.
  final ui.Color jerseyColor;

  /// Pitcher cap & trim color.
  final ui.Color capColor;

  PitcherAnimState _animState = PitcherAnimState.idle;
  double _animTime = 0.0;
  double _windupDuration = 0.35;
  double _followThroughDuration = 0.45;
  double _idleBobTime = 0.0;

  PitcherAnimState get animState => _animState;

  /// Normalized progress (`0..1`) of the current windup or follow-through phase.
  double get animProgress {
    switch (_animState) {
      case PitcherAnimState.idle:
        return 0.0;
      case PitcherAnimState.windup:
        return (_animTime / _windupDuration).clamp(0.0, 1.0);
      case PitcherAnimState.followThrough:
        return (_animTime / _followThroughDuration).clamp(0.0, 1.0);
    }
  }

  /// Starts the pitcher windup animation leading into pitch release.
  void triggerWindup({double duration = 0.35}) {
    _windupDuration = math.max(0.05, duration);
    _animState = PitcherAnimState.windup;
    _animTime = 0.0;
  }

  /// Transitions the pitcher into the post-release follow-through pose.
  void triggerFollowThrough({double duration = 0.45}) {
    _followThroughDuration = math.max(0.05, duration);
    _animState = PitcherAnimState.followThrough;
    _animTime = 0.0;
  }

  /// Resets the pitcher to the set/idle stance on the rubber.
  void resetToIdle() {
    _animState = PitcherAnimState.idle;
    _animTime = 0.0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _idleBobTime += dt;

    switch (_animState) {
      case PitcherAnimState.idle:
        break;
      case PitcherAnimState.windup:
        _animTime += dt;
        if (_animTime >= _windupDuration) {
          triggerFollowThrough();
        }
      case PitcherAnimState.followThrough:
        _animTime += dt;
        if (_animTime >= _followThroughDuration) {
          resetToIdle();
        }
    }
  }

  @override
  void render(ui.Canvas canvas) {
    const moundY = AtBatController.moundY;
    final scale = projection.scaleAt(moundY);
    final strideForward = switch (_animState) {
      PitcherAnimState.idle => 0.0,
      PitcherAnimState.windup => animProgress * 3.0,
      PitcherAnimState.followThrough => 3.5 - animProgress * 1.5,
    };

    final feetPos = projection.projectOffset(0.0, moundY - strideForward, 0.83);
    final unit = (scale * 0.72).clamp(2.8, 9.5); // ~1 pixel block = ~0.72 ft scaled

    final paint = ui.Paint()..isAntiAlias = false;

    // Ground contact shadow on the mound.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + unit * 0.25),
        width: unit * 4.4,
        height: unit * 1.4,
      ),
      ui.Paint()..color = const ui.Color(0x5518120C),
    );

    final bob = _animState == PitcherAnimState.idle
        ? math.sin(_idleBobTime * 3.2) * unit * 0.14
        : 0.0;

    final cx = feetPos.dx;
    final baseY = feetPos.dy + bob;

    // Leg kick offset during windup.
    final legKick = _animState == PitcherAnimState.windup
        ? math.sin(animProgress * math.pi) * unit * 1.8
        : 0.0;

    // Cleats & legs.
    paint.color = const ui.Color(0xFF1F242D);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - unit * 1.3, baseY - unit * 0.8, unit * 1.0, unit * 0.8),
      paint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx + unit * 0.3,
        baseY - unit * 0.8 - legKick,
        unit * 1.0,
        unit * 0.8,
      ),
      paint,
    );

    // Baseball pants.
    paint.color = const ui.Color(0xFFECEAE0);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - unit * 1.3, baseY - unit * 3.0, unit * 1.05, unit * 2.2),
      paint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx + unit * 0.25,
        baseY - unit * 3.0 - legKick * 0.65,
        unit * 1.05,
        unit * 2.2,
      ),
      paint,
    );

    // Torso / jersey.
    final lean = _animState == PitcherAnimState.followThrough
        ? unit * 0.55 * (1.0 - animProgress)
        : 0.0;
    paint.color = jerseyColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.65,
        baseY - unit * 5.8 + lean,
        unit * 3.3,
        unit * 2.9,
      ),
      paint,
    );

    // White belt stripe.
    paint.color = const ui.Color(0xFF1A2230);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - unit * 1.5, baseY - unit * 3.1 + lean, unit * 3.0, unit * 0.4),
      paint,
    );

    // Throwing arm (left side of sprite from catcher's view for RHP) & glove arm.
    final armRaise = switch (_animState) {
      PitcherAnimState.idle => 0.0,
      PitcherAnimState.windup => math.sin(animProgress * math.pi) * unit * 2.6,
      PitcherAnimState.followThrough => -unit * 1.2 * (1.0 - animProgress),
    };

    // Throwing arm.
    paint.color = jerseyColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 2.55,
        baseY - unit * 5.4 - armRaise + lean,
        unit * 0.95,
        unit * 2.1,
      ),
      paint,
    );

    // Glove arm + brown leather glove.
    paint.color = jerseyColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx + unit * 1.6,
        baseY - unit * 5.2 + lean,
        unit * 0.95,
        unit * 1.9,
      ),
      paint,
    );
    paint.color = const ui.Color(0xFF7B441C);
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx + unit * 1.5,
        baseY - unit * 3.6 + lean,
        unit * 1.25,
        unit * 1.15,
      ),
      paint,
    );

    // Head.
    paint.color = const ui.Color(0xFFF0BE92);
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.0,
        baseY - unit * 7.5 + lean,
        unit * 2.0,
        unit * 1.7,
      ),
      paint,
    );

    // Cap crown & brim.
    paint.color = capColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.15,
        baseY - unit * 8.2 + lean,
        unit * 2.3,
        unit * 0.9,
      ),
      paint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(
        cx - unit * 1.25,
        baseY - unit * 7.45 + lean,
        unit * 2.5,
        unit * 0.35,
      ),
      paint,
    );
  }
}

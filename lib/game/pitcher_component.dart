import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// Animation state of the 32-bit shaded pitcher sprite.
enum PitcherAnimState {
  idle,
  windup,
  followThrough,
}

/// 32-bit shaded 2.5D pitcher sprite positioned on the mound (`y = 60.5`)
/// with layered jersey, cap, skin-tone shading, drop shadow, and windup/release
/// animations synced to [AtBatController].
class PitcherComponent extends Component {
  PitcherComponent({
    required this.projection,
    this.jerseyColor = const ui.Color(0xFFD13434),
    this.jerseyShadowColor = const ui.Color(0xFF941E1E),
    this.capColor = const ui.Color(0xFF1A2E66),
    super.priority = 10,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Primary pitcher jersey color.
  final ui.Color jerseyColor;

  /// Darker shaded jersey tone for 32-bit depth.
  final ui.Color jerseyShadowColor;

  /// Pitcher cap & accent color.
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
    final strideForward = switch (_animState) {
      PitcherAnimState.idle => 0.0,
      PitcherAnimState.windup => animProgress * 3.2,
      PitcherAnimState.followThrough => 3.6 - animProgress * 1.6,
    };

    final worldY = moundY - strideForward;
    final scale = projection.scaleAt(worldY);
    final feetPos = projection.projectOffset(0.0, worldY, 0.83);
    final u = (scale * 0.72).clamp(2.8, 9.5);

    // 1. Soft elliptical ground drop shadow on mound dirt.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.25),
        width: u * 4.8,
        height: u * 1.5,
      ),
      ui.Paint()..color = const ui.Color(0x66120D08),
    );

    final bob = _animState == PitcherAnimState.idle
        ? math.sin(_idleBobTime * 3.2) * u * 0.14
        : 0.0;
    final cx = feetPos.dx;
    final baseY = feetPos.dy + bob;

    final legKick = _animState == PitcherAnimState.windup
        ? math.sin(animProgress * math.pi) * u * 1.9
        : 0.0;
    final lean = _animState == PitcherAnimState.followThrough
        ? u * 0.55 * (1.0 - animProgress)
        : 0.0;

    // 2. Shaded cleats & socks.
    final cleatPaint = ui.Paint()..color = const ui.Color(0xFF1A1F29);
    final sockPaint = ui.Paint()..color = capColor;
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx - u * 1.35, baseY - u * 0.8, u * 1.1, u * 0.8),
        ui.Radius.circular(u * 0.2),
      ),
      cleatPaint,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx + u * 0.25, baseY - u * 0.8 - legKick, u * 1.1, u * 0.8),
        ui.Radius.circular(u * 0.2),
      ),
      cleatPaint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.25, baseY - u * 1.4, u * 0.9, u * 0.65),
      sockPaint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.35, baseY - u * 1.4 - legKick * 0.85, u * 0.9, u * 0.65),
      sockPaint,
    );

    // 3. Layered shaded pants.
    final pantLight = ui.Paint()..color = const ui.Color(0xFFF2F0E8);
    final pantShadow = ui.Paint()..color = const ui.Color(0xFFC8C6BC);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.3, baseY - u * 3.1, u * 1.05, u * 1.8),
      pantLight,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.6, baseY - u * 3.1, u * 0.35, u * 1.8),
      pantShadow,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.25, baseY - u * 3.1 - legKick * 0.6, u * 1.05, u * 1.8),
      pantLight,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.95, baseY - u * 3.1 - legKick * 0.6, u * 0.35, u * 1.8),
      pantShadow,
    );

    // 4. Layered 32-bit shaded jersey torso & placket.
    final torsoRect = ui.Rect.fromLTWH(
      cx - u * 1.7,
      baseY - u * 5.9 + lean,
      u * 3.4,
      u * 2.9,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(torsoRect, ui.Radius.circular(u * 0.35)),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          torsoRect.topLeft,
          torsoRect.bottomRight,
          [jerseyColor, jerseyShadowColor],
        ),
    );
    // Shoulder highlight + center button placket.
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.5, baseY - u * 5.85 + lean, u * 3.0, u * 0.45),
      ui.Paint()..color = const ui.Color(0x38FFFFFF),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.18, baseY - u * 5.7 + lean, u * 0.36, u * 2.5),
      ui.Paint()..color = const ui.Color(0xCCFFFFFF),
    );

    // Belt & buckle.
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.55, baseY - u * 3.2 + lean, u * 3.1, u * 0.4),
      ui.Paint()..color = capColor,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.25, baseY - u * 3.2 + lean, u * 0.5, u * 0.4),
      ui.Paint()..color = const ui.Color(0xFFFFD84D),
    );

    // 5. Articulated throwing arm & glove arm with skin forearms.
    final armRaise = switch (_animState) {
      PitcherAnimState.idle => 0.0,
      PitcherAnimState.windup => math.sin(animProgress * math.pi) * u * 2.7,
      PitcherAnimState.followThrough => -u * 1.2 * (1.0 - animProgress),
    };

    // Throwing sleeve + skin forearm.
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 2.55, baseY - u * 5.5 - armRaise + lean, u * 0.95, u * 1.3),
      ui.Paint()..color = jerseyColor,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 2.45, baseY - u * 4.25 - armRaise + lean, u * 0.78, u * 1.0),
      ui.Paint()..color = const ui.Color(0xFFE8B082),
    );

    // Glove arm + 2-tone leather mitt.
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 1.6, baseY - u * 5.3 + lean, u * 0.95, u * 1.5),
      ui.Paint()..color = jerseyShadowColor,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx + u * 1.45, baseY - u * 3.9 + lean, u * 1.3, u * 1.2),
        ui.Radius.circular(u * 0.3),
      ),
      ui.Paint()..color = const ui.Color(0xFF7B441C),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 1.65, baseY - u * 3.7 + lean, u * 0.55, u * 0.45),
      ui.Paint()..color = const ui.Color(0xFFA86634),
    );

    // 6. Shaded skin head & 2-tone baseball cap.
    final headRect = ui.Rect.fromLTWH(
      cx - u * 1.0,
      baseY - u * 7.6 + lean,
      u * 2.0,
      u * 1.75,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(headRect, ui.Radius.circular(u * 0.45)),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          headRect.topLeft,
          headRect.bottomRight,
          const [ui.Color(0xFFF6C69B), ui.Color(0xFFD69A6C)],
        ),
    );

    // Cap crown, specular highlight, and dark bill.
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx - u * 1.15, baseY - u * 8.35 + lean, u * 2.3, u * 1.0),
        ui.Radius.circular(u * 0.35),
      ),
      ui.Paint()..color = capColor,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.85, baseY - u * 8.2 + lean, u * 1.2, u * 0.25),
      ui.Paint()..color = const ui.Color(0x44FFFFFF),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.3, baseY - u * 7.5 + lean, u * 2.6, u * 0.38),
      ui.Paint()..color = const ui.Color(0xFF101C42),
    );
  }
}

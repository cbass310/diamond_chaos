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
/// with crisp retro outlines, cap brim, sleeve stripes, stirrups, leather
/// glove, grounded drop shadow, and windup/release animations synced to
/// [AtBatController].
class PitcherComponent extends Component {
  PitcherComponent({
    required this.projection,
    this.jerseyColor = const ui.Color(0xFFD13434),
    this.jerseyShadowColor = const ui.Color(0xFF941E1E),
    this.capColor = const ui.Color(0xFF1A2E66),
    this.jerseyColorCallback,
    this.jerseyShadowColorCallback,
    this.capColorCallback,
    super.priority = 10,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Fallback primary pitcher jersey color.
  final ui.Color jerseyColor;

  /// Fallback darker shaded jersey tone for 32-bit depth.
  final ui.Color jerseyShadowColor;

  /// Fallback pitcher cap, belt & stirrup accent color.
  final ui.Color capColor;

  /// Optional dynamic callback for the active fielding team's jersey color.
  final ui.Color Function()? jerseyColorCallback;

  /// Optional dynamic callback for the active fielding team's jersey shadow.
  final ui.Color Function()? jerseyShadowColorCallback;

  /// Optional dynamic callback for the active fielding team's cap/accent color.
  final ui.Color Function()? capColorCallback;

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
      PitcherAnimState.windup => animProgress * 3.4,
      PitcherAnimState.followThrough => 3.8 - animProgress * 1.8,
    };

    final worldY = moundY - strideForward;
    final scale = projection.scaleAt(worldY);
    final feetPos = projection.projectOffset(0.0, worldY, 0.83);
    final u = (scale * 0.84).clamp(3.0, 14.5);

    final activeJersey = jerseyColorCallback?.call() ?? jerseyColor;
    final activeShadow = jerseyShadowColorCallback?.call() ?? jerseyShadowColor;
    final activeCap = capColorCallback?.call() ?? capColor;

    final outlinePaint = ui.Paint()
      ..color = const ui.Color(0xE0111622)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, u * 0.13)
      ..strokeJoin = ui.StrokeJoin.round;

    // 1. Grounded two-stage elliptical drop shadow on mound dirt.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.24),
        width: u * 5.2,
        height: u * 1.65,
      ),
      ui.Paint()..color = const ui.Color(0x45120D08),
    );
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.18),
        width: u * 3.8,
        height: u * 1.15,
      ),
      ui.Paint()..color = const ui.Color(0x78120D08),
    );

    final bob = _animState == PitcherAnimState.idle
        ? math.sin(_idleBobTime * 3.2) * u * 0.12
        : 0.0;
    final cx = feetPos.dx;
    final baseY = feetPos.dy + bob;

    final legKick = _animState == PitcherAnimState.windup
        ? math.sin(animProgress * math.pi) * u * 2.15
        : 0.0;
    final lean = _animState == PitcherAnimState.followThrough
        ? u * 0.62 * (1.0 - animProgress)
        : 0.0;

    // 2. Cleats, white sanitary socks, team stirrups & tapered shaded pants.
    _drawPitcherLeg(
      canvas,
      x: cx - u * 0.84,
      baseY: baseY,
      lift: 0.0,
      u: u,
      stirrupColor: activeCap,
      outlinePaint: outlinePaint,
    );
    _drawPitcherLeg(
      canvas,
      x: cx + u * 0.84,
      baseY: baseY,
      lift: legKick,
      u: u,
      stirrupColor: activeCap,
      outlinePaint: outlinePaint,
    );

    // 3. Broad-shouldered athletic jersey torso with chest placket & collar.
    final torsoTop = baseY - u * 6.25 + lean;
    final torsoBottom = baseY - u * 3.15 + lean * 0.6;
    final torsoRect = ui.Rect.fromLTRB(
      cx - u * 1.85,
      torsoTop,
      cx + u * 1.85,
      torsoBottom,
    );
    final torsoRRect = ui.RRect.fromRectAndRadius(
      torsoRect,
      ui.Radius.circular(u * 0.45),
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
    // Shoulder specular highlight.
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.55, torsoTop + u * 0.12, u * 3.1, u * 0.42),
      ui.Paint()..color = const ui.Color(0x38FFFFFF),
    );
    // Center button placket & team accent piping.
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.18, torsoTop + u * 0.25, u * 0.36, u * 2.65),
      ui.Paint()..color = const ui.Color(0xDDFFFFFF),
    );
    canvas.drawRRect(torsoRRect, outlinePaint);

    // Belt & metallic buckle.
    final beltRect = ui.Rect.fromLTWH(
      cx - u * 1.65,
      torsoBottom - u * 0.38,
      u * 3.3,
      u * 0.42,
    );
    canvas.drawRect(beltRect, ui.Paint()..color = activeCap);
    canvas.drawRect(
      ui.Rect.fromCenter(center: beltRect.center, width: u * 0.52, height: u * 0.34),
      ui.Paint()..color = const ui.Color(0xFFFFD84D),
    );
    canvas.drawRect(beltRect, outlinePaint);

    // 4. Articulated throwing arm (with sleeve stripe) & glove arm (2-tone mitt).
    final armRaise = switch (_animState) {
      PitcherAnimState.idle => 0.0,
      PitcherAnimState.windup => math.sin(animProgress * math.pi) * u * 2.8,
      PitcherAnimState.followThrough => -u * 1.3 * (1.0 - animProgress),
    };

    // Throwing sleeve + cuff stripe + skin forearm.
    final throwSleeve = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 2.72, torsoTop + u * 0.28 - armRaise, u * 1.02, u * 1.35),
      ui.Radius.circular(u * 0.28),
    );
    canvas.drawRRect(throwSleeve, ui.Paint()..color = activeJersey);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 2.70, torsoTop + u * 1.30 - armRaise, u * 0.98, u * 0.26),
      ui.Paint()..color = activeCap,
    );
    canvas.drawRRect(throwSleeve, outlinePaint);

    final throwForearm = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 2.60, torsoTop + u * 1.58 - armRaise, u * 0.80, u * 1.05),
      ui.Radius.circular(u * 0.25),
    );
    canvas.drawRRect(throwForearm, ui.Paint()..color = const ui.Color(0xFFE8B082));
    canvas.drawRRect(throwForearm, outlinePaint);

    // Glove sleeve + cuff stripe + two-tone stitched leather glove.
    final gloveSleeve = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx + u * 1.70, torsoTop + u * 0.38, u * 1.00, u * 1.45),
      ui.Radius.circular(u * 0.28),
    );
    canvas.drawRRect(gloveSleeve, ui.Paint()..color = activeShadow);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 1.72, torsoTop + u * 1.48, u * 0.96, u * 0.26),
      ui.Paint()..color = activeCap,
    );
    canvas.drawRRect(gloveSleeve, outlinePaint);

    final gloveRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx + u * 1.52, torsoTop + u * 1.72, u * 1.40, u * 1.32),
      ui.Radius.circular(u * 0.42),
    );
    canvas.drawRRect(gloveRect, ui.Paint()..color = const ui.Color(0xFF7B441C));
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx + u * 1.72, torsoTop + u * 1.92, u * 0.65, u * 0.52),
        ui.Radius.circular(u * 0.18),
      ),
      ui.Paint()..color = const ui.Color(0xFFB3703B),
    );
    canvas.drawRRect(gloveRect, outlinePaint);

    // 5. Shaded skin head & fitted baseball cap with brim & highlight.
    final headRect = ui.Rect.fromLTWH(
      cx - u * 1.02,
      torsoTop - u * 1.88,
      u * 2.04,
      u * 1.84,
    );
    final headRRect = ui.RRect.fromRectAndRadius(
      headRect,
      ui.Radius.circular(u * 0.56),
    );
    canvas.drawRRect(
      headRRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          headRect.topLeft,
          headRect.bottomRight,
          const [ui.Color(0xFFF6C69B), ui.Color(0xFFD69A6C)],
        ),
    );
    canvas.drawRRect(headRRect, outlinePaint);

    // Cap crown, white front emblem dot, and crisp bill.
    final capCrown = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 1.18, torsoTop - u * 2.60, u * 2.36, u * 1.08),
      ui.Radius.circular(u * 0.48),
    );
    canvas.drawRRect(capCrown, ui.Paint()..color = activeCap);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.85, torsoTop - u * 2.42, u * 1.15, u * 0.24),
      ui.Paint()..color = const ui.Color(0x48FFFFFF),
    );
    canvas.drawRRect(capCrown, outlinePaint);

    final capBrim = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 1.38, torsoTop - u * 1.70, u * 2.76, u * 0.42),
      ui.Radius.circular(u * 0.18),
    );
    canvas.drawRRect(
      capBrim,
      ui.Paint()
        ..color = ui.Color.lerp(activeCap, const ui.Color(0xFF060A14), 0.35)!,
    );
    canvas.drawRRect(capBrim, outlinePaint);
  }

  void _drawPitcherLeg(
    ui.Canvas canvas, {
    required double x,
    required double baseY,
    required double lift,
    required double u,
    required ui.Color stirrupColor,
    required ui.Paint outlinePaint,
  }) {
    final footY = baseY - lift;

    // Shaded trousers.
    final pantRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(x - u * 0.58, footY - u * 3.25 + lift * 0.38, u * 1.16, u * 1.85),
      ui.Radius.circular(u * 0.2),
    );
    canvas.drawRRect(
      pantRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          pantRect.outerRect.centerLeft,
          pantRect.outerRect.centerRight,
          const [ui.Color(0xFFF6F4EC), ui.Color(0xFFC5C2B8)],
        ),
    );
    canvas.drawRRect(pantRect, outlinePaint);

    // White sanitary sock + team stirrup.
    final sockRect = ui.Rect.fromLTWH(
      x - u * 0.44,
      footY - u * 1.48 + lift * 0.18,
      u * 0.88,
      u * 0.78,
    );
    canvas.drawRect(sockRect, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    canvas.drawRect(
      ui.Rect.fromLTWH(sockRect.left, sockRect.top, u * 0.22, sockRect.height),
      ui.Paint()..color = stirrupColor,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(sockRect.right - u * 0.22, sockRect.top, u * 0.22, sockRect.height),
      ui.Paint()..color = stirrupColor,
    );
    canvas.drawRect(sockRect, outlinePaint);

    // Cleat.
    final cleatRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(x - u * 0.58, footY - u * 0.76, u * 1.16, u * 0.76),
      ui.Radius.circular(u * 0.2),
    );
    canvas.drawRRect(cleatRect, ui.Paint()..color = const ui.Color(0xFF1A1F29));
    canvas.drawRRect(cleatRect, outlinePaint);
  }
}

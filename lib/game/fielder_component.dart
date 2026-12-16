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
    super.priority = 8,
  });

  final FieldProjection projection;
  final FieldingController fieldingController;
  final FielderPosition position;
  final ui.Color jerseyColor;
  final ui.Color jerseyShadowColor;
  final ui.Color capColor;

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
    final u = (scale * 0.72).clamp(1.6, 8.5);

    final isActive = fieldingController.activeFielder == position &&
        fieldingController.phase != FieldingPhase.idle;
    final isHolder = fieldingController.ballHolder == position;

    // 1. Active / ball-holder ground ring underfoot for clear visual feedback.
    if (isActive || isHolder) {
      final ringColor = isHolder
          ? const ui.Color(0xEEFFE047)
          : const ui.Color(0xCC56E0FF);
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
          width: u * 6.2,
          height: u * 2.1,
        ),
        ui.Paint()
          ..color = ringColor
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, u * 0.32),
      );
    }

    // 2. Ground drop shadow.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
        width: u * 4.4,
        height: u * 1.4,
      ),
      ui.Paint()..color = const ui.Color(0x660B140C),
    );

    final isRunning = fielder.actionState == FielderActionState.pursuing ||
        fielder.actionState == FielderActionState.coveringBase;
    final stride = isRunning ? math.sin(fielder.animTime * 16.0) * u * 0.85 : 0.0;
    final bob = isRunning ? math.sin(fielder.animTime * 32.0).abs() * u * 0.35 : 0.0;

    final cx = feetPos.dx;
    final baseY = feetPos.dy - bob;

    // 3. Cleats & shaded baseball pants.
    final cleatPaint = ui.Paint()..color = const ui.Color(0xFF1A1F28);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.25 - stride * 0.3, baseY - u * 0.8, u * 0.95, u * 0.8),
      cleatPaint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.3 + stride * 0.3, baseY - u * 0.8, u * 0.95, u * 0.8),
      cleatPaint,
    );

    final pantLight = ui.Paint()..color = const ui.Color(0xFFF0EEE6);
    final pantShadow = ui.Paint()..color = const ui.Color(0xFFC4C2B8);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.25, baseY - u * 2.9, u * 0.95, u * 2.15),
      pantLight,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.3, baseY - u * 2.9, u * 0.95, u * 2.15),
      pantShadow,
    );

    // 4. Layered 32-bit shaded jersey torso.
    final torsoRect = ui.Rect.fromLTWH(
      cx - u * 1.55,
      baseY - u * 5.5,
      u * 3.1,
      u * 2.7,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(torsoRect, ui.Radius.circular(u * 0.3)),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          torsoRect.topLeft,
          torsoRect.bottomRight,
          [jerseyColor, jerseyShadowColor],
        ),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.4, baseY - u * 5.45, u * 2.8, u * 0.4),
      ui.Paint()..color = const ui.Color(0x36FFFFFF),
    );

    // 5. Glove arm & throwing arm (raises sharply during throw!).
    final throwArmLift = fielder.actionState == FielderActionState.throwing
        ? u * 2.1 * math.max(0.0, 1.0 - fielder.animTime * 2.5)
        : (isHolder ? u * 0.9 : 0.0);

    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 2.35, baseY - u * 5.1 - throwArmLift, u * 0.85, u * 1.8),
      ui.Paint()..color = jerseyColor,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 1.5, baseY - u * 5.0, u * 0.85, u * 1.6),
      ui.Paint()..color = jerseyShadowColor,
    );
    // Leather glove.
    canvas.drawCircle(
      ui.Offset(cx + u * 1.95, baseY - u * 3.4),
      math.max(1.4, u * 0.65),
      ui.Paint()..color = const ui.Color(0xFF7B441C),
    );

    // 6. Shaded skin head & cap.
    canvas.drawCircle(
      ui.Offset(cx, baseY - u * 6.45),
      math.max(1.8, u * 0.95),
      ui.Paint()..color = const ui.Color(0xFFF0BE92),
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx - u * 1.1, baseY - u * 7.65, u * 2.2, u * 0.95),
        ui.Radius.circular(u * 0.3),
      ),
      ui.Paint()..color = capColor,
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
    super.priority = 12,
  });

  final FieldProjection projection;
  final FieldingController fieldingController;
  final ui.Color jerseyColor;
  final ui.Color helmetColor;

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
    final u = (scale * 0.64).clamp(2.4, 9.0);

    final stride = fieldingController.runnerReachedFirst
        ? 0.0
        : math.sin(_runClock * 18.0) * u * 0.95;

    // Ground drop shadow.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
        width: u * 4.4,
        height: u * 1.3,
      ),
      ui.Paint()..color = const ui.Color(0x66120E08),
    );

    final cx = feetPos.dx;
    final baseY = feetPos.dy;

    // Legs & pants.
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.1 - stride * 0.35, baseY - u * 2.6, u * 0.9, u * 2.6),
      ui.Paint()..color = const ui.Color(0xFFF2F0E8),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.2 + stride * 0.35, baseY - u * 2.6, u * 0.9, u * 2.6),
      ui.Paint()..color = const ui.Color(0xFFC8C6BC),
    );

    // Jersey & batting helmet.
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx - u * 1.45, baseY - u * 5.2, u * 2.9, u * 2.7),
        ui.Radius.circular(u * 0.3),
      ),
      ui.Paint()..color = jerseyColor,
    );
    canvas.drawCircle(
      ui.Offset(cx, baseY - u * 6.1),
      math.max(1.8, u * 0.92),
      ui.Paint()..color = const ui.Color(0xFFF0BE92),
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx - u * 1.1, baseY - u * 7.25, u * 2.2, u * 1.05),
        ui.Radius.circular(u * 0.4),
      ),
      ui.Paint()..color = helmetColor,
    );
  }
}

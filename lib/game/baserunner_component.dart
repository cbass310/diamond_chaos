import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/baserunning_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// 32-bit shaded 2.5D baserunner sprites moving along the projected basepaths
/// (`Home → 1B → 2B → 3B → Home`) from [BaserunningController].
class BaserunnerComponent extends Component {
  BaserunnerComponent({
    required this.projection,
    required this.baserunning,
    this.jerseyColorCallback,
    this.helmetColorCallback,
    super.priority = 13,
  });

  final FieldProjection projection;
  final BaserunningController baserunning;

  /// Optional callback returning the active batting team's jersey color.
  final ui.Color Function()? jerseyColorCallback;

  /// Optional callback returning the active batting team's helmet color.
  final ui.Color Function()? helmetColorCallback;

  double _runClock = 0.0;

  @override
  void update(double dt) {
    super.update(dt);
    _runClock += dt;
  }

  @override
  void render(ui.Canvas canvas) {
    final runners = baserunning.activeRunners;
    if (runners.isEmpty) {
      return;
    }

    // Painter's algorithm: render farther runners (larger world y) first.
    final sorted = List<BaseRunner>.from(runners)
      ..sort((a, b) => b.worldPosition.y.compareTo(a.worldPosition.y));

    final jerseyColor =
        jerseyColorCallback?.call() ?? const ui.Color(0xFF1F5EAD);
    final helmetColor =
        helmetColorCallback?.call() ?? const ui.Color(0xFF112C59);

    for (final runner in sorted) {
      _renderSingleRunner(canvas, runner, jerseyColor, helmetColor);
    }
  }

  void _renderSingleRunner(
    ui.Canvas canvas,
    BaseRunner runner,
    ui.Color jerseyColor,
    ui.Color helmetColor,
  ) {
    // Skip batter still standing motionless at Home (0.0) so BatterComponent isn't doubled.
    if (runner.baseProgress < 0.03) {
      return;
    }

    final pos = runner.worldPosition;
    if (!projection.isInFrontOfCamera(pos.y)) {
      return;
    }

    final feetPos = projection.projectVec3Offset(pos);
    final scale = projection.scaleAt(pos.y);
    final u = (scale * 0.66).clamp(2.2, 9.2);

    final isMoving = (runner.targetBaseProgress - runner.baseProgress).abs() > 0.01;
    final stride = isMoving ? math.sin(_runClock * 18.0) * u * 0.95 : 0.0;
    final bob = isMoving ? math.sin(_runClock * 36.0).abs() * u * 0.35 : 0.0;

    // Subtle ground ring if runner must retouch origin base after fly-ball catch.
    if (runner.mustTagUp && !runner.isTaggedUp) {
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
          width: u * 5.8,
          height: u * 2.0,
        ),
        ui.Paint()
          ..color = const ui.Color(0xEEFF5733)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, u * 0.3),
      );
    }

    // Ground drop shadow.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.22),
        width: u * 4.5,
        height: u * 1.4,
      ),
      ui.Paint()..color = const ui.Color(0x66100C08),
    );

    final cx = feetPos.dx;
    final baseY = feetPos.dy - bob;

    // Cleats & shaded baseball pants.
    final cleatPaint = ui.Paint()..color = const ui.Color(0xFF1A1F28);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.15 - stride * 0.35, baseY - u * 0.75, u * 0.9, u * 0.75),
      cleatPaint,
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.25 + stride * 0.35, baseY - u * 0.75, u * 0.9, u * 0.75),
      cleatPaint,
    );

    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.15 - stride * 0.25, baseY - u * 2.75, u * 0.9, u * 2.05),
      ui.Paint()..color = const ui.Color(0xFFF3F1E8),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx + u * 0.25 + stride * 0.25, baseY - u * 2.75, u * 0.9, u * 2.05),
      ui.Paint()..color = const ui.Color(0xFFC8C5BC),
    );

    // 32-bit shaded jersey torso.
    final torsoRect = ui.Rect.fromLTWH(
      cx - u * 1.45,
      baseY - u * 5.3,
      u * 2.9,
      u * 2.65,
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(torsoRect, ui.Radius.circular(u * 0.3)),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          torsoRect.topLeft,
          torsoRect.bottomRight,
          [jerseyColor, helmetColor],
        ),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.3, baseY - u * 5.25, u * 2.6, u * 0.35),
      ui.Paint()..color = const ui.Color(0x38FFFFFF),
    );

    // Shaded head & batting helmet.
    canvas.drawCircle(
      ui.Offset(cx, baseY - u * 6.2),
      math.max(1.7, u * 0.92),
      ui.Paint()..color = const ui.Color(0xFFF0BE92),
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(cx - u * 1.15, baseY - u * 7.35, u * 2.3, u * 1.05),
        ui.Radius.circular(u * 0.4),
      ),
      ui.Paint()..color = helmetColor,
    );
  }
}

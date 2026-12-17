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
    final u = (scale * 0.80).clamp(2.3, 10.0);

    final outlinePaint = ui.Paint()
      ..color = const ui.Color(0xDD111622)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(0.85, u * 0.13);

    final isMoving = (runner.targetBaseProgress - runner.baseProgress).abs() > 0.01;
    final stride = isMoving ? math.sin(_runClock * 18.0) * u * 0.95 : 0.0;
    final bob = isMoving ? math.sin(_runClock * 36.0).abs() * u * 0.35 : 0.0;

    // Subtle ground ring if runner must retouch origin base after fly-ball catch.
    if (runner.mustTagUp && !runner.isTaggedUp) {
      canvas.drawOval(
        ui.Rect.fromCenter(
          center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.2),
          width: u * 6.0,
          height: u * 2.0,
        ),
        ui.Paint()
          ..color = const ui.Color(0xEEFF5733)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.3, u * 0.3),
      );
    }

    // Ground drop shadow.
    canvas.drawOval(
      ui.Rect.fromCenter(
        center: ui.Offset(feetPos.dx, feetPos.dy + u * 0.22),
        width: u * 4.8,
        height: u * 1.45,
      ),
      ui.Paint()..color = const ui.Color(0x6C100C08),
    );

    final cx = feetPos.dx;
    final baseY = feetPos.dy - bob;

    // Cleats, white socks + team stirrups, and shaded baseball pants.
    final cleatPaint = ui.Paint()..color = const ui.Color(0xFF1A1F28);
    final leftX = cx - u * 0.72 - stride * 0.32;
    final rightX = cx + u * 0.72 + stride * 0.32;

    for (final fx in [leftX, rightX]) {
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(fx - u * 0.48, baseY - u * 0.72, u * 0.96, u * 0.72),
          ui.Radius.circular(u * 0.16),
        ),
        cleatPaint,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(fx - u * 0.40, baseY - u * 1.32, u * 0.80, u * 0.62),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(fx - u * 0.40, baseY - u * 1.32, u * 0.22, u * 0.62),
        ui.Paint()..color = helmetColor,
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(fx + u * 0.18, baseY - u * 1.32, u * 0.22, u * 0.62),
        ui.Paint()..color = helmetColor,
      );
    }

    final pantL = ui.Rect.fromLTWH(cx - u * 1.22 - stride * 0.22, baseY - u * 3.05, u * 0.96, u * 1.80);
    final pantR = ui.Rect.fromLTWH(cx + u * 0.26 + stride * 0.22, baseY - u * 3.05, u * 0.96, u * 1.80);
    canvas.drawRect(pantL, ui.Paint()..color = const ui.Color(0xFFF3F1E8));
    canvas.drawRect(pantR, ui.Paint()..color = const ui.Color(0xFFC8C5BC));
    canvas.drawRect(pantL, outlinePaint);
    canvas.drawRect(pantR, outlinePaint);

    // 32-bit shaded jersey torso & sleeve accents.
    final torsoRect = ui.Rect.fromLTWH(
      cx - u * 1.56,
      baseY - u * 5.65,
      u * 3.12,
      u * 2.70,
    );
    final torsoRRect = ui.RRect.fromRectAndRadius(
      torsoRect,
      ui.Radius.circular(u * 0.34),
    );
    canvas.drawRRect(
      torsoRRect,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          torsoRect.topLeft,
          torsoRect.bottomRight,
          [jerseyColor, helmetColor],
        ),
    );
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 1.36, baseY - u * 5.56, u * 2.72, u * 0.38),
      ui.Paint()..color = const ui.Color(0x38FFFFFF),
    );
    canvas.drawRRect(torsoRRect, outlinePaint);

    // Shaded head & glossy batting helmet with brim.
    final headCenter = ui.Offset(cx, baseY - u * 6.55);
    final headR = math.max(1.85, u * 0.96);
    canvas.drawCircle(
      headCenter,
      headR,
      ui.Paint()..color = const ui.Color(0xFFF2C296),
    );
    canvas.drawCircle(headCenter, headR, outlinePaint);

    final helmet = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(cx - u * 1.24, baseY - u * 7.75, u * 2.48, u * 1.12),
      ui.Radius.circular(u * 0.44),
    );
    canvas.drawRRect(helmet, ui.Paint()..color = helmetColor);
    canvas.drawRRect(helmet, outlinePaint);
    canvas.drawRect(
      ui.Rect.fromLTWH(cx - u * 0.25, baseY - u * 6.86, u * 1.52, u * 0.32),
      ui.Paint()
        ..color = ui.Color.lerp(helmetColor, const ui.Color(0xFF060A14), 0.38)!,
    );
  }
}

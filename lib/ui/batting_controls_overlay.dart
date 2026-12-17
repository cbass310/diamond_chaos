import 'dart:math' as math;

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Clean, corner-free MVP Baseball 2005 Directional Hitting overlay:
/// - **Zero corner swing buttons**: the batter holds Left Stick / WASD / Arrows
///   (or aims with mouse) to bias swing direction (`Up = Fly`, `Down = Grounder`,
///   `Left/Right = Pull/Push`) and presses `Space` / `A (Cross)` for a clean
///   swing or `Shift` / `X (Square)` for a power swing.
/// - Renders a crisp directional influence ring & bias chevrons directly on the
///   strike zone while batting, and hides completely when pitching or fielding.
class BattingControlsOverlay extends StatelessWidget {
  const BattingControlsOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        final isBattingActive =
            !state.cpuBattingEnabled &&
            !state.isGameOver &&
            (state.phase == AtBatPhase.pitchInFlight ||
                (state.cpuPitchingEnabled &&
                    state.phase == AtBatPhase.selectingPitch));

        if (!isBattingActive) {
          return const SizedBox.shrink();
        }

        return Positioned.fill(
          child: MouseRegion(
            onHover: (event) =>
                game.moveReticleToScreenOffset(event.localPosition),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanUpdate: (details) =>
                  game.moveReticleToScreenOffset(details.localPosition),
              onTapDown: (details) =>
                  game.moveReticleToScreenOffset(details.localPosition),
              child: CustomPaint(
                key: const Key('batting_reticle_canvas'),
                painter: _MvpDirectionalBattingPainter(
                  game: game,
                  reticleX: state.reticleX,
                  reticleZ: state.reticleZ,
                  aimX: state.directionalAimX,
                  aimZ: state.directionalAimZ,
                  isPitchInFlight: state.phase == AtBatPhase.pitchInFlight,
                  isLoaded: state.isBatterLoaded,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MvpDirectionalBattingPainter extends CustomPainter {
  _MvpDirectionalBattingPainter({
    required this.game,
    required this.reticleX,
    required this.reticleZ,
    required this.aimX,
    required this.aimZ,
    required this.isPitchInFlight,
    required this.isLoaded,
  });

  final DiamondChaosGame game;
  final double reticleX;
  final double reticleZ;
  final double aimX;
  final double aimZ;
  final bool isPitchInFlight;
  final bool isLoaded;

  @override
  void paint(Canvas canvas, Size size) {
    final zone = game.controller.strikeZone;
    final zoneCenter = game.projection.projectOffset(0.0, 0.0, zone.centerZ);
    final zoneTopLeft = game.projection.projectOffset(
      -zone.halfWidth,
      0.0,
      zone.topZ,
    );
    final zoneBottomRight = game.projection.projectOffset(
      zone.halfWidth,
      0.0,
      zone.bottomZ,
    );
    final zoneRect = Rect.fromLTRB(
      zoneTopLeft.dx,
      zoneTopLeft.dy,
      zoneBottomRight.dx,
      zoneBottomRight.dy,
    );

    final center = game.projection.projectOffset(reticleX, 0.0, reticleZ);
    final pxPerFt = game.projection.scaleAt(0.0);

    // 1. Subtle MVP directional bias chevrons around the strike zone edges
    //    lighting up when the batter holds WASD / Left Stick (Up=Fly, Down=Grounder, L/R=Pull/Push).
    _drawDirectionArrow(
      canvas,
      tip: Offset(zoneCenter.dx, zoneRect.top - 12),
      dir: const Offset(0, -1),
      strength: aimZ > 0.15 ? aimZ : 0.0,
      activeColor: const Color(0xFFFFD84D),
    );
    _drawDirectionArrow(
      canvas,
      tip: Offset(zoneCenter.dx, zoneRect.bottom + 12),
      dir: const Offset(0, 1),
      strength: aimZ < -0.15 ? -aimZ : 0.0,
      activeColor: const Color(0xFF42F57E),
    );
    _drawDirectionArrow(
      canvas,
      tip: Offset(zoneRect.left - 12, zoneCenter.dy),
      dir: const Offset(-1, 0),
      strength: aimX < -0.15 ? -aimX : 0.0,
      activeColor: const Color(0xFF56E0FF),
    );
    _drawDirectionArrow(
      canvas,
      tip: Offset(zoneRect.right + 12, zoneCenter.dy),
      dir: const Offset(1, 0),
      strength: aimX > 0.15 ? aimX : 0.0,
      activeColor: const Color(0xFF56E0FF),
    );

    // 2. Clean translucent directional PCI ring inside the strike zone.
    final contactRadiusPx = math.max(
      14.0,
      AtBatController.normalReticleRadius * pxPerFt * 0.72,
    );
    final powerRadiusPx = math.max(
      8.0,
      AtBatController.powerReticleRadius * pxPerFt * 0.65,
    );

    final delta = center - zoneCenter;
    if (delta.distance > 5.0) {
      canvas.drawLine(
        zoneCenter,
        center,
        Paint()
          ..color = const Color(0x55FFE14D)
          ..strokeWidth = 1.6,
      );
    }

    final ringColor = isLoaded
        ? const Color(0xFFFFB703)
        : (isPitchInFlight
              ? const Color(0xDDFFE14D)
              : const Color(0xAA7CE8FF));

    canvas.drawCircle(
      center,
      contactRadiusPx,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = isLoaded ? 3.0 : 2.0,
    );
    canvas.drawCircle(
      center,
      powerRadiusPx,
      Paint()
        ..color = const Color(0x99FF9F2E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  void _drawDirectionArrow(
    Canvas canvas, {
    required Offset tip,
    required Offset dir,
    required double strength,
    required Color activeColor,
  }) {
    final isActive = strength > 0.05;
    final perp = Offset(-dir.dy, dir.dx);
    final sz = isActive ? 7.5 + strength * 2.5 : 5.5;
    final base = tip - dir * sz;
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(base.dx + perp.dx * (sz * 0.75), base.dy + perp.dy * (sz * 0.75))
      ..lineTo(base.dx - perp.dx * (sz * 0.75), base.dy - perp.dy * (sz * 0.75))
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = isActive
            ? activeColor.withValues(alpha: 0.92)
            : const Color(0x38FFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _MvpDirectionalBattingPainter oldDelegate) =>
      oldDelegate.reticleX != reticleX ||
      oldDelegate.reticleZ != reticleZ ||
      oldDelegate.aimX != aimX ||
      oldDelegate.aimZ != aimZ ||
      oldDelegate.isPitchInFlight != isPitchInFlight ||
      oldDelegate.isLoaded != isLoaded;
}

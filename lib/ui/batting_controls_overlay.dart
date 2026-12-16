import 'dart:math' as math;

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Renders the interactive movable Batting Reticle over the projected strike
/// zone (mouse hover/drag + keyboard control) along with Contact and Power
/// swing buttons.
class BattingControlsOverlay extends StatelessWidget {
  const BattingControlsOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        return Stack(
          children: [
            // Full-screen translucent pointer layer for mouse/touch reticle aiming.
            Positioned.fill(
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
                    painter: _BattingReticlePainter(
                      game: game,
                      reticleX: state.reticleX,
                      reticleZ: state.reticleZ,
                      isPitchInFlight: state.phase == AtBatPhase.pitchInFlight,
                    ),
                  ),
                ),
              ),
            ),

            // Bottom-right Contact & Power swing controls.
            SafeArea(
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12, bottom: 12),
                  child: Container(
                    key: const Key('batting_controls_panel'),
                    width: 248,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xE8101A28),
                      border: Border.all(
                        color: state.phase == AtBatPhase.pitchInFlight
                            ? const Color(0xFFFFD84D)
                            : const Color(0xFF476080),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Flexible(
                              child: Text(
                                'SWING',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Color(0xFF8AE2FF),
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '(${state.reticleX.toStringAsFixed(2)}, ${state.reticleZ.toStringAsFixed(2)})',
                              key: const Key('reticle_coords_text'),
                              style: const TextStyle(
                                color: Color(0xFF9EB3CC),
                                fontSize: 9,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 34,
                                child: ElevatedButton(
                                  key: const Key('contact_swing_button'),
                                  onPressed: () =>
                                      game.triggerSwing(powerSwing: false),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1F7A4C),
                                    foregroundColor: Colors.white,
                                    padding: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  child: const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'CONTACT',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      Text(
                                        '[SPACE]',
                                        style: TextStyle(
                                          fontSize: 8,
                                          color: Color(0xFFC5F5D8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: SizedBox(
                                height: 34,
                                child: ElevatedButton(
                                  key: const Key('power_swing_button'),
                                  onPressed: () =>
                                      game.triggerSwing(powerSwing: true),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFD97706),
                                    foregroundColor: Colors.white,
                                    padding: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  child: const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'POWER',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      Text(
                                        '[X / SHIFT]',
                                        style: TextStyle(
                                          fontSize: 8,
                                          color: Color(0xFFFFECB3),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'AIM: MOUSE OR ARROWS / WASD',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF7D92AD),
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BattingReticlePainter extends CustomPainter {
  _BattingReticlePainter({
    required this.game,
    required this.reticleX,
    required this.reticleZ,
    required this.isPitchInFlight,
  });

  final DiamondChaosGame game;
  final double reticleX;
  final double reticleZ;
  final bool isPitchInFlight;

  @override
  void paint(Canvas canvas, Size size) {
    final center = game.projection.projectOffset(reticleX, 0.0, reticleZ);
    final pxPerFt = game.projection.scaleAt(0.0);

    final contactRadiusPx = math.max(
      12.0,
      AtBatController.normalReticleRadius * pxPerFt,
    );
    final powerRadiusPx = math.max(
      8.0,
      AtBatController.powerReticleRadius * pxPerFt,
    );

    final ringColor = isPitchInFlight
        ? const Color(0xEEFFE14D)
        : const Color(0xCC7CE8FF);

    // Outer contact-swing PCI ring.
    canvas.drawCircle(
      center,
      contactRadiusPx,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Inner power-swing sweet-spot ring.
    canvas.drawCircle(
      center,
      powerRadiusPx,
      Paint()
        ..color = const Color(0xAAFF9F2E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Crisp retro center crosshair.
    final crossPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.6;
    const arm = 6.0;
    canvas.drawLine(
      Offset(center.dx - arm, center.dy),
      Offset(center.dx + arm, center.dy),
      crossPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - arm),
      Offset(center.dx, center.dy + arm),
      crossPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BattingReticlePainter oldDelegate) =>
      oldDelegate.reticleX != reticleX ||
      oldDelegate.reticleZ != reticleZ ||
      oldDelegate.isPitchInFlight != isPitchInFlight;
}

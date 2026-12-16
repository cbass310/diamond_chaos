import 'dart:math' as math;

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:material_ui/material_ui.dart';

/// MVP Batting Controls overlay:
/// - Movable directional aim/reticle over the strike zone (mouse hover/drag +
///   WASD/Arrows)
/// - Contact (`[SPACE]`) and Power (`[SHIFT]`) swing buttons
/// - Toggles for **Load-and-Fire** mode and **Home Run Derby** practice mode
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
            // Full-screen translucent pointer layer for mouse/touch directional aim.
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
                      isLoaded: state.isBatterLoaded,
                    ),
                  ),
                ),
              ),
            ),

            // Bottom-right MVP Batting panel.
            SafeArea(
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 10),
                  child: Container(
                    key: const Key('batting_controls_panel'),
                    width: 252,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xEE18263A), Color(0xF20C1420)],
                      ),
                      border: Border.all(
                        color: state.phase == AtBatPhase.pitchInFlight
                            ? const Color(0xFFFFD84D)
                            : const Color(0xFF476080),
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(5),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x99000000),
                          offset: Offset(2, 2),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                state.isBatterLoaded ? 'LOADED!' : 'MVP SWING',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: state.isBatterLoaded
                                      ? const Color(0xFFFFE566)
                                      : const Color(0xFF8AE2FF),
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8,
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

                        // Contact and Power swing buttons (support hold-to-load when Load & Fire ON).
                        Row(
                          children: [
                            Expanded(
                              child: _SwingActionButton(
                                buttonKey: const Key('contact_swing_button'),
                                label: 'CONTACT',
                                shortcut: '[SPACE]',
                                color: const Color(0xFF1F7A4C),
                                loadAndFire: state.loadAndFireEnabled,
                                onLoadStart: game.startBatterLoad,
                                onSwing: () =>
                                    game.triggerSwing(powerSwing: false),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _SwingActionButton(
                                buttonKey: const Key('power_swing_button'),
                                label: 'POWER',
                                shortcut: '[SHIFT]',
                                color: const Color(0xFFD97706),
                                loadAndFire: state.loadAndFireEnabled,
                                onLoadStart: game.startBatterLoad,
                                onSwing: () =>
                                    game.triggerSwing(powerSwing: true),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),

                        // Load-and-Fire toggle + Home Run Derby practice toggle.
                        Row(
                          children: [
                            Expanded(
                              child: _ModeToggleChip(
                                chipKey: const Key('load_and_fire_toggle'),
                                label: 'LOAD+FIRE',
                                active: state.loadAndFireEnabled,
                                activeColor: const Color(0xFF2B7CD3),
                                onTap: () => game.setLoadAndFire(
                                  !state.loadAndFireEnabled,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _ModeToggleChip(
                                chipKey: const Key('hr_derby_toggle'),
                                label: 'HR DERBY',
                                active: state.homeRunDerbyMode,
                                activeColor: const Color(0xFFC97A10),
                                onTap: () => game.setHomeRunDerby(
                                  !state.homeRunDerbyMode,
                                ),
                              ),
                            ),
                          ],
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

class _SwingActionButton extends StatelessWidget {
  const _SwingActionButton({
    required this.buttonKey,
    required this.label,
    required this.shortcut,
    required this.color,
    required this.loadAndFire,
    required this.onLoadStart,
    required this.onSwing,
  });

  final Key buttonKey;
  final String label;
  final String shortcut;
  final Color color;
  final bool loadAndFire;
  final VoidCallback onLoadStart;
  final VoidCallback onSwing;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      height: 34,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0x66FFFFFF)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            shortcut,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 8,
              color: Color(0xFFE6F4FF),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    if (loadAndFire) {
      return GestureDetector(
        key: buttonKey,
        onTapDown: (_) => onLoadStart(),
        onTapUp: (_) => onSwing(),
        child: child,
      );
    }

    return InkWell(
      key: buttonKey,
      onTap: onSwing,
      child: child,
    );
  }
}

class _ModeToggleChip extends StatelessWidget {
  const _ModeToggleChip({
    required this.chipKey,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  final Key chipKey;
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: chipKey,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: active ? activeColor : const Color(0xFF152233),
          border: Border.all(
            color: active ? const Color(0xFFFFD84D) : const Color(0xFF3E5673),
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '$label: ${active ? "ON" : "OFF"}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? Colors.white : const Color(0xFF9EB3CC),
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BattingReticlePainter extends CustomPainter {
  _BattingReticlePainter({
    required this.game,
    required this.reticleX,
    required this.reticleZ,
    required this.isPitchInFlight,
    required this.isLoaded,
  });

  final DiamondChaosGame game;
  final double reticleX;
  final double reticleZ;
  final bool isPitchInFlight;
  final bool isLoaded;

  @override
  void paint(Canvas canvas, Size size) {
    final center = game.projection.projectOffset(reticleX, 0.0, reticleZ);
    final zoneCenter = game.projection.projectOffset(
      0.0,
      0.0,
      game.controller.strikeZone.centerZ,
    );
    final pxPerFt = game.projection.scaleAt(0.0);

    final contactRadiusPx = math.max(
      12.0,
      AtBatController.normalReticleRadius * pxPerFt,
    );
    final powerRadiusPx = math.max(
      8.0,
      AtBatController.powerReticleRadius * pxPerFt,
    );

    // Subtle directional bias vector line from strike-zone center to reticle.
    final delta = center - zoneCenter;
    if (delta.distance > 6.0) {
      canvas.drawLine(
        zoneCenter,
        center,
        Paint()
          ..color = const Color(0x66FFE14D)
          ..strokeWidth = 1.4,
      );
    }

    final ringColor = isLoaded
        ? const Color(0xFFFFB703)
        : (isPitchInFlight
              ? const Color(0xEEFFE14D)
              : const Color(0xCC7CE8FF));

    // Outer contact-swing PCI ring.
    canvas.drawCircle(
      center,
      contactRadiusPx,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = isLoaded ? 2.8 : 2.0,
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

    // Crisp crosshair.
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
      oldDelegate.isPitchInFlight != isPitchInFlight ||
      oldDelegate.isLoaded != isLoaded;
}

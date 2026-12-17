import 'dart:math' as math;

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/pitch_meter.dart';
import 'package:material_ui/material_ui.dart';

/// MVP Baseball 2005 Pitching Overlay:
/// - **Compact Pitch-Icon Wheel** positioned right next to the strike zone
///   (`4-Seam`, `Curve`, `Slider`, `Changeup` with Hitter's Eye color rings).
/// - **Interactive Strike-Zone Aiming & 3-Click Meter Trigger**: hover/drag
///   with mouse (or use WASD/Arrows/Left Stick) to move the on-field pitch aim
///   cursor; click (or press Enter / Space / A) to step the curved 3-Click MVP
///   Pitch Meter rendered next to the pitcher.
/// - Automatically hides during batting, fielding, and once the 3-click meter
///   is active so the curved meter next to the pitcher stays unobstructed.
class PitchSelectorOverlay extends StatelessWidget {
  const PitchSelectorOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        final isUserPitching =
            !state.cpuPitchingEnabled &&
            !state.isGameOver &&
            state.phase == AtBatPhase.selectingPitch;

        if (!isUserPitching) {
          return const SizedBox.shrink();
        }

        final isMeterIdle =
            state.pitchMeterStage == PitchMeterStage.idle && !state.isWindingUp;

        return LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;

            // Anchor the compact Pitch-Icon Wheel cleanly right next to the
            // strike zone's right edge (clamped comfortably inside safe padding).
            final zoneRight = game.projection.projectOffset(
              game.controller.strikeZone.halfWidth,
              0.0,
              game.controller.strikeZone.centerZ,
            );
            const wheelW = 148.0;
            const wheelH = 144.0;
            final wheelLeft = (zoneRight.dx + 22.0)
                .clamp(24.0, math.max(24.0, w - wheelW - 24.0))
                .toDouble();
            final wheelTop = (zoneRight.dy - wheelH * 0.50)
                .clamp(24.0, math.max(24.0, h - wheelH - 54.0))
                .toDouble();

            return Stack(
              children: [
                // Full-viewport pointer layer: hover/drag aims strike-zone pitch
                // cursor; click drives Press 1 -> Press 2 -> Press 3 on the curved meter!
                Positioned.fill(
                  child: MouseRegion(
                    onHover: isMeterIdle
                        ? (e) => game.setPitchTargetFromScreenOffset(
                              e.localPosition,
                            )
                        : null,
                    child: GestureDetector(
                      key: const Key('pitch_aim_field_layer'),
                      behavior: HitTestBehavior.translucent,
                      onPanUpdate: isMeterIdle
                          ? (d) => game.setPitchTargetFromScreenOffset(
                                d.localPosition,
                              )
                          : null,
                      onTapDown: (_) => game.pressPitchMeter(),
                    ),
                  ),
                ),

                // Compact Pitch-Icon Wheel directly next to the strike zone
                // (hides once Press 1 starts the curved meter next to the pitcher!).
                if (isMeterIdle)
                  Positioned(
                    left: wheelLeft,
                    top: wheelTop,
                    width: wheelW,
                    child: _PitchIconWheel(
                      selectedPitch: state.selectedPitch,
                      onSelectPitch: game.selectPitch,
                      onStartPitchMeter: game.pressPitchMeter,
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  static String shortCode(PitchType pitch) => switch (pitch) {
    PitchType.fourSeamFastball => '4S',
    PitchType.curveball => 'CB',
    PitchType.slider => 'SL',
    PitchType.changeup => 'CH',
  };

  static Color eyeColor(HittersEyeColor c) => switch (c) {
    HittersEyeColor.red => const Color(0xFFFF3838),
    HittersEyeColor.blue => const Color(0xFF2CB8FF),
    HittersEyeColor.yellow => const Color(0xFFFFE536),
    HittersEyeColor.green => const Color(0xFF28F06E),
  };
}

class _PitchIconWheel extends StatelessWidget {
  const _PitchIconWheel({
    required this.selectedPitch,
    required this.onSelectPitch,
    required this.onStartPitchMeter,
  });

  final PitchType selectedPitch;
  final void Function(PitchType pitch) onSelectPitch;
  final VoidCallback onStartPitchMeter;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('pitch_icon_wheel'),
      mainAxisSize: MainAxisSize.min,
      children: [
        // Compass diamond wheel: 4S (top), SL (left), CH (right), CB (bottom),
        // with a crisp center PITCH trigger hub.
        SizedBox(
          width: 138,
          height: 122,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle dark circular wheel ring behind the 4 icons.
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xB809121F),
                  border: Border.all(
                    color: const Color(0x775A86B8),
                    width: 1.5,
                  ),
                ),
              ),

              // Top: 4-Seam Fastball [1]
              Positioned(
                top: 0,
                child: _PitchWheelNode(
                  pitch: PitchType.fourSeamFastball,
                  hotkey: '1',
                  selected: selectedPitch == PitchType.fourSeamFastball,
                  onTap: () => onSelectPitch(PitchType.fourSeamFastball),
                ),
              ),

              // Left: Slider [3]
              Positioned(
                left: 0,
                child: _PitchWheelNode(
                  pitch: PitchType.slider,
                  hotkey: '3',
                  selected: selectedPitch == PitchType.slider,
                  onTap: () => onSelectPitch(PitchType.slider),
                ),
              ),

              // Right: Changeup [4]
              Positioned(
                right: 0,
                child: _PitchWheelNode(
                  pitch: PitchType.changeup,
                  hotkey: '4',
                  selected: selectedPitch == PitchType.changeup,
                  onTap: () => onSelectPitch(PitchType.changeup),
                ),
              ),

              // Bottom: Curveball [2]
              Positioned(
                bottom: 0,
                child: _PitchWheelNode(
                  pitch: PitchType.curveball,
                  hotkey: '2',
                  selected: selectedPitch == PitchType.curveball,
                  onTap: () => onSelectPitch(PitchType.curveball),
                ),
              ),

              // Center PITCH hub (starts Press 1 on the 3-click MVP Pitch Meter).
              GestureDetector(
                key: const Key('throw_pitch_button'),
                onTap: onStartPitchMeter,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFE03E2E), Color(0xFF9C1F14)],
                    ),
                    border: Border.all(
                      color: const Color(0xFFFFE566),
                      width: 1.8,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0xAA000000), blurRadius: 5),
                    ],
                  ),
                  child: const Text(
                    'GO',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xD6091220),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0x666FA2DB)),
          ),
          child: const Text(
            'AIM + ENTER / CLICK',
            style: TextStyle(
              color: Color(0xFFD8EBFF),
              fontSize: 7.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ],
    );
  }
}

class _PitchWheelNode extends StatelessWidget {
  const _PitchWheelNode({
    required this.pitch,
    required this.hotkey,
    required this.selected,
    required this.onTap,
  });

  final PitchType pitch;
  final String hotkey;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ring = PitchSelectorOverlay.eyeColor(pitch.hittersEyeColor);
    final code = PitchSelectorOverlay.shortCode(pitch);

    return GestureDetector(
      key: Key('pitch_btn_${pitch.name}'),
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? const Color(0xF01C3B66) : const Color(0xDF0D1829),
          border: Border.all(
            color: selected ? const Color(0xFFFFE566) : ring,
            width: selected ? 2.6 : 1.8,
          ),
          boxShadow: [
            BoxShadow(
              color: selected ? ring.withValues(alpha: 0.65) : const Color(0x88000000),
              blurRadius: selected ? 8 : 4,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              code,
              style: TextStyle(
                color: selected ? const Color(0xFFFFF4C2) : Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                height: 1.0,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${pitch.speedMph.round()}',
              style: TextStyle(
                color: ring,
                fontSize: 7.5,
                fontWeight: FontWeight.w900,
                fontFamily: 'monospace',
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

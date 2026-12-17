import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'hud_safe_frame.dart';

/// Context-aware bottom-left MVP Pitch Selector (4-Seam, Curveball, Slider,
/// Changeup with Hitter's Eye color dots), interactive Strike-Zone Target Aim
/// Pad, and live MVP Pitch Accuracy Meter.
///
/// Hidden whenever the user is batting (`cpuPitchingEnabled` or once the pitch
/// is in flight / in play).
class PitchSelectorOverlay extends StatelessWidget {
  const PitchSelectorOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        final isVisible =
            !state.cpuPitchingEnabled &&
            !state.isGameOver &&
            state.phase == AtBatPhase.selectingPitch;
        if (!isVisible) {
          return const SizedBox.shrink();
        }

        final enabled = state.canSelectPitch;
        return HudSafeFrame(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 42),
              child: Opacity(
                opacity: enabled ? 1.0 : 0.70,
                child: Container(
                  key: const Key('pitch_selector_panel'),
                  width: 266,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xEE18263A), Color(0xF50B1320)],
                    ),
                    border: Border.all(
                      color: enabled
                          ? const Color(0xFF6BB8FF)
                          : const Color(0xFF3A4D66),
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0xAA000000),
                        offset: Offset(0, 3),
                        blurRadius: 8,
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
                          const Flexible(
                            child: Text(
                              'PITCH [1-4]',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFF8AE2FF),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          if (state.lastPitchAccuracy != null)
                            Text(
                              'ACC ${(state.lastPitchAccuracy! * 100).round()}%',
                              style: const TextStyle(
                                color: Color(0xFFFFE566),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                fontFamily: 'monospace',
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),

                      // Pitch buttons (left) + interactive Strike-Zone Aim Pad (right).
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final pitch in PitchType.values)
                                  _PitchOptionButton(
                                    pitch: pitch,
                                    selected: state.selectedPitch == pitch,
                                    enabled: enabled,
                                    onTap: () => game.selectPitch(pitch),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          _PitchTargetPad(
                            targetX: state.pitchTargetX,
                            targetZ: state.pitchTargetZ,
                            enabled: enabled,
                            onTargetChanged: game.setPitchTarget,
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),

                      // Oscillating MVP Pitch Accuracy Meter bar.
                      _PitchAccuracyMeter(value: state.pitchMeterValue),
                      const SizedBox(height: 6),

                      // Throw Pitch action button.
                      SizedBox(
                        height: 28,
                        child: ElevatedButton(
                          key: const Key('throw_pitch_button'),
                          onPressed: enabled ? () => game.startPitch() : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD93829),
                            disabledBackgroundColor: const Color(0xFF394657),
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          child: Text(
                            state.isWindingUp
                                ? 'WINDING UP...'
                                : 'THROW ${_shortPitchLabel(state.selectedPitch)} [ENTER]',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static String _shortPitchLabel(PitchType pitch) => switch (pitch) {
    PitchType.fourSeamFastball => '4-SEAM',
    PitchType.curveball => 'CURVE',
    PitchType.slider => 'SLIDER',
    PitchType.changeup => 'CHANGE',
  };

  static Color _eyeDotColor(HittersEyeColor c) => switch (c) {
    HittersEyeColor.red => const Color(0xFFFF3B3B),
    HittersEyeColor.blue => const Color(0xFF33A8FF),
    HittersEyeColor.yellow => const Color(0xFFFFE033),
    HittersEyeColor.green => const Color(0xFF2EE86C),
  };
}

class _PitchOptionButton extends StatelessWidget {
  const _PitchOptionButton({
    required this.pitch,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final PitchType pitch;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = PitchSelectorOverlay._shortPitchLabel(pitch);
    final dotColor = PitchSelectorOverlay._eyeDotColor(pitch.hittersEyeColor);

    return InkWell(
      key: Key('pitch_btn_${pitch.name}'),
      onTap: enabled ? onTap : null,
      child: Container(
        width: 91,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF23538A) : const Color(0xFF162334),
          border: Border.all(
            color: selected ? const Color(0xFFFFD84D) : const Color(0xFF3A5270),
            width: selected ? 1.8 : 1,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
              ),
            ),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? const Color(0xFFFFF4C2) : Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              '${pitch.speedMph.round()}',
              style: const TextStyle(
                color: Color(0xFF8AE2FF),
                fontSize: 9,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive mini strike-zone target pad allowing the pitcher to aim a spot.
class _PitchTargetPad extends StatelessWidget {
  const _PitchTargetPad({
    required this.targetX,
    required this.targetZ,
    required this.enabled,
    required this.onTargetChanged,
  });

  final double targetX;
  final double targetZ;
  final bool enabled;
  final void Function(double x, double z) onTargetChanged;

  static const double _padW = 50.0;
  static const double _padH = 54.0;

  void _updateFromLocal(Offset local) {
    if (!enabled) {
      return;
    }
    final nx = ((local.dx / _padW) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final nz = (1.0 - (local.dy / _padH)).clamp(0.0, 1.0);
    final worldX = nx * 1.15;
    final worldZ = 1.2 + nz * 2.6;
    onTargetChanged(worldX, worldZ);
  }

  @override
  Widget build(BuildContext context) {
    final dotX =
        (((targetX / 1.15) + 1.0) * 0.5 * _padW).clamp(4.0, _padW - 4.0);
    final dotY =
        ((1.0 - ((targetZ - 1.2) / 2.6)) * _padH).clamp(4.0, _padH - 4.0);

    return GestureDetector(
      key: const Key('pitch_target_pad'),
      onTapDown: (d) => _updateFromLocal(d.localPosition),
      onPanUpdate: (d) => _updateFromLocal(d.localPosition),
      child: Container(
        width: _padW,
        height: _padH,
        decoration: BoxDecoration(
          color: const Color(0xFF0E1929),
          border: Border.all(color: const Color(0xFF5D84B3)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 9,
              right: 9,
              top: 8,
              bottom: 8,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0x88FFFFFF)),
                ),
              ),
            ),
            Positioned(
              left: dotX - 4,
              top: dotY - 4,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFF4D4D),
                  border: Border.all(color: Colors.white, width: 1.2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PitchAccuracyMeter extends StatelessWidget {
  const _PitchAccuracyMeter({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'MVP PITCH METER',
          style: TextStyle(
            color: Color(0xFF9EB3CC),
            fontSize: 8,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 2),
        SizedBox(
          key: const Key('pitch_accuracy_meter'),
          height: 13,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final markerX =
                  (value.clamp(0.0, 1.0) * (w - 4)).clamp(0.0, w - 4);
              return Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: const Color(0xFF8EA1B8)),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFFD63232),
                          Color(0xFFF2B705),
                          Color(0xFF2ECC58),
                          Color(0xFFF2B705),
                          Color(0xFFD63232),
                        ],
                        stops: [0.0, 0.30, 0.50, 0.70, 1.0],
                      ),
                    ),
                  ),
                  Positioned(
                    left: w * 0.5 - 1,
                    top: 0,
                    bottom: 0,
                    child: Container(width: 2, color: const Color(0x88000000)),
                  ),
                  Positioned(
                    left: markerX,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      width: 4,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.black, width: 0.8),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

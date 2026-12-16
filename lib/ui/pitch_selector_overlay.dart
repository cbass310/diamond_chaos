import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/pitch_type.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom-left retro Pitch Selector (4-Seam, Curveball, Slider, Changeup)
/// paired with a live oscillating pitch timing/accuracy meter and throw button.
class PitchSelectorOverlay extends StatelessWidget {
  const PitchSelectorOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        final enabled = state.canSelectPitch;
        return SafeArea(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 12),
              child: Opacity(
                opacity: enabled ? 1.0 : 0.62,
                child: Container(
                  key: const Key('pitch_selector_panel'),
                  width: 282,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xE8101A28),
                    border: Border.all(
                      color: enabled
                          ? const Color(0xFF66B2FF)
                          : const Color(0xFF3A4D66),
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
                          const Text(
                            'PITCH SELECT [1-4]',
                            style: TextStyle(
                              color: Color(0xFF8AE2FF),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                            ),
                          ),
                          if (state.lastPitchAccuracy != null)
                            Text(
                              'ACC ${(state.lastPitchAccuracy! * 100).round()}%',
                              style: const TextStyle(
                                color: Color(0xFFFFE566),
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                fontFamily: 'monospace',
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // 2x2 grid of retro pitch selection buttons.
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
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
                      const SizedBox(height: 8),

                      // Oscillating timing/accuracy meter bar.
                      _PitchAccuracyMeter(value: state.pitchMeterValue),
                      const SizedBox(height: 7),

                      // Throw Pitch action button.
                      SizedBox(
                        height: 30,
                        child: ElevatedButton(
                          key: const Key('throw_pitch_button'),
                          onPressed: enabled ? () => game.startPitch() : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD93829),
                            disabledBackgroundColor: const Color(0xFF394657),
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          child: Text(
                            state.isWindingUp
                                ? 'WINDING UP...'
                                : (enabled
                                      ? 'THROW ${ _shortPitchLabel(state.selectedPitch) } [ENTER]'
                                      : 'PITCH IN PLAY'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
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
    return InkWell(
      key: Key('pitch_btn_${pitch.name}'),
      onTap: enabled ? onTap : null,
      child: Container(
        width: 128,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF23538A) : const Color(0xFF162334),
          border: Border.all(
            color: selected ? const Color(0xFFFFD84D) : const Color(0xFF3A5270),
            width: selected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? const Color(0xFFFFF4C2) : Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              '${pitch.speedMph.round()}',
              style: const TextStyle(
                color: Color(0xFF8AE2FF),
                fontSize: 10,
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
          'ACCURACY METER',
          style: TextStyle(
            color: Color(0xFF9EB3CC),
            fontSize: 8,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 3),
        SizedBox(
          key: const Key('pitch_accuracy_meter'),
          height: 14,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final markerX = (value.clamp(0.0, 1.0) * (w - 4)).clamp(0.0, w - 4);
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
                  // Center sweet-spot tick.
                  Positioned(
                    left: w * 0.5 - 1,
                    top: 0,
                    bottom: 0,
                    child: Container(
                      width: 2,
                      color: const Color(0x88000000),
                    ),
                  ),
                  // Moving white needle.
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

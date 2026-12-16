import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom-center MVP Fielding HUD overlay providing:
/// - **Assisted Fielding** toggle (`ON`/`OFF`)
/// - On-screen **Hold-to-Throw Accuracy Meter** (weak underthrow, crisp green
///   laser zone `0.55..0.80`, wild red overthrow `> 0.80`) + **HOLD TO THROW [E]**
///   button when a fielder scoops a ball in play!
class FieldingOverlay extends StatelessWidget {
  const FieldingOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        final showThrow = state.showThrowMeter;
        final canCharge = state.fieldingPhase == FieldingPhase.chargingThrow;

        return SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                key: const Key('fielding_overlay_panel'),
                width: 224,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xEE18263A), Color(0xF20C1420)],
                  ),
                  border: Border.all(
                    color: showThrow
                        ? const Color(0xFF39E670)
                        : const Color(0xFF476080),
                    width: showThrow ? 2.2 : 1.5,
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
                    // Assisted Fielding toggle row.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            state.ballHolderLabel != null
                                ? 'DEF: ${state.ballHolderLabel}'
                                : 'FIELDING',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF8AE2FF),
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          key: const Key('assisted_fielding_toggle'),
                          onTap: () =>
                              game.setAssistedFielding(!state.assistedFielding),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: state.assistedFielding
                                  ? const Color(0xFF1F7A4C)
                                  : const Color(0xFF2C3A4E),
                              border: Border.all(
                                color: state.assistedFielding
                                    ? const Color(0xFF66F29B)
                                    : const Color(0xFF5D7594),
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              'ASSIST: ${state.assistedFielding ? "ON" : "OFF"}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    if (showThrow) ...[
                      const SizedBox(height: 6),
                      _ThrowAccuracyMeterBar(value: state.throwMeterValue),
                      const SizedBox(height: 6),
                      GestureDetector(
                        key: const Key('hold_to_throw_button'),
                        onTapDown: canCharge
                            ? (_) => game.beginFieldingThrowCharge()
                            : null,
                        onTapUp: canCharge
                            ? (_) => game.releaseFieldingThrow()
                            : null,
                        onTapCancel: canCharge
                            ? () => game.releaseFieldingThrow()
                            : null,
                        child: Container(
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: state.isChargingThrow
                                ? const Color(0xFF28A745)
                                : (canCharge
                                      ? const Color(0xFF1E6BB8)
                                      : const Color(0xFF394657)),
                            border: Border.all(
                              color: state.isChargingThrow
                                  ? const Color(0xFFFFE566)
                                  : const Color(0x88FFFFFF),
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            state.isChargingThrow
                                ? 'RELEASE IN GREEN!'
                                : (canCharge
                                      ? 'HOLD THROW TO 1B [E]'
                                      : 'THROW IN FLIGHT'),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ThrowAccuracyMeterBar extends StatelessWidget {
  const _ThrowAccuracyMeterBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('throw_accuracy_meter'),
      height: 14,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final greenLeft = w * FieldingController.greenZoneMin;
          final greenWidth =
              w * (FieldingController.greenZoneMax - FieldingController.greenZoneMin);
          final redLeft = w * FieldingController.greenZoneMax;
          final redWidth = w * (1.0 - FieldingController.greenZoneMax);
          final fillW = (value.clamp(0.0, 1.0) * w).clamp(0.0, w);

          return ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Stack(
              children: [
                // Base weak/underthrow zone (0.0 .. 0.55).
                Container(color: const Color(0xFF4A5568)),
                // Green laser sweet spot (0.55 .. 0.80).
                Positioned(
                  left: greenLeft,
                  width: greenWidth,
                  top: 0,
                  bottom: 0,
                  child: Container(color: const Color(0xFF28B852)),
                ),
                // Red overthrow danger zone (0.80 .. 1.0).
                Positioned(
                  left: redLeft,
                  width: redWidth,
                  top: 0,
                  bottom: 0,
                  child: Container(color: const Color(0xFFD63232)),
                ),
                // Active charge fill bar.
                Positioned(
                  left: 0,
                  width: fillW,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    color: const Color(0xAAFFFFFF),
                  ),
                ),
                // Crisp outer border.
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

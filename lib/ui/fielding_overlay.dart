import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom-center MVP Fielding HUD overlay providing:
/// - **Assisted Fielding** toggle (`ON`/`OFF`)
/// - **Base-Target Throw Buttons** (`1B [1]`, `2B [2]`, `3B [3]`, `HOME [4]`)
/// - Automatic **Cutoff Relay** indicator badge on deep outfield throws
/// - On-screen **Hold-to-Throw Accuracy Meter** + **HOLD THROW [E]** button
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
        final targetLabel = state.targetThrowBase.label;

        return SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                key: const Key('fielding_overlay_panel'),
                width: 236,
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
                    // Header + Assisted Fielding toggle row.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            state.isRelayActive
                                ? 'RELAY: ${state.cutoffFielderLabel ?? "CUT"}'
                                : (state.ballHolderLabel != null
                                      ? 'DEF: ${state.ballHolderLabel}'
                                      : 'FIELDING'),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: state.isRelayActive
                                  ? const Color(0xFFFFE566)
                                  : const Color(0xFF8AE2FF),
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
                    const SizedBox(height: 5),

                    // Base-target throw selector row (1B / 2B / 3B / HOME).
                    Row(
                      children: [
                        Expanded(
                          child: _BaseTargetButton(
                            buttonKey: const Key('throw_target_1B'),
                            label: '1B',
                            hotkey: '1',
                            selected: state.targetThrowBase == Base.first,
                            onTap: () => game.selectThrowTarget(Base.first),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: _BaseTargetButton(
                            buttonKey: const Key('throw_target_2B'),
                            label: '2B',
                            hotkey: '2',
                            selected: state.targetThrowBase == Base.second,
                            onTap: () => game.selectThrowTarget(Base.second),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: _BaseTargetButton(
                            buttonKey: const Key('throw_target_3B'),
                            label: '3B',
                            hotkey: '3',
                            selected: state.targetThrowBase == Base.third,
                            onTap: () => game.selectThrowTarget(Base.third),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: _BaseTargetButton(
                            buttonKey: const Key('throw_target_HOME'),
                            label: 'HM',
                            hotkey: '4',
                            selected: state.targetThrowBase == Base.home,
                            onTap: () => game.selectThrowTarget(Base.home),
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
                                      ? 'THROW TO $targetLabel [E]'
                                      : (state.isRelayActive
                                            ? 'RELAYING TO $targetLabel'
                                            : 'THROW IN FLIGHT')),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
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

class _BaseTargetButton extends StatelessWidget {
  const _BaseTargetButton({
    required this.buttonKey,
    required this.label,
    required this.hotkey,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final String hotkey;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF23538A) : const Color(0xFF142030),
          border: Border.all(
            color: selected ? const Color(0xFFFFD84D) : const Color(0xFF3C5472),
            width: selected ? 1.6 : 1.0,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          '$label[$hotkey]',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? const Color(0xFFFFF4C2) : const Color(0xFFBDD0E6),
            fontSize: 8,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      ),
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
              w *
              (FieldingController.greenZoneMax -
                  FieldingController.greenZoneMin);
          final redLeft = w * FieldingController.greenZoneMax;
          final redWidth = w * (1.0 - FieldingController.greenZoneMax);
          final fillW = (value.clamp(0.0, 1.0) * w).clamp(0.0, w);

          return ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Stack(
              children: [
                Container(color: const Color(0xFF4A5568)),
                Positioned(
                  left: greenLeft,
                  width: greenWidth,
                  top: 0,
                  bottom: 0,
                  child: Container(color: const Color(0xFF28B852)),
                ),
                Positioned(
                  left: redLeft,
                  width: redWidth,
                  top: 0,
                  bottom: 0,
                  child: Container(color: const Color(0xFFD63232)),
                ),
                Positioned(
                  left: 0,
                  width: fillW,
                  top: 0,
                  bottom: 0,
                  child: Container(color: const Color(0xAAFFFFFF)),
                ),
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

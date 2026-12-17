import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'hud_safe_frame.dart';

/// Ultra-clean context-aware MVP Fielding prompt overlay.
///
/// - **Completely hidden** during pitching and batting — appears ONLY during
///   `AtBatPhase.ballInPlay` (or while a throw is in flight).
/// - The actual Hold-to-Throw green/yellow/red accuracy meter renders directly
///   above the active fielder on the Flame canvas ([FielderComponent]), while
///   this sleek bottom strip provides hold-and-release base buttons (`1/2/3/4`)
///   and the `ASSIST` toggle.
class FieldingOverlay extends StatelessWidget {
  const FieldingOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        final isVisible =
            !state.isGameOver &&
            (state.phase == AtBatPhase.ballInPlay || state.showThrowMeter);
        if (!isVisible) {
          return const SizedBox.shrink();
        }

        final isCharging = state.isChargingThrow;

        return HudSafeFrame(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 42),
              child: Container(
                key: const Key('fielding_overlay_panel'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xE8142236), Color(0xF009111D)],
                  ),
                  border: Border.all(
                    color: isCharging
                        ? const Color(0xFF39F278)
                        : const Color(0xFF5679A3),
                    width: isCharging ? 2.0 : 1.4,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0xAA000000),
                      offset: Offset(0, 3),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.isRelayActive
                          ? 'RELAY ${state.cutoffFielderLabel ?? "CUT"}'
                          : (state.ballHolderLabel != null
                                ? '${state.ballHolderLabel} HOLD:'
                                : 'THROW:'),
                      style: TextStyle(
                        color: state.isRelayActive
                            ? const Color(0xFFFFE566)
                            : const Color(0xFF8AE2FF),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(width: 7),
                    _HoldBaseChip(
                      buttonKey: const Key('throw_target_1B'),
                      label: '1B',
                      hotkey: '1/B',
                      selected: state.targetThrowBase == Base.first,
                      onHoldStart: () => game.holdThrowButton(Base.first),
                      onHoldEnd: () => game.releaseThrowButton(Base.first),
                    ),
                    const SizedBox(width: 4),
                    _HoldBaseChip(
                      buttonKey: const Key('throw_target_2B'),
                      label: '2B',
                      hotkey: '2/Y',
                      selected: state.targetThrowBase == Base.second,
                      onHoldStart: () => game.holdThrowButton(Base.second),
                      onHoldEnd: () => game.releaseThrowButton(Base.second),
                    ),
                    const SizedBox(width: 4),
                    _HoldBaseChip(
                      buttonKey: const Key('throw_target_3B'),
                      label: '3B',
                      hotkey: '3/X',
                      selected: state.targetThrowBase == Base.third,
                      onHoldStart: () => game.holdThrowButton(Base.third),
                      onHoldEnd: () => game.releaseThrowButton(Base.third),
                    ),
                    const SizedBox(width: 4),
                    _HoldBaseChip(
                      buttonKey: const Key('throw_target_HOME'),
                      label: 'HM',
                      hotkey: '4/A',
                      selected: state.targetThrowBase == Base.home,
                      onHoldStart: () => game.holdThrowButton(Base.home),
                      onHoldEnd: () => game.releaseThrowButton(Base.home),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      key: const Key('assisted_fielding_toggle'),
                      onTap: () =>
                          game.setAssistedFielding(!state.assistedFielding),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: state.assistedFielding
                              ? const Color(0xFF1F7A4C)
                              : const Color(0xFF28364A),
                          border: Border.all(
                            color: state.assistedFielding
                                ? const Color(0xFF66F29B)
                                : const Color(0xFF5D7594),
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'ASSIST ${state.assistedFielding ? "ON" : "OFF"}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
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

class _HoldBaseChip extends StatelessWidget {
  const _HoldBaseChip({
    required this.buttonKey,
    required this.label,
    required this.hotkey,
    required this.selected,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  final Key buttonKey;
  final String label;
  final String hotkey;
  final bool selected;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: buttonKey,
      onTapDown: (_) => onHoldStart(),
      onTapUp: (_) => onHoldEnd(),
      onTapCancel: onHoldEnd,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF23538A) : const Color(0xFF132031),
          border: Border.all(
            color: selected ? const Color(0xFFFFD84D) : const Color(0xFF3E5878),
            width: selected ? 1.6 : 1.0,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          '$label[$hotkey]',
          style: TextStyle(
            color: selected ? const Color(0xFFFFF4C2) : const Color(0xFFC5D8EE),
            fontSize: 8.5,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      ),
    );
  }
}

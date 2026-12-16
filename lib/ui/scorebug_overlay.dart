import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:material_ui/material_ui.dart';

/// Retro 16-bit broadcast Scorebug displaying Balls, Strikes, Outs, Inning/Runs,
/// batted-ball Exit Velocity & Launch Angle metrics, and Hit Result banners
/// (including Home Run callouts).
class ScorebugOverlay extends StatelessWidget {
  const ScorebugOverlay({required this.game, super.key});

  final DiamondChaosGame game;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        return SafeArea(
          child: Stack(
            children: [
              // Top-left retro broadcast scorebug (B / S / O + Inning & Runs).
              Positioned(
                top: 10,
                left: 12,
                child: _RetroScorebugCard(state: state),
              ),

              // Top-right Statcast telemetry readout (Exit Velocity & Launch Angle).
              Positioned(
                top: 10,
                right: 12,
                child: _HitMetricsCard(state: state),
              ),

              // Centered arcade Hit Result / Home Run Banner + Next Pitch button.
              if (state.resultBanner != null)
                Align(
                  alignment: const Alignment(0.0, -0.35),
                  child: _ResultBannerCard(
                    state: state,
                    onNextPitch: state.canAdvancePitch
                        ? game.advanceToNextPitch
                        : null,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RetroScorebugCard extends StatelessWidget {
  const _RetroScorebugCard({required this.state});

  final GameHudState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('retro_scorebug'),
      width: 224,
      decoration: BoxDecoration(
        color: const Color(0xE8101A28),
        border: Border.all(color: const Color(0xFFFFD84D), width: 2),
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            offset: Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header strip.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: const Color(0xFF1E3E66),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'DIAMOND CHAOS',
                  style: TextStyle(
                    color: Color(0xFFFFF2B2),
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
                Text(
                  'INN ${state.inning}',
                  style: const TextStyle(
                    color: Color(0xFF8AE2FF),
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),

          // B / S / O LED indicator rows.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Column(
              children: [
                _CountDotRow(
                  label: 'B',
                  count: state.balls,
                  maxDots: 3,
                  activeColor: const Color(0xFF39D95A),
                ),
                const SizedBox(height: 4),
                _CountDotRow(
                  label: 'S',
                  count: state.strikes,
                  maxDots: 2,
                  activeColor: const Color(0xFFFFC533),
                ),
                const SizedBox(height: 4),
                _CountDotRow(
                  label: 'O',
                  count: state.outs,
                  maxDots: 2,
                  activeColor: const Color(0xFFFF4A4A),
                ),
              ],
            ),
          ),

          // Runs / Hits / HR footer.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: const BoxDecoration(
              color: Color(0xFF0B121C),
              border: Border(top: BorderSide(color: Color(0xFF2F4462))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _MiniStat(label: 'R', value: '${state.runs}'),
                _MiniStat(label: 'H', value: '${state.hits}'),
                _MiniStat(
                  label: 'HR',
                  value: '${state.homeRuns}',
                  highlight: state.homeRuns > 0,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountDotRow extends StatelessWidget {
  const _CountDotRow({
    required this.label,
    required this.count,
    required this.maxDots,
    required this.activeColor,
  });

  final String label;
  final int count;
  final int maxDots;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 18,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFFD6E4F5),
              fontSize: 12,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
            ),
          ),
        ),
        for (var i = 0; i < maxDots; i++) ...[
          Container(
            width: 11,
            height: 11,
            margin: const EdgeInsets.only(right: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < count ? activeColor : const Color(0xFF233042),
              border: Border.all(
                color: i < count
                    ? const Color(0xFFFFFFFF)
                    : const Color(0xFF475B75),
                width: 1.2,
              ),
            ),
          ),
        ],
        const Spacer(),
        Text(
          '$count',
          key: Key('count_$label'),
          style: TextStyle(
            color: count > 0 ? activeColor : const Color(0xFF8EA1B8),
            fontSize: 12,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: const TextStyle(
            color: Color(0xFF7D92AD),
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: highlight
                ? const Color(0xFFFFD84D)
                : const Color(0xFFFFFFFF),
            fontSize: 11,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class _HitMetricsCard extends StatelessWidget {
  const _HitMetricsCard({required this.state});

  final GameHudState state;

  @override
  Widget build(BuildContext context) {
    final swing = state.lastSwing;
    final hasContact = swing != null && swing.contactMade;
    final exitText = hasContact
        ? '${swing.exitVelocityMph!.toStringAsFixed(1)} MPH'
        : '--.- MPH';
    final launchText = hasContact
        ? '${swing.launchAngleDeg!.toStringAsFixed(1)}°'
        : '--.-°';
    final distText = state.lastHitDistanceFt != null
        ? '${state.lastHitDistanceFt!.round()} FT'
        : '--- FT';

    return Container(
      key: const Key('hit_metrics_card'),
      width: 232,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xE8101A28),
        border: Border.all(
          color: state.isHomeRun
              ? const Color(0xFFFFD84D)
              : const Color(0xFF567399),
          width: 2,
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'BATTED BALL',
            style: TextStyle(
              color: Color(0xFF8AE2FF),
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          _MetricRow(label: 'EXIT VELO', value: exitText),
          _MetricRow(label: 'LAUNCH ANG', value: launchText),
          _MetricRow(label: 'DISTANCE', value: distText),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF9EB3CC),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFFFF4C2),
              fontSize: 11,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultBannerCard extends StatelessWidget {
  const _ResultBannerCard({
    required this.state,
    required this.onNextPitch,
  });

  final GameHudState state;
  final VoidCallback? onNextPitch;

  @override
  Widget build(BuildContext context) {
    final isHr = state.isHomeRun;
    return Container(
      key: const Key('hit_result_banner'),
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: isHr ? const Color(0xF23A1C00) : const Color(0xEB101B2B),
        border: Border.all(
          color: isHr ? const Color(0xFFFFD83B) : const Color(0xFF84C6FF),
          width: isHr ? 3 : 2,
        ),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Color(0xBB000000),
            offset: Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            state.resultBanner!,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isHr ? const Color(0xFFFFE566) : const Color(0xFFFFFFFF),
              fontSize: isHr ? 26 : 20,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.6,
            ),
          ),
          if (state.resultDetail != null) ...[
            const SizedBox(height: 3),
            Text(
              state.resultDetail!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFD2E6FF),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFamily: 'monospace',
              ),
            ),
          ],
          if (onNextPitch != null) ...[
            const SizedBox(height: 8),
            ElevatedButton(
              key: const Key('next_pitch_button'),
              onPressed: onNextPitch,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2874C8),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'NEXT PITCH [ENTER]',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

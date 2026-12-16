import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/pitch_type.dart';
import 'package:material_ui/material_ui.dart';

/// Retro 32-bit beveled broadcast Scorebug displaying Balls, Strikes, Outs,
/// Inning/Runs/Hits/HR, a top-center live Broadcast Ticker with audio mute
/// toggle, Hitter's Eye tell indicator, Exit Velocity & Launch Angle metrics,
/// Home Run distance banner, and play-result callouts.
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
              // Top-left 32-bit broadcast scorebug (B / S / O + Inning & Runs).
              Positioned(
                top: 10,
                left: 10,
                child: _RetroScorebugCard(state: state),
              ),

              // Top-center sleek Broadcast Ticker & HUD audio mute toggle
              // docked clear of the strike zone.
              Positioned(
                top: 10,
                left: 250,
                right: 254,
                child: _BroadcastTickerBar(
                  ticker: state.broadcastTicker,
                  isMuted: state.isMuted,
                  isHomeRun: state.isHomeRun,
                  onToggleMute: game.toggleMute,
                ),
              ),

              // Top-right Statcast telemetry readout (Exit Velocity & Launch Angle)
              // + live Hitter's Eye pitch-tell badge.
              Positioned(
                top: 10,
                right: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HitMetricsCard(state: state),
                    if (state.hittersEye.isVisible &&
                        state.hittersEye.color != null) ...[
                      const SizedBox(height: 6),
                      _HittersEyeBadge(color: state.hittersEye.color!),
                    ],
                  ],
                ),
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

class _BroadcastTickerBar extends StatelessWidget {
  const _BroadcastTickerBar({
    required this.ticker,
    required this.isMuted,
    required this.isHomeRun,
    required this.onToggleMute,
  });

  final String ticker;
  final bool isMuted;
  final bool isHomeRun;
  final VoidCallback onToggleMute;

  @override
  Widget build(BuildContext context) {
    final borderColor = isHomeRun
        ? const Color(0xFFFFD84D)
        : const Color(0xFF4A73A6);

    return Container(
      key: const Key('broadcast_ticker'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xEE18263A), Color(0xF20A111D)],
        ),
        border: Border.all(color: borderColor, width: 2),
        borderRadius: BorderRadius.circular(5),
        boxShadow: const [
          BoxShadow(
            color: Color(0xAA000000),
            offset: Offset(2, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: isHomeRun
                  ? const Color(0xFFD97706)
                  : const Color(0xFFC62828),
              borderRadius: BorderRadius.circular(3),
            ),
            child: const Text(
              'MIC',
              style: TextStyle(
                color: Colors.white,
                fontSize: 8,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Align(
                key: ValueKey<String>(ticker),
                alignment: Alignment.centerLeft,
                child: Text(
                  ticker,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF3F8FF),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: isMuted ? 'Unmute ballpark audio' : 'Mute ballpark audio',
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: const Key('audio_mute_toggle'),
                onTap: onToggleMute,
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isMuted
                        ? const Color(0xFF3A1D24)
                        : const Color(0xFF173557),
                    border: Border.all(
                      color: isMuted
                          ? const Color(0xFFE05252)
                          : const Color(0xFF6BB8FF),
                      width: 1.2,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(
                    isMuted ? Icons.volume_off : Icons.volume_up,
                    size: 14,
                    color: isMuted
                        ? const Color(0xFFFF8080)
                        : const Color(0xFFFFE066),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HittersEyeBadge extends StatelessWidget {
  const _HittersEyeBadge({required this.color});

  final HittersEyeColor color;

  @override
  Widget build(BuildContext context) {
    final (label, swatch) = switch (color) {
      HittersEyeColor.red => ('FASTBALL', const Color(0xFFFF3B3B)),
      HittersEyeColor.blue => ('CURVEBALL', const Color(0xFF33A8FF)),
      HittersEyeColor.yellow => ('SLIDER', const Color(0xFFFFE033)),
      HittersEyeColor.green => ('CHANGEUP', const Color(0xFF2EE86C)),
    };

    return Container(
      key: const Key('hitters_eye_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xEC0D1624),
        border: Border.all(color: swatch, width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(shape: BoxShape.circle, color: swatch),
          ),
          Text(
            "HITTER'S EYE: $label",
            style: TextStyle(
              color: swatch,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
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
      width: 232,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xEE1A283D), Color(0xF20B121E)],
        ),
        border: Border.all(color: const Color(0xFFFFD84D), width: 2),
        borderRadius: BorderRadius.circular(5),
        boxShadow: const [
          BoxShadow(
            color: Color(0xAA000000),
            offset: Offset(2, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header strip.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF234B7C), Color(0xFF163152)],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Flexible(
                  child: Text(
                    'DIAMOND CHAOS',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFFFFF2B2),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  state.homeRunDerbyMode ? 'DERBY' : 'INN ${state.inning}',
                  style: TextStyle(
                    color: state.homeRunDerbyMode
                        ? const Color(0xFFFFD84D)
                        : const Color(0xFF8AE2FF),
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
              color: Color(0xFF0A111B),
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
      width: 236,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xEE1A283D), Color(0xF20B121E)],
        ),
        border: Border.all(
          color: state.isHomeRun
              ? const Color(0xFFFFD84D)
              : const Color(0xFF567399),
          width: 2,
        ),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text(
                  'BATTED BALL',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF8AE2FF),
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Text(
                'VIS ${state.batterVision}',
                style: const TextStyle(
                  color: Color(0xFF9EB3CC),
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'monospace',
                ),
              ),
            ],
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
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isHr
              ? const [Color(0xF5522800), Color(0xF52A1200)]
              : const [Color(0xEE18283F), Color(0xF20B131F)],
        ),
        border: Border.all(
          color: isHr ? const Color(0xFFFFD83B) : const Color(0xFF84C6FF),
          width: isHr ? 3 : 2,
        ),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Color(0xBB000000),
            offset: Offset(3, 3),
            blurRadius: 6,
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
              fontSize: isHr ? 26 : 19,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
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

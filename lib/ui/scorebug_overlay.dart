import 'dart:math' as math;

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:diamond_chaos/sim/pitch_type.dart';
import 'package:material_ui/material_ui.dart';

/// Retro 32-bit beveled broadcast Scorebug displaying Away/Home scores, live
/// Top/Bottom inning, live Base-Runner Diamond indicator, Balls/Strikes/Outs,
/// a top-center Broadcast Ticker with audio mute toggle, Hitter's Eye tell
/// indicator, Exit Velocity & Launch Angle metrics, and play-result callouts.
class ScorebugOverlay extends StatelessWidget {
  const ScorebugOverlay({
    required this.game,
    this.onViewBoxScore,
    super.key,
  });

  final DiamondChaosGame game;

  /// Optional callback invoked when the user taps `VIEW BOX SCORE` after the final out.
  final VoidCallback? onViewBoxScore;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameHudState>(
      valueListenable: game.hudState,
      builder: (context, state, _) {
        return SafeArea(
          child: Stack(
            children: [
              // Top-left 32-bit broadcast scorebug (Away/Home score, Inning, Bases, B/S/O).
              Positioned(
                top: 10,
                left: 10,
                child: _RetroScorebugCard(state: state),
              ),

              // Top-center sleek Broadcast Ticker & HUD audio mute toggle
              // docked clear of the strike zone.
              Positioned(
                top: 10,
                left: 254,
                right: 254,
                child: _BroadcastTickerBar(
                  ticker: state.broadcastTicker,
                  isMuted: state.isMuted,
                  isHomeRun: state.isHomeRun,
                  onToggleMute: game.toggleMute,
                ),
              ),

              // Top-right Statcast telemetry readout (Exit Velocity & Launch Angle),
              // controller-connected badge, + live Hitter's Eye pitch-tell badge.
              Positioned(
                top: 10,
                right: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HitMetricsCard(state: state),
                    if (state.isGamepadConnected) ...[
                      const SizedBox(height: 5),
                      _GamepadConnectedBadge(
                        deviceName: state.connectedGamepadName,
                      ),
                    ],
                    if (state.hittersEye.isVisible &&
                        state.hittersEye.color != null) ...[
                      const SizedBox(height: 6),
                      _HittersEyeBadge(color: state.hittersEye.color!),
                    ],
                  ],
                ),
              ),

              // Centered arcade Hit Result / Home Run / Final Ballgame Banner.
              if (state.resultBanner != null)
                Align(
                  alignment: const Alignment(0.0, -0.35),
                  child: _ResultBannerCard(
                    state: state,
                    onNextPitch: state.canAdvancePitch
                        ? game.advanceToNextPitch
                        : null,
                    onViewBoxScore: state.isGameOver ? onViewBoxScore : null,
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

class _GamepadConnectedBadge extends StatelessWidget {
  const _GamepadConnectedBadge({this.deviceName});

  final String? deviceName;

  @override
  Widget build(BuildContext context) {
    final tooltipText = deviceName != null && deviceName!.trim().isNotEmpty
        ? 'Controller connected: $deviceName'
        : 'Controller connected';

    return Tooltip(
      message: tooltipText,
      child: Container(
        key: const Key('gamepad_connected_badge'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        decoration: BoxDecoration(
          color: const Color(0xEC0D1C2B),
          border: Border.all(color: const Color(0xFF39D95A), width: 1.5),
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              offset: Offset(1, 2),
              blurRadius: 3,
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.sports_esports,
              size: 13,
              color: Color(0xFF6EF58B),
            ),
            SizedBox(width: 5),
            Text(
              'PAD READY',
              style: TextStyle(
                color: Color(0xFF9EFFB3),
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.7,
              ),
            ),
          ],
        ),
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
    final isTop = state.halfInning == HalfInning.top;
    final inningText = state.homeRunDerbyMode
        ? 'DERBY'
        : state.isGameOver
        ? 'FINAL'
        : '${isTop ? '▲' : '▼'} ${isTop ? 'TOP' : 'BOT'} ${state.inning}';

    return Container(
      key: const Key('retro_scorebug'),
      width: 236,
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
          // Header strip with live Top/Bot inning indicator.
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
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  inningText,
                  key: const Key('scorebug_inning'),
                  style: TextStyle(
                    color: state.homeRunDerbyMode || state.isGameOver
                        ? const Color(0xFFFFD84D)
                        : const Color(0xFF8AE2FF),
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),

          // Away/Home Scoreboard + Live Base-Runner Diamond Indicator.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: const BoxDecoration(
              color: Color(0xFF0E1826),
              border: Border(bottom: BorderSide(color: Color(0xFF2B415E))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _TeamScoreRow(
                        rowKey: const Key('scorebug_away_row'),
                        scoreKey: const Key('scorebug_away_score'),
                        abbr: state.awayTeamAbbr,
                        score: state.awayScore,
                        accentColor: Color(state.awayTeamColorHex),
                        isBatting: !state.homeRunDerbyMode && isTop,
                      ),
                      const SizedBox(height: 3),
                      _TeamScoreRow(
                        rowKey: const Key('scorebug_home_row'),
                        scoreKey: const Key('scorebug_home_score'),
                        abbr: state.homeTeamAbbr,
                        score: state.homeScore,
                        accentColor: Color(state.homeTeamColorHex),
                        isBatting: !state.homeRunDerbyMode && !isTop,
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 36,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  color: const Color(0xFF2F4462),
                ),
                _BaseRunnerDiamond(
                  firstOccupied: state.runnerOnFirst,
                  secondOccupied: state.runnerOnSecond,
                  thirdOccupied: state.runnerOnThird,
                ),
              ],
            ),
          ),

          // B / S / O LED indicator rows.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Column(
              children: [
                _CountDotRow(
                  label: 'B',
                  count: state.balls,
                  maxDots: 3,
                  activeColor: const Color(0xFF39D95A),
                ),
                const SizedBox(height: 3),
                _CountDotRow(
                  label: 'S',
                  count: state.strikes,
                  maxDots: 2,
                  activeColor: const Color(0xFFFFC533),
                ),
                const SizedBox(height: 3),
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
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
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

class _TeamScoreRow extends StatelessWidget {
  const _TeamScoreRow({
    required this.rowKey,
    required this.scoreKey,
    required this.abbr,
    required this.score,
    required this.accentColor,
    required this.isBatting,
  });

  final Key rowKey;
  final Key scoreKey;
  final String abbr;
  final int score;
  final Color accentColor;
  final bool isBatting;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: rowKey,
      children: [
        Container(
          width: 4,
          height: 14,
          margin: const EdgeInsets.only(right: 6),
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
        Flexible(
          child: Text(
            abbr,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isBatting
                  ? const Color(0xFFFFF4C2)
                  : const Color(0xFFB7CAE0),
              fontSize: 11,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
              letterSpacing: 0.6,
            ),
          ),
        ),
        if (isBatting)
          Container(
            width: 5,
            height: 5,
            margin: const EdgeInsets.only(left: 4),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFFFD84D),
            ),
          ),
        const Spacer(),
        Text(
          '$score',
          key: scoreKey,
          style: TextStyle(
            color: isBatting ? const Color(0xFFFFE566) : Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class _BaseRunnerDiamond extends StatelessWidget {
  const _BaseRunnerDiamond({
    required this.firstOccupied,
    required this.secondOccupied,
    required this.thirdOccupied,
  });

  final bool firstOccupied;
  final bool secondOccupied;
  final bool thirdOccupied;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('base_runner_diamond'),
      width: 54,
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Second Base (top-center)
          Positioned(
            top: 2,
            child: _DiamondBag(
              key: const Key('diamond_base_2b'),
              occupied: secondOccupied,
            ),
          ),
          // Third Base (middle-left)
          Positioned(
            left: 5,
            bottom: 4,
            child: _DiamondBag(
              key: const Key('diamond_base_3b'),
              occupied: thirdOccupied,
            ),
          ),
          // First Base (middle-right)
          Positioned(
            right: 5,
            bottom: 4,
            child: _DiamondBag(
              key: const Key('diamond_base_1b'),
              occupied: firstOccupied,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiamondBag extends StatelessWidget {
  const _DiamondBag({required this.occupied, super.key});

  final bool occupied;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(
          color: occupied
              ? const Color(0xFFFFD84D)
              : const Color(0xFF1F2F45),
          border: Border.all(
            color: occupied
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF536C8C),
            width: 1.3,
          ),
          boxShadow: occupied
              ? const [
                  BoxShadow(
                    color: Color(0xAAFFD84D),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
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
    this.onViewBoxScore,
  });

  final GameHudState state;
  final VoidCallback? onNextPitch;
  final VoidCallback? onViewBoxScore;

  @override
  Widget build(BuildContext context) {
    final isHighlight = state.isHomeRun || state.isGameOver;
    return Container(
      key: const Key('hit_result_banner'),
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isHighlight
              ? const [Color(0xF5522800), Color(0xF52A1200)]
              : const [Color(0xEE18283F), Color(0xF20B131F)],
        ),
        border: Border.all(
          color: isHighlight
              ? const Color(0xFFFFD83B)
              : const Color(0xFF84C6FF),
          width: isHighlight ? 3 : 2,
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
              color: isHighlight
                  ? const Color(0xFFFFE566)
                  : const Color(0xFFFFFFFF),
              fontSize: isHighlight ? 24 : 19,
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
          if (onViewBoxScore != null) ...[
            const SizedBox(height: 8),
            ElevatedButton(
              key: const Key('view_box_score_button'),
              onPressed: onViewBoxScore,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD99B00),
                foregroundColor: const Color(0xFF0A1320),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'VIEW BOX SCORE',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'hud_safe_frame.dart';

/// Bold, clean 32-bit TV broadcast HUD clamped inside a centered 16:9 safe area:
/// - **Top-left**: Bold broadcast Scorebug (Away/Home score, inning, outs, count,
///   and live base-runner diamond)
/// - **Bottom-center**: Subtle broadcast commentary ticker + audio mute toggle
/// - **Top-right (contextual only)**: Hitter's Eye tell pill, Controller Ready
///   badge, and compact Statcast telemetry readout when a ball is struck
/// - **Center**: Arcade Hit Result / Home Run / Final Ballgame banner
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
        final showStatcastPill =
            state.lastSwing?.contactMade == true &&
            (state.phase == AtBatPhase.ballInPlay ||
                state.phase == AtBatPhase.deadBall ||
                state.isHomeRun);

        return HudSafeFrame(
          frameKey: const Key('hud_safe_frame_box'),
          child: Stack(
            children: [
              // Top-left: Bold, clean 32-bit broadcast Scorebug.
              Align(
                alignment: Alignment.topLeft,
                child: _BroadcastScorebug(state: state),
              ),

              // Top-right: Lightweight contextual badges only (never a bulky permanent box).
              Align(
                alignment: Alignment.topRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (state.isGamepadConnected)
                      _GamepadConnectedBadge(
                        deviceName: state.connectedGamepadName,
                      ),
                    if (state.hittersEye.isVisible &&
                        state.hittersEye.color != null) ...[
                      if (state.isGamepadConnected) const SizedBox(height: 6),
                      _HittersEyeBadge(color: state.hittersEye.color!),
                    ],
                    if (showStatcastPill) ...[
                      if (state.isGamepadConnected ||
                          (state.hittersEye.isVisible &&
                              state.hittersEye.color != null))
                        const SizedBox(height: 6),
                      _StatcastPillCard(state: state),
                    ],
                  ],
                ),
              ),

              // Bottom-center: Subtle sleek Broadcast Commentary Ticker + Mute toggle.
              Align(
                alignment: Alignment.bottomCenter,
                child: _BroadcastTickerBar(
                  ticker: state.broadcastTicker,
                  isMuted: state.isMuted,
                  isHomeRun: state.isHomeRun,
                  onToggleMute: game.toggleMute,
                ),
              ),

              // Centered arcade Hit Result / Home Run / Final Ballgame Banner.
              if (state.resultBanner != null)
                Align(
                  alignment: const Alignment(0.0, -0.32),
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

/// Bold horizontal 32-bit broadcast Scorebug: Away/Home teams & scores, live
/// inning + base diamond, and B-S-O count & outs indicators.
class _BroadcastScorebug extends StatelessWidget {
  const _BroadcastScorebug({required this.state});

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
      width: 304,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF21A2B45), Color(0xF70A121F)],
        ),
        border: Border.all(color: const Color(0xFFFFD84D), width: 2.2),
        borderRadius: BorderRadius.circular(7),
        boxShadow: const [
          BoxShadow(
            color: Color(0xBB000000),
            offset: Offset(0, 4),
            blurRadius: 10,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left section: Away & Home team rows with color bars & bold scores.
              Expanded(
                flex: 12,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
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
                      Container(
                        height: 1,
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        color: const Color(0xFF283E5C),
                      ),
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
              ),

              Container(width: 1.5, color: const Color(0xFF2D4668)),

              // Middle section: Live Inning badge + Base-Runner Diamond.
              Container(
                width: 88,
                color: const Color(0xFF0E1A2B),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: state.homeRunDerbyMode || state.isGameOver
                            ? const Color(0xFF423009)
                            : const Color(0xFF17345A),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        inningText,
                        key: const Key('scorebug_inning'),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: state.homeRunDerbyMode || state.isGameOver
                              ? const Color(0xFFFFD84D)
                              : const Color(0xFF8EE5FF),
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    _BaseRunnerDiamond(
                      firstOccupied: state.runnerOnFirst,
                      secondOccupied: state.runnerOnSecond,
                      thirdOccupied: state.runnerOnThird,
                    ),
                  ],
                ),
              ),

              Container(width: 1.5, color: const Color(0xFF2D4668)),

              // Right section: Bold Count (B/S) & Outs (O) LED pips.
              Container(
                width: 94,
                color: const Color(0xFF0B1422),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CountDotRow(
                      label: 'B',
                      count: state.balls,
                      maxDots: 3,
                      activeColor: const Color(0xFF39D95A),
                    ),
                    const SizedBox(height: 5),
                    _CountDotRow(
                      label: 'S',
                      count: state.strikes,
                      maxDots: 2,
                      activeColor: const Color(0xFFFFC533),
                    ),
                    const SizedBox(height: 5),
                    _CountDotRow(
                      label: 'O',
                      count: state.outs,
                      maxDots: 2,
                      activeColor: const Color(0xFFFF4A4A),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
        : const Color(0x885C84B5);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: Container(
        key: const Key('broadcast_ticker'),
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xD8111D2F), Color(0xE8080F1A)],
          ),
          border: Border.all(color: borderColor, width: isHomeRun ? 1.8 : 1.2),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x88000000),
              offset: Offset(0, 2),
              blurRadius: 6,
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isHomeRun
                    ? const Color(0xFFD97706)
                    : const Color(0xFFB72424),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'LIVE',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Align(
                  key: ValueKey<String>(ticker),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    ticker,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFEAF3FF),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message:
                  isMuted ? 'Unmute ballpark audio' : 'Mute ballpark audio',
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: const Key('audio_mute_toggle'),
                  onTap: onToggleMute,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isMuted
                          ? const Color(0xFF3A1D24)
                          : const Color(0xFF153152),
                      border: Border.all(
                        color: isMuted
                            ? const Color(0xFFE05252)
                            : const Color(0xFF5D9CE0),
                        width: 1.0,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isMuted ? Icons.volume_off : Icons.volume_up,
                      size: 13,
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
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xEC0D1C2B),
          border: Border.all(color: const Color(0xFF39D95A), width: 1.5),
          borderRadius: BorderRadius.circular(5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              offset: Offset(0, 2),
              blurRadius: 4,
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.sports_esports,
              size: 14,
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xF00D1624),
        border: Border.all(color: swatch, width: 2),
        borderRadius: BorderRadius.circular(5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            offset: Offset(0, 2),
            blurRadius: 5,
          ),
        ],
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
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatcastPillCard extends StatelessWidget {
  const _StatcastPillCard({required this.state});

  final GameHudState state;

  @override
  Widget build(BuildContext context) {
    final swing = state.lastSwing!;
    final exitText = '${swing.exitVelocityMph!.toStringAsFixed(1)} MPH';
    final launchText = '${swing.launchAngleDeg!.toStringAsFixed(1)}°';
    final distText = state.lastHitDistanceFt != null
        ? '${state.lastHitDistanceFt!.round()} FT'
        : '--- FT';

    return Container(
      key: const Key('hit_metrics_card'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xEE18283F), Color(0xF40B121E)],
        ),
        border: Border.all(
          color: state.isHomeRun
              ? const Color(0xFFFFD84D)
              : const Color(0xFF5D84B3),
          width: 1.8,
        ),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            offset: Offset(0, 3),
            blurRadius: 6,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StatChip(label: 'EV', value: exitText),
          _statDivider(),
          _StatChip(label: 'LA', value: launchText),
          _statDivider(),
          _StatChip(label: 'DIST', value: distText, highlight: state.isHomeRun),
        ],
      ),
    );
  }

  Widget _statDivider() => Container(
    width: 1,
    height: 22,
    margin: const EdgeInsets.symmetric(horizontal: 8),
    color: const Color(0xFF2F4766),
  );
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8EA9C9),
            fontSize: 8,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: highlight ? const Color(0xFFFFE566) : Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      ],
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
          width: 5,
          height: 18,
          margin: const EdgeInsets.only(right: 7),
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(1.5),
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
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
              letterSpacing: 0.8,
            ),
          ),
        ),
        if (isBatting)
          Container(
            width: 5.5,
            height: 5.5,
            margin: const EdgeInsets.only(left: 5),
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
            fontSize: 16.5,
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
      width: 58,
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 2,
            child: _DiamondBag(
              key: const Key('diamond_base_2b'),
              occupied: secondOccupied,
            ),
          ),
          Positioned(
            left: 6,
            bottom: 3,
            child: _DiamondBag(
              key: const Key('diamond_base_3b'),
              occupied: thirdOccupied,
            ),
          ),
          Positioned(
            right: 6,
            bottom: 3,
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
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: occupied
              ? const Color(0xFFFFD84D)
              : const Color(0xFF1F2F45),
          border: Border.all(
            color: occupied
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF536C8C),
            width: 1.4,
          ),
          boxShadow: occupied
              ? const [
                  BoxShadow(color: Color(0xBBFFD84D), blurRadius: 5),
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
          width: 14,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFFD6E4F5),
              fontSize: 11,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
            ),
          ),
        ),
        for (var i = 0; i < maxDots; i++)
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < count ? activeColor : const Color(0xFF223144),
              border: Border.all(
                color: i < count
                    ? const Color(0xFFFFFFFF)
                    : const Color(0xFF475B75),
                width: 1.1,
              ),
            ),
          ),
        const Spacer(),
        Text(
          '$count',
          key: Key('count_$label'),
          style: TextStyle(
            color: count > 0 ? activeColor : const Color(0xFF8EA1B8),
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      ],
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
            offset: Offset(0, 4),
            blurRadius: 10,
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

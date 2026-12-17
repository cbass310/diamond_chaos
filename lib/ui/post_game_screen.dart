import 'package:diamond_chaos/input/gamepad_controller.dart';
import 'package:diamond_chaos/sim/ballpark_presets.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:material_ui/material_ui.dart';

/// 32-bit retro Post-Game summary screen displaying:
/// - Final score banner (including extra-innings & walk-off badges)
/// - Full per-inning **Linescore** (`1..9+`, `R`, `H`, `HR`)
/// - **MVP of the Game** spotlight card
/// - Away & Home **Team Box-Score Stats** (`AB`, `H`, `HR`, `RBI`, `K`)
/// - **Rematch** and **Back to Matchup** buttons
class PostGameScreen extends StatefulWidget {
  const PostGameScreen({
    required this.gameController,
    required this.ballpark,
    this.gamepadController,
    this.onRematch,
    this.onBackToMatchup,
    super.key,
  });

  final GameController gameController;
  final BallparkConfig ballpark;
  final DiamondGamepadController? gamepadController;
  final VoidCallback? onRematch;
  final VoidCallback? onBackToMatchup;

  @override
  State<PostGameScreen> createState() => _PostGameScreenState();
}

class _PostGameScreenState extends State<PostGameScreen> {
  TeamSide _selectedBoxSide = TeamSide.away;
  GamepadMenuHandler? _menuHandler;

  GameController get _gc => widget.gameController;

  @override
  void initState() {
    super.initState();
    final handler = GamepadMenuHandler(
      onMoveHorizontal: (_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _selectedBoxSide = _selectedBoxSide == TeamSide.away
              ? TeamSide.home
              : TeamSide.away;
        });
      },
      onConfirm: () {
        if (mounted) {
          widget.onRematch?.call();
        }
      },
      onBack: () {
        if (mounted) {
          widget.onBackToMatchup?.call();
        }
      },
    );
    _menuHandler = handler;
    widget.gamepadController?.attachMenu(handler);
  }

  @override
  void dispose() {
    final handler = _menuHandler;
    if (handler != null) {
      widget.gamepadController?.detachMenu(handler);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mvp = GameSimulator.selectGameMvp(_gc);
    final winnerName = switch (_gc.winner) {
      TeamSide.away => _gc.awayTeam.fullName,
      TeamSide.home => _gc.homeTeam.fullName,
      null => 'DRAW',
    };
    final inningNote = _gc.inning > _gc.regulationInnings
        ? 'FINAL / ${_gc.inning} INN'
        : 'FINAL';

    final awayHr = _gc
        .teamBoxScore(TeamSide.away)
        .fold<int>(0, (s, b) => s + b.homeRuns);
    final homeHr = _gc
        .teamBoxScore(TeamSide.home)
        .fold<int>(0, (s, b) => s + b.homeRuns);

    return Scaffold(
      key: const Key('post_game_screen'),
      backgroundColor: const Color(0xFF0A1320),
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF14253D), Color(0xFF08101B)],
            ),
          ),
          child: Column(
            children: [
              // Final Score Header Banner.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF1D3E6B), Color(0xFF102442)],
                  ),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFFFFD84D), width: 2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _gc.isWalkOff
                                ? '$inningNote • WALK-OFF!'
                                : inningNote,
                            style: const TextStyle(
                              color: Color(0xFFFFE566),
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                          Text(
                            '$winnerName WIN • ${widget.ballpark.name.toUpperCase()}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      key: const Key('final_score_pill'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A121F),
                        border: Border.all(
                          color: const Color(0xFFFFD84D),
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${_gc.awayTeam.abbreviation} ${_gc.awayScore}  -  ${_gc.homeScore} ${_gc.homeTeam.abbreviation}',
                        style: const TextStyle(
                          color: Color(0xFFFFF4C2),
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Main scrollable post-game content: Linescore + MVP + Box Score.
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Linescore table.
                      _LinescoreCard(
                        gameController: _gc,
                        awayHr: awayHr,
                        homeHr: homeHr,
                      ),
                      const SizedBox(height: 10),

                      // 2. Game MVP card.
                      _GameMvpCard(mvp: mvp),
                      const SizedBox(height: 10),

                      // 3. Team Box-Score switcher + table.
                      _BoxScoreCard(
                        gameController: _gc,
                        selectedSide: _selectedBoxSide,
                        onSelectSide: (s) => setState(() => _selectedBoxSide = s),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom Action Bar: Back to Matchup | Rematch.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF0D1726),
                  border: Border(
                    top: BorderSide(color: Color(0xFF2B4363), width: 2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton(
                      key: const Key('back_to_matchup_button'),
                      onPressed: () {
                        if (widget.onBackToMatchup != null) {
                          widget.onBackToMatchup!();
                        } else if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFBDD0E6),
                        side: const BorderSide(
                          color: Color(0xFF567399),
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                      ),
                      child: const Text(
                        'BACK TO MATCHUP',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                    ElevatedButton(
                      key: const Key('rematch_button'),
                      onPressed: () {
                        if (widget.onRematch != null) {
                          widget.onRematch!();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF238A47),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 10,
                        ),
                      ),
                      child: const Text(
                        'REMATCH',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.1,
                        ),
                      ),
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

class _LinescoreCard extends StatelessWidget {
  const _LinescoreCard({
    required this.gameController,
    required this.awayHr,
    required this.homeHr,
  });

  final GameController gameController;
  final int awayHr;
  final int homeHr;

  @override
  Widget build(BuildContext context) {
    final totalInnings = gameController.awayInningRuns.length > 9
        ? gameController.awayInningRuns.length
        : 9;

    Widget cell(String text, {bool header = false, bool accent = false, double width = 26}) {
      return SizedBox(
        width: width,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: accent
                ? const Color(0xFFFFE566)
                : (header ? const Color(0xFF8AE2FF) : Colors.white),
            fontSize: header ? 10 : 11,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
      );
    }

    String inningRunStr(List<int> runs, int idx) {
      if (idx < runs.length) {
        return '${runs[idx]}';
      }
      return '-';
    }

    return Container(
      key: const Key('post_game_linescore'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2D),
        border: Border.all(color: const Color(0xFF476891), width: 1.5),
        borderRadius: BorderRadius.circular(5),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                cell('TEAM', header: true, width: 52),
                for (var i = 0; i < totalInnings; i++)
                  cell('${i + 1}', header: true),
                const SizedBox(width: 8),
                cell('R', header: true, accent: true, width: 30),
                cell('H', header: true, width: 30),
                cell('HR', header: true, width: 30),
              ],
            ),
            const Divider(color: Color(0xFF2B4363), height: 10),
            Row(
              children: [
                cell(gameController.awayTeam.abbreviation, width: 52),
                for (var i = 0; i < totalInnings; i++)
                  cell(inningRunStr(gameController.awayInningRuns, i)),
                const SizedBox(width: 8),
                cell('${gameController.awayScore}', accent: true, width: 30),
                cell('${gameController.awayHits}', width: 30),
                cell('$awayHr', width: 30),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                cell(gameController.homeTeam.abbreviation, width: 52),
                for (var i = 0; i < totalInnings; i++)
                  cell(inningRunStr(gameController.homeInningRuns, i)),
                const SizedBox(width: 8),
                cell('${gameController.homeScore}', accent: true, width: 30),
                cell('${gameController.homeHits}', width: 30),
                cell('$homeHr', width: 30),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GameMvpCard extends StatelessWidget {
  const _GameMvpCard({required this.mvp});

  final GameMvpSummary mvp;

  @override
  Widget build(BuildContext context) {
    final teamColor = Color(mvp.team.primaryColorHex);
    return Container(
      key: const Key('game_mvp_card'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [teamColor, const Color(0xFF101C2D)],
        ),
        border: Border.all(color: const Color(0xFFFFD84D), width: 2),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFFD84D),
              borderRadius: BorderRadius.circular(3),
            ),
            child: const Text(
              'MVP',
              style: TextStyle(
                color: Color(0xFF141B26),
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${mvp.player.name.toUpperCase()} (#${mvp.player.jerseyNumber} • ${mvp.team.abbreviation})',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  mvp.statLine,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFF4C2),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BoxScoreCard extends StatelessWidget {
  const _BoxScoreCard({
    required this.gameController,
    required this.selectedSide,
    required this.onSelectSide,
  });

  final GameController gameController;
  final TeamSide selectedSide;
  final ValueChanged<TeamSide> onSelectSide;

  @override
  Widget build(BuildContext context) {
    final rows = gameController.teamBoxScore(selectedSide);
    final fatigue = selectedSide == TeamSide.away
        ? gameController.awayPitcherFatigue
        : gameController.homePitcherFatigue;

    return Container(
      key: const Key('post_game_box_score'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF101C2D),
        border: Border.all(color: const Color(0xFF476891), width: 1.5),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _BoxTabButton(
                buttonKey: const Key('box_tab_away'),
                label: '${gameController.awayTeam.fullName.toUpperCase()} BOX',
                selected: selectedSide == TeamSide.away,
                onTap: () => onSelectSide(TeamSide.away),
              ),
              const SizedBox(width: 8),
              _BoxTabButton(
                buttonKey: const Key('box_tab_home'),
                label: '${gameController.homeTeam.fullName.toUpperCase()} BOX',
                selected: selectedSide == TeamSide.home,
                onTap: () => onSelectSide(TeamSide.home),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Column headers.
          const _BoxStatRow(
            pos: 'POS',
            name: 'PLAYER',
            ab: 'AB',
            h: 'H',
            hr: 'HR',
            rbi: 'RBI',
            k: 'K',
            isHeader: true,
          ),
          const Divider(color: Color(0xFF2B4363), height: 8),

          for (final stat in rows)
            _BoxStatRow(
              pos: stat.player.position,
              name: stat.player.name,
              ab: '${stat.atBats}',
              h: '${stat.hits}',
              hr: '${stat.homeRuns}',
              rbi: '${stat.rbi}',
              k: '${stat.strikeouts}',
            ),

          const Divider(color: Color(0xFF2B4363), height: 12),
          Text(
            'SP ${fatigue.pitcher.name}: ${fatigue.pitchCount} PITCHES • ${fatigue.staminaRemaining.round()}% STAMINA LEFT',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF8AE2FF),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _BoxTabButton extends StatelessWidget {
  const _BoxTabButton({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF23538A) : const Color(0xFF152233),
            border: Border.all(
              color: selected
                  ? const Color(0xFFFFD84D)
                  : const Color(0xFF3A5270),
            ),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? const Color(0xFFFFF4C2) : const Color(0xFF9EB3CC),
              fontSize: 10,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _BoxStatRow extends StatelessWidget {
  const _BoxStatRow({
    required this.pos,
    required this.name,
    required this.ab,
    required this.h,
    required this.hr,
    required this.rbi,
    required this.k,
    this.isHeader = false,
  });

  final String pos;
  final String name;
  final String ab;
  final String h;
  final String hr;
  final String rbi;
  final String k;
  final bool isHeader;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: isHeader ? const Color(0xFF8AE2FF) : Colors.white,
      fontSize: isHeader ? 10 : 11,
      fontWeight: isHeader ? FontWeight.w900 : FontWeight.w700,
      fontFamily: 'monospace',
    );
    Widget numCell(String txt) => SizedBox(
      width: 32,
      child: Text(txt, textAlign: TextAlign.right, style: style),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(width: 32, child: Text(pos, style: style)),
          Expanded(
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(fontFamily: null),
            ),
          ),
          numCell(ab),
          numCell(h),
          numCell(hr),
          numCell(rbi),
          numCell(k),
        ],
      ),
    );
  }
}

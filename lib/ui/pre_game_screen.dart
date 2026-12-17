import 'dart:ui' as ui;

import 'package:diamond_chaos/game/ballpark_renderer.dart';
import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/game/field_projection.dart';
import 'package:diamond_chaos/input/gamepad_controller.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_presets.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:flame/components.dart' show Vector2;
import 'package:material_ui/material_ui.dart';

import 'game_screen.dart';
import 'post_game_screen.dart';

/// Bitball-inspired 32-bit retro Pre-Game Matchup Screen:
/// - Away vs. Home team selector cards with shaded player previews & rating bars
/// - Live center Ballpark Preview Card rendering the selected stadium via
///   [BallparkRenderer] with name and LF/CF/RF dimensions
/// - Bottom action bar with **Back**, **Sim Game**, and **Play** buttons
/// - Native gamepad support (D-Pad / Left Stick switches Away/Ballpark/Home,
///   A / Start launches Play, X runs Sim Game, B goes Back)
class PreGameScreen extends StatefulWidget {
  const PreGameScreen({
    this.initialAwayIndex = 0,
    this.initialHomeIndex = 1,
    this.initialBallparkIndex = 0,
    this.gamepadController,
    this.onBack,
    this.onPlayGame,
    this.onSimGameComplete,
    this.simSeed,
    super.key,
  });

  final int initialAwayIndex;
  final int initialHomeIndex;
  final int initialBallparkIndex;

  /// Optional shared native gamepad controller for menu navigation.
  final DiamondGamepadController? gamepadController;

  final VoidCallback? onBack;

  /// Optional navigation hook invoked when tapping `PLAY BALL`.
  final void Function(Team awayTeam, Team homeTeam, BallparkConfig ballpark)?
  onPlayGame;

  /// Optional navigation hook invoked when `SIM GAME` completes.
  final void Function(GameController completedGame, BallparkConfig ballpark)?
  onSimGameComplete;

  /// Optional deterministic seed for Sim Game (useful in tests).
  final int? simSeed;

  @override
  State<PreGameScreen> createState() => _PreGameScreenState();
}

class _PreGameScreenState extends State<PreGameScreen> {
  late int _awayIndex;
  late int _homeIndex;
  late int _ballparkIndex;

  /// Active gamepad menu focus row: `0` = Away Team, `1` = Ballpark, `2` = Home Team.
  int _gamepadFocusRow = 0;

  late final BallparkRenderer _previewRenderer;
  GamepadMenuHandler? _menuHandler;

  Team get _awayTeam => PresetTeams.all[_awayIndex];
  Team get _homeTeam => PresetTeams.all[_homeIndex];
  BallparkConfig get _ballpark => BallparkPresets.all[_ballparkIndex];

  @override
  void initState() {
    super.initState();
    _awayIndex = widget.initialAwayIndex % PresetTeams.all.length;
    _homeIndex = widget.initialHomeIndex % PresetTeams.all.length;
    _ballparkIndex = widget.initialBallparkIndex % BallparkPresets.all.length;
    final previewProjection = FieldProjection(viewportSize: Vector2(400, 220))
      ..setCameraBlendImmediate(1.0);
    _previewRenderer = BallparkRenderer(
      config: _ballpark,
      projection: previewProjection,
      showStrikeZone: false,
      size: Vector2(400, 220),
    );
    _attachGamepadMenu();
  }

  void _attachGamepadMenu() {
    final handler = GamepadMenuHandler(
      onMoveVertical: (delta) {
        if (!mounted) {
          return;
        }
        setState(() {
          _gamepadFocusRow = (_gamepadFocusRow + delta + 3) % 3;
        });
      },
      onMoveHorizontal: (delta) {
        if (!mounted) {
          return;
        }
        switch (_gamepadFocusRow) {
          case 0:
            _cycleAway(delta);
          case 1:
            _cycleBallpark(delta);
          case 2:
            _cycleHome(delta);
        }
      },
      onConfirm: () {
        if (mounted) {
          _handlePlay();
        }
      },
      onSecondary: () {
        if (mounted) {
          _handleSimGame();
        }
      },
      onBack: () {
        if (mounted) {
          _handleBack();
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
    _previewRenderer.invalidateCache();
    super.dispose();
  }

  void _cycleAway(int delta) {
    setState(() {
      _awayIndex =
          (_awayIndex + delta + PresetTeams.all.length) % PresetTeams.all.length;
    });
  }

  void _cycleHome(int delta) {
    setState(() {
      _homeIndex =
          (_homeIndex + delta + PresetTeams.all.length) % PresetTeams.all.length;
    });
  }

  void _cycleBallpark(int delta) {
    setState(() {
      _ballparkIndex =
          (_ballparkIndex + delta + BallparkPresets.all.length) %
          BallparkPresets.all.length;
      _previewRenderer.config = _ballpark;
    });
  }

  void _handleBack() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _handleSimGame() {
    final completed = GameSimulator.simulateFullGame(
      awayTeam: _awayTeam,
      homeTeam: _homeTeam,
      ballpark: _ballpark,
      seed: widget.simSeed,
    );

    if (widget.onSimGameComplete != null) {
      widget.onSimGameComplete!(completed, _ballpark);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (postContext) => PostGameScreen(
          gameController: completed,
          ballpark: _ballpark,
          onRematch: () => _launchMatchFrom(postContext, replace: true),
          onBackToMatchup: () =>
              Navigator.of(postContext).popUntil((r) => r.isFirst),
        ),
      ),
    );
  }

  void _handlePlay() {
    if (widget.onPlayGame != null) {
      widget.onPlayGame!(_awayTeam, _homeTeam, _ballpark);
      return;
    }
    _launchMatchFrom(context);
  }

  void _launchMatchFrom(BuildContext navContext, {bool replace = false}) {
    final gc = GameController(awayTeam: _awayTeam, homeTeam: _homeTeam);
    final leadBatter = gc.currentBatter;
    final liveGame = DiamondChaosGame(
      ballparkConfig: _ballpark,
      gameController: gc,
      controller: AtBatController(
        batterHandedness: leadBatter.bats,
        batterVision: leadBatter.vision,
      ),
    );

    final route = MaterialPageRoute<void>(
      builder: (_) => GameScreen(game: liveGame),
    );
    if (replace) {
      Navigator.of(navContext).pushReplacement(route);
    } else {
      Navigator.of(navContext).push(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1320),
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF13243B), Color(0xFF08101C)],
            ),
          ),
          child: Column(
            children: [
              // 32-bit retro broadcast header bar.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF1C3B66), Color(0xFF102442)],
                  ),
                  border: Border(
                    bottom: BorderSide(color: Color(0xFFFFD84D), width: 2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Flexible(
                      child: Text(
                        'DIAMOND CHAOS • MATCHUP',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFFFFF2B2),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.6,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.gamepadController != null)
                          ValueListenableBuilder<GamepadConnectionStatus>(
                            valueListenable:
                                widget.gamepadController!.connectionStatus,
                            builder: (context, padStatus, _) {
                              if (!padStatus.isConnected) {
                                return const SizedBox.shrink();
                              }
                              const focusLabels = ['AWAY', 'PARK', 'HOME'];
                              return Container(
                                key: const Key('pre_game_gamepad_badge'),
                                margin: const EdgeInsets.only(right: 10),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0E261C),
                                  border: Border.all(
                                    color: const Color(0xFF39D95A),
                                    width: 1.4,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.sports_esports,
                                      size: 13,
                                      color: Color(0xFF6EF58B),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'PAD • ${focusLabels[_gamepadFocusRow]}',
                                      style: const TextStyle(
                                        color: Color(0xFF9EFFB3),
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        Text(
                          '${_awayTeam.abbreviation} @ ${_homeTeam.abbreviation}',
                          key: const Key('matchup_header_summary'),
                          style: const TextStyle(
                            color: Color(0xFF8AE2FF),
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Main 3-column Bitball-style matchup body.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Left: Away Team Selector Card.
                      Expanded(
                        flex: 3,
                        child: _TeamSelectorCard(
                          cardKey: const Key('away_team_card'),
                          roleLabel: 'AWAY',
                          team: _awayTeam,
                          prevKey: const Key('away_prev_btn'),
                          nextKey: const Key('away_next_btn'),
                          onPrev: () => _cycleAway(-1),
                          onNext: () => _cycleAway(1),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Center: Live Ballpark Preview Card.
                      Expanded(
                        flex: 4,
                        child: _BallparkPreviewCard(
                          ballpark: _ballpark,
                          renderer: _previewRenderer,
                          onPrev: () => _cycleBallpark(-1),
                          onNext: () => _cycleBallpark(1),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Right: Home Team Selector Card.
                      Expanded(
                        flex: 3,
                        child: _TeamSelectorCard(
                          cardKey: const Key('home_team_card'),
                          roleLabel: 'HOME',
                          team: _homeTeam,
                          prevKey: const Key('home_prev_btn'),
                          nextKey: const Key('home_next_btn'),
                          onPrev: () => _cycleHome(-1),
                          onNext: () => _cycleHome(1),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom Action Bar: Back | Sim Game | Play.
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
                      key: const Key('pre_game_back_button'),
                      onPressed: _handleBack,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFBDD0E6),
                        side: const BorderSide(color: Color(0xFF567399), width: 1.5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                      ),
                      child: const Text(
                        'BACK',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        ElevatedButton(
                          key: const Key('sim_game_button'),
                          onPressed: _handleSimGame,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF235D9C),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                          ),
                          child: const Text(
                            'SIM GAME',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          key: const Key('play_game_button'),
                          onPressed: _handlePlay,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF238A47),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 26,
                              vertical: 10,
                            ),
                          ),
                          child: const Text(
                            'PLAY BALL',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ],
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

class _TeamSelectorCard extends StatelessWidget {
  const _TeamSelectorCard({
    required this.cardKey,
    required this.roleLabel,
    required this.team,
    required this.prevKey,
    required this.nextKey,
    required this.onPrev,
    required this.onNext,
  });

  final Key cardKey;
  final String roleLabel;
  final Team team;
  final Key prevKey;
  final Key nextKey;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final primary = Color(team.primaryColorHex);
    final secondary = Color(team.secondaryColorHex);
    final pitchingAvg =
        (team.startingPitcher.velocity +
            team.startingPitcher.breakRating +
            team.startingPitcher.stamina) /
        3.0;

    return Container(
      key: cardKey,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF16253A), Color(0xFF0C1523)],
        ),
        border: Border.all(color: secondary, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          // Team header with cycle arrows.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: primary,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            ),
            child: Row(
              children: [
                _CycleArrowButton(buttonKey: prevKey, label: '<', onTap: onPrev),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        roleLabel,
                        style: TextStyle(
                          color: secondary,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        team.fullName.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                _CycleArrowButton(buttonKey: nextKey, label: '>', onTap: onNext),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                children: [
                  // Team identity pill.
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E1A2B),
                      border: Border.all(color: const Color(0xFF3E597A)),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      team.identity.toUpperCase(),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFFFE566),
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 32-bit shaded player portrait preview.
                  SizedBox(
                    height: 84,
                    width: 84,
                    child: CustomPaint(
                      painter: _RetroPlayerPreviewPainter(
                        primaryColor: primary,
                        secondaryColor: secondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Team rating bars.
                  _RatingBarRow(
                    label: 'PWR',
                    value: team.averagePower,
                    color: const Color(0xFFE6533C),
                  ),
                  _RatingBarRow(
                    label: 'CON',
                    value: team.averageContact,
                    color: const Color(0xFF3FA9F5),
                  ),
                  _RatingBarRow(
                    label: 'SPD',
                    value: team.averageSpeed,
                    color: const Color(0xFF39D95A),
                  ),
                  _RatingBarRow(
                    label: 'FLD',
                    value: team.averageFielding,
                    color: const Color(0xFFFFC533),
                  ),
                  _RatingBarRow(
                    label: 'PIT',
                    value: pitchingAvg,
                    color: const Color(0xFFB37BFF),
                  ),
                  const SizedBox(height: 8),

                  // Starting pitcher badge.
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B131F),
                      border: Border.all(color: const Color(0xFF2A405C)),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SP: ${team.startingPitcher.name}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'VEL ${team.startingPitcher.velocity} • BRK ${team.startingPitcher.breakRating} • STM ${team.startingPitcher.stamina}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF8AE2FF),
                            fontSize: 8,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BallparkPreviewCard extends StatelessWidget {
  const _BallparkPreviewCard({
    required this.ballpark,
    required this.renderer,
    required this.onPrev,
    required this.onNext,
  });

  final BallparkConfig ballpark;
  final BallparkRenderer renderer;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final wallNote = ballpark.leftWallHeight != null
        ? 'LF ${ballpark.leftWallHeight!.round()}FT WALL'
        : 'WALL ${ballpark.wallHeight.round()}FT';

    return Container(
      key: const Key('ballpark_preview_card'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF172840), Color(0xFF0C1524)],
        ),
        border: Border.all(color: const Color(0xFF6BB8FF), width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          // Stadium header + arrows.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF122744),
              borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
            ),
            child: Row(
              children: [
                _CycleArrowButton(
                  buttonKey: const Key('ballpark_prev_btn'),
                  label: '<',
                  onTap: onPrev,
                ),
                Expanded(
                  child: Column(
                    children: [
                      const Text(
                        'BALLPARK',
                        style: TextStyle(
                          color: Color(0xFF8AE2FF),
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                      Text(
                        ballpark.name.toUpperCase(),
                        key: const Key('ballpark_name_text'),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFFFF4C2),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                _CycleArrowButton(
                  buttonKey: const Key('ballpark_next_btn'),
                  label: '>',
                  onTap: onNext,
                ),
              ],
            ),
          ),

          // Live stadium preview rendered directly via BallparkRenderer!
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF476994), width: 1.5),
                  ),
                  child: CustomPaint(
                    key: const Key('live_ballpark_canvas'),
                    painter: _LiveBallparkPreviewPainter(
                      renderer: renderer,
                      config: ballpark,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),

          // LF / CF / RF Dimensions + Wall / Skyline metadata footer.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF0A121F),
              border: Border(top: BorderSide(color: Color(0xFF284060))),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(4)),
            ),
            child: Column(
              children: [
                Text(
                  'LF ${ballpark.leftFieldDistance.round()} • CF ${ballpark.centerFieldDistance.round()} • RF ${ballpark.rightFieldDistance.round()}',
                  key: const Key('ballpark_dimensions_text'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFFE566),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$wallNote • ${ballpark.skylineTheme.name.toUpperCase()} • ${ballpark.mowPattern.name.toUpperCase()}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF9EB3CC),
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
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

class _LiveBallparkPreviewPainter extends CustomPainter {
  _LiveBallparkPreviewPainter({
    required this.renderer,
    required this.config,
  });

  final BallparkRenderer renderer;
  final BallparkConfig config;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0.0 || size.height <= 0.0) {
      return;
    }
    final vec = Vector2(size.width, size.height);
    if (renderer.size != vec) {
      renderer.onGameResize(vec);
    }
    if (renderer.config != config) {
      renderer.config = config;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    renderer.render(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LiveBallparkPreviewPainter oldDelegate) =>
      oldDelegate.config != config;
}

class _CycleArrowButton extends StatelessWidget {
  const _CycleArrowButton({
    required this.buttonKey,
    required this.label,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0x66000000),
          border: Border.all(color: const Color(0x88FFFFFF)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _RatingBarRow extends StatelessWidget {
  const _RatingBarRow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final frac = (value / 100.0).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFF9EB3CC),
                fontSize: 9,
                fontWeight: FontWeight.w900,
                fontFamily: 'monospace',
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: const Color(0xFF0A121D),
                border: Border.all(color: const Color(0xFF2D4361)),
                borderRadius: BorderRadius.circular(2),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: frac,
                child: Container(color: color),
              ),
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            width: 22,
            child: Text(
              '${value.round()}',
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Crisp 32-bit shaded player preview sprite painted in the team's uniform colors.
class _RetroPlayerPreviewPainter extends CustomPainter {
  _RetroPlayerPreviewPainter({
    required this.primaryColor,
    required this.secondaryColor,
  });

  final Color primaryColor;
  final Color secondaryColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final baseY = size.height * 0.90;
    final u = size.height / 13.0;

    // Ground drop shadow.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, baseY), width: u * 6.2, height: u * 1.6),
      Paint()..color = const Color(0x66000000),
    );

    // Cleats & shaded pants.
    canvas.drawRect(
      Rect.fromLTWH(cx - u * 1.8, baseY - u * 1.0, u * 1.3, u * 1.0),
      Paint()..color = const Color(0xFF1A1F28),
    );
    canvas.drawRect(
      Rect.fromLTWH(cx + u * 0.5, baseY - u * 1.0, u * 1.3, u * 1.0),
      Paint()..color = const Color(0xFF1A1F28),
    );
    canvas.drawRect(
      Rect.fromLTWH(cx - u * 1.7, baseY - u * 4.2, u * 1.3, u * 3.3),
      Paint()..color = const Color(0xFFF3F1E8),
    );
    canvas.drawRect(
      Rect.fromLTWH(cx + u * 0.4, baseY - u * 4.2, u * 1.3, u * 3.3),
      Paint()..color = const Color(0xFFC8C5BC),
    );

    // Shaded jersey torso.
    final torso = Rect.fromLTWH(cx - u * 2.2, baseY - u * 8.1, u * 4.4, u * 4.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(torso, Radius.circular(u * 0.4)),
      Paint()
        ..shader = ui.Gradient.linear(
          torso.topLeft,
          torso.bottomRight,
          [primaryColor, const Color(0xFF0A1422)],
        ),
    );
    // Jersey highlight & secondary trim stripe.
    canvas.drawRect(
      Rect.fromLTWH(cx - u * 0.3, baseY - u * 7.8, u * 0.6, u * 3.4),
      Paint()..color = secondaryColor,
    );

    // Wooden bat over shoulder.
    canvas.drawLine(
      Offset(cx + u * 1.8, baseY - u * 6.5),
      Offset(cx + u * 3.6, baseY - u * 10.8),
      Paint()
        ..color = const Color(0xFFE0B06A)
        ..strokeWidth = u * 0.7
        ..strokeCap = StrokeCap.round,
    );

    // Skin-shaded head & team cap.
    final head = Rect.fromLTWH(cx - u * 1.2, baseY - u * 10.3, u * 2.4, u * 2.2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(head, Radius.circular(u * 0.6)),
      Paint()
        ..shader = ui.Gradient.linear(
          head.topLeft,
          head.bottomRight,
          const [Color(0xFFF6C69B), Color(0xFFD69A6C)],
        ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - u * 1.4, baseY - u * 11.2, u * 2.8, u * 1.3),
        Radius.circular(u * 0.5),
      ),
      Paint()..color = primaryColor,
    );
    canvas.drawRect(
      Rect.fromLTWH(cx - u * 1.6, baseY - u * 10.1, u * 3.2, u * 0.45),
      Paint()..color = secondaryColor,
    );
  }

  @override
  bool shouldRepaint(covariant _RetroPlayerPreviewPainter oldDelegate) =>
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.secondaryColor != secondaryColor;
}

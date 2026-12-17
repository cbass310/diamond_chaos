import 'dart:async';

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/input/gamepad_controller.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:diamond_chaos/ui/game_screen.dart';
import 'package:diamond_chaos/ui/post_game_screen.dart';
import 'package:diamond_chaos/ui/pre_game_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const DiamondChaosApp());
}

/// Signature for creating a playable 9-inning [DiamondChaosGame] from matchup selections.
typedef ExhibitionGameFactory =
    DiamondChaosGame Function(
      Team awayTeam,
      Team homeTeam,
      BallparkConfig ballpark,
    );

/// Root widget for Diamond Chaos orchestrating the complete Phase 2 exhibition
/// navigation flow and native gamepad controller lifecycle:
/// **Pre-Game Matchup → 9-Inning Game → Post-Game Box Score → Rematch / Matchup**.
class DiamondChaosApp extends StatefulWidget {
  const DiamondChaosApp({
    this.game,
    this.gameFactory,
    this.gamepadController,
    this.simSeed,
    super.key,
  });

  /// Optional pre-configured [DiamondChaosGame] instance to launch directly into gameplay.
  final DiamondChaosGame? game;

  /// Optional custom factory for constructing each 9-inning [DiamondChaosGame]
  /// (used for deterministic integration testing or custom presets).
  final ExhibitionGameFactory? gameFactory;

  /// Optional injected [DiamondGamepadController] (useful for widget tests).
  final DiamondGamepadController? gamepadController;

  /// Optional deterministic seed forwarded to [PreGameScreen] `SIM GAME`.
  final int? simSeed;

  @override
  State<DiamondChaosApp> createState() => _DiamondChaosAppState();
}

class _DiamondChaosAppState extends State<DiamondChaosApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final DiamondGamepadController _gamepadController;
  late final bool _ownsGamepadController;

  @override
  void initState() {
    super.initState();
    if (widget.gamepadController != null) {
      _gamepadController = widget.gamepadController!;
      _ownsGamepadController = false;
    } else {
      _gamepadController = DiamondGamepadController();
      _ownsGamepadController = true;
    }
    unawaited(_gamepadController.start());
  }

  @override
  void dispose() {
    if (_ownsGamepadController) {
      unawaited(_gamepadController.dispose());
    }
    super.dispose();
  }

  DiamondChaosGame _createExhibitionGame(
    Team awayTeam,
    Team homeTeam,
    BallparkConfig ballpark,
  ) {
    final customFactory = widget.gameFactory;
    if (customFactory != null) {
      return customFactory(awayTeam, homeTeam, ballpark);
    }

    final gameController = GameController(
      awayTeam: awayTeam,
      homeTeam: homeTeam,
    );
    final leadBatter = gameController.currentBatter;
    return DiamondChaosGame(
      ballparkConfig: ballpark,
      gameController: gameController,
      controller: AtBatController(
        batterHandedness: leadBatter.bats,
        batterVision: leadBatter.vision,
      ),
    );
  }

  Widget _buildPreGameScreen() {
    return PreGameScreen(
      simSeed: widget.simSeed,
      gamepadController: _gamepadController,
      onPlayGame: (away, home, ballpark) => _openExhibitionGame(
        awayTeam: away,
        homeTeam: home,
        ballpark: ballpark,
      ),
      onSimGameComplete: (completed, ballpark) => _openPostGame(
        completedGame: completed,
        ballpark: ballpark,
      ),
    );
  }

  void _openExhibitionGame({
    required Team awayTeam,
    required Team homeTeam,
    required BallparkConfig ballpark,
    bool replace = false,
  }) {
    final nav = _navigatorKey.currentState;
    if (nav == null) {
      return;
    }

    final liveGame = _createExhibitionGame(awayTeam, homeTeam, ballpark);
    final route = MaterialPageRoute<void>(
      builder: (_) => GameScreen(
        game: liveGame,
        gamepadController: _gamepadController,
        onGameComplete: (completed, park) => _openPostGame(
          completedGame: completed,
          ballpark: park,
          replace: true,
        ),
      ),
    );

    if (replace) {
      nav.pushReplacement(route);
    } else {
      nav.push(route);
    }
  }

  void _openPostGame({
    required GameController completedGame,
    required BallparkConfig ballpark,
    bool replace = false,
  }) {
    final nav = _navigatorKey.currentState;
    if (nav == null) {
      return;
    }

    final route = MaterialPageRoute<void>(
      builder: (_) => PostGameScreen(
        gameController: completedGame,
        ballpark: ballpark,
        gamepadController: _gamepadController,
        onRematch: () => _openExhibitionGame(
          awayTeam: completedGame.awayTeam,
          homeTeam: completedGame.homeTeam,
          ballpark: ballpark,
          replace: true,
        ),
        onBackToMatchup: _returnToMatchup,
      ),
    );

    if (replace) {
      nav.pushReplacement(route);
    } else {
      nav.push(route);
    }
  }

  void _returnToMatchup() {
    final nav = _navigatorKey.currentState;
    if (nav == null) {
      return;
    }

    if (widget.game == null && nav.canPop()) {
      nav.popUntil((route) => route.isFirst);
    } else {
      nav.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => _buildPreGameScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final initialGame = widget.game;
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Diamond Chaos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A1422),
      ),
      home: initialGame != null
          ? GameScreen(
              game: initialGame,
              gamepadController: _gamepadController,
              onGameComplete: (completed, park) => _openPostGame(
                completedGame: completed,
                ballpark: park,
                replace: true,
              ),
            )
          : _buildPreGameScreen(),
    );
  }
}

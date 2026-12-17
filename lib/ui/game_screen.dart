import 'dart:async';

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/input/gamepad_controller.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'batting_controls_overlay.dart';
import 'fielding_overlay.dart';
import 'pitch_selector_overlay.dart';
import 'post_game_screen.dart';
import 'scorebug_overlay.dart';

/// Hosts the [GameWidget] for [DiamondChaosGame] with full keyboard, mouse,
/// and native gamepad controls:
/// - `WASD` / `Arrows` / Left Stick: directional batting reticle & pitch aim
/// - `1–4` / D-Pad / Face Buttons: pitch selection or base-target throws
/// - `E` / Diamond Face Buttons (`B`=1B, `Y`=2B, `X`=3B, `A`=Home): Hold-to-Throw meter
/// - `Space` / `Shift` / `A` / `X` / Right Stick Down→Up: Contact, Power & Load-and-Fire swings
/// - `Enter` / `P` / `A` / `Start`: pitch meter start/stop or dead-ball advance
class GameScreen extends StatefulWidget {
  const GameScreen({
    this.game,
    this.gamepadController,
    this.onGameComplete,
    this.autoNavigateOnGameOver = true,
    super.key,
  });

  /// Optional pre-constructed game instance (useful for tests or custom parks).
  final DiamondChaosGame? game;

  /// Optional shared native gamepad controller.
  final DiamondGamepadController? gamepadController;

  /// Callback invoked when the 9-inning (or extra-inning) game finishes.
  final void Function(GameController gameController, BallparkConfig ballpark)?
  onGameComplete;

  /// Whether to automatically navigate to [PostGameScreen] upon final out/walk-off.
  final bool autoNavigateOnGameOver;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final DiamondChaosGame _game;
  bool _didNavigateToPostGame = false;

  static const double _keyboardReticleStepFt = 0.20;

  @override
  void initState() {
    super.initState();
    _game = widget.game ?? DiamondChaosGame();
    _game.hudState.addListener(_onHudStateChanged);
    final pad = widget.gamepadController;
    if (pad != null) {
      pad.attachGame(_game);
      _game.onSolidContactHaptic = (exitVelo) {
        unawaited(pad.rumbleSolidContact(exitVelocityMph: exitVelo));
      };
      _game.onHomeRunHaptic = () {
        unawaited(pad.rumbleHomeRun());
      };
    }
    HardwareKeyboard.instance.addHandler(_handleHardwareKeyEvent);
  }

  @override
  void dispose() {
    final pad = widget.gamepadController;
    if (pad != null) {
      pad.detachGame(_game);
      _game.onSolidContactHaptic = null;
      _game.onHomeRunHaptic = null;
    }
    _game.hudState.removeListener(_onHudStateChanged);
    HardwareKeyboard.instance.removeHandler(_handleHardwareKeyEvent);
    super.dispose();
  }

  void _onHudStateChanged() {
    if (!widget.autoNavigateOnGameOver ||
        _didNavigateToPostGame ||
        !_game.hudState.value.isGameOver) {
      return;
    }
    _didNavigateToPostGame = true;
    Future<void>.microtask(() {
      if (!mounted) {
        return;
      }
      _openPostGame();
    });
  }

  void _openPostGame() {
    final handler = widget.onGameComplete;
    if (handler != null) {
      handler(_game.gameController, _game.ballparkConfig);
      return;
    }

    final awayTeam = _game.gameController.awayTeam;
    final homeTeam = _game.gameController.homeTeam;
    final ballpark = _game.ballparkConfig;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (postContext) => PostGameScreen(
          gameController: _game.gameController,
          ballpark: ballpark,
          onRematch: () {
            final rematchController = GameController(
              awayTeam: awayTeam,
              homeTeam: homeTeam,
            );
            final rematchGame = DiamondChaosGame(
              ballparkConfig: ballpark,
              gameController: rematchController,
              controller: AtBatController(
                batterHandedness: rematchController.currentBatter.bats,
                batterVision: rematchController.currentBatter.vision,
              ),
            );
            Navigator.of(postContext).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => GameScreen(game: rematchGame),
              ),
            );
          },
          onBackToMatchup: () =>
              Navigator.of(postContext).popUntil((r) => r.isFirst),
        ),
      ),
    );
  }

  bool _handleHardwareKeyEvent(KeyEvent event) {
    final key = event.logicalKey;

    // Hold-to-Throw [E]: KeyDown charges meter, KeyUp releases throw to selected base!
    if (key == LogicalKeyboardKey.keyE) {
      if (event is KeyDownEvent) {
        _game.beginFieldingThrowCharge();
        return true;
      }
      if (event is KeyUpEvent) {
        _game.releaseFieldingThrow();
        return true;
      }
      return false;
    }

    // Load-and-Fire release on KeyUp for Space / Shift / X when mode is enabled.
    if (event is KeyUpEvent && _game.loadAndFireEnabled) {
      if (key == LogicalKeyboardKey.space) {
        _game.triggerSwing(powerSwing: false);
        return true;
      }
      if (key == LogicalKeyboardKey.keyX ||
          key == LogicalKeyboardKey.keyK ||
          key == LogicalKeyboardKey.shiftLeft ||
          key == LogicalKeyboardKey.shiftRight) {
        _game.triggerSwing(powerSwing: true);
        return true;
      }
      return false;
    }

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }

    // Reticle / directional aim movement (Arrows or WASD).
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) {
      _game.moveReticleByDelta(-_keyboardReticleStepFt, 0.0);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      _game.moveReticleByDelta(_keyboardReticleStepFt, 0.0);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.keyW) {
      _game.moveReticleByDelta(0.0, _keyboardReticleStepFt);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.keyS) {
      _game.moveReticleByDelta(0.0, -_keyboardReticleStepFt);
      return true;
    }

    // Ignore key-repeat for discrete actions.
    if (event is KeyRepeatEvent) {
      return false;
    }

    final isFieldingActive = _game.controller.phase == AtBatPhase.ballInPlay;

    // Keys [1-4]: target throw base during ballInPlay, or pitch selection otherwise.
    if (key == LogicalKeyboardKey.digit1) {
      if (isFieldingActive) {
        _game.selectThrowTarget(Base.first);
      } else {
        _game.selectPitch(PitchType.fourSeamFastball);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.digit2) {
      if (isFieldingActive) {
        _game.selectThrowTarget(Base.second);
      } else {
        _game.selectPitch(PitchType.curveball);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.digit3) {
      if (isFieldingActive) {
        _game.selectThrowTarget(Base.third);
      } else {
        _game.selectPitch(PitchType.slider);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.digit4) {
      if (isFieldingActive) {
        _game.selectThrowTarget(Base.home);
      } else {
        _game.selectPitch(PitchType.changeup);
      }
      return true;
    }

    // Diamond hotkeys for base-target throws: L = 1B, I = 2B, J = 3B, M = Home.
    if (key == LogicalKeyboardKey.keyL) {
      _game.selectThrowTarget(Base.first);
      return true;
    }
    if (key == LogicalKeyboardKey.keyI) {
      _game.selectThrowTarget(Base.second);
      return true;
    }
    if (key == LogicalKeyboardKey.keyJ) {
      _game.selectThrowTarget(Base.third);
      return true;
    }
    if (key == LogicalKeyboardKey.keyM) {
      _game.selectThrowTarget(Base.home);
      return true;
    }

    // Baserunning advance [R] / retreat [Q].
    if (key == LogicalKeyboardKey.keyR && isFieldingActive) {
      _game.advanceBaserunners();
      return true;
    }
    if (key == LogicalKeyboardKey.keyQ && isFieldingActive) {
      _game.retreatBaserunners();
      return true;
    }

    // Throw pitch or advance from dead ball [Enter / P].
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.keyP) {
      if (_game.controller.phase == AtBatPhase.deadBall) {
        _game.advanceToNextPitch();
      } else {
        _game.startPitch();
      }
      return true;
    }

    // Contact swing [Space].
    if (key == LogicalKeyboardKey.space) {
      if (_game.loadAndFireEnabled) {
        _game.startBatterLoad();
      } else {
        _game.triggerSwing(powerSwing: false);
      }
      return true;
    }

    // Power swing [X / K / Shift].
    if (key == LogicalKeyboardKey.keyX ||
        key == LogicalKeyboardKey.keyK ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      if (_game.loadAndFireEnabled) {
        _game.startBatterLoad();
      } else {
        _game.triggerSwing(powerSwing: true);
      }
      return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1422),
      body: GameWidget<DiamondChaosGame>(
        game: _game,
        autofocus: false,
        initialActiveOverlays: const [
          DiamondChaosGame.battingControlsOverlay,
          DiamondChaosGame.pitchSelectorOverlay,
          DiamondChaosGame.fieldingOverlay,
          DiamondChaosGame.scorebugOverlay,
        ],
        overlayBuilderMap: {
          DiamondChaosGame.battingControlsOverlay: (context, game) =>
              BattingControlsOverlay(game: game),
          DiamondChaosGame.pitchSelectorOverlay: (context, game) =>
              PitchSelectorOverlay(game: game),
          DiamondChaosGame.fieldingOverlay: (context, game) =>
              FieldingOverlay(game: game),
          DiamondChaosGame.scorebugOverlay: (context, game) => ScorebugOverlay(
            game: game,
            onViewBoxScore: _openPostGame,
          ),
        },
      ),
    );
  }
}

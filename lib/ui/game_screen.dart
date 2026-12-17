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

/// Hosts the [GameWidget] and HUD overlays inside a centered `16:9` safe-area
/// viewport (`AspectRatio(aspectRatio: 16 / 9)`) with generous padding so the
/// Scorebug, curved MVP Pitch Meter, and on-field overlays never clip on
/// ultrawide monitors.
///
/// Controls (keyboard + mouse + native gamepad):
/// - **Pitching**: `1–4` / D-Pad selects pitch on the pitch-icon wheel;
///   `WASD` / `Arrows` / Mouse / Left Stick aims the strike-zone pitch cursor;
///   `Enter` / `Space` / Click / `A (Cross)` runs the 3-Click MVP Pitch Meter.
/// - **Batting**: Hold `WASD` / `Arrows` / Left Stick to influence direction
///   (`Up = Fly`, `Down = Grounder`, `Left/Right = Pull/Push`);
///   `Space` / `A (Cross)` = clean swing, `Shift` / `X` = power swing.
/// - **Fielding (`ballInPlay`)**: Hold & release `1` (1B), `2` (2B), `3` (3B),
///   `4` (Home), `E`, or gamepad `B/Y/X/A` to charge the on-fielder meter and
///   release in the green zone for a laser throw.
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

  static const double _keyboardAimStepFt = 0.20;

  // Held directional keys for responsive MVP directional hitting (WASD/Arrows).
  bool _holdLeft = false;
  bool _holdRight = false;
  bool _holdUp = false;
  bool _holdDown = false;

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

  void _syncDirectionalInput() {
    final aimX = (_holdRight ? 1.0 : 0.0) - (_holdLeft ? 1.0 : 0.0);
    final aimZ = (_holdUp ? 1.0 : 0.0) - (_holdDown ? 1.0 : 0.0);
    _game.setDirectionalAim(aimX, aimZ);
  }

  Base? _baseForThrowKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.keyL) {
      return Base.first;
    }
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.keyI) {
      return Base.second;
    }
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.keyJ) {
      return Base.third;
    }
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.keyM) {
      return Base.home;
    }
    return null;
  }

  bool _handleHardwareKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    final phase = _game.controller.phase;
    final isFieldingActive = phase == AtBatPhase.ballInPlay;
    final isPitchingActive =
        phase == AtBatPhase.selectingPitch &&
        !_game.cpuPitchingEnabled &&
        !_game.isWindingUp;
    final isBattingActive =
        !_game.cpuBattingEnabled &&
        (phase == AtBatPhase.pitchInFlight ||
            (_game.cpuPitchingEnabled && phase == AtBatPhase.selectingPitch));

    // 1. Track held WASD / Arrow keys for continuous MVP directional hitting.
    final isDirLeft =
        key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA;
    final isDirRight =
        key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyD;
    final isDirUp =
        key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.keyW;
    final isDirDown =
        key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.keyS;

    if (isDirLeft || isDirRight || isDirUp || isDirDown) {
      final isDown = event is KeyDownEvent || event is KeyRepeatEvent;
      if (isDirLeft) _holdLeft = isDown;
      if (isDirRight) _holdRight = isDown;
      if (isDirUp) _holdUp = isDown;
      if (isDirDown) _holdDown = isDown;

      if (isBattingActive) {
        _syncDirectionalInput();
      }

      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        final dx = isDirRight
            ? _keyboardAimStepFt
            : (isDirLeft ? -_keyboardAimStepFt : 0.0);
        final dz = isDirUp
            ? _keyboardAimStepFt
            : (isDirDown ? -_keyboardAimStepFt : 0.0);
        if (isPitchingActive) {
          _game.nudgePitchTarget(dx, dz);
        } else if (isFieldingActive) {
          _game.moveReticleByDelta(dx, dz);
        } else if (isBattingActive) {
          _game.moveReticleByDelta(dx, dz);
        }
      }
      return true;
    }

    // 2. On-Fielder Hold-to-Throw [1/2/3/4] or [L/I/J/M] or [E] during ballInPlay.
    if (isFieldingActive) {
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

      final throwBase = _baseForThrowKey(key);
      if (throwBase != null) {
        if (event is KeyDownEvent) {
          _game.holdThrowButton(throwBase);
          return true;
        }
        if (event is KeyUpEvent) {
          _game.releaseThrowButton(throwBase);
          return true;
        }
        return false;
      }
    } else if (event is KeyUpEvent) {
      // Clear any stale held throw base if the play ended mid-hold.
      final throwBase = _baseForThrowKey(key);
      if (throwBase != null) {
        _game.releaseThrowButton(throwBase);
      }
    }

    // 3. Load-and-Fire release on KeyUp for Space / Shift / X when mode is enabled.
    if (event is KeyUpEvent && _game.loadAndFireEnabled && isBattingActive) {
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

    // Ignore remaining non-KeyDown events (such as KeyUp or KeyRepeat).
    if (event is! KeyDownEvent) {
      return false;
    }

    // 4. Pitch selection [1-4] on the pitch-icon wheel during selectingPitch.
    if (isPitchingActive) {
      if (key == LogicalKeyboardKey.digit1) {
        _game.selectPitch(PitchType.fourSeamFastball);
        return true;
      }
      if (key == LogicalKeyboardKey.digit2) {
        _game.selectPitch(PitchType.curveball);
        return true;
      }
      if (key == LogicalKeyboardKey.digit3) {
        _game.selectPitch(PitchType.slider);
        return true;
      }
      if (key == LogicalKeyboardKey.digit4) {
        _game.selectPitch(PitchType.changeup);
        return true;
      }
      if (key == LogicalKeyboardKey.escape) {
        _game.cancelPitchMeter();
        return true;
      }
      // Enter / Space / P drives the 3-Click MVP Pitch Meter!
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.space ||
          key == LogicalKeyboardKey.keyP) {
        _game.pressPitchMeter();
        return true;
      }
    }

    // 5. Baserunning advance [R] / retreat [Q] during ballInPlay.
    if (isFieldingActive) {
      if (key == LogicalKeyboardKey.keyR) {
        _game.advanceBaserunners();
        return true;
      }
      if (key == LogicalKeyboardKey.keyQ) {
        _game.retreatBaserunners();
        return true;
      }
    }

    // 6. Dead-ball advance [Enter / Space / P].
    if (phase == AtBatPhase.deadBall &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.keyP)) {
      _game.advanceToNextPitch();
      return true;
    }

    // 7. Batting swings: Space = Clean Swing, Shift / X / K = Power Swing.
    if (phase == AtBatPhase.pitchInFlight && !_game.cpuBattingEnabled) {
      if (key == LogicalKeyboardKey.space) {
        if (_game.loadAndFireEnabled) {
          _game.startBatterLoad();
        } else {
          _game.triggerSwing(powerSwing: false);
        }
        return true;
      }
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
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF060B14),
      body: SafeArea(
        child: Center(
          child: AspectRatio(
            key: const Key('viewport_16_9_frame'),
            aspectRatio: 16 / 9,
            child: ClipRect(
              child: GameWidget<DiamondChaosGame>(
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
                  DiamondChaosGame.scorebugOverlay: (context, game) =>
                      ScorebugOverlay(
                        game: game,
                        onViewBoxScore: _openPostGame,
                      ),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

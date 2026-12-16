import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'batting_controls_overlay.dart';
import 'pitch_selector_overlay.dart';
import 'scorebug_overlay.dart';

/// Hosts the [GameWidget] for [DiamondChaosGame] with keyboard shortcuts and
/// the three retro HUD overlays (Scorebug, Pitch Selector, Batting Controls).
class GameScreen extends StatefulWidget {
  const GameScreen({this.game, super.key});

  /// Optional pre-constructed game instance (useful for tests or custom parks).
  final DiamondChaosGame? game;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final DiamondChaosGame _game;

  static const double _keyboardReticleStepFt = 0.20;

  @override
  void initState() {
    super.initState();
    _game = widget.game ?? DiamondChaosGame();
    HardwareKeyboard.instance.addHandler(_handleHardwareKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKeyEvent);
    super.dispose();
  }

  bool _handleHardwareKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }

    final key = event.logicalKey;

    // Reticle movement (Arrows or WASD).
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

    // Ignore key-repeat for discrete actions (pitching / swinging).
    if (event is KeyRepeatEvent) {
      return false;
    }

    // Pitch selection shortcuts [1-4].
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
      _game.triggerSwing(powerSwing: false);
      return true;
    }

    // Power swing [X / K / Shift].
    if (key == LogicalKeyboardKey.keyX ||
        key == LogicalKeyboardKey.keyK ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      _game.triggerSwing(powerSwing: true);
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
          DiamondChaosGame.scorebugOverlay,
        ],
        overlayBuilderMap: {
          DiamondChaosGame.battingControlsOverlay: (context, game) =>
              BattingControlsOverlay(game: game),
          DiamondChaosGame.pitchSelectorOverlay: (context, game) =>
              PitchSelectorOverlay(game: game),
          DiamondChaosGame.scorebugOverlay: (context, game) =>
              ScorebugOverlay(game: game),
        },
      ),
    );
  }
}

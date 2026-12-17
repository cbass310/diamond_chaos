import 'dart:async';

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:gamepads/gamepads.dart' as gp;

/// Live connection snapshot of detected native gamepads for HUD badges.
class GamepadConnectionStatus {
  const GamepadConnectionStatus({
    required this.connectedCount,
    this.activeGamepadName,
  });

  static const GamepadConnectionStatus disconnected = GamepadConnectionStatus(
    connectedCount: 0,
  );

  final int connectedCount;
  final String? activeGamepadName;

  bool get isConnected => connectedCount > 0;
}

/// Abstract rumble-capable gamepad handle (wraps [gp.GamepadController] on
/// native/web platforms and allows deterministic fakes in unit tests).
abstract class GamepadRumbleTarget {
  String get id;
  String get name;

  Future<bool> hasRumble();

  Future<bool> rumble({
    double lowFrequency = 0,
    double highFrequency = 0,
    Duration duration = const Duration(milliseconds: 500),
  });

  Future<void> dispose();
}

class _NativeGamepadDevice implements GamepadRumbleTarget {
  _NativeGamepadDevice(this._controller);

  final gp.GamepadController _controller;

  @override
  String get id => _controller.id;

  @override
  String get name => _controller.name;

  @override
  Future<bool> hasRumble() async {
    try {
      return await _controller.hasRumble();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> rumble({
    double lowFrequency = 0,
    double highFrequency = 0,
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    try {
      return await _controller.rumble(
        lowFrequency: lowFrequency,
        highFrequency: highFrequency,
        duration: duration,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    try {
      await _controller.dispose();
    } catch (_) {
      // Defensive guard on shutdown.
    }
  }
}

/// Abstraction over `package:gamepads` streams & device discovery so input
/// mapping and rumble logic can be tested deterministically without hardware.
abstract class GamepadEventSource {
  Stream<gp.NormalizedGamepadEvent> get normalizedEvents;
  Stream<gp.GamepadConnectionEvent> get connectionEvents;
  Future<List<GamepadRumbleTarget>> listDevices();
}

class _NativeGamepadEventSource implements GamepadEventSource {
  const _NativeGamepadEventSource();

  @override
  Stream<gp.NormalizedGamepadEvent> get normalizedEvents {
    try {
      return gp.Gamepads.normalizedEvents;
    } catch (_) {
      return const Stream<gp.NormalizedGamepadEvent>.empty();
    }
  }

  @override
  Stream<gp.GamepadConnectionEvent> get connectionEvents {
    try {
      return gp.Gamepads.connectionEvents;
    } catch (_) {
      return const Stream<gp.GamepadConnectionEvent>.empty();
    }
  }

  @override
  Future<List<GamepadRumbleTarget>> listDevices() async {
    try {
      final list = await gp.Gamepads.list();
      return list.map(_NativeGamepadDevice.new).toList(growable: false);
    } catch (_) {
      return const <GamepadRumbleTarget>[];
    }
  }
}

/// Menu navigation callback contract for screens such as PreGameScreen and PostGameScreen.
class GamepadMenuHandler {
  const GamepadMenuHandler({
    this.onMoveHorizontal,
    this.onMoveVertical,
    this.onConfirm,
    this.onSecondary,
    this.onBack,
  });

  /// Called on D-Pad Left (`-1`) / Right (`+1`) or Left Stick horizontal flick.
  final void Function(int delta)? onMoveHorizontal;

  /// Called on D-Pad Up (`-1`) / Down (`+1`) or Left Stick vertical flick.
  final void Function(int delta)? onMoveVertical;

  /// Called on `A / Cross` or `Start` (e.g., launch Play or Rematch).
  final void Function()? onConfirm;

  /// Called on `X / Square` (e.g., Sim Game on PreGameScreen).
  final void Function()? onSecondary;

  /// Called on `B / Circle` (e.g., Back / Back to Matchup).
  final void Function()? onBack;
}

/// Native gamepad input & haptic rumble controller for Diamond Chaos built on
/// `package:gamepads` and `Gamepads.normalizedEvents`.
///
/// Coexists seamlessly alongside existing keyboard and mouse controls:
/// - **Batting**: Left Stick moves directional aim/reticle (`aimX`, `aimZ`),
///   `A / Cross` = Contact Swing, `X / Square` = Power Swing,
///   Right Stick `Down -> Up` = Load-and-Fire swing.
/// - **Pitching**: D-Pad or face buttons select pitch type (`4-Seam`, `Curve`,
///   `Slider`, `Changeup`), Left Stick aims pitch target, `A / Cross` starts
///   and stops the MVP Pitch Meter.
/// - **Fielding (MVP Diamond Layout)**: Hold & release `B / Circle` (1B),
///   `Y / Triangle` (2B), `X / Square` (3B), or `A / Cross` (Home) to charge
///   and fire the Hold-to-Throw Accuracy Meter.
/// - **Menus / HUD**: D-Pad / Left Stick navigates team & ballpark selection,
///   `A / Start` launches Play.
/// - **Rumble**: Subtle vibration on solid bat contact and stronger burst on
///   Home Runs, guarded by `hasRumble()`.
class DiamondGamepadController {
  DiamondGamepadController({
    GamepadEventSource? source,
    this.stickDeadzone = 0.14,
    this.loadThreshold = -0.55,
    this.fireThreshold = 0.55,
    this.menuAxisThreshold = 0.60,
    this.menuAxisResetThreshold = 0.25,
  }) : _source = source ?? const _NativeGamepadEventSource();

  /// Deadzone applied to analog stick axes (`0.0..0.5`).
  final double stickDeadzone;

  /// Right Stick Y threshold to coil/load a Load-and-Fire swing (`<= -0.55`).
  final double loadThreshold;

  /// Right Stick Y threshold to snap/fire a loaded swing (`>= +0.55`).
  final double fireThreshold;

  /// Left Stick threshold to emit a discrete menu navigation step.
  final double menuAxisThreshold;

  /// Left Stick return-to-center threshold before another menu step fires.
  final double menuAxisResetThreshold;

  final GamepadEventSource _source;

  /// Reactive connection status for rendering the controller-connected HUD badge.
  final ValueNotifier<GamepadConnectionStatus> connectionStatus =
      ValueNotifier<GamepadConnectionStatus>(
        GamepadConnectionStatus.disconnected,
      );

  final Map<String, GamepadRumbleTarget> _devices =
      <String, GamepadRumbleTarget>{};
  final Map<String, String> _knownGamepadNames = <String, String>{};
  final Set<gp.GamepadButton> _pressedButtons = <gp.GamepadButton>{};

  StreamSubscription<gp.NormalizedGamepadEvent>? _eventSub;
  StreamSubscription<gp.GamepadConnectionEvent>? _connectionSub;

  DiamondChaosGame? _game;
  final List<GamepadMenuHandler> _menuStack = <GamepadMenuHandler>[];

  GamepadMenuHandler? get _menuHandler =>
      _menuStack.isEmpty ? null : _menuStack.last;

  double _leftStickX = 0.0;
  double _leftStickY = 0.0;
  double _rightStickY = 0.0;

  bool _pitchMeterArmed = false;
  bool _rightStickLoaded = false;
  gp.GamepadButton? _activeThrowButton;
  Base? _activeThrowBase;

  int _menuStickXState = 0; // -1, 0, +1
  int _menuStickYState = 0; // -1, 0, +1
  bool _started = false;
  bool _disposed = false;

  bool get isConnected => connectionStatus.value.isConnected;
  bool get isPitchMeterArmed => _pitchMeterArmed;
  bool get isRightStickLoaded => _rightStickLoaded;
  double get leftStickX => _leftStickX;
  double get leftStickY => _leftStickY;

  /// Begins listening to `Gamepads.normalizedEvents`, `connectionEvents`, and
  /// enumerates any already-connected gamepads.
  Future<void> start() async {
    if (_started || _disposed) {
      return;
    }
    _started = true;

    _eventSub = _source.normalizedEvents.listen(
      handleNormalizedEvent,
      onError: (_) {},
    );
    _connectionSub = _source.connectionEvents.listen(
      _handleConnectionEvent,
      onError: (_) {},
    );

    await refreshConnectedDevices();
  }

  /// Queries connected gamepads from the platform and updates [connectionStatus].
  Future<void> refreshConnectedDevices() async {
    if (_disposed) {
      return;
    }
    final listed = await _source.listDevices();
    if (_disposed) {
      for (final d in listed) {
        await d.dispose();
      }
      return;
    }

    final incomingIds = listed.map((d) => d.id).toSet();
    final removedIds = _devices.keys
        .where((id) => !incomingIds.contains(id))
        .toList();
    for (final id in removedIds) {
      final old = _devices.remove(id);
      _knownGamepadNames.remove(id);
      await old?.dispose();
    }

    for (final device in listed) {
      if (_devices.containsKey(device.id)) {
        // Already tracking this device; dispose the duplicate handle.
        await device.dispose();
      } else {
        _devices[device.id] = device;
      }
      _knownGamepadNames[device.id] = device.name;
    }

    _publishConnectionStatus();
  }

  /// Attaches an active [DiamondChaosGame] to receive live gameplay inputs
  /// (pitching, batting, fielding, and dead-ball advance).
  void attachGame(DiamondChaosGame? game) {
    _game = game;
    _pitchMeterArmed = false;
    _rightStickLoaded = false;
    _activeThrowButton = null;
    _activeThrowBase = null;
    if (game != null) {
      game.setGamepadConnection(
        connected: connectionStatus.value.isConnected,
        name: connectionStatus.value.activeGamepadName,
      );
    }
  }

  /// Detaches [game] only if it is still the currently attached instance
  /// (safe across `Navigator.pushReplacement` Rematch transitions).
  void detachGame(DiamondChaosGame game) {
    if (identical(_game, game)) {
      attachGame(null);
    }
  }

  /// Attaches a menu navigation handler onto the top of the active menu stack.
  /// Passing `null` clears the stack.
  void attachMenu(GamepadMenuHandler? handler) {
    if (handler == null) {
      _menuStack.clear();
    } else {
      _menuStack.remove(handler);
      _menuStack.add(handler);
    }
    _menuStickXState = 0;
    _menuStickYState = 0;
  }

  /// Removes a specific menu handler from the stack, restoring any screen beneath it.
  void detachMenu(GamepadMenuHandler handler) {
    _menuStack.remove(handler);
    _menuStickXState = 0;
    _menuStickYState = 0;
  }

  /// Processes a single [gp.NormalizedGamepadEvent] from `Gamepads.normalizedEvents`.
  ///
  /// Publicly callable for deterministic unit testing.
  void handleNormalizedEvent(gp.NormalizedGamepadEvent event) {
    if (_disposed) {
      return;
    }

    // Web browsers often expose a gamepad only after its first button press:
    // register any previously unseen gamepadId automatically.
    if (!_knownGamepadNames.containsKey(event.gamepadId)) {
      _knownGamepadNames[event.gamepadId] = 'Controller';
      _publishConnectionStatus();
      unawaited(refreshConnectedDevices());
    }

    if (event.axis != null) {
      _handleAxis(event.axis!, event.value);
    } else if (event.button != null) {
      _handleButton(event.button!, event.value >= 0.5);
    }
  }

  /// Triggers a subtle dual-motor rumble on solid bat contact, safely guarded
  /// by `hasRumble()`.
  Future<bool> rumbleSolidContact({double exitVelocityMph = 92.0}) async {
    final intensity = ((exitVelocityMph - 75.0) / 35.0).clamp(0.0, 1.0);
    return _triggerRumble(
      lowFrequency: 0.25 + intensity * 0.25,
      highFrequency: 0.35 + intensity * 0.25,
      duration: Duration(milliseconds: (110 + intensity * 70).round()),
    );
  }

  /// Triggers a strong celebratory dual-motor rumble burst on Home Runs, safely
  /// guarded by `hasRumble()`.
  Future<bool> rumbleHomeRun() async {
    return _triggerRumble(
      lowFrequency: 0.90,
      highFrequency: 0.72,
      duration: const Duration(milliseconds: 450),
    );
  }

  Future<bool> _triggerRumble({
    required double lowFrequency,
    required double highFrequency,
    required Duration duration,
  }) async {
    if (_disposed || _devices.isEmpty) {
      return false;
    }

    var rumbledAny = false;
    for (final device in List<GamepadRumbleTarget>.of(_devices.values)) {
      try {
        final supported = await device.hasRumble();
        if (!supported) {
          continue;
        }
        final ok = await device.rumble(
          lowFrequency: lowFrequency,
          highFrequency: highFrequency,
          duration: duration,
        );
        if (ok) {
          rumbledAny = true;
        }
      } catch (_) {
        // Safely ignore unsupported/disconnected rumble failures.
      }
    }
    return rumbledAny;
  }

  void _handleConnectionEvent(gp.GamepadConnectionEvent event) {
    if (_disposed) {
      return;
    }
    switch (event.type) {
      case gp.GamepadConnectionEventType.connected:
        _knownGamepadNames[event.gamepadId] = event.name;
        _publishConnectionStatus();
        unawaited(refreshConnectedDevices());
      case gp.GamepadConnectionEventType.disconnected:
        _knownGamepadNames.remove(event.gamepadId);
        final old = _devices.remove(event.gamepadId);
        if (old != null) {
          unawaited(old.dispose());
        }
        _publishConnectionStatus();
    }
  }

  void _publishConnectionStatus() {
    if (_disposed) {
      return;
    }
    final status = GamepadConnectionStatus(
      connectedCount: _knownGamepadNames.length,
      activeGamepadName: _knownGamepadNames.values.isEmpty
          ? null
          : _knownGamepadNames.values.first,
    );
    connectionStatus.value = status;
    _game?.setGamepadConnection(
      connected: status.isConnected,
      name: status.activeGamepadName,
    );
  }

  double _applyDeadzone(double raw) {
    if (raw.abs() < stickDeadzone) {
      return 0.0;
    }
    final sign = raw.sign;
    final scaled = (raw.abs() - stickDeadzone) / (1.0 - stickDeadzone);
    return (sign * scaled).clamp(-1.0, 1.0);
  }

  void _handleAxis(gp.GamepadAxis axis, double rawValue) {
    final value = _applyDeadzone(rawValue.clamp(-1.0, 1.0));
    final game = _game;

    // Route to active Menu when no live game is attached (or game is over).
    if (game == null) {
      _handleMenuAxis(axis, rawValue);
      return;
    }

    switch (axis) {
      case gp.GamepadAxis.leftStickX:
        _leftStickX = value;
        _applyLeftStickToGame(game);
      case gp.GamepadAxis.leftStickY:
        _leftStickY = value;
        _applyLeftStickToGame(game);
      case gp.GamepadAxis.rightStickY:
        _rightStickY = rawValue.clamp(-1.0, 1.0);
        _handleRightStickLoadAndFire(game, _rightStickY);
      case gp.GamepadAxis.rightStickX:
      case gp.GamepadAxis.leftTrigger:
      case gp.GamepadAxis.rightTrigger:
        break;
    }
  }

  void _applyLeftStickToGame(DiamondChaosGame game) {
    final phase = game.controller.phase;
    if (phase == AtBatPhase.selectingPitch &&
        !game.isWindingUp &&
        !game.cpuPitchingEnabled) {
      // Pitching: Left Stick aims pitch cursor inside/around strike zone.
      final targetX = (_leftStickX * 1.25).clamp(-1.35, 1.35);
      final targetZ =
          (game.controller.strikeZone.centerZ + _leftStickY * 1.4).clamp(
            1.05,
            3.95,
          );
      game.setPitchTarget(targetX, targetZ);
    } else if (phase == AtBatPhase.pitchInFlight ||
        (phase == AtBatPhase.selectingPitch && game.cpuPitchingEnabled)) {
      // Batting: Left Stick applies continuous MVP directional swing influence
      // (up = fly, down = grounder, left/right = pull/push).
      game.setDirectionalAim(_leftStickX, _leftStickY);
      final reticleX = (_leftStickX * 1.4).clamp(-1.6, 1.6);
      final reticleZ =
          (game.controller.strikeZone.centerZ + _leftStickY * 1.4).clamp(
            0.8,
            4.2,
          );
      game.moveReticleWorld(reticleX, reticleZ);
    } else if (phase == AtBatPhase.ballInPlay &&
        !game.fieldingController.assistedFielding &&
        game.fieldingController.phase == FieldingPhase.trackingBall) {
      // Manual fielding pursuit with Left Stick.
      if (_leftStickX != 0.0 || _leftStickY != 0.0) {
        game.moveReticleByDelta(_leftStickX * 0.25, _leftStickY * 0.25);
      }
    }
  }

  void _handleRightStickLoadAndFire(DiamondChaosGame game, double stickY) {
    if (game.controller.phase != AtBatPhase.pitchInFlight) {
      _rightStickLoaded = false;
      return;
    }

    // Pull Right Stick Down -> coil/load the batter stride.
    if (!_rightStickLoaded && stickY <= loadThreshold) {
      _rightStickLoaded = true;
      game.startBatterLoad();
      return;
    }

    // Flick Right Stick Up after loading -> fire Load-and-Fire swing!
    if (_rightStickLoaded && stickY >= fireThreshold) {
      _rightStickLoaded = false;
      game.triggerSwing(
        powerSwing: true,
        aimX: _leftStickX,
        aimZ: _leftStickY,
        useLoadAndFire: true,
      );
    }
  }

  void _handleMenuAxis(gp.GamepadAxis axis, double rawValue) {
    final menu = _menuHandler;
    if (menu == null) {
      return;
    }

    if (axis == gp.GamepadAxis.leftStickX) {
      if (_menuStickXState == 0) {
        if (rawValue >= menuAxisThreshold) {
          _menuStickXState = 1;
          menu.onMoveHorizontal?.call(1);
        } else if (rawValue <= -menuAxisThreshold) {
          _menuStickXState = -1;
          menu.onMoveHorizontal?.call(-1);
        }
      } else if (rawValue.abs() <= menuAxisResetThreshold) {
        _menuStickXState = 0;
      }
    } else if (axis == gp.GamepadAxis.leftStickY) {
      // Normalized Y: +1 is Up (previous row = -1), -1 is Down (next row = +1).
      if (_menuStickYState == 0) {
        if (rawValue >= menuAxisThreshold) {
          _menuStickYState = 1;
          menu.onMoveVertical?.call(-1);
        } else if (rawValue <= -menuAxisThreshold) {
          _menuStickYState = -1;
          menu.onMoveVertical?.call(1);
        }
      } else if (rawValue.abs() <= menuAxisResetThreshold) {
        _menuStickYState = 0;
      }
    }
  }

  void _handleButton(gp.GamepadButton button, bool isPressed) {
    final wasPressed = _pressedButtons.contains(button);
    if (isPressed == wasPressed) {
      return;
    }
    if (isPressed) {
      _pressedButtons.add(button);
    } else {
      _pressedButtons.remove(button);
    }

    final game = _game;
    if (game == null) {
      if (isPressed) {
        _handleMenuButtonPressed(button);
      }
      return;
    }

    final phase = game.controller.phase;

    // Reset pitch-meter arming whenever we leave selectingPitch.
    if (phase != AtBatPhase.selectingPitch) {
      _pitchMeterArmed = false;
    }

    // 1. Fielding (ballInPlay): MVP Diamond Hold-to-Throw layout!
    if (phase == AtBatPhase.ballInPlay) {
      _handleFieldingButton(game, button, isPressed);
      return;
    }

    // Release stale throw state if play already ended.
    if (!isPressed && _activeThrowButton == button) {
      _activeThrowButton = null;
      _activeThrowBase = null;
    }

    // 2. Pitching (selectingPitch): D-Pad/face select pitch, A runs 3-click MVP Pitch Meter.
    if (phase == AtBatPhase.selectingPitch && !game.isWindingUp) {
      if (isPressed) {
        _handlePitchingButtonPressed(game, button);
      }
      return;
    }

    // 3. Batting (pitchInFlight): A = Contact, X = Power (supports Load-and-Fire).
    if (phase == AtBatPhase.pitchInFlight) {
      _handleBattingButton(game, button, isPressed);
      return;
    }

    // 4. Dead Ball: A / Start advances to next pitch.
    if (phase == AtBatPhase.deadBall && isPressed) {
      if (button == gp.GamepadButton.a || button == gp.GamepadButton.start) {
        game.advanceToNextPitch();
      }
    }
  }

  void _handleMenuButtonPressed(gp.GamepadButton button) {
    final menu = _menuHandler;
    if (menu == null) {
      return;
    }
    switch (button) {
      case gp.GamepadButton.dpadLeft:
        menu.onMoveHorizontal?.call(-1);
      case gp.GamepadButton.dpadRight:
        menu.onMoveHorizontal?.call(1);
      case gp.GamepadButton.dpadUp:
        menu.onMoveVertical?.call(-1);
      case gp.GamepadButton.dpadDown:
        menu.onMoveVertical?.call(1);
      case gp.GamepadButton.a:
      case gp.GamepadButton.start:
        menu.onConfirm?.call();
      case gp.GamepadButton.x:
        menu.onSecondary?.call();
      case gp.GamepadButton.b:
        menu.onBack?.call();
      case gp.GamepadButton.y:
      case gp.GamepadButton.leftBumper:
      case gp.GamepadButton.rightBumper:
      case gp.GamepadButton.leftTrigger:
      case gp.GamepadButton.rightTrigger:
      case gp.GamepadButton.back:
      case gp.GamepadButton.home:
      case gp.GamepadButton.leftStick:
      case gp.GamepadButton.rightStick:
      case gp.GamepadButton.touchpad:
        break;
    }
  }

  void _handlePitchingButtonPressed(
    DiamondChaosGame game,
    gp.GamepadButton button,
  ) {
    switch (button) {
      // D-Pad & face button pitch selection:
      case gp.GamepadButton.dpadUp:
      case gp.GamepadButton.y:
        game.selectPitch(PitchType.fourSeamFastball);
      case gp.GamepadButton.dpadDown:
      case gp.GamepadButton.b:
        game.selectPitch(PitchType.curveball);
      case gp.GamepadButton.dpadLeft:
      case gp.GamepadButton.x:
        game.selectPitch(PitchType.slider);
      case gp.GamepadButton.dpadRight:
      case gp.GamepadButton.rightBumper:
        game.selectPitch(PitchType.changeup);
      // A / Cross drives the 3-Click MVP Pitch Meter (Press 1 rise -> Press 2 lock power -> Press 3 accuracy)!
      case gp.GamepadButton.a:
        game.pressPitchMeter();
        _pitchMeterArmed = game.pitchMeter.isActive;
      case gp.GamepadButton.start:
        _pitchMeterArmed = false;
        game.startPitch();
      case gp.GamepadButton.leftBumper:
      case gp.GamepadButton.leftTrigger:
      case gp.GamepadButton.rightTrigger:
      case gp.GamepadButton.back:
      case gp.GamepadButton.home:
      case gp.GamepadButton.leftStick:
      case gp.GamepadButton.rightStick:
      case gp.GamepadButton.touchpad:
        break;
    }
  }

  void _handleBattingButton(
    DiamondChaosGame game,
    gp.GamepadButton button,
    bool isPressed,
  ) {
    final isContact = button == gp.GamepadButton.a;
    final isPower = button == gp.GamepadButton.x;
    if (!isContact && !isPower) {
      return;
    }

    if (game.loadAndFireEnabled) {
      if (isPressed) {
        game.startBatterLoad();
      } else {
        game.triggerSwing(
          powerSwing: isPower,
          aimX: _leftStickX,
          aimZ: _leftStickY,
          useLoadAndFire: true,
        );
      }
      return;
    }

    if (isPressed) {
      game.triggerSwing(
        powerSwing: isPower,
        aimX: _leftStickX,
        aimZ: _leftStickY,
      );
    }
  }

  void _handleFieldingButton(
    DiamondChaosGame game,
    gp.GamepadButton button,
    bool isPressed,
  ) {
    // MVP Diamond Layout: B = 1B, Y = 2B, X = 3B, A = Home.
    final Base? mappedBase = switch (button) {
      gp.GamepadButton.b => Base.first,
      gp.GamepadButton.y => Base.second,
      gp.GamepadButton.x => Base.third,
      gp.GamepadButton.a => Base.home,
      _ => null,
    };

    if (mappedBase != null) {
      if (isPressed) {
        _activeThrowButton = button;
        _activeThrowBase = mappedBase;
        game.holdThrowButton(mappedBase);
      } else if (_activeThrowButton == button) {
        final target = _activeThrowBase ?? mappedBase;
        _activeThrowButton = null;
        _activeThrowBase = null;
        game.releaseThrowButton(target);
      }
      return;
    }

    // Bumpers advance / retreat baserunners during ballInPlay.
    if (isPressed) {
      if (button == gp.GamepadButton.rightBumper) {
        game.advanceBaserunners();
      } else if (button == gp.GamepadButton.leftBumper) {
        game.retreatBaserunners();
      }
    }
  }

  /// Cleans up streams, device subscriptions, and notifiers.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _eventSub?.cancel();
    await _connectionSub?.cancel();
    for (final device in _devices.values) {
      await device.dispose();
    }
    _devices.clear();
    _knownGamepadNames.clear();
    connectionStatus.dispose();
  }
}

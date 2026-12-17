import 'dart:async';

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/input/gamepad_controller.dart';
import 'package:diamond_chaos/main.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:diamond_chaos/sim/pitch_meter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart' as gp;
import 'package:material_ui/material_ui.dart';

class _RumbleCall {
  const _RumbleCall({
    required this.lowFrequency,
    required this.highFrequency,
    required this.duration,
  });

  final double lowFrequency;
  final double highFrequency;
  final Duration duration;
}

class _FakeRumbleDevice implements GamepadRumbleTarget {
  _FakeRumbleDevice({
    required this.id,
    required this.name,
    this.supportsRumble = true,
  });

  @override
  final String id;

  @override
  final String name;

  bool supportsRumble;
  bool throwOnRumble = false;
  int hasRumbleChecks = 0;
  final List<_RumbleCall> rumbleCalls = [];
  bool disposed = false;

  @override
  Future<bool> hasRumble() async {
    hasRumbleChecks++;
    return supportsRumble;
  }

  @override
  Future<bool> rumble({
    double lowFrequency = 0,
    double highFrequency = 0,
    Duration duration = const Duration(milliseconds: 500),
  }) async {
    if (throwOnRumble) {
      throw StateError('Simulated rumble error');
    }
    rumbleCalls.add(
      _RumbleCall(
        lowFrequency: lowFrequency,
        highFrequency: highFrequency,
        duration: duration,
      ),
    );
    return true;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class _FakeGamepadEventSource implements GamepadEventSource {
  final StreamController<gp.NormalizedGamepadEvent> _events =
      StreamController<gp.NormalizedGamepadEvent>.broadcast(sync: true);
  final StreamController<gp.GamepadConnectionEvent> _connections =
      StreamController<gp.GamepadConnectionEvent>.broadcast(sync: true);
  final List<GamepadRumbleTarget> devices = [];

  @override
  Stream<gp.NormalizedGamepadEvent> get normalizedEvents => _events.stream;

  @override
  Stream<gp.GamepadConnectionEvent> get connectionEvents => _connections.stream;

  @override
  Future<List<GamepadRumbleTarget>> listDevices() async =>
      List<GamepadRumbleTarget>.of(devices);

  void emitButton(
    gp.GamepadButton button,
    bool pressed, {
    String gamepadId = 'pad-1',
  }) {
    _events.add(
      gp.NormalizedGamepadEvent(
        gamepadId: gamepadId,
        timestamp: 0,
        button: button,
        value: pressed ? 1.0 : 0.0,
        rawEvent: gp.GamepadEvent(
          gamepadId: gamepadId,
          timestamp: 0,
          type: gp.KeyType.button,
          key: button.name,
          value: pressed ? 1.0 : 0.0,
        ),
      ),
    );
  }

  void emitAxis(
    gp.GamepadAxis axis,
    double value, {
    String gamepadId = 'pad-1',
  }) {
    _events.add(
      gp.NormalizedGamepadEvent(
        gamepadId: gamepadId,
        timestamp: 0,
        axis: axis,
        value: value,
        rawEvent: gp.GamepadEvent(
          gamepadId: gamepadId,
          timestamp: 0,
          type: gp.KeyType.analog,
          key: axis.name,
          value: value,
        ),
      ),
    );
  }

  void emitConnection(
    gp.GamepadConnectionEventType type, {
    String gamepadId = 'pad-1',
    String name = 'Xbox Wireless Controller',
  }) {
    _connections.add(
      gp.GamepadConnectionEvent(
        gamepadId: gamepadId,
        name: name,
        type: type,
      ),
    );
  }

  Future<void> close() async {
    await _events.close();
    await _connections.close();
  }
}

gp.NormalizedGamepadEvent _btnEvent(
  gp.GamepadButton button,
  bool pressed, {
  String gamepadId = 'pad-1',
}) {
  return gp.NormalizedGamepadEvent(
    gamepadId: gamepadId,
    timestamp: 0,
    button: button,
    value: pressed ? 1.0 : 0.0,
    rawEvent: gp.GamepadEvent(
      gamepadId: gamepadId,
      timestamp: 0,
      type: gp.KeyType.button,
      key: button.name,
      value: pressed ? 1.0 : 0.0,
    ),
  );
}

gp.NormalizedGamepadEvent _axisEvent(
  gp.GamepadAxis axis,
  double value, {
  String gamepadId = 'pad-1',
}) {
  return gp.NormalizedGamepadEvent(
    gamepadId: gamepadId,
    timestamp: 0,
    axis: axis,
    value: value,
    rawEvent: gp.GamepadEvent(
      gamepadId: gamepadId,
      timestamp: 0,
      type: gp.KeyType.analog,
      key: axis.name,
      value: value,
    ),
  );
}

void main() {
  group('DiamondGamepadController — Pitching, Batting, Fielding & Rumble', () {
    test('Pitching: D-Pad/face select pitch, Left Stick aims, A starts & stops MVP Pitch Meter', () async {
      final source = _FakeGamepadEventSource();
      final pad = DiamondGamepadController(source: source);
      final game = DiamondChaosGame(windupDuration: 0.0, autoAdvanceDelay: null);
      await pad.start();
      pad.attachGame(game);

      // D-Pad selects all 4 pitch types.
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadDown, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadDown, false));
      expect(game.selectedPitch, equals(PitchType.curveball));

      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadLeft, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadLeft, false));
      expect(game.selectedPitch, equals(PitchType.slider));

      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadRight, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadRight, false));
      expect(game.selectedPitch, equals(PitchType.changeup));

      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadUp, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.dpadUp, false));
      expect(game.selectedPitch, equals(PitchType.fourSeamFastball));

      // Face button shortcut also selects pitch type (X -> Slider, Y -> 4-Seam).
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.x, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.x, false));
      expect(game.selectedPitch, equals(PitchType.slider));

      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.y, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.y, false));
      expect(game.selectedPitch, equals(PitchType.fourSeamFastball));

      // Left Stick aims pitch target, ignoring tiny drift inside deadzone.
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.leftStickX, 0.05));
      expect(game.pitchTargetX, closeTo(0.0, 1e-6));

      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.leftStickX, 0.8));
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.leftStickY, 0.6));
      expect(game.pitchTargetX, greaterThan(0.7));
      expect(game.pitchTargetZ, greaterThan(game.controller.strikeZone.centerZ));

      // Press 1 of A / Cross starts curved MVP Pitch Meter rising toward max power.
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, false));
      expect(pad.isPitchMeterArmed, isTrue);
      expect(game.controller.phase, equals(AtBatPhase.selectingPitch));
      expect(game.hudState.value.pitchMeterStage, equals(PitchMeterStage.risingPower));

      // Let power climb, then Press 2 locks velocity/break and sends needle back down.
      game.update(0.40);
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, false));
      expect(pad.isPitchMeterArmed, isTrue);
      expect(
        game.hudState.value.pitchMeterStage,
        equals(PitchMeterStage.fallingAccuracy),
      );
      expect(game.hudState.value.pitchMeterLockedPower, greaterThan(0.4));

      // Step needle down toward the green zone, then Press 3 locks accuracy & throws pitch!
      game.update(0.42);
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, false));
      expect(pad.isPitchMeterArmed, isFalse);
      expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));

      await pad.dispose();
      await source.close();
    });

    test('Batting: Left Stick aims reticle, A = Contact, X = Power, Right Stick Down->Up = Load-and-Fire', () async {
      final source = _FakeGamepadEventSource();
      final pad = DiamondGamepadController(source: source);
      final game = DiamondChaosGame(windupDuration: 0.0, autoAdvanceDelay: null);
      await pad.start();
      pad.attachGame(game);

      // 1. Contact Swing via A / Cross with Left Stick directional aim.
      game.startPitch(targetX: 0.0, targetZ: 2.5);
      final flightTime = game.controller.activePitch!.flightTime;
      for (var i = 0; i < (flightTime * 60).round() - 1; i++) {
        game.update(1 / 60);
      }
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.leftStickX, 0.35));
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.leftStickY, 0.25));
      expect(game.controller.reticleX, greaterThan(0.0));
      expect(game.controller.reticleZ, greaterThan(2.5));

      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.a, false));
      expect(game.controller.lastSwing, isNotNull);
      expect(game.controller.lastSwing!.powerSwing, isFalse);

      // 2. Power Swing via X / Square on next pitch.
      game.controller.endPlay();
      game.advanceToNextPitch();
      game.startPitch(targetX: 0.0, targetZ: 2.5);
      for (var i = 0; i < (game.controller.activePitch!.flightTime * 60).round() - 1; i++) {
        game.update(1 / 60);
      }
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.leftStickX, 0.0));
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.leftStickY, 0.0));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.x, true));
      pad.handleNormalizedEvent(_btnEvent(gp.GamepadButton.x, false));
      expect(game.controller.lastSwing, isNotNull);
      expect(game.controller.lastSwing!.powerSwing, isTrue);

      // 3. Right Stick Down -> Up triggers Load-and-Fire swing with load bonus!
      game.controller.endPlay();
      game.advanceToNextPitch();
      game.startPitch(targetX: 0.0, targetZ: 2.5);
      // Pull Right Stick Down midway through pitch flight to coil stride.
      for (var i = 0; i < 10; i++) {
        game.update(1 / 60);
      }
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.rightStickY, -0.85));
      expect(pad.isRightStickLoaded, isTrue);
      expect(game.controller.isLoaded, isTrue);

      // Hold ~0.20s into optimal Load-and-Fire window, then flick Right Stick Up!
      for (var i = 0; i < 12; i++) {
        game.update(1 / 60);
      }
      pad.handleNormalizedEvent(_axisEvent(gp.GamepadAxis.rightStickY, 0.90));
      expect(pad.isRightStickLoaded, isFalse);
      expect(game.controller.lastSwing, isNotNull);
      expect(game.controller.lastSwing!.loadBonus, greaterThan(0.0));

      await pad.dispose();
      await source.close();
    });

    test('Fielding MVP Diamond Layout: Hold & release B (1B), Y (2B), X (3B), A (Home) charges & fires meter', () async {
      final source = _FakeGamepadEventSource();
      final pad = DiamondGamepadController(source: source);
      final game = DiamondChaosGame(windupDuration: 0.0, autoAdvanceDelay: null);
      await pad.start();
      pad.attachGame(game);

      const diamondMap = <gp.GamepadButton, Base>{
        gp.GamepadButton.b: Base.first,
        gp.GamepadButton.y: Base.second,
        gp.GamepadButton.x: Base.third,
        gp.GamepadButton.a: Base.home,
      };

      for (final entry in diamondMap.entries) {
        final button = entry.key;
        final expectedBase = entry.value;

        // Put a bounced grounder straight to SS so fielding enters chargingThrow.
        game.startPitch(targetX: 0.0, targetZ: 2.5);
        for (var i = 0; i < (game.controller.activePitch!.flightTime * 60).round() - 1; i++) {
          game.update(1 / 60);
        }
        game.moveReticleWorld(0.0, 2.5);
        game.triggerSwing(powerSwing: false, aimX: -0.2, aimZ: -0.8);
        game.controller.ball.launch(
          position: const Vec3(-28.0, 108.0, 0.3),
          velocity: const Vec3(0.0, 22.0, -18.0),
        );
        for (var i = 0; i < 120 && game.fieldingController.phase == FieldingPhase.trackingBall; i++) {
          game.update(1 / 60);
        }
        expect(
          game.fieldingController.phase,
          equals(FieldingPhase.chargingThrow),
          reason: 'Expected chargingThrow before testing $button -> $expectedBase',
        );

        // Press & hold diamond face button -> selects base & charges throw meter!
        pad.handleNormalizedEvent(_btnEvent(button, true));
        expect(game.fieldingController.targetThrowBase, equals(expectedBase));
        expect(game.fieldingController.isChargingThrow, isTrue);

        // Charge meter into the green zone (~0.62).
        for (var i = 0; i < 24; i++) {
          game.update(1 / 60);
        }
        expect(game.fieldingController.throwMeterValue, greaterThan(0.3));

        // Release diamond face button -> fires throw to expectedBase!
        pad.handleNormalizedEvent(_btnEvent(button, false));
        expect(game.fieldingController.isChargingThrow, isFalse);
        expect(
          game.fieldingController.phase,
          anyOf(equals(FieldingPhase.throwInFlight), equals(FieldingPhase.playResolved)),
        );
        expect(game.fieldingController.lastThrowTargetBase, equals(expectedBase));

        // Reset play for next base check.
        game.fieldingController.reset();
        game.controller.endPlay();
        game.advanceToNextPitch();
      }

      await pad.dispose();
      await source.close();
    });

    test('Rumble is guarded by hasRumble(), scales Home Runs stronger than solid contact, and swallows errors', () async {
      final source = _FakeGamepadEventSource();
      final supportedPad = _FakeRumbleDevice(
        id: 'pad-rumble',
        name: 'DualSense Wireless',
        supportsRumble: true,
      );
      final unsupportedPad = _FakeRumbleDevice(
        id: 'pad-no-rumble',
        name: 'Retro USB Pad',
        supportsRumble: false,
      );
      source.devices.addAll([supportedPad, unsupportedPad]);

      final pad = DiamondGamepadController(source: source);
      await pad.start();
      expect(pad.isConnected, isTrue);

      final contactOk = await pad.rumbleSolidContact(exitVelocityMph: 94.0);
      expect(contactOk, isTrue);
      expect(supportedPad.hasRumbleChecks, equals(1));
      expect(unsupportedPad.hasRumbleChecks, equals(1));
      expect(supportedPad.rumbleCalls, hasLength(1));
      expect(unsupportedPad.rumbleCalls, isEmpty);

      final hrOk = await pad.rumbleHomeRun();
      expect(hrOk, isTrue);
      expect(supportedPad.rumbleCalls, hasLength(2));
      expect(unsupportedPad.rumbleCalls, isEmpty);

      final contactRumble = supportedPad.rumbleCalls[0];
      final hrRumble = supportedPad.rumbleCalls[1];
      expect(hrRumble.lowFrequency, greaterThan(contactRumble.lowFrequency));
      expect(hrRumble.duration, greaterThan(contactRumble.duration));

      // Throwing rumble device never crashes.
      supportedPad.throwOnRumble = true;
      expect(await pad.rumbleHomeRun(), isFalse);

      await pad.dispose();
      await source.close();
    });
  });

  group('Gamepad Menu Navigation, HUD Connected Badge & Live Rumble Integration', () {
    testWidgets(
      'PreGameScreen D-Pad/Stick navigates teams & ballparks, A launches Play, HUD shows controller badge & rumbles on HR',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final source = _FakeGamepadEventSource();
        final device = _FakeRumbleDevice(
          id: 'pad-1',
          name: 'Xbox Series X Controller',
          supportsRumble: true,
        );
        source.devices.add(device);

        final pad = DiamondGamepadController(source: source);
        addTearDown(() async {
          await pad.dispose();
          await source.close();
        });
        DiamondChaosGame? launchedGame;

        await tester.pumpWidget(
          DiamondChaosApp(
            gamepadController: pad,
            gameFactory: (away, home, ballpark) {
              final gc = GameController(awayTeam: away, homeTeam: home);
              launchedGame = DiamondChaosGame(
                ballparkConfig: ballpark,
                gameController: gc,
                windupDuration: 0.0,
                autoAdvanceDelay: null,
              );
              return launchedGame!;
            },
          ),
        );
        await tester.pump();
        await tester.pump();

        // Controller connected badge appears on PreGameScreen!
        expect(find.byKey(const Key('pre_game_gamepad_badge')), findsOneWidget);
        expect(find.text('MTR @ BLZ'), findsOneWidget);
        expect(find.text('METRO CLASSIC PARK'), findsOneWidget);

        // D-Pad Right cycles Away Team (MTR -> BLZ).
        source.emitButton(gp.GamepadButton.dpadRight, true);
        source.emitButton(gp.GamepadButton.dpadRight, false);
        await tester.pump();
        expect(find.text('BLZ @ BLZ'), findsOneWidget);

        // Left Stick Down moves focus to Ballpark, Left Stick Right switches to FOUNDRY WALL PARK!
        source.emitAxis(gp.GamepadAxis.leftStickY, -0.85);
        source.emitAxis(gp.GamepadAxis.leftStickY, 0.0);
        await tester.pump();
        expect(find.text('PAD • PARK'), findsOneWidget);

        source.emitAxis(gp.GamepadAxis.leftStickX, 0.85);
        source.emitAxis(gp.GamepadAxis.leftStickX, 0.0);
        await tester.pump();
        expect(find.text('FOUNDRY WALL PARK'), findsOneWidget);

        // D-Pad Down moves focus to Home Team, D-Pad Right cycles Home Team (BLZ -> SMT).
        source.emitButton(gp.GamepadButton.dpadDown, true);
        source.emitButton(gp.GamepadButton.dpadDown, false);
        await tester.pump();
        expect(find.text('PAD • HOME'), findsOneWidget);

        source.emitButton(gp.GamepadButton.dpadRight, true);
        source.emitButton(gp.GamepadButton.dpadRight, false);
        await tester.pump();
        expect(find.text('BLZ @ SMT'), findsOneWidget);

        // Press A / Cross -> launches live GameScreen!
        source.emitButton(gp.GamepadButton.a, true);
        source.emitButton(gp.GamepadButton.a, false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(launchedGame, isNotNull);
        expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
        // Controller-connected badge is visible in the live gameplay HUD!
        expect(find.byKey(const Key('gamepad_connected_badge')), findsOneWidget);
        expect(find.text('PAD READY'), findsOneWidget);

        // Solid bat contact + Home Run triggers dual-motor rumble on the connected controller!
        final game = launchedGame!;
        game.startPitch(targetX: 0.0, targetZ: 2.5);
        for (var i = 0; i < (game.controller.activePitch!.flightTime * 60).round() - 1; i++) {
          game.update(1 / 60);
        }
        game.moveReticleWorld(0.0, 2.5);
        game.triggerSwing(powerSwing: true, aimX: 0.0, aimZ: 0.8);

        // Launch guaranteed moonshot Home Run.
        game.controller.ball.launch(
          position: const Vec3(0.0, 2.0, 3.0),
          velocity: const Vec3(0.0, 148.0, 84.0),
        );
        for (var i = 0; i < 320 && game.controller.phase == AtBatPhase.ballInPlay; i++) {
          game.update(1 / 60);
        }
        await tester.pump();

        expect(game.isHomeRun, isTrue);
        expect(device.rumbleCalls.length, greaterThanOrEqualTo(2));
        expect(device.rumbleCalls.last.lowFrequency, greaterThanOrEqualTo(0.85));

        // Disconnecting controller hides the HUD badge cleanly!
        source.devices.clear();
        source.emitConnection(
          gp.GamepadConnectionEventType.disconnected,
          gamepadId: 'pad-1',
        );
        await tester.pump();
        expect(find.byKey(const Key('gamepad_connected_badge')), findsNothing);

        // Unmount app cleanly before addTearDown disposes pad & closes streams.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}

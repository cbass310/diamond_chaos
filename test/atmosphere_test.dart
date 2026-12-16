import 'dart:io';

import 'package:diamond_chaos/audio/sound_engine.dart';
import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/commentary_engine.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:diamond_chaos/ui/scorebug_overlay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordedTone {
  const _RecordedTone({
    required this.frequencyHz,
    required this.durationSec,
    required this.gain,
    required this.waveform,
    required this.delaySec,
    required this.endFrequencyHz,
  });

  final double frequencyHz;
  final double durationSec;
  final double gain;
  final SynthWaveform waveform;
  final double delaySec;
  final double? endFrequencyHz;
}

class _RecordedNoise {
  const _RecordedNoise({
    required this.durationSec,
    required this.gain,
    required this.filterFreqHz,
    required this.filterQ,
    required this.delaySec,
  });

  final double durationSec;
  final double gain;
  final double filterFreqHz;
  final double filterQ;
  final double delaySec;
}

class _RecordingSoundBackend implements SoundBackend {
  final List<_RecordedTone> tones = [];
  final List<_RecordedNoise> noises = [];
  bool disposed = false;

  void clear() {
    tones.clear();
    noises.clear();
  }

  @override
  void playTone({
    required double frequencyHz,
    required double durationSec,
    double gain = 0.25,
    SynthWaveform waveform = SynthWaveform.triangle,
    double delaySec = 0.0,
    double? endFrequencyHz,
  }) {
    tones.add(
      _RecordedTone(
        frequencyHz: frequencyHz,
        durationSec: durationSec,
        gain: gain,
        waveform: waveform,
        delaySec: delaySec,
        endFrequencyHz: endFrequencyHz,
      ),
    );
  }

  @override
  void playNoiseBurst({
    required double durationSec,
    double gain = 0.3,
    double filterFreqHz = 1200.0,
    double filterQ = 1.0,
    double delaySec = 0.0,
  }) {
    noises.add(
      _RecordedNoise(
        durationSec: durationSec,
        gain: gain,
        filterFreqHz: filterFreqHz,
        filterQ: filterQ,
        delaySec: delaySec,
      ),
    );
  }

  @override
  void dispose() {
    disposed = true;
  }
}

class _ThrowingSoundBackend implements SoundBackend {
  @override
  void playTone({
    required double frequencyHz,
    required double durationSec,
    double gain = 0.25,
    SynthWaveform waveform = SynthWaveform.triangle,
    double delaySec = 0.0,
    double? endFrequencyHz,
  }) {
    throw StateError('Simulated Web Audio tone failure');
  }

  @override
  void playNoiseBurst({
    required double durationSec,
    double gain = 0.3,
    double filterFreqHz = 1200.0,
    double filterQ = 1.0,
    double delaySec = 0.0,
  }) {
    throw StateError('Simulated Web Audio noise failure');
  }

  @override
  void dispose() {
    throw StateError('Simulated Web Audio dispose failure');
  }
}

class _SpySoundEngine implements SoundEngine {
  bool _muted = false;
  final List<double> batCracks = [];
  int glovePops = 0;
  final List<bool> umpireStingers = [];
  int crowdRoars = 0;
  int organRiffs = 0;
  bool disposed = false;

  @override
  bool get isMuted => _muted;

  @override
  void setMuted(bool muted) => _muted = muted;

  @override
  void toggleMute() => _muted = !_muted;

  @override
  void playBatCrack({double exitVelocityMph = 90.0}) {
    if (!_muted) {
      batCracks.add(exitVelocityMph);
    }
  }

  @override
  void playGlovePop() {
    if (!_muted) {
      glovePops++;
    }
  }

  @override
  void playUmpireStinger({bool isStrikeout = false}) {
    if (!_muted) {
      umpireStingers.add(isStrikeout);
    }
  }

  @override
  void playCrowdRoar({double durationSec = 1.6}) {
    if (!_muted) {
      crowdRoars++;
    }
  }

  @override
  void playOrganRiff() {
    if (!_muted) {
      organRiffs++;
    }
  }

  @override
  void dispose() {
    disposed = true;
  }
}

String _invokeCommentary(CommentaryEngine engine, CommentaryEvent event) {
  return switch (event) {
    CommentaryEvent.strikeout => engine.callStrikeout(
      batterName: 'Slugger Joe',
      pitcherName: 'Ace Vance',
      pitchName: 'Slider',
    ),
    CommentaryEvent.barrelHit => engine.callBarrelHit(
      batterName: 'Slugger Joe',
      exitVelocityMph: 106.4,
      hitLabel: 'double',
    ),
    CommentaryEvent.overthrow => engine.callOverthrow(
      targetBaseLabel: '1B',
      fielderLabel: 'SS',
    ),
    CommentaryEvent.pitchingFatigue => engine.callPitchingFatigue(
      pitcherName: 'Ace Vance',
      pitchCount: 78,
      staminaRemaining: 32.0,
    ),
    CommentaryEvent.moonshotHomeRun => engine.callMoonshotHomeRun(
      batterName: 'Slugger Joe',
      distanceFt: 448.0,
      exitVelocityMph: 112.5,
      launchAngleDeg: 29.4,
    ),
    CommentaryEvent.inningTransition => engine.callInningTransition(
      inning: 4,
      isTop: false,
      battingTeamName: 'Metro Bombers',
    ),
    CommentaryEvent.foulBall => engine.callFoulBall(batterName: 'Slugger Joe'),
    CommentaryEvent.outInPlay => engine.callOutInPlay(
      fielderLabel: 'CF',
      targetBaseLabel: '1B',
    ),
    CommentaryEvent.walk => engine.callWalk(batterName: 'Slugger Joe'),
  };
}

void main() {
  group('Pure-Dart isolation for CommentaryEngine', () {
    test('lib/sim/commentary_engine.dart has zero Flutter/Flame/dart:ui imports', () {
      final source = File('lib/sim/commentary_engine.dart').readAsStringSync();
      expect(source.contains('package:flutter/'), isFalse);
      expect(source.contains('package:flame/'), isFalse);
      expect(source.contains('dart:ui'), isFalse);
    });
  });

  group('CommentaryEngine variety & non-repetition', () {
    test('exhausts full unique pool before repeating for every event category', () {
      final engine = CommentaryEngine(seed: 2026);
      final placeholderPattern = RegExp(r'\{[a-zA-Z0-9_]+\}');

      for (final event in CommentaryEvent.values) {
        final poolSize = engine.poolSizeFor(event);
        expect(poolSize, greaterThanOrEqualTo(6), reason: 'Pool too small for $event');

        final firstCycle = <String>[];
        for (var i = 0; i < poolSize; i++) {
          final line = _invokeCommentary(engine, event);
          expect(line.trim(), isNotEmpty);
          expect(
            placeholderPattern.hasMatch(line),
            isFalse,
            reason: 'Unreplaced placeholder in $event: $line',
          );
          firstCycle.add(line);
        }

        // Every draw in a full shuffle-bag cycle must be unique.
        expect(
          firstCycle.toSet().length,
          equals(poolSize),
          reason: 'Duplicate line inside single pool cycle for $event',
        );

        // Drawing 2 more full cycles must never repeat back-to-back across reshuffles.
        var previous = firstCycle.last;
        for (var i = 0; i < poolSize * 2; i++) {
          final next = _invokeCommentary(engine, event);
          expect(
            next,
            isNot(equals(previous)),
            reason: 'Back-to-back repeat detected for $event',
          );
          previous = next;
        }
      }
    });

    test('interpolates dynamic batter, pitcher, velocity, and distance values', () {
      final engine = CommentaryEngine(seed: 42);
      final hrLines = [
        for (var i = 0; i < engine.poolSizeFor(CommentaryEvent.moonshotHomeRun); i++)
          engine.callMoonshotHomeRun(
            batterName: 'Rocket Ray',
            distanceFt: 455.0,
            exitVelocityMph: 113.2,
            launchAngleDeg: 31.0,
          ),
      ];
      expect(hrLines.every((l) => l.contains('Rocket Ray')), isTrue);
      expect(hrLines.every((l) => l.contains('455')), isTrue);
      expect(hrLines.any((l) => l.contains('113.2')), isTrue);

      final fatigueLines = [
        for (var i = 0; i < engine.poolSizeFor(CommentaryEvent.pitchingFatigue); i++)
          engine.callPitchingFatigue(
            pitcherName: 'Lefty Lou',
            pitchCount: 91,
            staminaRemaining: 14.0,
          ),
      ];
      expect(fatigueLines.every((l) => l.contains('Lefty Lou')), isTrue);
      expect(fatigueLines.any((l) => l.contains('91')), isTrue);
      expect(fatigueLines.any((l) => l.contains('14%')), isTrue);
    });
  });

  group('RetroSoundEngine synthesis, scaling, mute & safety', () {
    test('playBatCrack scales punch with exit velocity and adds 100+ MPH ping', () {
      final backend = _RecordingSoundBackend();
      final engine = RetroSoundEngine(backend: backend);

      engine.playBatCrack(exitVelocityMph: 65.0);
      expect(backend.noises, hasLength(1));
      expect(backend.tones, hasLength(1));
      final softNoise = backend.noises.single;
      final softTone = backend.tones.single;

      backend.clear();
      engine.playBatCrack(exitVelocityMph: 112.0);
      expect(backend.noises, hasLength(1));
      expect(backend.tones, hasLength(2)); // Wood body + 100+ MPH harmonic ping
      final hardNoise = backend.noises.single;
      final hardTone = backend.tones.first;

      expect(hardNoise.gain, greaterThan(softNoise.gain));
      expect(hardNoise.filterFreqHz, greaterThan(softNoise.filterFreqHz));
      expect(hardTone.frequencyHz, greaterThan(softTone.frequencyHz));
      expect(hardTone.gain, greaterThan(softTone.gain));
    });

    test('triggers glove pop, umpire stingers, crowd roar, and organ riff', () {
      final backend = _RecordingSoundBackend();
      final engine = RetroSoundEngine(backend: backend);

      engine.playGlovePop();
      expect(backend.tones, hasLength(1));
      expect(backend.noises, hasLength(1));

      backend.clear();
      engine.playUmpireStinger(isStrikeout: false);
      expect(backend.tones, hasLength(2));

      backend.clear();
      engine.playUmpireStinger(isStrikeout: true);
      expect(backend.tones, hasLength(3));

      backend.clear();
      engine.playCrowdRoar();
      expect(backend.noises, hasLength(2));
      expect(backend.tones, hasLength(3)); // 3-note stadium horn chord

      backend.clear();
      engine.playOrganRiff();
      expect(backend.tones, hasLength(12)); // 6 notes x (fundamental + octave)

      engine.dispose();
      expect(backend.disposed, isTrue);
    });

    test('mute toggle blocks all backend triggers and unmuting restores them', () {
      final backend = _RecordingSoundBackend();
      final engine = RetroSoundEngine(backend: backend);

      expect(engine.isMuted, isFalse);
      engine.toggleMute();
      expect(engine.isMuted, isTrue);

      engine.playBatCrack(exitVelocityMph: 108.0);
      engine.playGlovePop();
      engine.playUmpireStinger(isStrikeout: true);
      engine.playCrowdRoar();
      engine.playOrganRiff();

      expect(backend.tones, isEmpty);
      expect(backend.noises, isEmpty);

      engine.setMuted(false);
      expect(engine.isMuted, isFalse);
      engine.playGlovePop();
      expect(backend.tones, hasLength(1));
      expect(backend.noises, hasLength(1));
    });

    test('defensively swallows backend exceptions without crashing', () {
      final engine = RetroSoundEngine(backend: _ThrowingSoundBackend());

      expect(() => engine.playBatCrack(exitVelocityMph: 105.0), returnsNormally);
      expect(engine.playGlovePop, returnsNormally);
      expect(() => engine.playUmpireStinger(isStrikeout: true), returnsNormally);
      expect(engine.playCrowdRoar, returnsNormally);
      expect(engine.playOrganRiff, returnsNormally);
      expect(engine.dispose, returnsNormally);
    });
  });

  group('DiamondChaosGame atmosphere hooks & ScorebugOverlay ticker', () {
    test('3rd-out strikeout triggers umpire stinger, organ riff, and inning transition ticker', () {
      final spyAudio = _SpySoundEngine();
      final game = DiamondChaosGame(
        soundEngine: spyAudio,
        commentaryEngine: CommentaryEngine(seed: 7),
        windupDuration: 0.0,
        autoAdvanceDelay: null,
      );

      // Record 3 strikeouts via taken called strikes right down the middle.
      for (var outIdx = 0; outIdx < 3; outIdx++) {
        for (var s = 0; s < 3; s++) {
          game.startPitch(targetX: 0.0, targetZ: game.controller.strikeZone.centerZ);
          for (var step = 0; step < 60 && game.controller.phase == AtBatPhase.pitchInFlight; step++) {
            game.update(1 / 60);
          }
          if (game.controller.phase == AtBatPhase.deadBall) {
            game.advanceToNextPitch();
          }
        }
      }

      expect(spyAudio.glovePops, greaterThanOrEqualTo(9));
      expect(spyAudio.umpireStingers.where((isK) => isK).length, equals(3));
      expect(spyAudio.organRiffs, equals(1));
      expect(game.inning, equals(1));
      expect(game.halfInning, equals(HalfInning.bottom));
      expect(game.broadcastTicker, contains('bottom'));
    });

    test('Home Run triggers crowd roar and moonshot commentary', () {
      final spyAudio = _SpySoundEngine();
      final game = DiamondChaosGame(
        soundEngine: spyAudio,
        commentaryEngine: CommentaryEngine(seed: 99),
        windupDuration: 0.0,
        autoAdvanceDelay: null,
        homeRunDerbyMode: true,
      );

      game.startPitch(targetX: 0.0, targetZ: 2.5);
      // Advance pitch to plate arrival window.
      final flightTime = game.controller.activePitch!.flightTime;
      final steps = (flightTime * 60).round();
      for (var i = 0; i < steps - 1; i++) {
        game.update(1 / 60);
      }
      game.moveReticleWorld(0.0, 2.5);
      game.triggerSwing(powerSwing: true, aimX: 0.0, aimZ: 0.8);
      expect(spyAudio.batCracks, hasLength(1));

      // Launch a guaranteed moonshot trajectory to verify HR audio & commentary wiring.
      game.controller.ball.launch(
        position: const Vec3(0.0, 2.0, 3.0),
        velocity: const Vec3(0.0, 145.0, 82.0),
      );
      for (var i = 0; i < 300 && game.controller.phase == AtBatPhase.ballInPlay; i++) {
        game.update(1 / 60);
      }

      expect(game.isHomeRun, isTrue);
      expect(spyAudio.crowdRoars, equals(1));
      expect(game.broadcastTicker, contains(game.gameController.currentBatter.name));
    });

    test('wild overthrow triggers umpire stinger and overthrow commentary', () {
      final spyAudio = _SpySoundEngine();
      final game = DiamondChaosGame(
        soundEngine: spyAudio,
        commentaryEngine: CommentaryEngine(seed: 11),
        windupDuration: 0.0,
        autoAdvanceDelay: null,
      );

      // Put a ground ball into play straight to 3B/SS and fire a red-zone overthrow.
      game.startPitch(targetX: 0.0, targetZ: 2.5);
      final flightTime = game.controller.activePitch!.flightTime;
      for (var i = 0; i < (flightTime * 60).round() - 1; i++) {
        game.update(1 / 60);
      }
      game.moveReticleWorld(0.0, 2.5);
      game.triggerSwing(powerSwing: false, aimX: -0.3, aimZ: -0.9);

      // Launch a sharp grounder toward SS that bounces immediately so SS scoops it (not a fly out).
      game.controller.ball.launch(
        position: const Vec3(-28.0, 108.0, 0.3),
        velocity: const Vec3(0.0, 22.0, -18.0),
      );
      for (var i = 0; i < 120 && game.fieldingController.phase == FieldingPhase.trackingBall; i++) {
        game.update(1 / 60);
      }
      expect(game.fieldingController.phase, equals(FieldingPhase.chargingThrow));

      game.beginFieldingThrowCharge(targetBase: Base.first);
      final quality = game.releaseFieldingThrow(overrideMeterValue: 0.96);
      expect(quality, equals(ThrowQuality.overthrow));

      for (var i = 0; i < 180 && game.controller.phase == AtBatPhase.ballInPlay; i++) {
        game.update(1 / 60);
      }

      expect(game.fieldingController.outcome, equals(FieldingOutcome.overthrowError));
      expect(spyAudio.umpireStingers, isNotEmpty);
      expect(game.broadcastTicker, contains('1B'));
    });

    test('pitcher fatigue milestone updates Broadcast Ticker with fatigue call', () {
      final spyAudio = _SpySoundEngine();
      final game = DiamondChaosGame(
        soundEngine: spyAudio,
        commentaryEngine: CommentaryEngine(seed: 19),
        windupDuration: 0.0,
        autoAdvanceDelay: null,
      );

      // Drain pitcher stamina down past 60% via GameController, then release a pitch.
      while (game.gameController.activePitcherFatigue.staminaRemaining > 60.5) {
        game.gameController.recordPitchThrown();
      }
      final beforeTicker = game.broadcastTicker;
      game.startPitch(targetX: 0.0, targetZ: 2.5);

      expect(game.broadcastTicker, isNot(equals(beforeTicker)));
      expect(
        game.broadcastTicker,
        contains(game.gameController.currentPitcher.name),
      );
    });

    testWidgets('ScorebugOverlay renders Broadcast Ticker and mute toggle without overflow', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final spyAudio = _SpySoundEngine();
      final game = DiamondChaosGame(
        soundEngine: spyAudio,
        commentaryEngine: CommentaryEngine(seed: 5),
        windupDuration: 0.0,
        autoAdvanceDelay: null,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScorebugOverlay(game: game),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('broadcast_ticker')), findsOneWidget);
      expect(find.byKey(const Key('audio_mute_toggle')), findsOneWidget);
      expect(find.textContaining('Play ball!'), findsOneWidget);
      expect(find.byIcon(Icons.volume_up), findsOneWidget);
      expect(game.isMuted, isFalse);

      // Tap mute toggle button and verify state + icon update.
      await tester.tap(find.byKey(const Key('audio_mute_toggle')));
      await tester.pump();
      expect(game.isMuted, isTrue);
      expect(find.byIcon(Icons.volume_off), findsOneWidget);

      // Tap again to unmute.
      await tester.tap(find.byKey(const Key('audio_mute_toggle')));
      await tester.pump();
      expect(game.isMuted, isFalse);
      expect(find.byIcon(Icons.volume_up), findsOneWidget);
    });
  });
}

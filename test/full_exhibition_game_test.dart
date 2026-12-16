import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/main.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_presets.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Drives a single taken pitch down the heart of the zone (called strike) or
/// outside the zone (called ball) through [DiamondChaosGame].
void _throwTakenPitch(DiamondChaosGame game, {required bool isStrike}) {
  final zone = game.controller.strikeZone;
  final targetX = isStrike ? 0.0 : zone.halfWidth + 0.65;
  final targetZ = zone.centerZ;
  game.startPitch(targetX: targetX, targetZ: targetZ);
  for (var i = 0; i < 80 && game.controller.phase == AtBatPhase.pitchInFlight; i++) {
    game.update(1 / 60);
  }
  if (!game.isGameOver && game.controller.phase == AtBatPhase.deadBall) {
    game.advanceToNextPitch();
  }
}

/// Throws 3 called strikes to record one strikeout out in live gameplay.
void _recordStrikeout(DiamondChaosGame game) {
  for (var s = 0; s < 3 && !game.isGameOver; s++) {
    _throwTakenPitch(game, isStrike: true);
  }
}

/// Throws 4 called balls to draw a live 4-ball walk.
void _recordWalk(DiamondChaosGame game) {
  for (var b = 0; b < 4 && !game.isGameOver; b++) {
    _throwTakenPitch(game, isStrike: false);
  }
}

/// Pitches, swings on time, and launches a clean moonshot Home Run over CF.
void _hitMoonshotHomeRun(DiamondChaosGame game) {
  final zone = game.controller.strikeZone;
  game.startPitch(targetX: 0.0, targetZ: zone.centerZ);
  final flightTime = game.controller.activePitch!.flightTime;
  final steps = (flightTime * 60).round();
  for (var i = 0; i < steps - 1; i++) {
    game.update(1 / 60);
  }
  game.moveReticleWorld(0.0, zone.centerZ);
  game.triggerSwing(powerSwing: true, aimX: 0.0, aimZ: 0.8);

  // Ensure a guaranteed deep home-run arc over center field regardless of pitch jitter.
  game.controller.ball.launch(
    position: const Vec3(0.0, 2.0, 3.0),
    velocity: const Vec3(0.0, 148.0, 84.0),
  );
  for (var i = 0; i < 320 && game.controller.phase == AtBatPhase.ballInPlay; i++) {
    game.update(1 / 60);
  }
  if (!game.isGameOver && game.controller.phase == AtBatPhase.deadBall) {
    game.advanceToNextPitch();
  }
}

void main() {
  group('Phase 2 Exhibition Flow & Full 9-Inning Integration Tests', () {
    testWidgets(
      'full 9-inning game from Pre-Game Matchup -> first pitch -> final out -> Post-Game Box Score -> Rematch',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final createdGames = <DiamondChaosGame>[];

        await tester.pumpWidget(
          DiamondChaosApp(
            gameFactory: (away, home, ballpark) {
              final gc = GameController(awayTeam: away, homeTeam: home);
              final live = DiamondChaosGame(
                ballparkConfig: ballpark,
                gameController: gc,
                controller: AtBatController(
                  batterHandedness: gc.currentBatter.bats,
                  batterVision: gc.currentBatter.vision,
                ),
                windupDuration: 0.0,
                autoAdvanceDelay: null,
              );
              createdGames.add(live);
              return live;
            },
          ),
        );
        await tester.pump();

        // 1. Pre-Game Matchup Screen: switch ballpark to Foundry Wall Park & launch!
        expect(find.byKey(const Key('ballpark_preview_card')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ballpark_next_btn')));
        await tester.pump();
        expect(find.text('FOUNDRY WALL PARK'), findsOneWidget);

        await tester.tap(find.byKey(const Key('play_game_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(createdGames, hasLength(1));
        final game = createdGames.single;
        expect(game.ballparkConfig.name, equals(BallparkPresets.foundryWallPark.name));

        // 2. Verify expanded ScorebugOverlay shows live Inning, Away/Home score, Outs & Base Diamond.
        expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
        expect(find.byKey(const Key('scorebug_inning')), findsOneWidget);
        expect(find.text('▲ TOP 1'), findsOneWidget);
        expect(find.byKey(const Key('scorebug_away_row')), findsOneWidget);
        expect(find.byKey(const Key('scorebug_home_row')), findsOneWidget);
        expect(find.byKey(const Key('base_runner_diamond')), findsOneWidget);
        expect(find.byKey(const Key('diamond_base_1b')), findsOneWidget);
        expect(find.byKey(const Key('diamond_base_2b')), findsOneWidget);
        expect(find.byKey(const Key('diamond_base_3b')), findsOneWidget);
        expect(
          (tester.widget(find.byKey(const Key('scorebug_away_score'))) as Text).data,
          equals('0'),
        );
        expect(
          (tester.widget(find.byKey(const Key('scorebug_home_score'))) as Text).data,
          equals('0'),
        );

        // 3. Top of 1st: Walk (runner reaches 1B -> diamond updates), then 2-run HR!
        _recordWalk(game);
        await tester.pump();
        expect(game.baserunning.hasRunnerOnFirst, isTrue);
        expect(game.hudState.value.runnerOnFirst, isTrue);

        _hitMoonshotHomeRun(game);
        await tester.pump();
        expect(game.awayScore, equals(2));
        expect(game.homeScore, equals(0));
        expect(game.baserunning.hasRunnerOnFirst, isFalse);
        expect(
          (tester.widget(find.byKey(const Key('scorebug_away_score'))) as Text).data,
          equals('2'),
        );

        // Record 3 outs in Top 1 -> transitions to Bottom of 1st!
        _recordStrikeout(game);
        await tester.pump();
        expect(
          (tester.widget(find.byKey(const Key('count_O'))) as Text).data,
          equals('1'),
        );
        _recordStrikeout(game);
        _recordStrikeout(game);
        await tester.pump();

        expect(game.inning, equals(1));
        expect(game.halfInning, equals(HalfInning.bottom));
        expect(game.outs, equals(0));
        expect(find.text('▼ BOT 1'), findsOneWidget);

        // 4. Play all remaining half-innings from Bottom 1 through final out of Bottom 9!
        //    In Bottom of 3rd, Home blasts a solo HR so final score is Away 2 - Home 1.
        var homeHrHit = false;
        var safetyHalfInnings = 0;
        while (!game.isGameOver && safetyHalfInnings < 30) {
          safetyHalfInnings++;
          if (!homeHrHit &&
              game.inning == 3 &&
              game.halfInning == HalfInning.bottom) {
            _hitMoonshotHomeRun(game);
            homeHrHit = true;
            await tester.pump();
            expect(game.homeScore, equals(1));
            expect(
              (tester.widget(find.byKey(const Key('scorebug_home_score'))) as Text)
                  .data,
              equals('1'),
            );
          }

          final startInning = game.inning;
          final startHalf = game.halfInning;
          while (!game.isGameOver &&
              game.inning == startInning &&
              game.halfInning == startHalf) {
            _recordStrikeout(game);
          }
        }

        // Verify complete 9-inning finish: Away 2, Home 1, 9 innings played!
        expect(game.isGameOver, isTrue);
        expect(game.gameController.inning, equals(9));
        expect(game.gameController.halfInning, equals(HalfInning.bottom));
        expect(game.gameController.awayScore, equals(2));
        expect(game.gameController.homeScore, equals(1));
        expect(game.gameController.winner, equals(TeamSide.away));
        expect(game.gameController.awayInningRuns, hasLength(9));
        expect(game.gameController.homeInningRuns, hasLength(9));

        // 5. Pump frame so GameScreen automatically transitions to PostGameScreen!
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byKey(const Key('post_game_screen')), findsOneWidget);
        expect(find.byKey(const Key('final_score_pill')), findsOneWidget);
        expect(find.byKey(const Key('post_game_linescore')), findsOneWidget);
        expect(find.byKey(const Key('game_mvp_card')), findsOneWidget);
        expect(find.byKey(const Key('post_game_box_score')), findsOneWidget);
        expect(find.text('MTR 2  -  1 BLZ'), findsOneWidget);

        // 6. Tap REMATCH -> launches a fresh 9-inning game with score reset to 0-0!
        await tester.tap(find.byKey(const Key('rematch_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(createdGames, hasLength(2));
        final rematchGame = createdGames.last;
        expect(rematchGame.isGameOver, isFalse);
        expect(rematchGame.inning, equals(1));
        expect(rematchGame.halfInning, equals(HalfInning.top));
        expect(rematchGame.awayScore, equals(0));
        expect(rematchGame.homeScore, equals(0));
        expect(
          rematchGame.ballparkConfig.name,
          equals(BallparkPresets.foundryWallPark.name),
        );
        expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
        expect(find.text('▲ TOP 1'), findsOneWidget);
      },
    );

    testWidgets(
      'bottom-of-9th walk-off Home Run ends game immediately and opens Post-Game with WALK-OFF badge',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final gc = GameController(
          awayTeam: PresetTeams.metroBombers,
          homeTeam: PresetTeams.bayCityBlaze,
        );
        // Fast-forward tied 0-0 to Bottom of the 9th!
        for (var half = 0; half < 17; half++) {
          for (var o = 0; o < 3; o++) {
            gc.recordStrikeout();
          }
        }
        expect(gc.inning, equals(9));
        expect(gc.halfInning, equals(HalfInning.bottom));

        final game = DiamondChaosGame(
          ballparkConfig: BallparkPresets.harborPorchPark,
          gameController: gc,
          windupDuration: 0.0,
          autoAdvanceDelay: null,
        );

        await tester.pumpWidget(DiamondChaosApp(game: game));
        await tester.pump();
        expect(find.text('▼ BOT 9'), findsOneWidget);

        // Home blasts a walk-off solo Home Run!
        _hitMoonshotHomeRun(game);
        expect(game.isGameOver, isTrue);
        expect(game.gameController.isWalkOff, isTrue);
        expect(game.gameController.winner, equals(TeamSide.home));
        expect(game.homeScore, equals(1));

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byKey(const Key('post_game_screen')), findsOneWidget);
        expect(find.textContaining('WALK-OFF!'), findsOneWidget);
      },
    );
  });
}

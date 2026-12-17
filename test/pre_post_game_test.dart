import 'dart:io';
import 'dart:math' as math;

import 'package:diamond_chaos/sim/ballpark_presets.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:diamond_chaos/ui/pre_game_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('BallparkPresets pure-Dart & stadium identity checks', () {
    test('ballpark_presets.dart has zero Flutter, Flame, or dart:ui imports', () {
      final file = File('lib/sim/ballpark_presets.dart');
      expect(file.existsSync(), isTrue);
      final content = file.readAsStringSync();
      expect(content, isNot(contains('package:flutter')));
      expect(content, isNot(contains('package:flame')));
      expect(content, isNot(contains('dart:ui')));
    });

    test('defines 4 distinct stadiums covering all mow patterns, skyline themes, tall left wall, and short porch', () {
      expect(BallparkPresets.all, hasLength(4));
      expect(
        BallparkPresets.all.map((p) => p.name).toSet(),
        hasLength(4),
      );
      expect(
        BallparkPresets.all.map((p) => p.mowPattern).toSet(),
        equals(MowPattern.values.toSet()),
      );
      expect(
        BallparkPresets.all.map((p) => p.skylineTheme).toSet(),
        equals(SkylineTheme.values.toSet()),
      );

      // Tall-left-wall park (Foundry Wall Park): 315 ft to LF at z=22 hits the 34-ft wall (not HR),
      // while z=36 clears it for a Home Run!
      const foundry = BallparkPresets.foundryWallPark;
      expect(foundry.leftWallHeight, equals(34.0));
      final coord315 = 315.0 / math.sqrt2;
      expect(foundry.isHomeRun(-coord315, coord315, 22.0), isFalse);
      expect(foundry.isHomeRun(-coord315, coord315, 36.0), isTrue);

      // Short-porch park (Harbor Porch Park): 308 ft down RF line at z=10 clears the 302-ft, 8-ft wall!
      const harbor = BallparkPresets.harborPorchPark;
      expect(harbor.rightFieldDistance, equals(302.0));
      final coord308 = 308.0 / math.sqrt2;
      expect(harbor.isHomeRun(coord308, coord308, 10.0), isTrue);
      // Same 308 ft shot down RF line in Metro Classic (325 ft) falls short!
      expect(BallparkPresets.metroClassicPark.isHomeRun(coord308, coord308, 10.0), isFalse);
    });

    test('GameSimulator completes a full game with valid linescore, box score, and MVP', () {
      final completed = GameSimulator.simulateFullGame(
        awayTeam: PresetTeams.metroBombers,
        homeTeam: PresetTeams.summitAces,
        ballpark: BallparkPresets.harborPorchPark,
        seed: 2026,
      );

      expect(completed.isGameOver, isTrue);
      expect(completed.winner, isNotNull);
      expect(completed.awayInningRuns.length, greaterThanOrEqualTo(9));
      expect(completed.awayPitcherFatigue.pitchCount, greaterThan(0));
      expect(completed.homePitcherFatigue.pitchCount, greaterThan(0));

      final mvp = GameSimulator.selectGameMvp(completed);
      expect(mvp.player.name, isNotEmpty);
      expect(mvp.statLine, isNotEmpty);
    });
  });

  group('PreGameScreen & PostGameScreen widget tests', () {
    testWidgets('cycles Away team, Home team, and all 4 live Ballpark previews cleanly', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var backPressed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: PreGameScreen(
            simSeed: 77,
            onBack: () => backPressed = true,
          ),
        ),
      );
      await tester.pump();

      // Default matchup: MTR @ BLZ at Metro Classic Park.
      expect(find.text('MTR @ BLZ'), findsOneWidget);
      expect(find.text('METRO CLASSIC PARK'), findsOneWidget);
      expect(find.text('LF 330 • CF 405 • RF 325'), findsOneWidget);

      // Cycle Away team (MTR -> BLZ -> SMT).
      await tester.tap(find.byKey(const Key('away_next_btn')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('away_next_btn')));
      await tester.pump();
      expect(find.text('SMT @ BLZ'), findsOneWidget);

      // Cycle Home team (BLZ -> SMT -> IRN).
      await tester.tap(find.byKey(const Key('home_next_btn')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('home_next_btn')));
      await tester.pump();
      expect(find.text('SMT @ IRN'), findsOneWidget);

      // Cycle Ballparks through all 4 distinct stadiums.
      await tester.tap(find.byKey(const Key('ballpark_next_btn')));
      await tester.pump();
      expect(find.text('FOUNDRY WALL PARK'), findsOneWidget);
      expect(find.text('LF 310 • CF 416 • RF 342'), findsOneWidget);

      await tester.tap(find.byKey(const Key('ballpark_next_btn')));
      await tester.pump();
      expect(find.text('HARBOR PORCH PARK'), findsOneWidget);
      expect(find.text('LF 342 • CF 400 • RF 302'), findsOneWidget);

      await tester.tap(find.byKey(const Key('ballpark_next_btn')));
      await tester.pump();
      expect(find.text('SUMMIT RIDGE FIELD'), findsOneWidget);
      expect(find.text('LF 348 • CF 422 • RF 350'), findsOneWidget);

      // Verify Back button triggers callback.
      await tester.tap(find.byKey(const Key('pre_game_back_button')));
      await tester.pump();
      expect(backPressed, isTrue);
    });

    testWidgets('Sim Game opens PostGameScreen with linescore, MVP, box tabs, and Back/Rematch navigation', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(home: PreGameScreen(simSeed: 4242)),
      );
      await tester.pump();

      // Tap SIM GAME -> navigates to PostGameScreen!
      await tester.tap(find.byKey(const Key('sim_game_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('post_game_screen')), findsOneWidget);
      expect(find.byKey(const Key('final_score_pill')), findsOneWidget);
      expect(find.byKey(const Key('post_game_linescore')), findsOneWidget);
      expect(find.byKey(const Key('game_mvp_card')), findsOneWidget);
      expect(find.byKey(const Key('post_game_box_score')), findsOneWidget);
      expect(find.text('MVP'), findsOneWidget);

      // Switch box score tab from Away to Home.
      await tester.tap(find.byKey(const Key('box_tab_home')));
      await tester.pump();
      expect(find.text(PresetTeams.bayCityBlaze.lineup.first.name), findsOneWidget);

      // Return to PreGameScreen via Back to Matchup button.
      await tester.tap(find.byKey(const Key('back_to_matchup_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ballpark_preview_card')), findsOneWidget);

      // Sim again and tap REMATCH -> launches playable GameScreen!
      await tester.tap(find.byKey(const Key('sim_game_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rematch_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
      expect(find.byKey(const Key('broadcast_ticker')), findsOneWidget);
      expect(find.byKey(const Key('pitch_selector_panel')), findsOneWidget);
      expect(find.byKey(const Key('batting_controls_panel')), findsNothing);
      expect(find.byKey(const Key('fielding_overlay_panel')), findsNothing);
    });

    testWidgets('PLAY BALL launches directly into a playable GameScreen with selected ballpark', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(home: PreGameScreen(initialBallparkIndex: 1)),
      );
      await tester.pump();

      expect(find.text('FOUNDRY WALL PARK'), findsOneWidget);

      await tester.tap(find.byKey(const Key('play_game_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
      expect(find.byKey(const Key('broadcast_ticker')), findsOneWidget);
      expect(find.byKey(const Key('pitch_selector_panel')), findsOneWidget);
      expect(find.byKey(const Key('fielding_overlay_panel')), findsNothing);
      expect(find.byKey(const Key('batting_controls_panel')), findsNothing);
    });
  });
}

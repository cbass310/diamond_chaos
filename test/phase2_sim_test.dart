import 'dart:io';
import 'dart:math' as math;

import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:diamond_chaos/sim/pitch_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Pure Dart Phase 2 simulation boundary', () {
    test('new lib/sim/ files contain zero Flutter, Flame, or dart:ui imports', () {
      const files = [
        'lib/sim/player_and_team.dart',
        'lib/sim/baserunning_controller.dart',
        'lib/sim/game_controller.dart',
      ];
      for (final path in files) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: '$path should exist');
        final content = file.readAsStringSync();
        expect(content, isNot(contains('package:flutter')));
        expect(content, isNot(contains('package:flame')));
        expect(content, isNot(contains('dart:ui')));
      }
    });
  });

  group('Player and PresetTeams', () {
    test('provides 4 distinct fictional retro teams with 9-batter lineups and clear identities', () {
      expect(PresetTeams.all, hasLength(4));
      expect(
        PresetTeams.all.map((t) => t.abbreviation).toSet(),
        hasLength(4),
      );

      for (final team in PresetTeams.all) {
        expect(team.lineup, hasLength(9));
        expect(team.primaryColorHex, greaterThan(0));
        expect(team.startingPitcher.position, equals('P'));
        for (final player in [...team.lineup, team.startingPitcher]) {
          expect(player.contact, inInclusiveRange(0, 100));
          expect(player.power, inInclusiveRange(0, 100));
          expect(player.vision, inInclusiveRange(0, 100));
          expect(player.speed, inInclusiveRange(0, 100));
          expect(player.arm, inInclusiveRange(0, 100));
          expect(player.fielding, inInclusiveRange(0, 100));
          expect(player.velocity, inInclusiveRange(0, 100));
          expect(player.breakRating, inInclusiveRange(0, 100));
          expect(player.stamina, inInclusiveRange(0, 100));
        }
      }

      // Metro Bombers lead in power; Bay City Blaze lead in speed & defense;
      // Summit Aces lead in pitching; Ironworks Grinders lead in contact.
      expect(
        PresetTeams.metroBombers.averagePower,
        greaterThan(PresetTeams.bayCityBlaze.averagePower + 20.0),
      );
      expect(
        PresetTeams.bayCityBlaze.averageSpeed,
        greaterThan(PresetTeams.metroBombers.averageSpeed + 25.0),
      );
      expect(
        PresetTeams.bayCityBlaze.averageFielding,
        greaterThan(PresetTeams.metroBombers.averageFielding + 15.0),
      );
      expect(
        PresetTeams.summitAces.startingPitcher.velocity,
        greaterThan(PresetTeams.bayCityBlaze.startingPitcher.velocity),
      );
      expect(
        PresetTeams.summitAces.startingPitcher.breakRating,
        greaterThan(PresetTeams.metroBombers.startingPitcher.breakRating),
      );
      expect(
        PresetTeams.ironworksGrinders.averageContact,
        greaterThan(PresetTeams.metroBombers.averageContact + 10.0),
      );
    });
  });

  group('BaserunningController — coordinates, hits, walks, force outs, tag-ups, advance/retreat', () {
    final lineup = PresetTeams.bayCityBlaze.lineup;

    test('maps runner progress to exact 3D world coordinates around the 90-ft diamond', () {
      const diag = 90.0 / math.sqrt2;
      expect(Base.home.worldPosition, equals(Vec3.zero));
      expect(Base.first.worldPosition.x, closeTo(diag, 1e-6));
      expect(Base.first.worldPosition.y, closeTo(diag, 1e-6));
      expect(Base.second.worldPosition.x, closeTo(0.0, 1e-6));
      expect(Base.second.worldPosition.y, closeTo(diag * 2.0, 1e-6));
      expect(Base.third.worldPosition.x, closeTo(-diag, 1e-6));
      expect(Base.third.worldPosition.y, closeTo(diag, 1e-6));

      final r = BaseRunner(
        player: lineup[0],
        originBase: Base.home,
        baseProgress: 0.5,
      );
      expect(r.worldPosition.x, closeTo(diag * 0.5, 1e-6));
      expect(r.worldPosition.y, closeTo(diag * 0.5, 1e-6));
      expect(r.worldPosition.z, equals(0.0));
    });

    test('advances runners accurately on single, double, triple, home run, and walk', () {
      final br = BaserunningController();

      // Walk with runner on 2B only: 2B runner is NOT forced and stays at 2B.
      br.placeRunner(Base.second, lineup[0]);
      final walk1 = br.advanceOnWalk(lineup[1]);
      expect(walk1.runsScored, equals(0));
      expect(br.runnerOn(Base.first)?.player, equals(lineup[1]));
      expect(br.runnerOn(Base.second)?.player, equals(lineup[0]));
      expect(br.hasRunnerOnThird, isFalse);

      // Single (+1 base): 2B->3B, 1B->2B, batter->1B (bases now loaded!).
      final singleRes = br.advanceOnHit(HitType.single, lineup[2]);
      expect(singleRes.runsScored, equals(0));
      expect(br.runnerOn(Base.third)?.player, equals(lineup[0]));
      expect(br.runnerOn(Base.second)?.player, equals(lineup[1]));
      expect(br.runnerOn(Base.first)?.player, equals(lineup[2]));

      // Bases-loaded walk forces 3B home for 1 run!
      final loadedWalk = br.advanceOnWalk(lineup[3]);
      expect(loadedWalk.runsScored, equals(1));
      expect(loadedWalk.scorers, equals([lineup[0]]));
      expect(br.runnerOn(Base.third)?.player, equals(lineup[1]));
      expect(br.runnerOn(Base.second)?.player, equals(lineup[2]));
      expect(br.runnerOn(Base.first)?.player, equals(lineup[3]));

      // Double (+2 bases): 3B & 2B score (2 runs), 1B->3B, batter->2B.
      final doubleRes = br.advanceOnHit(HitType.doubleHit, lineup[4]);
      expect(doubleRes.runsScored, equals(2));
      expect(br.runnerOn(Base.third)?.player, equals(lineup[3]));
      expect(br.runnerOn(Base.second)?.player, equals(lineup[4]));
      expect(br.hasRunnerOnFirst, isFalse);

      // Triple (+3 bases): clears 3B & 2B (2 runs), batter->3B.
      final tripleRes = br.advanceOnHit(HitType.triple, lineup[5]);
      expect(tripleRes.runsScored, equals(2));
      expect(br.runnerOn(Base.third)?.player, equals(lineup[5]));
      expect(br.hasRunnerOnFirst, isFalse);
      expect(br.hasRunnerOnSecond, isFalse);

      // Home run (+4 bases): scores 3B + batter (2 runs) and clears all bases.
      final hrRes = br.advanceOnHit(HitType.homeRun, lineup[6]);
      expect(hrRes.runsScored, equals(2));
      expect(br.activeRunners, isEmpty);
    });

    test('handles contiguous force outs and double plays while rejecting non-force throws', () {
      // Case 1: Runner on 1B + batter -> 6-4-3 double play (force at 2B, force at 1B).
      final br = BaserunningController();
      br.placeRunner(Base.first, lineup[0]);
      br.startPlayWithBatter(lineup[1], isFlyBall: false);

      br.update(1.2); // Both runners mid-sprint before reaching next base.
      expect(br.attemptForceOutAt(Base.second), isTrue);
      expect(br.attemptForceOutAt(Base.first), isTrue);
      expect(br.outsRecordedThisPlay, equals(2));
      expect(br.activeRunners, isEmpty);

      // Case 2: Runner on 2B ONLY (1B empty) is NOT forced to 3B.
      final br2 = BaserunningController();
      final r2 = br2.placeRunner(Base.second, lineup[0]);
      br2.startPlayWithBatter(lineup[1], isFlyBall: false);
      expect(r2.isForced, isFalse);
      br2.advanceRunner(r2);
      br2.update(1.0);
      expect(br2.attemptForceOutAt(Base.third), isFalse);
      // However, batter IS forced at 1B.
      expect(br2.attemptForceOutAt(Base.first), isTrue);

      // Case 3: Bases loaded -> force out at Home succeeds before 3B runner arrives.
      final br3 = BaserunningController();
      br3.placeRunner(Base.first, lineup[0]);
      br3.placeRunner(Base.second, lineup[1]);
      br3.placeRunner(Base.third, lineup[2]);
      br3.startPlayWithBatter(lineup[3], isFlyBall: false);
      br3.update(0.8);
      expect(br3.attemptForceOutAt(Base.home), isTrue);
      expect(br3.outsRecordedThisPlay, equals(1));
      expect(br3.runsScoredThisPlay, equals(0));
    });

    test('handles fly-ball tag-ups (sacrifice fly) and early-leave appeal outs / retreats', () {
      // 1. Sacrifice fly: runner on 3B holds until catch, then advances to score!
      final brSac = BaserunningController();
      final r3 = brSac.placeRunner(Base.third, lineup[0]);
      brSac.startPlayWithBatter(lineup[1], isFlyBall: true);
      brSac.update(1.5); // Runner holds on 3B while ball is in the air.
      expect(r3.baseProgress, closeTo(3.0, 1e-6));

      brSac.onFlyBallCaught();
      expect(brSac.outsRecordedThisPlay, equals(1)); // Batter out.
      expect(r3.isTaggedUp, isTrue);

      // User issues advance command -> runner sprints from 3B to Home and scores!
      brSac.advanceAll();
      brSac.update(4.0);
      expect(brSac.runsScoredThisPlay, equals(1));
      expect(r3.hasScored, isTrue);

      // 2. Runner leaves 2B early before catch -> vulnerable to appeal out OR must retreat to retouch!
      final brAppeal = BaserunningController();
      final r2Early = brAppeal.placeRunner(Base.second, lineup[0]);
      brAppeal.startPlayWithBatter(lineup[1], isFlyBall: true);
      brAppeal.advanceRunner(r2Early);
      brAppeal.update(1.2); // Runner halfway to 3B when ball is caught!
      expect(r2Early.baseProgress, greaterThan(2.2));

      brAppeal.onFlyBallCaught();
      expect(r2Early.mustTagUp, isTrue);
      expect(r2Early.isTaggedUp, isFalse);

      // Defense appeals at 2B -> double-play appeal out!
      expect(brAppeal.appealTagUpOutAt(Base.second), isTrue);
      expect(brAppeal.outsRecordedThisPlay, equals(2));

      // 3. Same early leave, but user hits retreatAll() -> runner retouches 2B safely!
      final brRetreat = BaserunningController();
      final r2Retreat = brRetreat.placeRunner(Base.second, lineup[0]);
      brRetreat.startPlayWithBatter(lineup[1], isFlyBall: true);
      brRetreat.advanceRunner(r2Retreat);
      brRetreat.update(1.0);
      brRetreat.onFlyBallCaught();
      expect(r2Retreat.mustTagUp, isTrue);

      brRetreat.retreatAll();
      brRetreat.update(2.5);
      expect(r2Retreat.baseProgress, closeTo(2.0, 1e-4));
      expect(r2Retreat.isTaggedUp, isTrue);
      expect(r2Retreat.mustTagUp, isFalse);
      // Now safe from appeal and legally able to advance to 3B!
      expect(brRetreat.appealTagUpOutAt(Base.second), isFalse);
      brRetreat.advanceAll();
      brRetreat.update(4.0);
      expect(r2Retreat.baseProgress, closeTo(3.0, 1e-4));
    });
  });

  group('GameController — 9 innings, extra innings, linescore, batting order, fatigue, box score', () {
    test('switches sides after 3 outs, rotates all 9 batters, and tracks linescore per inning', () {
      final game = GameController(
        awayTeam: PresetTeams.metroBombers,
        homeTeam: PresetTeams.bayCityBlaze,
      );

      expect(game.inning, equals(1));
      expect(game.halfInning, equals(HalfInning.top));
      expect(game.currentBatter, equals(PresetTeams.metroBombers.lineup[0]));
      expect(game.currentPitcher, equals(PresetTeams.bayCityBlaze.startingPitcher));

      // Top 1st: #1 single, #2 HR (2 runs), then #3, #4, #5 strike out.
      game.recordHit(HitType.single);
      expect(game.currentBatter, equals(PresetTeams.metroBombers.lineup[1]));
      final runs = game.recordHit(HitType.homeRun);
      expect(runs, equals(2));
      expect(game.awayScore, equals(2));
      expect(game.awayInningRuns[0], equals(2));

      game.recordStrikeout();
      game.recordStrikeout();
      expect(game.outs, equals(2));
      game.recordStrikeout(); // 3rd out -> switches to Bottom 1st!

      expect(game.inning, equals(1));
      expect(game.halfInning, equals(HalfInning.bottom));
      expect(game.outs, equals(0));
      expect(game.baserunning.activeRunners, isEmpty);
      expect(game.awayBatterIndex, equals(5)); // #6 batter leads off Top 2nd!
      expect(game.currentBatter, equals(PresetTeams.bayCityBlaze.lineup[0]));

      // Bottom 1st: 3 quick strikeouts -> Top 2nd with away #6 batter!
      for (var i = 0; i < 3; i++) {
        game.recordStrikeout();
      }
      expect(game.inning, equals(2));
      expect(game.halfInning, equals(HalfInning.top));
      expect(game.currentBatter, equals(PresetTeams.metroBombers.lineup[5]));

      // Cycle remaining 4 away batters (slots 5, 6, 7, 8) and verify wrap to slot 0!
      game.recordHit(HitType.single); // slot 5
      game.recordStrikeout(); // slot 6
      game.recordStrikeout(); // slot 7
      game.recordStrikeout(); // slot 8 -> ends Top 2nd, wraps to slot 0!
      expect(game.awayBatterIndex, equals(0));
    });

    test('completes a full 9-inning game and skips Bottom 9th if Home already leads', () {
      final game = GameController();

      // Home scores 1 run in Bottom 1st; all other half-innings scoreless.
      for (var i = 0; i < 3; i++) {
        game.recordStrikeout(); // Top 1st
      }
      game.recordHit(HitType.homeRun); // Bottom 1st -> Home leads 1-0
      for (var i = 0; i < 3; i++) {
        game.recordStrikeout(); // End Bottom 1st
      }

      // Play innings 2 through 8 cleanly scoreless.
      for (var inn = 2; inn <= 8; inn++) {
        for (var i = 0; i < 6; i++) {
          game.recordStrikeout();
        }
      }
      expect(game.inning, equals(9));
      expect(game.halfInning, equals(HalfInning.top));
      expect(game.isGameOver, isFalse);

      // Top 9th: 3 outs -> Home already leads 1-0, so game ends immediately!
      for (var i = 0; i < 3; i++) {
        game.recordStrikeout();
      }
      expect(game.isGameOver, isTrue);
      expect(game.isWalkOff, isFalse);
      expect(game.winner, equals(TeamSide.home));
      expect(game.homeScore, equals(1));
      expect(game.awayScore, equals(0));
      expect(() => game.recordStrikeout(), throwsStateError);
    });

    test('enters extra innings when tied after 9 and supports walk-off victory in 10th', () {
      final game = GameController();

      // Play 9 scoreless innings (54 outs = 18 half-innings).
      for (var i = 0; i < 54; i++) {
        game.recordStrikeout();
      }

      expect(game.isGameOver, isFalse);
      expect(game.inning, equals(10));
      expect(game.isExtraInnings, isTrue);
      expect(game.halfInning, equals(HalfInning.top));
      expect(game.awayInningRuns, hasLength(10));
      expect(game.homeInningRuns, hasLength(10));

      // Top 10th: Away scores 1 run!
      game.recordHit(HitType.homeRun);
      for (var i = 0; i < 3; i++) {
        game.recordStrikeout();
      }
      expect(game.inning, equals(10));
      expect(game.halfInning, equals(HalfInning.bottom));
      expect(game.awayScore, equals(1));
      expect(game.awayInningRuns[9], equals(1));

      // Bottom 10th: Home hits a single then a 2-run WALK-OFF HOME RUN!
      game.recordHit(HitType.single);
      expect(game.isGameOver, isFalse);
      final walkOffRuns = game.recordHit(HitType.homeRun);

      expect(walkOffRuns, equals(2));
      expect(game.isGameOver, isTrue);
      expect(game.isWalkOff, isTrue);
      expect(game.winner, equals(TeamSide.home));
      expect(game.homeScore, equals(2));
      expect(game.awayScore, equals(1));
      expect(game.homeInningRuns[9], equals(2));
    });

    test('drains pitcher stamina per pitch, tightens pitch meter, and drops pitch velocity', () {
      final acesGame = GameController(
        awayTeam: PresetTeams.metroBombers,
        homeTeam: PresetTeams.summitAces, // SP stamina = 94
      );
      final bombersGame = GameController(
        awayTeam: PresetTeams.summitAces,
        homeTeam: PresetTeams.metroBombers, // SP stamina = 80
      );

      final aceFatigue = acesGame.activePitcherFatigue;
      final bomberFatigue = bombersGame.activePitcherFatigue;

      final freshGreenHalf = aceFatigue.pitchMeterGreenHalfWidth;
      final freshFastballMph = aceFatigue.effectiveVelocityMph(
        PitchType.fourSeamFastball,
      );
      final freshMeterSpeed = aceFatigue.pitchMeterSpeedMultiplier;

      for (var i = 0; i < 60; i++) {
        acesGame.recordPitchThrown();
        bombersGame.recordPitchThrown();
      }

      expect(aceFatigue.pitchCount, equals(60));
      expect(aceFatigue.staminaRemaining, lessThan(100.0));
      // Higher stamina rating (94 vs 80) retains more stamina after 60 pitches.
      expect(
        aceFatigue.staminaRemaining,
        greaterThan(bomberFatigue.staminaRemaining),
      );
      // Pitch meter tightens and oscillates faster under fatigue.
      expect(aceFatigue.pitchMeterGreenHalfWidth, lessThan(freshGreenHalf));
      expect(aceFatigue.pitchMeterSpeedMultiplier, greaterThan(freshMeterSpeed));
      // Velocity drops slightly as pitcher tires.
      expect(
        aceFatigue.effectiveVelocityMph(PitchType.fourSeamFastball),
        lessThan(freshFastballMph - 1.5),
      );
    });

    test('tracks accurate box-score stats (AB, H, HR, RBI, K, BB) including sacrifice flies', () {
      final game = GameController(
        awayTeam: PresetTeams.metroBombers,
        homeTeam: PresetTeams.bayCityBlaze,
      );

      final p0 = PresetTeams.metroBombers.lineup[0];
      final p1 = PresetTeams.metroBombers.lineup[1];
      final p2 = PresetTeams.metroBombers.lineup[2];
      final p3 = PresetTeams.metroBombers.lineup[3];

      // p0: Walk (0 AB, 1 BB).
      game.recordWalk();
      // p1: Triple (1 AB, 1 H, 1 RBI).
      game.recordHit(HitType.triple);
      // p2: Sacrifice fly via live baserunning (0 AB, 1 RBI, 1 out)!
      game.baserunning.startPlayWithBatter(p2, isFlyBall: true);
      game.baserunning.onFlyBallCaught();
      game.baserunning.advanceAll();
      game.baserunning.update(4.0);
      game.applyLivePlayResult(isSacrificeFly: true);
      // p3: Solo Home Run (1 AB, 1 H, 1 HR, 1 RBI).
      game.recordHit(HitType.homeRun);

      final s0 = game.boxScoreFor(p0);
      final s1 = game.boxScoreFor(p1);
      final s2 = game.boxScoreFor(p2);
      final s3 = game.boxScoreFor(p3);

      expect(s0.atBats, equals(0));
      expect(s0.walks, equals(1));

      expect(s1.atBats, equals(1));
      expect(s1.hits, equals(1));
      expect(s1.rbi, equals(1));

      expect(s2.atBats, equals(0)); // Sac fly does not charge an AB.
      expect(s2.rbi, equals(1));

      expect(s3.atBats, equals(1));
      expect(s3.hits, equals(1));
      expect(s3.homeRuns, equals(1));
      expect(s3.rbi, equals(1));

      expect(game.awayScore, equals(3));
      expect(game.awayHits, equals(2));
      expect(game.outs, equals(1));
    });
  });
}

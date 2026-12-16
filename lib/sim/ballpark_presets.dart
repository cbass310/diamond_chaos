import 'dart:math' as math;

import 'ai_manager.dart';
import 'ballpark_config.dart';
import 'game_controller.dart';

export 'ballpark_config.dart';

/// Four distinct preset retro ballparks covering all 4 [MowPattern]s and
/// [SkylineTheme]s, including a tall-left-wall park and a short-porch park.
abstract final class BallparkPresets {
  /// **Metro Classic Park**: Balanced downtown stadium with vertical grass stripes.
  static const BallparkConfig metroClassicPark = BallparkConfig(
    name: 'Metro Classic Park',
    leftFieldDistance: 330.0,
    centerFieldDistance: 405.0,
    rightFieldDistance: 325.0,
    wallHeight: 10.0,
    mowPattern: MowPattern.verticalStripes,
    skylineTheme: SkylineTheme.downtown,
    turfPrimaryHex: 0xFF2B6E2F,
    turfSecondaryHex: 0xFF36823B,
    wallColorHex: 0xFF194534,
    infieldDirtHex: 0xFFC58D54,
    warningTrackHex: 0xFFA66B3E,
  );

  /// **Foundry Wall Park**: Tall-left-wall brick warehouse park featuring a
  /// towering 34-ft left-field monster wall at 310 ft and checkerboard turf.
  static const BallparkConfig foundryWallPark = BallparkConfig(
    name: 'Foundry Wall Park',
    leftFieldDistance: 310.0,
    centerFieldDistance: 416.0,
    rightFieldDistance: 342.0,
    wallHeight: 12.0,
    leftWallHeight: 34.0,
    mowPattern: MowPattern.checkerboard,
    skylineTheme: SkylineTheme.warehouse,
    turfPrimaryHex: 0xFF226128,
    turfSecondaryHex: 0xFF2E7835,
    wallColorHex: 0xFF1F593D,
    infieldDirtHex: 0xFFC2834B,
    warningTrackHex: 0xFF9C5C33,
  );

  /// **Harbor Porch Park**: Coastal bayfront ballpark with an inviting 302-ft
  /// right-field short porch, low 8-ft wall, and radial mowed turf.
  static const BallparkConfig harborPorchPark = BallparkConfig(
    name: 'Harbor Porch Park',
    leftFieldDistance: 342.0,
    centerFieldDistance: 400.0,
    rightFieldDistance: 302.0,
    wallHeight: 8.0,
    mowPattern: MowPattern.radial,
    skylineTheme: SkylineTheme.coastal,
    turfPrimaryHex: 0xFF2E7A38,
    turfSecondaryHex: 0xFF3E9147,
    wallColorHex: 0xFF1A3A5C,
    infieldDirtHex: 0xFFCCA066,
    warningTrackHex: 0xFFB07845,
  );

  /// **Summit Ridge Field**: Deep high-altitude mountain stadium with diamond
  /// turf striping and spacious power alleys.
  static const BallparkConfig summitRidgeField = BallparkConfig(
    name: 'Summit Ridge Field',
    leftFieldDistance: 348.0,
    centerFieldDistance: 422.0,
    rightFieldDistance: 350.0,
    wallHeight: 11.0,
    mowPattern: MowPattern.diamond,
    skylineTheme: SkylineTheme.mountains,
    turfPrimaryHex: 0xFF256834,
    turfSecondaryHex: 0xFF337F44,
    wallColorHex: 0xFF173D2B,
    infieldDirtHex: 0xFFB88450,
    warningTrackHex: 0xFF966239,
  );

  /// All 4 distinct preset stadiums.
  static const List<BallparkConfig> all = [
    metroClassicPark,
    foundryWallPark,
    harborPorchPark,
    summitRidgeField,
  ];
}

/// Summary of the MVP player selected at the end of a completed game.
class GameMvpSummary {
  const GameMvpSummary({
    required this.player,
    required this.team,
    required this.boxScore,
    required this.impactScore,
  });

  final Player player;
  final Team team;
  final BatterBoxScore boxScore;
  final double impactScore;

  String get statLine =>
      '${boxScore.hits}-${boxScore.atBats}'
      '${boxScore.homeRuns > 0 ? ", ${boxScore.homeRuns} HR" : ""}'
      '${boxScore.rbi > 0 ? ", ${boxScore.rbi} RBI" : ""}'
      '${boxScore.walks > 0 ? ", ${boxScore.walks} BB" : ""}';
}

/// Pure-Dart instant full-game simulator powering the Pre-Game "Sim Game" button
/// and Post-Game MVP calculation.
abstract final class GameSimulator {
  /// Instantly simulates a complete 9-inning (or extra-inning) game using team
  /// ratings, [BallparkConfig] dimensions, [AiManager] decisions, and
  /// [GameController] box-score/linescore rules.
  static GameController simulateFullGame({
    required Team awayTeam,
    required Team homeTeam,
    required BallparkConfig ballpark,
    int? seed,
    int regulationInnings = 9,
  }) {
    final rng = math.Random(seed ?? DateTime.now().microsecondsSinceEpoch);
    final ai = AiManager(random: rng);
    final game = GameController(
      awayTeam: awayTeam,
      homeTeam: homeTeam,
      regulationInnings: regulationInnings,
    );

    const maxPlateAppearances = 220;
    var paCount = 0;

    while (!game.isGameOver && paCount < maxPlateAppearances) {
      paCount++;
      final batter = game.currentBatter;
      final pitcher = game.currentPitcher;
      final fatigue = game.activePitcherFatigue;
      final fieldTeam = game.fieldingTeam;

      // Simulate realistic pitch count for this plate appearance (2–6 pitches).
      final pitchesInPa = 2 + rng.nextInt(5);
      for (var p = 0; p < pitchesInPa; p++) {
        game.recordPitchThrown();
      }

      // Rating-weighted outcome probabilities incorporating pitcher fatigue and ballpark.
      final decision = ai.decidePitch(
        balls: rng.nextInt(4),
        strikes: rng.nextInt(3),
        pitcher: pitcher,
        batter: batter,
        fatigue: fatigue,
      );

      final pitcherStuff =
          ((pitcher.velocity + pitcher.breakRating) * 0.5) *
          (1.0 - fatigue.fatigueFactor * 0.28);
      final batterSkill = (batter.contact * 0.6 + batter.vision * 0.4);
      final defenseFactor = (fieldTeam.averageFielding - 75.0) * 0.002;

      final walkProb = (0.075 +
              (batter.vision - pitcherStuff) * 0.0012 +
              (1.0 - decision.accuracy) * 0.06)
          .clamp(0.03, 0.17);
      final strikeoutProb = (0.19 +
              (pitcherStuff - batterSkill) * 0.0028)
          .clamp(0.08, 0.36);

      // Average fence factor: shorter fences (e.g. Harbor Porch) boost HR rate.
      final avgFence =
          (ballpark.leftFieldDistance +
              ballpark.centerFieldDistance +
              ballpark.rightFieldDistance) /
          3.0;
      final parkHrBoost = ((360.0 - avgFence) / 40.0) * 0.015;
      final hrProb = (0.025 +
              (batter.power - 60.0) * 0.0014 +
              fatigue.fatigueFactor * 0.02 +
              parkHrBoost)
          .clamp(0.01, 0.14);

      final hitInPlayProb = (0.235 +
              (batter.contact - 70.0) * 0.0022 +
              fatigue.fatigueFactor * 0.04 -
              defenseFactor)
          .clamp(0.12, 0.36);

      final roll = rng.nextDouble();
      if (roll < walkProb) {
        game.recordWalk();
      } else if (roll < walkProb + strikeoutProb) {
        game.recordStrikeout();
      } else if (roll < walkProb + strikeoutProb + hrProb) {
        // Verify ballpark tall-wall check on pulled left-field fly balls!
        final sprayDeg = (rng.nextDouble() * 84.0) - 42.0;
        final wallH = ballpark.wallHeightAtAngle(sprayDeg);
        final peakHeight = 14.0 + (batter.power / 100.0) * 26.0;
        if (peakHeight < wallH) {
          // Tall left-field wall turns a borderline HR into a booming double!
          game.recordHit(HitType.doubleHit);
        } else {
          game.recordHit(HitType.homeRun);
        }
      } else if (roll < walkProb + strikeoutProb + hrProb + hitInPlayProb) {
        final hitRoll = rng.nextDouble();
        final speedBonus = (batter.speed / 100.0) * 0.08;
        final powerBonus = (batter.power / 100.0) * 0.12;
        if (hitRoll < 0.03 + speedBonus * 0.5) {
          game.recordHit(HitType.triple);
        } else if (hitRoll < 0.22 + powerBonus) {
          game.recordHit(HitType.doubleHit);
        } else {
          game.recordHit(HitType.single);
        }
      } else {
        // Batted-ball out (with occasional sacrifice fly when runner is on 3B & < 2 outs).
        final sacFly =
            game.outs < 2 &&
            game.baserunning.hasRunnerOnThird &&
            rng.nextDouble() < 0.35;
        if (sacFly) {
          game.baserunning.startPlayWithBatter(batter, isFlyBall: true);
          game.baserunning.onFlyBallCaught();
          game.baserunning.advanceAll();
          game.baserunning.update(5.0);
          game.applyLivePlayResult(isSacrificeFly: true);
        } else {
          game.recordOutInPlay();
        }
      }
    }

    return game;
  }

  /// Picks the MVP of a completed [game] based on box-score impact
  /// (`HR`, `H`, `RBI`, `BB`, `K`) with a bonus for players on the winning team.
  static GameMvpSummary selectGameMvp(GameController game) {
    GameMvpSummary? best;

    void evaluateTeam(Team team, TeamSide side) {
      final winnerBonus = game.winner == side ? 1.5 : 0.0;
      for (final stat in game.teamBoxScore(side)) {
        final score =
            stat.homeRuns * 4.0 +
            stat.hits * 1.6 +
            stat.rbi * 2.0 +
            stat.walks * 0.7 -
            stat.strikeouts * 0.4 +
            winnerBonus;
        if (best == null || score > best!.impactScore) {
          best = GameMvpSummary(
            player: stat.player,
            team: team,
            boxScore: stat,
            impactScore: score,
          );
        }
      }
    }

    evaluateTeam(game.awayTeam, TeamSide.away);
    evaluateTeam(game.homeTeam, TeamSide.home);

    return best!;
  }
}

import 'dart:math' as math;

import 'baserunning_controller.dart';
import 'pitch_type.dart';
import 'player_and_team.dart';

export 'baserunning_controller.dart';
export 'player_and_team.dart';

/// Top (away batting) or bottom (home batting) half of an inning.
enum HalfInning {
  top,
  bottom,
}

/// Identifies either the away or home club.
enum TeamSide {
  away,
  home,
}

/// Basic batting box-score statistics tracked per player.
class BatterBoxScore {
  BatterBoxScore(this.player);

  final Player player;

  int atBats = 0;
  int hits = 0;
  int homeRuns = 0;
  int rbi = 0;
  int strikeouts = 0;
  int walks = 0;

  double get battingAverage => atBats == 0 ? 0.0 : hits / atBats;
}

/// Tracks a pitcher's cumulative pitch count and remaining stamina (`0..100`),
/// computing fatigue effects on pitch-meter accuracy width and pitch velocity.
class PitcherFatigueState {
  PitcherFatigueState(this.pitcher) : _staminaRemaining = 100.0;

  final Player pitcher;

  int _pitchCount = 0;
  double _staminaRemaining;

  int get pitchCount => _pitchCount;

  /// Remaining stamina percentage (`100.0` fresh .. `0.0` exhausted).
  double get staminaRemaining => _staminaRemaining;

  /// Normalized fatigue (`0.0` fresh .. `1.0` completely exhausted).
  double get fatigueFactor =>
      ((100.0 - _staminaRemaining) / 100.0).clamp(0.0, 1.0);

  /// Stamina points drained per thrown pitch (higher `pitcher.stamina` drains slower).
  double get drainPerPitch => 1.65 - (pitcher.stamina / 100.0) * 0.75;

  /// Pitch-meter green sweet-spot width scale (`1.0` fresh down to `0.30` exhausted).
  double get pitchMeterWidthScale => (1.0 - fatigueFactor * 0.70).clamp(0.30, 1.0);

  /// Half-width of the green accuracy zone on the `[0.0, 1.0]` MVP pitch meter.
  double get pitchMeterGreenHalfWidth => 0.15 * pitchMeterWidthScale;

  /// Multiplier applied to pitch meter oscillation speed (`1.0x` fresh .. `1.55x` tired).
  double get pitchMeterSpeedMultiplier => 1.0 + fatigueFactor * 0.55;

  /// Velocity drop in MPH caused by pitcher fatigue (`0.0` fresh .. `5.5 MPH` exhausted).
  double get velocityDropMph => fatigueFactor * 5.5;

  /// Effective pitch release speed in MPH combining [PitchType.speedMph],
  /// pitcher velocity rating, and fatigue velocity drop.
  double effectiveVelocityMph(PitchType pitchType) =>
      (pitchType.speedMph + pitcher.pitchVelocityOffsetMph - velocityDropMph)
          .clamp(62.0, 104.0);

  /// Records one thrown pitch and drains stamina accordingly.
  void recordPitch() {
    _pitchCount++;
    _staminaRemaining = math.max(0.0, _staminaRemaining - drainPerPitch);
  }
}

/// Pure-Dart 9-inning (plus extra innings) baseball game engine managing:
/// - Top/bottom half-innings and 3-out side transitions
/// - Walk-off endings and extra innings when tied after regulation
/// - 9-batter lineup rotation for both teams
/// - Per-inning linescore (`awayInningRuns`, `homeInningRuns`)
/// - Pitcher fatigue (stamina drain tightening pitch meter & dropping velocity)
/// - Basic batting box-score stats (`AB`, `H`, `HR`, `RBI`, `K`, `BB`)
class GameController {
  GameController({
    Team? awayTeam,
    Team? homeTeam,
    this.regulationInnings = 9,
    BaserunningController? baserunning,
  }) : assert(regulationInnings >= 1, 'regulationInnings must be >= 1'),
       awayTeam = awayTeam ?? PresetTeams.metroBombers,
       homeTeam = homeTeam ?? PresetTeams.bayCityBlaze,
       baserunning = baserunning ?? BaserunningController() {
    _awayPitcherFatigue = PitcherFatigueState(this.awayTeam.startingPitcher);
    _homePitcherFatigue = PitcherFatigueState(this.homeTeam.startingPitcher);

    _awayBoxScore = {
      for (final p in this.awayTeam.lineup) p.id: BatterBoxScore(p),
    };
    _homeBoxScore = {
      for (final p in this.homeTeam.lineup) p.id: BatterBoxScore(p),
    };

    _awayInningRuns.add(0);
    _homeInningRuns.add(0);
  }

  final Team awayTeam;
  final Team homeTeam;
  final int regulationInnings;
  final BaserunningController baserunning;

  late final PitcherFatigueState _awayPitcherFatigue;
  late final PitcherFatigueState _homePitcherFatigue;
  late final Map<String, BatterBoxScore> _awayBoxScore;
  late final Map<String, BatterBoxScore> _homeBoxScore;

  final List<int> _awayInningRuns = <int>[];
  final List<int> _homeInningRuns = <int>[];

  int _inning = 1;
  HalfInning _halfInning = HalfInning.top;
  int _outs = 0;

  int _awayBatterIndex = 0;
  int _homeBatterIndex = 0;

  bool _isGameOver = false;
  bool _isWalkOff = false;
  TeamSide? _winner;

  int get inning => _inning;
  HalfInning get halfInning => _halfInning;
  int get outs => _outs;
  bool get isGameOver => _isGameOver;
  bool get isWalkOff => _isWalkOff;
  TeamSide? get winner => _winner;
  bool get isExtraInnings => _inning > regulationInnings;

  TeamSide get battingSide =>
      _halfInning == HalfInning.top ? TeamSide.away : TeamSide.home;

  TeamSide get fieldingSide =>
      _halfInning == HalfInning.top ? TeamSide.home : TeamSide.away;

  Team get battingTeam =>
      battingSide == TeamSide.away ? awayTeam : homeTeam;

  Team get fieldingTeam =>
      fieldingSide == TeamSide.away ? awayTeam : homeTeam;

  int get awayBatterIndex => _awayBatterIndex;
  int get homeBatterIndex => _homeBatterIndex;
  int get currentBatterIndex =>
      battingSide == TeamSide.away ? _awayBatterIndex : _homeBatterIndex;

  /// Active batter currently at the plate.
  Player get currentBatter => battingTeam.batterAtSlot(currentBatterIndex);

  /// Active pitcher currently on the mound.
  Player get currentPitcher => fieldingTeam.startingPitcher;

  /// Fatigue state of the pitcher currently on the mound.
  PitcherFatigueState get activePitcherFatigue =>
      fieldingSide == TeamSide.home ? _homePitcherFatigue : _awayPitcherFatigue;

  PitcherFatigueState get awayPitcherFatigue => _awayPitcherFatigue;
  PitcherFatigueState get homePitcherFatigue => _homePitcherFatigue;

  /// Score per inning for the away team (index `0` = inning 1).
  List<int> get awayInningRuns => List.unmodifiable(_awayInningRuns);

  /// Score per inning for the home team (index `0` = inning 1).
  List<int> get homeInningRuns => List.unmodifiable(_homeInningRuns);

  int get awayScore => _awayInningRuns.fold<int>(0, (a, b) => a + b);
  int get homeScore => _homeInningRuns.fold<int>(0, (a, b) => a + b);

  int get awayHits =>
      _awayBoxScore.values.fold<int>(0, (sum, s) => sum + s.hits);
  int get homeHits =>
      _homeBoxScore.values.fold<int>(0, (sum, s) => sum + s.hits);

  /// Returns the batting box-score record for [player].
  BatterBoxScore boxScoreFor(Player player) {
    final awayStat = _awayBoxScore[player.id];
    if (awayStat != null) {
      return awayStat;
    }
    final homeStat = _homeBoxScore[player.id];
    if (homeStat != null) {
      return homeStat;
    }
    throw ArgumentError('Player ${player.id} is not in either team lineup.');
  }

  /// Ordered box-score list for all 9 batters of [side].
  List<BatterBoxScore> teamBoxScore(TeamSide side) {
    final team = side == TeamSide.away ? awayTeam : homeTeam;
    final map = side == TeamSide.away ? _awayBoxScore : _homeBoxScore;
    return List.unmodifiable([for (final p in team.lineup) map[p.id]!]);
  }

  /// Drains active pitcher's stamina for one thrown pitch.
  PitcherFatigueState recordPitchThrown() {
    _ensureGameInProgress();
    final fatigue = activePitcherFatigue;
    fatigue.recordPitch();
    return fatigue;
  }

  /// Records a strikeout for [currentBatter], updates box-score (`AB`, `K`),
  /// rotates the lineup, and switches sides on the 3rd out.
  void recordStrikeout() {
    _ensureGameInProgress();
    final stat = boxScoreFor(currentBatter);
    stat.atBats++;
    stat.strikeouts++;

    _advanceBattingOrder();
    _addOuts(1);
  }

  /// Records a 4-ball walk (`BB`, no `AB`), advances forced runners, scores any
  /// bases-loaded RBI, checks for walk-off win, and rotates the lineup.
  int recordWalk() {
    _ensureGameInProgress();
    final batter = currentBatter;
    final stat = boxScoreFor(batter);
    stat.walks++;

    final result = baserunning.advanceOnWalk(batter);
    if (result.runsScored > 0) {
      stat.rbi += result.runsScored;
      _addRuns(result.runsScored);
    }

    _advanceBattingOrder();
    _checkWalkOff();
    return result.runsScored;
  }

  /// Records a base hit (`single`, `doubleHit`, `triple`, or `homeRun`),
  /// updates box-score (`AB`, `H`, `HR`, `RBI`), advances runners, credits
  /// linescore runs, checks walk-off win, and rotates the lineup.
  int recordHit(HitType hitType) {
    _ensureGameInProgress();
    final batter = currentBatter;
    final stat = boxScoreFor(batter);
    stat.atBats++;
    stat.hits++;
    if (hitType == HitType.homeRun) {
      stat.homeRuns++;
    }

    final result = baserunning.advanceOnHit(hitType, batter);
    if (result.runsScored > 0) {
      stat.rbi += result.runsScored;
      _addRuns(result.runsScored);
    }

    _advanceBattingOrder();
    _checkWalkOff();
    return result.runsScored;
  }

  /// Records a batted-ball out (fly out, ground out, double play, sacrifice fly).
  ///
  /// - [additionalOuts]: extra outs on the same play (e.g. `1` for double play).
  /// - [runsScored]: runs scoring on the play (e.g. `1` on a sacrifice fly or
  ///   productive groundout with fewer than 3 outs).
  /// - [isSacrificeFly]: if `true` and [runsScored] > 0, does not charge an `AB`.
  void recordOutInPlay({
    int additionalOuts = 0,
    int runsScored = 0,
    bool isSacrificeFly = false,
  }) {
    _ensureGameInProgress();
    final batter = currentBatter;
    final stat = boxScoreFor(batter);

    if (!(isSacrificeFly && runsScored > 0)) {
      stat.atBats++;
    }

    final totalPlayOuts = 1 + math.max<int>(0, additionalOuts);
    final willEndInning = (_outs + totalPlayOuts) >= 3;

    // Runs count if fewer than 3 outs end the play (or non-force runs before 3rd out).
    if (runsScored > 0 && !willEndInning) {
      stat.rbi += runsScored;
      _addRuns(runsScored);
    }

    _advanceBattingOrder();
    _checkWalkOff();
    if (!_isGameOver) {
      _addOuts(totalPlayOuts);
    }
  }

  /// Applies the completed result of a live [baserunning] play directly to the
  /// game state (linescore, box score, outs, batting order, and inning switch).
  void applyLivePlayResult({
    HitType? hitType,
    bool isSacrificeFly = false,
  }) {
    _ensureGameInProgress();
    final batter = currentBatter;
    final stat = boxScoreFor(batter);

    final playRuns = baserunning.runsScoredThisPlay;
    final playOuts = baserunning.outsRecordedThisPlay;

    if (hitType != null) {
      stat.atBats++;
      stat.hits++;
      if (hitType == HitType.homeRun) {
        stat.homeRuns++;
      }
    } else if (!(isSacrificeFly && playRuns > 0)) {
      stat.atBats++;
    }

    final endsInning = (_outs + playOuts) >= 3;
    if (playRuns > 0 && !endsInning) {
      stat.rbi += playRuns;
      _addRuns(playRuns);
    }

    baserunning.finishPlay();
    _advanceBattingOrder();
    _checkWalkOff();

    if (!_isGameOver && playOuts > 0) {
      _addOuts(playOuts);
    }
  }

  void _ensureGameInProgress() {
    if (_isGameOver) {
      throw StateError('Cannot record play after game has ended.');
    }
  }

  void _addRuns(int runs) {
    if (runs <= 0) {
      return;
    }
    final idx = _inning - 1;
    if (battingSide == TeamSide.away) {
      while (_awayInningRuns.length <= idx) {
        _awayInningRuns.add(0);
      }
      _awayInningRuns[idx] += runs;
    } else {
      while (_homeInningRuns.length <= idx) {
        _homeInningRuns.add(0);
      }
      _homeInningRuns[idx] += runs;
    }
  }

  void _checkWalkOff() {
    if (_halfInning == HalfInning.bottom &&
        _inning >= regulationInnings &&
        homeScore > awayScore) {
      _isGameOver = true;
      _isWalkOff = true;
      _winner = TeamSide.home;
    }
  }

  void _advanceBattingOrder() {
    if (battingSide == TeamSide.away) {
      _awayBatterIndex = (_awayBatterIndex + 1) % awayTeam.lineup.length;
    } else {
      _homeBatterIndex = (_homeBatterIndex + 1) % homeTeam.lineup.length;
    }
  }

  void _addOuts(int count) {
    _outs += count;
    if (_outs >= 3) {
      _endHalfInning();
    }
  }

  void _endHalfInning() {
    _outs = 0;
    baserunning.clearBases();

    if (_halfInning == HalfInning.top) {
      // If home team already leads heading into bottom of final/extra inning, game over!
      if (_inning >= regulationInnings && homeScore > awayScore) {
        _isGameOver = true;
        _winner = TeamSide.home;
        return;
      }
      _halfInning = HalfInning.bottom;
      while (_homeInningRuns.length < _inning) {
        _homeInningRuns.add(0);
      }
    } else {
      // End of bottom half of inning.
      if (_inning >= regulationInnings && awayScore != homeScore) {
        _isGameOver = true;
        _winner = awayScore > homeScore ? TeamSide.away : TeamSide.home;
        return;
      }

      // Advance to next inning (including extra innings when tied after 9!).
      _inning++;
      _halfInning = HalfInning.top;
      while (_awayInningRuns.length < _inning) {
        _awayInningRuns.add(0);
      }
      while (_homeInningRuns.length < _inning) {
        _homeInningRuns.add(0);
      }
    }
  }
}

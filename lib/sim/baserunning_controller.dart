import 'dart:math' as math;

import 'player_and_team.dart';
import 'vec3.dart';

export 'vec3.dart';

/// Bases around the baseball diamond in world coordinates (feet).
enum Base {
  home(indexValue: 0, label: 'HOME', worldPosition: Vec3(0.0, 0.0, 0.0)),
  first(
    indexValue: 1,
    label: '1B',
    worldPosition: Vec3(63.63961030678928, 63.63961030678928, 0.0),
  ),
  second(
    indexValue: 2,
    label: '2B',
    worldPosition: Vec3(0.0, 127.27922061357856, 0.0),
  ),
  third(
    indexValue: 3,
    label: '3B',
    worldPosition: Vec3(-63.63961030678928, 63.63961030678928, 0.0),
  );

  const Base({
    required this.indexValue,
    required this.label,
    required this.worldPosition,
  });

  /// Integer base index (`0` = Home, `1` = 1B, `2` = 2B, `3` = 3B).
  final int indexValue;

  /// Broadcast label (`HOME`, `1B`, `2B`, `3B`).
  final String label;

  /// Exact 3D world position in feet.
  final Vec3 worldPosition;

  /// Standard distance between consecutive bases in feet.
  static const double basePathLengthFt = 90.0;

  /// Returns the base corresponding to integer index `0..3` (wraps `4` to [home]).
  static Base fromIndex(int idx) => switch (idx % 4) {
    0 => Base.home,
    1 => Base.first,
    2 => Base.second,
    3 => Base.third,
    _ => Base.home,
  };
}

/// Standard hit classification for deterministic base advancement.
enum HitType {
  single(basesAdvanced: 1),
  doubleHit(basesAdvanced: 2),
  triple(basesAdvanced: 3),
  homeRun(basesAdvanced: 4);

  const HitType({required this.basesAdvanced});

  final int basesAdvanced;
}

/// Live state of an individual baserunner tracked continuously along the
/// basepaths in world feet (`baseProgress`: `0.0` Home → `1.0` 1B → `2.0` 2B
/// → `3.0` 3B → `4.0` Scored).
class BaseRunner {
  BaseRunner({
    required this.player,
    required this.originBase,
    double? baseProgress,
    double? targetBaseProgress,
    this.isForced = false,
    this.mustTagUp = false,
    this.isTaggedUp = true,
  }) : baseProgress = baseProgress ?? originBase.indexValue.toDouble(),
       targetBaseProgress =
           targetBaseProgress ?? originBase.indexValue.toDouble();

  final Player player;

  /// Base the runner occupied when the current play began (`home` for batter).
  Base originBase;

  /// Continuous progress along the diamond (`0.0..4.0`).
  double baseProgress;

  /// Current target progress (`0.0..4.0`) the runner is sprinting toward.
  double targetBaseProgress;

  /// Whether the runner is legally forced to advance to `originBase + 1`.
  bool isForced;

  /// Whether the runner must touch/retouch [originBase] after a fly-ball catch
  /// before advancing.
  bool mustTagUp;

  /// Whether the runner has satisfied the tag-up requirement after a catch.
  bool isTaggedUp;

  bool isOut = false;
  bool hasScored = false;

  /// Whether this runner is currently active on the bases or basepaths.
  bool get isActive => !isOut && !hasScored;

  /// Whether the runner is currently stationary on an exact base (`1B`, `2B`, `3B`).
  bool get isStandingOnBase {
    if (!isActive) {
      return false;
    }
    final nearest = baseProgress.round();
    return nearest >= 1 &&
        nearest <= 3 &&
        (baseProgress - nearest).abs() <= 1e-4 &&
        (targetBaseProgress - nearest).abs() <= 1e-4;
  }

  /// Current 3D world coordinate in feet interpolated along the 90-ft basepaths.
  Vec3 get worldPosition {
    final p = baseProgress.clamp(0.0, 4.0);
    if (p >= 4.0) {
      return Base.home.worldPosition;
    }
    final segIndex = p.floor();
    final frac = p - segIndex;
    final from = Base.fromIndex(segIndex).worldPosition;
    final to = Base.fromIndex(segIndex + 1).worldPosition;
    return from + (to - from) * frac;
  }

  /// Target base index (`1..4`) this runner is forced to reach, or `null` if unforced.
  int? get forcedBaseIndex => isForced ? originBase.indexValue + 1 : null;
}

/// Summary returned by instant base-advancement operations (`advanceOnHit`,
/// `advanceOnWalk`).
class AdvancementResult {
  const AdvancementResult({
    required this.runsScored,
    required this.scorers,
  });

  final int runsScored;
  final List<Player> scorers;
}

/// Pure-Dart baserunning controller tracking runners on 1B, 2B, 3B, and Home
/// in 3D world coordinates (feet), handling force outs, hit/walk advancement,
/// tag-ups on caught fly balls, and user advance/retreat commands.
class BaserunningController {
  final List<BaseRunner> _runners = <BaseRunner>[];
  final List<BaseRunner> _scoredThisPlay = <BaseRunner>[];
  final List<BaseRunner> _outsThisPlay = <BaseRunner>[];

  bool _flyBallCaught = false;

  /// All active (non-out, non-scored) runners ordered from lead runner to trailing.
  List<BaseRunner> get activeRunners {
    final active = _runners.where((r) => r.isActive).toList()
      ..sort((a, b) => b.baseProgress.compareTo(a.baseProgress));
    return List.unmodifiable(active);
  }

  /// Runners who scored during the current/most recent play.
  List<BaseRunner> get scoredRunnersThisPlay => List.unmodifiable(_scoredThisPlay);

  /// Runners recorded out during the current/most recent play.
  List<BaseRunner> get outRunnersThisPlay => List.unmodifiable(_outsThisPlay);

  int get runsScoredThisPlay => _scoredThisPlay.length;
  int get outsRecordedThisPlay => _outsThisPlay.length;
  bool get flyBallCaught => _flyBallCaught;

  /// Returns the active runner occupying [base] (within `0.15` base tolerance),
  /// or `null` if unoccupied.
  BaseRunner? runnerOn(Base base) {
    final target = base.indexValue.toDouble();
    for (final r in _runners) {
      if (r.isActive && (r.baseProgress - target).abs() <= 0.15) {
        return r;
      }
    }
    return null;
  }

  bool get hasRunnerOnFirst => runnerOn(Base.first) != null;
  bool get hasRunnerOnSecond => runnerOn(Base.second) != null;
  bool get hasRunnerOnThird => runnerOn(Base.third) != null;

  /// Clears all runners (e.g., at the end of a half-inning).
  void clearBases() {
    _runners.clear();
    _scoredThisPlay.clear();
    _outsThisPlay.clear();
    _flyBallCaught = false;
  }

  /// Places [player] directly on [base] (`first`, `second`, or `third`).
  /// Replaces any existing runner on that exact base.
  BaseRunner placeRunner(Base base, Player player) {
    if (base == Base.home) {
      throw ArgumentError('Use startPlayWithBatter() to spawn a batter at home.');
    }
    _runners.removeWhere(
      (r) => r.isActive && (r.baseProgress - base.indexValue).abs() <= 0.15,
    );
    final runner = BaseRunner(
      player: player,
      originBase: base,
      baseProgress: base.indexValue.toDouble(),
      targetBaseProgress: base.indexValue.toDouble(),
    );
    _runners.add(runner);
    return runner;
  }

  /// Starts a live baserunning play by spawning [batter] at Home plate (`0.0`)
  /// and calculating exact baseball force statuses for existing runners.
  ///
  /// - When [isFlyBall] is `false` (grounder/liner), forced runners immediately
  ///   sprint to their next base.
  /// - When [isFlyBall] is `true`, existing runners hold on their [originBase]
  ///   with `mustTagUp = true` until the catch or drop is resolved.
  BaseRunner startPlayWithBatter(Player batter, {bool isFlyBall = false}) {
    _prepareNewPlay();

    final onFirst = hasRunnerOnFirst;
    final onSecond = hasRunnerOnSecond;

    for (final r in _runners.where((r) => r.isActive)) {
      final baseIdx = r.baseProgress.round().clamp(1, 3);
      r.originBase = Base.fromIndex(baseIdx);
      r.baseProgress = baseIdx.toDouble();
      r.targetBaseProgress = baseIdx.toDouble();

      // Standard baseball force rules: contiguous occupancy from 1B onward.
      final forced = switch (baseIdx) {
        1 => true,
        2 => onFirst,
        3 => onFirst && onSecond,
        _ => false,
      };
      r.isForced = forced;
      r.mustTagUp = isFlyBall;
      r.isTaggedUp = !isFlyBall;

      if (!isFlyBall && forced) {
        r.targetBaseProgress = (baseIdx + 1).toDouble();
      }
    }

    final batterRunner = BaseRunner(
      player: batter,
      originBase: Base.home,
      baseProgress: 0.0,
      targetBaseProgress: 1.0,
      isForced: true,
      mustTagUp: false,
      isTaggedUp: true,
    );
    _runners.add(batterRunner);
    return batterRunner;
  }

  /// Advances the batter and forced runners on a 4-ball walk.
  ///
  /// Only contiguous runners forced from 1st base advance; unforced runners
  /// (e.g., runner on 2B with 1B empty) remain on their base.
  AdvancementResult advanceOnWalk(Player batter) {
    _prepareNewPlay();

    final r1 = runnerOn(Base.first);
    final r2 = runnerOn(Base.second);
    final r3 = runnerOn(Base.third);

    final scorers = <Player>[];

    if (r1 != null && r2 != null && r3 != null) {
      // Bases loaded walk forces 3B home!
      _scoreRunner(r3);
      scorers.add(r3.player);
    }
    if (r1 != null && r2 != null) {
      _snapRunnerToBase(r2, Base.third);
    }
    if (r1 != null) {
      _snapRunnerToBase(r1, Base.second);
    }

    final batterRunner = BaseRunner(
      player: batter,
      originBase: Base.first,
      baseProgress: 1.0,
      targetBaseProgress: 1.0,
    );
    _runners.add(batterRunner);
    _pruneFinishedRunners();

    return AdvancementResult(runsScored: scorers.length, scorers: scorers);
  }

  /// Immediately advances all existing runners and [batter] for a [hitType]
  /// (`single`, `doubleHit`, `triple`, or `homeRun`).
  AdvancementResult advanceOnHit(HitType hitType, Player batter) {
    _prepareNewPlay();
    final advance = hitType.basesAdvanced;
    final scorers = <Player>[];

    // Advance lead runners first so ordering stays clean.
    for (final r in activeRunners) {
      final dest = r.baseProgress.round() + advance;
      if (dest >= 4) {
        _scoreRunner(r);
        scorers.add(r.player);
      } else {
        _snapRunnerToBase(r, Base.fromIndex(dest));
      }
    }

    // Advance batter.
    if (advance >= 4) {
      final batterRunner = BaseRunner(
        player: batter,
        originBase: Base.home,
        baseProgress: 4.0,
        targetBaseProgress: 4.0,
      );
      _runners.add(batterRunner);
      _scoreRunner(batterRunner);
      scorers.add(batter);
    } else {
      final destBase = Base.fromIndex(advance);
      _runners.add(
        BaseRunner(
          player: batter,
          originBase: destBase,
          baseProgress: destBase.indexValue.toDouble(),
          targetBaseProgress: destBase.indexValue.toDouble(),
        ),
      );
    }

    _pruneFinishedRunners();
    return AdvancementResult(runsScored: scorers.length, scorers: scorers);
  }

  /// Resolves a caught fly ball:
  /// - Calls the batter-runner out.
  /// - Removes force obligations from all existing runners.
  /// - Marks runners standing on their [originBase] as legally tagged up so they
  ///   can advance (e.g., sacrifice fly). Runners who left early retain
  ///   `mustTagUp = true` and are vulnerable to [appealTagUpOutAt].
  void onFlyBallCaught() {
    _flyBallCaught = true;

    for (final r in _runners.where((r) => r.isActive)) {
      if (r.originBase == Base.home) {
        _recordOut(r);
        continue;
      }

      r.isForced = false;
      final atOrigin = (r.baseProgress - r.originBase.indexValue).abs() <= 0.08;
      if (atOrigin) {
        r.baseProgress = r.originBase.indexValue.toDouble();
        r.targetBaseProgress = r.originBase.indexValue.toDouble();
        r.isTaggedUp = true;
        r.mustTagUp = false;
      } else {
        r.isTaggedUp = false;
        r.mustTagUp = true;
      }
    }
  }

  /// Resolves an appeal play at [base] against a runner who left [originBase]
  /// before a fly ball was caught and has not yet returned to retouch it.
  bool appealTagUpOutAt(Base base) {
    if (!_flyBallCaught) {
      return false;
    }
    for (final r in _runners.where((r) => r.isActive)) {
      if (r.originBase == base && r.mustTagUp && !r.isTaggedUp) {
        _recordOut(r);
        return true;
      }
    }
    return false;
  }

  /// Attempts a **force out** at [base] (`first`, `second`, `third`, or `home`).
  ///
  /// Succeeds and records an out if an active runner is forced to reach [base]
  /// and has not yet arrived there. Also removes force from any lead runner
  /// whose trailing force was broken (e.g., throwing out batter at 1B removes
  /// force on others if applicable).
  bool attemptForceOutAt(Base base) {
    final targetIdx = base == Base.home ? 4 : base.indexValue;

    for (final r in _runners.where((r) => r.isActive)) {
      if (r.isForced &&
          r.forcedBaseIndex == targetIdx &&
          r.baseProgress < targetIdx - 1e-4) {
        _recordOut(r);
        _recomputeForceAfterOut(outOriginBaseIndex: r.originBase.indexValue);
        return true;
      }
    }
    return false;
  }

  /// Attempts a **tag out** against any active runner caught between bases
  /// near [base] (not safely standing on any base).
  bool attemptTagOutNear(Base base, {double toleranceBases = 0.45}) {
    final targetIdx = base == Base.home ? 4.0 : base.indexValue.toDouble();
    for (final r in _runners.where((r) => r.isActive)) {
      if (!r.isStandingOnBase && (r.baseProgress - targetIdx).abs() <= toleranceBases) {
        _recordOut(r);
        return true;
      }
    }
    return false;
  }

  /// User command: sends all active runners forward toward the next base.
  ///
  /// Runners who left early on a caught fly ball (`mustTagUp == true` after catch)
  /// must retouch their origin base before advancing.
  void advanceAll() {
    for (final r in activeRunners) {
      advanceRunner(r);
    }
  }

  /// User command: advances an individual [runner] one base forward (up to Home `4.0`).
  void advanceRunner(BaseRunner runner) {
    if (!runner.isActive) {
      return;
    }
    if (_flyBallCaught && runner.mustTagUp && !runner.isTaggedUp) {
      // Must return to retouch origin base first.
      runner.targetBaseProgress = runner.originBase.indexValue.toDouble();
      return;
    }
    final nextTarget = math.min(4.0, runner.targetBaseProgress.floor() + 1.0);
    runner.targetBaseProgress = math.max(runner.targetBaseProgress, nextTarget);
  }

  /// User command: orders all non-forced active runners to retreat toward their
  /// previous or origin base.
  void retreatAll() {
    // Retreat trailing runners first so lead runners don't block them.
    final trailingFirst = activeRunners.reversed.toList();
    for (final r in trailingFirst) {
      retreatRunner(r);
    }
  }

  /// User command: orders an individual [runner] to retreat toward the previous
  /// base (or [originBase] if needing to tag up). Forced runners cannot retreat
  /// past their required base unless the force was removed.
  void retreatRunner(BaseRunner runner) {
    if (!runner.isActive || runner.isForced) {
      return;
    }
    if (runner.mustTagUp && !runner.isTaggedUp) {
      runner.targetBaseProgress = runner.originBase.indexValue.toDouble();
      return;
    }
    final floorBase = runner.baseProgress.floor().toDouble();
    final minBase = math.max(1.0, runner.originBase.indexValue.toDouble());
    if ((runner.baseProgress - floorBase).abs() <= 1e-4) {
      runner.targetBaseProgress = math.max(minBase, floorBase - 1.0);
    } else {
      runner.targetBaseProgress = math.max(minBase, floorBase);
    }
  }

  /// Steps all active baserunners along the basepaths by [dt] seconds according
  /// to each player's [Player.sprintSpeedFps].
  void update(double dt) {
    if (dt < 0.0) {
      throw ArgumentError.value(dt, 'dt', 'Time step must be non-negative.');
    }
    if (dt == 0.0) {
      return;
    }

    // Update lead runners first so trailing runners respect spacing and never pass.
    final ordered = activeRunners;
    for (var i = 0; i < ordered.length; i++) {
      final runner = ordered[i];
      final diff = runner.targetBaseProgress - runner.baseProgress;
      if (diff.abs() <= 1e-6) {
        runner.baseProgress = runner.targetBaseProgress;
      } else {
        final basesPerSec = runner.player.sprintSpeedFps / Base.basePathLengthFt;
        final step = math.min(diff.abs(), basesPerSec * dt);
        var nextProgress = runner.baseProgress + (diff > 0 ? step : -step);

        // Prevent passing the lead runner ahead on the basepaths.
        if (i > 0 && ordered[i - 1].isActive && diff > 0) {
          final maxAllowed = ordered[i - 1].baseProgress - 0.12;
          if (nextProgress > maxAllowed) {
            nextProgress = math.max(runner.baseProgress, maxAllowed);
          }
        }
        runner.baseProgress = nextProgress.clamp(0.0, 4.0);
      }

      // Check retouch for tag-up after a fly ball catch.
      if (_flyBallCaught &&
          runner.mustTagUp &&
          !runner.isTaggedUp &&
          (runner.baseProgress - runner.originBase.indexValue).abs() <= 0.05) {
        runner.isTaggedUp = true;
        runner.mustTagUp = false;
      }

      // Clear force once the forced base is reached.
      final forcedIdx = runner.forcedBaseIndex;
      if (forcedIdx != null && runner.baseProgress >= forcedIdx - 1e-4) {
        runner.isForced = false;
      }

      // Check scoring at Home plate (baseProgress >= 4.0).
      if (runner.baseProgress >= 4.0 - 1e-4) {
        if (!(_flyBallCaught && runner.mustTagUp && !runner.isTaggedUp)) {
          _scoreRunner(runner);
        }
      }
    }
  }

  /// Scores every currently active runner (including the batter on a live play),
  /// used when a batted ball clears the outfield fence for a Home Run.
  int scoreAllActiveRunners() {
    var scored = 0;
    for (final r in activeRunners) {
      _scoreRunner(r);
      scored++;
    }
    return scored;
  }

  /// Finalizes a completed play, snapping settled runners onto their occupied
  /// bases as fresh [originBase] positions for the next at-bat.
  void finishPlay() {
    for (final r in _runners.where((r) => r.isActive)) {
      final settledIdx = r.baseProgress.round().clamp(1, 3);
      _snapRunnerToBase(r, Base.fromIndex(settledIdx));
    }
    _pruneFinishedRunners();
    _flyBallCaught = false;
  }

  void _prepareNewPlay() {
    _scoredThisPlay.clear();
    _outsThisPlay.clear();
    _flyBallCaught = false;
    _pruneFinishedRunners();
  }

  void _snapRunnerToBase(BaseRunner runner, Base base) {
    runner.originBase = base;
    runner.baseProgress = base.indexValue.toDouble();
    runner.targetBaseProgress = base.indexValue.toDouble();
    runner.isForced = false;
    runner.mustTagUp = false;
    runner.isTaggedUp = true;
  }

  void _scoreRunner(BaseRunner runner) {
    if (runner.hasScored || runner.isOut) {
      return;
    }
    runner.baseProgress = 4.0;
    runner.targetBaseProgress = 4.0;
    runner.hasScored = true;
    runner.isForced = false;
    _scoredThisPlay.add(runner);
  }

  void _recordOut(BaseRunner runner) {
    if (runner.isOut || runner.hasScored) {
      return;
    }
    runner.isOut = true;
    runner.isForced = false;
    _outsThisPlay.add(runner);
  }

  void _recomputeForceAfterOut({required int outOriginBaseIndex}) {
    // Once a trailing runner (e.g., batter from 0 or 1B runner from 1) is put out,
    // any runner ahead of them is no longer forced.
    for (final r in _runners.where((r) => r.isActive)) {
      if (r.originBase.indexValue > outOriginBaseIndex) {
        r.isForced = false;
      }
    }
  }

  void _pruneFinishedRunners() {
    _runners.removeWhere((r) => !r.isActive);
  }
}

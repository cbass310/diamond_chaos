import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import 'ballpark_renderer.dart';
import 'baseball_component.dart';
import 'batter_component.dart';
import 'field_projection.dart';
import 'pitcher_component.dart';

/// Immutable snapshot of game/at-bat state pushed from [DiamondChaosGame] to
/// Flutter HUD overlays.
class GameHudState {
  const GameHudState({
    required this.phase,
    required this.isWindingUp,
    required this.selectedPitch,
    required this.pitchMeterValue,
    required this.lastPitchAccuracy,
    required this.balls,
    required this.strikes,
    required this.outs,
    required this.inning,
    required this.runs,
    required this.hits,
    required this.homeRuns,
    required this.reticleX,
    required this.reticleZ,
    required this.lastSwing,
    required this.lastHitDistanceFt,
    required this.isHomeRun,
    required this.resultBanner,
    required this.resultDetail,
  });

  final AtBatPhase phase;
  final bool isWindingUp;
  final PitchType selectedPitch;

  /// Live oscillating pitch timing/accuracy meter (`0.0..1.0`, sweet spot `0.5`).
  final double pitchMeterValue;

  /// Locked accuracy (`0.0..1.0`, where `1.0` is dead center) of the most recent pitch.
  final double? lastPitchAccuracy;

  final int balls;
  final int strikes;
  final int outs;
  final int inning;
  final int runs;
  final int hits;
  final int homeRuns;

  /// Current batting reticle position in world feet at home plate (`y = 0`).
  final double reticleX;
  final double reticleZ;

  final SwingResult? lastSwing;
  final double? lastHitDistanceFt;
  final bool isHomeRun;
  final String? resultBanner;
  final String? resultDetail;

  bool get canSelectPitch =>
      phase == AtBatPhase.selectingPitch && !isWindingUp;

  bool get canAdvancePitch => phase == AtBatPhase.deadBall;
}

/// Core Flame game assembling the retro stadium renderer, 3D baseball,
/// pitcher/batter sprites, and driving [AtBatController] in [update].
class DiamondChaosGame extends FlameGame {
  DiamondChaosGame({
    BallparkConfig? ballparkConfig,
    AtBatController? controller,
    this.windupDuration = 0.32,
    this.autoAdvanceDelay = 3.0,
    this.pitchMeterSpeed = 2.6,
  }) : ballparkConfig = ballparkConfig ?? const BallparkConfig(),
       controller = controller ?? AtBatController() {
    projection = FieldProjection(viewportSize: Vector2(1280, 720));
    hudState = ValueNotifier<GameHudState>(_buildHudSnapshot());
  }

  /// Registered overlay identifiers for [GameWidget.overlayBuilderMap].
  static const String scorebugOverlay = 'scorebug';
  static const String pitchSelectorOverlay = 'pitchSelector';
  static const String battingControlsOverlay = 'battingControls';

  /// Active stadium configuration used for rendering and home-run detection.
  final BallparkConfig ballparkConfig;

  /// Pure-Dart baseball simulation controller.
  final AtBatController controller;

  /// Duration of pitcher windup before ball release (seconds).
  final double windupDuration;

  /// Optional auto-advance delay in `deadBall` before returning to `selectingPitch`.
  /// Set to `null` to disable auto-advance.
  final double? autoAdvanceDelay;

  /// Oscillation angular speed of the pitch timing/accuracy meter (rad/s).
  final double pitchMeterSpeed;

  late final FieldProjection projection;
  late final BallparkRenderer ballparkRenderer;
  late final BaseballComponent baseballComponent;
  late final PitcherComponent pitcherComponent;
  late final BatterComponent batterComponent;

  /// Reactive HUD state consumed by Flutter overlays.
  late final ValueNotifier<GameHudState> hudState;

  PitchType _selectedPitch = PitchType.fourSeamFastball;
  double _pitchMeterPhase = 0.0;
  double _pitchMeterValue = 0.5;
  double? _lastPitchAccuracy;

  bool _isWindingUp = false;
  double _windupElapsed = 0.0;
  double _pendingTargetX = 0.0;
  double _pendingTargetZ = 2.5;

  int _outs = 0;
  int _inning = 1;
  int _runs = 0;
  int _hits = 0;
  int _homeRuns = 0;

  SwingResult? _lastSwing;
  double? _lastHitDistanceFt;
  bool _isHomeRun = false;
  bool _playResolved = false;
  String? _resultBanner;
  String? _resultDetail;
  double _deadBallElapsed = 0.0;

  PitchType get selectedPitch => _selectedPitch;
  int get outs => _outs;
  int get inning => _inning;
  int get runs => _runs;
  int get hits => _hits;
  int get homeRuns => _homeRuns;
  bool get isWindingUp => _isWindingUp;
  bool get isHomeRun => _isHomeRun;

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    if (size.x > 0.0 && size.y > 0.0) {
      projection.updateViewport(size);
    }

    ballparkRenderer = BallparkRenderer(
      config: ballparkConfig,
      strikeZone: controller.strikeZone,
      projection: projection,
      size: size.x > 0.0 && size.y > 0.0 ? size.clone() : Vector2(1280, 720),
    );

    pitcherComponent = PitcherComponent(projection: projection);

    batterComponent = BatterComponent(
      projection: projection,
      handedness: controller.batterHandedness,
    );

    baseballComponent = BaseballComponent(
      projection: projection,
      ball: controller.ball,
      isVisibleCallback: () =>
          controller.phase == AtBatPhase.pitchInFlight ||
          controller.phase == AtBatPhase.ballInPlay,
    );

    await addAll([
      ballparkRenderer,
      pitcherComponent,
      batterComponent,
      baseballComponent,
    ]);

    _publishHud();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (size.x > 0.0 && size.y > 0.0) {
      projection.updateViewport(size);
    }
  }

  @override
  void onRemove() {
    hudState.dispose();
    super.onRemove();
  }

  /// Selects the next pitch type to throw.
  void selectPitch(PitchType pitchType) {
    _selectedPitch = pitchType;
    _publishHud();
  }

  /// Moves the batting reticle directly to world coordinates `(x, z)` in feet,
  /// clamped cleanly around the strike zone.
  void moveReticleWorld(double x, double z) {
    final clampedX = x.clamp(-1.6, 1.6);
    final clampedZ = z.clamp(0.8, 4.2);
    controller.setReticle(clampedX, clampedZ);
    _publishHud();
  }

  /// Nudges the batting reticle by `(dxFt, dzFt)` in world feet (for keyboard).
  void moveReticleByDelta(double dxFt, double dzFt) {
    moveReticleWorld(controller.reticleX + dxFt, controller.reticleZ + dzFt);
  }

  /// Maps a 2D screen [localPosition] (in game widget pixels) onto the
  /// strike-zone plane (`y = 0`) and updates the batting reticle.
  void moveReticleToScreenOffset(ui.Offset localPosition) {
    final world = projection.unprojectToPlaneY(
      Vector2(localPosition.dx, localPosition.dy),
      y: 0.0,
    );
    moveReticleWorld(world.x, world.z);
  }

  /// Begins the pitcher windup and locks the current timing/accuracy meter.
  ///
  /// Optional [targetX] and [targetZ] override meter-derived strike-zone targeting.
  void startPitch({double? targetX, double? targetZ}) {
    if (controller.phase != AtBatPhase.selectingPitch || _isWindingUp) {
      return;
    }

    final meterOffset = _pitchMeterValue - 0.5; // -0.5 .. +0.5
    final accuracy = (1.0 - (meterOffset.abs() * 2.0)).clamp(0.0, 1.0);
    _lastPitchAccuracy = accuracy;

    // Dead-center meter throws a laser right to the heart of the strike zone;
    // off-center meter drifts across or slightly outside the zone.
    _pendingTargetX = targetX ?? (meterOffset * 1.6);
    _pendingTargetZ =
        targetZ ??
        (controller.strikeZone.centerZ +
            (_selectedPitch.index.isEven ? -1.0 : 1.0) * meterOffset * 0.85);

    _resultBanner = null;
    _resultDetail = null;
    _isHomeRun = false;
    _playResolved = false;
    _lastHitDistanceFt = null;
    _deadBallElapsed = 0.0;

    if (isMounted) {
      baseballComponent.clearTrail();
      batterComponent.resetToIdle();
    }

    if (windupDuration <= 0.0) {
      _releasePitch();
    } else {
      _isWindingUp = true;
      _windupElapsed = 0.0;
      if (isMounted) {
        pitcherComponent.triggerWindup(duration: windupDuration);
      }
      _publishHud();
    }
  }

  void _releasePitch() {
    _isWindingUp = false;
    _windupElapsed = 0.0;
    controller.throwPitch(
      pitchType: _selectedPitch,
      targetX: _pendingTargetX,
      targetZ: _pendingTargetZ,
    );
    if (isMounted) {
      pitcherComponent.triggerFollowThrough();
    }
    _publishHud();
  }

  /// Triggers a batter swing (`powerSwing: false` = Contact, `true` = Power).
  ///
  /// Always triggers the batter sprite swing animation. If a pitch is currently
  /// in flight, resolves contact via [AtBatController.swing].
  SwingResult? triggerSwing({bool powerSwing = false}) {
    if (isMounted) {
      batterComponent.triggerSwing(powerSwing: powerSwing);
    }

    if (controller.phase != AtBatPhase.pitchInFlight) {
      return null;
    }

    final result = controller.swing(powerSwing: powerSwing);
    _lastSwing = result;

    if (!result.contactMade) {
      _deadBallElapsed = 0.0;
      if (controller.outcome == AtBatOutcome.strikeout) {
        _recordOut();
        _resultBanner = 'STRIKEOUT!';
        _resultDetail = 'SWINGING • ${_formatTimingLabel(result.timingError)}';
      } else {
        _resultBanner = 'SWING & MISS';
        _resultDetail = _formatTimingLabel(result.timingError);
      }
    } else if (result.isFoul) {
      _deadBallElapsed = 0.0;
      _resultBanner = 'FOUL BALL';
      _resultDetail =
          '${result.exitVelocityMph!.toStringAsFixed(1)} MPH • '
          '${_formatTimingLabel(result.timingError)}';
    } else {
      // Fair ball in play!
      _isHomeRun = false;
      _playResolved = false;
      _lastHitDistanceFt = 0.0;
      _resultBanner = 'IN PLAY!';
      _resultDetail =
          '${result.exitVelocityMph!.toStringAsFixed(1)} MPH • '
          '${result.launchAngleDeg!.toStringAsFixed(1)}°';
    }

    _publishHud();
    return result;
  }

  /// Advances from `deadBall` back to `selectingPitch` for the next pitch/at-bat.
  void advanceToNextPitch() {
    if (controller.phase != AtBatPhase.deadBall) {
      return;
    }

    controller.prepareNextPitch();
    _deadBallElapsed = 0.0;
    _isHomeRun = false;
    _playResolved = false;
    _resultBanner = null;
    _resultDetail = null;

    if (isMounted) {
      baseballComponent.clearTrail();
      pitcherComponent.resetToIdle();
      batterComponent.resetToIdle();
    }

    _publishHud();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0.0) {
      return;
    }

    // 1. Oscillate pitch timing/accuracy meter while selecting pitch.
    if (controller.phase == AtBatPhase.selectingPitch && !_isWindingUp) {
      _pitchMeterPhase += dt * pitchMeterSpeed;
      _pitchMeterValue = 0.5 + 0.5 * math.sin(_pitchMeterPhase);
      _publishHud();
      return;
    }

    // 2. Progress pitcher windup into pitch release.
    if (_isWindingUp) {
      _windupElapsed += dt;
      if (_windupElapsed >= windupDuration) {
        _releasePitch();
      }
      return;
    }

    // 3. Drive AtBatController simulation in fixed substeps for accuracy.
    final prevPhase = controller.phase;
    controller.update(dt);
    final nextPhase = controller.phase;

    // 4. Detect taken pitch (pitchInFlight -> deadBall without a swing).
    if (prevPhase == AtBatPhase.pitchInFlight && nextPhase == AtBatPhase.deadBall) {
      _deadBallElapsed = 0.0;
      switch (controller.lastEvent) {
        case PitchEvent.calledStrike:
          if (controller.outcome == AtBatOutcome.strikeout) {
            _recordOut();
            _resultBanner = 'STRIKEOUT!';
            _resultDetail = 'CALLED STRIKE THREE';
          } else {
            _resultBanner = 'CALLED STRIKE';
            _resultDetail = '${controller.balls}-${controller.strikes} COUNT';
          }
        case PitchEvent.calledBall:
          if (controller.outcome == AtBatOutcome.walk) {
            _resultBanner = 'WALK!';
            _resultDetail = 'BALL FOUR — TAKE YOUR BASE';
          } else {
            _resultBanner = 'BALL';
            _resultDetail = '${controller.balls}-${controller.strikes} COUNT';
          }
        case PitchEvent.none:
        case PitchEvent.swingingStrike:
        case PitchEvent.foulBall:
        case PitchEvent.fairContact:
          break;
      }
      _publishHud();
      return;
    }

    // 5. Monitor batted ball in play for live distance and Home Run detection.
    if (prevPhase == AtBatPhase.ballInPlay) {
      final pos = controller.ball.position;
      final horizDist = math.sqrt(pos.x * pos.x + pos.y * pos.y);
      _lastHitDistanceFt = math.max(_lastHitDistanceFt ?? 0.0, horizDist);

      if (!_isHomeRun &&
          controller.ball.bounceCount == 0 &&
          ballparkConfig.isHomeRun(pos.x, pos.y, pos.z)) {
        _isHomeRun = true;
        _playResolved = true;
        _homeRuns++;
        _hits++;
        _runs++;
        _resultBanner = 'HOME RUN!';
        _resultDetail = _formatBattedBallDetail(_lastHitDistanceFt!);
      }

      if (_isHomeRun &&
          (controller.ball.bounceCount > 0 ||
              horizDist > ballparkConfig.centerFieldDistance + 75.0)) {
        _resultDetail = _formatBattedBallDetail(_lastHitDistanceFt!);
        controller.endPlay();
        _deadBallElapsed = 0.0;
      } else if (controller.phase == AtBatPhase.deadBall && !_playResolved) {
        _resolveFairBallInPlay();
        _deadBallElapsed = 0.0;
      }

      _publishHud();
      return;
    }

    // 6. Auto-advance from deadBall back to selectingPitch after delay.
    if (nextPhase == AtBatPhase.deadBall && autoAdvanceDelay != null) {
      _deadBallElapsed += dt;
      if (_deadBallElapsed >= autoAdvanceDelay!) {
        advanceToNextPitch();
      }
    }
  }

  void _resolveFairBallInPlay() {
    _playResolved = true;
    final dist = _lastHitDistanceFt ?? 0.0;
    final swing = _lastSwing;
    final launch = swing?.launchAngleDeg ?? 0.0;
    final exitVelo = swing?.exitVelocityMph ?? 0.0;

    if (launch > 38.0 && dist < 305.0) {
      _recordOut();
      _resultBanner = 'FLY OUT';
    } else if (launch < 5.0 && exitVelo < 75.0) {
      _recordOut();
      _resultBanner = 'GROUND OUT';
    } else if (dist >= 335.0) {
      _hits++;
      _resultBanner = 'TRIPLE!';
    } else if (dist >= 250.0) {
      _hits++;
      _resultBanner = 'DOUBLE!';
    } else {
      _hits++;
      _resultBanner = 'SINGLE!';
    }

    _resultDetail = _formatBattedBallDetail(dist);
  }

  void _recordOut() {
    _outs++;
    if (_outs >= 3) {
      _outs = 0;
      _inning++;
    }
  }

  String _formatBattedBallDetail(double distFt) {
    final swing = _lastSwing;
    if (swing == null ||
        swing.exitVelocityMph == null ||
        swing.launchAngleDeg == null) {
      return '${distFt.round()} FT';
    }
    return '${distFt.round()} FT • '
        '${swing.exitVelocityMph!.toStringAsFixed(1)} MPH • '
        '${swing.launchAngleDeg!.toStringAsFixed(1)}°';
  }

  String _formatTimingLabel(double timingError) {
    if (timingError.abs() <= 0.015) {
      return 'PERFECT TIMING';
    }
    return timingError < 0.0 ? 'EARLY SWING' : 'LATE SWING';
  }

  GameHudState _buildHudSnapshot() => GameHudState(
    phase: controller.phase,
    isWindingUp: _isWindingUp,
    selectedPitch: _selectedPitch,
    pitchMeterValue: _pitchMeterValue,
    lastPitchAccuracy: _lastPitchAccuracy,
    balls: controller.balls,
    strikes: controller.strikes,
    outs: _outs,
    inning: _inning,
    runs: _runs,
    hits: _hits,
    homeRuns: _homeRuns,
    reticleX: controller.reticleX,
    reticleZ: controller.reticleZ,
    lastSwing: _lastSwing,
    lastHitDistanceFt: _lastHitDistanceFt,
    isHomeRun: _isHomeRun,
    resultBanner: _resultBanner,
    resultDetail: _resultDetail,
  );

  void _publishHud() {
    hudState.value = _buildHudSnapshot();
  }
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import 'ballpark_renderer.dart';
import 'baseball_component.dart';
import 'batter_component.dart';
import 'field_projection.dart';
import 'fielder_component.dart';
import 'pitcher_component.dart';

/// Immutable snapshot of game, Hitter's Eye, batting, and fielding state pushed
/// from [DiamondChaosGame] to Flutter HUD overlays.
class GameHudState {
  const GameHudState({
    required this.phase,
    required this.isWindingUp,
    required this.selectedPitch,
    required this.pitchTargetX,
    required this.pitchTargetZ,
    required this.pitchMeterValue,
    required this.lastPitchAccuracy,
    required this.hittersEye,
    required this.batterVision,
    required this.balls,
    required this.strikes,
    required this.outs,
    required this.inning,
    required this.runs,
    required this.hits,
    required this.homeRuns,
    required this.reticleX,
    required this.reticleZ,
    required this.loadAndFireEnabled,
    required this.isBatterLoaded,
    required this.homeRunDerbyMode,
    required this.derbyLongestHrFt,
    required this.assistedFielding,
    required this.fieldingPhase,
    required this.fieldingOutcome,
    required this.activeFielderLabel,
    required this.ballHolderLabel,
    required this.isChargingThrow,
    required this.throwMeterValue,
    required this.lastThrowQuality,
    required this.runnerProgress,
    required this.lastSwing,
    required this.lastHitDistanceFt,
    required this.isHomeRun,
    required this.resultBanner,
    required this.resultDetail,
  });

  final AtBatPhase phase;
  final bool isWindingUp;
  final PitchType selectedPitch;

  /// Pitcher's chosen strike-zone aim spot in feet.
  final double pitchTargetX;
  final double pitchTargetZ;

  /// Live oscillating MVP pitch meter (`0.0..1.0`, sweet spot `0.5`).
  final double pitchMeterValue;

  /// Locked accuracy (`0.0..1.0`) of the most recent thrown pitch.
  final double? lastPitchAccuracy;

  /// Active Hitter's Eye pitch-tell visibility state.
  final HittersEyeState hittersEye;
  final int batterVision;

  final int balls;
  final int strikes;
  final int outs;
  final int inning;
  final int runs;
  final int hits;
  final int homeRuns;

  /// Current batting reticle / directional aim coordinate at home plate (feet).
  final double reticleX;
  final double reticleZ;

  /// MVP Load-and-Fire mode toggle & active coil state.
  final bool loadAndFireEnabled;
  final bool isBatterLoaded;

  /// Home Run Derby practice mode toggle & longest HR record.
  final bool homeRunDerbyMode;
  final int derbyLongestHrFt;

  /// MVP Fielding state & Hold-to-Throw Accuracy Meter.
  final bool assistedFielding;
  final FieldingPhase fieldingPhase;
  final FieldingOutcome fieldingOutcome;
  final String? activeFielderLabel;
  final String? ballHolderLabel;
  final bool isChargingThrow;
  final double throwMeterValue;
  final ThrowQuality? lastThrowQuality;
  final double runnerProgress;

  final SwingResult? lastSwing;
  final double? lastHitDistanceFt;
  final bool isHomeRun;
  final String? resultBanner;
  final String? resultDetail;

  bool get canSelectPitch =>
      phase == AtBatPhase.selectingPitch && !isWindingUp;

  bool get canAdvancePitch => phase == AtBatPhase.deadBall;

  bool get showThrowMeter =>
      fieldingPhase == FieldingPhase.chargingThrow ||
      fieldingPhase == FieldingPhase.throwInFlight;
}

/// Core Flame game combining [BallparkRenderer], [BaseballComponent],
/// [PitcherComponent], [BatterComponent], all 7 [FielderComponent]s, and
/// [BatterRunnerComponent], driving both [AtBatController] and
/// [FieldingController] in [update].
class DiamondChaosGame extends FlameGame {
  DiamondChaosGame({
    BallparkConfig? ballparkConfig,
    AtBatController? controller,
    FieldingController? fieldingController,
    this.windupDuration = 0.32,
    this.autoAdvanceDelay = 3.2,
    this.pitchMeterSpeed = 2.6,
    this._loadAndFireEnabled = false,
    this._homeRunDerbyMode = false,
  }) : ballparkConfig = ballparkConfig ?? const BallparkConfig(),
       controller = controller ?? AtBatController(),
       fieldingController = fieldingController ?? FieldingController() {
    projection = FieldProjection(viewportSize: Vector2(1280, 720));
    _pitchTargetZ = this.controller.strikeZone.centerZ;
    hudState = ValueNotifier<GameHudState>(_buildHudSnapshot());
  }

  /// Registered overlay identifiers for [GameWidget.overlayBuilderMap].
  static const String scorebugOverlay = 'scorebug';
  static const String pitchSelectorOverlay = 'pitchSelector';
  static const String battingControlsOverlay = 'battingControls';
  static const String fieldingOverlay = 'fielding';

  /// Active stadium configuration used for rendering and home-run detection.
  final BallparkConfig ballparkConfig;

  /// Pure-Dart pitching & batting simulation controller.
  final AtBatController controller;

  /// Pure-Dart 7-fielder defensive controller & Hold-to-Throw meter.
  final FieldingController fieldingController;

  /// Duration of pitcher windup before ball release (seconds).
  final double windupDuration;

  /// Optional auto-advance delay in `deadBall` before returning to `selectingPitch`.
  final double? autoAdvanceDelay;

  /// Oscillation angular speed of the MVP pitch meter (rad/s).
  final double pitchMeterSpeed;

  late final FieldProjection projection;
  late final BallparkRenderer ballparkRenderer;
  late final BaseballComponent baseballComponent;
  late final PitcherComponent pitcherComponent;
  late final BatterComponent batterComponent;
  late final List<FielderComponent> fielderComponents;
  late final BatterRunnerComponent runnerComponent;

  /// Reactive HUD state consumed by Flutter overlays.
  late final ValueNotifier<GameHudState> hudState;

  PitchType _selectedPitch = PitchType.fourSeamFastball;
  double _pitchTargetX = 0.0;
  double _pitchTargetZ = 2.5;

  double _pitchMeterPhase = 0.0;
  double _pitchMeterValue = 0.5;
  double? _lastPitchAccuracy;

  bool _loadAndFireEnabled;
  bool _homeRunDerbyMode;
  int _derbyLongestHrFt = 0;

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
  double get pitchTargetX => _pitchTargetX;
  double get pitchTargetZ => _pitchTargetZ;
  bool get loadAndFireEnabled => _loadAndFireEnabled;
  bool get homeRunDerbyMode => _homeRunDerbyMode;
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

    fielderComponents = [
      for (final pos in FielderPosition.values)
        FielderComponent(
          projection: projection,
          fieldingController: fieldingController,
          position: pos,
        ),
    ];

    runnerComponent = BatterRunnerComponent(
      projection: projection,
      fieldingController: fieldingController,
    );

    baseballComponent = BaseballComponent(
      projection: projection,
      ball: controller.ball,
      isVisibleCallback: () =>
          controller.phase == AtBatPhase.pitchInFlight ||
          controller.phase == AtBatPhase.ballInPlay ||
          fieldingController.phase == FieldingPhase.chargingThrow ||
          fieldingController.phase == FieldingPhase.throwInFlight,
      hittersEyeCallback: () => controller.hittersEye,
    );

    await addAll([
      ballparkRenderer,
      ...fielderComponents,
      pitcherComponent,
      runnerComponent,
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

  /// Aims the pitcher's target coordinate `(x, z)` in feet within/around the strike zone.
  void setPitchTarget(double x, double z) {
    _pitchTargetX = x.clamp(-1.25, 1.25);
    _pitchTargetZ = z.clamp(1.1, 3.9);
    _publishHud();
  }

  /// Updates batter Hitter's Eye vision (`0..100`).
  void setBatterVision(int vision) {
    controller.batterVision = vision;
    _publishHud();
  }

  /// Toggles two-step MVP Load-and-Fire batting mode.
  void setLoadAndFire(bool enabled) {
    _loadAndFireEnabled = enabled;
    if (!enabled) {
      controller.cancelLoad();
      if (isMounted && batterComponent.animState == BatterAnimState.loading) {
        batterComponent.resetToIdle();
      }
    }
    _publishHud();
  }

  /// Toggles Home Run Derby practice mode (grooved fastballs, no outs/fielding).
  void setHomeRunDerby(bool enabled) {
    _homeRunDerbyMode = enabled;
    if (enabled) {
      _selectedPitch = PitchType.fourSeamFastball;
      _pitchTargetX = 0.0;
      _pitchTargetZ = controller.strikeZone.centerZ;
      fieldingController.reset();
    }
    _publishHud();
  }

  /// Toggles assisted defensive fielding auto-routing.
  void setAssistedFielding(bool enabled) {
    fieldingController.assistedFielding = enabled;
    _publishHud();
  }

  /// Moves the batting reticle / directional aim directly in world feet.
  void moveReticleWorld(double x, double z) {
    final clampedX = x.clamp(-1.6, 1.6);
    final clampedZ = z.clamp(0.8, 4.2);
    controller.setReticle(clampedX, clampedZ);
    _publishHud();
  }

  /// Nudges the batting reticle (or active fielder when manually fielding).
  void moveReticleByDelta(double dxFt, double dzFt) {
    if (fieldingController.phase == FieldingPhase.trackingBall &&
        !fieldingController.assistedFielding) {
      fieldingController.moveActiveFielder(dxFt * 14.0, dzFt * 14.0);
      _publishHud();
      return;
    }
    moveReticleWorld(controller.reticleX + dxFt, controller.reticleZ + dzFt);
  }

  /// Maps a 2D screen [localPosition] onto the strike-zone plane (`y = 0`).
  void moveReticleToScreenOffset(ui.Offset localPosition) {
    final world = projection.unprojectToPlaneY(
      Vector2(localPosition.dx, localPosition.dy),
      y: 0.0,
    );
    moveReticleWorld(world.x, world.z);
  }

  /// Begins the first step of Load-and-Fire (coiling stride).
  void startBatterLoad() {
    controller.startLoad();
    if (isMounted) {
      batterComponent.triggerLoad();
    }
    _publishHud();
  }

  /// Begins charging the MVP Hold-to-Throw Accuracy Meter (`0.0..1.0`).
  void beginFieldingThrowCharge() {
    fieldingController.beginThrowCharge();
    _publishHud();
  }

  /// Releases the Hold-to-Throw meter and fires the ball to 1st base.
  ThrowQuality? releaseFieldingThrow({double? overrideMeterValue}) {
    final quality = fieldingController.releaseThrow(
      controller.ball,
      overrideMeterValue: overrideMeterValue,
    );
    if (quality != null) {
      _resultBanner = switch (quality) {
        ThrowQuality.underthrow => 'WEAK THROW...',
        ThrowQuality.greenLaser => 'LASER TO 1ST!',
        ThrowQuality.overthrow => 'WILD THROW!',
      };
      _resultDetail = null;
      _publishHud();
    }
    return quality;
  }

  /// Begins the pitcher windup and locks the current MVP Pitch Meter accuracy.
  ///
  /// Optional [targetX] and [targetZ] override meter/aimed strike-zone targeting.
  void startPitch({double? targetX, double? targetZ}) {
    if (controller.phase != AtBatPhase.selectingPitch || _isWindingUp) {
      return;
    }

    if (_homeRunDerbyMode) {
      _selectedPitch = PitchType.fourSeamFastball;
      _lastPitchAccuracy = 1.0;
      _pendingTargetX = targetX ?? 0.0;
      _pendingTargetZ = targetZ ?? controller.strikeZone.centerZ;
    } else {
      final meterOffset = _pitchMeterValue - 0.5; // -0.5 .. +0.5
      final accuracy = (1.0 - (meterOffset.abs() * 2.0)).clamp(0.0, 1.0);
      _lastPitchAccuracy = accuracy;

      // Green center meter hits the pitcher's exact aimed spot; off-center drifts.
      _pendingTargetX = targetX ?? (_pitchTargetX + meterOffset * 1.15);
      _pendingTargetZ =
          targetZ ??
          (_pitchTargetZ +
              (_selectedPitch.index.isEven ? -1.0 : 1.0) * meterOffset * 0.65);
    }

    _resultBanner = null;
    _resultDetail = null;
    _isHomeRun = false;
    _playResolved = false;
    _lastHitDistanceFt = null;
    _deadBallElapsed = 0.0;
    fieldingController.reset();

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

  /// Triggers a batter swing with MVP directional influence and optional
  /// Load-and-Fire timing bonus.
  SwingResult? triggerSwing({
    bool powerSwing = false,
    double? aimX,
    double? aimZ,
  }) {
    if (isMounted) {
      batterComponent.triggerSwing(powerSwing: powerSwing);
    }

    if (controller.phase != AtBatPhase.pitchInFlight) {
      return null;
    }

    // Derive directional pull/push and fly/ground bias from reticle offset
    // unless explicit aimX/aimZ are provided (reticle below center = lift,
    // reticle above center = chop grounder).
    final resolvedAimX =
        aimX ?? (controller.reticleX / 1.4).clamp(-1.0, 1.0);
    final resolvedAimZ =
        aimZ ??
        ((controller.strikeZone.centerZ - controller.reticleZ) / 1.4)
            .clamp(-1.0, 1.0);

    final result = controller.swing(
      powerSwing: powerSwing,
      aimX: resolvedAimX,
      aimZ: resolvedAimZ,
      useLoadAndFire: _loadAndFireEnabled,
    );
    _lastSwing = result;

    if (!result.contactMade) {
      _deadBallElapsed = 0.0;
      if (_homeRunDerbyMode) {
        _resultBanner = 'SWING & MISS';
        _resultDetail = 'DERBY PRACTICE • ${_formatTimingLabel(result.timingError)}';
      } else if (controller.outcome == AtBatOutcome.strikeout) {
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
      final loadTag = result.loadBonus > 0.25 ? ' • LOAD+' : '';
      _resultDetail =
          '${result.exitVelocityMph!.toStringAsFixed(1)} MPH • '
          '${result.launchAngleDeg!.toStringAsFixed(1)}°$loadTag';

      if (!_homeRunDerbyMode) {
        fieldingController.startPlay(controller.ball);
      }
    }

    _publishHud();
    return result;
  }

  /// Advances from `deadBall` back to `selectingPitch` for the next pitch/at-bat.
  void advanceToNextPitch() {
    if (controller.phase != AtBatPhase.deadBall) {
      return;
    }

    if (_homeRunDerbyMode) {
      controller.resetAtBat();
    } else {
      controller.prepareNextPitch();
    }

    fieldingController.reset();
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

    // 1. Oscillate MVP pitch meter while selecting pitch.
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

    // 3. Handle pitch in flight (with live Hitter's Eye updates).
    if (controller.phase == AtBatPhase.pitchInFlight) {
      controller.update(dt);
      if (controller.phase == AtBatPhase.deadBall) {
        _handleTakenPitchResolved();
      }
      _publishHud();
      return;
    }

    // 4. Handle ball in play: Home Run detection + 7-fielder defensive play!
    if (controller.phase == AtBatPhase.ballInPlay) {
      _updateBallInPlay(dt);
      _publishHud();
      return;
    }

    // 5. Auto-advance from deadBall back to selectingPitch after delay.
    if (controller.phase == AtBatPhase.deadBall && autoAdvanceDelay != null) {
      _deadBallElapsed += dt;
      if (_deadBallElapsed >= autoAdvanceDelay!) {
        advanceToNextPitch();
      }
    }
  }

  void _handleTakenPitchResolved() {
    _deadBallElapsed = 0.0;
    if (_homeRunDerbyMode) {
      _resultBanner = 'TAKEN PITCH';
      _resultDetail = 'DERBY PRACTICE';
      return;
    }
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
  }

  void _updateBallInPlay(double dt) {
    final fieldingPhase = fieldingController.phase;

    // While charging or throwing to 1st base, FieldingController owns ball motion.
    if (fieldingPhase == FieldingPhase.chargingThrow ||
        fieldingPhase == FieldingPhase.throwInFlight) {
      fieldingController.update(dt, controller.ball);
      if (fieldingController.phase == FieldingPhase.playResolved) {
        _resolveFieldingOutcome(fieldingController.outcome);
      }
      return;
    }

    // Step batted ball physics via AtBatController.
    controller.update(dt);

    final pos = controller.ball.position;
    final horizDist = math.sqrt(pos.x * pos.x + pos.y * pos.y);
    _lastHitDistanceFt = math.max(_lastHitDistanceFt ?? 0.0, horizDist);

    // Check Home Run via BallparkConfig.isHomeRun before any ground bounce!
    if (!_isHomeRun &&
        controller.ball.bounceCount == 0 &&
        ballparkConfig.isHomeRun(pos.x, pos.y, pos.z)) {
      _isHomeRun = true;
      _playResolved = true;
      _homeRuns++;
      _hits++;
      _runs++;
      fieldingController.reset();
      _derbyLongestHrFt = math.max(_derbyLongestHrFt, _lastHitDistanceFt!.round());
      _resultBanner = 'HOME RUN!';
      _resultDetail = _formatBattedBallDetail(_lastHitDistanceFt!);
    }

    if (_isHomeRun) {
      _derbyLongestHrFt = math.max(_derbyLongestHrFt, _lastHitDistanceFt!.round());
      _resultDetail = _formatBattedBallDetail(_lastHitDistanceFt!);
      if (controller.ball.bounceCount > 0 ||
          horizDist > ballparkConfig.centerFieldDistance + 75.0) {
        controller.endPlay();
        _deadBallElapsed = 0.0;
      }
      return;
    }

    // Drive active defensive pursuit & interception when not in HR Derby mode.
    if (!_homeRunDerbyMode && fieldingController.phase == FieldingPhase.trackingBall) {
      fieldingController.update(dt, controller.ball);
      if (fieldingController.phase == FieldingPhase.chargingThrow) {
        final holder = fieldingController.ballHolder?.label ?? 'INF';
        _resultBanner = 'FIELDED BY $holder — THROW TO 1ST!';
        _resultDetail = 'HOLD [E] OR THROW BUTTON • RELEASE IN GREEN';
        return;
      }
      if (fieldingController.phase == FieldingPhase.playResolved) {
        _resolveFieldingOutcome(fieldingController.outcome);
        return;
      }
    }

    // Fallback when ball settles naturally in play (e.g. Derby or unfielded hit).
    if (controller.phase == AtBatPhase.deadBall && !_playResolved) {
      _resolveUnfieldedBallInPlay();
      _deadBallElapsed = 0.0;
    }
  }

  void _resolveFieldingOutcome(FieldingOutcome outcome) {
    _playResolved = true;
    final dist = _lastHitDistanceFt ?? 0.0;
    final holder = fieldingController.ballHolder?.label ?? 'DEF';

    switch (outcome) {
      case FieldingOutcome.flyOut:
        _recordOut();
        _resultBanner = 'OUT — FLY OUT ($holder)';
        _resultDetail = _formatBattedBallDetail(dist);
      case FieldingOutcome.groundOut:
        _recordOut();
        _resultBanner = 'OUT AT 1ST!';
        _resultDetail = 'CRISP THROW BEATS RUNNER • ${dist.round()} FT';
      case FieldingOutcome.baseHit:
        _hits++;
        _resultBanner = 'BASE HIT!';
        _resultDetail = 'RUNNER SAFE AT 1ST • ${_formatBattedBallDetail(dist)}';
      case FieldingOutcome.overthrowError:
        _hits++;
        _resultBanner = 'OVERTHROW! SAFE!';
        _resultDetail = 'WILD RED-ZONE THROW PAST 1ST BASE';
      case FieldingOutcome.none:
        break;
    }

    controller.endPlay();
    _deadBallElapsed = 0.0;
  }

  void _resolveUnfieldedBallInPlay() {
    _playResolved = true;
    final dist = _lastHitDistanceFt ?? 0.0;
    if (_homeRunDerbyMode) {
      _resultBanner = 'BASE HIT (${dist.round()} FT)';
      _resultDetail = _formatBattedBallDetail(dist);
      return;
    }

    _hits++;
    if (dist >= 335.0) {
      _resultBanner = 'BASE HIT — TRIPLE!';
    } else if (dist >= 250.0) {
      _resultBanner = 'BASE HIT — DOUBLE!';
    } else {
      _resultBanner = 'BASE HIT!';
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
    pitchTargetX: _pitchTargetX,
    pitchTargetZ: _pitchTargetZ,
    pitchMeterValue: _pitchMeterValue,
    lastPitchAccuracy: _lastPitchAccuracy,
    hittersEye: controller.hittersEye,
    batterVision: controller.batterVision,
    balls: controller.balls,
    strikes: controller.strikes,
    outs: _outs,
    inning: _inning,
    runs: _runs,
    hits: _hits,
    homeRuns: _homeRuns,
    reticleX: controller.reticleX,
    reticleZ: controller.reticleZ,
    loadAndFireEnabled: _loadAndFireEnabled,
    isBatterLoaded: controller.isLoaded,
    homeRunDerbyMode: _homeRunDerbyMode,
    derbyLongestHrFt: _derbyLongestHrFt,
    assistedFielding: fieldingController.assistedFielding,
    fieldingPhase: fieldingController.phase,
    fieldingOutcome: fieldingController.outcome,
    activeFielderLabel: fieldingController.activeFielder?.label,
    ballHolderLabel: fieldingController.ballHolder?.label,
    isChargingThrow: fieldingController.isChargingThrow,
    throwMeterValue: fieldingController.throwMeterValue,
    lastThrowQuality: fieldingController.lastThrowQuality,
    runnerProgress: fieldingController.runnerProgress,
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

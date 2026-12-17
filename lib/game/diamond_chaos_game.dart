import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/audio/sound_engine.dart';
import 'package:diamond_chaos/sim/ai_manager.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:diamond_chaos/sim/commentary_engine.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:diamond_chaos/sim/pitch_meter.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

import 'ballpark_renderer.dart';
import 'baseball_component.dart';
import 'baserunner_component.dart';
import 'batter_component.dart';
import 'field_projection.dart';
import 'fielder_component.dart';
import 'mvp_pitch_meter_component.dart';
import 'pitcher_component.dart';
import 'timing_popup_component.dart';

/// Immutable snapshot of game, Hitter's Eye, batting, fielding, baserunning,
/// audio/broadcast, and AI state pushed from [DiamondChaosGame] to Flutter overlays.
class GameHudState {
  const GameHudState({
    required this.phase,
    required this.isWindingUp,
    required this.selectedPitch,
    required this.pitchTargetX,
    required this.pitchTargetZ,
    required this.pitchMeterValue,
    this.pitchMeterStage = PitchMeterStage.idle,
    this.pitchMeterLockedPower = 0.0,
    this.lastPitchMeterResult,
    required this.lastPitchAccuracy,
    required this.hittersEye,
    required this.batterVision,
    required this.balls,
    required this.strikes,
    required this.outs,
    required this.inning,
    required this.halfInning,
    required this.awayTeamAbbr,
    required this.homeTeamAbbr,
    required this.awayTeamColorHex,
    required this.homeTeamColorHex,
    required this.awayScore,
    required this.homeScore,
    required this.isGameOver,
    required this.isWalkOff,
    required this.winner,
    required this.runs,
    required this.hits,
    required this.homeRuns,
    required this.reticleX,
    required this.reticleZ,
    this.directionalAimX = 0.0,
    this.directionalAimZ = 0.0,
    this.lastTimingPopupLabel,
    required this.loadAndFireEnabled,
    required this.isBatterLoaded,
    required this.homeRunDerbyMode,
    required this.derbyLongestHrFt,
    required this.assistedFielding,
    required this.fieldingPhase,
    required this.fieldingOutcome,
    required this.activeFielderLabel,
    required this.ballHolderLabel,
    required this.targetThrowBase,
    required this.isRelayActive,
    required this.relayLeg,
    required this.cutoffFielderLabel,
    required this.isChargingThrow,
    required this.throwMeterValue,
    required this.lastThrowQuality,
    required this.runnerProgress,
    required this.runnerOnFirst,
    required this.runnerOnSecond,
    required this.runnerOnThird,
    required this.cameraBlend,
    required this.cpuPitchingEnabled,
    required this.cpuBattingEnabled,
    required this.broadcastTicker,
    required this.isMuted,
    this.isGamepadConnected = false,
    this.connectedGamepadName,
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

  /// Live 3-click MVP pitch meter needle position (`0.0..1.0`).
  final double pitchMeterValue;

  /// Current stage of the 3-click MVP Pitch Meter (`idle`, `risingPower`, `fallingAccuracy`, `locked`).
  final PitchMeterStage pitchMeterStage;

  /// Power locked on Press 2 (`0.0..1.0`).
  final double pitchMeterLockedPower;

  /// Latest 3-click pitch meter lock evaluation.
  final PitchMeterResult? lastPitchMeterResult;

  /// Locked accuracy (`0.0..1.0`) of the most recent thrown pitch.
  final double? lastPitchAccuracy;

  /// Active Hitter's Eye pitch-tell visibility state.
  final HittersEyeState hittersEye;
  final int batterVision;

  final int balls;
  final int strikes;
  final int outs;
  final int inning;
  final HalfInning halfInning;

  /// Away & Home team broadcast abbreviations, jersey colors, and live score.
  final String awayTeamAbbr;
  final String homeTeamAbbr;
  final int awayTeamColorHex;
  final int homeTeamColorHex;
  final int awayScore;
  final int homeScore;

  /// End-of-game completion flags from [GameController].
  final bool isGameOver;
  final bool isWalkOff;
  final TeamSide? winner;

  final int runs;
  final int hits;
  final int homeRuns;

  /// Current batting reticle / directional aim coordinate at home plate (feet).
  final double reticleX;
  final double reticleZ;

  /// Active held directional hitting influence (`-1..+1` horizontal & vertical).
  final double directionalAimX;
  final double directionalAimZ;

  /// Latest instant swing timing callout (`EARLY`, `PERFECT`, `LATE`).
  final String? lastTimingPopupLabel;

  /// MVP Load-and-Fire mode toggle & active coil state.
  final bool loadAndFireEnabled;
  final bool isBatterLoaded;

  /// Home Run Derby practice mode toggle & longest HR record.
  final bool homeRunDerbyMode;
  final int derbyLongestHrFt;

  /// MVP Fielding state, multi-base throw target, cutoff relay & meter.
  final bool assistedFielding;
  final FieldingPhase fieldingPhase;
  final FieldingOutcome fieldingOutcome;
  final String? activeFielderLabel;
  final String? ballHolderLabel;
  final Base targetThrowBase;
  final bool isRelayActive;
  final int relayLeg;
  final String? cutoffFielderLabel;
  final bool isChargingThrow;
  final double throwMeterValue;
  final ThrowQuality? lastThrowQuality;
  final double runnerProgress;

  /// Current base occupancy indicators.
  final bool runnerOnFirst;
  final bool runnerOnSecond;
  final bool runnerOnThird;

  /// Smooth camera interpolation (`0.0` batting .. `1.0` high broadcast fielding).
  final double cameraBlend;

  /// Optional CPU opponent flags.
  final bool cpuPitchingEnabled;
  final bool cpuBattingEnabled;

  /// Live play-by-play line shown in the Broadcast Ticker.
  final String broadcastTicker;

  /// Whether synthesized ballpark audio is muted.
  final bool isMuted;

  /// Whether a native gamepad controller is currently detected.
  final bool isGamepadConnected;
  final String? connectedGamepadName;

  final SwingResult? lastSwing;
  final double? lastHitDistanceFt;
  final bool isHomeRun;
  final String? resultBanner;
  final String? resultDetail;

  bool get canSelectPitch =>
      phase == AtBatPhase.selectingPitch && !isWindingUp && !isGameOver;

  bool get canAdvancePitch => phase == AtBatPhase.deadBall && !isGameOver;

  bool get showThrowMeter =>
      fieldingPhase == FieldingPhase.chargingThrow ||
      fieldingPhase == FieldingPhase.throwInFlight;
}

/// Core Flame game combining [BallparkRenderer], [BaseballComponent],
/// [PitcherComponent], [BatterComponent], all 7 [FielderComponent]s, and
/// [BaserunnerComponent], driving [AtBatController], [FieldingController],
/// [BaserunningController], [GameController], [AiManager], [SoundEngine],
/// and [CommentaryEngine] in [update].
class DiamondChaosGame extends FlameGame {
  DiamondChaosGame({
    BallparkConfig? ballparkConfig,
    AtBatController? controller,
    FieldingController? fieldingController,
    GameController? gameController,
    AiManager? aiManager,
    SoundEngine? soundEngine,
    CommentaryEngine? commentaryEngine,
    this.onGameOver,
    this.onSolidContactHaptic,
    this.onHomeRunHaptic,
    this.windupDuration = 0.32,
    this.autoAdvanceDelay = 3.2,
    this.pitchMeterSpeed = 2.6,
    this.cpuPitchDelay = 0.55,
    this._loadAndFireEnabled = false,
    this._homeRunDerbyMode = false,
    this._cpuPitchingEnabled = false,
    this._cpuBattingEnabled = false,
  }) : ballparkConfig = ballparkConfig ?? const BallparkConfig(),
       controller = controller ?? AtBatController(),
       gameController = gameController ?? GameController(),
       aiManager = aiManager ?? AiManager(),
       soundEngine = soundEngine ?? RetroSoundEngine(),
       commentaryEngine = commentaryEngine ?? CommentaryEngine() {
    this.fieldingController =
        fieldingController ??
        FieldingController(baserunning: this.gameController.baserunning);
    projection = FieldProjection(viewportSize: Vector2(1280, 720));
    _pitchTargetZ = this.controller.strikeZone.centerZ;
    _broadcastTicker =
        'Play ball! Welcome to ${this.ballparkConfig.name} — step up to the plate!';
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

  /// Pure-Dart 9-inning game controller (teams, linescore, baserunning, fatigue).
  final GameController gameController;

  /// Pure-Dart 7-fielder defensive controller & Hold-to-Throw meter.
  late final FieldingController fieldingController;

  /// Pure-Dart CPU AI manager for pitching, batting, and baserunning.
  final AiManager aiManager;

  /// Synthesized retro ballpark sound effects engine.
  final SoundEngine soundEngine;

  /// Pure-Dart play-by-play commentary generator.
  final CommentaryEngine commentaryEngine;

  /// Optional callback fired once when the 9-inning (or extra-inning) game ends.
  final void Function(GameController gameController, BallparkConfig ballpark)?
  onGameOver;

  /// Optional haptic callback invoked on solid bat contact (exit velocity in MPH).
  void Function(double exitVelocityMph)? onSolidContactHaptic;

  /// Optional haptic callback invoked on Home Runs.
  void Function()? onHomeRunHaptic;

  /// Duration of pitcher windup before ball release (seconds).
  final double windupDuration;

  /// Optional auto-advance delay in `deadBall` before returning to `selectingPitch`.
  final double? autoAdvanceDelay;

  /// Oscillation angular speed of the MVP pitch meter (rad/s).
  final double pitchMeterSpeed;

  /// Delay before CPU pitcher begins windup in `selectingPitch` (seconds).
  final double cpuPitchDelay;

  late final FieldProjection projection;
  late final BallparkRenderer ballparkRenderer;
  late final BaseballComponent baseballComponent;
  late final PitcherComponent pitcherComponent;
  late final BatterComponent batterComponent;
  late final List<FielderComponent> fielderComponents;
  late final BaserunnerComponent baserunnerComponent;
  late final BatterRunnerComponent runnerComponent;
  late final MvpPitchMeterComponent pitchMeterComponent;
  late final TimingPopupComponent timingPopupComponent;

  /// Pure-Dart 3-click MVP Pitch Meter state machine.
  final MvpPitchMeter pitchMeter = MvpPitchMeter();

  /// Reactive HUD state consumed by Flutter overlays.
  late final ValueNotifier<GameHudState> hudState;

  PitchType _selectedPitch = PitchType.fourSeamFastball;
  double _pitchTargetX = 0.0;
  double _pitchTargetZ = 2.5;

  double? _lastPitchAccuracy;
  double _pendingSpeedScale = 1.0;
  double _pendingBreakScale = 1.0;

  double _directionalAimX = 0.0;
  double _directionalAimZ = 0.0;
  String? _lastTimingPopupLabel;

  /// 60ms arcade hit-stop freeze timer + damped screen-shake state on solid contact.
  static const double solidContactHitStopSec = 0.060;
  double _hitStopRemaining = 0.0;
  double _shakeRemaining = 0.0;
  double _shakeDuration = 0.20;
  double _shakeMagnitude = 0.0;
  double _shakeClock = 0.0;

  /// Pre-loaded throw base when the player holds 1/2/3/4 or B/Y/X/A before scoop.
  Base? _heldThrowBase;

  bool _loadAndFireEnabled;
  bool _homeRunDerbyMode;
  int _derbyLongestHrFt = 0;
  int _derbyRuns = 0;
  int _derbyHits = 0;
  int _derbyHomeRuns = 0;

  bool _cpuPitchingEnabled;
  bool _cpuBattingEnabled;
  double _cpuPitchTimer = 0.0;
  CpuSwingPlan? _activeCpuSwingPlan;
  bool _cpuSwingExecuted = false;

  bool _isWindingUp = false;
  double _windupElapsed = 0.0;
  double _pendingTargetX = 0.0;
  double _pendingTargetZ = 2.5;

  SwingResult? _lastSwing;
  double? _lastHitDistanceFt;
  bool _isHomeRun = false;
  bool _playResolved = false;
  bool _barrelCalledThisPlay = false;
  bool _gameOverNotified = false;
  String? _resultBanner;
  String? _resultDetail;
  late String _broadcastTicker;
  int _lastFatigueMilestone = 100;
  double _deadBallElapsed = 0.0;

  bool _isGamepadConnected = false;
  String? _connectedGamepadName;

  BaserunningController get baserunning => gameController.baserunning;

  PitchType get selectedPitch => _selectedPitch;
  double get pitchTargetX => _pitchTargetX;
  double get pitchTargetZ => _pitchTargetZ;
  double get directionalAimX => _directionalAimX;
  double get directionalAimZ => _directionalAimZ;
  String? get lastTimingPopupLabel => _lastTimingPopupLabel;
  double get hitStopRemaining => _hitStopRemaining;
  double get shakeRemaining => _shakeRemaining;
  bool get loadAndFireEnabled => _loadAndFireEnabled;
  bool get homeRunDerbyMode => _homeRunDerbyMode;
  bool get cpuPitchingEnabled => _cpuPitchingEnabled;
  bool get cpuBattingEnabled => _cpuBattingEnabled;
  int get outs => _homeRunDerbyMode ? 0 : gameController.outs;
  int get inning => gameController.inning;
  HalfInning get halfInning => gameController.halfInning;
  int get awayScore => gameController.awayScore;
  int get homeScore => gameController.homeScore;
  bool get isGameOver => !_homeRunDerbyMode && gameController.isGameOver;
  int get runs => _homeRunDerbyMode
      ? _derbyRuns
      : (gameController.awayScore + gameController.homeScore);
  int get hits => _homeRunDerbyMode
      ? _derbyHits
      : (gameController.awayHits + gameController.homeHits);
  int get homeRuns => _homeRunDerbyMode ? _derbyHomeRuns : _totalGameHomeRuns;
  bool get isWindingUp => _isWindingUp;
  bool get isHomeRun => _isHomeRun;
  bool get isMuted => soundEngine.isMuted;
  String get broadcastTicker => _broadcastTicker;
  bool get isGamepadConnected => _isGamepadConnected;
  String? get connectedGamepadName => _connectedGamepadName;

  int get _totalGameHomeRuns {
    final awayHr = gameController
        .teamBoxScore(TeamSide.away)
        .fold<int>(0, (s, b) => s + b.homeRuns);
    final homeHr = gameController
        .teamBoxScore(TeamSide.home)
        .fold<int>(0, (s, b) => s + b.homeRuns);
    return awayHr + homeHr;
  }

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

    ui.Color shadeOf(int hex) => ui.Color.lerp(
          ui.Color(hex),
          const ui.Color(0xFF0A0E17),
          0.32,
        )!;

    pitcherComponent = PitcherComponent(
      projection: projection,
      jerseyColorCallback: () =>
          ui.Color(gameController.fieldingTeam.primaryColorHex),
      jerseyShadowColorCallback: () =>
          shadeOf(gameController.fieldingTeam.primaryColorHex),
      capColorCallback: () =>
          ui.Color(gameController.fieldingTeam.secondaryColorHex),
    );

    batterComponent = BatterComponent(
      projection: projection,
      handedness: controller.batterHandedness,
      jerseyColorCallback: () =>
          ui.Color(gameController.battingTeam.primaryColorHex),
      jerseyShadowColorCallback: () =>
          shadeOf(gameController.battingTeam.primaryColorHex),
      helmetColorCallback: () =>
          ui.Color(gameController.battingTeam.secondaryColorHex),
    );

    fielderComponents = [
      for (final pos in FielderPosition.values)
        FielderComponent(
          projection: projection,
          fieldingController: fieldingController,
          position: pos,
          jerseyColorCallback: () =>
              ui.Color(gameController.fieldingTeam.primaryColorHex),
          jerseyShadowColorCallback: () =>
              shadeOf(gameController.fieldingTeam.primaryColorHex),
          capColorCallback: () =>
              ui.Color(gameController.fieldingTeam.secondaryColorHex),
        ),
    ];

    baserunnerComponent = BaserunnerComponent(
      projection: projection,
      baserunning: baserunning,
      jerseyColorCallback: () =>
          ui.Color(gameController.battingTeam.primaryColorHex),
      helmetColorCallback: () =>
          ui.Color(gameController.battingTeam.secondaryColorHex),
    );

    runnerComponent = BatterRunnerComponent(
      projection: projection,
      fieldingController: fieldingController,
      jerseyColorCallback: () =>
          ui.Color(gameController.battingTeam.primaryColorHex),
      helmetColorCallback: () =>
          ui.Color(gameController.battingTeam.secondaryColorHex),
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

    pitchMeterComponent = MvpPitchMeterComponent(
      projection: projection,
      pitchMeter: pitchMeter,
      selectedPitchCallback: () => _selectedPitch,
      targetPositionCallback: () => (x: _pitchTargetX, z: _pitchTargetZ),
      showAimCursorCallback: () =>
          !_cpuPitchingEnabled &&
          !isGameOver &&
          controller.phase == AtBatPhase.selectingPitch &&
          !_isWindingUp,
      showMeterCallback: () =>
          !_cpuPitchingEnabled &&
          !isGameOver &&
          (pitchMeter.stage != PitchMeterStage.idle) &&
          (controller.phase == AtBatPhase.selectingPitch || _isWindingUp),
    );

    timingPopupComponent = TimingPopupComponent(
      projection: projection,
      handedness: controller.batterHandedness,
    );

    await addAll([
      ballparkRenderer,
      ...fielderComponents,
      baserunnerComponent,
      pitcherComponent,
      runnerComponent,
      batterComponent,
      baseballComponent,
      pitchMeterComponent,
      timingPopupComponent,
    ]);

    _publishHud();
  }

  @override
  void render(ui.Canvas canvas) {
    if (_shakeRemaining > 0.0 && _shakeMagnitude > 0.0) {
      final decay = (_shakeRemaining / math.max(0.01, _shakeDuration))
          .clamp(0.0, 1.0);
      final amp = _shakeMagnitude * decay;
      final dx = math.sin(_shakeClock * 62.0) * amp;
      final dy = math.cos(_shakeClock * 78.0) * amp * 0.75;
      canvas.save();
      canvas.translate(dx, dy);
      super.render(canvas);
      canvas.restore();
      return;
    }
    super.render(canvas);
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
    soundEngine.dispose();
    hudState.dispose();
    super.onRemove();
  }

  /// Mutes or unmutes synthesized ballpark sound effects.
  void setMuted(bool muted) {
    soundEngine.setMuted(muted);
    _publishHud();
  }

  /// Updates controller-connected HUD badge state from [DiamondGamepadController].
  void setGamepadConnection({required bool connected, String? name}) {
    if (_isGamepadConnected == connected && _connectedGamepadName == name) {
      return;
    }
    _isGamepadConnected = connected;
    _connectedGamepadName = name;
    _publishHud();
  }

  /// Handles one press of the 3-Click MVP Pitch Meter (`Enter` / `Space` / `A`):
  /// - **Press 1** (`idle -> risingPower`): starts the curved meter rising beside the pitcher.
  /// - **Press 2** (`risingPower -> fallingAccuracy`): locks power (velocity/break) and drops needle.
  /// - **Press 3** (`fallingAccuracy -> locked`): stops needle in green/yellow/red zone & throws!
  PitchMeterResult? pressPitchMeter() {
    if (isGameOver ||
        controller.phase != AtBatPhase.selectingPitch ||
        _isWindingUp) {
      return null;
    }

    if (_homeRunDerbyMode) {
      startPitch(targetX: 0.0, targetZ: controller.strikeZone.centerZ);
      return null;
    }

    final fatigue = gameController.activePitcherFatigue;
    final tighten = (0.62 + 0.38 * (fatigue.staminaRemaining / 100.0)).clamp(
      0.55,
      1.0,
    );
    final result = pitchMeter.press(fatigueTightenFactor: tighten);
    if (result != null) {
      _launchPitchFromMeterResult(result);
    } else {
      _publishHud();
    }
    return result;
  }

  /// Cancels an active 3-click meter sweep back to idle pitch aiming.
  void cancelPitchMeter() {
    if (pitchMeter.stage != PitchMeterStage.idle && !_isWindingUp) {
      pitchMeter.reset();
      _publishHud();
    }
  }

  /// Legacy helper kept for compatibility — starts Press 1 on the 3-click MVP Pitch Meter.
  void startPitchMeterSweep() {
    if (pitchMeter.stage == PitchMeterStage.idle) {
      pressPitchMeter();
    }
  }

  void _launchPitchFromMeterResult(PitchMeterResult result) {
    _lastPitchAccuracy = result.accuracyScore;
    _pendingSpeedScale = result.speedMultiplier;
    _pendingBreakScale = result.breakMultiplier;
    final resolved = result.resolveTarget(
      aimedX: _pitchTargetX,
      aimedZ: _pitchTargetZ,
      zoneCenterZ: controller.strikeZone.centerZ,
    );
    _beginWindupToTarget(
      targetX: resolved.targetX,
      targetZ: resolved.targetZ,
      keepLockedMeter: true,
    );
  }

  /// Toggles synthesized ballpark audio mute state.
  void toggleMute() {
    soundEngine.toggleMute();
    _publishHud();
  }

  /// Selects the next pitch type to throw (when the pitch meter is idle).
  void selectPitch(PitchType pitchType) {
    if (pitchMeter.isActive) {
      return;
    }
    _selectedPitch = pitchType;
    _publishHud();
  }

  /// Aims the pitcher's target coordinate `(x, z)` in feet within/around the strike zone.
  void setPitchTarget(double x, double z) {
    _pitchTargetX = x.clamp(-1.35, 1.35);
    _pitchTargetZ = z.clamp(1.05, 3.95);
    _publishHud();
  }

  /// Nudges the pitcher's strike-zone aim cursor by `(dxFt, dzFt)` in feet.
  void nudgePitchTarget(double dxFt, double dzFt) {
    if (pitchMeter.isActive) {
      return;
    }
    setPitchTarget(_pitchTargetX + dxFt, _pitchTargetZ + dzFt);
  }

  /// Maps a 2D viewport [localPosition] directly onto the strike-zone pitch target plane.
  void setPitchTargetFromScreenOffset(ui.Offset localPosition) {
    if (pitchMeter.isActive) {
      return;
    }
    final world = projection.unprojectToPlaneY(
      Vector2(localPosition.dx, localPosition.dy),
      y: 0.0,
    );
    setPitchTarget(world.x, world.z);
  }

  /// Updates live directional hitting influence (`aimX`: `-1` left .. `+1` right,
  /// `aimZ`: `-1` grounder .. `+1` fly ball) and nudges the batting reticle
  /// smoothly to reflect the held WASD / Left Stick direction.
  void setDirectionalAim(double aimX, double aimZ) {
    final cx = aimX.clamp(-1.0, 1.0);
    final cz = aimZ.clamp(-1.0, 1.0);
    if ((_directionalAimX - cx).abs() < 1e-4 &&
        (_directionalAimZ - cz).abs() < 1e-4) {
      return;
    }
    _directionalAimX = cx;
    _directionalAimZ = cz;
    // Reflect directional push subtly in reticle position over the strike zone
    // so contact physics align with where the hitter is aiming.
    controller.setReticle(
      cx * 0.42,
      controller.strikeZone.centerZ + cz * 0.42,
    );
    _publishHud();
  }

  /// Holds a base-throw input (`1B`/`2B`/`3B`/`Home`) during `ballInPlay`:
  /// pre-selects that target base and starts charging immediately once fielded.
  void holdThrowButton(Base targetBase) {
    _heldThrowBase = targetBase;
    fieldingController.selectThrowTarget(targetBase);
    if (fieldingController.phase == FieldingPhase.chargingThrow &&
        !fieldingController.isChargingThrow) {
      fieldingController.beginThrowCharge(targetBase: targetBase);
    }
    _publishHud();
  }

  /// Releases a held base-throw input, firing the throw if the meter is charging.
  ThrowQuality? releaseThrowButton(Base targetBase) {
    if (_heldThrowBase == targetBase) {
      _heldThrowBase = null;
    }
    if (fieldingController.phase == FieldingPhase.chargingThrow &&
        fieldingController.isChargingThrow) {
      return releaseFieldingThrow(targetBase: targetBase);
    }
    return null;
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

  /// Enables or disables automatic CPU pitching.
  void setCpuPitching(bool enabled) {
    _cpuPitchingEnabled = enabled;
    _cpuPitchTimer = 0.0;
    _publishHud();
  }

  /// Enables or disables automatic CPU batting and baserunning.
  void setCpuBatting(bool enabled) {
    _cpuBattingEnabled = enabled;
    _activeCpuSwingPlan = null;
    _cpuSwingExecuted = false;
    _publishHud();
  }

  /// Selects which base (`1B`, `2B`, `3B`, or `Home`) fielders will throw to.
  void selectThrowTarget(Base base) {
    fieldingController.selectThrowTarget(base);
    _publishHud();
  }

  /// Commands all active baserunners to advance one base.
  void advanceBaserunners() {
    baserunning.advanceAll();
    _publishHud();
  }

  /// Commands all non-forced active baserunners to retreat.
  void retreatBaserunners() {
    baserunning.retreatAll();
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

  /// Begins charging the MVP Hold-to-Throw Accuracy Meter (`0.0..1.0`),
  /// optionally selecting [targetBase] (`1B`, `2B`, `3B`, or `Home`).
  void beginFieldingThrowCharge({Base? targetBase}) {
    fieldingController.beginThrowCharge(targetBase: targetBase);
    _publishHud();
  }

  /// Releases the Hold-to-Throw meter and fires the ball to [targetBase]
  /// (defaults to `fieldingController.targetThrowBase`).
  ThrowQuality? releaseFieldingThrow({
    Base? targetBase,
    double? overrideMeterValue,
  }) {
    final quality = fieldingController.releaseThrow(
      controller.ball,
      targetBase: targetBase,
      overrideMeterValue: overrideMeterValue,
    );
    if (quality != null) {
      final baseLabel = fieldingController.targetThrowBase.label;
      if (fieldingController.isRelayActive) {
        final cutLabel = fieldingController.cutoffFielder?.label ?? 'CUT';
        _resultBanner = 'CUTOFF RELAY ($cutLabel -> $baseLabel)';
      } else {
        _resultBanner = switch (quality) {
          ThrowQuality.underthrow => 'WEAK THROW TO $baseLabel...',
          ThrowQuality.greenLaser => 'LASER TO $baseLabel!',
          ThrowQuality.overthrow => 'WILD THROW PAST $baseLabel!',
        };
      }
      _resultDetail = null;
      _publishHud();
    }
    return quality;
  }

  /// Begins the pitcher windup directly toward `(targetX, targetZ)` (used by CPU
  /// pitchers, Home Run Derby, and programmatic tests). For interactive 3-click
  /// pitching, call [pressPitchMeter].
  void startPitch({double? targetX, double? targetZ}) {
    if (isGameOver ||
        controller.phase != AtBatPhase.selectingPitch ||
        _isWindingUp) {
      return;
    }

    if (_homeRunDerbyMode) {
      _selectedPitch = PitchType.fourSeamFastball;
      _lastPitchAccuracy = 1.0;
      _pendingSpeedScale = 1.0;
      _pendingBreakScale = 1.0;
      _beginWindupToTarget(
        targetX: targetX ?? 0.0,
        targetZ: targetZ ?? controller.strikeZone.centerZ,
        keepLockedMeter: false,
      );
      return;
    }

    _lastPitchAccuracy = 1.0;
    _pendingSpeedScale = 1.0;
    _pendingBreakScale = 1.0;
    _beginWindupToTarget(
      targetX: targetX ?? _pitchTargetX,
      targetZ: targetZ ?? _pitchTargetZ,
      keepLockedMeter: false,
    );
  }

  void _beginWindupToTarget({
    required double targetX,
    required double targetZ,
    required bool keepLockedMeter,
  }) {
    _pendingTargetX = targetX;
    _pendingTargetZ = targetZ;

    if (!keepLockedMeter) {
      pitchMeter.reset();
    }

    _resultBanner = null;
    _resultDetail = null;
    _isHomeRun = false;
    _playResolved = false;
    _lastHitDistanceFt = null;
    _deadBallElapsed = 0.0;
    _activeCpuSwingPlan = null;
    _cpuSwingExecuted = false;
    _heldThrowBase = null;
    fieldingController.reset();

    if (isMounted) {
      baseballComponent.clearTrail();
      batterComponent.resetToIdle();
      timingPopupComponent.clear();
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
    pitchMeter.reset();
    if (!gameController.isGameOver) {
      gameController.recordPitchThrown();
      final fatigue = gameController.activePitcherFatigue;
      final rem = fatigue.staminaRemaining;
      final milestone = rem <= 15.0
          ? 15
          : rem <= 35.0
          ? 35
          : rem <= 60.0
          ? 60
          : 100;
      if (milestone < _lastFatigueMilestone) {
        _lastFatigueMilestone = milestone;
        _broadcastTicker = commentaryEngine.callPitchingFatigue(
          pitcherName: gameController.currentPitcher.name,
          pitchCount: fatigue.pitchCount,
          staminaRemaining: rem,
        );
      }
    }
    final solution = controller.throwPitch(
      pitchType: _selectedPitch,
      targetX: _pendingTargetX,
      targetZ: _pendingTargetZ,
      speedScale: _pendingSpeedScale,
      breakScale: _pendingBreakScale,
    );
    if (_cpuBattingEnabled) {
      _activeCpuSwingPlan = aiManager.planSwing(
        batter: gameController.currentBatter,
        pitch: solution,
        balls: controller.balls,
        strikes: controller.strikes,
        strikeZone: controller.strikeZone,
      );
      _cpuSwingExecuted = false;
      if (_activeCpuSwingPlan!.shouldSwing) {
        controller.setReticle(
          _activeCpuSwingPlan!.reticleX,
          _activeCpuSwingPlan!.reticleZ,
        );
      }
    }
    if (isMounted) {
      pitcherComponent.triggerFollowThrough();
    }
    _publishHud();
  }

  /// Triggers a batter swing with MVP directional influence, instant timing
  /// popup beside home plate, and 60ms hit-stop + screen shake on solid contact.
  SwingResult? triggerSwing({
    bool powerSwing = false,
    double? aimX,
    double? aimZ,
    bool? useLoadAndFire,
  }) {
    if (isMounted) {
      batterComponent.triggerSwing(powerSwing: powerSwing);
    }

    if (controller.phase != AtBatPhase.pitchInFlight) {
      return null;
    }

    final hasHeldDir =
        _directionalAimX.abs() > 0.01 || _directionalAimZ.abs() > 0.01;
    final resolvedAimX = aimX ??
        (hasHeldDir
            ? _directionalAimX
            : (controller.reticleX / 1.4).clamp(-1.0, 1.0));
    final resolvedAimZ = aimZ ??
        (hasHeldDir
            ? _directionalAimZ
            : ((controller.reticleZ - controller.strikeZone.centerZ) / 1.4)
                .clamp(-1.0, 1.0));

    final result = controller.swing(
      powerSwing: powerSwing,
      aimX: resolvedAimX,
      aimZ: resolvedAimZ,
      useLoadAndFire: useLoadAndFire ?? _loadAndFireEnabled,
    );
    _lastSwing = result;

    // Instant EARLY / PERFECT / LATE timing popup directly beside home plate!
    _triggerTimingPopup(result);

    if (!result.contactMade) {
      _deadBallElapsed = 0.0;
      soundEngine.playGlovePop();
      if (_homeRunDerbyMode) {
        soundEngine.playUmpireStinger();
        _resultBanner = 'SWING & MISS';
        _resultDetail =
            'DERBY PRACTICE • ${_formatTimingLabel(result.timingError)}';
      } else if (controller.outcome == AtBatOutcome.strikeout) {
        soundEngine.playUmpireStinger(isStrikeout: true);
        _broadcastTicker = commentaryEngine.callStrikeout(
          batterName: gameController.currentBatter.name,
          pitcherName: gameController.currentPitcher.name,
          pitchName: _selectedPitch.displayName,
        );
        _resultBanner = 'STRIKEOUT!';
        _resultDetail = 'SWINGING • ${_formatTimingLabel(result.timingError)}';
        _recordGameStrikeout();
      } else {
        soundEngine.playUmpireStinger();
        _resultBanner = 'SWING & MISS';
        _resultDetail = _formatTimingLabel(result.timingError);
      }
    } else if (result.isFoul) {
      _deadBallElapsed = 0.0;
      final exitVelo = result.exitVelocityMph ?? 75.0;
      soundEngine.playBatCrack(exitVelocityMph: exitVelo);
      if (exitVelo >= 85.0) {
        _triggerHitImpactEffects(exitVelo * 0.75);
      }
      _broadcastTicker = commentaryEngine.callFoulBall(
        batterName: gameController.currentBatter.name,
      );
      _resultBanner = 'FOUL BALL';
      _resultDetail =
          '${exitVelo.toStringAsFixed(1)} MPH • '
          '${_formatTimingLabel(result.timingError)}';
    } else {
      // Fair ball in play -> crisp 60ms hit-stop + screen shake on solid contact!
      final exitVelo = result.exitVelocityMph ?? 85.0;
      soundEngine.playBatCrack(exitVelocityMph: exitVelo);
      if (exitVelo >= 82.0) {
        _triggerHitImpactEffects(exitVelo);
        onSolidContactHaptic?.call(exitVelo);
      }
      _isHomeRun = false;
      _playResolved = false;
      _barrelCalledThisPlay = false;
      _lastHitDistanceFt = 0.0;
      _resultBanner = 'IN PLAY!';
      final loadTag = result.loadBonus > 0.25 ? ' • LOAD+' : '';
      _resultDetail =
          '${exitVelo.toStringAsFixed(1)} MPH • '
          '${result.launchAngleDeg!.toStringAsFixed(1)}°$loadTag';

      if (exitVelo >= 88.0) {
        _barrelCalledThisPlay = true;
        _broadcastTicker = commentaryEngine.callBarrelHit(
          batterName: gameController.currentBatter.name,
          exitVelocityMph: exitVelo,
          hitLabel: (result.launchAngleDeg ?? 15.0) >= 22.0
              ? 'deep drive'
              : 'line drive',
        );
      }

      if (!_homeRunDerbyMode) {
        final isFly = (result.launchAngleDeg ?? 0.0) >= 22.0;
        baserunning.startPlayWithBatter(
          gameController.currentBatter,
          isFlyBall: isFly,
        );
        fieldingController.startPlay(controller.ball);
      }
    }

    _publishHud();
    return result;
  }

  void _triggerTimingPopup(SwingResult result) {
    final String label;
    final ui.Color accent;
    if (result.timingError.abs() <= 0.022) {
      label = 'PERFECT';
      accent = const ui.Color(0xFF42F57E);
    } else if (result.timingError < 0.0) {
      label = 'EARLY';
      accent = const ui.Color(0xFF4CE0FF);
    } else {
      label = 'LATE';
      accent = const ui.Color(0xFFFF9B3D);
    }
    _lastTimingPopupLabel = label;

    final String? detail = result.contactMade && result.exitVelocityMph != null
        ? '${result.exitVelocityMph!.round()} MPH'
        : null;
    if (isMounted) {
      timingPopupComponent.show(
        label: label,
        detail: detail,
        accentColor: accent,
      );
    }
  }

  void _triggerHitImpactEffects(double exitVelocityMph) {
    final intensity = ((exitVelocityMph - 78.0) / 36.0).clamp(0.15, 1.0);
    _hitStopRemaining = solidContactHitStopSec;
    _shakeDuration = 0.14 + intensity * 0.12;
    _shakeRemaining = _shakeDuration;
    _shakeMagnitude = 2.8 + intensity * 6.5;
    _shakeClock = 0.0;
  }

  /// Advances from `deadBall` back to `selectingPitch` for the next pitch/at-bat.
  void advanceToNextPitch() {
    if (isGameOver || controller.phase != AtBatPhase.deadBall) {
      return;
    }

    if (_homeRunDerbyMode) {
      controller.resetAtBat();
    } else {
      controller.prepareNextPitch();
    }

    fieldingController.reset();
    pitchMeter.reset();
    _heldThrowBase = null;
    _deadBallElapsed = 0.0;
    _cpuPitchTimer = 0.0;
    _activeCpuSwingPlan = null;
    _cpuSwingExecuted = false;
    _isHomeRun = false;
    _playResolved = false;
    _resultBanner = null;
    _resultDetail = null;

    if (isMounted) {
      baseballComponent.clearTrail();
      pitcherComponent.resetToIdle();
      batterComponent.resetToIdle();
      timingPopupComponent.clear();
    }

    _publishHud();
  }

  @override
  void update(double dt) {
    if (dt <= 0.0) {
      return;
    }

    // Advance damped camera shake clock even during hit-stop!
    if (_shakeRemaining > 0.0) {
      _shakeClock += dt;
      _shakeRemaining = math.max(0.0, _shakeRemaining - dt);
    }

    // 60ms arcade hit-stop freeze frame on solid bat contact!
    if (_hitStopRemaining > 0.0) {
      if (dt <= _hitStopRemaining) {
        _hitStopRemaining -= dt;
        return;
      }
      dt -= _hitStopRemaining;
      _hitStopRemaining = 0.0;
    }

    super.update(dt);

    // Smoothly interpolate camera between batting (0.0) and high broadcast fielding (1.0).
    final inPlayCamera =
        controller.phase == AtBatPhase.ballInPlay ||
        fieldingController.phase == FieldingPhase.chargingThrow ||
        fieldingController.phase == FieldingPhase.throwInFlight;
    projection.setFieldingView(inPlayCamera);
    final cameraMoved = projection.updateCamera(dt);

    // 1. Selecting pitch: drive 3-click MVP Pitch Meter & optional CPU pitcher.
    if (controller.phase == AtBatPhase.selectingPitch && !_isWindingUp) {
      if (isGameOver) {
        return;
      }

      if (pitchMeter.isActive) {
        final meterSpeedMult =
            gameController.activePitcherFatigue.pitchMeterSpeedMultiplier;
        final autoLocked = pitchMeter.update(
          dt,
          speedMultiplier: meterSpeedMult,
        );
        if (autoLocked != null) {
          _launchPitchFromMeterResult(autoLocked);
          return;
        }
        _publishHud();
        return;
      }

      if (_cpuPitchingEnabled) {
        _cpuPitchTimer += dt;
        if (_cpuPitchTimer >= cpuPitchDelay) {
          _cpuPitchTimer = 0.0;
          final decision = aiManager.decidePitch(
            balls: controller.balls,
            strikes: controller.strikes,
            pitcher: gameController.currentPitcher,
            batter: gameController.currentBatter,
            strikeZone: controller.strikeZone,
            fatigue: gameController.activePitcherFatigue,
          );
          _selectedPitch = decision.pitchType;
          _pitchTargetX = decision.targetX;
          _pitchTargetZ = decision.targetZ;
          startPitch(targetX: decision.targetX, targetZ: decision.targetZ);
          return;
        }
      }

      if (cameraMoved) {
        _publishHud();
      }
      return;
    }

    // 2. Progress pitcher windup into pitch release.
    if (_isWindingUp) {
      _windupElapsed += dt;
      if (_windupElapsed >= windupDuration) {
        _releasePitch();
      } else if (cameraMoved) {
        _publishHud();
      }
      return;
    }

    // 3. Handle pitch in flight (with Hitter's Eye & optional CPU batter execution).
    if (controller.phase == AtBatPhase.pitchInFlight) {
      controller.update(dt);

      if (_cpuBattingEnabled &&
          !_cpuSwingExecuted &&
          _activeCpuSwingPlan != null &&
          _activeCpuSwingPlan!.shouldSwing &&
          controller.phase == AtBatPhase.pitchInFlight &&
          controller.pitchElapsedTime >= _activeCpuSwingPlan!.triggerTimeSec) {
        _cpuSwingExecuted = true;
        final plan = _activeCpuSwingPlan!;
        controller.setReticle(plan.reticleX, plan.reticleZ);
        triggerSwing(
          powerSwing: plan.powerSwing,
          aimX: plan.aimX,
          aimZ: plan.aimZ,
        );
        return;
      }

      if (controller.phase == AtBatPhase.deadBall) {
        _handleTakenPitchResolved();
      }
      _publishHud();
      return;
    }

    // 4. Handle ball in play: Home Run detection, baserunning, & 7-fielder play!
    if (controller.phase == AtBatPhase.ballInPlay) {
      _updateBallInPlay(dt);
      _publishHud();
      return;
    }

    // 5. Auto-advance from deadBall back to selectingPitch after delay.
    if (controller.phase == AtBatPhase.deadBall) {
      if (!isGameOver && autoAdvanceDelay != null) {
        _deadBallElapsed += dt;
        if (_deadBallElapsed >= autoAdvanceDelay!) {
          advanceToNextPitch();
          return;
        }
      }
      if (cameraMoved) {
        _publishHud();
      }
    }
  }

  void _handleTakenPitchResolved() {
    _deadBallElapsed = 0.0;
    soundEngine.playGlovePop();
    if (_homeRunDerbyMode) {
      _resultBanner = 'TAKEN PITCH';
      _resultDetail = 'DERBY PRACTICE';
      return;
    }
    switch (controller.lastEvent) {
      case PitchEvent.calledStrike:
        if (controller.outcome == AtBatOutcome.strikeout) {
          soundEngine.playUmpireStinger(isStrikeout: true);
          _broadcastTicker = commentaryEngine.callStrikeout(
            batterName: gameController.currentBatter.name,
            pitcherName: gameController.currentPitcher.name,
            pitchName: _selectedPitch.displayName,
          );
          _resultBanner = 'STRIKEOUT!';
          _resultDetail = 'CALLED STRIKE THREE';
          _recordGameStrikeout();
        } else {
          soundEngine.playUmpireStinger();
          _resultBanner = 'CALLED STRIKE';
          _resultDetail = '${controller.balls}-${controller.strikes} COUNT';
        }
      case PitchEvent.calledBall:
        if (controller.outcome == AtBatOutcome.walk) {
          final prevInning = gameController.inning;
          final prevHalf = gameController.halfInning;
          final batterName = gameController.currentBatter.name;
          final runsScored =
              gameController.isGameOver ? 0 : gameController.recordWalk();
          _broadcastTicker = commentaryEngine.callWalk(batterName: batterName);
          _resultBanner = 'WALK!';
          _resultDetail = runsScored > 0
              ? 'BASES LOADED WALK • +$runsScored RUN!'
              : 'BALL FOUR — TAKE YOUR BASE';
          _syncPostGameControllerTransition(
            prevInning: prevInning,
            prevHalf: prevHalf,
          );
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

    // Advance active baserunners along the projected basepaths!
    if (!_homeRunDerbyMode && baserunning.activeRunners.isNotEmpty) {
      baserunning.update(dt);
      if (_cpuBattingEnabled) {
        aiManager.updateBaserunning(
          baserunning: baserunning,
          ballPosition: controller.ball.position,
          ballInOutfield: controller.ball.position.y >= 170.0,
        );
      }
    }

    // While charging or throwing (including cutoff relays), FieldingController owns ball.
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
      final batterName = gameController.currentBatter.name;
      final prevInning = gameController.inning;
      final prevHalf = gameController.halfInning;

      if (_homeRunDerbyMode) {
        _derbyHomeRuns++;
        _derbyHits++;
        _derbyRuns++;
        baserunning.clearBases();
      } else if (!gameController.isGameOver) {
        if (baserunning.activeRunners.isEmpty) {
          gameController.recordHit(HitType.homeRun);
        } else {
          baserunning.scoreAllActiveRunners();
          gameController.applyLivePlayResult(hitType: HitType.homeRun);
        }
      }

      fieldingController.reset();
      _derbyLongestHrFt =
          math.max(_derbyLongestHrFt, _lastHitDistanceFt!.round());
      soundEngine.playCrowdRoar();
      onHomeRunHaptic?.call();
      _broadcastTicker = commentaryEngine.callMoonshotHomeRun(
        batterName: batterName,
        distanceFt: _lastHitDistanceFt!,
        exitVelocityMph: _lastSwing?.exitVelocityMph ?? 104.0,
        launchAngleDeg: _lastSwing?.launchAngleDeg ?? 28.0,
      );
      _resultBanner = 'HOME RUN!';
      _resultDetail = _formatBattedBallDetail(_lastHitDistanceFt!);

      if (!_homeRunDerbyMode) {
        _syncPostGameControllerTransition(
          prevInning: prevInning,
          prevHalf: prevHalf,
        );
      }
    }

    if (_isHomeRun) {
      _derbyLongestHrFt =
          math.max(_derbyLongestHrFt, _lastHitDistanceFt!.round());
      if (!isGameOver) {
        _resultDetail = _formatBattedBallDetail(_lastHitDistanceFt!);
      }
      if (controller.ball.bounceCount > 0 ||
          horizDist > ballparkConfig.centerFieldDistance + 75.0) {
        controller.endPlay();
        _deadBallElapsed = 0.0;
      }
      return;
    }

    // Drive active defensive pursuit & interception when not in HR Derby mode.
    if (!_homeRunDerbyMode &&
        fieldingController.phase == FieldingPhase.trackingBall) {
      fieldingController.update(dt, controller.ball);
      if (fieldingController.phase == FieldingPhase.chargingThrow) {
        soundEngine.playGlovePop();
        if (_heldThrowBase != null) {
          fieldingController.beginThrowCharge(targetBase: _heldThrowBase);
        }
        final holder = fieldingController.ballHolder?.label ?? 'INF';
        final target = fieldingController.targetThrowBase.label;
        _resultBanner = 'FIELDED BY $holder — THROW TO $target!';
        _resultDetail = 'HOLD 1-4 OR E • RELEASE IN GREEN';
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
    final targetLabel =
        (fieldingController.lastThrowTargetBase ??
                fieldingController.targetThrowBase)
            .label;
    final relayNote = fieldingController.usedCutoffRelayThisPlay
        ? ' VIA RELAY'
        : '';

    final prevInning = gameController.inning;
    final prevHalf = gameController.halfInning;
    final batterName = gameController.currentBatter.name;

    switch (outcome) {
      case FieldingOutcome.flyOut:
        soundEngine.playGlovePop();
        soundEngine.playUmpireStinger();
        _broadcastTicker = commentaryEngine.callOutInPlay(
          fielderLabel: holder,
          targetBaseLabel: targetLabel,
        );
        _resultBanner = 'OUT — FLY OUT ($holder)';
        _resultDetail = _formatBattedBallDetail(dist);
        if (!_homeRunDerbyMode && !gameController.isGameOver) {
          if (baserunning.outsRecordedThisPlay > 0) {
            gameController.applyLivePlayResult(isSacrificeFly: true);
          } else {
            final scored = baserunning.runsScoredThisPlay;
            baserunning.finishPlay();
            gameController.recordOutInPlay(
              runsScored: scored,
              isSacrificeFly: true,
            );
          }
        } else {
          baserunning.finishPlay();
        }
      case FieldingOutcome.groundOut:
        soundEngine.playGlovePop();
        soundEngine.playUmpireStinger();
        _broadcastTicker = commentaryEngine.callOutInPlay(
          fielderLabel: holder,
          targetBaseLabel: targetLabel,
        );
        _resultBanner = targetLabel == '1B'
            ? 'OUT AT 1ST!'
            : 'OUT AT $targetLabel$relayNote!';
        _resultDetail = 'CRISP THROW BEATS RUNNER • ${dist.round()} FT';
        if (!_homeRunDerbyMode && !gameController.isGameOver) {
          if (baserunning.outsRecordedThisPlay > 0) {
            gameController.applyLivePlayResult();
          } else {
            final scored = baserunning.runsScoredThisPlay;
            baserunning.finishPlay();
            gameController.recordOutInPlay(runsScored: scored);
          }
        } else {
          baserunning.finishPlay();
        }
      case FieldingOutcome.baseHit:
        if (!_barrelCalledThisPlay) {
          _broadcastTicker = commentaryEngine.callBarrelHit(
            batterName: batterName,
            exitVelocityMph: _lastSwing?.exitVelocityMph ?? 86.0,
          );
        }
        _resultBanner = 'BASE HIT!';
        _resultDetail =
            'RUNNER SAFE AT $targetLabel • ${_formatBattedBallDetail(dist)}';
        if (!_homeRunDerbyMode && !gameController.isGameOver) {
          gameController.applyLivePlayResult(hitType: _classifyHitType(dist));
        } else {
          _derbyHits++;
          baserunning.finishPlay();
        }
      case FieldingOutcome.overthrowError:
        soundEngine.playUmpireStinger();
        _broadcastTicker = commentaryEngine.callOverthrow(
          targetBaseLabel: targetLabel,
          fielderLabel: holder,
        );
        _resultBanner = 'OVERTHROW! SAFE!';
        _resultDetail = 'WILD RED-ZONE THROW PAST $targetLabel';
        if (!_homeRunDerbyMode && !gameController.isGameOver) {
          gameController.applyLivePlayResult(hitType: HitType.single);
        } else {
          _derbyHits++;
          baserunning.finishPlay();
        }
      case FieldingOutcome.none:
        baserunning.finishPlay();
    }

    if (!_homeRunDerbyMode) {
      _syncPostGameControllerTransition(
        prevInning: prevInning,
        prevHalf: prevHalf,
      );
    }

    controller.endPlay();
    _deadBallElapsed = 0.0;
  }

  void _resolveUnfieldedBallInPlay() {
    _playResolved = true;
    final dist = _lastHitDistanceFt ?? 0.0;

    if (_homeRunDerbyMode) {
      _derbyRuns += baserunning.runsScoredThisPlay;
      _derbyHits++;
      baserunning.finishPlay();
      _resultBanner = 'BASE HIT (${dist.round()} FT)';
      _resultDetail = _formatBattedBallDetail(dist);
      return;
    }

    final prevInning = gameController.inning;
    final prevHalf = gameController.halfInning;
    final batterName = gameController.currentBatter.name;
    final hitType = _classifyHitType(dist);

    final String hitLabel;
    switch (hitType) {
      case HitType.triple:
        _resultBanner = 'BASE HIT — TRIPLE!';
        hitLabel = 'triple';
      case HitType.doubleHit:
        _resultBanner = 'BASE HIT — DOUBLE!';
        hitLabel = 'double';
      case HitType.single:
      case HitType.homeRun:
        _resultBanner = 'BASE HIT!';
        hitLabel = 'single';
    }
    if (!_barrelCalledThisPlay) {
      _broadcastTicker = commentaryEngine.callBarrelHit(
        batterName: batterName,
        exitVelocityMph: _lastSwing?.exitVelocityMph ?? 88.0,
        hitLabel: hitLabel,
      );
    }
    _resultDetail = _formatBattedBallDetail(dist);

    if (!gameController.isGameOver) {
      gameController.applyLivePlayResult(hitType: hitType);
    } else {
      baserunning.finishPlay();
    }
    _syncPostGameControllerTransition(
      prevInning: prevInning,
      prevHalf: prevHalf,
    );
  }

  HitType _classifyHitType(double distFt) {
    if (distFt >= 335.0) {
      return HitType.triple;
    }
    if (distFt >= 250.0) {
      return HitType.doubleHit;
    }
    return HitType.single;
  }

  void _recordGameStrikeout() {
    if (_homeRunDerbyMode || gameController.isGameOver) {
      return;
    }
    final prevInning = gameController.inning;
    final prevHalf = gameController.halfInning;
    gameController.recordStrikeout();
    _syncPostGameControllerTransition(
      prevInning: prevInning,
      prevHalf: prevHalf,
    );
  }

  void _syncPostGameControllerTransition({
    required int prevInning,
    required HalfInning prevHalf,
  }) {
    if (gameController.isGameOver) {
      soundEngine.playOrganRiff();
      final winnerName = switch (gameController.winner) {
        TeamSide.away => gameController.awayTeam.fullName,
        TeamSide.home => gameController.homeTeam.fullName,
        null => 'DRAW',
      };
      _resultBanner = gameController.isWalkOff
          ? 'WALK-OFF WIN!'
          : 'FINAL — BALLGAME!';
      _resultDetail =
          '${gameController.awayTeam.abbreviation} ${gameController.awayScore} - '
          '${gameController.homeTeam.abbreviation} ${gameController.homeScore}';
      _broadcastTicker =
          'BALLGAME! $winnerName win '
          '${gameController.awayScore}-${gameController.homeScore} '
          'at ${ballparkConfig.name}!';
      if (!_gameOverNotified) {
        _gameOverNotified = true;
        onGameOver?.call(gameController, ballparkConfig);
      }
      return;
    }

    if (gameController.inning != prevInning ||
        gameController.halfInning != prevHalf) {
      _lastFatigueMilestone = 100;
      soundEngine.playOrganRiff();
      _broadcastTicker = commentaryEngine.callInningTransition(
        inning: gameController.inning,
        isTop: gameController.halfInning == HalfInning.top,
        battingTeamName: gameController.battingTeam.name,
      );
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
    pitchMeterValue: pitchMeter.cursor,
    pitchMeterStage: pitchMeter.stage,
    pitchMeterLockedPower: pitchMeter.lockedPower,
    lastPitchMeterResult: pitchMeter.lastResult,
    lastPitchAccuracy: _lastPitchAccuracy,
    hittersEye: controller.hittersEye,
    batterVision: controller.batterVision,
    balls: controller.balls,
    strikes: controller.strikes,
    outs: outs,
    inning: inning,
    halfInning: halfInning,
    awayTeamAbbr: gameController.awayTeam.abbreviation,
    homeTeamAbbr: gameController.homeTeam.abbreviation,
    awayTeamColorHex: gameController.awayTeam.primaryColorHex,
    homeTeamColorHex: gameController.homeTeam.primaryColorHex,
    awayScore: awayScore,
    homeScore: homeScore,
    isGameOver: isGameOver,
    isWalkOff: gameController.isWalkOff,
    winner: gameController.winner,
    runs: runs,
    hits: hits,
    homeRuns: homeRuns,
    reticleX: controller.reticleX,
    reticleZ: controller.reticleZ,
    directionalAimX: _directionalAimX,
    directionalAimZ: _directionalAimZ,
    lastTimingPopupLabel: _lastTimingPopupLabel,
    loadAndFireEnabled: _loadAndFireEnabled,
    isBatterLoaded: controller.isLoaded,
    homeRunDerbyMode: _homeRunDerbyMode,
    derbyLongestHrFt: _derbyLongestHrFt,
    assistedFielding: fieldingController.assistedFielding,
    fieldingPhase: fieldingController.phase,
    fieldingOutcome: fieldingController.outcome,
    activeFielderLabel: fieldingController.activeFielder?.label,
    ballHolderLabel: fieldingController.ballHolder?.label,
    targetThrowBase: fieldingController.targetThrowBase,
    isRelayActive: fieldingController.isRelayActive,
    relayLeg: fieldingController.relayLeg,
    cutoffFielderLabel: fieldingController.cutoffFielder?.label,
    isChargingThrow: fieldingController.isChargingThrow,
    throwMeterValue: fieldingController.throwMeterValue,
    lastThrowQuality: fieldingController.lastThrowQuality,
    runnerProgress: fieldingController.runnerProgress,
    runnerOnFirst: baserunning.hasRunnerOnFirst,
    runnerOnSecond: baserunning.hasRunnerOnSecond,
    runnerOnThird: baserunning.hasRunnerOnThird,
    cameraBlend: projection.cameraBlend,
    cpuPitchingEnabled: _cpuPitchingEnabled,
    cpuBattingEnabled: _cpuBattingEnabled,
    broadcastTicker: _broadcastTicker,
    isMuted: soundEngine.isMuted,
    isGamepadConnected: _isGamepadConnected,
    connectedGamepadName: _connectedGamepadName,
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

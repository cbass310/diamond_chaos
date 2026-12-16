import 'sound_backend.dart';
import 'sound_backend_stub.dart'
    if (dart.library.js_interop) 'sound_backend_web.dart';

export 'sound_backend.dart';

/// High-level audio interface for Diamond Chaos retro ballpark sound effects.
abstract class SoundEngine {
  bool get isMuted;

  void setMuted(bool muted);

  void toggleMute();

  /// Crisp wooden bat crack scaling dynamically in punch & intensity with [exitVelocityMph].
  void playBatCrack({double exitVelocityMph = 90.0});

  /// Leather catcher/fielder glove pop.
  void playGlovePop();

  /// Retro umpire strike / strikeout / out stinger.
  void playUmpireStinger({bool isStrikeout = false});

  /// Celebratory crowd roar + stadium horn chord for Home Runs.
  void playCrowdRoar({double durationSec = 1.6});

  /// Classic ballpark organ "Charge!" riff played between half-innings.
  void playOrganRiff();

  void dispose();
}

/// Web-safe procedural/synthesized retro ballpark [SoundEngine].
///
/// Uses Web Audio API synthesis on Web (zero external audio asset files) and a
/// safe no-op backend on headless VM tests, with defensive error handling and a
/// HUD-accessible mute toggle.
class RetroSoundEngine implements SoundEngine {
  RetroSoundEngine({
    SoundBackend? backend,
    bool initiallyMuted = false,
  }) : _backend = backend ?? createPlatformSoundBackend(),
       _isMuted = initiallyMuted;

  final SoundBackend _backend;
  bool _isMuted;

  @override
  bool get isMuted => _isMuted;

  @override
  void setMuted(bool muted) {
    _isMuted = muted;
  }

  @override
  void toggleMute() {
    _isMuted = !_isMuted;
  }

  @override
  void playBatCrack({double exitVelocityMph = 90.0}) {
    if (_isMuted) {
      return;
    }
    // Scale crack intensity from soft contact (50 MPH) to barrelled nuke (115+ MPH).
    final power = ((exitVelocityMph - 50.0) / 65.0).clamp(0.0, 1.0);
    final crackGain = 0.22 + power * 0.50;
    final snapFreq = 1250.0 + power * 950.0;
    final woodFreq = 540.0 + power * 380.0;

    _safe(() {
      // Sharp transient wood snap.
      _backend.playNoiseBurst(
        durationSec: 0.055 + power * 0.03,
        gain: crackGain,
        filterFreqHz: snapFreq,
        filterQ: 2.2,
      );
      // Resonant maple-barrel body crack.
      _backend.playTone(
        frequencyHz: woodFreq,
        endFrequencyHz: 180.0,
        durationSec: 0.09 + power * 0.04,
        gain: crackGain * 0.72,
        waveform: SynthWaveform.triangle,
      );
      // Extra high-harmonic ping for 100+ MPH barrels!
      if (exitVelocityMph >= 100.0) {
        _backend.playTone(
          frequencyHz: 1760.0,
          endFrequencyHz: 880.0,
          durationSec: 0.08,
          gain: 0.22,
          waveform: SynthWaveform.sine,
        );
      }
    });
  }

  @override
  void playGlovePop() {
    if (_isMuted) {
      return;
    }
    _safe(() {
      // Muted leather thump + brief snap.
      _backend.playTone(
        frequencyHz: 220.0,
        endFrequencyHz: 82.0,
        durationSec: 0.075,
        gain: 0.36,
        waveform: SynthWaveform.sine,
      );
      _backend.playNoiseBurst(
        durationSec: 0.045,
        gain: 0.24,
        filterFreqHz: 680.0,
        filterQ: 1.6,
      );
    });
  }

  @override
  void playUmpireStinger({bool isStrikeout = false}) {
    if (_isMuted) {
      return;
    }
    _safe(() {
      if (isStrikeout) {
        // Dramatic 3-note punch-out brass cadence (C4 -> B3 -> G3).
        _backend.playTone(
          frequencyHz: 261.63,
          durationSec: 0.11,
          gain: 0.22,
          waveform: SynthWaveform.sawtooth,
          delaySec: 0.0,
        );
        _backend.playTone(
          frequencyHz: 246.94,
          durationSec: 0.11,
          gain: 0.22,
          waveform: SynthWaveform.sawtooth,
          delaySec: 0.10,
        );
        _backend.playTone(
          frequencyHz: 196.00,
          durationSec: 0.26,
          gain: 0.26,
          waveform: SynthWaveform.square,
          delaySec: 0.20,
        );
      } else {
        // Quick 2-note strike/out stinger (A3 -> E3).
        _backend.playTone(
          frequencyHz: 220.0,
          durationSec: 0.09,
          gain: 0.20,
          waveform: SynthWaveform.square,
          delaySec: 0.0,
        );
        _backend.playTone(
          frequencyHz: 164.81,
          durationSec: 0.16,
          gain: 0.22,
          waveform: SynthWaveform.square,
          delaySec: 0.08,
        );
      }
    });
  }

  @override
  void playCrowdRoar({double durationSec = 1.6}) {
    if (_isMuted) {
      return;
    }
    final dur = durationSec.clamp(0.4, 3.5);
    _safe(() {
      // Layered stadium roar bandpass sweeps.
      _backend.playNoiseBurst(
        durationSec: dur,
        gain: 0.34,
        filterFreqHz: 620.0,
        filterQ: 0.7,
        delaySec: 0.0,
      );
      _backend.playNoiseBurst(
        durationSec: dur * 0.85,
        gain: 0.24,
        filterFreqHz: 1180.0,
        filterQ: 1.1,
        delaySec: 0.12,
      );
      // Celebratory Home Run stadium horn triad (C4 + E4 + G4).
      for (final freq in [261.63, 329.63, 392.00]) {
        _backend.playTone(
          frequencyHz: freq,
          durationSec: 0.65,
          gain: 0.14,
          waveform: SynthWaveform.sawtooth,
          delaySec: 0.05,
        );
      }
    });
  }

  @override
  void playOrganRiff() {
    if (_isMuted) {
      return;
    }
    // Classic 6-note ballpark "Charge!" organ fanfare: G4 - C5 - E5 - G5 - E5 - G5.
    const notes = <(double freq, double delay, double dur)>[
      (392.00, 0.00, 0.11),
      (523.25, 0.11, 0.11),
      (659.25, 0.22, 0.11),
      (783.99, 0.33, 0.22),
      (659.25, 0.56, 0.11),
      (783.99, 0.68, 0.34),
    ];

    _safe(() {
      for (final (freq, delay, dur) in notes) {
        // Warm organ fundamental + subtle octave harmonic.
        _backend.playTone(
          frequencyHz: freq,
          durationSec: dur,
          gain: 0.22,
          waveform: SynthWaveform.triangle,
          delaySec: delay,
        );
        _backend.playTone(
          frequencyHz: freq * 2.0,
          durationSec: dur * 0.9,
          gain: 0.08,
          waveform: SynthWaveform.sine,
          delaySec: delay,
        );
      }
    });
  }

  @override
  void dispose() {
    _safe(_backend.dispose);
  }

  void _safe(void Function() action) {
    try {
      action();
    } catch (_) {
      // Defensive guard: audio failures never crash gameplay.
    }
  }
}

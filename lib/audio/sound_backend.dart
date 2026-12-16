/// Procedural waveform types supported by [SoundBackend].
enum SynthWaveform {
  sine,
  triangle,
  square,
  sawtooth,
}

/// Low-level audio synthesis backend interface implemented via Web Audio API
/// on Web (`dart:js_interop`) and a safe no-op stub on non-Web / test platforms.
abstract class SoundBackend {
  /// Plays a single synthesized tone starting after [delaySec].
  void playTone({
    required double frequencyHz,
    double? endFrequencyHz,
    required double durationSec,
    required double gain,
    SynthWaveform waveform = SynthWaveform.triangle,
    double delaySec = 0.0,
  });

  /// Plays a band-pass filtered procedural noise burst (for bat cracks, glove
  /// pops, and stadium crowd roars).
  void playNoiseBurst({
    required double durationSec,
    required double gain,
    required double filterFreqHz,
    double filterQ = 1.0,
    double delaySec = 0.0,
  });

  /// Releases any underlying audio resources.
  void dispose();
}

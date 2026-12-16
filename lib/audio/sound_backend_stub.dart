import 'sound_backend.dart';

/// Safe no-op [SoundBackend] used on non-Web platforms and headless unit tests.
class NoopSoundBackend implements SoundBackend {
  const NoopSoundBackend();

  @override
  void playTone({
    required double frequencyHz,
    double? endFrequencyHz,
    required double durationSec,
    required double gain,
    SynthWaveform waveform = SynthWaveform.triangle,
    double delaySec = 0.0,
  }) {}

  @override
  void playNoiseBurst({
    required double durationSec,
    required double gain,
    required double filterFreqHz,
    double filterQ = 1.0,
    double delaySec = 0.0,
  }) {}

  @override
  void dispose() {}
}

/// Factory returning the platform-appropriate [SoundBackend] (stub for non-Web).
SoundBackend createPlatformSoundBackend() => const NoopSoundBackend();

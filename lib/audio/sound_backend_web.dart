import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

import 'sound_backend.dart';

/// Wasm-safe Web Audio API procedural synthesizer using `dart:js_interop`.
///
/// Lazily constructs `AudioContext` on first triggered sound and safely swallows
/// autoplay/browser errors so audio never crashes gameplay.
class WebAudioSoundBackend implements SoundBackend {
  JSObject? _ctx;
  final math.Random _rng = math.Random(1994);

  JSObject? _ensureContext() {
    if (_ctx != null) {
      try {
        final state = _ctx!.getProperty<JSString?>('state'.toJS)?.toDart;
        if (state == 'suspended') {
          _ctx!.callMethod<JSAny?>('resume'.toJS);
        }
      } catch (_) {}
      return _ctx;
    }

    try {
      final ctor =
          globalContext.getProperty<JSFunction?>('AudioContext'.toJS) ??
          globalContext.getProperty<JSFunction?>('webkitAudioContext'.toJS);
      if (ctor == null) {
        return null;
      }
      _ctx = ctor.callAsConstructor<JSObject>();
      return _ctx;
    } catch (_) {
      return null;
    }
  }

  @override
  void playTone({
    required double frequencyHz,
    double? endFrequencyHz,
    required double durationSec,
    required double gain,
    SynthWaveform waveform = SynthWaveform.triangle,
    double delaySec = 0.0,
  }) {
    final ctx = _ensureContext();
    if (ctx == null) {
      return;
    }
    try {
      final now =
          (ctx.getProperty<JSNumber>('currentTime'.toJS)).toDartDouble +
          math.max(0.0, delaySec);
      final end = now + math.max(0.01, durationSec);

      final osc = ctx.callMethod<JSObject>('createOscillator'.toJS);
      final gainNode = ctx.callMethod<JSObject>('createGain'.toJS);
      final dest = ctx.getProperty<JSObject>('destination'.toJS);

      osc.setProperty('type'.toJS, waveform.name.toJS);

      final freqParam = osc.getProperty<JSObject>('frequency'.toJS);
      freqParam.callMethod<JSAny?>(
        'setValueAtTime'.toJS,
        frequencyHz.toJS,
        now.toJS,
      );
      if (endFrequencyHz != null && endFrequencyHz > 1.0) {
        freqParam.callMethod<JSAny?>(
          'exponentialRampToValueAtTime'.toJS,
          endFrequencyHz.toJS,
          end.toJS,
        );
      }

      final gainParam = gainNode.getProperty<JSObject>('gain'.toJS);
      final safeGain = gain.clamp(0.001, 1.0);
      gainParam.callMethod<JSAny?>('setValueAtTime'.toJS, 0.001.toJS, now.toJS);
      gainParam.callMethod<JSAny?>(
        'linearRampToValueAtTime'.toJS,
        safeGain.toJS,
        (now + math.min(0.012, durationSec * 0.25)).toJS,
      );
      gainParam.callMethod<JSAny?>(
        'exponentialRampToValueAtTime'.toJS,
        0.0008.toJS,
        end.toJS,
      );

      osc.callMethod<JSAny?>('connect'.toJS, gainNode);
      gainNode.callMethod<JSAny?>('connect'.toJS, dest);

      osc.callMethod<JSAny?>('start'.toJS, now.toJS);
      osc.callMethod<JSAny?>('stop'.toJS, (end + 0.02).toJS);
    } catch (_) {
      // Never propagate Web Audio errors into gameplay.
    }
  }

  @override
  void playNoiseBurst({
    required double durationSec,
    required double gain,
    required double filterFreqHz,
    double filterQ = 1.0,
    double delaySec = 0.0,
  }) {
    final ctx = _ensureContext();
    if (ctx == null) {
      return;
    }
    try {
      final sampleRate =
          (ctx.getProperty<JSNumber>('sampleRate'.toJS)).toDartDouble;
      final now =
          (ctx.getProperty<JSNumber>('currentTime'.toJS)).toDartDouble +
          math.max(0.0, delaySec);
      final dur = math.max(0.02, durationSec);
      final frameCount = math.max(64, (sampleRate * dur).round());

      final buffer = ctx.callMethod<JSObject>(
        'createBuffer'.toJS,
        1.toJS,
        frameCount.toJS,
        sampleRate.toJS,
      );
      final channel = buffer.callMethod<JSFloat32Array>(
        'getChannelData'.toJS,
        0.toJS,
      );
      final dartData = channel.toDart;
      for (var i = 0; i < frameCount; i++) {
        dartData[i] = _rng.nextDouble() * 2.0 - 1.0;
      }

      final source = ctx.callMethod<JSObject>('createBufferSource'.toJS);
      source.setProperty('buffer'.toJS, buffer);

      final filter = ctx.callMethod<JSObject>('createBiquadFilter'.toJS);
      filter.setProperty('type'.toJS, 'bandpass'.toJS);
      filter
          .getProperty<JSObject>('frequency'.toJS)
          .callMethod<JSAny?>('setValueAtTime'.toJS, filterFreqHz.toJS, now.toJS);
      filter
          .getProperty<JSObject>('Q'.toJS)
          .callMethod<JSAny?>('setValueAtTime'.toJS, filterQ.toJS, now.toJS);

      final gainNode = ctx.callMethod<JSObject>('createGain'.toJS);
      final gainParam = gainNode.getProperty<JSObject>('gain'.toJS);
      final safeGain = gain.clamp(0.001, 1.0);
      final end = now + dur;
      gainParam.callMethod<JSAny?>('setValueAtTime'.toJS, safeGain.toJS, now.toJS);
      gainParam.callMethod<JSAny?>(
        'exponentialRampToValueAtTime'.toJS,
        0.001.toJS,
        end.toJS,
      );

      final dest = ctx.getProperty<JSObject>('destination'.toJS);
      source.callMethod<JSAny?>('connect'.toJS, filter);
      filter.callMethod<JSAny?>('connect'.toJS, gainNode);
      gainNode.callMethod<JSAny?>('connect'.toJS, dest);

      source.callMethod<JSAny?>('start'.toJS, now.toJS);
      source.callMethod<JSAny?>('stop'.toJS, (end + 0.02).toJS);
    } catch (_) {
      // Swallow Web Audio autoplay/platform exceptions cleanly.
    }
  }

  @override
  void dispose() {
    try {
      _ctx?.callMethod<JSAny?>('close'.toJS);
    } catch (_) {}
    _ctx = null;
  }
}

/// Factory returning the Web Audio procedural synthesizer on Web/Wasm.
SoundBackend createPlatformSoundBackend() => WebAudioSoundBackend();

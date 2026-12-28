class_name SfxSynth
extends RefCounted
## Zero-asset procedural WAV synthesizer for crisp Phase 1 basketball SFX.
## Gives immediate audio juice (bounce, swish, rim clank, backboard thud, green chime, dunk slam)
## without committing binary audio blobs to git.

const SAMPLE_RATE: int = 22050


static func make_bounce() -> AudioStreamWAV:
	return _build_wav(0.14, func(t: float, _idx: int) -> float:
		var env: float = exp(-t * 32.0)
		var freq: float = lerpf(155.0, 62.0, minf(t * 14.0, 1.0))
		var body: float = sin(TAU * freq * t) * 0.78
		var slap: float = sin(TAU * 420.0 * t) * exp(-t * 95.0) * 0.25
		return (body + slap) * env * 0.85
	)


static func make_swish() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40404
	var state: Array[float] = [0.0]
	return _build_wav(0.32, func(t: float, _idx: int) -> float:
		var attack: float = clampf(t / 0.035, 0.0, 1.0)
		var decay: float = exp(-maxf(t - 0.035, 0.0) * 11.5)
		var white: float = rng.randf_range(-1.0, 1.0)
		# Simple high-pass shimmer for nylon net swoosh.
		var hp: float = white - state[0] * 0.72
		state[0] = white
		var whoosh: float = sin(TAU * lerpf(920.0, 480.0, t / 0.32) * t) * 0.12
		return (hp * 0.62 + whoosh) * attack * decay * 0.75
	)


static func make_rim_clank() -> AudioStreamWAV:
	return _build_wav(0.24, func(t: float, _idx: int) -> float:
		var env: float = exp(-t * 21.0)
		var s1: float = sin(TAU * 310.0 * t) * 0.45
		var s2: float = sin(TAU * 695.0 * t) * 0.35
		var s3: float = sin(TAU * 1180.0 * t) * exp(-t * 42.0) * 0.25
		return (s1 + s2 + s3) * env * 0.75
	)


static func make_backboard_thud() -> AudioStreamWAV:
	return _build_wav(0.16, func(t: float, _idx: int) -> float:
		var env: float = exp(-t * 28.0)
		var low: float = sin(TAU * lerpf(130.0, 58.0, minf(t * 10.0, 1.0)) * t) * 0.8
		var mid: float = sin(TAU * 255.0 * t) * exp(-t * 50.0) * 0.25
		return (low + mid) * env * 0.8
	)


static func make_green_chime() -> AudioStreamWAV:
	return _build_wav(0.28, func(t: float, _idx: int) -> float:
		var env: float = clampf(t / 0.008, 0.0, 1.0) * exp(-t * 10.5)
		var root: float = sin(TAU * 880.0 * t) * 0.45
		var fifth: float = sin(TAU * 1318.5 * t) * 0.35
		var octave: float = sin(TAU * 1760.0 * t) * 0.20
		return (root + fifth + octave) * env * 0.55
	)


static func make_dunk_slam() -> AudioStreamWAV:
	return _build_wav(0.38, func(t: float, _idx: int) -> float:
		var thud_env: float = exp(-t * 15.0)
		var thud: float = sin(TAU * lerpf(120.0, 42.0, minf(t * 8.0, 1.0)) * t) * 0.75
		var rattle: float = (sin(TAU * 285.0 * t) + sin(TAU * 640.0 * t) * 0.6) * exp(-t * 12.0) * 0.32
		return (thud * thud_env + rattle) * 0.85
	)


static func _build_wav(duration_sec: float, sample_fn: Callable) -> AudioStreamWAV:
	var count: int = int(duration_sec * float(SAMPLE_RATE))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)

	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var val: float = clampf(float(sample_fn.call(t, i)), -1.0, 1.0)
		var pcm: int = int(roundf(val * 32767.0))
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = bytes
	return stream

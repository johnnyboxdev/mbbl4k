class_name CourtMusicPlayer
extends Node
## Per-court ambient background music manager with:
## - Built-in real-time warm lo-fi streetball synth presets (zero startup hitch, zero binary bloat)
## - Moddable .mp3/.ogg/.wav tracks (bundled in court mods, assets/audio/music/, or mods/music/)
## - Smooth crossfading on court/track switch + automatic volume ducking for spoken commentary

const MIX_RATE: float = 22050.0
const GENERATOR_BUFFER_SEC: float = 0.35
const BUNDLED_MUSIC_DIR: String = "res://assets/audio/music"
const SUPPORTED_EXTS: Array[String] = ["mp3", "ogg", "wav"]

const PRESET_LABELS: Dictionary = {
	"barangay_sunset": "Barangay Sunset Lo-Fi (84 BPM)",
	"manila_night": "Manila Night Streetball (92 BPM)",
	"arena_hype": "Arena Warm-Up Groove (100 BPM)",
}

const PRESET_ORDER: Array[String] = [
	"barangay_sunset",
	"manila_night",
	"arena_hype",
]

const PRESET_SPECS: Dictionary = {
	"barangay_sunset": {
		"bpm": 84.0,
		"chords": [
			[53, 57, 60, 64], # Fmaj7
			[50, 53, 57, 64], # Dm9
			[46, 50, 53, 57], # Bbmaj7
			[48, 53, 55, 62], # C9sus4
		],
		"bass_midi": [41, 38, 46, 48],
		"melody_midi": [72, 0, 69, 0, 74, 0, 72, 69, 65, 0, 67, 0, 72, 0, 64, 0],
		"swing": 0.14,
		"drum_gain": 0.22,
		"air_gain": 0.008,
		"lp_alpha": 0.23,
	},
	"manila_night": {
		"bpm": 92.0,
		"chords": [
			[50, 53, 57, 64], # Dm9
			[46, 50, 53, 57], # Bbmaj7
			[43, 46, 50, 57], # Gm9
			[45, 49, 52, 55], # A7
		],
		"bass_midi": [38, 46, 43, 45],
		"melody_midi": [74, 0, 72, 69, 0, 70, 69, 0, 74, 0, 76, 0, 73, 0, 69, 0],
		"swing": 0.18,
		"drum_gain": 0.28,
		"air_gain": 0.010,
		"lp_alpha": 0.26,
	},
	"arena_hype": {
		"bpm": 100.0,
		"chords": [
			[48, 51, 55, 62], # Cm9
			[44, 48, 51, 55], # Abmaj7
			[41, 44, 48, 55], # Fm9
			[43, 48, 50, 53], # G7sus4
		],
		"bass_midi": [36, 44, 41, 43],
		"melody_midi": [72, 0, 75, 0, 74, 72, 0, 70, 72, 0, 68, 0, 70, 0, 74, 0],
		"swing": 0.10,
		"drum_gain": 0.34,
		"air_gain": 0.006,
		"lp_alpha": 0.30,
	},
}

const PAN_L: Array[float] = [0.78, 0.58, 0.42, 0.24]
const PAN_R: Array[float] = [0.24, 0.42, 0.58, 0.78]

enum PlayMode {
	NONE,
	SYNTH,
	FILE,
}

enum FadeState {
	IDLE,
	FADING_OUT,
	FADING_IN,
}

var enabled: bool = true
var volume: float = 0.35
var track_override: String = "auto"

var _gen_player: AudioStreamPlayer
var _gen_stream: AudioStreamGenerator
var _file_player: AudioStreamPlayer

var _discovered_tracks: Array[Dictionary] = []
var _active_court: CourtModLoader.CourtModEntry

var _active_mode: PlayMode = PlayMode.NONE
var _current_target_key: String = ""
var _current_label: String = "Off"
var _active_preset_id: String = ""
var _active_spec: Dictionary = {}
var _chord_freqs: Array = []
var _bass_freqs: Array[float] = []
var _melody_freqs: Array[float] = []

var _fade_state: FadeState = FadeState.IDLE
var _fade_gain: float = 0.0
var _pending_target: Dictionary = {}
var _duck_timer: float = 0.0
var _duck_gain: float = 1.0

# Continuous DSP phase & sequencer state
var _rng := RandomNumberGenerator.new()
var _beat_pos: float = 0.0
var _chord_phases: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _bass_phase: float = 0.0
var _mel_phase: float = 0.0
var _kick_phase: float = 0.0
var _rim_phase: float = 0.0
var _lfo_phase: float = 0.0
var _lp_l: float = 0.0
var _lp_r: float = 0.0
var _noise_lp: float = 0.0
var _noise_prev: float = 0.0

var _prev_chord_idx: int = -1
var _prev_bass_step: int = -1
var _prev_mel_step: int = -1
var _prev_kick_step: int = -1
var _prev_rim_step: int = -1
var _prev_hat_step: int = -1

var _chord_age: float = 10.0
var _bass_age: float = 10.0
var _mel_age: float = 10.0
var _kick_age: float = 10.0
var _rim_age: float = 10.0
var _hat_age: float = 10.0
var _cur_chord_idx: int = 0
var _cur_bass_freq: float = 110.0
var _cur_mel_freq: float = 0.0


func _ready() -> void:
	_rng.seed = 20261231

	_gen_stream = AudioStreamGenerator.new()
	_gen_stream.mix_rate = MIX_RATE
	_gen_stream.buffer_length = GENERATOR_BUFFER_SEC

	_gen_player = AudioStreamPlayer.new()
	_gen_player.name = "CourtSynthPlayer"
	_gen_player.stream = _gen_stream
	_gen_player.volume_db = -80.0
	add_child(_gen_player)

	_file_player = AudioStreamPlayer.new()
	_file_player.name = "CourtFileMusicPlayer"
	_file_player.volume_db = -80.0
	_file_player.finished.connect(_on_file_player_finished)
	add_child(_file_player)

	rescan_tracks()


func _process(delta: float) -> void:
	# Commentary auto-ducking envelope (fast attack, smooth release).
	if _duck_timer > 0.0:
		_duck_timer = maxf(_duck_timer - delta, 0.0)
		_duck_gain = lerpf(_duck_gain, 0.42, minf(delta * 10.0, 1.0))
	else:
		_duck_gain = lerpf(_duck_gain, 1.0, minf(delta * 2.8, 1.0))

	# Crossfade state machine prevents pops/clicks when changing courts or tracks.
	match _fade_state:
		FadeState.FADING_OUT:
			_fade_gain = maxf(_fade_gain - delta * 3.0, 0.0)
			if _fade_gain <= 0.001:
				_stop_players_immediate()
				if not _pending_target.is_empty():
					var next_target: Dictionary = _pending_target
					_pending_target = {}
					_activate_target(next_target)
					_fade_state = FadeState.FADING_IN
				else:
					_active_mode = PlayMode.NONE
					_current_target_key = ""
					_current_label = "Off"
					_fade_state = FadeState.IDLE
		FadeState.FADING_IN:
			_fade_gain = minf(_fade_gain + delta * 2.2, 1.0)
			if _fade_gain >= 0.999:
				_fade_gain = 1.0
				_fade_state = FadeState.IDLE

	_apply_output_volume()

	if _active_mode == PlayMode.SYNTH and _gen_player != null and _gen_player.playing:
		_fill_generator_buffer()


func rescan_tracks() -> void:
	_discovered_tracks.clear()
	var seen_paths: Dictionary = {}

	_scan_music_dir(BUNDLED_MUSIC_DIR, true, seen_paths)
	for mod_dir: String in _get_music_mod_dirs():
		_scan_music_dir(mod_dir, false, seen_paths)


func set_court(entry: CourtModLoader.CourtModEntry) -> void:
	_active_court = entry
	_sync_target()


func apply_settings(is_enabled: bool, vol: float, override_id: String) -> void:
	enabled = is_enabled
	volume = clampf(vol, 0.0, 1.0)
	track_override = override_id if not override_id.strip_edges().is_empty() else "auto"
	_sync_target()
	_apply_output_volume()


func duck_for_commentary(duration: float = 1.6) -> void:
	_duck_timer = maxf(_duck_timer, duration)


func get_track_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = [
		{"id": "auto", "label": "Auto (Court Default)"},
	]
	for pid: String in PRESET_ORDER:
		options.append({
			"id": "preset:" + pid,
			"label": str(PRESET_LABELS[pid]),
		})
	for track: Dictionary in _discovered_tracks:
		options.append({
			"id": str(track["id"]),
			"label": str(track["label"]),
		})
	return options


func get_custom_track_count() -> int:
	return _discovered_tracks.size()


func get_now_playing_summary() -> String:
	if not enabled or volume <= 0.001:
		return "Court Music: Off"
	var target: Dictionary = _resolve_target()
	if int(target.get("mode", PlayMode.NONE)) == PlayMode.NONE:
		return "Court Music: Off (Court Preset: None)"
	return "Now Playing: %s" % str(target.get("label", _current_label))


func _sync_target() -> void:
	var target: Dictionary = _resolve_target() if enabled else {"mode": PlayMode.NONE, "key": "off", "label": "Off"}
	var target_key: String = str(target.get("key", "off"))

	if target_key == _current_target_key and _fade_state != FadeState.FADING_OUT:
		return

	if _active_mode == PlayMode.NONE:
		if int(target.get("mode", PlayMode.NONE)) == PlayMode.NONE:
			_current_target_key = target_key
			_current_label = str(target.get("label", "Off"))
			return
		_activate_target(target)
		_fade_gain = 0.0
		_fade_state = FadeState.FADING_IN
	else:
		_pending_target = target if int(target.get("mode", PlayMode.NONE)) != PlayMode.NONE else {}
		_fade_state = FadeState.FADING_OUT


func _resolve_target() -> Dictionary:
	# 1. Explicit synth preset override.
	if track_override.begins_with("preset:"):
		var pid: String = track_override.substr(7)
		if PRESET_SPECS.has(pid):
			return {
				"mode": PlayMode.SYNTH,
				"key": "preset:" + pid,
				"preset_id": pid,
				"label": str(PRESET_LABELS.get(pid, pid)),
			}

	# 2. Explicit custom audio file override.
	if track_override.begins_with("file:"):
		var want_path: String = track_override.substr(5)
		for tr: Dictionary in _discovered_tracks:
			if str(tr["path"]) == want_path:
				return {
					"mode": PlayMode.FILE,
					"key": "file:" + want_path,
					"path": want_path,
					"is_res": bool(tr["is_res"]),
					"label": "%s (Custom)" % str(tr["file_name"]),
				}

	# 3. Auto (Court Default)
	if _active_court != null:
		var manifest: Dictionary = _active_court.manifest
		var mod_track_rel: String = str(manifest.get("music_track", "")).strip_edges()
		if not mod_track_rel.is_empty() and not _active_court.is_builtin:
			return {
				"mode": PlayMode.FILE,
				"key": "mod:%s:%s" % [_active_court.id, mod_track_rel],
				"mod_rel": mod_track_rel,
				"label": "%s (Court Pack)" % mod_track_rel.get_file(),
			}

		var court_id_low: String = _active_court.id.to_lower()
		for tr: Dictionary in _discovered_tracks:
			if str(tr["stem"]) == court_id_low:
				return {
					"mode": PlayMode.FILE,
					"key": "file:" + str(tr["path"]),
					"path": str(tr["path"]),
					"is_res": bool(tr["is_res"]),
					"label": "%s (Court Match)" % str(tr["file_name"]),
				}

		var raw_preset: String = str(manifest.get("music_preset", "")).strip_edges().to_lower()
		if raw_preset == "none" or raw_preset == "off":
			return {"mode": PlayMode.NONE, "key": "none", "label": "Off"}
		if PRESET_SPECS.has(raw_preset):
			return {
				"mode": PlayMode.SYNTH,
				"key": "preset:" + raw_preset,
				"preset_id": raw_preset,
				"label": str(PRESET_LABELS[raw_preset]),
			}

		var backdrop: String = str(manifest.get("street_backdrop", "")).to_lower()
		var lighting: String = str(manifest.get("lighting_preset", "")).to_lower()
		var inferred: String = "barangay_sunset"
		if backdrop == "manila_barangay" or lighting == "night_lights":
			inferred = "manila_night"
		elif lighting == "indoor_gym":
			inferred = "arena_hype"
		return {
			"mode": PlayMode.SYNTH,
			"key": "preset:" + inferred,
			"preset_id": inferred,
			"label": str(PRESET_LABELS[inferred]),
		}

	return {
		"mode": PlayMode.SYNTH,
		"key": "preset:barangay_sunset",
		"preset_id": "barangay_sunset",
		"label": str(PRESET_LABELS["barangay_sunset"]),
	}


func _activate_target(target: Dictionary) -> void:
	_stop_players_immediate()
	var mode: PlayMode = int(target.get("mode", PlayMode.NONE)) as PlayMode
	_current_target_key = str(target.get("key", ""))
	_current_label = str(target.get("label", "Off"))

	if mode == PlayMode.FILE:
		var stream: AudioStream = null
		if target.has("mod_rel") and _active_court != null:
			stream = CourtModLoader.load_mod_audio(_active_court, str(target["mod_rel"]))
		elif target.has("path"):
			stream = _load_looping_audio_file(str(target["path"]), bool(target.get("is_res", false)))
		if stream != null:
			_active_mode = PlayMode.FILE
			_file_player.stream = stream
			_apply_output_volume()
			if not OS.has_feature("headless"):
				_file_player.play()
			return
		# Fallback to preset if a custom file failed to decode.
		var fallback_preset: String = "manila_night" if (_active_court != null and str(_active_court.manifest.get("music_preset", "")) == "manila_night") else "barangay_sunset"
		_current_label = str(PRESET_LABELS[fallback_preset])
		_start_synth_preset(fallback_preset)
		return

	if mode == PlayMode.SYNTH:
		_start_synth_preset(str(target.get("preset_id", "barangay_sunset")))
		return

	_active_mode = PlayMode.NONE


func _start_synth_preset(preset_id: String) -> void:
	var pid: String = preset_id if PRESET_SPECS.has(preset_id) else "barangay_sunset"
	_active_preset_id = pid
	_active_spec = PRESET_SPECS[pid] as Dictionary
	_active_mode = PlayMode.SYNTH

	_chord_freqs.clear()
	for chord_arr: Array in (_active_spec["chords"] as Array):
		var freqs: Array[float] = []
		for midi_v: Variant in chord_arr:
			freqs.append(_midi_to_hz(float(midi_v)))
		_chord_freqs.append(freqs)

	_bass_freqs.clear()
	for bm_v: Variant in (_active_spec["bass_midi"] as Array):
		_bass_freqs.append(_midi_to_hz(float(bm_v)))

	_melody_freqs.clear()
	for mm_v: Variant in (_active_spec["melody_midi"] as Array):
		var mm: float = float(mm_v)
		_melody_freqs.append(_midi_to_hz(mm) if mm > 0.0 else 0.0)

	_beat_pos = 0.0
	_prev_chord_idx = -1
	_prev_bass_step = -1
	_prev_mel_step = -1
	_prev_kick_step = -1
	_prev_rim_step = -1
	_prev_hat_step = -1
	_chord_age = 10.0
	_bass_age = 10.0
	_mel_age = 10.0
	_kick_age = 10.0
	_rim_age = 10.0
	_hat_age = 10.0
	_cur_chord_idx = 0
	_cur_bass_freq = _bass_freqs[0] if not _bass_freqs.is_empty() else 110.0
	_cur_mel_freq = 0.0

	if not OS.has_feature("headless") and _gen_player != null:
		_gen_player.stream = _gen_stream
		_apply_output_volume()
		_gen_player.play()


func _stop_players_immediate() -> void:
	if _gen_player != null and _gen_player.playing:
		_gen_player.stop()
	if _file_player != null and _file_player.playing:
		_file_player.stop()


func _apply_output_volume() -> void:
	var effective_gain: float = clampf(volume, 0.0, 1.0) * _fade_gain * _duck_gain
	var db: float = linear_to_db(effective_gain) if effective_gain > 0.001 else -80.0
	if _gen_player != null:
		_gen_player.volume_db = db if _active_mode == PlayMode.SYNTH else -80.0
	if _file_player != null:
		_file_player.volume_db = db if _active_mode == PlayMode.FILE else -80.0


func _on_file_player_finished() -> void:
	if enabled and _active_mode == PlayMode.FILE and _file_player != null and _file_player.stream != null:
		if not OS.has_feature("headless"):
			_file_player.play()


func _fill_generator_buffer() -> void:
	var playback := _gen_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var avail: int = playback.get_frames_available()
	if avail <= 0 or _chord_freqs.is_empty():
		return

	var frames_to_fill: int = mini(avail, 2048)
	var bpm: float = float(_active_spec.get("bpm", 84.0))
	var beats_per_sample: float = (bpm / 60.0) / MIX_RATE
	var dt: float = 1.0 / MIX_RATE
	var drum_gain: float = float(_active_spec.get("drum_gain", 0.24))
	var air_gain: float = float(_active_spec.get("air_gain", 0.008))
	var lp_alpha: float = float(_active_spec.get("lp_alpha", 0.25))
	var swing: float = float(_active_spec.get("swing", 0.14))
	var chord_count: int = _chord_freqs.size()
	var mel_count: int = _melody_freqs.size()

	for _i: int in range(frames_to_fill):
		var loop_beat: float = fposmod(_beat_pos, 32.0) # 8 bars of 4/4
		var bar_beat: float = fposmod(loop_beat, 4.0)

		# Chord progression (2 bars per chord = 8 beats)
		var chord_idx: int = int(loop_beat / 8.0) % chord_count
		if chord_idx != _prev_chord_idx:
			_prev_chord_idx = chord_idx
			_cur_chord_idx = chord_idx
			_chord_age = 0.0

		# Bass trigger (root on beat 0 & 4, subtle pickup on beat 7.5)
		var bass_step: int = int(floor(loop_beat * 2.0))
		if bass_step != _prev_bass_step:
			_prev_bass_step = bass_step
			var local_half: int = bass_step % 16
			if local_half == 0 or local_half == 8 or local_half == 15:
				var base_f: float = _bass_freqs[chord_idx]
				if local_half == 15:
					var next_f: float = _bass_freqs[(chord_idx + 1) % chord_count]
					_cur_bass_freq = lerpf(base_f, next_f, 0.5)
				else:
					_cur_bass_freq = base_f
				_bass_age = 0.0

		# Sparse mellow Rhodes melody every 2 beats
		var mel_step: int = int(floor(loop_beat * 0.5))
		if mel_step != _prev_mel_step and mel_count > 0:
			_prev_mel_step = mel_step
			var mf: float = _melody_freqs[mel_step % mel_count]
			if mf > 0.0:
				_cur_mel_freq = mf
				_mel_age = 0.0

		# Soft lo-fi drums (kick on 0 & 2.5, rim on 1 & 3, swung brushed hat)
		var kick_step: int = int(floor(loop_beat * 2.0))
		if kick_step != _prev_kick_step:
			_prev_kick_step = kick_step
			var k_mod: int = kick_step % 8
			if k_mod == 0 or k_mod == 5:
				_kick_age = 0.0
				_kick_phase = 0.0

		var rim_step: int = int(floor(bar_beat))
		if rim_step != _prev_rim_step:
			_prev_rim_step = rim_step
			if rim_step == 1 or rim_step == 3:
				_rim_age = 0.0
				_rim_phase = 0.0

		var hat_phase_beat: float = bar_beat
		var hat_sub: float = fposmod(hat_phase_beat, 1.0)
		var swing_pt: float = 0.5 + swing * 0.16
		var hat_step: int = int(floor(loop_beat)) * 2 + (1 if hat_sub >= swing_pt else 0)
		if hat_step != _prev_hat_step:
			_prev_hat_step = hat_step
			_hat_age = 0.0

		# LFO subtle Rhodes vibrato/tremolo
		_lfo_phase = fposmod(_lfo_phase + TAU * 1.45 * dt, TAU)
		var trem: float = 0.94 + 0.06 * sin(_lfo_phase)

		# 1. Warm Electric Piano Chord Pad (stereo spread)
		var chord_env: float = minf(_chord_age / 0.04, 1.0) * exp(-_chord_age * 0.42) * trem
		var tone2_env: float = exp(-_chord_age * 4.5) * 0.15
		var freqs: Array = _chord_freqs[_cur_chord_idx] as Array
		var pad_l: float = 0.0
		var pad_r: float = 0.0
		for v: int in range(4):
			var ph: float = fposmod(_chord_phases[v] + TAU * float(freqs[v]) * dt, TAU)
			_chord_phases[v] = ph
			var sample_v: float = (sin(ph) + sin(ph * 2.0) * tone2_env) * chord_env * 0.20
			pad_l += sample_v * PAN_L[v]
			pad_r += sample_v * PAN_R[v]

		# 2. Warm Sub/Finger Bass
		_bass_phase = fposmod(_bass_phase + TAU * _cur_bass_freq * dt, TAU)
		var bass_env: float = minf(_bass_age / 0.015, 1.0) * exp(-_bass_age * 1.9)
		var bass_s: float = (sin(_bass_phase) * 0.85 + sin(_bass_phase * 2.0) * 0.15) * bass_env * 0.28

		# 3. Mellow Bell Accent
		var mel_s: float = 0.0
		if _cur_mel_freq > 0.0 and _mel_age < 3.0:
			_mel_phase = fposmod(_mel_phase + TAU * _cur_mel_freq * dt, TAU)
			var mel_env: float = minf(_mel_age / 0.012, 1.0) * exp(-_mel_age * 2.4)
			mel_s = (sin(_mel_phase) + sin(_mel_phase * 2.0) * 0.14 * exp(-_mel_age * 6.0)) * mel_env * 0.11

		# 4. Soft Lo-Fi Drums + Street Evening Air
		var drum_s: float = 0.0
		if _kick_age < 0.28:
			var k_freq: float = lerpf(105.0, 44.0, minf(_kick_age * 12.0, 1.0))
			_kick_phase = fposmod(_kick_phase + TAU * k_freq * dt, TAU)
			drum_s += sin(_kick_phase) * exp(-_kick_age * 16.0) * 0.65 * drum_gain

		var white: float = _rng.randf_range(-1.0, 1.0)
		var hp: float = white - _noise_prev
		_noise_prev = white

		if _rim_age < 0.10:
			_rim_phase = fposmod(_rim_phase + TAU * 640.0 * dt, TAU)
			drum_s += (sin(_rim_phase) * exp(-_rim_age * 85.0) * 0.26 + hp * exp(-_rim_age * 70.0) * 0.20) * drum_gain

		if _hat_age < 0.08:
			drum_s += hp * exp(-_hat_age * 42.0) * 0.09 * drum_gain

		_noise_lp += 0.06 * (white - _noise_lp)
		var air_s: float = _noise_lp * air_gain

		var mix_l: float = pad_l + bass_s + mel_s * 0.85 + drum_s + air_s
		var mix_r: float = pad_r + bass_s + mel_s * 1.15 + drum_s + air_s

		# One-pole warm low-pass filter + gentle soft saturation
		_lp_l += lp_alpha * (mix_l - _lp_l)
		_lp_r += lp_alpha * (mix_r - _lp_r)

		var out_l: float = clampf((_lp_l / (1.0 + absf(_lp_l) * 0.45)) * 0.62, -0.95, 0.95)
		var out_r: float = clampf((_lp_r / (1.0 + absf(_lp_r) * 0.45)) * 0.62, -0.95, 0.95)
		playback.push_frame(Vector2(out_l, out_r))

		_beat_pos += beats_per_sample
		_chord_age += dt
		_bass_age += dt
		_mel_age += dt
		_kick_age += dt
		_rim_age += dt
		_hat_age += dt


func _midi_to_hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


func _scan_music_dir(dir_path: String, is_res_dir: bool, seen_paths: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var clean_name: String = item
			if is_res_dir and clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			if not clean_name.ends_with(".import"):
				var ext: String = clean_name.get_extension().to_lower()
				if SUPPORTED_EXTS.has(ext):
					var full_path: String = dir_path.path_join(clean_name)
					if not seen_paths.has(full_path):
						seen_paths[full_path] = true
						var tag: String = "[Bundled]" if is_res_dir else "[Mod]"
						_discovered_tracks.append({
							"id": "file:" + full_path,
							"label": "%s %s" % [tag, clean_name.get_basename()],
							"file_name": clean_name,
							"path": full_path,
							"stem": clean_name.get_basename().to_lower(),
							"is_res": is_res_dir,
						})
		item = dir.get_next()
	dir.list_dir_end()


func _load_looping_audio_file(path: String, is_res_file: bool) -> AudioStream:
	var stream: AudioStream = null
	if is_res_file and path.begins_with("res://") and ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream

	if stream == null:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if not FileAccess.file_exists(abs_path):
			return null
		var ext: String = abs_path.get_extension().to_lower()
		match ext:
			"mp3":
				stream = AudioStreamMP3.load_from_file(abs_path)
			"ogg":
				stream = AudioStreamOggVorbis.load_from_file(abs_path)
			"wav":
				stream = AudioStreamWAV.load_from_file(abs_path)

	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		var bps: int = 0
		if wav.format == AudioStreamWAV.FORMAT_8_BITS:
			bps = 1
		elif wav.format == AudioStreamWAV.FORMAT_16_BITS:
			bps = 2
		if bps > 0:
			var channels: int = 2 if wav.stereo else 1
			var frame_count: int = wav.data.size() / maxi(bps * channels, 1)
			if frame_count > 0:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = frame_count
	return stream


func _get_music_mod_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var res_mods: String = ProjectSettings.globalize_path("res://mods/music")
	dirs.append(res_mods)

	var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods/music")
	if not dirs.has(exe_mods):
		dirs.append(exe_mods)

	var user_mods: String = ProjectSettings.globalize_path("user://mods/music")
	DirAccess.make_dir_recursive_absolute(user_mods)
	if not dirs.has(user_mods):
		dirs.append(user_mods)
	return dirs

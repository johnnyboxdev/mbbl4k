class_name CommentaryAudio
extends Node
## 2-layer Pinoy streetball audio commentary manager:
## - Layer 1: Custom/bundled .wav/.ogg/.mp3 clips (mod overrides > bundled clips > extra pools).
## - Layer 2: Built-in Godot OS Text-to-Speech fallback (auto-picks Filipino voice if installed,
##   or applies Tagalog-friendly phonetic pronunciation with hype pitch/rate tuning).

const BUNDLED_DIR: String = "res://assets/audio/commentary"
const MAKE_EXTRA_KEY: String = "__make_extra__"
const BRICK_EXTRA_KEY: String = "__brick_extra__"
const SUPPORTED_EXTS: Array[String] = ["wav", "ogg", "mp3"]

const STEM_ALIASES: Dictionary = {
	"make_bang": "make_bang",
	"bang": "make_bang",
	"make_pusa": "make_pusa",
	"pusa": "make_pusa",
	"make_ilista": "make_ilista",
	"ilista": "make_ilista",
	"i_lista": "make_ilista",
	"i_lista_muna": "make_ilista",
	"ilista_muna": "make_ilista",
	"ilista_mo_na": "make_ilista",
	"brick_patay": "brick_patay",
	"patay": "brick_patay",
	"patay_ka_jan": "brick_patay",
	"patay_ka_diyan": "brick_patay",
	"brick_putragis": "brick_putragis",
	"putragis": "brick_putragis",
	"brick_sakit": "brick_sakit",
	"sakit": "brick_sakit",
	"sakit_sa_mata": "brick_sakit",
}

const FILIPINO_TTS_TEXT: Dictionary = {
	"make_bang": "Bang!",
	"make_pusa": "Pusa!",
	"make_ilista": "Ilista mo na!",
	"brick_patay": "Patay ka diyan!",
	"brick_putragis": "Putragis!",
	"brick_sakit": "Sakit sa mata!",
}

const PHONETIC_TTS_TEXT: Dictionary = {
	"make_bang": "BANG!",
	"make_pusa": "Poo-sah!",
	"make_ilista": "Ee-lees-tah moo-nah!",
	"brick_patay": "Pah-tai kah jahn!",
	"brick_putragis": "Poo-trah-gees!",
	"brick_sakit": "Sah-keet sah mah-tah!",
}

const MALE_VOICE_KEYWORDS: Array[String] = [
	"david",
	"mark",
	"guy",
	"daniel",
	"alex",
	"ryan",
	"george",
	"james",
]

const TEST_SEQUENCE: Array[Dictionary] = [
	{"text": "Bang!", "is_make": true, "is_green": true, "is_dunk": false},
	{"text": "Patay ka jan", "is_make": false, "is_green": false, "is_dunk": false},
	{"text": "Pusa!", "is_make": true, "is_green": false, "is_dunk": true},
	{"text": "Putragis", "is_make": false, "is_green": false, "is_dunk": false},
	{"text": "I lista muna!", "is_make": true, "is_green": true, "is_dunk": false},
	{"text": "Sakit sa Mata", "is_make": false, "is_green": false, "is_dunk": false},
]

var enabled: bool = true
var volume: float = 0.9
var preferred_voice_id: String = ""

var _voice_player: AudioStreamPlayer
var _bundled_clips: Dictionary = {} ## line_id -> Array[AudioStream]
var _mod_clips: Dictionary = {} ## line_id -> Array[AudioStream]
var _last_clip_idx: Dictionary = {} ## pool_key -> int
var _tts_voices: Array[Dictionary] = []
var _auto_voice: Dictionary = {}
var _utterance_counter: int = 0
var _test_idx: int = 0
var _take_suffix_rx: RegEx
var _sep_rx: RegEx


func _ready() -> void:
	_take_suffix_rx = RegEx.new()
	_take_suffix_rx.compile("([_\\-\\s]+\\d+)$")
	_sep_rx = RegEx.new()
	_sep_rx.compile("[\\s\\-]+")

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "CommentaryVoicePlayer"
	add_child(_voice_player)

	rescan_clips()
	refresh_tts_voices()
	print("CommentaryAudio: %s" % get_status_summary())


func rescan_clips() -> void:
	_bundled_clips.clear()
	_mod_clips.clear()
	_last_clip_idx.clear()

	_scan_commentary_root(BUNDLED_DIR, _bundled_clips, true)

	var mod_dirs: Array[String] = _get_commentary_mod_dirs()
	for mod_dir: String in mod_dirs:
		_scan_commentary_root(mod_dir, _mod_clips, false)


func refresh_tts_voices() -> void:
	_tts_voices.clear()
	_auto_voice.clear()
	if OS.has_feature("headless"):
		return
	if not bool(ProjectSettings.get_setting("audio/general/text_to_speech", false)):
		return

	var raw_voices: Array[Dictionary] = DisplayServer.tts_get_voices()
	for v: Dictionary in raw_voices:
		var vid: String = str(v.get("id", ""))
		if vid.is_empty():
			continue
		_tts_voices.append({
			"id": vid,
			"name": str(v.get("name", vid)),
			"language": str(v.get("language", "")),
		})

	if _tts_voices.is_empty():
		return

	# 1. Native Filipino / Tagalog voice if installed on the OS.
	for v: Dictionary in _tts_voices:
		var lang: String = str(v["language"]).to_lower()
		if lang.begins_with("fil") or lang.begins_with("tl"):
			_auto_voice = v
			return

	# 2. English male announcer voice.
	for v: Dictionary in _tts_voices:
		var lang: String = str(v["language"]).to_lower()
		var vname: String = str(v["name"]).to_lower()
		if lang.begins_with("en"):
			for kw: String in MALE_VOICE_KEYWORDS:
				if vname.contains(kw):
					_auto_voice = v
					return

	# 3. Any English voice.
	for v: Dictionary in _tts_voices:
		if str(v["language"]).to_lower().begins_with("en"):
			_auto_voice = v
			return

	# 4. First available OS voice.
	_auto_voice = _tts_voices[0]


func play_line(text: String, is_make: bool, is_green: bool = false, is_dunk: bool = false) -> void:
	if not enabled or volume <= 0.001 or text.strip_edges().is_empty():
		return

	stop_speaking()

	var line_id: String = ShootaroundStats.get_line_id(text)
	var extra_key: String = MAKE_EXTRA_KEY if is_make else BRICK_EXTRA_KEY

	# Layer 1: Mod exact -> Bundled exact -> Mod extra pool -> Bundled extra pool
	if _try_play_pool(_mod_clips, line_id, "mod:" + line_id):
		return
	if _try_play_pool(_bundled_clips, line_id, "bundled:" + line_id):
		return
	if _try_play_pool(_mod_clips, extra_key, "mod:" + extra_key):
		return
	if _try_play_pool(_bundled_clips, extra_key, "bundled:" + extra_key):
		return

	# Layer 2: OS Text-to-Speech fallback
	_speak_tts(line_id, text, is_make, is_green, is_dunk)


func play_test_callout() -> Dictionary:
	var item: Dictionary = TEST_SEQUENCE[_test_idx % TEST_SEQUENCE.size()]
	_test_idx += 1
	var text: String = str(item["text"])
	var is_make: bool = bool(item["is_make"])
	var is_green: bool = bool(item["is_green"])
	var is_dunk: bool = bool(item["is_dunk"])

	var prev_enabled: bool = enabled
	enabled = true
	play_line(text, is_make, is_green, is_dunk)
	enabled = prev_enabled
	return {"text": text, "is_make": is_make}


func stop_speaking() -> void:
	if _voice_player != null and _voice_player.playing:
		_voice_player.stop()
	if not OS.has_feature("headless") \
			and bool(ProjectSettings.get_setting("audio/general/text_to_speech", false)) \
			and not _tts_voices.is_empty():
		DisplayServer.tts_stop()


func get_tts_voices() -> Array[Dictionary]:
	return _tts_voices.duplicate(true)


func get_loaded_line_count() -> int:
	var count: int = 0
	var seen: Dictionary = {}
	for line_id_v: Variant in ShootaroundStats.LINE_IDS.values():
		var lid: String = str(line_id_v)
		if seen.has(lid):
			continue
		seen[lid] = true
		var has_mod: bool = _mod_clips.has(lid) and not (_mod_clips[lid] as Array).is_empty()
		var has_bundled: bool = _bundled_clips.has(lid) and not (_bundled_clips[lid] as Array).is_empty()
		if has_mod or has_bundled:
			count += 1
	return count


func get_status_summary() -> String:
	var loaded: int = get_loaded_line_count()
	var total: int = ShootaroundStats.LINE_IDS.size()
	if loaded >= total:
		return "%d/%d custom clips loaded" % [loaded, total]
	if not _tts_voices.is_empty():
		var active_voice: Dictionary = _get_active_voice()
		var vname: String = str(active_voice.get("name", "System"))
		if preferred_voice_id.is_empty():
			return "%d/%d clips • OS TTS: %s (Auto)" % [loaded, total, vname]
		return "%d/%d clips • OS TTS: %s" % [loaded, total, vname]
	return "%d/%d clips • No OS TTS voice detected (reload project or drop .mp3/.wav)" % [loaded, total]


func _try_play_pool(store: Dictionary, key: String, pool_tag: String) -> bool:
	if _voice_player == null or not store.has(key):
		return false
	var clips: Array = store[key] as Array
	if clips.is_empty():
		return false

	var last_idx: int = int(_last_clip_idx.get(pool_tag, -1))
	var idx: int = _pick_non_repeating_index(clips.size(), last_idx)
	_last_clip_idx[pool_tag] = idx

	var stream: AudioStream = clips[idx] as AudioStream
	if stream == null:
		return false

	_voice_player.stream = stream
	_voice_player.volume_db = linear_to_db(clampf(volume, 0.01, 1.0))
	_voice_player.pitch_scale = randf_range(0.98, 1.03)
	_voice_player.play()
	return true


func _speak_tts(line_id: String, fallback_text: String, is_make: bool, is_green: bool, is_dunk: bool) -> void:
	if OS.has_feature("headless"):
		return
	if not bool(ProjectSettings.get_setting("audio/general/text_to_speech", false)):
		return

	var active_voice: Dictionary = _get_active_voice()
	if active_voice.is_empty():
		return

	var voice_id: String = str(active_voice.get("id", ""))
	if voice_id.is_empty():
		return

	var lang: String = str(active_voice.get("language", "")).to_lower()
	var is_filipino: bool = lang.begins_with("fil") or lang.begins_with("tl")

	var spoken_text: String = fallback_text
	if is_filipino and FILIPINO_TTS_TEXT.has(line_id):
		spoken_text = str(FILIPINO_TTS_TEXT[line_id])
	elif not is_filipino and PHONETIC_TTS_TEXT.has(line_id):
		spoken_text = str(PHONETIC_TTS_TEXT[line_id])

	var pitch: float = 0.90
	var rate: float = 1.06
	if is_make:
		if is_dunk or is_green:
			pitch = 1.15
			rate = 1.18
		else:
			pitch = 1.10
			rate = 1.14

	var tts_vol: int = clampi(int(roundf(volume * 100.0)), 1, 100)
	_utterance_counter += 1
	DisplayServer.tts_speak(spoken_text, voice_id, tts_vol, pitch, rate, _utterance_counter, true)


func _get_active_voice() -> Dictionary:
	if not preferred_voice_id.is_empty():
		for v: Dictionary in _tts_voices:
			if str(v.get("id", "")) == preferred_voice_id:
				return v
	return _auto_voice


func _scan_commentary_root(root_dir: String, target_store: Dictionary, is_res_root: bool) -> void:
	_scan_audio_folder(root_dir, "", target_store, is_res_root)
	_scan_audio_folder(root_dir.path_join("makes"), "make", target_store, is_res_root)
	_scan_audio_folder(root_dir.path_join("bricks"), "brick", target_store, is_res_root)


func _scan_audio_folder(dir_path: String, folder_hint: String, target_store: Dictionary, is_res_root: bool) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var clean_name: String = item
			if is_res_root and clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			if not clean_name.ends_with(".import"):
				var ext: String = clean_name.get_extension().to_lower()
				if SUPPORTED_EXTS.has(ext):
					var line_id: String = _resolve_filename_to_line_id(clean_name.get_basename(), folder_hint)
					if not line_id.is_empty():
						var full_path: String = dir_path.path_join(clean_name)
						var stream: AudioStream = _load_audio_stream(full_path, is_res_root)
						if stream != null:
							if not target_store.has(line_id):
								var arr: Array[AudioStream] = []
								target_store[line_id] = arr
							(target_store[line_id] as Array).append(stream)
		item = dir.get_next()
	dir.list_dir_end()


func _resolve_filename_to_line_id(base_name: String, folder_hint: String) -> String:
	var stem: String = base_name.strip_edges().to_lower()
	if _take_suffix_rx != null:
		stem = _take_suffix_rx.sub(stem, "", true)
	if _sep_rx != null:
		stem = _sep_rx.sub(stem, "_", true)
	stem = stem.strip_edges()
	while stem.begins_with("_"):
		stem = stem.substr(1)
	while stem.ends_with("_"):
		stem = stem.substr(0, stem.length() - 1)

	if STEM_ALIASES.has(stem):
		return str(STEM_ALIASES[stem])
	if folder_hint == "make" or stem.begins_with("make_"):
		return MAKE_EXTRA_KEY
	if folder_hint == "brick" or stem.begins_with("brick_") or stem.begins_with("miss_"):
		return BRICK_EXTRA_KEY
	return ""


func _load_audio_stream(path: String, is_res_file: bool) -> AudioStream:
	var stream: AudioStream = null
	if is_res_file and path.begins_with("res://") and ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream

	if stream == null:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if not FileAccess.file_exists(abs_path):
			return null
		var ext: String = abs_path.get_extension().to_lower()
		match ext:
			"wav":
				stream = AudioStreamWAV.load_from_file(abs_path)
			"ogg":
				stream = AudioStreamOggVorbis.load_from_file(abs_path)
			"mp3":
				stream = AudioStreamMP3.load_from_file(abs_path)

	if stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = false
	return stream


func _get_commentary_mod_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var res_mods: String = ProjectSettings.globalize_path("res://mods/commentary")
	dirs.append(res_mods)

	var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods/commentary")
	if not dirs.has(exe_mods):
		dirs.append(exe_mods)

	var user_mods: String = ProjectSettings.globalize_path("user://mods/commentary")
	DirAccess.make_dir_recursive_absolute(user_mods)
	if not dirs.has(user_mods):
		dirs.append(user_mods)
	return dirs


func _pick_non_repeating_index(count: int, last_idx: int) -> int:
	if count <= 1:
		return 0
	var idx: int = randi() % count
	if idx == last_idx:
		idx = (idx + 1 + (randi() % (count - 1))) % count
	return idx

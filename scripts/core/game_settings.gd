class_name GameSettings
extends RefCounted
## Persistent user settings stored in user://mbbl4k_settings.cfg via ConfigFile.

const SETTINGS_PATH: String = "user://mbbl4k_settings.cfg"


static func get_defaults() -> Dictionary:
	return {
		"model_id": "res://assets/characters/adam.glb",
		"anim_jumpshot": "model:Jumper_Longbomb",
		"anim_idle_ball": "model:Idle_Ready",
		"anim_idle_offball": "model:Idle_Offball",
		"anim_move": "",
		"anim_finish": "",
		"anim_target_fps": 60,
		"dribble_anim_speed": 1.0,
		"shot_anim_speed": 1.0,
		"jumpshot_pack_idx": 0,
		"camera_mode": 0,
		"fullscreen": false,
		"commentary_enabled": true,
		"commentary_volume": 0.9,
		"commentary_voice_id": "",
		"commentary_show_text": true,
		"music_enabled": true,
		"music_volume": 0.35,
		"music_track": "auto",
	}


static func load_settings() -> Dictionary:
	var data: Dictionary = get_defaults()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return data

	data["model_id"] = str(cfg.get_value("character", "model_id", data["model_id"]))
	data["anim_jumpshot"] = str(cfg.get_value("character", "anim_jumpshot", data["anim_jumpshot"]))
	data["anim_idle_ball"] = str(cfg.get_value("character", "anim_idle_ball", data["anim_idle_ball"]))
	data["anim_idle_offball"] = str(cfg.get_value("character", "anim_idle_offball", data["anim_idle_offball"]))
	data["anim_move"] = str(cfg.get_value("character", "anim_move", data["anim_move"]))
	data["anim_finish"] = str(cfg.get_value("character", "anim_finish", data["anim_finish"]))
	var loaded_fps: int = int(cfg.get_value("character", "anim_target_fps", data["anim_target_fps"]))
	data["anim_target_fps"] = loaded_fps if (loaded_fps == 0 or loaded_fps == 30 or loaded_fps == 60) else 60
	data["dribble_anim_speed"] = clampf(float(cfg.get_value("character", "dribble_anim_speed", data["dribble_anim_speed"])), 0.5, 2.0)
	data["shot_anim_speed"] = clampf(float(cfg.get_value("character", "shot_anim_speed", data["shot_anim_speed"])), 0.5, 2.0)

	data["jumpshot_pack_idx"] = maxi(int(cfg.get_value("gameplay", "jumpshot_pack_idx", data["jumpshot_pack_idx"])), 0)
	data["camera_mode"] = clampi(int(cfg.get_value("gameplay", "camera_mode", data["camera_mode"])), 0, 1)
	data["fullscreen"] = bool(cfg.get_value("gameplay", "fullscreen", data["fullscreen"]))

	data["commentary_enabled"] = bool(cfg.get_value("audio", "commentary_enabled", data["commentary_enabled"]))
	data["commentary_volume"] = clampf(float(cfg.get_value("audio", "commentary_volume", data["commentary_volume"])), 0.0, 1.0)
	data["commentary_voice_id"] = str(cfg.get_value("audio", "commentary_voice_id", data["commentary_voice_id"]))
	data["commentary_show_text"] = bool(cfg.get_value("audio", "commentary_show_text", data["commentary_show_text"]))
	data["music_enabled"] = bool(cfg.get_value("audio", "music_enabled", data["music_enabled"]))
	data["music_volume"] = clampf(float(cfg.get_value("audio", "music_volume", data["music_volume"])), 0.0, 1.0)
	data["music_track"] = str(cfg.get_value("audio", "music_track", data["music_track"]))
	return data


static func save_settings(data: Dictionary) -> void:
	var defaults: Dictionary = get_defaults()
	var cfg := ConfigFile.new()

	cfg.set_value("character", "model_id", str(data.get("model_id", defaults["model_id"])))
	cfg.set_value("character", "anim_jumpshot", str(data.get("anim_jumpshot", defaults["anim_jumpshot"])))
	cfg.set_value("character", "anim_idle_ball", str(data.get("anim_idle_ball", defaults["anim_idle_ball"])))
	cfg.set_value("character", "anim_idle_offball", str(data.get("anim_idle_offball", defaults["anim_idle_offball"])))
	cfg.set_value("character", "anim_move", str(data.get("anim_move", defaults["anim_move"])))
	cfg.set_value("character", "anim_finish", str(data.get("anim_finish", defaults["anim_finish"])))
	var save_fps: int = int(data.get("anim_target_fps", defaults["anim_target_fps"]))
	cfg.set_value("character", "anim_target_fps", save_fps if (save_fps == 0 or save_fps == 30 or save_fps == 60) else 60)
	cfg.set_value("character", "dribble_anim_speed", clampf(float(data.get("dribble_anim_speed", defaults["dribble_anim_speed"])), 0.5, 2.0))
	cfg.set_value("character", "shot_anim_speed", clampf(float(data.get("shot_anim_speed", defaults["shot_anim_speed"])), 0.5, 2.0))

	cfg.set_value("gameplay", "jumpshot_pack_idx", maxi(int(data.get("jumpshot_pack_idx", defaults["jumpshot_pack_idx"])), 0))
	cfg.set_value("gameplay", "camera_mode", clampi(int(data.get("camera_mode", defaults["camera_mode"])), 0, 1))
	cfg.set_value("gameplay", "fullscreen", bool(data.get("fullscreen", defaults["fullscreen"])))

	cfg.set_value("audio", "commentary_enabled", bool(data.get("commentary_enabled", defaults["commentary_enabled"])))
	cfg.set_value("audio", "commentary_volume", clampf(float(data.get("commentary_volume", defaults["commentary_volume"])), 0.0, 1.0))
	cfg.set_value("audio", "commentary_voice_id", str(data.get("commentary_voice_id", defaults["commentary_voice_id"])))
	cfg.set_value("audio", "commentary_show_text", bool(data.get("commentary_show_text", defaults["commentary_show_text"])))
	cfg.set_value("audio", "music_enabled", bool(data.get("music_enabled", defaults["music_enabled"])))
	cfg.set_value("audio", "music_volume", clampf(float(data.get("music_volume", defaults["music_volume"])), 0.0, 1.0))
	cfg.set_value("audio", "music_track", str(data.get("music_track", defaults["music_track"])))

	var err: Error = cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("GameSettings: Failed to save settings to %s (err %d)" % [SETTINGS_PATH, err])

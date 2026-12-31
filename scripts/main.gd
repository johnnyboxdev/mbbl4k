extends Node3D
## Phase 1 Shootaround Sandbox Orchestrator.
## Connects BarangayCourt, BasketballHoop, Basketball, HoopsPlayer, FollowCamera,
## ShootaroundHUD, Custom Court Mod Loader (F1), and Settings & Animation Lab (F2/Esc).

@onready var court: BarangayCourt = $BarangayCourt
@onready var ball: Basketball = $Basketball
@onready var player: HoopsPlayer = $HoopsPlayer
@onready var follow_camera: FollowCamera = $FollowCamera
@onready var hud: ShootaroundHUD = $ShootaroundHUD

var stats: ShootaroundStats = ShootaroundStats.new()
var commentary: CommentaryAudio
var court_music: CourtMusicPlayer
var available_courts: Array[CourtModLoader.CourtModEntry] = []
var available_models: Array[CharacterLibrary.ModelEntry] = []
var available_external_anims: Array[CharacterLibrary.AnimEntry] = []
var current_settings: Dictionary = {}

var _applying_settings: bool = false
var _last_applied_rig_sig: String = ""
var _sfx_swish: AudioStreamWAV
var _sfx_player: AudioStreamPlayer


func _ready() -> void:
	_sfx_swish = SfxSynth.make_swish()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)

	commentary = CommentaryAudio.new()
	commentary.name = "CommentaryAudio"
	add_child(commentary)

	court_music = CourtMusicPlayer.new()
	court_music.name = "CourtMusicPlayer"
	add_child(court_music)

	# Wire references
	follow_camera.setup(player, court, ball)
	hud.setup(player, follow_camera)
	player.setup(court, ball, follow_camera)

	# Connect gameplay signals
	player.shot_meter_changed.connect(hud.update_shot_meter)
	player.shot_released.connect(_on_shot_released)
	player.jumpshot_pack_changed.connect(_on_jumpshot_pack_changed)
	player.move_triggered.connect(hud.show_move_feedback)
	player.dunk_slammed.connect(_on_dunk_slammed)

	follow_camera.camera_mode_changed.connect(_on_camera_mode_changed)
	ball.shot_resolved.connect(_on_ball_shot_resolved)
	if court.hoop != null:
		court.hoop.shot_made.connect(_on_hoop_shot_made)

	# Connect live Custom Court Mod Switcher (F1)
	hud.court_selected.connect(_on_court_selected)
	hud.rescan_courts_requested.connect(_refresh_court_mods)
	court.court_mod_applied.connect(_on_court_mod_applied)
	_refresh_court_mods()

	# Connect Settings & Animation Lab (F2 / Esc / Start)
	hud.settings_changed.connect(_on_settings_changed)
	hud.settings_preview_requested.connect(_on_settings_preview_requested)
	hud.settings_rescan_requested.connect(_on_settings_rescan_requested)
	hud.settings_reset_requested.connect(_on_settings_reset_requested)
	hud.settings_test_commentary_requested.connect(_on_settings_test_commentary_requested)
	hud.menu_visibility_changed.connect(_on_menu_visibility_changed)
	hud.open_courts_requested.connect(_on_open_courts_requested)

	current_settings = GameSettings.load_settings()
	_rescan_character_assets()
	_apply_all_settings(current_settings, false)
	if court.active_mod != null:
		court_music.set_court(court.active_mod)
		_sync_settings_ui()

	hud.update_stats(stats)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_settings"):
		var is_esc: bool = event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE
		if hud.is_court_switcher_open():
			if is_esc:
				hud.close_all_menus()
			else:
				_rescan_character_assets()
				_sync_settings_ui()
				hud.toggle_settings_menu()
		else:
			if not hud.is_settings_open():
				_rescan_character_assets()
				_sync_settings_ui()
			hud.toggle_settings_menu()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev: InputEventKey = event as InputEventKey
		var is_f11: bool = key_ev.physical_keycode == KEY_F11
		var is_alt_enter: bool = key_ev.alt_pressed and (key_ev.physical_keycode == KEY_ENTER or key_ev.physical_keycode == KEY_KP_ENTER)
		if is_f11 or is_alt_enter:
			_toggle_fullscreen()
		elif key_ev.physical_keycode == KEY_F1:
			_refresh_court_mods()
			hud.toggle_court_switcher()


func _refresh_court_mods() -> void:
	available_courts = CourtModLoader.discover_courts()
	var active_id: String = court.active_mod.id if court.active_mod != null else CourtModLoader.BUILTIN_ID
	hud.populate_court_list(available_courts, active_id)


func _rescan_character_assets() -> void:
	available_models = CharacterLibrary.discover_models()
	available_external_anims = CharacterLibrary.discover_external_animations()


func _find_model_entry(model_id: String) -> CharacterLibrary.ModelEntry:
	for entry: CharacterLibrary.ModelEntry in available_models:
		if entry.id == model_id:
			return entry
	return available_models[0] if not available_models.is_empty() else null


func _make_rig_sig(settings: Dictionary) -> String:
	var keys: Array[String] = [
		"model_id",
		"anim_jumpshot",
		"anim_idle_ball",
		"anim_idle_offball",
		"anim_move",
		"anim_layup_running",
		"anim_layup_standing",
		"anim_layup_floater",
		"anim_layup_reverse",
		"anim_dunk_running",
		"anim_dunk_standing",
		"anim_target_fps",
		"dribble_anim_speed",
		"shot_anim_speed",
	]
	var parts: PackedStringArray = PackedStringArray()
	for k: String in keys:
		parts.append("%s=%s" % [k, str(settings.get(k, ""))])
	return "|".join(parts)


func _make_non_attr_sig(settings: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var keys: Array = settings.keys()
	keys.sort()
	for k_v: Variant in keys:
		var k: String = str(k_v)
		if k == "attributes":
			continue
		parts.append("%s=%s" % [k, str(settings.get(k, ""))])
	return "|".join(parts)


func _apply_all_settings(settings: Dictionary, save_to_disk: bool, force_sync_ui: bool = false) -> void:
	_applying_settings = true
	var prev_non_attr_sig: String = _make_non_attr_sig(current_settings) if not current_settings.is_empty() else ""
	current_settings = settings.duplicate(true)

	var attrs_raw: Variant = current_settings.get("attributes", {})
	player.apply_attributes(attrs_raw as Dictionary if attrs_raw is Dictionary else {})
	current_settings["attributes"] = player.attributes.to_dict()

	var rig: HoopsCharacterRig = player.get_rig()
	var model_entry: CharacterLibrary.ModelEntry = _find_model_entry(str(current_settings.get("model_id", "")))
	if model_entry != null and rig != null:
		current_settings["model_id"] = model_entry.id
		var next_rig_sig: String = _make_rig_sig(current_settings)
		if rig.active_model_id != model_entry.id or next_rig_sig != _last_applied_rig_sig:
			if rig.active_model_id != model_entry.id:
				rig.set_character_model(model_entry)
			rig.apply_animation_config(current_settings)
			_last_applied_rig_sig = next_rig_sig

	var pack_idx: int = int(current_settings.get("jumpshot_pack_idx", 0))
	player.set_jumpshot_pack_index(pack_idx)
	current_settings["jumpshot_pack_idx"] = player.active_jumpshot_idx

	var cam_mode: int = clampi(int(current_settings.get("camera_mode", 0)), 0, 1)
	current_settings["camera_mode"] = cam_mode
	follow_camera.set_camera_mode(
		FollowCamera.CameraMode.CAM_BROADCAST if cam_mode == 1 else FollowCamera.CameraMode.CAM_2K
	)

	var want_fs: bool = bool(current_settings.get("fullscreen", false))
	if want_fs != _is_fullscreen():
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED
		)

	if commentary != null:
		commentary.enabled = bool(current_settings.get("commentary_enabled", true))
		commentary.volume = clampf(float(current_settings.get("commentary_volume", 0.9)), 0.0, 1.0)
		commentary.preferred_voice_id = str(current_settings.get("commentary_voice_id", ""))
		if not commentary.enabled:
			commentary.stop_speaking()

	if court_music != null:
		court_music.apply_settings(
			bool(current_settings.get("music_enabled", true)),
			float(current_settings.get("music_volume", 0.35)),
			str(current_settings.get("music_track", "auto"))
		)

	_update_form_badge()
	var next_non_attr_sig: String = _make_non_attr_sig(current_settings)
	if force_sync_ui or not save_to_disk or next_non_attr_sig != prev_non_attr_sig:
		_sync_settings_ui()
	if save_to_disk:
		GameSettings.save_settings(current_settings)
	_applying_settings = false


func _sync_settings_ui() -> void:
	var rig: HoopsCharacterRig = player.get_rig()
	var native_anims: Array[String] = rig.get_native_animation_names() if rig != null else []
	var summary: String = rig.get_model_summary() if rig != null else "Procedural 18-joint rig"
	var is_proc: bool = (rig == null) or (not rig.is_using_imported_model())
	var tts_voices: Array[Dictionary] = commentary.get_tts_voices() if commentary != null else []
	var comm_status: String = commentary.get_status_summary() if commentary != null else ""
	var music_tracks: Array[Dictionary] = court_music.get_track_options() if court_music != null else []
	var music_status: String = court_music.get_now_playing_summary() if court_music != null else ""
	var shot_timing_summary: String = rig.get_shot_timing_summary() if rig != null else ""
	hud.populate_settings(
		available_models,
		native_anims,
		available_external_anims,
		player.get_jumpshot_pack_names(),
		current_settings,
		summary,
		is_proc,
		tts_voices,
		comm_status,
		music_tracks,
		music_status,
		shot_timing_summary
	)


func _update_form_badge() -> void:
	var rig: HoopsCharacterRig = player.get_rig()
	var model_entry: CharacterLibrary.ModelEntry = _find_model_entry(str(current_settings.get("model_id", "")))
	var model_name: String = model_entry.display_name if model_entry != null else "Default"
	var is_proc: bool = (rig == null) or (not rig.is_using_imported_model())
	var shot_id: String = str(current_settings.get("anim_jumpshot", ""))
	var form_label: String = "Procedural"
	if not is_proc:
		if shot_id.begins_with("model:"):
			var native_name: String = shot_id.substr(6)
			form_label = native_name if rig.get_native_animation_names().has(native_name) else "Auto"
		elif shot_id.begins_with("extglb:"):
			var payload: String = shot_id.substr(7)
			var sep_idx: int = payload.rfind("::")
			form_label = payload.substr(sep_idx + 2) if sep_idx >= 0 else payload.get_file().get_basename()
		elif shot_id.begins_with("ext:"):
			form_label = shot_id.substr(4).get_file().get_basename()
			for ext: CharacterLibrary.AnimEntry in available_external_anims:
				if ext.id == shot_id:
					form_label = ext.anim_name
					break
		else:
			form_label = "Auto"
	hud.update_active_form_badge(model_name, form_label)


func _on_settings_changed(new_settings: Dictionary) -> void:
	if _applying_settings:
		return
	var prev_model: String = str(current_settings.get("model_id", ""))
	var next_model: String = str(new_settings.get("model_id", prev_model))
	_apply_all_settings(new_settings, true)
	if next_model != prev_model:
		var m: CharacterLibrary.ModelEntry = _find_model_entry(str(current_settings.get("model_id", "")))
		if m != null:
			hud.show_move_feedback("MODEL: %s" % m.display_name)


func _on_settings_preview_requested(slot_key: String) -> void:
	var rig: HoopsCharacterRig = player.get_rig()
	if rig == null:
		return
	rig.preview_slot(slot_key)
	hud.show_move_feedback("PREVIEW: %s" % slot_key.replace("_", " ").to_upper())


func _on_settings_rescan_requested() -> void:
	_rescan_character_assets()
	var clip_count: int = 0
	if commentary != null:
		commentary.rescan_clips()
		commentary.refresh_tts_voices()
		clip_count = commentary.get_loaded_line_count()
	var music_count: int = 0
	if court_music != null:
		court_music.rescan_tracks()
		music_count = court_music.get_custom_track_count()
	_last_applied_rig_sig = ""
	_apply_all_settings(current_settings, false)
	hud.show_move_feedback("RESCANNED: %d MODELS • %d ANIMS • %d/%d VOICE • %d MUSIC" % [
		available_models.size(),
		available_external_anims.size(),
		clip_count,
		ShootaroundStats.LINE_IDS.size(),
		music_count,
	])


func _on_settings_test_commentary_requested() -> void:
	if commentary == null:
		return
	if court_music != null:
		court_music.duck_for_commentary(1.6)
	var res: Dictionary = commentary.play_test_callout()
	hud.show_hype_callout(str(res.get("text", "")), bool(res.get("is_make", true)))


func _on_settings_reset_requested() -> void:
	_rescan_character_assets()
	_apply_all_settings(GameSettings.get_defaults(), true, true)
	hud.show_move_feedback("SETTINGS RESET TO DEFAULTS")


func _on_menu_visibility_changed(any_open: bool) -> void:
	player.input_blocked = any_open
	follow_camera.input_blocked = any_open


func _on_open_courts_requested() -> void:
	_refresh_court_mods()
	hud.toggle_court_switcher()


func _on_jumpshot_pack_changed(pack: JumpShotData) -> void:
	hud.update_jumpshot_pack(pack)
	if not _applying_settings and not current_settings.is_empty():
		current_settings["jumpshot_pack_idx"] = player.active_jumpshot_idx
		GameSettings.save_settings(current_settings)
		_sync_settings_ui()


func _on_camera_mode_changed(mode_name: String) -> void:
	hud.update_camera_mode(mode_name)
	if not _applying_settings and not current_settings.is_empty():
		current_settings["camera_mode"] = 1 if follow_camera.mode == FollowCamera.CameraMode.CAM_BROADCAST else 0
		GameSettings.save_settings(current_settings)
		_sync_settings_ui()


func _on_court_selected(entry: CourtModLoader.CourtModEntry) -> void:
	court.apply_court_mod(entry)
	_refresh_court_mods()


func _on_court_mod_applied(entry: CourtModLoader.CourtModEntry) -> void:
	if court_music != null:
		court_music.set_court(entry)
		_sync_settings_ui()
	hud.update_active_court_name(entry.name)
	hud.show_move_feedback("LOADED: %s" % entry.name)


func _is_fullscreen() -> bool:
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _toggle_fullscreen() -> void:
	var next_fs: bool = not _is_fullscreen()
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if next_fs else DisplayServer.WINDOW_MODE_WINDOWED
	)
	if not current_settings.is_empty():
		current_settings["fullscreen"] = next_fs
		GameSettings.save_settings(current_settings)
		_sync_settings_ui()


func _on_shot_released(plan: ShotSolver.ShotPlan) -> void:
	stats.record_attempt(plan.is_three)
	hud.show_release_feedback(plan)
	hud.update_stats(stats)


func _on_dunk_slammed() -> void:
	follow_camera.add_shake(0.55)


func _on_hoop_shot_made(scored_ball: Node3D, is_clean_swish: bool) -> void:
	if scored_ball != ball:
		return
	if _sfx_player != null and _sfx_swish != null:
		_sfx_player.stream = _sfx_swish
		_sfx_player.volume_db = -1.5 if is_clean_swish else -4.5
		_sfx_player.pitch_scale = randf_range(0.95, 1.07)
		_sfx_player.play()
	ball.mark_scored()


func _on_ball_shot_resolved(made: bool, plan: ShotSolver.ShotPlan) -> void:
	if plan == null:
		return
	var show_text: bool = bool(current_settings.get("commentary_show_text", true))
	if made:
		var hype: String = stats.record_make(plan.is_three, plan.is_green, plan.is_dunk)
		if show_text:
			hud.show_hype_callout(hype, true)
		if commentary != null:
			if court_music != null and commentary.enabled:
				court_music.duck_for_commentary(1.6)
			commentary.play_line(hype, true, plan.is_green, plan.is_dunk)
	else:
		var miss_msg: String = stats.record_miss(plan.outcome)
		if show_text:
			hud.show_hype_callout(miss_msg, false)
		if commentary != null:
			if court_music != null and commentary.enabled:
				court_music.duck_for_commentary(1.6)
			commentary.play_line(miss_msg, false, false, false)
	hud.update_stats(stats)

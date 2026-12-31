class_name ShootaroundHUD
extends CanvasLayer
## Clean Phase 1 Shootaround HUD:
## - Screen-space tracking Shot Meter beside player
## - Top-left Barangay Shootaround scoreboard & FG% / Streak tracker
## - Top-right active Signature Jumpshot pack, Camera mode badge & Settings button
## - Center-top release timing feedback + Taglish streetball hype banner
## - Left-docked Settings & Animation Lab drawer (F2 / Esc / Start)
## - Custom Court Switcher modal (F1)
## - Bottom-left compact Keyboard/Gamepad controls hint

signal court_selected(entry: CourtModLoader.CourtModEntry)
signal rescan_courts_requested()
signal settings_changed(settings: Dictionary)
signal settings_preview_requested(slot_key: String)
signal settings_rescan_requested()
signal settings_reset_requested()
signal menu_visibility_changed(any_open: bool)
signal open_courts_requested()
signal settings_test_commentary_requested()

var player_ref: HoopsPlayer
var camera_ref: Camera3D

var _shot_meter: ShotMeterBar
var _title_label: Label
var _stats_label: Label
var _pack_label: Label
var _model_badge_label: Label
var _camera_label: Label
var _feedback_label: Label
var _hype_label: Label

var _court_modal: PanelContainer
var _court_list_vbox: VBoxContainer
var _mods_path_label: Label

var _settings_modal: PanelContainer
var _model_option: OptionButton
var _model_info_label: Label
var _anim_section_vbox: VBoxContainer
var _anim_disabled_note: Label
var _anim_options: Dictionary = {} ## slot_key -> OptionButton
var _anim_preview_btns: Dictionary = {} ## slot_key -> Button
var _anim_fps_option: OptionButton
var _dribble_speed_slider: HSlider
var _dribble_speed_label: Label
var _shot_speed_slider: HSlider
var _shot_speed_label: Label
var _shot_timing_info_label: Label
var _pack_option: OptionButton
var _camera_option: OptionButton
var _fullscreen_check: CheckButton
var _commentary_enabled_check: CheckButton
var _commentary_text_check: CheckButton
var _commentary_vol_slider: HSlider
var _commentary_vol_label: Label
var _commentary_voice_option: OptionButton
var _commentary_status_label: Label
var _music_enabled_check: CheckButton
var _music_vol_slider: HSlider
var _music_vol_label: Label
var _music_track_option: OptionButton
var _music_status_label: Label

var _updating_settings_ui: bool = false
var _last_settings_snapshot: Dictionary = {}
var _feedback_timer: float = 0.0
var _hype_timer: float = 0.0


func _ready() -> void:
	_build_ui()


func setup(player: HoopsPlayer, cam: Camera3D) -> void:
	player_ref = player
	camera_ref = cam


func _process(delta: float) -> void:
	if _shot_meter != null and _shot_meter.visible and player_ref != null and camera_ref != null:
		var anchor_3d: Vector3 = player_ref.get_meter_anchor_world_pos()
		if not camera_ref.is_position_behind(anchor_3d):
			var screen_pos: Vector2 = camera_ref.unproject_position(anchor_3d)
			_shot_meter.position = screen_pos + Vector2(36.0, -72.0)

	if _feedback_timer > 0.0:
		_feedback_timer = maxf(_feedback_timer - delta, 0.0)
		_feedback_label.modulate.a = clampf(_feedback_timer / 0.45, 0.0, 1.0)
	else:
		_feedback_label.modulate.a = 0.0

	if _hype_timer > 0.0:
		_hype_timer = maxf(_hype_timer - delta, 0.0)
		_hype_label.modulate.a = clampf(_hype_timer / 0.5, 0.0, 1.0)
	else:
		_hype_label.modulate.a = 0.0


func toggle_court_switcher() -> void:
	if _court_modal == null:
		return
	var opening: bool = not _court_modal.visible
	if opening and _settings_modal != null:
		_settings_modal.visible = false
	_court_modal.visible = opening
	menu_visibility_changed.emit(is_any_menu_open())


func toggle_settings_menu() -> void:
	if _settings_modal == null:
		return
	var opening: bool = not _settings_modal.visible
	if opening and _court_modal != null:
		_court_modal.visible = false
	_settings_modal.visible = opening
	menu_visibility_changed.emit(is_any_menu_open())


func close_all_menus() -> void:
	var changed: bool = false
	if _court_modal != null and _court_modal.visible:
		_court_modal.visible = false
		changed = true
	if _settings_modal != null and _settings_modal.visible:
		_settings_modal.visible = false
		changed = true
	if changed:
		menu_visibility_changed.emit(is_any_menu_open())


func is_court_switcher_open() -> bool:
	return _court_modal != null and _court_modal.visible


func is_settings_open() -> bool:
	return _settings_modal != null and _settings_modal.visible


func is_any_menu_open() -> bool:
	return is_court_switcher_open() or is_settings_open()


func populate_court_list(entries: Array[CourtModLoader.CourtModEntry], active_id: String) -> void:
	if _court_list_vbox == null:
		return
	for child: Node in _court_list_vbox.get_children():
		child.queue_free()

	for entry: CourtModLoader.CourtModEntry in entries:
		var btn := Button.new()
		var tag: String = "[DEFAULT]" if entry.is_builtin else ("[ZIP MOD]" if entry.is_zip else "[MOD]")
		var active_mark: String = "  ✓ ACTIVE" if entry.id == active_id else ""
		btn.text = "%s  %s  — by %s%s" % [tag, entry.name, entry.author, active_mark]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0.0, 38.0)
		btn.pressed.connect(func() -> void:
			court_selected.emit(entry)
			_court_modal.visible = false
			menu_visibility_changed.emit(is_any_menu_open())
		)
		_court_list_vbox.add_child(btn)

	if _mods_path_label != null:
		_mods_path_label.text = "Drop court mod folders or .zip packs into:  %s" % CourtModLoader.get_primary_mods_folder_hint()


func populate_settings(
	models: Array[CharacterLibrary.ModelEntry],
	native_anims: Array[String],
	external_anims: Array[CharacterLibrary.AnimEntry],
	jumpshot_pack_names: Array[String],
	settings: Dictionary,
	model_summary: String,
	is_procedural: bool,
	tts_voices: Array[Dictionary] = [],
	commentary_status: String = "",
	music_tracks: Array[Dictionary] = [],
	music_status: String = "",
	shot_timing_summary: String = ""
) -> void:
	if _settings_modal == null:
		return
	_updating_settings_ui = true
	_last_settings_snapshot = settings.duplicate(true)

	# 1. Models dropdown
	_model_option.clear()
	var active_model_id: String = str(settings.get("model_id", ""))
	var selected_model_idx: int = 0
	for i: int in range(models.size()):
		var m: CharacterLibrary.ModelEntry = models[i]
		_model_option.add_item(m.display_name, i)
		_model_option.set_item_metadata(i, m.id)
		if m.id == active_model_id:
			selected_model_idx = i
	if _model_option.item_count > 0:
		_model_option.select(selected_model_idx)

	_model_info_label.text = "%s • %d external" % [model_summary, external_anims.size()]

	# 2. Animation slot dropdowns
	var slot_defs: Array[Dictionary] = [
		{"key": "jumpshot", "setting_key": "anim_jumpshot", "auto_label": ""},
		{"key": "idle_ball", "setting_key": "anim_idle_ball", "auto_label": ""},
		{"key": "idle_offball", "setting_key": "anim_idle_offball", "auto_label": ""},
		{"key": "move", "setting_key": "anim_move", "auto_label": "Auto (Use Idle)"},
		{"key": "finish", "setting_key": "anim_finish", "auto_label": "Auto (Use Jump Shot)"},
	]

	for sdef: Dictionary in slot_defs:
		var slot_key: String = str(sdef["key"])
		var opt: OptionButton = _anim_options.get(slot_key, null) as OptionButton
		var pbtn: Button = _anim_preview_btns.get(slot_key, null) as Button
		if opt == null:
			continue
		opt.clear()
		var item_idx: int = 0
		var auto_label: String = str(sdef["auto_label"])
		if not auto_label.is_empty():
			opt.add_item(auto_label, item_idx)
			opt.set_item_metadata(item_idx, "")
			item_idx += 1

		for nname: String in native_anims:
			opt.add_item("[Model] %s" % nname, item_idx)
			opt.set_item_metadata(item_idx, "model:%s" % nname)
			item_idx += 1

		for ext: CharacterLibrary.AnimEntry in external_anims:
			if ext.source_kind == "glb" and ext.file_path == active_model_id:
				continue
			opt.add_item(ext.display_name, item_idx)
			opt.set_item_metadata(item_idx, ext.id)
			item_idx += 1

		var want_id: String = str(settings.get(str(sdef["setting_key"]), ""))
		var found_idx: int = -1
		for idx: int in range(opt.item_count):
			if str(opt.get_item_metadata(idx)) == want_id:
				found_idx = idx
				break
		if found_idx >= 0:
			opt.select(found_idx)
		elif opt.item_count > 0:
			opt.select(0)

		opt.disabled = is_procedural or opt.item_count == 0
		if pbtn != null:
			pbtn.disabled = is_procedural or opt.item_count == 0

	if _anim_disabled_note != null:
		_anim_disabled_note.visible = is_procedural
	if _anim_section_vbox != null:
		_anim_section_vbox.modulate = Color(1.0, 1.0, 1.0, 0.58 if is_procedural else 1.0)

	# 3. Playback FPS, Dribble Speed & Shot Anim Speed
	var want_fps: int = int(settings.get("anim_target_fps", 60))
	if _anim_fps_option != null:
		var sel_fps_idx: int = 0
		for i: int in range(_anim_fps_option.item_count):
			if int(_anim_fps_option.get_item_metadata(i)) == want_fps:
				sel_fps_idx = i
				break
		_anim_fps_option.select(sel_fps_idx)
		_anim_fps_option.disabled = is_procedural
	var drib_val: float = clampf(float(settings.get("dribble_anim_speed", 1.0)), 0.5, 2.0)
	if _dribble_speed_slider != null:
		_dribble_speed_slider.value = drib_val
		_dribble_speed_slider.editable = not is_procedural
	if _dribble_speed_label != null:
		_dribble_speed_label.text = "%.2fx" % drib_val
	var speed_val: float = clampf(float(settings.get("shot_anim_speed", 1.0)), 0.5, 2.0)
	_shot_speed_slider.value = speed_val
	_shot_speed_slider.editable = not is_procedural
	_shot_speed_label.text = "%.2fx" % speed_val
	if _shot_timing_info_label != null:
		_shot_timing_info_label.text = shot_timing_summary

	# 4. Gameplay & Display controls
	_pack_option.clear()
	for i: int in range(jumpshot_pack_names.size()):
		_pack_option.add_item(jumpshot_pack_names[i], i)
	var pack_idx: int = clampi(int(settings.get("jumpshot_pack_idx", 0)), 0, maxi(jumpshot_pack_names.size() - 1, 0))
	if _pack_option.item_count > 0:
		_pack_option.select(pack_idx)

	var cam_mode: int = clampi(int(settings.get("camera_mode", 0)), 0, 1)
	_camera_option.select(cam_mode)

	_fullscreen_check.button_pressed = bool(settings.get("fullscreen", false))

	# 5. Commentary Audio controls
	if _commentary_enabled_check != null:
		_commentary_enabled_check.button_pressed = bool(settings.get("commentary_enabled", true))
	if _commentary_text_check != null:
		_commentary_text_check.button_pressed = bool(settings.get("commentary_show_text", true))
	if _commentary_vol_slider != null:
		var vol_val: float = clampf(float(settings.get("commentary_volume", 0.9)), 0.0, 1.0)
		_commentary_vol_slider.value = vol_val
		if _commentary_vol_label != null:
			_commentary_vol_label.text = "%d%%" % int(roundf(vol_val * 100.0))
	if _commentary_voice_option != null:
		_commentary_voice_option.clear()
		_commentary_voice_option.add_item("Auto (Best Available)", 0)
		_commentary_voice_option.set_item_metadata(0, "")
		var want_voice: String = str(settings.get("commentary_voice_id", ""))
		var selected_voice_idx: int = 0
		for i: int in range(tts_voices.size()):
			var v: Dictionary = tts_voices[i]
			var vid: String = str(v.get("id", ""))
			var vname: String = str(v.get("name", vid))
			var vlang: String = str(v.get("language", ""))
			var label: String = "%s (%s)" % [vname, vlang] if not vlang.is_empty() else vname
			_commentary_voice_option.add_item(label, i + 1)
			_commentary_voice_option.set_item_metadata(i + 1, vid)
			if vid == want_voice:
				selected_voice_idx = i + 1
		_commentary_voice_option.select(selected_voice_idx)
		_commentary_voice_option.disabled = tts_voices.is_empty()
	if _commentary_status_label != null:
		_commentary_status_label.text = commentary_status

	# 6. Court Music controls
	if _music_enabled_check != null:
		_music_enabled_check.button_pressed = bool(settings.get("music_enabled", true))
	if _music_vol_slider != null:
		var m_vol: float = clampf(float(settings.get("music_volume", 0.35)), 0.0, 1.0)
		_music_vol_slider.value = m_vol
		if _music_vol_label != null:
			_music_vol_label.text = "%d%%" % int(roundf(m_vol * 100.0))
	if _music_track_option != null:
		_music_track_option.clear()
		var want_track: String = str(settings.get("music_track", "auto"))
		var selected_track_idx: int = 0
		if music_tracks.is_empty():
			_music_track_option.add_item("Auto (Court Default)", 0)
			_music_track_option.set_item_metadata(0, "auto")
		else:
			for i: int in range(music_tracks.size()):
				var tr: Dictionary = music_tracks[i]
				var tid: String = str(tr.get("id", "auto"))
				_music_track_option.add_item(str(tr.get("label", tid)), i)
				_music_track_option.set_item_metadata(i, tid)
				if tid == want_track:
					selected_track_idx = i
		_music_track_option.select(selected_track_idx)
	if _music_status_label != null:
		_music_status_label.text = music_status

	_updating_settings_ui = false


func update_active_court_name(court_name: String) -> void:
	if _title_label != null:
		_title_label.text = "MBBL4K  •  %s  (F1: Courts)" % court_name.to_upper()


func update_active_form_badge(model_name: String, shot_form_name: String) -> void:
	if _model_badge_label != null:
		_model_badge_label.text = "RIG: %s  •  FORM: %s" % [model_name, shot_form_name]


func update_shot_meter(
	active: bool,
	progress: float,
	ideal_norm: float,
	green_half_norm: float,
	is_three: bool
) -> void:
	if _shot_meter != null:
		_shot_meter.update_meter(active, progress, ideal_norm, green_half_norm, is_three)


func show_release_feedback(plan: ShotSolver.ShotPlan) -> void:
	if _feedback_label == null or plan == null:
		return
	var detail: String = plan.grade_label
	if not plan.is_dunk and not plan.is_layup:
		var sign_str: String = "+" if plan.timing_error_ms >= 0.0 else ""
		detail = "%s  (%s%dms)" % [plan.grade_label, sign_str, int(roundf(plan.timing_error_ms))]
	_feedback_label.text = detail
	_feedback_label.add_theme_color_override("font_color", plan.grade_color)
	_feedback_timer = 1.65


func show_hype_callout(text: String, is_make: bool) -> void:
	if _hype_label == null:
		return
	_hype_label.text = text
	var col: Color = Color(1.0, 0.86, 0.24) if is_make else Color(0.95, 0.54, 0.42)
	_hype_label.add_theme_color_override("font_color", col)
	_hype_timer = 1.85


func show_move_feedback(move_name: String) -> void:
	if _feedback_label == null:
		return
	_feedback_label.text = move_name
	_feedback_label.add_theme_color_override("font_color", Color(0.58, 0.88, 1.0))
	_feedback_timer = 0.95


func update_stats(stats: ShootaroundStats) -> void:
	if _stats_label == null or stats == null:
		return
	_stats_label.text = "FG: %d/%d (%.0f%%)   |   3PT: %d/%d   |   STREAK: %d  (BEST: %d)" % [
		stats.makes,
		stats.attempts,
		stats.get_fg_percent(),
		stats.three_makes,
		stats.three_attempts,
		stats.current_streak,
		stats.best_streak,
	]


func update_jumpshot_pack(pack: JumpShotData) -> void:
	if _pack_label == null or pack == null:
		return
	_pack_label.text = "JUMPSHOT: %s  (%s / %s)" % [pack.display_name, pack.base_name, pack.release_name]


func update_camera_mode(mode_name: String) -> void:
	if _camera_label != null:
		_camera_label.text = "CAM: %s" % mode_name


func _emit_settings_from_ui() -> void:
	if _updating_settings_ui:
		return
	var out: Dictionary = _last_settings_snapshot.duplicate(true)
	if _model_option != null and _model_option.selected >= 0:
		out["model_id"] = str(_model_option.get_item_metadata(_model_option.selected))

	var key_map: Dictionary = {
		"jumpshot": "anim_jumpshot",
		"idle_ball": "anim_idle_ball",
		"idle_offball": "anim_idle_offball",
		"move": "anim_move",
		"finish": "anim_finish",
	}
	for slot_key: String in key_map:
		var opt: OptionButton = _anim_options.get(slot_key, null) as OptionButton
		if opt != null and opt.selected >= 0 and not opt.disabled:
			out[str(key_map[slot_key])] = str(opt.get_item_metadata(opt.selected))

	if _anim_fps_option != null and _anim_fps_option.selected >= 0:
		out["anim_target_fps"] = int(_anim_fps_option.get_item_metadata(_anim_fps_option.selected))
	if _dribble_speed_slider != null:
		out["dribble_anim_speed"] = _dribble_speed_slider.value
		if _dribble_speed_label != null:
			_dribble_speed_label.text = "%.2fx" % _dribble_speed_slider.value
	if _shot_speed_slider != null:
		out["shot_anim_speed"] = _shot_speed_slider.value
		if _shot_speed_label != null:
			_shot_speed_label.text = "%.2fx" % _shot_speed_slider.value
	if _pack_option != null and _pack_option.selected >= 0:
		out["jumpshot_pack_idx"] = _pack_option.selected
	if _camera_option != null and _camera_option.selected >= 0:
		out["camera_mode"] = _camera_option.selected
	if _fullscreen_check != null:
		out["fullscreen"] = _fullscreen_check.button_pressed
	if _commentary_enabled_check != null:
		out["commentary_enabled"] = _commentary_enabled_check.button_pressed
	if _commentary_text_check != null:
		out["commentary_show_text"] = _commentary_text_check.button_pressed
	if _commentary_vol_slider != null:
		out["commentary_volume"] = _commentary_vol_slider.value
		if _commentary_vol_label != null:
			_commentary_vol_label.text = "%d%%" % int(roundf(_commentary_vol_slider.value * 100.0))
	if _commentary_voice_option != null and _commentary_voice_option.selected >= 0:
		out["commentary_voice_id"] = str(_commentary_voice_option.get_item_metadata(_commentary_voice_option.selected))
	if _music_enabled_check != null:
		out["music_enabled"] = _music_enabled_check.button_pressed
	if _music_vol_slider != null:
		out["music_volume"] = _music_vol_slider.value
		if _music_vol_label != null:
			_music_vol_label.text = "%d%%" % int(roundf(_music_vol_slider.value * 100.0))
	if _music_track_option != null and _music_track_option.selected >= 0:
		out["music_track"] = str(_music_track_option.get_item_metadata(_music_track_option.selected))

	_last_settings_snapshot = out.duplicate(true)
	settings_changed.emit(out)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Screen-space tracking Shot Meter
	_shot_meter = ShotMeterBar.new()
	root.add_child(_shot_meter)

	# 2. Top-left Scoreboard & Shootaround Stats card
	var top_left := _make_panel(Vector2(18.0, 16.0), Vector2(580.0, 68.0))
	root.add_child(top_left)

	var tl_vbox := VBoxContainer.new()
	tl_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	tl_vbox.add_theme_constant_override("separation", 2)
	top_left.add_child(tl_vbox)

	_title_label = Label.new()
	_title_label.text = "MBBL4K  •  BARANGAY 4K COVERED COURT  (F1: COURTS)"
	_title_label.add_theme_font_size_override("font_size", 14)
	_title_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.18))
	tl_vbox.add_child(_title_label)

	_stats_label = Label.new()
	_stats_label.text = "FG: 0/0 (0%)   |   3PT: 0/0   |   STREAK: 0  (BEST: 0)"
	_stats_label.add_theme_font_size_override("font_size", 16)
	_stats_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99))
	tl_vbox.add_child(_stats_label)

	# 3. Top-right Loadout (Active Jumpshot Pack + Model/Form + Camera Mode + Settings Button)
	var top_right := _make_panel(Vector2(-418.0, 16.0), Vector2(400.0, 88.0))
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -418.0
	top_right.offset_right = -18.0
	top_right.offset_top = 16.0
	top_right.offset_bottom = 104.0
	top_right.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(top_right)

	var tr_vbox := VBoxContainer.new()
	tr_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr_vbox.add_theme_constant_override("separation", 2)
	top_right.add_child(tr_vbox)

	_pack_label = Label.new()
	_pack_label.text = "JUMPSHOT: Classic Pinoy J"
	_pack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pack_label.add_theme_font_size_override("font_size", 13)
	_pack_label.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	tr_vbox.add_child(_pack_label)

	_model_badge_label = Label.new()
	_model_badge_label.text = "RIG: adam  •  FORM: Jumper_Longbomb"
	_model_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_model_badge_label.add_theme_font_size_override("font_size", 12)
	_model_badge_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.24))
	tr_vbox.add_child(_model_badge_label)

	var tr_bottom := HBoxContainer.new()
	tr_bottom.alignment = BoxContainer.ALIGNMENT_END
	tr_bottom.add_theme_constant_override("separation", 10)
	tr_vbox.add_child(tr_bottom)

	_camera_label = Label.new()
	_camera_label.text = "CAM: 2K CAM"
	_camera_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_camera_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_camera_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_camera_label.add_theme_font_size_override("font_size", 12)
	_camera_label.add_theme_color_override("font_color", Color(0.68, 0.84, 1.0))
	tr_bottom.add_child(_camera_label)

	var settings_btn := Button.new()
	settings_btn.text = "⚙ Settings (F2)"
	settings_btn.custom_minimum_size = Vector2(124.0, 24.0)
	settings_btn.add_theme_font_size_override("font_size", 11)
	settings_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	settings_btn.pressed.connect(func() -> void: toggle_settings_menu())
	tr_bottom.add_child(settings_btn)

	# 4. Top-center Release Feedback + Pinoy Streetball Commentary
	var center_box := VBoxContainer.new()
	center_box.anchor_left = 0.5
	center_box.anchor_right = 0.5
	center_box.offset_left = -260.0
	center_box.offset_right = 260.0
	center_box.offset_top = 112.0
	center_box.offset_bottom = 192.0
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center_box)

	_feedback_label = Label.new()
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 24)
	_feedback_label.add_theme_constant_override("outline_size", 5)
	_feedback_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.09, 0.9))
	_feedback_label.modulate.a = 0.0
	center_box.add_child(_feedback_label)

	_hype_label = Label.new()
	_hype_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hype_label.add_theme_font_size_override("font_size", 34)
	_hype_label.add_theme_constant_override("outline_size", 7)
	_hype_label.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.08, 0.95))
	_hype_label.modulate.a = 0.0
	center_box.add_child(_hype_label)

	# 5. Bottom-left compact Official NBA 2K14 Pro-Stick Controls Bar
	var controls_panel := _make_panel(Vector2(18.0, -54.0), Vector2(1240.0, 38.0))
	controls_panel.anchor_top = 1.0
	controls_panel.anchor_bottom = 1.0
	controls_panel.offset_left = 18.0
	controls_panel.offset_right = 1258.0
	controls_panel.offset_top = -54.0
	controls_panel.offset_bottom = -16.0
	root.add_child(controls_panel)

	var controls_lbl := Label.new()
	controls_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	controls_lbl.text = "LS: Move • RT: Turbo • X: Shoot(Tap:Fake) • RS Flick: Dribble/Jab • RS Hold: Bank(↑) Jumper/Stepback(↓) Fade(←/→) Layup/Dunk(Rim ↑/↖/↗) • F1: Courts • F2/Esc: Settings • F11: Fullscreen"
	controls_lbl.add_theme_font_size_override("font_size", 11)
	controls_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	controls_panel.add_child(controls_lbl)

	# 6. Interactive Left-Docked Settings & Animation Lab Drawer (F2 / Esc / Start)
	_build_settings_drawer(root)

	# 7. Interactive Custom Court Switcher Modal (F1)
	_build_court_switcher_modal(root)


func _build_settings_drawer(parent: Control) -> void:
	_settings_modal = _make_panel(Vector2(18.0, 94.0), Vector2(470.0, 560.0))
	_settings_modal.anchor_top = 0.0
	_settings_modal.anchor_bottom = 1.0
	_settings_modal.offset_left = 18.0
	_settings_modal.offset_right = 488.0
	_settings_modal.offset_top = 94.0
	_settings_modal.offset_bottom = -64.0
	_settings_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_modal.visible = false
	parent.add_child(_settings_modal)

	var outer := VBoxContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 8)
	_settings_modal.add_child(outer)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	outer.add_child(header)

	var heading := Label.new()
	heading.text = "SETTINGS & ANIMATION LAB"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 16)
	heading.add_theme_color_override("font_color", Color(0.98, 0.78, 0.18))
	header.add_child(heading)

	var rescan_btn := Button.new()
	rescan_btn.text = "Rescan"
	rescan_btn.add_theme_font_size_override("font_size", 12)
	rescan_btn.pressed.connect(func() -> void: settings_rescan_requested.emit())
	header.add_child(rescan_btn)

	var close_btn := Button.new()
	close_btn.text = "Close (Esc)"
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.pressed.connect(func() -> void:
		_settings_modal.visible = false
		menu_visibility_changed.emit(is_any_menu_open())
	)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	# --- Section 1: Character Model ---
	body.add_child(_make_section_label("CHARACTER MODEL"))

	_model_option = OptionButton.new()
	_model_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_option.clip_text = true
	_model_option.item_selected.connect(func(_idx: int) -> void: _emit_settings_from_ui())
	body.add_child(_model_option)

	_model_info_label = Label.new()
	_model_info_label.text = "34 bones • 4 embedded clips"
	_model_info_label.add_theme_font_size_override("font_size", 11)
	_model_info_label.add_theme_color_override("font_color", Color(0.70, 0.82, 0.94))
	body.add_child(_model_info_label)

	body.add_child(HSeparator.new())

	# --- Section 2: Character Animations ---
	body.add_child(_make_section_label("CHARACTER ANIMATIONS"))

	_anim_disabled_note = Label.new()
	_anim_disabled_note.text = "Procedural Rig uses code-driven animations. Select a 3D model above to assign embedded or external .tres clips."
	_anim_disabled_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_anim_disabled_note.add_theme_font_size_override("font_size", 11)
	_anim_disabled_note.add_theme_color_override("font_color", Color(0.95, 0.72, 0.42))
	_anim_disabled_note.visible = false
	body.add_child(_anim_disabled_note)

	_anim_section_vbox = VBoxContainer.new()
	_anim_section_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_anim_section_vbox.add_theme_constant_override("separation", 6)
	body.add_child(_anim_section_vbox)

	var anim_rows: Array[Dictionary] = [
		{"key": "jumpshot", "label": "Jump Shot Form"},
		{"key": "idle_ball", "label": "Idle (With Ball)"},
		{"key": "idle_offball", "label": "Idle (Off-Ball)"},
		{"key": "move", "label": "Move / Dribble"},
		{"key": "finish", "label": "Layup / Dunk"},
	]

	for row_def: Dictionary in anim_rows:
		var slot_key: String = str(row_def["key"])
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)

		var lbl := Label.new()
		lbl.text = str(row_def["label"])
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
		row.add_child(lbl)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 6)

		var opt := OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.clip_text = true
		opt.item_selected.connect(func(_idx: int) -> void: _emit_settings_from_ui())
		hbox.add_child(opt)
		_anim_options[slot_key] = opt

		var pbtn := Button.new()
		pbtn.text = "▶"
		pbtn.tooltip_text = "Preview animation on court"
		pbtn.custom_minimum_size = Vector2(36.0, 0.0)
		pbtn.pressed.connect(func() -> void: settings_preview_requested.emit(slot_key))
		hbox.add_child(pbtn)
		_anim_preview_btns[slot_key] = pbtn

		row.add_child(hbox)
		_anim_section_vbox.add_child(row)

	# Playback FPS selector
	var fps_row := HBoxContainer.new()
	fps_row.add_theme_constant_override("separation", 8)
	var fps_title := Label.new()
	fps_title.text = "Playback FPS"
	fps_title.custom_minimum_size = Vector2(118.0, 0.0)
	fps_title.add_theme_font_size_override("font_size", 12)
	fps_title.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	fps_row.add_child(fps_title)

	_anim_fps_option = OptionButton.new()
	_anim_fps_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_anim_fps_option.clip_text = true
	_anim_fps_option.add_item("60 FPS (60f = 1.0s)", 0)
	_anim_fps_option.set_item_metadata(0, 60)
	_anim_fps_option.add_item("Source File (As Exported)", 1)
	_anim_fps_option.set_item_metadata(1, 0)
	_anim_fps_option.add_item("30 FPS (30f = 1.0s)", 2)
	_anim_fps_option.set_item_metadata(2, 30)
	_anim_fps_option.item_selected.connect(func(_idx: int) -> void: _emit_settings_from_ui())
	fps_row.add_child(_anim_fps_option)
	_anim_section_vbox.add_child(fps_row)

	# Dribble Speed slider
	var drib_row := HBoxContainer.new()
	drib_row.add_theme_constant_override("separation", 8)
	var drib_title := Label.new()
	drib_title.text = "Dribble Speed"
	drib_title.custom_minimum_size = Vector2(118.0, 0.0)
	drib_title.add_theme_font_size_override("font_size", 12)
	drib_title.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	drib_row.add_child(drib_title)

	_dribble_speed_slider = HSlider.new()
	_dribble_speed_slider.min_value = 0.50
	_dribble_speed_slider.max_value = 2.00
	_dribble_speed_slider.step = 0.05
	_dribble_speed_slider.value = 1.00
	_dribble_speed_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dribble_speed_slider.value_changed.connect(func(_v: float) -> void: _emit_settings_from_ui())
	drib_row.add_child(_dribble_speed_slider)

	_dribble_speed_label = Label.new()
	_dribble_speed_label.text = "1.00x"
	_dribble_speed_label.custom_minimum_size = Vector2(46.0, 0.0)
	_dribble_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dribble_speed_label.add_theme_font_size_override("font_size", 12)
	_dribble_speed_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.24))
	drib_row.add_child(_dribble_speed_label)
	_anim_section_vbox.add_child(drib_row)

	# Shot Anim Speed slider
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 8)
	var speed_title := Label.new()
	speed_title.text = "Shot Anim Speed"
	speed_title.custom_minimum_size = Vector2(118.0, 0.0)
	speed_title.add_theme_font_size_override("font_size", 12)
	speed_title.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	speed_row.add_child(speed_title)

	_shot_speed_slider = HSlider.new()
	_shot_speed_slider.min_value = 0.50
	_shot_speed_slider.max_value = 2.00
	_shot_speed_slider.step = 0.05
	_shot_speed_slider.value = 1.00
	_shot_speed_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shot_speed_slider.value_changed.connect(func(_v: float) -> void: _emit_settings_from_ui())
	speed_row.add_child(_shot_speed_slider)

	_shot_speed_label = Label.new()
	_shot_speed_label.text = "1.00x"
	_shot_speed_label.custom_minimum_size = Vector2(46.0, 0.0)
	_shot_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_shot_speed_label.add_theme_font_size_override("font_size", 12)
	_shot_speed_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.24))
	speed_row.add_child(_shot_speed_label)
	_anim_section_vbox.add_child(speed_row)

	_shot_timing_info_label = Label.new()
	_shot_timing_info_label.text = ""
	_shot_timing_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shot_timing_info_label.add_theme_font_size_override("font_size", 11)
	_shot_timing_info_label.add_theme_color_override("font_color", Color(0.68, 0.84, 0.98))
	_anim_section_vbox.add_child(_shot_timing_info_label)

	body.add_child(HSeparator.new())

	# --- Section 3: Gameplay & Display ---
	body.add_child(_make_section_label("GAMEPLAY & DISPLAY"))

	var pack_lbl := Label.new()
	pack_lbl.text = "Jump Shot Timing Pack"
	pack_lbl.add_theme_font_size_override("font_size", 12)
	pack_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	body.add_child(pack_lbl)

	_pack_option = OptionButton.new()
	_pack_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pack_option.clip_text = true
	_pack_option.item_selected.connect(func(_idx: int) -> void: _emit_settings_from_ui())
	body.add_child(_pack_option)

	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 8)
	var cam_lbl := Label.new()
	cam_lbl.text = "Camera Angle"
	cam_lbl.custom_minimum_size = Vector2(118.0, 0.0)
	cam_lbl.add_theme_font_size_override("font_size", 12)
	cam_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	cam_row.add_child(cam_lbl)

	_camera_option = OptionButton.new()
	_camera_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_camera_option.add_item("2K CAM", 0)
	_camera_option.add_item("BROADCAST CAM", 1)
	_camera_option.item_selected.connect(func(_idx: int) -> void: _emit_settings_from_ui())
	cam_row.add_child(_camera_option)
	body.add_child(cam_row)

	var display_row := HBoxContainer.new()
	display_row.add_theme_constant_override("separation", 10)
	_fullscreen_check = CheckButton.new()
	_fullscreen_check.text = "Fullscreen (F11)"
	_fullscreen_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fullscreen_check.toggled.connect(func(_pressed: bool) -> void: _emit_settings_from_ui())
	display_row.add_child(_fullscreen_check)

	var courts_btn := Button.new()
	courts_btn.text = "Open Custom Courts (F1)"
	courts_btn.add_theme_font_size_override("font_size", 11)
	courts_btn.pressed.connect(func() -> void: open_courts_requested.emit())
	display_row.add_child(courts_btn)
	body.add_child(display_row)

	body.add_child(HSeparator.new())

	# --- Section 4: Audio & Court Music ---
	body.add_child(_make_section_label("AUDIO & COURT MUSIC"))

	var comm_toggle_row := HBoxContainer.new()
	comm_toggle_row.add_theme_constant_override("separation", 10)
	_commentary_enabled_check = CheckButton.new()
	_commentary_enabled_check.text = "Commentary Audio"
	_commentary_enabled_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_commentary_enabled_check.toggled.connect(func(_pressed: bool) -> void: _emit_settings_from_ui())
	comm_toggle_row.add_child(_commentary_enabled_check)

	_commentary_text_check = CheckButton.new()
	_commentary_text_check.text = "Show Text"
	_commentary_text_check.toggled.connect(func(_pressed: bool) -> void: _emit_settings_from_ui())
	comm_toggle_row.add_child(_commentary_text_check)
	body.add_child(comm_toggle_row)

	var comm_vol_row := HBoxContainer.new()
	comm_vol_row.add_theme_constant_override("separation", 8)
	var comm_vol_title := Label.new()
	comm_vol_title.text = "Voice Volume"
	comm_vol_title.custom_minimum_size = Vector2(118.0, 0.0)
	comm_vol_title.add_theme_font_size_override("font_size", 12)
	comm_vol_title.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	comm_vol_row.add_child(comm_vol_title)

	_commentary_vol_slider = HSlider.new()
	_commentary_vol_slider.min_value = 0.0
	_commentary_vol_slider.max_value = 1.0
	_commentary_vol_slider.step = 0.05
	_commentary_vol_slider.value = 0.9
	_commentary_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_commentary_vol_slider.value_changed.connect(func(_v: float) -> void: _emit_settings_from_ui())
	comm_vol_row.add_child(_commentary_vol_slider)

	_commentary_vol_label = Label.new()
	_commentary_vol_label.text = "90%"
	_commentary_vol_label.custom_minimum_size = Vector2(46.0, 0.0)
	_commentary_vol_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_commentary_vol_label.add_theme_font_size_override("font_size", 12)
	_commentary_vol_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.24))
	comm_vol_row.add_child(_commentary_vol_label)
	body.add_child(comm_vol_row)

	var comm_voice_row := HBoxContainer.new()
	comm_voice_row.add_theme_constant_override("separation", 6)
	var comm_voice_lbl := Label.new()
	comm_voice_lbl.text = "TTS Voice"
	comm_voice_lbl.custom_minimum_size = Vector2(74.0, 0.0)
	comm_voice_lbl.add_theme_font_size_override("font_size", 12)
	comm_voice_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	comm_voice_row.add_child(comm_voice_lbl)

	_commentary_voice_option = OptionButton.new()
	_commentary_voice_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_commentary_voice_option.clip_text = true
	_commentary_voice_option.item_selected.connect(func(_idx: int) -> void: _emit_settings_from_ui())
	comm_voice_row.add_child(_commentary_voice_option)

	var test_comm_btn := Button.new()
	test_comm_btn.text = "▶ Test"
	test_comm_btn.tooltip_text = "Play next commentary callout"
	test_comm_btn.custom_minimum_size = Vector2(68.0, 0.0)
	test_comm_btn.pressed.connect(func() -> void: settings_test_commentary_requested.emit())
	comm_voice_row.add_child(test_comm_btn)
	body.add_child(comm_voice_row)

	_commentary_status_label = Label.new()
	_commentary_status_label.text = "Checking voice clips / OS TTS..."
	_commentary_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_commentary_status_label.add_theme_font_size_override("font_size", 11)
	_commentary_status_label.add_theme_color_override("font_color", Color(0.70, 0.82, 0.94))
	body.add_child(_commentary_status_label)

	# Court Music sub-block
	_music_enabled_check = CheckButton.new()
	_music_enabled_check.text = "Court Music"
	_music_enabled_check.toggled.connect(func(_pressed: bool) -> void: _emit_settings_from_ui())
	body.add_child(_music_enabled_check)

	var music_vol_row := HBoxContainer.new()
	music_vol_row.add_theme_constant_override("separation", 8)
	var music_vol_title := Label.new()
	music_vol_title.text = "Music Volume"
	music_vol_title.custom_minimum_size = Vector2(118.0, 0.0)
	music_vol_title.add_theme_font_size_override("font_size", 12)
	music_vol_title.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	music_vol_row.add_child(music_vol_title)

	_music_vol_slider = HSlider.new()
	_music_vol_slider.min_value = 0.0
	_music_vol_slider.max_value = 1.0
	_music_vol_slider.step = 0.05
	_music_vol_slider.value = 0.35
	_music_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_vol_slider.value_changed.connect(func(_v: float) -> void: _emit_settings_from_ui())
	music_vol_row.add_child(_music_vol_slider)

	_music_vol_label = Label.new()
	_music_vol_label.text = "35%"
	_music_vol_label.custom_minimum_size = Vector2(46.0, 0.0)
	_music_vol_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_music_vol_label.add_theme_font_size_override("font_size", 12)
	_music_vol_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.24))
	music_vol_row.add_child(_music_vol_label)
	body.add_child(music_vol_row)

	var music_track_row := HBoxContainer.new()
	music_track_row.add_theme_constant_override("separation", 6)
	var music_track_lbl := Label.new()
	music_track_lbl.text = "Court Track"
	music_track_lbl.custom_minimum_size = Vector2(74.0, 0.0)
	music_track_lbl.add_theme_font_size_override("font_size", 12)
	music_track_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	music_track_row.add_child(music_track_lbl)

	_music_track_option = OptionButton.new()
	_music_track_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_track_option.clip_text = true
	_music_track_option.item_selected.connect(func(_idx: int) -> void: _emit_settings_from_ui())
	music_track_row.add_child(_music_track_option)
	body.add_child(music_track_row)

	_music_status_label = Label.new()
	_music_status_label.text = "Now Playing: Barangay Sunset Lo-Fi (84 BPM)"
	_music_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_music_status_label.add_theme_font_size_override("font_size", 11)
	_music_status_label.add_theme_color_override("font_color", Color(0.70, 0.82, 0.94))
	body.add_child(_music_status_label)

	# Footer
	outer.add_child(HSeparator.new())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	outer.add_child(footer)

	var hint := Label.new()
	hint.text = "Models: assets/characters/ • Anims: assets/animations/ • Voice: assets/audio/commentary/ • Music: assets/audio/music/ or mods/music/"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90))
	footer.add_child(hint)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Defaults"
	reset_btn.add_theme_font_size_override("font_size", 11)
	reset_btn.pressed.connect(func() -> void: settings_reset_requested.emit())
	footer.add_child(reset_btn)


func _build_court_switcher_modal(parent: Control) -> void:
	_court_modal = _make_panel(Vector2.ZERO, Vector2(620.0, 420.0))
	_court_modal.anchor_left = 0.5
	_court_modal.anchor_right = 0.5
	_court_modal.anchor_top = 0.5
	_court_modal.anchor_bottom = 0.5
	_court_modal.offset_left = -310.0
	_court_modal.offset_right = 310.0
	_court_modal.offset_top = -210.0
	_court_modal.offset_bottom = 210.0
	_court_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_court_modal.visible = false
	parent.add_child(_court_modal)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 10)
	_court_modal.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var heading := Label.new()
	heading.text = "MBBL4K CUSTOM COURTS  (MOD LOADER)"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 18)
	heading.add_theme_color_override("font_color", Color(0.98, 0.78, 0.18))
	header.add_child(heading)

	var rescan_btn := Button.new()
	rescan_btn.text = "Rescan Mods"
	rescan_btn.pressed.connect(func() -> void: rescan_courts_requested.emit())
	header.add_child(rescan_btn)

	var close_btn := Button.new()
	close_btn.text = "Close (F1)"
	close_btn.pressed.connect(func() -> void:
		_court_modal.visible = false
		menu_visibility_changed.emit(is_any_menu_open())
	)
	header.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_court_list_vbox = VBoxContainer.new()
	_court_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_court_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_court_list_vbox)

	_mods_path_label = Label.new()
	_mods_path_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mods_path_label.add_theme_font_size_override("font_size", 12)
	_mods_path_label.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	vbox.add_child(_mods_path_label)


func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.18))
	return lbl


func _make_panel(pos: Vector2, panel_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = pos
	panel.size = panel_size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.14, 0.84)
	style.border_color = Color(0.95, 0.76, 0.18, 0.60)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	return panel

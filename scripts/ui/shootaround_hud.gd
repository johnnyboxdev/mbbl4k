class_name ShootaroundHUD
extends CanvasLayer
## Clean Phase 1 Shootaround HUD:
## - Screen-space tracking Shot Meter beside player
## - Top-left Barangay Shootaround scoreboard & FG% / Streak tracker
## - Top-right active Signature Jumpshot pack & Camera mode badge
## - Center-top release timing feedback + Taglish streetball hype banner
## - Bottom-left compact Keyboard/Gamepad controls hint

signal court_selected(entry: CourtModLoader.CourtModEntry)
signal rescan_courts_requested()

var player_ref: HoopsPlayer
var camera_ref: Camera3D

var _shot_meter: ShotMeterBar
var _title_label: Label
var _stats_label: Label
var _pack_label: Label
var _camera_label: Label
var _feedback_label: Label
var _hype_label: Label
var _court_modal: PanelContainer
var _court_list_vbox: VBoxContainer
var _mods_path_label: Label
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
	if _court_modal != null:
		_court_modal.visible = not _court_modal.visible


func is_court_switcher_open() -> bool:
	return _court_modal != null and _court_modal.visible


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
		)
		_court_list_vbox.add_child(btn)

	if _mods_path_label != null:
		_mods_path_label.text = "Drop court mod folders or .zip packs into:  %s" % CourtModLoader.get_primary_mods_folder_hint()


func update_active_court_name(court_name: String) -> void:
	if _title_label != null:
		_title_label.text = "MBBL4K  •  %s  (F1: Courts)" % court_name.to_upper()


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

	# 3. Top-right Loadout (Active Jumpshot Pack + Camera Mode)
	var top_right := _make_panel(Vector2(-358.0, 16.0), Vector2(340.0, 64.0))
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -358.0
	top_right.offset_right = -18.0
	top_right.offset_top = 16.0
	top_right.offset_bottom = 80.0
	root.add_child(top_right)

	var tr_vbox := VBoxContainer.new()
	tr_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	top_right.add_child(tr_vbox)

	_pack_label = Label.new()
	_pack_label.text = "JUMPSHOT: Classic Pinoy J"
	_pack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pack_label.add_theme_font_size_override("font_size", 14)
	_pack_label.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	tr_vbox.add_child(_pack_label)

	_camera_label = Label.new()
	_camera_label.text = "CAM: 2K CAM"
	_camera_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_camera_label.add_theme_font_size_override("font_size", 13)
	_camera_label.add_theme_color_override("font_color", Color(0.68, 0.84, 1.0))
	tr_vbox.add_child(_camera_label)

	# 4. Top-center Release Feedback + Pinoy Streetball Commentary
	var center_box := VBoxContainer.new()
	center_box.anchor_left = 0.5
	center_box.anchor_right = 0.5
	center_box.offset_left = -260.0
	center_box.offset_right = 260.0
	center_box.offset_top = 92.0
	center_box.offset_bottom = 172.0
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
	var controls_panel := _make_panel(Vector2(18.0, -54.0), Vector2(1220.0, 38.0))
	controls_panel.anchor_top = 1.0
	controls_panel.anchor_bottom = 1.0
	controls_panel.offset_left = 18.0
	controls_panel.offset_right = 1238.0
	controls_panel.offset_top = -54.0
	controls_panel.offset_bottom = -16.0
	root.add_child(controls_panel)

	var controls_lbl := Label.new()
	controls_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	controls_lbl.text = "LS: Move • RT: Turbo • X: Shoot(Tap:Fake) • RS Flick: Dribble/Jab • RS Hold: Bank(↑) Jumper/Stepback(↓) Fade(←/→) Layup/Dunk(Rim ↑/↖/↗) • Y: Post Up • F1: Custom Courts • F11: Fullscreen"
	controls_lbl.add_theme_font_size_override("font_size", 11)
	controls_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	controls_panel.add_child(controls_lbl)

	# 6. Interactive Custom Court Switcher Modal (F1)
	_build_court_switcher_modal(root)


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
	close_btn.pressed.connect(func() -> void: _court_modal.visible = false)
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

extends Node3D
## Phase 1 Shootaround Sandbox Orchestrator.
## Connects BarangayCourt, BasketballHoop, Basketball, HoopsPlayer, FollowCamera, and ShootaroundHUD.

@onready var court: BarangayCourt = $BarangayCourt
@onready var ball: Basketball = $Basketball
@onready var player: HoopsPlayer = $HoopsPlayer
@onready var follow_camera: FollowCamera = $FollowCamera
@onready var hud: ShootaroundHUD = $ShootaroundHUD

var stats: ShootaroundStats = ShootaroundStats.new()
var available_courts: Array[CourtModLoader.CourtModEntry] = []
var _sfx_swish: AudioStreamWAV
var _sfx_player: AudioStreamPlayer


func _ready() -> void:
	_sfx_swish = SfxSynth.make_swish()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)

	# Wire references
	follow_camera.setup(player, court, ball)
	hud.setup(player, follow_camera)
	player.setup(court, ball, follow_camera)

	# Connect gameplay signals
	player.shot_meter_changed.connect(hud.update_shot_meter)
	player.shot_released.connect(_on_shot_released)
	player.jumpshot_pack_changed.connect(hud.update_jumpshot_pack)
	player.move_triggered.connect(hud.show_move_feedback)
	player.dunk_slammed.connect(_on_dunk_slammed)

	follow_camera.camera_mode_changed.connect(hud.update_camera_mode)
	ball.shot_resolved.connect(_on_ball_shot_resolved)
	if court.hoop != null:
		court.hoop.shot_made.connect(_on_hoop_shot_made)

	# Connect live Custom Court Mod Switcher (F1)
	hud.court_selected.connect(_on_court_selected)
	hud.rescan_courts_requested.connect(_refresh_court_mods)
	court.court_mod_applied.connect(_on_court_mod_applied)
	_refresh_court_mods()

	hud.update_stats(stats)


func _unhandled_input(event: InputEvent) -> void:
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


func _on_court_selected(entry: CourtModLoader.CourtModEntry) -> void:
	court.apply_court_mod(entry)
	_refresh_court_mods()


func _on_court_mod_applied(entry: CourtModLoader.CourtModEntry) -> void:
	hud.update_active_court_name(entry.name)
	hud.show_move_feedback("LOADED: %s" % entry.name)


func _toggle_fullscreen() -> void:
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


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
	if made:
		var hype: String = stats.record_make(plan.is_three, plan.is_green, plan.is_dunk)
		hud.show_hype_callout(hype, true)
	else:
		var miss_msg: String = stats.record_miss(plan.outcome)
		hud.show_hype_callout(miss_msg, false)
	hud.update_stats(stats)

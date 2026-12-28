class_name HoopsPlayer
extends CharacterBody3D
## Phase 1 Basketball Player Controller (CharacterBody3D) with full NBA 2K14 Pro-Stick controls:
##
## RIGHT STICK FLICKS (< 0.135s):
##   Live Dribble:
##     - Left / Right (same hand)     -> Hesitation
##     - Left / Right (opposite hand) -> Crossover (to that hand)
##     - Up                           -> In-and-Out
##     - Down (no RT)                 -> Behind-the-Back
##     - RT + Down                    -> Stepback Dribble (hop-back escape, keeps dribble alive)
##   Triple-Threat (standing before dribbling):
##     - Left / Right                 -> Jab Step
##     - Up / Down                    -> Pump Fake
##
## RIGHT STICK HOLDS (>= 0.135s; fast 0.085s near rim):
##   Near Rim + Moving Toward Hoop (RS Up / Up+Left / Up+Right):
##     - No RT                        -> Straight / Left-Hand / Right-Hand Layup
##     - With RT (Turbo)              -> Two-Hand / Left-Hand / Right-Hand Dunk
##   Perimeter:
##     - Hold Up                      -> Tim Duncan Bank Shot (off the glass!)
##     - Hold Down (standing, no RT)  -> Regular Jump Shot
##     - Hold Down (moving or RT)     -> Stepback Jumper
##     - Hold Left / Right            -> Left / Right Fadeaway Jumper
##
## BUTTONS (Official NBA 2K14 Xbox / PC):
##   - X (or D / LMB): Tap = Pump Fake anywhere | Hold = Jump Shot / Layup / Dunk
##   - A (or Space): Pass (in solo shootaround, calls ball back when empty-handed)
##   - Y (or E): Hold = Post Up (back-to-basket) | Tap when empty-handed = Call Ball
##   - RT (Shift): Sprint / Turbo | LT (Ctrl): Protect Ball / Isomotion

signal shot_meter_changed(active: bool, progress: float, ideal_norm: float, green_half_norm: float, is_three: bool)
signal shot_released(plan: ShotSolver.ShotPlan)
signal jumpshot_pack_changed(pack: JumpShotData)
signal move_triggered(move_name: String)
signal dunk_slammed()

enum PlayerState {
	FREE_MOVE,
	CROSSOVER,
	HESITATION,
	IN_AND_OUT,
	BEHIND_THE_BACK,
	STEPBACK_DRIBBLE,
	JAB_STEP,
	PUMP_FAKE,
	JUMP_SHOT_GATHER,
	JUMP_SHOT_FOLLOWTHROUGH,
	LAYUP_DRIVE,
	DUNK_DRIVE,
}

const WALK_SPEED: float = 4.95
const SPRINT_SPEED: float = 7.25
const POST_SPEED: float = 2.65
const ACCEL: float = 28.0
const DECEL: float = 24.0

const PUMP_FAKE_MAX_HOLD: float = 0.14
const PUMP_FAKE_DURATION: float = 0.30
const JAB_STEP_DURATION: float = 0.26
const RS_TRIGGER_MAG: float = 0.50
const RS_RESET_MAG: float = 0.24
const RS_HOLD_THRESHOLD_PERIMETER: float = 0.135
const RS_HOLD_THRESHOLD_RIM: float = 0.085

@export var dribble_package: DribblePackageData
@export var jumpshot_packs: Array[JumpShotData] = []

var court_ref: BarangayCourt
var ball_ref: Basketball
var camera_ref: Camera3D

var state: PlayerState = PlayerState.FREE_MOVE
var has_ball: bool = true
var active_jumpshot_idx: int = 0
var dribble_hand: float = 1.0 ## +1.0 = Right hand, -1.0 = Left hand
var _gravity: float = 9.8
var _is_triple_threat: bool = true
var _is_posting_up: bool = false
var _is_protecting_ball: bool = false

# Dribble & Pro-Stick Flick-vs-Hold Buffer
var _dribble_phase: float = 0.0
var _prev_dribble_phase: float = 0.0
var _move_timer: float = 0.0
var _move_duration: float = 0.24
var _move_from_hand: float = 1.0
var _move_burst_vel: Vector3 = Vector3.ZERO
var _jab_side: float = 1.0

var _rs_armed: bool = true
var _rs_pending: bool = false
var _rs_hold_timer: float = 0.0
var _rs_peak_dir: Vector2 = Vector2.ZERO
var _rs_pending_sprinting: bool = false
var _shot_from_right_stick: bool = false

# Jump shot / Fadeaway / Stepback / Layup / Dunk state
var _shot_hold_time: float = 0.0
var _shot_gather_speed: float = 0.0
var _active_shot_kind: ShotSolver.ShotKind = ShotSolver.ShotKind.REGULAR
var _shot_drift_vel: Vector3 = Vector3.ZERO
var _fade_lean_side: float = 0.0 ## -1 left fade, +1 right fade, 0 neutral
var _jump_offset_y: float = 0.0
var _followthrough_timer: float = 0.0
var _pump_fake_timer: float = 0.0

var _drive_elapsed: float = 0.0
var _drive_duration: float = 0.52
var _drive_start_pos: Vector3 = Vector3.ZERO
var _drive_target_pos: Vector3 = Vector3.ZERO
var _drive_ball_released: bool = false
var _drive_finish_hand: int = 0 ## -1 = Left hand, 0 = Two-hand/Straight, +1 = Right hand
var _walk_cycle: float = 0.0

# Procedural articulated rig nodes (swap VisualRoot with Blender .glb later!)
var _visual_root: Node3D
var _body_pivot: Node3D
var _head_node: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _right_hand_socket: Marker3D
var _left_hand_socket: Marker3D
var _foot_ring_mat: StandardMaterial3D

var _sfx_player: AudioStreamPlayer
var _sfx_green: AudioStreamWAV
var _sfx_dunk: AudioStreamWAV


func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	if dribble_package == null:
		dribble_package = load("res://data/packs/street_dribble.tres") as DribblePackageData
	if jumpshot_packs.is_empty():
		jumpshot_packs.append(load("res://data/packs/default_jumpshot.tres") as JumpShotData)
		jumpshot_packs.append(load("res://data/packs/quick_release_jumpshot.tres") as JumpShotData)
	collision_layer = 1 << 1 # Layer 2: Player
	collision_mask = 1 # Layer 1: CourtFloor & walls
	_build_collider_and_procedural_rig()
	_setup_audio()


func setup(court: BarangayCourt, ball: Basketball, cam: Camera3D) -> void:
	court_ref = court
	ball_ref = ball
	camera_ref = cam
	give_ball_immediately()
	jumpshot_pack_changed.emit(get_active_jumpshot())


func get_active_jumpshot() -> JumpShotData:
	if jumpshot_packs.is_empty():
		return JumpShotData.new()
	return jumpshot_packs[active_jumpshot_idx % jumpshot_packs.size()]


func give_ball_immediately() -> void:
	has_ball = true
	_is_triple_threat = true
	if ball_ref != null:
		ball_ref.set_controlled()
	state = PlayerState.FREE_MOVE
	_jump_offset_y = 0.0
	_shot_hold_time = 0.0
	_shot_from_right_stick = false
	_rs_pending = false
	_fade_lean_side = 0.0
	_shot_drift_vel = Vector3.ZERO
	shot_meter_changed.emit(false, 0.0, 0.65, 0.06, false)


func get_meter_anchor_world_pos() -> Vector3:
	return global_position + Vector3(0.0, 2.38 + _jump_offset_y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_ball"):
		give_ball_immediately()
	elif event.is_action_pressed("pass_ball"):
		if not has_ball:
			give_ball_immediately()
			move_triggered.emit("CALL FOR PASS")
		else:
			move_triggered.emit("PASS (SOLO PRACTICE)")
	elif event.is_action_pressed("bounce_pass"):
		if has_ball:
			var flashy: bool = Input.is_action_pressed("modifier_lt")
			move_triggered.emit("FLASHY PASS" if flashy else "BOUNCE PASS")
	elif event.is_action_pressed("post_up"):
		if not has_ball:
			give_ball_immediately()
			move_triggered.emit("REBOUND / CALL BALL")
	elif event.is_action_pressed("swap_jumpshot"):
		if not jumpshot_packs.is_empty():
			active_jumpshot_idx = (active_jumpshot_idx + 1) % jumpshot_packs.size()
			jumpshot_pack_changed.emit(get_active_jumpshot())


func _physics_process(delta: float) -> void:
	if court_ref == null or ball_ref == null:
		return

	var rs_vec: Vector2 = _get_right_stick_vec()
	if rs_vec.length() < RS_RESET_MAG and not _rs_pending:
		_rs_armed = true

	_is_posting_up = has_ball and Input.is_action_pressed("post_up") and state == PlayerState.FREE_MOVE
	_is_protecting_ball = has_ball and Input.is_action_pressed("modifier_lt") and state == PlayerState.FREE_MOVE

	match state:
		PlayerState.FREE_MOVE:
			_tick_free_move(delta, rs_vec)
		PlayerState.CROSSOVER, PlayerState.HESITATION, PlayerState.IN_AND_OUT, PlayerState.BEHIND_THE_BACK, PlayerState.STEPBACK_DRIBBLE:
			_tick_dribble_move(delta, rs_vec)
		PlayerState.JAB_STEP:
			_tick_jab_step(delta, rs_vec)
		PlayerState.PUMP_FAKE:
			_tick_pump_fake(delta, rs_vec)
		PlayerState.JUMP_SHOT_GATHER:
			_tick_jump_shot_gather(delta, rs_vec)
		PlayerState.JUMP_SHOT_FOLLOWTHROUGH:
			_tick_jump_shot_followthrough(delta)
		PlayerState.LAYUP_DRIVE:
			_tick_drive_finish(delta, false)
		PlayerState.DUNK_DRIVE:
			_tick_drive_finish(delta, true)

	_check_auto_rebound_pickup()
	_update_procedural_rig(delta)
	_update_controlled_ball(delta)


func _tick_free_move(delta: float, rs_vec: Vector2) -> void:
	var move_dir: Vector3 = _get_camera_relative_move_dir()
	var is_sprinting: bool = Input.is_action_pressed("sprint") and move_dir.length() > 0.1 and not _is_posting_up

	var base_speed: float = WALK_SPEED
	if _is_posting_up:
		base_speed = POST_SPEED
	elif is_sprinting:
		base_speed = SPRINT_SPEED
	elif _is_protecting_ball:
		base_speed = WALK_SPEED * 0.78

	var target_vel: Vector3 = move_dir * (base_speed * dribble_package.speed_multiplier)
	var accel_rate: float = ACCEL if move_dir.length() > 0.05 else DECEL
	velocity.x = move_toward(velocity.x, target_vel.x, accel_rate * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, accel_rate * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if has_ball and horiz_speed > 0.35:
		_is_triple_threat = false

	if _is_posting_up:
		# Classic 2K Post Up: back turned toward the basket!
		_face_away_from_hoop(delta * 10.0)
	elif horiz_speed > 0.25:
		var target_yaw: float = atan2(-velocity.x, -velocity.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 13.0, 1.0))
	elif has_ball:
		_face_hoop(delta * 8.5)

	if has_ball:
		# Only bounce the ball when actively dribbling (not in stationary Triple-Threat).
		if not _is_triple_threat:
			var hz: float = dribble_package.dribble_hz_sprint if is_sprinting else dribble_package.dribble_hz_jog
			if _is_posting_up:
				hz *= 0.75
			elif horiz_speed < 0.25:
				hz *= 0.82
			_prev_dribble_phase = _dribble_phase
			_dribble_phase = fposmod(_dribble_phase + delta * hz, 1.0)
			if _prev_dribble_phase < 0.5 and _dribble_phase >= 0.5:
				ball_ref.play_dribble_bounce_sfx(-6.0 if horiz_speed < 0.25 else -3.5)

		# 1. Right Stick Pro-Stick (Flick = Dribble/Triple-Threat, Hold = Shot/Bank/Fade/Stepback/Layup/Dunk)
		if _process_pro_stick(delta, rs_vec, is_sprinting, move_dir):
			return

		# 2. X button (or Keyboard D / LMB): Tap = Pump Fake, Hold = Standard Shot or Rim Finish
		if Input.is_action_just_pressed("shoot"):
			_rs_pending = false
			_initiate_button_shot(is_sprinting, move_dir)


func _process_pro_stick(delta: float, rs_vec: Vector2, is_sprinting: bool, move_dir: Vector3) -> bool:
	var mag: float = rs_vec.length()

	# Start tracking a new Right Stick gesture when pushed out from neutral.
	if not _rs_pending:
		if _rs_armed and mag >= RS_TRIGGER_MAG:
			_rs_pending = true
			_rs_hold_timer = 0.0
			_rs_peak_dir = rs_vec.normalized()
			_rs_pending_sprinting = Input.is_action_pressed("sprint")
		return false

	# Currently inside the tiny Flick-vs-Hold classification window.
	_rs_hold_timer += delta
	if mag >= 0.40:
		_rs_peak_dir = rs_vec.normalized()
	_rs_pending_sprinting = _rs_pending_sprinting or Input.is_action_pressed("sprint")

	# Case 1: Stick returned to neutral quickly -> FLICK! (Dribble Move or Triple-Threat Jab/Fake)
	if mag < RS_RESET_MAG:
		_rs_pending = false
		_rs_armed = true
		_execute_rs_flick(_rs_peak_dir, _rs_pending_sprinting, move_dir)
		return true

	# Case 2: Stick stayed held past threshold -> HOLD! (Directional Layup/Dunk or Bank/Regular/Stepback/Fadeaway)
	var rim_attack_intent: bool = _is_in_rim_attack_zone(move_dir) and _rs_peak_dir.y < -0.25
	var hold_threshold: float = RS_HOLD_THRESHOLD_RIM if rim_attack_intent else RS_HOLD_THRESHOLD_PERIMETER
	if _rs_hold_timer >= hold_threshold:
		_rs_pending = false
		_rs_armed = false
		_execute_rs_hold(_rs_peak_dir, _rs_pending_sprinting or is_sprinting, move_dir, _rs_hold_timer)
		return true

	return false


func _execute_rs_flick(dir: Vector2, turbo: bool, move_dir: Vector3) -> void:
	var rx: float = dir.x
	var ry: float = dir.y

	# Option B: Triple-Threat context (haven't started dribbling yet -> Jab Steps & Pump Fakes!)
	if _is_triple_threat and not _is_posting_up:
		if absf(rx) >= absf(ry):
			_start_jab_step(1.0 if rx > 0.0 else -1.0)
		else:
			_start_pump_fake()
		return

	# Live Dribble Pro-Stick Flicks!
	if absf(ry) > absf(rx):
		if ry < 0.0:
			# Flick UP -> In-and-Out!
			_start_in_and_out(move_dir)
		else:
			# Flick DOWN -> Behind-the-Back (no RT) OR Stepback Dribble (with RT Turbo)!
			if turbo:
				_start_stepback_dribble()
			else:
				_start_behind_the_back(-dribble_hand, move_dir)
	else:
		# Flick LEFT / RIGHT -> Same side = Hesitation, Opposite side = Crossover!
		var target_hand: float = 1.0 if rx > 0.0 else -1.0
		if target_hand == dribble_hand:
			_start_hesitation(target_hand, move_dir)
		else:
			_start_crossover(target_hand, move_dir)


func _execute_rs_hold(dir: Vector2, turbo: bool, move_dir: Vector3, already_held: float) -> void:
	var rx: float = dir.x
	var ry: float = dir.y

	# 1. Close to rim + moving toward basket + holding RS UP / UP-LEFT / UP-RIGHT -> Directional Layup or Turbo Dunk!
	if _is_in_rim_attack_zone(move_dir) and ry < -0.25:
		var rim: Vector3 = court_ref.get_rim_position()
		var finish_hand: int = 0
		if rx < -0.34:
			finish_hand = -1 # Left-hand layup / dunk
		elif rx > 0.34:
			finish_hand = 1  # Right-hand layup / dunk
		var dist_to_rim: float = Vector2(rim.x - global_position.x, rim.z - global_position.z).length()
		var do_dunk: bool = turbo and dist_to_rim <= 3.15
		_start_drive_finish(do_dunk, rim, finish_hand)
		return

	# 2. Perimeter / Post Hold RS -> Bank Shot (Up), Regular/Stepback (Down), Fadeaway (Left/Right)!
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var shot_kind: ShotSolver.ShotKind = ShotSolver.ShotKind.REGULAR
	var drift_vel: Vector3 = Vector3.ZERO
	var lean_side: float = 0.0

	if absf(ry) >= absf(rx):
		if ry < 0.0:
			# Hold RS UP -> Tim Duncan Bank Shot off the glass!
			shot_kind = ShotSolver.ShotKind.BANK_SHOT
			move_triggered.emit("BANK SHOT")
		else:
			# Hold RS DOWN -> Regular Jump Shot (standing) OR Stepback Jumper (moving or RT Turbo)!
			if turbo or horiz_speed > 1.35:
				shot_kind = ShotSolver.ShotKind.STEPBACK
				drift_vel = -_get_hoop_forward_vector() * 2.55
				move_triggered.emit("STEPBACK JUMPER")
			else:
				shot_kind = ShotSolver.ShotKind.REGULAR
	else:
		# Hold RS LEFT / RIGHT -> Fadeaway Jumper!
		shot_kind = ShotSolver.ShotKind.FADEAWAY
		lean_side = 1.0 if rx > 0.0 else -1.0
		var right_vec: Vector3 = _get_hoop_right_vector()
		var back_vec: Vector3 = -_get_hoop_forward_vector()
		drift_vel = (right_vec * lean_side * 1.95 + back_vec * 0.95)
		move_triggered.emit("FADEAWAY RIGHT" if lean_side > 0.0 else "FADEAWAY LEFT")

	_begin_jump_shot_gather(true, already_held, shot_kind, drift_vel, lean_side)


func _initiate_button_shot(is_sprinting: bool, move_dir: Vector3) -> void:
	# X button (or D / LMB): close driving triggers Layup / Turbo Dunk; perimeter enters Gather (quick tap = Pump Fake!)
	if _is_in_rim_attack_zone(move_dir):
		var rim: Vector3 = court_ref.get_rim_position()
		var dist_to_rim: float = Vector2(rim.x - global_position.x, rim.z - global_position.z).length()
		var finish_hand: int = 1 if dribble_hand > 0.0 else -1
		_start_drive_finish(is_sprinting and dist_to_rim <= 3.0, rim, finish_hand)
		return

	_begin_jump_shot_gather(false, 0.0, ShotSolver.ShotKind.REGULAR, Vector3.ZERO, 0.0)


func _begin_jump_shot_gather(
	from_rs: bool,
	initial_hold: float,
	shot_kind: ShotSolver.ShotKind,
	drift_vel: Vector3,
	lean_side: float
) -> void:
	state = PlayerState.JUMP_SHOT_GATHER
	_is_triple_threat = false
	_is_posting_up = false
	_shot_from_right_stick = from_rs
	_shot_hold_time = initial_hold
	_shot_gather_speed = Vector2(velocity.x, velocity.z).length()
	_active_shot_kind = shot_kind
	_shot_drift_vel = drift_vel
	_fade_lean_side = lean_side
	_jump_offset_y = 0.0


func _start_crossover(target_hand: float, move_dir: Vector3) -> void:
	state = PlayerState.CROSSOVER
	_is_triple_threat = false
	_move_timer = 0.0
	_move_duration = dribble_package.crossover_duration
	_move_from_hand = dribble_hand
	dribble_hand = target_hand
	_dribble_phase = 0.0

	var right_vec: Vector3 = _get_hoop_right_vector()
	var burst_dir: Vector3 = (right_vec * dribble_hand + move_dir * 0.65).normalized()
	_move_burst_vel = burst_dir * dribble_package.crossover_burst_speed
	ball_ref.play_dribble_bounce_sfx(-2.0)
	move_triggered.emit("CROSSOVER RIGHT" if target_hand > 0.0 else "CROSSOVER LEFT")


func _start_hesitation(target_hand: float, move_dir: Vector3) -> void:
	state = PlayerState.HESITATION
	_is_triple_threat = false
	_move_timer = 0.0
	_move_duration = dribble_package.crossover_duration * 0.95
	_move_from_hand = target_hand
	dribble_hand = target_hand
	_dribble_phase = 0.0

	var right_vec: Vector3 = _get_hoop_right_vector()
	var burst_dir: Vector3 = (right_vec * target_hand * 0.65 + move_dir * 0.55).normalized()
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 0.72)
	ball_ref.play_dribble_bounce_sfx(-3.0)
	move_triggered.emit("HESITATION")


func _start_in_and_out(move_dir: Vector3) -> void:
	state = PlayerState.IN_AND_OUT
	_is_triple_threat = false
	_move_timer = 0.0
	_move_duration = dribble_package.crossover_duration * 0.96
	_move_from_hand = dribble_hand
	_dribble_phase = 0.0

	var right_vec: Vector3 = _get_hoop_right_vector()
	var fwd_vec: Vector3 = _get_hoop_forward_vector()
	var burst_dir: Vector3 = (right_vec * dribble_hand * 0.85 + fwd_vec * 0.65 + move_dir * 0.45).normalized()
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 1.05)
	ball_ref.play_dribble_bounce_sfx(-2.2)
	move_triggered.emit("IN & OUT")


func _start_behind_the_back(target_hand: float, move_dir: Vector3) -> void:
	state = PlayerState.BEHIND_THE_BACK
	_is_triple_threat = false
	_move_timer = 0.0
	_move_duration = dribble_package.crossover_duration * 1.15
	_move_from_hand = dribble_hand
	dribble_hand = target_hand
	_dribble_phase = 0.0

	var right_vec: Vector3 = _get_hoop_right_vector()
	var to_hoop: Vector3 = _get_hoop_forward_vector()
	var burst_dir: Vector3 = (right_vec * target_hand * 1.05 + to_hoop * 0.45 + move_dir * 0.5).normalized()
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 1.08)
	ball_ref.play_dribble_bounce_sfx(-1.5)
	move_triggered.emit("BEHIND THE BACK")


func _start_stepback_dribble() -> void:
	state = PlayerState.STEPBACK_DRIBBLE
	_is_triple_threat = false
	_move_timer = 0.0
	_move_duration = 0.30
	_move_from_hand = dribble_hand
	_dribble_phase = 0.0

	var back_vec: Vector3 = -_get_hoop_forward_vector()
	var right_vec: Vector3 = _get_hoop_right_vector()
	var burst_dir: Vector3 = (back_vec * 1.15 + right_vec * dribble_hand * 0.25).normalized()
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 1.18)
	ball_ref.play_dribble_bounce_sfx(-1.5)
	move_triggered.emit("STEPBACK ESCAPE")


func _start_jab_step(side: float) -> void:
	state = PlayerState.JAB_STEP
	_move_timer = 0.0
	_jab_side = side
	dribble_hand = side
	move_triggered.emit("JAB STEP RIGHT" if side > 0.0 else "JAB STEP LEFT")


func _tick_jab_step(delta: float, rs_vec: Vector2) -> void:
	_move_timer += delta
	velocity = Vector3.ZERO
	_face_hoop(delta * 16.0)

	# Allow attacking or shooting smoothly out of a Jab Step!
	if _move_timer >= 0.14:
		var move_dir: Vector3 = _get_camera_relative_move_dir()
		if move_dir.length() > 0.30:
			_is_triple_threat = false
			state = PlayerState.FREE_MOVE
			return
		var is_sprinting: bool = Input.is_action_pressed("sprint")
		if Input.is_action_just_pressed("shoot"):
			_initiate_button_shot(is_sprinting, move_dir)
			return
		if _process_pro_stick(delta, rs_vec, is_sprinting, move_dir):
			return

	if _move_timer >= JAB_STEP_DURATION:
		state = PlayerState.FREE_MOVE


func _tick_dribble_move(delta: float, rs_vec: Vector2) -> void:
	_move_timer += delta
	var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
	var move_dir: Vector3 = _get_camera_relative_move_dir()
	var is_sprinting: bool = Input.is_action_pressed("sprint")

	var blended_vel: Vector3
	if state == PlayerState.STEPBACK_DRIBBLE:
		# Crisp hop-back deceleration so you land squared up behind the 3PT arc!
		blended_vel = _move_burst_vel.lerp(Vector3.ZERO, ease(t, 1.4))
		_jump_offset_y = sin(t * PI) * 0.14
	else:
		blended_vel = _move_burst_vel.lerp(move_dir * SPRINT_SPEED, t * 0.62)
		_jump_offset_y = 0.0

	velocity.x = blended_vel.x
	velocity.z = blended_vel.z
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	if state == PlayerState.STEPBACK_DRIBBLE:
		_face_hoop(delta * 18.0)
	elif Vector2(velocity.x, velocity.z).length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), minf(delta * 15.0, 1.0))

	# Smooth combo chaining & pull-up shooting out of dribble moves!
	if t >= 0.55:
		if Input.is_action_just_pressed("shoot"):
			_jump_offset_y = 0.0
			_initiate_button_shot(is_sprinting, move_dir)
			return
		if _process_pro_stick(delta, rs_vec, is_sprinting, move_dir):
			_jump_offset_y = 0.0
			return

	if t >= 1.0:
		_jump_offset_y = 0.0
		state = PlayerState.FREE_MOVE


func _start_pump_fake() -> void:
	state = PlayerState.PUMP_FAKE
	_pump_fake_timer = 0.0
	_jump_offset_y = 0.0
	_shot_hold_time = 0.0
	_shot_from_right_stick = false
	_rs_pending = false
	shot_meter_changed.emit(false, 0.0, 0.65, 0.05, false)
	move_triggered.emit("PUMP FAKE")


func _tick_pump_fake(delta: float, rs_vec: Vector2) -> void:
	_pump_fake_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, DECEL * 1.4 * delta)
	velocity.z = move_toward(velocity.z, 0.0, DECEL * 1.4 * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0
	_face_hoop(delta * 16.0)

	if _pump_fake_timer >= 0.14:
		var move_dir: Vector3 = _get_camera_relative_move_dir()
		var is_sprinting: bool = Input.is_action_pressed("sprint")
		if Input.is_action_just_pressed("shoot"):
			_initiate_button_shot(is_sprinting, move_dir)
			return
		if _process_pro_stick(delta, rs_vec, is_sprinting, move_dir):
			return

	if _pump_fake_timer >= PUMP_FAKE_DURATION:
		state = PlayerState.FREE_MOVE


func _is_in_rim_attack_zone(move_dir: Vector3) -> bool:
	var rim: Vector3 = court_ref.get_rim_position()
	var to_rim_flat: Vector3 = Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	var dist_to_rim: float = to_rim_flat.length()
	if dist_to_rim > 3.55 or dist_to_rim < 0.1 or move_dir.length() <= 0.15:
		return false
	return move_dir.normalized().dot(to_rim_flat.normalized()) > 0.35


func _tick_jump_shot_gather(delta: float, rs_vec: Vector2) -> void:
	var js: JumpShotData = get_active_jumpshot()
	_shot_hold_time += delta

	# Apply Stepback / Fadeaway aerial drift or standard set-shot braking!
	if _shot_drift_vel.length_squared() > 0.01:
		var drift_fade: float = clampf(1.0 - (_shot_hold_time / maxf(js.max_hold_time, 0.4)) * 0.65, 0.2, 1.0)
		velocity.x = _shot_drift_vel.x * drift_fade
		velocity.z = _shot_drift_vel.z * drift_fade
	else:
		velocity.x = move_toward(velocity.x, 0.0, DECEL * 1.15 * delta)
		velocity.z = move_toward(velocity.z, 0.0, DECEL * 1.15 * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0
	_face_hoop(delta * 18.0)

	var still_holding: bool = (rs_vec.length() >= 0.30) if _shot_from_right_stick else Input.is_action_pressed("shoot")

	# Quick Tap on X -> Pump Fake! (Right Stick holds already passed the flick threshold.)
	if not _shot_from_right_stick and not still_holding and _shot_hold_time < PUMP_FAKE_MAX_HOLD:
		_start_pump_fake()
		return

	if _shot_hold_time > js.gather_time:
		var air_duration: float = maxf(js.max_hold_time - js.gather_time, 0.25)
		var air_t: float = clampf((_shot_hold_time - js.gather_time) / air_duration, 0.0, 1.0)
		_jump_offset_y = sin(air_t * PI) * js.jump_height
	else:
		_jump_offset_y = 0.0

	var show_meter: bool = _shot_from_right_stick or _shot_hold_time >= 0.085
	var progress: float = clampf(_shot_hold_time / js.max_hold_time, 0.0, 1.0)
	var ideal_norm: float = clampf(js.peak_release_time / js.max_hold_time, 0.1, 0.95)
	var green_half_norm: float = clampf((js.green_window_ms * 0.001) / js.max_hold_time, 0.02, 0.22)
	var is_three: bool = court_ref.court_data.is_three_pointer(global_position)
	shot_meter_changed.emit(show_meter, progress, ideal_norm, green_half_norm, is_three)

	if not still_holding or _shot_hold_time >= js.max_hold_time:
		_release_jump_shot(js)


func _release_jump_shot(js: JumpShotData) -> void:
	var release_world: Vector3 = global_position + Vector3(0.0, _jump_offset_y, 0.0)
	release_world += global_transform.basis * js.ball_release_offset

	var plan: ShotSolver.ShotPlan = ShotSolver.evaluate_jump_shot(
		release_world,
		global_position,
		court_ref.court_data,
		js,
		_shot_hold_time,
		_shot_gather_speed,
		_gravity,
		_active_shot_kind
	)

	has_ball = false
	_shot_from_right_stick = false
	ball_ref.launch_shot(release_world, plan, court_ref.hoop)
	shot_meter_changed.emit(false, 0.0, 0.65, 0.05, plan.is_three)
	shot_released.emit(plan)

	if plan.is_green and _sfx_player != null and _sfx_green != null:
		_sfx_player.stream = _sfx_green
		_sfx_player.volume_db = -4.0
		_sfx_player.pitch_scale = 1.0
		_sfx_player.play()

	state = PlayerState.JUMP_SHOT_FOLLOWTHROUGH
	_followthrough_timer = 0.34


func _tick_jump_shot_followthrough(delta: float) -> void:
	_followthrough_timer -= delta
	_jump_offset_y = move_toward(_jump_offset_y, 0.0, 3.6 * delta)
	velocity.x = move_toward(velocity.x, 0.0, DECEL * delta)
	velocity.z = move_toward(velocity.z, 0.0, DECEL * delta)
	move_and_slide()
	global_position.y = 0.0

	if _followthrough_timer <= 0.0 and _jump_offset_y <= 0.01:
		_jump_offset_y = 0.0
		_fade_lean_side = 0.0
		_shot_drift_vel = Vector3.ZERO
		state = PlayerState.FREE_MOVE


func _start_drive_finish(is_dunk: bool, rim: Vector3, finish_hand: int = 0) -> void:
	state = PlayerState.DUNK_DRIVE if is_dunk else PlayerState.LAYUP_DRIVE
	_is_triple_threat = false
	_is_posting_up = false
	_drive_elapsed = 0.0
	_drive_duration = 0.56 if is_dunk else 0.52
	_drive_ball_released = false
	_drive_finish_hand = finish_hand
	_drive_start_pos = global_position

	var to_rim: Vector3 = Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	var dir: Vector3 = to_rim.normalized() if to_rim.length() > 0.05 else Vector3(0.0, 0.0, -1.0)
	var right_vec: Vector3 = dir.cross(Vector3.UP).normalized()

	# Swing slightly to the chosen finishing hand side (left-hand / right-hand layup or dunk!).
	var side_offset: Vector3 = right_vec * (float(finish_hand) * (0.34 if not is_dunk else 0.20))
	var landing_offset: float = 0.42 if is_dunk else 0.82
	_drive_target_pos = Vector3(rim.x, 0.0, rim.z) - dir * landing_offset + side_offset
	rotation.y = atan2(-dir.x, -dir.z)
	velocity = Vector3.ZERO


func _tick_drive_finish(delta: float, is_dunk: bool) -> void:
	_drive_elapsed += delta
	var t: float = clampf(_drive_elapsed / _drive_duration, 0.0, 1.0)
	var rim: Vector3 = court_ref.get_rim_position()

	global_position = _drive_start_pos.lerp(_drive_target_pos, ease(t, -1.6))
	global_position.y = 0.0
	var peak_jump: float = 1.18 if is_dunk else 0.80
	_jump_offset_y = sin(t * PI) * peak_jump
	_face_hoop(delta * 20.0)

	var release_t: float = 0.56 if is_dunk else 0.48
	if not _drive_ball_released and t >= release_t:
		_drive_ball_released = true
		has_ball = false

		if is_dunk:
			var dunk_label: String = "TWO-HAND DUNK!"
			if _drive_finish_hand < 0:
				dunk_label = "LEFT-HAND DUNK!"
			elif _drive_finish_hand > 0:
				dunk_label = "RIGHT-HAND DUNK!"

			var plan := ShotSolver.ShotPlan.new()
			plan.shot_kind = ShotSolver.ShotKind.DUNK
			plan.outcome = ShotSolver.Outcome.SWISH
			plan.is_make = true
			plan.is_green = true
			plan.is_dunk = true
			plan.grade_label = dunk_label
			plan.grade_color = Color(1.0, 0.78, 0.18)
			plan.target_pos = rim
			plan.launch_velocity = Vector3(0.0, -6.2, 0.0)
			plan.backspin_rad_sec = 4.0

			ball_ref.launch_shot(rim + Vector3(0.0, 0.14, 0.0), plan, court_ref.hoop)
			court_ref.hoop.trigger_net_swish(1.0)
			if _sfx_player != null and _sfx_dunk != null:
				_sfx_player.stream = _sfx_dunk
				_sfx_player.volume_db = -1.5
				_sfx_player.pitch_scale = randf_range(0.96, 1.05)
				_sfx_player.play()
			shot_released.emit(plan)
			dunk_slammed.emit()
		else:
			var layup_label: String = "LAYUP"
			if _drive_finish_hand < 0:
				layup_label = "LEFT-HAND LAYUP"
			elif _drive_finish_hand > 0:
				layup_label = "RIGHT-HAND LAYUP"

			var side_shift: Vector3 = global_transform.basis.x * (float(_drive_finish_hand) * 0.24)
			var release_pos: Vector3 = global_position + Vector3(0.0, _jump_offset_y + 2.18, 0.0) + side_shift
			var layup_plan: ShotSolver.ShotPlan = ShotSolver.build_layup_plan(
				release_pos,
				court_ref.court_data,
				0.88,
				layup_label,
				_gravity
			)
			ball_ref.launch_shot(release_pos, layup_plan, court_ref.hoop)
			shot_released.emit(layup_plan)

	if t >= 1.0:
		_jump_offset_y = 0.0
		state = PlayerState.FREE_MOVE


func _check_auto_rebound_pickup() -> void:
	if has_ball or ball_ref == null or not ball_ref.can_be_picked_up():
		return
	var dist_flat: float = Vector2(
		ball_ref.global_position.x - global_position.x,
		ball_ref.global_position.z - global_position.z
	).length()
	if dist_flat <= 1.25 and ball_ref.global_position.y <= 2.35:
		has_ball = true
		_is_triple_threat = Vector2(velocity.x, velocity.z).length() < 0.35
		ball_ref.set_controlled()
		_dribble_phase = 0.0


func _update_controlled_ball(delta: float) -> void:
	if not has_ball or ball_ref == null:
		return

	var base_pos: Vector3 = global_position + Vector3(0.0, _jump_offset_y, 0.0)
	var b: Basis = global_transform.basis

	match state:
		PlayerState.FREE_MOVE:
			if _is_triple_threat:
				var tt_offset := Vector3(dribble_hand * 0.22, 1.12, -0.34)
				ball_ref.set_controlled_transform(base_pos + b * tt_offset)
			else:
				var bounce_wave: float = absf(cos(_dribble_phase * PI))
				var height_curve: float = pow(bounce_wave, 0.62)
				var max_h: float = dribble_package.hand_height * (0.78 if (_is_protecting_ball or _is_posting_up) else 1.0)
				var ball_y: float = lerpf(Basketball.BALL_RADIUS, max_h, height_curve)
				var fwd_z: float = -dribble_package.hand_forward_offset * (0.85 if _is_protecting_ball else 1.0)
				var local_offset := Vector3(dribble_hand * dribble_package.hand_side_offset, ball_y, fwd_z)
				ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(-delta * 6.0, 0.0, 0.0))

		PlayerState.CROSSOVER:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			var x_pos: float = lerpf(
				_move_from_hand * dribble_package.hand_side_offset,
				dribble_hand * dribble_package.hand_side_offset,
				t
			)
			var y_pos: float = lerpf(Basketball.BALL_RADIUS, dribble_package.hand_height * 0.84, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(x_pos, y_pos, -dribble_package.hand_forward_offset - 0.10)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(0.0, 0.0, delta * 14.0 * dribble_hand))

		PlayerState.HESITATION:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			# High-pocket hang dribble hesitation on the same hand!
			var hang_y: float = lerpf(Basketball.BALL_RADIUS + 0.12, dribble_package.hand_height * 1.14, sin(t * PI))
			var local_offset := Vector3(dribble_hand * (dribble_package.hand_side_offset + 0.06), hang_y, -dribble_package.hand_forward_offset)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(-delta * 4.0, 0.0, 0.0))

		PlayerState.IN_AND_OUT:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			# Whip ball sharply inward toward center then snap back outside on the SAME hand!
			var inward: float = sin(t * PI) * 0.30
			var x_pos: float = dribble_hand * (dribble_package.hand_side_offset - inward)
			var y_pos: float = lerpf(Basketball.BALL_RADIUS, dribble_package.hand_height * 0.90, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(x_pos, y_pos, -dribble_package.hand_forward_offset - 0.08)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(-delta * 9.0, 0.0, 0.0))

		PlayerState.BEHIND_THE_BACK:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			var x_pos: float = lerpf(
				_move_from_hand * dribble_package.hand_side_offset,
				dribble_hand * dribble_package.hand_side_offset,
				t
			)
			var z_pos: float = lerpf(-dribble_package.hand_forward_offset, 0.36, sin(t * PI))
			var y_pos: float = lerpf(Basketball.BALL_RADIUS + 0.04, dribble_package.hand_height * 0.78, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(x_pos, y_pos, z_pos)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(0.0, delta * 12.0 * dribble_hand, 0.0))

		PlayerState.STEPBACK_DRIBBLE:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			var y_pos: float = lerpf(Basketball.BALL_RADIUS, dribble_package.hand_height * 0.96, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(dribble_hand * dribble_package.hand_side_offset, y_pos, -dribble_package.hand_forward_offset)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(delta * 10.0, 0.0, 0.0))

		PlayerState.JAB_STEP:
			var t: float = clampf(_move_timer / JAB_STEP_DURATION, 0.0, 1.0)
			var jab: float = sin(t * PI)
			var local_offset := Vector3(_jab_side * (0.22 + jab * 0.26), 1.06, -0.34 - jab * 0.14)
			ball_ref.set_controlled_transform(base_pos + b * local_offset)

		PlayerState.PUMP_FAKE:
			var t: float = clampf(_pump_fake_timer / PUMP_FAKE_DURATION, 0.0, 1.0)
			var fake_lift: float = sin(t * PI)
			var pocket := Vector3(0.08 * dribble_hand, 1.18, -0.34)
			var fake_peak := Vector3(0.10, 1.92, -0.32)
			var local_pos: Vector3 = pocket.lerp(fake_peak, fake_lift)
			ball_ref.set_controlled_transform(base_pos + b * local_pos)

		PlayerState.JUMP_SHOT_GATHER:
			var js: JumpShotData = get_active_jumpshot()
			var lift_t: float = clampf(_shot_hold_time / maxf(js.peak_release_time, 0.2), 0.0, 1.0)
			var pocket := Vector3(0.08, 1.22, -0.34)
			var local_pos: Vector3 = pocket.lerp(js.ball_release_offset, ease(lift_t, 0.55))
			ball_ref.set_controlled_transform(base_pos + b * local_pos)

		PlayerState.LAYUP_DRIVE, PlayerState.DUNK_DRIVE:
			var t: float = clampf(_drive_elapsed / _drive_duration, 0.0, 1.0)
			var lift: float = lerpf(1.30, 2.42, clampf(t * 1.85, 0.0, 1.0))
			var x_hand: float = 0.0 if _drive_finish_hand == 0 else (float(_drive_finish_hand) * 0.24)
			var local_pos := Vector3(x_hand, lift, -0.34)
			ball_ref.set_controlled_transform(base_pos + b * local_pos)


func _update_procedural_rig(delta: float) -> void:
	if _visual_root == null:
		return

	if _foot_ring_mat != null and court_ref != null and court_ref.court_data != null:
		var is_three: bool = court_ref.court_data.is_three_pointer(global_position)
		var ring_col: Color = Color(1.0, 0.80, 0.16, 0.85) if is_three else Color(0.24, 0.84, 1.0, 0.65)
		if _is_posting_up:
			ring_col = Color(0.96, 0.34, 0.22, 0.85)
		_foot_ring_mat.albedo_color = ring_col
		_foot_ring_mat.emission = Color(ring_col.r, ring_col.g, ring_col.b)

	_visual_root.position.y = _jump_offset_y
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()

	if horiz_speed > 0.25 and state == PlayerState.FREE_MOVE:
		_walk_cycle += delta * (horiz_speed * 2.15)
	else:
		_walk_cycle = lerp(_walk_cycle, 0.0, minf(delta * 8.0, 1.0))

	var stride: float = sin(_walk_cycle) * clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0) * 0.58

	var target_l_leg: float = stride
	var target_r_leg: float = -stride
	var target_l_arm: float = -stride * 0.65
	var target_r_arm: float = stride * 0.65
	var body_pitch: float = -clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0) * 0.14
	var body_roll: float = 0.0
	var body_yaw: float = 0.0

	if state == PlayerState.FREE_MOVE and has_ball:
		if _is_posting_up:
			body_pitch = -0.32
			target_l_arm = -0.85
			target_r_arm = -0.85
		elif _is_triple_threat:
			body_pitch = -0.14
			target_l_arm = -0.78
			target_r_arm = -0.78
		else:
			if _is_protecting_ball:
				body_pitch = -0.26
			var pump: float = -0.55 - absf(cos(_dribble_phase * PI)) * 0.35
			if dribble_hand > 0.0:
				target_r_arm = pump
			else:
				target_l_arm = pump
	elif state == PlayerState.CROSSOVER:
		body_pitch = -0.28
		body_roll = -dribble_hand * 0.24
		target_l_arm = -0.90
		target_r_arm = -0.90
	elif state == PlayerState.HESITATION:
		body_pitch = -0.06
		body_roll = -dribble_hand * 0.12
		target_l_arm = -0.70
		target_r_arm = -0.70
	elif state == PlayerState.IN_AND_OUT:
		body_pitch = -0.24
		body_roll = -dribble_hand * 0.20
		target_l_arm = -0.82
		target_r_arm = -0.82
	elif state == PlayerState.BEHIND_THE_BACK:
		var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
		body_pitch = -0.24
		body_roll = -dribble_hand * 0.20
		body_yaw = sin(t * PI) * dribble_hand * 0.52
		target_l_arm = 0.45 if dribble_hand > 0.0 else -0.65
		target_r_arm = 0.45 if dribble_hand < 0.0 else -0.65
	elif state == PlayerState.STEPBACK_DRIBBLE:
		body_pitch = 0.12
		target_l_arm = -0.75
		target_r_arm = -0.75
	elif state == PlayerState.JAB_STEP:
		var t: float = clampf(_move_timer / JAB_STEP_DURATION, 0.0, 1.0)
		var jab: float = sin(t * PI)
		body_pitch = -0.22 * jab
		body_roll = -_jab_side * 0.24 * jab
		if _jab_side > 0.0:
			target_r_leg = -0.55 * jab
		else:
			target_l_leg = -0.55 * jab
		target_l_arm = -0.90
		target_r_arm = -0.90
	elif state == PlayerState.PUMP_FAKE:
		var t: float = clampf(_pump_fake_timer / PUMP_FAKE_DURATION, 0.0, 1.0)
		var lift: float = sin(t * PI)
		body_pitch = lerpf(-0.14, 0.08, lift)
		target_r_arm = lerpf(-0.75, -2.15, lift)
		target_l_arm = lerpf(-0.75, -2.05, lift)
		target_l_leg = -0.18 * lift
		target_r_leg = -0.18 * lift
	elif state == PlayerState.JUMP_SHOT_GATHER:
		var js: JumpShotData = get_active_jumpshot()
		var lift: float = clampf(_shot_hold_time / maxf(js.peak_release_time, 0.2), 0.0, 1.0)
		target_r_arm = lerpf(-0.9, -2.65, lift)
		target_l_arm = lerpf(-0.85, -2.35, lift)
		body_pitch = lerpf(-0.18, 0.24 if _active_shot_kind == ShotSolver.ShotKind.STEPBACK else 0.08, lift)
		body_roll = -_fade_lean_side * 0.28 * lift
		target_l_leg = -0.25 * (1.0 - lift)
		target_r_leg = -0.25 * (1.0 - lift)
	elif state == PlayerState.JUMP_SHOT_FOLLOWTHROUGH:
		target_r_arm = -2.45
		target_l_arm = -1.85
		body_pitch = 0.18 if _active_shot_kind == ShotSolver.ShotKind.STEPBACK else 0.06
		body_roll = -_fade_lean_side * 0.24
	elif state == PlayerState.DUNK_DRIVE:
		body_pitch = -0.22
		if _drive_finish_hand < 0:
			target_l_arm = -2.95
			target_r_arm = -0.55
		elif _drive_finish_hand > 0:
			target_r_arm = -2.95
			target_l_arm = -0.55
		else:
			target_r_arm = -2.85
			target_l_arm = -2.85
	elif state == PlayerState.LAYUP_DRIVE:
		body_pitch = -0.14
		if _drive_finish_hand < 0:
			target_l_arm = -2.65
			target_r_arm = -0.55
		elif _drive_finish_hand > 0:
			target_r_arm = -2.65
			target_l_arm = -0.55
		else:
			target_r_arm = -2.55
			target_l_arm = -1.95

	var k: float = minf(delta * 16.0, 1.0)
	_left_leg.rotation.x = lerp(_left_leg.rotation.x, target_l_leg, k)
	_right_leg.rotation.x = lerp(_right_leg.rotation.x, target_r_leg, k)
	_left_arm.rotation.x = lerp(_left_arm.rotation.x, target_l_arm, k)
	_right_arm.rotation.x = lerp(_right_arm.rotation.x, target_r_arm, k)
	_body_pivot.rotation.x = lerp(_body_pivot.rotation.x, body_pitch, k)
	_body_pivot.rotation.y = lerp(_body_pivot.rotation.y, body_yaw, k)
	_body_pivot.rotation.z = lerp(_body_pivot.rotation.z, body_roll, k)


func _get_right_stick_vec() -> Vector2:
	return Input.get_vector("rs_left", "rs_right", "rs_up", "rs_down")


func _get_camera_relative_move_dir() -> Vector3:
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input_vec.length() < 0.05:
		return Vector3.ZERO

	if camera_ref != null:
		var cam_forward: Vector3 = -camera_ref.global_transform.basis.z
		cam_forward.y = 0.0
		cam_forward = cam_forward.normalized()
		var cam_right: Vector3 = camera_ref.global_transform.basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized()
		var world_dir: Vector3 = cam_right * input_vec.x - cam_forward * input_vec.y
		return world_dir.normalized()

	return Vector3(input_vec.x, 0.0, input_vec.y).normalized()


func _get_hoop_forward_vector() -> Vector3:
	var rim: Vector3 = court_ref.get_rim_position()
	var v := Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	return v.normalized() if v.length() > 0.05 else Vector3(0.0, 0.0, -1.0)


func _get_hoop_right_vector() -> Vector3:
	var fwd: Vector3 = _get_hoop_forward_vector()
	return fwd.cross(Vector3.UP).normalized()


func _face_hoop(weight: float) -> void:
	var rim: Vector3 = court_ref.get_rim_position()
	var dx: float = rim.x - global_position.x
	var dz: float = rim.z - global_position.z
	if dx * dx + dz * dz > 0.01:
		var target_yaw: float = atan2(-dx, -dz)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(weight, 1.0))


func _face_away_from_hoop(weight: float) -> void:
	var rim: Vector3 = court_ref.get_rim_position()
	var dx: float = global_position.x - rim.x
	var dz: float = global_position.z - rim.z
	if dx * dx + dz * dz > 0.01:
		var target_yaw: float = atan2(-dx, -dz)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(weight, 1.0))


func _build_collider_and_procedural_rig() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.90
	col.shape = cap
	col.position = Vector3(0.0, 0.95, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.position = Vector3(0.0, 0.96, 0.0)
	_visual_root.add_child(_body_pivot)

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.73, 0.51, 0.36)
	skin_mat.roughness = 0.62

	var jersey_mat := StandardMaterial3D.new()
	jersey_mat.albedo_color = Color(0.09, 0.25, 0.62)
	jersey_mat.roughness = 0.55

	var trim_gold_mat := StandardMaterial3D.new()
	trim_gold_mat.albedo_color = Color(0.95, 0.74, 0.16)
	trim_gold_mat.roughness = 0.42

	var shorts_mat := StandardMaterial3D.new()
	shorts_mat.albedo_color = Color(0.78, 0.14, 0.16)
	shorts_mat.roughness = 0.62

	var shoe_mat := StandardMaterial3D.new()
	shoe_mat.albedo_color = Color(0.96, 0.96, 0.96)
	shoe_mat.roughness = 0.42

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.09, 0.08, 0.08)
	hair_mat.roughness = 0.85

	_add_mesh(_body_pivot, _box_mesh(Vector3(0.44, 0.56, 0.26)), Vector3(0.0, 0.28, 0.0), jersey_mat)
	_add_mesh(_body_pivot, _box_mesh(Vector3(0.45, 0.06, 0.27)), Vector3(0.0, 0.04, 0.0), trim_gold_mat)

	_head_node = Node3D.new()
	_head_node.position = Vector3(0.0, 0.72, 0.0)
	_body_pivot.add_child(_head_node)
	var head_sphere := SphereMesh.new()
	head_sphere.radius = 0.14
	head_sphere.height = 0.30
	_add_mesh(_head_node, head_sphere, Vector3.ZERO, skin_mat)
	var band := CylinderMesh.new()
	band.top_radius = 0.145
	band.bottom_radius = 0.145
	band.height = 0.045
	_add_mesh(_head_node, band, Vector3(0.0, 0.055, 0.0), trim_gold_mat)
	var hair := SphereMesh.new()
	hair.radius = 0.138
	hair.height = 0.16
	_add_mesh(_head_node, hair, Vector3(0.0, 0.095, 0.015), hair_mat)

	_left_arm = _build_limb(Vector3(-0.29, 0.50, 0.0), Vector3(0.11, 0.62, 0.11), skin_mat, Vector3(0.0, -0.31, 0.0))
	_body_pivot.add_child(_left_arm)
	_left_hand_socket = Marker3D.new()
	_left_hand_socket.name = "LeftHandSocket"
	_left_hand_socket.position = Vector3(0.0, -0.62, 0.0)
	_left_arm.add_child(_left_hand_socket)

	_right_arm = _build_limb(Vector3(0.29, 0.50, 0.0), Vector3(0.11, 0.62, 0.11), skin_mat, Vector3(0.0, -0.31, 0.0))
	_body_pivot.add_child(_right_arm)
	_right_hand_socket = Marker3D.new()
	_right_hand_socket.name = "RightHandSocket"
	_right_hand_socket.position = Vector3(0.0, -0.62, 0.0)
	_right_arm.add_child(_right_hand_socket)

	_left_leg = _build_leg(Vector3(-0.13, 0.96, 0.0), shorts_mat, skin_mat, shoe_mat)
	_visual_root.add_child(_left_leg)

	_right_leg = _build_leg(Vector3(0.13, 0.96, 0.0), shorts_mat, skin_mat, shoe_mat)
	_visual_root.add_child(_right_leg)

	_foot_ring_mat = StandardMaterial3D.new()
	_foot_ring_mat.albedo_color = Color(0.25, 0.85, 1.0, 0.72)
	_foot_ring_mat.emission_enabled = true
	_foot_ring_mat.emission = Color(0.25, 0.85, 1.0)
	_foot_ring_mat.emission_energy_multiplier = 0.65
	_foot_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_foot_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.42
	ring_mesh.outer_radius = 0.49
	ring_mesh.rings = 28
	ring_mesh.ring_segments = 6
	var ring_inst := MeshInstance3D.new()
	ring_inst.name = "CourtRangeRing"
	ring_inst.mesh = ring_mesh
	ring_inst.material_override = _foot_ring_mat
	ring_inst.position = Vector3(0.0, 0.022, 0.0)
	ring_inst.scale = Vector3(1.0, 0.15, 1.0)
	add_child(ring_inst)


func _build_limb(pivot_pos: Vector3, box_size: Vector3, mat: Material, mesh_offset: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pivot_pos
	_add_mesh(pivot, _box_mesh(box_size), mesh_offset, mat)
	return pivot


func _build_leg(pivot_pos: Vector3, shorts_mat: Material, skin_mat: Material, shoe_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pivot_pos
	_add_mesh(pivot, _box_mesh(Vector3(0.19, 0.36, 0.22)), Vector3(0.0, -0.18, 0.0), shorts_mat)
	_add_mesh(pivot, _box_mesh(Vector3(0.12, 0.50, 0.13)), Vector3(0.0, -0.60, 0.0), skin_mat)
	_add_mesh(pivot, _box_mesh(Vector3(0.15, 0.11, 0.28)), Vector3(0.0, -0.90, -0.05), shoe_mat)
	return pivot


func _box_mesh(box_size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = box_size
	return m


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	parent.add_child(inst)
	return inst


func _setup_audio() -> void:
	_sfx_green = SfxSynth.make_green_chime()
	_sfx_dunk = SfxSynth.make_dunk_slam()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)

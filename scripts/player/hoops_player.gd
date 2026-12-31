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

enum FinishStyle {
	FINGER_ROLL,
	SCOOP_LAYUP,
	TWO_HAND_TOMAHAWK,
	ONE_HAND_TOMAHAWK,
	WINDMILL_SLAM,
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
var input_blocked: bool = false
var active_jumpshot_idx: int = 0
var dribble_hand: float = 1.0 ## +1.0 = Right hand, -1.0 = Left hand
var _gravity: float = 9.8
var _is_triple_threat: bool = true
var _is_posting_up: bool = false
var _is_protecting_ball: bool = false

# Dribble & Pro-Stick Flick-vs-Hold Buffer + 2K14 IsoMotion Branching
var _dribble_phase: float = 0.0
var _prev_dribble_phase: float = 0.0
var _move_timer: float = 0.0
var _move_duration: float = 0.24
var _move_from_hand: float = 1.0
var _move_burst_vel: Vector3 = Vector3.ZERO
var _jab_side: float = 1.0
var _combo_chain_count: int = 0
var _combo_decay_timer: float = 0.0

# 2K14 Locomotion Juice: Hard Plant Stops, First-Step Launch, Turn Banking, Landing Squash
var _prev_yaw: float = 0.0
var _turn_bank: float = 0.0
var _plant_timer: float = 0.0
var _plant_side: float = 1.0
var _launch_timer: float = 0.0
var _was_moving: bool = false
var _landing_squash: float = 0.0
var _last_shot_green: bool = false

var _rs_armed: bool = true
var _rs_pending: bool = false
var _rs_hold_timer: float = 0.0
var _rs_peak_dir: Vector2 = Vector2.ZERO
var _rs_pending_sprinting: bool = false
var _shot_from_right_stick: bool = false

# Jump shot / Fadeaway / Stepback / Layup / Dunk state
const BALL_GATHER_BLEND_SEC: float = 0.11
const EARLY_RELEASE_CATCHUP_MAX_SEC: float = 0.24

var _runtime_jumpshot: JumpShotData = JumpShotData.new()
var _shot_raw_release_time: float = 0.5
var _shot_uses_anim_timing: bool = false
var _shot_input_released: bool = false
var _shot_release_hold_time: float = 0.0
var _shot_catchup_timer: float = 0.0
var _shot_anim_speed_mult: float = 1.0
var _shot_clamp_at_release: bool = false
var _shot_ball_start_pos: Vector3 = Vector3.ZERO
var _shot_ball_blend_t: float = 1.0

const BALL_HANDOFF_BLEND_SEC: float = 0.09
var _handoff_ball_start_pos: Vector3 = Vector3.ZERO
var _handoff_ball_blend_t: float = 1.0

var _shot_hold_time: float = 0.0
var _shot_gather_speed: float = 0.0
var _active_shot_kind: ShotSolver.ShotKind = ShotSolver.ShotKind.REGULAR
var _shot_drift_vel: Vector3 = Vector3.ZERO
var _fade_lean_side: float = 0.0 ## -1 left fade, +1 right fade, 0 neutral
var _jump_offset_y: float = 0.0
var _followthrough_timer: float = 0.0
var _pump_fake_timer: float = 0.0

# 3-Phase 1-2 Gather + Rim-Warped Drive Finish state
var attributes: PlayerAttributes = PlayerAttributes.new()
var _drive_elapsed: float = 0.0
var _drive_duration: float = 0.68
var _drive_start_pos: Vector3 = Vector3.ZERO
var _drive_takeoff_pos: Vector3 = Vector3.ZERO
var _drive_target_pos: Vector3 = Vector3.ZERO
var _drive_ball_released: bool = false
var _drive_landed_triggered: bool = false
var _drive_finish_hand: int = 0 ## -1 = Left hand, 0 = Two-hand/Straight, +1 = Right hand
var _drive_finish_style: FinishStyle = FinishStyle.FINGER_ROLL
var _active_finish_slot: String = "layup_running"
var _drive_uses_anim_timing: bool = false
var _drive_raw_release_time: float = 0.40
var _drive_takeoff_frac: float = 0.32
var _drive_release_frac: float = 0.58
var _drive_land_frac: float = 0.82

# Modular 18-joint athletic rig (swap _rig with Blender .glb Skeleton3D in Phase 3!)
var _rig: HoopsCharacterRig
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
		jumpshot_packs.append(load("res://data/packs/mamba_jumpshot.tres") as JumpShotData)
		jumpshot_packs.append(load("res://data/packs/fundamental_jumpshot.tres") as JumpShotData)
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


func get_rig() -> HoopsCharacterRig:
	return _rig


func apply_attributes(attr_dict: Dictionary) -> void:
	if attributes == null:
		attributes = PlayerAttributes.new()
	attributes.apply_from_dict(attr_dict)


func get_active_jumpshot() -> JumpShotData:
	if jumpshot_packs.is_empty():
		return JumpShotData.new()
	return jumpshot_packs[active_jumpshot_idx % jumpshot_packs.size()]


func set_jumpshot_pack_index(idx: int) -> void:
	if jumpshot_packs.is_empty():
		return
	active_jumpshot_idx = clampi(idx, 0, jumpshot_packs.size() - 1)
	jumpshot_pack_changed.emit(get_active_jumpshot())


func get_jumpshot_pack_names() -> Array[String]:
	var names: Array[String] = []
	for pack: JumpShotData in jumpshot_packs:
		names.append(pack.display_name if pack != null else "Unnamed Pack")
	return names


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
	_shot_input_released = false
	_shot_release_hold_time = 0.0
	_shot_catchup_timer = 0.0
	_shot_anim_speed_mult = 1.0
	_shot_clamp_at_release = false
	_shot_ball_blend_t = 1.0
	_handoff_ball_blend_t = 1.0
	shot_meter_changed.emit(false, 0.0, 0.65, 0.06, false)


func _begin_ball_handoff_blend() -> void:
	if ball_ref != null:
		_handoff_ball_start_pos = ball_ref.global_position
		_handoff_ball_blend_t = 0.0


func get_meter_anchor_world_pos() -> Vector3:
	return global_position + Vector3(0.0, 2.38 + _jump_offset_y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked:
		return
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

	if input_blocked:
		_update_procedural_rig(delta)
		_update_controlled_ball(delta)
		return

	# Decay 2K14 locomotion & impact juice timers smoothly
	_plant_timer = maxf(_plant_timer - delta, 0.0)
	_launch_timer = maxf(_launch_timer - delta, 0.0)
	_landing_squash = maxf(_landing_squash - delta * 4.8, 0.0)
	if _combo_decay_timer > 0.0:
		_combo_decay_timer -= delta
		if _combo_decay_timer <= 0.0:
			_combo_chain_count = 0

	var rs_vec: Vector2 = _get_right_stick_vec()
	if rs_vec.length() < RS_RESET_MAG and not _rs_pending:
		_rs_armed = true

	_is_posting_up = has_ball and Input.is_action_pressed("post_up") and state == PlayerState.FREE_MOVE
	_is_protecting_ball = has_ball and Input.is_action_pressed("modifier_lt") and state == PlayerState.FREE_MOVE

	var yaw_before: float = rotation.y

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

	# Compute smooth velocity turn-banking angle for realistic lean into sharp cuts!
	var yaw_delta: float = wrapf(rotation.y - yaw_before, -PI, PI) / maxf(delta, 0.001)
	var spd: float = Vector2(velocity.x, velocity.z).length()
	var target_bank: float = clampf(-yaw_delta * 0.032 * clampf(spd / 4.5, 0.0, 1.2), -0.26, 0.26)
	_turn_bank = lerpf(_turn_bank, target_bank, minf(delta * 10.0, 1.0))
	_prev_yaw = rotation.y

	_check_auto_rebound_pickup()
	_update_procedural_rig(delta)
	_update_controlled_ball(delta)


func _tick_free_move(delta: float, rs_vec: Vector2) -> void:
	var move_dir: Vector3 = _get_camera_relative_move_dir()
	var is_sprinting: bool = Input.is_action_pressed("sprint") and move_dir.length() > 0.1 and not _is_posting_up
	var prev_vel_flat := Vector3(velocity.x, 0.0, velocity.z)
	var prev_speed: float = prev_vel_flat.length()

	# Detect 2K14 Hard Outside-Foot Plant Stop (sharp cut reversal or sudden hard brake!)
	if prev_speed > 2.85 and not _is_posting_up:
		if move_dir.length() > 0.2:
			var vel_dot: float = prev_vel_flat.normalized().dot(move_dir.normalized())
			if vel_dot < -0.20 and _plant_timer <= 0.02:
				_plant_timer = 0.20
				var cross_y: float = prev_vel_flat.normalized().cross(move_dir.normalized()).y
				_plant_side = 1.0 if cross_y >= 0.0 else -1.0
		elif _plant_timer <= 0.02 and prev_speed > 4.2:
			_plant_timer = 0.18
			_plant_side = dribble_hand

	# Detect Explosive First-Step Launch (stationary -> sprint burst!)
	if not _was_moving and move_dir.length() > 0.35 and is_sprinting:
		_launch_timer = 0.24
	_was_moving = move_dir.length() > 0.25

	var base_speed: float = WALK_SPEED
	if _is_posting_up:
		base_speed = POST_SPEED
	elif is_sprinting:
		base_speed = SPRINT_SPEED
	elif _is_protecting_ball:
		base_speed = WALK_SPEED * 0.78

	var speed_attr_mult: float = attributes.get_onball_speed_mult() if has_ball else attributes.get_offball_speed_mult()
	var target_vel: Vector3 = move_dir * (base_speed * dribble_package.speed_multiplier * speed_attr_mult)
	var accel_rate: float = (ACCEL if move_dir.length() > 0.05 else DECEL) * attributes.get_agility_accel_mult()
	if _plant_timer > 0.0:
		accel_rate *= 1.35 # Snappy hard plant grip on the court!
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
	elif _is_protecting_ball and has_ball:
		# Protect-ball Isomotion: stay squared toward hoop so player uses 8-way strafe & backpedal!
		_face_hoop(delta * 10.5)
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
			var rig_drives_dribble_sfx: bool = _rig != null and (_rig.has_animated_ball_for_state(state) or _rig.is_clip_dribble_synced())
			if not rig_drives_dribble_sfx and _prev_dribble_phase < 0.5 and _dribble_phase >= 0.5:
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

	# 1. Contextual Rim Finish (Standing Layup/Dunk, Floater, Reverse, Running Layup/Dunk)
	var finish_pick: Dictionary = _pick_finish_slot(turbo, dir, false, move_dir)
	var finish_slot_key: String = str(finish_pick.get("slot", ""))
	if not finish_slot_key.is_empty():
		var rim: Vector3 = court_ref.get_rim_position()
		var finish_hand: int = 0
		if rx < -0.34:
			finish_hand = -1 # Left-hand layup / dunk
		elif rx > 0.34:
			finish_hand = 1  # Right-hand layup / dunk
		_start_drive_finish(finish_slot_key, rim, finish_hand)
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
	# X button (or D / LMB): close finish triggers contextual Layup / Turbo Dunk; perimeter enters Gather (quick tap = Pump Fake!)
	var finish_pick: Dictionary = _pick_finish_slot(is_sprinting, Vector2(0.0, -1.0), true, move_dir)
	var finish_slot_key: String = str(finish_pick.get("slot", ""))
	if not finish_slot_key.is_empty():
		var rim: Vector3 = court_ref.get_rim_position()
		var finish_hand: int = 1 if dribble_hand > 0.0 else -1
		_start_drive_finish(finish_slot_key, rim, finish_hand)
		return

	_begin_jump_shot_gather(false, 0.0, ShotSolver.ShotKind.REGULAR, Vector3.ZERO, 0.0)


func _pick_finish_slot(want_turbo: bool, rs_dir: Vector2, is_button: bool, move_dir: Vector3) -> Dictionary:
	var rim: Vector3 = court_ref.get_rim_position()
	var to_rim_flat := Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	var dist_to_rim: float = to_rim_flat.length()
	if dist_to_rim < 0.1:
		return {"slot": "", "is_dunk": false}

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var moving_toward_rim: bool = move_dir.length() > 0.15 and move_dir.normalized().dot(to_rim_flat.normalized()) > 0.35

	# 1. Standing close finishes (under or right beside the rim)
	if dist_to_rim <= 1.85 and horiz_speed < 1.35:
		var allow_standing: bool = (rs_dir.y < -0.25) if not is_button else (want_turbo or dist_to_rim <= 1.65)
		if allow_standing:
			if want_turbo and attributes.can_standing_dunk():
				return {"slot": "dunk_standing", "is_dunk": true}
			return {"slot": "layup_standing", "is_dunk": false}

	# 2. Floater / runner in the paint lane (driving without turbo)
	if moving_toward_rim and not want_turbo and dist_to_rim >= 2.25 and dist_to_rim <= 4.15:
		var want_rs_floater: bool = (not is_button) and (rs_dir.y > 0.35 or (rs_dir.y < -0.25 and absf(rs_dir.x) <= 0.34 and dist_to_rim > 2.45))
		if want_rs_floater:
			return {"slot": "layup_floater", "is_dunk": false}

	# Driving zone requires RS held up (toward rim) or X button press.
	if not moving_toward_rim or dist_to_rim > 3.55:
		return {"slot": "", "is_dunk": false}
	if not is_button and rs_dir.y >= -0.25:
		return {"slot": "", "is_dunk": false}

	# 3. Baseline reverse layup (approaching parallel to the baseline)
	var along_baseline: bool = absf(global_position.z - rim.z) <= 1.15 and absf(global_position.x - rim.x) >= 0.85
	var straight_dunk_intent: bool = want_turbo and dist_to_rim <= 3.25 and attributes.can_driving_dunk() and absf(global_position.z - rim.z) > 0.75
	if along_baseline and not straight_dunk_intent:
		return {"slot": "layup_reverse", "is_dunk": false}

	# 4. Standard driving dunk (attribute + turbo gated) or running layup
	if want_turbo and dist_to_rim <= 3.25 and attributes.can_driving_dunk():
		return {"slot": "dunk_running", "is_dunk": true}
	return {"slot": "layup_running", "is_dunk": false}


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
	_shot_ball_start_pos = ball_ref.global_position if ball_ref != null else _rig.get_two_hand_ball_world_pos()
	_shot_ball_blend_t = 0.0
	_shot_input_released = false
	_shot_release_hold_time = 0.0
	_shot_catchup_timer = 0.0
	_shot_anim_speed_mult = 1.0
	_shot_clamp_at_release = false
	_prepare_runtime_jumpshot(shot_kind)


func _prepare_runtime_jumpshot(shot_kind: ShotSolver.ShotKind) -> void:
	var base: JumpShotData = get_active_jumpshot()
	_runtime_jumpshot.display_name = base.display_name
	_runtime_jumpshot.description = base.description
	_runtime_jumpshot.gather_time = base.gather_time
	_runtime_jumpshot.peak_release_time = base.peak_release_time
	_runtime_jumpshot.max_hold_time = base.max_hold_time
	_runtime_jumpshot.green_window_ms = base.green_window_ms
	_runtime_jumpshot.good_window_ms = base.good_window_ms
	_runtime_jumpshot.jump_height = base.jump_height
	_runtime_jumpshot.arc_clearance_above_rim = base.arc_clearance_above_rim
	_runtime_jumpshot.ball_release_offset = base.ball_release_offset
	_runtime_jumpshot.backspin_rad_sec = base.backspin_rad_sec
	_runtime_jumpshot.base_name = base.base_name
	_runtime_jumpshot.gather_dip_depth = base.gather_dip_depth
	_runtime_jumpshot.sweep_sway_kick = base.sweep_sway_kick
	_runtime_jumpshot.hop_gather = base.hop_gather
	_runtime_jumpshot.release_name = base.release_name
	_runtime_jumpshot.set_point_shoulder_x = base.set_point_shoulder_x
	_runtime_jumpshot.elbow_tuck = base.elbow_tuck
	_runtime_jumpshot.followthrough_hold = base.followthrough_hold

	if _rig != null and _rig.has_shot_profile():
		var prof: Dictionary = _rig.get_shot_profile_for_kind(shot_kind)
		if bool(prof.get("valid", false)):
			var rel_scaled: float = clampf(float(prof.get("release_time", base.peak_release_time)), 0.18, 1.80)
			var len_scaled: float = maxf(float(prof.get("length", rel_scaled + 0.30)), rel_scaled + 0.10)
			_runtime_jumpshot.peak_release_time = rel_scaled
			_runtime_jumpshot.gather_time = clampf(float(prof.get("gather_time", base.gather_time)), 0.04, maxf(rel_scaled * 0.70, 0.06))
			_runtime_jumpshot.max_hold_time = rel_scaled + 0.28
			_runtime_jumpshot.followthrough_hold = clampf(len_scaled - rel_scaled, 0.22, 0.85)
			_shot_raw_release_time = float(prof.get("raw_release_time", rel_scaled))
			_shot_uses_anim_timing = true

			var gw: float = float(prof.get("green_window_ms", -1.0))
			if gw > 0.0:
				_runtime_jumpshot.green_window_ms = gw
			var gdw: float = float(prof.get("good_window_ms", -1.0))
			if gdw > 0.0:
				_runtime_jumpshot.good_window_ms = gdw
			var ac: float = float(prof.get("arc_clearance", -1.0))
			if ac > 0.0:
				_runtime_jumpshot.arc_clearance_above_rim = ac
			var bs: float = float(prof.get("backspin", -1.0))
			if bs > 0.0:
				_runtime_jumpshot.backspin_rad_sec = bs
			var jh: float = float(prof.get("jump_height", -1.0))
			if jh > 0.0:
				_runtime_jumpshot.jump_height = jh
			return

	_shot_uses_anim_timing = false
	_shot_raw_release_time = _runtime_jumpshot.peak_release_time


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
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * attributes.get_ball_handle_burst_mult())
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
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 0.72 * attributes.get_ball_handle_burst_mult())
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
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 1.05 * attributes.get_ball_handle_burst_mult())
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
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 1.08 * attributes.get_ball_handle_burst_mult())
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
	_move_burst_vel = burst_dir * (dribble_package.crossover_burst_speed * 1.18 * attributes.get_ball_handle_burst_mult())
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
			_begin_ball_handoff_blend()
			state = PlayerState.FREE_MOVE
			return
		var is_sprinting: bool = Input.is_action_pressed("sprint")
		if Input.is_action_just_pressed("shoot"):
			_initiate_button_shot(is_sprinting, move_dir)
			return
		if _process_pro_stick(delta, rs_vec, is_sprinting, move_dir):
			return

	if _move_timer >= JAB_STEP_DURATION:
		_begin_ball_handoff_blend()
		state = PlayerState.FREE_MOVE


func _tick_dribble_move(delta: float, rs_vec: Vector2) -> void:
	_move_timer += delta
	var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
	var move_dir: Vector3 = _get_camera_relative_move_dir()
	var is_sprinting: bool = Input.is_action_pressed("sprint")

	# 2K14 IsoMotion: chained branch combos get a crisp +12% burst boost!
	var combo_mult: float = 1.0 + minf(float(_combo_chain_count), 3.0) * 0.05
	var blended_vel: Vector3
	if state == PlayerState.STEPBACK_DRIBBLE:
		# Crisp hop-back deceleration so you land squared up behind the 3PT arc!
		blended_vel = (_move_burst_vel * combo_mult).lerp(Vector3.ZERO, ease(t, 1.4))
		_jump_offset_y = sin(t * PI) * 0.15
	else:
		blended_vel = (_move_burst_vel * combo_mult).lerp(move_dir * SPRINT_SPEED, t * 0.62)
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

	# 2K14 3-Phase Branch Window: opens right after ball slams the floor (t >= 0.42)!
	var branch_open_t: float = 0.48 if (state == PlayerState.BEHIND_THE_BACK or state == PlayerState.STEPBACK_DRIBBLE) else 0.42
	if t >= branch_open_t:
		if Input.is_action_just_pressed("shoot"):
			_jump_offset_y = 0.0
			_initiate_button_shot(is_sprinting, move_dir)
			return
		var prev_state: PlayerState = state
		if _process_pro_stick(delta, rs_vec, is_sprinting, move_dir):
			_jump_offset_y = 0.0
			if state != prev_state and state != PlayerState.JUMP_SHOT_GATHER and state != PlayerState.LAYUP_DRIVE and state != PlayerState.DUNK_DRIVE:
				_combo_chain_count = mini(_combo_chain_count + 1, 5)
				_combo_decay_timer = 1.15
				if _combo_chain_count >= 2:
					move_triggered.emit("ISOMOTION COMBO x%d!" % (_combo_chain_count + 1))
			return

	if t >= 1.0:
		if state == PlayerState.STEPBACK_DRIBBLE:
			_landing_squash = maxf(_landing_squash, 0.55)
		_jump_offset_y = 0.0
		_combo_decay_timer = 0.85
		_begin_ball_handoff_blend()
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
		_begin_ball_handoff_blend()
		state = PlayerState.FREE_MOVE


func _is_in_rim_attack_zone(move_dir: Vector3) -> bool:
	var rim: Vector3 = court_ref.get_rim_position()
	var to_rim_flat: Vector3 = Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	var dist_to_rim: float = to_rim_flat.length()
	if dist_to_rim > 3.55 or dist_to_rim < 0.1 or move_dir.length() <= 0.15:
		return false
	return move_dir.normalized().dot(to_rim_flat.normalized()) > 0.35


func _tick_jump_shot_gather(delta: float, rs_vec: Vector2) -> void:
	var js: JumpShotData = _runtime_jumpshot
	_shot_ball_blend_t = minf(_shot_ball_blend_t + delta / BALL_GATHER_BLEND_SEC, 1.0)

	# Apply Stepback / Fadeaway aerial drift or standard set-shot braking!
	var active_t: float = (_shot_hold_time + _shot_catchup_timer) if _shot_input_released else _shot_hold_time
	if _shot_drift_vel.length_squared() > 0.01:
		var drift_fade: float = clampf(1.0 - (active_t / maxf(js.max_hold_time, 0.4)) * 0.65, 0.2, 1.0)
		velocity.x = _shot_drift_vel.x * drift_fade
		velocity.z = _shot_drift_vel.z * drift_fade
	else:
		velocity.x = move_toward(velocity.x, 0.0, DECEL * 1.15 * delta)
		velocity.z = move_toward(velocity.z, 0.0, DECEL * 1.15 * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0
	_face_hoop(delta * 18.0)

	if not _shot_input_released:
		_shot_hold_time += delta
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
		var progress: float = clampf(_shot_hold_time / maxf(js.max_hold_time, 0.1), 0.0, 1.0)
		var ideal_norm: float = clampf(js.peak_release_time / maxf(js.max_hold_time, 0.1), 0.1, 0.95)
		var green_half_norm: float = clampf((js.green_window_ms * 0.001) / maxf(js.max_hold_time, 0.1), 0.02, 0.22)
		var is_three: bool = court_ref.court_data.is_three_pointer(global_position)
		shot_meter_changed.emit(show_meter, progress, ideal_norm, green_half_norm, is_three)

		# Authentic 2K apex hang-time if holding past the animation's release cue.
		if _shot_uses_anim_timing and _rig != null:
			if _rig.get_active_anim_position() >= _shot_raw_release_time - 0.03:
				_shot_anim_speed_mult = 0.22
				_shot_clamp_at_release = true
			else:
				_shot_anim_speed_mult = 1.0
				_shot_clamp_at_release = false
		else:
			_shot_anim_speed_mult = 1.0
			_shot_clamp_at_release = false

		if not still_holding or _shot_hold_time >= js.max_hold_time:
			_shot_input_released = true
			_shot_release_hold_time = _shot_hold_time
			_shot_clamp_at_release = false
			shot_meter_changed.emit(false, 0.0, 0.65, 0.05, is_three)
			var anim_pos: float = _rig.get_active_anim_position() if _rig != null else _shot_raw_release_time
			if not _shot_uses_anim_timing or anim_pos >= _shot_raw_release_time - 0.025:
				_shot_anim_speed_mult = 1.0
				_release_jump_shot(js, _shot_release_hold_time)
			else:
				# Early release catch-up: grade as Early now, briskly finish animation to fingertips!
				_shot_catchup_timer = 0.0
				_shot_anim_speed_mult = 1.40
	else:
		_shot_catchup_timer += delta
		var visual_t: float = _shot_hold_time + _shot_catchup_timer
		if visual_t > js.gather_time:
			var air_duration_cu: float = maxf(js.max_hold_time - js.gather_time, 0.25)
			var air_t_cu: float = clampf((visual_t - js.gather_time) / air_duration_cu, 0.0, 1.0)
			_jump_offset_y = sin(air_t_cu * PI) * js.jump_height
		else:
			_jump_offset_y = 0.0
		_shot_anim_speed_mult = 1.40
		_shot_clamp_at_release = false
		var cur_anim_pos: float = _rig.get_active_anim_position() if _rig != null else _shot_raw_release_time
		if cur_anim_pos >= _shot_raw_release_time - 0.012 or _shot_catchup_timer >= EARLY_RELEASE_CATCHUP_MAX_SEC:
			_release_jump_shot(js, _shot_release_hold_time)


func _release_jump_shot(js: JumpShotData, graded_hold_time: float) -> void:
	var fallback_release: Vector3 = _rig.get_shot_ball_world_pos(1.0, _active_shot_kind) if _rig != null else (global_position + Vector3(0.0, _jump_offset_y + 2.0, 0.0))
	var release_world: Vector3 = ball_ref.global_position if ball_ref != null else fallback_release
	release_world.y = maxf(release_world.y, Basketball.BALL_RADIUS + 0.15)

	var rim_pos: Vector3 = court_ref.get_rim_position()
	var dist_2d: float = Vector2(global_position.x - rim_pos.x, global_position.z - rim_pos.z).length()
	var is_three: bool = court_ref.court_data.is_three_pointer(global_position)
	var shot_rating: float = attributes.get_jump_shot_rating(is_three, dist_2d, _active_shot_kind)

	var plan: ShotSolver.ShotPlan = ShotSolver.evaluate_jump_shot(
		release_world,
		global_position,
		court_ref.court_data,
		js,
		graded_hold_time,
		_shot_gather_speed,
		_gravity,
		_active_shot_kind,
		shot_rating
	)

	has_ball = false
	_shot_from_right_stick = false
	_shot_input_released = false
	_shot_clamp_at_release = false
	_shot_anim_speed_mult = 1.0
	ball_ref.launch_shot(release_world, plan, court_ref.hoop)
	shot_meter_changed.emit(false, 0.0, 0.65, 0.05, plan.is_three)
	shot_released.emit(plan)

	_last_shot_green = plan.is_green
	if plan.is_green and _sfx_player != null and _sfx_green != null:
		_sfx_player.stream = _sfx_green
		_sfx_player.volume_db = -4.0
		_sfx_player.pitch_scale = 1.0
		_sfx_player.play()

	state = PlayerState.JUMP_SHOT_FOLLOWTHROUGH
	# Iconic 2K14 Green-release gooseneck hold lingers slightly longer!
	_followthrough_timer = js.followthrough_hold + (0.14 if plan.is_green else 0.0)


func _tick_jump_shot_followthrough(delta: float) -> void:
	_followthrough_timer -= delta
	var was_airborne: bool = _jump_offset_y > 0.04
	_jump_offset_y = move_toward(_jump_offset_y, 0.0, 3.8 * delta)
	if was_airborne and _jump_offset_y <= 0.04:
		_landing_squash = maxf(_landing_squash, 0.72)

	velocity.x = move_toward(velocity.x, 0.0, DECEL * delta)
	velocity.z = move_toward(velocity.z, 0.0, DECEL * delta)
	move_and_slide()
	global_position.y = 0.0

	if _followthrough_timer <= 0.0 and _jump_offset_y <= 0.01:
		_jump_offset_y = 0.0
		_fade_lean_side = 0.0
		_shot_drift_vel = Vector3.ZERO
		state = PlayerState.FREE_MOVE


func _start_drive_finish(finish_slot_key: String, rim: Vector3, finish_hand: int = 0) -> void:
	var is_dunk: bool = finish_slot_key.begins_with("dunk_")
	var is_standing: bool = finish_slot_key == "layup_standing" or finish_slot_key == "dunk_standing"
	var is_floater: bool = finish_slot_key == "layup_floater"
	var is_reverse: bool = finish_slot_key == "layup_reverse"

	state = PlayerState.DUNK_DRIVE if is_dunk else PlayerState.LAYUP_DRIVE
	_active_finish_slot = finish_slot_key
	_is_triple_threat = false
	_is_posting_up = false
	_drive_elapsed = 0.0
	_drive_ball_released = false
	_drive_landed_triggered = false
	_drive_finish_hand = finish_hand
	_drive_start_pos = global_position
	_begin_ball_handoff_blend()
	shot_meter_changed.emit(false, 0.0, 0.65, 0.05, false)

	# Sync drive phases & release trigger to animation markers / sidecar / auto-detected apex.
	if _rig != null and _rig.has_finish_profile(finish_slot_key):
		var prof: Dictionary = _rig.get_finish_profile(finish_slot_key)
		var anim_len: float = maxf(float(prof.get("length", 0.70 if is_dunk else 0.64)), 0.35)
		var g_t: float = float(prof.get("gather_time", anim_len * 0.30))
		var r_t: float = float(prof.get("release_time", anim_len * 0.58))
		var l_t: float = float(prof.get("land_time", anim_len * 0.82))
		_drive_duration = anim_len
		_drive_raw_release_time = float(prof.get("raw_release_time", r_t))
		_drive_uses_anim_timing = true
		_drive_takeoff_frac = clampf(g_t / anim_len, 0.10, 0.55)
		_drive_release_frac = clampf(r_t / anim_len, _drive_takeoff_frac + 0.08, 0.88)
		_drive_land_frac = clampf(l_t / anim_len, _drive_release_frac + 0.06, 0.96)
	else:
		_drive_duration = 0.70 if is_dunk else (0.58 if is_standing else 0.64)
		_drive_uses_anim_timing = false
		_drive_takeoff_frac = 0.24 if is_standing else 0.32
		_drive_release_frac = 0.52 if is_floater else (0.62 if is_dunk else 0.58)
		_drive_land_frac = 0.82
		_drive_raw_release_time = _drive_duration * _drive_release_frac

	# Pick authentic 2K14 procedural finish style based on finish type, hand choice & approach speed!
	var entry_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_dunk:
		if not is_standing and entry_speed >= 5.8 and finish_hand == 0:
			_drive_finish_style = FinishStyle.WINDMILL_SLAM
		elif finish_hand == 0 or is_standing:
			_drive_finish_style = FinishStyle.TWO_HAND_TOMAHAWK
		else:
			_drive_finish_style = FinishStyle.ONE_HAND_TOMAHAWK
	else:
		_drive_finish_style = FinishStyle.FINGER_ROLL if finish_hand == 0 else FinishStyle.SCOOP_LAYUP

	var to_rim: Vector3 = Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	var dist_to_rim: float = to_rim.length()
	var dir: Vector3 = to_rim.normalized() if dist_to_rim > 0.05 else Vector3(0.0, 0.0, -1.0)
	var right_vec: Vector3 = dir.cross(Vector3.UP).normalized()

	# Tailored 2K14 motion warping per finish slot
	if is_standing:
		var stand_offset: float = 0.42 if is_dunk else 0.76
		var stand_target: Vector3 = Vector3(rim.x, 0.0, rim.z) - dir * stand_offset
		_drive_target_pos = _drive_start_pos.lerp(stand_target, 0.32)
		_drive_takeoff_pos = _drive_start_pos.lerp(_drive_target_pos, 0.35)
	elif is_floater:
		var float_dist: float = maxf(dist_to_rim - 0.95, 1.85)
		_drive_target_pos = Vector3(rim.x, 0.0, rim.z) - dir * float_dist
		_drive_takeoff_pos = _drive_start_pos.lerp(_drive_target_pos, 0.55)
	elif is_reverse:
		var cross_sign: float = -1.0 if global_position.x >= rim.x else 1.0
		_drive_target_pos = Vector3(rim.x + cross_sign * 0.72, 0.0, rim.z + 0.55)
		_drive_takeoff_pos = _drive_start_pos.lerp(_drive_target_pos, 0.45)
	else:
		var side_offset: Vector3 = right_vec * (float(finish_hand) * (0.36 if not is_dunk else 0.18))
		var landing_offset: float = 0.36 if is_dunk else 0.78
		_drive_target_pos = Vector3(rim.x, 0.0, rim.z) - dir * landing_offset + side_offset
		_drive_takeoff_pos = _drive_start_pos.lerp(_drive_target_pos, 0.42)

	rotation.y = atan2(-dir.x, -dir.z)
	velocity = Vector3.ZERO


func _tick_drive_finish(delta: float, is_dunk: bool) -> void:
	_drive_elapsed += delta
	var t: float = clampf(_drive_elapsed / maxf(_drive_duration, 0.1), 0.0, 1.0)
	var rim: Vector3 = court_ref.get_rim_position()
	var vert_mult: float = attributes.get_vertical_jump_mult()
	var is_standing: bool = _active_finish_slot == "layup_standing" or _active_finish_slot == "dunk_standing"
	var is_floater: bool = _active_finish_slot == "layup_floater"

	# 3-Phase NBA 2K14 Drive Motion synced to clip gather/takeoff/land fractions
	var takeoff_t: float = _drive_takeoff_frac
	var land_t: float = _drive_land_frac

	if t < takeoff_t:
		var g_t: float = t / maxf(takeoff_t, 0.01)
		global_position = _drive_start_pos.lerp(_drive_takeoff_pos, ease(g_t, 0.85))
		_jump_offset_y = 0.0
	elif t < land_t:
		var air_t: float = (t - takeoff_t) / maxf(land_t - takeoff_t, 0.01)
		global_position = _drive_takeoff_pos.lerp(_drive_target_pos, ease(air_t, -1.35))
		var peak_jump: float = 1.24 if is_dunk else 0.82
		if is_dunk and is_standing:
			peak_jump = 1.05
		elif _drive_finish_style == FinishStyle.WINDMILL_SLAM:
			peak_jump = 1.32
		elif is_floater:
			peak_jump = 0.56
		elif is_standing:
			peak_jump = 0.62
		_jump_offset_y = sin(air_t * PI) * peak_jump * vert_mult
	else:
		global_position = _drive_target_pos
		_jump_offset_y = 0.0
		if not _drive_landed_triggered:
			_drive_landed_triggered = true
			_landing_squash = 1.0 if is_dunk else (0.55 if is_floater else 0.75)

	global_position.y = 0.0
	_face_hoop(delta * 20.0)

	var should_release: bool = false
	if _drive_uses_anim_timing and _rig != null:
		var safety_ceiling: float = minf(_drive_release_frac + 0.14, 0.94)
		var anim_past_release: bool = t >= maxf(_drive_takeoff_frac * 0.45, 0.08) and _rig.get_active_anim_position() >= _drive_raw_release_time - 0.012
		should_release = anim_past_release or t >= safety_ceiling
	else:
		should_release = t >= _drive_release_frac

	if not _drive_ball_released and should_release:
		_drive_ball_released = true
		has_ball = false

		var fallback_release: Vector3 = _rig.get_finish_ball_world_pos(_active_finish_slot, 1.0, _drive_finish_hand) if _rig != null else (global_position + Vector3(0.0, _jump_offset_y + 2.0, 0.0))
		var release_pos: Vector3 = ball_ref.global_position if ball_ref != null else fallback_release
		release_pos.y = maxf(release_pos.y, Basketball.BALL_RADIUS + 0.15)

		if is_dunk:
			var dunk_label: String = "STANDING DUNK!" if _active_finish_slot == "dunk_standing" else "TWO-HAND TOMAHAWK!"
			if _active_finish_slot != "dunk_standing":
				if _drive_finish_style == FinishStyle.WINDMILL_SLAM:
					dunk_label = "WINDMILL SLAM!"
				elif _drive_finish_hand < 0:
					dunk_label = "LEFT-HAND TOMAHAWK!"
				elif _drive_finish_hand > 0:
					dunk_label = "RIGHT-HAND TOMAHAWK!"

			var dunk_chance: float = attributes.get_dunk_make_chance(_active_finish_slot == "dunk_standing")
			var dunk_plan: ShotSolver.ShotPlan = ShotSolver.build_dunk_plan(
				release_pos,
				court_ref.court_data,
				dunk_chance,
				dunk_label,
				_gravity
			)
			ball_ref.launch_shot(release_pos, dunk_plan, court_ref.hoop)
			if dunk_plan.is_make:
				court_ref.hoop.trigger_net_swish(1.0)
				if _sfx_player != null and _sfx_dunk != null:
					_sfx_player.stream = _sfx_dunk
					_sfx_player.volume_db = -1.5
					_sfx_player.pitch_scale = randf_range(0.96, 1.05)
					_sfx_player.play()
				dunk_slammed.emit()
			shot_released.emit(dunk_plan)
		else:
			var layup_label: String = "FINGER ROLL"
			match _active_finish_slot:
				"layup_standing":
					layup_label = "STANDING LAYUP"
				"layup_floater":
					layup_label = "FLOATER"
				"layup_reverse":
					layup_label = "REVERSE LAYUP"
				_:
					if _drive_finish_hand < 0:
						layup_label = "LEFT SCOOP LAYUP"
					elif _drive_finish_hand > 0:
						layup_label = "RIGHT SCOOP LAYUP"

			var layup_chance: float = attributes.get_layup_make_chance(_active_finish_slot)
			var layup_plan: ShotSolver.ShotPlan = ShotSolver.build_layup_plan(
				release_pos,
				court_ref.court_data,
				layup_chance,
				layup_label,
				_gravity,
				is_floater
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

	_handoff_ball_blend_t = minf(_handoff_ball_blend_t + delta / BALL_HANDOFF_BLEND_SEC, 1.0)
	var h_blend: float = _handoff_ball_blend_t * _handoff_ball_blend_t * (3.0 - 2.0 * _handoff_ball_blend_t)

	if _rig != null and _rig.has_animated_ball_for_state(state):
		var anim_ball_pos: Vector3 = _rig.get_animated_ball_world_pos()
		var anim_ball_basis: Basis = _rig.get_animated_ball_world_basis()
		if state == PlayerState.JUMP_SHOT_GATHER and _shot_ball_blend_t < 1.0:
			var s_blend_anim: float = _shot_ball_blend_t * _shot_ball_blend_t * (3.0 - 2.0 * _shot_ball_blend_t)
			ball_ref.set_controlled_pose(_shot_ball_start_pos.lerp(anim_ball_pos, s_blend_anim), anim_ball_basis)
		elif _handoff_ball_blend_t < 1.0:
			ball_ref.set_controlled_pose(_handoff_ball_start_pos.lerp(anim_ball_pos, h_blend), anim_ball_basis)
		else:
			ball_ref.set_controlled_pose(anim_ball_pos, anim_ball_basis)
		return

	var base_pos: Vector3 = global_position + Vector3(0.0, _jump_offset_y, 0.0)
	var b: Basis = global_transform.basis
	var active_hand_world: Vector3 = _rig.get_right_hand_world_pos() if dribble_hand > 0.0 else _rig.get_left_hand_world_pos()

	match state:
		PlayerState.FREE_MOVE:
			if _rig != null and _rig.is_clip_dribble_synced():
				var sync: Dictionary = _rig.get_clip_synced_dribble_state()
				var sync_hand: float = dribble_hand
				var h_norm: float = clampf(float(sync.get("height_norm", 0.0)), 0.0, 1.0)
				var hand_w: Vector3 = _rig.get_right_hand_world_pos() if sync_hand > 0.0 else _rig.get_left_hand_world_pos()
				var floor_spot := Vector3(hand_w.x, Basketball.BALL_RADIUS, hand_w.z)
				var palm_spot: Vector3 = hand_w + Vector3(0.0, -Basketball.BALL_RADIUS * 0.72, 0.0)
				palm_spot.y = maxf(palm_spot.y, Basketball.BALL_RADIUS + 0.14)
				var target_pos: Vector3 = floor_spot.lerp(palm_spot, pow(h_norm, 0.72))
				if _handoff_ball_blend_t < 1.0:
					target_pos = _handoff_ball_start_pos.lerp(target_pos, h_blend)
				ball_ref.set_controlled_transform(target_pos, Vector3(-delta * 6.0, 0.0, 0.0))
			elif _is_triple_threat:
				ball_ref.set_controlled_transform(_rig.get_two_hand_ball_world_pos())
			else:
				var bounce_wave: float = absf(cos(_dribble_phase * PI))
				var height_curve: float = pow(bounce_wave, 0.62)
				# Bounce smoothly between court floor right under the hand and the real bending palm!
				var floor_spot := Vector3(active_hand_world.x, Basketball.BALL_RADIUS, active_hand_world.z)
				var palm_spot: Vector3 = active_hand_world + Vector3(0.0, -Basketball.BALL_RADIUS * 0.72, 0.0)
				palm_spot.y = maxf(palm_spot.y, Basketball.BALL_RADIUS + 0.15)
				ball_ref.set_controlled_transform(floor_spot.lerp(palm_spot, height_curve), Vector3(-delta * 6.0, 0.0, 0.0))

		PlayerState.CROSSOVER:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			var x_pos: float = lerpf(
				_move_from_hand * dribble_package.hand_side_offset,
				dribble_hand * dribble_package.hand_side_offset,
				t
			)
			var y_pos: float = lerpf(Basketball.BALL_RADIUS, dribble_package.hand_height * 0.80, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(x_pos, y_pos, -dribble_package.hand_forward_offset - 0.10)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(0.0, 0.0, delta * 14.0 * dribble_hand))

		PlayerState.HESITATION:
			ball_ref.set_controlled_transform(active_hand_world + Vector3(0.0, -Basketball.BALL_RADIUS * 0.55, 0.0), Vector3(-delta * 3.5, 0.0, 0.0))

		PlayerState.IN_AND_OUT:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			var inward: float = sin(t * PI) * 0.30
			var x_pos: float = dribble_hand * (dribble_package.hand_side_offset - inward)
			var y_pos: float = lerpf(Basketball.BALL_RADIUS, dribble_package.hand_height * 0.88, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(x_pos, y_pos, -dribble_package.hand_forward_offset - 0.08)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(-delta * 9.0, 0.0, 0.0))

		PlayerState.BEHIND_THE_BACK:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			var x_pos: float = lerpf(
				_move_from_hand * dribble_package.hand_side_offset,
				dribble_hand * dribble_package.hand_side_offset,
				t
			)
			var z_pos: float = lerpf(-dribble_package.hand_forward_offset, 0.34, sin(t * PI))
			var y_pos: float = lerpf(Basketball.BALL_RADIUS + 0.04, dribble_package.hand_height * 0.74, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(x_pos, y_pos, z_pos)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(0.0, delta * 12.0 * dribble_hand, 0.0))

		PlayerState.STEPBACK_DRIBBLE:
			var t: float = clampf(_move_timer / maxf(_move_duration, 0.1), 0.0, 1.0)
			var floor_spot := Vector3(active_hand_world.x, Basketball.BALL_RADIUS, active_hand_world.z)
			var palm_spot: Vector3 = active_hand_world + Vector3(0.0, -Basketball.BALL_RADIUS * 0.65, 0.0)
			ball_ref.set_controlled_transform(floor_spot.lerp(palm_spot, absf(t * 2.0 - 1.0)), Vector3(delta * 10.0, 0.0, 0.0))

		PlayerState.JAB_STEP, PlayerState.PUMP_FAKE:
			ball_ref.set_controlled_transform(_rig.get_two_hand_ball_world_pos())

		PlayerState.JUMP_SHOT_GATHER:
			var gather_prog: float = 0.0
			if _shot_uses_anim_timing and _rig != null:
				gather_prog = clampf(_rig.get_active_anim_position() / maxf(_shot_raw_release_time, 0.15), 0.0, 1.0)
			else:
				gather_prog = clampf(_shot_hold_time / maxf(_runtime_jumpshot.peak_release_time, 0.2), 0.0, 1.0)
			var target_ball_pos: Vector3 = _rig.get_shot_ball_world_pos(gather_prog, _active_shot_kind)
			var s_blend: float = _shot_ball_blend_t * _shot_ball_blend_t * (3.0 - 2.0 * _shot_ball_blend_t)
			ball_ref.set_controlled_transform(_shot_ball_start_pos.lerp(target_ball_pos, s_blend))

		PlayerState.LAYUP_DRIVE, PlayerState.DUNK_DRIVE:
			var drive_t: float = clampf(_drive_elapsed / maxf(_drive_duration, 0.1), 0.0, 1.0)
			var gather_prog: float = clampf(drive_t / maxf(_drive_release_frac, 0.18), 0.0, 1.0)
			var target_finish_pos: Vector3 = _rig.get_finish_ball_world_pos(_active_finish_slot, gather_prog, _drive_finish_hand)
			if _handoff_ball_blend_t < 1.0:
				target_finish_pos = _handoff_ball_start_pos.lerp(target_finish_pos, h_blend)
			ball_ref.set_controlled_transform(target_finish_pos)


func _update_procedural_rig(delta: float) -> void:
	if _rig == null:
		return

	if _foot_ring_mat != null and court_ref != null and court_ref.court_data != null:
		var is_three: bool = court_ref.court_data.is_three_pointer(global_position)
		var ring_col: Color = Color(1.0, 0.80, 0.16, 0.85) if is_three else Color(0.24, 0.84, 1.0, 0.65)
		if _is_posting_up:
			ring_col = Color(0.96, 0.34, 0.22, 0.85)
		elif _combo_chain_count >= 1:
			ring_col = Color(0.28, 1.0, 0.56, 0.90) # IsoMotion chain glow!
		_foot_ring_mat.albedo_color = ring_col
		_foot_ring_mat.emission = Color(ring_col.r, ring_col.g, ring_col.b)

	# Compute character-local 8-way velocity (x = right strafe, y = forward) & hoop LookAt yaw!
	var inv_basis: Basis = global_transform.basis.inverse()
	var local_v3: Vector3 = inv_basis * Vector3(velocity.x, 0.0, velocity.z)
	var local_vel := Vector2(local_v3.x, -local_v3.z)

	var hoop_local_yaw: float = 0.0
	if court_ref != null:
		var rim: Vector3 = court_ref.get_rim_position()
		var to_rim_local: Vector3 = inv_basis * Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
		if to_rim_local.length_squared() > 0.04:
			hoop_local_yaw = clampf(atan2(-to_rim_local.x, -to_rim_local.z), -0.58, 0.58)

	var in_shot_state: bool = state == PlayerState.JUMP_SHOT_GATHER or state == PlayerState.JUMP_SHOT_FOLLOWTHROUGH
	var js: JumpShotData = _runtime_jumpshot if in_shot_state else get_active_jumpshot()
	var move_denom: float = JAB_STEP_DURATION if state == PlayerState.JAB_STEP else maxf(_move_duration, 0.1)
	var anim_state: Dictionary = {
		"state": state,
		"has_ball": has_ball,
		"horiz_speed": Vector2(velocity.x, velocity.z).length(),
		"local_vel": local_vel,
		"bank_roll": _turn_bank,
		"plant_t": clampf(_plant_timer / 0.20, 0.0, 1.0),
		"plant_side": _plant_side,
		"launch_t": clampf(_launch_timer / 0.24, 0.0, 1.0),
		"landing_squash": _landing_squash,
		"hoop_local_yaw": hoop_local_yaw,
		"dribble_hand": dribble_hand,
		"dribble_phase": _dribble_phase,
		"is_triple_threat": _is_triple_threat,
		"is_posting_up": _is_posting_up,
		"is_protecting": _is_protecting_ball,
		"move_t": clampf(_move_timer / move_denom, 0.0, 1.0),
		"jab_side": _jab_side,
		"pump_t": clampf(_pump_fake_timer / PUMP_FAKE_DURATION, 0.0, 1.0),
		"shot_lift_t": clampf(_shot_hold_time / maxf(js.peak_release_time, 0.2), 0.0, 1.0),
		"shot_kind": _active_shot_kind,
		"fade_lean": _fade_lean_side,
		"jumpshot": js,
		"shot_speed_mult": _shot_anim_speed_mult,
		"shot_clamp_at_release": _shot_clamp_at_release,
		"last_shot_green": _last_shot_green,
		"drive_t": clampf(_drive_elapsed / maxf(_drive_duration, 0.1), 0.0, 1.0),
		"finish_slot": _active_finish_slot,
		"finish_hand": _drive_finish_hand,
		"finish_style": _drive_finish_style,
		"jump_y": _jump_offset_y,
	}
	_rig.update_pose(delta, anim_state)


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
	cap.height = 1.92
	col.shape = cap
	col.position = Vector3(0.0, 0.96, 0.0)
	add_child(col)

	_rig = HoopsCharacterRig.new()
	_rig.name = "CharacterRig"
	add_child(_rig)
	_rig.dribble_bounce_hit.connect(_on_rig_dribble_bounce_hit)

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


func _on_rig_dribble_bounce_hit() -> void:
	if not has_ball or ball_ref == null:
		return
	if state != PlayerState.FREE_MOVE:
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	ball_ref.play_dribble_bounce_sfx(-6.0 if horiz_speed < 0.25 else -3.5)


func _setup_audio() -> void:
	_sfx_green = SfxSynth.make_green_chime()
	_sfx_dunk = SfxSynth.make_dunk_slam()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)

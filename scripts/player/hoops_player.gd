class_name HoopsPlayer
extends CharacterBody3D
## Phase 1 Basketball Player Controller (CharacterBody3D) with:
## - Camera-relative movement, sprint, and crossover burst
## - Phase-synced hybrid dribbling (left/right hand sockets)
## - Jump shot meter timing + exact ballistic ShotSolver release
## - Driving layups & rim-rattling dunks near the hoop
## - Modular VisualRoot ready to swap for a Blender .glb character rig

signal shot_meter_changed(active: bool, progress: float, ideal_norm: float, green_half_norm: float, is_three: bool)
signal shot_released(plan: ShotSolver.ShotPlan)
signal jumpshot_pack_changed(pack: JumpShotData)
signal dunk_slammed()

enum PlayerState {
	FREE_MOVE,
	CROSSOVER,
	JUMP_SHOT_GATHER,
	JUMP_SHOT_FOLLOWTHROUGH,
	LAYUP_DRIVE,
	DUNK_DRIVE,
}

const WALK_SPEED: float = 4.95
const SPRINT_SPEED: float = 7.25
const ACCEL: float = 28.0
const DECEL: float = 24.0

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

# Dribble & Crossover state
var _dribble_phase: float = 0.0
var _prev_dribble_phase: float = 0.0
var _crossover_timer: float = 0.0
var _crossover_from_hand: float = 1.0
var _crossover_burst_vel: Vector3 = Vector3.ZERO

# Jump shot / Layup / Dunk state
var _shot_hold_time: float = 0.0
var _shot_gather_speed: float = 0.0
var _jump_offset_y: float = 0.0
var _followthrough_timer: float = 0.0
var _drive_elapsed: float = 0.0
var _drive_duration: float = 0.52
var _drive_start_pos: Vector3 = Vector3.ZERO
var _drive_target_pos: Vector3 = Vector3.ZERO
var _drive_ball_released: bool = false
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
	if ball_ref != null:
		ball_ref.set_controlled()
	state = PlayerState.FREE_MOVE
	_jump_offset_y = 0.0
	_shot_hold_time = 0.0
	shot_meter_changed.emit(false, 0.0, 0.65, 0.06, false)


func get_meter_anchor_world_pos() -> Vector3:
	return global_position + Vector3(0.0, 2.38 + _jump_offset_y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_ball"):
		give_ball_immediately()
	elif event.is_action_pressed("swap_jumpshot"):
		if not jumpshot_packs.is_empty():
			active_jumpshot_idx = (active_jumpshot_idx + 1) % jumpshot_packs.size()
			jumpshot_pack_changed.emit(get_active_jumpshot())


func _physics_process(delta: float) -> void:
	if court_ref == null or ball_ref == null:
		return

	match state:
		PlayerState.FREE_MOVE:
			_tick_free_move(delta)
		PlayerState.CROSSOVER:
			_tick_crossover(delta)
		PlayerState.JUMP_SHOT_GATHER:
			_tick_jump_shot_gather(delta)
		PlayerState.JUMP_SHOT_FOLLOWTHROUGH:
			_tick_jump_shot_followthrough(delta)
		PlayerState.LAYUP_DRIVE:
			_tick_drive_finish(delta, false)
		PlayerState.DUNK_DRIVE:
			_tick_drive_finish(delta, true)

	_check_auto_rebound_pickup()
	_update_procedural_rig(delta)
	_update_controlled_ball(delta)


func _tick_free_move(delta: float) -> void:
	var move_dir: Vector3 = _get_camera_relative_move_dir()
	var is_sprinting: bool = Input.is_action_pressed("sprint") and move_dir.length() > 0.1
	var target_speed: float = (SPRINT_SPEED if is_sprinting else WALK_SPEED) * dribble_package.speed_multiplier
	var target_vel: Vector3 = move_dir * target_speed

	var accel_rate: float = ACCEL if move_dir.length() > 0.05 else DECEL
	velocity.x = move_toward(velocity.x, target_vel.x, accel_rate * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, accel_rate * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if horiz_speed > 0.25:
		var target_yaw: float = atan2(-velocity.x, -velocity.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 13.0, 1.0))
	elif has_ball:
		# Square up toward the hoop naturally when idle in triple-threat!
		_face_hoop(delta * 7.5)

	# Advance dribble rhythm
	if has_ball:
		var hz: float = dribble_package.dribble_hz_sprint if is_sprinting else dribble_package.dribble_hz_jog
		if horiz_speed < 0.25:
			hz *= 0.82
		_prev_dribble_phase = _dribble_phase
		_dribble_phase = fposmod(_dribble_phase + delta * hz, 1.0)
		if _prev_dribble_phase < 0.5 and _dribble_phase >= 0.5:
			ball_ref.play_dribble_bounce_sfx(-6.0 if horiz_speed < 0.25 else -3.5)

		# Crossover trigger
		if Input.is_action_just_pressed("crossover"):
			_start_crossover(move_dir)
			return

		# Shoot / Layup / Dunk trigger
		if Input.is_action_just_pressed("shoot"):
			_initiate_shot_or_finish(is_sprinting, move_dir)


func _start_crossover(move_dir: Vector3) -> void:
	state = PlayerState.CROSSOVER
	_crossover_timer = 0.0
	_crossover_from_hand = dribble_hand
	dribble_hand = -dribble_hand
	_dribble_phase = 0.0

	var right_vec: Vector3 = global_transform.basis.x
	var burst_dir: Vector3 = (right_vec * dribble_hand + move_dir * 0.65).normalized()
	_crossover_burst_vel = burst_dir * dribble_package.crossover_burst_speed
	ball_ref.play_dribble_bounce_sfx(-2.0)


func _tick_crossover(delta: float) -> void:
	_crossover_timer += delta
	var t: float = clampf(_crossover_timer / dribble_package.crossover_duration, 0.0, 1.0)
	var move_dir: Vector3 = _get_camera_relative_move_dir()

	var blended_vel: Vector3 = _crossover_burst_vel.lerp(move_dir * SPRINT_SPEED, t * 0.65)
	velocity.x = blended_vel.x
	velocity.z = blended_vel.z
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	if Vector2(velocity.x, velocity.z).length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), minf(delta * 15.0, 1.0))

	# Allow immediate pull-up jumper out of a crossover!
	if Input.is_action_just_pressed("shoot"):
		_initiate_shot_or_finish(Input.is_action_pressed("sprint"), move_dir)
		return

	if t >= 1.0:
		state = PlayerState.FREE_MOVE


func _initiate_shot_or_finish(is_sprinting: bool, move_dir: Vector3) -> void:
	var rim: Vector3 = court_ref.get_rim_position()
	var to_rim_flat: Vector3 = Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	var dist_to_rim: float = to_rim_flat.length()
	var driving_toward_rim: bool = false
	if dist_to_rim > 0.1 and move_dir.length() > 0.15:
		driving_toward_rim = move_dir.normalized().dot(to_rim_flat.normalized()) > 0.38

	# Close driving rim attack -> Dunk (if sprinting) or Layup!
	if driving_toward_rim and dist_to_rim <= 2.85 and is_sprinting:
		_start_drive_finish(true, rim)
		return
	if driving_toward_rim and dist_to_rim <= 3.45:
		_start_drive_finish(false, rim)
		return

	# Otherwise -> Jump Shot with live timing meter!
	state = PlayerState.JUMP_SHOT_GATHER
	_shot_hold_time = 0.0
	_shot_gather_speed = Vector2(velocity.x, velocity.z).length()
	_jump_offset_y = 0.0


func _tick_jump_shot_gather(delta: float) -> void:
	var js: JumpShotData = get_active_jumpshot()
	_shot_hold_time += delta

	# Decelerate cleanly into jump shot base & square shoulders to rim.
	velocity.x = move_toward(velocity.x, 0.0, DECEL * 1.15 * delta)
	velocity.z = move_toward(velocity.z, 0.0, DECEL * 1.15 * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0
	_face_hoop(delta * 18.0)

	# Smooth vertical jump elevation starting after gather_time
	if _shot_hold_time > js.gather_time:
		var air_duration: float = maxf(js.max_hold_time - js.gather_time, 0.25)
		var air_t: float = clampf((_shot_hold_time - js.gather_time) / air_duration, 0.0, 1.0)
		_jump_offset_y = sin(air_t * PI) * js.jump_height
	else:
		_jump_offset_y = 0.0

	var progress: float = clampf(_shot_hold_time / js.max_hold_time, 0.0, 1.0)
	var ideal_norm: float = clampf(js.peak_release_time / js.max_hold_time, 0.1, 0.95)
	var green_half_norm: float = clampf((js.green_window_ms * 0.001) / js.max_hold_time, 0.02, 0.22)
	var is_three: bool = court_ref.court_data.is_three_pointer(global_position)
	shot_meter_changed.emit(true, progress, ideal_norm, green_half_norm, is_three)

	# Release shot when button released (after minimal gather) OR auto-release at ceiling.
	var released_now: bool = not Input.is_action_pressed("shoot") and _shot_hold_time >= 0.09
	if released_now or _shot_hold_time >= js.max_hold_time:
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
		_gravity
	)

	has_ball = false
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
		state = PlayerState.FREE_MOVE


func _start_drive_finish(is_dunk: bool, rim: Vector3) -> void:
	state = PlayerState.DUNK_DRIVE if is_dunk else PlayerState.LAYUP_DRIVE
	_drive_elapsed = 0.0
	_drive_duration = 0.56 if is_dunk else 0.52
	_drive_ball_released = false
	_drive_start_pos = global_position

	var to_rim: Vector3 = Vector3(rim.x - global_position.x, 0.0, rim.z - global_position.z)
	var dir: Vector3 = to_rim.normalized() if to_rim.length() > 0.05 else Vector3(0.0, 0.0, -1.0)
	var landing_offset: float = 0.42 if is_dunk else 0.85
	_drive_target_pos = Vector3(rim.x, 0.0, rim.z) - dir * landing_offset
	rotation.y = atan2(-dir.x, -dir.z)
	velocity = Vector3.ZERO


func _tick_drive_finish(delta: float, is_dunk: bool) -> void:
	_drive_elapsed += delta
	var t: float = clampf(_drive_elapsed / _drive_duration, 0.0, 1.0)
	var rim: Vector3 = court_ref.get_rim_position()

	# Smooth athletic leap toward the rim.
	global_position = _drive_start_pos.lerp(_drive_target_pos, ease(t, -1.6))
	global_position.y = 0.0
	var peak_jump: float = 1.18 if is_dunk else 0.78
	_jump_offset_y = sin(t * PI) * peak_jump
	_face_hoop(delta * 20.0)

	# Release at the apex of the leap!
	var release_t: float = 0.56 if is_dunk else 0.48
	if not _drive_ball_released and t >= release_t:
		_drive_ball_released = true
		has_ball = false

		if is_dunk:
			var plan := ShotSolver.ShotPlan.new()
			plan.outcome = ShotSolver.Outcome.SWISH
			plan.is_make = true
			plan.is_green = true
			plan.is_dunk = true
			plan.grade_label = "DAKDAK! SLAM!"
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
			var release_pos: Vector3 = global_position + Vector3(0.0, _jump_offset_y + 2.15, 0.0)
			var layup_plan: ShotSolver.ShotPlan = ShotSolver.build_layup_plan(release_pos, court_ref.court_data, 0.85, _gravity)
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
		ball_ref.set_controlled()
		_dribble_phase = 0.0


func _update_controlled_ball(delta: float) -> void:
	if not has_ball or ball_ref == null:
		return

	var base_pos: Vector3 = global_position + Vector3(0.0, _jump_offset_y, 0.0)
	var b: Basis = global_transform.basis

	match state:
		PlayerState.FREE_MOVE:
			var bounce_wave: float = absf(cos(_dribble_phase * PI))
			# Crisp basketball bounce shape (spends more time in hand, snappy off the floor).
			var height_curve: float = pow(bounce_wave, 0.62)
			var ball_y: float = lerpf(Basketball.BALL_RADIUS, dribble_package.hand_height, height_curve)
			var local_offset := Vector3(
				dribble_hand * dribble_package.hand_side_offset,
				ball_y,
				-dribble_package.hand_forward_offset
			)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(-delta * 6.0, 0.0, 0.0))

		PlayerState.CROSSOVER:
			var t: float = clampf(_crossover_timer / dribble_package.crossover_duration, 0.0, 1.0)
			var x_pos: float = lerpf(
				_crossover_from_hand * dribble_package.hand_side_offset,
				dribble_hand * dribble_package.hand_side_offset,
				t
			)
			var y_pos: float = lerpf(Basketball.BALL_RADIUS, dribble_package.hand_height * 0.85, absf(t * 2.0 - 1.0))
			var local_offset := Vector3(x_pos, y_pos, -dribble_package.hand_forward_offset - 0.08)
			ball_ref.set_controlled_transform(base_pos + b * local_offset, Vector3(0.0, 0.0, delta * 12.0 * dribble_hand))

		PlayerState.JUMP_SHOT_GATHER:
			var js: JumpShotData = get_active_jumpshot()
			var lift_t: float = clampf(_shot_hold_time / maxf(js.peak_release_time, 0.2), 0.0, 1.0)
			var pocket := Vector3(0.08, 1.22, -0.34)
			var local_pos: Vector3 = pocket.lerp(js.ball_release_offset, ease(lift_t, 0.55))
			ball_ref.set_controlled_transform(base_pos + b * local_pos)

		PlayerState.LAYUP_DRIVE, PlayerState.DUNK_DRIVE:
			var t: float = clampf(_drive_elapsed / _drive_duration, 0.0, 1.0)
			var lift: float = lerpf(1.30, 2.38, clampf(t * 1.8, 0.0, 1.0))
			var local_pos := Vector3(0.14 * dribble_hand, lift, -0.34)
			ball_ref.set_controlled_transform(base_pos + b * local_pos)


func _update_procedural_rig(delta: float) -> void:
	if _visual_root == null:
		return

	if _foot_ring_mat != null and court_ref != null and court_ref.court_data != null:
		var is_three: bool = court_ref.court_data.is_three_pointer(global_position)
		var ring_col: Color = Color(1.0, 0.80, 0.16, 0.85) if is_three else Color(0.24, 0.84, 1.0, 0.65)
		_foot_ring_mat.albedo_color = ring_col
		_foot_ring_mat.emission = Color(ring_col.r, ring_col.g, ring_col.b)

	_visual_root.position.y = _jump_offset_y
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()

	if horiz_speed > 0.25 and state == PlayerState.FREE_MOVE:
		_walk_cycle += delta * (horiz_speed * 2.15)
	else:
		_walk_cycle = lerp(_walk_cycle, 0.0, minf(delta * 8.0, 1.0))

	var stride: float = sin(_walk_cycle) * clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0) * 0.58

	# Default athletic stance
	var target_l_leg: float = stride
	var target_r_leg: float = -stride
	var target_l_arm: float = -stride * 0.65
	var target_r_arm: float = stride * 0.65
	var body_pitch: float = -clampf(horiz_speed / SPRINT_SPEED, 0.0, 1.0) * 0.14
	var body_roll: float = 0.0

	if state == PlayerState.FREE_MOVE and has_ball:
		# Active dribbling arm pumps cleanly with the ball bounce!
		var pump: float = -0.55 - absf(cos(_dribble_phase * PI)) * 0.35
		if dribble_hand > 0.0:
			target_r_arm = pump
		else:
			target_l_arm = pump
	elif state == PlayerState.CROSSOVER:
		body_pitch = -0.26
		body_roll = -dribble_hand * 0.22
		target_l_arm = -0.85
		target_r_arm = -0.85
	elif state == PlayerState.JUMP_SHOT_GATHER:
		var js: JumpShotData = get_active_jumpshot()
		var lift: float = clampf(_shot_hold_time / maxf(js.peak_release_time, 0.2), 0.0, 1.0)
		target_r_arm = lerpf(-0.9, -2.65, lift)
		target_l_arm = lerpf(-0.85, -2.35, lift)
		body_pitch = lerpf(-0.18, 0.06, lift)
		target_l_leg = -0.25 * (1.0 - lift)
		target_r_leg = -0.25 * (1.0 - lift)
	elif state == PlayerState.JUMP_SHOT_FOLLOWTHROUGH:
		# Crisp held goose-neck follow-through!
		target_r_arm = -2.45
		target_l_arm = -1.85
		body_pitch = 0.05
	elif state == PlayerState.DUNK_DRIVE:
		target_r_arm = -2.85
		target_l_arm = -2.55
		body_pitch = -0.22
	elif state == PlayerState.LAYUP_DRIVE:
		target_r_arm = -2.55
		target_l_arm = -0.65
		body_pitch = -0.15

	var k: float = minf(delta * 16.0, 1.0)
	_left_leg.rotation.x = lerp(_left_leg.rotation.x, target_l_leg, k)
	_right_leg.rotation.x = lerp(_right_leg.rotation.x, target_r_leg, k)
	_left_arm.rotation.x = lerp(_left_arm.rotation.x, target_l_arm, k)
	_right_arm.rotation.x = lerp(_right_arm.rotation.x, target_r_arm, k)
	_body_pivot.rotation.x = lerp(_body_pivot.rotation.x, body_pitch, k)
	_body_pivot.rotation.z = lerp(_body_pivot.rotation.z, body_roll, k)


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


func _face_hoop(weight: float) -> void:
	var rim: Vector3 = court_ref.get_rim_position()
	var dx: float = rim.x - global_position.x
	var dz: float = rim.z - global_position.z
	if dx * dx + dz * dz > 0.01:
		var target_yaw: float = atan2(-dx, -dz)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(weight, 1.0))


func _build_collider_and_procedural_rig() -> void:
	# CharacterBody3D physics capsule
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.90
	col.shape = cap
	col.position = Vector3(0.0, 0.95, 0.0)
	add_child(col)

	# Modular VisualRoot (replace children with Blender .glb rig in Phase 3!)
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

	# Torso (Pinoy streetball jersey + gold trim stripe)
	_add_mesh(_body_pivot, _box_mesh(Vector3(0.44, 0.56, 0.26)), Vector3(0.0, 0.28, 0.0), jersey_mat)
	_add_mesh(_body_pivot, _box_mesh(Vector3(0.45, 0.06, 0.27)), Vector3(0.0, 0.04, 0.0), trim_gold_mat)

	# Head + dark hair + gold streetball headband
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

	# Left & Right Arms + Hand Sockets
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

	# Left & Right Legs (shorts + lower legs + sneakers)
	_left_leg = _build_leg(Vector3(-0.13, 0.96, 0.0), shorts_mat, skin_mat, shoe_mat)
	_visual_root.add_child(_left_leg)

	_right_leg = _build_leg(Vector3(0.13, 0.96, 0.0), shorts_mat, skin_mat, shoe_mat)
	_visual_root.add_child(_right_leg)

	# 2K-style under-foot indicator ring (cyan inside 2PT, bright gold behind the 3PT arc!)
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

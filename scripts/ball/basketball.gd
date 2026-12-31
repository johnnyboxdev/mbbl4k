class_name Basketball
extends RigidBody3D
## Hybrid-physics Size 7 regulation basketball:
## - CONTROLLED: frozen & driven directly by player dribble curve / hand sockets (zero jitter).
## - SHOT_FLIGHT / LOOSE_REBOUND: full Jolt Physics RigidBody3D with CCD, backspin, and realistic rebounds.

signal shot_resolved(made: bool, plan: ShotSolver.ShotPlan)

enum BallState {
	CONTROLLED,
	SHOT_FLIGHT,
	LOOSE_REBOUND,
}

const BALL_RADIUS: float = 0.121
const LAYER_FLOOR: int = 1 << 0
const LAYER_BALL: int = 1 << 2
const LAYER_RIM: int = 1 << 3
const LAYER_BACKBOARD: int = 1 << 4

var state: BallState = BallState.CONTROLLED
var active_plan: ShotSolver.ShotPlan = null
var hoop_ref: BasketballHoop = null
var pickup_cooldown: float = 0.0

var _shot_elapsed: float = 0.0
var _shot_scored: bool = false
var _shot_resolved_emitted: bool = false
var _swish_passthrough_active: bool = false
var _bank_kiss_done: bool = false
var _gravity: float = 9.8
var _sfx_bounce: AudioStreamWAV
var _sfx_rim: AudioStreamWAV
var _sfx_backboard: AudioStreamWAV
var _sfx_player: AudioStreamPlayer3D
var _last_contact_sfx_time: float = -10.0


func _ready() -> void:
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	mass = 0.62
	gravity_scale = 1.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.06

	# Real NBA/FIBA basketball COR on concrete/hardwood (~0.73 => each bounce is ~53% previous height).
	var phys := PhysicsMaterial.new()
	phys.bounce = 0.73
	phys.friction = 0.75
	physics_material_override = phys

	_build_visual_and_collider()
	_setup_audio()
	body_entered.connect(_on_body_entered)
	set_controlled()


func _physics_process(delta: float) -> void:
	if pickup_cooldown > 0.0:
		pickup_cooldown = maxf(pickup_cooldown - delta, 0.0)

	if state == BallState.SHOT_FLIGHT:
		_shot_elapsed += delta
		# Re-enable rim collision as soon as a guaranteed swish clears below the rim ring.
		if _swish_passthrough_active and global_position.y < 2.86 and linear_velocity.y < 0.0:
			_swish_passthrough_active = false
			collision_mask = LAYER_FLOOR | LAYER_RIM | LAYER_BACKBOARD

		# Resolve a missed shot cleanly if it bounces on the floor or times out without scoring.
		if not _shot_resolved_emitted and _shot_elapsed > 0.65:
			if global_position.y <= BALL_RADIUS + 0.08 or _shot_elapsed > 2.8:
				_resolve_shot(false)

	# Authentic NBA 2K court settle -> smooth roll -> natural stop physics!
	if state == BallState.LOOSE_REBOUND:
		_apply_court_roll_and_settle(delta)


func _apply_court_roll_and_settle(delta: float) -> void:
	var near_floor: bool = global_position.y <= BALL_RADIUS + 0.045
	if not near_floor:
		return

	# Kill tiny endless micro-hops so the basketball transitions cleanly into a roll.
	if absf(linear_velocity.y) < 1.15:
		linear_velocity.y = 0.0
		if global_position.y < BALL_RADIUS:
			global_position.y = BALL_RADIUS

	# Smooth floor rolling deceleration + true no-slip rolling spin.
	if absf(linear_velocity.y) < 0.25:
		var horiz := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		var speed: float = horiz.length()
		if speed < 0.08:
			linear_velocity = Vector3.ZERO
			angular_velocity = angular_velocity.lerp(Vector3.ZERO, minf(delta * 12.0, 1.0))
		else:
			# Natural hardwood/concrete rolling resistance (gradual roll that slows to a clean rest).
			var decel: float = 1.05 + speed * 0.22
			var new_speed: float = maxf(speed - decel * delta, 0.0)
			var new_horiz: Vector3 = horiz.normalized() * new_speed
			linear_velocity.x = new_horiz.x
			linear_velocity.z = new_horiz.z
			# Sync visual roll angular velocity: omega = (UP x v) / R
			var roll_omega: Vector3 = Vector3.UP.cross(new_horiz) / BALL_RADIUS
			angular_velocity = angular_velocity.lerp(roll_omega, minf(delta * 16.0, 1.0))


func set_controlled() -> void:
	state = BallState.CONTROLLED
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_damp = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_swish_passthrough_active = false
	_bank_kiss_done = false
	active_plan = null


func set_controlled_transform(world_pos: Vector3, spin_delta: Vector3 = Vector3.ZERO) -> void:
	global_position = world_pos
	if spin_delta.length_squared() > 0.0001:
		rotate_x(spin_delta.x)
		rotate_y(spin_delta.y)
		rotate_z(spin_delta.z)


func set_controlled_pose(world_pos: Vector3, world_basis: Basis) -> void:
	global_position = world_pos
	if world_basis.determinant() != 0.0:
		global_transform.basis = world_basis.orthonormalized()


func launch_shot(start_pos: Vector3, plan: ShotSolver.ShotPlan, hoop: BasketballHoop) -> void:
	hoop_ref = hoop
	active_plan = plan
	_shot_elapsed = 0.0
	_shot_scored = false
	_shot_resolved_emitted = false
	_bank_kiss_done = false
	pickup_cooldown = 0.55

	if hoop_ref != null:
		hoop_ref.reset_shot_tracking()

	state = BallState.SHOT_FLIGHT
	# Zero air drag during ballistic flight so ShotSolver's exact parabola hits the rim cleanly!
	linear_damp = 0.0
	angular_damp = 0.04
	freeze = false
	global_position = start_pos
	collision_layer = LAYER_BALL

	# Guarantee clean pass-through on pure GREEN swishes, made bank drops & dunks.
	if plan.outcome == ShotSolver.Outcome.SWISH or (plan.is_dunk and plan.is_make) or (plan.is_bank_shot and plan.is_make):
		_swish_passthrough_active = true
		collision_mask = LAYER_FLOOR | LAYER_BACKBOARD
	else:
		_swish_passthrough_active = false
		collision_mask = LAYER_FLOOR | LAYER_RIM | LAYER_BACKBOARD

	linear_velocity = plan.launch_velocity

	# Apply true shooter's backspin (top of ball rotates backward toward the shooter).
	var flat_dir: Vector3 = Vector3(plan.launch_velocity.x, 0.0, plan.launch_velocity.z)
	if flat_dir.length() > 0.1:
		var right_axis: Vector3 = flat_dir.normalized().cross(Vector3.UP).normalized()
		angular_velocity = -right_axis * plan.backspin_rad_sec
	else:
		angular_velocity = Vector3(-plan.backspin_rad_sec, 0.0, 0.0)


func mark_scored() -> void:
	if _shot_scored:
		return
	_shot_scored = true
	_swish_passthrough_active = false
	collision_mask = LAYER_FLOOR | LAYER_RIM | LAYER_BACKBOARD
	# Authentic nylon net drag: catches horizontal drift so the ball drops softly under the basket!
	linear_velocity = Vector3(linear_velocity.x * 0.42, linear_velocity.y * 0.72, linear_velocity.z * 0.42)
	_resolve_shot(true)


func can_be_picked_up() -> bool:
	return state != BallState.CONTROLLED and pickup_cooldown <= 0.0


func play_dribble_bounce_sfx(volume_db: float = -4.0) -> void:
	if _sfx_player != null and _sfx_bounce != null:
		_sfx_player.stream = _sfx_bounce
		_sfx_player.pitch_scale = randf_range(0.95, 1.06)
		_sfx_player.volume_db = volume_db
		_sfx_player.play()


func _resolve_shot(made: bool) -> void:
	if _shot_resolved_emitted:
		return
	_shot_resolved_emitted = true
	state = BallState.LOOSE_REBOUND
	# Keep air drag near zero so rebound arcs stay crisp; rolling resistance happens on the floor.
	linear_damp = 0.02
	angular_damp = 0.12
	collision_mask = LAYER_FLOOR | LAYER_RIM | LAYER_BACKBOARD
	shot_resolved.emit(made, active_plan)


func _on_body_entered(body: Node) -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	var speed: float = linear_velocity.length()
	if speed < 0.85:
		return

	if body.name == "RimBody":
		# Real steel rim absorbs a bit of energy so rebounds aren't hyper-bouncy.
		linear_velocity *= 0.86
		if hoop_ref != null:
			hoop_ref.notify_rim_contact(speed)
		_play_contact_sfx(_sfx_rim, now, -5.0, 0.92, 1.12)
	elif body.name == "BackboardBody":
		# Tim Duncan Bank Shot kiss off the glass straight into the rim!
		if state == BallState.SHOT_FLIGHT and active_plan != null and active_plan.is_bank_shot and not _bank_kiss_done:
			_bank_kiss_done = true
			if active_plan.is_make:
				var drop_apex: float = maxf(global_position.y + 0.08, active_plan.target_pos.y + 0.25)
				var solved: Dictionary = ShotSolver.solve_ballistic_velocity(
					global_position,
					active_plan.target_pos,
					drop_apex,
					_gravity
				)
				linear_velocity = solved["velocity"]
			else:
				linear_velocity *= 0.82
		else:
			# Tempered glass softens hard banks slightly like NBA 2K shooter's touch.
			linear_velocity *= 0.82
		if hoop_ref != null:
			hoop_ref.notify_backboard_contact(speed)
		_play_contact_sfx(_sfx_backboard, now, -5.0, 0.95, 1.05)
	elif body.name == "CourtFloorBody":
		if absf(linear_velocity.y) > 0.75:
			var vol: float = clampf(lerpf(-18.0, -2.0, absf(linear_velocity.y) / 8.0), -18.0, -2.0)
			_play_contact_sfx(_sfx_bounce, now, vol, 0.94, 1.06)


func _play_contact_sfx(
	stream: AudioStreamWAV,
	now: float,
	volume_db: float,
	pitch_min: float,
	pitch_max: float
) -> void:
	if (now - _last_contact_sfx_time) < 0.065:
		return
	_last_contact_sfx_time = now
	if _sfx_player != null and stream != null:
		_sfx_player.stream = stream
		_sfx_player.volume_db = volume_db
		_sfx_player.pitch_scale = randf_range(pitch_min, pitch_max)
		_sfx_player.play()


func _build_visual_and_collider() -> void:
	var col := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = BALL_RADIUS
	col.shape = sphere_shape
	add_child(col)

	var visual := Node3D.new()
	visual.name = "BallVisual"
	add_child(visual)

	var leather_mat := StandardMaterial3D.new()
	leather_mat.albedo_color = Color(0.84, 0.34, 0.09)
	leather_mat.roughness = 0.62
	leather_mat.metallic = 0.02

	var seam_mat := StandardMaterial3D.new()
	seam_mat.albedo_color = Color(0.08, 0.07, 0.07)
	seam_mat.roughness = 0.78

	var sphere := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = BALL_RADIUS
	sphere_mesh.height = BALL_RADIUS * 2.0
	sphere_mesh.radial_segments = 28
	sphere_mesh.rings = 16
	sphere.mesh = sphere_mesh
	sphere.material_override = leather_mat
	visual.add_child(sphere)

	# Basketball rubber ribs so backspin is clearly readable in mid-air!
	for rot_deg: Vector3 in [
		Vector3(0.0, 0.0, 0.0),
		Vector3(90.0, 0.0, 0.0),
		Vector3(90.0, 90.0, 0.0),
	]:
		var seam := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = BALL_RADIUS - 0.004
		torus.outer_radius = BALL_RADIUS + 0.0025
		torus.rings = 28
		torus.ring_segments = 8
		seam.mesh = torus
		seam.material_override = seam_mat
		seam.rotation_degrees = rot_deg
		visual.add_child(seam)


func _setup_audio() -> void:
	_sfx_bounce = SfxSynth.make_bounce()
	_sfx_rim = SfxSynth.make_rim_clank()
	_sfx_backboard = SfxSynth.make_backboard_thud()

	_sfx_player = AudioStreamPlayer3D.new()
	_sfx_player.max_distance = 35.0
	add_child(_sfx_player)

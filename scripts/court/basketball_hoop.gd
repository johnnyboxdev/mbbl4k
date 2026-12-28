class_name BasketballHoop
extends Node3D
## Regulation 3.05m Pinoy Barangay basketball hoop with segmented Jolt Physics rim,
## tempered-glass/painted backboard, downward-pass make detection, and swish net shader.

signal shot_made(ball: Node3D, is_clean_swish: bool)
signal rim_hit(impact_speed: float)
signal backboard_hit(impact_speed: float)

const RIM_RADIUS: float = 0.2286
const RIM_TUBE_RADIUS: float = 0.011
const RIM_HEIGHT: float = 3.05
const BACKBOARD_Z_OFFSET: float = -0.375 ## Relative to rim center

var _net_material: ShaderMaterial
var _swish_strength: float = 0.0
var _swish_time: float = 0.0
var _rim_body: StaticBody3D
var _backboard_body: StaticBody3D
var _ball_passed_upper: bool = false
var _upper_pass_timestamp: float = -10.0
var _last_score_timestamp: float = -10.0
var _rim_touched_this_shot: bool = false


func _ready() -> void:
	_build_structure()
	_build_rim_and_net()
	_build_sensors()


func _process(delta: float) -> void:
	if _swish_strength > 0.001:
		_swish_time += delta
		_swish_strength = maxf(_swish_strength - delta * 1.45, 0.0)
		if _net_material != null:
			_net_material.set_shader_parameter("swish_strength", _swish_strength)
			_net_material.set_shader_parameter("swish_time", _swish_time)


func get_rim_world_position() -> Vector3:
	return global_position + Vector3(0.0, RIM_HEIGHT, 0.0)


func trigger_net_swish(intensity: float = 1.0) -> void:
	_swish_strength = clampf(intensity, 0.35, 1.0)
	_swish_time = 0.0
	if _net_material != null:
		_net_material.set_shader_parameter("swish_strength", _swish_strength)
		_net_material.set_shader_parameter("swish_time", 0.0)


func reset_shot_tracking() -> void:
	_ball_passed_upper = false
	_rim_touched_this_shot = false


func notify_rim_contact(speed: float) -> void:
	_rim_touched_this_shot = true
	rim_hit.emit(speed)


func notify_backboard_contact(speed: float) -> void:
	backboard_hit.emit(speed)


func set_backboard_logo_texture(tex: Texture2D) -> void:
	if _backboard_body == null:
		return
	var decal_node: Node = _backboard_body.get_node_or_null("BackboardModLogo")
	if not (decal_node is MeshInstance3D):
		return
	var decal_mesh: MeshInstance3D = decal_node as MeshInstance3D
	if tex == null:
		decal_mesh.visible = false
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.25
	decal_mesh.material_override = mat
	decal_mesh.visible = true


func _build_structure() -> void:
	# Main Barangay steel support stanchion behind baseline.
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.11, 0.24, 0.48)
	pole_mat.metallic = 0.55
	pole_mat.roughness = 0.42

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.82, 0.14, 0.16)
	pad_mat.roughness = 0.72

	# Vertical steel column
	var pole := MeshInstance3D.new()
	var pole_mesh := BoxMesh.new()
	pole_mesh.size = Vector3(0.22, 3.65, 0.22)
	pole.mesh = pole_mesh
	pole.material_override = pole_mat
	pole.position = Vector3(0.0, 1.825, -1.55)
	add_child(pole)

	# Safety foam wrap on lower column
	var pad := MeshInstance3D.new()
	var pad_mesh := BoxMesh.new()
	pad_mesh.size = Vector3(0.32, 2.05, 0.32)
	pad.mesh = pad_mesh
	pad.material_override = pad_mat
	pad.position = Vector3(0.0, 1.025, -1.55)
	add_child(pad)

	# Overhead boom arm reaching to backboard
	var boom := MeshInstance3D.new()
	var boom_mesh := BoxMesh.new()
	boom_mesh.size = Vector3(0.18, 0.18, 1.25)
	boom.mesh = boom_mesh
	boom.material_override = pole_mat
	boom.position = Vector3(0.0, 3.45, -0.98)
	add_child(boom)

	# Diagonal gusset brace
	var brace := MeshInstance3D.new()
	var brace_mesh := BoxMesh.new()
	brace_mesh.size = Vector3(0.10, 0.10, 1.15)
	brace.mesh = brace_mesh
	brace.material_override = pole_mat
	brace.position = Vector3(0.0, 3.05, -1.12)
	brace.rotation_degrees = Vector3(36.0, 0.0, 0.0)
	add_child(brace)

	# Stanchion solid collider so player doesn't walk through pole
	var pole_body := StaticBody3D.new()
	pole_body.collision_layer = 1
	pole_body.collision_mask = 0
	var pole_col := CollisionShape3D.new()
	var pole_shape := BoxShape3D.new()
	pole_shape.size = Vector3(0.38, 3.6, 0.38)
	pole_col.shape = pole_shape
	pole_col.position = Vector3(0.0, 1.8, -1.55)
	pole_body.add_child(pole_col)
	add_child(pole_body)

	# Regulation Backboard (1.80m x 1.05m) with fiberglass-glass look & crisp Pinoy red/white frame.
	_backboard_body = StaticBody3D.new()
	_backboard_body.name = "BackboardBody"
	_backboard_body.collision_layer = 1 << 4 # Layer 5: Backboard
	_backboard_body.collision_mask = 0
	var bb_phys := PhysicsMaterial.new()
	bb_phys.bounce = 0.0
	bb_phys.friction = 0.45
	_backboard_body.physics_material_override = bb_phys
	_backboard_body.position = Vector3(0.0, RIM_HEIGHT + 0.36, BACKBOARD_Z_OFFSET - 0.03)
	add_child(_backboard_body)

	var bb_col := CollisionShape3D.new()
	var bb_shape := BoxShape3D.new()
	bb_shape.size = Vector3(1.80, 1.05, 0.06)
	bb_col.shape = bb_shape
	_backboard_body.add_child(bb_col)

	# Translucent tempered glass panel
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.88, 0.94, 0.98, 0.42)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.08
	glass_mat.metallic = 0.1
	glass_mat.clearcoat_enabled = true
	glass_mat.clearcoat = 0.9

	var glass_mesh := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(1.76, 1.01, 0.03)
	glass_mesh.mesh = gbox
	glass_mesh.material_override = glass_mat
	_backboard_body.add_child(glass_mesh)

	# Optional modder backboard decal overlay plane (hidden until a custom backboard texture is loaded)
	var decal_plane := MeshInstance3D.new()
	decal_plane.name = "BackboardModLogo"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.70, 0.95)
	decal_plane.mesh = quad
	decal_plane.position = Vector3(0.0, 0.0, 0.025)
	decal_plane.visible = false
	_backboard_body.add_child(decal_plane)

	# Crisp white outer border + inner shooter's square
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.96, 0.96, 0.96)
	trim_mat.roughness = 0.35

	var red_trim_mat := StandardMaterial3D.new()
	red_trim_mat.albedo_color = Color(0.86, 0.14, 0.16)
	red_trim_mat.roughness = 0.38

	_add_box_child(_backboard_body, Vector3(1.82, 0.045, 0.045), Vector3(0.0, 0.515, 0.0), trim_mat)
	_add_box_child(_backboard_body, Vector3(1.82, 0.045, 0.045), Vector3(0.0, -0.515, 0.0), trim_mat)
	_add_box_child(_backboard_body, Vector3(0.045, 1.05, 0.045), Vector3(-0.89, 0.0, 0.0), trim_mat)
	_add_box_child(_backboard_body, Vector3(0.045, 1.05, 0.045), Vector3(0.89, 0.0, 0.0), trim_mat)

	# Shooter's rectangle (0.59m x 0.45m) directly above rim attachment
	var sq_y: float = -0.14
	var sq_z: float = 0.022
	_add_box_child(_backboard_body, Vector3(0.59, 0.032, 0.012), Vector3(0.0, sq_y + 0.225, sq_z), red_trim_mat)
	_add_box_child(_backboard_body, Vector3(0.59, 0.032, 0.012), Vector3(0.0, sq_y - 0.225, sq_z), red_trim_mat)
	_add_box_child(_backboard_body, Vector3(0.032, 0.45, 0.012), Vector3(-0.295, sq_y, sq_z), red_trim_mat)
	_add_box_child(_backboard_body, Vector3(0.032, 0.45, 0.012), Vector3(0.295, sq_y, sq_z), red_trim_mat)

	# Rim mounting bracket connecting rim to backboard
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.95, 0.32, 0.06)
	rim_mat.metallic = 0.72
	rim_mat.roughness = 0.28
	_add_box_child(self, Vector3(0.14, 0.11, 0.14), Vector3(0.0, RIM_HEIGHT - 0.02, BACKBOARD_Z_OFFSET + 0.07), rim_mat)


func _build_rim_and_net() -> void:
	# Orange steel regulation rim visual
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.96, 0.31, 0.05)
	rim_mat.metallic = 0.75
	rim_mat.roughness = 0.24

	var rim_visual := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RIM_RADIUS - RIM_TUBE_RADIUS
	torus.outer_radius = RIM_RADIUS + RIM_TUBE_RADIUS
	torus.rings = 32
	torus.ring_segments = 14
	rim_visual.mesh = torus
	rim_visual.material_override = rim_mat
	rim_visual.position = Vector3(0.0, RIM_HEIGHT, 0.0)
	add_child(rim_visual)

	# Segmented Jolt Physics ring colliders (16 small capsules/boxes around rim perimeter)
	_rim_body = StaticBody3D.new()
	_rim_body.name = "RimBody"
	_rim_body.collision_layer = 1 << 3 # Layer 4: HoopRim
	_rim_body.collision_mask = 0
	var rim_phys := PhysicsMaterial.new()
	rim_phys.bounce = 0.0
	rim_phys.friction = 0.35
	_rim_body.physics_material_override = rim_phys
	_rim_body.position = Vector3(0.0, RIM_HEIGHT, 0.0)
	add_child(_rim_body)

	var segments: int = 16
	# Slightly widened physics radius (0.242m) gives generous fair swish clearance for 0.121m ball.
	var phys_ring_r: float = RIM_RADIUS + 0.013
	var seg_len: float = (TAU * phys_ring_r / float(segments)) * 1.04
	for i: int in range(segments):
		var angle: float = (TAU * float(i)) / float(segments)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(seg_len, RIM_TUBE_RADIUS * 2.1, RIM_TUBE_RADIUS * 2.1)
		col.shape = box
		col.position = Vector3(cos(angle) * phys_ring_r, 0.0, sin(angle) * phys_ring_r)
		col.rotation = Vector3(0.0, -angle + PI * 0.5, 0.0)
		_rim_body.add_child(col)

	# Tapered nylon net mesh with procedural swish wave shader
	var net_mesh := CylinderMesh.new()
	net_mesh.top_radius = RIM_RADIUS - 0.008
	net_mesh.bottom_radius = 0.135
	net_mesh.height = 0.44
	net_mesh.radial_segments = 24
	net_mesh.rings = 8
	net_mesh.cap_top = false
	net_mesh.cap_bottom = false

	_net_material = ShaderMaterial.new()
	_net_material.shader = load("res://shaders/hoop_net.gdshader")
	_net_material.set_shader_parameter("swish_strength", 0.0)
	_net_material.set_shader_parameter("swish_time", 0.0)

	var net_inst := MeshInstance3D.new()
	net_inst.name = "HoopNet"
	net_inst.mesh = net_mesh
	net_inst.material_override = _net_material
	net_inst.position = Vector3(0.0, RIM_HEIGHT - 0.23, 0.0)
	add_child(net_inst)


func _build_sensors() -> void:
	# Upper entry sensor (slightly above rim plane)
	var upper := Area3D.new()
	upper.name = "UpperRimSensor"
	upper.collision_layer = 0
	upper.collision_mask = 1 << 2 # Layer 3: Basketball
	upper.monitoring = true
	upper.position = Vector3(0.0, RIM_HEIGHT + 0.06, 0.0)
	var upper_col := CollisionShape3D.new()
	var upper_shape := CylinderShape3D.new()
	upper_shape.radius = RIM_RADIUS - 0.03
	upper_shape.height = 0.14
	upper_col.shape = upper_shape
	upper.add_child(upper_col)
	upper.body_entered.connect(_on_upper_entered)
	add_child(upper)

	# Lower net sensor (inside net below rim — confirms ball passed cleanly downward!)
	var lower := Area3D.new()
	lower.name = "LowerNetSensor"
	lower.collision_layer = 0
	lower.collision_mask = 1 << 2 # Layer 3: Basketball
	lower.monitoring = true
	lower.position = Vector3(0.0, RIM_HEIGHT - 0.26, 0.0)
	var lower_col := CollisionShape3D.new()
	var lower_shape := CylinderShape3D.new()
	lower_shape.radius = RIM_RADIUS - 0.02
	lower_shape.height = 0.22
	lower_col.shape = lower_shape
	lower.add_child(lower_col)
	lower.body_entered.connect(_on_lower_entered)
	add_child(lower)


func _on_upper_entered(body: Node3D) -> void:
	if body is RigidBody3D:
		if (body as RigidBody3D).linear_velocity.y <= 1.2:
			_ball_passed_upper = true
			_upper_pass_timestamp = Time.get_ticks_msec() * 0.001


func _on_lower_entered(body: Node3D) -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	if not _ball_passed_upper or (now - _upper_pass_timestamp) > 1.25:
		return
	if (now - _last_score_timestamp) < 0.75:
		return

	if body is RigidBody3D and (body as RigidBody3D).linear_velocity.y < -0.25:
		_last_score_timestamp = now
		_ball_passed_upper = false
		var clean_swish: bool = not _rim_touched_this_shot
		trigger_net_swish(1.0 if clean_swish else 0.72)
		shot_made.emit(body, clean_swish)


func _add_box_child(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	parent.add_child(inst)
	return inst

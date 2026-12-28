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
var _rim_visual: MeshInstance3D
var _backboard_body: StaticBody3D
var _stanchion_root: Node3D
var _backboard_trim_root: Node3D
var _glass_mesh: MeshInstance3D
var _hoop_style: String = "standard"
var _ball_passed_upper: bool = false
var _upper_pass_timestamp: float = -10.0
var _last_score_timestamp: float = -10.0
var _rim_touched_this_shot: bool = false


func _ready() -> void:
	_stanchion_root = Node3D.new()
	_stanchion_root.name = "StanchionVisuals"
	add_child(_stanchion_root)

	_build_backboard_core()
	_build_rim_and_net()
	_build_sensors()
	set_hoop_style("standard")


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


func set_hoop_style(style: String) -> void:
	_hoop_style = style if not style.is_empty() else "standard"
	if _stanchion_root == null or _backboard_trim_root == null:
		return

	for child: Node in _stanchion_root.get_children():
		child.queue_free()
	for child: Node in _backboard_trim_root.get_children():
		child.queue_free()

	if _hoop_style == "portable_metal_truss":
		_build_portable_metal_truss_style()
	else:
		_build_standard_style()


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
	mat.roughness = 0.22
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	decal_mesh.material_override = mat
	decal_mesh.visible = true


func _build_backboard_core() -> void:
	# Permanent Regulation Backboard physics collider (1.80m x 1.05m)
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

	# Translucent tempered glass / acrylic panel
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.90, 0.96, 1.0, 0.28)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.06
	glass_mat.metallic = 0.08
	glass_mat.clearcoat_enabled = true
	glass_mat.clearcoat = 0.95

	_glass_mesh = MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = Vector3(1.76, 1.01, 0.025)
	_glass_mesh.mesh = gbox
	_glass_mesh.material_override = glass_mat
	_backboard_body.add_child(_glass_mesh)

	# Modder backboard artwork/logo decal quad (sits flush on front glass face)
	var decal_plane := MeshInstance3D.new()
	decal_plane.name = "BackboardModLogo"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.76, 1.01)
	decal_plane.mesh = quad
	decal_plane.position = Vector3(0.0, 0.0, 0.020)
	decal_plane.visible = false
	_backboard_body.add_child(decal_plane)

	# Swappable trim / X-brace frame container
	_backboard_trim_root = Node3D.new()
	_backboard_trim_root.name = "BackboardTrim"
	_backboard_body.add_child(_backboard_trim_root)


func _build_standard_style() -> void:
	# Classic covered-court blue steel stanchion + red safety foam wrap
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.11, 0.24, 0.48)
	pole_mat.metallic = 0.55
	pole_mat.roughness = 0.42

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.82, 0.14, 0.16)
	pad_mat.roughness = 0.72

	_add_box_child(_stanchion_root, Vector3(0.22, 3.65, 0.22), Vector3(0.0, 1.825, -1.55), pole_mat)
	_add_box_child(_stanchion_root, Vector3(0.32, 2.05, 0.32), Vector3(0.0, 1.025, -1.55), pad_mat)
	_add_box_child(_stanchion_root, Vector3(0.18, 0.18, 1.25), Vector3(0.0, 3.45, -0.98), pole_mat)

	var brace: MeshInstance3D = _add_box_child(_stanchion_root, Vector3(0.10, 0.10, 1.15), Vector3(0.0, 3.05, -1.12), pole_mat)
	brace.rotation_degrees = Vector3(36.0, 0.0, 0.0)

	# Stanchion solid collider
	_add_stanchion_collider(Vector3(0.38, 3.6, 0.38), Vector3(0.0, 1.8, -1.55))

	# Crisp white outer border + bright red inner shooter's square
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.96, 0.96, 0.96)
	trim_mat.roughness = 0.35

	var red_trim_mat := StandardMaterial3D.new()
	red_trim_mat.albedo_color = Color(0.86, 0.14, 0.16)
	red_trim_mat.roughness = 0.38

	_build_backboard_borders(trim_mat, red_trim_mat, 0.045, 0.032)

	# Bright orange rim + bracket
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.96, 0.31, 0.05)
	rim_mat.metallic = 0.75
	rim_mat.roughness = 0.24
	if _rim_visual != null:
		_rim_visual.material_override = rim_mat
	_add_box_child(_stanchion_root, Vector3(0.14, 0.11, 0.14), Vector3(0.0, RIM_HEIGHT - 0.02, BACKBOARD_Z_OFFSET + 0.07), rim_mat)


func _build_portable_metal_truss_style() -> void:
	# Iconic Pinoy streetball welded galvanized tubular steel lattice hoop stand!
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.68, 0.72, 0.76)
	steel_mat.metallic = 0.74
	steel_mat.roughness = 0.42

	var rust_mat := StandardMaterial3D.new()
	rust_mat.albedo_color = Color(0.54, 0.29, 0.16)
	rust_mat.metallic = 0.35
	rust_mat.roughness = 0.78

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.46, 0.45, 0.42)
	concrete_mat.roughness = 0.94

	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color(0.12, 0.13, 0.15)
	wheel_mat.roughness = 0.85

	var r_main: float = 0.034
	var r_brace: float = 0.020
	var hw: float = 0.62       # Half-width of tubular base tower (1.24m wide)
	var z_front: float = -1.78 # Front of base behind baseline
	var z_back: float = -3.06  # Rear of base (inside back wall)
	var y_base: float = 0.13   # Wheel axle clearance
	var y_mid: float = 1.12
	var y_top_f: float = 2.15  # Front top of vertical tower
	var y_top_b: float = 2.02  # Rear shoulder (tapered back just like reference!)
	var z_top_b: float = -2.68

	# 4 Caster Wheels at bottom corners
	for sx: float in [-hw, hw]:
		for sz: float in [z_front, z_back]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.068
			cyl.bottom_radius = 0.068
			cyl.height = 0.05
			wheel.mesh = cyl
			wheel.material_override = wheel_mat
			wheel.position = Vector3(sx, 0.068, sz)
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			_stanchion_root.add_child(wheel)

	# Horizontal rectangular base frame + center crossbars
	_add_pipe(_stanchion_root, Vector3(-hw, y_base, z_front), Vector3(hw, y_base, z_front), r_main, steel_mat)
	_add_pipe(_stanchion_root, Vector3(-hw, y_base, z_back), Vector3(hw, y_base, z_back), r_main, steel_mat)
	_add_pipe(_stanchion_root, Vector3(-hw, y_base, z_front), Vector3(-hw, y_base, z_back), r_main, steel_mat)
	_add_pipe(_stanchion_root, Vector3(hw, y_base, z_front), Vector3(hw, y_base, z_back), r_main, steel_mat)
	_add_pipe(_stanchion_root, Vector3(-hw, y_base, (z_front + z_back) * 0.5), Vector3(hw, y_base, (z_front + z_back) * 0.5), r_brace, steel_mat)

	# Concrete Counterweight Blocks stacked neatly at rear of base!
	for row: int in range(3):
		var block_y: float = y_base + 0.10 + float(row) * 0.155
		_add_box_child(_stanchion_root, Vector3(1.16, 0.14, 0.54), Vector3(0.0, block_y, z_back + 0.34), concrete_mat)

	# Left & Right Tubular Tower Side Frames + Diagonal Lattice Bracing
	for sx: float in [-hw, hw]:
		var p_fb := Vector3(sx, y_base, z_front)
		var p_bb := Vector3(sx, y_base, z_back)
		var p_fm := Vector3(sx, y_mid, z_front)
		var p_bm := Vector3(sx, y_mid, lerpf(z_back, z_top_b, 0.5))
		var p_ft := Vector3(sx, y_top_f, z_front)
		var p_bt := Vector3(sx, y_top_b, z_top_b)

		# Corner uprights (front vertical, back sloped slightly inward)
		_add_pipe(_stanchion_root, p_fb, p_ft, r_main, steel_mat)
		_add_pipe(_stanchion_root, p_bb, p_bt, r_main, steel_mat)
		# Horizontal tiers
		_add_pipe(_stanchion_root, p_fm, p_bm, r_brace, steel_mat)
		_add_pipe(_stanchion_root, p_ft, p_bt, r_main, steel_mat)
		# Diagonal side X/N lattice struts (with weathered rust accents!)
		_add_pipe(_stanchion_root, p_fb, p_bm, r_brace, steel_mat)
		_add_pipe(_stanchion_root, p_bb, p_fm, r_brace, rust_mat)
		_add_pipe(_stanchion_root, p_fm, p_bt, r_brace, steel_mat)
		_add_pipe(_stanchion_root, p_bm, p_ft, r_brace, rust_mat)

	# Front & Back Cross-Braces across the tower width
	_add_pipe(_stanchion_root, Vector3(-hw, y_mid, z_front), Vector3(hw, y_mid, z_front), r_brace, steel_mat)
	_add_pipe(_stanchion_root, Vector3(-hw, y_top_f, z_front), Vector3(hw, y_top_f, z_front), r_main, steel_mat)
	_add_pipe(_stanchion_root, Vector3(-hw, y_top_b, z_top_b), Vector3(hw, y_top_b, z_top_b), r_main, steel_mat)
	_add_pipe(_stanchion_root, Vector3(-hw, y_base, z_front), Vector3(hw, y_mid, z_front), r_brace, steel_mat)
	_add_pipe(_stanchion_root, Vector3(hw, y_base, z_front), Vector3(-hw, y_mid, z_front), r_brace, steel_mat)
	_add_pipe(_stanchion_root, Vector3(-hw, y_mid, z_front), Vector3(hw, y_top_f, z_front), r_brace, rust_mat)
	_add_pipe(_stanchion_root, Vector3(hw, y_mid, z_front), Vector3(-hw, y_top_f, z_front), r_brace, steel_mat)

	# Angled 4-Rail Tubular Lattice Truss Boom Arm reaching up to Backboard!
	var bb_z_back: float = BACKBOARD_Z_OFFSET - 0.075
	var bb_y_low: float = RIM_HEIGHT - 0.04
	var bb_y_high: float = RIM_HEIGHT + 0.72
	var boom_hw_bb: float = 0.56

	for side_sign: float in [-1.0, 1.0]:
		var x_tw: float = side_sign * hw
		var x_bb: float = side_sign * boom_hw_bb
		# Lower boom chord (tower front-top -> lower backboard)
		var l0 := Vector3(x_tw, y_top_f, z_front)
		var l1 := Vector3(x_bb, bb_y_low, bb_z_back)
		# Upper boom chord (tower rear-top -> upper backboard!)
		var u0 := Vector3(x_tw, y_top_b, z_top_b)
		var u1 := Vector3(x_bb, bb_y_high, bb_z_back)

		_add_pipe(_stanchion_root, l0, l1, r_main, steel_mat)
		_add_pipe(_stanchion_root, u0, u1, r_main, rust_mat)

		# Zig-zag lattice web struts between upper & lower boom chords (just like Image 3!)
		var web_steps: int = 4
		for i: int in range(web_steps):
			var t0: float = float(i) / float(web_steps)
			var t1: float = float(i + 1) / float(web_steps)
			var pa: Vector3 = l0.lerp(l1, t0)
			var pb: Vector3 = u0.lerp(u1, t0)
			var pc: Vector3 = l0.lerp(l1, t1)
			var pd: Vector3 = u0.lerp(u1, t1)
			_add_pipe(_stanchion_root, pa, pd, r_brace, steel_mat)
			_add_pipe(_stanchion_root, pb, pc, r_brace, rust_mat if (i % 2 == 1) else steel_mat)

	# Cross-ties connecting left & right boom arms
	for t_tie: float in [0.35, 0.72, 1.0]:
		var lx_low := Vector3(-hw, y_top_f, z_front).lerp(Vector3(-boom_hw_bb, bb_y_low, bb_z_back), t_tie)
		var rx_low := Vector3(hw, y_top_f, z_front).lerp(Vector3(boom_hw_bb, bb_y_low, bb_z_back), t_tie)
		var lx_hi := Vector3(-hw, y_top_b, z_top_b).lerp(Vector3(-boom_hw_bb, bb_y_high, bb_z_back), t_tie)
		var rx_hi := Vector3(hw, y_top_b, z_top_b).lerp(Vector3(boom_hw_bb, bb_y_high, bb_z_back), t_tie)
		_add_pipe(_stanchion_root, lx_low, rx_low, r_brace, steel_mat)
		_add_pipe(_stanchion_root, lx_hi, rx_hi, r_brace, steel_mat)

	# Solid collider for the metal truss base so players can't walk through it
	_add_stanchion_collider(Vector3(1.40, 2.35, 1.45), Vector3(0.0, 1.18, -2.42))

	# Iconic SK Acrylic Backboard Steel Frame:
	# Thick Maroon Outer Frame + Maroon Shooter's Square + Visible X-Brace Steel Bars behind glass (Image 2!)
	var maroon_mat := StandardMaterial3D.new()
	maroon_mat.albedo_color = Color(0.49, 0.13, 0.14)
	maroon_mat.metallic = 0.35
	maroon_mat.roughness = 0.42

	_build_backboard_borders(maroon_mat, maroon_mat, 0.056, 0.036)

	# Steel X-brace + twin vertical center supports behind the clear glass (matches Image 2!)
	var rear_steel := StandardMaterial3D.new()
	rear_steel.albedo_color = Color(0.38, 0.41, 0.45)
	rear_steel.metallic = 0.72
	rear_steel.roughness = 0.45
	var rz: float = -0.042
	_add_pipe(_backboard_trim_root, Vector3(-0.85, 0.48, rz), Vector3(0.0, -0.34, rz), 0.022, rear_steel)
	_add_pipe(_backboard_trim_root, Vector3(0.85, 0.48, rz), Vector3(0.0, -0.34, rz), 0.022, rear_steel)
	_add_pipe(_backboard_trim_root, Vector3(-0.85, -0.48, rz), Vector3(0.0, -0.26, rz), 0.020, rear_steel)
	_add_pipe(_backboard_trim_root, Vector3(0.85, -0.48, rz), Vector3(0.0, -0.26, rz), 0.020, rear_steel)
	_add_pipe(_backboard_trim_root, Vector3(-0.14, -0.48, rz), Vector3(-0.14, 0.48, rz), 0.018, rear_steel)
	_add_pipe(_backboard_trim_root, Vector3(0.14, -0.48, rz), Vector3(0.14, 0.48, rz), 0.018, rear_steel)

	# Heavy-duty weathered maroon/rust streetball double-rim visual + steel mounting plate
	var metal_rim_mat := StandardMaterial3D.new()
	metal_rim_mat.albedo_color = Color(0.62, 0.19, 0.15)
	metal_rim_mat.metallic = 0.80
	metal_rim_mat.roughness = 0.38
	if _rim_visual != null:
		_rim_visual.material_override = metal_rim_mat

	# Secondary welded reinforcement sub-ring right under the main rim (authentic Pinoy heavy metal rim!)
	var sub_ring := MeshInstance3D.new()
	var sub_torus := TorusMesh.new()
	sub_torus.inner_radius = RIM_RADIUS - 0.014
	sub_torus.outer_radius = RIM_RADIUS + 0.004
	sub_torus.rings = 24
	sub_torus.ring_segments = 10
	sub_ring.mesh = sub_torus
	sub_ring.material_override = metal_rim_mat
	sub_ring.position = Vector3(0.0, RIM_HEIGHT - 0.024, 0.0)
	_stanchion_root.add_child(sub_ring)

	# Heavy steel L-bracket + diagonal gussets from rim to backboard
	_add_box_child(_stanchion_root, Vector3(0.18, 0.16, 0.16), Vector3(0.0, RIM_HEIGHT - 0.04, BACKBOARD_Z_OFFSET + 0.07), metal_rim_mat)
	_add_pipe(_stanchion_root, Vector3(-0.08, RIM_HEIGHT - 0.10, BACKBOARD_Z_OFFSET + 0.03), Vector3(-0.14, RIM_HEIGHT - 0.02, -0.14), 0.012, metal_rim_mat)
	_add_pipe(_stanchion_root, Vector3(0.08, RIM_HEIGHT - 0.10, BACKBOARD_Z_OFFSET + 0.03), Vector3(0.14, RIM_HEIGHT - 0.02, -0.14), 0.012, metal_rim_mat)


func _build_backboard_borders(outer_mat: Material, sq_mat: Material, outer_t: float, sq_t: float) -> void:
	_add_box_child(_backboard_trim_root, Vector3(1.82, outer_t, 0.048), Vector3(0.0, 0.515, 0.0), outer_mat)
	_add_box_child(_backboard_trim_root, Vector3(1.82, outer_t, 0.048), Vector3(0.0, -0.515, 0.0), outer_mat)
	_add_box_child(_backboard_trim_root, Vector3(outer_t, 1.05, 0.048), Vector3(-0.89, 0.0, 0.0), outer_mat)
	_add_box_child(_backboard_trim_root, Vector3(outer_t, 1.05, 0.048), Vector3(0.89, 0.0, 0.0), outer_mat)

	# Shooter's rectangle (0.59m x 0.45m) directly above rim attachment
	var sq_y: float = -0.14
	var sq_z: float = 0.023
	_add_box_child(_backboard_trim_root, Vector3(0.59, sq_t, 0.012), Vector3(0.0, sq_y + 0.225, sq_z), sq_mat)
	_add_box_child(_backboard_trim_root, Vector3(0.59, sq_t, 0.012), Vector3(0.0, sq_y - 0.225, sq_z), sq_mat)
	_add_box_child(_backboard_trim_root, Vector3(sq_t, 0.45, 0.012), Vector3(-0.295, sq_y, sq_z), sq_mat)
	_add_box_child(_backboard_trim_root, Vector3(sq_t, 0.45, 0.012), Vector3(0.295, sq_y, sq_z), sq_mat)


func _add_stanchion_collider(col_size: Vector3, col_pos: Vector3) -> void:
	var pole_body := StaticBody3D.new()
	pole_body.collision_layer = 1
	pole_body.collision_mask = 0
	var pole_col := CollisionShape3D.new()
	var pole_shape := BoxShape3D.new()
	pole_shape.size = col_size
	pole_col.shape = pole_shape
	pole_col.position = col_pos
	pole_body.add_child(pole_col)
	_stanchion_root.add_child(pole_body)


func _add_pipe(parent: Node3D, p0: Vector3, p1: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	if length < 0.001:
		return null
	var inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 10
	inst.mesh = cyl
	inst.material_override = mat
	var dir: Vector3 = diff / length
	var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var x_axis: Vector3 = up_ref.cross(dir).normalized()
	var z_axis: Vector3 = dir.cross(x_axis).normalized()
	inst.basis = Basis(x_axis, dir, z_axis)
	inst.position = (p0 + p1) * 0.5
	parent.add_child(inst)
	return inst


func _build_rim_and_net() -> void:
	# Regulation rim visual (material updated by set_hoop_style)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.96, 0.31, 0.05)
	rim_mat.metallic = 0.75
	rim_mat.roughness = 0.24

	_rim_visual = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RIM_RADIUS - RIM_TUBE_RADIUS
	torus.outer_radius = RIM_RADIUS + RIM_TUBE_RADIUS
	torus.rings = 32
	torus.ring_segments = 14
	_rim_visual.mesh = torus
	_rim_visual.material_override = rim_mat
	_rim_visual.position = Vector3(0.0, RIM_HEIGHT, 0.0)
	add_child(_rim_visual)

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

class_name BarangayCourt
extends Node3D
## Procedural Pinoy Barangay Covered Half-Court with regulation lines,
## painted blue/red concrete slab, covered roof trusses, benches, perimeter walls,
## and warm Philippine golden-hour lighting (AgX tonemapping).

@export var court_data: CourtData

var hoop: BasketballHoop


func _ready() -> void:
	if court_data == null:
		court_data = load("res://data/packs/barangay_court.tres") as CourtData
	_setup_environment()
	_build_ground_and_court()
	_build_court_lines()
	_build_barangay_covered_structure()
	_build_hoop()


func get_rim_position() -> Vector3:
	if hoop != null:
		return hoop.get_rim_world_position()
	return court_data.rim_position


func _setup_environment() -> void:
	# Warm Philippine late-afternoon golden-hour sky + AgX filmic tonemap.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.44, 0.78)
	sky_mat.sky_horizon_color = Color(0.95, 0.70, 0.46)
	sky_mat.ground_bottom_color = Color(0.20, 0.19, 0.18)
	sky_mat.ground_horizon_color = Color(0.55, 0.48, 0.42)
	sky_mat.sun_angle_max = 28.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.12

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	# Golden-hour sun directional light casting crisp court shadows
	var sun := DirectionalLight3D.new()
	sun.name = "GoldenHourSun"
	sun.light_color = Color(1.0, 0.91, 0.78)
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	sun.shadow_blur = 1.35
	sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	add_child(sun)

	# Warm covered-court overhead sodium/LED court floodlights
	for x_pos: float in [-4.5, 4.5]:
		for z_pos: float in [-4.0, 2.5]:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.95, 0.85)
			lamp.light_energy = 1.35
			lamp.omni_range = 16.0
			lamp.shadow_enabled = false
			lamp.position = Vector3(x_pos, 6.2, z_pos)
			add_child(lamp)


func _build_ground_and_court() -> void:
	# Outer barangay concrete apron
	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_color = Color(0.36, 0.37, 0.39)
	apron_mat.roughness = 0.88

	var apron := _make_box(Vector3(34.0, 0.2, 30.0), Vector3(0.0, -0.11, 0.0), apron_mat)
	add_child(apron)

	# Jolt Physics court floor collider (Layer 1: CourtFloor)
	var floor_body := StaticBody3D.new()
	floor_body.name = "CourtFloorBody"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_phys := PhysicsMaterial.new()
	# Godot combines bounce additively (ball + floor), so floor stays 0.0 and Basketball owns the 0.73 COR!
	floor_phys.bounce = 0.0
	floor_phys.friction = 0.82
	floor_body.physics_material_override = floor_phys

	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(34.0, 0.4, 30.0)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0.0, -0.2, 0.0)
	floor_body.add_child(floor_col)
	add_child(floor_body)

	# Classic Pinoy Barangay painted blue concrete half-court slab
	var court_mat := StandardMaterial3D.new()
	court_mat.albedo_color = Color(0.13, 0.30, 0.56)
	court_mat.roughness = 0.52
	court_mat.clearcoat_enabled = true
	court_mat.clearcoat = 0.22
	court_mat.clearcoat_roughness = 0.38

	var court_w: float = court_data.court_half_width * 2.0
	var court_l: float = court_data.halfcourt_z - court_data.baseline_z
	var court_center_z: float = (court_data.baseline_z + court_data.halfcourt_z) * 0.5
	add_child(_make_box(Vector3(court_w, 0.02, court_l), Vector3(0.0, -0.008, court_center_z), court_mat))

	# Painted Barangay red key / paint area
	var key_mat := StandardMaterial3D.new()
	key_mat.albedo_color = Color(0.68, 0.15, 0.16)
	key_mat.roughness = 0.50
	key_mat.clearcoat_enabled = true
	key_mat.clearcoat = 0.25

	var key_len: float = court_data.free_throw_z - court_data.baseline_z
	var key_cz: float = (court_data.baseline_z + court_data.free_throw_z) * 0.5
	add_child(_make_box(Vector3(court_data.key_half_width * 2.0, 0.012, key_len), Vector3(0.0, -0.001, key_cz), key_mat))

	# Gold center semi-circle accent at half-court (Pinoy flag palette: blue/red/gold!)
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.92, 0.72, 0.16)
	gold_mat.roughness = 0.48
	var center_disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 1.80
	disc_mesh.bottom_radius = 1.80
	disc_mesh.height = 0.012
	disc_mesh.radial_segments = 36
	center_disc.mesh = disc_mesh
	center_disc.material_override = gold_mat
	center_disc.position = Vector3(0.0, -0.001, court_data.halfcourt_z)
	add_child(center_disc)


func _build_court_lines() -> void:
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.96, 0.96, 0.95)
	line_mat.roughness = 0.45

	var y: float = 0.008
	var lw: float = 0.065
	var hw: float = court_data.court_half_width
	var bz: float = court_data.baseline_z
	var hz: float = court_data.halfcourt_z
	var kw: float = court_data.key_half_width
	var ftz: float = court_data.free_throw_z
	var rim_z: float = court_data.rim_position.z

	# Outer boundary lines (baseline, half-court line, left/right sidelines)
	add_child(_make_box(Vector3(hw * 2.0 + lw, 0.006, lw), Vector3(0.0, y, bz), line_mat))
	add_child(_make_box(Vector3(hw * 2.0 + lw, 0.006, lw), Vector3(0.0, y, hz), line_mat))
	add_child(_make_box(Vector3(lw, 0.006, hz - bz), Vector3(-hw, y, (bz + hz) * 0.5), line_mat))
	add_child(_make_box(Vector3(lw, 0.006, hz - bz), Vector3(hw, y, (bz + hz) * 0.5), line_mat))

	# Paint / Key lines & Free-Throw line
	add_child(_make_box(Vector3(kw * 2.0 + lw, 0.006, lw), Vector3(0.0, y, ftz), line_mat))
	add_child(_make_box(Vector3(lw, 0.006, ftz - bz), Vector3(-kw, y, (bz + ftz) * 0.5), line_mat))
	add_child(_make_box(Vector3(lw, 0.006, ftz - bz), Vector3(kw, y, (bz + ftz) * 0.5), line_mat))

	# Free-throw circle (radius 1.80m)
	_build_arc_line(Vector3(0.0, y, ftz), 1.80, 0.0, TAU, 36, lw, line_mat)

	# Restricted area arc (radius 1.25m under rim)
	_build_arc_line(Vector3(0.0, y, rim_z), 1.25, 0.0, PI, 20, lw, line_mat)

	# FIBA / Pinoy 3-point arc (6.75m radius) + straight corner lines at X = ±6.60m
	var cx: float = court_data.corner_three_x
	var r3: float = court_data.three_point_radius
	var join_dz: float = sqrt(maxf(r3 * r3 - cx * cx, 0.01))
	var join_angle: float = atan2(join_dz, cx) # Angle from +X axis toward +Z

	# Corner 3 straight segments from baseline to arc join
	var corner_len: float = (rim_z + join_dz) - bz
	var corner_cz: float = (bz + rim_z + join_dz) * 0.5
	add_child(_make_box(Vector3(lw, 0.006, corner_len), Vector3(-cx, y, corner_cz), line_mat))
	add_child(_make_box(Vector3(lw, 0.006, corner_len), Vector3(cx, y, corner_cz), line_mat))

	# Main 3-point arc connecting left & right corner lines
	_build_arc_line(Vector3(0.0, y, rim_z), r3, join_angle, PI - join_angle, 44, lw, line_mat)

	# Half-court center circle outline
	_build_arc_line(Vector3(0.0, y, hz), 1.80, PI, TAU, 24, lw, line_mat)


func _build_arc_line(
	center: Vector3,
	radius: float,
	start_angle: float,
	end_angle: float,
	segments: int,
	line_width: float,
	mat: Material
) -> void:
	for i: int in range(segments):
		var t0: float = lerpf(start_angle, end_angle, float(i) / float(segments))
		var t1: float = lerpf(start_angle, end_angle, float(i + 1) / float(segments))
		var p0 := Vector3(center.x + cos(t0) * radius, center.y, center.z + sin(t0) * radius)
		var p1 := Vector3(center.x + cos(t1) * radius, center.y, center.z + sin(t1) * radius)
		var mid: Vector3 = (p0 + p1) * 0.5
		var seg_vec: Vector3 = p1 - p0
		var seg_len: float = seg_vec.length() + line_width * 0.35

		var seg := _make_box(Vector3(seg_len, 0.006, line_width), mid, mat)
		seg.rotation.y = -atan2(seg_vec.z, seg_vec.x)
		add_child(seg)


func _build_barangay_covered_structure() -> void:
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.14, 0.25, 0.42)
	steel_mat.metallic = 0.55
	steel_mat.roughness = 0.45

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.11, 0.39, 0.28)
	roof_mat.metallic = 0.35
	roof_mat.roughness = 0.55

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.76, 0.74, 0.69)
	wall_mat.roughness = 0.88

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.92, 0.72, 0.16)
	accent_mat.roughness = 0.45

	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color(0.45, 0.27, 0.14)
	bench_mat.roughness = 0.72

	# Covered court steel pillars along left & right sidelines (outside court bounds!)
	var pillar_x: float = 9.4
	for side: float in [-1.0, 1.0]:
		for z_pos: float in [-7.6, -2.5, 2.5, 7.6]:
			add_child(_make_box(Vector3(0.32, 7.2, 0.32), Vector3(side * pillar_x, 3.6, z_pos), steel_mat))

		# Longitudinal roof beam
		add_child(_make_box(Vector3(0.28, 0.35, 16.5), Vector3(side * pillar_x, 7.1, 0.0), steel_mat))

	# Overhead cross trusses + sloped Pinoy covered-court galvanized roof (high enough to never block high-arc 3s!)
	for z_pos: float in [-7.6, -2.5, 2.5, 7.6]:
		add_child(_make_box(Vector3(pillar_x * 2.0 + 0.4, 0.24, 0.24), Vector3(0.0, 7.25, z_pos), steel_mat))

	var roof_left := _make_box(Vector3(10.5, 0.14, 17.5), Vector3(-4.9, 8.15, 0.0), roof_mat)
	roof_left.rotation_degrees.z = 11.0
	add_child(roof_left)

	var roof_right := _make_box(Vector3(10.5, 0.14, 17.5), Vector3(4.9, 8.15, 0.0), roof_mat)
	roof_right.rotation_degrees.z = -11.0
	add_child(roof_right)

	# Low painted Barangay concrete perimeter walls behind baseline & sidelines (with solid colliders)
	var walls: Array[Dictionary] = [
		{"size": Vector3(20.0, 1.45, 0.35), "pos": Vector3(0.0, 0.725, -8.8)},
		{"size": Vector3(0.35, 1.25, 18.0), "pos": Vector3(-9.75, 0.625, 0.0)},
		{"size": Vector3(0.35, 1.25, 18.0), "pos": Vector3(9.75, 0.625, 0.0)},
		{"size": Vector3(20.0, 0.90, 0.35), "pos": Vector3(0.0, 0.45, 9.2)},
	]
	for w: Dictionary in walls:
		var wall_size: Vector3 = w["size"]
		var wall_pos: Vector3 = w["pos"]
		add_child(_make_box(wall_size, wall_pos, wall_mat))

		var wall_body := StaticBody3D.new()
		wall_body.collision_layer = 1
		wall_body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(wall_size.x, maxf(wall_size.y, 4.0), wall_size.z)
		col.shape = shape
		col.position = Vector3(wall_pos.x, 2.0, wall_pos.z)
		wall_body.add_child(col)
		add_child(wall_body)

	# Gold Barangay court banner mounted high above the backboard (unobstructed!)
	add_child(_make_box(Vector3(7.4, 0.78, 0.08), Vector3(0.0, 4.65, -8.58), accent_mat))
	var sign_label := Label3D.new()
	sign_label.text = "MBBL4K  •  BARANGAY COURT"
	sign_label.font_size = 96
	sign_label.pixel_size = 0.0042
	sign_label.modulate = Color(0.09, 0.14, 0.26)
	sign_label.outline_size = 6
	sign_label.outline_modulate = Color(1.0, 0.96, 0.85)
	sign_label.position = Vector3(0.0, 4.66, -8.52)
	add_child(sign_label)

	# Wooden team benches along left & right sidelines
	for side: float in [-1.0, 1.0]:
		add_child(_make_box(Vector3(0.55, 0.45, 4.2), Vector3(side * 8.65, 0.225, 0.4), bench_mat))


func _build_hoop() -> void:
	hoop = BasketballHoop.new()
	hoop.name = "BasketballHoop"
	hoop.position = Vector3(court_data.rim_position.x, 0.0, court_data.rim_position.z)
	add_child(hoop)


func _make_box(box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	return inst

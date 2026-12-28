class_name BarangayCourt
extends Node3D
## Mod-driven Pinoy Barangay Covered Half-Court.
## Preserves exact regulation Jolt Physics court floor & 3.05m hoop alignment while allowing
## hot-swapping custom court mods (colors, lighting presets, PNG/JPG textures, full custom
## Blender .glb court models, and positioned 3D .glb props) at runtime!

signal court_mod_applied(entry: CourtModLoader.CourtModEntry)

@export var court_data: CourtData

var hoop: BasketballHoop
var active_mod: CourtModLoader.CourtModEntry

var _visual_container: Node3D
var _env_container: Node3D
var _floor_body: StaticBody3D


func _ready() -> void:
	if court_data == null:
		court_data = load("res://data/packs/barangay_court.tres") as CourtData

	_env_container = Node3D.new()
	_env_container.name = "EnvironmentContainer"
	add_child(_env_container)

	_visual_container = Node3D.new()
	_visual_container.name = "CourtVisualsContainer"
	add_child(_visual_container)

	_build_persistent_floor_collider()
	_build_hoop()

	# Load default built-in Barangay 4K court initially.
	var default_entry := CourtModLoader.CourtModEntry.new()
	default_entry.id = CourtModLoader.BUILTIN_ID
	default_entry.name = "Barangay 4K Covered Court (Default)"
	default_entry.author = "MBBL4K"
	default_entry.is_builtin = true
	default_entry.manifest = CourtModLoader.get_default_manifest()
	apply_court_mod(default_entry)


func get_rim_position() -> Vector3:
	if hoop != null:
		return hoop.get_rim_world_position()
	return court_data.rim_position


func apply_court_mod(entry: CourtModLoader.CourtModEntry) -> void:
	if entry == null:
		return
	active_mod = entry
	var m: Dictionary = entry.manifest

	# Clear previous swappable visuals & environment cleanly.
	for child: Node in _visual_container.get_children():
		child.queue_free()
	for child: Node in _env_container.get_children():
		child.queue_free()

	var colors: Dictionary = m.get("colors", {})
	var textures: Dictionary = m.get("textures", {})

	_setup_environment(str(m.get("lighting_preset", "golden_hour")))

	# Hoop stanchion style ("standard" | "portable_metal_truss") & optional backboard decal texture
	var bb_tex: Texture2D = CourtModLoader.load_mod_texture(entry, str(textures.get("backboard", "")))
	if hoop != null:
		hoop.set_hoop_style(str(m.get("hoop_style", "standard")))
		hoop.set_backboard_logo_texture(bb_tex)

	# Build procedural court slab (always present as clean fallback or textured surface)
	var floor_tex: Texture2D = CourtModLoader.load_mod_texture(entry, str(textures.get("floor", "")))
	var key_tex: Texture2D = CourtModLoader.load_mod_texture(entry, str(textures.get("key", "")))
	var apron_tex: Texture2D = CourtModLoader.load_mod_texture(entry, str(textures.get("apron", "")))
	var banner_tex: Texture2D = CourtModLoader.load_mod_texture(entry, str(textures.get("banner", "")))

	var custom_glb_path: String = str(m.get("custom_court_glb", "")).strip_edges()
	var has_custom_court_glb: bool = not custom_glb_path.is_empty()
	var show_key_overlay: bool = bool(m.get("show_key_overlay", true))

	_build_ground_and_court(colors, floor_tex, key_tex, apron_tex, has_custom_court_glb, show_key_overlay)

	if bool(m.get("show_court_lines", true)):
		_build_court_lines(colors)

	_build_barangay_structure(
		colors,
		banner_tex,
		str(m.get("banner_text", "MBBL4K  •  BARANGAY COURT")),
		bool(m.get("show_roof", true)),
		bool(m.get("show_walls", true)),
		bool(m.get("show_benches", true)),
		bool(m.get("show_banner", true))
	)

	# Optional full custom 3D court / arena .glb from Blender!
	if has_custom_court_glb:
		var court_glb: Node3D = CourtModLoader.load_mod_glb(entry, custom_glb_path)
		if court_glb != null:
			court_glb.name = "CustomCourtGLB"
			court_glb.position = _arr_to_vec3(m.get("custom_court_offset", [0.0, 0.0, 0.0]), Vector3.ZERO)
			court_glb.scale = _arr_to_vec3(m.get("custom_court_scale", [1.0, 1.0, 1.0]), Vector3.ONE)
			_visual_container.add_child(court_glb)

	# Optional custom 3D props (.glb assets placed anywhere around the court!)
	var props_raw: Variant = m.get("props", [])
	if props_raw is Array:
		for prop_item: Variant in props_raw:
			if prop_item is Dictionary:
				_spawn_custom_prop(entry, prop_item as Dictionary)

	court_mod_applied.emit(entry)


func _build_persistent_floor_collider() -> void:
	# Permanent Jolt Physics court floor collider (Layer 1: CourtFloor)
	_floor_body = StaticBody3D.new()
	_floor_body.name = "CourtFloorBody"
	_floor_body.collision_layer = 1
	_floor_body.collision_mask = 0
	var floor_phys := PhysicsMaterial.new()
	# Godot combines bounce additively (ball + floor), so floor stays 0.0 and Basketball owns the 0.73 COR!
	floor_phys.bounce = 0.0
	floor_phys.friction = 0.82
	_floor_body.physics_material_override = floor_phys

	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(34.0, 0.4, 30.0)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0.0, -0.2, 0.0)
	_floor_body.add_child(floor_col)
	add_child(_floor_body)


func _build_hoop() -> void:
	hoop = BasketballHoop.new()
	hoop.name = "BasketballHoop"
	hoop.position = Vector3(court_data.rim_position.x, 0.0, court_data.rim_position.z)
	add_child(hoop)


func _setup_environment(preset: String) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	sun.name = "PrimarySun"
	sun.shadow_enabled = true
	sun.shadow_blur = 1.35

	var lamp_color := Color(1.0, 0.95, 0.85)
	var lamp_energy: float = 1.35

	match preset:
		"noon_sun":
			sky_mat.sky_top_color = Color(0.14, 0.48, 0.92)
			sky_mat.sky_horizon_color = Color(0.68, 0.84, 0.98)
			sky_mat.ground_bottom_color = Color(0.24, 0.24, 0.23)
			sky_mat.ground_horizon_color = Color(0.56, 0.58, 0.56)
			env.ambient_light_energy = 0.82
			sun.light_color = Color(1.0, 0.98, 0.93)
			sun.light_energy = 1.95
			sun.rotation_degrees = Vector3(-64.0, -25.0, 0.0)
			lamp_energy = 0.35
		"night_streetball":
			sky_mat.sky_top_color = Color(0.02, 0.03, 0.08)
			sky_mat.sky_horizon_color = Color(0.08, 0.11, 0.22)
			sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.04)
			sky_mat.ground_horizon_color = Color(0.07, 0.08, 0.14)
			env.ambient_light_energy = 0.36
			sun.light_color = Color(0.58, 0.72, 1.0)
			sun.light_energy = 0.52
			sun.rotation_degrees = Vector3(-52.0, -30.0, 0.0)
			lamp_color = Color(1.0, 0.90, 0.70)
			lamp_energy = 3.2
		"indoor_arena":
			sky_mat.sky_top_color = Color(0.05, 0.06, 0.10)
			sky_mat.sky_horizon_color = Color(0.10, 0.12, 0.18)
			sky_mat.ground_bottom_color = Color(0.05, 0.05, 0.06)
			sky_mat.ground_horizon_color = Color(0.10, 0.11, 0.14)
			env.ambient_light_energy = 0.55
			sun.light_color = Color(0.96, 0.98, 1.0)
			sun.light_energy = 1.25
			sun.rotation_degrees = Vector3(-75.0, -15.0, 0.0)
			lamp_color = Color(0.95, 0.97, 1.0)
			lamp_energy = 2.8
		_:
			# golden_hour (Default Pinoy Barangay Sunset!)
			sky_mat.sky_top_color = Color(0.18, 0.44, 0.78)
			sky_mat.sky_horizon_color = Color(0.95, 0.70, 0.46)
			sky_mat.ground_bottom_color = Color(0.20, 0.19, 0.18)
			sky_mat.ground_horizon_color = Color(0.55, 0.48, 0.42)
			env.ambient_light_energy = 0.65
			sun.light_color = Color(1.0, 0.91, 0.78)
			sun.light_energy = 1.65
			sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
			lamp_color = Color(1.0, 0.95, 0.85)
			lamp_energy = 1.35

	sky_mat.sun_angle_max = 28.0
	var sky := Sky.new()
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.28
	env.glow_bloom = 0.14

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	_env_container.add_child(world_env)
	_env_container.add_child(sun)

	for x_pos: float in [-4.5, 4.5]:
		for z_pos: float in [-4.0, 2.5]:
			var lamp := OmniLight3D.new()
			lamp.light_color = lamp_color
			lamp.light_energy = lamp_energy
			lamp.omni_range = 18.0
			lamp.shadow_enabled = false
			lamp.position = Vector3(x_pos, 6.2, z_pos)
			_env_container.add_child(lamp)


func _build_ground_and_court(
	colors: Dictionary,
	floor_tex: Texture2D,
	key_tex: Texture2D,
	apron_tex: Texture2D,
	hide_procedural_slab: bool,
	show_key_overlay: bool = true
) -> void:
	if hide_procedural_slab:
		return

	# Outer concrete apron
	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_color = Color.WHITE if apron_tex != null else _hex(colors, "apron", "#5c5e63")
	if apron_tex != null:
		apron_mat.albedo_texture = apron_tex
		apron_mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	apron_mat.roughness = 0.88
	_visual_container.add_child(_make_box(Vector3(34.0, 0.2, 30.0), Vector3(0.0, -0.11, 0.0), apron_mat))

	# Main painted court slab (supports custom modder PNG/JPG floor texture!)
	var court_mat := StandardMaterial3D.new()
	court_mat.albedo_color = Color.WHITE if floor_tex != null else _hex(colors, "floor", "#214d8f")
	if floor_tex != null:
		court_mat.albedo_texture = floor_tex
	court_mat.roughness = 0.44
	court_mat.clearcoat_enabled = true
	court_mat.clearcoat = 0.28
	court_mat.clearcoat_roughness = 0.34

	var court_w: float = court_data.court_half_width * 2.0
	var court_l: float = court_data.halfcourt_z - court_data.baseline_z
	var court_center_z: float = (court_data.baseline_z + court_data.halfcourt_z) * 0.5
	_visual_container.add_child(_make_plane_slab(Vector2(court_w, court_l), Vector3(0.0, 0.001, court_center_z), court_mat))

	# Paint / Key surface (skipped when full painted floor_tex disables overlay)
	if show_key_overlay or key_tex != null:
		var key_mat := StandardMaterial3D.new()
		key_mat.albedo_color = Color.WHITE if key_tex != null else _hex(colors, "key", "#ad2629")
		if key_tex != null:
			key_mat.albedo_texture = key_tex
		key_mat.roughness = 0.42
		key_mat.clearcoat_enabled = true
		key_mat.clearcoat = 0.30

		var key_len: float = court_data.free_throw_z - court_data.baseline_z
		var key_cz: float = (court_data.baseline_z + court_data.free_throw_z) * 0.5
		_visual_container.add_child(_make_plane_slab(Vector2(court_data.key_half_width * 2.0, key_len), Vector3(0.0, 0.004, key_cz), key_mat))

	# Center accent semi-circle at half-court (skipped when custom floor handles center logo)
	if show_key_overlay:
		var gold_mat := StandardMaterial3D.new()
		gold_mat.albedo_color = _hex(colors, "banner_bg", "#ebb829")
		gold_mat.roughness = 0.46
		var center_disc := MeshInstance3D.new()
		var disc_mesh := CylinderMesh.new()
		disc_mesh.top_radius = 1.80
		disc_mesh.bottom_radius = 1.80
		disc_mesh.height = 0.008
		disc_mesh.radial_segments = 36
		center_disc.mesh = disc_mesh
		center_disc.material_override = gold_mat
		center_disc.position = Vector3(0.0, 0.001, court_data.halfcourt_z)
		_visual_container.add_child(center_disc)


func _build_court_lines(colors: Dictionary) -> void:
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = _hex(colors, "lines", "#f5f5f2")
	line_mat.roughness = 0.45

	var y: float = 0.009
	var lw: float = 0.065
	var hw: float = court_data.court_half_width
	var bz: float = court_data.baseline_z
	var hz: float = court_data.halfcourt_z
	var kw: float = court_data.key_half_width
	var ftz: float = court_data.free_throw_z
	var rim_z: float = court_data.rim_position.z

	_visual_container.add_child(_make_box(Vector3(hw * 2.0 + lw, 0.005, lw), Vector3(0.0, y, bz), line_mat))
	_visual_container.add_child(_make_box(Vector3(hw * 2.0 + lw, 0.005, lw), Vector3(0.0, y, hz), line_mat))
	_visual_container.add_child(_make_box(Vector3(lw, 0.005, hz - bz), Vector3(-hw, y, (bz + hz) * 0.5), line_mat))
	_visual_container.add_child(_make_box(Vector3(lw, 0.005, hz - bz), Vector3(hw, y, (bz + hz) * 0.5), line_mat))

	_visual_container.add_child(_make_box(Vector3(kw * 2.0 + lw, 0.005, lw), Vector3(0.0, y, ftz), line_mat))
	_visual_container.add_child(_make_box(Vector3(lw, 0.005, ftz - bz), Vector3(-kw, y, (bz + ftz) * 0.5), line_mat))
	_visual_container.add_child(_make_box(Vector3(lw, 0.005, ftz - bz), Vector3(kw, y, (bz + ftz) * 0.5), line_mat))

	_build_arc_line(Vector3(0.0, y, ftz), 1.80, 0.0, TAU, 36, lw, line_mat)
	_build_arc_line(Vector3(0.0, y, rim_z), 1.25, 0.0, PI, 20, lw, line_mat)

	var cx: float = court_data.corner_three_x
	var r3: float = court_data.three_point_radius
	var join_dz: float = sqrt(maxf(r3 * r3 - cx * cx, 0.01))
	var join_angle: float = atan2(join_dz, cx)

	var corner_len: float = (rim_z + join_dz) - bz
	var corner_cz: float = (bz + rim_z + join_dz) * 0.5
	_visual_container.add_child(_make_box(Vector3(lw, 0.005, corner_len), Vector3(-cx, y, corner_cz), line_mat))
	_visual_container.add_child(_make_box(Vector3(lw, 0.005, corner_len), Vector3(cx, y, corner_cz), line_mat))

	_build_arc_line(Vector3(0.0, y, rim_z), r3, join_angle, PI - join_angle, 44, lw, line_mat)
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

		var seg := _make_box(Vector3(seg_len, 0.005, line_width), mid, mat)
		seg.rotation.y = -atan2(seg_vec.z, seg_vec.x)
		_visual_container.add_child(seg)


func _build_barangay_structure(
	colors: Dictionary,
	banner_tex: Texture2D,
	banner_text: String,
	show_roof: bool,
	show_walls: bool,
	show_benches: bool,
	show_banner: bool
) -> void:
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = _hex(colors, "steel", "#24406b")
	steel_mat.metallic = 0.55
	steel_mat.roughness = 0.45

	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = _hex(colors, "roof", "#1c6347")
	roof_mat.metallic = 0.35
	roof_mat.roughness = 0.55

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = _hex(colors, "walls", "#c2bdb0")
	wall_mat.roughness = 0.88

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = _hex(colors, "banner_bg", "#ebb829")
	accent_mat.roughness = 0.45

	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color(0.45, 0.27, 0.14)
	bench_mat.roughness = 0.72

	var pillar_x: float = 9.4
	if show_roof:
		for side: float in [-1.0, 1.0]:
			for z_pos: float in [-7.6, -2.5, 2.5, 7.6]:
				_visual_container.add_child(_make_box(Vector3(0.32, 7.2, 0.32), Vector3(side * pillar_x, 3.6, z_pos), steel_mat))
			_visual_container.add_child(_make_box(Vector3(0.28, 0.35, 16.5), Vector3(side * pillar_x, 7.1, 0.0), steel_mat))

		for z_pos: float in [-7.6, -2.5, 2.5, 7.6]:
			_visual_container.add_child(_make_box(Vector3(pillar_x * 2.0 + 0.4, 0.24, 0.24), Vector3(0.0, 7.25, z_pos), steel_mat))

		var roof_left := _make_box(Vector3(10.5, 0.14, 17.5), Vector3(-4.9, 8.15, 0.0), roof_mat)
		roof_left.rotation_degrees.z = 11.0
		_visual_container.add_child(roof_left)

		var roof_right := _make_box(Vector3(10.5, 0.14, 17.5), Vector3(4.9, 8.15, 0.0), roof_mat)
		roof_right.rotation_degrees.z = -11.0
		_visual_container.add_child(roof_right)

	# Invisible boundary walls ALWAYS keep player & ball on court; visual walls toggle via show_walls.
	var walls: Array[Dictionary] = [
		{"size": Vector3(20.0, 1.45, 0.35), "pos": Vector3(0.0, 0.725, -8.8)},
		{"size": Vector3(0.35, 1.25, 18.0), "pos": Vector3(-9.75, 0.625, 0.0)},
		{"size": Vector3(0.35, 1.25, 18.0), "pos": Vector3(9.75, 0.625, 0.0)},
		{"size": Vector3(20.0, 0.90, 0.35), "pos": Vector3(0.0, 0.45, 9.2)},
	]
	for w: Dictionary in walls:
		var wall_size: Vector3 = w["size"]
		var wall_pos: Vector3 = w["pos"]
		if show_walls:
			_visual_container.add_child(_make_box(wall_size, wall_pos, wall_mat))

		var wall_body := StaticBody3D.new()
		wall_body.collision_layer = 1
		wall_body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(wall_size.x, maxf(wall_size.y, 4.0), wall_size.z)
		col.shape = shape
		col.position = Vector3(wall_pos.x, 2.0, wall_pos.z)
		wall_body.add_child(col)
		_visual_container.add_child(wall_body)

	# High court banner (supports custom uploaded banner PNG/JPG OR custom text!)
	if show_banner:
		if banner_tex != null:
			var bmat := StandardMaterial3D.new()
			bmat.albedo_texture = banner_tex
			bmat.roughness = 0.42
			var bmesh := MeshInstance3D.new()
			var bquad := QuadMesh.new()
			bquad.size = Vector2(7.6, 1.15)
			bmesh.mesh = bquad
			bmesh.material_override = bmat
			bmesh.position = Vector3(0.0, 4.75, -8.54)
			_visual_container.add_child(bmesh)
		else:
			_visual_container.add_child(_make_box(Vector3(7.6, 0.80, 0.08), Vector3(0.0, 4.65, -8.58), accent_mat))
			var sign_label := Label3D.new()
			sign_label.text = banner_text
			sign_label.font_size = 96
			sign_label.pixel_size = 0.0042
			sign_label.modulate = _hex(colors, "banner_text", "#172442")
			sign_label.outline_size = 6
			sign_label.outline_modulate = Color(1.0, 0.96, 0.85)
			sign_label.position = Vector3(0.0, 4.66, -8.52)
			_visual_container.add_child(sign_label)

	if show_benches:
		for side: float in [-1.0, 1.0]:
			_visual_container.add_child(_make_box(Vector3(0.55, 0.45, 4.2), Vector3(side * 8.65, 0.225, 0.4), bench_mat))


func _spawn_custom_prop(entry: CourtModLoader.CourtModEntry, prop_data: Dictionary) -> void:
	var file_rel: String = str(prop_data.get("file", "")).strip_edges()
	if file_rel.is_empty():
		return
	var node: Node3D = CourtModLoader.load_mod_glb(entry, file_rel)
	if node == null:
		return
	node.name = str(prop_data.get("name", file_rel.get_file().get_basename()))
	node.position = _arr_to_vec3(prop_data.get("position", [0.0, 0.0, 0.0]), Vector3.ZERO)
	node.rotation_degrees = _arr_to_vec3(prop_data.get("rotation_deg", [0.0, 0.0, 0.0]), Vector3.ZERO)
	node.scale = _arr_to_vec3(prop_data.get("scale", [1.0, 1.0, 1.0]), Vector3.ONE)
	_visual_container.add_child(node)


func _make_box(box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	return inst


func _make_plane_slab(plane_size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = plane_size
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	return inst


func _hex(dict: Dictionary, key: String, fallback: String) -> Color:
	var raw: String = str(dict.get(key, fallback))
	return Color.html(raw) if Color.html_is_valid(raw) else Color.html(fallback)


func _arr_to_vec3(raw: Variant, fallback: Vector3) -> Vector3:
	if raw is Array and (raw as Array).size() >= 3:
		var a: Array = raw as Array
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback

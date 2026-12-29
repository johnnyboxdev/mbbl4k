class_name CharacterLibrary
extends RefCounted
## Discovers bundled & modded 3D character models (.glb/.gltf/.tscn) and external
## animations (.tres/.res/.glb/.gltf), and retargets both stickman-app world-space
## animations and arbitrary humanoid .glb clips onto any Godot Skeleton3D cleanly.

const PROCEDURAL_MODEL_ID: String = "__procedural__"
const STICKMAN_SOURCE_SPACE: String = "stickman_world_x_mirrored"
const GLB_MAGIC: int = 0x46546C67 # "glTF"
const GLB_CHUNK_JSON: int = 0x4E4F534A # "JSON"

const LIMB_ALIGN_BONES: Array[String] = [
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"RightUpperLeg",
	"RightLowerLeg",
]


class ModelEntry extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var path: String = ""
	var is_procedural: bool = false
	var is_external_file: bool = false


class AnimEntry extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var source_kind: String = "external" ## "model", "external", or "glb"
	var anim_name: String = ""
	var file_path: String = ""


static func discover_models() -> Array[ModelEntry]:
	var results: Array[ModelEntry] = []
	var seen_ids: Dictionary = {}

	# 1. Check bundled default models first so exported builds keep a clean default order.
	for bundled_path: String in [
		"res://assets/characters/adam.glb",
		"res://assets/characters/mbbl4k_player14.glb",
	]:
		if ResourceLoader.exists(bundled_path):
			var info: Dictionary = _peek_glb_info(bundled_path)
			if bool(info.get("valid", false)) and not bool(info.get("has_meshes", true)):
				continue
			_add_model_entry(results, seen_ids, bundled_path, bundled_path.get_file().get_basename(), bundled_path, false, false)

	# 2. Scan res://assets/characters for any additional models.
	_scan_res_models_dir("res://assets/characters", results, seen_ids)

	# 3. Scan mod character directories (project, exported exe dir, and user://).
	var mod_dirs: Array[String] = _get_character_mod_dirs()
	for mod_dir: String in mod_dirs:
		_scan_external_models_dir(mod_dir, results, seen_ids)

	# 4. Always offer the built-in procedural athletic rig.
	var proc := ModelEntry.new()
	proc.id = PROCEDURAL_MODEL_ID
	proc.display_name = "Procedural Athletic Rig (Built-in)"
	proc.path = ""
	proc.is_procedural = true
	proc.is_external_file = false
	results.append(proc)
	return results


static func instantiate_model(entry: ModelEntry) -> Node3D:
	if entry == null or entry.is_procedural or entry.path.is_empty():
		return null

	if not entry.is_external_file and entry.path.begins_with("res://") and ResourceLoader.exists(entry.path):
		var packed := load(entry.path) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				return inst

	# Fallback / external .glb or .gltf runtime loading via GLTFDocument (matches CourtModLoader).
	var abs_path: String = ProjectSettings.globalize_path(entry.path)
	if not FileAccess.file_exists(abs_path):
		push_warning("CharacterLibrary: Model file not found: %s" % abs_path)
		return null

	var gltf_doc := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var err: Error = gltf_doc.append_from_file(abs_path, gltf_state)
	if err != OK:
		push_warning("CharacterLibrary: Failed to load GLTF '%s' (err %d)" % [abs_path, err])
		return null

	var scene_root: Node = gltf_doc.generate_scene(gltf_state)
	if scene_root is Node3D:
		return scene_root as Node3D

	var wrapper := Node3D.new()
	if scene_root != null:
		wrapper.add_child(scene_root)
	return wrapper


static func discover_external_animations() -> Array[AnimEntry]:
	var results: Array[AnimEntry] = []
	var seen_ids: Dictionary = {}

	# 1. Check bundled stickman Kobe shooting form first.
	var bundled_anim: String = "res://assets/animations/jumpshot_stickman.tres"
	if ResourceLoader.exists(bundled_anim) or FileAccess.file_exists(bundled_anim):
		_add_anim_entry(results, seen_ids, bundled_anim)

	# 2. Scan animation folders for .tres/.res/.glb/.gltf clips.
	_scan_anims_dir("res://assets/animations", results, seen_ids, true, false)
	for mod_dir: String in _get_animation_mod_dirs():
		_scan_anims_dir(mod_dir, results, seen_ids, false, false)

	# 3. Scan character folders for .glb/.gltf animation clips (so stickman.glb & other rigs work directly!).
	_scan_anims_dir("res://assets/characters", results, seen_ids, true, true)
	for char_dir: String in _get_character_mod_dirs():
		_scan_anims_dir(char_dir, results, seen_ids, false, true)

	return results


static func load_and_retarget_animation(
	file_path: String,
	target_skel: Skeleton3D,
	anim_root: Node,
	is_looping_slot: bool
) -> Animation:
	if target_skel == null or anim_root == null or file_path.is_empty():
		return null

	var loaded: Dictionary = _load_raw_animation(file_path)
	var raw_anim: Animation = loaded.get("anim", null) as Animation
	var parsed_as_raw_stickman: bool = bool(loaded.get("raw_stickman", false))
	if raw_anim == null or raw_anim.get_track_count() == 0:
		push_warning("CharacterLibrary: Could not load usable Animation from '%s'" % file_path)
		return null

	var is_stickman_world: bool = parsed_as_raw_stickman \
		or String(raw_anim.get_meta("mbbl4k_source_space", "")) == STICKMAN_SOURCE_SPACE

	var skel_rel_path: String = String(anim_root.get_path_to(target_skel))
	if not is_stickman_world:
		return _remap_native_animation(raw_anim, target_skel, skel_rel_path, is_looping_slot, file_path)

	return _retarget_stickman_animation(raw_anim, target_skel, skel_rel_path, is_looping_slot, file_path)


static func load_and_retarget_glb_clip(
	glb_path: String,
	clip_name: String,
	target_skel: Skeleton3D,
	anim_root: Node,
	is_looping_slot: bool
) -> Animation:
	if target_skel == null or anim_root == null or glb_path.is_empty() or clip_name.is_empty():
		return null

	var gltf_doc := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var err: Error = ERR_FILE_NOT_FOUND

	if glb_path.to_lower().ends_with(".gltf"):
		var abs_path: String = ProjectSettings.globalize_path(glb_path)
		if not FileAccess.file_exists(abs_path):
			push_warning("CharacterLibrary: GLTF clip file not found: %s" % abs_path)
			return null
		err = gltf_doc.append_from_file(abs_path, gltf_state)
	else:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(glb_path)
		if bytes.is_empty():
			var abs_path: String = ProjectSettings.globalize_path(glb_path)
			bytes = FileAccess.get_file_as_bytes(abs_path)
		if bytes.is_empty():
			push_warning("CharacterLibrary: GLB clip file not found or empty: %s" % glb_path)
			return null
		err = gltf_doc.append_from_buffer(bytes, "", gltf_state)

	if err != OK:
		push_warning("CharacterLibrary: Failed to parse GLB/GLTF '%s' (err %d)" % [glb_path, err])
		return null

	var src_inst: Node = gltf_doc.generate_scene(gltf_state)
	if src_inst == null:
		push_warning("CharacterLibrary: GLTFDocument returned null scene for '%s'" % glb_path)
		return null

	var src_skel := _find_node_of_type(src_inst, "Skeleton3D") as Skeleton3D
	var src_anim_player := _find_node_of_type(src_inst, "AnimationPlayer") as AnimationPlayer
	if src_skel == null or src_anim_player == null:
		push_warning("CharacterLibrary: '%s' lacks Skeleton3D or AnimationPlayer" % glb_path)
		src_inst.free()
		return null

	var src_anim: Animation = null
	if src_anim_player.has_animation(clip_name):
		src_anim = src_anim_player.get_animation(clip_name)
	else:
		var suffix: String = "/" + clip_name
		for nm_v: Variant in src_anim_player.get_animation_list():
			var nm: String = str(nm_v)
			if nm == clip_name or nm.ends_with(suffix):
				src_anim = src_anim_player.get_animation(nm)
				break

	if src_anim == null:
		push_warning("CharacterLibrary: Clip '%s' not found in '%s'" % [clip_name, glb_path])
		src_inst.free()
		return null

	var skel_rel_path: String = String(anim_root.get_path_to(target_skel))
	var out_anim: Animation = _retarget_skeleton_animation(
		src_anim,
		src_skel,
		target_skel,
		skel_rel_path,
		is_looping_slot,
		"%s::%s" % [glb_path.get_file(), clip_name]
	)
	src_inst.free()
	return out_anim


static func animation_has_vertical_hip_motion(anim: Animation, skel: Skeleton3D) -> bool:
	if anim == null or skel == null:
		return false
	var motion_scale: float = maxf(skel.motion_scale, 0.001)
	for i: int in range(anim.get_track_count()):
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var bone_name: String = _extract_bone_name(anim.track_get_path(i))
		if bone_name != "Hips":
			continue
		var key_count: int = anim.track_get_key_count(i)
		if key_count < 2:
			continue
		var min_y: float = INF
		var max_y: float = -INF
		for k: int in range(key_count):
			var v: Variant = anim.track_get_key_value(i, k)
			if v is Vector3:
				var pos: Vector3 = v as Vector3
				min_y = minf(min_y, pos.y)
				max_y = maxf(max_y, pos.y)
		if (max_y - min_y) * motion_scale > 0.12:
			return true
	return false


static func _load_raw_animation(file_path: String) -> Dictionary:
	var result: Dictionary = {"anim": null, "raw_stickman": false}
	if file_path.begins_with("res://") or ResourceLoader.exists(file_path):
		var res: Resource = ResourceLoader.load(file_path)
		if res is Animation:
			var anim_res: Animation = res as Animation
			if _animation_has_keys(anim_res):
				result["anim"] = anim_res
				return result

	# Fallback text parser handles both raw stickman-app exports (separate keys/transitions/values)
	# and standard Godot 4 interleaved rotation_3d .tres files dropped outside res://.
	if file_path.to_lower().ends_with(".tres"):
		return _parse_stickman_tres_text(file_path)
	return result


static func _animation_has_keys(anim: Animation) -> bool:
	for i: int in range(anim.get_track_count()):
		if anim.track_get_key_count(i) > 0:
			return true
	return false


static func _remap_native_animation(
	raw_anim: Animation,
	target_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool,
	source_label: String = ""
) -> Animation:
	var out_anim := Animation.new()
	out_anim.length = raw_anim.length
	out_anim.resource_name = raw_anim.resource_name
	out_anim.loop_mode = Animation.LOOP_LINEAR if is_looping_slot else Animation.LOOP_NONE

	var matched_rot_bones: Dictionary = {}
	var copied_pos_hips: bool = false

	for i: int in range(raw_anim.get_track_count()):
		var ttype: Animation.TrackType = raw_anim.track_get_type(i)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var bname: String = _extract_bone_name(raw_anim.track_get_path(i))
		var bone_idx: int = _find_bone_flexible(target_skel, bname)
		if bone_idx < 0:
			continue
		var canonical_bname: String = target_skel.get_bone_name(bone_idx)
		var key_count: int = raw_anim.track_get_key_count(i)
		if key_count <= 0:
			continue

		if ttype == Animation.TYPE_ROTATION_3D:
			if matched_rot_bones.has(bone_idx):
				continue
			var dst_t: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
			out_anim.track_set_path(dst_t, NodePath("%s:%s" % [skel_rel_path, canonical_bname]))
			out_anim.track_set_interpolation_type(dst_t, raw_anim.track_get_interpolation_type(i))
			for k: int in range(key_count):
				var v: Variant = raw_anim.track_get_key_value(i, k)
				if v is Quaternion:
					var q: Quaternion = (v as Quaternion).normalized()
					var kt: float = raw_anim.track_get_key_time(i, k)
					var k_idx: int = out_anim.rotation_track_insert_key(dst_t, kt, q)
					out_anim.track_set_key_transition(dst_t, k_idx, raw_anim.track_get_key_transition(i, k))
			matched_rot_bones[bone_idx] = true
		elif ttype == Animation.TYPE_POSITION_3D and canonical_bname == "Hips" and not copied_pos_hips:
			var dst_p: int = out_anim.add_track(Animation.TYPE_POSITION_3D)
			out_anim.track_set_path(dst_p, NodePath("%s:Hips" % skel_rel_path))
			out_anim.track_set_interpolation_type(dst_p, raw_anim.track_get_interpolation_type(i))
			for k: int in range(key_count):
				var pv: Variant = raw_anim.track_get_key_value(i, k)
				if pv is Vector3:
					var kt: float = raw_anim.track_get_key_time(i, k)
					var k_idx: int = out_anim.position_track_insert_key(dst_p, kt, pv as Vector3)
					out_anim.track_set_key_transition(dst_p, k_idx, raw_anim.track_get_key_transition(i, k))
			copied_pos_hips = true

	# Reset any untracked target skeleton bones to rest rotation so previous animations never leak.
	for idx: int in range(target_skel.get_bone_count()):
		if matched_rot_bones.has(idx):
			continue
		var rest_q: Quaternion = target_skel.get_bone_rest(idx).basis.get_rotation_quaternion().normalized()
		var rest_t: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(rest_t, NodePath("%s:%s" % [skel_rel_path, target_skel.get_bone_name(idx)]))
		out_anim.track_set_interpolation_type(rest_t, Animation.INTERPOLATION_LINEAR)
		out_anim.rotation_track_insert_key(rest_t, 0.0, rest_q)

	print("CharacterLibrary: native_remap '%s' (%d/%d bones matched, hips_pos=%s)" % [
		source_label if not source_label.is_empty() else raw_anim.resource_name,
		matched_rot_bones.size(),
		target_skel.get_bone_count(),
		str(copied_pos_hips),
	])
	return out_anim


static func _retarget_skeleton_animation(
	src_anim: Animation,
	src_skel: Skeleton3D,
	dst_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool,
	source_label: String = ""
) -> Animation:
	var src_count: int = src_skel.get_bone_count()
	var dst_count: int = dst_skel.get_bone_count()
	var src_topo: Array[int] = _get_topological_bone_order(src_skel)
	var dst_topo: Array[int] = _get_topological_bone_order(dst_skel)

	var src_global_rest: Array[Transform3D] = []
	var src_global_rest_q: Array[Quaternion] = []
	var src_rest_local_q: Array[Quaternion] = []
	var src_rest_local_pos: Array[Vector3] = []
	src_global_rest.resize(src_count)
	src_global_rest_q.resize(src_count)
	src_rest_local_q.resize(src_count)
	src_rest_local_pos.resize(src_count)
	for i: int in range(src_count):
		var gr: Transform3D = src_skel.get_bone_global_rest(i)
		var lr: Transform3D = src_skel.get_bone_rest(i)
		src_global_rest[i] = gr
		src_global_rest_q[i] = gr.basis.get_rotation_quaternion().normalized()
		src_rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
		src_rest_local_pos[i] = lr.origin

	var dst_global_rest: Array[Transform3D] = []
	var dst_global_rest_q: Array[Quaternion] = []
	var dst_rest_local_q: Array[Quaternion] = []
	var dst_rest_local_pos: Array[Vector3] = []
	dst_global_rest.resize(dst_count)
	dst_global_rest_q.resize(dst_count)
	dst_rest_local_q.resize(dst_count)
	dst_rest_local_pos.resize(dst_count)
	for i: int in range(dst_count):
		var gr: Transform3D = dst_skel.get_bone_global_rest(i)
		var lr: Transform3D = dst_skel.get_bone_rest(i)
		dst_global_rest[i] = gr
		dst_global_rest_q[i] = gr.basis.get_rotation_quaternion().normalized()
		dst_rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
		dst_rest_local_pos[i] = lr.origin

	var src_rest_dir: Array[Vector3] = _compute_bone_rest_dirs(src_skel, src_global_rest)
	var dst_rest_dir: Array[Vector3] = _compute_bone_rest_dirs(dst_skel, dst_global_rest)

	# Map target bones to source bones flexibly (exact, case-insensitive, or mixamorig: suffix).
	var dst_to_src: Dictionary = {}
	for d_idx: int in range(dst_count):
		var s_idx: int = _find_bone_flexible(src_skel, dst_skel.get_bone_name(d_idx))
		if s_idx >= 0:
			dst_to_src[d_idx] = s_idx

	# Only flip 180° around +Y if both skeletons have unambiguous opposite foot-forward directions.
	var facing_rot: Quaternion = Quaternion.IDENTITY
	var src_fwd_z: float = _measure_foot_forward_z(src_skel, src_global_rest)
	var dst_fwd_z: float = _measure_foot_forward_z(dst_skel, dst_global_rest)
	if absf(src_fwd_z) > 0.25 and absf(dst_fwd_z) > 0.25 and src_fwd_z * dst_fwd_z < 0.0:
		facing_rot = Quaternion(Vector3.UP, PI).normalized()

	var facing_basis := Basis(facing_rot)
	var facing_inv: Quaternion = facing_rot.inverse()
	var align_threshold: float = deg_to_rad(2.0)

	var align_rest: Array[Quaternion] = []
	align_rest.resize(dst_count)
	for d_idx: int in range(dst_count):
		align_rest[d_idx] = Quaternion.IDENTITY
		if not dst_to_src.has(d_idx):
			continue
		var d_name: String = dst_skel.get_bone_name(d_idx)
		if not LIMB_ALIGN_BONES.has(d_name):
			continue
		var s_idx: int = int(dst_to_src[d_idx])
		var src_d: Vector3 = (facing_basis * src_rest_dir[s_idx]).normalized()
		var dst_d: Vector3 = dst_rest_dir[d_idx]
		if src_d.angle_to(dst_d) > align_threshold:
			align_rest[d_idx] = _quat_from_to(dst_d, src_d)

	# Index source animation tracks by source bone index.
	var src_rot_tracks: Dictionary = {}
	var src_pos_tracks: Dictionary = {}
	var times: Array[float] = []
	for i: int in range(src_anim.get_track_count()):
		var ttype: Animation.TrackType = src_anim.track_get_type(i)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var s_idx: int = _find_bone_flexible(src_skel, _extract_bone_name(src_anim.track_get_path(i)))
		if s_idx < 0:
			continue
		if ttype == Animation.TYPE_ROTATION_3D and not src_rot_tracks.has(s_idx):
			src_rot_tracks[s_idx] = i
		elif ttype == Animation.TYPE_POSITION_3D and not src_pos_tracks.has(s_idx):
			src_pos_tracks[s_idx] = i
		else:
			continue
		for k: int in range(src_anim.track_get_key_count(i)):
			var kt: float = src_anim.track_get_key_time(i, k)
			var exists: bool = false
			for existing_t: float in times:
				if absf(existing_t - kt) < 0.0005:
					exists = true
					break
			if not exists:
				times.append(kt)

	if times.is_empty():
		return null
	times.sort()

	var anim_len: float = src_anim.length if src_anim.length > 0.0 else times[times.size() - 1]
	if times.size() > 120 and anim_len > 0.0:
		var uniform_times: Array[float] = []
		var step: float = 1.0 / 30.0
		var t_cur: float = 0.0
		while t_cur < anim_len - 0.0005:
			uniform_times.append(t_cur)
			t_cur += step
		uniform_times.append(anim_len)
		times = uniform_times

	var out_anim := Animation.new()
	out_anim.length = anim_len
	out_anim.resource_name = src_anim.resource_name
	out_anim.loop_mode = Animation.LOOP_LINEAR if is_looping_slot else Animation.LOOP_NONE

	var rot_track_for_dst: Dictionary = {}
	for d_idx: int in dst_topo:
		var t_idx: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(t_idx, NodePath("%s:%s" % [skel_rel_path, dst_skel.get_bone_name(d_idx)]))
		out_anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)
		rot_track_for_dst[d_idx] = t_idx

	var src_hips_idx: int = _find_bone_flexible(src_skel, "Hips")
	var dst_hips_idx: int = _find_bone_flexible(dst_skel, "Hips")
	var dst_hips_pos_track: int = -1
	var height_ratio: float = 1.0
	if dst_hips_idx >= 0 and src_hips_idx >= 0:
		dst_hips_pos_track = out_anim.add_track(Animation.TYPE_POSITION_3D)
		out_anim.track_set_path(dst_hips_pos_track, NodePath("%s:%s" % [skel_rel_path, dst_skel.get_bone_name(dst_hips_idx)]))
		out_anim.track_set_interpolation_type(dst_hips_pos_track, Animation.INTERPOLATION_LINEAR)
		height_ratio = maxf(dst_global_rest[dst_hips_idx].origin.y, 0.1) / maxf(src_global_rest[src_hips_idx].origin.y, 0.1)

	var src_motion_scale: float = maxf(src_skel.motion_scale, 0.001)
	var dst_motion_scale: float = maxf(dst_skel.motion_scale, 0.001)

	for t: float in times:
		var g_src_pose: Array[Quaternion] = []
		var g_src_pos: Array[Vector3] = []
		var delta_world: Array[Quaternion] = []
		g_src_pose.resize(src_count)
		g_src_pos.resize(src_count)
		delta_world.resize(src_count)

		for s_idx: int in src_topo:
			var q_s_local: Quaternion = src_rest_local_q[s_idx]
			if src_rot_tracks.has(s_idx):
				q_s_local = src_anim.rotation_track_interpolate(int(src_rot_tracks[s_idx]), t).normalized()
			var p_s_local: Vector3 = src_rest_local_pos[s_idx]
			if src_pos_tracks.has(s_idx):
				p_s_local = src_anim.position_track_interpolate(int(src_pos_tracks[s_idx]), t) * src_motion_scale

			var sp: int = src_skel.get_bone_parent(s_idx)
			if sp < 0:
				g_src_pose[s_idx] = q_s_local
				g_src_pos[s_idx] = p_s_local
			else:
				g_src_pose[s_idx] = (g_src_pose[sp] * q_s_local).normalized()
				g_src_pos[s_idx] = g_src_pos[sp] + (Basis(g_src_pose[sp]) * p_s_local)

			delta_world[s_idx] = (facing_rot * g_src_pose[s_idx] * src_global_rest_q[s_idx].inverse() * facing_inv).normalized()

		var g_dst_target: Array[Quaternion] = []
		g_dst_target.resize(dst_count)
		for d_idx: int in dst_topo:
			var dp: int = dst_skel.get_bone_parent(d_idx)
			if dst_to_src.has(d_idx):
				var s_idx: int = int(dst_to_src[d_idx])
				g_dst_target[d_idx] = (delta_world[s_idx] * align_rest[d_idx] * dst_global_rest_q[d_idx]).normalized()
			elif dp >= 0:
				g_dst_target[d_idx] = (g_dst_target[dp] * dst_rest_local_q[d_idx]).normalized()
			else:
				g_dst_target[d_idx] = dst_global_rest_q[d_idx]

			var q_dst_local: Quaternion = g_dst_target[d_idx]
			if dp >= 0:
				q_dst_local = (g_dst_target[dp].inverse() * g_dst_target[d_idx]).normalized()
			out_anim.rotation_track_insert_key(int(rot_track_for_dst[d_idx]), t, q_dst_local)

		if dst_hips_pos_track >= 0:
			var delta_m: Vector3 = (facing_basis * (g_src_pos[src_hips_idx] - src_global_rest[src_hips_idx].origin)) * height_ratio
			var dst_hips_meters: Vector3 = dst_rest_local_pos[dst_hips_idx] + delta_m
			out_anim.position_track_insert_key(dst_hips_pos_track, t, dst_hips_meters / dst_motion_scale)

	print("CharacterLibrary: glb_retarget '%s' (%d/%d bones matched, %d keys, facing_flip=%s)" % [
		source_label if not source_label.is_empty() else src_anim.resource_name,
		dst_to_src.size(),
		dst_count,
		times.size(),
		str(facing_rot != Quaternion.IDENTITY),
	])
	return out_anim


static func _retarget_stickman_animation(
	raw_anim: Animation,
	target_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool,
	source_label: String = ""
) -> Animation:
	var bone_tracks: Dictionary = {}
	var times: Array[float] = []

	for i: int in range(raw_anim.get_track_count()):
		if raw_anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var bname: String = _extract_bone_name(raw_anim.track_get_path(i))
		if bname.is_empty():
			continue
		bone_tracks[bname] = i
		for k: int in range(raw_anim.track_get_key_count(i)):
			var kt: float = raw_anim.track_get_key_time(i, k)
			var exists: bool = false
			for existing_t: float in times:
				if absf(existing_t - kt) < 0.0005:
					exists = true
					break
			if not exists:
				times.append(kt)

	if times.is_empty():
		return null
	times.sort()

	var bone_count: int = target_skel.get_bone_count()
	var topo_bones: Array[int] = _get_topological_bone_order(target_skel)

	var global_rest: Array[Transform3D] = []
	var global_rest_q: Array[Quaternion] = []
	var rest_origin_local: Array[Vector3] = []
	global_rest.resize(bone_count)
	global_rest_q.resize(bone_count)
	rest_origin_local.resize(bone_count)

	for idx: int in range(bone_count):
		var gr: Transform3D = target_skel.get_bone_global_rest(idx)
		global_rest[idx] = gr
		global_rest_q[idx] = gr.basis.get_rotation_quaternion().normalized()
		rest_origin_local[idx] = target_skel.get_bone_rest(idx).origin

	var rest_dir: Array[Vector3] = _compute_bone_rest_dirs(target_skel, global_rest)

	var foot_bone_indices: Array[int] = []
	for fname: String in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var f_idx: int = _find_bone_flexible(target_skel, fname)
		if f_idx >= 0:
			foot_bone_indices.append(f_idx)

	var min_rest_foot_y: float = 0.025
	if not foot_bone_indices.is_empty():
		min_rest_foot_y = INF
		for f_idx: int in foot_bone_indices:
			min_rest_foot_y = minf(min_rest_foot_y, global_rest[f_idx].origin.y)

	var out_anim := Animation.new()
	out_anim.length = raw_anim.length
	out_anim.resource_name = raw_anim.resource_name
	out_anim.loop_mode = Animation.LOOP_LINEAR if is_looping_slot else Animation.LOOP_NONE

	var rot_track_for_bone: Dictionary = {}
	for idx: int in topo_bones:
		var bname: String = target_skel.get_bone_name(idx)
		var t_idx: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(t_idx, NodePath("%s:%s" % [skel_rel_path, bname]))
		out_anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)
		rot_track_for_bone[idx] = t_idx

	var hips_idx: int = _find_bone_flexible(target_skel, "Hips")
	var hips_pos_track: int = -1
	if hips_idx >= 0:
		hips_pos_track = out_anim.add_track(Animation.TYPE_POSITION_3D)
		out_anim.track_set_path(hips_pos_track, NodePath("%s:%s" % [skel_rel_path, target_skel.get_bone_name(hips_idx)]))
		out_anim.track_set_interpolation_type(hips_pos_track, Animation.INTERPOLATION_LINEAR)

	var motion_scale: float = maxf(target_skel.motion_scale, 0.001)

	for fi: int in range(times.size()):
		var t: float = times[fi]
		var q_delta: Array[Quaternion] = []
		var g_pose_rot: Array[Quaternion] = []
		var g_pose_pos: Array[Vector3] = []
		q_delta.resize(bone_count)
		g_pose_rot.resize(bone_count)
		g_pose_pos.resize(bone_count)

		for idx: int in topo_bones:
			var bname: String = target_skel.get_bone_name(idx)
			var p_idx: int = target_skel.get_bone_parent(idx)
			var p_delta: Quaternion = q_delta[p_idx] if p_idx >= 0 else Quaternion.IDENTITY

			if bone_tracks.has(bname):
				var q_app: Quaternion = raw_anim.rotation_track_interpolate(int(bone_tracks[bname]), t).normalized()
				var d_app: Vector3 = (Basis(q_app) * Vector3.UP).normalized()
				# Convert stickman space (+X right, +Z forward) to glTF/Godot (+X left, +Z forward).
				var d_char: Vector3 = Vector3(-d_app.x, d_app.y, d_app.z).normalized()
				var carried: Vector3 = (Basis(p_delta) * rest_dir[idx]).normalized()
				q_delta[idx] = (_quat_from_to(carried, d_char) * p_delta).normalized()
			else:
				q_delta[idx] = p_delta

			var g_target: Quaternion = (q_delta[idx] * global_rest_q[idx]).normalized()
			var q_local: Quaternion
			if p_idx < 0:
				q_local = g_target
				g_pose_rot[idx] = g_target
				g_pose_pos[idx] = global_rest[idx].origin
			else:
				var g_parent_pose: Quaternion = (q_delta[p_idx] * global_rest_q[p_idx]).normalized()
				q_local = (g_parent_pose.inverse() * g_target).normalized()
				g_pose_rot[idx] = (g_pose_rot[p_idx] * q_local).normalized()
				g_pose_pos[idx] = g_pose_pos[p_idx] + (Basis(g_pose_rot[p_idx]) * rest_origin_local[idx])

			out_anim.rotation_track_insert_key(int(rot_track_for_bone[idx]), t, q_local)

		if hips_pos_track >= 0:
			var min_posed_foot_y: float = min_rest_foot_y
			if not foot_bone_indices.is_empty():
				min_posed_foot_y = INF
				for f_idx: int in foot_bone_indices:
					min_posed_foot_y = minf(min_posed_foot_y, g_pose_pos[f_idx].y)
			var ground_shift_y: float = min_rest_foot_y - min_posed_foot_y
			var jump_lift: float = 0.0
			if not is_looping_slot and fi > 0 and fi < times.size() - 1 and ground_shift_y > -0.10:
				jump_lift = 0.36
			var hips_rest_origin: Vector3 = rest_origin_local[hips_idx]
			var hips_pos_meters := Vector3(
				hips_rest_origin.x,
				hips_rest_origin.y + ground_shift_y + jump_lift,
				hips_rest_origin.z
			)
			out_anim.position_track_insert_key(hips_pos_track, t, hips_pos_meters / motion_scale)

	print("CharacterLibrary: stickman_world '%s' (%d source tracks -> %d bones, %d keys)" % [
		source_label if not source_label.is_empty() else raw_anim.resource_name,
		bone_tracks.size(),
		bone_count,
		times.size(),
	])
	return out_anim


static func _compute_bone_rest_dirs(skel: Skeleton3D, global_rest: Array[Transform3D]) -> Array[Vector3]:
	var primary_children: Dictionary = {
		"Hips": "Spine",
		"Spine": "Chest",
		"Chest": "UpperChest",
		"UpperChest": "Neck",
		"Neck": "Head",
		"LeftShoulder": "LeftUpperArm",
		"LeftUpperArm": "LeftLowerArm",
		"LeftLowerArm": "LeftHand",
		"LeftHand": "LeftMiddleProximal",
		"RightShoulder": "RightUpperArm",
		"RightUpperArm": "RightLowerArm",
		"RightLowerArm": "RightHand",
		"RightHand": "RightMiddleProximal",
		"LeftUpperLeg": "LeftLowerLeg",
		"LeftLowerLeg": "LeftFoot",
		"LeftFoot": "LeftToes",
		"RightUpperLeg": "RightLowerLeg",
		"RightLowerLeg": "RightFoot",
		"RightFoot": "RightToes",
	}

	var bone_count: int = skel.get_bone_count()
	var rest_dir: Array[Vector3] = []
	rest_dir.resize(bone_count)

	for idx: int in range(bone_count):
		var bname: String = skel.get_bone_name(idx)
		var dir: Vector3 = (global_rest[idx].basis * Vector3.UP).normalized()
		if bname == "Head":
			dir = Vector3.UP
		elif primary_children.has(bname):
			var child_name: String = str(primary_children[bname])
			var c_idx: int = _find_bone_flexible(skel, child_name)
			if c_idx < 0 and bname == "Chest":
				c_idx = _find_bone_flexible(skel, "Neck")
			if c_idx >= 0:
				var diff: Vector3 = global_rest[c_idx].origin - global_rest[idx].origin
				if diff.length_squared() > 0.000001:
					dir = diff.normalized()
			elif bname == "LeftHand" or bname == "RightHand":
				var arm_name: String = "LeftLowerArm" if bname == "LeftHand" else "RightLowerArm"
				var a_idx: int = _find_bone_flexible(skel, arm_name)
				if a_idx >= 0:
					var arm_diff: Vector3 = global_rest[idx].origin - global_rest[a_idx].origin
					if arm_diff.length_squared() > 0.000001:
						dir = arm_diff.normalized()
			elif bname == "LeftFoot" or bname == "RightFoot":
				dir = Vector3(0.0, 0.0, 1.0)
		rest_dir[idx] = dir
	return rest_dir


static func _measure_foot_forward_z(skel: Skeleton3D, global_rest: Array[Transform3D]) -> float:
	var sum_z: float = 0.0
	var count: int = 0
	for pair: Array in [["LeftFoot", "LeftToes"], ["RightFoot", "RightToes"]]:
		var f_idx: int = _find_bone_flexible(skel, str(pair[0]))
		var t_idx: int = _find_bone_flexible(skel, str(pair[1]))
		if f_idx >= 0 and t_idx >= 0:
			var diff: Vector3 = global_rest[t_idx].origin - global_rest[f_idx].origin
			diff.y = 0.0
			if diff.length_squared() > 0.0001:
				sum_z += diff.normalized().z
				count += 1
	return (sum_z / float(count)) if count > 0 else 0.0


static func _find_bone_flexible(skel: Skeleton3D, bone_name: String) -> int:
	if skel == null or bone_name.is_empty():
		return -1
	var idx: int = skel.find_bone(bone_name)
	if idx >= 0:
		return idx
	var target_low: String = bone_name.to_lower()
	for i: int in range(skel.get_bone_count()):
		var cur_low: String = skel.get_bone_name(i).to_lower()
		if cur_low == target_low or cur_low.ends_with(":" + target_low):
			return i
	return -1


static func _find_node_of_type(root: Node, type_name: String) -> Node:
	if root.is_class(type_name):
		return root
	for c: Node in root.get_children():
		var r: Node = _find_node_of_type(c, type_name)
		if r != null:
			return r
	return null


static func _get_topological_bone_order(skel: Skeleton3D) -> Array[int]:
	var count: int = skel.get_bone_count()
	var order: Array[int] = []
	var queue: Array[int] = []
	var children_map: Array = []
	children_map.resize(count)
	for i: int in range(count):
		children_map[i] = []

	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		if p < 0:
			queue.append(i)
		else:
			(children_map[p] as Array).append(i)

	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		order.append(cur)
		for child_v: Variant in (children_map[cur] as Array):
			queue.append(int(child_v))
	return order


static func _quat_from_to(from_v: Vector3, to_v: Vector3) -> Quaternion:
	var u: Vector3 = from_v.normalized()
	var v: Vector3 = to_v.normalized()
	var d: float = clampf(u.dot(v), -1.0, 1.0)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.99999:
		var axis: Vector3 = Vector3.RIGHT.cross(u)
		if axis.length_squared() < 0.000001:
			axis = Vector3.BACK.cross(u)
		axis = axis.normalized()
		return Quaternion(axis.x, axis.y, axis.z, 0.0).normalized()
	var c: Vector3 = u.cross(v)
	return Quaternion(c.x, c.y, c.z, 1.0 + d).normalized()


static func _peek_glb_info(path: String) -> Dictionary:
	var empty_anims: Array[String] = []
	var fail: Dictionary = {"valid": false, "has_meshes": false, "animations": empty_anims}
	var lower: String = path.to_lower()
	var parsed: Variant = null

	if lower.ends_with(".gltf"):
		var raw_text: String = FileAccess.get_file_as_string(path)
		if raw_text.is_empty():
			raw_text = FileAccess.get_file_as_string(ProjectSettings.globalize_path(path))
		if raw_text.is_empty():
			return fail
		parsed = JSON.parse_string(raw_text)
	else:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			bytes = FileAccess.get_file_as_bytes(ProjectSettings.globalize_path(path))
		if bytes.size() < 20:
			return fail
		if bytes.decode_u32(0) != GLB_MAGIC or bytes.decode_u32(16) != GLB_CHUNK_JSON:
			return fail
		var json_len: int = int(bytes.decode_u32(12))
		if json_len <= 0 or 20 + json_len > bytes.size():
			return fail
		var json_str: String = bytes.slice(20, 20 + json_len).get_string_from_utf8()
		parsed = JSON.parse_string(json_str)

	if not (parsed is Dictionary):
		return fail
	var gltf_dict: Dictionary = parsed as Dictionary
	var has_meshes: bool = false
	if gltf_dict.has("meshes") and gltf_dict["meshes"] is Array:
		has_meshes = not (gltf_dict["meshes"] as Array).is_empty()

	var anim_names: Array[String] = []
	if gltf_dict.has("animations") and gltf_dict["animations"] is Array:
		for anim_v: Variant in (gltf_dict["animations"] as Array):
			if anim_v is Dictionary:
				var nm: String = str((anim_v as Dictionary).get("name", "")).strip_edges()
				if not nm.is_empty() and nm != "RESET" and not anim_names.has(nm):
					anim_names.append(nm)

	return {
		"valid": true,
		"has_meshes": has_meshes,
		"animations": anim_names,
	}


static func _parse_stickman_tres_text(file_path: String) -> Dictionary:
	var out: Dictionary = {"anim": null, "raw_stickman": false}
	var abs_path: String = ProjectSettings.globalize_path(file_path)
	if not FileAccess.file_exists(abs_path):
		return out
	var text: String = FileAccess.get_file_as_string(abs_path)
	if text.is_empty():
		return out

	var anim := Animation.new()
	var rx_name := RegEx.new()
	rx_name.compile('resource_name\\s*=\\s*"([^"]+)"')
	var m_name: RegExMatch = rx_name.search(text)
	if m_name != null:
		anim.resource_name = m_name.get_string(1)

	var rx_len := RegEx.new()
	rx_len.compile('length\\s*=\\s*([0-9.eE+-]+)')
	var m_len: RegExMatch = rx_len.search(text)
	if m_len != null:
		anim.length = float(m_len.get_string(1))

	var rx_meta := RegEx.new()
	rx_meta.compile('metadata/mbbl4k_source_space\\s*=\\s*"([^"]+)"')
	var m_meta: RegExMatch = rx_meta.search(text)
	if m_meta != null:
		anim.set_meta("mbbl4k_source_space", m_meta.get_string(1))

	# Split track definitions by index using regex matches.
	var track_type_rx := RegEx.new()
	track_type_rx.compile('(?m)^tracks/(\\d+)/type\\s*=\\s*"([^"]+)"')
	var type_matches: Array[RegExMatch] = track_type_rx.search_all(text)
	if type_matches.is_empty():
		return out

	var rx_path := RegEx.new()
	rx_path.compile('tracks/\\d+/path\\s*=\\s*NodePath\\("([^"]+)"\\)')
	var rx_keys := RegEx.new()
	rx_keys.compile('tracks/\\d+/keys\\s*=\\s*PackedFloat32Array\\(([^)]*)\\)')
	var rx_vals := RegEx.new()
	rx_vals.compile('tracks/\\d+/values\\s*=\\s*\\[(.*)\\]')
	var rx_quat := RegEx.new()
	rx_quat.compile('Quaternion\\(([^)]+)\\)')

	var saw_raw_values: bool = false
	for mi: int in range(type_matches.size()):
		var cur_match: RegExMatch = type_matches[mi]
		var ttype: String = cur_match.get_string(2)
		if ttype != "rotation_3d":
			continue
		var start_pos: int = cur_match.get_start()
		var end_pos: int = type_matches[mi + 1].get_start() if (mi + 1 < type_matches.size()) else text.length()
		var block: String = text.substr(start_pos, end_pos - start_pos)

		var mp: RegExMatch = rx_path.search(block)
		var mk: RegExMatch = rx_keys.search(block)
		if mp == null or mk == null:
			continue

		var key_floats: PackedFloat32Array = _parse_float_csv(mk.get_string(1))
		var mv: RegExMatch = rx_vals.search(block)
		var t_idx: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_idx, NodePath(mp.get_string(1)))
		anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)

		if mv != null:
			saw_raw_values = true
			var qmatches: Array[RegExMatch] = rx_quat.search_all(mv.get_string(1))
			var key_count: int = mini(key_floats.size(), qmatches.size())
			for k: int in range(key_count):
				var qc: PackedFloat32Array = _parse_float_csv(qmatches[k].get_string(1))
				if qc.size() >= 4:
					var q := Quaternion(qc[0], qc[1], qc[2], qc[3]).normalized()
					anim.rotation_track_insert_key(t_idx, key_floats[k], q)
		elif key_floats.size() % 6 == 0:
			var kcount: int = key_floats.size() / 6
			for k: int in range(kcount):
				var off: int = k * 6
				var t: float = key_floats[off]
				var q := Quaternion(key_floats[off + 2], key_floats[off + 3], key_floats[off + 4], key_floats[off + 5]).normalized()
				anim.rotation_track_insert_key(t_idx, t, q)

	if not _animation_has_keys(anim):
		return out
	out["anim"] = anim
	out["raw_stickman"] = saw_raw_values
	return out


static func _parse_float_csv(csv: String) -> PackedFloat32Array:
	var vals := PackedFloat32Array()
	for part: String in csv.split(","):
		var s: String = part.strip_edges()
		if not s.is_empty():
			vals.append(float(s))
	return vals


static func _extract_bone_name(track_path: NodePath) -> String:
	var s: String = String(track_path)
	var colon_idx: int = s.find(":")
	if colon_idx < 0:
		return ""
	return s.substr(colon_idx + 1)


static func _add_model_entry(
	results: Array[ModelEntry],
	seen_ids: Dictionary,
	id: String,
	display_name: String,
	path: String,
	is_procedural: bool,
	is_external_file: bool
) -> void:
	if seen_ids.has(id):
		return
	seen_ids[id] = true
	var entry := ModelEntry.new()
	entry.id = id
	entry.display_name = display_name
	entry.path = path
	entry.is_procedural = is_procedural
	entry.is_external_file = is_external_file
	results.append(entry)


static func _scan_res_models_dir(res_dir: String, results: Array[ModelEntry], seen_ids: Dictionary) -> void:
	var dir := DirAccess.open(res_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var clean_name: String = item
			if clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			if not clean_name.ends_with(".import"):
				var lower: String = clean_name.to_lower()
				if lower.ends_with(".glb") or lower.ends_with(".gltf") or lower.ends_with(".tscn") or lower.ends_with(".scn"):
					var res_path: String = res_dir.path_join(clean_name)
					if lower.ends_with(".glb") or lower.ends_with(".gltf"):
						var info: Dictionary = _peek_glb_info(res_path)
						if bool(info.get("valid", false)) and not bool(info.get("has_meshes", true)):
							item = dir.get_next()
							continue
					_add_model_entry(results, seen_ids, res_path, clean_name.get_basename(), res_path, false, false)
		item = dir.get_next()
	dir.list_dir_end()


static func _scan_external_models_dir(abs_dir: String, results: Array[ModelEntry], seen_ids: Dictionary) -> void:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var lower: String = item.to_lower()
			if lower.ends_with(".glb") or lower.ends_with(".gltf"):
				var full_path: String = abs_dir.path_join(item)
				var info: Dictionary = _peek_glb_info(full_path)
				if bool(info.get("valid", false)) and not bool(info.get("has_meshes", true)):
					item = dir.get_next()
					continue
				_add_model_entry(results, seen_ids, full_path, "[Mod] %s" % item.get_basename(), full_path, false, true)
		item = dir.get_next()
	dir.list_dir_end()


static func _scan_anims_dir(
	dir_path: String,
	results: Array[AnimEntry],
	seen_ids: Dictionary,
	is_res_dir: bool,
	only_glb: bool
) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var clean_name: String = item
			if is_res_dir and clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			if not clean_name.ends_with(".import"):
				var lower: String = clean_name.to_lower()
				var full_path: String = dir_path.path_join(clean_name)
				if lower.ends_with(".glb") or lower.ends_with(".gltf"):
					_add_glb_anim_entries(results, seen_ids, full_path)
				elif not only_glb and (lower.ends_with(".tres") or lower.ends_with(".res")):
					_add_anim_entry(results, seen_ids, full_path)
		item = dir.get_next()
	dir.list_dir_end()


static func _add_glb_anim_entries(results: Array[AnimEntry], seen_ids: Dictionary, path: String) -> void:
	var info: Dictionary = _peek_glb_info(path)
	if not bool(info.get("valid", false)):
		return
	var base_name: String = path.get_file().get_basename()
	var anims: Array = info.get("animations", []) as Array
	for clip_v: Variant in anims:
		var clip_name: String = str(clip_v)
		var entry_id: String = "extglb:%s::%s" % [path, clip_name]
		if seen_ids.has(entry_id):
			continue
		seen_ids[entry_id] = true
		var entry := AnimEntry.new()
		entry.id = entry_id
		entry.display_name = "[GLB] %s: %s" % [base_name, clip_name]
		entry.source_kind = "glb"
		entry.anim_name = clip_name
		entry.file_path = path
		results.append(entry)


static func _add_anim_entry(results: Array[AnimEntry], seen_ids: Dictionary, path: String) -> void:
	var entry_id: String = "ext:%s" % path
	if seen_ids.has(entry_id):
		return
	seen_ids[entry_id] = true

	var base_name: String = path.get_file().get_basename()
	var anim_name: String = _peek_tres_resource_name(path)
	var disp: String = "[External] %s" % base_name
	if not anim_name.is_empty() and anim_name != base_name:
		disp = "[External] %s (%s)" % [base_name, anim_name]

	var entry := AnimEntry.new()
	entry.id = entry_id
	entry.display_name = disp
	entry.source_kind = "external"
	entry.anim_name = anim_name if not anim_name.is_empty() else base_name
	entry.file_path = path
	results.append(entry)


static func _peek_tres_resource_name(path: String) -> String:
	if not path.to_lower().ends_with(".tres"):
		return ""
	var abs_path: String = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		return ""
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return ""
	var rx := RegEx.new()
	rx.compile('resource_name\\s*=\\s*"([^"]+)"')
	for _i: int in range(16):
		if f.eof_reached():
			break
		var line: String = f.get_line()
		var m: RegExMatch = rx.search(line)
		if m != null:
			return m.get_string(1)
	return ""


static func _get_character_mod_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var res_mods: String = ProjectSettings.globalize_path("res://mods/characters")
	dirs.append(res_mods)

	var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods/characters")
	if not dirs.has(exe_mods):
		dirs.append(exe_mods)

	var user_mods: String = ProjectSettings.globalize_path("user://mods/characters")
	DirAccess.make_dir_recursive_absolute(user_mods)
	if not dirs.has(user_mods):
		dirs.append(user_mods)
	return dirs


static func _get_animation_mod_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var res_mods: String = ProjectSettings.globalize_path("res://mods/animations")
	dirs.append(res_mods)

	var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods/animations")
	if not dirs.has(exe_mods):
		dirs.append(exe_mods)

	var user_mods: String = ProjectSettings.globalize_path("user://mods/animations")
	DirAccess.make_dir_recursive_absolute(user_mods)
	if not dirs.has(user_mods):
		dirs.append(user_mods)
	return dirs

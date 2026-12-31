class_name CourtModLoader
extends RefCounted
## Runtime Court Mod Loader for MBBL4K (Godot 4.8).
## Discovers and loads custom courts from:
##   1. res://mods/courts/              (bundled & dev workspace mods)
##   2. <executable_dir>/mods/courts/   (exported PC / Steam build mods folder!)
##   3. user://mods/courts/             (per-user installed mods)
##
## Supports BOTH unpacked court folders (<court_id>/court_manifest.json) AND
## zipped mod packs (<court_id>.zip or <court_id>.mbblcourt) — zero Godot Editor needed!

const BUILTIN_ID: String = "__builtin_barangay_4k"


class CourtModEntry extends RefCounted:
	var id: String = ""
	var name: String = "Unnamed Court"
	var author: String = "Community"
	var version: String = "1.0"
	var description: String = ""
	var source_path: String = "" ## Folder path or .zip path (empty for built-in)
	var is_zip: bool = false
	var is_builtin: bool = false
	var manifest: Dictionary = {}


static func discover_courts() -> Array[CourtModEntry]:
	var results: Array[CourtModEntry] = []
	var seen_ids: Dictionary = {}

	# 1. Always include built-in Pinoy Barangay 4K Covered Half-Court first.
	var builtin := CourtModEntry.new()
	builtin.id = BUILTIN_ID
	builtin.name = "Barangay 4K Covered Court (Default)"
	builtin.author = "MBBL4K"
	builtin.version = "1.0"
	builtin.description = "Classic golden-hour Pinoy Barangay covered half-court."
	builtin.is_builtin = true
	builtin.manifest = get_default_manifest()
	results.append(builtin)
	seen_ids[builtin.id] = true

	# 2. Scan all mod roots (project folder, executable folder for Steam builds, and user://).
	for root_dir: String in _get_mod_search_dirs():
		_scan_directory(root_dir, results, seen_ids)

	return results


static func get_default_manifest() -> Dictionary:
	return {
		"id": BUILTIN_ID,
		"name": "Barangay 4K Covered Court",
		"author": "MBBL4K",
		"version": "1.0",
		"description": "Classic golden-hour Pinoy Barangay covered half-court.",
		"lighting_preset": "golden_hour",
		"music_preset": "barangay_sunset",
		"music_track": "",
		"hoop_style": "standard",
		"banner_text": "MBBL4K  •  BARANGAY COURT",
		"show_roof": true,
		"show_walls": true,
		"show_benches": true,
		"show_banner": true,
		"show_court_lines": true,
		"show_key_overlay": true,
		"colors": {
			"floor": "#214d8f",
			"key": "#ad2629",
			"lines": "#f5f5f2",
			"apron": "#5c5e63",
			"walls": "#c2bdb0",
			"roof": "#1c6347",
			"steel": "#24406b",
			"banner_bg": "#ebb829",
			"banner_text": "#172442",
		},
		"textures": {
			"floor": "",
			"key": "",
			"banner": "",
			"backboard": "",
			"apron": "",
		},
		"custom_court_glb": "",
		"custom_court_scale": [1.0, 1.0, 1.0],
		"custom_court_offset": [0.0, 0.0, 0.0],
		"street_backdrop": "",
		"skyline_texture": "",
		"skyline_mid_texture": "",
		"buildings": [],
		"props": [],
	}


static func load_mod_texture(entry: CourtModEntry, rel_path: String) -> Texture2D:
	if entry == null or entry.is_builtin or rel_path.strip_edges().is_empty():
		return null

	var clean_rel: String = rel_path.strip_edges().trim_prefix("/")
	var bytes: PackedByteArray = _read_mod_file_bytes(entry, clean_rel)
	if bytes.is_empty():
		return null

	var img := Image.new()
	var lower: String = clean_rel.to_lower()
	var err: Error = ERR_FILE_UNRECOGNIZED
	if lower.ends_with(".png"):
		err = img.load_png_from_buffer(bytes)
	elif lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
		err = img.load_jpg_from_buffer(bytes)
	elif lower.ends_with(".webp"):
		err = img.load_webp_from_buffer(bytes)
	else:
		# Fallback: try PNG then JPG
		err = img.load_png_from_buffer(bytes)
		if err != OK:
			err = img.load_jpg_from_buffer(bytes)

	if err != OK:
		push_warning("CourtModLoader: Failed to decode texture '%s' in mod '%s'" % [clean_rel, entry.id])
		return null

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func load_mod_glb(entry: CourtModEntry, rel_path: String) -> Node3D:
	if entry == null or entry.is_builtin or rel_path.strip_edges().is_empty():
		return null

	var clean_rel: String = rel_path.strip_edges().trim_prefix("/")
	var gltf_doc := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var err: Error = ERR_FILE_NOT_FOUND

	if entry.is_zip:
		var bytes: PackedByteArray = _read_mod_file_bytes(entry, clean_rel)
		if bytes.is_empty():
			return null
		err = gltf_doc.append_from_buffer(bytes, "", gltf_state)
	else:
		var full_path: String = entry.source_path.path_join(clean_rel)
		var abs_path: String = ProjectSettings.globalize_path(full_path)
		if not FileAccess.file_exists(abs_path):
			push_warning("CourtModLoader: Missing GLB '%s' in mod '%s'" % [clean_rel, entry.id])
			return null
		err = gltf_doc.append_from_file(abs_path, gltf_state)

	if err != OK:
		push_warning("CourtModLoader: Failed to load GLB '%s' (err %d)" % [clean_rel, err])
		return null

	var scene_root: Node = gltf_doc.generate_scene(gltf_state)
	if scene_root is Node3D:
		return scene_root as Node3D

	var wrapper := Node3D.new()
	if scene_root != null:
		wrapper.add_child(scene_root)
	return wrapper


static func load_mod_audio(entry: CourtModEntry, rel_path: String) -> AudioStream:
	if entry == null or entry.is_builtin or rel_path.strip_edges().is_empty():
		return null

	var clean_rel: String = rel_path.strip_edges().trim_prefix("/")
	var bytes: PackedByteArray = _read_mod_file_bytes(entry, clean_rel)
	if bytes.is_empty():
		push_warning("CourtModLoader: Missing audio '%s' in mod '%s'" % [clean_rel, entry.id])
		return null

	var lower: String = clean_rel.to_lower()
	var stream: AudioStream = null
	if lower.ends_with(".mp3"):
		stream = AudioStreamMP3.load_from_buffer(bytes)
	elif lower.ends_with(".ogg"):
		stream = AudioStreamOggVorbis.load_from_buffer(bytes)
	elif lower.ends_with(".wav"):
		stream = AudioStreamWAV.load_from_buffer(bytes)
	else:
		push_warning("CourtModLoader: Unsupported audio format '%s' in mod '%s'" % [clean_rel, entry.id])
		return null

	if stream == null:
		push_warning("CourtModLoader: Failed to decode audio '%s' in mod '%s'" % [clean_rel, entry.id])
		return null

	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		var bps: int = 0
		if wav.format == AudioStreamWAV.FORMAT_8_BITS:
			bps = 1
		elif wav.format == AudioStreamWAV.FORMAT_16_BITS:
			bps = 2
		if bps > 0:
			var channels: int = 2 if wav.stereo else 1
			var frame_count: int = wav.data.size() / maxi(bps * channels, 1)
			if frame_count > 0:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = frame_count
	return stream


static func get_primary_mods_folder_hint() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://mods/courts")
	return OS.get_executable_path().get_base_dir().path_join("mods/courts")


static func _get_mod_search_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var res_mods: String = ProjectSettings.globalize_path("res://mods/courts")
	dirs.append(res_mods)

	var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods/courts")
	if not dirs.has(exe_mods):
		dirs.append(exe_mods)

	var user_mods: String = ProjectSettings.globalize_path("user://mods/courts")
	DirAccess.make_dir_recursive_absolute(user_mods)
	if not dirs.has(user_mods):
		dirs.append(user_mods)

	return dirs


static func _scan_directory(root_dir: String, results: Array[CourtModEntry], seen_ids: Dictionary) -> void:
	var dir := DirAccess.open(root_dir)
	if dir == null:
		return

	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not item.begins_with("."):
			var full_path: String = root_dir.path_join(item)
			if dir.current_is_dir():
				var manifest_path: String = full_path.path_join("court_manifest.json")
				if FileAccess.file_exists(manifest_path):
					var entry: CourtModEntry = _parse_folder_mod(full_path, manifest_path)
					if entry != null and not seen_ids.has(entry.id):
						seen_ids[entry.id] = true
						results.append(entry)
			else:
				var lower: String = item.to_lower()
				if lower.ends_with(".zip") or lower.ends_with(".mbblcourt"):
					var entry: CourtModEntry = _parse_zip_mod(full_path)
					if entry != null and not seen_ids.has(entry.id):
						seen_ids[entry.id] = true
						results.append(entry)
		item = dir.get_next()
	dir.list_dir_end()


static func _parse_folder_mod(folder_path: String, manifest_path: String) -> CourtModEntry:
	var raw_text: String = FileAccess.get_file_as_string(manifest_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("CourtModLoader: Invalid JSON in %s" % manifest_path)
		return null
	return _build_entry(parsed as Dictionary, folder_path, false)


static func _parse_zip_mod(zip_path: String) -> CourtModEntry:
	var reader := ZIPReader.new()
	if reader.open(zip_path) != OK:
		return null

	var manifest_key: String = ""
	for file_name: String in reader.get_files():
		if file_name.get_file() == "court_manifest.json":
			manifest_key = file_name
			break

	if manifest_key.is_empty():
		reader.close()
		return null

	var raw_bytes: PackedByteArray = reader.read_file(manifest_key)
	reader.close()

	var parsed: Variant = JSON.parse_string(raw_bytes.get_string_from_utf8())
	if not (parsed is Dictionary):
		return null

	var entry: CourtModEntry = _build_entry(parsed as Dictionary, zip_path, true)
	# Store optional inner zip subfolder prefix if modder zipped the folder itself.
	var prefix: String = manifest_key.get_base_dir()
	if not prefix.is_empty():
		entry.manifest["__zip_prefix"] = prefix
	return entry


static func _build_entry(data: Dictionary, source_path: String, is_zip: bool) -> CourtModEntry:
	var merged: Dictionary = _merge_with_defaults(data)
	var entry := CourtModEntry.new()
	entry.id = str(merged.get("id", source_path.get_file().get_basename()))
	entry.name = str(merged.get("name", entry.id))
	entry.author = str(merged.get("author", "Community"))
	entry.version = str(merged.get("version", "1.0"))
	entry.description = str(merged.get("description", ""))
	entry.source_path = source_path
	entry.is_zip = is_zip
	entry.is_builtin = false
	entry.manifest = merged
	return entry


static func _merge_with_defaults(data: Dictionary) -> Dictionary:
	var merged: Dictionary = get_default_manifest().duplicate(true)
	for key: Variant in data.keys():
		if key == "colors" and data[key] is Dictionary:
			var col_dict: Dictionary = merged["colors"]
			for ck: Variant in (data[key] as Dictionary).keys():
				col_dict[ck] = (data[key] as Dictionary)[ck]
		elif key == "textures" and data[key] is Dictionary:
			var tex_dict: Dictionary = merged["textures"]
			for tk: Variant in (data[key] as Dictionary).keys():
				tex_dict[tk] = (data[key] as Dictionary)[tk]
		else:
			merged[key] = data[key]
	return merged


static func _read_mod_file_bytes(entry: CourtModEntry, rel_path: String) -> PackedByteArray:
	if entry.is_zip:
		var reader := ZIPReader.new()
		if reader.open(entry.source_path) != OK:
			return PackedByteArray()
		var prefix: String = str(entry.manifest.get("__zip_prefix", ""))
		var zip_key: String = rel_path if prefix.is_empty() else prefix.path_join(rel_path)
		var out := PackedByteArray()
		if reader.file_exists(zip_key):
			out = reader.read_file(zip_key)
		elif reader.file_exists(rel_path):
			out = reader.read_file(rel_path)
		reader.close()
		return out

	var full_path: String = entry.source_path.path_join(rel_path)
	var abs_path: String = ProjectSettings.globalize_path(full_path)
	if not FileAccess.file_exists(abs_path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(abs_path)

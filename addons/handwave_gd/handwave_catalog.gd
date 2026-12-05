extends RefCounted
## Handwave's zero-config catalog (v0.3.3): what + Prop and + Actor list in a project whose adapter names nothing.
## It walks res:// (MAX_DEPTH folders down, MAX_FILES files at most, SKIP_DIRS left out) and decides what each scene
## and model is from its text alone: a .tscn's node headers are read with FileAccess, nothing is loaded and nothing is
## instantiated. A level, a UI screen and a bare particle effect are left out; a scene with a body that walks, a
## skeleton or an animated sprite is an actor; a small 3D scene or a model is a prop. What it decided is kept in
## <out>/catalog_cache.json by each file's modified time, so the next start reads no file that did not change.
## res://handwave.manifest.json (optional) has the last word: {"include": [...], "exclude": [...], "actors": [...],
## "scale": {"res://...": 0.5}, "behaviors": [field definitions for the Behavior drawer], "wire_recipes": [one-click
## wires for the Behavior drawer]}; an entry of include, exclude or actors is a file or a folder.

const CACHE_FILE := "catalog_cache.json"
const MANIFEST := "res://handwave.manifest.json"
const VERSION := 1
const MAX_DEPTH := 8
const MAX_FILES := 1500
const HEAD_BYTES := 262144  # of a .tscn that are read; a larger file is a level
const LEVEL_NODES := 45  # more nodes than this: a level
const PROP_NODES := 40  # a prop scene has this many at most
const LIGHT_PROP_NODES := 15  # a lamp prefab: a light and a mesh, this many nodes at most
const SKIP_DIRS := [".godot", ".git", ".handwave", "addons", "tests", "test", "audio", "sfx", "bgm", "music", "shaders", "fonts", "docs",
		"localization", "strings"]
const MODEL_EXT := ["glb", "gltf", "fbx", "obj"]
const SCENE_EXT := ["tscn"]
const LEVEL_TYPES := ["WorldEnvironment", "DirectionalLight3D", "Camera3D", "Camera2D", "NavigationRegion3D", "NavigationRegion2D"]
const ACTOR_TYPES := ["CharacterBody3D", "CharacterBody2D", "Skeleton3D", "AnimatedSprite3D", "AnimatedSprite2D", "NavigationAgent3D", "NavigationAgent2D"]
const BODY_TYPES := ["StaticBody3D", "RigidBody3D", "AnimatableBody3D", "CharacterBody3D", "Area3D", "StaticBody2D", "RigidBody2D", "CharacterBody2D"]
const LIGHT_TYPES := ["OmniLight3D", "SpotLight3D"]
const SHOWN_TYPES := ["MeshInstance3D", "Sprite3D", "AnimatedSprite3D", "MultiMeshInstance3D", "CSGBox3D", "CSGCylinder3D", "CSGSphere3D", "CSGMesh3D",
		"CSGCombiner3D", "CSGPolygon3D", "CSGTorus3D", "Sprite2D", "AnimatedSprite2D"]
const PARTICLE_TYPES := ["GPUParticles3D", "CPUParticles3D", "GPUParticles2D", "CPUParticles2D"]
const PROP_ROOTS := ["Node3D", "StaticBody3D", "RigidBody3D", "AnimatableBody3D", "MeshInstance3D", "Area3D", "CSGBox3D", "CSGCylinder3D", "CSGSphere3D",
		"CSGMesh3D", "CSGCombiner3D", "CSGPolygon3D", "Sprite3D", "OmniLight3D", "SpotLight3D"]
const LEVEL_WORDS := ["room", "level", "map", "terrain", "skybox", "world", "stage", "cutscene"]  # a model named so is no prop
const ACTOR_NAMES := ["rig", "skel", "npc", "enemy", "hero", "guard", "boss", "goblin", "slime", "skeleton", "villager", "character", "player", "monster"]
const SPRITE_STEMS := ["idle", "walk"]  # a folder with an image named so (or anim.json) is a sprite actor
const IMAGE_EXT := ["png", "webp"]

static var _got := {}  # out dir -> the scan's result, for this run
static var _dir := ""  # the out folder the overlay runs with (use()); scan() with no folder is for it
static var _root := "res://"  # where the walk starts (a check points it at a folder of its own)


## @handwave:sensor catalog — the zero-config lists: scan(out_dir) is {props (res:// paths), actors (actor_catalog entries), info {path: {kind, nodes, tags}}}; sniff_tscn(text) is how one scene's text is read. Change what counts in classify(), or name files in res://handwave.manifest.json
static func scan(out_dir := "", fresh := false) -> Dictionary:
	## The project's props and actors, found without loading one of them. Kept for the run; `fresh` walks again. With
	## no folder named, the cache is in the overlay's out folder (use()), else in HandwaveAdapter's.
	if out_dir == "":
		out_dir = _dir if _dir != "" else HandwaveAdapter.active().out_dir()
	if _got.has(out_dir) and not fresh:
		return _got[out_dir]
	var cache := _read_json(out_dir.path_join(CACHE_FILE))
	var known: Dictionary = cache.get("files", {}) if int(cache.get("version", 0)) == VERSION and cache.get("files") is Dictionary else {}
	var manifest := _read_json(MANIFEST if _root == "res://" else _root.path_join(MANIFEST.get_file()))
	var main_scene := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_scene.begins_with("uid://"):
		main_scene = ResourceUID.get_id_path(ResourceUID.text_to_id(main_scene)) if ResourceUID.has_id(ResourceUID.text_to_id(main_scene)) else ""
	var files := {}
	var budget := [MAX_FILES]
	_walk(_root, 0, files, known, budget)
	var out := {"props": [], "actors": [], "info": {}}
	var paths := files.keys()
	paths.sort()
	for path: String in paths:
		var info: Dictionary = files[path]
		var kind := String(info.kind)
		if path == main_scene:
			kind = "level"
		if _listed(manifest.get("exclude"), path):
			kind = "excluded"
		elif _listed(manifest.get("actors"), path):
			kind = "actor"
		elif _listed(manifest.get("include"), path):
			kind = "prop"
		elif kind in ["prop", "light_prop"] and path.get_extension().to_lower() in MODEL_EXT and files.has(path.get_basename() + ".tscn"):
			kind = "wrapped"  # a scene of the same name wraps it: that one is listed, with its collider and its script
		info.kind = kind
		(out.info as Dictionary)[path] = info
		if kind in ["prop", "light_prop", "meshlib"]:
			if kind == "meshlib":
				for item: Array in info.get("items", []):
					(out.props as Array).append("%s#%d" % [path, int(item[0])])
			else:
				(out.props as Array).append(path)
		elif kind in ["actor", "sprite_actor"]:
			var name := String(info.get("id", path.get_file().get_basename()))
			var ext := path.get_extension().to_lower()
			(out.actors as Array).append({"id": name.to_snake_case(), "label": name.capitalize(), "category": path.get_base_dir().get_file().capitalize(),
					"asset": path, "kind": "sprite" if kind == "sprite_actor" else ("glb" if ext in ["glb", "gltf", "fbx"] else "scene"), "scale": 1.0, "facing": ""})
	out.scale = manifest.get("scale", {}) if manifest.get("scale") is Dictionary else {}
	out.behaviors = manifest.get("behaviors", []) if manifest.get("behaviors") is Array else []
	out.wire_recipes = manifest.get("wire_recipes", []) if manifest.get("wire_recipes") is Array else []
	_write_cache(out_dir, files)
	_got[out_dir] = out
	return out


static func use(out_dir: String, root := "res://") -> void:
	## The out folder this run writes to: where the cache is kept. `root`: the folder that is walked.
	_dir = out_dir
	_root = root


static func forget() -> void:
	## The next scan() walks the project again (a check made files; a manifest changed).
	_got.clear()


static func _listed(list: Variant, path: String) -> bool:
	## A manifest list names the file, or a folder it is in.
	if not (list is Array):
		return false
	for entry: Variant in list:
		var e := String(entry).trim_suffix("/")
		if path == e or path.begins_with(e + "/"):
			return true
	return false


static func _walk(dir: String, depth: int, files: Dictionary, known: Dictionary, budget: Array) -> void:
	var names := DirAccess.get_files_at(dir)
	names.sort()
	var sprite := ""
	var has_anim := false
	for file: String in names:
		var name := file.trim_suffix(".remap")
		var ext := name.get_extension().to_lower()
		if name == "anim.json":
			has_anim = true
		elif ext in IMAGE_EXT and sprite == "" and SPRITE_STEMS.any(func(stem: String) -> bool: return name.to_lower().begins_with(stem)):
			sprite = dir.path_join(name)
		if not (ext in SCENE_EXT or ext in MODEL_EXT or ext == "tres"):
			continue
		if int(budget[0]) <= 0:
			return
		budget[0] = int(budget[0]) - 1
		var path := dir.path_join(name)
		var mtime := int(FileAccess.get_modified_time(path))
		var kept: Variant = known.get(path)
		if kept is Dictionary and int((kept as Dictionary).get("mtime", -1)) == mtime and mtime > 0:
			files[path] = (kept as Dictionary).duplicate(true)
			continue
		var info := classify(path)
		if info.is_empty():
			continue
		info.mtime = mtime
		files[path] = info
	if sprite != "" and (has_anim or sprite.get_file().to_lower().begins_with("idle")) and dir != _root:  # a figure drawn as frames: one actor a folder
		files[sprite] = {"kind": "sprite_actor", "nodes": 0, "tags": ["animated"], "mtime": int(FileAccess.get_modified_time(sprite)), "id": dir.get_file()}
	elif Array(dir.trim_prefix(_root).split("/", false)).any(func(part: String) -> bool: return HandwaveAdapter.has_word(part, HandwaveAdapter.ACTOR_WORDS)):
		for file: String in names:  # a folder named for actors: each picture in it is a figure
			var name := file.trim_suffix(".remap")
			if name.get_extension().to_lower() in IMAGE_EXT and int(budget[0]) > 0:
				budget[0] = int(budget[0]) - 1
				files[dir.path_join(name)] = {"kind": "sprite_actor", "nodes": 0, "tags": [], "mtime": int(FileAccess.get_modified_time(dir.path_join(name))),
						"id": name.get_basename()}
	if depth + 1 >= MAX_DEPTH:
		return
	var folders := DirAccess.get_directories_at(dir)
	folders.sort()
	for folder: String in folders:
		if folder.begins_with(".") or folder.to_lower() in SKIP_DIRS or FileAccess.file_exists(dir.path_join(folder).path_join(".gdignore")):
			continue
		_walk(dir.path_join(folder), depth + 1, files, known, budget)


static func classify(path: String) -> Dictionary:
	## What one file is: {kind, nodes, tags}. kind: "prop", "light_prop", "actor", "meshlib" (with "items": [[id,
	## name], ...]), or what keeps it off the shelves: "level", "ui", "vfx", "prop2d", "other". {} for a file that is
	## none of the catalog's (a .tres that is no MeshLibrary).
	var ext := path.get_extension().to_lower()
	var name := path.get_file().get_basename()
	var named_level := HandwaveAdapter.has_word(name, LEVEL_WORDS) or HandwaveAdapter.has_word(path.get_base_dir().get_file(), LEVEL_WORDS + ["levels", "maps", "stages"])
	if ext == "tscn":
		var sniffed := sniff_tscn(_head(path))
		if named_level and String(sniffed.kind) in ["prop", "light_prop", "other"]:
			sniffed.kind = "level"
		return sniffed
	if ext == "tres":
		var text := _head(path)
		if not text.begins_with("[gd_resource type=\"MeshLibrary\""):
			return {}
		var items: Array = []
		var named := RegEx.create_from_string("(?m)^item/(\\d+)/name = \"([^\"]*)\"")
		for m: RegExMatch in named.search_all(text):
			items.append([int(m.get_string(1)), m.get_string(2)])
		return {"kind": "meshlib", "nodes": items.size(), "tags": [], "items": items}
	var where := path.get_base_dir().trim_prefix(_root).split("/", false)
	if named_level:
		return {"kind": "level", "nodes": 0, "tags": []}
	if HandwaveAdapter.has_word(name, ACTOR_NAMES) or HandwaveAdapter.has_word(name, HandwaveAdapter.ACTOR_WORDS) or FileAccess.file_exists(path.get_base_dir().path_join("anim.json")) \
			or Array(where).any(func(part: String) -> bool: return HandwaveAdapter.has_word(part, HandwaveAdapter.ACTOR_WORDS)):
		return {"kind": "actor", "nodes": 0, "tags": ["animated"]}
	return {"kind": "prop", "nodes": 0, "tags": []}


static func _head(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_buffer(HEAD_BYTES).get_string_from_utf8()
	if f.get_length() > HEAD_BYTES:
		text += "\n[handwave_cut]"
	return text


static func sniff_tscn(text: String) -> Dictionary:
	## A scene's kind from its text: the [node] headers' types, how many there are, and a sprite sheet's frame grid.
	var types := {}
	var root := ""
	var root_seen := false
	var nodes := 0
	var at := 0
	while true:
		at = text.find("[node ", at)
		if at < 0:
			break
		if at > 0 and text[at - 1] != "\n":
			at += 6
			continue
		nodes += 1
		var end := text.find("]\n", at)
		var header := text.substr(at, (end - at) if end >= 0 else 400)
		var kind := _attr(header, "type")
		if kind != "":
			types[kind] = true
		if not root_seen and not (" parent=\"" in header):
			root_seen = true
			root = kind
		at += 6
	var has := func(names: Array) -> bool: return names.any(func(t: String) -> bool: return types.has(t))
	var tags: Array = []
	if has.call(BODY_TYPES):
		tags.append("collides")
	if has.call(LIGHT_TYPES):
		tags.append("lit")
	var sheet := RegEx.create_from_string("(?m)^[hv]frames = (\\d+)").search_all(text).any(func(m: RegExMatch) -> bool: return int(m.get_string(1)) > 1)
	var animated: bool = has.call(ACTOR_TYPES) or sheet or (types.has("AnimationPlayer") and has.call(SHOWN_TYPES))
	if animated:
		tags.append("animated")
	var out := {"kind": "other", "nodes": nodes, "tags": tags}
	if nodes == 0:
		return out
	if "[handwave_cut]" in text or nodes > LEVEL_NODES or has.call(LEVEL_TYPES):
		out.kind = "level"
	elif root != "" and ClassDB.class_exists(root) and (ClassDB.is_parent_class(root, "Control") or ClassDB.is_parent_class(root, "CanvasLayer")
			or ClassDB.is_parent_class(root, "Window")):
		out.kind = "ui"
	elif root in PARTICLE_TYPES and not has.call(BODY_TYPES) and not types.has("MeshInstance3D"):
		out.kind = "vfx"
	elif animated:
		out.kind = "actor"
	elif root != "" and ClassDB.class_exists(root) and ClassDB.is_parent_class(root, "Node2D"):
		out.kind = "prop2d"
	elif has.call(LIGHT_TYPES) and nodes <= LIGHT_PROP_NODES and (nodes > 1 or root in LIGHT_TYPES):
		out.kind = "light_prop"
	elif nodes <= PROP_NODES and (root in PROP_ROOTS or (root == "" and root_seen)):  # no type on the root: it inherits a scene or a model
		out.kind = "prop"
	return out


static func _attr(header: String, name: String) -> String:
	var at := header.find(" %s=\"" % name)
	if at < 0:
		return ""
	at += name.length() + 3
	var end := header.find("\"", at)
	return header.substr(at, end - at) if end > at else ""


static func _read_json(from: String) -> Dictionary:
	if not FileAccess.file_exists(from):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(from)) != OK or not (json.data is Dictionary):
		return {}
	return json.data


static func _write_cache(out_dir: String, files: Dictionary) -> void:
	## Written only when what was found differs from the file: a second start with nothing new writes nothing.
	var path := out_dir.path_join(CACHE_FILE)
	var text := JSON.stringify({"version": VERSION, "files": files}, "  ", true)
	if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == text:
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


static func kind_of(out_dir: String, path: String) -> String:
	## A listed file's kind ("prop", "light_prop", "actor", ...), or "" for one the scan did not see.
	var info: Variant = (scan(out_dir).info as Dictionary).get(path.get_slice("#", 0))
	return String((info as Dictionary).get("kind", "")) if info is Dictionary else ""


static func tags_of(out_dir: String, path: String) -> PackedStringArray:
	## What the scene's text says about it: "animated", "collides", "lit".
	var info: Variant = (scan(out_dir).info as Dictionary).get(path.get_slice("#", 0))
	return PackedStringArray((info as Dictionary).get("tags", [])) if info is Dictionary else PackedStringArray()


static func item_name(path: String) -> String:
	## The name of a MeshLibrary item ("res://kit.tres#3"), read from the file's text; "" when it has none.
	var id := path.get_slice("#", 1)
	var m := RegEx.create_from_string("(?m)^item/%s/name = \"([^\"]*)\"" % id).search(_head(path.get_slice("#", 0)))
	return m.get_string(1) if m != null else ""

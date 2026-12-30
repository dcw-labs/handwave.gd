@tool
extends RefCounted
## handwave_patch.json in the editor, with no command line: one scene's part of the patch read against the scene that
## is open (rows), a row as the operations apply.gd takes (apply), an applied or a rejected row taken out of the file
## (prune), and a folder or a .zip from another machine merged into this project's folder (import_bundle).
##
## It does for the open scene what cli/tscn.py's promote_section does for a .tscn's text, and by the same rules: a key
## names a node by where it stands, a world value becomes a local one through the node's parents, an add goes under
## the same parent with the same name, a node a builder baked is left to its builder. `handwave.py promote` and this
## script make the same nodes. Nothing here uses the editor: apply_check.gd runs it on a plain UndoRedo.
##
## A row is one entry of the patch: {id, scene, part ("set", "add", "swap", "env"), key, title, lines (what changes,
## before and after), notes, ops (for apply.gd), node (its path below the root, or ""), at (a world place, or null),
## why ("": it can be applied; else why not), left (the fields that stay in the patch after an Apply)}. A row of a
## place a script builds at run time also has runtime: true (mark_runtime): its why is RUNTIME, which is no fault.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Patch := preload("res://addons/handwave_gd/handwave_patch.gd")
const Apply := preload("res://addons/handwave_gd/editor/apply.gd")

const WRITER := "editor"
const HISTORY := "history"  # where the patch is kept as it was before each Apply, Discard and import
const POS_TOLERANCE := 0.0051  # a key holds the position to two decimals
const CANVAS_CATS := ["sprite2d", "ui", "light2d", "tile2d", "prop2d", "canvas2d"]  # the categories a Node2D or a Control gets
const PARENTS := {"light": ["Lights", "Lighting", "Lamps"], "prop": ["Props", "Objects"], "actor": ["Actors", "NPCs", "Characters"],
		"zone": ["Zones", "Triggers", "Areas"]}  # where an add goes: the first node of the scene with one of these names, else the root
const SCENES := ["tscn", "scn", "glb", "gltf"]
const TEXTURES := ["png", "jpg", "jpeg", "webp", "svg"]
const SOLID_NODE := "Collider"  # the StaticBody3D `solid: true` is written as
const LIGHT_PROPS := {"energy": "light_energy", "color": "light_color", "shadow": "shadow_enabled"}
const FLICKER := ["flicker", "flicker_hz", "flicker_style"]
const BUNDLE_FOLDERS := ["captures/"]  # copied as they are; a pin's own picture goes with its pin
const ORDER := ["swap", "set", "add", "env"]  # one request: a swap first (a set after it lands on the new instance), a delete last
const RUNTIME := "Runtime Patch (applies live on play)"  # what the edits of a place a script builds at run time are: no scene file holds them


# --- the file

static func patch_path(dir: String) -> String:
	## The patch file to read: handwave_patch.json, else the pre-rename name where only that is there.
	var legacy := dir.path_join(Patch.LEGACY_FILE)
	return legacy if not FileAccess.file_exists(dir.path_join(Patch.FILE)) and FileAccess.file_exists(legacy) else dir.path_join(Patch.FILE)


static func read_patch(dir: String) -> Dictionary:
	## The patch as the file holds it, or {} when there is none, or it is locked or half written.
	var doc: Variant = Pins.read_json(patch_path(dir)).get("doc") if FileAccess.file_exists(patch_path(dir)) else null
	return doc if doc is Dictionary and (doc as Dictionary).get("scenes") is Dictionary else {}


static func count(section: Dictionary) -> int:
	return _dict(section.get("set")).size() + _list(section.get("add")).size() + _dict(section.get("swap")).size() + (1 if not _dict(section.get("env")).is_empty() else 0)


static func scene_file(scene_key: String, pins: Array, roots := {}) -> String:
	## The .tscn a patch scene is in: the one a pin of that scene names, else one whose root has the key's first part
	## as its name (`roots`: root_names()). "": no scene file holds it.
	for pin: Variant in pins:
		var at: Dictionary = _dict((pin as Dictionary).get("scene")) if pin is Dictionary else {}
		var file := String(at.get("file", "")) if at.get("file") is String else ""
		if at.get("key") == scene_key and file.ends_with(".tscn") and FileAccess.file_exists(file):
			return file
	return String(roots.get(scene_key.get_slice("/", 0), ""))


static func root_names(folder := "res://", out := {}) -> Dictionary:
	## The name of each text scene's root node -> its path (the first found), not into hidden folders or the addons.
	for name: String in DirAccess.get_files_at(folder):
		if name.ends_with(".tscn"):
			var file := FileAccess.open(folder.path_join(name), FileAccess.READ)
			while file != null and not file.eof_reached():
				var line := file.get_line()
				if line.begins_with("[node "):
					if not line.contains(" parent="):
						var found := line.get_slice("\"", 1)
						if not out.has(found):
							out[found] = folder.path_join(name)
					break
	for name: String in DirAccess.get_directories_at(folder):
		if not name.begins_with(".") and name != "addons":
			root_names(folder.path_join(name), out)
	return out


static func look_scene(scene_key: String, file: String, map: Dictionary) -> String:
	## The .tscn a patch scene is looked at in: the one the project's map names for the key, else for the key's first
	## part ("Maze" of "Maze/seed12"), else the scene's own file. `map` is the Pins tab's editor_scenes(): the adapter's
	## EDITOR_SCENES and the manifest's, for places a script builds at run time. "": no scene to open.
	for name: String in [scene_key, scene_key.get_slice("/", 0)]:
		var mapped := String(map.get(name, ""))
		if mapped.ends_with(".tscn") and FileAccess.file_exists(mapped):
			return mapped
	return file


static func is_runtime(file: String, look: String) -> bool:
	## A patch scene is a place a script builds at run time: no scene file holds it, or the project's map sends it
	## to another scene to be looked at.
	return file == "" or (look != "" and look != file)


static func mark_runtime(rows: Array) -> void:
	## The rows of a place a script builds at run time: none goes into a scene file, and each says what it is.
	for row: Dictionary in rows:
		row["runtime"] = true
		row["why"] = RUNTIME


static func built_at(row: Dictionary, pins: Array, rows: Array = []) -> Dictionary:
	## The builder line a row's edit belongs to, as a pin's `src` ({at, fn, id}) for the Pins tab's builder_site():
	## the entry's own `src` (the game writes it for a node a script built), else that of a pin made on the same key.
	## With `rows` (the rows listed), a row with neither (an add, the environment) gets the first line another entry
	## or a pin of its scene names, with near: true: the script that builds the place, not this edit's own line. {}: none.
	var own := _dict(_dict(row.get("value")).get("src"))
	if str(own.get("at", "")) != "":
		return {"at": str(own.at), "fn": str(own.get("fn", "")), "id": str(split_key(String(row.key)).id)}
	var of_scene := {}
	for pin: Variant in pins:
		var src := _dict(_dict((pin as Dictionary).get("hit")).get("src")) if pin is Dictionary and _dict((pin as Dictionary).get("scene")).get("key") == row.scene else {}
		if str(src.get("at", "")) != "":
			if src.get("key") == row.key and String(row.key) != "":
				return src
			if of_scene.is_empty():
				of_scene = src
	for other: Variant in rows:
		var src := _dict(_dict((other as Dictionary).get("value")).get("src")) if other is Dictionary and (other as Dictionary).get("scene") == row.scene else {}
		if str(src.get("at", "")) != "":
			return {"at": str(src.at), "fn": str(src.get("fn", "")), "id": str(split_key(String(other.key)).id), "near": true}
	if not of_scene.is_empty() and not rows.is_empty():
		of_scene = of_scene.duplicate()
		of_scene["near"] = true
		return of_scene
	return {}


static func pin_paths(scene_key: String, pins: Array) -> Dictionary:
	## A patch key -> the run-time path of the node a pin of this scene was made on.
	var out := {}
	for pin: Variant in pins:
		if pin is Dictionary and _dict((pin as Dictionary).get("scene")).get("key") == scene_key:
			var hit := _dict((pin as Dictionary).get("hit"))
			if hit.get("path") is String and _dict(hit.get("src")).get("key") is String:
				out[String(hit.src.key)] = String(hit.path)
	return out


# --- a key, and the node it names

static func split_key(key: String) -> Dictionary:
	## {id, cat, pos (Vector3, or null), twin} of "scope:cat:id@x,y,z~n#i".
	var base := key.get_slice("#", 0)
	var cut := base.rfind("@")
	var head := base if cut < 0 else base.left(cut)
	var names := head.split(":")
	var out := {"id": names[-1], "cat": names[-2] if names.size() > 1 else "", "pos": null, "twin": 1}
	if cut >= 0:
		var tail := base.substr(cut + 1)
		var p := tail.get_slice("~", 0).split(",")
		if p.size() == 3 and p[0].is_valid_float() and p[1].is_valid_float() and p[2].is_valid_float():
			out.pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
		if tail.contains("~") and tail.get_slice("~", 1).is_valid_int():
			out.twin = int(tail.get_slice("~", 1))
	return out


static func own_nodes(root: Node, from: Node = null) -> Array:
	## The nodes the scene's file holds, in tree order: the root (or `from`, a node of it), and what the root owns below.
	var out: Array = []
	_own(root, from if from != null else root, out)
	return out


static func _own(root: Node, node: Node, out: Array) -> void:
	if node == root or node.owner == root:
		out.append(node)
	for kid: Node in node.get_children():
		_own(root, kid, out)


static func find_node(root: Node, key: String, pin_path := "", flat: Variant = null, own: Array = []) -> Node:
	## The node of the open scene a patch key names, or null: by the world position in the key (then the id, where
	## two nodes stand on one spot), else by a pin's run-time path. A Node2D or a Control is matched only by a canvas
	## key (`flat`: the entry's values are 2D; null: the key's category says). A pin's path names a node of this
	## scene, or one inside a scene it instances (then that instance); a node the game makes at run time is in no file.
	var parts := split_key(key)
	var canvas: bool = flat if flat != null else String(parts.cat) in CANVAS_CATS
	if parts.pos != null and not key.contains("#"):
		var want: Vector3 = parts.pos
		var near: Array = []
		for node: Node in (own if not own.is_empty() else own_nodes(root)):
			if node == root:
				continue
			if node is Node3D and node.is_inside_tree():
				var at := (node as Node3D).global_position
				if absf(at.x - want.x) <= POS_TOLERANCE and absf(at.y - want.y) <= POS_TOLERANCE and absf(at.z - want.z) <= POS_TOLERANCE:
					near.append(node)
			elif canvas and want.z == 0.0 and (node is Node2D or node is Control) and node.is_inside_tree():
				var flat_at: Vector2 = node.get(&"global_position")
				if absf(flat_at.x - want.x) <= POS_TOLERANCE and absf(flat_at.y - want.y) <= POS_TOLERANCE:
					near.append(node)
		if near.size() > 1:
			var id := String(parts.id).to_lower()
			var named := near.filter(func(node: Node) -> bool:
				return id in [String(node.name).to_lower(), node.scene_file_path.get_file().get_basename().get_slice("__", 0).to_lower()])
			near = named if not named.is_empty() else near
			var inner := near.filter(func(node: Node) -> bool: return not near.any(func(other: Node) -> bool: return other != node and node.is_ancestor_of(other)))
			near = inner if not inner.is_empty() else near  # a group and the one thing in it stand on one spot: the innermost is the thing
		if not near.is_empty():
			return near[mini(int(parts.twin), near.size()) - 1]
	var names := Array(pin_path.split("/", false))
	var from := names.find(String(root.name))
	if pin_path != "" and from >= 0:
		var rest := names.slice(from + 1)
		var whole := rest.size()
		while not rest.is_empty():
			var node := root.get_node_or_null(NodePath("/".join(PackedStringArray(rest))))
			if node != null and node.owner == root:
				return node if rest.size() == whole or node.scene_file_path != "" else null
			rest.pop_back()
	return null


# --- one scene's section as rows

static func rows(root: Node, scene_key: String, section: Dictionary, paths := {}) -> Array[Dictionary]:
	## Every entry of one scene's part of the patch, each read on its own against the open scene. `root` null: the
	## scene is not the open one, and a row says what its entry holds and that the scene is to be opened.
	var out: Array[Dictionary] = []
	var sets := _dict(section.get("set"))
	var swaps := _dict(section.get("swap"))
	var own: Array = own_nodes(root) if root != null else []
	var baked := own.any(func(node: Node) -> bool: return node.has_meta(&"src"))
	for part: String in ORDER:
		var entries: Array = _list(section.get("add")) if part == "add" else ([_dict(section.get("env"))] if part == "env" else _dict(section.get(part)).keys())
		for entry: Variant in entries:
			var key := str(_dict(entry).get("id", "")) if part == "add" else ("" if part == "env" else String(entry))
			var value: Variant = entry if part in ["add", "env"] else (sets if part == "set" else swaps)[key]
			if (part == "env" and _dict(value).is_empty()) or (part == "add" and not (entry is Dictionary)) or (part == "set" and not (value is Dictionary)):
				continue  # nothing, or no entry at all
			var row := {"id": "%s\t%s\t%s" % [scene_key, part, key], "scene": scene_key, "part": part, "key": key, "value": value, "baked": baked, "target": null}
			if root != null and part in ["set", "swap"]:  # every key is looked up before the first edit: a key is the place the node had
				row.target = find_node(root, key, String(paths.get(key, "")), true if part == "set" and _flat(_dict(value)) else null, own)
			read(root, row, {})
			out.append(row)
	return out


static func read(root: Node, row: Dictionary, ctx: Dictionary) -> void:
	## Fills a row from its entry: title, lines, notes, ops, node, at, why, left. `ctx` is what a request of several
	## rows shares: the transforms and the names the rows before this one gave ({} for a row on its own).
	row.merge({"title": "", "lines": [], "notes": [], "ops": [], "node": "", "at": null, "why": "", "left": []}, true)
	var part := String(row.part)
	if root == null:
		_closed(row)
	elif part == "set":
		_read_set(root, row, ctx)
	elif part == "add":
		_read_add(root, row, ctx)
	elif part == "swap":
		_read_swap(root, row)
	else:
		_read_env(root, row)
	if row.why == "" and (row.ops as Array).is_empty():
		row.why = "nothing of it can be written into this scene" if (row.lines as Array).is_empty() else "the scene already holds it"


static func _closed(row: Dictionary) -> void:
	## A row as its entry alone says it, with no scene to read it against.
	var entry := _dict(row.value)
	row.at = split_key(String(row.key)).pos
	row.why = "open its scene to review it"
	match String(row.part):
		"set":
			row.title = "%s  %s" % [_tags(entry), String(row.key)]
			for field: String in entry:
				if not (field in Patch.QUIET):
					(row.lines as Array).append("%s  → %s" % [field, _wire(entry[field]) if field == "behaviors" else _show(entry[field])])
		"add":
			row.title = "add %s  %s" % [str(entry.get("cat", "light")), String(row.key)]
			row.at = _v3(entry.get("pos"))
			(row.lines as Array).append("+ %s at %s" % [str(entry.get("asset", entry.get("zone", entry.get("type", "omni")))), _show(entry.get("pos"))])
		"swap":
			row.title = "swap  %s" % String(row.key)
			(row.lines as Array).append("→ %s" % str(row.value))
		_:
			row.title = "environment"
			for field: String in entry:
				(row.lines as Array).append("%s  → %s" % [field, _show(entry[field])])


static func _read_set(root: Node, row: Dictionary, ctx: Dictionary) -> void:
	var fields: Dictionary = _dict(row.value)
	var key := String(row.key)
	var node: Node = row.target
	row.title = "%s  %s" % [_tags(fields), key]
	row.at = split_key(key).pos
	if fields.get("note") is String:
		(row.notes as Array).append("note: " + str(fields.note))
	var built := str(_dict(fields.get("src")).get("at", ""))
	if key.contains("#"):
		row.why = "one piece of a batch (a MultiMesh): it is in no line of a scene file. Change what builds the batch"
	elif node == null:
		row.why = "its node is not in this scene's file" + (": a script builds it at run time (%s)" % built if built != "" else " (moved, renamed or built at run time)")
	elif node.has_meta(&"src"):
		row.why = "a builder script baked this node (%s): change the builder, the next bake writes over the scene" % str(_dict(node.get_meta(&"src")).get("at", built))
	if row.why != "":
		var why := String(row.why)
		_closed(row)
		row.why = why
		return
	var path := "." if node == root else String(root.get_path_to(node))
	row.node = path
	row.title = "%s  %s" % [_tags(fields), path]
	if node is Node3D:
		row.at = (node as Node3D).global_position
	if fields.get("delete") == true:  # the node goes: what else the entry holds goes with it
		var under := own_nodes(root, node).size() - 1
		_op(row, {"op": "remove", "node": path}, "delete  %s (%s)%s" % [path, node.get_class(), " and the %d under it" % under if under > 0 else ""])
		return
	_wire_ops(row, node, path, fields, true)
	if _flat(fields) or node is Node2D or node is Control:
		_set_2d(row, node, path, fields)
	elif node is Node3D:
		_set_3d(row, root, node as Node3D, path, fields, ctx)
	else:
		for field: String in fields:
			if not (field in Patch.QUIET) and not (field in ["behaviors", "waypoints"]):
				_leave(row, field, "%s is no 3D, 2D or UI node" % node.get_class())


static func _set_3d(row: Dictionary, root: Node, node: Node3D, path: String, fields: Dictionary, ctx: Dictionary) -> void:
	var pos: Variant = _v3(fields.get("pos"))
	var rot: Variant = _v3(fields.get("rot_deg"))
	var sc: Variant = _scale(fields.get("scale"))
	if pos != null or rot != null or sc != null:
		var up := _up(node, ctx)
		if absf(up.basis.determinant()) < 1e-9:
			for field: String in ["pos", "rot_deg", "scale"]:
				if fields.get(field) != null:
					_leave(row, field, "a parent of the node has a zero scale")
		else:
			var moved: Dictionary = ctx.get_or_add("moved", {})
			var local: Transform3D = moved.get(node, node.transform)
			if rot != null or sc != null:
				var turn := _unscaled(up.basis).inverse() * Basis.from_euler((rot as Vector3) * (PI / 180.0)) if rot != null else _unscaled(local.basis)
				local.basis = turn * Basis.from_scale(sc if sc != null else Vector3(local.basis.x.length(), local.basis.y.length(), local.basis.z.length()))
			if pos != null:
				local.origin = up.affine_inverse() * (pos as Vector3)
				_line(row, "pos", node.global_position, pos)
			if rot != null:
				_line(row, "rot", node.global_rotation_degrees, rot)
			if sc != null:
				_line(row, "scale", node.scale, sc)
			moved[node] = local
			_op(row, {"op": "set", "node": path, "prop": "transform", "value": var_to_str(local)})
	if fields.get("hidden") is bool:
		_prop(row, node, path, "visible", not bool(fields.hidden), "visible")
	for field: String in ["energy", "range", "attenuation", "color", "shadow"]:
		if fields.get(field) == null:
			continue
		var kind := "omni_" if node is OmniLight3D else ("spot_" if node is SpotLight3D else "")
		if field in ["range", "attenuation"] and kind == "":
			_leave(row, field, "%s is for an OmniLight3D or a SpotLight3D, this is a %s" % [field, node.get_class()])
		elif not (node is Light3D):
			_leave(row, field, "%s is a light's, this is a %s" % [field, node.get_class()])
		else:
			_prop(row, node, path, kind + field if field in ["range", "attenuation"] else String(LIGHT_PROPS[field]), _light_value(field, fields[field]), field)
	for field: String in FLICKER:
		if fields.get(field) != null and node is Light3D:
			_prop(row, node, path, "metadata/handwave_" + field, _light_value(field, fields[field]), field)
		elif fields.get(field) != null:
			_leave(row, field, "flicker is a light's, this is a %s" % node.get_class())
	if fields.get("modulate") != null:
		if node is SpriteBase3D:
			_prop(row, node, path, "modulate", Color.from_string(str(fields.modulate), Color.WHITE), "modulate")
		else:
			_leave(row, "modulate", "modulate is a sprite's, a Node2D's or a Control's, this is a %s" % node.get_class())
	if fields.get("solid") is bool and not _solid(row, root, node, path, fields, {}):
		_leave(row, "solid", "")
		if fields.has("solid_box"):
			(row.left as Array).append("solid_box")


static func _set_2d(row: Dictionary, node: Node, path: String, fields: Dictionary) -> void:
	## A Node2D or a Control: its position moves by what the patch moved it from where it stands, so a parent's
	## offset and a Control's anchors keep working; rotation and scale are written whole.
	var flat := node is Node2D or node is Control
	var pos: Variant = fields.get("pos")
	var rot: Variant = fields.get("rot_deg")
	var sc: Variant = fields.get("scale")
	if pos != null:
		if flat and pos is Array and (pos as Array).size() >= 2:
			var to := Vector2(float(pos[0]), float(pos[1]))
			var at: Vector2 = node.get(&"global_position")
			_line(row, "pos", at, to)
			_op(row, {"op": "set", "node": path, "prop": "position", "value": var_to_str((node.get(&"position") as Vector2) + to - at)})
		else:
			_leave(row, "pos", "pos is [x, y] for a 2D or UI node")
	if rot != null:
		if flat and (rot is float or rot is int):
			_prop(row, node, path, "rotation", deg_to_rad(float(rot)), "rot (rad)")
		else:
			_leave(row, "rot_deg", "rot_deg is one number for a 2D or UI node")
	if sc != null:
		if flat and (sc is float or sc is int or (sc is Array and (sc as Array).size() >= 2)):
			_prop(row, node, path, "scale", Vector2(float(sc[0]), float(sc[1])) if sc is Array else Vector2.ONE * float(sc), "scale")
		else:
			_leave(row, "scale", "scale is [sx, sy] for a 2D or UI node")
	if fields.get("hidden") is bool and flat:
		_prop(row, node, path, "visible", not bool(fields.hidden), "visible")
	if fields.get("modulate") != null and flat:
		_prop(row, node, path, "modulate", Color.from_string(str(fields.modulate), Color.WHITE), "modulate")
	for field: String in ["energy", "range", "attenuation", "color", "shadow", "solid"] + FLICKER + ([] if flat else ["hidden", "modulate"]):
		if fields.get(field) != null:
			_leave(row, field, "%s is a 3D node's" % field)


static func _wire_ops(row: Dictionary, node: Node, path: String, fields: Dictionary, live: bool) -> Array:
	## A node's `behaviors` and `waypoints` as its two metadata entries; a behaviour field the node's own script
	## exports is that property too. `live`: the node is in the scene (else it is being added: the specs come back).
	var specs: Array = []
	if fields.has("behaviors"):
		var wire := _dict(fields.behaviors)
		var was: Variant = node.get_meta(Patch.Zones.BEHAVIOR, {}) if live else {}
		if not wire.is_empty():
			specs.append({"prop": "metadata/" + Patch.Zones.BEHAVIOR, "value": var_to_str(wire)})
			(row.lines as Array).append("wire  %s → %s" % [_wire(was), _wire(wire)])
			for info: Dictionary in (node.get_property_list() if live else []):
				var exported := PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_EDITOR
				if int(info.usage) & exported == exported and wire.has(info.name) and typeof(wire[info.name]) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]:
					specs.append({"prop": String(info.name), "value": var_to_str(wire[info.name])})
					(row.lines as Array).append("%s  %s → %s  (its script exports it)" % [info.name, _show(node.get(info.name)), _show(wire[info.name])])
		elif live and node.has_meta(Patch.Zones.BEHAVIOR):
			_op(row, {"op": "unset", "node": path, "prop": "metadata/" + Patch.Zones.BEHAVIOR}, "wire  %s → none" % _wire(was))
	if fields.has("waypoints"):
		var points: Array = Patch.Zones.points(fields.waypoints)
		var had: int = Patch.Zones.points(node.get_meta(Patch.Zones.WAYPOINTS, [])).size() if live else 0
		if not points.is_empty():
			specs.append({"prop": "metadata/" + Patch.Zones.WAYPOINTS, "value": var_to_str(points)})
			(row.lines as Array).append("path  %d → %d point%s (world)" % [had, points.size(), "" if points.size() == 1 else "s"])
		elif live and node.has_meta(Patch.Zones.WAYPOINTS):
			_op(row, {"op": "unset", "node": path, "prop": "metadata/" + Patch.Zones.WAYPOINTS}, "path  %d → 0 points" % had)
	if live:
		for spec: Dictionary in specs:
			_op(row, spec.merged({"op": "set", "node": path}))
	return specs


static func _solid(row: Dictionary, root: Node, node: Node, path: String, fields: Dictionary, ctx: Dictionary) -> bool:
	## `solid` onto a node. true: a StaticBody3D child named Collider with one CollisionShape3D, a BoxShape3D the size
	## of `solid_box` (the box of the node's meshes in its own space, which the game measures); a node that has a
	## collider of its own in this scene gets its shapes on again. false: its shapes in this scene are disabled.
	var under: Array = own_nodes(root, node).filter(func(n: Node) -> bool: return n != node) if node != null else []
	var shapes := under.filter(func(n: Node) -> bool: return n is CollisionShape3D)
	if fields.solid == false:
		for shape: Node in shapes:
			_prop(row, shape, String(root.get_path_to(shape)), "disabled", true, "solid: " + String(shape.name) + " disabled")
		if shapes.is_empty():
			(row.notes as Array).append("solid=false: no CollisionShape3D of it is in this scene (an instanced scene keeps its own: turn it off there)")
		return not shapes.is_empty()
	if under.any(func(n: Node) -> bool: return n is PhysicsBody3D or n is CollisionShape3D):
		for shape: Node in shapes:
			if (shape as CollisionShape3D).disabled:
				_prop(row, shape, String(root.get_path_to(shape)), "disabled", false, "solid: " + String(shape.name) + " disabled")
		(row.notes as Array).append("solid: it has a collider of its own in this scene, so no second one is made")
		return true
	var box: Variant = fields.get("solid_box")
	if not (box is Array and (box as Array).size() == 6):
		(row.notes as Array).append("solid: the entry has no solid_box (nothing measured the node). Turn Solid on on its card in the game, or add a collider by hand")
		return false
	var name := _free_name(node, path, SOLID_NODE, ctx)
	var size := Vector3(maxf(float(box[3]), 0.02), maxf(float(box[4]), 0.02), maxf(float(box[5]), 0.02))
	var mid := Vector3(float(box[0]), float(box[1]), float(box[2]))
	_op(row, {"op": "add", "parent": path, "name": name, "type": "StaticBody3D", "props": []}, "solid  + %s (StaticBody3D, a box %s)" % [name, _show(size)])
	_op(row, {"op": "add", "parent": name if path == "." else path + "/" + name, "name": "Shape", "type": "CollisionShape3D", "props":
			([{"prop": "transform", "value": var_to_str(Transform3D(Basis.IDENTITY, mid))}] if mid.length() > 0.0005 else [])
			+ [{"prop": "shape", "new": {"type": "BoxShape3D", "props": {"size": var_to_str(size)}}}]})
	return true


static func _read_add(root: Node, row: Dictionary, ctx: Dictionary) -> void:
	var entry: Dictionary = _dict(row.value)
	var cat := str(entry.get("cat", "light"))
	var id := str(entry.get("id", "new"))
	var pos: Vector3 = _v3(entry.get("pos")) if _v3(entry.get("pos")) != null else Vector3.ZERO
	row.title = "add %s  %s" % [cat, id]
	row.at = pos
	if row.get("baked") == true:
		_closed(row)
		row.why = "a builder script baked this scene: add it in the builder, the next bake writes over the scene"
		return
	var parent := root
	var own := own_nodes(root)
	for name: String in PARENTS.get(cat, []):
		var found := own.filter(func(node: Node) -> bool: return String(node.name) == name)
		if not found.is_empty():
			parent = found[0]
			break
	var under := "." if parent == root else String(root.get_path_to(parent))
	var up := (ctx.get("moved", {}).get(parent, (parent as Node3D).transform) as Transform3D) if parent is Node3D else Transform3D.IDENTITY
	up = _up(parent, ctx) * up if parent is Node3D else up
	if absf(up.basis.determinant()) < 1e-9:
		row.why = "%s, where it would go, has a zero scale" % under
		return
	var rot: Vector3 = _v3(entry.get("rot_deg")) if _v3(entry.get("rot_deg")) != null else Vector3.ZERO
	var sc: Vector3 = _scale(entry.get("scale")) if _scale(entry.get("scale")) != null else Vector3.ONE
	var local := Transform3D(_unscaled(up.basis).inverse() * Basis.from_euler(rot * (PI / 180.0)) * Basis.from_scale(sc), up.affine_inverse() * pos)
	var props: Array = [{"prop": "transform", "value": var_to_str(local)}]
	var op := {"op": "add", "parent": under, "props": props}
	var extra: Array = []  # what goes under it
	if cat == "light":
		var kind := "spot" if entry.get("type") == "spot" else "omni"
		op.merge({"name": _free_name(parent, under, str(entry.get("name", "Light_" + id)), ctx), "type": "SpotLight3D" if kind == "spot" else "OmniLight3D"})
		props.append({"prop": "light_color", "value": var_to_str(Color.from_string(str(entry.get("color", "#ffffff")), Color.WHITE))})
		props.append({"prop": "light_energy", "value": var_to_str(float(entry.get("energy", 1.0)))})
		if entry.get("shadow") == true:
			props.append({"prop": "shadow_enabled", "value": "true"})
		props.append({"prop": kind + "_range", "value": var_to_str(float(entry.get("range", 5.0)))})
		props.append({"prop": kind + "_attenuation", "value": var_to_str(float(entry.get("attenuation", 1.0)))})
		if entry.get("flicker") != null and float(entry.flicker) > 0.0:
			for field: String in FLICKER:
				if entry.get(field) != null:
					props.append({"prop": "metadata/handwave_" + field, "value": var_to_str(_light_value(field, entry[field]))})
		(row.lines as Array).append("+ %s  energy %s, range %s, colour %s%s" % [op.type, _show(entry.get("energy", 1.0)), _show(entry.get("range", 5.0)),
				str(entry.get("color", "#ffffff")), ", shadow" if entry.get("shadow") == true else ""])
	elif cat == "zone":
		var shape := str(entry.get("zone", "box"))
		var wire_id := str(_dict(entry.get("behaviors")).get("id", ""))
		op.merge({"name": _free_name(parent, under, str(entry.get("name", wire_id if wire_id != "" else "Zone_" + id)), ctx), "type": "Marker3D" if shape == "point" else "Area3D"})
		if shape != "point":
			var size: Vector3 = _v3(entry.get("zone_size")) if _v3(entry.get("zone_size")) != null else Vector3(2.0, 2.0, 2.0)
			var made := {"type": "SphereShape3D", "props": {"radius": var_to_str(float(entry.get("radius", 1.0)))}} if shape == "sphere" \
					else {"type": "BoxShape3D", "props": {"size": var_to_str(size)}}
			var lift: Array = [{"prop": "transform", "value": var_to_str(Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)))}] if shape == "box" else []
			extra.append({"op": "add", "parent": "", "name": "Shape", "type": "CollisionShape3D", "props": lift + [{"prop": "shape", "new": made}]})  # the box stands on the zone's pos, as it does in the game
		(row.lines as Array).append("+ %s zone (%s)%s" % [shape, op.type, "" if shape == "point" else (", radius %s" % _show(entry.get("radius", 1.0)) if shape == "sphere"
				else ", size %s" % _show(entry.get("zone_size", [2.0, 2.0, 2.0])))])
	else:
		var asset := str(entry.get("asset", ""))
		var ext := asset.get_extension().to_lower()
		if not asset.begins_with("res://") or not (ext in SCENES + TEXTURES) or not ResourceLoader.exists(asset):
			row.why = "%s is no scene, model or texture of this project%s" % [asset if asset != "" else "(no asset)",
					" (an actor with no asset comes from the game's adapter: add it by hand)" if cat == "actor" else ""]
			(row.lines as Array).append("+ %s at %s" % [asset, _show(pos)])
			return
		op["name"] = _free_name(parent, under, str(entry.get("name", entry.get("actor_id", asset.get_file().get_basename()))), ctx)
		if ext in TEXTURES:  # a sprite figure: a billboard that faces the camera about y
			op["type"] = "Sprite3D"
			props.append_array([{"prop": "billboard", "value": "2"}, {"prop": "texture", "load": asset}])
			(row.notes as Array).append("a sprite figure is added as a plain Sprite3D: give it the game's own actor scene or script")
		else:
			op["instance"] = asset
		if entry.get("ground") == true:
			(row.notes as Array).append("ground: y = %s is the floor under the foot. The game lifts the mesh onto it at run time; the scene holds the origin, so check the height" % _show(pos.y))
		(row.lines as Array).append("+ %s" % asset)
	var path := String(op.name) if under == "." else under + "/" + String(op.name)
	row.node = under
	(row.lines as Array).append("as %s, at %s%s%s" % [path, _show(pos), ", turned %s" % _show(rot) if rot != Vector3.ZERO else "", ", scale %s" % _show(sc) if sc != Vector3.ONE else ""])
	props.append_array(_wire_ops(row, null, path, entry, false))
	_op(row, op)
	for more: Dictionary in extra:
		more["parent"] = path
		_op(row, more)
	if cat == "prop" and entry.get("solid") == true:
		_solid(row, root, null, path, entry, ctx)


static func _read_swap(root: Node, row: Dictionary) -> void:
	var key := String(row.key)
	var asset := str(row.value)
	var node: Node = row.target
	row.title = "swap  %s" % key
	row.at = split_key(key).pos
	(row.lines as Array).append("→ %s" % asset)
	if node == null:
		row.why = "its node is not in this scene's file (moved, renamed or built at run time)"
	elif node.has_meta(&"src"):
		row.why = "a builder script baked this node: change the builder, the next bake writes over the scene"
	elif node.scene_file_path == "":
		row.why = "%s is no scene instance: there is no asset to swap" % root.get_path_to(node)
	elif root.is_editable_instance(node):
		row.why = "%s has editable children: what they override cannot be carried to another scene. Swap it by hand" % root.get_path_to(node)
	elif not asset.begins_with("res://") or not (asset.get_extension().to_lower() in SCENES) or not ResourceLoader.exists(asset):
		row.why = "%s is no scene or model of this project" % asset
	if node != null:
		row.node = String(root.get_path_to(node))
		row.title = "swap  %s" % row.node
		row.at = (node as Node3D).global_position if node is Node3D else row.at
		row.lines = ["swap  %s → %s" % [node.scene_file_path if node.scene_file_path != "" else node.get_class(), asset]]
	if row.why == "":
		_op(row, {"op": "swap", "node": row.node, "instance": asset})
		(row.notes as Array).append("the stand-in in the game was fitted to the old prop's height: check the scale after the swap")


static func _read_env(root: Node, row: Dictionary) -> void:
	## ambient_energy onto the scene's own Environment, sun_energy onto its first DirectionalLight3D.
	row.title = "environment"
	var probe := Apply.new()
	probe.set("_root", root)
	var env: Environment = probe.call("_environment", root)
	var suns := own_nodes(root).filter(func(node: Node) -> bool: return node is DirectionalLight3D)
	for field: String in _dict(row.value):
		var value := float(row.value[field]) if (row.value[field] is float or row.value[field] is int) else 0.0
		if field == "ambient_energy" and env != null:
			_op(row, {"op": "env", "prop": "ambient_light_energy", "value": var_to_str(value)}, "ambient  %s → %s" % [_show(env.ambient_light_energy), _show(value)])
		elif field == "sun_energy" and not suns.is_empty():
			_prop(row, suns[0], String(root.get_path_to(suns[0])), "light_energy", value, "sun (%s)" % suns[0].name)
		else:
			_leave(row, field, "the scene has no Environment of its own" if field == "ambient_energy" else ("the scene has no DirectionalLight3D" if field == "sun_energy"
					else "%s has no place in a scene" % field))


# --- rows into the scene, and out of the file

static func request(root: Node, rows: Array) -> Dictionary:
	## Several rows as one request for apply.gd: {ops, spans (a row's id -> [first, one past its last operation])}.
	## The rows are read again together, so a node under a node that this request also moves lands on its world
	## place, and two adds do not take one name.
	var ctx := {}
	var ops: Array = []
	var spans := {}
	var sorted: Array = []
	for i in rows.size():
		sorted.append([_rank(root, rows[i]), i])
	sorted.sort()  # by rank, then as the rows came
	for at: Array in sorted:
		var row: Dictionary = rows[at[1]]
		read(root, row, ctx)
		spans[row.id] = [ops.size(), ops.size() + (row.ops as Array).size()]
		ops.append_array(row.ops)
	return {"ops": ops, "spans": spans}


static func _rank(root: Node, row: Dictionary) -> int:
	## Where a row goes in a request: by its part, a delete last, and a `set` of a node before those of the nodes
	## under it (a node's local transform is worked out through its parent's new one).
	var part := ORDER.size() if row.part == "set" and _dict(row.value).get("delete") == true else ORDER.find(row.part)
	var node: Variant = row.get("target")
	return part * 1000 + (String(root.get_path_to(node)).count("/") + 1 if node is Node and node != root else 0)


static func apply(ur: Object, root: Node, rows: Array, action := "handwave.gd: scene edits") -> Dictionary:
	## The rows that can be applied, into the open scene as one undo action: {applied (rows), refused ([{row,
	## message}]), ops}. A row the scene refuses is left out and named, and the rest is tried again: one bad entry
	## does not hold the others back. Nothing is taken out of the patch here: prune() does that for `applied`.
	var todo: Array = rows.filter(func(row: Dictionary) -> bool: return row.why == "")
	var refused: Array = []
	while not todo.is_empty():
		var req := request(root, todo)
		var late: Array = todo.filter(func(row: Dictionary) -> bool: return row.why != "")
		for row: Dictionary in late:
			refused.append({"row": row, "message": String(row.why)})
			todo.erase(row)
		if not late.is_empty():
			continue
		var got: Dictionary = Apply.new().run(ur, root, req.ops, action)
		if got.ok:
			return {"applied": todo, "refused": refused, "ops": int(got.ops)}
		var at := String(got.message).get_slice(" ", 1).to_int() - 1  # "operation 3 (set): ..."
		var bad: Array = todo.filter(func(row: Dictionary) -> bool: return at >= int(req.spans[row.id][0]) and at < int(req.spans[row.id][1]))
		if bad.is_empty():
			bad = todo.duplicate()  # no operation named: none of it went in
		for row: Dictionary in bad:
			refused.append({"row": row, "message": String(got.message)})
			todo.erase(row)
	return {"applied": [], "refused": refused, "ops": 0}


static func prune(dir: String, rows: Array, discard := false) -> Dictionary:
	## Takes rows out of handwave_patch.json: {ok, message, snapshot, rev}. After an Apply a `set` keeps the fields
	## the scene could not take (row.left); a Discard takes the whole entry. A scene left with no entry goes too.
	## The file is read now and kept in history/ first, and every other entry is written back as it was.
	var patch := Patch.new(dir)
	if not patch.read():
		return {"ok": false, "message": "handwave_patch.json is not there, or is being written: nothing was taken out. Refresh and try again", "snapshot": "", "rev": 0}
	var snapshot := _snapshot(dir, patch.doc, String((rows[0] as Dictionary).scene) if not rows.is_empty() else "")
	if snapshot == "":
		return {"ok": false, "message": "the patch could not be kept in %s: nothing was taken out" % dir.path_join(HISTORY), "snapshot": "", "rev": 0}
	for row: Dictionary in rows:
		var section := patch.section(String(row.scene))
		var key := String(row.key)
		var left: Array = [] if discard else row.get("left", [])
		match String(row.part):
			"set":
				var entry := _dict(_dict(section.get("set")).get(key))
				for field: String in entry.keys():
					if not (field in left) and not (field in Patch.QUIET):
						entry.erase(field)
				if Patch.bare(entry):
					_dict(section.get("set")).erase(key)
			"add":
				section["add"] = _list(section.get("add")).filter(func(add: Variant) -> bool: return str(_dict(add).get("id", "")) != key)
			"swap":
				_dict(section.get("swap")).erase(key)
			"env":
				for field: String in _dict(section.get("env")).keys():
					if not (field in left):
						_dict(section.get("env")).erase(field)
		if not section.is_empty() and count(section) == 0:
			patch.clear_scene(String(row.scene))
	var err := _write(dir, patch.doc)
	return {"ok": err == OK, "message": "" if err == OK else "handwave_patch.json could not be written (error %d)" % err, "snapshot": snapshot, "rev": int(patch.doc.rev)}


static func _write(dir: String, doc: Dictionary) -> Error:
	## The patch, whole, by the file protocol: the next rev, .tmp then rename under the lock.
	doc["rev"] = int(doc.get("rev", 0)) + 1
	doc["by"] = WRITER
	return Pins.write_atomic(dir.path_join(Patch.FILE), JSON.stringify(doc, "  ", false))


static func _snapshot(dir: String, doc: Dictionary, scene: String) -> String:
	## The patch file as it is, copied into history/ under the name `handwave.py clear` gives it. "": not copied.
	var from := patch_path(dir)
	if not FileAccess.file_exists(from):
		return "-"  # nothing to keep
	var slug := RegEx.create_from_string("[^a-z0-9]+").sub(scene.to_lower(), "-", true).trim_prefix("-").trim_suffix("-")
	var to := dir.path_join(HISTORY).path_join("handwave_patch_rev%d_%s.json" % [int(doc.get("rev", 0)), slug if slug != "" else "scene"])
	if FileAccess.file_exists(to):  # never over an older snapshot
		to = to.trim_suffix(".json") + "_%s.json" % Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	return to if DirAccess.copy_absolute(from, to) == OK else ""


# --- a folder or a .zip from another machine

static func import_bundle(from: String, dir: String) -> Dictionary:
	## Merges a handwave folder, a .zip of one, or one annotations.json or handwave_patch.json (a snapshot of
	## history/ too) into this project's folder: {ok, message, pins, pictures, edits, files, skipped}. Nothing of
	## this project is lost: a pin keeps its number when it is free and gets the next one when it is not (with its
	## picture), a pin or an add that is here already is not taken twice, an add gets the next free id, and a `set`
	## joins its key's entry. The patch is kept in history/ first.
	var out := {"ok": false, "message": "", "pins": 0, "pictures": 0, "edits": 0, "files": 0, "skipped": 0}
	var renumbered: PackedStringArray = []
	var bundle := _open(from)
	if bundle.has("error"):
		out.message = bundle.error
		return out
	if from.simplify_path() == dir.simplify_path():
		out.message = "that is this project's own handwave folder"
		return out
	var read: Callable = bundle.read
	var files: Array = bundle.files
	var docs := {}  # "pins" / "scenes" -> the bundle's document: a folder's two files by their names, one .json by what it holds
	for file: String in ([files[0]] if bundle.get("single") == true else ["annotations.json", Patch.FILE, Patch.LEGACY_FILE].filter(func(name: String) -> bool: return name in files)):
		var json := JSON.new()  # an instance: a file that is no JSON must not print an error
		var doc: Variant = json.data if json.parse((read.call(file) as PackedByteArray).get_string_from_utf8()) == OK else null
		for part: String in ["pins", "scenes"]:
			if doc is Dictionary and typeof((doc as Dictionary).get(part)) == (TYPE_ARRAY if part == "pins" else TYPE_DICTIONARY) and not docs.has(part):
				docs[part] = doc
	if docs.is_empty():
		out.message = "%s holds no annotations.json and no handwave_patch.json" % from
		return out
	Pins.guard(dir)
	if docs.has("pins"):
		var store := Pins.new(dir)
		if not store.begin():  # the file's lock, and the file as it is now: a pin the game or an agent writes meanwhile waits, and is kept
			store.end(false)
			out.message = "annotations.json is being written: nothing was imported. Import again"
			return out
		var archive: Variant = Pins.read_json(store.archive_path()).get("doc") if FileAccess.file_exists(store.archive_path()) else null
		var held: Array = store.pins + (_list((archive as Dictionary).get("pins")) if archive is Dictionary else [])
		var taken := held.map(func(pin: Variant) -> int: return int(_dict(pin).get("id", 0)))
		var top := int((taken + _list(docs.pins.pins).map(func(pin: Variant) -> int: return int(_dict(pin).get("id", 0))) + [0]).max())  # a new number is past every number of both
		var known := held.map(func(pin: Variant) -> String: return _pin_mark(_dict(pin)))
		for theirs: Variant in docs.pins.pins:
			if not (theirs is Dictionary) or _pin_mark(theirs) in known:
				out.skipped += 1 if theirs is Dictionary else 0
				continue
			var pin: Dictionary = (theirs as Dictionary).duplicate(true)
			var id := int(pin.get("id", 0))
			if id <= 0 or id in taken:
				top += 1
				renumbered.append("pin #%d of the bundle is #%d here" % [id, top])
				id = top
			pin["id"] = id
			taken.append(id)
			var picture := String(pin.get("image", "")) if pin.get("image") is String else ""
			if picture != "" and picture in files:
				var to := "pins/pin-%03d.%s" % [id, picture.get_extension() if picture.get_extension() != "" else "png"]
				if _store(dir.path_join(to), read.call(picture)):
					pin["image"] = to
					out.pictures += 1
			store.pins.append(pin)
			out.pins += 1
		if store.end(int(out.pins) > 0) != OK:
			out.message = "annotations.json could not be written"
			return out
	if docs.has("scenes"):
		var patch := Patch.new(dir)
		if FileAccess.file_exists(patch_path(dir)) and not patch.read():
			out.message = "handwave_patch.json is being written: its edits were not merged. Import again"
			return out
		if _snapshot(dir, patch.doc, "import") == "":
			out.message = "the patch could not be kept in %s: its edits were not merged" % dir.path_join(HISTORY)
			return out
		for scene_key: String in docs.scenes.scenes:
			var theirs := _dict(docs.scenes.scenes[scene_key]).duplicate(true)
			var mine := patch.section(scene_key)
			var have := _list(mine.get("add")).map(func(add: Variant) -> String: return _add_mark(_dict(add)))
			var fresh := {"set": {}, "add": [], "swap": {}, "env": {}}  # what of it this project does not hold yet
			var seen := _list(theirs.get("add")).size() + _dict(theirs.get("env")).size()
			for add: Variant in _list(theirs.get("add")):
				if add is Dictionary and not (_add_mark(add) in have):
					fresh.add.append(add)
			for part: String in ["set", "swap"]:
				for key: String in _dict(theirs.get(part)):
					var value: Variant = theirs[part][key]
					var held: Variant = _dict(mine.get(part)).get(key)
					if key.begins_with("add:") or typeof(value) != (TYPE_DICTIONARY if part == "set" else TYPE_STRING):
						continue  # it names an add of the other folder by its id there, or it is no entry
					seen += 1
					if held == value or (part == "set" and held is Dictionary and (value as Dictionary).keys().all(func(field: String) -> bool: return held.has(field) and held[field] == value[field])):
						continue
					fresh[part][key] = value
			for field: String in _dict(theirs.get("env")):
				if not _dict(mine.get("env")).has(field) or mine.env[field] != theirs.env[field]:
					fresh.env[field] = theirs.env[field]
			var came := (fresh.set as Dictionary).size() + (fresh.add as Array).size() + (fresh.swap as Dictionary).size() + (fresh.env as Dictionary).size()
			out.skipped += seen - came
			out.edits += came
			patch.merge_section(scene_key, fresh)
		if int(out.edits) > 0 and _write(dir, patch.doc) != OK:
			out.message = "handwave_patch.json could not be written"
			return out
	for file: String in files:
		if BUNDLE_FOLDERS.any(func(folder: String) -> bool: return file.begins_with(folder)) and not FileAccess.file_exists(dir.path_join(file)):
			out.files += 1 if _store(dir.path_join(file), read.call(file)) else 0
	out.ok = true
	out.message = "imported %d pin%s (%d picture%s), %d edit%s, %d other file%s%s" % [out.pins, "" if out.pins == 1 else "s", out.pictures, "" if out.pictures == 1 else "s",
			out.edits, "" if out.edits == 1 else "s", out.files, "" if out.files == 1 else "s", "; %d already here" % out.skipped if int(out.skipped) > 0 else ""]
	if not renumbered.is_empty():
		out.message += ". Its number was taken: " + ", ".join(renumbered)
	return out


static func _open(from: String) -> Dictionary:
	## {files (paths below the bundle's top, with "/"), read (a path -> its bytes)} of a folder, a .zip or one .json,
	## or {error}. A path that would leave the folder ("..", an absolute one) is not listed.
	var files: Array = []
	if DirAccess.dir_exists_absolute(from):
		_list_files(from, "", files)
		return {"files": files, "read": func(file: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(from.path_join(file))}
	if not FileAccess.file_exists(from):
		return {"error": "%s is not there" % from}
	if from.get_extension().to_lower() == "json":
		return {"files": [from.get_file()], "single": true, "read": func(_file: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(from)}
	var zip := ZIPReader.new()
	if zip.open(from) != OK:
		return {"error": "%s is no folder, no .zip and no .json" % from}
	var top := "?"  # the folder inside the .zip that holds the two files: "" or "name/", the shallowest
	var all := zip.get_files()
	for name: String in all:
		var base := name.get_base_dir() + "/" if name.get_base_dir() != "" else ""
		if name.get_file() in ["annotations.json", Patch.FILE, Patch.LEGACY_FILE] and (top == "?" or base.length() < top.length()):
			top = base
	for name: String in all:
		var file := name.trim_prefix(top)
		if name.begins_with(top) and not name.ends_with("/") and not file.is_absolute_path() and not (".." in file.split("/")) and not file.contains("\\"):
			files.append(file)
	return {"files": files, "read": func(file: String) -> PackedByteArray: return zip.read_file(top + file)}


static func _list_files(base: String, under: String, out: Array) -> void:
	for name: String in DirAccess.get_files_at(base.path_join(under)):
		out.append(under + name)
	for name: String in DirAccess.get_directories_at(base.path_join(under)):
		if name in ["pins", "captures"] or under != "":
			_list_files(base, under + name + "/", out)


static func _store(to: String, bytes: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var file := FileAccess.open(to, FileAccess.WRITE)
	if file == null or bytes.is_empty():
		return false
	file.store_buffer(bytes)
	file.close()
	return true


static func _pin_mark(pin: Dictionary) -> String:
	## What makes two pins one pin, whatever their numbers: when, what it says, where.
	return "%s|%s|%s|%s" % [pin.get("time", ""), pin.get("note", ""), _dict(pin.get("scene")).get("key", ""), _dict(pin.get("hit")).get("position", "")]


static func _add_mark(add: Dictionary) -> String:
	var rest := add.duplicate()
	rest.erase("id")
	return JSON.stringify(rest, "", true)


# --- small things

static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _list(value: Variant) -> Array:
	return value if value is Array else []


static func _v3(value: Variant) -> Variant:
	return Vector3(float(value[0]), float(value[1]), float(value[2])) if value is Array and (value as Array).size() == 3 else null


static func _scale(value: Variant) -> Variant:
	return Vector3.ONE * float(value) if value is float or value is int else _v3(value)


static func _flat(fields: Dictionary) -> bool:
	## The entry is a Node2D's or a Control's: pos [x, y], rot_deg a number, or scale [sx, sy].
	var pos: Variant = fields.get("pos")
	var sc: Variant = fields.get("scale")
	return (pos is Array and (pos as Array).size() == 2) or fields.get("rot_deg") is float or fields.get("rot_deg") is int or (sc is Array and (sc as Array).size() == 2)


static func _unscaled(basis: Basis) -> Basis:
	return Basis(basis.x / (basis.x.length() if basis.x.length() > 0.0 else 1.0), basis.y / (basis.y.length() if basis.y.length() > 0.0 else 1.0),
			basis.z / (basis.z.length() if basis.z.length() > 0.0 else 1.0))


static func _up(node: Node, ctx: Dictionary) -> Transform3D:
	## The world transform of a node's parent, through what this request has moved already.
	var moved: Dictionary = ctx.get("moved", {})
	var up := Transform3D.IDENTITY
	var at := node
	while at is Node3D and not (at as Node3D).top_level and at.get_parent() is Node3D:
		at = at.get_parent()
		up = (moved.get(at, (at as Node3D).transform) as Transform3D) * up
	return up


static func _free_name(parent: Node, under: String, want: String, ctx: Dictionary) -> String:
	## A name no child of `parent` has, and none this request has given under it.
	var taken: Array = ctx.get_or_add("names", {}).get_or_add(under, [])
	var base := RegEx.create_from_string("[.:@/\"%]").sub(want, "_", true)
	base = base if base != "" else "Node"
	var name := base
	var n := 2
	while (parent != null and parent.has_node(NodePath(name))) or name in taken:
		name = "%s%d" % [base, n]
		n += 1
	taken.append(name)
	return name


static func _light_value(field: String, value: Variant) -> Variant:
	if field == "color":
		return Color.from_string(str(value), Color.WHITE)
	return bool(value) if field == "shadow" else (str(value) if field == "flicker_style" else float(value))


static func _op(row: Dictionary, op: Dictionary, line := "") -> void:
	(row.ops as Array).append(op)
	if line != "":
		(row.lines as Array).append(line)


static func _prop(row: Dictionary, node: Node, path: String, prop: String, value: Variant, label: String) -> void:
	## One property of a node in the scene: the operation, and its line with the value it has now.
	var meta := StringName(prop.trim_prefix("metadata/"))
	var was: Variant = (node.get_meta(meta) if node.has_meta(meta) else null) if prop.begins_with("metadata/") else node.get(prop)
	_op(row, {"op": "set", "node": path, "prop": prop, "value": var_to_str(value)}, "%s  %s → %s" % [label, _show(was), _show(value)])


static func _line(row: Dictionary, label: String, was: Variant, to: Variant) -> void:
	(row.lines as Array).append("%s  %s → %s" % [label, _show(was), _show(to)])


static func _leave(row: Dictionary, field: String, reason: String) -> void:
	(row.left as Array).append(field)
	if reason != "":
		(row.notes as Array).append("%s stays in the patch: %s" % [field, reason])


static func _tags(fields: Dictionary) -> String:
	## What a `set` does, in a word or two: move, light, wire, hide, solid, delete.
	if fields.get("delete") == true:
		return "delete"
	var tags: PackedStringArray = []
	for tag: Array in [["move", ["pos", "rot_deg", "scale"]], ["light", ["energy", "range", "attenuation", "color", "shadow"] + FLICKER], ["wire", ["behaviors", "waypoints"]],
			["hide", ["hidden"]], ["solid", ["solid"]], ["tint", ["modulate"]]]:
		if (tag[1] as Array).any(func(field: String) -> bool: return fields.has(field)):
			tags.append(tag[0])
	return " + ".join(tags) if not tags.is_empty() else "set"


static func _wire(value: Variant) -> String:
	## A behaviour as words: role door, id cellar, action open, target Lights/BarLamp.
	var fields := _dict(value)
	if fields.is_empty():
		return "none"
	var words: PackedStringArray = []
	for field: String in fields:
		words.append("%s %s" % ["action" if field == "event" else field, _show(fields[field])])
	return ", ".join(words)


static func _show(value: Variant) -> String:
	## A value as a person reads it: three decimals at most, a vector in brackets, a colour as #rrggbb.
	if value is float or value is int:
		var text := String.num(snappedf(float(value), 0.001), 3).trim_suffix(".0")
		return "0" if text == "-0" else text
	if value is Vector3:
		return "(%s, %s, %s)" % [_show(value.x), _show(value.y), _show(value.z)]
	if value is Vector2:
		return "(%s, %s)" % [_show(value.x), _show(value.y)]
	if value is Color:
		return "#" + (value as Color).to_html((value as Color).a < 1.0)
	if value is Array:
		return "(%s)" % ", ".join(PackedStringArray((value as Array).map(func(v: Variant) -> String: return _show(v))))
	if value is Dictionary:
		return JSON.stringify(value)
	return "none" if value == null else str(value)

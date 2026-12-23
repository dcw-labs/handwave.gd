extends RefCounted
## Handwave's live patch: handwave_patch.json, read and written by the gizmo and by an agent's
## addons/handwave_gd/cli/patch.py. Per scene: `set` (absolute values on a keyed node), `add` (a light, a prop or an actor), `swap` (another
## asset in a keyed prop's place), `env` (ambient, sun). Nothing here writes a builder or a .tscn: every change keeps the
## node's original values, so removing an entry (or the file) puts the node back within one poll, with no restart.
## A `set` also names a Node2D or a Control (by its canvas key): pos [x, y], rot_deg (a number), scale [sx, sy],
## modulate "#rrggbbaa". `delete: true` on a `set` takes a built node out of the game (hidden, its process and its
## collisions off) until the entry goes; `promote` then removes it from its .tscn.
## v0.4: an `add` with cat "zone" is a trigger volume or a point (handwave_zones.gd); `behaviors` (a dictionary) and
## `waypoints` ([[x, y, z], ...]) on a `set` or an `add` are a node's gameplay metadata, kept on the node as meta
## handwave_behavior and handwave_waypoints.
## v0.4.2: the first touch of a node's pos, rot_deg or scale keeps its transform as it stood, and a field that leaves the
## entry gives exactly that back. One piece of a batch (a key with #i) is written from its kept instance transform each
## time; `hidden` or `delete` on it folds that piece away. `solid` asks HandwaveAdapter.set_solid for a collider.
## v0.5: merge_section() joins a whole section to a scene's (a proposal the person accepted).
## The file protocol is the pins' (handwave_pins.gd): .tmp then rename under a .lock, a `rev` that only goes up, a
## change seen by the file's text. A save first takes in what another writer put in the file since we read it.

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Src := preload("res://addons/handwave_gd/handwave_src.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")
const Meter := preload("res://addons/handwave_gd/handwave_light.gd")
const Zones := preload("res://addons/handwave_gd/handwave_zones.gd")

const FILE := "handwave_patch.json"
const LEGACY_FILE := "stagehand_patch.json"
const FIELDS := ["pos", "rot_deg", "scale", "hidden", "energy", "range", "attenuation", "color", "shadow", "modulate", "flicker", "flicker_hz", "flicker_style", "delete", "behaviors", "waypoints", "solid"]
const XFORM := ["pos", "rot_deg", "scale"]  # the fields a kept transform gives back exactly
const QUIET := ["src", "note", "solid_box"]  # fields that say something about an entry and change nothing: an entry with these alone is empty
const DELETED := &"handwave_deleted"  # on a node a `set` deletes: what it was ({visible, process_mode, bodies}), to give back
const WRITER := "matt-runtime"

var dir := ""
var doc := {"version": 1, "rev": 0, "by": WRITER, "scenes": {}}
var orphans: Array[Dictionary] = []  # set / swap keys of this scene that no node has: [{key, near (a key or "")}]
var merged := 0  # scenes another writer's file gave our last save
var _seen := 0  # the hash of the file's text as last read or written (0: no file)
var _mtime := -1  # the file's modified time when its text was last compared: an idle poll is one stat, no read
var _own_rev := -1  # the rev of our own last write: a poll that reads it back is an echo
var _original := {}  # scene key -> {patch key -> {node (its instance id), fields {field -> value}, xf (its transform as first touched)}}
var _env_original := {}  # scene key -> {field -> value}
var _made := {}  # scene key -> {add id or "swap:<key>" -> node}
var _hidden_for_swap := {}  # scene key -> {patch key -> [node's instance id, was visible]}


func _init(out_dir := "") -> void:
	dir = out_dir if out_dir != "" else Pins.default_dir()
	read()


func path() -> String:
	return dir.path_join(FILE)


func _read_path() -> String:
	var primary := path()
	if FileAccess.file_exists(primary):
		return primary
	var legacy := dir.path_join(LEGACY_FILE)
	return legacy if FileAccess.file_exists(legacy) else primary


func read() -> bool:
	## Reads the file into doc. False when it is missing (doc is then empty), locked or half-written (doc stays, and
	## the next poll looks again). A file whose rev went down is still read, with a warning: the file is the truth.
	var target := _read_path()
	if not FileAccess.file_exists(target):
		doc = {"version": 1, "rev": int(doc.get("rev", 0)), "by": WRITER, "scenes": {}}
		_seen = 0
		return false
	var got := Pins.read_json(target)
	var loaded: Variant = got.get("doc")
	if not (loaded is Dictionary) or not ((loaded as Dictionary).get("scenes") is Dictionary):
		return false
	if int((loaded as Dictionary).get("rev", 0)) < int(doc.get("rev", 0)) and int(got.hash) != _seen:
		push_warning("handwave.gd: %s went back from rev %d to %d" % [target.get_file(), int(doc.get("rev", 0)), int((loaded as Dictionary).get("rev", 0))])
	doc = loaded
	doc.rev = int(doc.get("rev", 0))
	_seen = int(got.hash)
	return true


func poll() -> bool:
	## True when the file changed under us and it is not our own write: doc is then the new one, to apply.
	var target := _read_path()
	if not FileAccess.file_exists(target):
		if _seen == 0:
			return false
		var had := not (doc.scenes as Dictionary).is_empty()
		read()  # the file was deleted: everything goes back
		return had
	if Pins.quiet(target, _mtime) or Pins.locked(target):
		return false
	var stamp := int(FileAccess.get_modified_time(target))
	if FileAccess.get_file_as_string(target).hash() == _seen:
		_mtime = stamp
		return false
	if not read():
		return false  # half a file: look again next tick
	_mtime = stamp
	return int(doc.rev) != _own_rev


func save() -> Error:
	## Writes doc with the next rev. What another writer put in the file since we read it is taken in first: its scenes
	## we do not hold are kept, and the rev goes past its rev. A scene both hold is ours (the edit Matt just made).
	merged = 0
	if FileAccess.file_exists(path()) and not Pins.locked(path()) and FileAccess.get_file_as_string(path()).hash() != _seen:
		var theirs: Variant = Pins.read_json(path()).get("doc")
		if theirs is Dictionary and (theirs as Dictionary).get("scenes") is Dictionary:
			for key: String in (theirs as Dictionary).scenes:
				if not (doc.scenes as Dictionary).has(key):
					(doc.scenes as Dictionary)[key] = (theirs as Dictionary).scenes[key]
					merged += 1
			doc.rev = maxi(int(doc.get("rev", 0)), int((theirs as Dictionary).get("rev", 0)))
	doc.rev = int(doc.get("rev", 0)) + 1
	doc.by = WRITER
	var text := JSON.stringify(doc, "  ", false)
	var err := Pins.write_atomic(path(), text)
	if err == OK:
		_own_rev = int(doc.rev)
		_seen = text.hash()
	return err


func section(scene_key: String, make := false) -> Dictionary:
	var scenes: Dictionary = doc.scenes
	if not scenes.has(scene_key):
		if not make:
			return {}
		scenes[scene_key] = {"set": {}, "add": [], "swap": {}, "env": {}}
	var sec: Dictionary = scenes[scene_key]
	for part: String in ["set", "swap", "env"]:
		if make and not (sec.get(part) is Dictionary):
			sec[part] = {}
	if make and not (sec.get("add") is Array):
		sec["add"] = []
	return sec


func count(scene_key: String) -> int:
	var sec := section(scene_key)
	return (sec.get("set", {}) as Dictionary).size() + (sec.get("add", []) as Array).size() + (sec.get("swap", {}) as Dictionary).size() \
			+ (sec.get("env", {}) as Dictionary).size()


func deleted(scene_key: String) -> PackedStringArray:
	## The keys of this scene's `set` entries that delete their node.
	var out: PackedStringArray = []
	var sets: Dictionary = section(scene_key).get("set", {})
	for key: String in sets:
		if sets[key] is Dictionary and (sets[key] as Dictionary).get("delete") == true:
			out.append(key)
	return out


func restore_deleted(scene_key: String) -> int:
	## Takes `delete` out of every `set` of the scene (an entry left empty goes too). Returns how many.
	var sets: Dictionary = section(scene_key).get("set", {})
	var keys := deleted(scene_key)
	for key: String in keys:
		(sets[key] as Dictionary).erase("delete")
		if bare(sets[key]):
			sets.erase(key)
	return keys.size()


static func bare(entry: Dictionary) -> bool:
	## The entry changes nothing any more: it is empty, or holds only what describes it (QUIET).
	return entry.keys().all(func(field: String) -> bool: return field in QUIET)


func instance_shown(scene_key: String, key: String, whole := Transform3D.IDENTITY) -> Variant:
	## The transform a batch piece has when it shows: the one it was built with, with the entry's fields on it.
	## null for a piece the patch never touched (its live transform is the answer).
	var kept: Dictionary = (_original.get(scene_key, {}) as Dictionary).get(key, {})
	if not (kept.get("xf") is Transform3D):
		return null
	var fields: Dictionary = ((section(scene_key).get("set", {}) as Dictionary).get(key, {}) as Dictionary).duplicate()
	fields.erase("hidden")
	fields.erase("delete")
	return instance_xf(kept.xf, fields, whole)


func is_patched(scene_key: String, key: String) -> bool:
	var sec := section(scene_key)
	return (sec.get("set", {}) as Dictionary).has(key) or (sec.get("swap", {}) as Dictionary).has(key)


# --- Edits (the overlay calls these, then apply() and save())

func set_fields(scene_key: String, key: String, fields: Dictionary) -> void:
	var sets: Dictionary = section(scene_key, true).set
	var entry: Dictionary = sets.get(key, {})
	entry.merge(fields, true)
	sets[key] = entry


func add_entry(scene_key: String, entry: Dictionary) -> String:
	var adds: Array = section(scene_key, true).add
	var n := 1
	var taken := adds.map(func(a: Dictionary) -> String: return String(a.get("id", "")))
	while "a%d" % n in taken:
		n += 1
	entry.id = "a%d" % n
	adds.append(entry)
	return entry.id


func find_add(scene_key: String, id: String) -> Dictionary:
	for a: Dictionary in section(scene_key).get("add", []):
		if String(a.get("id", "")) == id:
			return a
	return {}


## @handwave:action patch-merge — a section-shaped dictionary (set, add, swap, env) joins a scene's section, as when a proposal is accepted: merge_section(scene_key, section) joins each `set` to its key's fields (a key that names an add joins that add), gives each `add` the next free id, and joins `swap` and `env`. It returns the keys it touched, the first first. cli/patch.py's merge_section does the same for an agent's direct write
func merge_section(scene_key: String, new: Dictionary) -> PackedStringArray:
	var keys: PackedStringArray = []
	var sets: Variant = new.get("set")
	for key: String in (sets as Dictionary) if sets is Dictionary else {}:
		if not ((sets as Dictionary)[key] is Dictionary):
			continue
		var add := find_add(scene_key, key.trim_prefix("add:"))
		if not add.is_empty():
			add.merge((sets as Dictionary)[key], true)
			keys.append("add:" + String(add.id))
		elif not key.begins_with("add:"):
			set_fields(scene_key, key, (sets as Dictionary)[key])
			keys.append(key)
	var adds: Variant = new.get("add")
	for entry: Variant in (adds as Array) if adds is Array else []:
		if entry is Dictionary:
			keys.append("add:" + add_entry(scene_key, (entry as Dictionary).duplicate(true)))
	var swaps: Variant = new.get("swap")
	for key: String in (swaps as Dictionary) if swaps is Dictionary else {}:
		(section(scene_key, true).swap as Dictionary)[key] = String((swaps as Dictionary)[key])
		if not (key in keys):
			keys.append(key)
	if new.get("env") is Dictionary and not (new.env as Dictionary).is_empty():
		(section(scene_key, true).env as Dictionary).merge(new.env, true)
	return keys


func clear_scene(scene_key: String) -> void:
	## Drops the scene's whole section (set, add, swap, env): the next apply() puts every node back as the builder made it.
	(doc.scenes as Dictionary).erase(scene_key)


func revert(scene_key: String, key: String) -> void:
	## Drops everything the patch holds for a key: its set, its swap, or the add it names ("add:a1").
	var sec := section(scene_key)
	if sec.is_empty():
		return
	(sec.get("set", {}) as Dictionary).erase(key)
	(sec.get("swap", {}) as Dictionary).erase(key)
	if key.begins_with("add:"):
		var adds: Array = sec.get("add", [])
		for i in adds.size():
			if String((adds[i] as Dictionary).get("id", "")) == key.trim_prefix("add:"):
				adds.remove_at(i)
				break


func reattach(scene_key: String, old_key: String, new_key: String) -> void:
	## A builder moved a keyed prop: its orphaned entry goes to the key the prop has now.
	var sec := section(scene_key)
	for part: String in ["set", "swap"]:
		var d: Dictionary = sec.get(part, {})
		if d.has(old_key):
			d[new_key] = d[old_key]
			d.erase(old_key)


# --- Apply

func apply(view: Dictionary, nodes: Array[Node3D], scene_key: String) -> int:
	## Makes the scene match doc: restores what the patch no longer names, writes what it does, builds its adds and swaps.
	## Returns how many entries it holds for this scene. Safe to run twice: values are absolute.
	var index := Src.index(view, nodes)
	var sec := section(scene_key)
	var sets: Dictionary = sec.get("set", {})
	var swaps: Dictionary = sec.get("swap", {})
	var originals: Dictionary = _original.get_or_add(scene_key, {})
	if (sets.keys() + originals.keys()).any(func(k: String) -> bool: return not index.has(k.get_slice("#", 0))):
		index.merge(Src.index_canvas(view))  # a key no 3D node has may be a Node2D's or a Control's: the canvas is walked only then
	orphans.clear()
	for key: String in originals.keys():
		if not sets.has(key):
			var node := _resolve(index, key)
			if node != null and node.get_instance_id() == int(originals[key].node):
				if instance_of(key) >= 0:
					_write_instance(node, instance_of(key), originals[key], {})
				else:
					_write(node, key, originals[key].fields)
					_exact(node, originals[key], (originals[key].fields as Dictionary).keys(), {})
			originals.erase(key)
	for key: String in sets:
		var node := _resolve(index, key)
		if node == null:
			orphans.append({"key": key, "near": _nearest(index, key)})
			continue
		var fields: Dictionary = sets[key]
		var kept: Dictionary = originals.get(key, {})
		if kept.is_empty() or int(kept.node) != node.get_instance_id():  # first time, or the builder made the node again
			kept = {"node": node.get_instance_id(), "fields": {}}
			originals[key] = kept
		if instance_of(key) >= 0:
			_write_instance(node, instance_of(key), kept, fields)
			continue
		var was: Dictionary = kept.fields
		for field: String in FIELDS:
			if fields.has(field) and not was.has(field):
				was[field] = _read(node, key, field)
		if not kept.has("xf") and XFORM.any(func(f: String) -> bool: return fields.has(f)):
			kept["xf"] = _transform_of(node)
		var gone: Array = []
		for field: String in was.keys():  # a field taken out of the entry goes back
			if not fields.has(field):
				_write(node, key, {field: was[field]})
				was.erase(field)
				gone.append(field)
		_exact(node, kept, gone, fields)
		_write(node, key, fields)
	_apply_adds(view, scene_key, sec.get("add", []))
	_apply_swaps(view, scene_key, index, swaps)
	_apply_env(view, scene_key, sec.get("env", {}))
	return count(scene_key)


func _resolve(index: Dictionary, key: String) -> Node:
	var node: Variant = index.get(key.get_slice("#", 0))
	return node if node != null and is_instance_valid(node) else null


func _nearest(index: Dictionary, key: String) -> String:
	## The live key with the same cat:id nearest to where an orphan's key says it was built.
	var want := key.get_slice("@", 0)
	var at := _key_pos(key)
	var best := ""
	var best_d := INF
	for other: String in index:
		if other.get_slice("@", 0) == want:
			var d := _key_pos(other).distance_to(at)
			if d < best_d:
				best_d = d
				best = other
	return best


static func _key_pos(key: String) -> Vector3:
	var p := key.get_slice("@", 1).get_slice("#", 0).get_slice("~", 0).split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2])) if p.size() == 3 else Vector3.ZERO


static func instance_of(key: String) -> int:
	return int(key.get_slice("#", 1)) if "#" in key else -1


func _read(node: Node, key: String, field: String) -> Variant:
	if field == "behaviors":
		return node.get_meta(Zones.BEHAVIOR) if node.has_meta(Zones.BEHAVIOR) else null  # get_meta(key, null) is an error on a node without it
	if field == "waypoints":
		return node.get_meta(Zones.WAYPOINTS) if node.has_meta(Zones.WAYPOINTS) else null
	if field == "delete":
		return false  # what the node was is kept on the node itself (DELETED), where set_deleted() gives it back
	if field == "hidden" and node.has_meta(DELETED):
		return not bool((node.get_meta(DELETED) as Dictionary).get("visible", true))
	if field == "solid":
		return Adapter.active().is_solid(node)
	if node is CanvasItem:
		return read_canvas(node, field)
	var l := node as Light3D
	match field:
		"pos":
			return Pins.v3((node as Node3D).global_position)
		"rot_deg":
			return Pins.v3((node as Node3D).global_rotation_degrees)
		"scale":
			return Pins.v3((node as Node3D).scale)
		"hidden":
			return not (node as Node3D).visible
		"energy":
			return float(l.get_meta(&"energy", l.light_energy)) if l != null else null
		"range":
			return (l as OmniLight3D).omni_range if l is OmniLight3D else ((l as SpotLight3D).spot_range if l is SpotLight3D else null)
		"attenuation":
			return (l as OmniLight3D).omni_attenuation if l is OmniLight3D else ((l as SpotLight3D).spot_attenuation if l is SpotLight3D else null)
		"color":
			return "#" + l.light_color.to_html(false) if l != null else null
		"shadow":
			return l.shadow_enabled if l != null else null
		"modulate":
			return "#" + (node as SpriteBase3D).modulate.to_html(true) if node is SpriteBase3D else null
		"flicker":
			return float(l.get_meta(&"handwave_flicker", 0.0)) if l != null else null
		"flicker_hz":
			return float(l.get_meta(&"handwave_flicker_hz", Meter.FLICKER_HZ)) if l != null else null
		"flicker_style":
			return String(l.get_meta(&"handwave_flicker_style", "candle")) if l != null else null
	return null


func _write(node: Node, key: String, fields: Dictionary) -> void:
	## A whole node's fields (one piece of a batch goes through _write_instance).
	if fields.has("delete"):  # first: a `hidden` in the same entry then lands on the right side of it
		set_deleted(node, fields.delete == true)
	Zones.write_meta(node, fields)
	_solid(node, fields.get("solid"))
	if node is CanvasItem:
		write_canvas(node, fields)
		return
	write_node(node as Node3D, fields)


static func _solid(node: Node, want: Variant) -> void:
	## The patch's `solid` onto a node (HandwaveAdapter.set_solid), asked only when the node is not that way already.
	if want is bool and node is Node3D and Adapter.active().is_solid(node) != bool(want):
		Adapter.active().set_solid(node, bool(want))


## @handwave:action patch_batch — a `set` on one piece of a MultiMesh batch (a key with #i): instance_xf(base, fields, whole) is the piece's transform from the one it was built with (kept at the first touch) and the entry's world pos, rot_deg and local scale, converted through `whole` (the MultiMeshInstance3D's global_transform) when non-identity; `hidden` or `delete` gives it a zero basis where it stood, so it draws nothing, no ray meets it and the batch's box does not grow. An entry that goes gives the kept transform back as it was
static func instance_xf(base: Transform3D, fields: Dictionary, whole := Transform3D.IDENTITY) -> Transform3D:
	if fields.is_empty():
		return base
	var turn: Variant = fields.get("rot_deg")
	var size: Variant = fields.get("scale")
	var has_whole := not whole.is_equal_approx(Transform3D.IDENTITY) and not is_zero_approx(whole.basis.determinant())
	if not has_whole:
		var xf := base
		if turn is Array or size is Array or size is float or size is int:
			var rot := base.basis.orthonormalized() if not is_zero_approx(base.basis.determinant()) else Basis.IDENTITY
			var scale := base.basis.get_scale()
			if turn is Array:
				rot = Basis.from_euler(_v3(turn) * (PI / 180.0))
			if size is Array:
				scale = _v3(size)
			elif size != null:
				scale = Vector3.ONE * float(size)
			xf.basis = rot * Basis.from_scale(scale)  # the piece's own size, then its turn: a turned box that is not a cube keeps its right angles
		if fields.get("pos") is Array:
			xf.origin = _v3(fields.pos)
		if fields.get("hidden") == true or fields.get("delete") == true:
			xf.basis = Basis.from_scale(Vector3.ZERO)
		return xf
	var xf := base
	if turn is Array or size is Array or size is float or size is int:
		var world_rot := (whole.basis.orthonormalized() * (base.basis.orthonormalized() if not is_zero_approx(base.basis.determinant()) else Basis.IDENTITY))
		if turn is Array:
			world_rot = Basis.from_euler(_v3(turn) * (PI / 180.0))
		var scale := base.basis.get_scale()
		if size is Array:
			scale = _v3(size)
		elif size != null:
			scale = Vector3.ONE * float(size)
		var local_rot := (whole.basis.orthonormalized().inverse() * world_rot).orthonormalized()
		xf.basis = local_rot * Basis.from_scale(scale)
	if fields.get("pos") is Array:
		xf.origin = whole.affine_inverse() * _v3(fields.pos)
	if fields.get("hidden") == true or fields.get("delete") == true:
		xf.basis = Basis.from_scale(Vector3.ZERO)
	return xf


func _write_instance(node: Node, i: int, kept: Dictionary, fields: Dictionary) -> void:
	## One piece of a batch: its kept transform with the entry's fields on it. No fields: the kept transform itself.
	var mm := (node as MultiMeshInstance3D).multimesh if node is MultiMeshInstance3D else null
	if mm == null or i >= mm.instance_count:
		return
	if not (kept.get("xf") is Transform3D):
		kept["xf"] = mm.get_instance_transform(i)
	var whole := (node as Node3D).global_transform if node is Node3D and node.is_inside_tree() else Transform3D.IDENTITY
	mm.set_instance_transform(i, instance_xf(kept.xf, fields, whole))
	var gone: Dictionary = node.get_meta(Pick.GONE, {})
	if fields.get("hidden") == true or fields.get("delete") == true:
		gone[i] = true
	else:
		gone.erase(i)
	if gone.is_empty():
		node.remove_meta(Pick.GONE)
	else:
		node.set_meta(Pick.GONE, gone)


static func _transform_of(node: Node) -> Variant:
	## A node's own transform as it stands, to give back exactly: a Node3D's Transform3D, a Node2D's or a Control's
	## [position, rotation, scale]. null for any other node.
	if node is Node3D:
		return (node as Node3D).transform
	if node is Node2D or node is Control:
		return [node.get(&"position"), node.get(&"rotation"), node.get(&"scale")]
	return null


static func _exact(node: Node, kept: Dictionary, gone: Array, fields: Dictionary) -> void:
	## After pos, rot_deg or scale left an entry: the node has that part of its kept transform again, to the bit. (The
	## `was` values are rounded to the file's three decimals, and a world rotation written back through a scaled
	## parent drifts.) With neither rot_deg nor scale left in the entry the kept basis itself goes back. When the
	## entry holds none of the three, the kept transform is dropped: the next touch keeps a new one.
	var xf: Variant = kept.get("xf")
	var turned: bool = "rot_deg" in gone or "scale" in gone
	if xf is Transform3D and node is Node3D:
		var n := node as Node3D
		var base: Transform3D = xf
		if turned and not fields.has("rot_deg") and not fields.has("scale"):
			n.basis = base.basis
		elif "scale" in gone:
			n.scale = base.basis.get_scale()
		elif "rot_deg" in gone:
			var keep_scale := n.scale
			n.quaternion = base.basis.get_rotation_quaternion()
			n.scale = keep_scale
		if "pos" in gone:
			n.position = base.origin
	elif xf is Array and (node is Node2D or node is Control):
		for part: Array in [["pos", &"position", 0], ["rot_deg", &"rotation", 1], ["scale", &"scale", 2]]:
			if part[0] in gone:
				node.set(part[1], xf[part[2]])
	if not XFORM.any(func(f: String) -> bool: return fields.has(f)):
		kept.erase("xf")


## @handwave:action patch_2d_ui — a `set` on a Node2D or a Control: pos [x, y] (global, canvas pixels), rot_deg (a number), scale [sx, sy], hidden. read_canvas() is its inverse; a new 2D field goes in both.
static func write_canvas(node: CanvasItem, fields: Dictionary) -> void:
	## Absolute values onto a Node2D or a Control. A Control inside a Container is laid out again by it: its pos is the
	## Container's to give.
	var pos: Variant = fields.get("pos")
	var rot: Variant = fields.get("rot_deg")
	var sc: Variant = fields.get("scale")
	var size := Vector2.ONE * float(sc) if sc is float or sc is int else (Vector2(float(sc[0]), float(sc[1])) if sc is Array and (sc as Array).size() >= 2 else Vector2.INF)
	var at := Vector2(float(pos[0]), float(pos[1])) if pos is Array and (pos as Array).size() >= 2 else Vector2.INF
	if node is Node2D:
		var n := node as Node2D
		if rot is float or rot is int:
			n.global_rotation_degrees = float(rot)
		if size.is_finite():
			n.scale = size
		if at.is_finite():
			n.global_position = at
	elif node is Control:
		var c := node as Control
		if rot is float or rot is int:
			c.rotation_degrees = float(rot)
		if size.is_finite():
			c.scale = size
		if at.is_finite():
			c.global_position = at
	if fields.has("hidden") and fields.hidden != null:
		_show(node, not bool(fields.hidden))
	if fields.get("modulate") is String:
		node.modulate = Color.from_string(fields.modulate, node.modulate)


static func read_canvas(node: CanvasItem, field: String) -> Variant:
	## A Node2D's or a Control's value as write_canvas() takes it. null: not a field of a canvas node.
	var v := canvas_values(node)
	match field:
		"pos":
			return [snappedf(v.pos.x, 0.01), snappedf(v.pos.y, 0.01)]
		"rot_deg":
			return snappedf(v.rot, 0.01)
		"scale":
			return [snappedf(v.scale.x, 0.001), snappedf(v.scale.y, 0.001)]
		"hidden":
			return not node.visible
		"modulate":
			return "#" + node.modulate.to_html(true)
	return null


static func canvas_values(node: CanvasItem) -> Dictionary:
	## {pos (Vector2, global), rot (degrees), scale (Vector2)} of a Node2D or a Control.
	if node is Node2D:
		var n := node as Node2D
		return {"pos": n.global_position, "rot": n.global_rotation_degrees, "scale": n.scale}
	var c := node as Control
	return {"pos": c.global_position, "rot": c.rotation_degrees, "scale": c.scale} if c != null else {"pos": Vector2.ZERO, "rot": 0.0, "scale": Vector2.ONE}


static func write_node(node: Node3D, fields: Dictionary) -> void:
	## Absolute values onto a node: pos (world), rot_deg, scale, hidden; a sprite's modulate; a light's energy, range,
	## attenuation, color, shadow and its flicker (amount, Hz, style: Meter.set_flicker).
	## The world values go into the part they name and no other: a turn into the basis, a place into the origin.
	## (Node3D's global setters work the whole transform out again through the parent, so each write would nudge the
	## rest by a rounding, and a node under a scaled parent would not come back as it was built.)
	var parent := node.get_parent_node_3d() if node.is_inside_tree() and not node.top_level else null
	if parent != null and is_zero_approx(parent.global_basis.determinant()):
		parent = null
	if fields.get("rot_deg") is Array:
		var rot_world := Basis.from_euler(_v3(fields.rot_deg) * (PI / 180.0))
		var rot_local := parent.global_basis.orthonormalized().inverse() * rot_world if parent != null else rot_world
		node.basis = rot_local.orthonormalized() * Basis.from_scale(node.scale)
	if fields.get("scale") is Array:
		node.scale = _v3(fields.scale)
	elif fields.get("scale") is float or fields.get("scale") is int:
		node.scale = Vector3.ONE * float(fields.scale)
	if fields.get("pos") is Array:
		node.position = parent.global_transform.affine_inverse() * _v3(fields.pos) if parent != null else _v3(fields.pos)
	if fields.has("hidden") and fields.hidden != null:
		_show(node, not bool(fields.hidden))
	if fields.get("modulate") is String and node is SpriteBase3D:
		(node as SpriteBase3D).modulate = Color.from_string(fields.modulate, (node as SpriteBase3D).modulate)
	var l := node as Light3D
	if l == null:
		return
	if fields.get("energy") != null:
		if l.has_meta(&"energy"):  # a flickering light: its script rewrites light_energy from the meta each frame
			l.set_meta(&"energy", float(fields.energy))
		else:
			l.light_energy = float(fields.energy)
	if fields.get("range") != null:
		if l is OmniLight3D:
			(l as OmniLight3D).omni_range = float(fields.range)
		elif l is SpotLight3D:
			(l as SpotLight3D).spot_range = float(fields.range)
	if fields.get("attenuation") != null:
		if l is OmniLight3D:
			(l as OmniLight3D).omni_attenuation = float(fields.attenuation)
		elif l is SpotLight3D:
			(l as SpotLight3D).spot_attenuation = float(fields.attenuation)
	if fields.get("color") is String:
		l.light_color = Color.from_string(fields.color, l.light_color)
	if fields.get("shadow") != null:
		l.shadow_enabled = bool(fields.shadow)
	if fields.has("flicker") or fields.has("flicker_hz") or fields.has("flicker_style"):
		Meter.set_flicker(l, fields)


static func _show(node: Node, on: bool) -> void:
	## A node's `visible`. A deleted node stays hidden: the value is kept for when the delete goes.
	if node.has_meta(DELETED):
		(node.get_meta(DELETED) as Dictionary)["visible"] = on
	else:
		node.set(&"visible", on)


## @handwave:action patch_delete — a `set` with `delete: true`: set_deleted(node, true) hides the node, stops its process and takes every CollisionObject3D and CollisionObject2D at or under it off its layers; set_deleted(node, false) gives all of it back as it was. A project whose node needs more than that to be gone (a nav obstacle, a sound) does it where it reads meta "handwave_deleted".
static func set_deleted(node: Node, on: bool) -> void:
	if on == node.has_meta(DELETED):
		return
	if on:
		var bodies: Array = []
		_bodies(node, bodies)
		var kept := {"visible": node.get(&"visible"), "process_mode": node.process_mode, "bodies": []}
		for body: Node in bodies:
			(kept.bodies as Array).append([body.get_instance_id(), int(body.get(&"collision_layer")), int(body.get(&"collision_mask"))])
			body.set(&"collision_layer", 0)
			body.set(&"collision_mask", 0)
		node.set_meta(DELETED, kept)
		node.set(&"visible", false)
		node.process_mode = Node.PROCESS_MODE_DISABLED
		return
	var was: Dictionary = node.get_meta(DELETED)
	node.remove_meta(DELETED)
	node.process_mode = int(was.get("process_mode", Node.PROCESS_MODE_INHERIT)) as Node.ProcessMode
	if was.get("visible") != null:
		node.set(&"visible", bool(was.visible))
	for row: Array in was.get("bodies", []):
		var body := instance_from_id(int(row[0]))
		if body != null and is_instance_valid(body):
			body.set(&"collision_layer", int(row[1]))
			body.set(&"collision_mask", int(row[2]))


static func _bodies(n: Node, out: Array) -> void:
	if n is CollisionObject3D or n is CollisionObject2D:
		out.append(n)
	for c: Node in n.get_children():
		_bodies(c, out)


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a.size() >= 3 else Vector3.ZERO


static func add_parent(view: Dictionary) -> Node3D:
	## Where an added node lives (HandwaveAdapter.add_parent): the game's own place for it, else the scene's root.
	return Adapter.active().add_parent(view)


func _apply_adds(view: Dictionary, scene_key: String, adds: Array) -> void:
	var made: Dictionary = _made.get_or_add(scene_key, {})
	var wanted := {}
	for entry: Dictionary in adds:
		var id := String(entry.get("id", ""))
		if id == "":
			continue
		wanted[id] = true
		var node := _alive(made.get(id))  # a reload frees what we made: it is then made again
		if node != null and (node.get_meta(&"asset", "") != String(entry.get("asset", "")) or node.get_meta(&"facing", "") != String(entry.get("facing", ""))):
			node.queue_free()
			node = null
		if node == null:
			node = _build_add(entry)
			if node == null:
				continue
			var parent := add_parent(view)
			if parent == null:
				node.free()
				continue
			parent.add_child(node)
			made[id] = node
		write_node(node, entry)
		# Its `behaviors` and `waypoints`, when it has them (an emptied one takes the meta off). A zone has none of its
		# own: what its add does not hold it does not carry, so an undo of its first wire leaves it bare.
		Zones.write_meta(node, entry if entry.get("cat", "") != "zone" else {"behaviors": entry.get("behaviors"), "waypoints": entry.get("waypoints")})
		if entry.get("cat", "") == "prop" and entry.get("ground", false) and entry.get("pos") is Array:
			node.global_position.y = float((entry.pos as Array)[1]) + node.global_position.y - Pick.bounds(node).position.y
		if entry.get("cat", "") == "prop":
			_solid(node, entry.get("solid"))
		if entry.get("cat", "") == "zone":
			Zones.resize(node, entry)
	for id: String in made.keys():
		if not id.begins_with("swap:") and not wanted.has(id):
			if is_instance_valid(made[id]):
				(made[id] as Node).queue_free()
			made.erase(id)


static func _alive(node: Variant) -> Node3D:
	## A node we made, or null when it is gone (never made, or freed with its scene).
	return node if node != null and is_instance_valid(node) and not (node as Node).is_queued_for_deletion() else null


func _build_add(entry: Dictionary) -> Node3D:
	var node: Node3D
	if entry.get("cat", "light") == "light":
		if entry.get("type", "omni") == "spot":
			node = SpotLight3D.new()
		else:
			var omni := OmniLight3D.new()
			omni.omni_attenuation = 1.48
			node = omni
		node.name = "Handwave_%s" % entry.get("id", "light")
	elif entry.get("cat", "") == "zone":
		node = Zones.make(entry)
		node.name = "Handwave_%s_%s" % [entry.get("id", "zone"), entry.get("zone", "box")]
	elif entry.get("cat", "") == "actor":
		var aentry := actor_entry(entry)
		node = Adapter.active().instantiate_actor(aentry)
		if node == null:
			node = Adapter.default_instantiate_actor(aentry)
		if node == null:
			push_warning("handwave.gd: no actor %s for add %s" % [entry.get("actor_id", ""), entry.get("id", "")])
			return null
		node.name = "Handwave_%s_%s" % [entry.get("id", "actor"), entry.get("actor_id", "")]
	else:
		var asset := String(entry.get("asset", ""))
		node = build_asset(asset)
		if node == null:
			push_warning("handwave.gd: no asset %s for add %s" % [asset, entry.get("id", "")])
			return null
		node.scene_file_path = ""  # ours, not the builder's: the key below names it
		node.name = "Handwave_%s" % entry.get("id", "prop")
	if String(entry.get("name", "")) != "":  # the add's own name, as `promote` and the editor's Apply write it: a wire that names the node holds after a promotion
		node.name = String(entry.name)
	node.add_to_group(Src.ADDED)
	node.set_meta(&"asset", String(entry.get("asset", "")))
	node.set_meta(&"facing", String(entry.get("facing", "")))
	var id := String(entry.get("asset", "")).get_file().get_basename() if entry.has("asset") else String(entry.get("id", ""))
	node.set_meta(&"src", {"at": "handwave_patch.json", "fn": "add", "cat": String(entry.get("cat", "light")),
			"id": String(entry.get("actor_id", id)),
			"asset": String(entry.get("asset", "patch")), "key": "add:%s" % entry.get("id", "")})
	return node


static func build_asset(asset: String) -> Node3D:
	## A node for a prop's asset, not yet in the tree: a scene or a model instanced, a Mesh resource (an .obj, a
	## .tres) in a MeshInstance3D, or one item of a MeshLibrary ("res://kit.tres#3"). null when it cannot be made.
	var file := asset.get_slice("#", 0)
	if not ResourceLoader.exists(file):
		return null
	var res := load(file)
	if res is PackedScene:
		return (res as PackedScene).instantiate() as Node3D
	var mesh: Mesh = res as Mesh
	if res is MeshLibrary and "#" in asset:
		mesh = (res as MeshLibrary).get_item_mesh(int(asset.get_slice("#", 1)))
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


static func actor_entry(entry: Dictionary) -> Dictionary:
	## The adapter's catalog entry an actor `add` names, with the add's own facing and asset on top. An id the catalog
	## no longer has is built from the add alone.
	var out := {"id": String(entry.get("actor_id", "")), "kind": "glb" if String(entry.get("asset", "")).get_extension() in ["glb", "gltf"] else "hd2d",
			"scale": 1.0}
	var catalog := Adapter.active().actor_catalog()
	if catalog.is_empty():  # a project with no adapter: the figures the zero-config scan found
		catalog = Adapter.active().fallback_actor_catalog()
	for known: Dictionary in catalog:
		if String(known.get("id", "")) == out.id:
			out = known.duplicate()
			break
	out.asset = String(entry.get("asset", out.get("asset", "")))
	out.facing = String(entry.get("facing", out.get("facing", "S")))
	return out


func _apply_swaps(view: Dictionary, scene_key: String, index: Dictionary, swaps: Dictionary) -> void:
	var made: Dictionary = _made.get_or_add(scene_key, {})
	var hidden: Dictionary = _hidden_for_swap.get_or_add(scene_key, {})
	for key: String in hidden.keys():
		if not swaps.has(key):
			var node := _resolve(index, key) as Node3D
			if node != null and node.get_instance_id() == int(hidden[key][0]):
				node.visible = hidden[key][1]
			hidden.erase(key)
			var stand: Variant = made.get("swap:" + key)
			if stand != null and is_instance_valid(stand):
				(stand as Node).queue_free()
			made.erase("swap:" + key)
	for key: String in swaps:
		var node := _resolve(index, key) as Node3D
		if node == null:
			orphans.append({"key": key, "near": _nearest(index, key)})
			continue
		var asset := String(swaps[key])
		var stand := _alive(made.get("swap:" + key))
		if stand != null and stand.get_meta(&"asset", "") != asset:
			stand.queue_free()
			stand = null
		if not hidden.has(key) or int(hidden[key][0]) != node.get_instance_id():
			hidden[key] = [node.get_instance_id(), node.visible]
		if stand == null:
			stand = _build_add({"cat": "prop", "asset": asset, "id": "swap"})
			if stand == null:
				continue
			stand.set_meta(&"swap_of", key)
			var src: Dictionary = stand.get_meta(&"src")
			src.key = key
			stand.set_meta(&"src", src)
			node.get_parent().add_child(stand)
			made["swap:" + key] = stand
		var was := Pick.bounds(node)  # the stand-in keeps the prop's foot, its turn and its height
		node.visible = false
		stand.global_rotation = node.global_rotation
		stand.scale = Vector3.ONE
		stand.global_position = Vector3.ZERO
		var mine := Pick.bounds(stand)
		var fit := was.size.y / maxf(mine.size.y, 0.001)
		stand.scale = Vector3.ONE * fit
		var foot := Vector3(was.get_center().x, was.position.y, was.get_center().z)
		stand.global_position = foot - Vector3(mine.get_center().x, mine.position.y, mine.get_center().z) * fit


func _apply_env(view: Dictionary, scene_key: String, env_fields: Dictionary) -> void:
	var kept: Dictionary = _env_original.get_or_add(scene_key, {})
	var port: Viewport = view.viewport
	var world := port.find_world_3d()
	var env: Environment = world.environment if world != null else null
	var sun: DirectionalLight3D = null
	sun = _first_sun(port)
	for field: String in kept.keys():
		if not env_fields.has(field):
			_env_write(env, sun, field, kept[field])
			kept.erase(field)
	for field: String in env_fields:
		if not kept.has(field):
			kept[field] = _env_read(env, sun, field)
		_env_write(env, sun, field, float(env_fields[field]))


static func _first_sun(n: Node) -> DirectionalLight3D:
	for c: Node in n.get_children():
		if c is DirectionalLight3D:
			return c
		if not (c is Viewport) and not (c is GeometryInstance3D):
			var deep := _first_sun(c)
			if deep != null:
				return deep
	return null


static func env_values(view: Dictionary) -> Dictionary:
	var port: Viewport = view.viewport
	var world := port.find_world_3d()
	var env: Environment = world.environment if world != null else null
	var sun := _first_sun(port)
	return {"ambient_energy": env.ambient_light_energy if env != null else 0.0, "sun_energy": sun.light_energy if sun != null else 0.0}


static func _env_read(env: Environment, sun: DirectionalLight3D, field: String) -> float:
	if field == "ambient_energy":
		return env.ambient_light_energy if env != null else 0.0
	return sun.light_energy if sun != null else 0.0


static func _env_write(env: Environment, sun: DirectionalLight3D, field: String, value: float) -> void:
	if field == "ambient_energy" and env != null:
		env.ambient_light_energy = value
	elif field == "sun_energy" and sun != null:
		sun.light_energy = value

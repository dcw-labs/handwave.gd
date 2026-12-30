extends RefCounted
## The checks of the editor's Scene Edits tab that need no editor window: patch_ops.gd on a real handwave_patch.json
## and a plain UndoRedo. A patch's moves, lights, adds, deletes, swaps, wires and environment as operations; those
## applied as one undo action and undone to the bit; an applied or a discarded entry taken out of the file with every
## other one as it was; a folder and a .zip from another machine merged in. apply_check.gd runs it, and counts its
## checks with its own.

const Ops := preload("res://addons/handwave_gd/editor/patch_ops.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")

const CRATE := "prop:crate@2.00,0.00,0.00"
const LAMP := "light:BarLamp@-1.82,1.38,-2.35"
const PROPS := "node:Props@2.00,0.00,1.00"
const BARREL := "mesh:Barrel@6.00,0.00,1.00"
const STOOL := "prop:Stool@9.00,0.00,9.00"
const PIECE := "prop:tuft@1.00,0.00,1.00#3"
const SUN := "light:Sun@0.00,0.00,0.00"
const TITLE := "ui:Title@40.00,20.00,0.00"
const WIRE := {"role": "interact", "event": "toggle", "target": "Lights/BarLamp", "once": true, "params": {"delay": 0.5}}


static func run(tree_root: Node, check: Callable) -> void:
	var props: Array = Array(DirAccess.get_files_at("res://props")).filter(func(name: String) -> bool: return name.ends_with(".tscn")).map(func(name: String) -> String: return "res://props/" + name)
	if props.size() < 2:
		print("NOTE edits: this project has fewer than two scenes in res://props/: the Scene Edits checks need two to instance, and are left out")
		return
	var dir := OS.get_user_data_dir().path_join("handwave_edits_check")
	_wipe(dir)
	var scene := _build(tree_root, props[0])
	var crate := scene.get_node("Props/Crate") as Node3D
	var lamp := scene.get_node("Lights/BarLamp") as OmniLight3D
	var group := scene.get_node("Props") as Node3D
	var other := {"set": {"prop:x@1.00,1.00,1.00": {"pos": [0, 0, 0]}}, "add": [{"id": "a1", "cat": "light", "pos": [0, 1, 0]}]}
	var level := {
		"set": {
			CRATE: {"pos": [3, 0, 0.5], "rot_deg": [0, 90, 0], "scale": 2, "solid": true, "solid_box": [0, 0.5, 0, 1, 1, 1], "note": "too close to the wall"},
			LAMP: {"energy": 3.1, "range": 6, "color": "#ffb85c", "shadow": true, "flicker": 0.4, "flicker_style": "torch", "behaviors": WIRE, "waypoints": [[1, 0, 2], [4, 0, 2]]},
			PROPS: {"pos": [10, 0, 1]},
			BARREL: {"delete": true},
			STOOL: {"pos": [1, 0, 1], "src": {"at": "build_rooms.gd:5", "fn": "build"}},
			PIECE: {"hidden": true},
			SUN: {"range": 4, "hidden": true},
			TITLE: {"pos": [100, 50], "hidden": true},
		},
		"add": [
			{"id": "a1", "cat": "light", "pos": [4.2, 1.9, -2.7], "energy": 1.5, "range": 5, "color": "#ffb85c"},
			{"id": "a2", "cat": "zone", "zone": "box", "zone_size": [2, 3, 4], "pos": [0, 0, 5], "behaviors": {"role": "trigger", "id": "cellar_door", "event": "open", "target": "door:cellar"}},
			{"id": "a3", "cat": "prop", "asset": props[1], "pos": [5, 0, 5], "ground": true, "solid": true, "solid_box": [0, 0.4, 0, 0.8, 0.8, 0.8]},
			{"id": "a4", "cat": "zone", "zone": "point", "pos": [1, 0, 1], "waypoints": [[1, 0, 1], [2, 0, 1]]},
			{"id": "a5", "cat": "actor", "actor_id": "guard", "pos": [0, 0, 0]},
		],
		"swap": {CRATE: props[1]},
		"env": {"ambient_energy": 0.3, "sun_energy": 0.7, "fog": 1},
	}
	_write(dir.path_join("handwave_patch.json"), {"version": 1, "rev": 7, "by": "handwave-runtime", "scenes": {"Level": level, "Other": other}})
	var doc := Ops.read_patch(dir)
	var pins := [{"id": 1, "scene": {"key": "Level", "file": props[0]}, "hit": {"path": "/root/Level/Props/Crate/Mesh", "src": {"key": CRATE}}}]

	# --- the file, a key, a scene
	check.call("edits: the patch is read as the file holds it, and a scene's file is the one a pin of it names, else the scene whose root has the key's name",
			int(doc.get("rev", 0)) == 7 and Ops.count(doc.scenes.Level) == 15 and Ops.scene_file("Level", pins) == props[0]
			and Ops.scene_file("%s/cellar" % (load(props[0]) as PackedScene).get_state().get_node_name(0), [], Ops.root_names("res://props")) == props[0] and Ops.scene_file("Nowhere", pins, {}) == ""
			and Ops.pin_paths("Level", pins) == {CRATE: "/root/Level/Props/Crate/Mesh"})
	var twin := crate.duplicate() as Node3D  # two of one asset on one spot: ~2 is the second
	twin.name = "Crate2"
	group.add_child(twin)
	twin.owner = scene
	check.call("edits: a key names the node that stands where it says, the one with its id where two stand there, ~n the n-th; a group and the one thing in it are told apart",
			Ops.find_node(scene, CRATE) == crate and Ops.find_node(scene, "prop:%s@2.00,0.00,0.00~2" % String(props[0]).get_file().get_basename()) == twin and Ops.find_node(scene, SUN) == scene.get_node("Sun")
			and Ops.find_node(scene, "light:Lights@0.00,0.00,0.00") == scene.get_node("Lights") and Ops.find_node(scene, STOOL) == null
			and Ops.find_node(scene, TITLE) == scene.get_node("Title") and Ops.find_node(scene, "prop:Title@40.00,20.00,0.00") == null)
	twin.free()
	check.call("edits: a key that names no place is found by its pin's run-time path: a node of this scene, or the instance a node inside it belongs to; a node made at run time is none",
			Ops.find_node(scene, "prop:crate", "/root/Level/Props/Crate/Mesh") == crate and Ops.find_node(scene, "light:lamp", "/root/Level/Lights/BarLamp") == lamp
			and Ops.find_node(scene, "light:lamp", "/root/Level/Lights/BarLamp/@Bulb@7") == null and Ops.find_node(scene, "x:y", "/root/Elsewhere/Thing") == null)

	# --- one scene's entries as rows and operations
	var closed := Ops.rows(null, "Level", doc.scenes.Level)
	check.call("edits: a scene that is not open lists every entry with what it holds, and none can be applied",
			closed.size() == 15 and closed.all(func(row: Dictionary) -> bool: return row.why == "open its scene to review it" and (row.ops as Array).is_empty())
			and "energy  → 3.1" in _row(closed, "set", LAMP).lines and _row(closed, "add", "a1").at == Vector3(4.2, 1.9, -2.7))

	# --- a place a script builds at run time: where Focus goes, and what its rows say
	var map := {"Maze": props[1], "Town/inn": props[0], "Gone": "res://nowhere.tscn", "Level": "res://handwave.manifest.json"}
	check.call("runtime: a patch scene is looked at in the scene the project's map names for its key, else for the key's first part, else in its own file; a mapped file that is not there, "
			+ "or is no scene, maps nothing; a place is built at run time when no file holds it or the map sends it elsewhere",
			Ops.look_scene("Town/inn", "", map) == props[0] and Ops.look_scene("Maze/seed12", "", map) == props[1] and Ops.look_scene("Gone/x", "", map) == ""
			and Ops.look_scene("Level", props[0], map) == props[0] and Ops.look_scene("Cave", "", {}) == ""
			and Ops.is_runtime("", "") and Ops.is_runtime("", props[1]) and Ops.is_runtime(props[0], props[1]) and not Ops.is_runtime(props[0], props[0]))
	var generated := {"set": {STOOL: {"pos": [1, 0, 1], "src": {"at": "build_rooms.gd:5<4", "fn": "build"}}, CRATE: {"pos": [3, 0, 0]}}, "add": [{"id": "a1", "cat": "light", "pos": [0, 1, 0]}]}
	var live := Ops.rows(null, "Maze/seed12", generated)
	Ops.mark_runtime(live)
	check.call("runtime: the rows of a place a script builds are a Runtime Patch (applies live on play): each is marked, says so in place of a fault, and has nothing to write into a scene",
			live.size() == 3 and live.all(func(row: Dictionary) -> bool: return row.runtime == true and row.why == "Runtime Patch (applies live on play)" and (row.ops as Array).is_empty())
			and _row(live, "add", "a1").at == Vector3(0, 1, 0) and "pos  → (1, 0, 1)" in _row(live, "set", STOOL).lines)
	var cave_src := {"key": CRATE, "at": "cave.gd:40", "fn": "dig", "id": "crate"}
	var map_pins := [{"id": 7, "scene": {"key": "Maze/seed12"}, "hit": {"src": cave_src}}, {"id": 8, "scene": {"key": "Other"}, "hit": {"src": {"key": "x", "at": "other.gd:1"}}}]
	var light_row := _row(live, "add", "a1")
	check.call("runtime: the builder line Focus opens is the entry's own src (with the node's id, for the frame that names it), else that of a pin made on the same key; an edit with neither "
			+ "(an add) gets the nearest line its scene names, another entry's before a pin's, marked near; a scene that names none gets none",
			Ops.built_at(_row(live, "set", STOOL), []) == {"at": "build_rooms.gd:5<4", "fn": "build", "id": "Stool"} and Ops.built_at(_row(live, "set", CRATE), map_pins) == cave_src
			and Ops.built_at(light_row, map_pins).is_empty() and Ops.built_at(light_row, map_pins, live) == {"at": "build_rooms.gd:5<4", "fn": "build", "id": "Stool", "near": true}
			and Ops.built_at(light_row, map_pins, [light_row]) == {"key": CRATE, "at": "cave.gd:40", "fn": "dig", "id": "crate", "near": true}
			and Ops.built_at(light_row, [map_pins[1]], [light_row]).is_empty() and not cave_src.has("near"))
	var rows := _rows(scene, doc.scenes.Level, Ops.pin_paths("Level", pins))
	var move := _row(rows, "set", CRATE)
	var local: Variant = str_to_var(String(_op(move, "transform").get("value", "")))
	var want := Transform3D(Basis.from_euler(Vector3(0, PI / 2.0, 0)) * Basis.from_scale(Vector3.ONE * 2.0), Vector3(3, 0, 0.5))
	check.call("translate: a move is the node's local transform for the world place, turn and size the patch names, through its turned parent, with before and after in words",
			move.why == "" and move.node == "Props/Crate" and local is Transform3D and (group.global_transform * (local as Transform3D)).is_equal_approx(want)
			and "pos  (2, 0, 0) → (3, 0, 0.5)" in move.lines and "scale  (1, 1, 1) → (2, 2, 2)" in move.lines and "note: too close to the wall" in move.notes
			and String(move.title).begins_with("move + solid"))
	var light := _row(rows, "set", LAMP)
	check.call("translate: a light's energy, range, colour, shadow and flicker are its own properties and metadata",
			light.why == "" and _op(light, "light_energy").value == "3.1" and _op(light, "omni_range").value == "6.0" and _op(light, "shadow_enabled").value == "true"
			and (str_to_var(_op(light, "light_color").value) as Color).is_equal_approx(Color.from_string("#ffb85c", Color.BLACK))
			and _op(light, "metadata/handwave_flicker").value == "0.4" and _op(light, "metadata/handwave_flicker_style").value == "\"torch\""
			and "energy  2.6 → 3.1" in light.lines and "range  5 → 6" in light.lines and (light.left as Array).is_empty())
	check.call("translate: a wire is metadata/handwave_behavior, the dictionary as the patch holds it, and a path is metadata/handwave_waypoints, world points",
			str_to_var(_op(light, "metadata/handwave_behavior").value) == doc.scenes.Level.set[LAMP].behaviors
			and str_to_var(_op(light, "metadata/handwave_waypoints").value) == [Vector3(1, 0, 2), Vector3(4, 0, 2)]
			and "wire  none → role interact, action toggle, target Lights/BarLamp, once true, params {\"delay\":0.5}" in light.lines and "path  0 → 2 points (world)" in light.lines)
	var gone := _row(rows, "set", BARREL)
	var swap := _row(rows, "swap", CRATE)
	check.call("translate: a delete is one remove of the node with what is under it, and a swap is one swap of an instance for another scene",
			gone.ops == [{"op": "remove", "node": "Props/Barrel"}] and "delete  Props/Barrel (MeshInstance3D) and the 3 under it" in gone.lines
			and swap.ops == [{"op": "swap", "node": "Props/Crate", "instance": props[1]}] and swap.why == "")
	var a1 := _row(rows, "add", "a1")
	var a2 := _row(rows, "add", "a2")
	var a3 := _row(rows, "add", "a3")
	var a4 := _row(rows, "add", "a4")
	check.call("translate: an added light goes under Lights as Light_<id> with its values; an added prop is an instance under Props, with a collider for solid",
			a1.ops.size() == 1 and a1.ops[0].parent == "Lights" and a1.ops[0].name == "Light_a1" and a1.ops[0].type == "OmniLight3D"
			and (a1.ops[0].props as Array).any(func(p: Dictionary) -> bool: return p.prop == "light_energy" and p.value == "1.5")
			and a3.ops.size() == 3 and a3.ops[0].parent == "Props" and a3.ops[0].instance == props[1] and a3.ops[0].name == String(props[1]).get_file().get_basename()
			and a3.ops[1].name == "Collider" and a3.ops[1].type == "StaticBody3D" and a3.ops[2].parent == "Props/%s/Collider" % a3.ops[0].name
			and a3.ops[2].props[1].new == {"type": "BoxShape3D", "props": {"size": "Vector3(0.8, 0.8, 0.8)"}})
	check.call("translate: an added zone is an Area3D named for its behaviour's id, with its wire as metadata and one box shape that stands on its place; a point is a Marker3D with its path",
			a2.ops.size() == 2 and a2.ops[0].type == "Area3D" and a2.ops[0].parent == "." and a2.ops[0].name == "cellar_door"
			and (a2.ops[0].props as Array).any(func(p: Dictionary) -> bool: return p.prop == "metadata/handwave_behavior" and (str_to_var(p.value) as Dictionary).get("target") == "door:cellar")
			and a2.ops[1].parent == "cellar_door" and a2.ops[1].type == "CollisionShape3D" and a2.ops[1].props[1].new.props.size == "Vector3(2, 3, 4)"
			and (str_to_var(a2.ops[1].props[0].value) as Transform3D).origin == Vector3(0, 1.5, 0) and a4.ops[0].type == "Marker3D"
			and (a4.ops[0].props as Array).any(func(p: Dictionary) -> bool: return p.prop == "metadata/handwave_waypoints"))
	var env := _row(rows, "env", "")
	check.call("translate: the ambient energy goes to the scene's own Environment and the sun's to its first DirectionalLight3D; a field with no place stays in the patch",
			env.ops == [{"op": "env", "prop": "ambient_light_energy", "value": "0.3"}, {"op": "set", "node": "Sun", "prop": "light_energy", "value": "0.7"}]
			and env.left == ["fog"] and "ambient  0.5 → 0.3" in env.lines)
	var flat := _row(rows, "set", TITLE)
	check.call("translate: a Control moves by what the patch moved it and hides; a field a node cannot take stays in the patch with the reason",
			str_to_var(_op(flat, "position").value) == Vector2(100, 50) and _op(flat, "visible").value == "false"
			and _row(rows, "set", SUN).left == ["range"] and _op(_row(rows, "set", SUN), "visible").value == "false"
			and "range stays in the patch: range is for an OmniLight3D or a SpotLight3D, this is a DirectionalLight3D" in _row(rows, "set", SUN).notes)
	check.call("translate: an entry of a node a script builds at run time, one piece of a batch and an actor with no asset cannot be applied, and each says why",
			String(_row(rows, "set", STOOL).why).contains("a script builds it at run time (build_rooms.gd:5)") and String(_row(rows, "set", PIECE).why).contains("one piece of a batch")
			and String(_row(rows, "add", "a5").why).contains("an actor with no asset") and (_row(rows, "set", STOOL).ops as Array).is_empty())

	# --- one row, as one undo action
	var ur := UndoRedo.new()
	var before := _shot(scene)
	var got := Ops.apply(ur, scene, [light])
	var meta: Variant = lamp.get_meta(&"handwave_behavior", {})
	check.call("apply: one row is one undo action: the light has its values, its wire and its path",
			got.applied == [light] and (got.refused as Array).is_empty() and ur.get_history_count() == 1 and is_equal_approx(lamp.light_energy, 3.1) and is_equal_approx(lamp.omni_range, 6.0)
			and lamp.shadow_enabled and meta == doc.scenes.Level.set[LAMP].behaviors and lamp.get_meta(&"handwave_waypoints", []) == [Vector3(1, 0, 2), Vector3(4, 0, 2)]
			and lamp.get_meta(&"handwave_flicker_style", "") == "torch")
	ur.undo()
	check.call("apply: undo puts every property and every metadata entry of every node back as it was", _shot(scene) == before and not lamp.has_meta(&"handwave_behavior"))

	# --- every row of the scene, as one undo action
	rows = _rows(scene, doc.scenes.Level)
	got = Ops.apply(ur, scene, rows, "handwave.gd: scene edits")
	var fresh := scene.get_node_or_null("Props/Crate") as Node3D
	var chest := scene.get_node_or_null("Props/" + String(props[1]).get_file().get_basename()) as Node3D
	var zone := scene.get_node_or_null("cellar_door") as Area3D
	var shape := scene.get_node_or_null("cellar_door/Shape") as CollisionShape3D
	var body := scene.get_node_or_null("Props/Crate/Collider/Shape") as CollisionShape3D
	var title := scene.get_node("Title") as Control
	var air := (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	check.call("apply all: every row that can be applied goes in as one undo action, and the three that cannot are left out",
			(got.applied as Array).size() == 12 and (got.refused as Array).is_empty() and ur.get_history_count() == 1 and ur.get_current_action_name() == "handwave.gd: scene edits")
	check.call("apply all: a node whose parent the same request moves still lands on its own world place, turned and sized; the swap comes first, so the move and the collider are the new instance's",
			fresh != null and fresh != crate and fresh.scene_file_path == props[1] and fresh.owner == scene and fresh.global_transform.is_equal_approx(want)
			and group.global_position.is_equal_approx(Vector3(10, 0, 1)) and fresh.get_node_or_null("Tag") != null and body != null and body.owner == scene
			and (body.shape as BoxShape3D).size == Vector3.ONE and body.position.is_equal_approx(Vector3(0, 0.5, 0)))
	check.call("apply all: the adds are the scene's own nodes: the light under Lights, the prop an instance under the moved Props at its world place, the zone with its wire and its box",
			scene.get_node_or_null("Lights/Light_a1") is OmniLight3D and scene.get_node("Lights/Light_a1").owner == scene
			and (scene.get_node("Lights/Light_a1") as Node3D).global_position.is_equal_approx(Vector3(4.2, 1.9, -2.7))
			and chest != null and chest.scene_file_path == props[1] and chest.owner == scene and chest.global_position.is_equal_approx(Vector3(5, 0, 5))
			and chest.get_node_or_null("Collider/Shape") != null and zone != null and zone.owner == scene and zone.global_position.is_equal_approx(Vector3(0, 0, 5))
			and (zone.get_meta(&"handwave_behavior", {}) as Dictionary).get("event") == "open" and shape != null and shape.owner == scene
			and (shape.shape as BoxShape3D).size == Vector3(2, 3, 4) and scene.get_node_or_null("Zone_a4") is Marker3D)
	check.call("apply all: the deleted node is out, the lamp is wired, the sun, the ambient energy and the label have their values",
			scene.get_node_or_null("Props/Barrel") == null and (lamp.get_meta(&"handwave_behavior", {}) as Dictionary).get("role") == "interact" and is_equal_approx(air.ambient_light_energy, 0.3)
			and is_equal_approx((scene.get_node("Sun") as Light3D).light_energy, 0.7) and not (scene.get_node("Sun") as Node3D).visible
			and title.position == Vector2(100, 50) and not title.visible)
	var after := _shot(scene)
	ur.undo()
	check.call("apply all: one undo takes all of it back: every node, every property and every metadata entry is as it was, the old instance and the deleted node are the scene's again",
			_shot(scene) == before and scene.get_node("Props/Crate") == crate and crate.owner == scene and scene.get_node("Props/Barrel/Lid").owner == scene
			and scene.get_node_or_null("cellar_door") == null and is_equal_approx(air.ambient_light_energy, 0.5))
	ur.redo()
	check.call("apply all: redo applies it again, the same", _shot(scene) == after)
	ur.undo()

	# --- one entry the scene refuses does not hold the others back
	var bad := _rows(scene, {"set": {LAMP: {"energy": 5, "behaviors": {"role": "door", "note": "Object(Node)"}}, SUN: {"hidden": true}}})
	got = Ops.apply(ur, scene, bad, "the good row")
	check.call("refuse: a row the scene refuses is named with the reason and changes nothing; the other rows of the request still go in, as one undo action",
			(got.applied as Array).size() == 1 and got.applied[0].key == SUN and (got.refused as Array).size() == 1 and got.refused[0].row.key == LAMP
			and String(got.refused[0].message).contains("is not a plain value") and is_equal_approx(lamp.light_energy, 2.6) and not (scene.get_node("Sun") as Node3D).visible
			and ur.get_history_count() == 1 and ur.get_current_action_name() == "the good row")
	ur.undo()

	# --- out of the file
	var file := dir.path_join("handwave_patch.json")
	var text := FileAccess.get_file_as_string(file)
	rows = _rows(scene, doc.scenes.Level)
	var done := Ops.prune(dir, rows.filter(func(row: Dictionary) -> bool: return row.why == ""))
	var now := Ops.read_patch(dir)
	var kept: Dictionary = now.scenes.Level
	check.call("prune: the applied entries leave the file, by the file protocol: the next rev, written by the editor, with the file as it was kept in history/ first",
			done.ok and int(now.rev) == 8 and now.by == "editor" and int(done.rev) == 8 and String(done.snapshot).get_file() == "handwave_patch_rev7_level.json"
			and FileAccess.get_file_as_string(done.snapshot) == text and not FileAccess.file_exists(file + ".lock") and not FileAccess.file_exists(file + ".tmp"))
	check.call("prune: what the scene could not take stays: the fields left of an applied entry, and every entry that was not applied, as they were",
			kept.set.keys() == [STOOL, PIECE, SUN] and kept.set[SUN] == {"range": 4.0} and kept.set[STOOL] == doc.scenes.Level.set[STOOL] and kept.set[PIECE] == {"hidden": true}
			and kept.add == [doc.scenes.Level.add[4]] and kept.swap == {} and kept.env == {"fog": 1.0})
	check.call("prune: another scene's entries are not touched", now.scenes.Other == doc.scenes.Other and now.scenes.size() == 2)
	done = Ops.prune(dir, [_row(_rows(scene, kept), "set", STOOL)], true)
	now = Ops.read_patch(dir)
	check.call("discard: a rejected entry leaves the file whole, the scene is not changed, and the rest stays",
			done.ok and int(now.rev) == 9 and now.scenes.Level.set.keys() == [PIECE, SUN] and now.scenes.Other == doc.scenes.Other and _shot(scene) == before)
	var lock := FileAccess.open(file + ".lock", FileAccess.WRITE)
	lock.store_string("another writer")
	lock.close()
	var held := Ops.prune(dir, Ops.rows(null, "Level", now.scenes.Level), true)
	DirAccess.remove_absolute(file + ".lock")
	check.call("prune: while another writer holds the file's lock nothing is taken out, and it says so", not held.ok and String(held.message).contains("nothing was taken out")
			and Ops.read_patch(dir) == now)
	done = Ops.prune(dir, Ops.rows(null, "Level", now.scenes.Level), true)
	now = Ops.read_patch(dir)
	check.call("discard: a scene left with no entry leaves the file, and the others stay", done.ok and now.scenes.keys() == ["Other"] and now.scenes.Other == doc.scenes.Other and int(now.rev) == 10)
	var back := Ops.import_bundle(done.snapshot, dir)
	check.call("restore: a snapshot of history/ is imported like a bundle, and the discarded entries are back",
			back.ok and int(back.edits) == 4 and int(back.skipped) == 2 and Ops.read_patch(dir).scenes.Level.set.keys() == [PIECE, SUN] and Ops.read_patch(dir).scenes.Level.env == {"fog": 1.0})

	# --- a folder from another machine
	var mine := dir.path_join("project")
	var theirs := dir.path_join("bundle")
	_write(mine.path_join("annotations.json"), {"version": 1, "rev": 4, "pins": [_pin(1, "my own pin", "12:00")]})
	_bytes(mine.path_join("pins/pin-001.png"), "mine")
	_write(mine.path_join("handwave_patch.json"), {"version": 1, "rev": 3, "by": "agent", "scenes": {"Level": {"set": {LAMP: {"range": 6}}, "add": [{"id": "a1", "cat": "light", "pos": [1, 1, 1]}]}}})
	_write(theirs.path_join("annotations.json"), {"version": 1, "rev": 9, "pins": [_pin(1, "the lamp is dark", "09:00"), _pin(2, "the crate is in the wall", "09:05")]})
	_bytes(theirs.path_join("pins/pin-001.png"), "theirs-1")
	_bytes(theirs.path_join("pins/pin-002.png"), "theirs-2")
	_bytes(theirs.path_join("captures/shot.png"), "a capture")
	_write(theirs.path_join("live_state.json"), {"pins": [_pin(9, "not a pins file", "01:00")]})
	_write(theirs.path_join("handwave_patch.json"), {"version": 1, "rev": 2, "by": "handwave-runtime", "scenes": {
			"Level": {"set": {LAMP: {"energy": 4}, "add:a1": {"energy": 9}}, "add": [{"id": "a1", "cat": "light", "pos": [9, 9, 9]}], "swap": {CRATE: props[1]}, "env": {"ambient_energy": 0.2}},
			"Cave": {"add": [{"id": "a1", "cat": "zone", "zone": "point", "pos": [0, 0, 0]}]}}})
	var said := Ops.import_bundle(theirs, mine)
	var store: RefCounted = Pins.new(mine)
	var notes: Array = store.pins.map(func(pin: Dictionary) -> String: return "%d %s %s" % [int(pin.id), pin.note, pin.image])
	check.call("import: a pin keeps its number when it is free and gets the next free one when it is not, with its picture; this project's pins and pictures are as they were",
			said.ok and int(said.pins) == 2 and int(said.pictures) == 2 and int(store.rev) == 5
			and notes == ["1 my own pin pins/pin-001.png", "3 the lamp is dark pins/pin-003.png", "2 the crate is in the wall pins/pin-002.png"]
			and FileAccess.get_file_as_string(mine.path_join("pins/pin-001.png")) == "mine" and FileAccess.get_file_as_string(mine.path_join("pins/pin-003.png")) == "theirs-1"
			and FileAccess.get_file_as_string(mine.path_join("pins/pin-002.png")) == "theirs-2" and String(said.message).contains("pin #1 of the bundle is #3 here"))
	now = Ops.read_patch(mine)
	check.call("import: a `set` joins its key's entry, an add gets the next free id beside this project's own, a swap, the environment and a new scene come in; the rev goes up and the patch is in history/",
			int(said.edits) == 5 and int(now.rev) == 4 and now.by == "editor" and now.scenes.Level.set == {LAMP: {"range": 6.0, "energy": 4.0}}
			and now.scenes.Level.add == [{"id": "a1", "cat": "light", "pos": [1.0, 1.0, 1.0]}, {"id": "a2", "cat": "light", "pos": [9.0, 9.0, 9.0]}]
			and now.scenes.Level.swap == {CRATE: props[1]} and now.scenes.Level.env == {"ambient_energy": 0.2} and now.scenes.Cave.add[0].zone == "point"
			and FileAccess.file_exists(mine.path_join("history/handwave_patch_rev3_import.json")))
	check.call("import: the captures come too, and a file that only looks like a pins file is not read",
			int(said.files) == 1 and FileAccess.get_file_as_string(mine.path_join("captures/shot.png")) == "a capture" and not FileAccess.file_exists(mine.path_join("live_state.json")))
	said = Ops.import_bundle(theirs, mine)
	check.call("import: the same folder again brings no pin and no edit a second time, and writes neither file",
			said.ok and int(said.pins) == 0 and Pins.new(mine).pins.size() == 3 and Ops.read_patch(mine).scenes.Level.add.size() == 2 and Ops.read_patch(mine).scenes.Cave.add.size() == 1
			and int(said.edits) == 0 and int(said.skipped) == 7 and int(Ops.read_patch(mine).rev) == 4 and int(Pins.new(mine).rev) == 5)
	check.call("import: this project's own folder, a folder with neither file and a path that is not there are refused, and say why",
			not Ops.import_bundle(mine, mine).ok and not Ops.import_bundle(theirs.path_join("pins"), mine).ok and not Ops.import_bundle(dir.path_join("nowhere"), mine).ok
			and String(Ops.import_bundle(theirs.path_join("pins"), mine).message).contains("holds no annotations.json"))

	# --- a .zip of one
	var zip := ZIPPacker.new()
	zip.open(dir.path_join("qa.zip"))
	for name: String in ["annotations.json", "handwave_patch.json", "pins/pin-001.png", "pins/pin-002.png", "captures/shot.png"]:
		zip.start_file("qa build/.handwave/" + name)
		zip.write_file(FileAccess.get_file_as_bytes(theirs.path_join(name)))
		zip.close_file()
	zip.start_file("qa build/.handwave/captures/../../escaped.png")
	zip.write_file("out".to_utf8_buffer())
	zip.close_file()
	zip.close()
	var empty := dir.path_join("fresh")
	said = Ops.import_bundle(dir.path_join("qa.zip"), empty)
	check.call("import: a .zip of a handwave folder, in whatever folder it holds it, comes into a project that has none: the pins with their numbers, the pictures, the patch; "
			+ "a path that would leave the folder is not written",
			said.ok and int(said.pins) == 2 and int(said.edits) == 5 and Pins.new(empty).pins.map(func(pin: Dictionary) -> int: return int(pin.id)) == [1, 2]
			and FileAccess.get_file_as_string(empty.path_join("pins/pin-002.png")) == "theirs-2" and FileAccess.file_exists(empty.path_join("captures/shot.png"))
			and Ops.read_patch(empty).scenes.Level.add[0].id == "a1" and int(Ops.read_patch(empty).rev) == 1
			and not FileAccess.file_exists(dir.path_join("escaped.png")) and not FileAccess.file_exists(empty.path_join("escaped.png")) and int(said.files) == 1)
	# --- the .zip the game's Export playtest… writes (Pins.export_zip)
	var counted: Dictionary = Pins.export_summary(theirs)
	var packed: Dictionary = Pins.export_zip(theirs, dir.path_join("out/playtest.zip"))
	var took := dir.path_join("took")
	said = Ops.import_bundle(dir.path_join("out/playtest.zip"), took)
	check.call("export playtest: the game's own .zip of a handwave folder (annotations.json, handwave_patch.json, pins/, captures/ at its top) is counted before it is written (pins, pictures, edits) "
			+ "and comes in whole through the importer; a folder with no pin and no edit writes no .zip",
			packed.ok and int(packed.pins) == 2 and int(packed.shots) == 2 and int(packed.edits) > 0 and counted.pins == packed.pins and Pins.summary_words(counted).begins_with("2 pins · 2 screenshots · ")
			and said.ok and int(said.pins) == 2 and int(said.pictures) == 2 and int(said.edits) == 5 and int(said.files) == 1
			and FileAccess.get_file_as_string(took.path_join("pins/pin-002.png")) == "theirs-2" and Ops.read_patch(took).scenes.Level.add[0].id == "a1"
			and not Pins.export_zip(dir.path_join("nothing_here"), dir.path_join("out/none.zip")).ok and not FileAccess.file_exists(dir.path_join("out/none.zip")))
	ur.free()
	scene.free()
	_wipe(dir)


# --- the fixture

static func _build(tree_root: Node, crate_scene: String) -> Node3D:
	## Level: WorldEnvironment, Sun, Props (turned a quarter and moved) with Crate (an instance, with a node this
	## scene put under it) and Barrel (with a lid and a collider), Lights with BarLamp, and a Control.
	var scene := Node3D.new()
	scene.name = "Level"
	tree_root.add_child(scene)
	var env := _own(scene, WorldEnvironment.new(), scene, "WorldEnvironment") as WorldEnvironment
	env.environment = Environment.new()
	env.environment.ambient_light_energy = 0.5
	_own(scene, DirectionalLight3D.new(), scene, "Sun")
	var props := _own(scene, Node3D.new(), scene, "Props") as Node3D
	props.transform = Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(2, 0, 1))
	var crate := _own(scene, (load(crate_scene) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE), props, "Crate") as Node3D
	crate.position = Vector3(1, 0, 0)
	_own(scene, Marker3D.new(), crate, "Tag")
	var barrel := _own(scene, MeshInstance3D.new(), props, "Barrel") as Node3D
	barrel.position = Vector3(0, 0, 4)
	(_own(scene, Node3D.new(), barrel, "Lid") as Node3D).position = Vector3(0, 0.5, 0)
	var body := _own(scene, StaticBody3D.new(), barrel, "Body")
	(_own(scene, CollisionShape3D.new(), body, "Shape") as CollisionShape3D).shape = BoxShape3D.new()
	var lights := _own(scene, Node3D.new(), scene, "Lights")
	var lamp := _own(scene, OmniLight3D.new(), lights, "BarLamp") as OmniLight3D
	lamp.position = Vector3(-1.82, 1.38, -2.35)
	lamp.light_energy = 2.6
	(_own(scene, Label.new(), scene, "Title") as Label).position = Vector2(40, 20)
	return scene


static func _own(scene: Node, node: Node, parent: Node, name: String) -> Node:
	node.name = name
	parent.add_child(node)
	node.owner = scene
	return node


static func _pin(id: int, note: String, time: String) -> Dictionary:
	return {"id": id, "status": "open", "note": note, "tags": [], "time": "2026-01-01T" + time, "scene": {"key": "Level"}, "hit": {"position": [1, 2, 3]},
			"image": "pins/pin-%03d.png" % id}


static func _rows(scene: Node, section: Dictionary, paths := {}) -> Array[Dictionary]:
	## The rows of the open scene. In a run that has the game's autoload, its provenance stamps `src` on every node
	## that enters the tree, as a builder's bake does on the nodes of a scene file: here that is taken off first.
	for node: Node in scene.find_children("*", "", true, false) + [scene]:
		if node.has_meta(&"src"):
			node.remove_meta(&"src")
	return Ops.rows(scene, "Level", section, paths)


static func _row(rows: Array, part: String, key: String) -> Dictionary:
	for row: Dictionary in rows:
		if row.part == part and row.key == key:
			return row
	return {"why": "no such row", "ops": [], "lines": [], "notes": [], "left": [], "node": "", "title": "", "at": null}


static func _op(row: Dictionary, prop: String) -> Dictionary:
	## The row's operation on one property, or one with an empty value.
	for op: Dictionary in row.get("ops", []):
		if op.get("prop") == prop:
			return op
	return {"value": ""}


static func _shot(node: Node, at := ".") -> String:
	## Every stored property and every metadata entry of a node and of all below it, with who owns each, as text.
	var out := "%s %s owner=%s\n" % [at, node.get_class(), node.owner.name if node.owner != null else ""]
	for info: Dictionary in node.get_property_list():
		if int(info.usage) & PROPERTY_USAGE_STORAGE and info.name != "metadata/src":
			out += "  %s = %s\n" % [info.name, var_to_str(node.get(info.name))]
	for kid: Node in node.get_children():
		out += _shot(kid, at + "/" + String(kid.name))
	return out


static func _write(to: String, doc: Dictionary) -> void:
	_bytes(to, JSON.stringify(doc, "  ", false))


static func _bytes(to: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var file := FileAccess.open(to, FileAccess.WRITE)
	file.store_string(text)
	file.close()


static func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	for name: String in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(name))
	DirAccess.remove_absolute(dir)

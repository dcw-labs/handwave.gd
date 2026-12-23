extends SceneTree
## The editor bridge's own checks that need no editor window: apply.gd on a plain UndoRedo, the plugin's inert test,
## the folder the bridge resolves, the pins panel's lookups, the export strip over the editor's files, and the Scene
## Edits tab's own (edits_check.gd: a patch read, applied, undone, pruned and imported with no command line).
##
##   godot --headless --path <project> -s res://addons/handwave_gd/editor/apply_check.gd
##
## Prints HANDWAVE_EDITOR_APPLY PASS n/n (or FAIL, with each failed check) and exits 0 or 1. `handwave.py
## editor-check` runs it, and then drives a real editor.

const Apply := preload("res://addons/handwave_gd/editor/apply.gd")
const Bridge := preload("res://addons/handwave_gd/editor/bridge.gd")
const PinsPanel := preload("res://addons/handwave_gd/editor/pins_panel.gd")
const Strip := preload("res://addons/handwave_gd/editor/export_strip.gd")
const Plugin := preload("res://addons/handwave_gd/plugin.gd")
const EditsCheck := preload("res://addons/handwave_gd/editor/edits_check.gd")

var _passed := 0
var _failed: PackedStringArray = []
var _scene: Node3D
var _ur: UndoRedo


func _process(_delta: float) -> bool:
	## On the first frame, not in _initialize(): the root is in the tree only then, and a world place needs that.
	_checks()
	for name in _failed:
		print("FAIL: " + name)
	print("HANDWAVE_EDITOR_APPLY %s %d/%d" % ["PASS" if _failed.is_empty() else "FAIL", _passed, _passed + _failed.size()])
	quit(0 if _failed.is_empty() else 1)
	return true


func check(name: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed.append(name)


func near(a: Vector3, b: Vector3) -> bool:
	return a.distance_to(b) < 0.001


func _own(node: Node, parent: Node, name: String) -> Node:
	node.name = name
	parent.add_child(node)
	node.owner = _scene
	return node


func _pack(name: String, with_mesh: bool) -> String:
	## A small scene saved under user://, to instance by its path.
	var top := Node3D.new()
	top.name = name
	if with_mesh:
		var mesh := MeshInstance3D.new()
		mesh.name = "Mesh"
		top.add_child(mesh)
		mesh.owner = top
	var packed := PackedScene.new()
	packed.pack(top)
	top.free()
	var path := "user://handwave_check_%s.tscn" % name.to_lower()
	ResourceSaver.save(packed, path)
	return path


func _build(crate_scene: String) -> void:
	## Main: WorldEnvironment, Sun, Props (turned a quarter and moved) with Crate (an instance) and Barrel, Lights
	## with BarLamp. The shape of the CLI's fixture scene.
	_scene = Node3D.new()
	_scene.name = "Main"
	root.add_child(_scene)
	var env := _own(WorldEnvironment.new(), _scene, "WorldEnvironment") as WorldEnvironment
	env.environment = Environment.new()
	env.environment.ambient_light_energy = 0.5
	_own(DirectionalLight3D.new(), _scene, "Sun")
	var props := _own(Node3D.new(), _scene, "Props") as Node3D
	props.transform = Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(2, 0, 1))
	var crate := (load(crate_scene) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	_own(crate, props, "Crate")
	crate.position = Vector3(1, 0, 0)
	_own(Marker3D.new(), crate, "Tag")  # a node this scene put under the instance
	var barrel := _own(MeshInstance3D.new(), props, "Barrel")
	_own(Node3D.new(), barrel, "Lid")
	var lights := _own(Node3D.new(), _scene, "Lights")
	var lamp := _own(OmniLight3D.new(), lights, "BarLamp") as OmniLight3D
	lamp.position = Vector3(-1.82, 1.38, -2.35)
	lamp.light_energy = 2.6
	_ur = UndoRedo.new()


func run(ops: Array) -> Dictionary:
	return Apply.new().run(_ur, _scene, ops)


func _checks() -> void:
	var crate_scene := _pack("Crate", true)
	var chest_scene := _pack("Chest", false)
	_build(crate_scene)
	var crate := _scene.get_node("Props/Crate") as Node3D
	var lamp := _scene.get_node("Lights/BarLamp") as OmniLight3D
	var was := crate.transform

	# --- set: a move through the live parents, a light, a hidden node, undo and redo
	var got := run([{"op": "set", "node": "Props/Crate", "prop": "transform", "value": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.5, 0, 1)",
			"world": "Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 3, 0, 0.5)"},
			{"op": "set", "node": "Lights/BarLamp", "prop": "light_energy", "value": "3.1"},
			{"op": "set", "node": "Props/Barrel", "prop": "visible", "value": "false"}])
	check("set: a moved node stands at the world place the operation names, and a light and a hidden node take their values, as one undo action",
			got.ok and int(got.ops) == 3 and near(crate.global_position, Vector3(3, 0, 0.5)) and near(crate.position, Vector3(0.5, 0, 1))
			and is_equal_approx(lamp.light_energy, 3.1) and not (_scene.get_node("Props/Barrel") as Node3D).visible and _ur.get_history_count() == 1)
	_ur.undo()
	check("set: undo puts every value back", crate.transform.is_equal_approx(was) and is_equal_approx(lamp.light_energy, 2.6)
			and (_scene.get_node("Props/Barrel") as Node3D).visible)
	_ur.redo()
	check("set: redo applies them again", near(crate.global_position, Vector3(3, 0, 0.5)) and is_equal_approx(lamp.light_energy, 3.1))
	(_scene.get_node("Props") as Node3D).position = Vector3(10, 0, 1)  # an unsaved move of the parent, as a person makes in the editor
	got = run([{"op": "set", "node": "Props/Crate", "prop": "transform", "value": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.5, 0, 1)",
			"world": "Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 3, 0, 0.5)"}])
	check("set: with the parent moved since the file was saved, the node still lands on the world place, not on the file's local one",
			got.ok and near(crate.global_position, Vector3(3, 0, 0.5)) and not near(crate.position, Vector3(0.5, 0, 1)))
	_ur.undo()
	(_scene.get_node("Props") as Node3D).position = Vector3(2, 0, 1)
	got = run([{"op": "unset", "node": "Props/Barrel", "prop": "visible"}])
	check("unset: a property line that left the file is the default again, and undo brings the value back",
			got.ok and (_scene.get_node("Props/Barrel") as Node3D).visible)
	_ur.undo()
	check("unset: undo", not (_scene.get_node("Props/Barrel") as Node3D).visible)

	# --- wire: behaviour and a path as metadata
	got = run([{"op": "set", "node": "Lights/BarLamp", "prop": "metadata/handwave_behavior", "value": "{\"role\": \"door\", \"id\": \"cellar\", \"once\": true}"},
			{"op": "set", "node": "Lights/BarLamp", "prop": "metadata/handwave_waypoints", "value": "[Vector3(1, 0, 2), Vector3(4, 0, 2)]"}])
	var meta: Variant = lamp.get_meta(&"handwave_behavior", {})
	check("wire: a behaviour and a path are the two metadata entries, a dictionary and world points",
			got.ok and meta is Dictionary and (meta as Dictionary).get("role") == "door" and (meta as Dictionary).get("once") == true
			and lamp.get_meta(&"handwave_waypoints", []) == [Vector3(1, 0, 2), Vector3(4, 0, 2)])
	_ur.undo()
	check("wire: undo takes the metadata off the node, not only empties it", not lamp.has_meta(&"handwave_behavior") and not lamp.has_meta(&"handwave_waypoints"))
	_ur.redo()
	got = run([{"op": "unset", "node": "Lights/BarLamp", "prop": "metadata/handwave_behavior"}])
	check("wire: an unset takes a metadata entry out, and undo brings it back", got.ok and not lamp.has_meta(&"handwave_behavior"))
	_ur.undo()
	check("wire: undo of the unset", (lamp.get_meta(&"handwave_behavior", {}) as Dictionary).get("id") == "cellar")

	# --- add: a light, a zone with its shape, an instance; owner, undo, redo
	got = run([{"op": "add", "parent": "Lights", "name": "Light_a1", "type": "OmniLight3D", "props": [
				{"prop": "transform", "value": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 4.2, 1.9, -2.7)", "world": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 4.2, 1.9, -2.7)"},
				{"prop": "light_energy", "value": "1.5"}, {"prop": "light_color", "value": "Color(1, 0.72, 0.36, 1)"}]},
			{"op": "add", "parent": ".", "name": "Zone_a2", "type": "Area3D", "props": [{"prop": "metadata/handwave_behavior", "value": "{\"role\": \"trigger\"}"}]},
			{"op": "add", "parent": "Zone_a2", "name": "Shape", "type": "CollisionShape3D", "props": [
				{"prop": "transform", "value": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.5, 0)"},
				{"prop": "shape", "new": {"type": "BoxShape3D", "props": {"size": "Vector3(2, 3, 4)"}}}]},
			{"op": "add", "parent": "Props", "name": "chest", "instance": chest_scene, "props": [
				{"prop": "transform", "value": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0)", "world": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 5, 0, 5)"}]}])
	var light := _scene.get_node_or_null("Lights/Light_a1") as OmniLight3D
	var shape := _scene.get_node_or_null("Zone_a2/Shape") as CollisionShape3D
	var chest := _scene.get_node_or_null("Props/chest") as Node3D
	check("add: a light with its values, owned by the scene's root so the editor saves it",
			got.ok and light != null and light.owner == _scene and near(light.global_position, Vector3(4.2, 1.9, -2.7)) and is_equal_approx(light.light_energy, 1.5))
	check("add: a zone is an Area3D with its behaviour, and under it a CollisionShape3D with a new box of the size given",
			shape != null and shape.owner == _scene and shape.shape is BoxShape3D and (shape.shape as BoxShape3D).size == Vector3(2, 3, 4)
			and near(shape.position, Vector3(0, 1.5, 0)) and (_scene.get_node("Zone_a2").get_meta(&"handwave_behavior", {}) as Dictionary).get("role") == "trigger")
	check("add: a prop is a scene instance (the editor keeps it one), placed in the world through its turned parent",
			chest != null and chest.owner == _scene and chest.scene_file_path == chest_scene and near(chest.global_position, Vector3(5, 0, 5)))
	_ur.undo()
	check("add: undo takes every added node out again", _scene.get_node_or_null("Lights/Light_a1") == null and _scene.get_node_or_null("Zone_a2") == null
			and _scene.get_node_or_null("Props/chest") == null)
	_ur.redo()
	check("add: redo puts them back, owned again", _scene.get_node_or_null("Lights/Light_a1") == light and light.owner == _scene
			and _scene.get_node_or_null("Zone_a2/Shape") == shape and shape.owner == _scene)

	# --- remove: a node with what is under it; undo puts it back where it was
	var barrel := _scene.get_node("Props/Barrel")
	var lid := barrel.get_node("Lid")
	var index := barrel.get_index()
	got = run([{"op": "remove", "node": "Props/Barrel"}])
	check("delete: the node leaves the scene with what is under it", got.ok and _scene.get_node_or_null("Props/Barrel") == null and not barrel.is_inside_tree())
	_ur.undo()
	check("delete: undo puts it back at its place among its siblings, and it and its child are the scene's again",
			_scene.get_node_or_null("Props/Barrel") == barrel and barrel.get_index() == index and barrel.owner == _scene and lid.owner == _scene)
	_ur.redo()
	check("delete: redo", _scene.get_node_or_null("Props/Barrel") == null)
	_ur.undo()

	# --- swap: another scene in an instance's place
	var at := crate.transform
	crate.set_meta(&"handwave_behavior", {"role": "loot"})
	got = run([{"op": "swap", "node": "Props/Crate", "instance": chest_scene}, {"op": "set", "node": "Props/Crate", "prop": "visible", "value": "false"},
			{"op": "set", "node": "Props/Crate", "prop": "transform", "value": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 9, 9, 9)", "world": "Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 2, 0, 0)"}])
	var fresh := _scene.get_node_or_null("Props/Crate") as Node3D
	check("swap: the new instance has the old one's name, place, index, metadata and the child this scene gave it; a set after it lands on the new one, and a move "
			+ "of it goes through the parent the old one had",
			got.ok and fresh != null and fresh != crate and fresh.scene_file_path == chest_scene and near(fresh.global_position, Vector3(2, 0, 0)) and near(fresh.position, Vector3(1, 0, 0))
			and fresh.transform.basis.is_equal_approx(at.basis) and fresh.owner == _scene
			and fresh.get_index() == 0 and (fresh.get_meta(&"handwave_behavior", {}) as Dictionary).get("role") == "loot" and fresh.get_node_or_null("Tag") != null
			and fresh.get_node("Tag").owner == _scene and not fresh.visible and crate.visible)
	_ur.undo()
	check("swap: undo brings the old instance back with its child", _scene.get_node_or_null("Props/Crate") == crate and crate.get_node_or_null("Tag") != null
			and crate.get_node("Tag").owner == _scene and crate.owner == _scene)

	# --- env
	var env := (_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	got = run([{"op": "env", "prop": "ambient_light_energy", "value": "0.3"}, {"op": "set", "node": "Sun", "prop": "light_energy", "value": "0.7"}])
	check("env: the scene's own Environment takes the ambient energy and the sun its own", got.ok and is_equal_approx(env.ambient_light_energy, 0.3)
			and is_equal_approx((_scene.get_node("Sun") as Light3D).light_energy, 0.7))
	_ur.undo()
	check("env: undo", is_equal_approx(env.ambient_light_energy, 0.5) and is_equal_approx((_scene.get_node("Sun") as Light3D).light_energy, 1.0))

	# --- all or nothing, and what is refused
	var count := _ur.get_history_count()
	var version := _ur.get_version()
	var nodes := _scene.get_node("Lights").get_child_count()
	got = run([{"op": "set", "node": "Lights/BarLamp", "prop": "light_energy", "value": "9.0"},
			{"op": "add", "parent": "Lights", "name": "Light_a9", "type": "OmniLight3D", "props": []},
			{"op": "set", "node": "Props/Gone", "prop": "visible", "value": "false"}])
	check("refuse: one operation on a node that is not there refuses the whole request, names it, and changes nothing: no value, no node, no undo step",
			not got.ok and String(got.message).begins_with("operation 3 (set): no node Props/Gone") and is_equal_approx(lamp.light_energy, 3.1)
			and _scene.get_node("Lights").get_child_count() == nodes and _ur.get_history_count() == count and _ur.get_version() == version)
	check("refuse: the scene's root is not deleted, and a node inside an instanced scene is deleted in that scene's own file",
			not run([{"op": "remove", "node": "."}]).ok and String(run([{"op": "remove", "node": "Props/Crate/Mesh"}]).message).contains("belongs to an instanced scene"))
	check("refuse: a value is data: one that would build an object or load a resource is no value, nor is a property the node has not",
			not run([{"op": "set", "node": "Sun", "prop": "light_energy", "value": "Object(Node,\"name\":\"x\")"}]).ok
			and not run([{"op": "set", "node": "Sun", "prop": "light_energy", "value": "Resource(\"res://project.godot\")"}]).ok
			and String(run([{"op": "set", "node": "Sun", "prop": "omni_range", "value": "2.0"}]).message).contains("has no property omni_range")
			and not run([{"op": "frobnicate"}]).ok and not run([]).ok)
	check("refuse: an add where a node of that name stands, a swap of a node that is no instance, a class that is no node",
			not run([{"op": "add", "parent": "Lights", "name": "BarLamp", "type": "OmniLight3D", "props": []}]).ok
			and String(run([{"op": "swap", "node": "Lights/BarLamp", "instance": chest_scene}]).message).contains("is no scene instance")
			and not run([{"op": "add", "parent": ".", "name": "X", "type": "Resource", "props": []}]).ok and _ur.get_history_count() == count)

	# --- the plugin stays out of a headless run; the folder; the panel's lookups; the export
	check("inert: in a headless run (this one, and every --import) the plugin loads no bridge and no panel", Plugin.inert())
	var default_dir := ProjectSettings.globalize_path("res://.handwave")
	var base := HandwaveAdapter.new()
	var had_env := OS.get_environment("HANDWAVE_OUT") != "" or OS.get_environment("STAGEHAND_OUT") != ""
	var declared: String = Bridge.resolve_dir()
	ProjectSettings.set_setting("handwave/out_dir", ".handwave_b")
	var by_alias: String = Bridge.resolve_dir()
	var game_alias := base.out_dir()
	ProjectSettings.set_setting("handwave/output/dir", "res://.handwave_a")
	var by_setting: String = Bridge.resolve_dir()
	var game_setting := base.out_dir()
	ProjectSettings.set_setting("handwave/out_dir", null)
	ProjectSettings.set_setting("handwave/output/dir", "")
	check("folder: `[handwave] out_dir` and handwave/output/dir are one setting with two names, read by the editor and by the game in the same order",
			had_env or (by_alias == ProjectSettings.globalize_path("res://.handwave_b") and game_alias == by_alias
			and by_setting == ProjectSettings.globalize_path("res://.handwave_a") and game_setting == by_setting and declared != ""))
	check("folder: with no setting and no adapter that declares one it is res://.handwave", had_env or declared == default_dir
			or String(Bridge.Pins.Adapter._find_project_adapter_path()) != "")
	check("jump: a pin's run-time path finds its node below the open scene's root; a node inside an instanced scene selects the instance (a mesh of a prop: the prop), "
			+ "one the open scene put under the instance is itself, and a node that is not here selects the nearest one that is",
			PinsPanel.node_of(_scene, "/root/Main/Props/Barrel/Lid") == _scene.get_node("Props/Barrel/Lid")
			and _scene.get_node("Props/Crate/Mesh") != null and PinsPanel.node_of(_scene, "/root/Main/Props/Crate/Mesh") == _scene.get_node("Props/Crate")
			and PinsPanel.node_of(_scene, "/root/Main/Props/Crate/Tag") == _scene.get_node("Props/Crate/Tag")
			and PinsPanel.node_of(_scene, "/root/Main/Lights/BarLamp/@MeshInstance3D@12") == lamp and PinsPanel.node_of(_scene, "/root/Other/Thing") == null)
	var script := "user://handwave_check_builder.gd"
	var file := FileAccess.open(script, FileAccess.WRITE)
	file.store_string("extends Node\nfunc build() -> void:\n\t_build_room()\nfunc _build_room() -> void:\n\t_put(\"Stool\", Vector3.ZERO)\n")
	file.close()
	var panel: Object = PinsPanel.new()
	panel.set("_scripts", {"build_rooms.gd": script})
	var site: Dictionary = panel.call("builder_site", {"at": "build_rooms.gd:3<5", "id": "Stool"})
	var first: Dictionary = panel.call("builder_site", {"at": "build_rooms.gd:3<5", "id": "Nobody"})
	check("jump: a builder chain opens at the first frame whose line names the node's id (the frame `promote` edits), else at the outermost frame",
			site.get("path") == script and int(site.get("line", 0)) == 5 and int(first.get("line", 0)) == 3
			and (panel.call("builder_site", {"at": "nowhere.gd:3"}) as Dictionary).is_empty())
	var hitchy := {"id": 4, "perf": {"samples": 60.0, "p95_ms": 18.0, "max_ms": 48.5, "spikes": 2.0, "worst": {"site": "dungeon.gd:312"}},
			"measure": {"from": [0.0, 0.0, 0.0], "to": [0.72, 0.0, 0.0], "distance": 0.72, "horiz": 0.72, "vert": 0.0, "player_width": 0.8, "player_height": 1.8,
			"axis": "width", "grade": "BLOCKED"}}
	var perf: Dictionary = PinsPanel.perf_line(hitchy)
	var span: Dictionary = PinsPanel.measure_line(hitchy)
	var calm: Dictionary = PinsPanel.perf_line({"perf": {"samples": 30, "p95_ms": 9.0, "max_ms": 12.0, "spikes": 0, "worst": "odd"}})
	var low: Dictionary = PinsPanel.measure_line({"measure": {"distance": 1.5, "horiz": 0.1, "vert": 1.5, "player_width": 0.8, "player_height": 1.8, "axis": "height", "grade": "LOW"}})
	check("pins tab: a pin's perf reads p95, peak, its spikes and the worst frame's builder line, amber for a spike; its measured span reads distance, XZ, dY and the grade against the player, red when BLOCKED or LOW; a calm perf and a pin with neither show nothing loud",
			perf.get("text") == "p95 18.0 ms · peak 48.5 ms · 2 spikes · at dungeon.gd:312" and perf.get("short") == "2 spikes" and int(perf.get("level", -1)) == 1
			and span.get("text") == "0.72 m (XZ 0.72 · ΔY +0.00) · BLOCKED vs player 0.80 m wide" and span.get("short") == "0.72 m BLOCKED" and int(span.get("level", -1)) == 2
			and int(calm.get("level", -1)) == 0 and calm.get("short") == "" and int(low.get("level", -1)) == 2 and "LOW vs player 1.80 m tall" in String(low.get("text", ""))
			and PinsPanel.perf_line({"id": 5}).is_empty() and PinsPanel.measure_line({"id": 5, "measure": "bad"}).is_empty()
			and PinsPanel.perf_line({"perf": {"samples": 0}}).is_empty())
	panel.free()
	check("export: every file of the editor bridge is left out of an export, with the rest of the addon",
			["bridge.gd", "apply.gd", "pins_panel.gd", "apply_check.gd", "export_strip.gd", "patch_ops.gd", "edits_panel.gd", "edits_check.gd"].all(func(name: String) -> bool:
				return Strip.is_handwave_file("res://addons/handwave_gd/editor/" + name) and Strip.is_handwave_file("res://addons/handwave_gd/editor/" + name + ".uid"))
			and not Strip.is_handwave_file("res://addons/handwave_gd/handwave_boot.gd"))
	ProjectSettings.set_setting("handwave/out_dir", ".handwave_b")
	var older := Strip.output_dir()
	ProjectSettings.set_setting("handwave/out_dir", null)
	check("export: the manifest is left out, and the output folder is read by either name of the setting",
			Strip.is_handwave_file("res://handwave.manifest.json") and older == "res://.handwave_b"
			and Strip.is_handwave_file("res://.handwave_b/pins/pin-001.png", "", older) and not Strip.is_handwave_file("res://main.tscn", "", older))
	_ur.free()  # with it, the nodes its history holds out of the tree
	_scene.free()
	base = null
	EditsCheck.run(root, check)

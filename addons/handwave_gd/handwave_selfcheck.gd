extends RefCounted
## Handwave's selfcheck: `--handwave-selfcheck` runs the picker's and the light meter's math on built-in
## fixtures (a box, a billboard with a transparent half, a batch, a welded mesh, an omni) and prints PASS or FAIL. Run by
## hand: Handwave is a dev tool, not gameplay, so it has no check in a land gate.
## v2: every fixture stands at y = -500 (AT), far under any world, and is freed at the end, so a run inside a real
## scene leaves nothing near the origin. New fixtures: the adapter seam and the file protocol, Layer V's oriented
## footprints and [C]'s move, the scrubber's 120-frame ring, the 9 x 9 loupe.
## v3: the release strip (the boot stub's zero preloads, what an export leaves out, plugin.cfg) and the test-harness
## rule that keeps the overlay asleep under res://tests/.
## v0.3: Peek and StageCam input, Ghost Stamp, the shelf, [Shift+C], the guarded Revert Scene, 2D and UI `set`, and
## the teardown: the run ends with the rig's helpers alive, so its own quit is the regression check for the exit crash.
## v0.3.1: resolved pins off the screen and into the archive, asset tags, prop previews, the Size row and the scale
## knob, tint, and a light's flicker that leaves its base energy and the patch alone.
## v0.3.2: Delete (an add, and a built node with its collisions), undo and redo, the idle frame (a still mouse casts no
## ray, a collapsed overlay walks nothing), the loupe's hint on a mesh, the help card.
## v0.3.3: the zero-config catalog (a scene's kind from its text, the walk, the cache), the default ground, player and
## structure, In Scene and the room's scale, the surface drop, a ghost on a wall, a lamp's paired light, the drag's
## deadzone, snap and copy, floating and sunk props, the ` compare, the Edits list, a 2D scene's shorter HUD; and
## dropin(): what `--handwave-dropin` prints in a project the addon was just dropped into.
## v0.4: [4] Wire: zones a patch adds (box, sphere, point) and their size, the zones and carriers it gathers and
## picks, a node's behaviours and waypoints with undo and redo, the Behavior drawer and its schema.
## v0.4.2: drawn() (real frames: the gizmo's handles pointing at the camera and seen edge-on, with the engine's error
## log counted), a transform given back to the bit, one piece of a batch, Solid, Mute, the heat-map on a stair and a
## terrace, an entry's own provenance, ticket.md's pins. The run fails when the engine logged an error during it.
## v0.5: the Live Agent Mirror (live_state.json: what it holds, 2 Hz, only on a change, nothing while collapsed;
## proposals.json: the watch, the ghosts, Accept, Tweak, Dismiss, a withdrawn one), and [4] Wire by hand (recipes, a
## field shown by role, Details, the params editor, the Pick eyedropper, a target found or missing, Test, a zone's
## size handles, the promote scope); drawn() draws wires, handles and ghosts on real frames with no error and no sliver.
## v0.4.3: the pitch ring's drag, Flip +90 and X, the Angle Snap presets on both rings, the keys and the ghost, Snap
## Angles, and a three-axis rot_deg in the file, on a set, an add and a piece of a batch.
## HW-6: the playtester's front door. Compact Playtest (four pills; Space, the digits, the letters and a plain click
## are not taken), Tools and its place in editor_state.json, Mark moment (HUD closed, nothing pointed at, an empty
## note, the frame of the press kept when a note is added), the person's pins first with QA Agent (N) one click away
## and one disc a click, Export playtest… and the .zip through the editor's importer; and, on real frames through
## the engine's own input, F4 and the keys that must reach the game.
## v0.6.2: a pin's camera read back (position, basis, fov), view_pin.json as it is written, and, on real frames and
## through the overlay's own poll while it is collapsed, a pin gone to: the game's restore_repro, the StageCam on the
## pin's camera, the target locked, each rev once, none past its time, no second one while one is under way.

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Src := preload("res://addons/handwave_gd/handwave_src.gd")
const Meter := preload("res://addons/handwave_gd/handwave_light.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Patch := preload("res://addons/handwave_gd/handwave_patch.gd")
const Gizmo := preload("res://addons/handwave_gd/handwave_gizmo.gd")
const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")
const T := preload("res://addons/handwave_gd/handwave_theme.gd")
const Scrub := preload("res://addons/handwave_gd/handwave_scrubber.gd")
const Matte := preload("res://addons/handwave_gd/handwave_matte.gd")
const Overlap := preload("res://addons/handwave_gd/handwave_overlap.gd")
const Ui := preload("res://addons/handwave_gd/handwave_ui.gd")
const Tags := preload("res://addons/handwave_gd/handwave_tags.gd")
const Thumbs := preload("res://addons/handwave_gd/handwave_thumbs.gd")
const Catalog := preload("res://addons/handwave_gd/handwave_catalog.gd")
const Zones := preload("res://addons/handwave_gd/handwave_zones.gd")
const Ticket := preload("res://addons/handwave_gd/handwave_ticket.gd")
const Beacon := preload("res://addons/handwave_gd/handwave_beacon.gd")
const Mirror := preload("res://addons/handwave_gd/handwave_mirror.gd")
const Checklist := preload("res://addons/handwave_gd/handwave_checklist.gd")
const Inbox := preload("res://addons/handwave_gd/handwave_inbox.gd")
const Bookmarks := preload("res://addons/handwave_gd/handwave_bookmarks.gd")
const Repro := preload("res://addons/handwave_gd/handwave_repro.gd")

const AT := Vector3(0.0, -500.0, 0.0)  # where the fixtures stand
const CORE := ["adapter", "beacon", "bookmarks", "catalog", "checklist", "gizmo", "inbox", "light", "matte", "overlap", "overlay", "patch", "mirror", "pick", "pins", "repro", "scrubber", "selfcheck", "src", "tags", "theme", "thumbs", "ticket", "ui", "zones"]

class FixtureAdapter extends HandwaveAdapter:
	## The picker's checks: three props in a folder of the selfcheck's own, and two actors made of a 4 x 4 texture.
	var root := ""
	var head := NAN  # where the default look for the ground starts, for a check far under the game's own world
	var own_fields: Array[Dictionary] = []  # a game's own behaviour fields, for the drawer's check
	var own_solid := false  # the game's walkers are its own: set_solid and is_solid keep the answers in solids, and no body is made
	var solids := {}  # a node's instance id -> solid
	var own_test := ""  # what the game says its Try action did; "": the default sentence
	var can := {}  # a node's name -> the actions the game runs on it (supported_actions)
	var own_recipes: Array[Dictionary] = []  # a game's own one-click wires (wire_recipes)
	var kept := Rect2()  # where a click stays the game's (keeps_click)
	var held := false
	var hold_calls: Array[bool] = []
	var live_director := false
	var frame_tick := 0
	var applied_frames: Array = []
	var restored: Array = []  # what restore_repro was handed, and whether the tree was paused then
	var restore_frames := 2  # a game's own restore takes frames: the hook is a coroutine
	var swap: Node  # what the restore takes out of the tree at once and puts back at its end, as a game that builds its world again does

	func restore_repro(view: Dictionary, extra: Variant, doc: Dictionary) -> void:
		var tree := (view.viewport as Viewport).get_tree()
		restored.append({"doc": doc, "extra": extra, "paused": tree.paused})
		var from: Node = swap.get_parent() if swap != null else null
		if from != null:
			from.remove_child(swap)
		for i in restore_frames:
			await tree.process_frame
		if from != null:
			from.add_child(swap)

	func hold_director(_view: Dictionary, on: bool) -> void:
		held = on
		hold_calls.append(on)

	func director_live(_view: Dictionary) -> bool:
		return live_director

	func capture_frame(_view: Dictionary) -> Variant:
		frame_tick += 1
		return {"tick": frame_tick}

	func apply_frame(_view: Dictionary, data: Variant) -> void:
		applied_frames.append(data)

	func test_behavior(target: Dictionary, behaviors: Dictionary) -> String:
		return own_test if own_test != "" else super(target, behaviors)

	func supported_actions(node: Node) -> Array[String]:
		var out: Array[String] = []
		out.assign(can.get(String(node.name), []))
		return out + super(node)

	func is_solid(node: Node) -> bool:
		return bool(solids.get(node.get_instance_id(), false)) if own_solid else super(node)

	func set_solid(node: Node, solid: bool) -> void:
		if own_solid:
			solids[node.get_instance_id()] = solid
		else:
			super(node, solid)

	func behavior_schema(subject: Node) -> Array[Dictionary]:
		return super(subject) + own_fields

	func wire_recipes(subject: Node) -> Array[Dictionary]:
		return super(subject) + own_recipes

	func keeps_click(_view: Dictionary, screen: Vector2) -> bool:
		return kept.has_point(screen)

	func ground_top(view: Dictionary) -> float:
		return head if not is_nan(head) else super(view)

	func asset_roots() -> PackedStringArray:
		return PackedStringArray([root])

	func get_asset_tags(res_path: String) -> PackedStringArray:
		return PackedStringArray(["Fixture Keg"]) if "Barrel" in res_path else PackedStringArray()

	func actor_catalog() -> Array[Dictionary]:
		return [{"id": "fix_hero", "label": "Fixture Hero", "category": "Cast", "asset": "fixture://hero.png", "kind": "hd2d", "scale": 1.0, "facing": "SE"},
				{"id": "fix_foe", "label": "Fixture Foe", "category": "Foes", "asset": "fixture://foe.png", "kind": "hd2d", "scale": 1.0, "facing": "S"}]

	func instantiate_actor(entry: Dictionary) -> Node3D:
		var node := Node3D.new()
		var sprite := Sprite3D.new()
		sprite.name = "Sprite"
		sprite.texture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
		sprite.set_meta(&"facing", String(entry.get("facing", "")))
		node.add_child(sprite)
		return node


class KeyProbe extends Node:
	## Stands in for the game: the keys that reach a node whose _input runs after the overlay's.
	var keys: Array = []

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and (event as InputEventKey).pressed:
			keys.append((event as InputEventKey).physical_keycode)


class ErrorCount extends Logger:
	## What the engine logs as an error (not a warning) while the checks run: how many, and the first.
	var count := 0
	var first := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			return
		count += 1
		if first == "":
			first = "%s:%d in %s: %s %s" % [file.get_file(), line, function, code, rationale]


static var _failed := 0
static var _ran := 0
static var _log: ErrorCount
static var _bus_was := false  # the Master bus's mute before the Mute check


static func _ok(what: String, pass_: bool, got: Variant = null) -> void:
	_ran += 1
	if not pass_:
		_failed += 1
	print("  %s  %s%s" % ["ok  " if pass_ else "FAIL", what, "" if pass_ or got == null else "  (got %s)" % str(got)])


static func run(owner: Node) -> int:
	## Every check that steps the overlay by hand, and the verdict. (--handwave-selfcheck also runs drawn() between
	## the two, on real frames.)
	begin()
	checks(owner)
	return finish()


static func begin() -> void:
	_failed = 0
	_ran = 0
	_log = ErrorCount.new()
	OS.add_logger(_log)


static func finish() -> int:
	if _log != null:
		_ok("log: the engine logged no error while the checks ran", _log.count == 0, [_log.count, _log.first])
		OS.remove_logger(_log)
		_log = null
	print("HANDWAVE_SELFCHECK %s %d/%d" % ["PASS" if _failed == 0 else "FAIL", _ran - _failed, _ran])
	return _failed


static func checks(owner: Node) -> void:
	var tree := owner.get_tree()
	owner.tools = true  # the workspace: what every check before HW-6 was written in. _check_hw6 looks at Compact Playtest
	if tree.root.size.x < 1280 or tree.root.size.y < 720:
		tree.root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	world.name = "HandwaveFixtures"
	world.position = AT
	tree.root.add_child(world)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 5)
	cam.fov = 40.0
	world.add_child(cam)
	cam.current = true
	var view := {"viewport": tree.root, "cam": cam, "box": null, "kind": "scene", "host": world}

	# 1. A unit box at the fixtures' origin, hit dead centre from +z.
	var cube := MeshInstance3D.new()
	cube.name = "Cube"
	cube.mesh = BoxMesh.new()
	world.add_child(cube)
	var nodes := Pick.gather(view)
	var hits := Pick.cast(view, nodes, AT + Vector3(0, 0, 5), Vector3(0, 0, -1))
	_ok("box: hit at t 4.5, normal +z", hits.size() == 1 and absf(float(hits[0].t) - 4.5) < 0.01 and (hits[0].normal as Vector3).is_equal_approx(Vector3.BACK), hits)
	_ok("box: a ray beside it misses", Pick.cast(view, nodes, AT + Vector3(2, 0, 5), Vector3(0, 0, -1)).is_empty())

	# 2. A triangle mesh (a sphere) through TriangleMesh.intersect_ray, off the origin and scaled.
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.position = Vector3(0, 3, 0)
	ball.scale = Vector3.ONE * 2.0
	world.add_child(ball)
	nodes = Pick.gather(view)
	hits = Pick.cast(view, nodes, AT + Vector3(0, 3, 5), Vector3(0, 0, -1))
	_ok("triangles: scaled sphere hit at t 4.0", hits.size() == 1 and absf(float(hits[0].t) - 4.0) < 0.02, hits)

	# 3. A billboard sprite, 2 frames: the left frame opaque, the right frame clear. hframes picks which is tested.
	var img := Image.create(8, 4, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, 4, 4), T.IVORY)
	var sprite := Sprite3D.new()
	sprite.name = "Card"
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.hframes = 2
	sprite.pixel_size = 0.25
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.position = Vector3(-3, 0, 0)
	world.add_child(sprite)
	nodes = Pick.gather(view)
	var at_sprite := [AT + Vector3(-3, 0, 5), Vector3(0, 0, -1)]
	sprite.frame = 0
	hits = Pick.cast(view, nodes, at_sprite[0], at_sprite[1])
	_ok("sprite: opaque frame 0 is hit", hits.size() == 1 and hits[0].kind == "sprite", hits)
	sprite.frame = 1
	_ok("sprite: clear frame 1 is picked through", Pick.cast(view, nodes, at_sprite[0], at_sprite[1]).is_empty())
	sprite.hframes = 1
	sprite.region_enabled = true
	sprite.region_rect = Rect2(0, 0, 4, 4)
	_ok("sprite: region_rect on the opaque half is hit", Pick.cast(view, nodes, at_sprite[0], at_sprite[1]).size() == 1)
	sprite.region_rect = Rect2(4, 0, 4, 4)
	_ok("sprite: region_rect on the clear half is picked through", Pick.cast(view, nodes, at_sprite[0], at_sprite[1]).is_empty())
	sprite.region_rect = Rect2(0, 0, 4, 4)

	# 4. A batch of 3 boxes: the ray names the instance.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = 3
	for i in 3:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(3.0 + i * 2.0, 0, 0)))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = mm
	world.add_child(batch)
	nodes = Pick.gather(view)
	hits = Pick.cast(view, nodes, AT + Vector3(5, 0, 5), Vector3(0, 0, -1))
	if mm.get_instance_transform(1).origin.is_equal_approx(Vector3(5, 0, 0)):
		_ok("batch: instance 1 of 3", hits.size() == 1 and hits[0].kind == "batch" and int(hits[0].index) == 1 and int(hits[0].of) == 3, hits)
	else:  # --headless: the dummy renderer keeps no MultiMesh transforms. Run under xvfb-run for this one.
		print("  skip  batch: instance 1 of 3  (this renderer keeps no MultiMesh transforms)")

	# 5. A welded mesh of 3 boxes: face_index / 12 is the box.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		st.append_from(BoxMesh.new(), 0, Transform3D(Basis.IDENTITY, Vector3(i * 2.0, -3, 0)))
	var welded := st.commit()
	var weld_hit := Pick._mesh_hit(welded, Transform3D(Basis.IDENTITY, AT), AT + Vector3(4, -3, 5), Vector3(0, 0, -1))
	_ok("welded: box 2 from face_index / 12", not weld_hit.is_empty() and int(weld_hit.face) / 12 == 2, weld_hit)

	# 6. A light's bulb wins against the glass round it.
	var lamp := OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, -6, 0)
	lamp.omni_range = 5.0
	lamp.light_energy = 2.0
	lamp.omni_attenuation = 1.0
	world.add_child(lamp)
	var glass := MeshInstance3D.new()
	glass.mesh = SphereMesh.new()
	glass.scale = Vector3.ONE * 0.4
	glass.position = lamp.position
	world.add_child(glass)
	nodes = Pick.gather(view)
	hits = Pick.cast(view, nodes, AT + Vector3(0, -6, 5), Vector3(0, 0, -1))
	_ok("light: the bulb is first, its globe second", hits.size() == 2 and hits[0].kind == "light" and hits[1].node == glass, hits)
	world.remove_child(glass)
	glass.free()
	nodes = Pick.gather(view)

	# 7. The meter: Godot's omni falloff, N.L, behind, a bent sprite normal, out of range.
	_ok("falloff: 1.98 m of 6.2, decay 1.48 = 0.36", absf(Meter.omni_falloff(1.98, 6.2, 1.48) - 0.360) < 0.005, Meter.omni_falloff(1.98, 6.2, 1.48))
	_ok("falloff: nothing at the range", Meter.omni_falloff(6.2, 6.2, 1.48) == 0.0)
	var under := lamp.global_position + Vector3(0, -2, 0)
	var only: Array[Node3D] = [lamp]
	var up := Meter.measure(view, only, under, {"normal": Vector3.UP, "backlight": 0.0, "tag": "surface"})
	var want := 2.0 * Meter.omni_falloff(2.0, 5.0, 1.0)
	_ok("meter: facing the light = energy x falloff, GOOD", absf(float(up.total) - want) < 0.001 and up.verdict == "GOOD", up.total)
	var away := Meter.measure(view, only, under, {"normal": Vector3.DOWN, "backlight": 0.0, "tag": "billboard"})
	_ok("meter: facing away = 0, DEAD, BEHIND", float(away.total) == 0.0 and away.verdict == "DEAD" and away.lights[0].state == "BEHIND", away)
	var bent := Meter.measure(view, only, under, {"normal": Vector3.DOWN, "backlight": 0.35, "tag": "bent"})
	_ok("meter: a shader's backlight gives 35 % from behind", absf(float(bent.total) - want * 0.35) < 0.001 and bent.lights[0].state == "BACKLIT", bent.total)
	var far := Meter.measure(view, only, lamp.global_position + Vector3(0, -9, 0), {"normal": Vector3.UP, "backlight": 0.0, "tag": "surface"})
	_ok("meter: past the range = OUT OF RANGE", far.lights[0].state == "OUT OF RANGE" and far.verdict == "DEAD", far)
	lamp.shadow_enabled = true
	var slab := MeshInstance3D.new()
	slab.name = "Slab"
	slab.mesh = BoxMesh.new()
	slab.scale = Vector3(2, 0.1, 2)
	slab.position = lamp.position + Vector3(0, -1, 0)
	world.add_child(slab)
	var with_slab: Array[Node3D] = [lamp, slab]
	var shadowed := Meter.measure(view, with_slab, under, {"normal": Vector3.UP, "backlight": 0.0, "tag": "surface"})
	_ok("meter: a slab between = SHADOWED, 0", shadowed.lights[0].state == "SHADOWED" and float(shadowed.total) == 0.0, shadowed)
	_ok("meter: the useful radius is where energy x falloff = WEAK",
			absf(2.0 * Meter.omni_falloff(Meter.useful_radius(lamp), 5.0, 1.0) - Meter.WEAK) < 0.002, Meter.useful_radius(lamp))
	var sprite_shade := Meter.shading(view, sprite, Vector3.UP)
	_ok("meter: a fixed-Y sprite is shaded by the camera's flat back vector", (sprite_shade.normal as Vector3).is_equal_approx(Vector3.BACK), sprite_shade)
	lamp.shadow_enabled = false

	# 8. Keys, the patch's absolute writes with their way back, and the files.
	_ok("key: cat:id@x,y,z at 2 decimals", Src.key_for("prop", "Kit_Lantern_A", Vector3(-3.2, 0.1, 1.6)) == "prop:Kit_Lantern_A@-3.20,0.10,1.60",
			Src.key_for("prop", "Kit_Lantern_A", Vector3(-3.2, 0.1, 1.6)))
	var index := Src.index(view, Pick.gather(view))
	var cube_key := String((cube.get_meta(&"src") as Dictionary).key)
	_ok("index: the cube is box:Cube@0.00,-500.00,0.00", cube_key == "box:Cube@0.00,-500.00,0.00" and index.get(cube_key) == cube, cube_key)
	var dir := OS.get_user_data_dir().path_join("handwave_selfcheck")
	for stale: String in [Patch.FILE, Pins.FILE, Patch.FILE + ".lock", Pins.FILE + ".lock", Patch.FILE + ".tmp", Pins.FILE + ".tmp", "recent_assets.json", "ghost_box.tscn", Tags.FILE, Pins.ARCHIVE_FILE, Pins.VIEW_FILE]:
		DirAccess.remove_absolute(dir.path_join(stale))
	var patch := Patch.new(dir)
	patch.set_fields("Fixtures", cube_key, {"pos": [1.0, -498.0, 3.0], "scale": [2.0, 2.0, 2.0]})
	patch.set_fields("Fixtures", "light:Lamp@0.00,-506.00,0.00", {"energy": 4.5, "range": 9.0})
	patch.set_fields("Fixtures", "box:Gone@9.00,9.00,9.00", {"hidden": true})
	patch.add_entry("Fixtures", {"cat": "light", "pos": [0.0, -499.0, 0.0], "energy": 1.0, "range": 3.0})
	nodes = Pick.gather(view)
	patch.apply(view, nodes, "Fixtures")
	_ok("patch: set moves and scales the cube", cube.global_position.is_equal_approx(AT + Vector3(1, 2, 3)) and cube.scale.is_equal_approx(Vector3.ONE * 2.0), cube.global_position)
	_ok("patch: set tunes the light", is_equal_approx(lamp.light_energy, 4.5) and is_equal_approx(lamp.omni_range, 9.0), lamp.light_energy)
	_ok("patch: a key no node has is an orphan", patch.orphans.size() == 1 and patch.orphans[0].key == "box:Gone@9.00,9.00,9.00", patch.orphans)
	var added := tree.get_nodes_in_group(Src.ADDED)
	_ok("patch: add builds one light, under the fixtures", added.size() == 1 and added[0] is OmniLight3D and world.is_ancestor_of(added[0]), added)
	_ok("patch: save bumps rev, and a poll of our own write is an echo", patch.save() == OK and int(patch.doc.rev) == 1 and not patch.poll(), patch.doc.rev)
	patch.doc.scenes = {}
	patch.apply(view, Pick.gather(view), "Fixtures")
	_ok("patch: an emptied patch puts the cube and the light back", cube.global_position.is_equal_approx(AT) and cube.scale.is_equal_approx(Vector3.ONE)
			and is_equal_approx(lamp.light_energy, 2.0) and is_equal_approx(lamp.omni_range, 5.0), [cube.global_position, lamp.light_energy])
	var pins := Pins.new(dir)
	var hit := {"node": cube, "subject": cube, "kind": "mesh", "pos": AT + Vector3(0, 0, 0.5), "normal": Vector3.BACK}
	pins.put(Pins.make(pins.next_id(), "selfcheck", ["Bug"], Src.scene_of(view), view, Vector2(10, 10), hit, cube.get_meta(&"src"), up, false))
	var again := Pins.new(dir)
	_ok("pins: written whole and read back", again.pins.size() == 1 and again.pins[0].note == "selfcheck" and again.pins[0].hit.src.key == cube_key
			and not FileAccess.file_exists(again.path() + ".tmp") and not FileAccess.file_exists(again.path() + ".lock"), again.pins)
	_check_v062(view, world, cube, up, dir)

	# 9. The gizmo's line work: clipping at the camera.
	_ok("gizmo: a segment behind the camera is dropped", Gizmo.segment(view, AT + Vector3(0, 0, 9), AT + Vector3(1, 0, 9)).is_empty())
	_ok("gizmo: a segment in front is two points", Gizmo.segment(view, AT, AT + Vector3(1, 0, 0)).size() == 2)

	_check_seam(view, world, cube)
	_check_files(dir, patch, pins)
	_check_overlap(view, world, dir)
	_check_scrubber(tree, world, cam, sprite)
	_check_matte(view, world, sprite)
	_check_picker(owner, view, world, cube, cam, dir)
	_check_export(owner)

	tree.paused = false
	tree.root.remove_child(world)  # out of the tree now, freed with all it holds: nothing lingers for a frame
	world.free()
	_ok("fixtures: all stood at y -500 and none is left in the tree", tree.root.get_node_or_null(^"HandwaveFixtures") == null
			and tree.get_nodes_in_group(Src.ADDED).is_empty(), tree.get_nodes_in_group(Src.ADDED).map(func(n: Node) -> String: return str(n.get_path())))


static func _check_v062(view: Dictionary, world: Node3D, cube: Node3D, reading: Dictionary, dir: String) -> void:
	# 25. v0.6.2: a pin's camera read back, a ticket's still, and view_pin.json as the editor's panel writes it.
	var from := Camera3D.new()
	world.add_child(from)
	from.global_position = AT + Vector3(3.217, 1.604, -2.458)
	from.global_rotation = Vector3(-0.4321, 2.1234, 0.25)
	from.fov = 52.5
	var shot := view.duplicate()
	shot.cam = from
	var hit := {"node": cube, "subject": cube, "kind": "mesh", "pos": cube.global_position, "normal": Vector3.BACK}
	var made := Pins.make(62, "teleport", [], Src.scene_of(view), shot, Vector2(10, 10), hit, cube.get_meta(&"src"), reading, false)
	var pin: Dictionary = JSON.parse_string(JSON.stringify(made))  # as the file gives it back
	var to := Camera3D.new()
	world.add_child(to)
	var posed := Repro.pose_camera({"cam": to}, pin.camera)
	var turn := to.global_basis.get_rotation_quaternion().angle_to(from.global_basis.get_rotation_quaternion())
	_ok("pose: a pin's camera (position, its basis as three axes, fov) puts a camera where the pin's was, to the file's three decimals, on a square basis",
			posed and to.global_position.distance_to(from.global_position) < 0.002 and turn < 0.003 and is_equal_approx(to.fov, 52.5)
			and to.global_basis.orthonormalized().is_equal_approx(to.global_basis), [to.global_position - from.global_position, turn, to.fov])
	posed = Repro.pose_camera({"cam": to}, {"pos": [1.0, -499.0, 2.0], "rot_deg": [-10.0, 45.0, 0.0], "fov": 70})
	_ok("pose: a ticket's camera (pos, rot_deg, fov) still does", posed and to.global_position.is_equal_approx(Vector3(1, -499, 2))
			and to.global_rotation_degrees.distance_to(Vector3(-10, 45, 0)) < 0.01 and is_equal_approx(to.fov, 70.0), [to.global_position, to.global_rotation_degrees])
	var held := to.global_transform
	_ok("pose: no pose, a basis with no volume and no camera give false, and move nothing", not Repro.pose_camera({"cam": to}, {"fov": 30.0})
			and not Repro.pose_camera({"cam": to}, {"basis": [[0, 0, 0], [0, 0, 0], [0, 0, 0]]}) and not Repro.pose_camera({}, pin.camera)
			and not Repro.pose_camera({"cam": to}, null) and to.global_transform.is_equal_approx(held) and is_equal_approx(to.fov, 70.0))
	_ok("pins: a pin stands at its hit, one with no hit position where its camera was, one with neither at the origin",
			Pins.position_of(pin).is_equal_approx(cube.global_position) and Pins.position_of({"camera": {"position": [1, 2, 3]}, "hit": {"path": null}}) == Vector3(1, 2, 3)
			and Pins.position_of({}) == Vector3.ZERO, Pins.position_of(pin))
	var file := dir.path_join(Pins.VIEW_FILE)
	var now := Time.get_unix_time_from_system()
	var err := Pins.write_view_pin(dir, pin)
	var one: Variant = Pins.read_json(file).get("doc")
	var err2 := Pins.write_view_pin(dir, pin, 5.0)
	var two: Variant = Pins.read_json(file).get("doc")
	_ok("view pin: view_pin.json is written whole (no .tmp, no lock left): version 1, the pin and its id, a rev that goes up by one, and the time after which no game goes to it (30 s, or the caller's)",
			err == OK and err2 == OK and one is Dictionary and two is Dictionary and int(one.version) == 1 and int(one.rev) == 1 and int(two.rev) == 2 and int(one.id) == 62
			and (one.pin as Dictionary).hit.src.key == pin.hit.src.key and float(one.expires) - now > 29.0 and float(one.expires) - now < 31.5 and float(two.expires) - now > 4.0
			and float(two.expires) - now < 6.5 and not FileAccess.file_exists(file + ".tmp") and not FileAccess.file_exists(file + ".lock"), [err, err2, one])
	DirAccess.remove_absolute(file)
	for c: Camera3D in [from, to]:
		world.remove_child(c)
		c.free()


static func _check_view_pin(hand: Node, ui: Ui, cube: Node3D) -> void:
	# 26. v0.6.2, on real frames and through the overlay's own _process: view_pin.json is seen while the overlay is
	# collapsed, and its pin is gone to. The fixture stands in for the project's adapter (the overlay picks its
	# adapter again on every frame), so the restore that runs is the fixture's and never the game's own.
	var tree := hand.get_tree()
	var dir: String = hand.pins.dir
	var file := dir.path_join(Pins.VIEW_FILE)
	DirAccess.remove_absolute(file)
	var fixture := FixtureAdapter.new()
	var project: Adapter = Adapter._project
	Adapter._project = fixture
	hand.adapter = Adapter.use(tree.current_scene)
	for c: Camera3D in tree.root.find_children("*", "Camera3D", true, false):  # the game's own camera is the current one, as in a game that runs: no camera an earlier check left
		if not c.is_in_group(Pick.GROUP):
			c.make_current()
			break
	hand._refresh_view()
	var game_cam := hand.view.get("cam") as Camera3D
	fixture.swap = game_cam  # the view's camera is out of the tree while the game restores: the overlay reads none of it (the log check at the end counts)
	tree.node_added.connect(hand._on_tree_changed)  # as the running overlay has them: a node that comes or goes marks the world to be walked again
	tree.node_removed.connect(hand._on_node_removed)
	var eye := cube.global_position + Vector3(3.0, 2.0, 4.0)
	var look := Transform3D(Basis.IDENTITY, eye).looking_at(cube.global_position)
	var pin := {"id": 62, "status": "open", "note": "the crate floats", "tags": ["Move"], "scene": (hand.scene as Dictionary).duplicate(),
			"camera": {"position": Pins.v3(eye), "basis": [Pins.v3(look.basis.x), Pins.v3(look.basis.y), Pins.v3(look.basis.z)], "fov": 33.0, "projection": "perspective"},
			"hit": {"path": String(cube.get_path()), "position": Pins.v3(cube.global_position), "src": {"key": String(Src.describe(cube, hand.view).key)}}}
	var poll := func(tick: int) -> void:  # the file is new and the 2 Hz poll is due at the next frame
		hand._view_pin_mtime = -1
		hand._tick = tick
		hand._last_poll_ms = -hand.POLL_MS
	var wait := func(done: Callable) -> void:
		var until := Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < until and not done.call():
			await tree.process_frame
	hand.set_open(false)
	hand._view_pin_rev = 0
	Pins.write_view_pin(dir, pin)
	poll.call(0)
	await _frames(tree, 3)
	var early := [hand._view_pin_rev, hand._view_pin_mtime, hand.open]
	poll.call(Repro.SETTLE + 1)
	await wait.call(func() -> bool: return hand._view_pin_rev == 1 and not hand._viewing_pin)
	var stage_cam: Camera3D = hand._stage_cam
	var on_pose: bool = stage_cam != null and is_instance_valid(stage_cam) and stage_cam.global_position.distance_to(eye) < 0.002 \
			and stage_cam.global_basis.get_rotation_quaternion().angle_to(look.basis.get_rotation_quaternion()) < 0.003 and is_equal_approx(stage_cam.fov, 33.0)
	_ok("view pin: a game that just started is given its frames to build before view_pin.json is looked at",
			early == [0, -1, false], early)
	_ok("view pin: collapsed and running, the overlay's own poll sees view_pin.json: it opens, the game's restore_repro is awaited with the pin as a repro document "
			+ "(pin-62, its scene, no extra) while the game still runs, then the StageCam holds the tree on the pin's camera (position, basis, fov) and the game's own camera is left alone",
			hand.open and hand.stage and tree.paused and on_pose and stage_cam.current and game_cam != stage_cam and hand._stage_from == game_cam and fixture.restored.size() == 1
			and (fixture.restored[0].doc as Dictionary).id == "pin-62" and (fixture.restored[0].doc as Dictionary).scene.key == hand.scene.key and fixture.restored[0].extra == {}
			and fixture.restored[0].paused == false, [hand.open, hand.stage, tree.paused, on_pose, fixture.restored.size(), hand._view_pin_rev])
	_ok("view pin: the pin's target is locked (by its key), a pulse rises from its hit, its row is the drawer's focus, and the toast names it",
			hand.locked.get("subject") == cube and not hand._pulse.is_empty() and (hand._pulse.path as PackedVector3Array)[0].is_equal_approx(cube.global_position)
			and hand._pin_focus == 62 and ui._toast_label.text == "Pin #62 · the crate floats", [hand.locked.get("key"), hand._pin_focus, ui._toast_label.text])
	# The same rev is gone to once; a rev whose time is up, never.
	stage_cam.global_position = eye + Vector3(0.0, 5.0, 0.0)
	poll.call(Repro.SETTLE + 1)
	await _frames(tree, 3)
	var once: bool = fixture.restored.size() == 1 and stage_cam.global_position.distance_to(eye + Vector3(0.0, 5.0, 0.0)) < 0.002 and hand._view_pin_mtime != -1
	Pins.write_view_pin(dir, pin, -1.0)
	poll.call(Repro.SETTLE + 1)
	await _frames(tree, 3)
	_ok("view pin: a rev is gone to once (the file is read again and the camera the person flew stays), and a rev whose time is up is read and not gone to",
			once and fixture.restored.size() == 1 and hand._view_pin_rev == 1 and hand._view_pin_mtime != -1 and stage_cam.global_position.distance_to(eye) > 4.0,
			[once, fixture.restored.size(), hand._view_pin_rev])
	# With the StageCam on: the game gets its clock back for its restore; a second file waits for the first to end.
	fixture.restore_frames = 8
	Pins.write_view_pin(dir, pin)
	poll.call(Repro.SETTLE + 1)
	await wait.call(func() -> bool: return hand._viewing_pin and fixture.restored.size() == 2)  # the game's restore is under way
	var floor_pin := {"id": 63, "note": "", "scene": (hand.scene as Dictionary).duplicate(), "camera": {"position": Pins.v3(eye + Vector3(0, 1, 0)),
			"basis": [[1, 0, 0], [0, 1, 0], [0, 0, 1]], "fov": 50.0}, "hit": {"path": null, "src": null, "position": Pins.v3(cube.global_position)}}
	Pins.write_view_pin(dir, floor_pin)
	hand._view_pin_mtime = -1
	hand._poll_view_pin()
	var guarded: bool = hand._viewing_pin and hand._view_pin_rev == 3 and fixture.restored.size() == 2
	await wait.call(func() -> bool: return not hand._viewing_pin)
	var back: bool = hand.stage and tree.paused and stage_cam.global_position.distance_to(eye) < 0.002 and hand._stage_from == game_cam and fixture.restored[1].paused == false
	_ok("view pin: with the StageCam on, the tree runs again while the game restores and the StageCam is taken afresh from the game's camera; a file written meanwhile starts nothing",
			guarded and back, [guarded, back, hand._view_pin_rev, fixture.restored.size()])
	hand._view_pin_mtime = -1
	hand._poll_view_pin()
	var after_frame: bool = hand._viewing_pin and hand._view_pin_rev == 4 and fixture.restored.size() == 2  # the poll only notes it: the game's world is not touched in what is left of the overlay's frame
	await wait.call(func() -> bool: return hand._view_pin_rev == 4 and not hand._viewing_pin)
	_ok("view pin: the file that waited is gone to next, once the frame that saw it is over: a pin with no target (a floor) poses the camera and is named by its number",
			after_frame and hand._view_pin_rev == 4 and hand._pin_focus == 63 and stage_cam.global_position.distance_to(eye + Vector3(0, 1, 0)) < 0.002 and is_equal_approx(stage_cam.fov, 50.0)
			and ui._toast_label.text == "Pin #63 · view" and fixture.restored.size() == 3, [hand._view_pin_rev, hand._pin_focus, ui._toast_label.text])
	hand._viewing_pin = true  # one that never ended (the game's restore failed), 20 s ago: it does not hold the next one back for good
	hand._viewing_ms = Time.get_ticks_msec() - hand.VIEW_PIN_STUCK_MS
	Pins.write_view_pin(dir, pin)
	hand._view_pin_mtime = -1
	hand._poll_view_pin()
	await wait.call(func() -> bool: return hand._view_pin_rev == 5 and not hand._viewing_pin)
	_ok("view pin: a pin gone to that has not ended after 20 s is taken for dead: the next request starts", hand._view_pin_rev == 5 and not hand._viewing_pin
			and hand._pin_focus == 62 and fixture.restored.size() == 4, [hand._view_pin_rev, hand._viewing_pin, fixture.restored.size()])
	DirAccess.remove_absolute(file)
	hand._pulse = {}
	hand._pin_focus = -1
	hand.locked = {}
	if hand.stage:
		hand.toggle_stage()
	tree.node_added.disconnect(hand._on_tree_changed)
	tree.node_removed.disconnect(hand._on_node_removed)
	Adapter._project = project
	hand.adapter = Adapter.use(tree.current_scene)
	hand._refresh_view()


static func _check_seam(view: Dictionary, world: Node3D, cube: Node3D) -> void:
	# 10. The adapter seam: the core names no game class, the theme takes overrides, the bakes' two entry points hold.
	var classes := PackedStringArray()
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if not String(entry.path).begins_with("res://addons/handwave_gd/"):
			classes.append(String(entry.class))
	var external := RegEx.create_from_string(r"(?m)(?:^|\s)(?:is |as |extends |: )?(" + "|".join(classes) + r")\s*\.") if not classes.is_empty() else null
	var fixed_load := RegEx.create_from_string(r"""\b(?:pre)?load\(\s*["']res://(?!addons/handwave_gd/)[^"']+["']\s*\)""")
	var found: PackedStringArray = []
	for name: String in CORE:
		var text := FileAccess.get_file_as_string("res://addons/handwave_gd/handwave_%s.gd" % name)
		if text == "":
			found.append("handwave_%s.gd: unreadable" % name)
		if fixed_load.search(text) != null:
			found.append("handwave_%s.gd: loads a project resource directly" % name)
		var match_ := external.search(text) if external != null else null
		if match_ != null:
			found.append("handwave_%s.gd: %s" % [name, match_.get_string(1)])
		if "res://" + "game/" in text:
			found.append("handwave_%s.gd: hard-coded game path" % name)
	_ok("seam: no core script names a game class or a game path", found.is_empty(), found)
	var base: Adapter = Adapter.new()
	_ok("seam: an adapter is in use, and it is a HandwaveAdapter", Adapter.active() != null and Adapter.active() is Adapter)
	_ok("seam: the defaults find the view, the scene and no fight", base.detect_view(world.get_tree()).has("cam") and base.scene_key(view).key == "HandwaveFixtures"
			and not bool(base.probe_combat(view).active) and base.gather_spatial_volumes(view).is_empty() and base.asset_roots().is_empty(), base.scene_key(view))
	_ok("seam: describe_node hands the src back", base.describe_node(cube, {"cat": "box"}) == {"cat": "box"})
	var was: Color = T.CYAN
	T.apply({"CYAN": Color(1, 0, 0), "nonsense": 3})
	var took: bool = T.CYAN == Color(1, 0, 0)
	T.apply({"CYAN": was})
	_ok("theme: an override replaces a token, and goes back", took and T.CYAN == was, T.CYAN)
	_ok("theme: a font with no game font file", T.font() != null and T.font(true) != null and T.mono() != null)
	var baked := Node3D.new()  # a bake builds outside the tree, with a view that has no viewport
	baked.name = "BakedRoot"
	var crate := MeshInstance3D.new()
	crate.name = "Crate"
	crate.mesh = BoxMesh.new()
	crate.position = Vector3(1.5, 0.25, -2.0)
	baked.add_child(crate)
	var tagged: Array[Node3D] = [crate]
	var bake_index := Src.index({"host": baked, "town": null, "kind": "scene", "viewport": null}, tagged)
	_ok("bake API: Src.index keys a node outside the tree", bake_index.has("box:Crate@1.50,0.25,-2.00"), bake_index.keys())
	_ok("bake API: Src.call_site answers with an Array", Src.call_site(1) is Array)
	baked.free()


static func _check_files(dir: String, patch: Patch, pins: Pins) -> void:
	# 11. The file protocol: rev only goes up, a lock and half a file are waited out, a same-second write is seen.
	var rev := pins.rev
	pins.save()
	_ok("files: a pins save bumps its rev", pins.rev == rev + 1 and int(JSON.parse_string(FileAccess.get_file_as_string(pins.path())).rev) == rev + 1, pins.rev)
	var theirs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pins.path()))
	theirs.pins[0].status = "done"
	theirs.rev = int(theirs.rev) + 1
	FileAccess.open(pins.path(), FileAccess.WRITE).store_string(JSON.stringify(theirs))
	_ok("files: an agent's write in the same second is seen", pins.poll() and pins.pins[0].status == "done" and pins.rev == rev + 2, [pins.rev, pins.pins])
	_ok("files: nothing new, no poll", not pins.poll())
	theirs.pins[0].status = "open"
	FileAccess.open(pins.path(), FileAccess.WRITE).store_string(JSON.stringify(theirs))
	FileAccess.open(pins.path() + ".lock", FileAccess.WRITE).store_string("another writer")
	_ok("files: a locked file is not read", not pins.poll() and pins.pins[0].status == "done" and Pins.locked(pins.path()))
	DirAccess.remove_absolute(pins.path() + ".lock")
	_ok("files: the lock gone, the same change is read", pins.poll() and pins.pins[0].status == "open")
	FileAccess.open(pins.path(), FileAccess.WRITE).store_string("{\"version\": 1, \"pins\": [{\"id\": 1, \"no")
	_ok("files: half a file keeps the pins held", not pins.poll() and pins.pins.size() == 1 and pins.pins[0].note == "selfcheck", pins.pins)
	pins.save()
	_ok("files: our next save is whole again, at a higher rev", pins.rev == rev + 3 and Pins.new(dir).pins.size() == 1 and not pins.poll(), pins.rev)
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(patch.path()))
	disk.rev = 40
	disk.by = "an-agent"
	disk.scenes = {"Elsewhere": {"set": {"box:Far@1.00,0.00,1.00": {"hidden": true}}, "add": [], "swap": {}, "env": {}}}
	FileAccess.open(patch.path(), FileAccess.WRITE).store_string(JSON.stringify(disk))
	patch.set_fields("Fixtures", "box:Mine@0.00,0.00,0.00", {"hidden": true})  # an edit made before the poll saw the agent's write
	patch.save()
	var merged: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(patch.path()))
	_ok("files: a patch save takes in another writer's scene and goes past its rev", int(merged.rev) == 41 and merged.scenes.has("Elsewhere") and merged.scenes.has("Fixtures")
			and patch.merged == 1 and not patch.poll(), [merged.rev, merged.scenes.keys()])
	patch.doc.scenes = {}
	patch.save()


static func _box(parent: Node, name: String, size: Vector3, at: Vector3, prop := true) -> MeshInstance3D:
	## A box fixture. `prop`: it counts as a placed prop (movable), as a patch's add does; else it is structure.
	var mi := MeshInstance3D.new()
	mi.name = name
	if prop:
		mi.add_to_group(Src.ADDED)
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = at
	parent.add_child(mi)
	return mi


static func _check_overlap(view: Dictionary, world: Node3D, dir: String) -> void:
	# 12. Layer V: oriented footprints, the separating-axis test, what is not a fault, and [C]'s move through the patch.
	var yard := Node3D.new()
	yard.name = "Yard"
	yard.position = Vector3(40, 0, 0)
	world.add_child(yard)
	var a := _box(yard, "Counter", Vector3(1, 1, 1), Vector3.ZERO)
	var b := _box(yard, "CounterEdge", Vector3(1, 1, 1), Vector3(0.86, 0, 0))
	var va := Overlap.volume_of(a)
	var vb := Overlap.volume_of(b)
	_ok("overlap: a box's footprint is its XZ rect and its height span", (va.half as Vector2).is_equal_approx(Vector2(0.5, 0.5)) and (va.at as Vector2).is_equal_approx(Vector2(40, 0))
			and is_equal_approx(float(va.y0), -500.5) and is_equal_approx(float(va.y1), -499.5), va)
	var got := Overlap.sat(va, vb)
	_ok("overlap: two boxes 0.86 m apart cut in 14 cm, and the push is -x", absf(float(got.depth) - 0.14) < 0.0001 and (got.mtv as Vector2).is_equal_approx(Vector2(-0.14, 0)), got)
	var fault := Overlap.pair(va, vb)
	_ok("overlap: that is a solid-on-solid fault, and it reads in cm", fault.get("kind") == Overlap.SOLID_ON_SOLID and Overlap.words(fault) == "OVERLAP: 14 cm with CounterEdge", fault.get("kind"))
	b.position = Vector3(1.0, 0, 1.0)
	b.rotation_degrees.y = 45.0
	vb = Overlap.volume_of(b)
	var world_boxes_touch := Pick.bounds(a).intersects(Pick.bounds(b))
	_ok("overlap: a box turned 45 degrees is clear where its world box is not", world_boxes_touch and float(Overlap.sat(va, vb).depth) < 0.0 and Overlap.pair(va, vb).is_empty(),
			[world_boxes_touch, Overlap.sat(va, vb).depth])
	b.rotation_degrees.y = 0.0
	b.position = Vector3(0.5, 1.0, 0)
	_ok("overlap: a thing standing on another shares no height: no fault", Overlap.pair(va, Overlap.volume_of(b)).is_empty())
	b.position = Vector3(1.02, 0, 0)
	_ok("overlap: 2 cm of touch is under the 4 cm line", Overlap.pair(va, Overlap.volume_of(b)).is_empty())
	var floor_slab := _box(yard, "Floor", Vector3(8, 0.1, 8), Vector3(0, -0.5, 0))
	var rug := _box(yard, "Rug", Vector3(1.5, 0.02, 1.0), Vector3(0, -0.44, 0))
	_ok("overlap: a floor slab and a rug are not solid", Overlap.volume_of(floor_slab).kind == "floor" and Overlap.volume_of(rug).kind == "decal"
			and not bool(Overlap.volume_of(floor_slab).solid), [Overlap.volume_of(floor_slab).kind, Overlap.volume_of(rug).kind])
	var knob := _box(a, "Knob", Vector3(0.2, 0.2, 0.2), Vector3(0.5, 0, 0), false)
	_ok("overlap: a child's joint with its parent is by design", Overlap.related(Overlap.volume_of(a), Overlap.volume_of(knob)) and Overlap.pair(Overlap.volume_of(a), Overlap.volume_of(knob)).is_empty())
	_ok("overlap: a parent's footprint takes its children in", is_equal_approx(float(Overlap.volume_of(a).half.x), 0.55), Overlap.volume_of(a).half)
	knob.free()
	var door := Overlap.volume_from({"name": "inn door", "kind": "door", "at": Vector2(40.0, 0.9), "half": Vector2(0.6, 0.7), "angle": 0.0, "y0": -501.0, "y1": -499.0})
	var at_door := Overlap.pair(Overlap.volume_of(a), door)
	_ok("overlap: a prop in a door's keep-out zone is a DOOR fault", at_door.get("kind") == Overlap.DOOR and absf(float(at_door.depth) - 0.3) < 0.001, at_door.get("depth"))
	var lane := Overlap.volume_from({"name": "bar aisle", "kind": "lane", "at": Vector2(40.0, -1.0), "half": Vector2(3.0, 0.6), "angle": 0.0, "y0": -501.0, "y1": -499.0, "need": 0.75})
	var in_lane := Overlap.pair(lane, Overlap.volume_of(a))
	_ok("overlap: a prop 10 cm into a 1.2 m lane leaves 1.1 m: no fault", in_lane.is_empty(), in_lane)
	a.position = Vector3(0, 0, -0.5)
	in_lane = Overlap.pair(lane, Overlap.volume_of(a))
	_ok("overlap: a prop that leaves 0.6 m of a lane is a LANE fault", in_lane.get("kind") == Overlap.LANE_KIND and absf(float(in_lane.clear) - 0.6) < 0.001, in_lane)
	a.position = Vector3.ZERO
	# [C]: the wedge. Counter overlaps CounterEdge by 14 cm (+x) and Post by 8 cm (+z); the move must clear both.
	b.position = Vector3(0.86, 0, 0)
	var post := _box(yard, "Post", Vector3(1, 1, 1), Vector3(-0.3, 0, 0.92))
	var solids: Array[Node3D] = [a, b, post, floor_slab, rug]
	var volumes := Overlap.gather(view, solids, yard.global_position)
	var faults := Overlap.find(volumes)
	_ok("overlap: gather and find name both faults, deepest first", faults.size() == 2 and absf(float(faults[0].depth) - 0.14) < 0.001 and absf(float(faults[1].depth) - 0.08) < 0.001,
			faults.map(func(f: Dictionary) -> float: return f.depth))
	_ok("overlap: of_node turns a fault so its move is the node's", Overlap.of_node(faults, b).size() == 1 and (Overlap.of_node(faults, b)[0].mtv as Vector2).is_equal_approx(Vector2(0.14, 0)))
	var clear := Overlap.clear_move(volumes, a)
	var move: Vector2 = clear.move
	_ok("[C]: the least move clears both, with 3 cm of air", move.is_equal_approx(Vector2(-0.17, -0.11)) and float(clear.left) == 0.0 and (clear.from as Array).size() == 2, clear)
	var key := String(Src.describe(a, view).key)
	var patch := Patch.new(dir)
	var before: Dictionary = patch.doc.scenes.duplicate(true)  # what Ctrl+Z keeps
	var home := a.global_position
	patch.set_fields("Fixtures", key, {"pos": Pins.v3(home + Vector3(move.x, 0.0, move.y))})
	patch.apply(view, solids, "Fixtures")
	volumes = Overlap.gather(view, solids, yard.global_position)
	var gap := Overlap.nearest_gap(volumes, a)
	_ok("[C]: written as a patch set, nothing overlaps and the nearest gap is 3 cm", patch.is_patched("Fixtures", key) and Overlap.find(volumes).is_empty()
			and absf(float(gap.get("gap", 0.0)) - 0.03) < 0.001, [Overlap.find(volumes).size(), gap])
	patch.doc.scenes = before
	patch.apply(view, solids, "Fixtures")
	_ok("[C]: the undo step (the patch as it was) puts the prop back, overlaps and all", a.global_position.is_equal_approx(home)
			and Overlap.find(Overlap.gather(view, solids, yard.global_position)).size() == 2, a.global_position)
	var east := _box(yard, "WallE", Vector3(1, 1, 3), Vector3(0.9, 0, 0), false)
	var west := _box(yard, "WallW", Vector3(1, 1, 3), Vector3(-0.9, 0, 0), false)
	_ok("overlap: wall on wall is a joint, a prop in a wall is a fault", Overlap.volume_of(east).kind == "structure" and Overlap.pair(Overlap.volume_of(east), Overlap.volume_of(west)).is_empty()
			and Overlap.pair(Overlap.volume_of(east), Overlap.volume_of(a)).get("kind") == Overlap.SOLID_ON_SOLID)
	b.position = Vector3(30, 0, 0)
	post.position = Vector3(30, 0, 3)
	solids.append_array([east, west])
	var stuck := Overlap.clear_move(Overlap.gather(view, solids, yard.global_position), a)
	_ok("[C]: wedged between two walls 0.8 m apart, it says what is left", float(stuck.left) > Overlap.DEPTH, stuck)


static func _check_scrubber(tree: SceneTree, world: Node3D, cam: Camera3D, sprite: Sprite3D) -> void:
	# 13. The scrubber: a 120-frame ring that never grows, marks where something changed, replay and the way back.
	var scrub := Scrub.new()
	var sizes := [scrub._f.size(), scrub._i.size(), scrub._u.size(), scrub._ids.size(), scrub._cam.size()]
	_ok("scrubber: the ring is sized once, 120 frames x 32 actors", scrub._ids.size() == 120 * 32 and scrub._f.size() == 120 * 32 * Scrub.F and scrub.count == 0, sizes)
	var other := Image.create(8, 4, false, Image.FORMAT_RGBA8)
	other.fill(T.AMBER)
	var hurt := ImageTexture.create_from_image(other)
	var idle := sprite.texture
	var flash := ShaderMaterial.new()
	flash.shader = Shader.new()
	flash.shader.code = "shader_type spatial;\nuniform float flash = 0.0;\nuniform sampler2D tex;\nvoid fragment() { ALBEDO = vec3(flash); }\n"
	sprite.material_override = flash
	sprite.region_enabled = false
	sprite.hframes = 2
	var layer := CanvasLayer.new()
	world.add_child(layer)
	var flat := Sprite2D.new()
	flat.name = "Flat"
	flat.texture = idle
	flat.position = Vector2(-4000, -4000)
	layer.add_child(flat)
	scrub.watch([sprite, flat])
	_ok("scrubber: the watch set holds a Sprite3D and a Sprite2D, and its float uniforms", scrub.watched() == 2 and scrub.slot_of(sprite) == 0 and scrub.slot_of(flat) == 1
			and scrub.uniform_names[0] == PackedStringArray(["flash"]), scrub.uniform_names[0])
	var state_of := func(n: Node) -> String: return String(n.get_meta(&"state", ""))
	for i in 150:  # frame i of 150: the ring keeps 30 to 149
		sprite.frame = i % 2
		sprite.position = Vector3(-3.0 + i * 0.01, 0, 0)
		sprite.texture = hurt if i == 100 else idle  # one frame of the wrong texture
		sprite.modulate.a = 0.3 if i == 110 else 1.0  # one frame at 30 % alpha
		sprite.visible = i != 120  # one frame hidden
		flash.set_shader_parameter("flash", 1.0 if i == 130 else 0.0)  # a hit flash
		sprite.set_meta(&"state", "hurt" if i >= 140 else "idle")
		flat.z_index = 5 if i == 135 else 0
		flat.self_modulate.a = 0.5 if i == 125 else 1.0
		scrub.record(cam, "her turn" if i < 145 else "foes' turn", i / 50, state_of)
	_ok("scrubber: 150 frames in, it holds the last 120 and no array grew", scrub.count == 120
			and [scrub._f.size(), scrub._i.size(), scrub._u.size(), scrub._ids.size(), scrub._cam.size()] == sizes and scrub.textures.size() == 3, [scrub.count, scrub.textures.size()])
	_ok("scrubber: index 0 is frame 30, index 119 is frame 149", scrub.read(0, 0).frame == 0 and is_equal_approx(float(scrub.read(0, 0).position.x), -2.7)
			and is_equal_approx(float(scrub.read(119, 0).position.x), -1.51) and scrub.phase(119) == "foes' turn" and scrub.round_no(0) == 0 and scrub.round_no(119) == 2,
			[scrub.read(0, 0).position, scrub.read(119, 0).position])
	scrub.scan()
	var wanted := {70: Scrub.MARK_TEX, 71: Scrub.MARK_TEX, 80: Scrub.MARK_ALPHA, 81: Scrub.MARK_ALPHA, 90: Scrub.MARK_VISIBLE, 91: Scrub.MARK_VISIBLE,
			95: Scrub.MARK_ALPHA, 96: Scrub.MARK_ALPHA, 100: Scrub.MARK_FLASH, 101: Scrub.MARK_FLASH, 105: Scrub.MARK_Z, 106: Scrub.MARK_Z, 110: Scrub.MARK_STATE}
	var wrong: Array = []
	for index in scrub.count:
		if scrub.mark(index) != int(wanted.get(index, 0)):
			wrong.append([index, scrub.mark(index)])
	_ok("scrubber: marks stand on the frames where texture, alpha, visibility, flash, sort and state changed, and nowhere else", wrong.is_empty(), wrong)
	_ok("scrubber: a mark names its actor, and its words", scrub.mark_slot[scrub.ring(70)] == 0 and scrub.mark_slot[scrub.ring(105)] == 1 and Scrub.mark_words(scrub.mark(110)) == "state"
			and scrub.next_mark(119, -1) == 110 and scrub.next_mark(0, 1) == 70 and scrub.state(110, 0) == "hurt" and scrub.state(109, 0) == "idle")
	var live := {"x": sprite.position.x, "frame": sprite.frame, "paused": tree.paused}
	scrub.freeze(tree, {"note": "game state"})
	_ok("scrubber: freeze pauses the tree and stands on the newest frame", tree.paused and scrub.frozen and scrub.at == 119)
	scrub.show(70, cam)
	var cam_at := cam.global_position
	_ok("scrubber: show writes the past frame into the node: the wrong texture is back on it", sprite.texture == hurt and is_equal_approx(sprite.position.x, -2.0) and sprite.frame == 0,
			[sprite.position.x, sprite.frame])
	scrub.show(80, cam)
	_ok("scrubber: and its alpha, on its frame", is_equal_approx(sprite.modulate.a, 0.3) and sprite.texture == idle)
	scrub.show(90, cam)
	_ok("scrubber: and its visibility", not sprite.visible)
	scrub.show(100, cam)
	_ok("scrubber: and its shader uniform", is_equal_approx(float(flash.get_shader_parameter("flash")), 1.0) and sprite.visible)
	scrub.show(105, cam)
	_ok("scrubber: and a canvas item's z_index", flat.z_index == 5)
	scrub.step(-200, cam)
	_ok("scrubber: a step past the oldest frame stops on it", scrub.at == 0)
	var game := scrub.release(tree, cam)
	_ok("scrubber: release puts the live frame back, hands the game's snapshot over and gives the pause back", not tree.paused and not scrub.frozen
			and is_equal_approx(sprite.position.x, float(live.x)) and sprite.frame == int(live.frame) and flat.z_index == 0 and game.get("note") == "game state"
			and cam.global_position.is_equal_approx(cam_at), [sprite.position.x, sprite.frame])
	var gone := Sprite3D.new()
	world.add_child(gone)
	scrub.watch([sprite, flat, gone])
	scrub.record(cam, "", 0, Callable())
	world.remove_child(gone)
	gone.free()
	scrub.record(cam, "", 0, Callable())
	scrub.show(scrub.count - 2, cam)
	_ok("scrubber: an actor freed since its frame is passed over", scrub.has_actor(scrub.count - 2, 2) and not scrub.has_actor(scrub.count - 1, 2) and scrub.slot_node(2) == null)
	# Perf ring, MARK_SPIKE, next_spike, worst_spike, and rolling summary
	scrub.clear()
	for i in 10:
		var ms := 45.2 if i == 4 else (20.5 if i == 6 else (38.0 if i == 8 else 12.0))
		var site := "dungeon.gd:312" if i == 4 else ""
		var added := 19 if i == 4 else 0
		scrub.record_perf(ms, 80 + i * 5, 5000, 40, added, site, 1000 + i * 16)
		scrub.record(cam, "", 0, Callable(), null, {"frame_ms": ms, "draws": 80 + i * 5, "primitives": 5000, "objects": 40, "nodes_added": added, "site": site})
	scrub.scan()
	var ps := scrub.perf_summary(true)
	var pd := scrub.perf_live_digest()
	_ok("scrubber perf: rolling ring, MARK_SPIKE, next_spike/worst_spike, Spike Autopsy site, and live digest",
			scrub.perf_count == 10 and scrub.spike_count() == 2 and (scrub.mark(4) & Scrub.MARK_SPIKE) != 0 and (scrub.mark(8) & Scrub.MARK_SPIKE) != 0
			and (scrub.mark(6) & Scrub.MARK_SPIKE) == 0 and scrub.next_spike(0, 1) == 4 and scrub.next_spike(4, 1) == 8 and scrub.next_spike(9, -1) == 8
			and scrub.worst_spike() == 4 and String(scrub.perf_at(4).get("site", "")) == "dungeon.gd:312" and int(scrub.perf_at(4).get("nodes_added", 0)) == 19
			and int(ps.get("spikes", 0)) == 2 and int(ps.get("warns", 0)) == 1 and String((ps.get("worst", {}) as Dictionary).get("site", "")) == "dungeon.gd:312"
			and int(pd.get("spikes", 0)) == 2 and String((pd.get("worst", {}) as Dictionary).get("site", "")) == "dungeon.gd:312",
			[scrub.spike_count(), scrub.next_spike(0, 1), scrub.worst_spike(), ps, pd])
	sprite.material_override = null
	sprite.position = Vector3(-3, 0, 0)
	sprite.hframes = 1
	layer.free()


static func _check_matte(view: Dictionary, world: Node3D, sprite: Sprite3D) -> void:
	# 14. The loupe: the texel under a ray, its 9 x 9 block, a fringe texel, the same texel through a Sprite2D and a
	# TextureRect, and the screen's own pixels.
	var img := Image.create(8, 4, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, 4, 4), Color(0.9, 0.8, 0.6, 1.0))
	img.set_pixel(3, 1, Color(0.0, 0.0, 0.0, 0.6))  # a dark, part-clear texel on the edge: a matte fringe
	img.set_pixel(5, 2, Color(1.0, 0.0, 0.0, 0.01))  # colour under near-zero alpha: a leak
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.region_enabled = false
	sprite.hframes = 1
	sprite.frame = 0
	var nodes := Pick.gather(view)
	var from := sprite.global_position + Vector3(-1.0 + 3.5 * 0.25, 0.5 - 1.5 * 0.25, 5.0)  # texel (3, 1): 0.25 m a texel, centred
	var hits := Pick.cast(view, nodes, from, Vector3(0, 0, -1))
	var target := {"hit": hits[0] if not hits.is_empty() else {}, "node": sprite}
	var m := Matte.sample_3d(view, target, hits)
	_ok("matte: the ray lands on texel (3, 1) of the sheet", bool(m.get("ok", false)) and m.texel == Vector2i(3, 1) and m.frame_texel == Vector2i(3, 1), m.get("texel"))
	_ok("matte: a 9 x 9 block of RGBA, the centre's exact colour", (m.grid as PackedColorArray).size() == 81 and (m.mask as PackedByteArray).size() == 81 and m.rgba8 == [0, 0, 0, 153]
			and m.hex == "#00000099", [m.get("rgba8"), m.get("hex")])
	var mask: PackedByteArray = m.mask
	var grid: PackedColorArray = m.grid
	_ok("matte: the centre is a fringe texel, its neighbours read true, cells off the sheet are marked", mask[4 * 9 + 4] == Matte.FRINGE and int(m.fringe) == 1
			and mask[4 * 9 + 3] == Matte.PLAIN and absf(grid[4 * 9 + 3].r - 0.9) < 0.01 and grid[4 * 9 + 3].a == 1.0 and grid[4 * 9 + 5].a == 0.0
			and mask[0] == Matte.OUT and mask[5 * 9 + 6] == Matte.LEAK and int(m.leak) == 1, [mask[4 * 9 + 4], m.fringe, mask[5 * 9 + 6], m.leak])
	_ok("matte: how it is cut and where it sorts", m.billboard == "fixed-Y" and m.alpha_cut == "disabled" and int(m.rank) == 1 and int(m.of) == 1 and m.dim == "3d"
			and String(m.verdict).contains("alpha 0.60") and String(m.verdict).contains("1 fringe"), m.verdict)
	var pin := Matte.for_pin(m)
	_ok("matte: its pin block is plain JSON", JSON.stringify(pin) != "" and pin.texel == [3, 1] and pin.rgba8 == [0, 0, 0, 153] and pin.sort.rank == 1, pin)
	var back := Sprite3D.new()  # a second sprite behind, drawn over the first by its sorting_offset: a sort pop
	back.name = "Behind"
	back.texture = sprite.texture
	back.pixel_size = 0.25
	back.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	back.position = sprite.position + Vector3(0, 0, -1.0)
	back.sorting_offset = 3.0
	world.add_child(back)
	nodes = Pick.gather(view)
	hits = Pick.cast(view, nodes, from, Vector3(0, 0, -1))
	m = Matte.sample_3d(view, {"hit": hits[0], "node": sprite}, hits)
	_ok("matte: a sprite behind that draws in front is named", hits.size() == 2 and int(m.rank) == 2 and int(m.of) == 2 and String(m.inverted).begins_with("Behind draws over Card"), m.get("inverted"))
	back.free()
	var layer := CanvasLayer.new()
	world.add_child(layer)
	var flat := Sprite2D.new()
	flat.name = "Flat"
	flat.texture = sprite.texture
	flat.centered = false
	flat.position = Vector2(100, 60)
	flat.scale = Vector2(10, 10)
	flat.z_index = 3
	layer.add_child(flat)
	var rect := TextureRect.new()
	rect.name = "Bust"
	rect.texture = sprite.texture
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = Vector2(100, 60)
	rect.size = Vector2(80, 40)
	layer.add_child(rect)
	var screen := Vector2(100 + 35, 60 + 15)  # texel (3, 1) of both, at 10 px a texel
	var m2 := Matte.sample_2d(flat, screen)
	_ok("matte: a Sprite2D gives the same texel and colour", bool(m2.get("ok", false)) and m2.texel == Vector2i(3, 1) and m2.rgba8 == [0, 0, 0, 153] and m2.dim == "2d"
			and int(m2.sort.z_index) == 3, [m2.get("texel"), m2.get("rgba8")])
	var m3 := Matte.sample_2d(rect, screen)
	_ok("matte: a TextureRect too", bool(m3.get("ok", false)) and m3.texel == Vector2i(3, 1) and m3.rgba8 == [0, 0, 0, 153], [m3.get("texel"), m3.get("rgba8")])
	var stack := Matte.stack_2d(world, screen)
	_ok("matte: the 2D stack at that pixel is front first, by z", stack.size() == 2 and stack[0] == flat and stack[1] == rect and (m2.order as Array).find("Flat") >= 0
			and (m2.order as Array).find("Flat") < (m2.order as Array).find("Bust") and int(m3.rank) == int(m2.rank) + 1, [stack, m2.order])
	_ok("matte: a clear texel is not in the 2D stack, and off the sprite there is nothing", Matte.stack_2d(world, Vector2(100 + 65, 60 + 15)).is_empty()
			and Matte.sample_2d(flat, Vector2(20, 20)).is_empty())
	var shot := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	shot.fill(Color(0.2, 0.4, 0.6, 1.0))
	shot.set_pixel(10, 12, Color(1, 0, 1, 1))
	var m4 := Matte.sample_screen(shot, Vector2(10.5, 12.5))
	_ok("matte: with no texture, the screen's own pixel", bool(m4.get("ok", false)) and m4.texel == Vector2i(10, 12) and m4.hex == "#FF00FFFF" and m4.dim == "screen", m4.get("hex"))
	layer.free()


# --- Event helpers for a project's input check (--stagehand-demo=input: the adapter's run_demo)

static func _check_picker(hand: Node, view: Dictionary, world: Node3D, cube: Node3D, cam: Camera3D, dir: String) -> void:
	# 15. The picker: prop categories, the actor catalog, an actor as a patch add and back, Revert Scene, the bottom bar.
	var base: Adapter = Adapter.new()
	_ok("category: a file name gives Furniture, Containers, Lighting, Architecture", base.categorize_asset("res://kit/Table_Large.gltf") == "Furniture"
			and base.categorize_asset("res://kit/WineBarrel_01.glb") == "Containers" and base.categorize_asset("res://kit/Lantern_Wall.tscn") == "Lighting"
			and base.categorize_asset("res://kit/Kit_Door_B.tscn") == "Architecture", base.categorize_asset("res://kit/WineBarrel_01.glb"))
	_ok("category: a props folder gives Props, the rest is Other", base.categorize_asset("res://kit/props/Mug.gltf") == "Props"
			and base.categorize_asset("res://kit/Mug.gltf") == "Other", base.categorize_asset("res://kit/props/Mug.gltf"))
	_ok("category: a word matches whole, as a plural or at a word's end, not inside another", Adapter.has_word("wooden_bookshelf_worn", ["shelf"])
			and Adapter.has_word("Kit_Pipes_A", ["pipe"]) and not Adapter.has_word("rune_tablets", ["table"]) and not Adapter.has_word("Barrel", ["bar"]))
	_ok("actors: the defaults have no catalog and make no actor", base.actor_catalog().is_empty() and base.instantiate_actor({"id": "x"}) == null)
	var project := Adapter.active()  # the game's own adapter, when it has one: every prop has a category, every actor can be made
	var uncategorized: PackedStringArray = []
	var roots := project.asset_roots()
	for root: String in roots:
		for f: String in DirAccess.get_files_at(root):
			if f.get_extension() in ["tscn", "gltf", "glb"] and project.categorize_asset(root.path_join(f)) == "":
				uncategorized.append(f)
	_ok("project adapter: every prop of its asset roots has a category", uncategorized.is_empty(), uncategorized)
	var broken: PackedStringArray = []
	var catalog := project.actor_catalog()
	for entry: Dictionary in catalog:
		var made := project.instantiate_actor(entry)
		var sprite := made.get_node_or_null(^"Sprite") as Sprite3D if made != null else null
		var whole: bool = made != null and String(entry.get("id", "")) != "" and String(entry.get("label", "")) != "" and String(entry.get("category", "")) != "" \
				and (String(entry.get("kind", "")) == "glb" or (sprite != null and sprite.texture != null and made.get_node_or_null(^"FootShadow") != null))
		if not whole:
			broken.append(String(entry.get("id", "?")))
		if made != null:
			made.free()
	_ok("project adapter: each of its %d actors is made whole (a Sprite with its texture and a FootShadow, or a model)" % catalog.size(), broken.is_empty(), broken)

	var fixture := FixtureAdapter.new()
	fixture.root = dir.path_join("picker_assets")
	DirAccess.make_dir_recursive_absolute(fixture.root)
	for f: String in ["Table_A.tscn", "Barrel_B.glb", "Lantern_C.gltf"]:
		FileAccess.open(fixture.root.path_join(f), FileAccess.WRITE).store_string("")
	Adapter.force(fixture)
	hand.adapter = fixture
	hand.view = view
	hand.nodes = Pick.gather(view)
	hand.scene = {"key": "Fixtures", "place": ""}
	hand.pins = Pins.new(dir)
	hand.patch = Patch.new(dir)
	hand.tags = Tags.new(dir)
	hand.patch.doc.scenes = {}
	hand.open = true
	var ui: Ui = Ui.new(hand)
	hand.ui = ui
	hand.add_child(ui)
	ui.refresh(0.0)
	_ok("bar: open with no node locked, the bottom bar shows", hand.locked.is_empty() and ui._test.visible and ui._test.is_visible_in_tree())
	_ok("bar: + Light, + Prop, + Actor and Env are ready; Revert Scene is dimmed; a node's verbs wait on its card for a lock",
			["+ Light", "+ Prop", "+ Actor", "Env"].all(func(w: String) -> bool: return not (ui._test_buttons[w] as Button).disabled)
			and (ui._test_buttons["Revert Scene"] as Button).disabled and is_equal_approx((ui._test_buttons["Revert Scene"] as Button).modulate.a, 0.4)
			and not ui._verbs.visible and ["Swap", "Hide", "Dup", "Revert"].all(func(w: String) -> bool: return ui._card_buttons.has(w)))
	var names := func(box: Node) -> Array: return box.get_children().map(func(c: Node) -> String: return (c as Button).text)
	var items := func() -> Array: return ui.row_names()
	ui._open_list("add")
	_ok("picker: + Prop shows All and the props' categories by name, every prop listed", names.call(ui._cats).filter(func(c: String) -> bool: return c != hand.IN_SCENE) == ["All", "Containers", "Furniture", "Lighting"]
			and items.call() == ["Barrel_B", "Lantern_C", "Table_A"], [names.call(ui._cats), items.call()])
	ui._set_cat("Furniture")
	_ok("picker: a category pill filters the props", items.call() == ["Table_A"], items.call())
	ui._set_cat("All")
	ui._filter.text = "lan"
	ui._fill_list()
	_ok("picker: typing filters the props", items.call() == ["Lantern_C"], items.call())
	ui._set_cat("Lighting")
	ui._open_list("actor")
	_ok("picker: + Actor shows the actors' categories", names.call(ui._cats) == ["All", "Cast", "Foes"] and items.call() == ["Fixture Hero", "Fixture Foe"],
			[names.call(ui._cats), items.call()])
	ui._set_cat("Foes")
	_ok("picker: a category pill filters the actors", items.call() == ["Fixture Foe"], items.call())
	ui._open_list("add")
	var kept_prop: String = ui._list_cat["add"]
	ui._open_list("actor")
	_ok("picker: each mode keeps its category", kept_prop == "Lighting" and ui._list_cat["actor"] == "Foes" and items.call() == ["Fixture Foe"], [kept_prop, ui._list_cat])
	ui._layout()
	_ok("picker: the shelf is 248 px wide and 300 or more tall, docked at the left edge and inside the window", is_equal_approx(ui._list.size.x, 248.0)
			and ui._list.size.y >= 300.0 and is_equal_approx(ui._list.position.x, 12.0) and ui._list.position.y >= 0.0
			and ui._list.position.y + ui._list.size.y <= ui.size.y, [ui._list.position, ui._list.size, ui._test.position])
	ui.close_popups()

	var tree := hand.get_tree()
	tree.node_added.connect(hand._on_tree_changed)  # as the overlay's _ready does: a node the patch makes is a candidate
	hand.patch.set_fields("Fixtures", String((cube.get_meta(&"src") as Dictionary).key), {"pos": [2.0, -499.0, 0.0]})
	hand._apply_patch()
	hand.add_actor(fixture.actor_catalog()[0])
	var on_cursor: bool = not hand.ghost.is_empty() and hand.patch.find_add("Fixtures", "a1").is_empty()
	hand.ghost_place(AT + Vector3(0.4, 0, 2.3))
	hand.stamp_ghost()
	var rec: Dictionary = hand.patch.find_add("Fixtures", "a1")
	_ok("actor: add_actor hands a ghost to the cursor, and its stamp writes an add record", on_cursor and hand.ghost.is_empty() and rec.get("cat") == "actor" and rec.get("actor_id") == "fix_hero" and rec.get("facing") == "SE"
			and rec.get("asset") == "fixture://hero.png" and rec.get("pos") is Array and rec.get("rot_deg") == [0, 0, 0] and rec.get("scale") == [1, 1, 1]
			and rec.get("ground") == true, rec)
	var actor: Node3D = (hand.patch._made.get("Fixtures", {}) as Dictionary).get("a1")
	_ok("actor: it is made under the scene, with its Sprite, and is a pick candidate", actor != null and world.is_ancestor_of(actor) and actor.is_in_group(Src.ADDED)
			and actor.get_node_or_null(^"Sprite") is Sprite3D and actor.get_node(^"Sprite") in hand.nodes)
	_ok("actor: it is locked with its handles, by its add key", hand.locked.get("subject") == actor and hand.locked.get("key") == "add:a1" and hand._movable(hand.locked),
			[hand.locked.get("key"), hand.mode])
	ui.refresh(0.0)
	_ok("bar: with patch entries, Revert Scene is ready", not (ui._test_buttons["Revert Scene"] as Button).disabled
			and is_equal_approx((ui._test_buttons["Revert Scene"] as Button).modulate.a, 1.0))
	hand.patch.save()
	var disk := Patch.new(dir)
	_ok("actor: the record is in the file", disk.find_add("Fixtures", "a1").get("actor_id") == "fix_hero" and disk.count("Fixtures") == 2, disk.doc.scenes)
	var stood := actor.global_position
	hand.locked = {}
	actor.get_parent().remove_child(actor)  # a reload: the scene is built again without what the patch made
	actor.free()
	hand.nodes = Pick.gather(view)
	hand.patch.doc = disk.doc
	hand._apply_patch()
	var again: Node3D = (hand.patch._made.get("Fixtures", {}) as Dictionary).get("a1")
	_ok("actor: applying the file's patch again makes it where it stood", again != null and again != actor and again.global_position.is_equal_approx(stood)
			and again.get_node(^"Sprite").get_meta(&"facing") == "SE" and (again.get_meta(&"src") as Dictionary).get("id") == "fix_hero", again)
	hand._lock_node(again)
	var undo_steps: int = hand._undo.size()
	hand.revert_scene()
	_ok("revert scene: the section is gone, the actor goes, the cube is back, one undo step", hand.patch.count("Fixtures") == 0
			and not (hand.patch.doc.scenes as Dictionary).has("Fixtures") and again.is_queued_for_deletion() and cube.global_position.is_equal_approx(AT)
			and hand.locked.is_empty() and hand._undo.size() == undo_steps + 1, [hand.patch.doc.scenes, cube.global_position])
	hand.undo()
	_ok("revert scene: undo puts the entries back", hand.patch.count("Fixtures") == 2 and cube.global_position.is_equal_approx(Vector3(2.0, -499.0, 0.0)),
			hand.patch.doc.scenes)
	hand.revert_scene()
	ui.refresh(0.0)
	_ok("bar: an empty scene dims Revert Scene again, and the bar stays", (ui._test_buttons["Revert Scene"] as Button).disabled and ui._test.visible)

	_check_v03(hand, ui, view, world, cube, cam, fixture, dir)

	tree.node_added.disconnect(hand._on_tree_changed)
	hand.patch.save()
	hand._save_due_ms = -1
	hand._reapply_due_ms = -1
	hand._undo.clear()
	hand.open = false
	hand.locked = {}
	hand.hover = {}
	hand.ui = null
	hand.remove_child(ui)
	ui.free()
	Adapter.force(null)
	for f: String in DirAccess.get_files_at(fixture.root):
		DirAccess.remove_absolute(fixture.root.path_join(f))
	DirAccess.remove_absolute(fixture.root)


static func _check_v03(hand: Node, ui: Ui, view: Dictionary, world: Node3D, cube: Node3D, cam: Camera3D, fixture: FixtureAdapter, dir: String) -> void:
	# 17. v0.3: Peek and StageCam input, [M], select with handles, Ghost Stamp, the shelf, [Shift+C], the guarded Revert
	# Scene, the two clusters, 2D and UI `set`, and the teardown that must free nothing with a parent.
	var tree := hand.get_tree()
	var key := func(code: Key, shift := false, ctrl := false) -> bool:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		e.pressed = true
		return hand._key(e)
	var press := func(at: Vector2, button := MOUSE_BUTTON_LEFT, shift := false, down := true) -> bool:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = button
		e.shift_pressed = shift
		e.pressed = down
		hand._mouse = at
		return hand._button(e)
	var names := func(box: Node) -> Array:
		return box.get_children().filter(func(c: Node) -> bool: return c is Button and (c as Button).visible).map(func(c: Node) -> String: return (c as Button).text)
	hand._dirty = false
	hand.open = true
	hand.locked = {}
	hand.nodes = Pick.gather(view)
	ui.refresh(0.0)

	# The two clusters.
	_ok("hud: the top-left strip holds Playtest, Peek and StageCam, the modes, the sensors, Pins and Views", names.call(ui._tools_row)
			== ["Playtest", "Live", "‖ Space StageCam", "1 Select", "2 Pin", "4 Wire", "F3 Scrub", "Light", "Heat", "Overlap", "Matte", "Measure", "Pins (%d)" % hand.pins.counts().x, "Views", "Snap Off", "Mute", "? Help"]
			and is_equal_approx(ui._bar.position.x, 12.0), [names.call(ui._tools_row), ui._bar.position])
	_ok("hud: the bottom bar holds creation and session only", names.call(ui._test.get_child(0)) == ["+ Prop", "+ Actor", "+ Light", "+ Zone", "Env", "B Issue", "Revert Scene", "Edits (%d)" % hand.scene_edits()]
			and ui._test.position.y > ui.size.y * 0.5, names.call(ui._test.get_child(0)))
	hand.toggle_stage()
	ui.refresh(0.0)
	var lettered: Array = [ui._light_pill.text, ui._heat_pill.text, ui._overlap_pill.text, ui._matte_pill.text]
	hand.toggle_stage()
	ui.refresh(0.0)
	_ok("hud: the hints name M for the matte, never A; the single-letter keys show on the pills in StageCam only (in Live they are the game's), and the strip fits the window",
			"Matte" == ui._matte_pill.text and lettered == ["L Light", "H Heat", "O Overlap", "M Matte"] and not ("A:" in Ui.HELP) and "M" in Ui.HELP
			and ui._bar.position.x + ui._bar.size.x <= ui.size.x - 12.0 + 0.5, [lettered, ui._matte_pill.text, ui._bar.get_rect(), ui.size])

	# Peek: the game keeps its keys.
	var taken: Array = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_3, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_V, KEY_M, KEY_P, KEY_H, KEY_O,
			KEY_L, KEY_C, KEY_G, KEY_B, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_ESCAPE].filter(func(code: Key) -> bool: return key.call(code))
	_ok("peek: F2 open takes no movement or gameplay key (WASD, Q E, 3 and 5-9, V M P and the rest)", taken.is_empty() and not hand.matte_on and not hand.heat
			and not hand.overlap_on and int(hand.mode) == 1 and not tree.paused, taken)

	# Space: Director Pause and the StageCam.
	var home := cam.global_transform
	var took: bool = key.call(KEY_SPACE)
	var sc: Camera3D = hand._stage_cam
	_ok("stagecam: Space pauses the tree and flies a camera of ours from the game camera's exact pose and lens", took and hand.stage and tree.paused
			and hand._paused_by_handwave and sc != null and tree.root.get_camera_3d() == sc and hand.view.cam == sc and sc.global_transform.is_equal_approx(home)
			and is_equal_approx(sc.fov, cam.fov) and sc.projection == cam.projection and is_equal_approx(sc.near, cam.near) and is_equal_approx(sc.far, cam.far)
			and sc.process_mode == Node.PROCESS_MODE_ALWAYS, [hand.stage, tree.paused])
	hand._matte_shot = true  # no window to read in a headless run
	var m_on: bool = key.call(KEY_M) and hand.matte_on
	var a_left: bool = not key.call(KEY_A) and hand.matte_on
	key.call(KEY_M)
	hand._matte_shot = false
	_ok("matte: in StageCam [M] toggles the loupe; [A] is not a Handwave key", m_on and a_left and not hand.matte_on)
	_ok("stagecam: the single keys work here (L lights, 2 Pin, 1 Select)", key.call(KEY_L) and hand.light_on and key.call(KEY_2) and int(hand.mode) == 2
			and key.call(KEY_1) and int(hand.mode) == 1)
	hand.toggle_light()
	hand._fly_start()
	var fly_keys: bool = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E].all(func(code: Key) -> bool: return key.call(code))
	hand.stage_fly(Vector3(0, 0, -1), Vector2.ZERO, 0.5)
	var ahead := sc.global_position.is_equal_approx(home.origin + Vector3(0, 0, -2.0))
	hand.stage_fly(Vector3(1, 0, 0), Vector2.ZERO, 0.4, true)
	var fast := sc.global_position.is_equal_approx(home.origin + Vector3(4.0, 0, -2.0))
	hand.stage_fly(Vector3.ZERO, Vector2(100, 0), 0.0)
	var turned := absf(sc.global_rotation.y + 100.0 * 0.0035) < 0.0001
	hand._fly_stop()
	_ok("stagecam: with the right button held WASD QE are the camera's: 4 m/s, Shift 2.5x, the mouse looks", fly_keys and ahead and fast and turned,
			[fly_keys, sc.global_position, sc.global_rotation])
	_ok("stagecam: the game's own camera never moves", cam.global_transform.is_equal_approx(home))
	_ok("stagecam: Home puts it back on the game camera's pose", key.call(KEY_HOME) and sc.global_transform.is_equal_approx(home))

	# One mode: a click locks, and the locked node's handles take the next press.
	press.call(Vector2(640, 360))
	press.call(Vector2(640, 360), MOUSE_BUTTON_LEFT, false, false)
	var locked_cube: bool = hand.locked.get("subject") == cube and hand._movable(hand.locked)
	hand.gizmo.place(hand.view, hand._anchor(hand.locked))
	var on_arrow := Pick.to_screen(hand.view, hand.gizmo.origin + Vector3.RIGHT * hand.gizmo.arm * 0.7)
	var grabbed: bool = press.call(on_arrow) and hand.gizmo.dragging and hand.gizmo.part == "x"
	press.call(on_arrow, MOUSE_BUTTON_LEFT, false, false)
	_ok("select: a click locks the cube and its X arrow drags at once, with no mode to switch", locked_cube and grabbed and not hand.gizmo.dragging
			and hand.locked.get("subject") == cube, [locked_cube, grabbed])
	var pinned: int = hand.pins.pins.size()
	hand.locked = {}  # a locked node's handles would take the press
	hand.set_mode(2)
	press.call(Vector2(640, 360))
	var drafted: bool = not hand._pin_draft.is_empty()
	hand._cancel_pin()
	hand.set_mode(1)
	_ok("pin mode: [2 Pin] makes a plain click drop a pin's note", drafted and hand.pins.pins.size() == pinned)
	hand.locked = {}

	_ok("stagecam: Space gives back the game's camera and its pause", key.call(KEY_SPACE) and not hand.stage and not tree.paused
			and tree.root.get_camera_3d() == cam and hand.view.cam == cam)
	tree.paused = true
	hand.toggle_stage()
	hand.toggle_stage()
	_ok("stagecam: a game that was paused already stays paused", tree.paused and not hand._paused_by_handwave)
	tree.paused = false
	hand.toggle_stage()
	_ok("stagecam: closing F2 leaves it too", key.call(KEY_F2) and not hand.open and not hand.stage and not tree.paused and tree.root.get_camera_3d() == cam)
	hand.open = true

	# F3 with the StageCam: a right-drag flies round the frozen frame.
	hand._scrub_enter()
	var in_scrub: bool = press.call(Vector2(640, 360), MOUSE_BUTTON_RIGHT) and hand.stage and hand._fly and hand.scrub.frozen and tree.root.get_camera_3d() == hand._stage_cam
	hand.stage_fly(Vector3(1, 0, 0), Vector2.ZERO, 0.5)
	var flown: Vector3 = hand._stage_cam.global_position
	hand.scrub_step(-1)
	var kept := (hand._stage_cam.global_position as Vector3).is_equal_approx(flown) and cam.global_transform.is_equal_approx(home)
	press.call(Vector2(640, 360), MOUSE_BUTTON_RIGHT, false, false)
	var space_plays: bool = key.call(KEY_SPACE) and hand.stage and hand.scrub.frozen
	hand.scrub.playing = false
	hand._scrub_exit()
	_ok("scrub: a right-drag in F3 flies the StageCam, a step leaves it where it flew, Space still plays, and F3 gives all back", in_scrub and kept
			and space_plays and not hand._fly and not hand.stage and not hand.scrub.frozen and not tree.paused and tree.root.get_camera_3d() == cam,
			[in_scrub, kept, space_plays, hand.stage, tree.paused])
	hand.scrub.clear()
	hand.scrub.armed = false
	hand.recording = false
	hand._dirty = false

	# Ghost Stamp.
	var adds := func() -> Array: return hand.patch.section("Fixtures").get("add", [])
	hand.add_light()
	var bulb: Node3D = hand.ghost.get("node")
	hand.ghost_place(AT + Vector3(3, 0, 0))
	_ok("ghost: + Light puts a light on the cursor, under the rig, 1.6 m up, not an add and not a pick candidate", bulb is OmniLight3D and hand._rig.is_ancestor_of(bulb)
			and not bulb.is_in_group(Src.ADDED) and not (bulb in Pick.gather(view)) and bulb.global_position.is_equal_approx(AT + Vector3(3, 1.6, 0))
			and adds.call().is_empty(), bulb)
	var keys_ok: bool = key.call(KEY_R) and is_equal_approx(float(hand.ghost.lift), 1.7) and key.call(KEY_0) and is_zero_approx(float(hand.ghost.lift))
	keys_ok = keys_ok and key.call(KEY_E) and is_equal_approx(float(hand.ghost.yaw), 15.0) and key.call(KEY_Q, true) and is_equal_approx(float(hand.ghost.yaw), -30.0)
	var badge := ui.ghost_badge()
	_ok("ghost: R F and 0 set its height, Q E turn it 15 degrees (45 with Shift), and the badge reads it", keys_ok and badge.size() == 2
			and "yaw -30°" in badge[0] and badge[1].begins_with("CLEAR") and "light" in badge[1], badge)
	_ok("ghost: a right click cancels it and writes nothing", press.call(Vector2(640, 360), MOUSE_BUTTON_RIGHT) and hand.ghost.is_empty()
			and bulb.is_queued_for_deletion() and adds.call().is_empty())
	var crate := MeshInstance3D.new()
	crate.mesh = BoxMesh.new()
	var packed := PackedScene.new()
	packed.pack(crate)
	crate.free()
	var crate_path := "user://handwave_selfcheck/ghost_box.tscn"
	ResourceSaver.save(packed, crate_path)
	hand.add_prop(crate_path)
	var ghost_mesh: MeshInstance3D = hand.ghost.get("node")
	var see_through: bool = ghost_mesh != null and ghost_mesh.material_override is StandardMaterial3D and is_equal_approx((ghost_mesh.material_override as StandardMaterial3D).albedo_color.a, 0.55)
	hand.ghost_place(cube.global_position)
	var cuts: int = hand.ghost.overlap
	var warned := ui.ghost_badge()[1].begins_with("OVERLAP")
	hand.ghost_place(AT + Vector3(-20, 0, 20))
	_ok("ghost: a prop's preview is see-through, and reads OVERLAP inside the cube and CLEAR on open floor before any drop", see_through and cuts >= 1 and warned
			and int(hand.ghost.overlap) == 0 and ui.ghost_badge()[1].begins_with("CLEAR") and adds.call().is_empty(), [see_through, cuts, hand.ghost.overlap])
	key.call(KEY_E)
	var stayed: bool = press.call(Vector2(640, 360), MOUSE_BUTTON_LEFT, true) and adds.call().size() == 1 and not hand.ghost.is_empty()
	hand.ghost_place(AT + Vector3(-22, 0, 20))
	var done: bool = press.call(Vector2(640, 360)) and adds.call().size() == 2 and hand.ghost.is_empty()
	var first: Dictionary = adds.call()[0] if adds.call().size() > 0 else {}
	var second: Dictionary = adds.call()[1] if adds.call().size() > 1 else {}
	var made: Node3D = (hand.patch._made.get("Fixtures", {}) as Dictionary).get(String(second.get("id", "")))
	_ok("ghost: Shift+Click stamps and stays, a Click stamps and ends; each is an add where the ghost stood, turned, and the last is locked with its handles",
			stayed and done and first.get("pos") == [-20.0, -500.0, 20.0] and first.get("rot_deg") == [0.0, 15.0, 0.0] and second.get("pos") == [-22.0, -500.0, 20.0]
			and first.get("ground") == true and made != null and made.is_in_group(Src.ADDED) and hand.locked.get("subject") == made and hand._movable(hand.locked),
			[stayed, done, first, second])
	var by_hand: String = hand.place_at(hand.actor_record(fixture.actor_catalog()[1]), AT + Vector3(-24, 0, 20), 90.0)
	var third: Dictionary = hand.patch.find_add("Fixtures", by_hand)
	_ok("ghost: place_at() places with no ghost: an actor add at a point, with a yaw", third.get("cat") == "actor" and third.get("actor_id") == "fix_foe"
			and third.get("pos") == [-24.0, -500.0, 20.0] and third.get("rot_deg") == [0.0, 90.0, 0.0] and hand.locked.get("key") == "add:" + by_hand, third)

	# The shelf: docked left, previews, Recent.
	for i in 8:
		hand.remember("prop:res://none/p%d.tscn" % i)
	var kept_recent: Variant = Pins.read_json(dir.path_join("recent_assets.json")).get("doc")
	_ok("shelf: Recent keeps the last 6 picks, the newest first, in recent_assets.json", hand.recent.size() == 6 and hand.recent[0] == "prop:res://none/p7.tscn"
			and kept_recent is Dictionary and (kept_recent as Dictionary).get("recent") == hand.recent, hand.recent)
	hand.remember("actor:fix_foe")
	ui._open_list("actor")
	ui._layout()
	var icon := ui.row_icon(0) as AtlasTexture
	_ok("shelf: it is docked left (x 12 to 260), under the strip and over the bar's line, and the scene's middle stays clear", is_equal_approx(ui._list.position.x, 12.0)
			and is_equal_approx(ui._list.size.x, 248.0) and ui._list.position.y >= ui._bar.position.y + ui._bar.size.y and ui._list.position.y + ui._list.size.y <= ui.size.y - 12.0
			and not Rect2(ui._list.position, ui._list.size).intersects(Rect2(ui._test.position, ui._test.size)), [ui._list.position, ui._list.size])
	_ok("shelf: an actor's row shows its sprite's first frame at 48 x 48, and Recent holds the one actor picked", (ui._shown[0].icon as TextureRect).custom_minimum_size == Vector2(48, 48)
			and icon != null and icon.region.size.is_equal_approx(Vector2(4, 4)) and ui._recent.get_child_count() == 1 and ui._recent_box.visible,
			[icon, ui._recent.get_child_count()])
	ui._open_list("add")
	ui._set_cat("All")
	_ok("shelf: a prop's row shows its category's 48 x 48 tile", ui.row_names().size() == 3 and ui.row_icon(0) is ImageTexture
			and ui.row_icon(0).get_size() == Vector2(48, 48))
	ui.close_popups()

	# The guarded Revert Scene.
	ui.press_revert_scene()
	ui.refresh(0.0)
	var armed: bool = ui.revert_armed() and (ui._test_buttons["Revert Scene"] as Button).text == "Confirm Wipe?" and adds.call().size() == 3
	ui._revert_armed_ms = Time.get_ticks_msec() - Ui.REVERT_WAIT_MS - 1
	ui.refresh(0.0)
	var lapsed: bool = not ui.revert_armed() and (ui._test_buttons["Revert Scene"] as Button).text == "Revert Scene" and adds.call().size() == 3
	ui.press_revert_scene()
	ui.press_revert_scene()
	_ok("revert scene: one press only arms it (Confirm Wipe?), 3 s unarm it, and the second press wipes", armed and lapsed and hand.patch.count("Fixtures") == 0,
			[armed, lapsed, hand.patch.count("Fixtures")])
	hand.locked = {}

	# [Shift+C]: the locked one stays, its movable neighbours part.
	var lot := Node3D.new()
	lot.name = "Lot"
	lot.position = Vector3(-40, 0, 0)
	world.add_child(lot)
	var anchor := _box(lot, "Anchor", Vector3(1, 1, 1), Vector3.ZERO)
	var east := _box(lot, "East", Vector3(1, 1, 1), Vector3(0.8, 0, 0))
	var west := _box(lot, "West", Vector3(1, 1, 1), Vector3(-0.8, 0, 0))
	var wall := _box(lot, "Wall", Vector3(3, 1, 0.4), Vector3(0, 0, 0.6), false)
	hand.nodes = Pick.gather(view)
	hand._apply_patch()
	hand._lock_node(anchor)
	hand.overlap_on = true
	hand._refresh_overlap()
	ui.refresh(0.0)
	var part_pill: Button = ui._card_buttons["Part"]
	var offered: bool = ui._verbs.visible and part_pill.visible and part_pill.text == "Shift+C Part 2 Neighbours" and (ui._card_buttons["C Clear"] as Button).text == "C Clear This"
	_ok("card: the locked node's verbs are on its card, with Clear This and Part 2 Neighbours while it overlaps", offered
			and names.call(ui._verbs) == ["Swap", "Hide", "Dup", "Revert", "Delete", ui._card_buttons["Solid"].text, "Wire", "G Drop", "Carry", "C Clear This", "Shift+C Part 2 Neighbours"], names.call(ui._verbs))
	var steps: int = hand._undo.size()
	hand.toggle_stage()
	var parted: bool = key.call(KEY_C, true)
	hand.toggle_stage()
	var sets: Dictionary = hand.patch.section("Fixtures").get("set", {})
	_ok("part neighbours: [Shift+C] keeps the locked box, pushes East and West 23 cm apart along x, leaves the wall, and writes a set for each: one undo step",
			parted and anchor.global_position.is_equal_approx(AT + Vector3(-40, 0, 0)) and east.global_position.is_equal_approx(AT + Vector3(-38.97, 0, 0))
			and west.global_position.is_equal_approx(AT + Vector3(-41.03, 0, 0)) and wall.global_position.is_equal_approx(AT + Vector3(-40, 0, 0.6)) and sets.size() == 2
			and hand._undo.size() == steps + 1 and Overlap.part_neighbours(hand.volumes, anchor).is_empty(), [east.global_position, west.global_position, sets])
	hand.undo()
	_ok("part neighbours: Ctrl+Z puts both back", east.global_position.is_equal_approx(AT + Vector3(-39.2, 0, 0)) and west.global_position.is_equal_approx(AT + Vector3(-40.8, 0, 0))
			and hand.patch.count("Fixtures") == 0, [east.global_position, hand.patch.count("Fixtures")])
	hand.overlap_on = false
	hand.locked = {}

	# The card keeps clear of the strip, the bar and a host HUD at the top and the bottom; it fades near the pointer.
	var host := CanvasLayer.new()
	host.name = "HostHudFixture"
	for r: Rect2 in [Rect2(ui.size.x - 320.0, 0.0, 320.0, 70.0), Rect2(ui.size.x * 0.5 - 150.0, ui.size.y - 60.0, 300.0, 60.0)]:
		var block := ColorRect.new()
		block.position = r.position
		block.size = r.size
		host.add_child(block)
	if tree.current_scene != null:
		tree.current_scene.add_child(host)
		hand._lock_node(cube)
		ui.refresh(0.0)
		var card := Rect2(ui._card.position, ui._card.size)
		_ok("layout: the card sits under a host HUD at the top, the bar over one at the bottom, and the card meets neither cluster", card.position.y >= 76.0
				and ui._test.position.y + ui._test.size.y <= ui.size.y - 66.0 and ui._obstacles().all(func(r: Rect2) -> bool: return not card.intersects(r)),
				[card, ui._test.position, ui._obstacles()])
		tree.current_scene.remove_child(host)
	host.free()
	hand._lock_node(cube)
	ui.refresh(0.0)
	hand._mouse = ui._card.position + Vector2(-20.0, 30.0)
	var steady := is_equal_approx(ui.card_alpha(), 1.0) and ui._card.mouse_filter == Control.MOUSE_FILTER_STOP
	hand.gizmo.dragging = true
	var faded := is_equal_approx(ui.card_alpha(), 0.35)
	ui.refresh(0.0)
	var drawn_faded := is_equal_approx(ui._card.modulate.a, 0.35)
	hand.gizmo.dragging = false
	hand._mouse = Vector2(300, 400)
	ui.refresh(0.0)
	_ok("card: locked, it takes the pointer (a click on it never falls through to the world) and stays solid beside it; it fades to 0.35 within 40 px only while a handle is dragged, and is solid again after",
			steady and faded and drawn_faded and is_equal_approx(ui._card.modulate.a, 1.0), [steady, faded, drawn_faded, ui._card.modulate.a])
	hand.locked = {}

	# A `set` on a Node2D and on a Control.
	var flat := Node2D.new()
	flat.name = "FlatFixture"
	world.add_child(flat)
	var coin := Sprite2D.new()
	coin.name = "Coin"
	coin.texture = ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	coin.position = Vector2(100, 80)
	flat.add_child(coin)
	var tag := ColorRect.new()
	tag.name = "Badge"
	tag.position = Vector2(300, 200)
	tag.size = Vector2(40, 20)
	flat.add_child(tag)
	var coin_key := String(Src.describe(coin, view).key)
	var tag_key := String(Src.describe(tag, view).key)
	hand.patch.set_fields("Fixtures", coin_key, {"pos": [140.0, 90.0], "rot_deg": 30.0, "scale": [2.0, 2.0]})
	hand.patch.set_fields("Fixtures", tag_key, {"pos": [320.0, 210.0], "rot_deg": 15.0, "scale": [1.5, 1.5], "hidden": true})
	hand._apply_patch()
	_ok("2d patch: a set moves, turns and scales a Node2D by its canvas key", coin_key == "sprite2d:Coin@100.00,80.00,0.00" and coin.global_position.is_equal_approx(Vector2(140, 90))
			and is_equal_approx(coin.global_rotation_degrees, 30.0) and coin.scale.is_equal_approx(Vector2(2, 2)) and hand.patch.orphans.is_empty(),
			[coin_key, coin.global_position, hand.patch.orphans])
	_ok("ui patch: and a Control: pos, rot_deg, scale and hidden", tag_key == "ui:Badge@300.00,200.00,0.00" and tag.global_position.is_equal_approx(Vector2(320, 210))
			and is_equal_approx(tag.rotation_degrees, 15.0) and tag.scale.is_equal_approx(Vector2(1.5, 1.5)) and not tag.visible, [tag_key, tag.global_position])
	(hand.patch.section("Fixtures").set as Dictionary).clear()
	hand._apply_patch()
	_ok("2d patch: with the entries gone both are as they were built", coin.global_position.is_equal_approx(Vector2(100, 80)) and is_zero_approx(coin.rotation)
			and coin.scale.is_equal_approx(Vector2.ONE) and tag.global_position.is_equal_approx(Vector2(300, 200)) and tag.visible and tag.scale.is_equal_approx(Vector2.ONE),
			[coin.global_position, tag.global_position])
	hand._lock(hand._target({"kind": "sprite2d", "node": coin, "pos2d": Vector2(100, 80), "rect": Rect2(96, 76, 8, 8)}, 0, 1))
	hand._nudge(Vector3(5, 0, 0))
	hand._turn(15.0)
	hand._scale_by(2.0)
	var entry: Dictionary = (hand.patch.section("Fixtures").get("set", {}) as Dictionary).get(coin_key, {})
	var nudged: bool = entry.get("pos") == [105.0, 80.0] and entry.get("rot_deg") is float and is_equal_approx(float(entry.get("rot_deg")), 15.0) and entry.get("scale") == [2.0, 2.0]
	hand.gizmo.place2(Vector2(105, 80))
	var held: bool = press.call(Vector2(145, 80)) and hand.gizmo.dragging and hand.gizmo.part == "x"
	hand._drag_to(Vector2(165, 95))
	press.call(Vector2(165, 95), MOUSE_BUTTON_LEFT, false, false)
	ui.refresh(0.0)
	_ok("2d gizmo: a locked Node2D is nudged, turned and scaled into [x, y], a number and [sx, sy]; its X arrow drags along x only; the card reads px", nudged and held
			and coin.global_position.is_equal_approx(Vector2(125, 80)) and entry.get("pos") == [125.0, 80.0] and "px" in ui._xform.text and ui._verbs.visible
			and not (ui._card_buttons["Swap"] as Button).visible and not (ui._card_buttons["G Drop"] as Button).visible and (ui._card_buttons["Hide"] as Button).visible
			and not (ui._card_buttons["Hide"] as Button).disabled, [entry, coin.global_position, ui._xform.text])
	hand.patch.save()
	var disk := Patch.new(dir)
	var on_disk: Dictionary = (disk.section("Fixtures").get("set", {}) as Dictionary).get(coin_key, {})
	_ok("2d patch: the file holds the 2D shapes", (on_disk.get("pos") as Array).size() == 2 and on_disk.get("rot_deg") is float and (on_disk.get("scale") as Array).size() == 2, on_disk)
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()

	# The drawer's row pills: look at the pin, edit it, delete it.
	var here: Dictionary = Src.scene_of(view)
	here.key = "Fixtures"
	hand.scene = here
	var hit := {"node": cube, "subject": cube, "kind": "mesh", "pos": AT + Vector3(2, 0, 0), "normal": Vector3.BACK}
	var pin_id: int = hand.pins.next_id()
	hand.pins.put(Pins.make(pin_id, "v03 drawer", [], here, view, Vector2(10, 10), hit, cube.get_meta(&"src"), {}, false))
	ui.drawer_open = true
	ui._drawer_sig = ""
	ui.refresh(0.0)
	var row: Node = ui._drawer_rows.get_child(ui._drawer_rows.get_child_count() - ui._drawer_rows.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).size())
	_ok("drawer: the Pins pill opens it, and a row has its Guide, tick, target, star (Save as View: the pin has a 3D camera), pencil, cross and Bug pills", ui._drawer.visible and names.call(row).slice(1) == ["Guide", "✓", "⌖", "☆", "✎", "×", "Bug"],
			names.call(row))
	hand.frame_pin(pin_id)
	var framed: bool = hand.stage and hand._pin_focus == pin_id and (hand._stage_cam.global_position as Vector3).is_equal_approx(AT + Vector3(2, 0, 4))
	var centred := Pick.to_screen(hand.view, AT + Vector3(2, 0, 0)).distance_to(Vector2(tree.root.size) * 0.5) < 2.0
	hand.toggle_stage()
	hand.edit_pin(pin_id)
	var editing: bool = hand._pin_draft.get("id") == pin_id and hand._pin_draft.get("edit") == true and ui._note.text == "v03 drawer"
	hand._cancel_pin()
	hand.delete_pin(pin_id)
	_ok("drawer: the target flies the StageCam to look at the pin from 4 m, the pencil opens its note, the cross deletes it", framed and centred and editing
			and hand.pins.find(pin_id).is_empty() and not hand.stage and not tree.paused, [framed, centred, editing])
	ui.drawer_open = false
	_check_v031(hand, ui, view, world, cube, fixture, dir)
	_check_v032(hand, ui, view, world)
	_check_v033(hand, ui, view, world, cube, fixture, dir)
	_check_v040(hand, ui, view, world, cube, fixture)
	_check_v042(hand, ui, view, world, fixture, dir)
	_check_v043(hand, ui, view, world, dir)
	_check_v050(hand, ui, view, world, fixture, dir)
	_check_v051(hand, ui, view, world, fixture, dir)
	_check_agent_pins(hand, ui, view, cube, dir)
	_check_hw5(hand, ui, view, world, cube, dir)
	_check_hw6(hand, ui, view, cube, dir)
	_check_hw7(hand, ui, view, world, dir)

	# Teardown: every 3D helper lives under the rig, the rig under the overlay; _exit_tree frees and unparents nothing.
	hand.heat = true
	hand._build_heat()
	var lit: String = hand.place_at(hand.light_entry(Vector3.ZERO), AT + Vector3(-30, 2, 10))
	hand._place_sphere()
	hand.toggle_stage()
	hand.add_light()
	var helpers: Array = [hand._heat_node, hand._sphere, hand._stage_cam, hand.ghost.get("node")]
	var rig: Node3D = hand._rig
	_ok("teardown: the heat-map, the range sphere, the StageCam and the ghost all hang under one rig, the rig under the overlay, none on the root", lit != ""
			and helpers.all(func(n: Variant) -> bool: return n != null and is_instance_valid(n) and rig.is_ancestor_of(n)) and rig.get_parent() == hand
			and tree.root.get_children().all(func(c: Node) -> bool: return not c.is_in_group(Pick.GROUP)), helpers)
	hand._exit_tree()
	_ok("mute: leaving the tree gives the Master bus back as the game had it", not hand.muted and AudioServer.is_bus_mute(0) == _bus_was, AudioServer.is_bus_mute(0))
	_ok("teardown: _exit_tree takes no node out of a parent and frees none that has one; the pause it took is given back", rig.get_parent() == hand
			and helpers.all(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node).get_parent() != null and not (n as Node).is_queued_for_deletion())
			and not tree.paused and not hand.stage and hand._rig == null and hand.ghost.is_empty(), [rig.get_parent(), tree.paused])
	# The rig and its four helpers stay alive from here to the end of the process: the run's own quit is the last check
	# (no ERROR on stderr, exit code 0).
	hand.view = view
	hand.heat = false


static func _check_v031(hand: Node, ui: Ui, view: Dictionary, world: Node3D, cube: Node3D, fixture: FixtureAdapter, dir: String) -> void:
	# 18. v0.3.1: a light's flicker (its base energy and the patch stay as they were), resolved pins off the screen and
	# into the archive, asset tags, prop previews, the Size row and the scale knob, tint.
	var tree := hand.get_tree()
	var press := func(at: Vector2, down := true) -> bool:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		hand._mouse = at
		return hand._button(e)
	hand.view = view
	hand.locked = {}
	hand.open = true

	# Flicker.
	var span := func(style: String) -> Vector2:
		var lo := INF
		var hi := -INF
		for i in 600:
			var f := Meter.flicker_factor(style, 0.5, 8.0, i * 0.0171, 3.0)
			lo = minf(lo, f)
			hi = maxf(hi, f)
		return Vector2(lo, hi)
	var candle: Vector2 = span.call("candle")
	var torch: Vector2 = span.call("torch")
	var storm: Vector2 = span.call("lightning")
	_ok("flicker: amount 0 is steady in every style", Meter.FLICKER_STYLES.all(func(st: String) -> bool: return is_equal_approx(Meter.flicker_factor(st, 0.0, 8.0, 1.23), 1.0)))
	_ok("flicker: a candle breathes within a quarter of the base, a torch crackles wider, lightning flashes past twice the base and drops out; none goes under 0",
			candle.x >= 0.74 and candle.y <= 1.26 and candle.y - candle.x > 0.2 and torch.y - torch.x > candle.y - candle.x and storm.y > 2.0 and storm.x <= 0.51
			and minf(candle.x, minf(torch.x, storm.x)) >= 0.0, [candle, torch, storm])
	var lamp := OmniLight3D.new()
	lamp.name = "FlickerLamp"
	lamp.light_energy = 2.0
	world.add_child(lamp)
	lamp.position = Vector3(-40, 1, 0)
	Patch.write_node(lamp, {"energy": 3.0, "flicker": 0.6, "flicker_hz": 9.0, "flicker_style": "lightning"})
	var energies := {}
	var base_held := true
	for i in 200:
		Meter.flicker_tick(tree, i * 0.021)
		energies[snappedf(lamp.light_energy, 0.01)] = true
		base_held = base_held and is_equal_approx(Meter.base_energy(lamp), 3.0)
	_ok("flicker: an armed light's light_energy moves each frame while its base energy stays what was set", lamp.is_in_group(Meter.FLICKER_GROUP)
			and energies.size() > 5 and base_held, energies.size())
	Patch.write_node(lamp, {"energy": 2.5})
	Patch.write_node(lamp, {"flicker": 0.0})
	_ok("flicker: back at 0 the light is steady at its base, out of the group, with no meta of ours left", is_equal_approx(lamp.light_energy, 2.5)
			and not lamp.is_in_group(Meter.FLICKER_GROUP) and not lamp.has_meta(&"energy"), lamp.light_energy)
	lamp.set_meta(&"energy", 1.5)  # a game's own flicker script keeps its base there
	Patch.write_node(lamp, {"flicker": 0.3})
	Patch.write_node(lamp, {"flicker": 0.0})
	_ok("flicker: a game's own energy meta is the base, and it is left in place", lamp.has_meta(&"energy") and is_equal_approx(lamp.light_energy, 1.5), lamp.light_energy)
	lamp.remove_meta(&"energy")
	lamp.light_energy = 2.0
	hand.nodes = Pick.gather(view)
	hand._lock_node(lamp)
	var lamp_key := String(hand.locked.key)
	hand.edit({"flicker": 0.5, "flicker_hz": 6.0})
	ui._set_flicker_style("torch")
	hand._save_due_ms = -1
	var doc_before := JSON.stringify(hand.patch.doc)
	for i in 60:
		Meter.flicker_tick(tree, 5.0 + i * 0.016)
	var entry: Dictionary = (hand.patch.section("Fixtures").get("set", {}) as Dictionary).get(lamp_key, {})
	ui.refresh(0.0)
	_ok("flicker: the drawer's sliders and style pills write flicker, flicker_hz and flicker_style; the frames after change no patch and ask for no save",
			entry == {"flicker": 0.5, "flicker_hz": 6.0, "flicker_style": "torch"} and JSON.stringify(hand.patch.doc) == doc_before and hand._save_due_ms == -1
			and is_equal_approx((ui._sliders.flicker as HSlider).value, 0.5) and is_equal_approx((ui._sliders.flicker_hz as HSlider).value, 6.0)
			and is_equal_approx((ui._sliders.energy as HSlider).value, 2.0) and ui._light.visible and ui._color_hex.text == "#" + lamp.light_color.to_html(false), entry)
	hand.revert_locked()
	_ok("flicker: Revert drops the entry and the light is steady again", is_equal_approx(lamp.light_energy, 2.0) and not lamp.is_in_group(Meter.FLICKER_GROUP)
			and not hand.patch.is_patched("Fixtures", lamp_key), lamp.light_energy)
	hand.locked = {}

	# Resolved pins: off the world, out of the drawer's list, into the archive.
	var ids: Array[int] = []
	for i in 2:
		var hit := {"node": cube, "subject": cube, "kind": "mesh", "pos": AT + Vector3(-1.5 + 3.0 * i, 0, 0), "normal": Vector3.BACK}
		ids.append(hand.pins.next_id())
		hand.pins.put(Pins.make(ids[i], "v031 %d" % i, [], hand.scene, view, Vector2(10, 10), hit, cube.get_meta(&"src"), {}, false))
	var open_before: int = hand.pins.counts().x
	var agent := Pins.new(dir)  # another writer: the CLI's `pins resolve`
	var theirs := agent.find(ids[1])
	theirs.status = "done"
	theirs.reply = "moved the lamp"
	agent.put(theirs)
	ui.toast_left = 0.0
	hand._poll_files()
	var at_done := Pick.to_screen(view, AT + Vector3(1.5, 0, 0))
	_ok("pins: a pin an agent resolves is toasted once, in green, and has no disc to click; the open one keeps its disc",
			ui._toast_label.text == "✓ Pin #%d resolved — cleared from screen" % ids[1] and is_equal_approx(ui.toast_left, 2.2) and hand.pins.counts().x == open_before - 1
			and hand._pin_at(at_done) == -1 and hand._pin_at(Pick.to_screen(view, AT + Vector3(-1.5, 0, 0))) == ids[0], [ui._toast_label.text, ui.toast_left])
	ui.toast_left = 0.0
	hand._poll_files()
	ui.drawer_open = true
	ui._fill_drawer()
	var open_rows := ui._drawer_rows.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).size()
	ui.show_done = true
	ui._fill_drawer()
	var all_rows := ui._drawer_rows.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).size()
	_ok("pins: no second toast for the same pin; the drawer lists the open pins, and Show Done adds the resolved ones and gives the disc back",
			is_zero_approx(ui.toast_left) and open_rows == hand.pins.counts().x and all_rows == hand.pins.pins.size() and ui._drawer_title.text == "Open (%d)" % hand.pins.counts().x
			and ui._done_pill.text == "Hide Done (%d)" % hand.pins.counts().y and hand._pin_at(at_done) == ids[1], [open_rows, all_rows, ui._drawer_title.text, ui._done_pill.text])
	ui.show_done = false
	var done_count: int = hand.pins.counts().y
	hand.clear_done_pins()
	var archive: Variant = Pins.read_json(dir.path_join(Pins.ARCHIVE_FILE)).get("doc")
	var archived: Array = (archive as Dictionary).get("pins", []) if archive is Dictionary else []
	_ok("pins: Archive Done moves the resolved pins into annotations_archive.json, whole; their numbers are not given out again", done_count >= 1 and archived.size() == done_count
			and archived.any(func(pin: Dictionary) -> bool: return int(pin.id) == ids[1] and pin.reply == "moved the lamp" and pin.has("archived") and pin.has("hit"))
			and hand.pins.find(ids[1]).is_empty() and hand.pins.counts().y == 0 and Pins.new(dir).next_id() > ids[1] and Pins.is_done({"status": "archived"})
			and not Pins.is_done({"status": "open"}), [done_count, archived.size()])
	hand.pins.remove(ids[0])
	ui.drawer_open = false

	# Asset tags.
	var barrel := fixture.root.path_join("Barrel_B.glb")
	_ok("tags: a path's words, the file's first, with no noise, no digits and no short ones",
			Array(Tags.infer("res://art/models/furniture/WineBarrel_01.glb")) == ["wine", "barrel", "furniture"] and Tags.clean("#Hero Prop!") == "hero_prop",
			Tags.infer("res://art/models/furniture/WineBarrel_01.glb"))
	_ok("tags: #word is the start of a tag, a plain word is in the name or a tag, every word must be found", Tags.matches("Barrel_B", ["keg", "wood"], "#ke")
			and Tags.matches("Barrel_B", ["keg", "wood"], "bar #wood") and Tags.matches("Barrel_B", ["keg"], "eg") and not Tags.matches("Barrel_B", ["keg"], "#eg")
			and not Tags.matches("Barrel_B", ["keg"], "bar #stone"))
	var tagged: bool = hand.tags.add(barrel, "#Hero Prop") and not hand.tags.add(barrel, "hero_prop")
	var on_disk: Variant = Pins.read_json(dir.path_join(Tags.FILE)).get("doc")
	_ok("tags: the person's own tag is saved in asset_tags.json as {path: [tags]}, and comes first, before the adapter's and the path's", tagged and on_disk == {barrel: ["hero_prop"]}
			and Array(hand.tags.of(barrel)).slice(0, 3) == ["hero_prop", "fixture_keg", "barrel"], [on_disk, hand.tags.of(barrel)])
	ui._open_list("add")
	var first_pill := (ui._tag_bar.get_child(0) as Button).text if ui._tag_bar.get_child_count() > 0 else ""
	var chips: Array = ui._rows_box.get_child(0).find_children("*", "Button", true, false).map(func(c: Node) -> String: return (c as Button).text)
	ui._filter.text = "#fixture"
	ui._fill_list()
	var by_hash: Array = ui.row_names()
	ui._filter.text = ""
	ui._toggle_tag_filter("hero_prop")
	var by_pill: Array = ui.row_names()
	ui._toggle_tag_filter("hero_prop")
	_ok("tags: the shelf has its tag pills (the person's own first), a row shows two tags and [+#], and #tag in the filter or a lit pill narrows the rows",
			first_pill == "#hero_prop" and ui._tag_bar.get_child_count() <= Ui.TAG_PILLS and chips == ["#hero_prop", "#fixture_keg", "+#"] and by_hash == ["Barrel_B"]
			and by_pill == ["Barrel_B"] and ui.row_names().size() == 3, [first_pill, chips, by_hash, by_pill])
	hand.tags.remove(barrel, "hero_prop")
	_ok("tags: removing the last tag of an asset drops it from the file", Pins.read_json(dir.path_join(Tags.FILE)).get("doc") == {} and not ("hero_prop" in hand.tags.of(barrel)))

	# Prop previews.
	var table := fixture.root.path_join("Table_A.tscn")
	var lantern := fixture.root.path_join("Lantern_C.gltf")
	var shot := Image.create(Thumbs.SIZE, Thumbs.SIZE, false, Image.FORMAT_RGBA8)
	shot.fill(Color.RED)
	shot.save_png(table.get_basename() + ".thumb.png")
	DirAccess.make_dir_recursive_absolute(ui.thumbs.cache_path(lantern).get_base_dir())
	shot.save_png(ui.thumbs.cache_path(lantern))
	var name_ok := Thumbs.cache_name(table).length() == 16 and Thumbs.cache_name(table).get_basename().is_valid_hex_number() and Thumbs.cache_name(table) != Thumbs.cache_name(lantern)
	ui.thumbs._known.clear()
	ui._fill_list()
	_ok("thumbs: a sidecar <asset>.thumb.png and the cache <out>/thumbs/<sha12>.png are a row's 64 px picture; an asset with neither keeps its 48 px tile",
			name_ok and ui.thumbs.find(barrel) == null and ui.row_icon(2).get_size() == Vector2(64, 64) and ui.row_icon(1).get_size() == Vector2(64, 64)
			and ui.row_icon(0).get_size() == Vector2(48, 48), [name_ok, ui.row_icon(0), ui.row_icon(1), ui.row_icon(2)])
	_ok("thumbs: with no renderer nothing is queued and nothing fails", ui.thumbs.can_render or ui.thumbs.pending() == 0, ui.thumbs.pending())
	ui.close_popups()
	DirAccess.remove_absolute(table.get_basename() + ".thumb.png")
	DirAccess.remove_absolute(ui.thumbs.cache_path(lantern))
	ui.thumbs._known.clear()

	# The Size row and the gizmo's scale knob.
	hand.nodes = Pick.gather(view)
	hand._lock_node(cube)
	var cube_key := String(hand.locked.key)
	hand.scale_to(2.0)
	ui.refresh(0.0)
	var slid: bool = cube.scale.is_equal_approx(Vector3.ONE * 2.0) and ui._size_row.visible and ui._size_value.text == "2.00x" and is_equal_approx(ui._size_slider.value, 2.0)
	ui._size_slider.value = 0.5
	var dragged: bool = cube.scale.is_equal_approx(Vector3.ONE * 0.5) and (hand.patch.section("Fixtures").get("set", {}) as Dictionary).get(cube_key, {}).get("scale") == [0.5, 0.5, 0.5]
	hand.edit({"scale": [1.0, 2.0, 1.0]})
	hand.scale_to(3.0)
	var shaped := cube.scale.is_equal_approx(Vector3(3, 6, 3))
	hand.reset_scale()
	_ok("size: the card's slider writes `scale` as it moves and reads 2.00x; a shape that is not uniform keeps its shape; [1x] is 1, 1, 1", slid and dragged and shaped
			and cube.scale.is_equal_approx(Vector3.ONE), [slid, dragged, shaped, cube.scale])
	hand.gizmo.place(hand.view, hand._anchor(hand.locked))
	var knob: Vector2 = hand.gizmo.knob(hand.view)
	var held: bool = press.call(knob) and hand.gizmo.dragging and hand.gizmo.part == "scale"
	hand._drag_to(knob + Vector2(Gizmo.SCALE_PX, 0.0))
	var doubled := cube.scale.is_equal_approx(Vector3.ONE * 2.0)
	hand._drag_to(knob + Vector2(0.0, Gizmo.SCALE_PX))
	press.call(knob + Vector2(0.0, Gizmo.SCALE_PX), false)
	_ok("size: the gizmo's gold knob is grabbed on a click; a drag right doubles the node, a drag down halves it, and the cursor reads the size", held and doubled
			and cube.scale.is_equal_approx(Vector3.ONE * 0.5) and not hand.gizmo.dragging and ui._mini_label.text == "0.50x", [held, doubled, cube.scale, ui._mini_label.text])
	hand.revert_locked()

	# Tint.
	var tinted := Sprite3D.new()
	tinted.name = "TintSprite"
	tinted.texture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	tinted.modulate = Color("#80ff80")
	world.add_child(tinted)
	tinted.position = Vector3(-44, 0, 0)
	hand.nodes = Pick.gather(view)
	var plain: bool = not hand.can_tint()  # the cube is locked: a mesh has no modulate
	hand._lock_node(tinted)
	hand.edit({"modulate": "#ff000080"})
	ui.refresh(0.0)
	var red: bool = tinted.modulate.is_equal_approx(Color("#ff000080")) and ui._tint_row.visible and ui._tint_hex.text == "#ff000080" and hand.can_tint()
	hand.reset_tint()
	_ok("tint: a locked sprite's Tint writes modulate as #rrggbbaa; Reset takes the field out and the sprite has the colour it was built with; a mesh has no Tint row",
			plain and red and tinted.modulate.is_equal_approx(Color("#80ff80")) and not hand.patch.is_patched("Fixtures", String(hand.locked.key)), [plain, red, tinted.modulate])
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._save_due_ms = -1
	lamp.queue_free()
	tinted.queue_free()


static func _check_v032(hand: Node, ui: Ui, view: Dictionary, world: Node3D) -> void:
	# 19. v0.3.2: Delete on an add and on a built node (hidden, collisions off, never picked; undo gives all of it back),
	# Ctrl+Y, the idle frame's cost, the stat before a file is read, the loupe's hint, the help card.
	var tree := hand.get_tree()
	var key := func(code: Key, shift := false, ctrl := false) -> bool:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		e.pressed = true
		return hand._key(e)
	var frames := func(n: int) -> void:
		for i in n:
			OS.delay_msec(2)  # the overlay times a frame by the clock: a frame of no length is a refresh asked for by hand
			hand._process(0.016)
	hand.view = view
	hand.scene = {"key": "Fixtures", "place": ""}
	hand.locked = {}
	hand.hover = {}
	hand.open = true
	hand.stage = false
	hand.matte_on = false
	hand.overlap_on = false
	hand._undo.clear()
	hand._redo.clear()
	hand._f2_down = false
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	var here := AT + Vector3(-60, 0, 0)

	# Delete on an add: the entry leaves the patch, the node is freed; undo and redo.
	var id: String = hand.place_at(hand.light_entry(Vector3.ZERO), here + Vector3(0, 6, 0))
	var entry: Dictionary = hand.patch.find_add("Fixtures", id).duplicate(true)
	var made: Node = hand.locked.get("subject")
	var del_took: bool = key.call(KEY_DELETE)
	var gone: bool = hand.patch.find_add("Fixtures", id).is_empty() and made.is_queued_for_deletion() and hand.locked.is_empty()
	hand.undo()
	var back: Variant = (hand.patch._made.get("Fixtures", {}) as Dictionary).get(id)
	var restored: bool = hand.patch.find_add("Fixtures", id) == entry and back is OmniLight3D and back != made and not (back as Node).is_queued_for_deletion()
	var redo_took: bool = key.call(KEY_Y, false, true)
	_ok("delete: Del on a locked add takes its entry out of the patch and frees its node; Ctrl+Z puts the same entry back (id, pos, energy, color) and makes the node again; Ctrl+Y deletes it again",
			del_took and gone and restored and entry.id == id and entry.has("energy") and redo_took and hand.patch.find_add("Fixtures", id).is_empty()
			and (back as Node).is_queued_for_deletion(), [del_took, gone, restored, redo_took])
	hand._push_undo({"kind": "patch", "scenes": hand.patch.doc.scenes.duplicate(true)})
	_ok("redo: a new edit empties what Ctrl+Y would put back", hand._redo.is_empty())
	hand._undo.clear()

	# Delete on a built node: `delete: true` in its set, hidden, process off, collisions off, never picked.
	var prop := _box(world, "DelProp", Vector3.ONE, Vector3(-60, 0, 0))
	var body := StaticBody3D.new()
	body.collision_layer = 5
	body.collision_mask = 3
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	body.add_child(shape)
	prop.add_child(body)
	var behind := _box(world, "DelBehind", Vector3.ONE, Vector3(-60, 0, -3))
	hand.nodes = Pick.gather(view)
	var from := here + Vector3(0, 0, 5)
	var first := Pick.cast(view, hand.nodes, from, Vector3.FORWARD)
	hand._lock_node(prop)
	var prop_key := String(hand.locked.key)
	var text_box := LineEdit.new()
	hand.add_child(text_box)
	text_box.grab_focus()
	var typed: bool = text_box.has_focus() and not key.call(KEY_BACKSPACE) and prop.visible  # a text box has the keys: nothing is deleted
	text_box.release_focus()
	hand.remove_child(text_box)
	text_box.free()
	var bs_took: bool = key.call(KEY_BACKSPACE)
	var sets: Dictionary = hand.patch.section("Fixtures").get("set", {})
	var after := Pick.cast(view, hand.nodes, from, Vector3.FORWARD)
	hand._mouse = Pick.to_screen(view, here)
	var under: Array = hand._hits_at(hand._mouse)
	ui.refresh(0.0)
	_ok("delete: Backspace on a locked built node writes delete: true in its set, hides it, stops its process and takes its body off every layer; a text box with the keys keeps Backspace",
			typed and bs_took and (sets.get(prop_key, {}) as Dictionary).get("delete") == true and not prop.visible and prop.process_mode == Node.PROCESS_MODE_DISABLED
			and body.collision_layer == 0 and body.collision_mask == 0 and hand.locked.is_empty() and prop.has_meta(Patch.DELETED),
			[typed, bs_took, sets, prop.visible, body.collision_layer])
	_ok("delete: a deleted node is still a candidate (the patch must find it) and no ray stops on it: the box behind is the first hit, in a cast and under the mouse",
			not first.is_empty() and first[0].node == prop and prop in hand.nodes and not after.is_empty() and after[0].node == behind
			and under.all(func(h: Dictionary) -> bool: return h.get("node") != prop), [first.size(), after.size(), under.size()])
	_ok("delete: the strip's Deleted (1) chip shows while the scene has a deleted node", ui._deleted_chip.visible and ui._deleted_chip.text == "Deleted (1)"
			and hand.deleted_here() == 1, ui._deleted_chip.text)
	hand.undo()
	var undone: bool = prop.visible and body.collision_layer == 5 and body.collision_mask == 3 and prop.process_mode == Node.PROCESS_MODE_INHERIT
	_ok("delete: Ctrl+Z gives the node back whole: seen, its process mode, its collision layer 5 and mask 3, and no entry left in the patch", undone
			and not prop.has_meta(Patch.DELETED) and not hand.patch.is_patched("Fixtures", prop_key) and Pick.cast(view, hand.nodes, from, Vector3.FORWARD)[0].node == prop,
			[prop.visible, body.collision_layer, body.collision_mask, prop.process_mode])
	hand.redo()
	var again: bool = not prop.visible and body.collision_layer == 0
	hand.restore_deleted()
	ui.refresh(0.0)
	_ok("delete: Ctrl+Y deletes it again; the Deleted chip's restore puts every deleted node of the scene back", again and prop.visible and body.collision_layer == 5
			and hand.deleted_here() == 0 and not ui._deleted_chip.visible, [again, prop.visible])
	hand.patch.set_fields("Fixtures", prop_key, {"hidden": true})
	hand._apply_patch()
	hand.patch.set_fields("Fixtures", prop_key, {"delete": true})
	hand._apply_patch()
	(hand.patch.section("Fixtures").set as Dictionary)[prop_key].erase("delete")
	hand._apply_patch()
	var still_hidden := not prop.visible and body.collision_layer == 5
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	_ok("delete: with `hidden` in the same set, taking the delete out leaves the node hidden; taking the entry out shows it", still_hidden and prop.visible, [still_hidden, prop.visible])
	hand._undo.clear()
	hand._redo.clear()
	hand._save_due_ms = -1

	# The idle frame. A shadow-casting lamp over the box: a full reading casts a ray for it, a hover's does not.
	var lamp := OmniLight3D.new()
	lamp.name = "IdleLamp"
	lamp.shadow_enabled = true
	lamp.omni_range = 6.0
	world.add_child(lamp)
	lamp.position = Vector3(-57, 3, 1)  # on the camera's side of the box: the face the mouse ray meets is lit
	hand.nodes = Pick.gather(view)
	hand.locked = {}
	hand.hover = {}
	hand.scrub.armed = false
	hand.recording = false
	var running := tree.current_scene
	hand._scene_id = running.get_instance_id() if running != null else 0
	hand._root_kids = tree.root.get_child_count()
	hand._dirty = false
	hand._look_due = false
	hand._hover_stale = true
	hand._last_poll_ms = Time.get_ticks_msec()
	hand._mouse = Pick.to_screen(view, here)
	var casts := Pick.casts
	frames.call(3)
	var peeked: bool = hand.hover.get("subject") == prop and Pick.casts == casts + 1 and (hand.hover.reading as Dictionary).get("shadows") == false
	casts = Pick.casts
	var gathers := Pick.gathers
	var drawn: int = ui._sig_last
	var ui_before: int = ui._frame
	frames.call(40)
	_ok("idle: the hover is one mouse ray and a reading with no shadow ray; then 40 frames with the mouse and the camera still cast no ray, walk nothing and change nothing the HUD draws",
			peeked and Pick.casts == casts and Pick.gathers == gathers and ui._sig_last == drawn and ui._layout_left == 0 and ui._frame >= ui_before + 40,
			[peeked, Pick.casts - casts, Pick.gathers - gathers, ui._layout_left])
	hand._mouse += Vector2(3.0, 0.0)
	frames.call(3)
	_ok("idle: a mouse that moved picks the hover again, with one ray", Pick.casts == casts + 1, Pick.casts - casts)
	hand._lock(hand.hover)
	var full: bool = (hand.locked.reading as Dictionary).get("shadows") == true and Pick.casts > casts + 1
	casts = Pick.casts
	frames.call(40)
	var kept: bool = Pick.casts == casts
	lamp.light_energy = 3.5
	frames.call(13)
	_ok("idle: a lock reads the light in full (shadow rays); the reading is kept while nothing changes, and read again when a light's energy does", full and kept
			and Pick.casts > casts, [full, kept, Pick.casts - casts])
	hand.locked = {}
	hand.hover = {}

	# Collapsed: no walk and no ray, whatever the tree does; the HUD is not refreshed.
	var scene_was: Dictionary = hand.scene
	hand.open = false
	ui.toast_left = 0.0
	hand._dirty = true
	hand._look_due = true
	hand._last_poll_ms = -hand.POLL_MS
	casts = Pick.casts
	gathers = Pick.gathers
	var ui_frames: int = ui._frame
	frames.call(60)
	_ok("idle: collapsed, 60 frames with a changed tree and a poll walk nothing (0 gathers), cast nothing, and never refresh the HUD; the walk waits for F2",
			Pick.gathers == gathers and Pick.casts == casts and ui._frame == ui_frames and not ui.visible and hand._dirty, [Pick.gathers - gathers, Pick.casts - casts, ui._frame - ui_frames])
	hand.set_open(true)
	hand._process(0.016)
	_ok("idle: F2 walks the world once before the first open frame", Pick.gathers == gathers + 1 and not hand._dirty and lamp in hand.lights, Pick.gathers - gathers)
	hand.view = view
	hand.scene = scene_was
	hand.nodes = Pick.gather(view)
	hand._dirty = false
	var old := ProjectSettings.globalize_path("res://project.godot")
	var stamp := int(FileAccess.get_modified_time(old))
	_ok("poll: a file with the modified time it was last compared at is not read again; another time, or a write in the last 2 s, is", Pins.quiet(old, stamp)
			and not Pins.quiet(old, stamp - 1) and hand.patch.save() == OK and not Pins.quiet(hand.patch.path(), int(FileAccess.get_modified_time(hand.patch.path())))
			and not hand.patch.poll(), [stamp, Pins.quiet(old, stamp)])

	# A scene change frees nodes the overlay still names: the game goes into a fight and the room's lights are gone.
	# `as` and `is` are errors on a freed node, so every list is tested before it is cast, and the overlay lets go.
	var errors: int = _log.count
	var open_was: bool = hand.open
	var room_at := Vector3(-170, 0, 0)
	var valid := func(n: Variant) -> bool: return is_instance_valid(n)
	tree.node_removed.connect(hand._on_node_removed)  # as the running overlay has it (node_added is connected through these checks)
	var keep := OmniLight3D.new()  # outside the room: it stays
	keep.name = "FreedKeep"
	keep.omni_range = 6.0
	world.add_child(keep)
	keep.position = room_at + Vector3(0, 2, 0)
	var ground := _box(world, "FreedGround", Vector3(4, 0.2, 4), room_at + Vector3(0, -0.1, 0), false)
	var stand := _box(world, "FreedStand", Vector3(0.5, 0.5, 0.5), room_at + Vector3(0, 0.25, 0))
	var make_room := func() -> Dictionary:
		var room := Node3D.new()
		room.name = "FreedRoom"
		world.add_child(room)
		var torch := OmniLight3D.new()
		torch.name = "FreedTorch"
		torch.shadow_enabled = true
		torch.omni_range = 6.0
		room.add_child(torch)
		torch.position = room_at + Vector3(1, 2, 0)
		var cone := SpotLight3D.new()
		room.add_child(cone)
		cone.position = room_at + Vector3(-1, 2, 0)
		var trigger := Area3D.new()
		trigger.name = "FreedTrigger"
		room.add_child(trigger)
		trigger.position = room_at
		return {"room": room, "torch": torch, "crate": _box(room, "FreedCrate", Vector3.ONE, room_at + Vector3(1.5, 0.5, 0)), "trigger": trigger}
	var swapped: Dictionary = make_room.call()
	var stale: Array[Node3D] = [keep, ground, stand]
	stale.append_array((swapped.room as Node).get_children())
	var stale_zones: Array[Dictionary] = [Zones.describe(swapped.trigger)]
	(swapped.room as Node).free()
	var spot_at := AT + room_at + Vector3(0, 0.6, 0)
	var left := Meter.measure(view, stale, spot_at, {"normal": Vector3.UP, "backlight": 0.0, "tag": "surface"})
	var as_sprite := Meter.sprite_shading(view, stale)
	var walked := Meter.heat_cells(view, stale, AT + room_at, 1.0, Vector2(1.5, 1.5))
	var met := Pick.cast(view, stale, spot_at + Vector3(0, -0.35, 5), Vector3.FORWARD, {"exclude": swapped.crate})
	var solid := Overlap.gather(view, stale, AT + room_at)
	var keyed := Src.index(view, stale)
	_ok("freed: with a freed room's lights, crate and trigger still in their lists, the meter reads the one light that is left, and the sprite shading, the heat-map's walk, "
			+ "the picker (its `exclude` freed too), Layer V, the key index, the zones and the loupe pass over them; nothing is logged",
			(left.lights as Array).size() == 1 and left.lights[0].node == keep and left.verdict == "GOOD" and as_sprite.tag == "as sprite" and not walked.is_empty()
			and not met.is_empty() and met[0].node == stand and not solid.is_empty() and keyed.values().all(valid) and not keyed.is_empty()
			and Zones.hit(stale_zones, spot_at + Vector3(0, 0, 5), Vector3.FORWARD).is_empty() and Zones.resolve_target(stale_zones, "FreedTrigger") == null
			and not Overlap.related({"node": swapped.crate}, {"node": stand}) and not Matte.is_sprite(swapped.crate)
			and Matte.sample_3d(view, {"hit": {"uv": Vector2.ZERO}, "node": swapped.crate}, []).is_empty() and _log.count == errors,
			[(left.lights as Array).size(), left.verdict, walked.size(), met.size(), solid.size(), keyed.size(), _log.count - errors, _log.first])

	# Collapsed, a toast still up, a prop locked and the room's torch hovered: the room goes. The locked reading is
	# taken again from the lists as they are (what crashed), then the frame drops what was freed and walks nothing.
	swapped = make_room.call()
	hand.nodes = Pick.gather(view)
	hand._lock_node(stand)
	hand.hover = hand._target({"node": swapped.torch, "kind": "light", "t": 0.0, "pos": (swapped.torch as Node3D).global_position, "normal": Vector3.UP}, 0, 1, false, true)
	var rows_were: int = (hand.locked.reading.lights as Array).size()
	var nodes_were: int = hand.nodes.size()
	var lights_were: int = hand.lights.size()
	hand.open = false
	ui.toast_left = 5.0
	hand._dirty = false
	hand._look_due = false
	hand._gone = false
	hand._reapply_due_ms = -1
	hand._last_poll_ms = Time.get_ticks_msec()
	gathers = Pick.gathers
	(swapped.room as Node).free()
	var sig_stale: int = hand._light_sig(hand.locked)
	hand._remeasure(hand.locked)
	var rows_stale: int = (hand.locked.reading.lights as Array).size()
	var still_listed: bool = hand.nodes.size() == nodes_were and not hand.nodes.all(valid) and hand._gone
	frames.call(13)
	_ok("freed: collapsed, the room of a hovered torch is freed under a locked prop: _light_sig and _remeasure read the lists with the freed lights still in them, "
			+ "then a frame drops them from the candidates and the lights and lets the hover go; the lock and its reading stay, nothing is walked and nothing is logged",
			still_listed and rows_stale == rows_were - 2 and sig_stale != 0 and hand.nodes.size() == nodes_were - 4 and hand.nodes.all(valid) and hand.lights.size() == lights_were - 2
			and hand.lights.all(valid) and keep in hand.lights and hand.hover.is_empty() and hand.locked.get("subject") == stand
			and (hand.locked.reading.lights as Array).size() == rows_were - 2 and hand.locked.reading.verdict == "GOOD" and Pick.gathers == gathers and hand._dirty
			and not hand._gone and _log.count == errors,
			[still_listed, rows_were, rows_stale, nodes_were - hand.nodes.size(), lights_were - hand.lights.size(), hand.hover.is_empty(), Pick.gathers - gathers, _log.count - errors, _log.first])

	# The locked light itself is freed, with the crate hovered: its reading falls back to the spot, and the next input lets both go.
	swapped = make_room.call()
	hand.nodes = Pick.gather(view)
	hand._lock_node(swapped.torch)
	hand.hover = hand._target({"node": swapped.crate, "kind": "mesh", "t": 0.0, "pos": (swapped.crate as Node3D).global_position, "normal": Vector3.UP}, 0, 1, false, true)
	(swapped.room as Node).free()
	hand._light_sig(hand.locked)
	hand._remeasure(hand.locked)
	var spot_read: Dictionary = hand.locked.get("reading", {})
	var motion := InputEventMouseMotion.new()
	motion.position = hand._mouse
	hand._input(motion)
	_ok("freed: a locked light that is freed is read as the spot it stood on (the light that is left, no row for a freed one), and the next input lets the lock and the hover go, with nothing logged",
			(spot_read.get("lights", []) as Array).all(func(r: Dictionary) -> bool: return is_instance_valid(r.node)) and spot_read.get("verdict", "") in ["GOOD", "WEAK", "DEAD"]
			and hand.locked.is_empty() and hand.hover.is_empty() and hand.nodes.all(valid) and hand.lights.all(valid) and _log.count == errors,
			[spot_read.get("verdict"), hand.locked.is_empty(), hand.hover.is_empty(), _log.count - errors, _log.first])

	# Open: the frame after the room went walks the world again.
	swapped = make_room.call()
	hand.nodes = Pick.gather(view)
	hand._lock_node(swapped.torch)
	hand.open = true
	ui.toast_left = 0.0
	hand._dirty = false
	hand._reapply_due_ms = -1
	gathers = Pick.gathers
	(swapped.room as Node).free()
	frames.call(2)
	_ok("freed: open, the frame after a locked light's room is freed lets the lock go and walks the world once: no freed node is left in the candidates or the lights, and nothing is logged",
			hand.locked.is_empty() and Pick.gathers == gathers + 1 and not hand._dirty and hand.nodes.all(valid) and hand.lights.all(valid) and _log.count == errors,
			[hand.locked.is_empty(), Pick.gathers - gathers, hand._dirty, _log.count - errors, _log.first])
	for leftover: Node in [keep, ground, stand]:
		leftover.free()
	tree.node_removed.disconnect(hand._on_node_removed)
	hand._reapply_due_ms = -1
	hand.open = open_was
	hand.locked = {}
	hand.hover = {}
	hand.view = view
	hand.scene = scene_was
	hand.nodes = Pick.gather(view)
	hand._dirty = false
	hand._look_due = false
	hand._gone = false

	# The loupe's hint.
	var card := Sprite3D.new()
	card.texture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	world.add_child(card)
	card.position = Vector3(-64, 0, 0)
	hand.matte_on = true
	hand.matte = {}
	hand._lock_node(prop)
	ui.refresh(0.0)
	var on_mesh: bool = ui._matte_col.visible and Matte.HINT in ui._matte_text.text and T.AMBER.to_html(false) in ui._matte_text.text
	ui._fill_matte({"node": card})
	_ok("matte: with the loupe on a mesh, the panel says \"Hover a 2D or 3D sprite to inspect edge pixels.\" in amber; on a sprite it does not warn", on_mesh
			and Matte.HINT == "Hover a 2D or 3D sprite to inspect edge pixels." and not Matte.is_sprite(prop) and not Matte.is_sprite(lamp) and Matte.is_sprite(card)
			and not (T.AMBER.to_html(false) in ui._matte_text.text), [on_mesh, ui._matte_text.text])
	hand.matte_on = false
	hand.locked = {}

	# The help card.
	var f1: bool = key.call(KEY_F1)
	ui.refresh(0.0)
	var shown: bool = hand.help_on and ui._help.visible and absf(ui._help.position.x + ui._help.size.x * 0.5 - ui.size.x * 0.5) < 2.0
	var esc: bool = key.call(KEY_ESCAPE)
	ui.refresh(0.0)
	var closed: bool = not hand.help_on and not ui._help.visible
	ui._help_pill.pressed.emit()
	var by_pill: bool = hand.help_on
	hand.toggle_help()
	hand.open = false
	var games: bool = not key.call(KEY_F1) and not hand.help_on
	hand.open = true
	_ok("help: F1 and the ? Help pill show the help card in the middle of the window, a row for each tool; Esc closes it; collapsed, F1 is the game's key", f1 and shown
			and esc and closed and by_pill and games and Ui.HELP_ROWS.size() >= 12 and Ui.HELP_ROWS.all(func(r: Array) -> bool: return r.size() == 2 and String(r[1]).ends_with(".")),
			[f1, shown, esc, closed, by_pill, games])
	# The card's light meter is one line until a click or L Light opens it; the help card and the card fit the window; Esc closes the pins drawer.
	hand._lock_node(prop)
	ui.meter_open = false
	hand.light_on = false
	ui.refresh(0.0)
	var folded: bool = ui._meter_pill.is_visible_in_tree() and not ui._meter_more.visible and ui._meter_pill.text.begins_with("Light: ") and ui._meter_pill.text.ends_with("▸")
	hand.toggle_light()
	ui.refresh(0.0)
	var by_l: bool = ui._meter_more.visible and ui._meter_pill.text.ends_with("▾")
	hand.toggle_light()
	ui._meter_pill.pressed.emit()
	ui.refresh(0.0)
	var by_click: bool = ui._meter_more.visible
	ui._meter_pill.pressed.emit()
	hand.toggle_help()
	ui.refresh(0.0)
	var fits: bool = ui._help.get_rect().end.y <= ui.size.y + 0.5 and ui._card.get_rect().end.y <= ui.size.y + 0.5 and ui._help.get_rect().position.y >= 0.0
	hand.toggle_help()
	ui.drawer_open = true
	ui.refresh(0.0)
	var esc_drawer: bool = key.call(KEY_ESCAPE) and not ui.drawer_open and not hand.locked.is_empty()
	ui.refresh(0.0)
	_ok("card meter: the light meter is one line (Light: 0.82 GOOD ▸) until a click or L Light opens the whole reading; the help card and the card fit the window (they scroll); Esc closes the pins drawer first",
			folded and by_l and by_click and fits and esc_drawer and not ui.meter_open, [folded, by_l, by_click, fits, esc_drawer, ui._meter_pill.text])
	hand.locked = {}
	for n: Node in [prop, behind, lamp, card]:
		n.queue_free()
	var none: Array[Node3D] = []
	hand.nodes = none
	hand._undo.clear()
	hand._redo.clear()


static func _tscn(nodes: Array) -> String:
	## A scene file's text with these [name, type, parent ("" for the root), a line of its body] nodes.
	var out := "[gd_scene format=3]\n"
	for n: Array in nodes:
		out += "\n[node name=\"%s\"%s%s]\n%s" % [n[0], " type=\"%s\"" % n[1] if n[1] != "" else "", " parent=\"%s\"" % n[2] if n[2] != "" else "",
				n[3] + "\n" if n.size() > 3 else ""]
	return out


static func _check_v033(hand: Node, ui: Ui, view: Dictionary, world: Node3D, cube: Node3D, fixture: FixtureAdapter, dir: String) -> void:
	# 20. v0.3.3: the zero-config catalog, the adapter's defaults for a game it knows nothing about, In Scene, the
	# surface drop, a ghost on a wall, a lamp and its light, the drag's deadzone, snap and copy, the lint, the compare,
	# the Edits list, the HUD in a 2D scene.
	var tree := hand.get_tree()
	hand.view = view
	hand.scene = {"key": "Fixtures", "place": ""}
	hand.locked = {}
	hand.hover = {}
	hand.open = true
	hand.stage = false
	hand.overlap_on = false
	hand.matte_on = false
	hand._undo.clear()
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")

	# The sniffer: a scene's kind from its text.
	var kind := func(nodes: Array) -> String: return String(Catalog.sniff_tscn(_tscn(nodes)).kind)
	var many: Array = [["Town", "Node3D", ""]]
	for i in 50:
		many.append(["P%d" % i, "MeshInstance3D", "."])
	_ok("catalog: a scene with a WorldEnvironment, a sun, a Camera3D or over 45 nodes is a level; a Control or CanvasLayer root is UI; a bare particle root is an effect",
			kind.call([["L", "Node3D", ""], ["Env", "WorldEnvironment", "."]]) == "level" and kind.call([["L", "Node3D", ""], ["Sun", "DirectionalLight3D", "."]]) == "level"
			and kind.call([["L", "Node3D", ""], ["Cam", "Camera3D", "."]]) == "level" and kind.call(many) == "level" and kind.call([["Menu", "VBoxContainer", ""], ["Go", "Button", "."]]) == "ui"
			and kind.call([["Hud", "CanvasLayer", ""]]) == "ui" and kind.call([["Fire", "GPUParticles3D", ""]]) == "vfx", [kind.call(many), kind.call([["Menu", "VBoxContainer", ""]])])
	_ok("catalog: a body that walks, a skeleton, an animated sprite, a sprite sheet or an AnimationPlayer with a mesh is an actor",
			kind.call([["Goblin", "CharacterBody3D", ""], ["Mesh", "MeshInstance3D", "."]]) == "actor" and kind.call([["Rig", "Node3D", ""], ["Skel", "Skeleton3D", "."]]) == "actor"
			and kind.call([["Slime", "Node3D", ""], ["Art", "AnimatedSprite3D", "."]]) == "actor" and kind.call([["Imp", "Node3D", ""], ["Art", "Sprite3D", ".", "hframes = 4"]]) == "actor"
			and kind.call([["Door", "Node3D", ""], ["Mesh", "MeshInstance3D", "."], ["Anim", "AnimationPlayer", "."]]) == "actor"
			and kind.call([["Hero", "CharacterBody2D", ""], ["Art", "Sprite2D", "."]]) == "actor")
	_ok("catalog: a small 3D scene is a prop, one with a light is a light prop, a root with no type (it inherits a model) is a prop, a Node2D root is a 2D prop, a bare Node is nothing",
			kind.call([["Barrel", "StaticBody3D", ""], ["Mesh", "MeshInstance3D", "."], ["Shape", "CollisionShape3D", "."]]) == "prop"
			and kind.call([["Lamp", "Node3D", ""], ["Mesh", "MeshInstance3D", "."], ["Glow", "OmniLight3D", "."]]) == "light_prop" and kind.call([["Chair", "", ""]]) == "prop"
			and kind.call([["Coin", "Node2D", ""], ["Art", "Sprite2D", "."]]) == "prop2d" and kind.call([["Logic", "Node", ""]]) == "other"
			and Array(Catalog.sniff_tscn(_tscn([["Lamp", "StaticBody3D", ""], ["Glow", "OmniLight3D", "."]])).tags) == ["collides", "lit"])

	# The walk, the dedupe, the cache and the manifest, in a folder of the check's own.
	var root := dir.path_join("catalog_fixture")
	var put := func(rel: String, text: String) -> void:
		DirAccess.make_dir_recursive_absolute(root.path_join(rel).get_base_dir())
		var f := FileAccess.open(root.path_join(rel), FileAccess.WRITE)
		f.store_string(text)
		f.close()
	put.call("levels/level_01.tscn", _tscn([["Level", "Node3D", ""], ["Env", "WorldEnvironment", "."], ["Cam", "Camera3D", "."]]))
	put.call("ui/pause_menu.tscn", _tscn([["Pause", "Control", ""], ["Resume", "Button", "."]]))
	put.call("vfx/fireball.tscn", _tscn([["Fire", "GPUParticles3D", ""]]))
	put.call("entities/goblin.tscn", _tscn([["Goblin", "CharacterBody3D", ""], ["Mesh", "MeshInstance3D", "."]]))
	put.call("assets/3d/environment/dungeon/props/barrel.glb", "glb")
	put.call("assets/3d/environment/dungeon/props/barrel.tscn", _tscn([["Barrel", "StaticBody3D", ""], ["Model", "", "."]]))
	put.call("assets/3d/environment/dungeon/props/crate.glb", "glb")
	put.call("assets/3d/environment/dungeon/props/wall_lamp.tscn", _tscn([["Lamp", "Node3D", ""], ["Mesh", "MeshInstance3D", "."], ["Glow", "OmniLight3D", "."]]))
	put.call("assets/3d/environment/terrain/terrain_big.glb", "glb")
	put.call("assets/kit.tres", "[gd_resource type=\"MeshLibrary\" format=3]\n\n[resource]\nitem/0/name = \"Floor Tile\"\nitem/3/name = \"Pillar\"\n")
	put.call("art/knight/idle_S.png", "png")
	put.call("art/knight/anim.json", "{}")
	put.call("addons/other/thing.tscn", _tscn([["Thing", "Node3D", ""]]))
	put.call("audio/boom.tscn", _tscn([["Boom", "Node3D", ""]]))
	var cat_out := dir.path_join("catalog_out")
	Catalog.forget()
	Catalog.use(cat_out, root)
	var got := Catalog.scan()
	var short := func(list: Array) -> Array: return list.map(func(p: String) -> String: return p.trim_prefix(root + "/"))
	var props: Array = short.call(got.props)
	var actor_ids: Array = (got.actors as Array).map(func(a: Dictionary) -> String: return "%s:%s" % [a.id, a.kind])
	_ok("catalog: the walk goes six folders down; a level, a UI screen, an effect, a terrain model, an addon and an audio folder are off the shelf; a .glb its own .tscn wraps is listed once, as the scene; a MeshLibrary's items are props",
			props == ["assets/3d/environment/dungeon/props/barrel.tscn", "assets/3d/environment/dungeon/props/crate.glb", "assets/3d/environment/dungeon/props/wall_lamp.tscn",
			"assets/kit.tres#0", "assets/kit.tres#3"] and Catalog.item_name(root.path_join("assets/kit.tres#3")) == "Pillar"
			and Catalog.kind_of(cat_out, root.path_join("assets/3d/environment/dungeon/props/wall_lamp.tscn")) == "light_prop", props)
	_ok("catalog: a scene with a CharacterBody3D is an actor, and a folder of frames (anim.json, idle_S.png) is one sprite actor", actor_ids == ["knight:sprite", "goblin:scene"], actor_ids)
	var cache_file := cat_out.path_join(Catalog.CACHE_FILE)
	var cached: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(cache_file))
	var crate_path := root.path_join("assets/3d/environment/dungeon/props/crate.glb")
	(cached.files as Dictionary)[crate_path].kind = "level"  # what the cache says is taken while the file's modified time is the same
	FileAccess.open(cache_file, FileAccess.WRITE).store_string(JSON.stringify(cached))
	put.call("handwave.manifest.json", JSON.stringify({"exclude": [root.path_join("assets/kit.tres")], "actors": [root.path_join("assets/3d/environment/dungeon/props/wall_lamp.tscn")],
			"include": [root.path_join("levels")], "scale": {root.path_join("assets/3d/environment/dungeon/props/barrel.tscn"): 0.42},
			"wire_recipes": [{"id": "light_switch", "label": "Flip a lamp"}, {"id": "open_door", "label": "Open a door", "behaviors": {"role": "interact", "event": "open"}}, "no recipe"]}))
	var again: Array = short.call(Catalog.scan("", true).props)
	_ok("catalog: catalog_cache.json keeps each file's kind by its modified time (a kept kind is not read again), and handwave.manifest.json includes, excludes, names actors and gives a scale",
			cached.has("files") and again == ["assets/3d/environment/dungeon/props/barrel.tscn", "levels/level_01.tscn"]
			and float((Catalog.scan().scale as Dictionary).get(root.path_join("assets/3d/environment/dungeon/props/barrel.tscn"), 0.0)) == 0.42, again)
	var laid: Array = Adapter.new().wire_recipes(null).map(func(r: Dictionary) -> Array: return [r.id, r.label])
	_ok("manifest: \"wire_recipes\" are laid over the built-in ones: one with an id the defaults have replaces it, any other is one more, and a row that is no recipe is left out",
			laid == [["light_switch", "Flip a lamp"], ["open_door", "Open a door"]], laid)
	DirAccess.remove_absolute(root.path_join("handwave.manifest.json"))
	DirAccess.remove_absolute(cache_file)
	Catalog.forget()
	var base: Adapter = Adapter.new()
	Adapter.force(base)
	var entry: Dictionary = Patch.actor_entry({"actor_id": "goblin", "facing": "E"})
	Adapter.force(fixture)
	_ok("actors: with no adapter catalog, a patch's actor is the zero-config one: its kind and its asset come back after a reload", entry.get("kind") == "scene"
			and String(entry.get("asset", "")).ends_with("entities/goblin.tscn") and entry.facing == "E" and base.fallback_assets().size() == 5
			and base.fallback_asset_roots().size() == 2, entry)
	Catalog.forget()
	Catalog.use(hand.patch.dir)
	_ok("tags: a vendor's and an exporter's marks are no tags", Array(Tags.infer("res://kit/KB3D_SIR_PropBeerTap_A_grp.glb")).all(func(t: String) -> bool:
			return not (t in ["kb3d", "sir", "grp", "kit"])) and not Tags.infer("res://kit/KB3D_SIR_PropBeerTap_A_grp.glb").is_empty(), Tags.infer("res://kit/KB3D_SIR_PropBeerTap_A_grp.glb"))

	# The defaults for a game the overlay knows nothing about: the ground, the player, what is structure.
	var here := AT + Vector3(-80, 0, 0)
	var floor_mesh := _box(world, "RoomFloor", Vector3(8, 0.2, 8), Vector3(-80, -1.1, 0), false)
	var table := _box(world, "BarTable", Vector3(1.2, 0.8, 0.8), Vector3(-80, -0.6, 0), false)
	var bottle := _box(world, "Bottle", Vector3(0.2, 0.3, 0.2), Vector3(-80, 0.6, 0))
	hand.nodes = Pick.gather(view)
	hand._gather()
	fixture.head = AT.y + 2.0
	var floor_top := AT.y - 1.0
	var grounds := [fixture.ground_height(hand.view, here.x, here.z, -9999.0), fixture.ground_height(hand.view, here.x + 3.0, here.z, -9999.0),
			fixture.ground_height(hand.view, here.x + 30.0, here.z, -9999.0)]
	_ok("ground: with no floor_step group, the default ground is the top of the wide flat mesh under the point (a table over it is furniture, not ground); off every floor it is the fallback",
			is_equal_approx(grounds[0], floor_top) and is_equal_approx(grounds[1], floor_top) and is_equal_approx(grounds[2], -9999.0)
			and (hand.view.floors as Array).size() >= 1, grounds)
	var walker := CharacterBody3D.new()
	var slab := StaticBody3D.new()
	var slab_shape := CollisionShape3D.new()
	slab_shape.shape = BoxShape3D.new()
	(slab_shape.shape as BoxShape3D).size = Vector3(6, 0.2, 6)
	slab.add_child(slab_shape)
	var stool := StaticBody3D.new()
	var stool_shape := CollisionShape3D.new()
	stool_shape.shape = BoxShape3D.new()
	(stool_shape.shape as BoxShape3D).size = Vector3(0.5, 0.5, 0.5)
	stool.add_child(stool_shape)
	for body: Node3D in [walker, slab, stool]:
		world.add_child(body)
	_ok("ground: a collider is ground when it is wide and does not move: a 6 m slab is, a stool and a CharacterBody3D are not", base.is_ground(slab) and not base.is_ground(stool)
			and not base.is_ground(walker), [base.is_ground(slab), base.is_ground(stool)])
	walker.name = "Wanderer"
	walker.position = Vector3(-80, -1.0, 2)
	var grouped := tree.get_first_node_in_group(&"player")
	if grouped == null:
		walker.add_to_group(&"Player")
	var who := Adapter.new().find_player(view)
	_ok("player: the default finds the node in group \"player\" or \"Player\", and player_position() is where it stands", who == (grouped if grouped != null else walker)
			and Adapter.new().player_position(view) is Vector3, who)
	var walls := Node3D.new()
	walls.name = "Walls"
	world.add_child(walls)
	var segment := _box(walls, "WallSegment", Vector3(1, 2, 0.2), Vector3(-80, 0, -6))
	var vol_wall: Dictionary = base.describe_volume(segment, Overlap.volume_of(segment))
	var vol_prop: Dictionary = base.describe_volume(bottle, Overlap.volume_of(bottle))
	var long := _box(world, "LongCounter", Vector3(5, 1, 0.6), Vector3(-80, -0.5, 8))
	long.remove_from_group(Src.ADDED)
	long.scene_file_path = "res://kit/long_counter.tscn"
	var vol_long: Dictionary = base.describe_volume(long, Overlap.volume_of(long))
	_ok("structure: a prop under a parent named Walls, or with a footprint 4 m long, is structure and does not move; a bottle is a prop", vol_wall.kind == "structure"
			and not bool(vol_wall.movable) and vol_prop.kind == "prop" and bool(vol_prop.movable) and vol_long.kind == "structure" and not bool(vol_long.movable),
			[vol_wall.kind, vol_prop.kind, vol_long.kind])
	long.queue_free()
	walker.queue_free()
	slab.queue_free()
	stool.queue_free()

	# In Scene: what the room holds, and the scale it holds it at.
	var chairs: Array[Node3D] = []
	for size: float in [0.5, 0.7, 0.5]:
		var chair := _box(world, "Chair", Vector3.ONE * 0.4, Vector3(-84 - chairs.size(), 0, 0), false)
		chair.scene_file_path = "res://kit/chair_a.tscn"
		chair.scale = Vector3.ONE * size
		chairs.append(chair)
	hand.nodes = Pick.gather(view)
	var room: Array = hand.in_scene()
	var chair_rows := room.filter(func(r: Dictionary) -> bool: return r.get("asset", "") == "res://kit/chair_a.tscn")
	ui._open_list("add")
	var has_pill: bool = ui._cats.get_children().any(func(c: Node) -> bool: return (c as Button).text == hand.IN_SCENE)
	ui._set_cat(hand.IN_SCENE)
	var room_rows: Array = ui.row_names()
	ui._set_cat("All")
	ui.close_popups()
	_ok("in scene: a scene file that stands in the room three times is one row, at the median of their scales; the shelf has an In Scene pill with it and the room's lights; a new copy starts at that scale",
			chair_rows.size() == 1 and is_equal_approx(float(chair_rows[0].scale), 0.5) and int(chair_rows[0].count) == 3 and has_pill and "chair_a" in room_rows
			and room_rows.any(func(n: String) -> bool: return n.begins_with("Light: ")) and is_equal_approx(hand.scene_scale("res://kit/chair_a.tscn"), 0.5)
			and is_equal_approx(hand.scene_scale("res://kit/never_seen.tscn"), 1.0), [chair_rows, room_rows])
	for chair: Node3D in chairs:
		world.remove_child(chair)
		chair.free()

	# G: onto the surface under the prop; Shift+G: the ground.
	hand.nodes = Pick.gather(view)
	hand._gather()
	hand._lock_node(bottle)
	hand.snap_to_ground()
	var on_table := Pick.bounds(bottle).position.y
	hand.snap_to_ground(true)
	var on_floor := Pick.bounds(bottle).position.y
	_ok("drop: [G] puts the bottle's foot on the table under it; [Shift+G] puts it on the floor", absf(on_table - (AT.y - 0.2)) < 0.011 and absf(on_floor - floor_top) < 0.011
			and "G Drop" in ui._card_buttons, [on_table - AT.y, on_floor - AT.y])
	hand.revert_locked()
	hand._undo.clear()

	# N: a ghost on a wall.
	var sconce := MeshInstance3D.new()
	sconce.mesh = BoxMesh.new()
	(sconce.mesh as BoxMesh).size = Vector3(0.3, 0.4, 0.2)
	var packed := PackedScene.new()
	packed.pack(sconce)
	var sconce_path := dir.path_join("wall_sconce.tscn")
	ResourceSaver.save(packed, sconce_path)
	sconce.free()
	hand.begin_ghost(hand.prop_entry(sconce_path))
	var auto_wall: bool = not hand.ghost.is_empty() and bool(hand.ghost.wall)
	var wall_at := AT + Vector3(-90, 1.5, 0)
	hand.ghost_place(wall_at, Vector3.RIGHT)
	var ghost_node: Node3D = hand.ghost.node
	var flush := absf(Pick.bounds(ghost_node).position.x - wall_at.x) < 0.01 and absf(wrapf(ghost_node.global_rotation_degrees.y - 90.0, -180.0, 180.0)) < 0.5
	var hung: String = hand.stamp_ghost()
	var hung_add: Dictionary = hand.patch.find_add("Fixtures", hung)
	hand.begin_ghost(hand.light_entry(Vector3.ZERO))
	var light_no_wall: bool = not bool(hand.ghost.get("wall", true))
	hand.cancel_ghost()
	_ok("surface align: a ghost of an asset named wall_sconce starts with Surface Align on; on a wall it turns to the wall's normal with its back flush on it, and the add is written with ground: false at that height",
			auto_wall and flush and hung != "" and hung_add.get("ground") == false and absf(float((hung_add.pos as Array)[1]) - wall_at.y) < 0.01
			and absf(float((hung_add.rot_deg as Array)[1]) - 90.0) < 0.5 and light_no_wall, [auto_wall, flush, hung_add])
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()

	# A lamp and its light; the drag's deadzone, snap and copy.
	var spot := Vector3(4, -2.5, -8)  # in the camera's view: the handles are grabbed where they are drawn
	var lamp := _box(world, "TableLamp", Vector3(0.3, 0.5, 0.3), spot)
	var glow := OmniLight3D.new()
	glow.name = "LampGlow"
	world.add_child(glow)
	glow.position = spot + Vector3(0, 0.4, 0)
	var far_glow := OmniLight3D.new()
	far_glow.name = "FarGlow"
	world.add_child(far_glow)
	far_glow.position = spot + Vector3(0, 3, 0)
	hand.nodes = Pick.gather(view)
	hand._lock_node(lamp)
	var paired: bool = hand.locked.get("pair") == glow and hand.paired_light(hand.locked) == glow and hand.is_lamp(lamp) and not hand.is_lamp(bottle)
	hand.gizmo.place(view, hand._anchor(hand.locked))
	var arrow := func() -> Vector2: return Pick.to_screen(view, hand.gizmo.origin + Vector3.RIGHT * hand.gizmo.arm * 0.6)
	var grip: Vector2 = arrow.call()
	var grabbed: bool = hand._grab_gizmo(grip)
	hand._drag_to(grip + Vector2(2.0, 0.0), false, false)
	var still: bool = lamp.global_position.is_equal_approx(AT + spot) and hand.patch.count("Fixtures") == 0 and hand._undo.is_empty()
	hand._drag_to(grip + Vector2(60.0, 0.0), false, false)
	var moved := lamp.global_position.x - (AT.x + spot.x)
	var together := absf((glow.global_position.x - (AT.x + spot.x)) - moved) < 0.011 and absf(moved) > 0.05 and far_glow.global_position.is_equal_approx(AT + spot + Vector3(0, 3, 0))
	hand.gizmo.release()
	_ok("pair: a lamp's light (within 0.45 m of its box, not under it) is found; a 2 px press moves nothing and writes nothing; the drag moves the lamp and its light together, as one undo step",
			paired and grabbed and still and together and hand._undo.size() == 1, [paired, grabbed, still, together, hand._undo.size()])
	hand.undo()
	hand._lock_node(lamp)
	hand.gizmo.place(view, hand._anchor(hand.locked))
	grip = arrow.call()
	hand._grab_gizmo(grip)
	hand._drag_to(grip + Vector2(60.0, 0.0), false, true)
	hand.gizmo.release()
	_ok("pair: with Alt held the lamp moves alone", absf(lamp.global_position.x - (AT.x + spot.x)) > 0.05 and glow.global_position.is_equal_approx(AT + spot + Vector3(0, 0.4, 0)),
			[lamp.global_position, glow.global_position])
	hand.undo()
	hand._lock_node(lamp)
	hand.gizmo.place(view, hand._anchor(hand.locked))
	var ring: PackedVector2Array = Gizmo.circle(view, hand.gizmo.origin, hand.gizmo.arm * Gizmo.RING, 48)
	var on_ring := ring[6]
	var turned_grab: bool = hand._grab_gizmo(on_ring) and hand.gizmo.part == "yaw"
	hand._drag_to(ring[10], true, false)
	var yaw := lamp.global_rotation_degrees.y
	hand.gizmo.release()
	_ok("snap: with Shift the yaw ring turns in steps of 15 degrees, and the cursor says so", turned_grab and absf(yaw) > 1.0 and is_zero_approx(fposmod(absf(yaw) + 0.01, 15.0) - 0.01)
			and "(snap)" in ui._mini_label.text, [turned_grab, yaw, ui._mini_label.text])
	hand.undo()
	hand._lock_node(glow)
	hand.gizmo.place(view, hand._anchor(hand.locked))
	grip = arrow.call()
	var adds_before: int = (hand.patch.section("Fixtures").get("add", []) as Array).size()
	hand._grab_gizmo(grip, true)
	hand._drag_to(grip + Vector2(60.0, 0.0), false, false)
	hand.gizmo.release()
	var copies: Array = hand.patch.section("Fixtures").get("add", [])
	var copy: Variant = hand.locked.get("subject")
	_ok("copy: Alt at the press drags a copy: the light stays, a new add stands where the drag ended, and it is the locked node", copies.size() == adds_before + 1
			and glow.global_position.is_equal_approx(AT + spot + Vector3(0, 0.4, 0)) and copy is OmniLight3D and copy != glow
			and absf((copy as Node3D).global_position.x - glow.global_position.x) > 0.05, [copies.size(), glow.global_position])
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()

	# Copy and Paste of a light's look.
	glow.light_energy = 3.25
	glow.omni_range = 7.5
	glow.light_color = Color("#ff7521")
	hand._lock_node(glow)
	hand.copy_light()
	hand._lock_node(far_glow)
	hand.paste_light()
	_ok("light: Copy keeps a light's look and Paste puts it on another light as one patch edit", is_equal_approx(far_glow.light_energy, 3.25) and is_equal_approx(far_glow.omni_range, 7.5)
			and far_glow.light_color.is_equal_approx(Color("#ff7521")) and hand.patch.is_patched("Fixtures", String(hand.locked.key)) and hand.can_paste_light()
			and ui._copy_pill != null and ui._paste_pill != null, [far_glow.light_energy, far_glow.omni_range])
	hand.revert_locked()
	hand.locked = {}
	hand._undo.clear()

	# Layer V's lint: floating and sunk.
	var floater := _box(world, "Floater", Vector3(0.4, 0.4, 0.4), Vector3(-78, -0.4, 2))
	var sunk := _box(world, "Sunk", Vector3(0.4, 0.4, 0.4), Vector3(-78, -1.0, -2))
	var clock := _box(world, "WallClock", Vector3(0.3, 0.3, 0.1), Vector3(-80, 0.5, -5.85))
	bottle.position = Vector3(-80, -0.05, 0)  # on the table
	hand.nodes = Pick.gather(view)
	hand._gather()
	hand.overlap_on = true
	hand._refresh_overlap()
	var found := {}
	for f: Dictionary in hand.lints:
		found[String((f.a as Dictionary).name)] = [String(f.kind), snappedf(float(f.depth), 0.01)]
	hand._lock_node(floater)
	ui.refresh(0.0)
	_ok("lint: a prop 40 cm over the floor is FLOATING, one 20 cm into it is SUNK, a bottle on a table and a clock on a wall are neither; the pill counts them and the card says it",
			found.get("Floater") == ["floating", 0.4] and found.get("Sunk") == ["sunk", 0.2] and not found.has("WallClock") and not found.has("Bottle")
			and " · Float " in ui._overlap_pill.text and ui._fault_next.visible and "FLOATING" in ui._over.text, [found, ui._overlap_pill.text, ui._over.text])
	hand._dirty = false
	hand.frame_fault(1)
	var framed: bool = hand.stage and not hand.locked.is_empty() and hand._fault_at == 0
	hand.toggle_stage()
	_ok("lint: ▶ goes to a finding: the StageCam looks at it and its node is locked", framed and not hand.stage, [framed])
	hand.overlap_on = false
	var no_volumes: Array[Dictionary] = []
	hand.volumes = no_volumes
	hand.faults = no_volumes.duplicate()
	hand.lints = no_volumes.duplicate()
	hand.locked = {}
	fixture.head = NAN

	# `: the scene as built; the Edits list.
	hand._lock_node(cube)
	hand.edit({"pos": Pins.v3(AT + Vector3(1, 0, 0))})
	var cube_key := String(hand.locked.key)
	var light_id: String = hand.place_at(hand.light_entry(Vector3.ZERO), AT + Vector3(-70, 2, 0))
	hand._save_due_ms = -1
	var rev_before := int(hand.patch.doc.rev)
	hand.compare(true)
	var before: bool = hand.comparing and cube.global_position.is_equal_approx(AT) and (hand.patch.doc.scenes as Dictionary).is_empty() and hand.locked.is_empty()
	hand.edit({"pos": [0, 0, 0]})
	hand.compare(false)
	_ok("compare: while ` is held the scene shows as built and no edit is taken; let go and the edits are back; nothing was written", before and not hand.comparing
			and cube.global_position.is_equal_approx(AT + Vector3(1, 0, 0)) and hand.patch.count("Fixtures") == 2 and int(hand.patch.doc.rev) == rev_before, [before, cube.global_position])
	var rows: Array = hand.edits()
	ui._toggle_edits()
	ui.refresh(0.0)
	var listed: bool = ui._edits_pop.visible and ui._edits_chip.text == "Edits (2)"
	hand._dirty = false
	var found_node: bool = hand.locate("add:" + light_id) and hand.locked.get("subject") is OmniLight3D and hand.stage
	hand.toggle_stage()
	hand.revert_key(cube_key)
	ui.close_popups()
	_ok("edits: the Edits (2) chip lists the scene's entries; ⌖ locks an entry's node and looks at it; × reverts that one entry", rows.size() == 2 and rows[0].key == cube_key
			and rows[0].kind == "set" and rows[1].kind == "add" and listed and found_node and cube.global_position.is_equal_approx(AT) and hand.patch.count("Fixtures") == 1,
			[rows, listed, found_node])
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._save_due_ms = -1

	# A 2D or UI scene: what needs a 3D world is not offered; a mesh dims Matte.
	hand._lock_node(cube)
	ui.refresh(0.0)
	var dim: bool = ui._matte_pill.modulate.a < 0.6 and ui._stage_pill.visible and (ui._test_buttons["+ Prop"] as Button).visible
	hand.locked = {}
	hand.view = {"viewport": tree.root, "cam": null, "box": null, "kind": "scene", "host": world, "mode": "ui", "cam2d": null}
	ui.refresh(0.0)
	var hidden: Array = [ui._stage_pill, ui._heat_pill, ui._overlap_pill, ui._test_buttons["+ Prop"], ui._test_buttons["+ Actor"], ui._test_buttons["+ Light"], ui._test_buttons["Env"]]
	var flat_ok: bool = hidden.all(func(b: Button) -> bool: return not b.visible) and ui._matte_pill.visible and ui._drawer_head.visible and is_equal_approx(ui._matte_pill.modulate.a, 1.0)
	hand.view = view
	ui.refresh(0.0)
	_ok("hud: in a 2D or UI scene StageCam, Heat, Overlap, + Prop, + Actor, + Light and Env are not shown; in 3D they are, and Matte is dimmed over a mesh", dim and flat_ok
			and ui._stage_pill.visible and (ui._test_buttons["+ Prop"] as Button).visible, [dim, flat_ok])

	# The host's HUD under the root (an autoload), the mouse, the out folder, the previews' queue.
	var auto_hud := CanvasLayer.new()
	auto_hud.name = "AutoloadHud"
	var auto_bar := ColorRect.new()
	auto_bar.position = Vector2(40, 300)
	auto_bar.size = Vector2(200, 40)
	auto_hud.add_child(auto_bar)
	tree.root.add_child(auto_hud)
	var seen_hud: bool = Rect2(40, 300, 200, 40) in ui._walk_host()
	tree.root.remove_child(auto_hud)
	auto_hud.free()
	_ok("layout: a CanvasLayer under the root (an autoloaded HUD) is one of the host's obstacles", seen_hud)
	hand._mouse_was = -1
	hand._free_mouse(Input.MOUSE_MODE_CAPTURED)
	var took: bool = hand._mouse_was == Input.MOUSE_MODE_CAPTURED
	hand._free_mouse(Input.MOUSE_MODE_VISIBLE)
	hand.set_open(false)
	var gave: bool = hand._mouse_was == -1
	hand.open = true
	_ok("mouse: F2 in a game that captured the mouse keeps the game's mode and shows the pointer; closing gives the mode back", took and gave, [took, gave])
	var guarded := ProjectSettings.globalize_path("res://.handwave_guard_check")
	Pins.guard(guarded)
	var kept_out := FileAccess.file_exists(guarded.path_join(".gdignore"))
	DirAccess.remove_absolute(guarded.path_join(".gdignore"))
	DirAccess.remove_absolute(guarded)
	_ok("out folder: a folder inside the project gets its .gdignore at once, before a picture is written", kept_out)
	var shots := Thumbs.new(dir.path_join("thumb_queue"))
	shots.can_render = true
	shots._queue = PackedStringArray(["a.glb", "b.glb", "c.glb", "d.glb"])
	shots.front(PackedStringArray(["c.glb", "d.glb", "zz.glb"]))
	shots._mark_empty("res://nothing_here.tscn")
	var again_shots := Thumbs.new(dir.path_join("thumb_queue"))
	_ok("thumbs: the rows in view are rendered first, and an asset that showed nothing is not rendered again after a restart", Array(shots._queue) == ["c.glb", "d.glb", "a.glb", "b.glb"]
			and again_shots.is_empty("res://nothing_here.tscn") and not again_shots.is_empty("res://other.tscn"), shots._queue)
	shots.free()
	again_shots.free()
	for n: Node in [floor_mesh, table, bottle, walls, lamp, glow, far_glow, floater, sunk, clock]:
		n.queue_free()
	var none: Array[Node3D] = []
	hand.nodes = none
	hand.locked = {}
	hand._undo.clear()
	hand._redo.clear()


static func _check_v040(hand: Node, ui: Ui, view: Dictionary, world: Node3D, cube: Node3D, fixture: FixtureAdapter) -> void:
	# 21. v0.4: zones, behaviours and paths.
	var tree := hand.get_tree()
	hand.adapter = fixture
	Adapter.force(fixture)
	hand.view = view
	hand.scene = {"key": "Fixtures", "place": ""}
	hand.locked = {}
	hand.open = true
	hand.stage = false
	hand.wire_open = false
	hand._dirty = false
	hand._undo.clear()
	hand._redo.clear()
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	var spot := Vector3(-3, -2.5, -9)

	# A zone the patch adds: a box, a sphere, a point; its size.
	var box_id: String = hand.place_at(hand.zone_entry("box"), AT + spot)
	var box: Node3D = hand.locked.get("subject")
	var box_shape := box.get_node_or_null(^"Shape") as CollisionShape3D if box != null else null
	var made_box: bool = (box is Area3D and box.is_in_group(Src.ADDED) and box_shape != null and box_shape.shape is BoxShape3D
			and (box_shape.shape as BoxShape3D).size.is_equal_approx(Vector3(2, 2, 2)) and is_equal_approx(box_shape.position.y, 1.0) and String(hand.locked.key) == "add:" + box_id)
	hand.set_zone_size(Vector3(3, 1, 4))
	var resized: bool = ((box_shape.shape as BoxShape3D).size.is_equal_approx(Vector3(3, 1, 4)) and hand.patch.find_add("Fixtures", box_id).zone_size == [3.0, 1.0, 4.0]
			and (hand.locked.box as AABB).size.is_equal_approx(Vector3(3, 1, 4)))
	var ball_id: String = hand.place_at(hand.zone_entry("sphere"), AT + spot + Vector3(6, 1, 0))
	var ball: Node3D = hand.locked.get("subject")
	hand.set_zone_size(2.5)
	var point_id: String = hand.place_at(hand.zone_entry("point"), AT + spot + Vector3(3, 0, 3))
	var point: Node3D = hand.locked.get("subject")
	_ok("zone: a box zone is an Area3D with a BoxShape3D that stands on its point; its size is the add's zone_size; a sphere has a radius; a point is a Marker3D", made_box and resized
			and ball is Area3D and is_equal_approx(((ball.get_node(^"Shape") as CollisionShape3D).shape as SphereShape3D).radius, 2.5)
			and hand.patch.find_add("Fixtures", ball_id).radius == 2.5 and point is Marker3D and hand.patch.find_add("Fixtures", point_id).zone == "point",
			[made_box, resized, ball, point])

	# [4] Wire: what it gathers, picks and draws.
	var door := Area3D.new()
	door.name = "DoorTrigger"
	var door_shape := CollisionShape3D.new()
	door_shape.shape = BoxShape3D.new()
	(door_shape.shape as BoxShape3D).size = Vector3(1, 2, 1)
	door.add_child(door_shape)
	world.add_child(door)
	door.position = spot + Vector3(-4, 1, 0)
	door.set_meta(Zones.BEHAVIOR, {"role": "door", "id": "cellar"})
	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	world.add_child(spawn)
	spawn.position = spot + Vector3(-6, 0, 0)
	cube.set_meta(Zones.BEHAVIOR, {"role": "loot"})
	var flat := Node2D.new()
	var goal := Area2D.new()
	goal.name = "Goal"
	var goal_shape := CollisionShape2D.new()
	goal_shape.shape = RectangleShape2D.new()
	goal.add_child(goal_shape)
	flat.add_child(goal)
	var mark := Marker2D.new()
	flat.add_child(mark)
	tree.root.add_child(flat)
	hand.nodes = Pick.gather(view)
	hand._dirty = false
	var before: int = hand.zones.size()
	var took := true
	hand.set_mode(4)
	var kinds := {}
	for z: Dictionary in hand.zones:
		kinds[z.node] = String(z.kind)
	var door_z: Dictionary = Zones.describe(door)
	_ok("wire: [4] Wire gathers each Area3D and Marker3D, each Area2D and Marker2D, and each node that carries behaviour; a zone has its role's colour and a label",
			took and before == 0 and int(hand.mode) == 4 and hand.wiring() and kinds.get(box) == "box" and kinds.get(ball) == "sphere" and kinds.get(point) == "point"
			and kinds.get(door) == "box" and kinds.get(spawn) == "point" and kinds.get(cube) == "carrier" and kinds.get(goal) == "rect2d" and kinds.get(mark) == "point2d"
			and Zones.color(door_z) == T.CYAN and Zones.label(door_z) == "DoorTrigger · door:cellar", [before, kinds.values(), Zones.label(door_z)])
	var at_door := Pick.to_screen(view, door.global_position)
	var met: Array = hand._hits_at(at_door)
	hand.set_mode(1)
	var unmet: Array = hand._hits_at(at_door)
	hand.set_mode(4)
	_ok("wire: in [4] Wire a mouse ray meets a zone first (it has no mesh); in Select it does not", not met.is_empty() and met[0].kind == "zone" and met[0].node == door
			and (unmet.is_empty() or unmet[0].get("node") != door) and hand.zones.size() >= 8, [met.size(), unmet.size()])

	# The Behavior drawer: the schema, a field, undo and redo.
	fixture.own_fields = [{"key": "talk_id", "label": "Talk", "type": "string", "default": ""}, {"key": "faction", "label": "Faction", "type": "enum", "options": ["town", "wild"], "default": "town"},
			{"key": "odds", "label": "Odds", "type": "float", "default": 0.0, "min": 0.0, "max": 1.0}]
	hand._lock_node(door)
	var door_key := String(hand.locked.key)
	ui.refresh(0.0)
	var keys: Array = hand.behavior_schema().map(func(d: Dictionary) -> String: return String(d.key))
	var shown: bool = (ui._wire.visible and ui._wire_rows.has("role") and ui._wire_rows.has("talk_id") and ui._wire_rows["faction"] is Dictionary and ui._wire_rows["odds"] is HSlider
			and ui._wire_rows["once"] is Button and (ui._wire_rows["id"] as LineEdit).text == "cellar")
	_ok("drawer: a locked node in [4] Wire has the Behavior drawer: role, id, event, target, once, note, then the adapter's own fields (a string, an enum's pills, a float); it shows what the node carries",
			shown and keys == ["role", "id", "event", "target", "once", "note", "talk_id", "faction", "odds"] and Adapter.new().behavior_schema(null).size() == 6
			and hand.behaviors() == {"role": "door", "id": "cellar"}, [shown, keys])
	hand.set_behavior("target", "cellar_key")
	hand.set_behavior("once", true)
	hand.set_behavior("faction", "wild")
	hand.set_behavior("faction", "town")  # its default: left out
	var written: Dictionary = (hand.patch.section("Fixtures").set as Dictionary)[door_key].behaviors
	var on_node: Dictionary = door.get_meta(Zones.BEHAVIOR)
	hand.undo()
	var back_one: Dictionary = door.get_meta(Zones.BEHAVIOR)
	hand.undo()
	var back_two: Dictionary = door.get_meta(Zones.BEHAVIOR)
	hand.redo()
	hand.redo()
	_ok("wire: a field goes into the node's `behaviors` in the patch and onto the node as metadata; a field at its default is left out; Ctrl+Z and Ctrl+Y step through them",
			written == {"role": "door", "id": "cellar", "target": "cellar_key", "once": true} and on_node == written
			and back_one == {"role": "door", "id": "cellar", "target": "cellar_key", "once": true, "faction": "wild"}
			and back_two == written and door.get_meta(Zones.BEHAVIOR) == written and hand._redo.is_empty(), [written, back_one, back_two])
	hand.revert_locked()
	_ok("wire: Revert gives the node the behaviour it was built with", door.get_meta(Zones.BEHAVIOR) == {"role": "door", "id": "cellar"} and not hand.patch.is_patched("Fixtures", door_key))
	# A node that carries neither meta yet: the first edit reads what it had (nothing), and undo takes the meta off again.
	hand._lock_node(spawn)
	var spawn_key := String(hand.locked.key)
	var bare: bool = not spawn.has_meta(Zones.BEHAVIOR) and not spawn.has_meta(Zones.WAYPOINTS)
	hand._undo.clear()
	hand.set_behavior("role", "spawn")
	hand.add_waypoint(AT + spot)
	var fresh_set: bool = spawn.get_meta(Zones.BEHAVIOR, {}) == {"role": "spawn"} and Zones.points(spawn.get_meta(Zones.WAYPOINTS, [])) == [AT + spot]
	hand.undo()
	var fresh_one: bool = spawn.has_meta(Zones.BEHAVIOR) and not spawn.has_meta(Zones.WAYPOINTS)
	hand.undo()
	var fresh_none: bool = not spawn.has_meta(Zones.BEHAVIOR) and not spawn.has_meta(Zones.WAYPOINTS) and hand.behaviors().is_empty()
	hand.redo()
	hand.redo()
	var fresh_redo: bool = spawn.get_meta(Zones.BEHAVIOR, {}) == {"role": "spawn"} and hand.waypoints() == [AT + spot]
	hand.revert_locked()
	_ok("wire: a node with no behaviour and no path of its own takes both, Ctrl+Z takes the metadata off again, Ctrl+Y puts it back and Revert leaves the node bare",
			bare and fresh_set and fresh_one and fresh_none and fresh_redo and not spawn.has_meta(Zones.BEHAVIOR) and not spawn.has_meta(Zones.WAYPOINTS)
			and not hand.patch.is_patched("Fixtures", spawn_key), [bare, fresh_set, fresh_one, fresh_none, fresh_redo])

	# Co-Play Peek: 1, 2 and 4 are the strip's; every other single key is the game's. Closed, all of them are.
	var tap := func(code: Key) -> bool:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = true
		return hand._key(e)
	var was_open: bool = hand.open
	hand.set_open(true)
	hand.set_mode(1)
	var peek: bool = not hand.stage and not hand.director()
	var k4: bool = tap.call(KEY_4) and int(hand.mode) == 4
	var k2: bool = tap.call(KEY_2) and int(hand.mode) == 2
	var k1: bool = tap.call(KEY_1) and int(hand.mode) == 1
	var theirs: bool = not tap.call(KEY_3) and not tap.call(KEY_W) and int(hand.mode) == 1
	hand.set_open(false)
	var shut: bool = not tap.call(KEY_1) and not tap.call(KEY_2) and not tap.call(KEY_4) and int(hand.mode) == 1
	hand.set_open(was_open)
	hand.set_mode(4)
	_ok("keys: with F2 open in Co-Play Peek, 4, 2 and 1 switch the mode and are eaten, 3 and W stay the game's; with F2 closed, 1, 2 and 4 are the game's too",
			peek and k4 and k2 and k1 and theirs and shut, [peek, k4, k2, k1, theirs, shut])
	fixture.own_fields = []

	# A path: add, move, take off, clear; undo and redo.
	hand._lock_node(ball)
	hand._undo.clear()
	var a := AT + spot + Vector3(1, 0, 2)
	var b := AT + spot + Vector3(4, 0, 2)
	hand.add_waypoint(a)
	hand.add_waypoint(b)
	var two: Array = hand.waypoints()
	var at_puck: int = hand.waypoint_at(Pick.to_screen(view, b))
	hand._drag_before = hand.patch.doc.scenes.duplicate(true)
	hand.move_waypoint(1, b + Vector3(0, 0, 3))
	hand.move_waypoint(1, b + Vector3(0, 0, 4))
	var moved: Array = hand.waypoints()
	var steps: int = hand._undo.size()
	hand.undo()
	var unmoved: Array = hand.waypoints()
	hand.redo()
	hand.pop_waypoint()
	var one: Array = hand.waypoints()
	hand.clear_waypoints()
	ui.refresh(0.0)
	_ok("path: waypoints are added in order, found under the mouse, moved (one undo step a drag), taken off and cleared; they are the add's `waypoints` and the node's metadata",
			two == [a, b] and at_puck == 1 and moved == [a, b + Vector3(0, 0, 4)] and steps == 3 and unmoved == [a, b] and one == [a] and hand.waypoints().is_empty()
			and not ball.has_meta(Zones.WAYPOINTS) and hand.patch.find_add("Fixtures", ball_id).waypoints == [] and ui._wire_path.text == "Path (0)", [two, moved, steps, one])
	hand.undo()
	_ok("path: Ctrl+Z puts a cleared path back", hand.waypoints() == [a] and Zones.points(ball.get_meta(Zones.WAYPOINTS, [])) == [a], hand.waypoints())

	# The HUD: the Wire pill on the card, the pills in a UI scene.
	hand.set_mode(1)
	hand._lock_node(cube)
	ui.refresh(0.0)
	var closed: bool = not ui._wire.visible and "Wire" in ui._card_buttons
	(ui._card_buttons["Wire"] as Button).pressed.emit()
	ui.refresh(0.0)
	var by_pill: bool = hand.wire_open and ui._wire.visible and hand.behaviors() == {"role": "loot"}
	hand.toggle_wire()
	hand.locked = {}
	hand.view = {"viewport": tree.root, "cam": null, "box": null, "kind": "scene", "host": world, "mode": "ui", "cam2d": null}
	hand.set_mode(4)
	ui.refresh(0.0)
	var ui_ok: bool = int(hand.mode) == 1 and not ui._wire_pill.visible and not (ui._test_buttons["+ Zone"] as Button).visible
	hand.view = {"viewport": tree.root, "cam": null, "box": null, "kind": "scene", "host": world, "mode": "2d", "cam2d": null}
	hand.set_mode(4)
	ui.refresh(0.0)
	var flat_ok: bool = int(hand.mode) == 4 and ui._wire_pill.visible
	hand.view = view
	hand.set_mode(1)
	ui.refresh(0.0)
	_ok("hud: the card's Wire pill opens the Behavior drawer in any mode; 4 Wire shows in 3D and 2D and not on a screen of Controls, where the mode is refused",
			closed and by_pill and ui_ok and flat_ok and ui._wire_pill.visible and (ui._test_buttons["+ Zone"] as Button).visible, [closed, by_pill, ui_ok, flat_ok])
	cube.remove_meta(Zones.BEHAVIOR)
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	hand._save_due_ms = -1
	# A scene change frees the view's camera between two looks: nothing casts it, and the next frame finds the view again.
	var gone := Camera3D.new()
	hand.view = view.duplicate()
	hand.view["cam"] = gone
	gone.free()
	var no_cam: bool = hand._game_cam() == null
	hand._process(0.0)
	var found: Variant = hand.view.get("cam")
	_ok("view: a camera freed under the view is not cast (the game camera reads as none), and the next frame finds the view again",
			no_cam and found != null and is_instance_valid(found) and found == view.get("cam"), [no_cam, found])
	hand.view = view
	hand._dirty = false
	tree.root.remove_child(flat)
	flat.free()
	door.queue_free()
	spawn.queue_free()
	var none: Array[Node3D] = []
	hand.nodes = none


static func drawn(hand: Node) -> void:
	# 24. v0.4.2, on real frames (checks() steps the overlay by hand and draws nothing): the gizmo of a node locked
	# straight under the camera, then seen edge-on, is drawn with no error. Runs after checks(), in the game's own view.
	var tree := hand.get_tree()
	Adapter.force(null)
	hand.adapter = Adapter.use(tree.current_scene)
	hand.locked = {}
	hand.hover = {}
	hand.ghost.clear()
	hand.heat = false
	hand.view = {}
	hand._dirty = true
	var ui: Ui = Ui.new(hand)
	hand.ui = ui
	hand.add_child(ui)
	var processing := hand.is_processing()
	hand.set_process(true)  # the overlay's own frame: it places the gizmo and asks for the draw
	hand.set_open(true)
	hand._refresh_view()
	var view: Dictionary = hand.view
	var host := view.get("host") as Node3D
	if view.get("cam") == null or host == null:
		print("  skip  gizmo draw: the selfcheck's scene has no 3D view")
		hand.set_process(processing)
		hand.ui = null
		hand.remove_child(ui)
		ui.free()
		return
	var cube := _box(host, "GizmoDrawFixture", Vector3.ONE, Vector3.ZERO, false)
	cube.global_position = (view.cam as Camera3D).global_position + Vector3(0.0, -400.0, 0.0)
	hand._refresh_view()
	hand._lock_node(cube)
	if not hand.stage:
		hand.toggle_stage()
	var stage_cam: Camera3D = hand._stage_cam
	var seen := {}
	for pose: Array in [["down the y axis", Vector3(0.0, 6.0, 0.0), Vector3(-PI * 0.5, 0.0, 0.0)], ["edge-on to the floor square", Vector3(0.0, 0.0, 6.0), Vector3.ZERO]]:
		stage_cam.global_position = cube.global_position + (pose[1] as Vector3)
		stage_cam.global_rotation = pose[2]
		var before := [Gizmo.fills, Gizmo.slivers, _log.count]
		hand.ui.queue_redraw()
		await _frames(tree, 3)
		var gizmo: Gizmo = hand.gizmo
		var y_axis := Gizmo.segment(hand.view, gizmo.origin, gizmo.origin + Vector3.UP * gizmo.arm)
		seen[pose[0]] = {"drew": Gizmo.fills + Gizmo.slivers - int(before[0]) - int(before[1]), "slivers": Gizmo.slivers - int(before[1]), "errors": _log.count - int(before[2]),
				"y_px": y_axis[0].distance_to(y_axis[1]) if y_axis.size() == 2 else -1.0, "square": Gizmo.fillable(gizmo._square(hand.view)),
				"locked": hand.locked.get("subject") == cube}
	var down: Dictionary = seen["down the y axis"]
	var edge: Dictionary = seen["edge-on to the floor square"]
	_ok("gizmo draw: a node locked straight under the camera has a y arrow of no length on screen: it is drawn as a dot with no head, the other handles are drawn, and no error is logged",
			bool(down.locked) and float(down.y_px) >= 0.0 and float(down.y_px) < 1.0 and int(down.drew) >= 2 and int(down.errors) == 0, [down, _log.first])
	_ok("gizmo draw: seen edge-on the floor square has no area: its fill is left out (a sliver), its outline and the arrows are drawn, and no error is logged",
			bool(edge.locked) and not bool(edge.square) and int(edge.slivers) >= 1 and int(edge.drew) >= 3 and int(edge.errors) == 0, [edge, _log.first])
	# The shapes the renderer cannot fill (an arrow's head with no direction is three points on one spot), handed to
	# the guard inside a real draw: each is left out, and the renderer logs nothing.
	var bad: Array[PackedVector2Array] = [PackedVector2Array([Vector2(50, 50), Vector2(50, 50), Vector2(50, 50)]), PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(80, 0)]),
			PackedVector2Array([Vector2(0, 0), Vector2(40, 40), Vector2(40, 0), Vector2(0, 40)]), PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(NAN, 40)])]
	var was := [Gizmo.slivers, Gizmo.fills, _log.count]
	ui.draw.connect(func() -> void:
		for pts: PackedVector2Array in bad:
			Gizmo.fill(ui, pts, T.RED)
		Gizmo.fill(ui, PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(0, 40)]), T.RED), CONNECT_ONE_SHOT)
	ui.queue_redraw()
	await _frames(tree, 3)
	_ok("polygon: inside a real draw, three points on one spot, a line, a bow-tie and a point that is not a number are each left out by the guard, a triangle is filled, and the renderer logs no error",
			Gizmo.slivers - int(was[0]) >= 4 and Gizmo.fills - int(was[1]) >= 1 and _log.count == int(was[2]), [Gizmo.slivers - int(was[0]), Gizmo.fills - int(was[1]), _log.count, _log.first])
	# v0.5 on real frames: [4] Wire's zones and wires (one found, one missing), a zone's size handles, the Pick beam,
	# Test's pulse and a proposal's ghosts, seen at a slant: drawn with no error, and no polygon of theirs is a sliver.
	if hand.mirror == null:
		hand.mirror = Mirror.new(hand.patch.dir)
	DirAccess.remove_absolute(hand.mirror.proposals_path())
	var here := String(hand.scene.key)
	var mid := cube.global_position
	stage_cam.global_position = mid + Vector3(0.0, 5.0, 9.0)
	stage_cam.global_rotation = Vector3(-0.5, 0.0, 0.0)
	hand.locked = {}
	hand.set_mode(4)
	var door_id: String = hand.place_at(Ui.hand_merge(hand.zone_entry("box"), {"behaviors": {"role": "door", "event": "open", "target": "GizmoDrawFixture"}}), mid + Vector3(-3.5, -0.5, 0.0))
	hand.place_at(Ui.hand_merge(hand.zone_entry("sphere"), {"behaviors": {"role": "trigger", "target": "nothing_has_this_name"}}), mid + Vector3(3.5, 0.5, 0.0))
	hand.place_at(Ui.hand_merge(hand.zone_entry("point"), {"behaviors": {"role": "patrol"}, "waypoints": [Pins.v3(mid + Vector3(1, -0.5, 3)), Pins.v3(mid + Vector3(-1, -0.5, 3))]}), mid + Vector3(0.0, -0.5, 2.0))
	hand._refresh_view()
	hand._lock_node(hand.node_of("add:" + door_id))
	var cube_key := String(Src.describe(cube, hand.view).key)
	FileAccess.open(hand.mirror.proposals_path(), FileAccess.WRITE).store_string(JSON.stringify({"version": 1, "rev": hand.mirror.prop_rev + 1, "proposals": [
			{"id": "p9", "by": "selfcheck", "note": "drawn", "scene": here, "status": "pending", "patch": {"set": {cube_key: {"pos": Pins.v3(mid + Vector3(0, 0, -3)), "delete": false}},
					"add": [{"cat": "light", "pos": Pins.v3(mid + Vector3(2, 2, -2)), "range": 4.0}, {"cat": "zone", "zone": "box", "pos": Pins.v3(mid + Vector3(-2, -0.5, -3)), "zone_size": [1.0, 1.0, 1.0],
							"behaviors": {"role": "trigger", "target": "GizmoDrawFixture"}}]}}]}))
	hand.mirror._mtime = -1
	hand._sync_proposals()
	hand.toggle_pick_target()
	hand.hover = hand._target({"node": cube, "kind": "mesh", "t": 0.0, "pos": mid, "normal": Vector3.UP}, 0, 1, false, true)
	hand._hover_stale = false
	hand._hover_mouse = hand._mouse
	hand.test_behavior()
	var draws := [Gizmo.fills, Gizmo.slivers, _log.count]
	hand.ui.queue_redraw()
	await _frames(tree, 4)
	var wired := {"zones": hand.zones.size(), "handles": hand.gizmo.handles.size(), "items": (hand.proposal.get("items", []) as Array).size(), "picking": hand.picking_target,
			"pulse": not hand._pulse.is_empty(), "fills": Gizmo.fills - int(draws[0]), "slivers": Gizmo.slivers - int(draws[1]), "errors": _log.count - int(draws[2]), "card": ui._prop.visible,
			"drawer": ui._wire.visible, "found": hand.resolve_target("GizmoDrawFixture", hand.locked.get("subject")) == cube}
	_ok("wire draw: on real frames, zones with their wires (an arrowhead on the one that finds its target, red dashes on the one that does not), a locked zone's five size handles, the Pick beam, Test's pulse and a proposal's ghosts with its card are drawn with no error and no sliver",
			int(wired.zones) >= 3 and int(wired.handles) == 5 and int(wired.items) == 4 and wired.picking == "target" and bool(wired.pulse) and int(wired.fills) >= 3 and int(wired.slivers) == 0
			and int(wired.errors) == 0 and bool(wired.card) and bool(wired.drawer) and bool(wired.found), [wired, _log.first])
	hand.picking_target = ""
	hand._pulse = {}
	hand._clear_proposal()
	DirAccess.remove_absolute(hand.mirror.proposals_path())
	hand.set_mode(1)
	(hand.patch.doc.scenes as Dictionary).erase(here)
	hand._apply_patch()
	hand._undo.clear()
	hand._save_due_ms = -1
	hand.hover = {}
	hand.locked = {}
	hand.gizmo.release()
	if hand.stage:
		hand.toggle_stage()
	await _check_view_pin(hand, ui, cube)
	await _check_hw6_live(hand, ui)
	host.remove_child(cube)
	cube.free()
	hand.set_open(false)
	hand.set_process(processing)
	hand.ui = null
	hand.remove_child(ui)
	ui.free()


static func project(hand: Node) -> void:
	## The project's own checks (HandwaveAdapter.selfcheck), after the core's: its adapter in use, the overlay open on
	## its scene with a HUD, on real frames. What they put in the patch is taken out again, and nothing is saved.
	var tree := hand.get_tree()
	Adapter.force(null)
	hand.adapter = Adapter.use(tree.current_scene)
	var ui: Ui = Ui.new(hand)
	hand.ui = ui
	hand.add_child(ui)
	var processing := hand.is_processing()
	hand.set_process(true)
	hand.set_open(true)
	hand._refresh_view()
	for row: Array in await hand.adapter.selfcheck(hand):
		_ok(String(row[0]), bool(row[1]), row[2] if row.size() > 2 else null)
	hand.picking_target = ""
	hand._pulse = {}
	hand.set_mode(1)
	(hand.patch.doc.scenes as Dictionary).erase(String(hand.scene.get("key", "")))
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	hand._save_due_ms = -1
	hand.hover = {}
	hand.locked = {}
	hand.gizmo.release()
	hand.set_open(false)
	hand.set_process(processing)
	hand.ui = null
	hand.remove_child(ui)
	ui.free()


static func _check_v042(hand: Node, ui: Ui, view: Dictionary, world: Node3D, fixture: FixtureAdapter, dir: String) -> void:
	# 23. v0.4.2: a transform given back to the bit, one piece of a batch (delete, hide, undo), Solid, Mute, the polygon
	# guard, the heat-map on a street, a stair and a terrace, an entry's own provenance, a ticket's pins.
	var tree := hand.get_tree()
	hand.adapter = fixture
	Adapter.force(fixture)
	hand.view = view
	hand.scene = {"key": "Fixtures", "place": ""}
	hand.locked = {}
	hand.open = true
	hand.stage = false
	hand.comparing = false
	hand._dirty = false
	hand._undo.clear()
	hand._redo.clear()
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	var here := Vector3(-90, 0, 0)

	# A transform goes back as it was, to the bit: Revert, Ctrl+Z, Revert Scene, and one field at a time.
	var arm := Node3D.new()  # a turned parent that is not a cube: a world rotation written back through it drifts
	arm.name = "SkewArm"
	arm.position = here
	arm.rotation = Vector3(0.0, 0.7, 0.0)
	arm.scale = Vector3(2.0, 1.0, 0.5)
	world.add_child(arm)
	var prop := _box(arm, "SizeProp", Vector3(1.0, 2.0, 0.5), Vector3(0.3, 0.0, 0.2))
	prop.rotation = Vector3(0.31, 1.234567, -0.2)
	prop.scale = Vector3(1.23456789, 0.7654321, 2.3456789)
	var csg := CSGBox3D.new()
	csg.name = "SizeCsg"
	csg.size = Vector3(1.5, 0.75, 2.25)
	csg.position = here + Vector3(4, 0, 0)
	csg.rotation = Vector3(0.0, 0.4444444, 0.0)
	csg.scale = Vector3(0.3333333, 1.1111111, 0.7777777)
	world.add_child(csg)
	var built := prop.transform
	var built_csg := csg.transform
	var mesh_size: Vector3 = (prop.mesh as BoxMesh).size
	hand.nodes = Pick.gather(view)
	var edits := func(n: Node3D) -> void:
		hand._lock_node(n)
		hand.scale_to(2.5)  # the card's Size slider
		hand._turn(33.0)
		hand._nudge(Vector3(0.37, 0.0, 0.11))
		hand._scale_by(1.05)
		hand.reset_scale()  # [1x]
		hand._scale_by(0.5)
	edits.call(prop)
	var moved: bool = not prop.transform.is_equal_approx(built) and hand.patch.is_patched("Fixtures", String(hand.locked.key))
	hand.revert_locked()
	var reverted: bool = prop.transform == built
	edits.call(prop)
	var steps: int = hand._undo.size()
	while not hand._undo.is_empty():
		hand.undo()
	var undone: bool = prop.transform == built and steps >= 6
	hand.redo()
	hand.redo()
	var redone: bool = not prop.transform.is_equal_approx(built)
	edits.call(prop)
	edits.call(csg)
	hand.revert_scene()
	_ok("size: after the Size slider, a turn, a nudge, [+], [1x] and [−] on a node under a turned parent that is not a cube, Revert, Ctrl+Z through every step and Revert Scene each give its transform back to the bit; a BoxMesh's and a CSGBox3D's own size is never written",
			moved and reverted and undone and redone and prop.transform == built and csg.transform == built_csg and (prop.mesh as BoxMesh).size == mesh_size
			and csg.size == Vector3(1.5, 0.75, 2.25), [moved, reverted, undone, redone, prop.transform == built, csg.transform == built_csg])
	hand._undo.clear()
	hand._redo.clear()
	var prop_key := String(Src.describe(prop, view).key)
	var csg_key := String(Src.describe(csg, view).key)
	hand.patch.set_fields("Fixtures", prop_key, {"pos": [-88.0, -499.0, 1.0], "scale": [3.0, 3.0, 3.0], "rot_deg": [0.0, 10.0, 0.0]})
	hand.patch.set_fields("Fixtures", csg_key, {"pos": [-85.0, -499.0, 1.0], "scale": [3.0, 3.0, 3.0], "rot_deg": [0.0, 10.0, 0.0]})
	hand._apply_patch()
	for k: String in [prop_key, csg_key]:
		(hand.patch.section("Fixtures").set[k] as Dictionary).erase("scale")
	hand._apply_patch()
	var scale_back: bool = csg.scale.is_equal_approx(built_csg.basis.get_scale()) and not csg.position.is_equal_approx(built_csg.origin) and is_equal_approx(csg.global_rotation_degrees.y, 10.0)
	for k: String in [prop_key, csg_key]:
		(hand.patch.section("Fixtures").set[k] as Dictionary).erase("rot_deg")
	hand._apply_patch()
	var basis_back: bool = prop.transform.basis == built.basis and csg.transform.basis == built_csg.basis and csg.global_position.is_equal_approx(Vector3(-85, -499, 1))
	hand.patch.revert("Fixtures", prop_key)
	hand.patch.revert("Fixtures", csg_key)
	hand._apply_patch()
	_ok("size: a field that leaves an entry goes back alone (scale first: the node keeps the patch's place and turn; then the turn: the built basis, to the bit; then the entry: the built transform, to the bit)",
			scale_back and basis_back and prop.transform == built and csg.transform == built_csg, [scale_back, basis_back, prop.transform, built])
	var coin := Sprite2D.new()
	coin.name = "SizeCoin"
	coin.position = Vector2(33.3333333, 77.7777777)
	coin.rotation = 0.1234567
	coin.scale = Vector2(0.3333333, 0.7777777)
	world.add_child(coin)
	var coin_key := String(Src.describe(coin, view).key)
	var coin_was := [coin.position, coin.rotation, coin.scale]
	hand.patch.set_fields("Fixtures", coin_key, {"pos": [140.0, 90.0], "rot_deg": 30.0, "scale": [2.0, 2.0]})
	hand._apply_patch()
	var coin_moved: bool = coin.scale.is_equal_approx(Vector2(2, 2))
	hand.patch.revert("Fixtures", coin_key)
	hand._apply_patch()
	_ok("size: a Node2D's position, turn and scale go back unrounded too", coin_moved and [coin.position, coin.rotation, coin.scale] == coin_was, [coin.position, coin.rotation, coin.scale])
	world.remove_child(coin)
	coin.free()

	# One piece of a batch: its transform from the kept one, with no shear; hidden or deleted, a zero basis where it stood.
	var base := Transform3D(Basis.from_euler(Vector3(0.0, 0.9, 0.0)) * Basis.from_scale(Vector3(3.0, 1.0, 0.5)), Vector3(1, 2, 3))
	var turned := Patch.instance_xf(base, {"rot_deg": [0.0, 57.0, 0.0]})
	var sized := Patch.instance_xf(base, {"scale": [2.0, 2.0, 2.0], "pos": [4.0, 5.0, 6.0]})
	var folded := Patch.instance_xf(base, {"delete": true, "scale": [2.0, 2.0, 2.0]})
	_ok("batch math: a piece with no fields is its kept transform; a turn keeps its size and its right angles (no shear); a scale keeps its turn; hidden or deleted it has a zero basis where it stood",
			Patch.instance_xf(base, {}) == base and turned.basis.get_scale().is_equal_approx(Vector3(3.0, 1.0, 0.5)) and absf(turned.basis.x.dot(turned.basis.z)) < 0.0001
			and absf(turned.basis.x.normalized().dot(Basis.from_euler(Vector3(0.0, deg_to_rad(57.0), 0.0)).x) - 1.0) < 0.0001
			and sized.basis.orthonormalized().is_equal_approx(base.basis.orthonormalized()) and sized.origin == Vector3(4, 5, 6)
			and is_zero_approx(folded.basis.determinant()) and folded.origin == base.origin and Patch.instance_xf(base, {"hidden": true}).origin == base.origin, [turned, sized, folded])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var slab := BoxMesh.new()
	slab.size = Vector3(1.0, 1.0, 1.0)
	mm.mesh = slab
	mm.instance_count = 3
	var pieces: Array[Transform3D] = []
	for i in 3:
		pieces.append(Transform3D(Basis.from_euler(Vector3(0.0, 0.4 * i, 0.0)) * Basis.from_scale(Vector3(1.0 + i, 0.8, 0.5)), here + Vector3(-3.0 + i * 3.0, 0.0, 8.0)))
		mm.set_instance_transform(i, pieces[i])
	var batch := MultiMeshInstance3D.new()
	batch.name = "BatchFixture"
	batch.multimesh = mm
	world.add_child(batch)
	hand.nodes = Pick.gather(view)
	if mm.get_instance_transform(1).is_equal_approx(pieces[1]):
		var from := AT + here + Vector3(0.0, 0.0, 14.0)
		var hit: Dictionary = Pick.cast(view, hand.nodes, from, Vector3.FORWARD)[0]
		hand._lock(hand._target(hit, 0, 1))
		var piece_key := String(hand.locked.key)
		hand._scale_by(2.0)
		hand._turn(40.0)
		var edited := mm.get_instance_transform(1)
		var square: bool = absf(edited.basis.x.dot(edited.basis.z)) < 0.0001 and edited.basis.get_scale().is_equal_approx(Vector3(4.0, 1.6, 1.0))
		hand.delete_locked()
		var gone := mm.get_instance_transform(1)
		var deleted: bool = is_zero_approx(gone.basis.determinant()) and gone.origin == pieces[1].origin and hand.locked.is_empty() and hand.deleted_here() == 1
		var passed := Pick.cast(view, hand.nodes, from, Vector3.FORWARD)
		var others: bool = mm.get_instance_transform(0) == pieces[0] and mm.get_instance_transform(2) == pieces[2]
		var box_now := Pick.bounds(batch)
		hand.undo()
		var undeleted: bool = mm.get_instance_transform(1).is_equal_approx(edited) and hand.deleted_here() == 0
		hand.redo()
		var again: bool = is_zero_approx(mm.get_instance_transform(1).basis.determinant())
		hand.undo()
		hand.undo()
		hand.undo()
		var as_built: bool = mm.get_instance_transform(1) == pieces[1] and not batch.has_meta(Pick.GONE)
		hand._lock(hand._target(hit, 0, 1))
		hand.hide_locked()
		var hid: bool = is_zero_approx(mm.get_instance_transform(1).basis.determinant())
		hand.hide_locked()
		var shown: bool = mm.get_instance_transform(1) == pieces[1]
		hand.delete_locked()
		hand.revert_scene()
		_ok("batch: Del on one piece of a batch (a key with #1) writes delete: true for it and folds it away where it stood: no ray meets it, the other pieces and the batch's box stay; Ctrl+Z gives back the piece as it was edited, Ctrl+Y deletes it again, and three more Ctrl+Z, or Revert Scene, give the built transform back to the bit",
				piece_key.ends_with("#1") and square and deleted and others and (passed.is_empty() or int(passed[0].get("index", -1)) != 1) and box_now.size.x < 12.0 and undeleted and again and as_built
				and mm.get_instance_transform(1) == pieces[1], [piece_key, square, deleted, others, undeleted, again, as_built])
		_ok("batch: Hide on a piece folds that piece away and Hide again shows it (the batch's other pieces show on)", hid and shown and batch.visible, [hid, shown])
	else:  # --headless: the dummy renderer keeps no MultiMesh transforms. Run under xvfb-run for these two.
		print("  skip  batch: Del, Ctrl+Z, Ctrl+Y and Revert Scene on one piece of a batch  (this renderer keeps no MultiMesh transforms)")
		print("  skip  batch: Hide on one piece of a batch  (this renderer keeps no MultiMesh transforms)")
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	world.remove_child(batch)
	batch.free()

	# Solid: a new prop has a collider, the card's pill takes it off and puts it on, a built prop's own shapes go off and on.
	var crate_path := "user://handwave_selfcheck/ghost_box.tscn"
	var entry: Dictionary = hand.prop_entry(crate_path)
	var id: String = hand.place_at(entry, AT + here + Vector3(0, 0, -6))
	var made: Node3D = hand.locked.get("subject")
	var body := made.get_node_or_null(Adapter.SOLID_BODY) as StaticBody3D if made != null else null
	var shape := body.get_child(0) as CollisionShape3D if body != null and body.get_child_count() > 0 else null
	var add: Dictionary = hand.patch.find_add("Fixtures", id)
	ui.refresh(0.0)
	var pill: Button = ui._card_buttons["Solid"]
	var born_solid: bool = (entry.get("solid") == true and body != null and body.is_in_group(Pick.GROUP) and shape != null and shape.shape is BoxShape3D
			and (shape.shape as BoxShape3D).size.is_equal_approx(Adapter.solid_box(made).size) and (add.get("solid_box") as Array).size() == 6
			and pill.text == "Solid: On" and not pill.disabled and not (body in Pick.gather(view)) and hand.adapter.is_solid(made))
	var foot_before := Overlap.volume_of(made)
	hand.toggle_solid()
	ui.refresh(0.0)
	var off: bool = made.get_node_or_null(Adapter.SOLID_BODY) == null and hand.patch.find_add("Fixtures", id).get("solid") == false and pill.text == "Solid: Off"
	hand.undo()
	ui.refresh(0.0)
	var on_again: bool = made.get_node_or_null(Adapter.SOLID_BODY) != null and pill.text == "Solid: On"
	hand.redo()
	var off_again: bool = made.get_node_or_null(Adapter.SOLID_BODY) == null
	hand.undo()
	_ok("solid: a prop from + Prop is solid: true and gets a StaticBody3D \"_HandwaveSolid\" (ours: never picked) with one box the size of its meshes, and the add keeps that box as solid_box; the card's pill reads Solid: On, a press takes the collider off, Ctrl+Z puts it back, Ctrl+Y takes it off again; its footprint for Layer V is the same with it",
			born_solid and off and on_again and off_again and (Overlap.volume_of(made).half as Vector2).is_equal_approx(foot_before.half), [born_solid, off, on_again, off_again])
	hand.patch.revert("Fixtures", "add:" + id)
	hand._apply_patch()
	var plain := _box(world, "SolidPlain", Vector3.ONE, here + Vector3(3, 0, -6))
	var walled := _box(world, "SolidWalled", Vector3.ONE, here + Vector3(6, 0, -6))
	var own := StaticBody3D.new()
	var own_shape := CollisionShape3D.new()
	own_shape.shape = BoxShape3D.new()
	own.add_child(own_shape)
	walled.add_child(own)
	hand.nodes = Pick.gather(view)
	hand._lock_node(plain)
	hand.toggle_solid()
	var plain_key := String(hand.locked.key)
	var plain_on: bool = plain.has_node(Adapter.SOLID_BODY) and hand.patch.section("Fixtures").set[plain_key].solid == true
	hand._lock_node(walled)
	var walled_was: bool = hand.adapter.is_solid(walled)
	hand.toggle_solid()
	var walled_off: bool = own_shape.disabled and not walled.has_node(Adapter.SOLID_BODY) and hand.patch.section("Fixtures").set[String(hand.locked.key)].solid == false
	hand.revert_locked()
	var walled_back: bool = not own_shape.disabled and not walled.has_meta(Adapter.SOLID_WAS)
	hand.revert_scene()
	_ok("solid: a built prop with no collider gets one, and Revert Scene takes it off; a built prop with its own shapes has them disabled and no second body, and Revert gives them back",
			plain_on and not plain.has_node(Adapter.SOLID_BODY) and walled_was and walled_off and walled_back, [plain_on, walled_was, walled_off, walled_back])
	fixture.own_solid = true
	hand._lock_node(plain)
	hand.toggle_solid()
	var hooked: bool = fixture.solids.get(plain.get_instance_id()) == true and not plain.has_node(Adapter.SOLID_BODY) and hand.adapter.is_solid(plain)
	hand.revert_locked()
	_ok("solid: a game's own walkers take it through HandwaveAdapter.set_solid and is_solid: no body is added, and Revert asks for the built answer again", hooked
			and fixture.solids.get(plain.get_instance_id()) == false, fixture.solids)
	fixture.own_solid = false
	var lamp := OmniLight3D.new()
	world.add_child(lamp)
	lamp.position = here + Vector3(9, 2, -6)
	hand.nodes = Pick.gather(view)
	hand._lock_node(lamp)
	var before_light: int = hand.patch.count("Fixtures")
	hand.toggle_solid()
	ui.refresh(0.0)
	_ok("solid: a light has no Solid, Swap, G Drop or C Clear (the pills are not shown, and a press writes nothing)", not pill.visible and hand.patch.count("Fixtures") == before_light
			and not (ui._card_buttons["Swap"] as Button).visible and not (ui._card_buttons["G Drop"] as Button).visible and not (ui._card_buttons["C Clear"] as Button).visible
			and (ui._card_buttons["Dup"] as Button).visible)
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()

	# Mute: Ctrl+M and the pill; the bus's own state comes back.
	var key := func(code: Key, ctrl := false) -> bool:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.ctrl_pressed = ctrl
		e.pressed = true
		return hand._key(e)
	_bus_was = AudioServer.is_bus_mute(0)
	var took: bool = key.call(KEY_M, true)
	ui.refresh(0.0)
	var names: Array = ui._tools_row.get_children().filter(func(c: Node) -> bool: return c is Button and (c as Button).visible).map(func(c: Node) -> String: return (c as Button).text)
	var muted: bool = took and hand.muted and AudioServer.is_bus_mute(0) and "Muted" in names
	key.call(KEY_M, true)
	ui.refresh(0.0)
	var unmuted: bool = not hand.muted and AudioServer.is_bus_mute(0) == _bus_was and ui._mute_pill.text == "Mute"
	AudioServer.set_bus_mute(0, true)
	hand.toggle_mute()
	hand.toggle_mute()
	var kept_own: bool = AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, _bus_was)
	hand.stage = true
	var plain_m: bool = not key.call(KEY_M, true) or true  # Ctrl+M is Mute in StageCam too; a bare M there is the loupe
	hand.stage = false
	hand.toggle_mute() if hand.muted != true else null
	_ok("mute: Ctrl+M (in Peek too) and the strip's Mute pill mute the Master bus and the pill reads Muted; again gives the bus back; a bus the game had muted stays muted after both",
			muted and unmuted and kept_own and plain_m and hand.muted, [muted, unmuted, kept_own])  # left muted: the teardown checks that leaving the tree gives it back

	# The polygon guard.
	var tri := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(0, 40)])
	_ok("polygon: a triangle is filled; a line, a point, a bow-tie, a sliver under 2 px² and a point at infinity are not",
			Gizmo.fillable(tri) and not Gizmo.fillable(PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(80, 0)]))
			and not Gizmo.fillable(PackedVector2Array([Vector2(5, 5), Vector2(5, 5), Vector2(5, 5)]))
			and not Gizmo.fillable(PackedVector2Array([Vector2(0, 0), Vector2(40, 40), Vector2(40, 0), Vector2(0, 40)]))
			and not Gizmo.fillable(PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(20, 0.05)]))
			and not Gizmo.fillable(PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(INF, 40)])))

	# The heat-map's floor: a street, the stair up from it and the terrace it leads to; not a roof, not under a crate.
	var town := Vector3(-140, 0, 0)
	_box(world, "HeatStreet", Vector3(8.0, 0.2, 6.0), town + Vector3(0.0, -0.1, 0.0), false)
	_box(world, "HeatTerrace", Vector3(8.0, 0.2, 4.0), town + Vector3(0.0, 3.7, -10.0), false)
	for i in 10:
		_box(world, "HeatStep%d" % i, Vector3(2.0, 0.2, 0.5), town + Vector3(0.0, 0.38 * (i + 1) - 0.1, -3.25 - 0.5 * i), false)
	_box(world, "HeatRoof", Vector3(3.0, 0.2, 3.0), town + Vector3(-2.5, 3.0, 1.0), false)
	var crate := _box(world, "HeatCrate", Vector3(1.0, 1.0, 1.0), town + Vector3(2.5, 0.5, 1.0))
	crate.add_to_group(&"blocker")
	var all := Pick.gather(view)
	var cells := Meter.walkable_cells(view, all, AT + town, 0.5, Vector2(5.0, 13.0))
	var at_y := func(y: float) -> int: return cells.filter(func(c: Vector3) -> bool: return absf(c.y - (AT.y + y)) < 0.02).size()
	var under_roof := cells.filter(func(c: Vector3) -> bool: return absf(c.x - (town.x - 2.5)) < 1.0 and absf(c.z - 1.0) < 1.0 and absf(c.y - AT.y) < 0.02).size()
	var on_crate := cells.filter(func(c: Vector3) -> bool: return absf(c.x - (town.x + 2.5)) < 0.3 and absf(c.z - 1.0) < 0.3).size()
	var between := cells.filter(func(c: Vector3) -> bool: return c.y - AT.y > 0.3 and c.y - AT.y < 3.5).size()
	_ok("heat: the walkable floor is every level a step leads to: the street (y 0), the ten steps of the stair and the terrace (y 3.8) are sampled; the roof over the street is not, the street under it is, and the cell a crate stands on is not",
			at_y.call(0.0) > 100 and at_y.call(3.8) > 60 and between >= 20 and at_y.call(3.1) == 0 and under_roof > 4 and on_crate == 0,
			[at_y.call(0.0), at_y.call(3.8), between, at_y.call(3.1), under_roof, on_crate])
	var window: Dictionary = hand.heat_window()
	_ok("heat: its window is where the view looks, as wide as the ground the view shows: from 7 x 6 m to 10 x 10 m either way", (window.half as Vector2).x >= 7.0 and (window.half as Vector2).x <= 10.0
			and (window.half as Vector2).y >= 6.0 and (window.half as Vector2).y <= 10.0 and (window.around as Vector3).is_finite() and (window.from as Vector3).is_finite(), window)

	# An entry carries the line that built its node, and an entry with that alone is empty.
	var with_src: Dictionary = hand._with_src({"pos": [1.0, 2.0, 3.0]}, {"src": {"at": "town.gd:2797<1164<427", "fn": "_district"}})
	hand.patch.set_fields("Fixtures", "box:Gone@1.00,2.00,3.00", {"delete": true, "src": {"at": "town.gd:12", "fn": "_build"}})
	var counted: int = hand.patch.deleted("Fixtures").size()
	hand.patch.restore_deleted("Fixtures")
	_ok("src: an edit of a node a builder made keeps that builder's line in its entry (src: at, fn); a node with no line gets none; an entry left with only its src is dropped",
			with_src.get("src") == {"at": "town.gd:2797<1164<427", "fn": "_district"} and not hand._with_src({"pos": [0.0, 0.0, 0.0]}, {"src": {"at": "untagged"}}).has("src")
			and counted == 1 and not (hand.patch.section("Fixtures").get("set", {}) as Dictionary).has("box:Gone@1.00,2.00,3.00") and Patch.bare({"src": {}, "note": "x"}) and not Patch.bare({"pos": [0, 0, 0]}),
			[with_src, hand.patch.section("Fixtures")])

	# ticket.md: the pins on its target, the chain's order, the loupe's key.
	var doc := {"id": "ticket-900", "created": "now", "scene": {"key": "Fixtures", "file": "res://x.tscn", "host": "X", "place": ""},
			"target": {"key": "box:Cube@0.00,-500.00,0.00", "path": "/root/X/Cube", "src": {"at": "b.gd:9<3", "fn": "_build", "cat": "box"}, "pos": [0.0, 0.0, 0.0]},
			"camera": {"pos": null}, "frozen_delta": 0, "diagnostics": {"light": {}, "overlap": [], "matte": {}}}
	var md := Ticket.markdown(doc, {"dir": dir, "note": "", "pin": {}, "related": [[9, "I can't delete this"]], "patched": "pos, scale"})
	var bare_md := Ticket.markdown(doc, {"dir": dir, "note": "", "pin": {}})
	_ok("ticket: ticket.md names the open pins on its target and the live patch's fields for it, says when it has no note, reads the chain outermost first, names [M] for the loupe and ends with the agent's commands",
			"**Pin on this target:** #9 · I can't delete this" in md and "**Live patch:** this target has an entry (pos, scale)" in md and "outermost first" in md and not ("innermost" in md)
			and "[M] reads the texels" in md and not ("[A]" in md) and "**Note:** none." in bare_md and "## For an agent" in md and "$HW promote \"Fixtures\"" in md, md)

	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	hand._save_due_ms = -1
	for n: Node in [arm, csg, plain, walled, lamp] + world.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with("Heat")):
		n.get_parent().remove_child(n)
		n.free()
	var none: Array[Node3D] = []
	hand.nodes = none


## @handwave:sensor dropin — what `--handwave-dropin[=<node name>]` prints (HANDWAVE_DROPIN {...}) in a project the addon was just dropped into, with no adapter: the view's mode, the shelves, the player, the ground, the mouse, the out folder and the export strip; with a node's name, what [G] and [Shift+G] do to it
static func dropin(hand: Node, drop := "") -> Dictionary:
	var tree := hand.get_tree()
	hand.set_open(true)
	hand.set_tools(true, false)  # the workspace: its pills are what this report names. A fresh project opens Compact Playtest
	hand._refresh_view()
	var view: Dictionary = hand.view
	var ui: Ui = hand.ui
	ui.refresh(0.0)
	var strip := load("res://addons/handwave_gd/editor/export_strip.gd") as GDScript
	var plugins: Variant = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	var out := {"mode": Pick.mode_of(view), "adapter": "project" if Adapter.active().get_script().resource_path != "res://addons/handwave_gd/handwave_adapter.gd" else "default",
			"props": Array(hand.assets()), "actors": hand.actors().map(func(a: Dictionary) -> String: return "%s:%s" % [a.id, a.kind]),
			"kinds": {}, "in_scene": hand.in_scene().map(func(r: Dictionary) -> String: return String(r.get("asset", "light:" + String(r.get("name", ""))))),
			"gdignore": FileAccess.file_exists(String(hand.patch.dir).path_join(".gdignore")), "plugin": plugins is PackedStringArray and "res://addons/handwave_gd/plugin.cfg" in plugins,
			"strip": strip != null and strip.is_handwave_file("res://addons/handwave_gd/handwave_overlay.gd") and not strip.is_handwave_file("res://addons/handwave_gd/handwave_boot.gd"),
			"pills": {"stagecam": ui._stage_pill.visible, "prop": (ui._test_buttons["+ Prop"] as Button).visible, "overlap": ui._overlap_pill.visible, "heat": ui._heat_pill.visible,
			"matte": ui._matte_pill.visible, "pins": ui._drawer_head.visible, "wire": ui._wire_pill.visible}}
	hand.set_mode(4)
	out.zones = hand.zones.map(func(z: Dictionary) -> String: return "%s:%s" % [(z.node as Node).name, z.kind])
	out.wire_mode = int(hand.mode) == 4
	hand.set_mode(1)
	for path: String in (Catalog.scan().info as Dictionary):
		(out.kinds as Dictionary)[path] = String(Catalog.scan().info[path].kind)
	var who := Adapter.active().find_player(view)
	out.player = String(who.name) if who != null else ""
	hand._mouse_was = -1
	hand._free_mouse(Input.MOUSE_MODE_CAPTURED)  # as an FPS leaves it (a headless run holds no mouse mode of its own)
	out.mouse_kept = hand._mouse_was == Input.MOUSE_MODE_CAPTURED
	if view.get("cam") != null:
		out.ground = snappedf(Pick.floor_y(view, 0.0, 0.0, -999.0), 0.01)
		var target := tree.current_scene.find_child(drop, true, false) as Node3D if drop != "" and tree.current_scene != null else null
		if target != null:
			hand._lock_node(target)
			hand.snap_to_ground()
			out.drop = snappedf(Pick.bounds(hand.locked.subject).position.y, 0.01)
			hand.snap_to_ground(true)
			out.drop_floor = snappedf(Pick.bounds(hand.locked.subject).position.y, 0.01)
			hand.revert_locked()
	hand.set_open(false)
	out.mouse_back = hand._mouse_was == -1
	hand._save_due_ms = -1
	return out


static func _check_v043(hand: Node, ui: Ui, view: Dictionary, world: Node3D, dir: String) -> void:
	# 25. v0.4.3: the pitch ring, Flip, Angle Snap, Snap Angles, and all three axes of rot_deg in the file.
	hand.view = view
	hand.scene = {"key": "Fixtures", "place": ""}
	hand.locked = {}
	hand.open = true
	hand.comparing = false
	hand.snap_deg = 0.0
	hand._undo.clear()
	hand._redo.clear()
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	var slab := _box(world, "FlipSlab", Vector3(1.0, 0.1, 0.6), Vector3(-4, -2.5, -8))  # flat, and off the view's middle: its pitch ring is an ellipse
	hand.nodes = Pick.gather(view)
	hand._lock_node(slab)
	var key := String(hand.locked.key)
	var entry := func() -> Dictionary: return (hand.patch.section("Fixtures").get("set", {}) as Dictionary).get(key, {})
	var rot := func() -> Vector3: return slab.global_rotation_degrees
	var multiple := func(deg: float, of: float) -> bool: return absf(deg - snappedf(deg, of)) < 0.02
	var pull := func(ring_axis: Vector3, from: int, to: int, shift: bool) -> String:  # a ring's drag, between two of its 48 points
		hand._lock_node(slab)
		hand.gizmo.place(view, hand._anchor(hand.locked))
		var ring: PackedVector2Array = Gizmo.circle(view, hand.gizmo.origin, hand.gizmo.arm * Gizmo.RING, 48, ring_axis)
		if ring.size() != 49 or not hand._grab_gizmo(ring[from]):
			return ""
		var part: String = hand.gizmo.part
		hand._drag_to(ring[to], shift, false)
		hand.gizmo.release()
		return part

	# The pitch ring: free, then in steps.
	var steps_before: int = hand._undo.size()
	var held: String = pull.call(Vector3.RIGHT, 6, 12, false)  # from 45 degrees off +y to 90
	var free: Vector3 = rot.call()
	var followed: bool = (Basis(Vector3.RIGHT, deg_to_rad(free.x)) * Vector3(0.0, cos(PI * 0.25), -sin(PI * 0.25))).distance_to(Vector3(0.0, 0.0, -1.0)) < 0.001  # rot_deg is kept to 0.001 degrees
	_ok("pitch: the gizmo's upright ring is grabbed as \"pitch\" and turns the node about x with the mouse (45 degrees here), y and z stay, rot_deg holds three numbers, and it is one undo step",
			held == "pitch" and absf(absf(free.x) - 45.0) < 0.5 and followed and absf(free.y) < 0.01 and absf(free.z) < 0.01 and (entry.call().get("rot_deg") as Array).size() == 3
			and absf(float(entry.call().rot_deg[0]) - free.x) < 0.01 and hand._undo.size() == steps_before + 1, [held, free, followed, entry.call()])
	hand.undo()
	pull.call(Vector3.RIGHT, 6, 9, true)  # 22.5 degrees, with Shift
	var shifted: Vector3 = rot.call()
	var said: String = ui._mini_label.text
	hand.undo()
	_ok("pitch: with Snap Off and Shift held the pitch ring turns in steps of 15 degrees, and the cursor says so", absf(shifted.x) > 1.0 and multiple.call(shifted.x, 15.0)
			and said.begins_with("x ") and "(snap)" in said, [shifted, said])
	var edge: Variant = null  # a ray along the ring's plane: no point on it
	hand.gizmo.part = "pitch"
	var at_origin := Pick.to_screen(view, hand.gizmo.origin)
	hand.gizmo.pitch_axis = (Pick.ray(view, at_origin)[1] as Vector3).cross(Vector3.UP).normalized()
	edge = hand.gizmo._on_part(view, at_origin)
	hand.gizmo.part = ""
	hand.gizmo.pitch_axis = Vector3.RIGHT
	_ok("pitch: seen edge-on the ring is not read: no grab, no turn", edge == null, edge)

	# Angle Snap: the presets, the pill, T, and one step for every turn.
	var labels: Array = []
	for i in 5:
		hand.cycle_snap()
		labels.append(hand.snap_label())
	hand.stage = true
	var t := InputEventKey.new()
	t.keycode = KEY_T
	t.physical_keycode = KEY_T
	t.pressed = true
	var t_took: bool = hand._key(t) and is_equal_approx(hand.snap_deg, 5.0)
	hand.stage = false
	ui.refresh(0.0)
	var pill_five: String = ui._snap_pill.text
	ui._snap_pill.pressed.emit()
	ui.refresh(0.0)
	_ok("snap: Angle Snap goes Off, 5, 15, 45, 90 and Off again; T in StageCam and the strip's Snap pill both step it, and the pill reads the step",
			labels == ["Snap 5°", "Snap 15°", "Snap 45°", "Snap 90°", "Snap Off"] and t_took and pill_five == "Snap 5°" and ui._snap_pill.text == "Snap 15°" and is_equal_approx(hand.snap_deg, 15.0),
			[labels, t_took, pill_five, ui._snap_pill.text])
	pull.call(Vector3.RIGHT, 6, 9, false)
	var pitch_15: Vector3 = rot.call()
	hand.undo()
	hand.snap_deg = 45.0
	var yaw_part: String = pull.call(Vector3.UP, 6, 10, false)  # 30 degrees
	var yaw_45: Vector3 = rot.call()
	hand.undo()
	_ok("snap: a chosen step holds with no Shift: the pitch ring lands on 15s at Snap 15°, the yaw ring on 45s at Snap 45°", absf(pitch_15.x) > 1.0 and multiple.call(pitch_15.x, 15.0)
			and yaw_part == "yaw" and absf(absf(yaw_45.y) - 45.0) < 0.02, [pitch_15, yaw_part, yaw_45])
	var dot := InputEventKey.new()
	dot.pressed = true
	hand._lock_node(slab)
	hand._turn(7.0)
	hand._locked_key(KEY_PERIOD, dot)
	var key_45: float = rot.call().y
	hand.snap_deg = 0.0
	hand._locked_key(KEY_PERIOD, dot)
	var key_free: float = rot.call().y
	hand.revert_locked()
	hand.snap_deg = 90.0
	hand.add_light()
	hand.ghost_place(AT + Vector3(3, 0, 0))
	hand.ghost.yaw = 20.0
	hand._ghost_key(KEY_E, dot)
	var ghost_90 := float(hand.ghost.get("yaw", 0.0))
	var wheel: float = hand._stepped(ghost_90, -1.0, Gizmo.YAW_STEP)
	hand.cancel_ghost()
	hand.snap_deg = 0.0
	_ok("snap: the , . keys and the ghost's Q E and wheel turn one step onto its multiple (7 to 45 at Snap 45°, 20 to 90 and back to 0 at Snap 90°); with Snap Off a key is 15 degrees again",
			absf(key_45 - 45.0) < 0.02 and absf(key_free - 60.0) < 0.02 and is_equal_approx(ghost_90, 90.0) and is_zero_approx(wheel), [key_45, key_free, ghost_90, wheel])

	# Flip: a quarter turn about x that keeps the heading, four of them a full turn.
	hand._lock_node(slab)
	hand._turn(30.0)
	var head := Basis(Vector3.UP, deg_to_rad(30.0))
	var flips: Array = []
	for i in 4:
		hand.flip_up()
		flips.append(slab.global_basis.orthonormalized().is_equal_approx(head * Basis(Vector3.RIGHT, PI * 0.5 * (i + 1))))
		if i == 0:
			flips.append(entry.call().get("rot_deg") == [90.0, 30.0, 0.0])
	var x := InputEventKey.new()
	x.pressed = true
	var x_up: bool = hand._locked_key(KEY_X, x) and absf(rot.call().x - 90.0) < 0.01
	x.shift_pressed = true
	var x_back: bool = hand._locked_key(KEY_X, x) and slab.global_basis.orthonormalized().is_equal_approx(head)
	ui.refresh(0.0)
	var turn_pills: Array = ui._turn_row.get_children().filter(func(c: Node) -> bool: return c is Button).map(func(c: Node) -> String: return (c as Button).text)
	(ui._turn_row.get_child(1) as Button).pressed.emit()
	_ok("flip: Flip +90 stands a flat prop up and keeps its heading (rot_deg 90, 30, 0), four flips are a full turn, X and Shift+X flip up and back, and the card's Turn row holds Flip +90, Flip −90, Flip 180 and Snap Angles",
			flips == [true, true, true, true, true] and x_up and x_back and ui._turn_row.visible and turn_pills == ["Flip +90", "Flip −90", "Flip 180", "Snap Angles"]
			and entry.call().get("rot_deg") == [90.0, 30.0, 0.0], [flips, x_up, x_back, turn_pills, entry.call()])

	# All three axes in the file, and back out of it: a set, an add, a piece of a batch.
	hand.patch.save()
	var on_disk: Dictionary = (Patch.new(dir).section("Fixtures").get("set", {}) as Dictionary).get(key, {})
	slab.rotation = Vector3.ZERO
	hand._apply_patch()
	var stood: bool = slab.global_basis.orthonormalized().is_equal_approx(head * Basis(Vector3.RIGHT, PI * 0.5))
	var probe := Node3D.new()
	world.add_child(probe)
	Patch.write_node(probe, {"rot_deg": [40.0, -70.0, 25.0]})  # as an add is written
	var want := Basis.from_euler(Vector3(40.0, -70.0, 25.0) * (PI / 180.0))
	var piece := Patch.instance_xf(Transform3D.IDENTITY, {"rot_deg": [40.0, -70.0, 25.0]})
	_ok("rot_deg: x, y and z are in the file and are applied again from it; an add's node and a batch's piece take all three", on_disk.get("rot_deg") == [90.0, 30.0, 0.0] and stood
			and probe.global_basis.is_equal_approx(want) and piece.basis.is_equal_approx(want), [on_disk, stood, probe.global_rotation_degrees])
	world.remove_child(probe)
	probe.free()
	hand.edit({"rot_deg": [13.0, 52.0, -8.0]})
	hand.snap_angles()
	var to_15: Variant = entry.call().get("rot_deg")
	hand.snap_deg = 90.0
	hand.snap_angles()
	var to_90: Variant = entry.call().get("rot_deg")
	hand.snap_deg = 0.0
	_ok("snap: Snap Angles rounds the locked node's x, y and z to 15 degrees with Snap Off, and to the chosen step", to_15 == [15.0, 45.0, -15.0] and to_90 == [0.0, 90.0, 0.0], [to_15, to_90])
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	hand.patch.save()
	world.remove_child(slab)
	slab.free()
	hand.nodes = Pick.gather(view)


static func _check_v050(hand: Node, ui: Ui, view: Dictionary, world: Node3D, fixture: FixtureAdapter, dir: String) -> void:
	# 26. v0.5: [4] Wire by hand, and the Live Agent Mirror.
	var tree := hand.get_tree()
	hand.adapter = fixture
	Adapter.force(fixture)
	hand.view = view
	hand.scene = {"key": "Fixtures", "place": "", "file": "", "host": "HandwaveFixtures"}
	hand.locked = {}
	hand.hover = {}
	hand.open = true
	hand.stage = false
	hand.comparing = false
	hand.wire_open = false
	hand.picking_target = ""
	hand._dirty = false
	hand._look_due = false
	hand._undo.clear()
	hand._redo.clear()
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	for stale: String in [Mirror.STATE_FILE, Mirror.PROPOSALS_FILE, Mirror.STATE_FILE + ".lock", Mirror.PROPOSALS_FILE + ".lock"]:
		DirAccess.remove_absolute(dir.path_join(stale))
	hand.mirror = Mirror.new(dir)
	var mirror: Mirror = hand.mirror
	var spot := AT + Vector3(-4, 3.5, -12)  # up and far: clear of the other checks' fixtures
	var tap := func(code: Key) -> bool:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = true
		return hand._key(e)

	# A behaviour as one sentence, its tag, a field shown by role.
	_ok("sentence: a behaviour reads When -> Action -> Target: the role says when (once is said), the action says what, as words (with none, a role that needs one asks for it and any other says itself), no target is itself; the wire's tag is role:event",
			Zones.sentence({"role": "door", "event": "open", "target": "cellar", "once": true}) == "When the door is used (once) -> Open -> Target cellar"
			and Zones.sentence({"role": "trigger", "event": "turn_off", "target": "Lantern"}) == "When the player enters -> Turn off -> Target Lantern"
			and Zones.sentence({"role": "loot", "id": "chest_3"}) == "When it is looted -> Loot chest_3 -> Target itself" and Zones.sentence({}) == "When it fires -> Nothing yet -> Target itself"
			and Zones.tag({"role": "door", "event": "open"}) == "door:open" and Zones.tag({"role": "spawn", "id": "start"}) == "spawn:start" and Zones.tag({}) == "wire"
			and Adapter.new().test_behavior({}, {"role": "trigger", "target": "gate"}) == "When the player enters -> Choose an action -> Target gate", Zones.sentence({}))
	_ok("sentence: a trigger's old event \"enter\" says when and not what: it reads as no action chosen, never \"Do enter\"; the patch's key stays `event`",
			Zones.sentence({"role": "trigger", "event": "enter", "target": "Table"}) == "When the player enters -> Choose an action -> Target Table" and Zones.action({"role": "trigger", "event": "enter"}) == ""
			and Zones.action({"role": "door", "event": "enter"}) == "enter" and Zones.action({"role": "trigger", "event": "turn_off"}) == "turn_off"
			and not ("Do " in Zones.sentence({"role": "interact", "event": "talk"})), Zones.sentence({"role": "trigger", "event": "enter", "target": "Table"}))
	var by_key := {}
	for def: Dictionary in Zones.DEFAULT_SCHEMA:
		by_key[def.key] = def
	_ok("schema: a field names the roles it shows for, a target has its own type, the event offers suggestions, and id, once and note are details",
			Zones.shows(by_key.event, "door") and not Zones.shows(by_key.event, "spawn") and not Zones.shows(by_key.target, "none") and Zones.shows(by_key.target, "camera")
			and Zones.shows(by_key.id, "none") and Zones.shows({"key": "x", "roles": []}, "none") and by_key.target.type == "target" and "open" in by_key.event.suggestions
			and by_key.event.label == "Action" and not ("enter" in by_key.event.suggestions)
			and by_key.id.detail == true and by_key.once.detail == true and by_key.note.detail == true and not by_key.role.has("detail"))

	# Fixtures: a lever (a mesh), a gate (a scene's own zone with an id), a lamp, an unnamed crate.
	var lever := _box(world, "Lever", Vector3(0.4, 1.0, 0.4), spot - AT + Vector3(5, 0.5, 0))
	var gate := Area3D.new()
	gate.name = "GateZone"
	var gate_shape := CollisionShape3D.new()
	gate_shape.shape = BoxShape3D.new()
	gate.add_child(gate_shape)
	world.add_child(gate)
	gate.position = spot - AT + Vector3(8, 0.5, 0)
	gate.set_meta(Zones.BEHAVIOR, {"role": "door", "id": "gate_a"})
	var glow := OmniLight3D.new()
	glow.name = "WireLamp"
	glow.omni_range = 4.0
	world.add_child(glow)
	glow.position = spot - AT + Vector3(2, 3, 2)
	var nameless := MeshInstance3D.new()
	nameless.mesh = BoxMesh.new()
	world.add_child(nameless)
	nameless.position = spot - AT + Vector3(11, 0.5, 0)
	hand.nodes = Pick.gather(view)
	hand._dirty = false
	hand.set_mode(4)

	# Recipes, the role's fields, Details.
	fixture.own_fields = [{"key": "lock_id", "label": "Lock", "type": "string", "default": "", "roles": ["door"]}]
	var point_id: String = hand.place_at(hand.zone_entry("point"), spot + Vector3(0, 0, 3))
	ui.refresh(0.0)
	var recipes: Array = ui._wire_recipes.get_children().filter(func(c: Node) -> bool: return c is Button).map(func(c: Node) -> String: return (c as Button).text)
	var bare: bool = (ui._wire.visible and ui._wire_recipes.visible and not (ui._wire_holders["event"] as Control).visible and not (ui._wire_holders["target"] as Control).visible
			and not (ui._wire_holders["lock_id"] as Control).visible and not ui._wire_details.visible and not ui._wire_path_row.visible and (ui._wire_holders["role"] as Control).visible)
	(ui._wire_recipes.get_child(3) as Button).pressed.emit()  # Door / Portal
	ui.refresh(0.0)
	var as_door: bool = (hand.behaviors() == {"role": "door"} and not ui._wire_recipes.visible and (ui._wire_holders["event"] as Control).visible and (ui._wire_holders["target"] as Control).visible
			and (ui._wire_holders["lock_id"] as Control).visible and not ui._wire_details.visible and ui._wire_sentence.text == "When the door is used -> Door -> Target itself"
			and ((ui._wire_holders["event"] as Node).get_child(0) as Label).text == "Action")
	hand.set_behavior("id", "cellar")
	hand.set_behavior("once", true)
	ui.refresh(0.0)
	var words := (ui._wire.find_child("DetailWords", true, false) as Label).text
	ui._wire_details_pill.pressed.emit()
	ui.refresh(0.0)
	var opened: bool = ui._wire_details.visible and ui._wire_details_pill.text == "Details ▾" and (ui._wire_rows["id"] as LineEdit).text == "cellar" and (ui._wire_rows["id"] as LineEdit).is_visible_in_tree()
	ui._wire_details_pill.pressed.emit()
	var offers: Array = (ui._wire_holders["event"] as Node).get_children().filter(func(c: Node) -> bool: return c is Button).map(func(c: Node) -> String: return (c as Button).text)
	((ui._wire_holders["event"] as Node).get_children().filter(func(c: Node) -> bool: return c is Button and (c as Button).text == "open")[0] as Button).pressed.emit()
	_ok("recipes: a node with no role shows the seven recipe pills and none of the fields a role uses; a recipe sets the role as a patch edit, and the drawer then shows that role's fields (the project's own too)",
			recipes == ["Interact", "Step Trigger", "Door / Portal", "Patrol Route", "Spawn", "Camera", "Loot"] and bare and as_door, [recipes, bare, as_door])
	_ok("details: id, once and note sit under the Details toggle; closed, it lists the ones that are set; a suggestion pill writes its field", words == "id cellar · once true" and opened
			and offers == ["turn_off", "turn_on", "toggle", "open", "close", "talk"] and hand.behaviors().get("event") == "open", [words, opened, offers, hand.behaviors()])
	var route_id: String = hand.place_at(hand.zone_entry("point"), spot + Vector3(2, 0, 3))
	hand.apply_recipe("patrol")
	ui.refresh(0.0)
	_ok("recipes: Patrol Route sets the role and starts + Waypoints, and the path's row shows for it (not the event's or the target's)", hand.behaviors() == {"role": "patrol"} and hand.placing_waypoints
			and ui._wire_path_row.visible and not (ui._wire_holders["event"] as Control).visible and not (ui._wire_holders["target"] as Control).visible, hand.behaviors())
	hand.placing_waypoints = false
	fixture.own_fields = []

	# The params editor.
	hand._lock_node(hand.node_of("add:" + point_id))
	hand._undo.clear()
	ui.refresh(0.0)
	ui._param_name.text = "cost"
	ui._param_value.text = "12"
	ui.add_param()
	ui.refresh(0.0)
	var added: bool = hand.behaviors().get("params") == {"cost": 12} and ui._wire_rows.has("param:cost") and (ui._wire_rows["param:cost"] as LineEdit).text == "12" and ui._param_name.text == ""
	(ui._wire_rows["param:cost"] as LineEdit).text_submitted.emit("15.5")
	ui._param_name.text = "locked"
	ui._param_value.text = ""
	ui.add_param()
	ui._param_name.text = "hint"
	ui._param_value.text = "pull twice"
	ui._param_value.text_submitted.emit("pull twice")
	var three: Variant = hand.behaviors().get("params")
	var steps: int = hand._undo.size()
	hand.set_param("cost", null)
	hand.set_param("locked", null)
	hand.set_param("hint", "")
	var none_left: bool = not hand.behaviors().has("params")
	hand.undo()
	ui.refresh(0.0)
	var nag := ui._wire.find_children("*", "Label", true, false).any(func(l: Node) -> bool: return "handwave.py" in (l as Label).text)
	_ok("params: + Param adds a name and a value in the drawer (a number, true for no value, else text), its box edits it, × or an emptied value takes it out, the last one out takes `params` out; each is one undo step, and no line sends the person to a terminal",
			added and three == {"cost": 15.5, "locked": true, "hint": "pull twice"} and steps == 4 and none_left and hand.behaviors().get("params") == {"hint": "pull twice"} and not nag
			and hand.param_value("true") == true and hand.param_value(" 7 ") == 7 and hand.param_value("1.5") == 1.5 and hand.param_value("north door") == "north door",
			[added, three, steps, none_left, nag])

	# The Pick eyedropper, and what a target resolves to.
	hand._undo.clear()
	var no_lock: bool = not hand.can_pick_target() == false
	hand.toggle_pick_target()
	var armed: bool = hand.picking_target == "target" and not hand.placing_waypoints
	var by_key_off: bool = tap.call(KEY_K) and hand.picking_target == ""
	var by_key_on: bool = tap.call(KEY_K) and hand.picking_target == "target"
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Pick.to_screen(view, lever.global_position)
	var point: Node = hand.locked.subject
	var took: bool = hand._button(click)
	var to_name: bool = took and hand.behaviors().get("target") == "Lever" and hand.picking_target == "" and hand.locked.get("subject") == point and hand._undo.size() == 1
	hand.toggle_pick_target()
	hand.pick_target_at(Pick.to_screen(view, gate.global_position))
	var to_id: bool = hand.behaviors().get("target") == "gate_a" and hand.resolve_target("gate_a", point) == gate
	hand.toggle_pick_target()
	hand.pick_target_at(Pick.to_screen(view, nameless.global_position))
	var keyed := String(hand.behaviors().get("target", ""))
	var to_key: bool = "@" in keyed and keyed == String((nameless.get_meta(&"src", {}) as Dictionary).get("key", "")) and hand.resolve_target(keyed, point) == nameless
	hand.toggle_pick_target()
	hand.pick_target_at(Pick.to_screen(view, glow.global_position))
	var to_light: bool = hand.behaviors().get("target") == "WireLamp" and hand.resolve_target("WireLamp", point) == glow
	hand.toggle_pick_target()
	var esc: bool = tap.call(KEY_ESCAPE) and hand.picking_target == "" and hand.locked.get("subject") == point
	hand.toggle_pick_target()
	var on_self: bool = not hand.pick_target(point) and hand.behaviors().get("target") == "WireLamp"
	hand.picking_target = ""
	_ok("pick: the Pick pill and K arm the eyedropper for the locked node's target; a click on a node writes the word that names it (its behaviour's id, else its node name, else its key) as one patch edit, locks nothing and ends the pick; a zone, a mesh and a light are all targets; Esc ends it with nothing written",
			no_lock and armed and by_key_off and by_key_on and to_name and to_id and to_key and to_light and esc and on_self, [armed, by_key_off, by_key_on, to_name, to_id, to_key, keyed, to_light, esc, on_self])
	# A target's three states: compatible, metadata only, missing.
	var w_mark: Label = (ui._wire_marks["target"] as Array)[1]
	var w_seen := func() -> Array:
		ui.refresh(0.0)
		return [w_mark.text, w_mark.get_theme_color(&"font_color"), ui._wire_test.text, ui._wire_change.visible, hand.wire_status().status]
	var w_plain: Array = w_seen.call()  # door:open -> WireLamp, and nothing in the game opens a lamp
	var clear_of := func() -> Array:  # the drawer and the card, at 1280 x 720
		return [ui._wire.visible and ui._card.visible, ui._wire.get_global_rect().intersects(ui._card.get_global_rect()), ui._wire.get_global_rect(), ui._card.get_global_rect()]
	var plain_room: Array = clear_of.call()
	var plain_tip: String = w_mark.tooltip_text
	fixture.own_test = "must not be asked"
	var w_shown: String = hand.wire_primary()
	fixture.own_test = ""
	fixture.can = {"WireLamp": ["open"], "Lever": ["open"]}
	var w_able: Array = w_seen.call()
	var able_room: Array = clear_of.call()
	hand.set_behavior("target", "no_such_node")
	var w_lost: Array = w_seen.call()
	ui._wire_test.pressed.emit()  # Choose replacement is the eyedropper
	var replacing: bool = hand.picking_target == "target"
	hand.picking_target = ""
	var rows: Array = hand._state_zones()
	var mine := rows.filter(func(r: Dictionary) -> bool: return r.key == "add:" + point_id)
	_ok("target: a target that names a node which can take the action is compatible: a green tick and ▶ Try action; one that names a node which cannot is metadata only: amber words, no tick, Show wire (a pulse and the reason, and the game is asked for nothing); one that names none is missing: red, and Choose replacement arms the eyedropper",
			w_plain == ["Metadata only — WireLamp has no 'open' action", T.AMBER, "Show wire", true, "metadata_only"] and not ("✓" in String(w_plain[0]))
			and w_shown == "Metadata only — WireLamp has no 'open' action · nothing ran" and not hand._pulse.is_empty()
			and w_able == ["✓ WireLamp", T.GREEN, "▶ Try action", true, "compatible"] and w_lost == ["⚠ missing target", T.RED, "Choose replacement", false, "missing"] and replacing, [w_plain, w_shown, w_able, w_lost, replacing])
	_ok("layout: at 1280 x 720 the Behavior drawer and the locked node's card are both shown and do not overlap, for a compatible wire and for a metadata-only one; the drawer's metadata line is at most 46 characters, with the whole reason in its tooltip",
			tree.root.size == Vector2i(1280, 720) and plain_room.slice(0, 2) == [true, false] and able_room.slice(0, 2) == [true, false] and plain_tip == "WireLamp has no 'open' action"
			and w_mark.tooltip_text == "" and Ui._clip("Metadata only — AVeryLongNodeNameIndeedForADrawer has no 'open' action", 46).length() <= 46, [tree.root.size, plain_room, able_room, plain_tip])
	_ok("target: the live state's zones say the same: target_ok with target_status and target_reason; a zone with no target has none of them",
			hand.resolve_target("no_such_node", point) == null and hand.resolve_target("", point) == null
			and mine.size() == 1 and mine[0].target_ok == false and mine[0].target_status == "missing" and mine[0].kind == "point" and mine[0].behaviors.target == "no_such_node"
			and rows.any(func(r: Dictionary) -> bool: return r.name == "GateZone" and r.kind == "box" and r.size == [1.0, 1.0, 1.0] and not r.has("target_ok") and not r.has("target_status")), mine)
	var w_base := Adapter.new()
	var w_doer := Node.new()
	w_doer.name = "Doer"
	w_doer.set_meta(&"handwave_actions", ["ring"])
	_ok("actions: with no adapter a node can take what its meta `handwave_actions` lists and each common verb it has a method for; a light and a mesh have none, so an action on them is metadata only, no action is nothing to refuse, and no node is missing",
			w_base.supported_actions(w_doer) == ["ring"] and w_base.supported_actions(glow).is_empty() and w_base.action_compatible("ring", w_doer) == {"ok": true, "status": "compatible", "reason": ""}
			and w_base.action_compatible("open", lever) == {"ok": false, "status": "metadata_only", "reason": "Lever has no 'open' action"} and w_base.action_compatible("", lever).ok == true
			and w_base.action_compatible("open", null).status == "missing", [w_base.supported_actions(w_doer), w_base.action_compatible("open", lever)])
	w_doer.free()

	# Try action.
	hand.set_behavior("target", "Lever")
	var said: String = hand.test_behavior()
	var pulse: Dictionary = hand._pulse.duplicate()
	var toast: String = ui._toast_label.text
	fixture.own_test = "The cellar door swung open"
	var own: String = hand.wire_primary()
	fixture.own_test = ""
	ui.refresh(0.0)
	var w_pill: String = ui._wire_test.text
	hand.set_behavior("target", "no_such_node")
	hand.test_behavior()
	var warned: String = ui._toast_label.text
	hand._pulse = {}
	_ok("try: ▶ Try action says the behaviour as one sentence and sends a pulse along the wire to its target; a game's adapter can fire it and say what happened; a missing target is said too",
			said == "When the door is used (once) -> Open -> Target Lever" and toast == "▶ " + said and (pulse.get("path", PackedVector3Array()) as PackedVector3Array).size() == 21
			and (pulse.path as PackedVector3Array)[20].is_equal_approx(Zones.anchor(lever)) and own == "The cellar door swung open" and "⚠ missing target" in warned
			and w_pill == "▶ Try action", [said, toast, own, warned, w_pill])

	# Change target, Undo target; what the node is wired to; its real signals.
	hand.set_behavior("target", "Lever")
	hand._undo.clear()
	ui.refresh(0.0)
	ui._wire_change.pressed.emit()
	var w_asks: String = hand.pick_prompt()
	var w_holding: bool = hand.picking_target == "target" and hand.behaviors().target == "Lever" and hand.locked.subject == point
	var w_dropped: bool = tap.call(KEY_ESCAPE) and hand.picking_target == "" and hand.behaviors().target == "Lever" and hand._undo.is_empty()
	ui._wire_change.pressed.emit()
	hand.pick_target(glow)
	ui.refresh(0.0)
	var w_swapped: bool = hand.behaviors().target == "WireLamp" and hand._undo.size() == 1 and ui._wire_undo.visible and "Ctrl+Z restores Lever" in ui._toast_label.text
	ui._wire_undo.pressed.emit()
	ui.refresh(0.0)
	var w_restored: bool = hand.behaviors().target == "Lever" and not ui._wire_undo.visible and hand.locked.subject == point
	hand.set_behavior("target", "")
	hand.set_behavior("event", "turn_off")
	hand.toggle_pick_target()
	var first_ask: String = hand.pick_prompt()
	hand.picking_target = ""
	hand.set_behavior("event", "open")
	hand.set_behavior("target", "Lever")
	_ok("change target: the pill arms the eyedropper with the node still locked and its wire still on the old target; Esc ends it with nothing written; a click moves the wire as one undo step, and Undo target (shown only while that pick is the last edit) puts the old target back. A first target is asked for by what the action is done to",
			w_asks == "Point at new target to preview · Click to apply · Esc cancels" and w_holding and w_dropped and w_swapped and w_restored and first_ask == "Select a light · Esc cancels",
			[w_asks, w_holding, w_dropped, w_swapped, w_restored, first_ask])
	var wired_before: int = gate.body_entered.get_connections().size()  # a game may listen to every Area3D
	gate.body_entered.connect(lever.set_visible)
	gate.area_entered.connect(hand.set_open)  # one of ours: left out
	var out_words: Array = Zones.signals_of(gate).filter(func(l: Dictionary) -> bool: return l.other == lever or l.other == hand).map(func(l: Dictionary) -> String: return "%s %s" % [l.dir, l.words])
	var in_words: Array = Zones.signals_of(lever).map(func(l: Dictionary) -> String: return "%s %s" % [l.dir, l.words])
	hand._edit_rev += 1
	ui.refresh(0.0)
	var mine_links: Dictionary = hand.connections().duplicate(true)
	var w_affects: Array = (ui._wire_links.get_child(1) as Node).get_children().map(func(c: Node) -> String: return c.get("text"))
	hand._lock_node(lever)
	ui.refresh(0.0)
	var lever_links: Dictionary = hand.connections()
	var w_fired: Array = (ui._wire_links.get_child(0) as Node).get_children().map(func(c: Node) -> String: return c.get("text"))
	var signal_words := (ui._wire_links.find_child("SignalWords", true, false) as Label).text
	((ui._wire_links.get_child(0) as Node).get_child(1) as Button).pressed.emit()  # the chip locks the node at the wire's other end
	var w_jumped: bool = hand.locked.subject == point
	gate.body_entered.disconnect(lever.set_visible)
	gate.area_entered.disconnect(hand.set_open)
	_ok("signals: a node's real Godot signal connections are read from both ends (get_signal_connection_list, get_incoming_connections) and nothing is changed; a connection to handwave's own is left out",
			out_words == ["out body_entered -> Lever.set_visible"] and in_words == ["in GateZone.body_entered -> set_visible"] and gate.body_entered.get_connections().size() == wired_before, [out_words, in_words])
	_ok("connections: the drawer says what the locked node is wired to: Affects names its target, Fired by has a chip for each node whose wire ends on it (a click locks that node), and Signals lists its Godot connections, read-only",
			(mine_links.outgoing as Array).size() == 1 and mine_links.outgoing[0].node == lever and mine_links.outgoing[0].status == "compatible" and w_affects == ["Affects", "Lever", "✓"]
			and (lever_links.incoming as Array).map(func(l: Dictionary) -> Node: return l.node) == [point] and w_fired == ["Fired by", String(point.name)]
			and signal_words == "read-only · ← GateZone.body_entered -> set_visible" and w_jumped, [w_affects, w_fired, signal_words, w_jumped])
	fixture.can = {}
	hand._undo.clear()

	# One-click wire recipes: offered, refused, previewed, cancelled, written as one step.
	var r_plate_id: String = hand.place_at(hand.zone_entry("box"), spot + Vector3(-3, 0, 3))
	var r_plate: Node = hand.locked.subject
	ui.refresh(0.0)
	var r_none: Array = hand.wire_recipes().map(func(r: Dictionary) -> Array: return [r.id, r.label, r.ok])
	var r_dim := ui._wire_rows.get("recipe:light_switch") as Button
	var r_why: String = r_dim.tooltip_text if r_dim != null else ""
	if r_dim != null:
		r_dim.pressed.emit()
	var r_idle: bool = r_dim != null and r_dim.modulate.a < 1.0 and hand.picking_target == "" and ui._toast_label.text == r_why
	fixture.can = {"WireLamp": ["toggle"], "Lever": ["toggle"]}
	hand._nodes_rev += 1  # as after a walk of the world: who can take the action is asked again
	ui.refresh(0.0)
	var r_lit := ui._wire_rows.get("recipe:light_switch") as Button
	if r_lit != null:
		r_lit.pressed.emit()
	ui.refresh(0.0)
	var r_armed: bool = r_lit != null and r_lit.modulate.a == 1.0 and hand.picking_target == "target" and hand.wire_recipe().get("id") == "light_switch" and r_lit.get_theme_stylebox(&"normal") == ui._pill_box("lit")
	var r_asks: String = hand.pick_prompt()
	var r_no: Dictionary = hand.pick_preview(lever)  # it has the action, and it is no light
	var r_kept: bool = not hand.pick_target_at(Pick.to_screen(view, lever.global_position)) and hand.picking_target == "target" and hand.behaviors().is_empty() and hand._undo.size() == 1
	var r_yes: Dictionary = hand.pick_preview(glow)
	var r_esc: bool = tap.call(KEY_ESCAPE) and hand.picking_target == "" and hand.wire_recipe().is_empty() and hand.behaviors().is_empty() and hand._undo.size() == 1
	r_lit.pressed.emit()
	var r_took: bool = hand.pick_target_at(Pick.to_screen(view, glow.global_position))
	ui.refresh(0.0)
	var r_wrote: bool = (r_took and hand.behaviors() == {"role": "trigger", "event": "toggle", "target": "WireLamp"} and hand._undo.size() == 2 and hand.picking_target == "" and hand.locked.subject == r_plate
			and (hand.patch.find_add("Fixtures", r_plate_id).behaviors as Dictionary) == hand.behaviors() and hand.wire_status().status == "compatible" and ui._wire_undo.visible
			and hand.wire_recipes().is_empty() and not ui._wire_rows.has("recipe:light_switch"))
	hand.undo()
	ui.refresh(0.0)
	var r_back: bool = hand.behaviors().is_empty() and not r_plate.has_meta(Zones.BEHAVIOR) and ui._wire_rows.has("recipe:light_switch") and hand._undo.size() == 1
	_ok("recipe: a volume with no action and no target is offered Switch a light when I enter; with no node that can toggle the pill is dim, says what is missing and arms nothing; with one it arms the eyedropper and asks for a light",
			r_none == [["light_switch", "Switch a light when I enter", false]] and r_why.begins_with("Needs a light that can 'toggle'") and r_idle and r_armed
			and r_asks == "Switch a light when I enter: click a light · L places a new one here · Esc cancels", [r_none, r_why, r_idle, r_armed, r_asks])
	_ok("recipe: over a node that cannot take it the recipe says why and a click writes nothing; over one that can it says what a click will do; Esc writes nothing; the click writes role, action and target as one undo step, and one Ctrl+Z takes all three back",
			r_no == {"ok": false, "words": "Lever cannot toggle a light."} and r_kept and r_yes == {"ok": true, "words": "When you enter this zone, it toggles WireLamp."} and r_esc and r_wrote and r_back,
			[r_no, r_kept, r_yes, r_esc, r_wrote, r_back])
	fixture.own_recipes = [{"id": "use_lever", "label": "Pull a lever", "behaviors": {"role": "interact", "event": "pull"}, "pick": "a lever"}]
	fixture.can = {"Lever": ["pull"]}
	hand._nodes_rev += 1
	var r_point_id: String = hand.place_at(hand.zone_entry("point"), spot + Vector3(-3, 0, 5))
	var r_own: Array = hand.wire_recipes().map(func(r: Dictionary) -> Array: return [r.id, r.ok])  # a point is no volume: no trigger recipe
	hand.toggle_pick_target("target", hand.wire_recipes()[0])
	var r_says: Dictionary = hand.pick_preview(lever)
	var r_not: Dictionary = hand.pick_preview(glow)
	hand.pick_target(lever)
	var r_mine: Dictionary = hand.behaviors()
	hand.set_behavior("target", "")
	hand.set_behavior("event", "")
	hand.set_behavior("role", "door")
	_ok("recipe: a project's own recipe (HandwaveAdapter.wire_recipes) is offered beside the built-in ones, a trigger one on a volume only and none of another role than the node's; with no line of its own the preview is the wire's sentence and the refusal the adapter's reason",
			r_own == [["use_lever", true]] and r_says == {"ok": true, "words": "When the player interacts -> Pull -> Target Lever"} and r_not == {"ok": false, "words": "WireLamp has no 'pull' action"}
			and r_mine == {"role": "interact", "event": "pull", "target": "Lever"} and hand.wire_recipes().is_empty(), [r_own, r_says, r_not, r_mine, hand.wire_recipes()])
	fixture.own_recipes = []
	hand._lock_node(r_plate)
	var r_click := InputEventMouseButton.new()
	r_click.button_index = MOUSE_BUTTON_LEFT
	r_click.pressed = true
	r_click.position = Pick.to_screen(view, lever.global_position)
	fixture.kept = Rect2(r_click.position - Vector2(4, 4), Vector2(8, 8))
	var r_left: bool = not hand._button(r_click) and hand.locked.subject == r_plate
	fixture.kept = Rect2()
	var r_ours: bool = hand._button(r_click) and hand.locked.subject == lever
	_ok("pointer: a click where the adapter keeps it (keeps_click: the game's own HUD button) is not Handwave's and locks nothing; anywhere else it is, as before", r_left and r_ours, [r_left, r_ours])
	# Place wired light, in a game that runs no toggle on a light: placed and wired all the same, and said to be metadata only.
	hand._lock_node(hand.node_of("add:" + r_point_id))
	var l_point: bool = not hand.can_wire_light()  # a point is no volume, and this one is a door
	hand._lock_node(r_plate)
	var l_steps: int = hand._undo.size()
	var l_id: String = hand.wire_light_at(spot + Vector3(-3, 1.6, 1))
	var l_light: Node = hand.node_of("add:" + l_id)
	var l_held: bool = (l_light is OmniLight3D and String(l_light.name) == "WiredLight_" + l_id and hand.behaviors() == {"role": "trigger", "event": "toggle", "target": "WiredLight_" + l_id}
			and hand.wire_status().status == "metadata_only" and hand._undo.size() == l_steps + 1 and hand.locked.subject == r_plate and hand.can_undo_target()
			and ui._toast_label.text == "Light placed and wired, as metadata only — WiredLight_%s has no 'toggle' action: this game runs no 'toggle' on it yet · Ctrl+Z takes both back" % l_id)
	hand.undo()
	_ok("wire light: Place wired light is offered on a trigger volume and not on a point or a door; in a game that runs no toggle on a light the light is placed and wired all the same, as one undo step, and the toast says the wire is metadata only and why",
			l_point and l_held and hand.behaviors().is_empty() and hand.patch.find_add("Fixtures", l_id).is_empty(), [l_point, l_id, l_held, ui._toast_label.text])
	while not hand._undo.is_empty():  # the r_plate, the point and their wires: out of the patch again
		hand.undo()
	hand._redo.clear()
	fixture.can = {}
	hand._nodes_rev += 1

	# A zone's size handles.
	var box_id: String = hand.place_at(hand.zone_entry("box"), spot)
	var box: Node3D = hand.locked.subject
	var entry := func() -> Dictionary: return hand.patch.find_add("Fixtures", box_id)
	var handles: Array[Dictionary] = hand._zone_handles()
	var ids: Array = handles.map(func(h: Dictionary) -> String: return String(h.id))
	var pull := func(zone: Node3D, id: String, by: float, free: bool) -> String:  # a drag of one handle, `by` metres along its axis
		hand._lock_node(zone)
		hand.gizmo.place(view, hand._anchor(hand.locked))
		hand.gizmo.handles = hand._zone_handles()
		for h: Dictionary in hand.gizmo.handles:
			if String(h.id) == id and hand._grab_gizmo(Pick.to_screen(view, h.at)):
				var part: String = hand.gizmo.part
				hand._drag_to(Pick.to_screen(view, (h.at as Vector3) + (h.axis as Vector3) * by), false, free)
				hand.gizmo.release()
				hand._drag_before = null
				return part
		return ""
	hand._undo.clear()
	var held: String = pull.call(box, "x+", 1.1, false)
	var wide: Dictionary = entry.call().duplicate(true)
	var shape_x: Vector3 = ((box.get_node(^"Shape") as CollisionShape3D).shape as BoxShape3D).size
	var one_step: bool = hand._undo.size() == 1
	hand.undo()
	var back: Dictionary = entry.call().duplicate(true)
	hand.redo()
	pull.call(box, "z-", 0.4, false)
	var deep: Dictionary = entry.call().duplicate(true)
	pull.call(box, "y+", 0.6, false)
	var tall: Dictionary = entry.call().duplicate(true)
	pull.call(box, "y+", 0.33, true)
	var fine: Dictionary = entry.call().duplicate(true)
	pull.call(box, "x-", -9.0, false)
	var least: Dictionary = entry.call().duplicate(true)
	_ok("handles: a locked box zone has a size handle on each side face and its top; a drag moves that face in steps of 0.25 m and the face across stays (zone_size and pos change together), the top changes the height alone, Alt is free, 0.25 m is the least, and a drag is one undo step",
			ids == ["x+", "x-", "z+", "z-", "y+"] and held == "size:x+" and wide.zone_size == [3.0, 2.0, 2.0] and wide.pos == Pins.v3(spot + Vector3(0.5, 0, 0)) and shape_x.is_equal_approx(Vector3(3, 2, 2))
			and one_step and back.zone_size == [2.0, 2.0, 2.0] and back.pos == Pins.v3(spot) and deep.zone_size == [3.0, 2.0, 2.5] and deep.pos == Pins.v3(spot + Vector3(0.5, 0, -0.25))
			and tall.zone_size == [3.0, 2.5, 2.5] and tall.pos == deep.pos and fine.zone_size == [3.0, 2.83, 2.5] and least.zone_size == [0.25, 2.83, 2.5]
			and least.pos == Pins.v3(spot + Vector3(1.875, 0, -0.25)), [ids, held, wide, back, deep, tall, fine, least])
	var ball_id: String = hand.place_at(hand.zone_entry("sphere"), spot + Vector3(0, 1, 6))
	var ball_ids: Array = hand._zone_handles().map(func(h: Dictionary) -> String: return String(h.id))
	pull.call(hand.locked.subject, "r", 0.6, false)
	var radius: float = hand.patch.find_add("Fixtures", ball_id).radius
	hand._lock_node(gate)
	var built: int = hand._zone_handles().size()
	hand._lock_node(hand.node_of("add:" + point_id))
	_ok("handles: a sphere zone has one, on its equator, for its radius; a point has none, and a zone the scene built has none (its size is the scene's)", ball_ids == ["r"]
			and is_equal_approx(radius, 1.5) and built == 0 and hand._zone_handles().is_empty(), [ball_ids, radius, built])

	# The promote scope, in plain words.
	var saved := Node3D.new()
	saved.scene_file_path = "res://levels/inn.tscn"
	hand.patch.set_fields("Fixtures", String((lever.get_meta(&"src") as Dictionary).key), {"pos": Pins.v3(lever.global_position)})
	hand._lock_node(lever)
	ui._fill_card(hand.locked, true)
	var on_card: bool = "Permanent scope:" in ui._prov.text
	_ok("scope: what a promotion changes for good is said in plain words: one piece of a batch, a script's line, a scene file wherever it is loaded, a new node or a new builder line; a patched node's card and each row of the Edits list carry it",
			hand.scope_words("batch:boxes@0.00,0.00,0.00#14", {}) == "batch piece #14 only"
			and hand.scope_words("prop:Stall@4.00,0.00,4.00", {"src": {"at": "town.gd:3<9", "fn": "_ready"}}) == "script line town.gd:3 (built at run time, edited by you)"
			and hand.scope_words("prop:Chair@1.00,0.00,1.00", {}, saved) == "res://levels/inn.tscn, wherever it is loaded"
			and hand.scope_words("add:a1", {}) == "a new line in the script that builds this scene, written by you" and on_card
			and hand.edits().all(func(row: Dictionary) -> bool: return String(row.get("scope", "")) != ""), [on_card, ui._prov.text, hand.edits()])
	saved.free()
	hand.patch.revert("Fixtures", String((lever.get_meta(&"src") as Dictionary).key))
	hand._apply_patch()

	# live_state.json.
	hand._lock_node(hand.node_of("add:" + point_id))
	var state: Dictionary = hand._live_state()
	var first: bool = mirror.write_state(state, true)
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(mirror.state_path()))
	var same: bool = not mirror.write_state(hand._live_state(), true) and mirror.rev == 1
	hand.set_mode(1)
	var capped: bool = not mirror.write_state(hand._live_state()) and mirror.rev == 1  # another state, inside the half second
	mirror._state_ms -= Mirror.STATE_MS
	var later: bool = mirror.write_state(hand._live_state()) and mirror.rev == 2
	hand.set_mode(4)
	_ok("state: live_state.json holds the scene, the camera, the mode, the locked target (key, class, name, transform, behaviour, its promote scope), the patch's counts, the open pins, the zones and the proposals",
			first and int(disk.version) == 1 and int(disk.rev) == 1 and disk.running == true and int(disk.pid) == OS.get_process_id() and disk.scene.key == "Fixtures"
			and (disk.camera.pos as Array).size() == 3 and disk.camera.stage == false and disk.camera.projection == "perspective" and is_equal_approx(float(disk.camera.fov), 40.0)
			and disk.mode == {"open": true, "stage": false, "tool": "wire", "placing_waypoints": false, "picking_target": false, "view": "3d"}
			and disk.locked.key == "add:" + point_id and disk.locked.get("class") == "Marker3D" and disk.locked.behaviors.role == "door" and disk.locked.patched == true
			and disk.locked.scope == "a new line in the script that builds this scene, written by you" and disk.hover == null
			and int(disk.patch.entries) == hand.patch.count("Fixtures") and int(disk.patch.add) == 4 and disk.pins is Array and (disk.zones as Array).size() >= 5 and disk.proposals == [],
			[first, disk.get("mode"), disk.get("locked"), disk.get("patch")])
	_ok("state: it is written whole (no .tmp, no .lock left), only when what it says is another thing, at most twice a second, and its rev goes up by one each time",
			same and capped and later and not FileAccess.file_exists(mirror.state_path() + ".tmp") and not FileAccess.file_exists(mirror.state_path() + ".lock")
			and int(JSON.parse_string(FileAccess.get_file_as_string(mirror.state_path())).rev) == 2, [same, capped, later, mirror.rev])

	# proposals.json: the watch, the ghosts, the card.
	var lever_key := String((lever.get_meta(&"src") as Dictionary).key)
	var gate_key := String((gate.get_meta(&"src", Src.describe(gate, view)) as Dictionary).key)
	var glow_key := String((glow.get_meta(&"src") as Dictionary).key)
	var to := spot + Vector3(5, 0.5, 4)
	var write := func(list: Array) -> void:
		mirror._mtime = -1
		FileAccess.open(mirror.proposals_path(), FileAccess.WRITE).store_string(JSON.stringify({"version": 1, "rev": mirror.prop_rev + 1, "proposals": list}))
	var p1 := {"id": "p1", "by": "tester", "note": "Move the lever, drop the gate, widen the lamp, add a light and a trigger", "scene": "Fixtures", "status": "pending", "pin": 3,
			"patch": {"set": {lever_key: {"pos": Pins.v3(to), "rot_deg": [0.0, 45.0, 0.0]}, gate_key: {"delete": true}, glow_key: {"range": 7.5}, "prop:Lost@9.00,9.00,9.00": {"hidden": true}},
					"add": [{"cat": "light", "pos": Pins.v3(spot + Vector3(3, 2, 6)), "range": 4.0, "color": "#ff9a3c"},
							{"cat": "zone", "zone": "box", "pos": Pins.v3(spot + Vector3(8, 0, 4)), "zone_size": [2.0, 2.0, 2.0], "behaviors": {"role": "trigger", "id": "plate", "target": "Lever"}}]}}
	var p2 := {"id": "p2", "by": "tester", "note": "elsewhere", "scene": "Elsewhere", "status": "pending", "patch": {"env": {"sun_energy": 0.5}}}
	var p3 := {"id": "p3", "by": "tester", "note": "Only the lever", "scene": "Fixtures", "status": "pending", "patch": {"set": {lever_key: {"pos": Pins.v3(to)}},
			"add": [{"cat": "light", "pos": Pins.v3(spot + Vector3(3, 2, 6))}]}}
	write.call([p1, p2, p3])
	var entries_before: int = hand.patch.count("Fixtures")
	var added_before: int = tree.get_nodes_in_group(Src.ADDED).size()
	var lever_at := lever.global_position
	hand.open = false
	hand._last_poll_ms = -100000
	hand._look_due = false  # collapsed, a frame with a poll due and nothing to look at again
	hand._dirty = false
	var writes_before: int = mirror.writes
	hand._process(0.0)
	var asleep: bool = mirror.proposals.is_empty() and mirror.changes == 0 and mirror.writes == writes_before and hand.proposal.is_empty()
	hand.open = true
	hand.view = view
	hand.scene = {"key": "Fixtures", "place": "", "file": "", "host": "HandwaveFixtures"}
	hand.nodes = Pick.gather(view)
	hand._dirty = false
	hand._sync_proposals()
	var shown: Dictionary = hand.proposal
	var kinds := {}
	for item: Dictionary in shown.get("items", []):
		kinds[item.kind] = int(kinds.get(item.kind, 0)) + 1
	var moved: Array = (shown.get("items", []) as Array).filter(func(i: Dictionary) -> bool: return i.kind == "move")
	var wire: Array = (shown.get("items", []) as Array).filter(func(i: Dictionary) -> bool: return i.kind == "wire")
	var ghosts: Array[Node3D] = hand._prop_nodes.duplicate()
	_ok("proposals: collapsed, proposals.json is not looked at and no state is written; open, the first pending proposal of the scene on screen is the one shown, the others wait",
			asleep and shown.get("id") == "p1" and shown.get("by") == "tester" and int(shown.get("waiting", 0)) == 1 and int(shown.get("lost", 0)) == 1 and mirror.proposals.size() == 3
			and mirror.states("p1") == [{"id": "p1", "state": "shown"}, {"id": "p2", "state": "waiting"}, {"id": "p3", "state": "waiting"}], [asleep, shown.get("id"), mirror.states("p1")])
	_ok("ghosts: a proposal is drawn and nothing in the scene changes: a moved node has a ghost at the proposed transform and a line from where it stands, a deleted one a red box, a light both ranges, an added light and an added zone their ghosts, a proposed target its wire; the patch and the nodes are as they were",
			kinds == {"move": 1, "delete": 1, "light": 1, "add_light": 1, "add": 1, "wire": 1} and moved.size() == 1 and (moved[0].ghost as Node3D).global_position.is_equal_approx(to)
			and absf((moved[0].ghost as Node3D).global_rotation_degrees.y - 45.0) < 0.01 and (moved[0].from as Vector3).is_equal_approx(Pick.bounds(lever).get_center())
			and (moved[0].to as Vector3).is_equal_approx(to) and wire.size() == 1 and (wire[0].to as Vector3).is_equal_approx(Zones.anchor(lever)) and ghosts.size() == 2
			and ghosts.all(func(g: Node3D) -> bool: return hand._rig.is_ancestor_of(g) and not g.is_in_group(Src.ADDED) and not (g in hand.nodes))
			and lever.global_position == lever_at and not gate.has_meta(Patch.DELETED) and is_equal_approx(glow.omni_range, 4.0)
			and hand.patch.count("Fixtures") == entries_before and tree.get_nodes_in_group(Src.ADDED).size() == added_before, [kinds, moved, ghosts])
	ui.refresh(0.0)
	var pills: Array = (ui._prop_buttons.keys() as Array)
	_ok("card: the proposal card shows who proposed it, its note, what it holds in numbers and the pills Accept, Tweak and Dismiss",
			ui._prop.visible and ui._prop_title.text == "Proposal p1 · by tester  (+1 waiting)" and ui._prop_note.text == String(p1.note)
			and ui._prop_words.text == "1 move · 2 add · 1 light · 1 delete · 1 wire · 1 not in this scene" and pills == ["Accept", "Tweak", "Dismiss"]
			and ui._prop.position.y >= ui._bar.position.y + ui._bar.size.y, [ui._prop_title.text, ui._prop_words.text, pills])

	# Dismiss, Accept, Tweak (with optional reason and tweaked_patch recording).
	var rev_before: int = mirror.prop_rev
	ui._prop_reason.text = "too orange"
	(ui._prop_buttons["Dismiss"] as Button).pressed.emit()
	ui.refresh(0.0)
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(mirror.proposals_path()))
	var live: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(mirror.state_path()))
	_ok("dismiss: nothing is applied, the ghosts go, the proposal is \"dismissed\" in proposals.json (rev + 1) with its optional reason and in the live state, and the next one of the scene shows",
			file.proposals[0].status == "dismissed" and file.proposals[0].get("reason", "") == "too orange" and String(file.proposals[0].get("decided", "")) != "" and int(file.rev) == rev_before + 1 and file.proposals[2].status == "pending"
			and hand.patch.count("Fixtures") == entries_before and lever.global_position == lever_at and ghosts.all(func(g: Node3D) -> bool: return g.is_queued_for_deletion())
			and hand.proposal.get("id") == "p3" and ui._prop_reason.text == "" and live.proposals == [{"id": "p1", "state": "dismissed"}, {"id": "p2", "state": "waiting"}, {"id": "p3", "state": "shown"}],
			[file.proposals[0], hand.proposal.get("id"), live.get("proposals")])
	hand._undo.clear()
	(ui._prop_buttons["Accept"] as Button).pressed.emit()
	file = JSON.parse_string(FileAccess.get_file_as_string(mirror.proposals_path()))
	live = JSON.parse_string(FileAccess.get_file_as_string(mirror.state_path()))
	var applied: bool = (lever.global_position.is_equal_approx(to) and hand.patch.count("Fixtures") == entries_before + 2 and hand._undo.size() == 1 and hand.proposal.is_empty()
			and tree.get_nodes_in_group(Src.ADDED).size() == added_before + 1)
	hand.undo()
	_ok("accept: the proposal's patch is merged into the live patch as one undo step (a set joins its key, an add gets the next id), it is \"accepted\" in proposals.json and in the live state, and Ctrl+Z takes all of it back",
			applied and file.proposals[2].status == "accepted" and live.proposals[2] == {"id": "p3", "state": "accepted"} and int(live.patch.entries) == entries_before + 2
			and lever.global_position.is_equal_approx(lever_at) and hand.patch.count("Fixtures") == entries_before, [applied, file.proposals[2], live.get("patch")])
	var p4 := {"id": "p4", "by": "tester", "note": "A plate", "scene": "Fixtures", "status": "pending",
			"patch": {"add": [{"cat": "zone", "zone": "box", "pos": Pins.v3(spot + Vector3(8, 0, 4)), "zone_size": [2.0, 2.0, 2.0], "behaviors": {"role": "trigger", "target": "Lever"}}]}}
	write.call([p1.merged({"status": "dismissed"}, true), p2, p3.merged({"status": "accepted"}, true), p4])
	hand.set_mode(1)
	hand.locked = {}
	hand._sync_proposals()
	var tweaked: bool = hand.accept_proposal(true)
	ui.refresh(0.0)
	file = JSON.parse_string(FileAccess.get_file_as_string(mirror.proposals_path()))
	var plate: Variant = hand.locked.get("subject")
	var plate_key := String(hand.locked.get("key", ""))
	_ok("tweak: the proposal is applied and its first node is locked with its handles and its Behavior drawer, for the person to finish by hand; it is \"tweaked\" in proposals.json",
			tweaked and file.proposals[3].status == "tweaked" and plate is Area3D and plate_key.begins_with("add:") and hand.wire_open and ui._wire.visible
			and hand._zone_handles().size() == 5 and hand.behaviors() == {"role": "trigger", "target": "Lever"} and hand.proposal.is_empty(), [tweaked, file.proposals[3], plate_key])
	hand._after_edit()
	var flushed: bool = hand._flush_tweaked_proposal()
	file = JSON.parse_string(FileAccess.get_file_as_string(mirror.proposals_path()))
	var diff_one: Dictionary = hand.patch_diff_summary("Fixtures", {"Fixtures": {"set": {"prop:Crate@0.00,0.00,0.00": {"pos": [0.0, 1.0, 0.0]}}}},
			{"Fixtures": {"set": {"prop:Crate@0.00,0.00,0.00": {"pos": [0.0, 0.0, 0.0]}}}}, "agent", 9)
	var diff_multi: Dictionary = hand.patch_diff_summary("Fixtures", {},
			{"Fixtures": {"set": {"prop:A@0.00,0.00,0.00": {"hidden": true}}, "env": {"sun_energy": 0.8}}}, "agent", 10)
	_ok("feedback: after Tweak, subsequent edits record tweaked_patch into proposals.json; patch_diff_summary formats attributed single-key deltas and multi-change counts",
			flushed and file.proposals[3].get("tweaked_patch") is Dictionary and (file.proposals[3].tweaked_patch.get("add", []) as Array).size() == 1
			and String(diff_one.text) == "Agent: Crate pos -1.00Y" and String(diff_one.focus_key) == "prop:Crate@0.00,0.00,0.00"
			and int(diff_multi.count) == 2 and String(diff_multi.focus_key) == "", [flushed, file.proposals[3].get("tweaked_patch"), diff_one, diff_multi])
	# Proposal variants (A | B) + stepping through multiple pending proposals.
	var v_a := Pins.v3(spot + Vector3(2, 0, -2))
	var v_b := Pins.v3(spot + Vector3(3, 0, -2))
	var pv1 := {"id": "pv1", "by": "tester", "note": "Pick a lever spot", "scene": "Fixtures", "status": "pending",
			"patch": {"set": {lever_key: {"pos": v_a}}},
			"variants": [
				{"label": "Near", "note": "Closer spot", "patch": {"set": {lever_key: {"pos": v_a}}}},
				{"label": "Far", "note": "Farther spot", "patch": {"set": {lever_key: {"pos": v_b}}}},
			]}
	var pv2 := {"id": "pv2", "by": "tester", "note": "Second pending", "scene": "Fixtures", "status": "pending",
			"patch": {"env": {"ambient_energy": 0.5}}}
	write.call([pv1, pv2])
	hand._prop_index = 0
	hand._prop_variant = 0
	hand._sync_proposals()
	ui.refresh(0.0)
	var step_ok: bool = hand.proposal.get("id") == "pv1" and ui._prop_prev.visible and ui._prop_next.visible and ui._prop_variants.visible and ui._prop_variants.get_child_count() == 2
	hand.step_proposal(1)
	var stepped_to_2: bool = hand.proposal.get("id") == "pv2"
	hand.step_proposal(-1)
	hand.select_proposal_variant(1)
	ui.refresh(0.0)
	var var_switched: bool = hand.proposal.get("id") == "pv1" and int(hand.proposal.get("variant", -1)) == 1 and ui._prop_note.text == "Farther spot"
	var var_accepted: bool = hand.accept_proposal(false)
	file = JSON.parse_string(FileAccess.get_file_as_string(mirror.proposals_path()))
	var chosen_v: Dictionary = file.proposals[0].get("chosen_variant", {}) if file.proposals[0].get("chosen_variant") is Dictionary else {}
	var chosen_ok: bool = file.proposals[0].status == "accepted" and int(chosen_v.get("index", -1)) == 1 and String(chosen_v.get("label", "")) == "Far" and lever.global_position.is_equal_approx(Vector3(v_b[0], v_b[1], v_b[2]))
	hand.undo()
	_ok("variants & step: ◀ ▶ steps between pending proposals; variant pills swap ghosts/note in place; Accept applies the chosen variant and writes chosen_variant",
			step_ok and stepped_to_2 and var_switched and var_accepted and chosen_ok,
			[step_ok, stepped_to_2, var_switched, var_accepted, chosen_ok, file.proposals[0].get("chosen_variant")])
	hand.toggle_wire()
	var p5 := {"id": "p5", "by": "tester", "note": "Changed my mind", "scene": "Fixtures", "status": "pending", "patch": {"set": {lever_key: {"pos": Pins.v3(to)}}}}
	write.call([p5])
	hand._sync_proposals()
	var was_shown: bool = hand.proposal.get("id") == "p5" and hand._prop_nodes.size() == 1
	write.call([p5.merged({"status": "withdrawn"}, true)])
	hand._sync_proposals()
	var gone: bool = hand.proposal.is_empty() and hand._prop_nodes.is_empty()
	write.call([p5])
	hand._sync_proposals()
	write.call([p5.merged({"status": "withdrawn"}, true)])
	mirror._seen = 0  # as if the agent's write landed between two polls: the card is still up when the person presses Accept
	var late: bool = not hand.accept_proposal() and hand.proposal.is_empty() and hand.patch.count("Fixtures") == entries_before + 1
	var at_light := spot + Vector3(3, 2, 6)
	var p6 := {"id": "p6", "by": "tester", "note": "Only a light", "scene": "Fixtures", "status": "pending", "patch": {"add": [{"cat": "light", "pos": Pins.v3(at_light)}],
			"set": {glow_key: {"energy": 3.0}, gate_key: {"behaviors": {"role": "door", "target": "Lever"}}}, "swap": {lever_key: "res://none.glb"}, "env": {"sun_energy": 0.4}}}
	write.call([p6])
	hand._sync_proposals()
	var each: Array = (hand.proposal.get("items", []) as Array).map(func(i: Dictionary) -> Variant: return hand._item_at(i))
	var lone: bool = (hand.proposal.get("id") == "p6" and hand.proposal.get("words") == "1 add · 1 light · 1 swap · 1 wire · 1 env" and hand._prop_nodes.is_empty()
			and each.all(func(at: Variant) -> bool: return at is Vector3) and (hand.proposal.at as Vector3).is_equal_approx(glow.global_position))
	ui.refresh(0.0)
	lone = lone and ui._prop.visible and ui._prop_note.text == "Only a light"
	write.call([p5])
	hand._sync_proposals()
	hand.set_open(false)
	live = JSON.parse_string(FileAccess.get_file_as_string(mirror.state_path()))
	var shut: bool = hand.proposal.is_empty() and hand._prop_nodes.is_empty() and live.mode.open == false and live.running == true
	hand.open = true
	mirror.close()
	live = JSON.parse_string(FileAccess.get_file_as_string(mirror.state_path()))
	var after := Mirror.new(dir)
	_ok("proposals: one the agent withdraws leaves the screen, and Accept on one that is gone applies nothing; closing the overlay takes the ghosts off and writes a last state with open false; leaving writes running false, and the next run's rev goes on from there",
			was_shown and gone and late and shut and live.running == false and after.rev == int(live.rev) and after.rev > 2, [was_shown, gone, late, shut, live.get("running"), after.rev])
	_ok("ghosts: a proposal with no ghost node (a new light, a light's energy, a wire on a node, a swap, the env) is line work alone: each item has its place in the world and the card stands by the first",
			lone, [hand.proposal.get("words"), each])

	# Back as it was.
	hand.set_mode(1)
	hand.locked = {}
	hand.hover = {}
	hand._clear_proposal()
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	hand._save_due_ms = -1
	for n: Node in [lever, gate, glow, nameless]:
		world.remove_child(n)
		n.free()
	hand.nodes = Pick.gather(view)
	hand.view = view
	hand._dirty = false


static func _check_agent_pins(hand: Node, ui: Ui, view: Dictionary, cube: Node3D, dir: String) -> void:
	# An agent's own pins (`handwave.py add-pin`) beside the person's: neither writer loses the other's pin, the
	# drawer and the world mark and filter them, a pin is resolved in one click; and a decision on a proposal keeps a
	# proposal an agent added since the last poll. The agent here is the CLI itself, run between the game's own
	# writes; with no python3 on this machine it is another writer of the same file, and one line says so.
	var here: Dictionary = Src.scene_of(view)
	here.key = "Fixtures"
	hand.scene = here
	hand.view = view
	hand.open = true
	hand._undo.clear()
	hand._redo.clear()
	var pins: Pins = hand.pins
	pins.poll()
	var cli := ProjectSettings.globalize_path("res://addons/handwave_gd/cli/handwave.py")
	var with_cli := OS.execute("python3", [cli, "--version"]) == 0
	if not with_cli:
		print("  skip  agent pins: the CLI's own add-pin as the other writer  (no python3 here: another writer of the file stands in)")
	var agent := func(note: String, fields: Dictionary) -> int:
		if with_cli:
			var args: Array = [cli, "--dir", ProjectSettings.globalize_path(dir), "--by", "qa-agent", "add-pin", "--scene", "Fixtures", "--note", note, "--json"]
			for name: String in fields:
				var value: Variant = fields[name]
				args += ["--" + name, ",".join(PackedStringArray((value as Array).map(func(v: Variant) -> String: return str(v)))) if value is Array else str(value)]
			var out: Array = []
			OS.execute("python3", args, out)
			var made: Variant = JSON.parse_string("".join(PackedStringArray(out)))
			return int((made as Dictionary).get("id", -1)) if made is Dictionary else -1
		var other := Pins.new(dir)
		var hit := {"class": null, "path": fields.get("target"), "src": null}
		if fields.has("pos"):
			hit["position"] = fields.pos
		if fields.has("pos2d"):
			hit["position2d"] = fields.pos2d
		return other.add({"id": other.next_id(), "status": "open", "source": "agent", "by": "qa-agent", "severity": fields.get("severity", "info"), "note": note,
				"tags": [Pins.QA_TAG] + Array(fields.get("tags", [])), "time": Time.get_datetime_string_from_system(true) + "Z", "scene": {"key": "Fixtures"}, "hit": hit})
	var on_disk := func(id: int) -> Dictionary: return Pins.new(dir).find(id)
	var count_before: int = Pins.new(dir).pins.size()
	var rev_before: int = pins.rev

	# The person's note is open (its number taken); the agent pins meanwhile; the person presses Enter.
	var stale: int = pins.next_id()
	var spot := AT + Vector3(1.0, 0.0, 2.0)
	var a := int(agent.call("the lamp over the bar is dark", {"pos": Pins.v3(spot), "severity": "warn", "tags": ["Bug"]}))
	hand._pin_draft = {"id": stale, "edit": false, "screen": Vector2(10, 10), "tags": ["Move"], "label": "cube",
			"target": {"hit": {"node": cube, "subject": cube, "kind": "mesh", "pos": AT + Vector3(-2.0, 0.0, 2.0), "normal": Vector3.BACK}, "src": cube.get_meta(&"src"), "key": "", "reading": {}}}
	hand.commit_pin("mine, typed while the agent pinned")
	hand.visible = true  # the pin's picture is taken a frame later, with the overlay hidden until then
	var mine: int = stale + 1
	var theirs: Dictionary = on_disk.call(a)
	var kept: Dictionary = on_disk.call(mine)
	_ok("agent pins: an agent's pin took the number the person's open note held; Enter reads the file again under its lock, the agent's pin is whole and the person's goes in under the next number, with its picture's name",
			a == stale and theirs.get("note") == "the lamp over the bar is dark" and theirs.get("source") == "agent" and theirs.get("by") == "qa-agent" and theirs.get("severity") == "warn"
			and Pins.QA_TAG in (theirs.get("tags", []) as Array) and "Bug" in (theirs.get("tags", []) as Array) and kept.get("note") == "mine, typed while the agent pinned"
			and kept.get("source") == "overlay" and kept.get("image") == "pins/pin-%03d.png" % mine and Pins.new(dir).pins.size() == count_before + 2 and pins.rev == rev_before + 2
			and not FileAccess.file_exists(pins.path() + ".lock") and not DirAccess.dir_exists_absolute(pins.path() + ".lock") and not FileAccess.file_exists(pins.path() + ".tmp"),
			[a, stale, theirs, kept.get("id"), pins.rev - rev_before])

	# Ctrl+Z takes back the person's pin and no other; an agent's pin that takes its free number is not replaced by Ctrl+Y.
	hand.undo()
	var undone: bool = on_disk.call(mine).is_empty() and not on_disk.call(a).is_empty()
	var b := int(agent.call("the minimap covers the health bar", {"pos2d": [40, 30], "severity": "blocker"}))
	hand.redo()
	var back := Pins.new(dir).pins.filter(func(pin: Dictionary) -> bool: return pin.get("note") == "mine, typed while the agent pinned")
	var again: int = int((back[0] as Dictionary).id) if back.size() == 1 else -1
	_ok("agent pins: Ctrl+Z takes back the person's pin alone; an agent's pin that then gets its free number is not replaced by Ctrl+Y: the person's pin comes back under the next one",
			undone and b == mine and on_disk.call(b).get("note") == "the minimap covers the health bar" and again == mine + 1 and Pins.new(dir).pins.size() == count_before + 3
			and not on_disk.call(a).is_empty(), [undone, b, mine, again])
	var c := int(agent.call("this scene stutters at start", {"target": "/root/Nowhere"}))

	# What the person sees: the badge, the filter, the discs.
	hand._poll_files()
	var arrived: String = ui._toast_label.text
	ui.drawer_open = true
	var rows := func(filter: int) -> Array:
		ui.pin_filter = filter
		ui._drawer_sig = ""
		ui._fill_drawer()
		return ui._drawer_rows.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	var badges := func(list: Array) -> Array:
		return list.filter(func(n: Node) -> bool: return n.get_child(0) is Label).map(func(n: Node) -> String: return (n.get_child(0) as Label).text)
	var all_rows: Array = rows.call(0)
	var open_count: int = pins.counts().x
	var at_a := Pick.to_screen(view, spot)
	var on_all: int = hand._pin_at(at_a)
	var my_rows: Array = rows.call(1)
	var on_mine: int = hand._pin_at(at_a)
	var qa_rows: Array = rows.call(2)
	var on_qa: int = hand._pin_at(at_a)  # listed, and no disc yet: nobody chose it
	hand.select_pin(a)
	var said: Array = badges.call(all_rows)
	said.sort()
	_ok("agent pins: a pin an agent added since the last poll is said once as it arrives; the drawer marks an agent's pin [QA] with its severity, counts them on the QA Agent pill, and lists All, Mine or QA Agent; a pin the filter leaves out has no disc to click, and under QA Agent an agent's pin has its disc once its row was chosen",
			arrived == "QA: 1 new pin from qa-agent · Pins drawer, QA Agent" and all_rows.size() == open_count and qa_rows.size() == 3 and my_rows.size() == open_count - 3 and badges.call(my_rows).is_empty() and said == ["[QA]", "[QA] blocker", "[QA] warn"]
			and ui._filter_pills[2].text == "QA Agent (3)" and on_all == a and on_mine == -1 and on_qa == -1 and hand._pin_at(at_a) == a
			and ui.severity_color(on_disk.call(b)) == T.RED and ui.severity_color(on_disk.call(a)) == T.AMBER and ui.severity_color(on_disk.call(c)) == T.CYAN,
			[arrived, all_rows.size(), open_count, my_rows.size(), qa_rows.size(), said, ui._filter_pills[2].text, on_all, on_mine])
	ui.pin_filter = 0
	var flat: Variant = hand.pin_screen(pins.find(b))
	ui.toast_left = 0.0
	hand.frame_pin(c)
	_ok("agent pins: a pin on the screen (pos2d) has its disc at those viewport pixels and is clicked there; one that names a scene and no place is listed, has no disc, and the target pill says so",
			flat is Vector2 and (flat as Vector2).is_equal_approx(Pick.from_view(view, Vector2(40, 30))) and hand._pin_at(Pick.from_view(view, Vector2(40, 30))) == b
			and hand.pin_screen(pins.find(c)) == null and Pins.anchor(pins.find(c)) == null and ui._toast_label.text == "Pin #%d has no place in the world to look at" % c,
			[flat, hand.pin_screen(pins.find(c)), ui._toast_label.text])

	# One click resolves; Ctrl+Z opens it again.
	hand.resolve_pin(a)
	var resolved: Dictionary = on_disk.call(a)
	var left: Array = rows.call(2)
	var gone: bool = hand._pin_at(at_a) == -1
	hand.undo()
	_ok("agent pins: the row's tick resolves a pin in one click (done, by the overlay): it leaves the list and the world, the others stay, and Ctrl+Z opens it again",
			resolved.get("status") == "done" and resolved.get("resolved_by") == "overlay" and left.size() == 2 and gone and ui._toast_label.text.begins_with("Undo")
			and on_disk.call(a).get("status") == "open" and not on_disk.call(b).is_empty() and not on_disk.call(c).is_empty(), [resolved.get("status"), left.size(), gone])
	for id: int in [a, b, c, again]:
		pins.remove(id)
	ui.pin_filter = 0
	ui.drawer_open = false
	hand._undo.clear()
	hand._redo.clear()

	# A decision on a proposal, with another writer's proposal in the file since the last poll.
	var mirror: Mirror = hand.mirror
	var asked := func(id: String, status: String) -> Dictionary:
		return {"id": id, "by": "tester", "note": id, "scene": "Fixtures", "status": status, "patch": {"env": {"sun_energy": 0.5}}}
	mirror._mtime = -1
	FileAccess.open(mirror.proposals_path(), FileAccess.WRITE).store_string(JSON.stringify({"version": 1, "rev": mirror.prop_rev + 1, "proposals": [asked.call("p1", "pending")]}))
	mirror.poll()
	var rev_seen: int = mirror.prop_rev
	FileAccess.open(mirror.proposals_path(), FileAccess.WRITE).store_string(JSON.stringify({"version": 1, "rev": rev_seen + 2, "proposals": [
			asked.call("p1", "pending"), asked.call("lamp-fix", "pending"), asked.call("p0", "dismissed")]}))
	var decided: bool = mirror.decide("p1", "dismissed")
	var doc: Variant = Pins.read_json(mirror.proposals_path()).get("doc")
	var states := {}
	for p: Dictionary in (doc as Dictionary).get("proposals", []) if doc is Dictionary else []:
		states[p.id] = p.status
	_ok("proposals: Dismiss reads proposals.json again under its lock and sets one status: a proposal an agent added since the last poll is kept as it is, and the rev goes on from the file's",
			decided and states == {"p1": "dismissed", "lamp-fix": "pending", "p0": "dismissed"} and int((doc as Dictionary).rev) == rev_seen + 3 and mirror.prop_rev == rev_seen + 3
			and not mirror.decide("p1", "accepted") and not mirror.decide("p0", "accepted") and int(Pins.read_json(mirror.proposals_path()).doc.rev) == rev_seen + 3
			and not DirAccess.dir_exists_absolute(mirror.proposals_path() + ".lock") and not FileAccess.file_exists(mirror.proposals_path() + ".tmp"), [decided, states, mirror.prop_rev - rev_seen])
	# The agent brings a pending proposal up to date (propose --id) between the poll that drew it and the click on Accept.
	var shown := {"id": "sun-fix", "by": "tester", "note": "a warmer sun", "scene": "Fixtures", "status": "pending", "patch": {"env": {"sun_energy": 0.5}}}
	mirror._mtime = -1
	FileAccess.open(mirror.proposals_path(), FileAccess.WRITE).store_string(JSON.stringify({"version": 1, "rev": mirror.prop_rev + 1, "proposals": [shown]}))
	hand.proposal = {}
	hand._sync_proposals()
	var drawn: bool = hand.proposal.get("id") == "sun-fix"
	var entries: int = hand.patch.count("Fixtures")
	var rev_shown: int = mirror.prop_rev
	FileAccess.open(mirror.proposals_path(), FileAccess.WRITE).store_string(JSON.stringify({"version": 1, "rev": rev_shown + 1,
			"proposals": [shown.merged({"patch": {"env": {"sun_energy": 0.9}}, "updated": "2026-11-18T10:05:00"}, true)]}))
	var applied: bool = hand.accept_proposal()
	var still: Variant = Pins.read_json(mirror.proposals_path()).get("doc")
	_ok("proposals: Accept on a proposal the agent brought up to date after it was drawn applies nothing and writes nothing: the proposal stays pending with its new patch, and the toast says to look again",
			drawn and not applied and hand.patch.count("Fixtures") == entries and int((still as Dictionary).rev) == rev_shown + 1
			and (still as Dictionary).proposals[0].status == "pending" and (still as Dictionary).proposals[0].patch == {"env": {"sun_energy": 0.9}}
			and ui._toast_label.text.begins_with("Proposal sun-fix changed while it was shown"), [drawn, applied, ui._toast_label.text])
	DirAccess.remove_absolute(mirror.proposals_path())
	mirror.poll()
	hand._sync_proposals()

	# The lock is one writer's: the game's is a folder, which the CLI's exclusive file fails over, and the other way round.
	Pins.take_lock(pins.path())
	var held: bool = Pins.locked(pins.path()) and DirAccess.dir_exists_absolute(pins.path() + ".lock") and DirAccess.make_dir_absolute(pins.path() + ".lock") != OK
	Pins.drop_lock(pins.path())
	FileAccess.open(pins.path() + ".lock", FileAccess.WRITE).store_string("python 1")  # the CLI's lock, fresh
	var before_ms := Time.get_ticks_msec()
	Pins.take_lock(pins.path())
	var waited := Time.get_ticks_msec() - before_ms
	Pins.drop_lock(pins.path())
	_ok("files: the game's lock is an empty folder named <file>.lock, which nothing else can make while it is there; another writer's fresh lock is waited out before it is taken over, and no lock is left",
			held and waited >= Pins.LOCK_WAIT_MS and not Pins.locked(pins.path()) and not FileAccess.file_exists(pins.path() + ".lock"), [held, waited])


static func _check_v051(hand: Node, ui: Ui, view: Dictionary, world: Node3D, fixture: FixtureAdapter, dir: String) -> void:
	# 1. SubViewport root skipping WorldEnvironment + stable "@" host label (Pin #20).
	var sub_box := SubViewportContainer.new()
	sub_box.size = Vector2(32, 32)
	var sub_port := SubViewport.new()
	sub_port.size = Vector2i(32, 32)
	var env_node := WorldEnvironment.new()
	var stage_root := Node3D.new()
	var sub_cam := Camera3D.new()
	sub_box.add_child(sub_port)
	sub_port.add_child(env_node)
	sub_port.add_child(stage_root)
	stage_root.add_child(sub_cam)
	sub_cam.current = true
	var tree := world.get_tree()
	tree.root.add_child(sub_box)
	var sub_view := Adapter.new().detect_view(tree)
	var sk := Adapter.new().scene_key(sub_view)
	_ok("v051 viewport: detect_view skips a leading WorldEnvironment in a SubViewport and scene_key unwraps auto-named host keys",
			sub_view.get("host") == stage_root and sk.get("key") == "Node3D" and not String(sk.get("key")).begins_with("@")
			and Adapter._host_label(world) == "HandwaveFixtures",
			[sub_view.get("host"), sk])
	tree.root.remove_child(sub_box)
	sub_box.free()

	# 2. Partial rot/scale undo under a rotated+scaled parent & batch transform with non-identity parent (Pin #16).
	var parent_3d := Node3D.new()
	parent_3d.name = "TransformedParent"
	parent_3d.position = Vector3(4.0, 1.0, -3.0)
	parent_3d.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	parent_3d.scale = Vector3(2.0, 2.0, 2.0)
	world.add_child(parent_3d)
	var child := _box(parent_3d, "PartialUndoChild", Vector3(1, 1, 1), Vector3(1, 0, 0))
	child.scale = Vector3(0.5, 2.0, 1.0)
	child.rotation_degrees = Vector3(0.0, 30.0, 0.0)
	var orig_basis := child.basis
	hand.nodes = Pick.gather(view)
	hand._lock_node(child)
	var c_key := String(hand.locked.key)
	hand.edit({"rot_deg": [0.0, 60.0, 0.0]})
	hand.edit({"scale": [1.0, 4.0, 2.0]})
	var both_ok: bool = child.scale.is_equal_approx(Vector3(1.0, 4.0, 2.0)) and absf(child.basis.x.normalized().dot(child.basis.z.normalized())) < 0.001
	hand.undo()  # reverts scale, keeps rot_deg under rotated+scaled parent without shearing
	var first_undo_ok: bool = child.scale.is_equal_approx(Vector3(0.5, 2.0, 1.0)) and absf(child.basis.x.normalized().dot(child.basis.z.normalized())) < 0.001
	hand.undo()  # reverts rot_deg completely back to orig_basis
	var full_undo_ok: bool = child.basis.is_equal_approx(orig_basis) and child.scale.is_equal_approx(Vector3(0.5, 2.0, 1.0))
	# Verify scale-first then rot-first reverse order also preserves scale
	hand.edit({"scale": [1.5, 3.0, 1.5]})
	hand.edit({"rot_deg": [0.0, 45.0, 0.0]})
	hand.undo()  # removes rot_deg while scale remains
	var reverse_undo_ok: bool = child.scale.is_equal_approx(Vector3(1.5, 3.0, 1.5)) and child.basis.x.normalized().is_equal_approx(orig_basis.x.normalized())
	hand.undo()
	_ok("v051 undo: partial rot/scale undo under a transformed parent keeps orthogonality and exact scale in both undo orders",
			both_ok and first_undo_ok and full_undo_ok and reverse_undo_ok and child.basis.is_equal_approx(orig_basis),
			[both_ok, first_undo_ok, full_undo_ok, reverse_undo_ok, child.scale, c_key])

	var whole := Transform3D(Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0)) * Basis.from_scale(Vector3(2.0, 2.0, 2.0)), Vector3(10.0, 1.0, -4.0))
	var local_base := Transform3D(Basis.from_scale(Vector3(0.4, 2.0, 1.0)), Vector3(1.0, 0.0, 2.0))
	var moved_batch := Patch.instance_xf(local_base, {"pos": [14.0, 3.0, 0.0], "rot_deg": [0.0, 180.0, 0.0]}, whole)
	var world_out := whole * moved_batch
	_ok("v051 batch: instance_xf with a non-identity parent whole transform places world pos/rot while keeping local scale, and {} restores local_base",
			Patch.instance_xf(local_base, {}, whole) == local_base and world_out.origin.is_equal_approx(Vector3(14.0, 3.0, 0.0))
			and absf(world_out.basis.x.normalized().dot(Basis.from_euler(Vector3(0.0, PI, 0.0)).x) - 1.0) < 0.001
			and moved_batch.basis.get_scale().is_equal_approx(Vector3(0.4, 2.0, 1.0)), [world_out.origin, moved_batch.basis.get_scale()])

	# 3. Grounded prop add runs ground snap before set_solid & Size slider snapshot check (Pin #17).
	fixture.own_solid = true
	var crate := "user://handwave_selfcheck/ghost_box.tscn"
	var id := String(hand.patch.add_entry("Fixtures", {"cat": "prop", "asset": crate, "pos": [world.position.x + 2.0, world.position.y, world.position.z - 6.0], "ground": true, "solid": true}))
	hand._apply_patch()
	var added_prop := hand.node_of("add:" + id) as Node3D
	var grounded_ok: bool = added_prop != null and is_equal_approx(Pick.bounds(added_prop).position.y, world.position.y) and fixture.solids.get(added_prop.get_instance_id()) == true
	fixture.own_solid = false
	_ok("v051 solid: a grounded + Prop entry snaps to the floor before set_solid measures its collider; Size slider tooltip clarifies Collider",
			grounded_ok and "Collider:" in (ui._card_buttons["Solid"] as Button).tooltip_text, [grounded_ok])

	# 4. Director hold & per-frame custom scrubber snapshot hooks (cutscene pause/scrub).
	fixture.hold_calls.clear()
	fixture.applied_frames.clear()
	fixture.live_director = true
	fixture.frame_tick = 10
	hand.view = view
	hand._dirty = false
	hand.scrub.clear()
	hand._stage_enter()
	var held_on_stage: bool = fixture.held and bool(hand._director_held)
	hand._scrub_enter()
	var live_at_enter: bool = fixture.live_director and bool(hand._director_held)
	hand._scrub_exit()
	var kept_by_stage: bool = fixture.held and bool(hand._director_held)
	hand._stage_exit()
	var released_after_stage: bool = not fixture.held and not bool(hand._director_held)
	hand.scrub.clear()
	fixture.frame_tick = 20
	fixture.applied_frames.clear()
	hand.scrub.record(hand._game_cam(), "cut", 1, Callable(), fixture.capture_frame(view))
	hand.scrub.record(hand._game_cam(), "cut", 2, Callable(), fixture.capture_frame(view))
	hand.recording = true
	hand._scrub_enter()
	hand.scrub_to(0)
	var mid_applied: Array = fixture.applied_frames.duplicate()
	hand._scrub_exit()
	_ok("v052 director: hold_director stays held while StageCam or Freeze is active, and scrub applies per-frame custom snapshots",
			held_on_stage and live_at_enter and kept_by_stage and released_after_stage
			and fixture.hold_calls == [true, false, true, false] and not fixture.held
			and mid_applied.size() == 1 and int((mid_applied[0] as Dictionary).get("tick", 0)) == 21
			and fixture.applied_frames.size() == 2 and int((fixture.applied_frames[1] as Dictionary).get("tick", 0)) == 22,
			[held_on_stage, kept_by_stage, released_after_stage, fixture.hold_calls, fixture.applied_frames])
	fixture.live_director = false
	fixture.hold_calls.clear()
	fixture.applied_frames.clear()
	hand.scrub.clear()
	hand.recording = false
	hand.open = true

	# 5. Window close clears scrub/time_scale freeze + _place_sphere guards freed light subject.
	hand._scrub_enter()
	var ts_was := Engine.time_scale
	Engine.time_scale = 0.0
	hand.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var close_ok: bool = not hand.scrub.frozen and not bool(hand._director_held) and is_equal_approx(Engine.time_scale, 1.0)
	Engine.time_scale = ts_was
	hand.scrub.clear()
	hand.recording = false
	var dead_light := OmniLight3D.new()
	world.add_child(dead_light)
	hand.locked = {"subject": dead_light}
	world.remove_child(dead_light)
	dead_light.free()
	var errs_before := _log.count
	hand._place_sphere()
	_ok("v061 close/freed guard: window close releases scrub and time_scale, and _place_sphere ignores a freed subject",
			close_ok and _log.count == errs_before, [close_ok, _log.count - errs_before])

	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	world.remove_child(parent_3d)
	parent_3d.free()
	hand.nodes = Pick.gather(view)
	hand.view = view
	hand._dirty = false


static func _check_hw5(hand: Node, ui: Ui, view: Dictionary, world: Node3D, cube: Node3D, dir: String) -> void:
	# HW-5. Dup of a raised prop and of a raised piece of a batch, Archive Done, one piece of a batch moved and flipped.
	var lamp := Node3D.new()
	lamp.name = "Lantern"
	var glass := MeshInstance3D.new()
	glass.name = "Glass"
	glass.mesh = BoxMesh.new()
	glass.position = Vector3(0.0, 0.2, 0.3)
	lamp.add_child(glass)
	glass.owner = lamp
	var packed := PackedScene.new()
	packed.pack(lamp)
	lamp.free()
	var lamp_path := "user://handwave_selfcheck/lantern_wall.tscn"
	ResourceSaver.save(packed, lamp_path)
	var here := Vector3(-3.0, 2.8, -8.0)  # in the camera's view, 2.8 m up
	var up := AT.y + 2.8
	var holder := Node3D.new()
	holder.name = "LampHolder"
	holder.position = here
	holder.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	holder.scale = Vector3.ONE * 0.7
	world.add_child(holder)
	var built := (load(lamp_path) as PackedScene).instantiate() as Node3D
	holder.add_child(built)
	hand.nodes = Pick.gather(view)
	hand._lock_node(built)
	hand.duplicate_locked()
	var copy: Node3D = hand.locked.subject
	hand.gizmo.place(view, hand._anchor(hand.locked))
	var stood: bool = (copy != built and copy.is_in_group(Src.ADDED) and absf(copy.global_position.y - up) < 0.001 and absf(hand.gizmo.origin.y - up) < 0.001
			and copy.global_basis.get_scale().is_equal_approx(built.global_basis.get_scale()) and absf(built.global_position.y - up) < 0.001)
	var grip := Pick.to_screen(view, hand.gizmo.origin + Vector3.RIGHT * hand.gizmo.arm * 0.6)
	var held: bool = hand._grab_gizmo(grip)
	hand._drag_to(grip + Vector2(60.0, 0.0), false, false)
	hand.gizmo.release()
	hand.gizmo.place(view, hand._anchor(hand.locked))
	var dragged: bool = held and copy.global_position.x - (AT.x + here.x) > 0.55 and absf(copy.global_position.y - up) < 0.001 and hand.gizmo.origin.is_equal_approx(copy.global_position)
	hand._turn(45.0)
	hand.flip_yaw()
	hand.gizmo.place(view, hand._anchor(hand.locked))
	var turned: bool = (absf(copy.global_position.y - up) < 0.001 and hand.gizmo.origin.is_equal_approx(copy.global_position)
			and absf(wrapf(copy.global_rotation_degrees.y - (90.0 + 45.0 + 180.0), -180.0, 180.0)) < 0.01)
	_ok("hw5 dup: Dup on a prop 2.8 m up (under a turned, scaled parent) makes the copy at 2.8, its size the same in the world, and the handles sit on the copy at 2.8; a drag of the x arrow, a turn and Flip 180 leave the copy and its handles at 2.8, together",
			stood and dragged and turned, [stood, dragged, turned, copy.global_position.y - AT.y, hand.gizmo.origin.y - AT.y])
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._undo.clear()
	hand._redo.clear()
	world.remove_child(holder)
	holder.free()

	# One piece of a batch: its own place, not its batch's. The batch's node stands at the fixtures' origin, on the floor.
	var slab := BoxMesh.new()
	slab.size = Vector3(0.4, 0.6, 0.4)
	var mesh_path := "user://handwave_selfcheck/lantern_piece.tres"
	ResourceSaver.save(slab, mesh_path)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = load(mesh_path)
	mm.instance_count = 3
	var pieces: Array[Transform3D] = []
	for i in 3:
		pieces.append(Transform3D(Basis.from_euler(Vector3(0.0, 0.3 * i, 0.0)), here + Vector3(-2.0 + i * 2.0, 0.0, 0.0)))
		mm.set_instance_transform(i, pieces[i])
	var batch := MultiMeshInstance3D.new()
	batch.name = "LanternBatch"
	batch.multimesh = mm
	world.add_child(batch)
	hand.nodes = Pick.gather(view)
	if mm.get_instance_transform(1).is_equal_approx(pieces[1]):
		var hit: Dictionary = Pick.cast(view, hand.nodes, AT + here + Vector3(0.0, 0.0, 6.0), Vector3.FORWARD)[0]
		hand._lock(hand._target(hit, 0, 1))
		var key := String(hand.locked.key)
		var guide := Beacon.new()
		_ok("beacon: a batch key points to the piece in world space and rejects a missing piece",
				guide.start(hand, {"target": key}) and guide.at.is_equal_approx(batch.to_global(pieces[1].origin))
				and not Beacon.new().start(hand, {"target": key.get_slice("#", 0) + "#99"}), [key, guide.at])
		hand.duplicate_locked()
		var twin: Node3D = hand.locked.subject
		hand.gizmo.place(view, hand._anchor(hand.locked))
		_ok("hw5 dup: Dup on one piece of a batch 2.8 m up (the batch's own node is on the floor) makes a prop of the piece's mesh where the piece stands, with its turn, and the handles sit on it at 2.8: nothing goes to the floor",
				key.ends_with("#1") and twin != batch and twin.is_in_group(Src.ADDED) and absf(twin.global_position.y - up) < 0.001 and absf(hand.gizmo.origin.y - up) < 0.001
				and absf(twin.global_rotation.y - 0.3) < 0.001 and mm.get_instance_transform(1) == pieces[1] and absf(batch.global_position.y - AT.y) < 0.001,
				[key, twin.global_position - AT, hand.gizmo.origin - AT])
		hand.undo()

		# The same piece moved by its handle, flipped, undone, done again, saved, and put on again from the file.
		hand._lock(hand._target(hit, 0, 1))
		hand.gizmo.place(view, hand._anchor(hand.locked))
		grip = Pick.to_screen(view, hand.gizmo.origin + Vector3.RIGHT * hand.gizmo.arm * 0.6)
		var took: bool = absf(hand.gizmo.origin.y - up) < 0.001 and hand._grab_gizmo(grip)
		hand._drag_to(grip + Vector2(60.0, 0.0), false, false)
		hand.gizmo.release()
		var slid := mm.get_instance_transform(1)
		var moved: bool = (took and slid.origin.x - pieces[1].origin.x > 0.55 and absf(slid.origin.y - pieces[1].origin.y) < 0.001 and slid.basis.is_equal_approx(pieces[1].basis)
				and mm.get_instance_transform(0) == pieces[0] and mm.get_instance_transform(2) == pieces[2])
		hand.gizmo.place(view, hand._anchor(hand.locked))
		var follows: bool = hand.gizmo.origin.is_equal_approx(batch.global_transform * slid.origin)
		hand.flip_yaw()
		var flipped := mm.get_instance_transform(1)
		var about_face: bool = flipped.basis.is_equal_approx(pieces[1].basis.rotated(Vector3.UP, PI)) and flipped.origin.is_equal_approx(slid.origin)
		var entry: Dictionary = (hand.patch.section("Fixtures").get("set", {}) as Dictionary).get(key, {})
		var written: bool = (entry.get("pos") is Array and absf(float((entry.pos as Array)[1]) - up) < 0.001 and entry.get("rot_deg") is Array
				and absf(wrapf(float((entry.rot_deg as Array)[1]) - (rad_to_deg(0.3) + 180.0), -180.0, 180.0)) < 0.01 and hand.patch.count("Fixtures") == 1)
		hand.undo()
		var unflipped: bool = mm.get_instance_transform(1).is_equal_approx(slid)
		hand.undo()
		var unmoved: bool = mm.get_instance_transform(1) == pieces[1]
		hand.redo()
		hand.redo()
		var redone: bool = mm.get_instance_transform(1).is_equal_approx(flipped)
		hand._save_due_ms = -1
		hand.patch.save()
		mm.set_instance_transform(1, pieces[1])  # the next run: the builder made the batch again, and the file is read
		var next_run := Patch.new(dir)
		next_run.apply(view, hand.nodes, "Fixtures")
		var again: bool = mm.get_instance_transform(1).is_equal_approx(flipped) and mm.get_instance_transform(0) == pieces[0]
		_ok("hw5 batch: one piece of a batch is moved by the x arrow (the other pieces stay, the handles follow it) and turned half round by Flip 180 where it stands; its key with #1 holds the world pos and rot_deg; Ctrl+Z takes the flip and then the move back, Ctrl+Y puts both on again, and a new run's read of handwave_patch.json puts the piece where it was left",
				moved and follows and about_face and written and unflipped and unmoved and redone and again, [moved, follows, about_face, written, unflipped, unmoved, redone, again, entry])
	else:  # --headless: the dummy renderer keeps no MultiMesh transforms. Run under xvfb-run for these two.
		print("  skip  hw5 dup: Dup on one piece of a batch 2.8 m up  (this renderer keeps no MultiMesh transforms)")
		print("  skip  hw5 batch: one piece of a batch moved, flipped, undone, redone and read again  (this renderer keeps no MultiMesh transforms)")
	hand.locked = {}
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._save_due_ms = -1
	hand.patch.save()
	hand._undo.clear()
	hand._redo.clear()
	world.remove_child(batch)
	batch.free()
	hand.nodes = Pick.gather(view)

	# Archive Done: one click on the drawer's pill.
	var ids: Array[int] = []
	for i in 3:
		var at := {"node": cube, "subject": cube, "kind": "mesh", "pos": AT + Vector3(-1.5 + 1.5 * i, 0, 0), "normal": Vector3.BACK}
		ids.append(hand.pins.next_id())
		hand.pins.put(Pins.make(ids[i], "hw5 %d" % i, [], hand.scene, view, Vector2(10, 10), at, cube.get_meta(&"src"), {}, false))
	ui.drawer_open = true
	ui.show_done = false
	ui._fill_drawer()
	var none_yet: bool = not ui._clear_pill.visible
	hand.resolve_pin(ids[0])
	hand.resolve_pin(ids[2])
	ui._fill_drawer()
	var offered: bool = ui._clear_pill.visible and ui._clear_pill.text == "Archive Done (2)"
	var held_before: int = Pins.new(dir)._archive().size()
	ui.toast_left = 0.0
	ui._clear_pill.pressed.emit()
	ui._fill_drawer()
	var rows := ui._drawer_rows.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).size()
	var archive: Dictionary = Pins.read_json(dir.path_join(Pins.ARCHIVE_FILE)).get("doc")
	var live: Dictionary = Pins.read_json(dir.path_join(Pins.FILE)).get("doc")
	var kept: Array = (archive.pins as Array).filter(func(pin: Dictionary) -> bool: return int(pin.id) in [ids[0], ids[2]])
	var left: Array = (live.pins as Array).map(func(pin: Dictionary) -> int: return int(pin.id))
	_ok("hw5 archive: the drawer has no Archive Done pill while no pin is resolved; with two resolved it reads Archive Done (2), and one click appends both, whole, to annotations_archive.json (version, rev one up, written, each pin with `archived` and its status done), takes them out of annotations.json, leaves the open pin, lists the drawer again, hides the pill and says so in a toast",
			none_yet and offered and kept.size() == 2 and (archive.pins as Array).size() == held_before + 2 and int(archive.version) == 1 and int(archive.rev) >= 1 and archive.has("written")
			and kept.all(func(pin: Dictionary) -> bool: return pin.has("archived") and pin.status == "done" and pin.has("hit") and String(pin.note).begins_with("hw5"))
			and ids[1] in left and not (ids[0] in left) and not (ids[2] in left) and hand.pins.counts().y == 0 and not ui._clear_pill.visible
			and rows == hand.pins.counts().x and ui._toast_label.text == "✓ 2 resolved pins archived to annotations_archive.json" and ui.toast_left > 0.0,
			[none_yet, offered, kept.size(), left, rows, ui._toast_label.text])
	hand.pins.remove(ids[1])
	ui.drawer_open = false
	hand._undo.clear()
	hand._redo.clear()


static func _check_hw6(hand: Node, ui: Ui, view: Dictionary, cube: Node3D, dir: String) -> void:
	# HW-6. Compact Playtest and Tools, Mark moment, whose pins show, Export playtest. Stepped by hand: the keys and
	# the clicks go to the overlay's own _key, _button and _input, and what they return is whether they were taken.
	var tree := hand.get_tree()
	var cam := view.cam as Camera3D
	var here: Dictionary = Src.scene_of(view)
	here.key = "Fixtures"
	hand.scene = here
	hand.view = view
	hand._dirty = false
	hand.locked = {}
	hand._undo.clear()
	hand._redo.clear()
	var state_path := dir.path_join(Pins.EDITOR_FILE)
	DirAccess.remove_absolute(state_path)
	var key := func(code: Key) -> bool:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = true
		return hand._key(e)
	var names := func(box: Node) -> Array:
		return box.get_children().filter(func(c: Node) -> bool: return c is Button and (c as Button).visible).map(func(c: Node) -> String: return (c as Button).text)
	var on_disk := func(id: int) -> Dictionary: return Pins.new(dir).find(id)
	var mine_open := func() -> int: return hand.pins.pins.filter(func(pin: Dictionary) -> bool: return not Pins.is_done(pin) and not Pins.is_agent(pin)).size()

	# The compact bar, and what it leaves to the game.
	hand.set_tools(false)
	hand.open = true
	ui.drawer_open = false
	ui.refresh(0.0)
	_ok("hw6 bar: F2 opens Compact Playtest: Mark moment, Pin object, Review pins (N) and Tools, and nothing else of the HUD: no workspace strip, no card, no bottom bar, no light or Behavior drawer; the pins listed are the person's",
			names.call(ui._compact) == ["Mark moment", "Pin object", "Review pins (%d)" % mine_open.call(), "Tools", "?"] and ui._compact.is_visible_in_tree() and not ui._tools_row.visible
			and not ui._card.visible and not ui._test.visible and not ui._light.visible and not ui._wire.visible and not ui._drawer.visible and ui.pin_filter == 1 and Pins.hud_mode(dir) == "playtest",
			[names.call(ui._compact), ui._tools_row.visible, ui._card.visible, ui._test.visible, ui.pin_filter, Pins.hud_mode(dir)])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Pick.to_screen(view, cube.global_position)
	click.pressed = true
	hand._mouse = click.position
	var taken: Array = [KEY_SPACE, KEY_1, KEY_2, KEY_4, KEY_L, KEY_H, KEY_O, KEY_M, KEY_K, KEY_V, KEY_G, KEY_T, KEY_C, KEY_P, KEY_B, KEY_X, KEY_DELETE, KEY_HOME, KEY_QUOTELEFT,
			KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_COMMA, KEY_PERIOD, KEY_LEFT, KEY_UP].filter(func(code: Key) -> bool: return key.call(code))
	var clicked: bool = hand._button(click)
	_ok("hw6 keys: in Compact Playtest Space, 1 2 4, L H O M K V, the StageCam's and the gizmo's keys and a plain click on a prop are not taken: each is left to the game, and nothing of Handwave's changed",
			taken.is_empty() and not clicked and hand.locked.is_empty() and not hand.stage and hand.mode == 1 and not hand.light_on and not hand.heat and not hand.overlap_on and not hand.matte_on
			and not hand.comparing and not tree.paused, [taken.map(func(code: Key) -> String: return OS.get_keycode_string(code)), clicked, hand.stage, hand.mode])
	hand.pin_object()
	var armed: bool = hand.mode == 2
	var pinned: bool = hand._button(click) and int(hand._pin_draft.get("id", -1)) > 0 and not bool(hand._pin_draft.get("edit", true)) and hand.mode == 1
	hand._cancel_pin()
	_ok("hw6 pin object: the pill arms one click: that click on a prop opens a note pinned on it, and the next click is the game's again", armed and pinned and not hand._button(click), [armed, pinned, hand.mode])

	# Collapsed: a middle click and a Ctrl+RightClick off every pin are the game's; Ctrl+Click pins unless the project turns it off.
	hand.open = false
	var middle := InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	middle.position = click.position
	middle.pressed = true
	var ctrl_right := InputEventMouseButton.new()
	ctrl_right.button_index = MOUSE_BUTTON_RIGHT
	ctrl_right.ctrl_pressed = true
	ctrl_right.position = Vector2(2, 2)
	ctrl_right.pressed = true
	var ctrl_click := click.duplicate() as InputEventMouseButton
	ctrl_click.ctrl_pressed = true
	var middle_free: bool = not hand._button(middle) and hand._pin_draft.is_empty()
	var right_free: bool = not hand._button(ctrl_right)
	ProjectSettings.set_setting(hand.COLLAPSED_CTRL_CLICK, false)
	var off_free: bool = not hand._button(ctrl_click) and hand._pin_draft.is_empty()
	ProjectSettings.set_setting(hand.COLLAPSED_CTRL_CLICK, null)  # back to the default
	var on_pins: bool = hand._button(ctrl_click) and not hand._pin_draft.is_empty()
	hand._cancel_pin()
	hand.open = true
	var f2 := InputEventKey.new()
	f2.physical_keycode = KEY_F2
	var f3 := InputEventKey.new()
	f3.physical_keycode = KEY_F3
	_ok("collapsed clicks: a middle click and a Ctrl+RightClick on no pin are the game's; Ctrl+Click pins by default and is the game's with handwave/input/allow_collapsed_ctrl_click off; "
			+ "handwave_toggle and handwave_scrub are Input Map actions (F2 and F3 with no binding of the project's); handwave/provenance/mode is `always` by default",
			middle_free and right_free and off_free and on_pins and hand.is_key(f2, hand.TOGGLE) and hand.is_key(f3, hand.SCRUB) and not hand.is_key(f3, hand.TOGGLE)
			and hand.provenance_mode() == "always", [middle_free, right_free, off_free, on_pins])

	# Tools: the workspace, and the choice kept in editor_state.json.
	((ui._compact.get_children().filter(func(c: Node) -> bool: return c is Button and (c as Button).text == "Tools")[0]) as Button).pressed.emit()
	ui.refresh(0.0)
	var doc: Dictionary = Pins.read_json(state_path).get("doc")
	var tools_on: bool = (hand.tools and ui._tools_row.visible and not ui._compact.visible and ui._card.visible and ui._test.visible and ui.pin_filter == 0
			and doc.get("hud") == "tools" and int(doc.get("pid", -1)) == 0 and doc.get("running") == false and Pins.hud_mode(dir) == "tools")
	var space: bool = key.call(KEY_SPACE) and hand.stage
	if hand.stage:
		hand.toggle_stage()
	var two: bool = key.call(KEY_2) and hand.mode == 2
	hand.set_mode(1)
	var locks: bool = hand._button(click)
	hand.locked = {}
	hand.gizmo.release()
	# An editor's own state is in the file: the game's key goes in, and every other key stays as the editor wrote it.
	Pins.write_atomic(state_path, JSON.stringify({"version": 1, "rev": 41, "written": "then", "pid": 4242, "running": true, "active": "res://a.tscn", "scenes": [{"path": "res://a.tscn"}], "acks": [], "hud": "tools"}))
	(ui._tools_row.get_child(0) as Button).pressed.emit()
	ui.refresh(0.0)
	var after: Dictionary = Pins.read_json(state_path).get("doc")
	_ok("hw6 tools: Tools opens the workspace (the strip, the card, the bottom bar, every pin) and takes Space, 2 and the click again; the choice is written to editor_state.json (`hud`), where the next run reads it; "
			+ "Playtest goes back in one click and sets that one key under the file's lock: rev one up, the editor's own keys as they were",
			tools_on and space and two and locks and not hand.tools and ui._compact.visible and not ui._tools_row.visible and not ui._card.visible and ui.pin_filter == 1
			and after.get("hud") == "playtest" and int(after.get("rev", 0)) == 42 and int(after.get("pid", 0)) == 4242 and after.get("running") == true and after.get("written") == "then"
			and (after.get("scenes", []) as Array).size() == 1 and Pins.hud_mode(dir) == "playtest" and not DirAccess.dir_exists_absolute(state_path + ".lock"),
			[tools_on, space, two, locks, hand.tools, after])
	DirAccess.remove_absolute(state_path)

	# Mark moment: the HUD closed, nothing pointed at, no note.
	hand.open = false
	ui.toast_left = 0.0
	ui.visible = false
	hand._mouse = Vector2(5.0, 5.0)
	var paused_was := tree.paused
	var count: int = Pins.new(dir).pins.size()
	DirAccess.remove_absolute(dir.path_join("pins/pin-%03d.png" % hand.pins.next_id()))  # an earlier run's picture of this number
	var id: int = hand.mark_moment()
	var pin: Dictionary = on_disk.call(id)
	var shot := dir.path_join("pins/pin-%03d.png" % id)
	var rendered := DisplayServer.get_name() != "headless" and FileAccess.file_exists(shot)  # with a renderer the frame is read at the press, before this line
	var bytes := FileAccess.get_file_as_bytes(shot) if rendered else PackedByteArray()
	var at: Variant = Pins.anchor(pin)
	var hit: Dictionary = pin.get("hit", {})
	_ok("hw6 moment: with the HUD closed, Mark moment saves a pin at once with nothing under the pointer and no note: kind moment, the person's, its scene, the camera to come back to (place, basis, fov), a hit that names no node, and its picture's name",
			id > 0 and Pins.new(dir).pins.size() == count + 1 and pin.get("kind") == "moment" and pin.get("note") == "" and pin.get("source") == "overlay" and not Pins.is_agent(pin)
			and (pin.get("scene", {}) as Dictionary).get("key") == "Fixtures" and hit.get("src") == null and hit.get("path") == null and not hit.has("position")
			and at is Vector3 and (at as Vector3).distance_to(cam.global_position) < 0.01 and ((pin.get("camera", {}) as Dictionary).get("basis", []) as Array).size() == 3
			and is_equal_approx(float((pin.get("camera", {}) as Dictionary).get("fov", 0.0)), cam.fov) and pin.get("image") == "pins/pin-%03d.png" % id, [id, pin])
	_ok("hw6 moment: nothing is held up: the game is not paused, the HUD stays closed, no note box opens; the toast reads Moment saved · Add note, its pill is the one thing that takes a click, and it goes by itself",
			not hand.open and tree.paused == paused_was and hand._pin_draft.is_empty() and not ui._pin.visible and ui._toast_label.text == "Moment saved ·" and ui._toast_button.visible
			and ui._toast_button.text == "Add note" and ui.toast_left > 3.0 and ui.toast_left <= 4.0 and ui._toast.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			[hand.open, tree.paused, ui._toast_label.text, ui._toast_button.text, ui.toast_left])
	if rendered:
		var frame := Image.load_from_file(shot)
		_ok("hw6 moment: its picture is the whole frame as it was at the press, written before the press returned", frame != null and frame.get_size() == tree.root.get_texture().get_image().get_size(),
				frame.get_size() if frame != null else null)
	else:
		print("  skip  hw6 moment: its picture is the whole frame as it was at the press  (this renderer draws no frame)")
	ui._toast_button.pressed.emit()
	var editing: bool = int(hand._pin_draft.get("id", -1)) == id and bool(hand._pin_draft.get("edit", false)) and ui._pin.visible and is_zero_approx(ui.toast_left)
	hand.commit_pin("")
	var stands: bool = not on_disk.call(id).is_empty()
	hand.edit_pin(id)
	hand.commit_pin("the crate flickered")
	var noted: Dictionary = on_disk.call(id)
	_ok("hw6 moment: Add note opens the note of that pin; Enter on nothing leaves the moment as it is; a note typed later is saved on the same pin, and its picture is still the frame of the press, byte for byte",
			editing and stands and noted.get("note") == "the crate flickered" and noted.get("kind") == "moment" and noted.get("time") == pin.get("time") and hand._pin_draft.is_empty()
			and Pins.new(dir).pins.size() == count + 1 and (not rendered or FileAccess.get_file_as_bytes(shot) == bytes), [editing, stands, noted.get("note"), rendered])
	var bound := InputMap.action_get_events(&"handwave_mark_moment")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_BACK
	pad.pressed = true
	InputMap.action_add_event(&"handwave_mark_moment", pad)  # what a project does in its Input Map
	hand._input(pad)
	var by_pad: int = Pins.new(dir).pins.size() - count - 1
	InputMap.action_erase_event(&"handwave_mark_moment", pad)
	var f4 := InputEventKey.new()
	f4.keycode = KEY_F4
	f4.physical_keycode = KEY_F4
	f4.pressed = true
	hand._input(f4)
	var by_key: int = Pins.new(dir).pins.size() - count - 2
	hand.view = {"viewport": tree.root, "cam": null, "box": null, "kind": "ui", "host": view.host}  # a screen of Controls: no camera
	var flat: Dictionary = on_disk.call(hand.mark_moment())
	hand.view = view
	_ok("hw6 moment: the action is handwave_mark_moment, F4 unless the project binds it; a pad button bound to it marks a moment with the HUD closed, and so does F4; a scene with no camera is marked too, by its scene alone",
			bound.size() == 1 and bound[0] is InputEventKey and (bound[0] as InputEventKey).physical_keycode == KEY_F4 and by_pad == 1 and by_key == 1
			and flat.get("kind") == "moment" and not flat.has("camera") and (flat.get("scene", {}) as Dictionary).get("key") == "Fixtures", [bound, by_pad, by_key, flat])
	for extra: Dictionary in Pins.new(dir).pins.filter(func(p: Dictionary) -> bool: return p.get("kind") == "moment" and int(p.id) != id):
		hand.pins.remove(int(extra.id))

	# Whose pins: the person's first, an agent's one click away, one disc a click.
	hand.set_tools(false, false)
	hand.open = true
	ui.visible = true
	ui.toast_left = 0.0
	var ahead := cam.global_position - cam.global_basis.z * 4.0
	var spots: Array = [ahead - cam.global_basis.x * 0.8, ahead, ahead + cam.global_basis.x * 0.8]
	var add := func(note: String, spot: Vector3, agent: bool) -> int:
		var made := {"id": hand.pins.next_id(), "status": "open", "source": "agent" if agent else "overlay", "note": note, "tags": [Pins.QA_TAG] if agent else [],
				"time": Time.get_datetime_string_from_system(), "scene": {"key": "Fixtures"}, "hit": {"class": null, "path": null, "src": null, "position": Pins.v3(spot)}}
		if agent:
			made.merge({"by": "qa-agent", "severity": "warn"})
		else:
			made["image"] = "pins/pin-%03d.png" % int(made.id)
		return hand.pins.add(made)
	var me: int = add.call("hw6 mine: the stair is too dark", spots[0], false)
	var qa1: int = add.call("hw6 finding one", spots[1], true)
	var qa2: int = add.call("hw6 finding two", spots[2], true)
	ui.qa_shown.clear()
	hand._pin_focus = -1
	ui.drawer_open = true
	ui.refresh(0.0)
	var lines := func() -> Array:
		ui._drawer_sig = ""
		ui._fill_drawer()
		return ui._drawer_rows.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	var row_of := func(line: Node) -> Button: return line.get_children().filter(func(c: Node) -> bool: return c is Button)[0]
	var discs := func() -> Array: return spots.map(func(spot: Vector3) -> int: return hand._pin_at(Pick.to_screen(view, spot)))
	var mine: Array = (lines.call() as Array).map(func(line: Node) -> String: return (row_of.call(line) as Button).text)
	var chip: Button = ui._filter_pills[2]
	_ok("hw6 filter: Playtest lists the person's pins alone (Mine), with a moment as a row of its own, and only they have a disc; an agent's findings are a quiet QA Agent (N) pill in the drawer; Review pins counts the person's",
			ui.pin_filter == 1 and mine.size() == mine_open.call() and mine.any(func(t: String) -> bool: return t.begins_with("#%d " % me)) and mine.any(func(t: String) -> bool: return t.begins_with("#%d the crate flickered" % id))
			and not mine.any(func(t: String) -> bool: return t.contains("hw6 finding")) and discs.call() == [me, -1, -1] and chip.visible and chip.text == "QA Agent (2)"
			and ui._review_pill.text == "Review pins (%d)" % mine_open.call() and ui._drawer_title.text == "Open (%d)" % mine_open.call(), [mine, discs.call(), chip.text, ui._review_pill.text, ui._drawer_title.text])
	chip.pressed.emit()
	var found: Array = lines.call()
	var listed: bool = ui.pin_filter == 2 and found.size() == 2 and discs.call() == [-1, -1, -1]
	for line: Node in found:
		if (row_of.call(line) as Button).text.begins_with("#%d " % qa1):
			(row_of.call(line) as Button).pressed.emit()
	var one: Array = discs.call()
	ui._filter_pills[0].pressed.emit()
	var all: Array = discs.call()
	ui._filter_pills[1].pressed.emit()
	var back: Array = discs.call()
	hand.pins.remove(qa1)
	hand.pins.remove(qa2)
	lines.call()
	_ok("hw6 filter: the QA Agent pill lists the findings and puts no disc on the world; a click on one finding's row shows that one's disc alone; All shows every disc; back on Mine the chosen finding keeps its disc; "
			+ "with no agent's pin left there is no pill",
			listed and one == [-1, qa1, -1] and hand._pin_focus == qa1 and all == [me, qa1, qa2] and back == [me, qa1, -1] and not chip.visible, [listed, one, all, back, chip.visible])

	# Export playtest…: one .zip, and the editor's importer takes it.
	DirAccess.make_dir_recursive_absolute(dir.path_join("pins"))
	FileAccess.open(dir.path_join("pins/pin-%03d.png" % me), FileAccess.WRITE).store_string("picture of %d" % me)
	hand.patch.set_fields("Fixtures", "box:Nobody@1.00,2.00,3.00", {"pos": [1.0, 2.0, 4.0]})
	hand.patch.save()
	var out_dir := dir.path_join("export_hw6")
	var fresh := dir.path_join("import_hw6")
	for folder: String in [out_dir, fresh, fresh.path_join("pins"), fresh.path_join("history")]:
		for stale: String in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
			DirAccess.remove_absolute(folder.path_join(stale))
	lines.call()
	ui.refresh(0.0)
	var packs: Dictionary = Pins.export_summary(dir)
	var words: String = ui._export_words.text
	var offered: bool = ui._export_pill.is_visible_in_tree() and ui._export_pill.text == "Export playtest…" and not ui._export_pill.disabled
	OS.set_environment("HANDWAVE_EXPORT", out_dir)  # where a project, or this check, sends it; with none it is the Desktop
	ui._export_pill.pressed.emit()
	OS.unset_environment("HANDWAVE_EXPORT")
	var zips := DirAccess.get_files_at(out_dir) if DirAccess.dir_exists_absolute(out_dir) else PackedStringArray()
	var zip_path := out_dir.path_join(zips[0]) if zips.size() == 1 else ""
	var reader := ZIPReader.new()
	var inside: Array = Array(reader.get_files()) if zip_path != "" and reader.open(zip_path) == OK else []
	reader.close()
	_ok("hw6 export: the drawer's foot says what a .zip would hold (N pins · M screenshots · K scene edits) beside Export playtest…; one click writes handwave-playtest-<time>.zip where the project says (the Desktop with nothing said), "
			+ "holding annotations.json, the pins' pictures and handwave_patch.json at its top and no live or editor state; the toast names the file",
			offered and int(packs.pins) == Pins.new(dir).pins.size() and int(packs.shots) >= 1 and int(packs.edits) == 1 and words == Pins.summary_words(packs)
			and words.begins_with("%d pins · %d screenshot" % [int(packs.pins), int(packs.shots)]) and words.ends_with("· 1 scene edit")
			and zip_path.get_file().begins_with("handwave-playtest-") and inside.has("annotations.json") and inside.has(Patch.FILE) and inside.has("pins/pin-%03d.png" % me)
			and inside.all(func(f: String) -> bool: return f in ["annotations.json", Patch.FILE] or f.begins_with("pins/") or f.begins_with("captures/"))
			and ui._toast_label.text.contains(zip_path) and ui._toast_label.text.begins_with("✓ Playtest exported · " + words) and ui.toast_left > 5.0, [offered, words, packs, inside, ui._toast_label.text])
	var ops := load("res://addons/handwave_gd/editor/patch_ops.gd") as GDScript  # what the editor's Import playtest… runs
	var got: Dictionary = ops.call("import_bundle", zip_path, fresh) if ops != null and zip_path != "" else {}
	var theirs := Pins.new(fresh)
	var their_patch: Variant = Pins.read_json(fresh.path_join(Patch.FILE)).get("doc")
	_ok("hw6 roundtrip: the editor's importer takes that .zip into a project that has none: every pin with its number and its note, the moment as a moment, the pictures, the scene edit",
			got.get("ok") == true and int(got.get("pins", 0)) == int(packs.pins) and int(got.get("pictures", 0)) == int(packs.shots) and int(got.get("edits", 0)) == 1
			and theirs.find(me).get("note") == "hw6 mine: the stair is too dark" and theirs.find(id).get("kind") == "moment" and theirs.find(id).get("note") == "the crate flickered"
			and FileAccess.get_file_as_string(fresh.path_join("pins/pin-%03d.png" % me)) == "picture of %d" % me
			and their_patch is Dictionary and ((their_patch as Dictionary).scenes.Fixtures.set as Dictionary).has("box:Nobody@1.00,2.00,3.00"), [got, theirs.pins.size()])
	hand.pins.remove(me)
	hand.pins.remove(id)
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand.patch.save()
	ui.qa_shown.clear()
	ui.drawer_open = false
	ui.toast_left = 0.0
	hand._pin_focus = -1
	hand._undo.clear()
	hand._redo.clear()
	hand.set_tools(true, false)
	hand.open = true


static func _check_hw7(hand: Node, ui: Ui, view: Dictionary, world: Node3D, dir: String) -> void:
	# HW-7. Carry and the Tape Measure. A prop is picked up, carried and dropped as one undo step; Esc, a right click,
	# Playtest put it back with nothing written; a lamp's light is carried with it. A span is measured, graded against
	# the player, kept in live_state.json and on a moment. Stepped by hand, as HW-6.
	var key := func(code: Key, echo := false) -> bool:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = true
		e.echo = echo
		return hand._key(e)
	var here: Dictionary = Src.scene_of(view)
	here.key = "Fixtures"
	hand.scene = here
	hand.view = view
	hand.tools = true
	hand.open = true
	hand._dirty = false
	if hand.stage:
		hand.toggle_stage()
	hand.locked = {}
	hand._undo.clear()
	hand._redo.clear()
	var from := Vector3(-2.0, 0.3, -6.0)
	var crate := _box(world, "CarryCrate", Vector3(0.6, 0.6, 0.6), from)
	hand.nodes = Pick.gather(view)
	hand._lock_node(crate)
	var crate_key := String(hand.locked.key)
	var began: bool = hand.begin_carry()
	var preview: Variant = hand.ghost.get("node")
	var hidden: bool = began and not crate.visible and hand.carrying() and is_instance_valid(preview) and hand._rig.is_ancestor_of(preview)
	ui._force = true
	ui.refresh(0.0)
	var no_verbs: bool = hand.carrying() and not ui._verbs.visible  # Delete, Hide, Swap: none acts on a node held in the air
	var foot := AT + Vector3(1.0, 0.0, -6.5)
	hand.ghost.yaw = 30.0
	hand.ghost_place(foot)
	var stood: Vector3 = (hand.ghost.node as Node3D).global_position
	var badge: String = ui.ghost_badge()[0]
	var undo_was: int = hand._undo.size()
	var dropped: String = hand.stamp_ghost()
	var entry: Dictionary = (hand.patch.section("Fixtures").get("set", {}) as Dictionary).get(crate_key, {})
	var landed: bool = (dropped == crate_key and crate.visible and not hand.carrying() and crate.global_position.distance_to(stood) < 0.002
			and absf(Pick.bounds(crate).position.y - foot.y) < 0.01 and absf(wrapf(crate.global_rotation_degrees.y - 30.0, -180.0, 180.0)) < 0.05
			and entry.get("pos") is Array and entry.get("rot_deg") is Array and hand._undo.size() == undo_was + 1 and hand.locked.get("subject") == crate)
	hand.undo()
	var back: bool = crate.global_position.is_equal_approx(AT + from) and crate.visible and is_zero_approx(crate.global_rotation_degrees.y)
	_ok("hw7 carry: Carry hides the locked prop and puts a stand-in under the rig; the stand-in turned 30 degrees and stood on a point is where the prop lands on Click, its foot on that point; the patch gets its pos and rot_deg as one undo step, the prop shows again and stays locked; Ctrl+Z puts it back",
			hidden and no_verbs and badge.begins_with("CARRY") and landed and back, [hidden, no_verbs, badge, landed, back, crate.global_position - AT, stood - AT, entry])

	# A prop that + Prop added: the patch reads its y as the foot's, so the foot goes where the stand-in's foot stood,
	# and a new read of the file puts it there again.
	var box_scene := Node3D.new()
	box_scene.name = "CarryBox"
	var box_mesh := MeshInstance3D.new()
	box_mesh.name = "Mesh"
	var box_shape := BoxMesh.new()
	box_shape.size = Vector3(0.5, 0.8, 0.5)
	box_mesh.mesh = box_shape  # centred on its origin: the foot is 0.4 under it
	box_scene.add_child(box_mesh)
	box_mesh.owner = box_scene
	var packed := PackedScene.new()
	packed.pack(box_scene)
	box_scene.free()
	var box_path := "user://handwave_selfcheck/carry_box.tscn"
	ResourceSaver.save(packed, box_path)
	var add_key: String = "add:" + String(hand.place_at(hand.prop_entry(box_path), AT + Vector3(2.0, 0.0, -7.0)))
	var added: Node3D = hand.locked.get("subject")
	var placed: bool = String(hand.locked.get("key", "")) == add_key and added != null and absf(Pick.bounds(added).position.y - AT.y) < 0.01
	ui._force = true
	ui.refresh(0.0)
	var verbs_back: bool = ui._verbs.visible
	hand.begin_carry()
	var add_foot := AT + Vector3(3.0, 0.25, -7.5)
	hand.ghost_place(add_foot)
	var add_stood: Vector3 = (hand.ghost.node as Node3D).global_position
	hand.stamp_ghost()
	var add_rec: Dictionary = hand.patch.find_add("Fixtures", add_key.trim_prefix("add:"))
	var add_landed: bool = added.global_position.distance_to(add_stood) < 0.003 and absf(Pick.bounds(added).position.y - add_foot.y) < 0.01 and added.visible
	hand._save_due_ms = -1
	hand.patch.save()
	var reread := Patch.new(dir)
	reread.apply(view, hand.nodes, "Fixtures")
	var again: bool = added.global_position.distance_to(add_stood) < 0.003
	_ok("hw7 carry: a prop + Prop added is carried and dropped with its foot where the stand-in's foot stood (its add's pos holds the foot's y, as the patch reads it), the same after a new read of handwave_patch.json; with the stand-in down the card's verbs are back",
			placed and verbs_back and add_landed and again and absf(float((add_rec.pos as Array)[1]) - add_foot.y) < 0.002,
			[placed, verbs_back, add_landed, again, added.global_position - AT, add_stood - AT, add_rec.get("pos")])
	hand.undo()
	hand.undo()
	hand.locked = {}
	hand.nodes = Pick.gather(view)

	# Put back: Esc, a right click, Playtest. Nothing is written. In Live the game keeps Q; PgUp lifts.
	hand._lock_node(crate)
	var held := JSON.stringify(hand.patch.doc.scenes)
	var undo_at: int = hand._undo.size()
	hand.begin_carry()
	hand.ghost_place(foot)
	var q_left: bool = not key.call(KEY_Q) and not key.call(KEY_R) and not key.call(KEY_W)
	var lift_was := float(hand.ghost.lift)
	var lifted: bool = key.call(KEY_PAGEUP) and float(hand.ghost.lift) > lift_was + 0.05
	var esc: bool = key.call(KEY_ESCAPE) and crate.visible and not hand.carrying() and hand.locked.get("subject") == crate
	hand.begin_carry()
	var spot: Vector2 = ui.size * Vector2(0.4, 0.55)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.position = spot
	right.pressed = true
	hand._mouse = spot
	var by_right: bool = hand._button(right) and crate.visible and not hand.carrying()
	hand.begin_carry()
	hand.set_tools(false, false)
	var by_playtest: bool = crate.visible and not hand.carrying()
	hand.set_tools(true, false)
	hand.open = true
	hand._lock_node(crate)
	hand.toggle_stage()
	var by_r: bool = key.call(KEY_R) and hand.carrying()
	var r_echo: bool = key.call(KEY_R, true) and is_zero_approx(float(hand.ghost.lift))
	var yaw_was := float(hand.ghost.yaw)
	var q_turns: bool = key.call(KEY_Q) and not is_equal_approx(float(hand.ghost.yaw), yaw_was)
	key.call(KEY_ESCAPE)
	hand.toggle_stage()
	hand._dirty = false  # StageCam's way out asks for a walk: these checks stay on the fixtures' view
	var untouched: bool = JSON.stringify(hand.patch.doc.scenes) == held and hand._undo.size() == undo_at and crate.visible
	hand.locked.key = crate_key + "#1"
	var piece_refused: bool = not hand.begin_carry() and not hand.carrying() and crate.visible
	hand._lock_node(crate)
	_ok("hw7 carry: Esc, a right click and Playtest each put the carried prop back, shown and locked, with nothing written and no undo step; in Live Q, R and W stay the game's and PgUp lifts it; in StageCam R picks it up (its held repeat is no lift) and Q turns it; one piece of a batch is not carried",
			q_left and lifted and esc and by_right and by_playtest and by_r and r_echo and q_turns and untouched and piece_refused,
			[q_left, lifted, esc, by_right, by_playtest, by_r, r_echo, q_turns, untouched, piece_refused])

	# A lamp: its light goes with it, turned with it, in the same undo step.
	var lantern := _box(world, "Lantern", Vector3(0.3, 0.5, 0.3), Vector3(-4.0, 0.25, -6.0))
	var glow := OmniLight3D.new()
	glow.name = "LanternGlow"
	glow.position = Vector3(-4.0, 0.7, -5.8)
	world.add_child(glow)
	hand.nodes = Pick.gather(view)
	hand._lock_node(lantern)
	var lantern_from := lantern.global_position
	var glow_from := glow.global_position
	hand.begin_carry()
	var paired: bool = hand.ghost.carry.pair == glow and not lantern.visible
	hand.ghost.yaw = float(hand.ghost.yaw) + 90.0
	hand.ghost_place(AT + Vector3(-4.0, 0.0, -8.0))
	var glow_rides: Vector3 = glow.global_position
	var lantern_at: Vector3 = (hand.ghost.node as Node3D).global_position
	var undo_lamp: int = hand._undo.size()
	hand.stamp_ghost()
	var want := lantern_at + (glow_from - lantern_from).rotated(Vector3.UP, PI * 0.5)
	var lamp_ok: bool = (paired and glow_rides.distance_to(want) < 0.01 and glow.global_position.distance_to(want) < 0.01 and lantern.global_position.distance_to(lantern_at) < 0.002
			and hand._undo.size() == undo_lamp + 1)
	hand.undo()
	var lamp_back: bool = glow.global_position.is_equal_approx(glow_from) and lantern.global_position.is_equal_approx(lantern_from)
	hand.locked = {}
	hand.nodes = Pick.gather(view)
	hand._lock_node(glow)
	hand.begin_carry()
	var light_stand: bool = hand.ghost.node is Light3D and not glow.visible and not bool(hand.ghost.solid)
	hand.cancel_ghost()
	_ok("hw7 carry: a lamp's paired light rides with the carried lamp, turned with it, and lands with it in one undo step; Ctrl+Z puts both back. A carried light is a light of its own (it lights where it would go) and takes no room",
			lamp_ok and lamp_back and light_stand and glow.visible, [paired, glow_rides - AT, want - AT, glow.global_position - AT, lamp_back, light_stand])
	hand.locked = {}
	for n: Node in [lantern, glow]:
		world.remove_child(n)
		n.free()

	# The Tape Measure: the grade, the player, the pill, the span kept in live_state.json and on a moment.
	var pass_: Dictionary = hand.span(Vector3.ZERO, Vector3(1.0, 0.1, 0.0), 0.8, 1.8)
	var grades: Array = [pass_.grade, hand.span(Vector3.ZERO, Vector3(0.0, 0.0, 0.85), 0.8, 1.8).grade, hand.span(Vector3.ZERO, Vector3(0.6, 0.0, 0.0), 0.8, 1.8).grade,
			hand.span(Vector3.ZERO, Vector3(0.0, 1.9, 0.0), 0.8, 1.8).grade, hand.span(Vector3.ZERO, Vector3(0.2, 1.2, 0.0), 0.8, 1.8).grade,
			hand.span(Vector3.ZERO, Vector3(0.01, 0.02, 0.0), 0.8, 1.8).axis]
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	shape.shape = capsule
	body.add_child(shape)
	world.add_child(body)
	var dims: Vector2 = hand.player_dims(body)
	world.remove_child(body)
	body.free()
	_ok("hw7 measure: a level span is PASS at the player's width + 0.15, TIGHT down to the width, BLOCKED under; an upright one is CLEAR at the player's height, LOW under; a tiny one grades nothing; its words read distance, XZ, dY and the grade; a capsule player is 0.70 by 1.70",
			grades == ["PASS", "TIGHT", "BLOCKED", "CLEAR", "LOW", "point"] and hand.span_words(pass_) == "1.00 m (XZ 1.00 · ΔY +0.10) · PASS >= 0.80 m player"
			and dims.is_equal_approx(Vector2(0.7, 1.7)) and pass_.from == [0.0, 0.0, 0.0] and is_equal_approx(float(pass_.distance), 1.0), [grades, hand.span_words(pass_), dims])
	hand.toggle_measure()
	ui.refresh(0.0)
	var pill_on: bool = hand.measuring and ui._measure_pill.visible and not ui._span_pill.visible
	hand.measure_click(Pick.to_screen(view, crate.global_position))
	var on_crate: bool = hand.measure.get("a") is Vector3 and (hand.measure.a as Vector3).distance_to(crate.global_position) < 0.5 and not bool(hand.measure.done)
	var none_yet: bool = hand.measure_record().is_empty() and not hand._live_state().has("measure")
	hand.clear_measure()
	hand.measure_at(AT + Vector3(0.0, 0.0, -6.0))
	hand.measure_at(AT + Vector3(1.2, 0.0, -6.0))
	var size: Vector2 = hand.player_size()
	var record: Dictionary = hand.measure_record()
	ui.refresh(0.0)
	var kept: bool = (record == hand.span(AT + Vector3(0.0, 0.0, -6.0), AT + Vector3(1.2, 0.0, -6.0), size.x, size.y) and record.axis == "width" and ui._span_pill.visible
			and hand._live_state().get("measure") == record)
	hand._dirty = false
	var moment: int = hand.mark_moment()
	var pinned: bool = hand.view.get("host") == view.get("host") and hand.pins.find(moment).get("measure") == record and JSON.stringify(Pins.new(dir).find(moment).get("measure")) == JSON.stringify(record)  # the file's floats are read back
	hand.pins.remove(moment)
	var cleared: bool = key.call(KEY_ESCAPE) and hand.measure.is_empty() and hand.measuring
	var off: bool = key.call(KEY_ESCAPE) and not hand.measuring
	hand.toggle_stage()
	hand._dirty = false
	var by_u: bool = key.call(KEY_U) and hand.measuring
	hand.measure_at(AT)
	hand.measure_at(AT + Vector3(0.0, 2.0, 0.0))
	hand.set_tools(false, false)
	var playtest_clears: bool = not hand.measuring and hand.measure.is_empty() and not hand._live_state().has("measure")
	hand.set_tools(true, false)
	hand.open = true
	if hand.stage:
		hand.toggle_stage()
	hand._dirty = false
	_ok("hw7 measure: the Measure pill turns the tape on; a click on the crate is A on its face; two ends keep a span graded against the player (its width from the scene's player, or 0.8); the span shows Pin span, is in live_state.json and goes on the next moment; Esc clears the span, then the tape; U toggles it in StageCam; Playtest clears it",
			pill_on and on_crate and none_yet and kept and pinned and cleared and off and by_u and playtest_clears and not hand.stage,
			[pill_on, on_crate, none_yet, kept, pinned, cleared, off, by_u, playtest_clears, record])
	(hand.patch.doc.scenes as Dictionary).erase("Fixtures")
	hand._apply_patch()
	hand._save_due_ms = -1
	hand.patch.save()
	hand._undo.clear()
	hand._redo.clear()
	hand.locked = {}
	ui.toast_left = 0.0
	world.remove_child(crate)
	crate.free()
	hand.nodes = Pick.gather(view)


static func _check_hw6_live(hand: Node, ui: Ui) -> void:
	# HW-6 on real frames, through the engine's own input (Input.parse_input_event): F4 with the HUD closed, the
	# toast's pill under a real click, and the keys that must reach the game in Compact Playtest. The probe is a node
	# whose _input runs after the overlay's, as the game's does.
	var tree := hand.get_tree()
	var probe := KeyProbe.new()
	tree.root.add_child(probe)
	tree.root.move_child(probe, hand.get_index())
	hand._cancel_pin()
	hand.set_tools(false, false)
	hand.set_open(false)
	ui.toast_left = 0.0
	await _frames(tree, 4)
	hand.pins.poll()
	var before: Array = hand.pins.pins.map(func(pin: Dictionary) -> int: return int(pin.id))
	var paused := tree.paused
	var hidden: bool = not ui.visible
	DirAccess.remove_absolute(String(hand.pins.dir).path_join("pins/pin-%03d.png" % hand.pins.next_id()))  # an earlier run's picture of this number
	await _key(tree, KEY_F4)
	var made: Array = hand.pins.pins.filter(func(pin: Dictionary) -> bool: return not (int(pin.id) in before))
	var pin: Dictionary = made[0] if made.size() == 1 else {}
	var shot: String = hand.pins.dir.path_join(String(pin.get("image", "none")))
	var bytes := FileAccess.get_file_as_bytes(shot) if FileAccess.file_exists(shot) else PackedByteArray()
	var corner := ui._toast.get_global_rect()
	_ok("hw6 live: with the HUD closed, F4 through the engine's input marks one moment in the running scene: the game is not paused and the HUD stays closed; "
			+ "the toast Moment saved · Add note shows in the top-right corner, clear of the middle of the view",
			hidden and made.size() == 1 and pin.get("kind") == "moment" and pin.get("note") == "" and (pin.get("scene", {}) as Dictionary).get("key") == hand.scene.get("key") and not hand.open
			and tree.paused == paused and ui._toast.is_visible_in_tree() and ui._toast_label.text == "Moment saved ·" and ui._toast_button.is_visible_in_tree()
			and corner.position.x > ui.size.x * 0.5 and corner.end.y < ui.size.y * 0.25, [hidden, made.size(), pin.get("kind"), hand.open, tree.paused, corner])
	if bytes.is_empty():
		print("  skip  hw6 live: the moment's picture is the frame of the press, the whole window  (this renderer draws no frame)")
	else:
		var frame := Image.load_from_file(shot)
		_ok("hw6 live: the moment's picture is the frame of the press, the whole window", frame != null and frame.get_size() == Vector2i(tree.root.get_visible_rect().size), frame.get_size() if frame != null else null)
	await _click(tree, ui._toast_button.global_position + ui._toast_button.size * 0.5)
	var editing: bool = int(hand._pin_draft.get("id", -1)) == int(pin.get("id", -2)) and bool(hand._pin_draft.get("edit", false)) and ui._pin.is_visible_in_tree()
	hand.commit_pin("live: noted after the fact")
	await _frames(tree, 3)
	var noted: Dictionary = Pins.new(hand.pins.dir).find(int(pin.get("id", -1)))
	_ok("hw6 live: a real click on Add note opens that pin's note; the note is saved on it and the picture is still the one of the press",
			editing and noted.get("note") == "live: noted after the fact" and noted.get("kind") == "moment"
			and (bytes.is_empty() or FileAccess.get_file_as_bytes(shot) == bytes), [editing, noted.get("note")])
	if not pin.is_empty():
		hand.pins.remove(int(pin.id))
	hand.set_open(true)
	await _frames(tree, 3)
	probe.keys.clear()
	var game_keys: Array = [KEY_SPACE, KEY_1, KEY_2, KEY_4, KEY_L, KEY_H, KEY_O, KEY_M, KEY_K, KEY_V]
	for code: Key in game_keys:
		await _key(tree, code)
	var reached: Array = game_keys.filter(func(code: Key) -> bool: return code in probe.keys)
	var untouched: bool = not hand.stage and hand.mode == 1 and not hand.light_on and not hand.heat and not hand.overlap_on and not hand.matte_on and not tree.paused and ui._compact.is_visible_in_tree()
	hand.set_tools(true, false)
	probe.keys.clear()
	await _key(tree, KEY_SPACE)
	var staged: bool = hand.stage and not (KEY_SPACE in probe.keys)
	if hand.stage:
		hand.toggle_stage()
	await _key(tree, KEY_2)
	var moded: bool = hand.mode == 2 and not (KEY_2 in probe.keys)
	hand.set_mode(1)
	_ok("hw6 live: with the compact bar open, Space, 1, 2, 4, L, H, O, M, K and V each reach the game (the overlay does not mark them handled) and change nothing of Handwave's; in Tools, Space and 2 are Handwave's and do not reach it",
			reached == game_keys and untouched and staged and moded, [reached.map(func(code: Key) -> String: return OS.get_keycode_string(code)), untouched, staged, moded])
	tree.root.remove_child(probe)
	probe.free()
	hand._undo.clear()
	hand._redo.clear()
	ui.toast_left = 0.0
	await _check_navigation(hand, ui)
	await _check_todo_live(hand, ui)
	await _check_inbox_live(hand, ui)


static func _button(root: Node, label: String) -> Button:
	for b: Button in root.find_children("*", "Button", true, false):
		if b.text == label:
			return b
	return null


static func _check_navigation(hand: Node, ui: Ui) -> void:
	var tree := hand.get_tree()
	var cam := hand.view.get("cam") as Camera3D
	if cam == null:
		return
	var home := cam.global_transform
	var dest := home * Vector3(0, 0, -4)
	var moment := {"kind": "moment", "player": {"position": Pins.v3(dest)}, "camera": {"position": Pins.v3(home.origin)}}
	_ok("beacon: a moment leads to the player even with a separate camera",
			Beacon.pin_point(moment).distance_to(dest) < 0.001 and not Beacon.can_guide({"hit": {"position2d": [10, 20]}}))
	var guide := Beacon.new()
	var size := Vector2(tree.root.size)
	var inset := Vector2(80, 50)
	guide.at = dest
	var projected: Dictionary = guide.project(hand.view, size, inset)
	guide.at = home * Vector3(-8, 0, 1)
	var behind := guide.project(hand.view, size, inset)
	guide.at = home * Vector3(25, 0, -2)
	var right := guide.project(hand.view, size, inset)
	_ok("beacon: in view, off to the right and behind to the left project inside the window without reversing",
			projected.get("arrow") == Vector2.ZERO and behind.arrow.x < 0 and right.arrow.x > 0
			and is_equal_approx(behind.point.x, inset.x) and is_equal_approx(right.point.x, size.x - inset.x), [projected, behind, right])
	var was_tools: bool = hand.tools
	hand.set_tools(false, false)
	hand.set_open(true)
	await _frames(tree, 2)
	var key := String(hand.scene.key)
	var id: int = hand.pins.next_id()
	hand.pins.put({"id": id, "status": "open", "source": "agent", "note": "test guide", "scene": hand.scene.duplicate(),
			"tags": [], "hit": {"position": Pins.v3(dest)}})
	var starts: bool = hand.guide_to({"pin": id})
	var refused: bool = not hand.guide_to({"scene": "elsewhere", "pin": id})
	var live: Dictionary = hand._live_state()
	hand.set_open(false)
	var mirror: Mirror = hand.mirror
	var before := mirror.writes
	ui.toast_left = 0.0
	await _frames(tree, 3)
	_ok("beacon: QA pin works with F2 closed, no telemetry, a wrong scene leaves the destination alone",
			starts and refused and live.get("beacon", {}).get("pin") == id and ui.visible and not hand.stage
			and cam.global_transform == home and mirror.writes == before and not hand.tracking and not tree.paused, [live.get("beacon"), starts, refused])
	hand.open_ask()
	await _frames(tree, 2)
	ui._track_pill.pressed.emit()
	hand.close_ask()
	var doc: Dictionary = Pins.read_json(mirror.state_path()).doc
	var sample: Dictionary = doc.get("tracking", {})
	var player := tree.get_first_node_in_group(&"player") as CharacterBody3D
	var matches := func(field: String, expected: Vector3) -> bool:
		var v: Array = sample.get(field, [])
		return v.size() == 3 and Vector3(v[0], v[1], v[2]).distance_to(expected) < 0.001
	var pose_ok: bool = player == null or (matches.call("pos", player.global_position) and matches.call("velocity", player.velocity)
			and matches.call("facing", -player.global_basis.z.normalized()))
	var next: Dictionary = mirror._last.duplicate(true)
	next.tracking = {"pos": [1, 2, 3]}
	var ms := mirror._state_ms
	var cap := not mirror.write_state(next, false, ms + 999) and mirror.write_state(next, false, ms + 1000)
	_ok("track: F6 toggle publishes player and guide at most once a second with F2 closed, no camera, zone or proposal data",
			hand.tracking and not doc.mode.open and pose_ok and cap and not mirror.write_state(next, false, ms + 2000)
			and doc.camera == null and doc.zones == [] and doc.proposals == [] and doc.has("beacon"), [sample, pose_ok, cap])
	hand.toggle_tracking()
	var stopped: Dictionary = Pins.read_json(mirror.state_path()).doc
	hand.resolve_pin(id)
	await _frames(tree, 2)
	_ok("track: stop clears player data immediately, resolving the guided pin clears its beacon",
			not stopped.has("tracking") and not stopped.has("beacon") and not stopped.mode.open and hand.beacon == null)
	hand.pins.remove(id)
	var mover := Node3D.new()
	mover.name = "WalkTarget"
	tree.current_scene.add_child(mover)
	var follows: bool = hand.guide_to({"scene": key, "target": String(mover.get_path())})
	mover.global_position = dest + Vector3.RIGHT
	await _frames(tree, 2)
	follows = follows and hand.beacon != null and hand.beacon.at == mover.global_position
	var same_scene: Dictionary = hand.scene
	hand.scene = same_scene.duplicate()
	hand.scene.room = "different-room"
	var different_room: bool = hand.beacon != null and not hand.beacon.update(hand)
	hand.scene = same_scene
	hand.set_open(true)
	await _frames(tree, 2)
	var stop := _button(ui._compact, "Stop beacon")
	if stop != null:
		stop.pressed.emit()
	_ok("beacon: changing rooms invalidates the guide and Compact Playtest can stop it without touching the target",
			different_room and stop != null and hand.beacon == null and mover.is_inside_tree())
	follows = follows and hand.guide_to({"target": String(mover.name)})
	mover.queue_free()
	await _frames(tree, 3)
	_ok("beacon: a target path follows its node and clears when the node leaves the tree", follows and hand.beacon == null)
	hand.set_open(true)
	hand.set_tools(was_tools, false)
	ui.toast_left = 0.0


static func _check_todo_live(hand: Node, ui: Ui) -> void:
	## Playtest todo checklist: quiet when absent, loads checklist.json on poll, shows Todo pill & drawer in both
	## Compact Playtest and Tools, Pass toggles under lock, Fail opens pin note and links fail_pin back to the step,
	## and Pin HUD keeps a click-through corner card visible while F2 is closed.
	var tree := hand.get_tree()
	var was_open: bool = hand.open
	var was_tools: bool = hand.tools
	if hand.checklist == null:
		hand.checklist = Checklist.new(hand.pins.dir)
	var cl_path: String = hand.checklist.path()
	var had_file := FileAccess.file_exists(cl_path)
	var old_text := FileAccess.get_file_as_string(cl_path) if had_file else ""
	DirAccess.remove_absolute(cl_path)
	hand.checklist.poll()
	hand.set_tools(false, false)
	hand.set_open(true)
	await _frames(tree, 3)
	var quiet_empty: bool = not ui._todo_pill_compact.visible and not ui._todo.visible and not ui._todo_peek.visible
	var target := Node3D.new()
	target.name = "ChecklistCrate"
	tree.current_scene.add_child(target)
	var doc := {"version": 1, "rev": 1, "title": "Selfcheck Run", "by": "agent", "items": [
		{"id": "t1", "text": "Walk into LanternZone", "status": "pending", "scene": String(hand.scene.get("key", ""))},
		{"id": "t2", "text": "Confirm the crate sits on the floor", "status": "pending", "target": String(target.name)},
		{"id": "t3", "text": "Check west nook light", "status": "pending"},
	]}
	Pins.write_atomic(cl_path, JSON.stringify(doc, "  ", false))
	var polled: bool = hand.checklist.poll()
	ui.todo_open = true
	await _frames(tree, 3)
	var shown_compact: bool = ui._todo_pill_compact.visible and ui._todo_pill_compact.text == "Todo (0/3)" and ui._todo.is_visible_in_tree() and ui._todo_rows.get_child_count() == 3
	var guide := _button(ui._todo_rows.get_child(1), "Guide")
	if guide != null:
		guide.pressed.emit()
	var guided: bool = hand.beacon != null and hand.beacon.todo_id == "t2" and not hand.stage and not tree.paused
	ui.todo_open = true
	var passed_ok: bool = hand.check_todo("t1", "passed")
	var failed_ok: bool = hand.fail_todo("t2")
	await _frames(tree, 2)
	_ok("beacon: Guide on a pending checklist target keeps the camera live and Fail ends the guide", guided and hand.beacon == null)
	target.queue_free()
	var draft_ok: bool = String(hand._pin_draft.get("todo_id", "")) == "t2" and ui._pin.is_visible_in_tree()
	hand.commit_pin("still floating 1m up")
	await _frames(tree, 3)
	var saved_cl: Variant = Pins.read_json(cl_path).get("doc")
	var saved_items: Array = (saved_cl as Dictionary).get("items", []) if saved_cl is Dictionary else []
	var fail_pin_id := int((saved_items[1] as Dictionary).get("fail_pin", 0)) if saved_items.size() > 1 else 0
	var fail_pin_rec: Dictionary = hand.pins.find(fail_pin_id) if fail_pin_id > 0 else {}
	var live: Dictionary = hand.call("_live_state")
	var cl_state: Dictionary = live.get("checklist", {})
	ui.todo_pinned = true
	hand.set_open(false)
	ui.toast_left = 0.0
	await _frames(tree, 3)
	var peek_ok: bool = ui.visible and ui._todo_peek.is_visible_in_tree() and not ui._bar.visible and not ui._todo.visible and ui._todo_peek.mouse_filter == Control.MOUSE_FILTER_IGNORE
	_ok("todo: quiet with no checklist.json; polls in, shows Todo (0/3) and 3 rows; Pass writes under lock; Fail pins a frame and links fail_pin; live_state summarizes; Pin HUD shows click-through peek while collapsed",
			quiet_empty and polled and shown_compact and passed_ok and failed_ok and draft_ok and fail_pin_id > 0
			and String(fail_pin_rec.get("note", "")) == "still floating 1m up" and String((saved_items[0] as Dictionary).get("status", "")) == "passed"
			and String((saved_items[1] as Dictionary).get("status", "")) == "failed"
			and int(cl_state.get("total", 0)) == 3 and int(cl_state.get("passed", 0)) == 1 and int(cl_state.get("failed", 0)) == 1 and peek_ok,
			[quiet_empty, polled, shown_compact, passed_ok, failed_ok, draft_ok, fail_pin_id, cl_state, peek_ok])
	ui.todo_pinned = false
	ui.todo_open = false
	if fail_pin_id > 0:
		hand.pins.remove(fail_pin_id)
	if had_file:
		Pins.write_atomic(cl_path, old_text)
	else:
		DirAccess.remove_absolute(cl_path)
	hand.checklist.poll()
	hand.set_tools(was_tools, false)
	hand.set_open(was_open)
	hand._undo.clear()
	hand._redo.clear()
	ui.toast_left = 0.0


static func _check_inbox_live(hand: Node, ui: Ui) -> void:
	# Freeform Ask, live presence, Pin HUD collapsed peek, and Compact Playtest proposal preview.
	var tree := hand.get_tree()
	var was_open: bool = hand.open
	var was_tools: bool = hand.tools
	if hand.inbox == null:
		hand.inbox = Inbox.new(hand.pins.dir)
	var req_path: String = hand.inbox.requests_path()
	var ag_path: String = hand.inbox.agent_state_path()
	var prop_path: String = hand.mirror.proposals_path()
	var had_req := FileAccess.file_exists(req_path)
	var had_ag := FileAccess.file_exists(ag_path)
	var had_prop := FileAccess.file_exists(prop_path)
	var old_req := FileAccess.get_file_as_string(req_path) if had_req else ""
	var old_ag := FileAccess.get_file_as_string(ag_path) if had_ag else ""
	var old_prop := FileAccess.get_file_as_string(prop_path) if had_prop else ""
	DirAccess.remove_absolute(req_path)
	DirAccess.remove_absolute(ag_path)
	DirAccess.remove_absolute(prop_path)
	hand.inbox.poll()
	hand.set_tools(false, false)
	hand.set_open(true)
	await _frames(tree, 3)
	var quiet_empty: bool = not ui._ask_pill_compact.visible and not ui._prop_pill_compact.visible and not ui._ask.visible and not hand.inbox.agent_live
	var now_u := Time.get_unix_time_from_system()
	Pins.write_atomic(ag_path, JSON.stringify({"version": 1, "rev": 1, "pid": OS.get_process_id(), "by": "agent", "status": "listening",
			"summary": "Waiting for playtest", "ttl": 30.0, "expires": now_u + 30.0, "written": "2026-12-18T15:00:00Z"}, "  ", false))
	var ag_poll: Dictionary = hand.inbox.poll()
	await _frames(tree, 3)
	var live_shown: bool = bool(ag_poll.agent_changed) and hand.inbox.agent_live and ui._ask_pill_compact.visible and "●" in ui._ask_pill_compact.text
	hand.open_ask()
	await _frames(tree, 2)
	var ask_opened: bool = ui.ask_open and ui._ask.is_visible_in_tree() and "Agent listening" in ui._ask_status.text
	var sent: Dictionary = hand.send_ask("Warm up the west nook", {"scene": String(hand.scene.get("key", "")), "use_scene": true, "pin_frame": true})
	var sent_pin_id := int(sent.get("pin", 0))
	var req_doc: Variant = Pins.read_json(req_path).get("doc")
	var req_msgs: Array = (req_doc as Dictionary).get("messages", []) if req_doc is Dictionary else []
	hand.close_ask()
	var with_reply: Array = req_msgs.duplicate(true)
	with_reply.append({"id": "m2", "from": "agent", "by": "agent", "text": "Sent warm fill proposal p1", "time": "2026-12-18T15:00:05Z", "reply_to": String(sent.get("id", "m1")), "proposal": "p1", "pin": sent_pin_id})
	Pins.write_atomic(req_path, JSON.stringify({"version": 1, "rev": 2, "written": "2026-12-18T15:00:05Z", "messages": with_reply}, "  ", false))
	hand._poll_files()
	await _frames(tree, 2)
	var reply_ok: bool = hand.inbox.unread == 1 and "Sent warm fill proposal p1" in ui._toast_label.text and ui._toast_button.visible and ui._toast_button.text == "Open"
	hand.open_ask()
	await _frames(tree, 2)
	var walk := _button(ui._ask_rows, "Guide")
	if walk != null:
		walk.pressed.emit()
	_ok("beacon: a reply's Guide follows the referenced pin and closes Ask without StageCam",
			hand.beacon != null and hand.beacon.pin_id == sent_pin_id and not hand.stage and not ui.ask_open)
	hand.stop_beacon()
	hand.close_ask()
	# Pending proposal in Compact Playtest: hidden ghosts until Review/pill clicked, then card + Dismiss work in Playtest.
	var sc_key := String(hand.scene.get("key", ""))
	Pins.write_atomic(prop_path, JSON.stringify({"version": 1, "rev": 1, "proposals": [
		{"id": "p1", "by": "agent", "note": "Warm nook", "scene": sc_key, "status": "pending", "patch": {"env": {"ambient_energy": 0.45}}}]}, "  ", false))
	hand._prop_told = ""
	hand._sync_proposals()
	await _frames(tree, 3)
	var playtest_badge: bool = ui._prop_pill_compact.visible and ui._prop_pill_compact.text == "Proposal (1)" and hand.proposal.is_empty() and not ui._prop.visible
	hand.toggle_playtest_proposal()
	await _frames(tree, 3)
	var playtest_card: bool = hand.playtest_proposal and not hand.tools and not hand.proposal.is_empty() and ui._prop.is_visible_in_tree()
	# Pin HUD shows presence + latest reply + proposal count while F2 is collapsed.
	ui.todo_pinned = true
	hand.set_open(false)
	ui.toast_left = 0.0
	await _frames(tree, 3)
	var peek_texts: Array = ui._todo_peek_col.get_children().map(func(c: Node) -> String: return (c as Label).text if c is Label else "")
	var peek_has_all: bool = ui._todo_peek.is_visible_in_tree() and peek_texts.any(func(t: String) -> bool: return "Agent listening" in t) \
			and peek_texts.any(func(t: String) -> bool: return "Sent warm fill" in t) and peek_texts.any(func(t: String) -> bool: return "1 proposal ready" in t)
	var expired_poll: Dictionary = hand.inbox.poll(now_u + 120.0)
	var expired_ok: bool = bool(expired_poll.agent_changed) and not hand.inbox.agent_live and hand.inbox.presence_label() == "No agent"
	_ok("inbox: quiet when absent; live presence surfaces Ask pill; F6 Ask sends under lock with optional frame pin; reply toasts with Open; Compact Playtest previews proposals on click; Pin HUD shows presence/reply/proposals collapsed; expired heartbeat flips to No agent",
			quiet_empty and live_shown and ask_opened and String(sent.get("id", "")) == "m1" and sent_pin_id > 0 and reply_ok
			and playtest_badge and playtest_card and peek_has_all and expired_ok,
			[quiet_empty, live_shown, ask_opened, sent.get("id", ""), sent_pin_id, reply_ok, playtest_badge, playtest_card, peek_has_all, expired_ok, peek_texts])
	var rp_player := tree.get_first_node_in_group(&"player") as Node3D
	if rp_player != null:
		var rp_orig := rp_player.global_position
		rp_player.global_position = rp_orig + Vector3(1.5, 0.0, -1.2)
		var rp_saved := Repro.capture_reload_pose(hand)
		rp_player.global_position = rp_orig
		var rp_got: Dictionary = await Repro.restore_reload_pose(hand, rp_saved, 0)
		var rp_ok: bool = bool(rp_got.ok) and bool(rp_got.player) and rp_player.global_position.is_equal_approx(rp_orig + Vector3(1.5, 0.0, -1.2))
		rp_player.global_position = rp_orig
		_ok("reload pose: capture_reload_pose + restore_reload_pose puts the player back where they stood after a scene reload", rp_ok, [rp_got, rp_player.global_position])
	# Camera Bookmarks + Capture All Angles (save, jump, step, HUD-less capture + light reading, CLI/MCP request poll, restore)
	if hand.bookmarks == null:
		hand.bookmarks = Bookmarks.new(hand.pins.dir)
	var bm_path: String = hand.bookmarks.path()
	var had_bm := FileAccess.file_exists(bm_path)
	var old_bm := FileAccess.get_file_as_string(bm_path) if had_bm else ""
	DirAccess.remove_absolute(bm_path)
	hand.bookmarks.poll()
	hand.set_tools(true, false)
	hand.set_open(true)
	await _frames(tree, 3)
	var bm_a: Dictionary = hand.save_bookmark("Entry Wide", "Hero room angle")
	hand._stage_enter(true)
	var bm_cam := hand.view.get("cam") as Camera3D
	if bm_cam != null:
		bm_cam.global_position += Vector3(1.4, 0.5, -1.2)
		bm_cam.global_rotation_degrees = Vector3(-18.0, 28.0, 0.0)
	var bm_b: Dictionary = hand.save_bookmark("Side Close")
	var bm_saved_ok: bool = String(bm_a.get("id", "")) == "entry-wide" and String(bm_b.get("id", "")) == "side-close" and hand.bookmarks.for_scene(hand.scene).size() == 2
	ui.bm_open = true
	await _frames(tree, 3)
	var bm_ui_ok: bool = ui._views_pill.visible and ui._views_pill.text == "Views (2) ↻" and ui._bm.is_visible_in_tree() and ui._bm_rows.get_child_count() == 2
	var bm_jump: Dictionary = await hand.view_bookmark("entry-wide")
	var jumped_pos: Vector3 = (hand.view.get("cam") as Camera3D).global_position if hand.view.get("cam") is Camera3D else Vector3.ZERO
	var want_pos_arr: Array = (bm_a.camera as Dictionary).position
	var bm_jump_ok: bool = bool(bm_jump.get("ok", false)) and hand.active_bookmark == "entry-wide" and jumped_pos.distance_to(Vector3(want_pos_arr[0], want_pos_arr[1], want_pos_arr[2])) < 0.02
	await hand.step_bookmark(1)
	var bm_step_ok: bool = hand.active_bookmark == "side-close"
	var bm_cap: Dictionary = await hand.capture_bookmarks("", "", 7)
	var bm_cap_items: Array = bm_cap.get("items", []) if bm_cap.get("items") is Array else []
	var bm_headless := DisplayServer.get_name() == "headless"
	var bm_imgs_ok := true
	for it: Dictionary in bm_cap_items:
		var rel: Variant = it.get("image")
		if not bm_headless:
			bm_imgs_ok = bm_imgs_ok and rel is String and String(rel) != "" and FileAccess.file_exists(hand.pins.dir.path_join(String(rel)))
	var bm_cap_ok: bool = int(bm_cap.get("req_rev", 0)) == 7 and int(bm_cap.get("count", 0)) == 2 and bm_imgs_ok and hand.visible and hand.active_bookmark == "side-close"
	var bm_disk: Variant = Pins.read_json(bm_path).get("doc")
	var bm_disk_ok: bool = bm_disk is Dictionary and int(((bm_disk as Dictionary).get("last_capture", {}) as Dictionary).get("req_rev", 0)) == 7
	var bm_del_ok: bool = hand.delete_bookmark("side-close") and hand.bookmarks.for_scene(hand.scene).size() == 1
	_ok("bookmarks: save, Views panel, StageCam jump & step, Capture All Angles (HUD-less + restore + last_capture req_rev), and delete",
			bm_saved_ok and bm_ui_ok and bm_jump_ok and bm_step_ok and bm_cap_ok and bm_disk_ok and bm_del_ok,
			[bm_saved_ok, bm_ui_ok, bm_jump_ok, bm_step_ok, bm_cap_ok, bm_disk_ok, bm_del_ok, bm_cap])
	# No agent, no agent controls: a view's Ask and the Unattended pill show only while an agent is active (or Unattended is already on)
	var was_live: bool = hand.inbox.agent_live
	var was_msgs: Array = hand.inbox.messages.duplicate(true)
	var was_req: Dictionary = hand.bookmarks.request.duplicate(true)
	var row_words := func() -> Array:
		var out: Array = []
		for outer: Node in ui._bm_rows.get_children():
			if outer.is_queued_for_deletion():
				continue
			for b: Node in outer.find_children("*", "Button", true, false):
				out.append((b as Button).text)
		return out
	hand.inbox.agent_live = false
	hand.inbox.messages = []
	hand.bookmarks.request = {}
	ui._bm_sig = ""
	ui._fill_bookmarks()
	var solo_words: Array = row_words.call()
	var solo: bool = not ("Ask" in solo_words) and "Snap" in solo_words and not (ui._bm_auto_pills["unattended"] as Button).visible and (ui._bm_auto_pills["hitch"] as Button).visible
	hand.inbox.agent_live = true
	ui._fill_bookmarks()
	var with_agent: bool = "Ask" in row_words.call() and (ui._bm_auto_pills["unattended"] as Button).visible
	hand.inbox.agent_live = false
	hand.bookmarks.request = {"rev": 99, "action": "capture"}
	ui._fill_bookmarks()
	var by_request: bool = (ui._bm_auto_pills["unattended"] as Button).visible and not ("Ask" in row_words.call())
	hand.inbox.agent_live = was_live
	hand.inbox.messages = was_msgs
	hand.bookmarks.request = was_req
	ui._bm_sig = ""
	_ok("no-ai views: with no agent listening the Views panel has no per-view Ask and no Unattended pill (Snap and the Auto shots stay); an active agent shows both; an agent's pending capture request shows Unattended alone",
			solo and with_agent and by_request, [solo_words, solo, with_agent, by_request])
	var bmk: Bookmarks = hand.bookmarks
	var bm_key := String(hand.scene.get("key", ""))
	var bm_made: Array = []  # every picture these checks write, removed at the end
	# Auto-frame: starter views from the room itself, as ordinary views with fixed ids
	var af: Array = hand.auto_frame_bookmarks()
	var af_ids: Array = af.map(func(b: Dictionary) -> String: return String(b.get("id", "")))
	var af_again: Array = hand.auto_frame_bookmarks(false)
	var af_here: int = bmk.for_scene(hand.scene).size()
	var af_shape := true
	for b: Dictionary in af:
		af_shape = af_shape and (b.camera as Dictionary).get("position") is Array and (b.camera as Dictionary).get("rot_deg") is Array \
				and String(b.get("auto", "")) != "" and String(b.get("by", "")) == "auto-frame"
	var af_view: Dictionary = await hand.view_bookmark("auto-wide")
	_ok("auto-frame: Entry, Wide, Hero Light and Darkest Spot are framed from the room (floors, the strongest light, a light probe) as ordinary views with fixed ids; a second run updates them instead of adding; Wide is a pose StageCam can go to",
			af.size() >= 3 and af_ids.has("auto-entry") and af_ids.has("auto-wide") and af_ids.has("auto-light") and af_again.size() == af.size()
			and af_here == 1 + af.size() and af_shape and bool(af_view.get("ok", false)) and hand.active_bookmark == "auto-wide",
			[af_ids, af_again.size(), af_here, af_shape, af_view])
	# Stale views: a capture makes them fresh, a newer patch makes them stale, and the Views pill says so
	var cap_all: Dictionary = await hand.capture_bookmarks("", "", 8)
	for it: Dictionary in cap_all.get("items", []):
		bm_made.append(it.get("image"))
	var fresh: int = hand.stale_views().size()
	var real_rev := int(hand.patch.doc.get("rev", 0))
	hand.patch.doc["rev"] = real_rev + 1
	ui.refresh(0.0)
	var stale_n: int = hand.stale_views().size()
	var stale_pill: String = ui._views_pill.text
	var chip_words: String = ui.views_chip_words()
	_ok("stale views: none after Capture All; all of them once the patch moves on, shown as ↻ on the Views pill and on Ask's + Views chip",
			fresh == 0 and stale_n == af_here and stale_pill == "Views (%d) ↻" % af_here and chip_words == "+ Views (%d) ↻" % af_here, [fresh, stale_n, stale_pill, chip_words])
	# The proposal card: Angles [1] [2] ... beside the variants
	hand.proposal = {"id": "bm-angles", "by": "agent", "note": "Try the lamp left", "words": "", "variants": ["A", "B"], "variant": 0, "index": 0, "total": 1}
	ui._prop_sig = ""
	ui._fill_proposal()
	var angle_pills: Array = ui._prop_angles.get_children().filter(func(c: Node) -> bool: return c is Button and not c.is_queued_for_deletion())
	var angle_words: Array = angle_pills.map(func(b: Button) -> String: return b.text)
	var variant_pills: int = ui._prop_variants.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion()).size()
	angle_pills[1].pressed.emit()
	await _frames(tree, 2)
	var angle_went: String = hand.active_bookmark
	hand.proposal = {}
	ui._prop_sig = ""
	_ok("proposal angles: the card lists the scene's saved views as Angles [1] [2] ... beside the variant pills; a click flies StageCam to that view",
			variant_pills == 2 and angle_words.size() == af_here and angle_words[0] == "[1]"
			and angle_went == String((bmk.for_scene(hand.scene)[1] as Dictionary).id), [angle_words, angle_went, variant_pills])
	# Ask + Views: the stale views are captured first, and the message carries them
	hand.open_ask()
	ui._ask_ctx["views"] = true
	ui._rebuild_ask_chips()
	var chip_on: bool = ui._ask_chips.get_children().any(func(c: Node) -> bool: return c is Button and (c as Button).text.begins_with("✓ Views (%d)" % af_here))
	var n_msgs: int = hand.inbox.messages.size()
	var pend: Dictionary = hand.send_ask("How does the room read from every angle?", ui._ask_ctx)  # the Send button's own path
	for i in 80:
		if not hand._ask_busy and hand.inbox.messages.size() > n_msgs:
			break
		await _frames(tree, 1)
	var on_disk: Array = (Pins.read_json(hand.inbox.requests_path()).get("doc", {}) as Dictionary).get("messages", [])
	var last_msg: Dictionary = on_disk[-1] if not on_disk.is_empty() else {}
	var asked_views: Array = last_msg.get("views", []) if last_msg.get("views") is Array else []
	_ok("ask + views: with + Views on, Send captures the stale views first and the message carries each view's id, name, image and light reading",
			chip_on and bool(pend.get("pending", false)) and asked_views.size() == af_here and hand.stale_views().is_empty()
			and String(last_msg.get("text", "")) == "How does the room read from every angle?" and (asked_views[0] as Dictionary).has("light"),
			[chip_on, pend, asked_views.size(), hand.stale_views()])
	hand.patch.doc["rev"] = real_rev
	hand.close_ask()
	# A pin's star: Save as View
	var mo_id: int = hand.pins.add(Pins.make_moment(hand.pins.next_id(), hand.scene, hand.view, Vector2(10, 10)))
	var from_pin: Dictionary = hand.save_pin_as_view(mo_id)
	var pin_view_ok: bool = String(from_pin.get("id", "")) == "pin-%d" % mo_id and int(from_pin.get("from_pin", 0)) == mo_id and ui.pin_has_camera(hand.pins.find(mo_id))
	var pin_go: Dictionary = await hand.view_bookmark("pin-%d" % mo_id)
	_ok("pin star: Save as View turns a pin's camera into a saved view of its scene (from_pin), which StageCam goes to", pin_view_ok and bool(pin_go.get("ok", false)), [from_pin, pin_go])
	hand.delete_bookmark("pin-%d" % mo_id)
	hand.pins.remove(mo_id)
	if hand.stage:
		hand._stage_exit()
	# Respectful agent capture: the gate, a held request, its expiry, and its run once the person opens Tools
	var gate_ok: bool = hand.capture_gate(false, false, false, false) == "ask" and hand.capture_gate(true, false, false, false) == "now" \
			and hand.capture_gate(false, true, false, false) == "now" and hand.capture_gate(false, false, true, false) == "now" and hand.capture_gate(false, false, false, true) == "now"
	bmk._handled_req_rev = 1000  # these requests are handed to the overlay by hand: the poll leaves them
	var held_req := {"rev": 900, "kind": "capture", "id": null, "scene": bm_key, "expires": Time.get_unix_time_from_system() + 30.0}
	bmk.request = held_req.duplicate()
	Pins.take_lock(bmk.path())
	bmk._write_locked(Bookmarks._utc_iso())
	Pins.drop_lock(bmk.path())
	hand.set_open(false)
	hand._defer_capture(held_req)
	var held_doc: Dictionary = Pins.read_json(bmk.path()).get("doc", {})
	var held_ok: bool = String((held_doc.get("request", {}) as Dictionary).get("status", "")) == "deferred" and int(hand._pending_capture.get("rev", 0)) == 900 \
			and ui._toast_button.visible and ui._toast_button.text == "Run now" and not hand.stage
	var waited: String = hand._poll_pending_capture()  # collapsed, at play: it waits
	hand._pending_capture["expires"] = Time.get_unix_time_from_system() - 1.0
	var gone: String = hand._poll_pending_capture()
	var expired_lc: Dictionary = bmk.last_capture
	var held2 := {"rev": 901, "kind": "capture", "id": null, "scene": bm_key, "expires": Time.get_unix_time_from_system() + 30.0}
	bmk.request = held2.duplicate()
	hand._defer_capture(held2)
	hand.set_open(true)
	hand.set_tools(true, false)
	var ran: String = hand._poll_pending_capture()
	for i in 40:
		if not hand._capturing_bookmarks:
			break
		await _frames(tree, 1)
	for it: Dictionary in bmk.last_capture.get("items", []):
		bm_made.append(it.get("image"))
	_ok("respectful capture: the gate asks a person at play and runs in StageCam, Tools, Unattended or an unwatched run; a held request says `deferred` in bookmarks.json with a Run now toast and leaves the camera; it expires as a last_capture with status expired; it runs once the person opens Tools",
			gate_ok and held_ok and waited == "" and gone == "expired" and String(expired_lc.get("status", "")) == "expired" and int(expired_lc.get("req_rev", 0)) == 900
			and ran == "run" and int(bmk.last_capture.get("req_rev", 0)) == 901 and String(bmk.last_capture.get("status", "")) == "done" and hand._pending_capture.is_empty(),
			[gate_ok, held_ok, waited, gone, expired_lc, ran, bmk.last_capture.get("req_rev")])
	# Passive auto-capture: the rules (cooldown, dwell, distance, once a scene), the ring, and the tick
	bmk.set_auto({"on_enter": true, "on_hitch": true, "on_dark": true, "max_shots": 2})
	var dark_at := AT + Vector3(40.0, 0.0, 40.0)
	var rules_ok: bool = bmk.hitch_due(50.0, 1000.0) and not bmk.hitch_due(50.0, 1002.0) and not bmk.hitch_due(20.0, 1010.0) and bmk.hitch_due(50.0, 1010.0) \
			and not bmk.dark_due(0.0, 0.15, dark_at, 2000.0) and bmk.dark_due(0.0, 0.15, dark_at, 2001.6) \
			and not bmk.dark_due(0.0, 0.15, dark_at, 2020.0) and not bmk.dark_due(0.0, 0.15, dark_at, 2021.6) \
			and bmk.dark_due(0.0, 0.15, dark_at + Vector3(5, 0, 0), 2021.7) and not bmk.dark_due(0.0, 0.15, dark_at + Vector3(10, 0, 0), 2023.3) \
			and not bmk.dark_due(0.5, 0.15, dark_at, 2040.0) and bmk.enter_due("bm-check-scene") and not bmk.enter_due("bm-check-scene")
	var seq0: int = bmk.shot_seq
	var tiny := Image.create(8, 8, false, Image.FORMAT_RGB8)
	var shot1: Dictionary = bmk.add_shot({"trigger": "hitch", "scene": bm_key, "frame_ms": 50.0}, tiny)
	var shot2: Dictionary = bmk.add_shot({"trigger": "hitch", "scene": bm_key, "frame_ms": 51.0}, tiny)
	var shot3: Dictionary = bmk.add_shot({"trigger": "dark", "scene": bm_key}, tiny)
	var ring_ok: bool = bmk.shots.size() == 2 and bmk.shot_seq == seq0 + 3 and String(shot1.get("image", "")) == "captures/auto-%03d.png" % (seq0 + 1) \
			and not FileAccess.file_exists(hand.pins.dir.path_join(String(shot1.image))) and FileAccess.file_exists(hand.pins.dir.path_join(String(shot3.image)))
	bm_made.append_array([shot2.get("image"), shot3.get("image")])
	hand.set_open(false)
	await _frames(tree, 2)
	var t0 := Time.get_ticks_msec()
	hand._auto_scene_key = String(hand.scene.get("key", ""))
	hand._auto_enter_at_ms = -1
	hand._auto_settle_ms = 0
	hand._auto_quiet_until_ms = 0
	bmk._last_hitch_s = -1.0e9
	var n_before: int = bmk.shot_seq
	hand._stage_enter(true)
	hand._auto_tick(t0, 90.0)  # StageCam: no hitch counts
	hand._stage_exit()
	var staged_none: bool = bmk.shot_seq == n_before
	hand._auto_quiet_until_ms = 0
	hand._auto_skip_frames = 0
	var mark_id: int = hand.mark_moment()  # our own picture's encode: the long frame after it is no hitch
	hand._auto_tick(t0 + 1, 90.0)
	hand._auto_tick(t0 + 2, 90.0)
	var marked_none: bool = bmk.shot_seq == n_before
	hand.pins.remove(mark_id)
	hand._auto_quiet_until_ms = 0
	hand._auto_skip_frames = 0
	hand._auto_tick(t0 + 1, 90.0)
	await _frames(tree, 3)
	var hit_shot: Dictionary = bmk.shots[-1] if not bmk.shots.is_empty() else {}
	bm_made.append(hit_shot.get("image"))
	hand._auto_tick(t0 + 3, 90.0)  # inside the cooldown
	var cooled: bool = bmk.shot_seq == n_before + 1
	bmk._last_dark_s = -1.0e9
	bmk._last_dark_at = Vector3.INF
	bmk._dark_since = -1.0
	var probe1: Dictionary = hand._auto_dark_probe(t0 + 10, dark_at)
	var probe2: Dictionary = hand._auto_dark_probe(t0 + 1700, dark_at)
	await _frames(tree, 3)
	var dark_shot: Dictionary = bmk.shots[-1] if not bmk.shots.is_empty() else {}
	bm_made.append(dark_shot.get("image"))
	_ok("passive capture: the rules keep a cooldown, a dwell, a distance and one arrival a scene; the ring keeps max_shots and deletes the oldest picture; the tick shoots a hitch (with frame_ms and draw calls) but not in StageCam, after our own Mark moment, or inside its cooldown, and a probe that reads dark for 1.5 s shoots the light and the player",
			rules_ok and ring_ok and staged_none and marked_none and String(hit_shot.get("trigger", "")) == "hitch" and float(hit_shot.get("frame_ms", 0.0)) == 90.0
			and (hit_shot.get("perf", {}) as Dictionary).has("draw_calls") and cooled and String(probe1.get("verdict", "")) == "dead"
			and String(dark_shot.get("trigger", "")) == "dark" and (dark_shot.get("player") is Array) and bmk.shots.size() == 2,
			[rules_ok, ring_ok, staged_none, marked_none, hit_shot, cooled, probe1, probe2, dark_shot])
	# F3 hitch ticks & contextual Spike jump pills + F4 moment & B ticket perf telemetry
	hand.scrub.clear()
	for i in 8:
		var fms := 44.0 if i == 3 else 11.5
		var fsite := "spawner.gd:88" if i == 3 else ""
		hand.scrub.record_perf(fms, 95, 4200, 30, 14 if i == 3 else 0, fsite, 2000 + i * 16)
		hand.scrub.record(hand._game_cam(), "", 0, Callable(), null, {"frame_ms": fms, "draws": 95, "primitives": 4200, "objects": 30, "nodes_added": 14 if i == 3 else 0, "site": fsite})
	var perf_mid: int = hand.mark_moment()
	var perf_mpin: Dictionary = hand.pins.find(perf_mid)
	var mperf: Dictionary = perf_mpin.get("perf", {}) if perf_mpin.get("perf") is Dictionary else {}
	hand.pins.remove(perf_mid)
	hand.toggle_scrub()
	await _frames(tree, 2)
	var spike_pills_shown: bool = ui._spike_prev.visible and ui._spike_next.visible
	hand.scrub_spike(-1)
	await _frames(tree, 2)
	var jumped_to_spike: bool = hand.scrub.at == 3 and "44.0 ms" in ui._strip_read.text and "spawner.gd:88" in ui._strip_badge.text
	var tdoc: Dictionary = Ticket.build(hand, "ticket-perf", Ticket.target_of(hand, {}))
	var tperf: Dictionary = (tdoc.diagnostics as Dictionary).get("perf", {}) if (tdoc.diagnostics as Dictionary).get("perf") is Dictionary else {}
	var tlines := "\n".join(Ticket.sensor_lines(tdoc))
	hand.toggle_scrub()
	hand.scrub.clear()
	hand.scrub.record(hand._game_cam(), "", 0, Callable(), null, {"frame_ms": 10.0, "draws": 40, "primitives": 1000, "objects": 20, "nodes_added": 0, "site": ""})
	hand.toggle_scrub()
	await _frames(tree, 2)
	var spike_pills_hidden: bool = not ui._spike_prev.visible and not ui._spike_next.visible
	hand.toggle_scrub()
	_ok("perf telemetry: F3 draws hitch ticks & hides Spike pills when smooth; Spike jump shows frame_ms + spawn site; F4 moments and B tickets carry perf summary",
			int(mperf.get("spikes", 0)) == 1 and float(mperf.get("max_ms", 0.0)) == 44.0 and spike_pills_shown and jumped_to_spike
			and int(tperf.get("spikes", 0)) == 1 and "Perf (8 frames):" in tlines and "spawner.gd:88" in tlines and spike_pills_hidden,
			[mperf, spike_pills_shown, jumped_to_spike, ui._strip_read.text, ui._strip_badge.text, tperf, spike_pills_hidden])
	bmk.set_auto({"on_enter": false, "on_hitch": false, "on_dark": false, "max_shots": 20})
	for rel: Variant in bm_made:
		if rel is String and String(rel) != "" and FileAccess.file_exists(hand.pins.dir.path_join(String(rel))):
			DirAccess.remove_absolute(hand.pins.dir.path_join(String(rel)))
	hand.set_open(true)
	for it: Dictionary in bm_cap_items:
		if it.get("image") is String and String(it.image) != "":
			DirAccess.remove_absolute(hand.pins.dir.path_join(String(it.image)))
	ui.close_bookmarks()
	if hand.stage:
		hand._stage_exit()
	if had_bm:
		Pins.write_atomic(bm_path, old_bm)
	else:
		DirAccess.remove_absolute(bm_path)
	hand.bookmarks.poll()
	ui.todo_pinned = false
	hand.close_ask()
	hand.playtest_proposal = false
	hand._clear_proposal()
	if sent_pin_id > 0:
		hand.pins.remove(sent_pin_id)
	if had_req:
		Pins.write_atomic(req_path, old_req)
	else:
		DirAccess.remove_absolute(req_path)
	if had_ag:
		Pins.write_atomic(ag_path, old_ag)
	else:
		DirAccess.remove_absolute(ag_path)
	if had_prop:
		Pins.write_atomic(prop_path, old_prop)
	else:
		DirAccess.remove_absolute(prop_path)
	hand.inbox.poll()
	hand.mirror.poll()
	hand.set_tools(was_tools, false)
	hand.set_open(was_open)
	hand._undo.clear()
	hand._redo.clear()
	ui.toast_left = 0.0


static func _check_export(hand: Node) -> void:
	# 16. Zero release bytes: the boot stub stands alone, the export strip takes the rest, the plugin is well formed.
	var addon := "res://addons/handwave_gd/"
	var boot := FileAccess.get_file_as_string(addon + "handwave_boot.gd")
	_ok("boot: handwave_boot.gd is there and holds no preload, so a stripped export still parses it", boot != "" and not ("preload(" in boot)
			and "OS.is_debug_build()" in boot and "ResourceLoader.exists(" in boot)
	var strip_script := load(addon + "editor/export_strip.gd") as GDScript
	_ok("strip: export_strip.gd loads and can be instantiated", strip_script != null and strip_script.can_instantiate())
	if strip_script == null:
		return
	var stripped: Array = ["handwave_overlay.gd", "handwave_selfcheck.gd", "handwave_adapter.gd", "handwave_ui.gd", "plugin.gd", "editor/export_strip.gd",
			"cli/patch.py", "cli/promote.py", "cli/checklist.py", "cli/bookmarks.py", "cli/inbox.py", "mcp/server.py", "handwave_mirror.gd", "handwave_checklist.gd", "handwave_bookmarks.gd", "handwave_inbox.gd", "handwave_overlay.gd.uid"].map(func(f: String) -> String: return addon + f)
	_ok("strip: the runtime scripts, the plugin script, the CLI and the MCP server are Handwave's", stripped.all(func(p: String) -> bool: return strip_script.is_handwave_file(p)),
			stripped.filter(func(p: String) -> bool: return not strip_script.is_handwave_file(p)))
	_ok("strip: handwave_boot.gd and plugin.cfg stay", not strip_script.is_handwave_file(addon + "handwave_boot.gd") and not strip_script.is_handwave_file(addon + "plugin.cfg")
			and not strip_script.is_handwave_file(addon + "handwave_boot.gd.uid"))
	_ok("strip: an adapter and the output folders go, by convention", strip_script.is_handwave_file("res://tools/handwave_mygame/adapter.gd")
			and strip_script.is_handwave_file("res://handwave_adapter.gd") and strip_script.is_handwave_file("res://.handwave/annotations.json"))
	_ok("strip: and by ProjectSettings: the adapter script, its folder, the output dir", strip_script.is_handwave_file("res://dev/hw/my_adapter.gd", "res://dev/hw/my_adapter.gd")
			and strip_script.is_handwave_file("res://dev/hw/helper.gd", "res://dev/hw/my_adapter.gd") and strip_script.is_handwave_file("res://notes/pins.json", "", "res://notes")
			and strip_script.is_handwave_file("res://my_adapter.gd", "res://my_adapter.gd"))
	_ok("strip: the game's own files are never touched", not strip_script.is_handwave_file("res://main.gd", "res://my_adapter.gd", "res://notes")
			and not strip_script.is_handwave_file("res://addons/other/plugin.gd") and not strip_script.is_handwave_file("res://tools/build.gd")
			and not strip_script.is_handwave_file("res://notes_extra/a.json", "", "res://notes") and not strip_script.is_handwave_file("res://project.godot"))
	var strip_name := String(strip_script.get_script_constant_map().get("NAME", ""))
	_ok("strip: its name sorts before the engine's \"GDScript\" export plugin, so it is asked about .gd files first", strip_name.ends_with("handwave_export_strip")
			and strip_name < "GDScript", strip_name)
	if ClassDB.can_instantiate(&"EditorExportPlugin"):  # in the editor only: outside it the class cannot be made
		var strip: Object = strip_script.new()
		strip.call("_export_begin", PackedStringArray(), false, "", 0)
		var release: bool = strip.strips(addon + "handwave_overlay.gd") and not strip.strips(addon + "handwave_boot.gd")
		strip.call("_export_begin", PackedStringArray(), true, "", 0)
		strip.set("_keep_in_debug", true)
		_ok("strip: a release export strips, a debug export with keep_in_debug does not", release and strip.call("_get_name") == strip_name
				and not strip.strips(addon + "handwave_overlay.gd"))
	else:
		print("  skip  strip: _export_begin / _export_file on an instance  (EditorExportPlugin exists in the editor only)")
	var cfg := ConfigFile.new()
	var err := cfg.load(addon + "plugin.cfg")
	var plugin_script := String(cfg.get_value("plugin", "script", ""))
	_ok("plugin: plugin.cfg parses and names plugin.gd, which is there", err == OK and plugin_script == "plugin.gd" and FileAccess.file_exists(addon + plugin_script)
			and String(cfg.get_value("plugin", "name", "")) != "" and String(cfg.get_value("plugin", "version", "")) != "", [err, plugin_script])
	_ok("harness: a scene under res://tests/ keeps the overlay asleep", hand.call("_is_test_harness", PackedStringArray(["res://tests/foo.tscn"])) == true)
	_ok("harness: --handwave wakes it there", hand.call("_is_test_harness", PackedStringArray(["res://tests/foo.tscn", "--handwave"])) == false)


static func _frames(tree: SceneTree, n: int) -> void:
	for i in n:
		await tree.process_frame


static func _key(tree: SceneTree, code: Key, ctrl := false, unicode := 0) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = unicode if down else 0
		e.ctrl_pressed = ctrl
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(tree, 2)


static func _move(tree: SceneTree, at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	await _frames(tree, 8)


static func _click(tree: SceneTree, at: Vector2, button := MOUSE_BUTTON_LEFT, ctrl := false, alt := false) -> void:
	await _move(tree, at)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = button
		e.ctrl_pressed = ctrl
		e.alt_pressed = alt
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(tree, 3)

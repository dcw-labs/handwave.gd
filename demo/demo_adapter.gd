extends HandwaveAdapter
## The demo's adapter, and a reference for your own: override only what your game knows better than the defaults.
## Point ProjectSettings "handwave/adapter/script" at it (see project.godot). A release export strips it.

const Demo := preload("res://demo_main.gd")
const Zones := preload("res://addons/handwave_gd/handwave_zones.gd")
const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const WIRE_DEMOS := ["wire-toolbelt", "wire-metadata", "wire-retarget", "wire-recipe", "wire-recipe-refused", "wire-recipe-applied", "wire-light", "wire-light-placed", "lesson", "lesson-wire"]
const LAUNCH_DEMOS := ["launch", "launch-export", "launch-fix"]  # the 20-second loop on FloatingCrate, a picture each
const LAUNCH_NOTE := "I can walk underneath this"
const CRATE := ^"Props/FloatingCrate"  # the one node of the room the scene file holds: bug 4
const LIGHT_SPOT := Vector3(2.0, 0.0, -0.5)  # a bare place on the floor: where the wire-light pictures and checks point
const ACTORS: Array[Dictionary] = [
	{"id": "sentinel", "label": "Sentinel", "category": "Guards", "asset": "demo://sentinel", "kind": "hd2d", "scale": 1.0, "facing": "S", "tint": Color(1.0, 0.75, 0.35)},
	{"id": "wraith", "label": "Wraith", "category": "Spirits", "asset": "demo://wraith", "kind": "hd2d", "scale": 1.0, "facing": "S", "tint": Color(0.45, 0.85, 1.0)},
]


func scene_key(view: Dictionary) -> Dictionary:
	## The name pins and patches are filed under: one room, whatever its root node is called.
	var out := super(view)
	out.key = "demo_room"
	out.place = "stone & timber room"
	return out


func player_position(view: Dictionary) -> Variant:
	## Where the heat-map's walk starts and what a pin records as "the player stood here".
	var port := view.get("viewport") as Viewport
	var player := port.get_tree().get_first_node_in_group(&"player") as Node3D if port != null else null
	return player.global_position if player != null else null


func asset_roots() -> PackedStringArray:
	## The folders + Prop and Swap list.
	return PackedStringArray(["res://props"])


func actor_catalog() -> Array[Dictionary]:
	## The figures + Actor can place.
	return ACTORS


func instantiate_actor(entry: Dictionary) -> Node3D:
	for actor: Dictionary in ACTORS:
		if actor.id == entry.get("id"):
			return Demo.make_actor(actor.tint)
	return null


func describe_volume(node: Node3D, volume: Dictionary) -> Dictionary:
	## Layer V: the player walks, so it is no placement fault. {} leaves it out.
	return {} if node.is_in_group(&"player") or node.get_parent().is_in_group(&"player") else volume


func hud_obstacles(_view: Dictionary, tree: SceneTree) -> Array[Rect2]:
	## The game's own top bar: Handwave lays its strip and its card out round it. Handwave finds a CanvasLayer's
	## Controls by itself; this hook is for a HUD it cannot see (one drawn in code, or inside a SubViewport).
	var bar := tree.current_scene.get_node_or_null(^"Hud/TopBar") as Control if tree.current_scene != null else null
	return [bar.get_global_rect()] if bar != null else []


func keeps_click(view: Dictionary, screen: Vector2) -> bool:
	## The top bar's lesson pill (Try the lantern, Skip, Close) is the room's with Handwave open too.
	var port := view.get("viewport") as Viewport
	var pill := port.get_tree().current_scene.find_child("Lesson", true, false) as Control if port != null else null
	return pill != null and pill.get_global_rect().has_point(screen)


# --- [4] Wire: what this room's code can run, and Try action

func supported_actions(node: Node) -> Array[String]:
	## A light turns off, on and over; nothing else here takes an action, so a wire to a table is metadata only.
	return Demo.supported_actions(node) + super(node)


func test_behavior(target: Dictionary, behaviors: Dictionary) -> String:
	## Try action: the room's own code does the action to the wire's target (the node itself with none), and the line
	## says what was seen. An action the room has no code for runs nothing, and the line says that.
	var node: Node = target.get("target_node") if String(behaviors.get("target", "")) != "" else target.get("subject")
	if node == null or not is_instance_valid(node):
		return "Nothing ran: no node is named '%s'" % behaviors.get("target", "")
	var said := Demo.run_action(Zones.action(behaviors), node)
	return said if said != "" else "Metadata only — %s · nothing ran" % action_compatible(Zones.action(behaviors), node).reason


func selfcheck(hand: Node) -> Array:
	## The room's one live wire, end to end, in the running game: read, tried, changed, undone, cancelled, walked.
	var room: Node = hand.get_tree().current_scene
	var zone := room.find_child("LanternZone", true, false) as Area3D
	var lantern := room.find_child("Lantern", true, false) as Light3D
	var hearth := room.find_child("HearthFire", true, false) as Light3D
	var player := hand.get_tree().get_first_node_in_group(&"player") as Node3D
	var home := player.global_position
	var out: Array = []
	var walk_in := func(into: Node3D) -> void:  # out of the zone, then into it: the body is seen to enter
		for at: Vector3 in [home, into.global_position]:
			player.global_position = at
			for i in 4:
				await hand.get_tree().physics_frame
	hand.set_mode(4)
	hand._lock_node(zone)
	hand._undo.clear()
	var links: Dictionary = hand.connections()
	var apart := func() -> bool:  # the drawer and the card are both up and do not overlap
		hand.ui.refresh(0.0)
		return hand.ui._wire.visible and hand.ui._card.visible and not hand.ui._wire.get_global_rect().intersects(hand.ui._card.get_global_rect())
	var room_ok: bool = apart.call()
	out.append(["demo wire: LanternZone reads When the player enters -> Turn off -> Target Lantern; the light can take the action; Affects names Lantern, Lantern is Fired by the zone, and Signals lists the zone's real body_entered connection",
			Zones.sentence(hand.behaviors()) == "When the player enters -> Turn off -> Target Lantern" and hand.wire_status().status == "compatible" and hand.wire_status().node == lantern
			and links.outgoing.size() == 1 and links.outgoing[0].node == lantern and links.signals.map(func(l: Dictionary) -> String: return l.words) == ["body_entered -> %s._on_zone_entered" % room.name]
			and hand.connections({"subject": lantern}).incoming.map(func(l: Dictionary) -> Node: return l.node) == [zone], [hand.wire_status(), links.signals.map(func(l: Dictionary) -> String: return l.words)]])
	var said: String = hand.wire_primary()
	out.append(["demo wire: Try action turns Lantern off in the running game and says what was seen", said == "Lantern turned off" and not lantern.visible and hearth.visible, said])
	lantern.visible = true
	hand.set_behavior("event", "open")
	hand.set_behavior("target", "Table")
	var held: Dictionary = hand.wire_status()
	var held_ok: bool = apart.call()
	var shown: String = hand.wire_primary()
	out.append(["demo wire: open -> Table is metadata only: no compatible mark, the pill shows the wire and runs nothing, and the adapter's own Try says the same",
			held.status == "metadata_only" and held.ok == false and held.reason == "Table has no 'open' action" and shown == "Metadata only — Table has no 'open' action · nothing ran"
			and test_behavior({"target_node": held.node}, hand.behaviors()) == shown, [held, shown]])
	out.append(["demo wire: in the room at 1280 x 720 the Behavior drawer stands clear of the card, for the compatible wire and for the metadata-only one (a longer card)", room_ok and held_ok, [room_ok, held_ok]])
	hand.undo()
	hand.undo()
	hand._undo.clear()
	hand._redo.clear()
	hand.toggle_pick_target()
	var prompt: String = hand.pick_prompt()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	var kept: bool = hand.picking_target == "target" and hand.behaviors().target == "Lantern" and hand.locked.subject == zone  # the old wire is the one drawn while the pointer looks for a new one
	var cancelled: bool = hand._key(esc) and hand.picking_target == "" and hand.behaviors().target == "Lantern" and hand._undo.is_empty()
	hand.toggle_pick_target()
	var moved: bool = hand.pick_target(hearth) and hand.behaviors().target == "HearthFire" and hand._undo.size() == 1 and hand.can_undo_target() and hand.locked.subject == zone
	hand.undo_target()
	var back: bool = hand.behaviors().target == "Lantern" and zone.get_meta(Zones.BEHAVIOR).target == "Lantern" and not hand.can_undo_target()
	out.append(["demo wire: Change target keeps the zone locked and its wire on Lantern while a new target is looked for; Esc cancels with nothing written; a click on HearthFire moves the wire as one undo step, and Undo target puts Lantern back",
			prompt == "Point at new target to preview · Click to apply · Esc cancels" and kept and cancelled and moved and back, [prompt, kept, cancelled, moved, back]])
	await walk_in.call(zone)
	var first := [lantern.visible, hearth.visible, room.last_action]
	lantern.visible = true
	hand.redo()  # the wire is on HearthFire again
	await walk_in.call(zone)
	var second := [lantern.visible, hearth.visible, room.last_action]
	out.append(["demo wire: the player walking into LanternZone turns off the light the wire is on: Lantern, and after the change of target HearthFire",
			first == [false, true, "Lantern turned off"] and second == [true, false, "HearthFire turned off"], [first, second]])
	hearth.visible = true
	hand.undo()  # the wire is on Lantern again
	out.append_array(await _check_lesson(hand, room, zone, walk_in))
	out.append_array(await _check_recipe(hand, room, esc, walk_in))
	out.append_array(await _check_wire_light(hand, room, walk_in))
	player.global_position = home
	out.append_array(await _check_launch(hand, room))
	player.global_position = home
	return out


func _check_lesson(hand: Node, room: Node, zone: Area3D, walk_in: Callable) -> Array:
	## Try the lantern, as a person does it: the bar's pill is clicked through the engine's own input with Handwave
	## open, the player walks, the wire is moved with Change target and put back with Undo target.
	var lantern := room.find_child("Lantern", true, false) as Light3D
	var hearth := room.find_child("HearthFire", true, false) as Light3D
	var pill := room.find_child("Lesson", true, false) as Button
	var words := room.find_child("Controls", true, false) as Label
	var frames := func(n: int) -> void:
		for i in n:
			await hand.get_tree().process_frame
	var press := func() -> void:  # a click as the window hands it on: Handwave has it first, and leaves it to the bar's pill (keeps_click)
		for down: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.position = pill.get_global_rect().get_center()
			click.global_position = click.position
			room.get_viewport().push_input(click)
		await frames.call(2)
	var seen := func() -> Array:
		return [room.lesson, pill.text, lantern.visible, hearth.visible, String(zone.get_meta(Zones.BEHAVIOR).target)]
	var was_open: bool = hand.open
	hand.set_open(true)
	hand._lock_node(zone)
	hand._undo.clear()
	var idle: bool = room.lesson == -1 and pill.text == "Try the lantern" and words.text == Demo.HUD_TEXT
	await press.call()
	var steps: Array = [seen.call()]
	var asks: bool = words.text.begins_with("Try the lantern · 1 of 4\nWalk into the glowing amber box") and hand.locked.get("subject") == zone  # the click was the bar's, not a pick
	await walk_in.call(zone)
	steps.append(seen.call())
	hand.toggle_pick_target()
	hand.pick_target(hearth)
	await frames.call(2)
	steps.append(seen.call())
	await walk_in.call(zone)
	steps.append(seen.call())
	hand.undo_target()
	await frames.call(2)
	steps.append(seen.call())
	await walk_in.call(zone)
	steps.append(seen.call())
	var done: bool = words.text.begins_with("Try the lantern · done · Lantern went dark")
	await press.call()
	steps.append(seen.call())
	var out: Array = [["demo lesson: Try the lantern on the top bar goes through its steps as each thing is done: a walk into LanternZone turns Lantern off, Change target moves the wire to HearthFire (both lamps are lit again), a walk turns HearthFire off, Undo target puts the wire back on Lantern (lit again), a last walk turns Lantern off, and Close lists the keys again",
			idle and asks and done and words.text == Demo.HUD_TEXT and steps == [[0, "Skip", true, true, "Lantern"], [1, "Skip", false, true, "Lantern"], [2, "Skip", true, true, "HearthFire"],
			[3, "Skip", true, false, "HearthFire"], [4, "Skip", true, true, "Lantern"], [5, "Close", false, true, "Lantern"], [-1, "Try the lantern", true, true, "Lantern"]], [idle, asks, done, steps]]]
	await press.call()
	await walk_in.call(zone)
	var mid: Array = seen.call()
	await press.call()
	out.append(["demo lesson: Skip, clicked with Handwave open, ends the lesson at any step: the bar lists the keys, both lamps are lit, the zone stays locked and the wire and the patch are not touched",
			mid == [1, "Skip", false, true, "Lantern"] and seen.call() == [-1, "Try the lantern", true, true, "Lantern"] and words.text == Demo.HUD_TEXT and hand.locked.get("subject") == zone
			and hand._undo.is_empty(), [mid, seen.call()]])
	hand._redo.clear()
	hand.set_open(was_open)
	return out


func _check_recipe(hand: Node, room: Node, esc: InputEventKey, walk_in: Callable) -> Array:
	## SpareZone is wired to nothing: Switch a light when I enter wires it to a lamp in one click and one undo step.
	var spare := room.find_child("SpareZone", true, false) as Area3D
	var hearth := room.find_child("HearthFire", true, false) as Light3D
	var table: Node = room.find_child("Table", true, false)
	var patch_now := func() -> String: return JSON.stringify(hand.patch.doc.scenes)
	hand.set_mode(4)
	hand._lock_node(spare)
	hand._undo.clear()
	hand.ui.refresh(0.0)
	var before: String = patch_now.call()
	var offered: Array = hand.wire_recipes().map(func(r: Dictionary) -> Array: return [r.label, r.ok])
	var pill := hand.ui._wire_rows.get("recipe:light_switch") as Button
	var shown: bool = pill != null and pill.is_visible_in_tree() and pill.text == "Switch a light when I enter"
	if pill != null:
		pill.pressed.emit()
	var asks: String = hand.pick_prompt()
	var no: Dictionary = hand.pick_preview(table)
	var refused: bool = not hand.pick_target(table) and hand.picking_target == "target" and hand.wire_recipe().get("id") == "light_switch"
	var yes: Dictionary = hand.pick_preview(hearth)
	var cancelled: bool = hand._key(esc) and hand.picking_target == "" and hand.wire_recipe().is_empty() and hand.behaviors().is_empty() and hand._undo.is_empty() and patch_now.call() == before
	if pill != null:
		pill.pressed.emit()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Pick.to_screen(hand.view, hearth.global_position)
	var took: bool = hand._button(click)
	var wired: Dictionary = hand.behaviors()
	var rows: Array = hand._state_zones().filter(func(z: Dictionary) -> bool: return z.name == "SpareZone")  # what live_state.json holds: `handwave.py wires` and handwave_inspect_wires read it
	var one: bool = took and hand._undo.size() == 1 and hand.picking_target == "" and hand.locked.get("subject") == spare and spare.get_meta(Zones.BEHAVIOR, {}) == wired
	var out: Array = [["demo recipe: an unwired zone locked in [4] Wire offers Switch a light when I enter; over the table the recipe says why not and a click there writes nothing; over HearthFire it says what a click will do; Esc cancels with no patch write",
			offered == [["Switch a light when I enter", true]] and shown and asks == "Switch a light when I enter: click a light · L places a new one here · Esc cancels"
			and no == {"ok": false, "words": "Table cannot toggle a light."} and refused and yes == {"ok": true, "words": "When you enter this zone, it toggles HearthFire."} and cancelled,
			[offered, shown, asks, no, refused, yes, cancelled]]]
	out.append(["demo recipe: a click on HearthFire writes role, action and target as one undo step, and the wire reads When the player enters -> Toggle -> Target HearthFire, compatible, in the drawer and in the live state the CLI and the MCP tool read",
			one and wired == {"role": "trigger", "event": "toggle", "target": "HearthFire"} and Zones.sentence(wired) == "When the player enters -> Toggle -> Target HearthFire"
			and hand.wire_status().status == "compatible" and hand.wire_recipes().is_empty() and rows.size() == 1 and rows[0].behaviors == wired and rows[0].target_status == "compatible", [took, wired, rows]])
	await walk_in.call(spare)
	var first: Array = [hearth.visible, room.last_action]
	await walk_in.call(spare)
	var second: Array = [hearth.visible, room.last_action]
	hand.undo()
	room.last_action = ""
	await walk_in.call(spare)
	out.append(["demo recipe: the player walking into the zone toggles HearthFire, off and then on; one Undo takes the whole recipe back (no role, no action, no target), the zone does nothing again and offers the recipe again",
			first == [false, "HearthFire turned off"] and second == [true, "HearthFire turned on"] and hand.behaviors().is_empty() and not spare.has_meta(Zones.BEHAVIOR) and patch_now.call() == before
			and room.last_action == "" and hearth.visible and hand.wire_recipes().size() == 1, [first, second, hand.behaviors(), room.last_action]])
	hand._undo.clear()
	hand._redo.clear()
	return out


func _check_wire_light(hand: Node, room: Node, walk_in: Callable) -> Array:
	## Place wired light: with SpareZone locked in [4] Wire, L puts a new light under the pointer and wires the zone
	## to toggle it, as one undo step. The keys go through Handwave's own key map, as a person's do.
	var spare := room.find_child("SpareZone", true, false) as Area3D
	var table := room.find_child("Table", true, false) as Node3D
	var patch_now := func() -> String: return JSON.stringify(hand.patch.doc.scenes)
	var press := func(code: Key, ctrl := false) -> bool:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.ctrl_pressed = ctrl
		ev.pressed = true
		return hand._key(ev)
	var frames := func(n: int) -> void:
		for i in n:
			await hand.get_tree().process_frame
	var said := func() -> String: return hand.ui._toast_label.text if hand.ui.toast_left > 0.0 else ""
	var was_open: bool = hand.open
	hand.set_open(true)
	hand.set_mode(4)
	hand._mouse = Pick.to_screen(hand.view, LIGHT_SPOT)
	var before: String = patch_now.call()
	hand._lock_node(table)
	var rings: bool = hand.light_on
	press.call(KEY_L)  # no trigger zone is locked: L is the light rings' (in StageCam) or the game's
	var plain: bool = not hand.can_wire_light() and patch_now.call() == before
	hand.light_on = rings
	hand._lock_node(spare)
	hand._undo.clear()
	hand._redo.clear()
	hand.ui.refresh(0.0)
	var pill := hand.ui._wire_rows.get("light") as Button
	var offered: bool = hand.can_wire_light() and pill != null and pill.is_visible_in_tree() and pill.text == "Place wired light at cursor [L]"
	hand.toggle_pick_target("target", hand.wire_recipes()[0])  # the recipe is armed: a node that cannot take it is still refused, in words
	var asks: String = hand.pick_prompt()
	hand.ui.toast_left = 0.0
	var refused: bool = not hand.pick_target(table) and said.call() == "Table cannot toggle a light." and hand.picking_target == "target" and patch_now.call() == before and hand._undo.is_empty()
	var took: bool = press.call(KEY_L)
	var wired: Dictionary = hand.behaviors()
	var light := room.find_child(String(wired.get("target", "-")), true, false) as OmniLight3D
	var entry: Dictionary = hand.patch.section(hand.scene.key).get("add", [{}])[-1]
	var placed: bool = took and light != null and light.global_position.distance_to(LIGHT_SPOT + Vector3.UP * 1.6) < 0.05 and is_equal_approx(light.light_energy, 1.5) and is_equal_approx(light.omni_range, 5.0)
	var id := String(entry.get("id", ""))
	var one: bool = placed and hand._undo.size() == 1 and hand.picking_target == "" and hand.locked.get("subject") == spare and hand.light_on == rings and String(light.name) == "WiredLight_" + id
	var out: Array = [["demo wire light: a trigger zone locked in [4] Wire shows the Place wired light at cursor [L] pill, and a prop does not take the key; with the light recipe armed the prompt names L, and a click on the table is still refused in words and writes nothing",
			plain and offered and asks == "Switch a light when I enter: click a light · L places a new one here · Esc cancels" and refused, [plain, offered, asks, refused]]]
	out.append(["demo wire light: L puts a new omni light 1.6 m over the floor under the pointer, with + Light's energy and range, and wires the zone to toggle it: the add (named WiredLight_<id>) and role, action and target are one undo step, the zone stays locked, the wire is compatible and the toast says so",
			one and entry.get("cat") == "light" and entry.get("name") == "WiredLight_" + id and wired == {"role": "trigger", "event": "toggle", "target": "WiredLight_" + id} and spare.get_meta(Zones.BEHAVIOR, {}) == wired
			and hand.wire_status().status == "compatible" and hand.wire_status().node == light and said.call() == "Light placed and wired: When the player enters -> Toggle -> Target WiredLight_%s · Ctrl+Z takes both back" % id,
			[took, placed, wired, entry, said.call()]])
	if light == null:
		hand.set_open(was_open)
		return out
	await walk_in.call(spare)
	var first: Array = [light.visible, room.last_action]
	await walk_in.call(spare)
	var second: Array = [light.visible, room.last_action]
	var undone: bool = press.call(KEY_Z, true)
	await frames.call(2)
	room.last_action = ""
	await walk_in.call(spare)
	var gone: bool = undone and patch_now.call() == before and hand.behaviors().is_empty() and not spare.has_meta(Zones.BEHAVIOR) and not is_instance_valid(light) and room.find_child("WiredLight_" + id, true, false) == null
	out.append(["demo wire light: the player walking into the zone toggles the new light at once, off and then on; one Ctrl+Z takes the light and the wire back together (the patch is as it was, the node is gone, the zone does nothing and stays locked)",
			first == [false, "WiredLight_%s turned off" % id] and second == [true, "WiredLight_%s turned on" % id] and gone and room.last_action == "" and hand._undo.is_empty() and hand.locked.get("subject") == spare,
			[first, second, gone, room.last_action]])
	hand.redo()
	var again: bool = hand.behaviors() == wired and room.find_child("WiredLight_" + id, true, false) is OmniLight3D
	hand.undo()
	await frames.call(2)
	hand.ui.refresh(0.0)  # the drawer is built again for a zone with no wire: the pill is a new one
	(hand.ui._wire_rows.get("light") as Button).pressed.emit()  # the pill: the pointer is on the HUD, so the light comes to the cursor as a ghost
	var carried: bool = hand.ghost.get("wire") == true and hand.picking_target == "" and patch_now.call() == before
	hand.ghost_place(LIGHT_SPOT)
	var stamped: String = hand.stamp_ghost()
	var by_pill: bool = stamped != "" and hand.ghost.is_empty() and hand._undo.size() == 1 and hand.locked.get("subject") == spare and hand.behaviors() == {"role": "trigger", "event": "toggle", "target": "WiredLight_" + stamped}
	hand.undo()
	await frames.call(2)
	out.append(["demo wire light: Redo puts the light and the wire back together; the pill puts a light on the cursor as a ghost, and its click places and wires it as one undo step too",
			again and carried and by_pill and patch_now.call() == before, [again, carried, by_pill]])
	hand._undo.clear()
	hand._redo.clear()
	hand.set_open(was_open)
	return out


func _ctrl_click(hand: Node, at: Vector3) -> void:
	## Ctrl+Click on a place of the world, as the window hands it on: Handwave opens a note on what is under it.
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.ctrl_pressed = true
	click.pressed = true
	click.position = Pick.to_screen(hand.view, at)
	click.global_position = click.position
	hand.get_viewport().push_input(click)


func _check_launch(hand: Node, room: Node) -> Array:
	## The launch vignette, end to end with no editor: FloatingCrate floats where the player walks under it, a
	## Ctrl+Click pins it, Shift+G drops it, Export playtest… packs both, and the editor's importer and its Scene Edits
	## code (editor/patch_ops.gd, on a plain UndoRedo) lower the crate in demo_main.tscn as one undo step.
	var crate := room.get_node_or_null(CRATE) as Node3D
	var player := hand.get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	var file := String(room.scene_file_path)
	if crate == null:
		return [["launch: the room's scene file holds Props/FloatingCrate", false, file]]
	var home := player.global_position
	var up := crate.global_position
	var box := Pick.bounds(crate)
	var head := Pick.bounds(player).end.y
	var frames := func(n: int) -> void:
		for i in n:
			await hand.get_tree().process_frame
	var under := Transform3D(player.global_basis, Vector3(up.x, home.y + 0.02, up.z))  # clear of the floor it stands on
	var walks: bool = not player.test_move(under, Vector3.ZERO) and not player.test_move(under.translated(Vector3.LEFT), Vector3.RIGHT * 1.6)
	var was_overlap: bool = hand.overlap_on
	if not was_overlap:
		hand.toggle_overlap()
	var floats: Array = hand.lints.filter(func(f: Dictionary) -> bool: return f.a.node == crate).map(func(f: Dictionary) -> Array: return [f.kind, snappedf(f.depth, 0.01)])
	if not was_overlap:
		hand.toggle_overlap()
	var out: Array = [["launch: FloatingCrate is a node of demo_main.tscn (the editor can open it there), 1 m over the floor with nothing under it: the player fits under it and walks through, and Layer V counts it as floating",
			crate.owner == room and crate.scene_file_path == "res://props/crate.tscn" and FileAccess.get_file_as_string(file).contains("[node name=\"FloatingCrate\" parent=\"Props\"")
			and is_equal_approx(box.position.y, 1.0) and head < box.position.y - 0.2 and walks and floats == [["floating", 1.0]], [box, head, walks, floats]]]

	# the tester: under the crate, Ctrl+Click on it, the note, Enter
	var was_open: bool = hand.open
	var pins_before: int = hand.pins.pins.size()
	hand.set_open(false)
	player.global_position = under.origin
	await frames.call(3)
	_ctrl_click(hand, box.get_center())
	var label := String(hand._pin_draft.get("label", ""))
	hand.commit_pin(LAUNCH_NOTE)
	await frames.call(4)  # the pin's picture, where a renderer draws one
	var pin: Dictionary = hand.pins.pins[-1] if hand.pins.pins.size() == pins_before + 1 else {}
	var id := int(pin.get("id", -1))
	var hit: Dictionary = pin.get("hit", {})
	var key := String((hit.get("src") if hit.get("src") is Dictionary else {}).get("key", ""))
	out.append(["launch: with the HUD closed and the player under the crate, a Ctrl+Click on it and the note pin the crate: the pin holds the note, the crate's key and run-time path, where the player stood and the scene file the editor opens",
			label == "crate" and pin.get("note") == LAUNCH_NOTE and key == "prop:crate@-1.40,1.00,-0.80" and String(hit.get("path", "")).contains("/Props/FloatingCrate")
			and (pin.get("scene", {}) as Dictionary).get("key") == "demo_room" and (pin.get("scene", {}) as Dictionary).get("file") == file and not hand.open, [label, key, hit.get("path"), pin.get("scene")]])
	player.global_position = home
	await frames.call(3)

	# the fix in the running game: lock, G
	hand.set_open(true)
	hand.set_tools(true, false)
	hand._lock_node(crate)
	hand._undo.clear()
	hand.snap_to_ground(true)
	var entry: Dictionary = (hand.patch.section(hand.scene.key).get("set", {}) as Dictionary).get(key, {})
	out.append(["launch: locked, Shift+G drops FloatingCrate onto the ground as one undo step: the crate stands on y 0 where it hung, and the patch holds its new place under its key",
			crate.global_position.is_equal_approx(Vector3(up.x, 0.0, up.z)) and entry.get("pos") is Array and Vector3(entry.pos[0], entry.pos[1], entry.pos[2]).is_equal_approx(Vector3(up.x, 0.0, up.z)) and hand._undo.size() == 1, [crate.global_position, entry]])

	# Export playtest…, then the developer's side: the importer and the Scene Edits code, on the scene file
	var dir := String(hand.pins.dir)
	var sent := dir.path_join("export_hw7")
	var fresh := dir.path_join("import_hw7")
	for folder: String in [sent, fresh, fresh.path_join("pins"), fresh.path_join("history")]:
		for stale: String in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
			DirAccess.remove_absolute(folder.path_join(stale))
	var zip_path: String = hand.export_playtest(sent)
	var ops := load("res://addons/handwave_gd/editor/patch_ops.gd") as GDScript
	var got: Dictionary = ops.call("import_bundle", zip_path, fresh) if zip_path != "" else {}
	var theirs: Array = Pins.new(fresh).pins
	var note: Array = theirs.filter(func(p: Dictionary) -> bool: return p.get("note") == LAUNCH_NOTE)
	var section: Dictionary = (ops.call("read_patch", fresh) as Dictionary).get("scenes", {}).get("demo_room", {})
	var copy := (load(file) as PackedScene).instantiate() as Node3D  # the scene as the editor holds it: its file's nodes, and no script run
	copy.set_script(null)
	hand.get_tree().root.add_child(copy)
	var theirs_crate := copy.get_node(CRATE) as Node3D
	var rows: Array = (ops.call("rows", copy, "demo_room", {"set": {key: section.get("set", {}).get(key, {})}}, ops.call("pin_paths", "demo_room", theirs)) as Array)
	var row: Dictionary = rows[0] if rows.size() == 1 else {}
	var ur := UndoRedo.new()
	var done: Dictionary = ops.call("apply", ur, copy, rows) if row.get("why") == "" else {}
	var lowered := theirs_crate.global_position
	ur.undo()
	var back := theirs_crate.global_position
	ur.free()
	copy.free()
	out.append(["launch: Export playtest… packs the pin and the scene edit into one .zip; the editor's importer takes it into a folder that has none, finds demo_main.tscn by the pin, and its Scene Edits code reads the edit as a move of Props/FloatingCrate "
			+ "and lowers it onto the floor there as one undo step, which undo takes back",
			zip_path.get_file().begins_with("handwave-playtest-") and got.get("ok") == true and int(got.get("pins", 0)) >= 1 and int(got.get("edits", 0)) >= 1 and note.size() == 1
			and ops.call("scene_file", "demo_room", theirs) == file and row.get("target") == theirs_crate and row.get("why") == "" and (done.get("applied", []) as Array).size() == 1
			and lowered.is_equal_approx(Vector3(up.x, 0.0, up.z)) and back.is_equal_approx(up), [zip_path, got, row.get("why"), row.get("lines"), lowered, back]])

	hand.undo()  # the room as it was: the crate hangs, the pin is gone
	hand.pins.remove(id)
	hand._undo.clear()
	hand._redo.clear()
	hand.ui.toast_left = 0.0
	hand.set_open(was_open)
	out.append(["launch: Ctrl+Z puts the crate back in the air, and the room is as it was for the next player", crate.global_position.is_equal_approx(up) and hand.pins.pins.size() == pins_before, crate.global_position])
	return out


func _launch(hand: Node, demo: String) -> Dictionary:
	## --handwave-demo=launch: the tester stands under FloatingCrate, Ctrl+Clicks it and writes the note (the
	## picture: the note as typed, before Enter); the HUD is closed. launch-export: then F2, Review pins and Export playtest… (the .zip goes where $HANDWAVE_EXPORT says).
	## launch-fix: the developer's game: the crate locked in Tools, and Shift+G drops it onto the ground.
	var room: Node = hand.get_tree().current_scene
	var crate := room.get_node(CRATE) as Node3D
	var player := hand.get_tree().get_first_node_in_group(&"player") as Node3D
	var frames := func(n: int) -> void:
		for i in n:
			await hand.get_tree().process_frame
	var shoot := func() -> void:  # the picture, when one was asked for
		await frames.call(12)
		if hand._shot != "":
			await RenderingServer.frame_post_draw
			print("HANDWAVE_SHOT mode=%s path=%s err=%d" % [demo, hand._shot, hand.get_tree().root.get_texture().get_image().save_png(hand._shot)])
	var said := ""
	room.set(&"_time", 7.4)  # the Sentinel at the west end of its patrol: clear of the crate in the picture
	hand._refresh_view()
	if demo == "launch-fix":
		hand.set_open(true)
		hand.set_tools(true, false)
		hand._lock_node(crate)
		hand.snap_to_ground(true)
		hand.patch.save()
		said = "y=%.2f edits=%d" % [crate.global_position.y, (hand.patch.section(hand.scene.key).get("set", {}) as Dictionary).size()]
		await shoot.call()
	else:
		hand.set_open(false)
		player.global_position = Vector3(crate.global_position.x, player.global_position.y, crate.global_position.z)
		await frames.call(4)
		_ctrl_click(hand, Pick.bounds(crate).get_center() + Vector3(0.36, 0.25, 0.0))  # its east edge: the note opens beside the crate, not over the gap
		hand.ui._note.text = LAUNCH_NOTE  # typed
		hand.ui._note.caret_column = LAUNCH_NOTE.length()
		if demo == "launch":
			await shoot.call()
		hand.commit_pin(hand.ui._note.text)  # Enter
		await frames.call(6)  # the pin's picture is taken with the overlay hidden
		said = "pin=%d note=%s" % [int(hand.pins.pins[-1].id) if not hand.pins.pins.is_empty() else -1, LAUNCH_NOTE]
		if demo == "launch-export":
			hand.set_open(true)
			hand.set_tools(false, false)
			hand.ui.drawer_open = true
			said += " zip=%s" % hand.export_playtest()
			await shoot.call()
	print("HANDWAVE_LAUNCH %s %s" % [demo, said])
	return {"quit": 0}


func run_demo(hand: Node, demo: String) -> Dictionary:
	## --handwave-demo=wire-toolbelt | wire-metadata | wire-retarget: one picture each of the room's wire in [4] Wire.
	## wire-recipe | wire-recipe-refused | wire-recipe-applied: SpareZone's recipe over a lamp, over the table, and
	## after the click. wire-light | wire-light-placed: SpareZone's Place wired light pill, and the light L placed.
	## lesson | lesson-wire: Try the lantern at its first step and at its second.
	## launch | launch-export | launch-fix: the 20-second loop on FloatingCrate (_launch).
	if demo in LAUNCH_DEMOS:
		return await _launch(hand, demo)
	if not (demo in WIRE_DEMOS):
		return {}
	var room: Node = hand.get_tree().current_scene
	hand.set_open(true)
	hand._refresh_view()
	hand.set_mode(4)
	var zone := room.find_child("LanternZone", true, false) as Node3D
	if demo == "wire-metadata":  # a wire to a thing that cannot open, and one to a node that is not there
		hand.place_at(hand.Ui.hand_merge(hand.zone_entry("sphere"), {"radius": 0.6, "behaviors": {"role": "trigger", "event": "turn_off", "target": "cellar_lamp"}}), Vector3(1.2, 0.6, -2.8))
		hand._lock_node(zone)
		hand.set_behavior("event", "open")
		hand.set_behavior("target", "Table")
	hand._lock_node(zone)
	var over: Node3D = null  # the node the pointer is put on, with the eyedropper armed
	if demo in ["wire-retarget", "lesson-wire"]:
		over = room.find_child("HearthFire", true, false)
		hand.toggle_pick_target()
	if demo.begins_with("wire-recipe"):
		hand._lock_node(room.find_child("SpareZone", true, false))
		hand.ui.refresh(0.0)
		over = room.find_child("Table" if demo == "wire-recipe-refused" else "HearthFire", true, false)
		hand.toggle_pick_target("target", hand.wire_recipes()[0])
		if demo == "wire-recipe-applied":  # the click: the wire is in the patch, for `handwave.py wires` to read
			hand.pick_target(over)
			over = null
	if demo.begins_with("wire-light"):  # SpareZone locked, the pointer on a bare place of the floor; -placed: after L
		hand._lock_node(room.find_child("SpareZone", true, false))
		hand._mouse = Pick.to_screen(hand.view, LIGHT_SPOT)
		if demo == "wire-light-placed":
			hand.wire_light_here()
		hand.ui.toast_left = 60.0
		return {}
	if demo.begins_with("lesson"):
		room.lesson_start()
		if demo == "lesson":  # the first step, as the room is met: Handwave closed
			hand.set_open(false)
			for i in 12:
				await hand.get_tree().process_frame
			await RenderingServer.frame_post_draw
			if hand._shot != "":
				print("HANDWAVE_SHOT mode=lesson path=%s err=%d" % [hand._shot, hand.get_tree().root.get_texture().get_image().save_png(hand._shot)])
			return {"quit": 0}
		(room.find_child("Lantern", true, false) as Light3D).visible = false  # the second step: Lantern went dark, the wire is being moved
		room._lesson_go(1)
		for i in 3:
			await hand.get_tree().process_frame
		hand.ui._host_ms = 0  # the bar is another size now: Handwave lays its panels out round it at once
	if over != null:
		hand._mouse = Pick.to_screen(hand.view, Zones.anchor(over))
		hand.hover = hand._target({"node": over, "kind": "light" if over is Light3D else "mesh", "t": 0.0, "pos": Zones.anchor(over), "normal": Vector3.UP}, 0, 1, false, true)
		hand._hover_stale = false
		hand._hover_mouse = hand._mouse
	hand.ui.toast_left = 0.0 if over == null else 60.0
	return {}

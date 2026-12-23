extends RefCounted
## Handwave's --handwave-repro=<id> (v3): a ticket's repro.json (handwave_ticket.gd) read back into a running
## scene. `godot --path . <scene> -- --handwave-repro=ticket-007` opens the overlay, goes to the ticket's scene when
## another is up, puts the camera where it was, locks the ticket's target (by its key, else by its node path) and
## says "Repro loaded: ticket-007 · <key>". <id> is a folder of <out dir>/tickets/, or the path of a .json file.
## A game with state of its own (a room, a fight, a camera rig that would move the camera back) restores it in an
## optional HandwaveAdapter.restore_repro (called only when the adapter has it).
## view_pin(hand, pin) is the same road for a pin: the overlay calls it when view_pin.json names one (the editor
## panel's ▶ In Game, `handwave.py view-pin`). Both hold the StageCam on the pose: the game is paused there.
## What it cannot put back: the scrubber's ring. A ticket taken on a frozen frame says how far back it was.

const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")
const Src := preload("res://addons/handwave_gd/handwave_src.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")

const FLAGS := ["--handwave-repro=", "--stagehand-repro="]
const FILE := "repro.json"
const SETTLE := 20  # frames the scene is given to build itself before the pose goes on
const SCENE_WAIT := 180  # frames a scene change is given


static func id_from_args(args: PackedStringArray) -> String:
	## The <id> of --handwave-repro=<id> (or --stagehand-repro=<id>), or "".
	for arg: String in args:
		for flag: String in FLAGS:
			if arg.begins_with(flag):
				return arg.trim_prefix(flag)
	return ""


static func resolve(out_dir: String, id: String) -> String:
	## The repro.json an <id> names: the file itself when the id is a .json that is there, else the ticket's own.
	if id.ends_with(".json") and FileAccess.file_exists(id):
		return id
	return out_dir.path_join(Pins.TICKETS).path_join(id).path_join(FILE)


static func load_doc(path: String) -> Dictionary:
	## The file's document, or {} when it is missing or is not a ticket's JSON.
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		return {}
	return json.data


## @handwave:action repro — --handwave-repro=<id>: run(hand, id) restores a ticket's scene, camera and target lock
static func run(hand: Node, id: String) -> Dictionary:
	## Restores the ticket into the overlay `hand`: {ok, id, key, locked, camera, scene (true: it changed scene), why}.
	## A coroutine: it waits for the scene to settle, and for a scene change.
	var tree := hand.get_tree()
	var path := resolve(hand.pins.dir, id)
	var doc := load_doc(path)
	hand.open = true
	if doc.is_empty():
		hand.ui.toast("Repro not found: %s" % id, true)
		return {"ok": false, "id": id, "key": "", "locked": false, "camera": false, "scene": false, "why": "no ticket at %s" % path}
	var name := String(doc.get("id", id.get_file().get_basename()))
	for i in SETTLE:
		await tree.process_frame
	var got: Dictionary = await _restore(hand, doc, doc.get("adapter_repro", {}))
	got["id"] = name
	if bool(got.ok):
		var target: Dictionary = doc.get("target", {}) if doc.get("target") is Dictionary else {}
		var wanted := String(got.key) != "" or String(target.get("path", "")) != ""
		hand.ui.toast("Repro loaded: %s · %s%s" % [name, got.key if String(got.key) != "" else "view", "" if bool(got.locked) or not wanted else " (target not in this scene)"],
				wanted and not bool(got.locked))
	return got


## @handwave:action view-pin-go — view_pin.json, read by the running game: view_pin(hand, pin) goes to a pin's scene, puts the game where it was (HandwaveAdapter.restore_repro, when the adapter has it), holds the StageCam on the pin's camera, locks the pin's target and pulses it
static func view_pin(hand: Node, pin: Dictionary) -> Dictionary:
	## {ok, id, key, locked, camera, scene, why}, as run(). A coroutine. The pin is a repro document with no ticket:
	## its scene, its camera ({position, basis, fov}) and its target (hit.src.key, else hit.path).
	var hit: Dictionary = pin.get("hit", {}) if pin.get("hit") is Dictionary else {}
	var src: Dictionary = hit.get("src", {}) if hit.get("src") is Dictionary else {}
	var id := int(pin.get("id", 0))
	var doc := {"id": "pin-%d" % id, "scene": pin.get("scene", {}), "camera": pin.get("camera", {}),
			"target": {"key": String(src.get("key", "")), "path": String(hit.path) if hit.get("path") is String else ""}}
	hand.open = true
	if hand.stage:
		hand._stage_exit()  # the game gets its camera and its clock back while it builds the pin's place
	var got: Dictionary = await _restore(hand, doc, {})
	got["id"] = doc.id
	if not bool(got.ok):
		return got
	hand._pin_focus = id
	if hand.view.get("cam") != null and hit.get("position") is Array:
		hand.pulse_at(Pins.position_of(pin))
	var note := String(pin.get("note", "")).strip_edges()
	hand.ui.toast("Pin #%d · %s" % [id, note if note != "" else (String(got.key) if String(got.key) != "" else "view")])
	return got


## @handwave:action view-bookmark-go — jumps StageCam to a saved camera bookmark (switching scenes via _restore when needed) without locking or altering any node
static func view_bookmark(hand: Node, bm: Dictionary) -> Dictionary:
	var bid := String(bm.get("id", ""))
	var label := String(bm.get("name", bid))
	var doc := {
		"id": "bm-%s" % bid,
		"scene": bm.get("scene", {}),
		"camera": bm.get("camera", {}),
		"target": {},
	}
	var cur_key := String((hand.scene as Dictionary).get("key", ""))
	var bm_scene: Dictionary = bm.get("scene", {}) if bm.get("scene") is Dictionary else {}
	var same_scene := String(bm_scene.get("key", "")) == "" or String(bm_scene.get("key", "")) == cur_key
	hand.open = true
	if hand.stage and not same_scene:
		hand._stage_exit()
	var got: Dictionary
	if same_scene:
		if hand.view.get("cam") != null and not hand.stage:
			hand._stage_enter()
		var posed := pose_camera(hand.view, doc.camera)
		got = {"ok": posed, "id": doc.id, "key": "", "locked": false, "camera": posed, "scene": false, "why": "" if posed else "no 3D camera in view"}
	else:
		got = await _restore(hand, doc, {})
		got["id"] = doc.id
	if bool(got.ok) and hand.ui != null:
		hand.ui.toast("View: %s · Alt+1-9 switches · Space exits StageCam" % label)
	return got


static func _restore(hand: Node, doc: Dictionary, extra: Variant) -> Dictionary:
	## What run() and view_pin() share: the document's scene, the game's own state, then the StageCam on the
	## document's camera and the target locked. The StageCam is held before the pose goes on: the tree is paused and
	## the camera is ours, so no rig of the game's moves it back on the next frame.
	var gone := {"ok": false, "key": "", "locked": false, "camera": false, "scene": false, "why": "the overlay went with the scene"}
	var switched: bool = await _to_scene(hand, doc)
	gone.scene = switched
	if not is_instance_valid(hand) or not hand.is_inside_tree():
		return gone
	hand._refresh_view()
	var adapter: Adapter = hand.adapter
	if adapter != null and adapter.has_method(&"restore_repro"):  # the game's own state first: its room, its rig
		hand.locked = {}  # the game may build its world again: what is locked or hovered may not outlive it
		hand.hover = {}
		var args := [hand.view, extra, doc]
		await adapter.callv(&"restore_repro", args.slice(0, mini(adapter.get_method_argument_count(&"restore_repro"), args.size())))
		if not is_instance_valid(hand) or not hand.is_inside_tree():
			return gone
		hand._refresh_view()
	if hand.view.get("cam") != null and not hand.stage:
		hand._stage_enter()
	var posed := pose_camera(hand.view, doc.get("camera", {}))
	var target: Dictionary = doc.get("target", {}) if doc.get("target") is Dictionary else {}
	var node := find_target(hand, target)
	if node != null:
		hand._lock_node(node)
	return {"ok": true, "key": String(target.get("key", "")), "locked": node != null, "camera": posed, "scene": switched, "why": ""}


static func _to_scene(hand: Node, doc: Dictionary) -> bool:
	## Goes to the ticket's scene when another one is up. Only an overlay that outlives the change (an autoload under
	## the root) does it, and only for a scene file that is there. True when it changed scene.
	var tree := hand.get_tree()
	var scene: Dictionary = doc.get("scene", {}) if doc.get("scene") is Dictionary else {}
	var file := String(scene.get("file", ""))
	var now := tree.current_scene
	if file == "" or (now != null and now.scene_file_path == file) or hand.get_parent() != tree.root or not ResourceLoader.exists(file, "PackedScene"):
		return false
	if hand.scrub.frozen:
		hand.toggle_scrub()
	hand.locked = {}
	hand.hover = {}
	hand.scene = {}
	hand.view = {}
	hand._dirty = true
	if tree.change_scene_to_file(file) != OK:
		return false
	for i in SCENE_WAIT:
		await tree.process_frame
		if tree.current_scene != null and tree.current_scene.scene_file_path == file:
			break
	for i in SETTLE:
		await tree.process_frame
	return tree.current_scene != null and tree.current_scene.scene_file_path == file


static func pose_camera(view: Dictionary, camera: Variant) -> bool:
	## The view's camera where the document's was. A ticket gives pos, rot_deg and fov; a pin gives position, basis
	## (its three axes, as handwave_pins.gd writes them: x, y, z) and fov. The fov goes on a perspective camera
	## only. False with no camera or no pose to give it.
	var cam := view.get("cam") as Camera3D
	if cam == null or not (camera is Dictionary):
		return false
	var pos: Variant = _v3(camera.get("pos", camera.get("position")))
	var rot: Variant = _v3(camera.get("rot_deg"))
	var axes: Variant = camera.get("basis")
	var basis: Variant = null
	if rot == null and axes is Array and (axes as Array).size() == 3 and _v3(axes[0]) != null and _v3(axes[1]) != null and _v3(axes[2]) != null:
		var b := Basis(_v3(axes[0]), _v3(axes[1]), _v3(axes[2]))
		if not is_zero_approx(b.determinant()):
			basis = b.orthonormalized()  # the file keeps three decimals: the axes are made square again
	if pos == null and rot == null and basis == null:
		return false
	if pos != null:
		cam.global_position = pos
	if rot != null:
		cam.global_rotation_degrees = rot
	elif basis != null:
		cam.global_basis = basis
	if String(camera.get("projection", "")) == "orthogonal":
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		if camera.get("size") is float or camera.get("size") is int:
			cam.size = maxf(float(camera.size), 0.1)
	elif String(camera.get("projection", "")) == "perspective":
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	if (camera.get("fov") is float or camera.get("fov") is int) and cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
		cam.fov = clampf(float(camera.fov), 1.0, 179.0)
	return true


## @handwave:action reload-pose — captures player position/rotation, camera pose, StageCam state and locked target before Shift+F5 reloads the scene, then restores them once the new scene settles
static func capture_reload_pose(hand: Node) -> Dictionary:
	var view: Dictionary = hand.view
	var adapter: Adapter = hand.adapter
	var out := {
		"scene": (hand.scene as Dictionary).duplicate(true),
		"stage": bool(hand.stage),
		"has_player": false,
		"player_2d": false,
		"player_pos": Vector3.ZERO,
		"player_rot": Vector3.ZERO,
		"player_rot_2d": 0.0,
		"camera": {},
		"target": {},
		"adapter_repro": {},
	}
	if adapter != null:
		var who := adapter.find_player(view)
		if who is Node3D:
			out["has_player"] = true
			out["player_pos"] = (who as Node3D).global_position
			out["player_rot"] = (who as Node3D).global_rotation_degrees
		elif who is Node2D:
			out["has_player"] = true
			out["player_2d"] = true
			var p2 := (who as Node2D).global_position
			out["player_pos"] = Vector3(p2.x, p2.y, 0.0)
			out["player_rot_2d"] = (who as Node2D).global_rotation
		else:
			var pp: Variant = adapter.player_position(view)
			if pp is Vector3:
				out["has_player"] = true
				out["player_pos"] = pp
		if adapter.has_method(&"capture_repro"):
			var extra: Variant = adapter.call(&"capture_repro", view)
			if extra is Dictionary:
				out["adapter_repro"] = (extra as Dictionary).duplicate(true)
	var cam := view.get("cam") as Camera3D
	if is_instance_valid(cam):
		out["camera"] = {
			"pos": Pins.v3(cam.global_position),
			"rot_deg": Pins.v3(cam.global_rotation_degrees),
			"fov": snappedf(cam.fov, 0.01),
		}
	if not (hand.locked as Dictionary).is_empty():
		var sub: Variant = (hand.locked as Dictionary).get("subject")
		out["target"] = {
			"key": String((hand.locked as Dictionary).get("key", "")),
			"path": String((sub as Node).get_path()) if is_instance_valid(sub) and sub is Node else "",
		}
	return out


static func restore_reload_pose(hand: Node, saved: Dictionary, old_scene_id := 0) -> Dictionary:
	## Waits for the reloaded scene to settle, then puts the player, camera (or StageCam), and lock back.
	var tree := hand.get_tree()
	for i in SCENE_WAIT:
		await tree.process_frame
		var cur := tree.current_scene
		if cur != null and (old_scene_id == 0 or cur.get_instance_id() != old_scene_id):
			break
	for i in SETTLE:
		await tree.process_frame
	if not is_instance_valid(hand) or not hand.is_inside_tree():
		return {"ok": false, "player": false, "camera": false, "locked": false}
	hand._refresh_view()
	hand._apply_patch()
	var adapter: Adapter = hand.adapter
	var moved_player := false
	if adapter != null:
		adapter._player = null
		adapter._player_ms = -Adapter.PLAYER_RETRY_MS
		if adapter.has_method(&"restore_repro"):
			var doc := {
				"id": "reload",
				"scene": saved.get("scene", {}),
				"camera": saved.get("camera", {}),
				"target": saved.get("target", {}),
				"player": {"pos": Pins.v3(saved.player_pos)} if bool(saved.get("has_player", false)) else {},
			}
			var args := [hand.view, saved.get("adapter_repro", {}), doc]
			await adapter.callv(&"restore_repro", args.slice(0, mini(adapter.get_method_argument_count(&"restore_repro"), args.size())))
			if not is_instance_valid(hand) or not hand.is_inside_tree():
				return {"ok": false, "player": false, "camera": false, "locked": false}
			hand._refresh_view()
			adapter._player = null
			adapter._player_ms = -Adapter.PLAYER_RETRY_MS
		if bool(saved.get("has_player", false)):
			var who := adapter.find_player(hand.view)
			if who is Node3D and not bool(saved.get("player_2d", false)):
				(who as Node3D).global_position = saved.player_pos
				(who as Node3D).global_rotation_degrees = saved.player_rot
				moved_player = true
			elif who is Node2D and bool(saved.get("player_2d", false)):
				var p3: Vector3 = saved.player_pos
				(who as Node2D).global_position = Vector2(p3.x, p3.y)
				(who as Node2D).global_rotation = float(saved.get("player_rot_2d", 0.0))
				moved_player = true
	var posed := false
	var cam_data: Dictionary = saved.get("camera", {}) if saved.get("camera") is Dictionary else {}
	if bool(saved.get("stage", false)) and hand.view.get("cam") != null:
		if not hand.stage:
			hand._stage_enter()
		posed = pose_camera(hand.view, cam_data)
	elif not moved_player and not cam_data.is_empty():
		posed = pose_camera(hand.view, cam_data)
	var locked_ok := false
	var tgt: Dictionary = saved.get("target", {}) if saved.get("target") is Dictionary else {}
	if String(tgt.get("key", "")) != "" or String(tgt.get("path", "")) != "":
		var node := find_target(hand, tgt)
		if node != null:
			hand._lock_node(node)
			locked_ok = true
	hand.draw_rev += 1
	return {"ok": true, "player": moved_player, "camera": posed, "locked": locked_ok}


static func find_target(hand: Node, target: Dictionary) -> Node3D:
	## The ticket's target in the scene as it is now: by its key (a patch's add, the builders' index, a swap's
	## stand-in), else by its node path. A batch element's key (…#7) finds its batch. null: it is not here.
	var view: Dictionary = hand.view
	if view.get("cam") == null:
		return null
	var key := String(target.get("key", "")).get_slice("#", 0)
	if key.begins_with("add:"):
		var made: Variant = (hand.patch._made.get(String((hand.scene as Dictionary).get("key", "")), {}) as Dictionary).get(key.trim_prefix("add:"))
		if is_instance_valid(made) and made is Node3D:
			return made
	elif key != "":
		var index := Src.index(view, hand.nodes)
		if index.get(key) is Node3D:
			return index[key]
		for n in hand.nodes:
			if is_instance_valid(n):
				var s := Src.subject(n, view)
				if s != null and String(s.get_meta(&"swap_of", "")) == key:
					return s
	var path := String(target.get("path", ""))
	var at := hand.get_node_or_null(NodePath(path)) as Node3D if path != "" else null
	return Src.subject(at, view) if at != null else null


static func _v3(v: Variant) -> Variant:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return null

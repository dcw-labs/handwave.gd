extends RefCounted
## One destination the player chose. Hold a moving target weakly, and keep a pin at the spot where it was made.
## The HUD projects the point without a world node, a camera change, a pause or a new input action.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")

var label := ""
var pin_id := 0
var todo_id := ""
var target := ""
var at := Vector3.ZERO
var metres := 0.0
var _node: WeakRef
var _piece := -1
var _scene: String
var _room: Variant
var _pins_rev := -1
var _todo_rev := -1
var _pin_source: Dictionary
var _todo_source: Dictionary
var _next_distance := 0


static func pin_target(pin: Dictionary) -> String:
	var hit: Dictionary = pin.hit if pin.get("hit") is Dictionary else {}
	if hit.get("src") is Dictionary and hit.src.get("key"):
		return String(hit.src.key)
	return String(hit.path) if hit.get("path") else ""


static func pin_point(pin: Dictionary) -> Variant:
	## A moment belongs to the player's spot, even if its camera was far above the floor.
	if pin.get("kind") == "moment" and pin.get("player") is Dictionary:
		var p: Variant = pin.player.get("position")
		if p is Array and p.size() == 3:
			return Vector3(p[0], p[1], p[2])
	return Pins.anchor(pin)


static func can_guide(pin: Dictionary) -> bool:
	return not Pins.is_done(pin) and (pin_point(pin) is Vector3 or pin_target(pin) != "")


func start(hand: Node, ref: Dictionary) -> bool:
	_scene = String(hand.scene.get("key", ""))
	_room = hand.scene.get("room")
	if hand.view.get("cam") == null or ref.get("scene", "") not in ["", _scene]:
		return false
	todo_id = String(ref.get("checklist", ""))
	if todo_id != "":
		ref = hand.checklist.find(todo_id)
		if ref.is_empty() or ref.get("scene", "") not in ["", _scene] or ref.get("status", "pending") != "pending":
			return false
		_todo_source = ref.duplicate(true)
		_todo_rev = hand.checklist.changes
	pin_id = int(ref.pin) if ref.get("pin") else 0
	target = String(ref.get("target", ""))
	if pin_id > 0:
		var pin: Dictionary = hand.pins.find(pin_id)
		if pin.is_empty() or not can_guide(pin) or pin not in hand.pins.here(hand.scene):
			return false
		_pin_source = pin.duplicate(true)
		_pins_rev = hand.pins.changes
		label = ("QA " if Pins.is_agent(pin) else "") + "#%d" % pin_id
		var point: Variant = pin_point(pin)
		if point is Vector3:
			at = point
			target = ""
			return update(hand)
		target = pin_target(pin)
	var host := hand.view.get("host") as Node
	var node: Node
	if "@" in target or target.begins_with("add:"):
		node = hand.resolve_target(target)
		if "#" in target:
			var suffix := target.get_slice("#", 1)
			if not node is MultiMeshInstance3D or not suffix.is_valid_int() or int(suffix) < 0:
				return false
			_piece = int(suffix)
	elif "/" in target and host != null:
		node = host.get_node_or_null(NodePath(target))
		if node != null and not host.is_ancestor_of(node):
			return false
	elif target != "":
		node = hand.resolve_target(target)
	if not node is Node3D or Pick.is_own(node):
		return false
	_node = weakref(node)
	if label == "":
		label = String(node.name).left(18)
	return update(hand)


func update(hand: Node) -> bool:
	## A removed or completed reference, a different room or a freed target ends the walk.
	var cam := hand.view.get("cam") as Camera3D
	if cam == null or hand.scene.get("key") != _scene or hand.scene.get("room") != _room:
		return false
	if pin_id > 0 and _pins_rev != hand.pins.changes:
		var pin: Dictionary = hand.pins.find(pin_id)
		if pin.is_empty() or Pins.is_done(pin) or pin.get("scene") != _pin_source.scene \
				or pin.get("hit") != _pin_source.get("hit") or pin_point(pin) != pin_point(_pin_source):
			return false
		_pins_rev = hand.pins.changes
	if todo_id != "" and _todo_rev != hand.checklist.changes:
		if hand.checklist.find(todo_id) != _todo_source:
			return false
		_todo_rev = hand.checklist.changes
	if _node != null:
		var n := _node.get_ref() as Node3D
		if n == null or not n.is_inside_tree() or n.is_queued_for_deletion():
			return false
		at = n.global_position
		if _piece >= 0:
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm == null or _piece >= mm.instance_count or (mm.visible_instance_count >= 0 and _piece >= mm.visible_instance_count):
				return false
			at = n.to_global(mm.get_instance_transform(_piece).origin)
	if not at.is_finite():
		return false
	var now := Time.get_ticks_msec()
	if now >= _next_distance:
		_next_distance = now + 100
		var origin: Variant = hand.adapter.player_position(hand.view)
		metres = snappedf(at.distance_to(origin if origin is Vector3 and origin.is_finite() else cam.global_position), 0.1)
	return true


func record() -> Dictionary:
	var out := {"label": label, "pos": Pins.v3(at), "distance_m": metres}
	if pin_id > 0:
		out.pin = pin_id
	if todo_id != "":
		out.checklist = todo_id
	if target != "":
		out.target = target
	return out


## @handwave:sensor beacon-projection — window point and outward arrow for a world destination, including behind the camera and inside an embedded viewport
func project(view: Dictionary, window: Vector2, margin: Vector2) -> Dictionary:
	var cam := view.cam as Camera3D
	var box := view.get("box") as Control
	var rect := Rect2(Vector2.ZERO, window)
	if box != null:
		rect = rect.intersection(box.get_global_rect())
	var half := rect.size * 0.5 - margin
	if half.x <= 0.0 or half.y <= 0.0:
		return {}
	var center := rect.get_center()
	var delta: Vector2
	if not cam.is_position_behind(at):
		delta = Pick.to_screen(view, at) - center
		if absf(delta.x) <= half.x and absf(delta.y) <= half.y:
			return {"point": center + delta, "arrow": Vector2.ZERO}
	else:
		# Unprojecting a point behind the lens flips left and right. Use the camera's own axes.
		var local := cam.get_camera_transform().affine_inverse() * at
		delta = Vector2(local.x, -local.y)
	if not delta.is_finite() or delta.is_zero_approx():
		delta = Vector2.DOWN
	var scale := maxf(absf(delta.x) / half.x, absf(delta.y) / half.y)
	return {"point": center + delta / scale, "arrow": delta.normalized()}

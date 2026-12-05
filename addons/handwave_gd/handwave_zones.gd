extends RefCounted
## Handwave's wiring layer (v0.4), [4] Wire: the things a game's behaviour hangs on, which no mesh shows. gather()
## finds the trigger volumes (Area3D, Area2D), the points (Marker3D, Marker2D) and every node that carries behaviour
## metadata or a waypoint path; hit() meets a mouse ray with them, since the picker tests visual nodes only; make()
## builds a zone a patch adds. A zone is game-agnostic: an Area3D with one box or sphere shape, or a Marker3D.
## What a zone or any node means to the game is its "behaviors" (meta handwave_behavior): role, id, event (the
## action: the drawer's label is Action, the key in the patch is `event`), target, once, note, params, and whatever
## fields HandwaveAdapter.behavior_schema() declares.
## v0.5: a behaviour reads as one sentence (sentence(): When -> Action -> Target), its target is looked up among the
## zones (resolve_target), a schema field shows for the roles it names (shows()), and a box or a sphere a patch
## added has size handles in the world (handles()).

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const T := preload("res://addons/handwave_gd/handwave_theme.gd")

const BEHAVIOR := &"handwave_behavior"  # a node's behaviour fields (a Dictionary), as promote writes them into a .tscn
const WAYPOINTS := &"handwave_waypoints"  # a node's path: an Array of Vector3 (world)
const ZONE := &"handwave_zone"  # on a zone a patch made: "box", "sphere" or "point"
const SHAPES := ["box", "sphere", "point"]
const ROLES := ["none", "trigger", "interact", "door", "spawn", "camera", "patrol", "loot", "custom"]
const MOST := 600  # zones and carriers gathered at once
const WALK := 6000  # nodes the walk looks at
const POINT_R := 0.25  # a point's clickable radius, m
const SIZE := Vector3(2.0, 2.0, 2.0)  # a new box
const RADIUS := 1.0  # a new sphere
const ZONE_SNAP := 0.25  # a size handle's step, m
const ZONE_MIN := 0.25  # the least extent and radius a handle gives
## The fields every node's behaviour has when no adapter and no manifest says otherwise. "roles": the roles a field
## shows for (none: every role); "suggestions": values offered as pills; "detail": it sits under the Details toggle;
## type "target" is a string with the Pick button beside it.
const DEFAULT_SCHEMA := [
	{"key": "role", "label": "Role", "type": "enum", "options": ROLES, "default": "none"},
	{"key": "id", "label": "Id", "type": "string", "default": "", "detail": true},
	{"key": "event", "label": "Action", "type": "string", "default": "", "roles": ["trigger", "interact", "door", "loot", "custom"],
			"hint": "what happens: turn_off, open ...", "suggestions": ["turn_off", "turn_on", "toggle", "open", "close", "talk"]},
	{"key": "target", "label": "Target", "type": "target", "default": "", "roles": ["trigger", "interact", "door", "camera", "custom"]},
	{"key": "once", "label": "Once", "type": "bool", "default": false, "detail": true},
	{"key": "note", "label": "Note", "type": "string", "default": "", "detail": true},
]
## @handwave:ui-slot role-recipes — the Behavior drawer's one-click pills for a node with no role yet: [label, role]; a project's own recipe is one more row
const RECIPES := [["Interact", "interact"], ["Step Trigger", "trigger"], ["Door / Portal", "door"], ["Patrol Route", "patrol"], ["Spawn", "spawn"], ["Camera", "camera"],
		["Loot", "loot"]]
## @handwave:ui-slot wire-recipes — the Behavior drawer's one-click wires for a node with no action and no target yet: each is {id, label, behaviors (the fields it writes: role, event), pick (what the click is on: "a light"), target_class (an engine class the target must be; none: any node), preview and refuse (the line over a node that can take it, and over one that cannot; {target} is the node's name)}. A recipe shows lit when a node of the scene can take its action (HandwaveAdapter.action_compatible). A project's own come from HandwaveAdapter.wire_recipes() or "wire_recipes" in res://handwave.manifest.json
const LIGHT_SWITCH := {"role": "trigger", "event": "toggle"}  # what a light switch writes beside its target: the recipe below, and Place wired light ([L])
const WIRE_RECIPES := [
	{"id": "light_switch", "label": "Switch a light when I enter", "behaviors": LIGHT_SWITCH, "pick": "a light", "target_class": "Light3D",
			"preview": "When you enter this zone, it toggles {target}.", "refuse": "{target} cannot toggle a light."},
]
# What sets a behaviour off, by its role. cli/mirror.py (WHEN) holds the same words: change both.
const WHEN := {"trigger": "the player enters", "interact": "the player interacts", "door": "the door is used", "spawn": "the scene starts",
		"camera": "the shot is called", "patrol": "it patrols", "loot": "it is looted"}
const WHEN_ELSE := "it fires"
# The roles that do nothing until an action is chosen, and what an action is done to: the words of a pick's prompt.
# cli/mirror.py (ASKS) holds the same roles: change both.
const ASKS := ["trigger", "interact", "custom"]
const ACTION_NOUN := {"turn_on": "a light", "turn_off": "a light", "open": "a door", "close": "a door", "talk": "an actor"}
# The verbs HandwaveAdapter.supported_actions() looks for as methods on a node of a game it does not know.
const VERBS := ["turn_on", "turn_off", "toggle", "open", "close", "talk", "pickup", "spawn"]


## @handwave:sensor zones — [4] Wire's list: every Area3D, Area2D, Marker3D, Marker2D and Camera3D of the view (not the camera it is seen through), and every node with behaviour metadata or waypoints, as {node, kind ("box", "sphere", "point", "area", "carrier", and "rect2d", "circle2d", "point2d" on a canvas), xf, size or radius, behaviors, waypoints}; a new kind of volume gets a branch in describe()
static func gather(view: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var port := view.get("viewport") as Node
	if port != null and is_instance_valid(port):
		_walk(port, out, [WALK], view.get("cam"))
	return out


static func _walk(n: Node, out: Array[Dictionary], budget: Array, eye: Variant = null) -> void:
	for c: Node in n.get_children():
		budget[0] = int(budget[0]) - 1
		if int(budget[0]) < 0 or out.size() >= MOST:
			return
		if (c.is_in_group(Pick.GROUP) and not c.has_meta(ZONE)) or c.is_queued_for_deletion():  # ours, or on its way out
			continue
		var z := describe(c) if not is_same(c, eye) else {}
		if not z.is_empty():
			out.append(z)
		if not (c is Viewport and not (c is SubViewport)):
			_walk(c, out, budget, eye)


static func describe(n: Node) -> Dictionary:
	## One node as a zone, or {} when it is none: not a volume, not a point, and it carries no behaviour and no path.
	var z := {"node": n, "kind": "", "behaviors": n.get_meta(BEHAVIOR, {}), "waypoints": n.get_meta(WAYPOINTS, [])}
	if n is Area3D:
		var area := n as Area3D
		z.kind = "area"
		z.xf = area.global_transform
		z.size = Vector3.ONE * 0.5
		for c: Node in area.get_children():
			var shape := (c as CollisionShape3D).shape if c is CollisionShape3D else null
			if shape is BoxShape3D:
				z.kind = "box"
				z.xf = (c as Node3D).global_transform
				z.size = (shape as BoxShape3D).size
				break
			if shape is SphereShape3D:
				z.kind = "sphere"
				z.xf = (c as Node3D).global_transform
				z.radius = (shape as SphereShape3D).radius
				break
			if shape != null:  # a capsule, a mesh: its box
				z.kind = "box"
				z.xf = (c as Node3D).global_transform * Transform3D(Basis.IDENTITY, shape.get_debug_mesh().get_aabb().get_center())
				z.size = shape.get_debug_mesh().get_aabb().size
				break
	elif n is Marker3D or n is Camera3D:  # a camera is a point a shot can name
		z.kind = "point"
		z.xf = (n as Node3D).global_transform
	elif n is Area2D:
		z.kind = "rect2d"
		z.rect = Rect2(-16.0, -16.0, 32.0, 32.0)
		for c: Node in n.get_children():
			var flat := (c as CollisionShape2D).shape if c is CollisionShape2D else null
			if flat is CircleShape2D:
				z.kind = "circle2d"
				z.radius = (flat as CircleShape2D).radius
				z.at = (c as Node2D).position
				break
			if flat != null:
				z.rect = Rect2((c as Node2D).position - flat.get_rect().size * 0.5, flat.get_rect().size)
				break
	elif n is Marker2D:
		z.kind = "point2d"
	elif (z.behaviors is Dictionary and not (z.behaviors as Dictionary).is_empty()) or (z.waypoints is Array and not (z.waypoints as Array).is_empty()):
		z.kind = "carrier"
		if n is Node3D:
			z.xf = (n as Node3D).global_transform
	return z if z.kind != "" else {}


static func hit(zones: Array[Dictionary], from: Vector3, dir: Vector3) -> Array[Dictionary]:
	## Where a ray meets the 3D zones, nearest first, in the picker's shape: {node, kind "zone", t, sort, pos, normal}.
	var hits: Array[Dictionary] = []
	for z: Dictionary in zones:
		if not z.has("xf") or not (String(z.kind) in ["box", "sphere", "point", "area"]) or not is_instance_valid(z.node):
			continue
		var xf: Transform3D = z.xf
		var t := -1.0
		if String(z.kind) == "box" or String(z.kind) == "area":
			if is_zero_approx(xf.basis.determinant()):
				continue
			var inv := xf.affine_inverse()
			var size: Vector3 = z.size
			var at: Variant = AABB(-size * 0.5, size).intersects_ray(inv * from, inv.basis * dir)
			if at != null:
				t = ((xf * (at as Vector3)) - from).dot(dir)
		else:
			var r := float(z.get("radius", POINT_R)) * (xf.basis.get_scale().x if String(z.kind) == "sphere" else 1.0)
			var oc := from - xf.origin
			var b := oc.dot(dir)
			var disc := b * b - (oc.dot(oc) - r * r)
			if disc >= 0.0:
				t = -b - sqrt(disc)
		if t > 0.0:
			var pos := from + dir * t
			hits.append({"node": z.node, "kind": "zone", "t": t, "sort": t, "pos": pos, "normal": (pos - xf.origin).normalized() if (pos - xf.origin).length() > 0.001 else Vector3.UP})
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	return hits


static func bounds(z: Dictionary) -> AABB:
	## A 3D zone's world box.
	var xf: Transform3D = z.get("xf", Transform3D())
	if String(z.kind) == "sphere":
		var r := float(z.radius) * xf.basis.get_scale().x
		return AABB(xf.origin - Vector3.ONE * r, Vector3.ONE * r * 2.0)
	if String(z.kind) in ["box", "area"]:
		return xf * AABB(-(z.size as Vector3) * 0.5, z.size)
	return AABB(xf.origin - Vector3.ONE * POINT_R, Vector3.ONE * POINT_R * 2.0)


static func color(z: Dictionary) -> Color:
	## A zone's colour, by its role: a trigger amber, an interact or a door cyan, a spawn green, a camera blue, a
	## patrol gold, loot rose; anything else by its kind (a volume amber, a point green, a carrier muted).
	var role := String((z.get("behaviors", {}) as Dictionary).get("role", "")) if z.get("behaviors") is Dictionary else ""
	var by_role: Variant = role_color(role)
	if by_role is Color:
		return by_role
	if String(z.kind) in ["point", "point2d"]:
		return T.GREEN
	return T.MUTED if String(z.kind) == "carrier" else T.AMBER


static func role_color(role: String) -> Variant:
	## A role's colour (a zone's outline, its wire, its recipe pill), or null for none and for a role it does not know.
	match role:
		"trigger":
			return T.AMBER
		"interact", "door":
			return T.CYAN
		"spawn":
			return T.GREEN
		"camera":
			return T.BLUE.lightened(0.4)
		"patrol":
			return T.GOLD
		"loot":
			return T.ROSE
		"custom":
			return T.MAGENTA
	return null


## @handwave:sensor wire-sentence — a behaviour as one line a person reads: sentence(behaviors) is "When the player enters (once) -> Turn off -> Target Lantern" (the role says when; the action, the patch's `event`, says what, as words; no target is "itself"). With no action a trigger, an interact and a custom say "Choose an action", any other role says itself ("Door cellar"). action(behaviors) is the action as the patch holds it ("" for none, and for a trigger's old "enter", which says when and not what); tag(behaviors) is the short "door:open" a wire carries
static func sentence(b: Dictionary) -> String:
	var role := String(b.get("role", "none"))
	if role == "":
		role = "none"
	var id := String(b.get("id", ""))
	var when := String(WHEN.get(role, WHEN_ELSE)) + (" (once)" if b.get("once") == true else "")
	var act := action(b).replace("_", " ")
	if act != "":
		act = act[0].to_upper() + act.substr(1)
	elif role in ASKS:
		act = "Choose an action"
	elif role == "none":
		act = id if id != "" else "Nothing yet"
	else:
		act = role[0].to_upper() + role.substr(1) + (" " + id if id != "" else "")
	var target := String(b.get("target", ""))
	return "When %s -> %s -> Target %s" % [when, act, target if target != "" else "itself"]


static func action(b: Dictionary) -> String:
	var act := String(b.get("event", ""))
	return "" if act == "enter" and String(b.get("role", "")) == "trigger" else act


static func tag(b: Dictionary) -> String:
	var role := String(b.get("role", ""))
	var what := String(b.get("event", ""))
	if what == "":
		what = String(b.get("id", ""))
	return ("%s:%s" % [role, what] if what != "" else role) if role != "" and role != "none" else (what if what != "" else "wire")


static func shows(def: Dictionary, role: String) -> bool:
	## A schema field shows for a role: it names no roles, or names this one.
	var roles: Variant = def.get("roles")
	return not (roles is Array) or (roles as Array).is_empty() or role in (roles as Array)


## @handwave:sensor wire-target — the node a behaviour's `target` names among the zones and carriers: one whose behaviour has that id, else one with that node name, else one with that key (resolve_target; null: none). anchor(node) is where a wire meets a node; arc(a, b) is the arched line between two of them
static func resolve_target(zones: Array[Dictionary], target: String, from: Node = null) -> Node:
	if target == "":
		return null
	for how in 3:
		for z: Dictionary in zones:
			var n: Variant = z.get("node")
			if not is_instance_valid(n) or not (n is Node) or n == from:
				continue
			var hit := false
			match how:
				0:
					hit = z.get("behaviors") is Dictionary and String((z.behaviors as Dictionary).get("id", "")) == target
				1:
					hit = String((n as Node).name) == target
				2:
					hit = String(((n as Node).get_meta(&"src", {}) as Dictionary).get("key", "")) == target
			if hit:
				return n
	return null


## @handwave:sensor godot-signals — a node's real Godot signal connections, read and never changed: signals_of(node) gives {dir "out" (a signal of this node, connected to another object's method) or "in" (another node's signal, connected to a method of this one), signal, other (the node at the far end), method, words ("body_entered -> Main._on_zone_entered", "Lever.pulled -> open")}. A connection to a thing that is no node, the engine's own wiring between nodes, and one to handwave's own scripts are left out
static func signals_of(n: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if n == null or not is_instance_valid(n):
		return out
	for s: Dictionary in n.get_signal_list():
		for c: Dictionary in n.get_signal_connection_list(s.name):
			var to: Object = (c.callable as Callable).get_object()
			if _signal_end(to) and not ("::" in String((c.callable as Callable).get_method())):
				out.append({"dir": "out", "signal": String(s.name), "other": to, "method": String((c.callable as Callable).get_method()),
						"words": "%s -> %s.%s" % [s.name, (to as Node).name, (c.callable as Callable).get_method()]})
	for c: Dictionary in n.get_incoming_connections():
		var from: Object = (c.signal as Signal).get_object()
		if from != n and _signal_end(from) and not ("::" in String((c.callable as Callable).get_method())):  # Class::method is the engine's own wiring (an Area3D listening to the bodies in it)
			out.append({"dir": "in", "signal": String((c.signal as Signal).get_name()), "other": from, "method": String((c.callable as Callable).get_method()),
					"words": "%s.%s -> %s" % [(from as Node).name, (c.signal as Signal).get_name(), (c.callable as Callable).get_method()]})
	return out


static func _signal_end(o: Object) -> bool:
	## The far end of a connection is worth a line: a node of the game, not one of ours.
	if not is_instance_valid(o) or not (o is Node) or (o as Node).is_in_group(Pick.GROUP):
		return false
	var script := o.get_script() as Script
	return script == null or not script.resource_path.begins_with("res://addons/handwave_gd/")


static func anchor(n: Node) -> Vector3:
	var z := describe(n)
	if z.has("xf") and String(z.kind) != "carrier":
		return (z.xf as Transform3D).origin
	if n is Light3D or n is Camera3D or n is Marker3D:
		return (n as Node3D).global_position
	return Pick.bounds(n).get_center() if n is Node3D else Vector3.ZERO


static func arc(a: Vector3, b: Vector3, steps := 20) -> PackedVector3Array:
	## From a to b, lifted in the middle by a share of its length: a wire that clears what stands between.
	var out := PackedVector3Array()
	var rise := clampf(a.distance_to(b) * 0.25 + 0.4, 0.5, 3.0)
	for i in steps + 1:
		var t := float(i) / steps
		out.append(a.lerp(b, t) + Vector3.UP * rise * 4.0 * t * (1.0 - t))
	return out


## @handwave:action zone-handles — the size handles of a box or a sphere zone, in the world: handles(z) gives one for each side face and the top of a box ({id "x+", "x-", "z+", "z-", "y+", at, base (the face across, which stays), axis, i}) and one on a sphere's equator ({id "r", base: its middle}); the gizmo draws and drags them, HandwaveOverlay writes zone_size, radius and pos
static func handles(z: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var xf: Transform3D = z.get("xf", Transform3D())
	var scale := xf.basis.get_scale()
	if is_zero_approx(xf.basis.determinant()):
		return out
	if String(z.get("kind", "")) == "box":
		var half: Vector3 = (z.size as Vector3) * 0.5 * scale
		var axes: Array[Vector3] = [xf.basis.x.normalized(), xf.basis.y.normalized(), xf.basis.z.normalized()]
		for side: Array in [["x+", 0, 1.0], ["x-", 0, -1.0], ["z+", 2, 1.0], ["z-", 2, -1.0], ["y+", 1, 1.0]]:
			var axis: Vector3 = axes[side[1]] * float(side[2])
			out.append({"id": side[0], "i": side[1], "axis": axis, "at": xf.origin + axis * half[side[1]], "base": xf.origin - axis * half[side[1]]})
	elif String(z.get("kind", "")) == "sphere":
		var along := xf.basis.x.normalized()
		out.append({"id": "r", "i": 0, "axis": along, "at": xf.origin + along * float(z.radius) * scale.x, "base": xf.origin})
	return out


static func label(z: Dictionary) -> String:
	## "DoorTrigger · door:cellar_door": the node's name, then its role and id when it has them.
	var n: Node = z.node
	var b: Dictionary = z.behaviors if z.get("behaviors") is Dictionary else {}
	var words := String(n.name) if not String(n.name).begins_with("@") else n.get_class()
	var role := String(b.get("role", ""))
	var id := String(b.get("id", b.get("event", "")))
	if role != "" and role != "none":
		words += " · %s%s" % [role, ":" + id if id != "" else ""]
	elif id != "":
		words += " · " + id
	return words


## @handwave:action zone-build — the node a patch's zone add makes: make(entry) is an Area3D with one CollisionShape3D (a BoxShape3D of zone_size, or a SphereShape3D of radius), or a Marker3D for a point; resize(node, entry) puts a changed zone_size or radius on it
static func make(entry: Dictionary) -> Node3D:
	var shape := String(entry.get("zone", "box"))
	var node: Node3D
	if shape == "point":
		node = Marker3D.new()
	else:
		var area := Area3D.new()
		var col := CollisionShape3D.new()
		col.name = "Shape"
		col.shape = SphereShape3D.new() if shape == "sphere" else BoxShape3D.new()
		area.add_child(col)
		node = area
	node.set_meta(ZONE, shape)
	resize(node, entry)
	return node


static func resize(node: Node3D, entry: Dictionary) -> void:
	var col := node.get_node_or_null(^"Shape") as CollisionShape3D
	if col == null:
		return
	if col.shape is BoxShape3D:
		var size: Variant = entry.get("zone_size")
		(col.shape as BoxShape3D).size = Vector3(float(size[0]), float(size[1]), float(size[2])) if size is Array and (size as Array).size() >= 3 else SIZE
		col.position = Vector3(0.0, (col.shape as BoxShape3D).size.y * 0.5, 0.0)  # a box stands on its pos, as a prop does
	elif col.shape is SphereShape3D:
		(col.shape as SphereShape3D).radius = maxf(float(entry.get("radius", RADIUS)), 0.01)


static func write_meta(node: Node, fields: Dictionary) -> void:
	## A patch's `behaviors` and `waypoints` onto a node, as metadata; null (or an empty one) takes the meta off.
	if fields.has("behaviors"):
		var b: Variant = fields.behaviors
		if b is Dictionary and not (b as Dictionary).is_empty():
			node.set_meta(BEHAVIOR, (b as Dictionary).duplicate(true))
		elif node.has_meta(BEHAVIOR):
			node.remove_meta(BEHAVIOR)
	if fields.has("waypoints"):
		var w: Variant = fields.waypoints
		if w is Array and not (w as Array).is_empty():
			node.set_meta(WAYPOINTS, points(w))
		elif node.has_meta(WAYPOINTS):
			node.remove_meta(WAYPOINTS)


static func points(list: Variant) -> Array:
	## A waypoint list as Vector3s, from the patch's [[x, y, z], ...] or from a node's own meta.
	var out: Array = []
	if list is Array or list is PackedVector3Array:
		for p: Variant in list:
			if p is Vector3:
				out.append(p)
			elif p is Array and (p as Array).size() >= 3:
				out.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	return out

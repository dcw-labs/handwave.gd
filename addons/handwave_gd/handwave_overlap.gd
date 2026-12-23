extends RefCounted
## Handwave's Layer V (v2), [O]: spatial overlap from the visual bounds, for worlds with no colliders. Each
## subject gets an oriented footprint in XZ (its meshes and collision shapes merged in its own space, so a turned prop
## is not swollen) and a height span. Two solid footprints that cut into each other by more than DEPTH, over a shared
## height, are an overlap; the separating-axis test's axis of least overlap is the minimum translation vector that
## clears it ([C]). The game's keep-out zones (a door's entry, a walk lane) come from HandwaveAdapter as volumes.
## It reads the boxes, not the triangles: a chair under a table reads as an overlap. It says so on the card.
## A thing that starts more than MOUNTED over the floor under it (a wall clock, a bottle on a bar) is "mounted": it is
## not in the walk space, and it is left out.

const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")
const Src := preload("res://addons/handwave_gd/handwave_src.gd")
const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")

const DEPTH := 0.04  # m: a penetration over this is an overlap
const Y_SHARE := 0.04  # m of shared height it needs
const BUFFER := 0.03  # m: [C] leaves this much air
const LANE := 0.75  # m: a walk lane narrower than this is a clearance fault
const DECAL := 0.06  # m: a thing this flat is a rug or a decal
const SLAB := 0.3  # m: a thing this flat and SLAB_AREA wide is a floor
const SLAB_AREA := 4.0
const MOUNTED := 0.9  # m over the floor under it: a thing that starts this high hangs on a wall or stands on a table
const MOST := 400  # subjects tested at once: the nearest to the focus
const PASSES := 4  # [C] in a corner: pushes tried one after another
const FAN := 3  # the deepest overlaps each pass tries a way out of
const REACH := 1.0  # m: the multi-pass [C] never takes a prop further than this from where it stood
const SOLID_ON_SOLID := "solid"
const DOOR := "door"
const LANE_KIND := "lane"
const FLOATING := "floating"
const SUNK := "sunk"
const LIFT := 0.05  # m: a prop's foot this far over what is under it floats; this far under the floor it is sunk
const WALL_NEAR := 0.08  # m: a thing this near a structure hangs on it


## @handwave:sensor overlap-volume — a subject's footprint; HandwaveAdapter.describe_volume and gather_spatial_volumes refine and add
static func volume_of(subject: Node3D) -> Dictionary:
	## The subject's oriented footprint and height: {node, name, at (Vector2: x, z), half (Vector2), angle (rad, as
	## Node3D.rotation.y), ax, az (unit Vector2: its own x and z axes on the ground), y0, y1, kind, solid, movable}.
	## {} when it has no mesh and no shape.
	var acc := [AABB(), false]
	var inv := subject.global_transform.affine_inverse()
	_local_box(subject, inv, acc)
	if not acc[1]:
		return {}
	var box: AABB = acc[0]
	var xf := subject.global_transform
	var centre := xf * box.get_center()
	var bx := Vector2(xf.basis.x.x, xf.basis.x.z)
	var bz := Vector2(xf.basis.z.x, xf.basis.z.z)
	var y0 := INF
	var y1 := -INF
	for i in 8:
		var p := xf * box.get_endpoint(i)
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var vol := {"node": subject, "name": String(subject.name), "at": Vector2(centre.x, centre.z),
			"half": Vector2(box.size.x * bx.length(), box.size.z * bz.length()) * 0.5,
			"ax": bx.normalized() if bx.length() > 0.0001 else Vector2.RIGHT, "az": bz.normalized() if bz.length() > 0.0001 else Vector2.DOWN,
			"angle": xf.basis.orthonormalized().get_euler().y if not is_zero_approx(xf.basis.determinant()) else 0.0,
			"y0": y0, "y1": y1, "kind": "prop", "solid": true, "movable": subject.scene_file_path != "" or subject.is_in_group(Src.ADDED)}
	var tall := y1 - y0
	var area := 4.0 * float(vol.half.x) * float(vol.half.y)
	if tall < DECAL:
		vol.kind = "decal"
		vol.solid = false
	elif subject.is_in_group(&"floor_step") or (tall < SLAB and area > SLAB_AREA):
		vol.kind = "floor"
		vol.solid = false
	elif not bool(vol.movable):
		vol.kind = "structure"
	return vol


static func _local_box(n: Node, inv: Transform3D, acc: Array) -> void:
	if n.is_in_group(Pick.GROUP):
		return
	var box := AABB()
	var has := false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and Pick.card_material(n) == null:
		box = (n as MeshInstance3D).mesh.get_aabb()
		has = true
	elif n is CollisionShape3D and (n as CollisionShape3D).shape != null and not (n as CollisionShape3D).disabled:
		box = (n as CollisionShape3D).shape.get_debug_mesh().get_aabb()
		has = true
	if has and (not (n is Node3D) or (n as Node3D).is_visible_in_tree()):
		var to := inv * (n as Node3D).global_transform
		for i in 8:
			var p := to * box.get_endpoint(i)
			acc[0] = AABB(p, Vector3.ZERO) if not acc[1] else (acc[0] as AABB).expand(p)
			acc[1] = true
	for c: Node in n.get_children():
		_local_box(c, inv, acc)


static func volume_from(spec: Dictionary) -> Dictionary:
	## An adapter's volume ({name, kind, at, half, angle, y0, y1, need}) in the shape volume_of gives.
	var angle := float(spec.get("angle", 0.0))
	var basis := Basis(Vector3.UP, angle)
	return {"node": spec.get("node"), "name": String(spec.get("name", spec.get("kind", "zone"))), "at": spec.get("at", Vector2.ZERO),
			"half": spec.get("half", Vector2.ONE * 0.5), "angle": angle, "ax": Vector2(basis.x.x, basis.x.z), "az": Vector2(basis.z.x, basis.z.z),
			"y0": float(spec.get("y0", 0.0)), "y1": float(spec.get("y1", 2.0)), "kind": String(spec.get("kind", "blocker")),
			"solid": String(spec.get("kind", "blocker")) == "blocker" and bool(spec.get("solid", false)), "movable": false,
			"need": float(spec.get("need", LANE))}


static func corners(v: Dictionary, grow := 0.0) -> PackedVector2Array:
	## The footprint's four corners on the ground (x, z), in order round it.
	var a: Vector2 = (v.ax as Vector2) * (float(v.half.x) + grow)
	var b: Vector2 = (v.az as Vector2) * (float(v.half.y) + grow)
	var c: Vector2 = v.at
	return PackedVector2Array([c - a - b, c + a - b, c + a + b, c - a + b])


static func sat(a: Dictionary, b: Dictionary) -> Dictionary:
	## The separating-axis test of two footprints: {depth, mtv}. depth > 0: they overlap, and `mtv` (Vector2: x, z) is
	## the shortest move of `a` that clears `b`. depth <= 0: they are apart by -depth along the best axis.
	var d: Vector2 = (a.at as Vector2) - (b.at as Vector2)
	var least := INF
	var axis_of_least := Vector2.RIGHT
	for axis: Vector2 in [a.ax, a.az, b.ax, b.az]:
		var ra := absf((a.ax as Vector2).dot(axis)) * float(a.half.x) + absf((a.az as Vector2).dot(axis)) * float(a.half.y)
		var rb := absf((b.ax as Vector2).dot(axis)) * float(b.half.x) + absf((b.az as Vector2).dot(axis)) * float(b.half.y)
		var over := ra + rb - absf(d.dot(axis))
		if over < least:
			least = over
			axis_of_least = axis if d.dot(axis) >= 0.0 else -axis
	return {"depth": least, "mtv": axis_of_least * maxf(least, 0.0)}


static func y_shared(a: Dictionary, b: Dictionary) -> float:
	return minf(float(a.y1), float(b.y1)) - maxf(float(a.y0), float(b.y0))


static func related(a: Dictionary, b: Dictionary) -> bool:
	## One is inside the other's subtree, or both hang under one prop: a joint, by design.
	if not is_instance_valid(a.get("node")) or not is_instance_valid(b.get("node")):  # none, or freed since the volumes were gathered
		return false
	var na := a.node as Node
	var nb := b.node as Node
	if na == null or nb == null:
		return false
	return na == nb or na.is_ancestor_of(nb) or nb.is_ancestor_of(na)


## @handwave:sensor overlap-fault — the rule that makes two volumes a fault (solid, door, lane); DEPTH, Y_SHARE and LANE are its lines
static func pair(a: Dictionary, b: Dictionary) -> Dictionary:
	## The fault between two volumes, or {}: {a, b, kind, depth, mtv (moves a clear of b), y, clear (a lane's width left)}.
	var kinds := [String(a.kind), String(b.kind)]
	var zone := DOOR in kinds or LANE_KIND in kinds
	if zone:
		var prop: Dictionary = a if String(a.kind) not in [DOOR, LANE_KIND] else b
		var keep: Dictionary = b if is_same(prop, a) else a
		if not bool(prop.solid) or String(prop.kind) == "structure" or String(keep.kind) not in [DOOR, LANE_KIND]:
			return {}
		var hit := sat(prop, keep)
		if float(hit.depth) <= DEPTH or y_shared(prop, keep) <= Y_SHARE:
			return {}
		var out := {"a": prop, "b": keep, "kind": String(keep.kind), "depth": float(hit.depth), "mtv": hit.mtv, "y": y_shared(prop, keep)}
		if String(keep.kind) == LANE_KIND:
			out.clear = maxf(2.0 * minf(float(keep.half.x), float(keep.half.y)) - float(hit.depth), 0.0)
			if float(out.clear) >= float(keep.get("need", LANE)):
				return {}
		return out
	if not bool(a.solid) or not bool(b.solid):
		return {}
	if String(a.kind) == "structure" and String(b.kind) == "structure":  # wall on wall: a joint
		return {}
	if related(a, b):
		return {}
	var shared := y_shared(a, b)
	if shared <= Y_SHARE:
		return {}
	var got := sat(a, b)
	if float(got.depth) <= DEPTH:
		return {}
	return {"a": a, "b": b, "kind": SOLID_ON_SOLID, "depth": float(got.depth), "mtv": got.mtv, "y": shared}


## @handwave:sensor overlap — Layer V ([O]): gather() then find(); the card, the footprints, a pin's "spatial" and a ticket read them
static func gather(view: Dictionary, nodes: Array[Node3D], focus: Vector3) -> Array[Dictionary]:
	## Every subject's volume in the view, then the adapter's zones. Past MOST subjects, the nearest to `focus`.
	var out: Array[Dictionary] = []
	var seen := {}
	var adapter := Adapter.active()
	for raw in nodes:  # untyped: a scene change may have freed one, and it is tested before it is a Node3D
		if not is_instance_valid(raw):
			continue
		var n := raw as Node3D
		if n == null or not n.is_visible_in_tree() or n is Light3D or n is SpriteBase3D or n is Area3D or n is Marker3D or n.is_in_group(Pick.GROUP):
			continue
		var s := Src.subject(n, view)
		if s == null or seen.has(s) or s is SpriteBase3D or s is Light3D or s is Area3D or s is Marker3D:  # a trigger volume takes no room
			continue
		seen[s] = true
		var vol := volume_of(s)
		if vol.is_empty():
			continue
		vol = adapter.describe_volume(s, vol)
		if not vol.is_empty():
			out.append(vol)
	var floors: Array[Dictionary] = out.filter(func(v: Dictionary) -> bool: return v.kind == "floor")
	for vol: Dictionary in out:
		if bool(vol.solid) and float(vol.y0) - ground_under(vol, floors, view) > MOUNTED:
			vol.kind = "mounted"
			vol.solid = false
	if out.size() > MOST:
		var here := Vector2(focus.x, focus.z)
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.at as Vector2).distance_squared_to(here) < (b.at as Vector2).distance_squared_to(here))
		out.resize(MOST)
	for spec: Dictionary in adapter.gather_spatial_volumes(view):
		out.append(volume_from(spec))
	return out


static func ground_under(vol: Dictionary, floors: Array[Dictionary], view: Dictionary) -> float:
	## The floor's height under a volume: the top of the highest floor slab its middle is over and it does not start
	## under; with no slab there, the game's own ground (HandwaveAdapter.ground_height), else the volume's own foot.
	var best := -INF
	var at: Vector2 = vol.at
	for f: Dictionary in floors:
		if float(f.y1) > float(vol.y0) + 0.05 or float(f.y1) <= best:
			continue
		var d := at - (f.at as Vector2)
		if absf(d.dot(f.ax)) <= float(f.half.x) and absf(d.dot(f.az)) <= float(f.half.y):
			best = float(f.y1)
	if best > -INF:
		return best
	return Pick.floor_y(view, at.x, at.y, float(vol.y0)) if view.get("viewport") != null else float(vol.y0)


## @handwave:sensor overlap-lint — Layer V's second pass: lint() flags each movable prop whose foot is more than LIFT over the highest thing under its middle (FLOATING) or more than LIFT under the floor (SUNK). A thing against a structure (a wall clock, a sconce) hangs there and is left out
static func lint(volumes: Array[Dictionary], view: Dictionary) -> Array[Dictionary]:
	## [{a (the prop's volume), b (what is under it, or the prop itself), kind, depth (the gap, m), mtv (zero), y}],
	## the widest gap first.
	var out: Array[Dictionary] = []
	var floors: Array[Dictionary] = volumes.filter(func(v: Dictionary) -> bool: return v.kind == "floor")
	for v: Dictionary in volumes:
		if not bool(v.get("movable", false)) or not (String(v.kind) in ["prop", "mounted"]) or v.get("node") == null:
			continue
		var floor_y := ground_under(v, floors, view)
		var top := floor_y
		var under: Dictionary = v
		var at: Vector2 = v.at
		for o: Dictionary in volumes:
			if is_same(o, v) or String(o.kind) in [DOOR, LANE_KIND, "decal", "floor"] or float(o.y1) > float(v.y0) + LIFT or float(o.y1) <= top or related(o, v):
				continue
			var d := at - (o.at as Vector2)
			if absf(d.dot(o.ax)) <= float(o.half.x) and absf(d.dot(o.az)) <= float(o.half.y):
				top = float(o.y1)
				under = o
		var gap := float(v.y0) - top
		if float(v.y0) < floor_y - LIFT:
			out.append({"a": v, "b": v, "kind": SUNK, "depth": floor_y - float(v.y0), "mtv": Vector2.ZERO, "y": 0.0})
		elif gap > LIFT and not _hangs(v, volumes):
			out.append({"a": v, "b": under, "kind": FLOATING, "depth": gap, "mtv": Vector2.ZERO, "y": 0.0})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.depth) > float(b.depth))
	return out


static func _hangs(v: Dictionary, volumes: Array[Dictionary]) -> bool:
	## The volume is against a structure over a shared height: it is mounted there, it does not float.
	for o: Dictionary in volumes:
		if String(o.kind) == "structure" and y_shared(v, o) > Y_SHARE and float(sat(v, o).depth) > -WALL_NEAR:
			return true
	return false


static func find(volumes: Array[Dictionary]) -> Array[Dictionary]:
	## Every fault among the volumes, deepest first.
	var out: Array[Dictionary] = []
	var reach: PackedFloat32Array = []
	for v: Dictionary in volumes:
		reach.append((v.half as Vector2).length())
	for i in volumes.size():
		var a: Dictionary = volumes[i]
		for j in range(i + 1, volumes.size()):
			var b: Dictionary = volumes[j]
			if (a.at as Vector2).distance_to(b.at) > reach[i] + reach[j]:
				continue
			var fault := pair(a, b)
			if not fault.is_empty():
				out.append(fault)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.depth) > float(y.depth))
	return out


static func of_node(faults: Array[Dictionary], subject: Node) -> Array[Dictionary]:
	## The faults that name the subject, each turned so the subject is `a` (its mtv then moves the subject).
	var out: Array[Dictionary] = []
	for f: Dictionary in faults:
		if (f.a as Dictionary).get("node") == subject:
			out.append(f)
		elif (f.b as Dictionary).get("node") == subject:
			var turned := f.duplicate()
			turned.a = f.b
			turned.b = f.a
			turned.mtv = -(f.mtv as Vector2)
			out.append(turned)
	return out


static func nearest_gap(volumes: Array[Dictionary], subject: Node) -> Dictionary:
	## The solid neighbour nearest the subject that it does not overlap: {name, gap} or {}. A gap under LANE is a
	## squeeze worth a line on the card.
	var mine := {}
	for v: Dictionary in volumes:
		if v.get("node") == subject:
			mine = v
	if mine.is_empty():
		return {}
	var best := {}
	for v: Dictionary in volumes:
		if is_same(v, mine) or not bool(v.solid) or related(mine, v) or y_shared(mine, v) <= Y_SHARE:
			continue
		var gap := -float(sat(mine, v).depth)
		if gap > 0.0 and (best.is_empty() or gap < float(best.gap)):
			best = {"name": v.name, "gap": gap}
	return best


## @handwave:action clear-overlap — [C]'s solver: clear_move(volumes, subject) -> {move, from, left}. Tune BUFFER, REACH, PASSES, FAN.
static func clear_move(volumes: Array[Dictionary], subject: Node) -> Dictionary:
	## [C]: the XZ move that takes the subject clear of everything it overlaps, with BUFFER of air: {move (Vector2),
	## from (names), left (the depth still overlapping: 0 when clear)}. One overlap: it pushes out of it, looks again,
	## and stops after 12 pushes. Two or more at once (a corner: a wall and a counter), or a push that lands in a
	## neighbour: it tries the pushes PASSES deep and keeps the shortest set that ends clear, so the first push never
	## trades one wall for the next. A prop wedged between two walls has no clear spot within REACH: `left` says so.
	var mine := {}
	for v: Dictionary in volumes:
		if v.get("node") == subject:
			mine = v.duplicate()
	if mine.is_empty():
		return {}
	var start: Vector2 = mine.at
	var first := _faults(mine, volumes, subject)
	var simple := _push_out(mine.duplicate(), volumes, subject)
	if first.size() < 2 and float(simple.left) <= 0.0:
		return simple
	var reach := (mine.half as Vector2).length() + REACH
	var near: Array[Dictionary] = volumes.filter(func(v: Dictionary) -> bool:
		return v.get("node") != subject and (v.at as Vector2).distance_to(start) <= reach + (v.half as Vector2).length())
	var names: Array[String] = []
	for f: Dictionary in first:
		names.append(String((f.b as Dictionary).name))
	var best := {"left": float(first[0].depth) if not first.is_empty() else 0.0, "path": 0.0, "at": start, "from": names}
	_search(mine, near, subject, start, 0.0, [], PASSES, best)
	var deep := {"move": (best.at as Vector2) - start, "from": best.from, "left": float(best.left)}
	# the plain loop's answer stands when the search did no better: one overlap behaves as it always did
	var tie := absf(float(simple.left) - float(deep.left)) <= 0.0001
	if float(simple.left) < float(deep.left) - 0.0001 or (tie and (first.size() < 2 or (simple.move as Vector2).length() <= (deep.move as Vector2).length() + 0.0001)):
		return simple
	return deep


## @handwave:action part_neighbours — [Shift+C]'s solver: part_neighbours(volumes, subject) -> [{node, name, move, depth}], one push for each movable neighbour the subject cuts into. Tune BUFFER.
static func part_neighbours(volumes: Array[Dictionary], subject: Node) -> Array[Dictionary]:
	## [Shift+C]: the subject stays; each movable solid neighbour it overlaps gets the XZ move that takes that
	## neighbour clear of it along their shared least push, with BUFFER of air. Walls and other fixed things are left
	## out: [C] is for those.
	var mine := {}
	for v: Dictionary in volumes:
		if v.get("node") == subject:
			mine = v
	var out: Array[Dictionary] = []
	if mine.is_empty():
		return out
	for f: Dictionary in _faults(mine, volumes, subject):
		var other: Dictionary = f.b
		if String(f.kind) != SOLID_ON_SOLID or not bool(other.get("movable", false)) or not is_instance_valid(other.get("node")) or not (other.node is Node3D):
			continue
		var push := -(f.mtv as Vector2)
		out.append({"node": other.node, "name": String(other.name), "move": push.normalized() * (push.length() + BUFFER), "depth": float(f.depth)})
	return out


static func _push_out(mine: Dictionary, volumes: Array[Dictionary], subject: Node) -> Dictionary:
	## The plain loop: out of the deepest overlap by its least push, look again, 12 times at most. It moves `mine`.
	var start: Vector2 = mine.at
	var names: Array[String] = []
	for attempt in 12:
		var worst := _worst(mine, volumes, subject)
		if worst.is_empty():
			break
		var push: Vector2 = worst.mtv
		mine.at = (mine.at as Vector2) + push.normalized() * (push.length() + BUFFER)
		var who := String((worst.b as Dictionary).name)
		if not (who in names):
			names.append(who)
	return {"move": (mine.at as Vector2) - start, "from": names, "left": float(_worst(mine, volumes, subject).get("depth", 0.0))}


static func _search(mine: Dictionary, near: Array[Dictionary], subject: Node, start: Vector2, path: float, names: Array, passes: int, best: Dictionary) -> void:
	## One pass of the multi-pass [C]: from where `mine` stands, each way out of its FAN deepest overlaps is tried, and
	## the passes after it from there. `best` keeps the least depth left, then the shortest path: {left, path, at, from}.
	var faults := _faults(mine, near, subject)
	var left := float(faults[0].depth) if not faults.is_empty() else 0.0
	if left < float(best.left) - 0.0001 or (absf(left - float(best.left)) <= 0.0001 and path < float(best.path) - 0.0001):
		best.left = left
		best.path = path
		best.at = mine.at
		if not names.is_empty():
			var from: Array[String] = []
			from.assign(names)
			best.from = from
	if faults.is_empty() or passes <= 0:
		return
	var here: Vector2 = mine.at
	for f: Dictionary in faults.slice(0, FAN):
		var who := String((f.b as Dictionary).name)
		for push: Vector2 in ways_out(mine, f.b):
			var to := here + push
			if to.distance_to(start) > REACH or (float(best.left) <= 0.0 and path + push.length() >= float(best.path) - 0.0001):
				continue  # too far to be a nudge, or longer than a clear way already found
			mine.at = to
			var added := not (who in names)
			if added:
				names.append(who)
			_search(mine, near, subject, start, path + push.length(), names, passes - 1, best)
			if added:
				names.pop_back()
	mine.at = here


static func ways_out(a: Dictionary, b: Dictionary) -> Array[Vector2]:
	## The pushes that take `a` clear of `b` with BUFFER of air, one along each footprint axis, away from b's middle
	## (never through it), the shortest first: the first is sat()'s mtv, grown by BUFFER.
	var out: Array[Vector2] = []
	var d: Vector2 = (a.at as Vector2) - (b.at as Vector2)
	for axis: Vector2 in [a.ax, a.az, b.ax, b.az]:
		var ra := absf((a.ax as Vector2).dot(axis)) * float(a.half.x) + absf((a.az as Vector2).dot(axis)) * float(a.half.y)
		var rb := absf((b.ax as Vector2).dot(axis)) * float(b.half.x) + absf((b.az as Vector2).dot(axis)) * float(b.half.y)
		var over := ra + rb - absf(d.dot(axis))
		if over <= 0.0:
			continue
		var push := (axis if d.dot(axis) >= 0.0 else -axis) * (over + BUFFER)
		if not out.any(func(p: Vector2) -> bool: return p.is_equal_approx(push)):
			out.append(push)
	out.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.length() < q.length())
	return out


static func _faults(mine: Dictionary, volumes: Array[Dictionary], subject: Node) -> Array[Dictionary]:
	## Every fault of `mine` (the subject's volume, perhaps moved) against the others, deepest first, each {a: mine, b, …}.
	var out: Array[Dictionary] = []
	for v: Dictionary in volumes:
		if v.get("node") == subject:
			continue
		var fault := pair(mine, v)
		if fault.is_empty():
			continue
		if not is_same(fault.a, mine):
			fault = {"a": mine, "b": fault.a, "kind": fault.kind, "depth": fault.depth, "mtv": -(fault.mtv as Vector2), "y": fault.y}
		out.append(fault)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.depth) > float(y.depth))
	return out


static func _worst(mine: Dictionary, volumes: Array[Dictionary], subject: Node) -> Dictionary:
	## The deepest fault of `mine` (the subject's volume, perhaps moved) against the others, as {a: mine, b, depth, mtv}.
	var worst := {}
	for v: Dictionary in volumes:
		if v.get("node") == subject:
			continue
		var fault := pair(mine, v)
		if fault.is_empty():
			continue
		if not is_same(fault.a, mine):  # pair() put the other first: turn it so the move is ours
			fault = {"a": mine, "b": fault.a, "kind": fault.kind, "depth": fault.depth, "mtv": -(fault.mtv as Vector2), "y": fault.y}
		if worst.is_empty() or float(fault.depth) > float(worst.depth):
			worst = fault
	return worst


## @handwave:ui-slot overlap-words — a fault's line on the card, in a toast and in a ticket's title
static func words(fault: Dictionary) -> String:
	## "OVERLAP: 14 cm with CounterEdge", for the card.
	var other := short_name(String((fault.b as Dictionary).name))
	match String(fault.kind):
		DOOR:
			return "DOOR: %d cm into %s" % [roundi(float(fault.depth) * 100.0), other]
		LANE_KIND:
			return "LANE: %s is %d cm wide here (needs %d)" % [other, roundi(float(fault.get("clear", 0.0)) * 100.0), roundi(float((fault.b as Dictionary).get("need", LANE)) * 100.0)]
		FLOATING:
			return "FLOATING: %s is %d cm over %s" % [short_name(String((fault.a as Dictionary).name)), roundi(float(fault.depth) * 100.0),
					other if not is_same(fault.a, fault.b) else "the floor"]
		SUNK:
			return "SUNK: %s is %d cm under the floor" % [short_name(String((fault.a as Dictionary).name)), roundi(float(fault.depth) * 100.0)]
	return "OVERLAP: %d cm with %s" % [roundi(float(fault.depth) * 100.0), other]


static func short_name(name: String) -> String:
	## A long generated name, cut in its middle: "KB3D_SIR_PropTa…B_grp2".
	return name if name.length() <= 24 else name.left(14) + "…" + name.right(9)


static func for_pin(faults: Array[Dictionary]) -> Array:
	var out: Array = []
	for f: Dictionary in faults.slice(0, 5):
		out.append({"with": String((f.b as Dictionary).name), "kind": f.kind, "depth": snappedf(float(f.depth), 0.001),
				"mtv": [snappedf((f.mtv as Vector2).x, 0.001), 0.0, snappedf((f.mtv as Vector2).y, 0.001)], "source": "visual-obb"})
	return out

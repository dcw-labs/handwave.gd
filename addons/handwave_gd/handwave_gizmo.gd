extends RefCounted
## Handwave's transform gizmo: three axis arrows, an XZ floor square, a yaw ring (flat, about y) and a pitch
## ring (upright, about x) round the locked node (an X
## arrow, a Y arrow and an XY box in window pixels for a Node2D or a Control), a uniform scale knob for both, plus
## the world line work the overlay shares (wire boxes, floor rings). It is world-anchored but drawn on the overlay's
## canvas: 2 px lines stay sharp over a low-resolution 3D view, and a grab is a screen-distance test. The math is
## the blueprint's: an axis drag is the mouse ray against the plane through the axis that faces the camera most.
## v0.5: `handles` are a locked zone's size handles (Zones.handles): a square on each side face and the top of a box,
## one on a sphere's equator. A drag on one gives how far the mouse went along that handle's axis from its base.

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const T := preload("res://addons/handwave_gd/handwave_theme.gd")

const ARM_PX := 86.0  # an arrow's length on screen
const GRAB_PX := 9.0
const RING := 0.78  # the yaw ring's radius, in arm lengths
const SQUARE := Vector2(0.22, 0.5)  # the floor square, from and to, in arm lengths
const NUDGE := 0.05
const YAW_STEP := 15.0
const SCALE_STEP := 1.05
const BOX2 := 9.0  # half the 2D drag box, px
const KNOB := Vector2(0.74, -0.74)  # the scale knob, from the origin, in arm lengths on the screen (up and right)
const KNOB_PX := 7.0  # half the knob's side
const SCALE_PX := 140.0  # a drag this far right or up doubles the size; left or down halves it
const SCALE_MIN := 0.05
const EDGE_ON := 0.08  # the mouse ray this near the pitch ring's plane (the dot with its normal) cannot be read: no grab, no turn
const AXES := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}
const FILL_AREA2 := 4.0  # twice the area, px²: a polygon under this is a sliver and is not filled
const HEAD_PX2 := 1.0  # an arrow shorter than this on screen (px, squared) points at the camera: it gets no head
const HANDLE_PX := 6.0  # half a size handle's side

static var fills := 0  # polygons fill() drew, and the ones it left out: a check reads them
static var slivers := 0

var origin := Vector3.ZERO
var arm := 1.0  # an arrow's length in metres at the origin's depth
var part := ""  # the part under the mouse or held: "x", "y", "z", "xz", "yaw", "pitch", "scale", "size:<handle id>", or ""
var handles: Array[Dictionary] = []  # the locked zone's size handles ({id, at, base, axis}); none for any other node
var _handle := {}  # the size handle held
var dragging := false
var pitch_axis := Vector3.RIGHT  # what the pitch ring turns about: the world's x, turned by the node's heading (place())
var _grab_at := Vector3.ZERO  # where the drag began, on its plane or axis
var _grab_origin := Vector3.ZERO
var _grab_angle := 0.0
var flat := false  # the locked node is a Node2D or a Control: the handles are window pixels round origin2
var origin2 := Vector2.ZERO
var _grab2 := Vector2.ZERO


static func colors() -> Dictionary:
	return {"x": T.RED, "y": T.GREEN, "z": T.CYAN, "xz": T.AMBER, "yaw": T.ROSE, "pitch": T.RED}


func place(view: Dictionary, at: Vector3, heading_deg := 0.0) -> void:
	## `heading_deg` is the node's yaw: the pitch ring stands across it, so a pitch tips the node the way it faces.
	## A held ring keeps the axis it was grabbed with.
	flat = false
	origin = at
	if not dragging:
		pitch_axis = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(heading_deg))
	arm = ARM_PX * Pick.metres_a_pixel(view, at)


func hover(view: Dictionary, mouse: Vector2) -> String:
	## The gizmo part under the mouse.
	if dragging:
		return part
	part = ""
	for h: Dictionary in handles:  # first: a zone was locked to be sized, and a face's handle can stand where the scale knob is
		if not behind(view, h.at) and mouse.distance_to(Pick.to_screen(view, h.at)) <= HANDLE_PX + 4.0:
			part = "size:" + String(h.id)
			return part
	if mouse.distance_to(knob(view)) <= KNOB_PX + 4.0:
		part = "scale"
		return part
	var best := GRAB_PX
	for key: String in AXES:
		var seg := segment(view, origin, origin + (AXES[key] as Vector3) * arm)
		if seg.size() == 2:
			var d := _to_segment(mouse, seg[0], seg[1])
			if d < best:
				best = d
				part = key
	var ring := circle(view, origin, arm * RING, 48)
	for i in ring.size() - 1:
		var d := _to_segment(mouse, ring[i], ring[i + 1])
		if d < best:
			best = d
			part = "yaw"
	ring = circle(view, origin, arm * RING, 48, pitch_axis)
	for i in ring.size() - 1:
		var d := _to_segment(mouse, ring[i], ring[i + 1])
		if d < best:
			best = d
			part = "pitch"
	if part == "":
		var quad := _square(view)
		if quad.size() == 4 and Geometry2D.is_point_in_polygon(mouse, quad):
			part = "xz"
	return part


func grab(view: Dictionary, mouse: Vector2) -> bool:
	if hover(view, mouse) == "":
		return false
	if part == "scale":
		dragging = true
		_grab2 = mouse
		return true
	if part.begins_with("size:"):
		for h: Dictionary in handles:
			if "size:" + String(h.id) == part:
				_handle = h.duplicate()
				dragging = true
				return true
		return false
	var at: Variant = _on_part(view, mouse)
	if at == null:
		return false
	dragging = true
	_grab_at = at
	_grab_origin = origin
	_grab_angle = _angle(_grab_at - origin)
	return true


func _angle(d: Vector3) -> float:
	## Where a point of the held ring is, as the turn about the ring's axis that brings it there: from +z about y for
	## yaw, from +y about pitch_axis for pitch.
	return atan2(d.dot(pitch_axis.cross(Vector3.UP)), d.y) if part == "pitch" else atan2(d.x, d.z)


func drag(view: Dictionary, mouse: Vector2) -> Dictionary:
	## The change since the grab: {move: Vector3} for an arrow or the square, {yaw_deg: float} for the
	## flat ring (a turn about the world's y), {pitch_deg: float} for the upright ring (about pitch_axis),
	## {size: handle id, extent: metres from the handle's base along its axis} for a zone's size handle.
	if part.begins_with("size:"):
		var far: Variant = along(view, mouse, _handle.base, _handle.axis)
		return {"size": String(_handle.id), "extent": float(far)} if far != null else {}
	var at: Variant = _on_part(view, mouse)
	if at == null:
		return {}
	var now: Vector3 = at
	if part == "yaw" or part == "pitch":
		return {part + "_deg": rad_to_deg(wrapf(_angle(now - _grab_origin) - _grab_angle, -PI, PI))}
	return {"move": now - _grab_at}


func release() -> void:
	dragging = false


## @handwave:ui-slot scale-knob — the gizmo's uniform scale knob (gold, up and right of the origin, 3D and 2D): a drag right or up grows the locked node, left or down shrinks it (scale_factor); the card's Size row (HandwaveUi) and the - = keys write the same `scale`
func knob(view: Dictionary = {}) -> Vector2:
	## The scale knob's centre in the window; far off when the origin is behind the camera, and for a zone that has
	## size handles (its size is its faces', not a scale).
	if flat:
		return origin2 + KNOB * ARM_PX
	if view.get("cam") == null or behind(view, origin) or not handles.is_empty():
		return Vector2.INF
	return Pick.to_screen(view, origin) + KNOB * ARM_PX


func scale_factor(mouse: Vector2) -> float:
	## What the size at the grab is multiplied by, for a held scale knob.
	var by := mouse - _grab2
	return maxf(pow(2.0, (by.x - by.y) / SCALE_PX), SCALE_MIN)


func _draw_knob(ci: CanvasItem, from: Vector2, at: Vector2, font: Font) -> void:
	if not at.is_finite():
		return
	var hot := part == "scale"
	ci.draw_dashed_line(from, at, Color(T.GOLD, 0.55), 1.0, 4.0)
	var box := Rect2(at - Vector2.ONE * KNOB_PX, Vector2.ONE * KNOB_PX * 2.0)
	ci.draw_rect(box, Color(T.GOLD, 1.0 if hot else 0.8))
	ci.draw_rect(box.grow(1.5 if hot else 0.5), Color(T.IVORY, 1.0 if hot else 0.6), false, 1.5)
	ci.draw_string(font, at + Vector2(KNOB_PX + 4.0, 4.0), "Size", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.GOLD)


# --- The 2D and UI handles: an X arrow, a Y arrow (down, as the canvas counts) and a box that drags both

func place2(at: Vector2) -> void:
	flat = true
	origin2 = at


func hover2(mouse: Vector2) -> String:
	## The 2D part under the mouse: "x", "y", "xy" or "".
	if dragging:
		return part
	part = ""
	if mouse.distance_to(knob()) <= KNOB_PX + 4.0:
		part = "scale"
	elif absf(mouse.x - origin2.x) <= BOX2 and absf(mouse.y - origin2.y) <= BOX2:
		part = "xy"
	elif _to_segment(mouse, origin2, origin2 + Vector2(ARM_PX, 0.0)) < GRAB_PX:
		part = "x"
	elif _to_segment(mouse, origin2, origin2 + Vector2(0.0, ARM_PX)) < GRAB_PX:
		part = "y"
	return part


func grab2(mouse: Vector2) -> bool:
	if hover2(mouse) == "":
		return false
	dragging = true
	_grab2 = mouse
	return true


func drag2(mouse: Vector2) -> Vector2:
	## The window-pixel move since the grab, held to the part's axis.
	var d := mouse - _grab2
	return Vector2(d.x, 0.0) if part == "x" else (Vector2(0.0, d.y) if part == "y" else d)


func draw2(ci: CanvasItem, font: Font) -> void:
	var tint := colors()
	var box := Rect2(origin2 - Vector2.ONE * BOX2, Vector2.ONE * BOX2 * 2.0)
	ci.draw_rect(box, Color(tint.xz, 0.5 if part == "xy" else 0.24))
	ci.draw_rect(box, Color(tint.xz, 0.9), false, 1.5)
	for key: String in ["x", "y"]:
		var along := Vector2.RIGHT if key == "x" else Vector2.DOWN
		var tip := origin2 + along * ARM_PX
		var c := Color(tint[key], 1.0)
		ci.draw_line(origin2 + along * BOX2, tip, c, 4.0 if part == key else 2.5, true)
		var side := Vector2(-along.y, along.x)
		fill(ci, PackedVector2Array([tip + along * 11.0, tip + side * 5.5, tip - side * 5.5]), c)
		ci.draw_string(font, tip + along * 14.0 + Vector2(-4, 5), key.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
	_draw_knob(ci, origin2, knob(), font)


func _on_part(view: Dictionary, mouse: Vector2) -> Variant:
	## The mouse ray's point on the held part: along its axis, or on the node's floor plane.
	var r := Pick.ray(view, mouse)
	var from: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var base := _grab_origin if dragging else origin
	if part == "xz" or part == "yaw":
		return Plane(Vector3.UP, base.y).intersects_ray(from, dir)
	if part == "pitch":  # seen edge-on the ring's plane meets the ray far off, or nowhere
		return Plane(pitch_axis, base.dot(pitch_axis)).intersects_ray(from, dir) if absf(dir.dot(pitch_axis)) >= EDGE_ON else null
	var axis: Vector3 = AXES[part]
	var far: Variant = along(view, mouse, base, axis)
	return base + axis * float(far) if far != null else null


static func along(view: Dictionary, mouse: Vector2, base: Vector3, axis: Vector3) -> Variant:
	## How far along `axis` from `base` the mouse points (metres, signed): its ray against the plane through the
	## axis that faces the camera most. null when the axis points at the camera.
	var r := Pick.ray(view, mouse)
	var dir: Vector3 = r[1]
	var n := axis.cross(dir).cross(axis)
	if n.length() < 0.0001:
		return null
	var hit: Variant = Plane(n.normalized(), base.dot(n.normalized())).intersects_ray(r[0], dir)
	if hit == null:
		return null
	return ((hit as Vector3) - base).dot(axis)


func _square(view: Dictionary) -> PackedVector2Array:
	var a := SQUARE.x * arm
	var b := SQUARE.y * arm
	var out := PackedVector2Array()
	for c: Vector3 in [Vector3(a, 0, a), Vector3(b, 0, a), Vector3(b, 0, b), Vector3(a, 0, b)]:
		if behind(view, origin + c):
			return PackedVector2Array()
		out.append(Pick.to_screen(view, origin + c))
	return out


func draw(ci: CanvasItem, view: Dictionary, font: Font) -> void:
	var tint := colors()
	var quad := _square(view)
	if quad.size() == 4:
		fill(ci, quad, Color(tint.xz, 0.5 if part == "xz" else 0.24))  # seen edge-on the square is a line: its outline alone
		quad.append(quad[0])
		if finite(quad):
			ci.draw_polyline(quad, Color(tint.xz, 0.9), 1.5, true)
	var ring := circle(view, origin, arm * RING, 48)
	if ring.size() > 1 and finite(ring):
		ci.draw_polyline(ring, Color(tint.yaw, 1.0 if part == "yaw" else 0.6), 3.0 if part == "yaw" else 2.0, true)
	ring = circle(view, origin, arm * RING, 48, pitch_axis)  # seen edge-on it is a line: a polyline, nothing to fill
	if ring.size() > 1 and finite(ring):
		ci.draw_polyline(ring, Color(tint.pitch, 1.0 if part == "pitch" else 0.6), 3.0 if part == "pitch" else 2.0, true)
	for key: String in AXES:
		var seg := segment(view, origin, origin + (AXES[key] as Vector3) * arm)
		if seg.size() != 2 or not finite(seg):
			continue
		var c := Color(tint[key], 1.0)
		var wide := 4.0 if part == key else 2.5
		if seg[1].distance_squared_to(seg[0]) < HEAD_PX2:  # the axis points at the camera or away from it: a dot, no head (it has no direction on screen)
			ci.draw_circle(seg[1], wide, c)
			continue
		ci.draw_line(seg[0], seg[1], c, wide, true)
		var along := (seg[1] - seg[0]).normalized()
		var side := Vector2(-along.y, along.x)
		fill(ci, PackedVector2Array([seg[1] + along * 11.0, seg[1] + side * 5.5, seg[1] - side * 5.5]), c)
		ci.draw_string(font, seg[1] + along * 14.0 + Vector2(-4, 5), key.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
	if not behind(view, origin):
		_draw_knob(ci, Pick.to_screen(view, origin), knob(view), font)
		ci.draw_circle(Pick.to_screen(view, origin), 4.0, T.IVORY)
	for h: Dictionary in handles:  ## @handwave:ui-slot zone-handles — a locked zone's size handles: a gold square on each side face and the top of a box, one on a sphere's equator; a drag moves that face (the one across stays) in steps of 0.25 m
		if behind(view, h.at):
			continue
		var hot := part == "size:" + String(h.id)
		var mid := Pick.to_screen(view, h.at)
		draw_segment(ci, view, h.base, h.at, Color(T.GOLD, 0.35), 1.0, 4.0)
		var box := Rect2(mid - Vector2.ONE * HANDLE_PX, Vector2.ONE * HANDLE_PX * 2.0).grow(1.5 if hot else 0.0)
		ci.draw_rect(box, Color(T.GOLD, 1.0 if hot else 0.85))
		ci.draw_rect(box, Color(T.INK if not hot else T.IVORY, 0.9), false, 1.5)


# --- World line work on a canvas (shared with the overlay)

static func finite(pts: PackedVector2Array) -> bool:
	for p: Vector2 in pts:
		if not p.is_finite():
			return false
	return true


static func fillable(pts: PackedVector2Array) -> bool:
	## A polygon the renderer can fill: three points or more, each finite, an area over FILL_AREA2 / 2 px², and one
	## the triangulator takes (not crossed over itself). A projected shape seen edge-on, or with a corner at the
	## camera, fails one of these; filling it logs "Invalid polygon data, triangulation failed".
	if pts.size() < 3 or not finite(pts):
		return false
	var area2 := 0.0
	for i in pts.size():
		area2 += pts[i].cross(pts[(i + 1) % pts.size()])
	return absf(area2) > FILL_AREA2 and not Geometry2D.triangulate_polygon(pts).is_empty()


static func fill(ci: CanvasItem, pts: PackedVector2Array, color: Color) -> bool:
	## draw_colored_polygon for a polygon that is fillable(); a sliver is left out (and counted). Every filled
	## polygon of the overlay goes through here.
	if not fillable(pts):
		slivers += 1
		return false
	fills += 1
	ci.draw_colored_polygon(pts, color)
	return true


static func behind(view: Dictionary, p: Vector3) -> bool:
	var cam: Camera3D = view.cam
	return (p - cam.global_position).dot(-cam.global_basis.z) < cam.near + 0.01


static func segment(view: Dictionary, a: Vector3, b: Vector3) -> PackedVector2Array:
	## A world segment as two window points, clipped at the camera's near plane; empty when all of it is behind.
	var cam: Camera3D = view.cam
	var fwd := -cam.global_basis.z
	var near := cam.near + 0.01
	var da := (a - cam.global_position).dot(fwd) - near
	var db := (b - cam.global_position).dot(fwd) - near
	if da < 0.0 and db < 0.0:
		return PackedVector2Array()
	if da < 0.0:
		a = a.lerp(b, da / (da - db))
	elif db < 0.0:
		b = b.lerp(a, db / (db - da))
	return PackedVector2Array([Pick.to_screen(view, a), Pick.to_screen(view, b)])


static func circle(view: Dictionary, center: Vector3, radius: float, steps := 64, axis := Vector3.UP) -> PackedVector2Array:
	## A ring round `axis` (flat on the floor, or upright round a level axis) as window points; empty when any of it
	## is behind the camera.
	var u := Vector3.RIGHT if axis.is_equal_approx(Vector3.UP) else Vector3.UP
	var v := u.cross(axis)
	var out := PackedVector2Array()
	for i in steps + 1:
		var a := TAU * i / steps
		var p := center + (u * cos(a) + v * sin(a)) * radius
		if behind(view, p):
			return PackedVector2Array()
		out.append(Pick.to_screen(view, p))
	return out


static func draw_segment(ci: CanvasItem, view: Dictionary, a: Vector3, b: Vector3, color: Color, width := 2.0, dash := 0.0) -> void:
	var seg := segment(view, a, b)
	if seg.size() != 2:
		return
	if dash > 0.0:
		ci.draw_dashed_line(seg[0], seg[1], color, width, dash, true, true)
	else:
		ci.draw_line(seg[0], seg[1], color, width, true)


static func draw_box(ci: CanvasItem, view: Dictionary, box: AABB, color: Color, width := 2.0) -> void:
	## A world box's 12 edges.
	for i in 8:
		for bit: int in [1, 2, 4]:
			if i & bit == 0:
				draw_segment(ci, view, box.get_endpoint(i), box.get_endpoint(i | bit), color, width)


static func draw_ring(ci: CanvasItem, view: Dictionary, center: Vector3, radius: float, color: Color, width := 2.0, dashed := false) -> void:
	## A flat ring on the floor, each piece clipped at the camera on its own (a wide pool goes behind the camera).
	var steps := clampi(int(radius * 28.0), 48, 160)
	steps += steps % 2
	for i in range(0, steps, 2 if dashed else 1):
		var a := TAU * i / steps
		var b := TAU * (i + 1) / steps
		draw_segment(ci, view, center + Vector3(cos(a), 0.0, sin(a)) * radius, center + Vector3(cos(b), 0.0, sin(b)) * radius, color, width)


static func _to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

extends RefCounted
## Handwave's picker: a world may have no colliders, so this is ray math over the visual nodes. It finds the live
## Camera3D (a SubViewport's, or the root viewport's), maps the mouse into it, and tests in two phases: AABB, then
## triangles / billboard texels / batch instances / light bulbs. No scene-tree writes. What the game knows better (its
## ground, its welded meshes) comes from the HandwaveAdapter.

const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")

const GROUP := &"handwave"  # our own gizmos, heat-map and added helpers: never candidates
const GONE := &"handwave_gone"  # on a MultiMeshInstance3D: {instance index: true} for each piece a patch hides or deletes
const LIGHT_RADIUS := 0.18  # a light's clickable bulb, m (or LIGHT_PX on screen, the larger)
const LIGHT_PX := 14.0
const LIGHT_WINS := 0.3  # a bulb wins against what is this near in front of it (a lamp in its glass)
const FADED := 0.5  # a cutaway faded past this is picked through

const OWN_SCRIPTS := "res://addons/handwave_gd/"
const MODE_SCAN := 400  # nodes find_view() looks at for a Node2D, when there is no camera
const ALPHA_2D := 0.1  # a 2D texel at or under this alpha is picked through
const TEXT_MOST := 48  # a UI hit's text snippet, characters
const DEEP_3D := 2  # canvas items are looked for this many Node3D levels down (a HUD under a 3D root), no further

static var _images := {}  # Texture2D id -> Image (or null), for the alpha test
static var _tris := {}  # Mesh id -> TriangleMesh (or null)
const IMAGES_MOST := 64  # textures kept for the alpha test and the matte inspector
static var _used_rects := {}  # "<Texture2D id>:<frame>" -> the frame's drawn part (Rect2)
static var casts := 0  # how many times cast() ran, and gather(): what an idle overlay must not add to
static var gathers := 0


## @handwave:sensor view — which viewport, camera and mode ("3d", "2d", "ui") Handwave works in; extend it in HandwaveAdapter.detect_view (add keys), not here.
static func find_view(tree: SceneTree) -> Dictionary:
	## The view to work in (HandwaveAdapter.detect_view): {viewport, cam, box (its container, or null), kind, host}, and
	## whatever the project's adapter adds. With no Camera3D (cam == null) it also holds "cam2d" (the viewport's
	## Camera2D, or null) and "mode": "2d" (a Camera2D, or a Node2D that shows) or "ui" (Controls only). A 3D view is
	## handed back as the adapter made it: mode_of() reads "3d" for it.
	var view := Adapter.active().detect_view(tree)
	if String(view.get("kind", "")) == "":
		view["kind"] = "scene"
	if view.get("cam") != null:
		return view
	var port := view.get("viewport") as Viewport
	var cam2d: Camera2D = port.get_camera_2d() if port != null else null
	view["cam2d"] = cam2d
	if not view.has("mode"):
		view["mode"] = "2d" if cam2d != null or (port != null and _has_node2d(port, [MODE_SCAN])) else "ui"
	return view


static func mode_of(view: Dictionary) -> String:
	## "3d", "2d" or "ui": what find_view() found.
	return String(view.get("mode", "3d" if view.get("cam") != null else "ui"))


static func _has_node2d(n: Node, budget: Array) -> bool:
	## A Node2D that shows, within the first MODE_SCAN nodes of the viewport's own canvas.
	for c: Node in n.get_children():
		budget[0] = int(budget[0]) - 1
		if int(budget[0]) < 0:
			return false
		if c is Viewport or c is Node3D or is_own(c):
			continue
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c is Node2D or _has_node2d(c, budget):
			return true
	return false


static func is_own(n: Node) -> bool:
	## The node is Handwave's (its HUD, a gizmo, a helper): in group "handwave", or run by a script of the addon.
	if n.is_in_group(GROUP):
		return true
	var script := n.get_script() as Script
	return script != null and script.resource_path.begins_with(OWN_SCRIPTS)


static func to_view(view: Dictionary, screen: Vector2) -> Vector2:
	## A window position, in the view's own viewport pixels.
	var box: Control = view.box
	if box == null:
		return screen
	return (screen - box.global_position) * Vector2((view.viewport as SubViewport).size) / box.size


static func to_screen(view: Dictionary, world: Vector3) -> Vector2:
	## A world point, as a window position (unclipped: ask behind() first).
	var cam: Camera3D = view.cam
	var p := cam.unproject_position(world)
	var box: Control = view.box
	if box == null:
		return p
	return box.global_position + p * box.size / Vector2((view.viewport as SubViewport).size)


static func screen_height(view: Dictionary) -> float:
	var box: Control = view.box
	return box.size.y if box != null else float((view.viewport as Viewport).get_visible_rect().size.y)


static func metres_a_pixel(view: Dictionary, at: Vector3) -> float:
	## How many metres one window pixel spans at `at`'s depth.
	var cam: Camera3D = view.cam
	var h := maxf(screen_height(view), 1.0)
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return cam.size / h
	var d := maxf((at - cam.global_position).dot(-cam.global_basis.z), 0.05)
	return 2.0 * d * tan(deg_to_rad(cam.fov) * 0.5) / h


static func ray(view: Dictionary, screen: Vector2) -> Array:
	## [from, dir] of the mouse ray in the view's world.
	var cam: Camera3D = view.cam
	var p := to_view(view, screen)
	return [cam.project_ray_origin(p), cam.project_ray_normal(p)]


## @handwave:sensor gather — the 3D candidates of a view (every VisualInstance3D, lights too); add nodes it cannot see through HandwaveAdapter.gather_extras.
static func gather(view: Dictionary) -> Array[Node3D]:
	## Every VisualInstance3D of the view's world (lights too), and every Area3D and Marker3D (the zones [4] Wire
	## shows: cast() passes them, a patch finds them by key), ours left out. Visibility is tested at pick time: a
	## hidden node, and one a patch deleted (it is hidden), stays a candidate here so the patch can find it and put it
	## back, and cast() passes through it.
	gathers += 1
	var out: Array[Node3D] = []
	_gather(view.viewport, out)
	for extra in Adapter.active().gather_extras(view):  # untyped: a game's own list may still hold a node it freed
		if is_instance_valid(extra) and not (extra in out):
			out.append(extra)
	return out


static func _gather(n: Node, out: Array[Node3D]) -> void:
	for c: Node in n.get_children():
		if c is Viewport or c.is_in_group(GROUP):
			continue
		if c is VisualInstance3D or c is Area3D or c is Marker3D:  # a zone and a point too: no ray meets them here, but a patch names them by key
			out.append(c)
		_gather(c, out)


## @handwave:sensor cast — every 3D hit along a ray (mesh triangles, billboard texels, batch instances, light bulbs); a new node type gets a branch and a _<kind>_hit() here.
static func cast(view: Dictionary, nodes: Array[Node3D], from: Vector3, dir: Vector3, opts := {}) -> Array[Dictionary]:
	## Every hit along the ray, nearest first: {node, kind, t, sort, pos, normal, index, of, xf, uv}. opts: lights (true),
	## boards (true: sprites and cards), shadow (false: only shadow casters), exclude (a node whose subtree is skipped),
	## max_t (INF).
	casts += 1
	var hits: Array[Dictionary] = []
	var want_lights: bool = opts.get("lights", true)
	var want_boards: bool = opts.get("boards", true)
	var shadow: bool = opts.get("shadow", false)
	var max_t: float = opts.get("max_t", INF)
	var skip_raw: Variant = opts.get("exclude")
	var skip: Node = skip_raw as Node if is_instance_valid(skip_raw) else null  # freed since it was named: nothing is left to skip
	for raw in nodes:  # untyped: a scene change may have freed one, and it is tested before it is a Node3D
		if not is_instance_valid(raw):
			continue
		var n := raw as Node3D
		if n == null or not n.is_visible_in_tree():
			continue
		if skip != null and (n == skip or skip.is_ancestor_of(n)):
			continue
		var hit := {}
		if n is Light3D:
			if want_lights and (n is OmniLight3D or n is SpotLight3D):
				hit = _light_hit(view, n, from, dir)
		elif n is GeometryInstance3D:
			var g := n as GeometryInstance3D
			if g.transparency > FADED or (shadow and g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF):
				continue
			if not shadow and g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				continue  # a wall the game cut away: it draws nothing, it only casts its shadow
			if n is Sprite3D:
				if want_boards:
					hit = _sprite_hit(view, n, from, dir)
			elif n is MeshInstance3D:
				var mi := n as MeshInstance3D
				if mi.mesh == null:
					continue
				var board := card_material(mi)
				if board != null:
					if want_boards:
						hit = _card_hit(view, mi, board, from, dir)
				else:
					hit = _mesh_hit(mi.mesh, mi.global_transform, from, dir)
					if not hit.is_empty():
						hit.kind = "mesh"
						Adapter.active().refine_hit(hit, mi)  # a welded mesh: the game names the piece
			elif n is MultiMeshInstance3D:
				hit = _batch_hit(n, from, dir)
		if hit.is_empty() or float(hit.t) <= 0.0 or float(hit.t) > max_t:
			continue
		hit.node = n
		if not hit.has("sort"):
			hit.sort = hit.t
		hits.append(hit)
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.sort) < float(b.sort))
	return hits


static func _light_hit(view: Dictionary, l: Light3D, from: Vector3, dir: Vector3) -> Dictionary:
	var c := l.global_position
	var r := maxf(LIGHT_RADIUS, LIGHT_PX * metres_a_pixel(view, c))
	var oc := from - c
	var b := oc.dot(dir)
	var disc := b * b - (oc.dot(oc) - r * r)
	if disc < 0.0:
		return {}
	var t := -b - sqrt(disc)
	if t <= 0.0:
		return {}
	var pos := from + dir * t
	return {"kind": "light", "t": t, "sort": t - LIGHT_WINS, "pos": c, "normal": (pos - c).normalized()}


static func _mesh_hit(mesh: Mesh, xf: Transform3D, from: Vector3, dir: Vector3) -> Dictionary:
	## Ray against one mesh at `xf`: its AABB first, then the box's face (a BoxMesh is its AABB) or its triangles.
	if is_zero_approx(xf.basis.determinant()):
		return {}
	var inv := xf.affine_inverse()
	var lo := inv * from
	var ld := inv.basis * dir
	var box := mesh.get_aabb().grow(0.004)
	var inside := box.has_point(lo)
	var entry: Variant = null if inside else box.intersects_ray(lo, ld)
	if not inside and entry == null:
		return {}
	var lp: Vector3
	var ln: Vector3
	var face := -1
	if mesh is BoxMesh:
		if inside:
			return {}
		lp = entry
		var rel := (lp - box.get_center()) / (box.size * 0.5)
		var axis := rel.abs().max_axis_index()
		ln = Vector3.ZERO
		ln[axis] = signf(rel[axis])
	else:
		var tm := _triangles(mesh)
		if tm == null:
			return {}
		var got: Dictionary = tm.intersect_ray(lo, ld.normalized())
		if got.is_empty():
			return {}
		lp = got.position
		ln = got.normal
		face = int(got.face_index)
	var pos := xf * lp
	var normal := (xf.basis.inverse().transposed() * ln).normalized()
	if normal.dot(dir) > 0.0:
		normal = -normal
	return {"t": (pos - from).dot(dir), "pos": pos, "normal": normal, "face": face}


static func _triangles(mesh: Mesh) -> TriangleMesh:
	var id := mesh.get_instance_id()
	if not _tris.has(id):
		_tris[id] = mesh.generate_triangle_mesh()
	return _tris[id]


static func _batch_hit(mmi: MultiMeshInstance3D, from: Vector3, dir: Vector3) -> Dictionary:
	var mm := mmi.multimesh
	if mm == null or mm.mesh == null:
		return {}
	var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	var whole := mmi.global_transform  # no whole-batch box first: a headless run has none, and a row is a few hundred boxes
	var best := {}
	var gone: Dictionary = mmi.get_meta(GONE, {})
	for i in count:
		if gone.has(i):  # a piece a patch deleted or hid: no ray meets it
			continue
		var xf := whole * mm.get_instance_transform(i)
		var hit := _mesh_hit(mm.mesh, xf, from, dir)
		if not hit.is_empty() and float(hit.t) > 0.0 and (best.is_empty() or float(hit.t) < float(best.t)):
			best = hit
			best.index = i
			best.xf = xf
	if not best.is_empty():
		best.kind = "batch"
		best.of = count
	return best


static func card_material(mi: MeshInstance3D) -> BaseMaterial3D:
	## The material of a billboard card (a QuadMesh that faces the camera), or null for a plain mesh.
	if not (mi.mesh is QuadMesh):
		return null
	var m := mi.material_override
	if m == null and mi.get_surface_override_material_count() > 0:
		m = mi.get_surface_override_material(0)
	if m == null:
		m = mi.mesh.surface_get_material(0)
	var b := m as BaseMaterial3D
	return b if b != null and b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED else null


static func board_axes(view: Dictionary, mode: int, basis: Basis) -> Array:
	## [right, up] (unit) of a billboard in the view: fixed-Y, the camera's plane, or the node's own.
	var cam: Camera3D = view.cam
	if mode == BaseMaterial3D.BILLBOARD_FIXED_Y:
		var right := Vector3.UP.cross(cam.global_basis.z)
		return [right.normalized() if right.length() > 0.001 else cam.global_basis.x, Vector3.UP]
	if mode == BaseMaterial3D.BILLBOARD_ENABLED:
		return [cam.global_basis.x.normalized(), cam.global_basis.y.normalized()]
	return [basis.x.normalized(), basis.y.normalized()]


static func sprite_rect(s: Sprite3D, tight := false) -> Rect2:
	## The sprite's frame in its own metres (x right, y up), before the node's scale. `tight`: only the texels drawn in it.
	var frame := sprite_frame(s)
	var size := frame.size
	var at := s.offset - (size * 0.5 if s.centered else Vector2.ZERO)
	if tight:
		var used := _used(s.texture, frame)
		if used.size.x > 0.0:  # texels run down, metres run up
			at += Vector2(used.position.x, size.y - used.end.y)
			size = used.size
	return Rect2(at * s.pixel_size, size * s.pixel_size)


static func _used(tex: Texture2D, frame: Rect2) -> Rect2:
	## The part of a frame that has any texel drawn, in the frame's own texels.
	var key := "%d:%s" % [tex.get_instance_id(), frame]
	if not _used_rects.has(key):
		var img := image_of(tex)
		_used_rects[key] = Rect2(img.get_region(Rect2i(frame)).get_used_rect()) if img != null else Rect2()
	return _used_rects[key]


static func sprite_frame(s: Sprite3D) -> Rect2:
	## The texels the sprite shows: its region_rect, or its frame of the hframes x vframes sheet.
	if s.texture == null:
		return Rect2()
	if s.region_enabled:
		return s.region_rect
	var size := Vector2(s.texture.get_size()) / Vector2(maxi(s.hframes, 1), maxi(s.vframes, 1))
	return Rect2(Vector2(s.frame % maxi(s.hframes, 1), s.frame / maxi(s.hframes, 1)) * size, size)


static func _sprite_hit(view: Dictionary, s: Sprite3D, from: Vector3, dir: Vector3) -> Dictionary:
	if s.texture == null:
		return {}
	var axes := board_axes(view, s.billboard, s.global_basis)
	var hit := _board_hit(s.global_position, axes[0], axes[1], s.global_basis.get_scale(), sprite_rect(s), from, dir)
	if hit.is_empty():
		return {}
	var uv: Vector2 = hit.uv
	if s.flip_h:
		uv.x = 1.0 - uv.x
	if s.flip_v:
		uv.y = 1.0 - uv.y
	var frame := sprite_frame(s)
	if not opaque_at(s.texture, frame.position + uv * frame.size):
		return {}
	hit.kind = "sprite"
	return hit


static func _card_hit(view: Dictionary, mi: MeshInstance3D, m: BaseMaterial3D, from: Vector3, dir: Vector3) -> Dictionary:
	var quad := mi.mesh as QuadMesh
	var axes := board_axes(view, m.billboard_mode, mi.global_basis)
	var rect := Rect2(Vector2(quad.center_offset.x, quad.center_offset.y) - quad.size * 0.5, quad.size)
	var hit := _board_hit(mi.global_position, axes[0], axes[1], mi.global_basis.get_scale(), rect, from, dir)
	if hit.is_empty():
		return {}
	var tex := m.albedo_texture
	if tex != null and not opaque_at(tex, (hit.uv as Vector2) * Vector2(tex.get_size())):
		return {}
	hit.kind = "card"
	return hit


static func _board_hit(origin: Vector3, right: Vector3, up: Vector3, scale: Vector3, rect: Rect2, from: Vector3, dir: Vector3) -> Dictionary:
	## Ray against a billboard's plane. uv is from the frame's top-left, 0 to 1.
	var n := right.cross(up).normalized()
	var facing := dir.dot(n)
	if absf(facing) < 0.0001 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return {}
	var t := (origin - from).dot(n) / facing
	if t <= 0.0:
		return {}
	var pos := from + dir * t
	var local := Vector2((pos - origin).dot(right) / maxf(absf(scale.x), 0.0001), (pos - origin).dot(up) / maxf(absf(scale.y), 0.0001))
	var uv := Vector2((local.x - rect.position.x) / rect.size.x, 1.0 - (local.y - rect.position.y) / rect.size.y)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return {}
	return {"t": t, "pos": pos, "normal": n if facing < 0.0 else -n, "uv": uv}


## @handwave:sensor image_of — a texture's CPU image, cached, for alpha tests and the loupe; change IMAGES_MOST to keep more.
static func image_of(tex: Texture2D) -> Image:
	## The texture's texels on the CPU (decompressed), or null when they cannot be read. Kept for IMAGES_MOST textures.
	if tex == null:
		return null
	var id := tex.get_instance_id()
	if not _images.has(id):
		if _images.size() >= IMAGES_MOST:
			_images.clear()
			_used_rects.clear()
		var image := tex.get_image()
		if image != null and image.is_compressed():
			if image.decompress() != OK:
				image = null
		_images[id] = image
	return _images[id]


static func opaque_at(tex: Texture2D, texel: Vector2) -> bool:
	## The texture's alpha at a texel is over 0.5. No image to read: opaque.
	var img := image_of(tex)
	if img == null or img.is_empty():
		return true
	var x := clampi(int(texel.x), 0, img.get_width() - 1)
	var y := clampi(int(texel.y), 0, img.get_height() - 1)
	return img.get_pixel(x, y).a > 0.5


static func floor_y(view: Dictionary, x: float, z: float, fallback := 0.0) -> float:
	## The walkable ground's height, by the game's rule (HandwaveAdapter.ground_height), else `fallback`.
	return Adapter.active().ground_height(view, x, z, fallback)


## @handwave:sensor floor_hit — where a ray meets bare ground; the ground's height comes from HandwaveAdapter.ground_height and ground_base.
static func floor_hit(view: Dictionary, from: Vector3, dir: Vector3) -> Dictionary:
	## Where the ray meets the ground when it met nothing else, so a pin can land on bare floor.
	if absf(dir.y) < 0.0001:
		return {}
	var y := Adapter.active().ground_base(view)
	var pos := Vector3.ZERO
	for i in 3:
		var t := (y - from.y) / dir.y
		if t <= 0.0:
			return {}
		pos = from + dir * t
		var ny := floor_y(view, pos.x, pos.z, y)
		if absf(ny - y) < 0.001:
			break
		y = ny
	return {"kind": "floor", "node": null, "t": (pos - from).dot(dir), "sort": (pos - from).dot(dir), "pos": pos, "normal": Vector3.UP}


## @handwave:sensor bounds — a node's world box from its meshes, sprites and batches; add a visual type in _bounds().
static func bounds(n: Node3D) -> AABB:
	## A node's world box: its meshes, sprites and batches, its children's too; a light or an empty node gets a small one.
	var acc := [AABB(), false]
	_bounds(n, acc)
	if not acc[1]:
		return AABB(n.global_position - Vector3.ONE * 0.15, Vector3.ONE * 0.3)
	return acc[0]


static func _bounds(n: Node, acc: Array) -> void:
	if n.is_in_group(GROUP):
		return
	var box := AABB()
	var has := false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		box = (n as MeshInstance3D).global_transform * (n as MeshInstance3D).mesh.get_aabb()
		has = true
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null and (n as MultiMeshInstance3D).multimesh.mesh != null:
		var mm := (n as MultiMeshInstance3D).multimesh
		var one := mm.mesh.get_aabb()
		var gone: Dictionary = n.get_meta(GONE, {})
		for i in mm.instance_count:
			if gone.has(i):  # a piece a patch deleted or hid has no box
				continue
			var part := (n as MultiMeshInstance3D).global_transform * mm.get_instance_transform(i) * one
			box = part if not has else box.merge(part)
			has = true
	elif n is Sprite3D and (n as Sprite3D).texture != null:
		var s := n as Sprite3D
		var r := sprite_rect(s, true)
		var sc := s.global_basis.get_scale()
		var half := maxf(absf(r.position.x), absf(r.end.x)) * absf(sc.x)  # a card: as wide as its frame, thin
		box = AABB(s.global_position + Vector3(-half, r.position.y * sc.y, -0.04), Vector3(half * 2.0, r.size.y * sc.y, 0.08))
		has = true
	if has:
		acc[0] = box if not acc[1] else (acc[0] as AABB).merge(box)
		acc[1] = true
	for c: Node in n.get_children():
		_bounds(c, acc)


# --- 2D and UI: the canvas under a window position (no physics, no input events: transforms and texels)

static func from_view(view: Dictionary, p: Vector2) -> Vector2:
	## The view's own viewport pixels, as a window position (to_view's inverse).
	var box := view.get("box") as Control
	if box == null:
		return p
	return box.global_position + p * box.size / Vector2((view.viewport as SubViewport).size)


static func to_canvas(view: Dictionary, screen: Vector2) -> Vector2:
	## A window position in the view's 2D world: through the box, then the viewport's canvas transform (its Camera2D).
	return (view.viewport as Viewport).get_canvas_transform().affine_inverse() * to_view(view, screen)


static func canvas_to_screen(view: Dictionary, pos2d: Vector2) -> Vector2:
	## A 2D world point, as a window position.
	return from_view(view, (view.viewport as Viewport).get_canvas_transform() * pos2d)


static func alpha_at(tex: Texture2D, texel: Vector2) -> float:
	## The texture's alpha at a texel. No image to read: 1.
	var img := image_of(tex)
	if img == null or img.is_empty():
		return 1.0
	return img.get_pixel(clampi(int(texel.x), 0, img.get_width() - 1), clampi(int(texel.y), 0, img.get_height() - 1)).a


static func canvas_z(ci: CanvasItem) -> int:
	## The z a canvas item is drawn at: its own, plus its parents' while it is relative.
	var z := ci.z_index
	var up := ci
	while up.z_as_relative and up.get_parent() is CanvasItem:
		up = up.get_parent()
		z += up.z_index
	return z


static func canvas_subject(n: Node, stop: Node = null) -> Node:
	## The thing a canvas hit belongs to: the nearest scene instance it is inside (a widget, an enemy), else the node
	## itself. Never the running scene's root, `stop`, or a viewport.
	var scene: Node = n.get_tree().current_scene if n.is_inside_tree() else null
	var up := n
	while up != null and up != stop and up != scene and not (up is Viewport):
		if up.scene_file_path != "":
			return up
		up = up.get_parent()
	return n


static func ui_text(c: Control) -> String:
	## The words a Control shows (a Label's, a Button's, a LineEdit's text or its placeholder), cut to TEXT_MOST.
	var text := ""
	if c is RichTextLabel:
		text = (c as RichTextLabel).get_parsed_text()
	else:
		var got: Variant = c.get("text")
		text = String(got) if got is String or got is StringName else ""
		if text == "":
			var hint: Variant = c.get("placeholder_text")
			text = String(hint) if hint is String else ""
	text = text.strip_edges().replace("\n", " ")
	return text if text.length() <= TEXT_MOST else text.substr(0, TEXT_MOST - 1) + "…"


static func ui_texture(c: Control) -> Texture2D:
	## The picture a Control shows (a TextureRect's, a NinePatchRect's, a TextureButton's, a Button's icon), or null.
	for prop: String in ["texture", "texture_normal", "icon"]:
		var got: Variant = c.get(prop)
		if got is Texture2D:
			return got
	return null


static func ui_layout_only(c: Control) -> bool:
	## A node that only lays others out and draws nothing of its own: a bare Control, or a Container that is no panel.
	return c.get_class() == "Control" or (c is Container and not (c is PanelContainer))


static func ui_shows(c: Control) -> bool:
	## Worth a hit: anything that takes the mouse, and of the nodes that ignore it, those with a look (a panel, a
	## label, a picture). A layout node that ignores the mouse and shows no text and no texture is passed over.
	if c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return true
	return not ui_layout_only(c) or ui_text(c) != "" or ui_texture(c) != null


## @handwave:sensor pick_ui — every visible Control under a window position (class, anchors, size, text, rect); widen what counts in ui_shows(), ui_text() and ui_texture().
static func pick_ui(tree: SceneTree, screen: Vector2, skip_root: Node = null) -> Array[Dictionary]:
	## The Controls under a window position, the one meant first: by canvas layer (highest first), then the smallest,
	## then the last drawn. Each: {kind "ui", node, subject (canvas_subject), rect (in the window), screen, note, class,
	## anchors [left, top, right, bottom], size, text, layer, order, area, backdrop (a layout node: no look of its own)}.
	## Left out: `skip_root`'s subtree, Handwave's own nodes, hidden nodes, what a clip_contents parent cuts off, and
	## the nodes ui_shows() passes over. A SubViewportContainer's viewport is walked too, at its own scale.
	var found: Array[Dictionary] = []
	if tree == null or tree.root == null:
		return found
	_walk_ui(tree.root, screen, screen, Transform2D.IDENTITY, skip_root, 0, found, [0], 0)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.layer != b.layer:
			return int(a.layer) > int(b.layer)
		if not is_equal_approx(float(a.area), float(b.area)):
			return float(a.area) < float(b.area)
		return int(a.order) > int(b.order))
	return found


static func _walk_ui(n: Node, p: Vector2, screen: Vector2, to_window: Transform2D, skip: Node, layer: int, found: Array[Dictionary], counter: Array, deep: int) -> void:
	## `p`: the position in the pixels of the viewport `n` is in; `to_window` takes those pixels back to the window.
	for c: Node in n.get_children():
		if c == skip or is_own(c):
			continue
		var at := layer
		var point := p
		var out := to_window
		var under := deep
		if c is CanvasLayer:
			if not (c as CanvasLayer).visible:
				continue
			at = (c as CanvasLayer).layer
		elif c is SubViewport:
			var box := c.get_parent() as SubViewportContainer
			if box == null or not box.is_visible_in_tree() or box.size.x <= 0.0 or box.size.y <= 0.0:
				continue
			var box_xf := box.get_global_transform_with_canvas()
			if is_zero_approx(box_xf.determinant()):
				continue
			var local := box_xf.affine_inverse() * p
			if not Rect2(Vector2.ZERO, box.size).has_point(local):
				continue
			var ratio := box.size / Vector2((c as SubViewport).size)
			point = local / ratio
			out = to_window * box_xf * Transform2D(0.0, ratio, 0.0, Vector2.ZERO)
		elif c is Viewport:
			continue  # a Window: its own screen
		elif c is CanvasItem:
			if not (c as CanvasItem).visible:
				continue
			counter[0] = int(counter[0]) + 1
			var ctl := c as Control
			if ctl != null:
				var xf := ctl.get_global_transform_with_canvas()
				var inside := not is_zero_approx(xf.determinant()) and Rect2(Vector2.ZERO, ctl.size).has_point(xf.affine_inverse() * point)
				if not inside and ctl.clip_contents:
					continue  # its children are cut to it
				if inside and ui_shows(ctl):
					found.append(_ui_hit(ctl, out * xf, screen, at, int(counter[0])))
		elif c is Node3D:
			under += 1
			if under > DEEP_3D:
				continue
		_walk_ui(c, point, screen, out, skip, at, found, counter, under)


static func _ui_hit(c: Control, xf: Transform2D, screen: Vector2, layer: int, order: int) -> Dictionary:
	var rect := xf * Rect2(Vector2.ZERO, c.size)
	var text := ui_text(c)
	var anchors := [c.anchor_left, c.anchor_top, c.anchor_right, c.anchor_bottom]
	var note := "%s%s  %d x %d  anchors %s,%s,%s,%s" % [c.get_class(), " \"%s\"" % text if text != "" else "", roundi(c.size.x), roundi(c.size.y),
			_short(c.anchor_left), _short(c.anchor_top), _short(c.anchor_right), _short(c.anchor_bottom)]
	return {"kind": "ui", "node": c, "subject": canvas_subject(c), "rect": rect, "screen": screen, "note": note, "class": c.get_class(),
			"anchors": anchors, "size": c.size, "text": text, "layer": layer, "order": order, "area": rect.get_area(),
			"backdrop": ui_layout_only(c) and text == "" and ui_texture(c) == null}


static func _short(v: float) -> String:
	return str(snappedf(v, 0.01))


## @handwave:sensor pick_2d — the Sprite2D, AnimatedSprite2D, TileMapLayer cell, Polygon2D or PointLight2D under a window position, with its 2D world point; add a node type in _hit_2d().
static func pick_2d(view: Dictionary, screen: Vector2, skip_root: Node = null) -> Array[Dictionary]:
	## The 2D things of the view's viewport under a window position, the front one first: by canvas layer, then z, then
	## tree order. The position goes through the view's box and each item's own canvas transform (so a Camera2D, a
	## CanvasLayer and a ParallaxBackground are respected); a sprite is hit only on a texel that shows. Each: {kind
	## ("sprite2d", "tile2d", "light2d", "canvas2d"), node, subject (canvas_subject), pos2d (the point in the item's
	## 2D world), rect (its bounds in the window), note, screen, local, z, layer, order}; a tile adds cell, source and
	## atlas; a sprite adds uv. Left out: `skip_root`'s subtree, Handwave's own nodes, hidden nodes, other viewports.
	var found: Array[Dictionary] = []
	var port := view.get("viewport") as Viewport
	if port == null or not is_instance_valid(port):
		return found
	_walk_2d(port, view, to_view(view, screen), screen, skip_root, 0, found, [0], 0)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.layer != b.layer:
			return int(a.layer) > int(b.layer)
		if a.z != b.z:
			return int(a.z) > int(b.z)
		return int(a.order) > int(b.order))
	return found


static func _walk_2d(n: Node, view: Dictionary, p: Vector2, screen: Vector2, skip: Node, layer: int, found: Array[Dictionary], counter: Array, deep: int) -> void:
	for c: Node in n.get_children():
		if c == skip or c is Viewport or is_own(c):
			continue
		var at := layer
		var under := deep
		if c is CanvasLayer:
			if not (c as CanvasLayer).visible:
				continue
			at = (c as CanvasLayer).layer
		elif c is CanvasItem:
			if not (c as CanvasItem).visible:
				continue
			counter[0] = int(counter[0]) + 1
			if c is Node2D:
				var hit := _hit_2d(c, p)
				if not hit.is_empty():
					var port_rect: Rect2 = hit.rect
					hit.rect = Rect2(from_view(view, port_rect.position), from_view(view, port_rect.end) - from_view(view, port_rect.position))
					hit.node = c
					hit.subject = canvas_subject(c, view.get("host"))
					hit.screen = screen
					hit.z = canvas_z(c)
					hit.layer = at
					hit.order = int(counter[0])
					found.append(hit)
		elif c is Node3D:
			under += 1
			if under > DEEP_3D:
				continue
		_walk_2d(c, view, p, screen, skip, at, found, counter, under)


static func _hit_2d(n: Node2D, p: Vector2) -> Dictionary:
	## One Node2D against a position in its viewport's pixels: {kind, pos2d, local, rect (viewport pixels), note, ...}
	## or {}. A new 2D node type gets its branch here.
	var xf := n.get_global_transform_with_canvas()
	if is_zero_approx(xf.determinant()):
		return {}
	var local := xf.affine_inverse() * p
	var out := {}
	if n is Sprite2D:
		var s := n as Sprite2D
		if s.texture == null:
			return {}
		var rect := s.get_rect()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0 or not rect.has_point(local):
			return {}
		var uv := (local - rect.position) / rect.size
		if s.flip_h:
			uv.x = 1.0 - uv.x
		if s.flip_v:
			uv.y = 1.0 - uv.y
		var size := Vector2(s.texture.get_size()) / Vector2(maxi(s.hframes, 1), maxi(s.vframes, 1))
		var frame := s.region_rect if s.region_enabled else Rect2(Vector2(s.frame_coords) * size, size)
		if alpha_at(s.texture, frame.position + uv * frame.size) <= ALPHA_2D:
			return {}
		out = {"kind": "sprite2d", "rect": xf * rect, "uv": uv, "note": "%s  frame %d/%d  z %d" % [_tex_name(s.texture), s.frame,
				maxi(s.hframes, 1) * maxi(s.vframes, 1), canvas_z(s)]}
	elif n is AnimatedSprite2D:
		var a := n as AnimatedSprite2D
		if a.sprite_frames == null or not a.sprite_frames.has_animation(a.animation):
			return {}
		var tex := a.sprite_frames.get_frame_texture(a.animation, a.frame)
		if tex == null:
			return {}
		var size := Vector2(tex.get_size())
		var rect := Rect2(a.offset - (size * 0.5 if a.centered else Vector2.ZERO), size)
		if size.x <= 0.0 or size.y <= 0.0 or not rect.has_point(local):
			return {}
		var uv := (local - rect.position) / rect.size
		if a.flip_h:
			uv.x = 1.0 - uv.x
		if a.flip_v:
			uv.y = 1.0 - uv.y
		if alpha_at(tex, uv * size) <= ALPHA_2D:
			return {}
		out = {"kind": "sprite2d", "rect": xf * rect, "uv": uv, "note": "anim %s  frame %d/%d  z %d" % [a.animation, a.frame,
				a.sprite_frames.get_frame_count(a.animation), canvas_z(a)]}
	elif n is TileMapLayer:
		var t := n as TileMapLayer
		if not t.enabled or t.tile_set == null:
			return {}
		var cell := t.local_to_map(local)
		var source := t.get_cell_source_id(cell)
		if source < 0:
			return {}
		var tile := Vector2(t.tile_set.tile_size)
		var atlas := t.get_cell_atlas_coords(cell)
		out = {"kind": "tile2d", "rect": xf * Rect2(t.map_to_local(cell) - tile * 0.5, tile), "cell": cell, "source": source, "atlas": atlas,
				"note": "cell %d,%d  source %d  atlas %d,%d" % [cell.x, cell.y, source, atlas.x, atlas.y]}
	elif n is Polygon2D:
		var poly := n as Polygon2D
		if poly.polygon.size() < 3 or poly.color.a <= ALPHA_2D or not Geometry2D.is_point_in_polygon(local - poly.offset, poly.polygon):
			return {}
		var box := Rect2(poly.polygon[0], Vector2.ZERO)
		for point: Vector2 in poly.polygon:
			box = box.expand(point)
		box.position += poly.offset
		out = {"kind": "canvas2d", "rect": xf * box, "note": "polygon  %d points  #%s" % [poly.polygon.size(), poly.color.to_html(true)]}
	elif n is PointLight2D:
		var l := n as PointLight2D
		if p.distance_to(xf.origin) > LIGHT_PX:
			return {}
		out = {"kind": "light2d", "rect": Rect2(xf.origin - Vector2.ONE * LIGHT_PX, Vector2.ONE * LIGHT_PX * 2.0),
				"note": "energy %s  scale %s  #%s%s" % [_short(l.energy), _short(l.texture_scale), l.color.to_html(false), "" if l.enabled else "  off"]}
	else:
		return {}
	out.local = local
	out.pos2d = n.get_global_transform() * local
	return out


static func _tex_name(tex: Texture2D) -> String:
	return tex.resource_path.get_file() if tex.resource_path != "" else tex.get_class()


## @handwave:sensor pick_all — one stack for a window position: widgets, then 2D, then 3D, then the layout behind; reorder or filter the three pickers' hits here.
static func pick_all(tree: SceneTree, view: Dictionary, nodes: Array[Node3D], screen: Vector2, skip_root: Node = null) -> Array[Dictionary]:
	## Everything under a window position, the front first: pick_ui()'s widgets, pick_2d()'s canvas hits, cast()'s 3D
	## hits (when the view has a Camera3D), then the UI's backdrops (layout nodes with no look, which every click is
	## inside). The view's own box and what it is inside are not hits: they are the frame the world is drawn in.
	var out: Array[Dictionary] = []
	var behind: Array[Dictionary] = []
	var box := view.get("box") as Node
	for hit: Dictionary in pick_ui(tree, screen, skip_root):
		var node: Node = hit.node
		if box != null and (node == box or node.is_ancestor_of(box)):
			continue
		if bool(hit.backdrop):
			behind.append(hit)
		else:
			out.append(hit)
	out.append_array(pick_2d(view, screen, skip_root))
	var cam: Variant = view.get("cam")
	if cam != null and is_instance_valid(cam):
		var mouse := ray(view, screen)
		out.append_array(cast(view, nodes, mouse[0], mouse[1], {"exclude": skip_root} if skip_root != null else {}))
	out.append_array(behind)
	return out

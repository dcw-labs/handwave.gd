extends RefCounted
## Handwave's matte and sort inspector (v2), [A]: the texels under the cursor. It reads a 9 x 9 neighbourhood
## from the sprite's source Image at the exact texel the mouse is on (a Sprite3D or a billboard card in the 3D view; a
## Sprite2D, an AnimatedSprite2D or a TextureRect on the canvas; else the screen's own pixels), flags fringe texels,
## and says how the sprite is cut and where it sorts among the sprites under the same pixel.

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")

const N := 9  # the loupe's side, texels
const HALF := 4
const CLEAR := 0.02  # alpha at or under this is clear
const SOLID := 0.95  # alpha at or over this is solid
const DARK := 0.16  # a semi-clear texel this dark (its brightest channel) reads as a dark matte
const VIVID := 0.9  # or this saturated: a colour-key matte
const OUT := 0  # mask values: outside the frame
const PLAIN := 1
const FRINGE := 2  # 0.02 < alpha < 0.95 beside a clear texel, or with dark or vivid RGB: what shows as a halo
const LEAK := 3  # nearly clear (0 < alpha <= 0.02) with RGB in it: bleeds under linear filtering
const HINT := "Hover a 2D or 3D sprite to inspect edge pixels."  # shown while the loupe has no sprite to read


static func is_sprite(node: Variant) -> bool:
	## The node has a sprite's cutout for the loupe to read: a Sprite3D or an AnimatedSprite3D, a billboard card, a
	## Sprite2D, an AnimatedSprite2D or a TextureRect. A plain mesh, a light or a bare Control has none.
	if not is_instance_valid(node) or not (node is Node):
		return false
	return node is SpriteBase3D or node is Sprite2D or node is AnimatedSprite2D or node is TextureRect \
			or (node is MeshInstance3D and (node as MeshInstance3D).mesh != null and Pick.card_material(node) != null)


## @handwave:sensor sample_3d — the 9 x 9 texel loupe under a 3D sprite or billboard card: fringe and leak texels, the cut, the sort rank; add a 3D textured node type here.
static func sample_3d(view: Dictionary, target: Dictionary, stack: Array) -> Dictionary:
	## The loupe for a 3D hit (the overlay's target: {hit, node, ...}). {} when the hit is not a sprite or a card.
	## `stack` is every hit under the same pixel, nearest first, for the draw order.
	var hit: Dictionary = target.get("hit", {})
	var node := target.get("node") as Node3D if is_instance_valid(target.get("node")) else null
	if node == null or not hit.has("uv"):
		return {}
	var uv: Vector2 = hit.uv
	var out := {}
	if node is Sprite3D:
		var s := node as Sprite3D
		if s.texture == null:
			return {}
		if s.flip_h:
			uv.x = 1.0 - uv.x
		if s.flip_v:
			uv.y = 1.0 - uv.y
		var frame := Pick.sprite_frame(s)
		out = _read(s.texture, Rect2i(frame), uv)
		out.frame = s.frame
		out.frames = maxi(s.hframes, 1) * maxi(s.vframes, 1)
		out.sort = {"z_index": null, "sorting_offset": s.sorting_offset, "render_priority": s.render_priority}
		out.billboard = _billboard_name(s.billboard)
		out.alpha_cut = ["disabled", "discard", "opaque pre-pass", "hash"][clampi(s.alpha_cut, 0, 3)]
		out.threshold = s.alpha_scissor_threshold if s.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD else -1.0
		out.filter = _filter_name(s.texture_filter)
		out.modulate = s.modulate
		out.material = _material_name(s.material_override)
	elif node is MeshInstance3D:
		var mat := Pick.card_material(node)
		if mat == null or mat.albedo_texture == null:
			return {}
		out = _read(mat.albedo_texture, Rect2i(Vector2i.ZERO, Vector2i(mat.albedo_texture.get_size())), uv)
		out.frame = 0
		out.frames = 1
		out.sort = {"z_index": null, "sorting_offset": (node as MeshInstance3D).sorting_offset, "render_priority": mat.render_priority}
		out.billboard = _billboard_name(mat.billboard_mode)
		out.alpha_cut = ["disabled", "alpha", "scissor", "hash", "depth pre-pass"][clampi(mat.transparency, 0, 4)]
		out.threshold = mat.alpha_scissor_threshold if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else -1.0
		out.filter = _filter_name(mat.texture_filter)
		out.modulate = mat.albedo_color
		out.material = _material_name(mat)
	else:
		return {}
	out.dim = "3d"
	out.node = node
	out.name = label_of(node)
	out.merge(_rank_3d(view, node, stack))
	out.verdict = _verdict(out)
	return out


## @handwave:sensor sample_2d — the same loupe for a canvas item (Sprite2D, AnimatedSprite2D, TextureRect) at a window position; the texel lookup is texel_2d().
static func sample_2d(ci: CanvasItem, screen: Vector2) -> Dictionary:
	## The loupe for a canvas item at a window position. {} when the point is off it or it has no texture.
	var got := texel_2d(ci, screen)
	if got.is_empty():
		return {}
	var out := _read(got.texture, got.frame_rect, got.uv)
	out.dim = "2d"
	out.node = ci
	out.name = label_of(ci)
	out.frame = int(got.get("frame", 0))
	out.frames = int(got.get("frames", 1))
	out.sort = {"z_index": effective_z(ci), "sorting_offset": null, "render_priority": null, "layer": canvas_layer_of(ci)}
	out.billboard = "canvas"
	out.alpha_cut = "blend"
	out.threshold = -1.0
	out.filter = _canvas_filter(ci)
	out.modulate = ci.modulate * ci.self_modulate
	out.material = _material_name(ci.material)
	out.merge(_rank_2d(ci, screen))
	out.verdict = _verdict(out)
	return out


## @handwave:sensor sample_screen — the loupe on the window's own pixels, for anything with no texture to read (a Control, a shader, a 2D light's result).
static func sample_screen(frame: Image, screen: Vector2) -> Dictionary:
	## The loupe on the window's own pixels, for a Control that has no texture to read.
	if frame == null or frame.is_empty():
		return {}
	var uv := Vector2(screen.x / frame.get_width(), screen.y / frame.get_height())
	var out := _read_image(frame, Rect2i(Vector2i.ZERO, frame.get_size()), uv)
	out.merge({"dim": "screen", "node": null, "name": "screen", "path": "(the window's pixels)", "frame": 0, "frames": 1,
			"sort": {"z_index": null, "sorting_offset": null, "render_priority": null}, "billboard": "-", "alpha_cut": "-", "threshold": -1.0,
			"filter": "-", "modulate": Color.WHITE, "material": "-", "rank": 1, "of": 1, "order": [], "inverted": ""})
	out.verdict = "Screen pixels: what the renderer drew, after every blend."
	return out


static func _read(tex: Texture2D, frame: Rect2i, uv: Vector2) -> Dictionary:
	var img: Image
	var at := Vector2i.ZERO  # an AtlasTexture: its region's corner in the atlas
	var atlas := tex as AtlasTexture
	if atlas != null and atlas.atlas != null:
		img = Pick.image_of(atlas.atlas)
		at = Vector2i(atlas.region.position)
	else:
		img = Pick.image_of(tex)
	var out := _read_image(img, Rect2i(frame.position + at, frame.size), uv)
	out.path = tex.resource_path if tex.resource_path != "" else ("(%s, built in code)" % tex.get_class())
	return out


## @handwave:sensor _read_image — the texel classes of the loupe (plain, fringe, leak) and their thresholds CLEAR, SOLID, DARK, VIVID; tune what reads as a halo here.
static func _read_image(img: Image, frame: Rect2i, uv: Vector2) -> Dictionary:
	## The 9 x 9 block round the texel at `uv` of `frame`: {ok, grid, mask, texel (in the sheet), frame_texel, frame_rect,
	## uv, center, hex, rgba8, fringe, leak, semi, size}.
	var out := {"ok": false, "grid": PackedColorArray(), "mask": PackedByteArray(), "frame_rect": frame, "uv": uv, "texel": Vector2i.ZERO,
			"frame_texel": Vector2i.ZERO, "center": Color(0, 0, 0, 0), "hex": "", "rgba8": [0, 0, 0, 0], "fringe": 0, "leak": 0, "semi": 0,
			"size": Vector2i.ZERO, "unreadable": ""}
	if img == null or img.is_empty():
		out.unreadable = "texels unreadable: no CPU copy of this texture"
		return out
	var inner := frame.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if not inner.has_area():
		out.unreadable = "texels unreadable: the frame is outside the image"
		return out
	var local := Vector2i(clampi(int(uv.x * frame.size.x), 0, frame.size.x - 1), clampi(int(uv.y * frame.size.y), 0, frame.size.y - 1))
	var texel := frame.position + local
	var grid := PackedColorArray()
	var mask := PackedByteArray()
	grid.resize(N * N)
	mask.resize(N * N)
	for gy in N:
		for gx in N:
			var p := texel + Vector2i(gx - HALF, gy - HALF)
			var k := gy * N + gx
			if inner.has_point(p):
				grid[k] = img.get_pixelv(p)
				mask[k] = PLAIN
			else:
				grid[k] = Color(0, 0, 0, 0)
				mask[k] = OUT
	for gy in N:
		for gx in N:
			var k := gy * N + gx
			if mask[k] == OUT:
				continue
			var c := grid[k]
			if c.a > CLEAR and c.a < SOLID:
				out.semi = int(out.semi) + 1
				var edge := false
				for dy: int in [-1, 0, 1]:
					for dx: int in [-1, 0, 1]:
						var nx := gx + dx
						var ny := gy + dy
						if (dx != 0 or dy != 0) and nx >= 0 and nx < N and ny >= 0 and ny < N and mask[ny * N + nx] != OUT and grid[ny * N + nx].a <= CLEAR:
							edge = true
				if edge or maxf(c.r, maxf(c.g, c.b)) < DARK or c.s > VIVID:
					mask[k] = FRINGE
					out.fringe = int(out.fringe) + 1
			elif c.a > 0.0 and c.a <= CLEAR and maxf(c.r, maxf(c.g, c.b)) > 0.02:
				mask[k] = LEAK
				out.leak = int(out.leak) + 1
	var center := grid[HALF * N + HALF]
	out.ok = true
	out.grid = grid
	out.mask = mask
	out.texel = texel
	out.frame_texel = local
	out.center = center
	out.hex = "#" + center.to_html(true).to_upper()
	out.rgba8 = [center.r8, center.g8, center.b8, center.a8]
	out.size = img.get_size()
	return out


static func _verdict(m: Dictionary) -> String:
	## One line that names what the eye sees at this texel.
	if not bool(m.get("ok", false)):
		return String(m.get("unreadable", "texels unreadable"))
	var c: Color = m.center
	var cut: String = m.alpha_cut
	var line := ""
	var threshold := float(m.get("threshold", -1.0))
	if threshold >= 0.0:
		line = "alpha %.2f: %s the %.2f cut, so this texel is %s." % [c.a, "under" if c.a < threshold else "over", threshold, "not drawn" if c.a < threshold else "drawn solid"]
	elif cut in ["disabled", "blend", "alpha"]:
		line = "alpha %.2f: blended%s." % [c.a, ", no depth written: it sorts by distance" if m.dim == "3d" else ""]
	else:
		line = "alpha %.2f, cut: %s." % [c.a, cut]
	if int(m.fringe) > 0:
		line += " %d fringe texel%s here%s." % [m.fringe, "" if int(m.fringe) == 1 else "s", ": a halo under a linear filter" if String(m.filter).begins_with("linear") else ""]
	if int(m.leak) > 0:
		line += " %d near-clear texel%s hold colour (an alpha leak)." % [m.leak, "" if int(m.leak) == 1 else "s"]
	if String(m.get("inverted", "")) != "":
		line += " " + String(m.inverted)
	return line


# --- Draw order

static func _rank_3d(view: Dictionary, node: Node3D, stack: Array) -> Dictionary:
	## Where the sprite draws among the sprites and cards under the same pixel: {rank (1 = in front), of, order, inverted}.
	## The renderer sorts transparent things by render_priority, then by the camera's distance to their origin less
	## sorting_offset; a sprite cut by discard writes depth, so the depth test orders it.
	var cam: Camera3D = view.cam
	var rows: Array[Dictionary] = []
	for h: Dictionary in stack:
		var n := h.get("node") as Node3D
		if n == null or not (h.get("kind") in ["sprite", "card"]):
			continue
		var offset := 0.0
		var priority := 0
		var writes_depth := false
		if n is SpriteBase3D:
			offset = (n as SpriteBase3D).sorting_offset
			priority = (n as SpriteBase3D).render_priority
			writes_depth = (n as SpriteBase3D).alpha_cut != SpriteBase3D.ALPHA_CUT_DISABLED
		elif n is MeshInstance3D:
			offset = (n as MeshInstance3D).sorting_offset
			var m := Pick.card_material(n)
			priority = m.render_priority if m != null else 0
			writes_depth = m != null and m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA
		var depth := (n.global_position - cam.global_position).dot(-cam.global_basis.z) - offset
		rows.append({"node": n, "name": label_of(n), "t": float(h.t), "sort_depth": depth, "priority": priority, "depth_write": writes_depth})
	var drawn := rows.duplicate()
	drawn.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.priority) > int(b.priority) if a.priority != b.priority else float(a.sort_depth) < float(b.sort_depth))
	var rank := 1
	var inverted := ""
	for i in drawn.size():
		if drawn[i].node == node:
			rank = i + 1
	for i in rows.size():  # rows is nearest first by the ray: a pair the renderer orders the other way is a sort pop
		for j in range(i + 1, rows.size()):
			var near: Dictionary = rows[i]
			var far: Dictionary = rows[j]
			if (near.node == node or far.node == node) and not bool(near.depth_write) and not bool(far.depth_write) \
					and (int(far.priority) > int(near.priority) or int(far.priority) == int(near.priority) and float(far.sort_depth) < float(near.sort_depth)):
				inverted = "%s draws over %s but is %.2f m behind it here." % [far.name, near.name, float(far.t) - float(near.t)]
	var order: Array[String] = []
	for row: Dictionary in drawn:
		order.append(String(row.name))
	return {"rank": rank, "of": maxi(drawn.size(), 1), "order": order, "inverted": inverted}


static func _rank_2d(ci: CanvasItem, screen: Vector2) -> Dictionary:
	var root := ci.get_tree().root if ci.is_inside_tree() else null
	var under := stack_2d(root, screen) if root != null else []
	var order: Array[String] = []
	var rank := 1
	for i in under.size():
		order.append(label_of(under[i]))
		if under[i] == ci:
			rank = i + 1
	return {"rank": rank, "of": maxi(under.size(), 1), "order": order, "inverted": ""}


# --- 2D picking: which textured canvas item is under a window position

## @handwave:sensor texel_2d — which texel of a canvas item is under a window position: {texture, frame_rect, uv, frame, frames}; a new 2D textured type gets a branch here.
static func texel_2d(ci: CanvasItem, screen: Vector2) -> Dictionary:
	## {texture, frame_rect, uv, frame, frames} for the item's texel under the window position, or {}.
	if ci == null or not is_instance_valid(ci) or not ci.is_inside_tree():
		return {}
	var xf := ci.get_global_transform_with_canvas()
	if is_zero_approx(xf.determinant()):
		return {}
	var local := xf.affine_inverse() * screen
	if ci is Sprite2D:
		var s := ci as Sprite2D
		if s.texture == null:
			return {}
		var rect := s.get_rect()
		if not rect.has_point(local) or rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return {}
		var uv := (local - rect.position) / rect.size
		if s.flip_h:
			uv.x = 1.0 - uv.x
		if s.flip_v:
			uv.y = 1.0 - uv.y
		var size := Vector2(s.texture.get_size()) / Vector2(maxi(s.hframes, 1), maxi(s.vframes, 1))
		var frame := Rect2(Vector2(s.frame_coords) * size, size)
		if s.region_enabled:
			frame = s.region_rect
		return {"texture": s.texture, "frame_rect": Rect2i(frame), "uv": uv, "frame": s.frame, "frames": maxi(s.hframes, 1) * maxi(s.vframes, 1)}
	if ci is AnimatedSprite2D:
		var a := ci as AnimatedSprite2D
		if a.sprite_frames == null or not a.sprite_frames.has_animation(a.animation):
			return {}
		var tex := a.sprite_frames.get_frame_texture(a.animation, a.frame)
		if tex == null:
			return {}
		var size := Vector2(tex.get_size())
		var rect := Rect2(a.offset - (size * 0.5 if a.centered else Vector2.ZERO), size)
		if not rect.has_point(local):
			return {}
		var uv := (local - rect.position) / rect.size
		if a.flip_h:
			uv.x = 1.0 - uv.x
		if a.flip_v:
			uv.y = 1.0 - uv.y
		return {"texture": tex, "frame_rect": Rect2i(Vector2i.ZERO, Vector2i(size)), "uv": uv, "frame": a.frame,
				"frames": a.sprite_frames.get_frame_count(a.animation)}
	if ci is TextureRect:
		var t := ci as TextureRect
		if t.texture == null or not Rect2(Vector2.ZERO, t.size).has_point(local) or t.size.x <= 0.0 or t.size.y <= 0.0:
			return {}
		var tsize := Vector2(t.texture.get_size())
		var drawn := Rect2(Vector2.ZERO, t.size)  # where the texture is drawn in the control
		match t.stretch_mode:
			TextureRect.STRETCH_KEEP:
				drawn = Rect2(Vector2.ZERO, tsize)
			TextureRect.STRETCH_KEEP_CENTERED:
				drawn = Rect2((t.size - tsize) * 0.5, tsize)
			TextureRect.STRETCH_KEEP_ASPECT, TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
				var k := minf(t.size.x / tsize.x, t.size.y / tsize.y)
				drawn = Rect2((t.size - tsize * k) * 0.5 if t.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED else Vector2.ZERO, tsize * k)
			TextureRect.STRETCH_KEEP_ASPECT_COVERED:
				var k := maxf(t.size.x / tsize.x, t.size.y / tsize.y)
				drawn = Rect2((t.size - tsize * k) * 0.5, tsize * k)
		if not drawn.has_point(local):
			return {}
		var uv := (local - drawn.position) / drawn.size
		if t.stretch_mode == TextureRect.STRETCH_TILE:
			uv = Vector2(fposmod(local.x, tsize.x), fposmod(local.y, tsize.y)) / tsize
		if t.flip_h:
			uv.x = 1.0 - uv.x
		if t.flip_v:
			uv.y = 1.0 - uv.y
		return {"texture": t.texture, "frame_rect": Rect2i(Vector2i.ZERO, Vector2i(tsize)), "uv": uv, "frame": 0, "frames": 1}
	return {}


## @handwave:sensor stack_2d — every textured canvas item under a window position, front first (layer, z, tree order): the 2D draw order; which types count is in _walk_2d().
static func stack_2d(root: Node, screen: Vector2, skip: Node = null) -> Array:
	## Every Sprite2D, AnimatedSprite2D and TextureRect drawn at the window position with a texel that shows, front
	## first: by canvas layer, then z, then tree order. `skip`: a subtree left out (Handwave's own HUD).
	var found: Array = []  # [layer, z, order, item]
	var counter := [0]
	_walk_2d(root, screen, skip, 0, found, counter, 0)
	found.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return int(a[0]) > int(b[0])
		if a[1] != b[1]:
			return int(a[1]) > int(b[1])
		return int(a[2]) > int(b[2]))
	var out: Array = []
	for row: Array in found:
		out.append(row[3])
	return out


static func _walk_2d(n: Node, screen: Vector2, skip: Node, layer: int, found: Array, counter: Array, deep: int) -> void:
	## `deep`: how many Node3D parents are over `n`. A HUD often hangs under a 3D scene's root, so 3D nodes are walked
	## two levels down, and no further: a world's thousands of props hold no canvas.
	for c: Node in n.get_children():
		if c == skip:
			continue
		var at := layer
		var under := deep
		if c is CanvasLayer:
			if not (c as CanvasLayer).visible:
				continue
			at = (c as CanvasLayer).layer
		elif c is CanvasItem:
			var ci := c as CanvasItem
			if not ci.visible:
				continue
			counter[0] = int(counter[0]) + 1
			if (ci is Sprite2D or ci is AnimatedSprite2D or ci is TextureRect) and ci.modulate.a * ci.self_modulate.a > CLEAR:
				var got := texel_2d(ci, screen)
				if not got.is_empty():
					var frame: Rect2i = got.frame_rect
					var img := Pick.image_of(got.texture)
					var p := frame.position + Vector2i(Vector2(frame.size) * (got.uv as Vector2))
					var shows := img == null or img.is_empty() or (got.texture is AtlasTexture) \
							or img.get_pixel(clampi(p.x, 0, img.get_width() - 1), clampi(p.y, 0, img.get_height() - 1)).a > CLEAR
					if shows:
						found.append([at, effective_z(ci), counter[0], ci])
		elif c is SubViewport:
			continue  # another viewport: its items are not on this canvas
		elif c is Node3D:
			under += 1
			if under > 2:
				continue
		_walk_2d(c, screen, skip, at, found, counter, under)


static func effective_z(ci: CanvasItem) -> int:
	var z := ci.z_index
	var up := ci
	while up.z_as_relative and up.get_parent() is CanvasItem:
		up = up.get_parent()
		z += up.z_index
	return z


static func canvas_layer_of(n: Node) -> int:
	var up := n
	while up != null:
		if up is CanvasLayer:
			return (up as CanvasLayer).layer
		up = up.get_parent()
	return 0


# --- Names

static func label_of(n: Node) -> String:
	## What the node is called in the loupe: the game's name for it (HandwaveAdapter.actor_label), and for a node the
	## engine named ("@Sprite3D@12"), its texture's file name, else its class.
	var label := Adapter.active().actor_label(n)
	if not label.begins_with("@"):
		return label
	var tex: Texture2D = null
	if n is Sprite3D:
		tex = (n as Sprite3D).texture
	elif n is Sprite2D:
		tex = (n as Sprite2D).texture
	elif n is TextureRect:
		tex = (n as TextureRect).texture
	elif n is MeshInstance3D and Pick.card_material(n) != null:
		tex = Pick.card_material(n).albedo_texture
	return tex.resource_path.get_file().get_basename() if tex != null and tex.resource_path != "" else n.get_class()


static func _billboard_name(mode: int) -> String:
	return {BaseMaterial3D.BILLBOARD_DISABLED: "off", BaseMaterial3D.BILLBOARD_ENABLED: "full", BaseMaterial3D.BILLBOARD_FIXED_Y: "fixed-Y",
			BaseMaterial3D.BILLBOARD_PARTICLES: "particles"}.get(mode, "?")


static func _filter_name(f: int) -> String:
	return {BaseMaterial3D.TEXTURE_FILTER_NEAREST: "nearest", BaseMaterial3D.TEXTURE_FILTER_LINEAR: "linear",
			BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS: "nearest+mip", BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS: "linear+mip",
			BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC: "nearest+aniso",
			BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC: "linear+aniso"}.get(f, "?")


static func _canvas_filter(ci: CanvasItem) -> String:
	var up := ci
	while up != null:
		if up.texture_filter != CanvasItem.TEXTURE_FILTER_PARENT_NODE:
			return {CanvasItem.TEXTURE_FILTER_NEAREST: "nearest", CanvasItem.TEXTURE_FILTER_LINEAR: "linear",
					CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS: "nearest+mip", CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS: "linear+mip"}.get(up.texture_filter, "?")
		up = up.get_parent() as CanvasItem
	return "project default"


static func _material_name(m: Material) -> String:
	if m == null:
		return "none"
	var sm := m as ShaderMaterial
	if sm != null:
		return sm.shader.resource_path.get_file() if sm.shader != null and sm.shader.resource_path != "" else "ShaderMaterial"
	return m.get_class()


## @handwave:sensor for_pin — the loupe's reading as a pin's "alpha" block (plain JSON); add a field here for it to reach annotations.json.
static func for_pin(m: Dictionary) -> Dictionary:
	## The loupe's reading as a pin's "alpha" block: plain JSON values.
	if m.is_empty():
		return {}
	var c: Color = m.center
	var frame: Rect2i = m.frame_rect
	return {"dim": m.dim, "node": m.name, "texture": m.get("path", ""), "texel": [m.texel.x, m.texel.y], "frame_texel": [m.frame_texel.x, m.frame_texel.y],
			"frame_rect": [frame.position.x, frame.position.y, frame.size.x, frame.size.y], "frame": m.frame, "frames": m.frames,
			"uv": [snappedf(m.uv.x, 0.0001), snappedf(m.uv.y, 0.0001)], "rgba": [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001), snappedf(c.a, 0.001)],
			"rgba8": m.rgba8, "hex": m.hex, "fringe": m.fringe, "leak": m.leak, "semi": m.semi,
			"sort": {"z_index": m.sort.get("z_index"), "sorting_offset": m.sort.get("sorting_offset"), "render_priority": m.sort.get("render_priority"),
					"rank": m.rank, "of": m.of, "order": m.order},
			"cut": {"mode": m.alpha_cut, "threshold": m.threshold if float(m.threshold) >= 0.0 else null, "billboard": m.billboard,
					"filter": m.filter, "material": m.material},
			"verdict": m.verdict}

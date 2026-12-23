extends RefCounted
## Handwave's Dead-Zone Light Meter: why is this spot dark? For a point and a shading normal it works out each
## light's share with Godot 4's own falloff, against the normal the surface is really shaded with: a sprite's billboard
## normal, not the hit's. It ranks causes (behind the card, shadowed, out of range, weak); it is not a photometer: the
## numbers are "energy units", good for comparing spots and lights. Glow, fog and tonemap are not modelled.

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")

const WEAK := 0.15  # under this total a spot reads as weak
const DEAD := 0.005  # under this it gets no direct light at all
const BAR_MAX := 2.0  # the meter bar's full scale
const SPRITE_Y := 0.45  # where "as if a sprite stood here" is metered, over the floor
const LIGHTS_2D_MOST := 16  # 2D lights the renderer applies to one canvas item
const SUN_REACH := 40.0  # how far the shadow ray of a directional light looks
const HEAT_REACH := 12.0  # m over and under the heat-map's middle its floor is looked for
const HEAT_HEAD := 1.6  # m free over a floor before a figure can stand on it
const HEAT_RISE := 0.6  # m between two neighbour cells of one walk (a step, a ramp); more is another level


## @handwave:sensor shading — the normal a 3D surface, sprite or card is really lit with; teach it a sprite shader in HandwaveAdapter.sprite_shaders.
static func shading(view: Dictionary, n: Node3D, hit_normal: Vector3) -> Dictionary:
	## How the hit node is shaded: {normal, backlight, tag}. A sprite or a card: the billboard's normal (bent up when it
	## wears a shader the adapter knows, sprite_shaders()); a mesh: the surface's.
	var shaders := Adapter.active().sprite_shaders()
	var s := n as Sprite3D
	if s != null or (n is MeshInstance3D and Pick.card_material(n) != null):
		var flat := billboard_normal(view, s.billboard if s != null else Pick.card_material(n).billboard_mode, n)
		var mat := s.material_override as ShaderMaterial if s != null else null
		if mat != null and mat.shader != null and shaders.has(mat.shader.resource_path):
			var look: Array = shaders[mat.shader.resource_path]
			return {"normal": flat.lerp(Vector3.UP, float(look[0])).normalized(), "backlight": float(look[1]),
					"tag": String(look[2]) if look.size() > 2 else "bent %d%%↑" % roundi(float(look[0]) * 100.0)}
		return {"normal": flat, "backlight": 0.0, "tag": "billboard"}
	return {"normal": hit_normal, "backlight": 0.0, "tag": "surface"}


static func billboard_normal(view: Dictionary, mode: int, n: Node3D) -> Vector3:
	var cam: Camera3D = view.cam
	if mode == BaseMaterial3D.BILLBOARD_DISABLED and n != null:
		return n.global_basis.z.normalized()
	if mode == BaseMaterial3D.BILLBOARD_ENABLED:
		return cam.global_basis.z.normalized()
	var flat := Vector3(cam.global_basis.z.x, 0.0, cam.global_basis.z.z)
	return flat.normalized() if flat.length() > 0.001 else Vector3.BACK


static func sprite_shading(view: Dictionary, nodes: Array[Node3D]) -> Dictionary:
	## The shading "a sprite standing here" would get: the look of a known sprite shader when the scene's sprites wear
	## one, else a plain billboard.
	var shaders := Adapter.active().sprite_shaders()
	for raw in nodes:  # untyped, and tested before it is cast: a scene change may have freed one, and `as` is an error on it
		if not is_instance_valid(raw):
			continue
		var s := raw as Sprite3D
		if s != null and s.material_override is ShaderMaterial:
			var shader := (s.material_override as ShaderMaterial).shader
			if shader != null and shaders.has(shader.resource_path):
				var out := shading(view, s, Vector3.UP)
				out.tag = "as sprite"
				return out
	return {"normal": billboard_normal(view, BaseMaterial3D.BILLBOARD_FIXED_Y, null), "backlight": 0.0, "tag": "as sprite"}


static func omni_falloff(d: float, reach: float, decay: float) -> float:
	## Godot 4's omni and spot distance falloff.
	if d >= reach:
		return 0.0
	var nd := pow(d / reach, 4.0)
	return pow(maxf(1.0 - nd, 0.0), 2.0) * pow(maxf(d, 0.0001), -decay)


static func spot_cone(l: SpotLight3D, to_light: Vector3) -> float:
	## The spot's cone share at a point whose direction to the light is `to_light`: 0 outside the cone.
	var edge := cos(deg_to_rad(l.spot_angle))
	var c := (-to_light).dot(-l.global_basis.z.normalized())
	if c <= edge:
		return 0.0
	var rim := (1.0 - c) / maxf(1.0 - edge, 0.0001)
	return 1.0 - pow(rim, l.spot_angle_attenuation)


static func base_energy(l: Light3D) -> float:
	## A flickering light rewrites light_energy each frame from meta "energy": the meta is the real setting.
	return float(l.get_meta(&"energy", l.light_energy))


const FLICKER_GROUP := &"handwave_flicker"  # the lights flicker_tick() drives
const FLICKER_STYLES := ["candle", "torch", "lightning"]
const FLICKER_HZ := 8.0  # the Speed a light starts with


static func _hash01(n: float, seed: float) -> float:
	return fposmod(sin(n * 12.9898 + seed * 78.233) * 43758.5453, 1.0)


static func _noise(x: float, seed: float) -> float:
	## Smooth value noise in -1 .. 1.
	var i := floorf(x)
	var f := x - i
	return lerpf(_hash01(i, seed), _hash01(i + 1.0, seed), f * f * (3.0 - 2.0 * f)) * 2.0 - 1.0


## @handwave:action light_flicker — a light's flicker: flicker_factor() is what its energy is multiplied by at a time (candle: a slow sine breath; torch: two octaves of crackle; lightning: random flashes and short dropouts), set_flicker() arms a light from the patch's flicker / flicker_hz / flicker_style, flicker_tick() drives every armed light each frame. The base energy stays in meta "energy"; a game that ships the effect reads metadata handwave_flicker, handwave_flicker_hz and handwave_flicker_style and calls flicker_factor() or its own curve.
static func flicker_factor(style: String, amount: float, hz: float, t: float, seed := 0.0) -> float:
	## 1.0 at amount 0. Never below 0.
	if amount <= 0.0:
		return 1.0
	var x := t * hz
	match style:
		"torch":
			return maxf(1.0 + amount * (0.6 * _noise(x, seed) + 0.4 * _noise(x * 2.7, seed + 17.0)), 0.0)
		"lightning":
			var step := floorf(x)
			var roll := _hash01(step, seed)
			if roll > 0.84:  # a flash: bright at once, gone within the step
				return 1.0 + amount * 3.0 * (1.0 - (x - step)) * (0.5 + _hash01(step, seed + 5.0))
			if roll < 0.1:  # a micro-dropout
				return maxf(1.0 - amount, 0.0)
			return maxf(1.0 - amount * 0.12 * (0.5 + 0.5 * _noise(x * 3.0, seed)), 0.0)
	return maxf(1.0 + amount * 0.5 * (0.65 * sin(TAU * x * 0.25 + seed) + 0.35 * _noise(x * 0.6, seed)), 0.0)  # candle


static func set_flicker(l: Light3D, fields: Dictionary) -> void:
	## The patch's flicker fields onto a light, as metadata. A light with flicker > 0 keeps its base energy in meta
	## "energy" and joins FLICKER_GROUP; at 0 it leaves, and light_energy is the base again.
	if fields.get("flicker") != null:
		l.set_meta(&"handwave_flicker", clampf(float(fields.flicker), 0.0, 1.0))
	if fields.get("flicker_hz") != null:
		l.set_meta(&"handwave_flicker_hz", clampf(float(fields.flicker_hz), 0.1, 60.0))
	if fields.get("flicker_style") is String and String(fields.flicker_style) in FLICKER_STYLES:
		l.set_meta(&"handwave_flicker_style", String(fields.flicker_style))
	arm_flicker(l)


static func arm_flicker(l: Light3D) -> void:
	if float(l.get_meta(&"handwave_flicker", 0.0)) > 0.0:
		if not l.has_meta(&"energy"):
			l.set_meta(&"energy", l.light_energy)
			l.set_meta(&"handwave_energy_meta", true)  # the meta is ours: it goes when the flicker goes
		if not l.is_in_group(FLICKER_GROUP):
			l.add_to_group(FLICKER_GROUP)
	elif l.is_in_group(FLICKER_GROUP):
		l.remove_from_group(FLICKER_GROUP)
		l.light_energy = base_energy(l)
		if l.has_meta(&"handwave_energy_meta"):
			l.remove_meta(&"handwave_energy_meta")
			l.remove_meta(&"energy")


static func flicker_tick(tree: SceneTree, t: float) -> int:
	## Each armed light's light_energy for this frame. Only light_energy is written: never the meta, never the patch.
	var lights := tree.get_nodes_in_group(FLICKER_GROUP)
	for raw in lights:
		if not is_instance_valid(raw):
			continue
		var l := raw as Light3D
		if l != null:
			l.light_energy = base_energy(l) * flicker_factor(String(l.get_meta(&"handwave_flicker_style", "candle")),
					float(l.get_meta(&"handwave_flicker", 0.0)), float(l.get_meta(&"handwave_flicker_hz", FLICKER_HZ)), t, float(l.get_instance_id() % 997))
	return lights.size()


static func ambient(view: Dictionary) -> float:
	var env := environment(view)
	if env == null or env.ambient_light_source != Environment.AMBIENT_SOURCE_COLOR:
		return 0.0
	return env.ambient_light_color.get_luminance() * env.ambient_light_energy


static func environment(view: Dictionary) -> Environment:
	var port: Viewport = view.viewport
	var world := port.find_world_3d()
	if world != null and world.environment != null:
		return world.environment
	var cam: Camera3D = view.cam
	return cam.environment if cam != null else null


## @handwave:sensor measure — a 3D point's light: each Light3D's energy, distance, falloff, facing and shadow, with the cause ranked; a game's own lighter replaces it through HandwaveAdapter.measure_light.
static func measure(view: Dictionary, nodes: Array[Node3D], p: Vector3, shade: Dictionary, opts := {}, cast_shadows := true) -> Dictionary:
	## The meter's reading at `p`: {at, normal, tag, total, ambient, verdict, summary, lights (strongest first), model,
	## warning, shadows}. opts: shadows (true), exclude (the node metered, so it does not shadow itself), weak.
	## `cast_shadows` false is the quick reading for a hover: distance, falloff, cone and facing only, no ray cast at
	## all, so a shadowed spot reads as lit; `shadows` in the reading says which one it is.
	var n: Vector3 = shade.normal
	var back: float = shade.backlight
	var weak: float = opts.get("weak", WEAK)
	var rows: Array[Dictionary] = []
	var total := 0.0
	for raw in nodes:  # untyped, and tested before it is cast: a scene change may have freed one, and `as` is an error on it
		if not is_instance_valid(raw):
			continue
		var l := raw as Light3D
		if l == null or not l.is_visible_in_tree():
			continue
		var row := {"node": l, "name": light_name(l), "type": "omni", "energy": base_energy(l), "color": l.light_color.to_html(false),
				"distance": 0.0, "range": 0.0, "attenuation": 0.0, "ndl": 0.0, "shadowed": false, "contribution": 0.0,
				"state": "GOOD", "block": Vector3.ZERO, "at": l.global_position}
		var to_light: Vector3
		var reach := SUN_REACH
		if l is DirectionalLight3D:
			row.type = "directional"
			to_light = l.global_basis.z.normalized()
			row.attenuation = 1.0
			row.at = p + to_light * 3.0
		else:
			var omni := l as OmniLight3D
			var spot := l as SpotLight3D
			var d := l.global_position.distance_to(p)
			to_light = (l.global_position - p) / maxf(d, 0.0001)
			row.distance = d
			row.range = omni.omni_range if omni != null else spot.spot_range
			row.attenuation = omni_falloff(d, float(row.range), omni.omni_attenuation if omni != null else spot.spot_attenuation)
			if spot != null:
				row.type = "spot"
				row.attenuation = float(row.attenuation) * spot_cone(spot, to_light)
			reach = d
		row.ndl = n.dot(to_light)
		var lambert := maxf(float(row.ndl), 0.0)
		var share := float(row.energy) * float(row.attenuation) * (lambert + back * (1.0 - lambert))
		if row.type != "directional" and float(row.distance) >= float(row.range):
			row.state = "OUT OF RANGE"
			share = 0.0
		elif float(row.attenuation) <= 0.0:
			row.state = "OUT OF CONE"
			share = 0.0
		elif share <= 0.0:
			row.state = "BEHIND"
		elif cast_shadows and l.shadow_enabled and opts.get("shadows", true):
			var from := p + n * 0.05
			var hits := Pick.cast(view, nodes, from, to_light, {"lights": false, "boards": false, "shadow": true,
					"exclude": opts.get("exclude"), "max_t": reach - 0.08})
			if not hits.is_empty():
				row.shadowed = true
				row.state = "SHADOWED"
				row.block = hits[0].pos
				row.by = String((hits[0].node as Node).get_path())
				share = 0.0
		if row.state == "GOOD" and float(row.ndl) <= 0.0:
			row.state = "BACKLIT"
		row.contribution = share
		row.strength = float(row.energy) * float(row.attenuation)
		total += share
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.strength) > float(b.strength) if a.strength != b.strength else String(a.name) < String(b.name))
	var out := {"at": p, "normal": n, "tag": shade.tag, "total": total, "ambient": ambient(view), "lights": rows,
			"model": "godot_omni", "warning": "", "shadows": cast_shadows and bool(opts.get("shadows", true))}
	out.verdict = verdict(total, weak)
	out.summary = summary(rows, total, weak)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var near := rows.filter(func(r: Dictionary) -> bool: return r.type != "directional" and float(r.distance) < float(r.range))
		if near.size() > 8:
			out.warning = "gl_compatibility: %d lights reach here, the renderer keeps 8 a mesh" % near.size()
	return out


## @handwave:sensor light_2d — a 2D point's light: the CanvasModulate tint, and each PointLight2D's and DirectionalLight2D's energy, distance and falloff; add a light type or a game's own darkness layer in measure_2d().
static func measure_2d(viewport: Viewport, at: Vector2) -> Dictionary:
	## The meter's reading at a 2D world point, in measure()'s shape: {at, total, ambient, modulate, verdict, summary,
	## lights (strongest first), model "godot_canvas_2d", warning}. `ambient` is the CanvasModulate's luminance (1 with
	## none: an unlit canvas is fully lit). A PointLight2D's falloff is its texture's own texel under the point (its
	## reach is the texture's half size x texture_scale x the node's scale), or a straight line to the edge when the
	## texels cannot be read; a DirectionalLight2D reaches everywhere. total = ambient + what the additive lights give
	## - what the subtractive ones take (a "mix" light pulls it to its own energy). Shadows (LightOccluder2D) and the
	## lights' item masks are not modelled.
	var rows: Array[Dictionary] = []
	var found := {"modulate": null, "lights": []}
	if viewport != null and is_instance_valid(viewport):
		_gather_2d(viewport, found, 0)
	var tint: Color = (found.modulate as CanvasModulate).color if found.modulate != null else Color.WHITE
	var ambient := tint.get_luminance()
	var total := ambient
	for l: Light2D in found.lights:
		var row := {"node": l, "name": light_name_2d(l), "type": "point", "energy": l.energy, "color": l.color.to_html(false), "distance": 0.0,
				"range": 0.0, "attenuation": 1.0, "blend": ["add", "sub", "mix"][clampi(l.blend_mode, 0, 2)], "shadowed": false,
				"contribution": 0.0, "state": "GOOD", "at": Vector2.ZERO, "height": 0.0}
		var point := l as PointLight2D
		if point != null:
			row.at = point.global_position
			row.distance = point.global_position.distance_to(at)
			row.height = point.height
			var reach := point_reach_2d(point)
			row.range = reach
			row.attenuation = point_falloff_2d(point, at)
			if point.texture == null:
				row.state = "NO TEXTURE"
			elif float(row.attenuation) <= 0.0:
				row.state = "OUT OF RANGE"
		else:
			row.type = "directional"
			row.at = at
		if not l.enabled:
			row.state = "OFF"
			row.attenuation = 0.0
		var share := l.energy * float(row.attenuation) * l.color.get_luminance() * l.color.a
		row.strength = share
		match String(row.blend):
			"add":
				total += share
				row.contribution = share
			"sub":
				total -= share
				row.contribution = -share
			_:
				var mixed := lerpf(total, l.energy * l.color.get_luminance(), clampf(float(row.attenuation) * l.color.a, 0.0, 1.0))
				row.contribution = mixed - total
				total = mixed
		rows.append(row)
	total = maxf(total, 0.0)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.strength) > float(b.strength) if a.strength != b.strength else String(a.name) < String(b.name))
	var out := {"at": at, "total": total, "ambient": ambient, "modulate": tint.to_html(false), "lights": rows, "model": "godot_canvas_2d",
			"warning": "", "verdict": verdict(total, WEAK)}
	var lit := rows.filter(func(r: Dictionary) -> bool: return float(r.contribution) > 0.0)
	var near := rows.filter(func(r: Dictionary) -> bool: return r.type == "point" and r.state == "GOOD")
	if rows.is_empty():
		out.summary = "No 2D light in this scene: the canvas is drawn at %s." % ("full brightness" if found.modulate == null else "its CanvasModulate tint, %.2f" % ambient)
	elif total < WEAK:
		var points := rows.filter(func(r: Dictionary) -> bool: return r.type == "point" and r.state == "OUT OF RANGE")
		if lit.is_empty() and not points.is_empty():
			var nearest: Dictionary = points.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary:
				return a if float(a.distance) - float(a.range) < float(b.distance) - float(b.range) else b)
			out.summary = "Dark: the CanvasModulate leaves %.2f and no light reaches here. Nearest: %s at %.0f px (reach %.0f)." % [ambient, nearest.name, nearest.distance, nearest.range]
		else:
			out.summary = "Dark: the CanvasModulate leaves %.2f and %d light%s give%s too little." % [ambient, lit.size(), "" if lit.size() == 1 else "s", "s" if lit.size() == 1 else ""]
	else:
		out.summary = "%d of %d lights reach it, over a canvas tint of %.2f." % [lit.size(), rows.size(), ambient]
	if near.size() > LIGHTS_2D_MOST:
		out.warning = "%d point lights reach here: the renderer lights one canvas item with %d at most" % [near.size(), LIGHTS_2D_MOST]
	return out


static func _gather_2d(n: Node, found: Dictionary, deep: int) -> void:
	## The viewport's own canvas: its first visible CanvasModulate and its visible Light2Ds. Other viewports are not
	## entered, and 3D nodes only two levels down (a HUD under a 3D root).
	for c: Node in n.get_children():
		if c is Viewport or c.is_in_group(Pick.GROUP):
			continue
		var under := deep
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c is CanvasLayer and not (c as CanvasLayer).visible:
			continue
		if c is CanvasModulate and found.modulate == null:
			found.modulate = c
		elif c is Light2D:
			(found.lights as Array).append(c)
		elif c is Node3D:
			under += 1
			if under > Pick.DEEP_3D:
				continue
		_gather_2d(c, found, under)


static func point_reach_2d(l: PointLight2D) -> float:
	## How far a PointLight2D's texture reaches from the node, in 2D world units (its longer half side).
	if l.texture == null:
		return 0.0
	var half := Vector2(l.texture.get_size()) * 0.5 * l.texture_scale * l.global_scale.abs()
	return maxf(half.x, half.y)


static func point_falloff_2d(l: PointLight2D, at: Vector2) -> float:
	## The share of a PointLight2D's energy that lands on a 2D world point: its texture's texel there (luminance x
	## alpha), 0 outside the texture; a straight line from 1 at the node to 0 at its reach when the texels are unread.
	if l.texture == null or is_zero_approx(l.global_transform.determinant()) or l.texture_scale <= 0.0:
		return 0.0
	var size := Vector2(l.texture.get_size())
	var texel := (l.global_transform.affine_inverse() * at - l.offset) / l.texture_scale + size * 0.5
	if texel.x < 0.0 or texel.y < 0.0 or texel.x >= size.x or texel.y >= size.y:
		return 0.0
	var img := Pick.image_of(l.texture)
	if img == null or img.is_empty():
		var reach := point_reach_2d(l)
		return clampf(1.0 - l.global_position.distance_to(at) / reach, 0.0, 1.0) if reach > 0.0 else 0.0
	var c := img.get_pixel(clampi(int(texel.x), 0, img.get_width() - 1), clampi(int(texel.y), 0, img.get_height() - 1))
	return c.get_luminance() * c.a


static func light_name_2d(l: Light2D) -> String:
	## light_name(), for a 2D light.
	var name := String(l.name)
	if not name.begins_with("@") and not name.contains("Light2D"):
		return name
	var src: Dictionary = l.get_meta(&"src", {})
	if src.has("at"):
		return "lamp:" + String(src.at).get_slice("<", 0).get_slice(":", 1)
	return "sun" if l is DirectionalLight2D else "light"


static func verdict(total: float, weak: float) -> String:
	return "DEAD" if total < DEAD else ("WEAK" if total < weak else "GOOD")


static func summary(rows: Array[Dictionary], total: float, weak: float) -> String:
	## One line that names the cause, in the order: behind the card, shadowed, out of range, weak, good.
	var local := rows.filter(func(r: Dictionary) -> bool: return r.type != "directional")
	var reach := local.filter(func(r: Dictionary) -> bool: return r.state != "OUT OF RANGE" and r.state != "OUT OF CONE")
	var behind := reach.filter(func(r: Dictionary) -> bool: return r.state == "BEHIND").size()
	var shadowed := reach.filter(func(r: Dictionary) -> bool: return r.state == "SHADOWED").size()
	if total < weak:
		if reach.is_empty():
			if local.is_empty():
				return "No light in this scene reaches here."
			var nearest: Dictionary = local.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary:
				return a if float(a.distance) - float(a.range) < float(b.distance) - float(b.range) else b)
			return "Out of range of every light. Nearest: %s at %.1f m (range %.1f)." % [nearest.name, nearest.distance, nearest.range]
		if behind > 0 and behind >= reach.size() - shadowed:
			return "%d of %d lights in range are behind the surface. Move a light to its front, or bend the normal." % [behind, reach.size()]
		if shadowed > 0 and shadowed >= reach.size() - behind:
			return "%d of %d lights in range are shadowed here." % [shadowed, reach.size()]
		var best: Dictionary = reach[0]
		return "Coverage gap: the strongest light, %s, gives %.2f at %.1f m." % [best.name, best.contribution, best.distance]
	var lit := rows.filter(func(r: Dictionary) -> bool: return float(r.contribution) > 0.0)
	var back := lit.filter(func(r: Dictionary) -> bool: return r.state == "BACKLIT").size()
	if back > 0 and back == lit.size():
		return "Lit only by the shader's backlight: every light is behind the card (%d)." % back
	return "%d lights reach it%s." % [lit.size(), "" if behind + shadowed == 0 else ", %d behind, %d shadowed" % [behind, shadowed]]


static func light_name(l: Light3D) -> String:
	## A light's own name; one the engine named ("@OmniLight3D@12", "OmniLight3D_871") goes by the line that made it.
	var name := String(l.name)
	var src: Dictionary = l.get_meta(&"src", {})
	if name.begins_with("Handwave_"):
		return "add:" + name.trim_prefix("Handwave_")
	if not name.begins_with("@") and not name.contains("Light3D"):
		return name
	if src.has("at"):
		return "lamp:" + String(src.at).get_slice("<", 0).get_slice(":", 1)
	return "sun" if l is DirectionalLight3D else "light"


## @handwave:sensor useful_radius — how far from a 3D light a facing surface still gets WEAK: the pool's real edge; change WEAK to move the bar.
static func useful_radius(l: Light3D, weak := WEAK) -> float:
	## How far from the light a surface facing it still gets `weak`: the pool's real edge (the range only says where it ends).
	var omni := l as OmniLight3D
	var spot := l as SpotLight3D
	if omni == null and spot == null:
		return 0.0
	var reach := omni.omni_range if omni != null else spot.spot_range
	var decay := omni.omni_attenuation if omni != null else spot.spot_attenuation
	var energy := base_energy(l)
	if energy * omni_falloff(0.05, reach, decay) < weak:
		return 0.0
	var lo := 0.05
	var hi := reach
	for i in 24:
		var mid := (lo + hi) * 0.5
		if energy * omni_falloff(mid, reach, decay) >= weak:
			lo = mid
		else:
			hi = mid
	return lo


## @handwave:sensor heat_cells — the light verdict over the walkable floor, sampled as a sprite standing there; the grid comes from walkable_cells() or HandwaveAdapter.walk_cells.
static func heat_cells(view: Dictionary, nodes: Array[Node3D], around: Vector3, step := 0.5, half := Vector2(7.0, 6.0), from := Vector3.INF) -> Array[Dictionary]:
	## The walkable floor near `around`, sampled every `step` m as a sprite standing there (no shadows): [{at, verdict, total}].
	## `from` is where the walk starts (the player); left out, it is `around`.
	var out: Array[Dictionary] = []
	var shade := sprite_shading(view, nodes)
	var cells := walkable_cells(view, nodes, around, step, half, from)
	for at: Vector3 in cells:
		var got := measure(view, nodes, at + Vector3(0.0, SPRITE_Y, 0.0), shade, {"shadows": false})
		out.append({"at": at, "verdict": got.verdict, "total": got.total})
	return out


static func walkable_cells(view: Dictionary, nodes: Array[Node3D], around: Vector3, step: float, half: Vector2, from := Vector3.INF) -> Array[Vector3]:
	## Grid points on walkable ground: by the game's own rules when it has them (HandwaveAdapter.walk_cells); else every
	## level a ray straight down meets in each column (a plain floor, a step or a terrace: not a prop, not a blocker, with
	## HEAT_HEAD m free over it) that can be walked to from `from` (left out: `around`): two neighbours are one walk
	## when they are HEAT_RISE apart in height at most and no blocker stands between them. So a street, the stair up
	## from it and the terrace it leads to are all sampled, and a roof, or the floor past a kerb or a wall, is not.
	var out: Array[Vector3] = []
	var own: Variant = Adapter.active().walk_cells(view, around, step, half)
	if own is Array:
		out.assign(own)
		return out
	if not from.is_finite():
		from = around
	var x0 := snappedf(around.x - half.x, step)
	var z0 := snappedf(around.z - half.y, step)
	var levels := {}  # Vector2i -> Array[Vector3]: the floors of that column, the highest first
	var start: Variant = null  # [cell, level]
	var start_d := INF
	for ix in int(half.x * 2.0 / step) + 1:
		for iz in int(half.y * 2.0 / step) + 1:
			var x := x0 + ix * step
			var z := z0 + iz * step
			var hits := Pick.cast(view, nodes, Vector3(x, around.y + HEAT_REACH, z), Vector3.DOWN, {"lights": false, "boards": false, "max_t": HEAT_REACH * 2.0})
			var found: Array[Vector3] = []
			var over := INF  # the underside of what is over the next hit
			for hit: Dictionary in hits:
				var at: Vector3 = hit.pos
				if (hit.normal as Vector3).y > 0.7 and hit.kind in ["mesh", "batch"] and over - at.y >= HEAT_HEAD and not _blocks(hit.node, view.host):
					found.append(at)
					var d := at.distance_squared_to(from)
					if d < start_d:
						start_d = d
						start = [Vector2i(ix, iz), found.size() - 1]
				over = at.y
			if not found.is_empty():
				levels[Vector2i(ix, iz)] = found
	if start == null:
		return out
	var walls: Array[Node3D] = nodes.filter(func(n: Variant) -> bool:  # a Variant: a freed node cannot be passed as a Node3D
		return is_instance_valid(n) and n is MeshInstance3D and n.is_visible_in_tree() and _blocks(n, view.host))
	var reached := {Vector3i(start[0].x, start[0].y, start[1]): true}
	var queue: Array = [start]
	while not queue.is_empty():
		var here: Array = queue.pop_back()
		var cell: Vector2i = here[0]
		var at: Vector3 = (levels[cell] as Array)[here[1]]
		out.append(at)
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + way
			var theirs: Array = levels.get(next, [])
			for k in theirs.size():
				var to: Vector3 = theirs[k]
				if absf(to.y - at.y) > HEAT_RISE or reached.has(Vector3i(next.x, next.y, k)):
					continue
				var a := at + Vector3(0.0, 0.15, 0.0)
				var b := to + Vector3(0.0, 0.15, 0.0)
				if Pick.cast(view, walls, a, (b - a).normalized(), {"lights": false, "boards": false, "max_t": a.distance_to(b)}).is_empty():
					reached[Vector3i(next.x, next.y, k)] = true
					queue.append([next, k])
				break  # the nearest level within a step is the one a foot takes
	return out


static func _blocks(n: Node, host: Node) -> bool:
	## The node is a prop, a blocker or a figure (or inside one): not floor.
	return Adapter.active().is_blocker(n, host)

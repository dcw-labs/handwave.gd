extends RefCounted
## Handwave's frame scrubber (v2): a ring of the last 120 frames of a watch set (a fight's actors, or the view's
## sprites), so a one-frame flicker, flash or sort pop can be found, stepped to and pinned. It records state, not
## pictures: with the tree paused, show() writes a recorded frame's values back into the live nodes and the game's own
## renderer draws the past frame, so every inspector works on it. release() puts the live frame back.
## Storage is flat packed arrays, sized once (FRAMES x ACTORS): recording allocates nothing, and nothing runs when it
## is not recording. Textures and state names are interned in two small lists.

const FRAMES := 120
const ACTORS := 32  # the watch set's cap
const UNIFORMS := 6  # float shader uniforms kept per actor
const F := 24  # floats per actor per frame, laid out below
const P_POS := 0  # 3: position (global for a Node3D or a Node2D, its own for a Control)
const P_SCALE := 3  # 3
const P_ROT := 6  # 3 (a 2D item: its rotation in x)
const P_MOD := 9  # 4: modulate
const P_SELF := 13  # 4: self_modulate (a 3D sprite has none: white)
const P_Z := 17  # z_index, or a 3D sprite's sorting_offset
const P_REGION := 18  # 4: region_rect
const P_PRIORITY := 22  # a 3D sprite's render_priority
const P_ALPHA := 23  # the alpha it is drawn with: modulate.a x self_modulate.a x (1 - transparency)
const I := 6  # ints per actor per frame
const Q_FRAME := 0
const Q_HFRAMES := 1
const Q_VFRAMES := 2
const Q_TEX := 3  # index into textures
const Q_STATE := 4  # index into states
const Q_FLAGS := 5  # VISIBLE | REGION | FLIP_H | FLIP_V
const VISIBLE := 1
const REGION := 2
const FLIP_H := 4
const FLIP_V := 8
const MARK_TEX := 1  # what changed on a frame, against the frame before
const MARK_ALPHA := 2
const MARK_VISIBLE := 4
const MARK_STATE := 8
const MARK_FLASH := 16  # a shader uniform moved (a hit flash, a tint): the damage cue
const MARK_Z := 32
const MARK_SPIKE := 64  # frame time hit or passed SPIKE_MS (a hitch)
const WARN_MS := 16.67  # dropped below 60 fps (amber tick on the F3 timeline)
const SPIKE_MS := 33.3  # dropped below 30 fps (red hitch tick and MARK_SPIKE)
const CUES := ["flash", "hit", "tint", "alpha", "fade", "dissolve", "white", "glow", "damage"]  # uniform names that are a cue, not a motion
const ALPHA_STEP := 0.04
const FLASH_STEP := 0.04

var rec := true  # the Rec switch
var armed := false  # F3 armed it in a scene with no fight
var count := 0  # frames held
var head := 0  # the slot the next frame goes to
var frozen := false
var at := 0  # the frame shown while frozen, 0 (oldest) to count - 1 (live)
var playing := false
var textures: Array[Texture2D] = [null]
var states: Array[String] = [""]
var phases: Array[String] = [""]
var animations: Array[String] = [""]  # an AnimatedSprite's animation names, interned
var sites: Array[String] = [""]  # spawn provenance sites ("file.gd:line"), interned
var uniform_names: Array = []  # per watch slot: PackedStringArray, the cue uniforms first
var uniform_cues := PackedInt32Array()  # per watch slot: how many of them are cues (only those make a mark)
var marks := PackedByteArray()  # per frame (in ring order): MARK_* bits
var mark_slot := PackedInt32Array()  # per frame: the first watch slot that changed, or -1
var perf_count := 0  # rolling 120-frame perf ring (always warm on live frames, even before F3 arms actor capture)
var perf_head := 0

var _slots: Array = []  # the watch set now: Node or null (untyped: a freed node may sit here until the next watch())
var _slot_ids := PackedInt64Array()
var _ids := PackedInt64Array()  # FRAMES x ACTORS: who held the slot on that frame (0: nobody)
var _f := PackedFloat32Array()  # FRAMES x ACTORS x F
var _i := PackedInt32Array()  # FRAMES x ACTORS x I
var _anim := PackedInt32Array()  # FRAMES x ACTORS: index into animations (0: not an AnimatedSprite)
var _u := PackedFloat32Array()  # FRAMES x ACTORS x UNIFORMS
var _engine_frame := PackedInt64Array()
var _ms := PackedInt64Array()
var _time_scale := PackedFloat32Array()
var _phase := PackedInt32Array()
var _round := PackedInt32Array()
var _cam := PackedFloat32Array()  # FRAMES x 14: its global transform (12), fov, size
var _frame_ms := PackedFloat32Array()  # per actor-ring slot: real frame delta ms (0 when not measured)
var _draws := PackedInt32Array()
var _prims := PackedInt32Array()
var _objs := PackedInt32Array()
var _added := PackedInt32Array()
var _site := PackedInt32Array()  # index into sites
var _p_ms := PackedInt64Array()  # rolling perf ring (FRAMES slots, zero-alloc)
var _p_frame_ms := PackedFloat32Array()
var _p_draws := PackedInt32Array()
var _p_prims := PackedInt32Array()
var _p_objs := PackedInt32Array()
var _p_added := PackedInt32Array()
var _p_site := PackedInt32Array()
var _tex_index := {}  # Texture2D instance id -> index into textures
var _state_index := {"": 0}
var _phase_index := {"": 0}
var _anim_index := {"": 0}
var _site_index := {"": 0}
var _was_paused := false
var _play_ms := 0
var _game := {}  # the adapter's own snapshot, taken at the freeze
var _custom: Array = []  # per-frame extra snapshots returned by adapter.capture_frame()


func _init() -> void:
	_slots.resize(ACTORS)
	_slot_ids.resize(ACTORS)
	uniform_names.resize(ACTORS)
	uniform_cues.resize(ACTORS)
	for s in ACTORS:
		uniform_names[s] = PackedStringArray()
	_ids.resize(FRAMES * ACTORS)
	_f.resize(FRAMES * ACTORS * F)
	_i.resize(FRAMES * ACTORS * I)
	_anim.resize(FRAMES * ACTORS)
	_u.resize(FRAMES * ACTORS * UNIFORMS)
	_engine_frame.resize(FRAMES)
	_ms.resize(FRAMES)
	_time_scale.resize(FRAMES)
	_phase.resize(FRAMES)
	_round.resize(FRAMES)
	_cam.resize(FRAMES * 14)
	_frame_ms.resize(FRAMES)
	_draws.resize(FRAMES)
	_prims.resize(FRAMES)
	_objs.resize(FRAMES)
	_added.resize(FRAMES)
	_site.resize(FRAMES)
	_p_ms.resize(FRAMES)
	_p_frame_ms.resize(FRAMES)
	_p_draws.resize(FRAMES)
	_p_prims.resize(FRAMES)
	_p_objs.resize(FRAMES)
	_p_added.resize(FRAMES)
	_p_site.resize(FRAMES)
	marks.resize(FRAMES)
	mark_slot.resize(FRAMES)
	_custom.resize(FRAMES)


func clear() -> void:
	count = 0
	head = 0
	at = 0
	perf_count = 0
	perf_head = 0
	_frame_ms.fill(0.0)
	_p_frame_ms.fill(0.0)
	_custom.fill(null)


# --- The watch set

## @handwave:sensor replay_watch — which nodes the 120-frame ring can record and put back (3D sprites, Sprite2D, AnimatedSprite2D, TextureRect); a new kind needs a branch here, in _capture() and in _restore().
static func watchable(n: Node) -> bool:
	return n is SpriteBase3D or n is Sprite2D or n is AnimatedSprite2D or n is TextureRect


static func watch_candidates_2d(root: Node, most := ACTORS) -> Array:
	## The watch set for a 2D scene with no fight to name its actors: the visible Sprite2Ds and AnimatedSprite2Ds
	## under `root` (a viewport, a scene), the animated ones first, then tree order; at most `most`. Other viewports
	## and Handwave's own nodes (group "handwave") are not entered.
	var moving: Array = []
	var still: Array = []
	_find_2d(root, moving, still, [4000])
	moving.append_array(still)
	return moving.slice(0, most)


static func _find_2d(n: Node, moving: Array, still: Array, budget: Array) -> void:
	for c: Node in n.get_children():
		budget[0] = int(budget[0]) - 1
		if int(budget[0]) < 0:
			return
		if c is Viewport or c is Node3D or c.is_in_group(&"handwave"):
			continue
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c is AnimatedSprite2D or (c is Sprite2D and (c as Sprite2D).hframes * (c as Sprite2D).vframes > 1):
			moving.append(c)
		elif c is Sprite2D:
			still.append(c)
		_find_2d(c, moving, still, budget)


## @handwave:sensor watch — sets who the ring records (at most ACTORS); the set comes from HandwaveAdapter.probe_combat, group "handwave_watch", or watch_candidates_2d().
func watch(actors: Array) -> void:
	## Sets the watch set: an actor that stays keeps its slot; a new one takes a free slot. At most ACTORS.
	for s in ACTORS:
		var held: Variant = _slots[s]
		if typeof(held) == TYPE_OBJECT and (not is_instance_valid(held) or not (held in actors)):  # by its type: a freed node is equal to null
			_slots[s] = null
			_slot_ids[s] = 0
	for a: Variant in actors:
		if not is_instance_valid(a):  # before the cast: `as` is an error on a freed node
			continue
		var n := a as Node
		if n == null or n in _slots:
			continue
		var free := _slots.find(null)
		if free < 0:
			return
		_slots[free] = n
		_slot_ids[free] = n.get_instance_id()
		uniform_names[free] = _uniforms_of(n)
		uniform_cues[free] = 0
		for name: String in uniform_names[free]:
			if _is_cue(name):
				uniform_cues[free] += 1


func watched() -> int:
	return ACTORS - _slots.count(null)


func slot_of(n: Node) -> int:
	return _slots.find(n) if n != null else -1


func slot_node(s: int) -> Node:
	var n: Variant = _slots[s] if s >= 0 and s < ACTORS else null
	return n as Node if n != null and is_instance_valid(n) else null


static func _uniforms_of(n: Node) -> PackedStringArray:
	## The node's float shader uniforms, at most UNIFORMS: the cues (a flash, a tint, an alpha) first, then the rest.
	var out := PackedStringArray()
	var mat := _shader_material(n)
	if mat == null or mat.shader == null:
		return out
	var rest := PackedStringArray()
	for u: Dictionary in mat.shader.get_shader_uniform_list():
		if int(u.get("type", TYPE_NIL)) == TYPE_FLOAT:
			if _is_cue(String(u.name)):
				out.append(String(u.name))
			else:
				rest.append(String(u.name))
	out.append_array(rest)
	return out.slice(0, UNIFORMS)


static func _is_cue(name: String) -> bool:
	for word: String in CUES:
		if word in name.to_lower():
			return true
	return false


static func _shader_material(n: Node) -> ShaderMaterial:
	if n is GeometryInstance3D:
		return (n as GeometryInstance3D).material_override as ShaderMaterial
	if n is CanvasItem:
		return (n as CanvasItem).material as ShaderMaterial
	return null


# --- Recording

## @handwave:sensor record — one frame of every watched node into the ring: transform, modulate, z, texture, frame, region, flips, animation, shader uniforms, and optional perf telemetry (`frame_ms`, `draws`, `primitives`, `objects`, `nodes_added`, `site`); add a field in _capture(), read() and _restore().
func record(cam: Camera3D, phase: String, round_no: int, state_of: Callable, custom: Variant = null, perf: Dictionary = {}) -> void:
	## One frame of the watch set into the ring. `state_of` (a node -> its state's name) may be an empty Callable.
	var k := head
	head = (head + 1) % FRAMES
	count = mini(count + 1, FRAMES)
	_engine_frame[k] = Engine.get_process_frames()
	_ms[k] = Time.get_ticks_msec()
	_time_scale[k] = Engine.time_scale
	_phase[k] = _intern(phase, _phase_index, phases)
	_round[k] = round_no
	_custom[k] = custom
	if perf.is_empty():
		_frame_ms[k] = 0.0
		_draws[k] = 0
		_prims[k] = 0
		_objs[k] = 0
		_added[k] = 0
		_site[k] = 0
	else:
		_frame_ms[k] = float(perf.get("frame_ms", 0.0))
		_draws[k] = int(perf.get("draws", 0))
		_prims[k] = int(perf.get("primitives", 0))
		_objs[k] = int(perf.get("objects", 0))
		_added[k] = int(perf.get("nodes_added", 0))
		_site[k] = _intern(String(perf.get("site", "")), _site_index, sites)
	var c := k * 14
	if cam != null and is_instance_valid(cam):
		var xf := cam.global_transform
		_put_v3(_cam, c, xf.basis.x)
		_put_v3(_cam, c + 3, xf.basis.y)
		_put_v3(_cam, c + 6, xf.basis.z)
		_put_v3(_cam, c + 9, xf.origin)
		_cam[c + 12] = cam.fov
		_cam[c + 13] = cam.size
	else:
		_cam[c + 12] = 0.0
	var ask := state_of.is_valid()
	for s in ACTORS:
		var n: Variant = _slots[s]
		var base := k * ACTORS + s
		if n == null or not is_instance_valid(n):
			_ids[base] = 0
			_slots[s] = null
			continue
		_ids[base] = _slot_ids[s]
		_capture(n, base, s)
		if ask:
			_i[base * I + Q_STATE] = _intern(String(state_of.call(n)), _state_index, states)


func _capture(n: Node, base: int, s: int) -> void:
	var f := base * F
	var q := base * I
	var flags := 0
	var tex: Texture2D = null
	_i[q + Q_FRAME] = 0
	_i[q + Q_HFRAMES] = 1
	_i[q + Q_VFRAMES] = 1
	_i[q + Q_STATE] = 0
	_anim[base] = 0
	_f[f + P_PRIORITY] = 0.0
	var alpha := 1.0
	if n is Node3D:
		var n3 := n as Node3D
		_put_v3(_f, f + P_POS, n3.global_position)
		_put_v3(_f, f + P_SCALE, n3.scale)
		_put_v3(_f, f + P_ROT, n3.rotation)
		if n3.is_visible_in_tree():
			flags |= VISIBLE
		_put_color(_f, f + P_SELF, Color.WHITE)
		_put_color(_f, f + P_MOD, Color.WHITE)
		_f[f + P_Z] = 0.0
		if n is SpriteBase3D:
			var sb := n as SpriteBase3D
			_put_color(_f, f + P_MOD, sb.modulate)
			_f[f + P_Z] = sb.sorting_offset
			_f[f + P_PRIORITY] = float(sb.render_priority)
			alpha = sb.modulate.a * (1.0 - sb.transparency)
			if sb.flip_h:
				flags |= FLIP_H
			if sb.flip_v:
				flags |= FLIP_V
		if n is Sprite3D:
			var sp := n as Sprite3D
			tex = sp.texture
			_i[q + Q_FRAME] = sp.frame
			_i[q + Q_HFRAMES] = sp.hframes
			_i[q + Q_VFRAMES] = sp.vframes
			if sp.region_enabled:
				flags |= REGION
			_put_rect(_f, f + P_REGION, sp.region_rect)
		elif n is AnimatedSprite3D:
			var an := n as AnimatedSprite3D
			_i[q + Q_FRAME] = an.frame
			_anim[base] = _intern(String(an.animation), _anim_index, animations)
			tex = an.sprite_frames.get_frame_texture(an.animation, an.frame) if an.sprite_frames != null and an.sprite_frames.has_animation(an.animation) else null
	elif n is CanvasItem:
		var ci := n as CanvasItem
		if ci.is_visible_in_tree():
			flags |= VISIBLE
		_put_color(_f, f + P_MOD, ci.modulate)
		_put_color(_f, f + P_SELF, ci.self_modulate)
		_f[f + P_Z] = float(ci.z_index)
		alpha = ci.modulate.a * ci.self_modulate.a
		if n is Node2D:
			var n2 := n as Node2D
			_put_v3(_f, f + P_POS, Vector3(n2.global_position.x, n2.global_position.y, 0.0))
			_put_v3(_f, f + P_SCALE, Vector3(n2.scale.x, n2.scale.y, 1.0))
			_put_v3(_f, f + P_ROT, Vector3(n2.rotation, 0.0, 0.0))
			if n is Sprite2D:
				var s2 := n as Sprite2D
				tex = s2.texture
				_i[q + Q_FRAME] = s2.frame
				_i[q + Q_HFRAMES] = s2.hframes
				_i[q + Q_VFRAMES] = s2.vframes
				if s2.region_enabled:
					flags |= REGION
				_put_rect(_f, f + P_REGION, s2.region_rect)
				if s2.flip_h:
					flags |= FLIP_H
				if s2.flip_v:
					flags |= FLIP_V
			elif n is AnimatedSprite2D:
				var a2 := n as AnimatedSprite2D
				_i[q + Q_FRAME] = a2.frame
				_anim[base] = _intern(String(a2.animation), _anim_index, animations)
				if a2.flip_h:
					flags |= FLIP_H
				if a2.flip_v:
					flags |= FLIP_V
				tex = a2.sprite_frames.get_frame_texture(a2.animation, a2.frame) if a2.sprite_frames != null and a2.sprite_frames.has_animation(a2.animation) else null
		elif n is Control:
			var ct := n as Control
			_put_v3(_f, f + P_POS, Vector3(ct.position.x, ct.position.y, 0.0))
			_put_v3(_f, f + P_SCALE, Vector3(ct.scale.x, ct.scale.y, 1.0))
			_put_v3(_f, f + P_ROT, Vector3(ct.rotation, 0.0, 0.0))
			if n is TextureRect:
				tex = (n as TextureRect).texture
	_f[f + P_ALPHA] = alpha
	_i[q + Q_FLAGS] = flags
	_i[q + Q_TEX] = _intern_texture(tex)
	var names: PackedStringArray = uniform_names[s]
	if not names.is_empty():
		var mat := _shader_material(n)
		var u := base * UNIFORMS
		for j in names.size():
			var value: Variant = mat.get_shader_parameter(names[j]) if mat != null else null
			_u[u + j] = float(value) if value is float or value is int else 0.0


func _intern(word: String, index: Dictionary, list: Array[String]) -> int:
	var got: Variant = index.get(word)
	if got != null:
		return got
	list.append(word)
	index[word] = list.size() - 1
	return list.size() - 1


func _intern_texture(tex: Texture2D) -> int:
	if tex == null:
		return 0
	var id := tex.get_instance_id()
	var got: Variant = _tex_index.get(id)
	if got != null:
		return got
	textures.append(tex)
	_tex_index[id] = textures.size() - 1
	return textures.size() - 1


static func _put_v3(to: PackedFloat32Array, o: int, v: Vector3) -> void:
	to[o] = v.x
	to[o + 1] = v.y
	to[o + 2] = v.z


static func _put_color(to: PackedFloat32Array, o: int, c: Color) -> void:
	to[o] = c.r
	to[o + 1] = c.g
	to[o + 2] = c.b
	to[o + 3] = c.a


static func _put_rect(to: PackedFloat32Array, o: int, r: Rect2) -> void:
	to[o] = r.position.x
	to[o + 1] = r.position.y
	to[o + 2] = r.size.x
	to[o + 3] = r.size.y


# --- Reading a frame (index 0 is the oldest held, count - 1 the newest)

func ring(index: int) -> int:
	## The ring slot of frame `index`.
	return (head - count + clampi(index, 0, maxi(count - 1, 0)) + FRAMES * 2) % FRAMES


func offset_s(index: int) -> float:
	## How long before the newest frame this one was, in seconds (0 or less).
	return float(_ms[ring(index)] - _ms[ring(count - 1)]) / 1000.0 if count > 0 else 0.0


func engine_frame(index: int) -> int:
	return _engine_frame[ring(index)]


func time_scale(index: int) -> float:
	return _time_scale[ring(index)]


func phase(index: int) -> String:
	return phases[_phase[ring(index)]]


func round_no(index: int) -> int:
	return _round[ring(index)]


func has_actor(index: int, s: int) -> bool:
	return s >= 0 and s < ACTORS and count > 0 and _ids[ring(index) * ACTORS + s] != 0


## @handwave:sensor read — one actor's record on a frame as plain values, for the card and a pin; a new recorded field is added here too.
func read(index: int, s: int) -> Dictionary:
	## One actor's record on a frame, for the card and for a pin: plain values. {} when the slot was empty then.
	if not has_actor(index, s):
		return {}
	var base := ring(index) * ACTORS + s
	var f := base * F
	var q := base * I
	var flags := _i[q + Q_FLAGS]
	var tex := textures[_i[q + Q_TEX]]
	var out := {"position": Vector3(_f[f + P_POS], _f[f + P_POS + 1], _f[f + P_POS + 2]),
			"scale": Vector3(_f[f + P_SCALE], _f[f + P_SCALE + 1], _f[f + P_SCALE + 2]),
			"rotation": Vector3(_f[f + P_ROT], _f[f + P_ROT + 1], _f[f + P_ROT + 2]),
			"visible": flags & VISIBLE != 0,
			"modulate": Color(_f[f + P_MOD], _f[f + P_MOD + 1], _f[f + P_MOD + 2], _f[f + P_MOD + 3]),
			"self_modulate": Color(_f[f + P_SELF], _f[f + P_SELF + 1], _f[f + P_SELF + 2], _f[f + P_SELF + 3]),
			"alpha": _f[f + P_ALPHA], "z": _f[f + P_Z], "priority": _f[f + P_PRIORITY],
			"frame": _i[q + Q_FRAME], "hframes": _i[q + Q_HFRAMES], "vframes": _i[q + Q_VFRAMES],
			"region": Rect2(_f[f + P_REGION], _f[f + P_REGION + 1], _f[f + P_REGION + 2], _f[f + P_REGION + 3]) if flags & REGION != 0 else null,
			"flip_h": flags & FLIP_H != 0, "flip_v": flags & FLIP_V != 0,
			"texture": tex.resource_path if tex != null else "", "state": states[_i[q + Q_STATE]], "animation": animations[_anim[base]], "uniforms": {}}
	var names: PackedStringArray = uniform_names[s]
	for j in names.size():
		(out.uniforms as Dictionary)[names[j]] = _u[base * UNIFORMS + j]
	return out


func state(index: int, s: int) -> String:
	return states[_i[(ring(index) * ACTORS + s) * I + Q_STATE]] if has_actor(index, s) else ""


# --- Perf & hitch telemetry (rolling 120-frame ring + per-frame scrub slot)

## @handwave:sensor perf-ring — zero-allocation 120-frame rolling perf ring (`frame_ms`, `draws`, `primitives`, `objects`, `nodes_added`, spawn `site`) sampled on live unpaused frames so F3, F4 moments, B tickets and live_state always have grounded frame-pacing numbers
func record_perf(fms: float, draws: int, prims: int, objs: int, added: int, site := "", now_ms := -1) -> void:
	var k := perf_head
	perf_head = (perf_head + 1) % FRAMES
	perf_count = mini(perf_count + 1, FRAMES)
	_p_ms[k] = now_ms if now_ms >= 0 else Time.get_ticks_msec()
	_p_frame_ms[k] = maxf(fms, 0.0)
	_p_draws[k] = maxi(draws, 0)
	_p_prims[k] = maxi(prims, 0)
	_p_objs[k] = maxi(objs, 0)
	_p_added[k] = maxi(added, 0)
	_p_site[k] = _intern(site, _site_index, sites) if site != "" else 0


func perf_ring(index: int) -> int:
	return (perf_head - perf_count + clampi(index, 0, maxi(perf_count - 1, 0)) + FRAMES * 2) % FRAMES


func frame_ms(index: int) -> float:
	return _frame_ms[ring(index)] if count > 0 else 0.0


func perf_at(index: int) -> Dictionary:
	## Perf record for actor-ring frame `index`, or {} when no perf was sampled on it.
	if count == 0:
		return {}
	var k := ring(index)
	if _frame_ms[k] <= 0.0 and _draws[k] == 0 and _added[k] == 0:
		return {}
	var out := {
		"frame_ms": snappedf(_frame_ms[k], 0.1),
		"draws": _draws[k],
		"primitives": _prims[k],
		"objects": _objs[k],
		"nodes_added": _added[k],
	}
	var st := sites[_site[k]]
	if st != "":
		out["site"] = st
	return out


func spike_count() -> int:
	var n := 0
	for index in count:
		if _frame_ms[ring(index)] >= SPIKE_MS:
			n += 1
	return n


func next_spike(from: int, step: int) -> int:
	## Nearest actor-ring frame with frame_ms >= SPIKE_MS going `step` (+1 or -1) from `from`; `from` when none.
	var index := from + step
	while index >= 0 and index < count:
		if _frame_ms[ring(index)] >= SPIKE_MS:
			return index
		index += step
	return from


func worst_spike() -> int:
	## Index of the worst frame_ms >= SPIKE_MS in the actor ring, or -1 when there is none.
	var best := -1
	var best_ms := 0.0
	for index in count:
		var ms := _frame_ms[ring(index)]
		if ms >= SPIKE_MS and ms > best_ms:
			best_ms = ms
			best = index
	return best


func perf_summary(from_actor_ring := false) -> Dictionary:
	## Rolling summary across the last <= 120 live frames (or the actor ring when `from_actor_ring` has samples).
	var use_actor := from_actor_ring and count > 0 and _actor_has_perf()
	var n := count if use_actor else perf_count
	if n == 0:
		return {}
	var vals: Array[float] = []
	vals.resize(n)
	var sum_ms := 0.0
	var max_ms := 0.0
	var max_draws := 0
	var max_added := 0
	var spikes := 0
	var warns := 0
	var worst_idx := 0
	var newest_t := _ms[ring(n - 1)] if use_actor else _p_ms[perf_ring(n - 1)]
	for i in n:
		var k := ring(i) if use_actor else perf_ring(i)
		var fms := _frame_ms[k] if use_actor else _p_frame_ms[k]
		var dr := _draws[k] if use_actor else _p_draws[k]
		var ad := _added[k] if use_actor else _p_added[k]
		vals[i] = fms
		sum_ms += fms
		if fms >= SPIKE_MS:
			spikes += 1
		elif fms >= WARN_MS:
			warns += 1
		if fms >= max_ms:
			max_ms = fms
			worst_idx = i
		max_draws = maxi(max_draws, dr)
		max_added = maxi(max_added, ad)
	vals.sort()
	var p95_i := mini(n - 1, int(floor(float(n - 1) * 0.95)))
	var wk := ring(worst_idx) if use_actor else perf_ring(worst_idx)
	var wt := _ms[wk] if use_actor else _p_ms[wk]
	var worst := {
		"frame_ms": snappedf(_frame_ms[wk] if use_actor else _p_frame_ms[wk], 0.1),
		"draws": _draws[wk] if use_actor else _p_draws[wk],
		"primitives": _prims[wk] if use_actor else _p_prims[wk],
		"objects": _objs[wk] if use_actor else _p_objs[wk],
		"nodes_added": _added[wk] if use_actor else _p_added[wk],
		"offset_s": snappedf(float(wt - newest_t) / 1000.0, 0.01),
	}
	var wsite := sites[_site[wk] if use_actor else _p_site[wk]]
	if wsite != "":
		worst["site"] = wsite
	return {
		"samples": n,
		"avg_ms": snappedf(sum_ms / float(n), 0.1),
		"p95_ms": snappedf(vals[p95_i], 0.1),
		"max_ms": snappedf(max_ms, 0.1),
		"spikes": spikes,
		"warns": warns,
		"max_draws": max_draws,
		"max_added": max_added,
		"worst": worst,
	}


func perf_live_digest() -> Dictionary:
	## Coarse-rounded perf digest for live_state.json so normal 0.1 ms jitter never forces disk writes.
	var s := perf_summary(false)
	if s.is_empty() or int(s.get("samples", 0)) < 5:
		return {}
	var out := {
		"samples": int(s.samples),
		"p95_ms": snappedf(float(s.p95_ms), 1.0),
		"max_ms": snappedf(float(s.max_ms), 1.0),
		"spikes": int(s.spikes),
		"warns": int(s.warns),
		"max_draws": int(s.max_draws),
	}
	if int(s.spikes) > 0 and s.get("worst") is Dictionary:
		var w: Dictionary = s.worst
		var dw := {
			"frame_ms": snappedf(float(w.get("frame_ms", 0.0)), 1.0),
			"draws": int(w.get("draws", 0)),
			"nodes_added": int(w.get("nodes_added", 0)),
		}
		if String(w.get("site", "")) != "":
			dw["site"] = String(w.site)
		out["worst"] = dw
	return out


func _actor_has_perf() -> bool:
	for i in count:
		if _frame_ms[ring(i)] > 0.0:
			return true
	return false


# --- Marks: the frames where something changed

## @handwave:sensor scan — marks the frames where a texture, alpha, visibility, state, draw order or cue uniform changed; add a MARK_* bit and its test here, its word in mark_words().
func scan() -> void:
	## Fills marks: for each frame, what changed on any actor against the frame before (texture, alpha, visibility,
	## state, a shader uniform, the draw order). Run at the freeze.
	for index in count:
		var k := ring(index)
		marks[k] = MARK_SPIKE if _frame_ms[k] >= SPIKE_MS else 0
		mark_slot[k] = -1
		if index == 0:
			continue
		var p := ring(index - 1)
		for s in ACTORS:
			var a := k * ACTORS + s
			var b := p * ACTORS + s
			if _ids[a] == 0 or _ids[a] != _ids[b]:
				continue
			var bits := 0
			if _i[a * I + Q_TEX] != _i[b * I + Q_TEX]:
				bits |= MARK_TEX
			if _i[a * I + Q_STATE] != _i[b * I + Q_STATE]:
				bits |= MARK_STATE
			if (_i[a * I + Q_FLAGS] ^ _i[b * I + Q_FLAGS]) & VISIBLE != 0:
				bits |= MARK_VISIBLE
			if absf(_f[a * F + P_ALPHA] - _f[b * F + P_ALPHA]) > ALPHA_STEP:
				bits |= MARK_ALPHA
			if _f[a * F + P_Z] != _f[b * F + P_Z] or _f[a * F + P_PRIORITY] != _f[b * F + P_PRIORITY]:
				bits |= MARK_Z
			for j in uniform_cues[s]:
				if absf(_u[a * UNIFORMS + j] - _u[b * UNIFORMS + j]) > FLASH_STEP:
					bits |= MARK_FLASH
					break
			if bits != 0:
				if mark_slot[k] < 0:
					mark_slot[k] = s
				marks[k] = marks[k] | bits


func mark(index: int) -> int:
	return marks[ring(index)] if count > 0 else 0


static func mark_words(bits: int) -> String:
	var out := PackedStringArray()
	for pair: Array in [[MARK_SPIKE, "hitch"], [MARK_STATE, "state"], [MARK_TEX, "texture"], [MARK_ALPHA, "alpha"], [MARK_VISIBLE, "visible"], [MARK_FLASH, "flash"], [MARK_Z, "sort"]]:
		if bits & int(pair[0]) != 0:
			out.append(pair[1])
	return " + ".join(out)


func next_mark(from: int, step: int) -> int:
	## The nearest frame with a mark, going `step` (+1 or -1) from `from`; `from` when there is none.
	var index := from + step
	while index >= 0 and index < count:
		if mark(index) != 0:
			return index
		index += step
	return from


# --- Freeze, replay, release

func freeze(tree: SceneTree, game: Dictionary) -> void:
	## Pauses the tree (its own pause is kept, to give back) and opens the ring at its newest frame.
	if frozen:
		return
	frozen = true
	playing = false
	_was_paused = tree.paused
	_game = game
	tree.paused = true
	at = maxi(count - 1, 0)
	scan()


func release(tree: SceneTree, cam: Camera3D, view: Dictionary = {}, adapter: Object = null) -> Dictionary:
	## Puts the live frame back and gives the tree its own pause state. Returns the adapter's snapshot from the freeze.
	if not frozen:
		return {}
	show(count - 1, cam, view, adapter)
	frozen = false
	playing = false
	Input.flush_buffered_events()
	tree.paused = _was_paused
	var game := _game
	_game = {}
	return game


## @handwave:sensor show — writes a recorded frame back into the live nodes (3D and 2D) so the game's renderer draws the past; what is put back is _restore().
func show(index: int, cam: Camera3D, view: Dictionary = {}, adapter: Object = null) -> void:
	## Writes frame `index` back into the live nodes (and the camera). A node freed since stays gone.
	if count == 0:
		return
	at = clampi(index, 0, count - 1)
	var k := ring(at)
	if adapter != null and _custom[k] != null:
		adapter.call(&"apply_frame", view, _custom[k])
	var c := k * 14
	if cam != null and is_instance_valid(cam) and _cam[c + 12] > 0.0:
		cam.global_transform = Transform3D(Basis(Vector3(_cam[c], _cam[c + 1], _cam[c + 2]), Vector3(_cam[c + 3], _cam[c + 4], _cam[c + 5]),
				Vector3(_cam[c + 6], _cam[c + 7], _cam[c + 8])), Vector3(_cam[c + 9], _cam[c + 10], _cam[c + 11]))
		cam.fov = _cam[c + 12]
		cam.size = _cam[c + 13]
	for s in ACTORS:
		var base := k * ACTORS + s
		if _ids[base] == 0:
			continue
		var n := instance_from_id(_ids[base]) as Node
		if n != null and is_instance_valid(n):
			_restore(n, base, s)


func _restore(n: Node, base: int, s: int) -> void:
	var f := base * F
	var q := base * I
	var flags := _i[q + Q_FLAGS]
	var tex := textures[_i[q + Q_TEX]]
	var mod := Color(_f[f + P_MOD], _f[f + P_MOD + 1], _f[f + P_MOD + 2], _f[f + P_MOD + 3])
	var region := Rect2(_f[f + P_REGION], _f[f + P_REGION + 1], _f[f + P_REGION + 2], _f[f + P_REGION + 3])
	if n is Node3D:
		var n3 := n as Node3D
		n3.global_position = Vector3(_f[f + P_POS], _f[f + P_POS + 1], _f[f + P_POS + 2])
		n3.scale = Vector3(_f[f + P_SCALE], _f[f + P_SCALE + 1], _f[f + P_SCALE + 2])
		n3.rotation = Vector3(_f[f + P_ROT], _f[f + P_ROT + 1], _f[f + P_ROT + 2])
		if n3.get_parent() is Node3D and (n3.get_parent() as Node3D).is_visible_in_tree() or not (n3.get_parent() is Node3D):
			n3.visible = flags & VISIBLE != 0  # only when its parents show: a hidden parent's child keeps its own flag
		if n is SpriteBase3D:
			var sb := n as SpriteBase3D
			sb.modulate = mod
			sb.sorting_offset = _f[f + P_Z]
			sb.render_priority = int(_f[f + P_PRIORITY])
			sb.flip_h = flags & FLIP_H != 0
			sb.flip_v = flags & FLIP_V != 0
		if n is Sprite3D:
			var sp := n as Sprite3D
			if sp.texture != tex:
				sp.texture = tex
			sp.region_enabled = flags & REGION != 0
			if sp.region_enabled:
				sp.region_rect = region
			sp.hframes = maxi(_i[q + Q_HFRAMES], 1)
			sp.vframes = maxi(_i[q + Q_VFRAMES], 1)
			sp.frame = clampi(_i[q + Q_FRAME], 0, sp.hframes * sp.vframes - 1)
		elif n is AnimatedSprite3D:
			var an := n as AnimatedSprite3D
			var was := StringName(animations[_anim[base]])
			if was != &"" and an.animation != was and an.sprite_frames != null and an.sprite_frames.has_animation(was):
				an.animation = was  # the frame goes back to 0 with it: the recorded one is set next
			an.frame = _i[q + Q_FRAME]
	elif n is CanvasItem:
		var ci := n as CanvasItem
		var up := ci.get_parent() as CanvasItem
		if up == null or up.is_visible_in_tree():
			ci.visible = flags & VISIBLE != 0
		ci.modulate = mod
		ci.self_modulate = Color(_f[f + P_SELF], _f[f + P_SELF + 1], _f[f + P_SELF + 2], _f[f + P_SELF + 3])
		ci.z_index = int(_f[f + P_Z])
		if n is Node2D:
			var n2 := n as Node2D
			n2.global_position = Vector2(_f[f + P_POS], _f[f + P_POS + 1])
			n2.scale = Vector2(_f[f + P_SCALE], _f[f + P_SCALE + 1])
			n2.rotation = _f[f + P_ROT]
			if n is Sprite2D:
				var s2 := n as Sprite2D
				if s2.texture != tex:
					s2.texture = tex
				s2.region_enabled = flags & REGION != 0
				if s2.region_enabled:
					s2.region_rect = region
				s2.hframes = maxi(_i[q + Q_HFRAMES], 1)
				s2.vframes = maxi(_i[q + Q_VFRAMES], 1)
				s2.frame = clampi(_i[q + Q_FRAME], 0, s2.hframes * s2.vframes - 1)
				s2.flip_h = flags & FLIP_H != 0
				s2.flip_v = flags & FLIP_V != 0
			elif n is AnimatedSprite2D:
				var a2 := n as AnimatedSprite2D
				var was := StringName(animations[_anim[base]])
				if was != &"" and a2.animation != was and a2.sprite_frames != null and a2.sprite_frames.has_animation(was):
					a2.animation = was  # the frame goes back to 0 with it: the recorded one is set next
				a2.frame = _i[q + Q_FRAME]
				a2.flip_h = flags & FLIP_H != 0
				a2.flip_v = flags & FLIP_V != 0
		elif n is Control:
			var ct := n as Control
			if not (ct.get_parent() is Container):  # a container lays its children out: their place is not ours to write
				ct.position = Vector2(_f[f + P_POS], _f[f + P_POS + 1])
			ct.scale = Vector2(_f[f + P_SCALE], _f[f + P_SCALE + 1])
			ct.rotation = _f[f + P_ROT]
			if n is TextureRect and (n as TextureRect).texture != tex:
				(n as TextureRect).texture = tex
	var names: PackedStringArray = uniform_names[s]
	if not names.is_empty() and _slot_ids[s] == _ids[base]:
		var mat := _shader_material(n)
		if mat != null:
			for j in names.size():
				mat.set_shader_parameter(names[j], _u[base * UNIFORMS + j])


func step(by: int, cam: Camera3D, view: Dictionary = {}, adapter: Object = null) -> void:
	playing = false
	show(at + by, cam, view, adapter)


func toggle_play() -> void:
	playing = not playing and count > 1
	if playing:
		if at >= count - 1:
			at = 0
		_play_ms = Time.get_ticks_msec() - int((offset_s(at) - offset_s(0)) * 1000.0)


func play_tick(cam: Camera3D, view: Dictionary = {}, adapter: Object = null) -> void:
	## While playing: the frame whose recorded time matches the wall clock since play began. Stops on the newest.
	if not playing or not frozen:
		return
	var want := float(Time.get_ticks_msec() - _play_ms) / 1000.0 + offset_s(0)
	var index := at
	while index < count - 1 and offset_s(index + 1) <= want:
		index += 1
	if index != at:
		show(index, cam, view, adapter)
	if at >= count - 1:
		playing = false

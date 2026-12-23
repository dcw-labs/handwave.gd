extends RefCounted
## Handwave's [B] (v3): one key turns what is on screen into an issue. A bundle goes to
## <pins.dir>/tickets/ticket-NNN/: full.png (the frame, with the HUD hidden for it), crop.png (384 px round the
## target), repro.json (scene, camera, player, target, the sensors' readings: what --handwave-repro=ticket-NNN reads
## back, handwave_repro.gd) and ticket.md (Markdown to paste into a Gitea or GitHub issue). A short form of the
## Markdown goes to the clipboard.
## The target is the pin a drawer row chose, else the locked node, else the hovered one, else the view's middle.
## A game adds its own state through an optional HandwaveAdapter.capture_repro (called only when the adapter has it).

const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")
const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Gizmo := preload("res://addons/handwave_gd/handwave_gizmo.gd")
const Matte := preload("res://addons/handwave_gd/handwave_matte.gd")
const Overlap := preload("res://addons/handwave_gd/handwave_overlap.gd")

const VERSION := 1  # repro.json's schema
const REPRO := "repro.json"
const MARKDOWN := "ticket.md"
const FULL := "full.png"
const CROP := "crop.png"
const LIGHTS := 6  # light rows kept in a ticket
const FINE := ["GOOD", "BACKLIT", ""]  # light verdicts that are no alert


## @handwave:action issue — [B], the Issue pill, a drawer row's Bug: save_bundle(hand, {pin, target, frame, clipboard}) writes tickets/ticket-NNN/
static func save_bundle(hand: Node, opts := {}) -> Dictionary:
	## Writes the bundle for the overlay `hand` and returns {id, n, dir, doc, markdown, summary, full, crop, copied}
	## (full and crop: the files' paths, "" with no frame to take: a headless run). {} when the folder cannot be made.
	## opts: pin (the id of the pin it is for; -1), target (a target of the overlay's, in place of the locked or the
	## hovered one), frame (an Image to use in place of a capture), clipboard (true).
	## A coroutine: it waits one drawn frame for the capture. What the bundle says is read before that wait.
	var pins: Pins = hand.pins
	var n := pins.next_ticket()
	var id := Pins.ticket_name(n)
	var to := pins.tickets_dir().path_join(id)
	if DirAccess.make_dir_recursive_absolute(to) != OK:  # made before the wait: a second [B] takes the next number
		return {}
	_keep_out_of_import(pins.dir)
	var found := target_of(hand, opts)
	var doc := build(hand, id, found)
	var frame: Image = opts.get("frame") if opts.get("frame") is Image else await grab(hand)
	var out := {"id": id, "n": n, "dir": to, "doc": doc, "full": "", "crop": "", "copied": false}
	if frame != null and not frame.is_empty():
		if frame.save_png(to.path_join(FULL)) == OK:
			out.full = to.path_join(FULL)
		var cut := Pins.crop(frame, found.screen)
		if cut != null and cut.save_png(to.path_join(CROP)) == OK:
			out.crop = to.path_join(CROP)
	var say := {"dir": to, "full": out.full != "", "crop": out.crop != "", "note": found.note, "pin": found.pin, "related": related_pins(pins, doc),
			"patched": patched_words(hand, doc)}
	out.markdown = markdown(doc, say)
	out.summary = summary(doc, say)
	Pins.write_atomic(to.path_join(REPRO), JSON.stringify(doc, "  ", false))
	var f := FileAccess.open(to.path_join(MARKDOWN), FileAccess.WRITE)
	if f != null:
		f.store_string(out.markdown)
		f.close()
	if not (found.pin as Dictionary).is_empty():  # the pin names its ticket, for the agent that reads the pins
		pins.poll()
		var pin := pins.find(int(found.pin.id))
		if not pin.is_empty():
			pin.ticket = id
			pins.put(pin)
	if bool(opts.get("clipboard", true)):
		out.copied = copy(out.summary)
	return out


static func related_pins(pins: Pins, doc: Dictionary) -> Array:
	## The open pins of the ticket's scene on the ticket's target: [[id, note]]. A ticket filed with [B] alone has
	## no note; what the person said about the thing is in these.
	var out: Array = []
	var key := String((doc.target as Dictionary).get("key", ""))
	if key == "":
		return out
	for pin: Dictionary in pins.pins:
		var src: Variant = (pin.get("hit", {}) as Dictionary).get("src")
		if src is Dictionary and String((src as Dictionary).get("key", "")) == key and not Pins.is_done(pin) \
				and String((pin.get("scene", {}) as Dictionary).get("key", "")) == String((doc.scene as Dictionary).key):
			out.append([int(pin.id), String(pin.get("note", ""))])
	return out


static func patched_words(hand: Node, doc: Dictionary) -> String:
	## The fields the live patch holds for the ticket's target, as words: "pos, scale". "" when it holds none.
	var patch: Variant = hand.get("patch")
	var key := String((doc.target as Dictionary).get("key", ""))
	if patch == null or key == "" or key.begins_with("add:"):
		return ""
	var entry: Variant = (patch.section(String((doc.scene as Dictionary).key)).get("set", {}) as Dictionary).get(key)
	return ", ".join((entry as Dictionary).keys().filter(func(f: String) -> bool: return f != "src" and f != "solid_box")) if entry is Dictionary else ""


static func grab(hand: Node) -> Image:
	## The window's frame with the Handwave HUD hidden for it: one drawn frame, and the HUD is back. null in a headless
	## run (nothing is drawn there, so nothing is waited for).
	if DisplayServer.get_name() == "headless":
		return null
	var layer := hand as CanvasLayer
	var was := layer.visible if layer != null else true
	if layer != null:
		layer.visible = false
	await RenderingServer.frame_post_draw
	var tex := hand.get_tree().root.get_texture() if is_instance_valid(hand) and hand.is_inside_tree() else null
	var frame: Image = tex.get_image() if tex != null else null
	if layer != null and is_instance_valid(layer):
		layer.visible = was
	return frame


static func copy(text: String) -> bool:
	## The text to the clipboard, where there is one (not the headless display, which has none to set).
	if DisplayServer.get_name() == "headless" or not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		return false
	DisplayServer.clipboard_set(text)
	return true


static func _keep_out_of_import(dir: String) -> void:
	## The pictures are not the project's art: a .handwave folder gets its .gdignore, as the pins file gives it.
	if dir.get_file().begins_with(".handwave") and not FileAccess.file_exists(dir.path_join(".gdignore")):
		var ign := FileAccess.open(dir.path_join(".gdignore"), FileAccess.WRITE)
		if ign != null:
			ign.store_string("")
			ign.close()


# --- What the ticket is about

static func target_of(hand: Node, opts := {}) -> Dictionary:
	## {t (the overlay's target, or {}), pin (the pin it is for, or {}), key, path, src, pos (Vector3 or null), screen
	## (Vector2: where the crop is cut), note, place}.
	var view: Dictionary = hand.view
	var cam := view.get("cam") as Camera3D
	var pin_id := int(opts.get("pin", -1))
	var pin: Dictionary = hand.pins.find(pin_id) if pin_id >= 0 else {}
	var t: Dictionary = opts.get("target", {})
	if t.is_empty() and pin.is_empty():
		t = hand.locked if not hand.locked.is_empty() else hand.hover
	if t.is_empty() and not pin.is_empty():
		t = _pin_target(hand, pin)
	var middle := Vector2(hand.get_viewport().get_visible_rect().size) * 0.5
	var out := {"t": t, "pin": pin, "key": "", "path": "", "src": {}, "pos": null, "screen": middle, "note": "", "place": ""}
	if not pin.is_empty():
		var tags := " ".join((pin.get("tags", []) as Array).map(func(tag: Variant) -> String: return "[%s]" % tag))
		out.note = ("%s %s" % [tags, String(pin.get("note", ""))]).strip_edges()
		out.place = String((pin.get("scene", {}) as Dictionary).get("place", ""))
	if not t.is_empty():
		var hit: Dictionary = t.hit
		var at_node: Node = t.get("subject") if t.get("subject") != null else t.get("node")
		out.key = String(t.get("key", ""))
		out.path = String(at_node.get_path()) if at_node != null and at_node.is_inside_tree() else ""
		out.src = t.get("src", {})
		out.pos = hit.pos
		if cam != null:
			out.screen = t.get("screen", Pick.to_screen(view, hit.pos) if not Gizmo.behind(view, hit.pos) else middle)
	elif not pin.is_empty():
		var hit: Dictionary = pin.get("hit", {})
		if hit.get("src") is Dictionary:
			out.src = hit.src
			out.key = String((hit.src as Dictionary).get("key", ""))
		out.path = String(hit.path) if hit.get("path") is String else ""
		out.pos = Pins.position_of(pin)
		if cam != null and not Gizmo.behind(view, out.pos):
			out.screen = Pick.to_screen(view, out.pos)
	elif cam != null:  # nothing locked, hovered or pinned: the point at the view's middle
		var hits: Array = hand._hits_at(middle)
		if not hits.is_empty():
			out.pos = (hits[0] as Dictionary).pos
	if out.place == "":
		out.place = String((out.src as Dictionary).get("place", (hand.scene as Dictionary).get("place", "")))
	return out


static func _pin_target(hand: Node, pin: Dictionary) -> Dictionary:
	## A pin's node as a live target (its light and its overlaps as they are now), or {} when the node is gone, the pin
	## is on the floor, or it is another scene's.
	var hit: Dictionary = pin.get("hit", {})
	var here: Dictionary = hand.scene
	if hand.view.get("cam") == null or not (hit.get("path") is String) or (pin.get("scene", {}) as Dictionary).get("key") != here.get("key"):
		return {}
	var node := hand.get_node_or_null(NodePath(String(hit.path))) as Node3D
	if node == null:
		return {}
	var normal: Array = hit.get("normal", [0, 1, 0])
	return hand._target({"node": node, "kind": "light" if node is Light3D else "mesh", "t": 0.0, "pos": Pins.position_of(pin),
			"normal": Vector3(float(normal[0]), float(normal[1]), float(normal[2]))}, 0, 1)


# --- repro.json

static func build(hand: Node, id: String, found: Dictionary) -> Dictionary:
	## The bundle's repro.json (schema 1): {version, id, created, scene {key, file, host, place}, camera {pos, rot_deg,
	## fov}, player {pos}, target {key, path, src, pos}, frozen_delta, diagnostics {light, overlap, matte},
	## adapter_repro}. Every value is plain JSON.
	var view: Dictionary = hand.view
	var cam := view.get("cam") as Camera3D
	var scene: Dictionary = hand.scene
	var tree := hand.get_tree()
	var file := String(scene.get("file", ""))
	if file == "" and tree.current_scene != null:
		file = tree.current_scene.scene_file_path
	var host := String(scene.get("host", ""))
	if host == "" and tree.current_scene != null:
		host = String(tree.current_scene.name)
	var adapter: Adapter = hand.adapter if hand.adapter != null else Adapter.active()
	var where: Variant = adapter.player_position(view) if cam != null else null
	var t: Dictionary = found.t
	var pin: Dictionary = found.pin
	var doc := {
		"version": VERSION,
		"id": id,
		"created": Time.get_datetime_string_from_system(true) + "Z",
		"scene": {"key": String(scene.get("key", "")), "file": file, "host": host, "place": String(found.place)},
		"camera": {"pos": Pins.v3(cam.global_position) if cam != null else null,
				"rot_deg": Pins.v3(cam.global_rotation_degrees) if cam != null else null, "fov": cam.fov if cam != null else null},
		"player": {"pos": Pins.v3(where) if where is Vector3 else null},
		"target": {"key": String(found.key), "path": String(found.path), "src": plain(found.src),
				"pos": Pins.v3(found.pos) if found.pos is Vector3 else null},
		"frozen_delta": frozen_delta(hand),
		"diagnostics": {
			"light": light_block(t.get("reading", {}), float(hand.weak)) if not t.is_empty() else _pin_light(pin, float(hand.weak)),
			"overlap": overlap_block(hand, t, pin),
			"matte": matte_block(hand, pin),
			"perf": perf_block(hand, pin),
		},
		"adapter_repro": {},
	}
	doc.adapter_repro = _adapter_block(adapter, [view, t, doc])
	return doc


static func frozen_delta(hand: Node) -> int:
	## How many frames back from the live one the scrubber shows (0 or less); 0 when the game is not frozen.
	var scrub: RefCounted = hand.scrub
	return int(scrub.at) - (int(scrub.count) - 1) if scrub != null and bool(scrub.frozen) and int(scrub.count) > 0 else 0


## @handwave:sensor ticket-light — the light meter's reading as a ticket holds it (total, verdict, weak line, N·L, the lights)
static func light_block(reading: Dictionary, weak: float) -> Dictionary:
	if reading.is_empty():
		return {}
	var rows: Array = []
	var lights: Array = reading.get("lights", [])
	for row: Variant in lights.slice(0, LIGHTS):
		if row is Dictionary:
			var r: Dictionary = row
			rows.append({"name": String(r.get("name", "")), "type": String(r.get("type", "")), "state": String(r.get("state", "")),
					"ndl": snappedf(float(r.get("ndl", 0.0)), 0.01), "attenuation": snappedf(float(r.get("attenuation", 0.0)), 0.001),
					"distance": snappedf(float(r.get("distance", 0.0)), 0.01), "contribution": snappedf(float(r.get("contribution", 0.0)), 0.001),
					"shadowed_by": r.get("by")})
	var at: Variant = reading.get("at")
	return {"total": snappedf(float(reading.get("total", 0.0)), 0.001), "verdict": String(reading.get("verdict", "")), "weak": weak,
			"ndl": rows[0].ndl if not rows.is_empty() else null, "ambient": snappedf(float(reading.get("ambient", 0.0)), 0.001),
			"normal_used": String(reading.get("tag", "")), "summary": String(reading.get("summary", "")),
			"at": Pins.v3(at) if at is Vector3 else null, "lights": rows, "model": String(reading.get("model", ""))}


static func _pin_light(pin: Dictionary, weak: float) -> Dictionary:
	## With no live node for it, a pin's ticket carries the reading the pin took at its click.
	var took: Dictionary = pin.get("light", {})
	if took.is_empty():
		return {}
	var rows: Array = []
	for row: Variant in (took.get("lights", []) as Array).slice(0, LIGHTS):
		if row is Dictionary:
			var r: Dictionary = row
			rows.append({"name": r.get("name", ""), "type": r.get("type", ""), "state": r.get("state", ""), "ndl": r.get("ndl", 0.0),
					"attenuation": r.get("attenuation", 0.0), "distance": r.get("distance", 0.0), "contribution": r.get("contribution", 0.0),
					"shadowed_by": r.get("shadowed_by")})
	var verdict := String(took.get("verdict", ""))
	return {"total": took.get("total", 0.0), "verdict": verdict.get_slice(":", 0).to_upper(), "weak": weak, "ndl": rows[0].ndl if not rows.is_empty() else null,
			"ambient": took.get("ambient", 0.0), "normal_used": took.get("normal_used", ""), "summary": verdict.get_slice(": ", 1) if ": " in verdict else "",
			"at": (pin.get("hit", {}) as Dictionary).get("position"), "lights": rows, "model": took.get("model", ""), "recorded": "at the pin"}


## @handwave:sensor ticket-overlap — Layer V's faults of the target as a ticket holds them (read now, [O] on or off)
static func overlap_block(hand: Node, t: Dictionary, pin: Dictionary) -> Array:
	var subject: Variant = t.get("subject")
	if not (subject is Node3D) or hand.view.get("cam") == null:
		return ((pin.get("spatial", {}) as Dictionary).get("overlaps", []) as Array).duplicate(true)
	var faults: Array[Dictionary] = hand.faults
	if not bool(hand.overlap_on):
		faults = Overlap.find(Overlap.gather(hand.view, hand.nodes, (t.hit as Dictionary).pos))
	var mine := Overlap.of_node(faults, subject)
	var out := Overlap.for_pin(mine)
	for i in out.size():
		(out[i] as Dictionary).words = Overlap.words(mine[i])
		(out[i] as Dictionary).depth_cm = roundi(float(mine[i].depth) * 100.0)
	return out


## @handwave:sensor ticket-matte — the loupe's reading ([M]) as a ticket holds it; {} with the loupe off
static func matte_block(hand: Node, pin: Dictionary) -> Dictionary:
	var m: Dictionary = hand.matte
	if bool(hand.matte_on) and not m.is_empty() and bool(m.get("ok", false)):
		return plain(Matte.for_pin(m))
	return (pin.get("alpha", {}) as Dictionary).duplicate(true)


## @handwave:sensor ticket-perf — rolling 2-second perf summary (and frozen-frame perf when frozen) attached to a ticket's diagnostics
static func perf_block(hand: Node, pin: Dictionary) -> Dictionary:
	var scrub: Variant = hand.get("scrub")
	var out: Dictionary = {}
	if scrub != null:
		var frozen := bool(scrub.frozen)
		out = scrub.perf_summary(frozen)
		if frozen:
			var fp: Dictionary = scrub.perf_at(int(scrub.at))
			if not fp.is_empty():
				out["frame"] = fp
	if out.is_empty() and pin.get("perf") is Dictionary:
		out = (pin.perf as Dictionary).duplicate(true)
	return plain(out) if not out.is_empty() else {}


static func _adapter_block(adapter: Adapter, args: Array) -> Dictionary:
	## The game's own state for the repro: HandwaveAdapter.capture_repro(view, target, doc), when the adapter has one
	## (it is called with as many of those as it takes). {} without it.
	if adapter == null or not adapter.has_method(&"capture_repro"):
		return {}
	var got: Variant = adapter.callv(&"capture_repro", args.slice(0, mini(adapter.get_method_argument_count(&"capture_repro"), args.size())))
	return plain(got) if got is Dictionary else {}


static func plain(v: Variant) -> Variant:
	## A value as JSON can hold it: vectors as arrays, a colour as #hex, a node as its path.
	if v is Dictionary:
		var d := {}
		for k: Variant in v:
			d[String(k)] = plain(v[k])
		return d
	if v is Array or v is PackedStringArray or v is PackedFloat32Array or v is PackedInt32Array or v is PackedVector2Array or v is PackedVector3Array:
		var a: Array = []
		for item: Variant in v:
			a.append(plain(item))
		return a
	if v is Vector3:
		return Pins.v3(v)
	if v is Vector2 or v is Vector2i:
		return [v.x, v.y]
	if v is Color:
		return "#" + (v as Color).to_html(true)
	if v is StringName or v is NodePath:
		return String(v)
	if v is Node:
		return String((v as Node).get_path()) if (v as Node).is_inside_tree() else String((v as Node).name)
	if v is Object:
		return str(v)
	return v


# --- ticket.md

static func alert(doc: Dictionary) -> String:
	## What the sensors say is wrong, loudest first: an overlap, a weak or dead light, a fringe, a frozen frame. "".
	var d: Dictionary = doc.diagnostics
	var overlaps: Array = d.overlap
	if not overlaps.is_empty():
		var first: Dictionary = overlaps[0]
		return String(first.get("words", "OVERLAP: %d cm with %s" % [roundi(float(first.get("depth", 0.0)) * 100.0), first.get("with", "?")]))
	var light: Dictionary = d.light
	if not light.is_empty() and not (String(light.get("verdict", "")) in FINE):
		return "light %s %.2f (weak under %.2f)" % [light.verdict, float(light.get("total", 0.0)), float(light.get("weak", 0.0))]
	var matte: Dictionary = d.matte
	if int(matte.get("fringe", 0)) > 0:
		return "%d fringe texel%s at alpha %.2f" % [int(matte.fringe), "" if int(matte.fringe) == 1 else "s", float((matte.get("rgba", [0, 0, 0, 1]) as Array)[3])]
	if int(doc.frozen_delta) != 0:
		return "frame %+d of the replay" % int(doc.frozen_delta)
	var perf: Dictionary = d.get("perf", {}) if d.get("perf") is Dictionary else {}
	if int(perf.get("spikes", 0)) > 0:
		return "hitch %.1f ms (%d spike%s)" % [float(perf.get("max_ms", 0.0)), int(perf.spikes), "" if int(perf.spikes) == 1 else "s"]
	return ""


## @handwave:ui-slot ticket-title — an issue's title: [<scene>] <target key> — <the note, else the loudest sensor alert>
static func title(doc: Dictionary, note := "") -> String:
	var scene: Dictionary = doc.scene
	var name := String(scene.key) if String(scene.key) != "" else String(scene.file).get_file().get_basename()
	var key := String((doc.target as Dictionary).key)
	var what := note if note != "" else alert(doc)
	return "[%s] %s — %s" % [name if name != "" else "scene", key if key != "" else "view", what if what != "" else "triage"]


static func command(doc: Dictionary) -> String:
	## The line that opens the scene on the ticket's camera and target.
	var out := Pins.out_dir_from_args()
	return "godot --path . %s -- --handwave-repro=%s%s" % [String((doc.scene as Dictionary).file), doc.id, " --handwave-out=%s" % out if out != "" else ""]


static func shown(path: String) -> String:
	## A file as the issue names it: from the project's root when it is inside the project.
	var local := ProjectSettings.localize_path(path)
	return local.trim_prefix("res://") if local.begins_with("res://") else path


## @handwave:sensor ticket-readings — the Sensors lines of ticket.md: Light, Layer V, Matte, Scrubber
static func sensor_lines(doc: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	var d: Dictionary = doc.diagnostics
	var light: Dictionary = d.light
	if light.is_empty():
		lines.append("- **Light:** no reading")
	else:
		var rows: Array = light.get("lights", [])
		var by := ""
		if not rows.is_empty():
			by = " · N·L %+.2f from `%s` (%s)" % [float(rows[0].ndl), rows[0].name, rows[0].state]
		lines.append("- **Light:** total %.2f · **%s** (weak under %.2f)%s · ambient %.2f%s%s" % [float(light.get("total", 0.0)), light.get("verdict", "?"),
				float(light.get("weak", 0.0)), by, float(light.get("ambient", 0.0)), " · %s" % light.summary if String(light.get("summary", "")) != "" else "",
				" · read %s" % light.recorded if light.has("recorded") else ""])
	var overlaps: Array = d.overlap
	if overlaps.is_empty():
		lines.append("- **Overlap:** no overlap (visual boxes)" if String((doc.target as Dictionary).path) != "" else "- **Overlap:** no node to test")
	for o: Dictionary in overlaps:
		var mtv: Array = o.get("mtv", [0, 0, 0])
		lines.append("- **Overlap:** %s · %d cm (%.2f m) into `%s` · %s · clear by (%+.2f, %+.2f) m in x, z" % [o.get("words", "OVERLAP"),
				roundi(float(o.get("depth", 0.0)) * 100.0), float(o.get("depth", 0.0)), o.get("with", "?"), o.get("kind", ""), float(mtv[0]), float(mtv[2])])
	var matte: Dictionary = d.matte
	if matte.is_empty():
		lines.append("- **Matte:** loupe off ([M] reads the texels)")
	else:
		var sort: Dictionary = matte.get("sort", {})
		var order: Array = sort.get("order", []) if sort.get("order") is Array else []
		lines.append("- **Matte:** `%s` alpha %.3f · fringe %d · leak %d · semi %d · draw order %s/%s%s · texel (%s) of `%s` · %s" % [matte.get("hex", "?"),
				float((matte.get("rgba", [0, 0, 0, 0]) as Array)[3]), int(matte.get("fringe", 0)), int(matte.get("leak", 0)), int(matte.get("semi", 0)),
				sort.get("rank", "?"), sort.get("of", "?"), " (%s)" % " > ".join(order.slice(0, 4)) if order.size() > 1 else "",
				", ".join((matte.get("texel", []) as Array).map(func(c: Variant) -> String: return str(int(c)))), String(matte.get("texture", "")).get_file(), matte.get("verdict", "")])
	var back := int(doc.frozen_delta)
	lines.append("- **Scrubber:** frozen %d frame%s back (frame offset %+d)" % [-back, "" if back == -1 else "s", back] if back != 0
			else "- **Scrubber:** frame offset 0 (the live frame)")
	var perf: Dictionary = d.get("perf", {}) if d.get("perf") is Dictionary else {}
	if not perf.is_empty():
		var spikes := int(perf.get("spikes", 0))
		var worst: Dictionary = perf.get("worst", {}) if perf.get("worst") is Dictionary else {}
		var wbits: PackedStringArray = []
		if int(worst.get("draws", 0)) > 0:
			wbits.append("%d draws" % int(worst.draws))
		if int(worst.get("nodes_added", 0)) > 0:
			wbits.append("+%d nodes" % int(worst.nodes_added))
		if String(worst.get("site", "")) != "":
			wbits.append("at `%s`" % String(worst.site))
		var extra := " · worst: " + ", ".join(wbits) if not wbits.is_empty() else ""
		lines.append("- **Perf (%d frames):** avg %.1f ms · p95 %.1f ms · peak %.1f ms%s%s" % [int(perf.get("samples", 0)),
				float(perf.get("avg_ms", 0.0)), float(perf.get("p95_ms", 0.0)), float(perf.get("max_ms", 0.0)),
				" · **%d spike%s (>33 ms)**" % [spikes, "" if spikes == 1 else "s"] if spikes > 0 else "", extra])
	return lines


## @handwave:ui-slot ticket-markdown — ticket.md's layout: title, scene, Target, Sensors, Files, Reproduce
static func markdown(doc: Dictionary, say := {}) -> String:
	## The issue's body. say: {dir (the bundle's folder), full, crop (those pictures were written), note, pin}.
	var target: Dictionary = doc.target
	var src: Dictionary = target.src
	var scene: Dictionary = doc.scene
	var dir := String(say.get("dir", ""))
	var pin: Dictionary = say.get("pin", {})
	var lines: PackedStringArray = []
	lines.append("# %s" % title(doc, String(say.get("note", ""))))
	lines.append("")
	lines.append("**Title:** `%s`" % title(doc, String(say.get("note", ""))))
	lines.append("")
	lines.append("- **Ticket:** `%s` · %s" % [doc.id, doc.created])
	lines.append("- **Scene:** `%s` · `%s` · host `%s`%s" % [scene.key, scene.file, scene.host, " · place `%s`" % scene.place if String(scene.place) != "" else ""])
	if not pin.is_empty():
		lines.append("- **Pin:** #%d · %s" % [int(pin.id), say.get("note", "")])
	else:
		for row: Array in say.get("related", []):
			lines.append("- **Pin on this target:** #%d · %s" % [int(row[0]), row[1]])
		if (say.get("related", []) as Array).is_empty():
			lines.append("- **Note:** none. This ticket was filed with [B] on the target, with no pin: it records the place and the readings, not what is wrong")
	if String(say.get("patched", "")) != "":
		lines.append("- **Live patch:** this target has an entry (%s): the game shows it edited, the scene on disk does not have it yet" % say.patched)
	var note_alert := alert(doc)
	if note_alert != "":
		lines.append("- **Alert:** %s" % note_alert)
	lines.append("")
	lines.append("## Target")
	lines.append("")
	lines.append("- **key:** `%s`" % (target.key if String(target.key) != "" else "(none: the view)"))
	lines.append("- **node:** `%s`" % (target.path if String(target.path) != "" else "(none)"))
	if not src.is_empty():
		lines.append("- **category:** %s%s%s" % [src.get("cat", "?"), " · id `%s`" % src.id if String(src.get("id", "")) != "" else "",
				" · asset `%s`" % src.asset if String(src.get("asset", "")) != "" else ""])
	var pos: Variant = target.pos
	lines.append("- **world pos:** %s" % ("(%.2f, %.2f, %.2f)" % [float(pos[0]), float(pos[1]), float(pos[2])] if pos is Array else "(none)"))
	if String(src.get("at", "")) != "":
		lines.append("- **at:** `%s` (the builder's call chain, outermost first: the first line is in `fn`, the last is where the node was added)" % src.at)
		lines.append("- **fn:** `%s`" % src.get("fn", ""))
	else:
		lines.append("- **at:** untagged (a baked or untracked node)")
	var cam: Dictionary = doc.camera
	if cam.pos is Array:
		lines.append("- **camera:** pos (%.2f, %.2f, %.2f) · rot (%.1f, %.1f, %.1f)° · fov %.1f" % [float(cam.pos[0]), float(cam.pos[1]), float(cam.pos[2]),
				float(cam.rot_deg[0]), float(cam.rot_deg[1]), float(cam.rot_deg[2]), float(cam.fov)])
	lines.append("")
	lines.append("## Sensors")
	lines.append("")
	lines.append_array(sensor_lines(doc))
	lines.append("")
	lines.append("## Files")
	lines.append("")
	if bool(say.get("crop", false)):
		lines.append("![crop](%s)" % CROP)
		lines.append("")
	for f: Array in [[CROP, bool(say.get("crop", false))], [FULL, bool(say.get("full", false))], [REPRO, true]]:
		lines.append("- `%s`%s" % [shown(dir.path_join(f[0])), "" if f[1] else " (not written: no frame to take in a headless run)"])
	lines.append("")
	lines.append("## Reproduce")
	lines.append("")
	lines.append("```sh")
	lines.append(command(doc))
	lines.append("```")
	lines.append("")
	lines.append("## For an agent")
	lines.append("")
	lines.append("```sh")
	lines.append("HW=\"python3 addons/handwave_gd/cli/handwave.py\"")
	lines.append("$HW pins --open                 # what the person wrote, pin by pin")
	lines.append("$HW show                        # the live patch: what they already changed in the game")
	if String(target.key) != "":
		lines.append("$HW set \"%s\" \"%s\" pos=x,y,z   # try a fix live (absolute world values); revert takes it back" % [scene.key, target.key])
	lines.append("$HW promote \"%s\"   # the scene-file diff, or the builder line to edit" % scene.key)
	lines.append("```")
	lines.append("")
	return "\n".join(lines)


static func summary(doc: Dictionary, say := {}) -> String:
	## The clipboard's short form: the title, the target in one line, the sensors, the bundle and the command.
	var target: Dictionary = doc.target
	var src: Dictionary = target.src
	var lines: PackedStringArray = []
	lines.append("**%s**" % title(doc, String(say.get("note", ""))))
	lines.append("")
	var pos: Variant = target.pos
	lines.append("- **Target:** `%s`%s%s" % [target.key if String(target.key) != "" else "view", " at (%.2f, %.2f, %.2f)" % [float(pos[0]), float(pos[1]), float(pos[2])] if pos is Array else "",
			" · `%s` in `%s`" % [src.at, src.get("fn", "")] if String(src.get("at", "")) != "" else ""])
	lines.append_array(sensor_lines(doc))
	lines.append("- **Bundle:** `%s` (%s%s%s, %s)" % [shown(String(say.get("dir", ""))), CROP + ", " if bool(say.get("crop", false)) else "",
			FULL + ", " if bool(say.get("full", false)) else "", REPRO, MARKDOWN])
	lines.append("- **Repro:** `%s`" % command(doc))
	return "\n".join(lines) + "\n"

extends RefCounted
## Handwave's Camera Bookmarks (bookmarks.json), the game's side: saved hero camera angles per scene, their latest
## HUD-less PNG captures and center light readings, CLI/MCP `view` and `capture` requests, and the passive
## auto-capture policy (`auto_capture`) with its ring of quiet shots (`auto_shots`, captures/auto-<NNN>.png).
## Polled every 0.5 s with one stat check (handwave_pins.gd's protocol); zero disk reads when absent. Every write
## takes <file>.lock, re-reads bookmarks.json first so concurrent CLI/MCP edits or requests are preserved, carries
## every top-level key it does not change, bumps `rev`, and writes atomically via .tmp + rename.
## The passive criteria's rules (first arrival, hitch, dark dwell, cooldowns, distance, ring) are functions here that
## take the clock and the reading as arguments: the overlay feeds them, and the selfcheck can too.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")

const FILE := "bookmarks.json"
const CAPTURE_DIR := "captures"
const REQUEST_TTL_S := 30.0  # cli/bookmarks.py (REQUEST_TTL_S) is the same: change both
const AUTO_TRIGGERS := ["enter", "hitch", "dark"]  # cli/bookmarks.py (AUTO_TRIGGERS) is the same: change both
const AUTO_DEFAULTS := {  # cli/bookmarks.py (AUTO_DEFAULTS) is the same: change both
	"on_enter": false, "on_hitch": false, "on_dark": false,
	"hitch_ms": 33.0, "hitch_cooldown_s": 5.0,
	"dark_s": 1.5, "dark_cooldown_s": 10.0, "dark_move_m": 3.0,
	"max_shots": 20,
}
const UNATTENDED_SETTING := "handwave/bookmarks/unattended_capture"  # a project's own yes to agent captures while the person plays
const ENTER_SETTLE_S := 1.0  # an arrival's shot waits this long after the scene came, so it shows the room built
const INT_KEYS := ["rev", "req_rev", "count", "patch_rev", "from_pin", "seq", "shot_seq", "max_shots", "draw_calls", "primitives", "objects", "nodes_added"]  # JSON gives Godot every number as a float: these go back to whole numbers before a write
const KNOWN_KEYS := ["version", "rev", "written", "bookmarks", "request", "last_capture", "auto_capture", "auto_shots", "shot_seq"]

var dir := ""
var items: Array = []  # of Dictionary, in order
var rev := 0
var changes := 0  # bumps on each read or write: the Views panel rebuilds only when this changes
var request := {}
var last_capture := {}
var auto_capture := {}  # the file's policy as written (config() lays it over AUTO_DEFAULTS)
var shots: Array = []  # the passive ring, oldest first
var shot_seq := 0  # the last shot's number: never down, though the ring drops old shots
var any_auto := false  # one of the three criteria is on: the overlay's per-frame look costs nothing while false
var _extra := {}  # top-level keys this script does not know, written back as they were read
var _entered := {}  # scene keys arrived in this run (on_enter shoots each once)
var _last_hitch_s := -1.0e9
var _last_dark_s := -1.0e9
var _last_dark_at := Vector3.INF
var _dark_since := -1.0
var _seen := 0
var _mtime := -1
var _handled_req_rev := 0


func _init(out_dir := "") -> void:
	dir = out_dir if out_dir != "" else Pins.default_dir()
	load_file()


func path() -> String:
	return dir.path_join(FILE)


static func _utc_iso() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


static func safe_slug(raw: String, fallback := "view") -> String:
	var low := raw.strip_edges().to_lower()
	var out := ""
	var dash := false
	for i in low.length():
		var ch := low.unicode_at(i)
		var ok := (ch >= 97 and ch <= 122) or (ch >= 48 and ch <= 57)
		if ok:
			out += char(ch)
			dash = false
		elif not dash and out != "":
			out += "-"
			dash = true
		if out.length() >= 32:
			break
	out = out.trim_suffix("-")
	return out if out != "" else fallback


static func unique_slug(name: String, existing: Array) -> String:
	var taken := {}
	for it: Variant in existing:
		if it is Dictionary:
			taken[String((it as Dictionary).get("id", ""))] = true
	var base := safe_slug(name, "view")
	if not taken.has(base):
		return base
	var n := 2
	while taken.has("%s-%d" % [base, n]):
		n += 1
	return "%s-%d" % [base, n]


static func camera_dict(cam: Camera3D) -> Dictionary:
	var out := {
		"position": Pins.v3(cam.global_position),
		"rot_deg": Pins.v3(cam.global_rotation_degrees),
		"basis": [Pins.v3(cam.global_basis.x), Pins.v3(cam.global_basis.y), Pins.v3(cam.global_basis.z)],
		"fov": snappedf(cam.fov, 0.01),
		"projection": "orthogonal" if cam.projection == Camera3D.PROJECTION_ORTHOGONAL else "perspective",
		"size": snappedf(cam.size, 0.001),
	}
	return out


static func scene_dict(scene: Dictionary) -> Dictionary:
	var out := {"key": str(scene.get("key", ""))}
	var f := str(scene.get("file")) if scene.get("file") is String or scene.get("file") is StringName else ""
	if f != "":
		out["file"] = f
	var pl := str(scene.get("place")) if scene.get("place") is String or scene.get("place") is StringName else ""
	if pl != "":
		out["place"] = pl
	if scene.has("room") and scene.room != null:
		out["room"] = scene.room
	return out


func load_file(mine := false) -> bool:
	var p := path()
	if not FileAccess.file_exists(p):
		if _seen == 0 and items.is_empty() and request.is_empty():
			return false
		items = []
		request = {}
		last_capture = {}
		auto_capture = {}
		shots = []
		any_auto = false
		_extra = {}
		_seen = 0
		_mtime = -1
		_handled_req_rev = 0
		changes += 1
		return true
	var got := Pins.read_json(p, mine)
	var doc: Variant = got.get("doc")
	if not (doc is Dictionary) or not ((doc as Dictionary).get("bookmarks") is Array):
		return false
	var d := _whole(doc) as Dictionary
	items = (d.bookmarks as Array).filter(func(b: Variant) -> bool:
		return b is Dictionary and String((b as Dictionary).get("id", "")) != "" and (b as Dictionary).get("camera") is Dictionary)
	request = (d.request as Dictionary) if d.get("request") is Dictionary else {}
	last_capture = (d.last_capture as Dictionary) if d.get("last_capture") is Dictionary else {}
	auto_capture = (d.auto_capture as Dictionary) if d.get("auto_capture") is Dictionary else {}
	shots = (d.auto_shots as Array).filter(func(s: Variant) -> bool: return s is Dictionary) if d.get("auto_shots") is Array else []
	shot_seq = maxi(shot_seq, int(d.get("shot_seq", 0)))
	_extra = {}
	for k: Variant in d.keys():
		if not (String(k) in KNOWN_KEYS):
			_extra[k] = d[k]
	var cfg := config()
	any_auto = bool(cfg.on_enter) or bool(cfg.on_hitch) or bool(cfg.on_dark)
	rev = maxi(rev, int(d.get("rev", 0)))
	_seen = int(got.hash)
	changes += 1
	return true


## @handwave:sensor bookmarks — bookmarks.json, looked at with one stat a poll: poll() returns {changed, request}, where `request` is a fresh unexpired CLI/MCP view or capture command (consumed once per request.rev)
func poll(now_unix := -1.0) -> Dictionary:
	var p := path()
	var changed := false
	if not FileAccess.file_exists(p):
		if _seen != 0:
			changed = load_file()
	elif not Pins.quiet(p, _mtime) and not Pins.locked(p):
		var stamp := int(FileAccess.get_modified_time(p))
		if FileAccess.get_file_as_string(p).hash() == _seen:
			_mtime = stamp
		elif load_file():
			_mtime = stamp
			changed = true
	var pending := take_request(now_unix)
	return {"changed": changed, "request": pending}


func take_request(now_unix := -1.0) -> Dictionary:
	if request.is_empty():
		return {}
	var rrev := int(request.get("rev", 0))
	if rrev <= _handled_req_rev:
		return {}
	var exp := float(request.get("expires", 0.0))
	var now_t := Time.get_unix_time_from_system() if now_unix < 0.0 else now_unix
	if exp > 0.0 and now_t > exp:
		_handled_req_rev = rrev
		return {}
	_handled_req_rev = rrev
	return request.duplicate(true)


static func _whole(v: Variant, key := "") -> Variant:
	## The read file with INT_KEYS as ints again: a value the game read and writes back keeps the schema's integer.
	if v is Dictionary:
		var out := {}
		for k: Variant in (v as Dictionary).keys():
			out[k] = _whole((v as Dictionary)[k], str(k))
		return out
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _whole(x, key))
	if v is float and key in INT_KEYS and is_equal_approx(v, roundf(v)):
		return int(v)
	return v


func for_scene(scene: Dictionary) -> Array:
	var key := String(scene.get("key", ""))
	if key == "":
		return []
	var room: Variant = scene.get("room")
	return items.filter(func(b: Dictionary) -> bool:
		var sc: Dictionary = b.get("scene", {}) if b.get("scene") is Dictionary else {}
		if String(sc.get("key", "")) != key:
			return false
		if sc.has("room") and sc.room != null and room != null:
			return sc.room == room
		return true)


func find(id: String) -> Dictionary:
	var key := id.strip_edges()
	if key == "":
		return {}
	for b: Dictionary in items:
		if String(b.get("id", "")) == key:
			return b
	var low := key.to_lower()
	for b: Dictionary in items:
		if String(b.get("name", "")).strip_edges().to_lower() == low:
			return b
	return {}


func _write_locked(stamp: String) -> Error:
	rev += 1
	changes += 1
	var doc := {"version": 1, "rev": rev, "written": stamp, "bookmarks": items}
	if not request.is_empty():
		doc["request"] = request
	if not last_capture.is_empty():
		doc["last_capture"] = last_capture
	if not auto_capture.is_empty():
		doc["auto_capture"] = auto_capture
	if not shots.is_empty() or shot_seq > 0:
		doc["auto_shots"] = shots
		doc["shot_seq"] = shot_seq
	for k: Variant in _extra.keys():
		doc[k] = _extra[k]
	var raw := JSON.stringify(doc, "  ", false)
	var err := Pins.write_atomic(path(), raw, true)
	if err == OK:
		_seen = raw.hash()
		_mtime = int(FileAccess.get_modified_time(path()))
	return err


## @handwave:action bookmark-save — saves or updates a camera bookmark in bookmarks.json under <file>.lock (re-reading first so CLI/MCP additions are preserved)
func save_bookmark(name: String, scene: Dictionary, cam: Camera3D, note := "", id := "") -> Dictionary:
	if cam == null or not is_instance_valid(cam):
		return {}
	return save_pose(name, scene, camera_dict(cam), note, id)


## @handwave:action bookmark-save-pose — saves or updates a view from a camera pose ({position, rot_deg or basis, fov, projection, size}) rather than a live camera: a pin's camera (Save as View) or a pose worked out by Auto-frame. `extra` adds fields (auto, from_pin). A new pose drops the old capture, so the view reads stale until it is shot again
func save_pose(name: String, scene: Dictionary, cam: Dictionary, note := "", id := "", by := "overlay", extra := {}) -> Dictionary:
	var got := save_many([{"name": name, "scene": scene, "camera": cam, "note": note, "id": id, "by": by, "extra": extra}])
	return got[0] if not got.is_empty() else {}


func save_many(rows: Array) -> Array:
	## Several views in one write, one lock (Auto-frame's four): each row {name, scene, camera, note?, id?, by?, extra?}.
	## A row whose id is taken replaces that view; its note is kept when the row has none.
	Pins.take_lock(path())
	if FileAccess.file_exists(path()):
		load_file(true)
	var out: Array = []
	var stamp := _utc_iso()
	for r: Variant in rows:
		if not (r is Dictionary):
			continue
		var entry := _put_pose(r as Dictionary, stamp)
		if not entry.is_empty():
			out.append(entry)
	var err := _write_locked(stamp) if not out.is_empty() else OK
	Pins.drop_lock(path())
	return out if err == OK else []


func _put_pose(row: Dictionary, stamp: String) -> Dictionary:
	var scene: Dictionary = row.get("scene", {}) if row.get("scene") is Dictionary else {}
	var cam: Dictionary = row.get("camera", {}) if row.get("camera") is Dictionary else {}
	if String(scene.get("key", "")) == "" or cam.is_empty():
		return {}
	var name := String(row.get("name", ""))
	var note := String(row.get("note", ""))
	var id := String(row.get("id", ""))
	var label := name.strip_edges()
	if label == "":
		label = "View %d" % (for_scene(scene).size() + 1)
	var bm_id := id.strip_edges()
	if bm_id == "":
		bm_id = unique_slug(label, items)
	var entry := {
		"id": bm_id,
		"name": label,
		"scene": scene_dict(scene),
		"camera": cam,
		"note": note.strip_edges(),
		"by": String(row.get("by", "overlay")),
		"time": stamp,
	}
	if row.get("extra") is Dictionary:
		entry.merge(row.extra as Dictionary, true)
	var replaced := false
	for i in items.size():
		var old: Dictionary = items[i]
		if String(old.get("id", "")) == bm_id:
			if entry.note == "" and String(old.get("note", "")) != "":
				entry.note = String(old.note)
			if old.get("capture") is Dictionary and str(old.get("camera")) == str(cam):  # a new pose: the old picture goes
				entry["capture"] = old.capture
			items[i] = entry
			replaced = true
			break
	if not replaced:
		items.append(entry)
	return entry


func remove(id: String) -> bool:
	var key := id.strip_edges()
	if key == "":
		return false
	Pins.take_lock(path())
	if FileAccess.file_exists(path()):
		load_file(true)
	var kept: Array = []
	var gone := false
	for b: Dictionary in items:
		if String(b.get("id", "")) == key:
			gone = true
		else:
			kept.append(b)
	if not gone:
		Pins.drop_lock(path())
		return false
	items = kept
	var err := _write_locked(_utc_iso())
	Pins.drop_lock(path())
	return err == OK


func save_image(frame: Image, scene_key: String, id: String) -> String:
	## Saves a full HUD-less bookmark screenshot atomically to captures/bm-<scene>-<id>.png. Returns relative path or "".
	if frame == null or frame.is_empty():
		return ""
	Pins.guard(dir)
	var rel := "%s/bm-%s-%s.png" % [CAPTURE_DIR, safe_slug(scene_key, "scene"), safe_slug(id, "view")]
	var to := dir.path_join(rel)
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var tmp := to + ".tmp.png"
	if frame.save_png(tmp) != OK:
		return ""
	return rel if DirAccess.rename_absolute(tmp, to) == OK else ""


## @handwave:action bookmark-record-captures — writes capture paths, timestamps and center light readings onto bookmarks.json under <file>.lock, along with `last_capture` so waiting CLI/MCP callers wake immediately
func record_captures(results: Array, scene_key: String, req_rev := 0, headless := false, patch_rev := 0, framed: Array = []) -> Dictionary:
	Pins.take_lock(path())
	if FileAccess.file_exists(path()):
		load_file(true)
	var stamp := _utc_iso()
	var by_id := {}
	var summary_items: Array = []
	for r: Variant in results:
		if not (r is Dictionary):
			continue
		var row := r as Dictionary
		var bid := String(row.get("id", ""))
		if bid == "":
			continue
		var cap := {
			"image": row.get("image") if row.get("image") is String and String(row.image) != "" else null,
			"captured_at": String(row.get("captured_at", stamp)),
			"patch_rev": patch_rev,
		}
		if row.get("light") is Dictionary and not (row.light as Dictionary).is_empty():
			cap["light"] = row.light
		by_id[bid] = cap
		var item_sum := {
			"id": bid,
			"name": String(row.get("name", bid)),
			"image": cap.image,
			"captured_at": cap.captured_at,
		}
		if cap.has("light"):
			item_sum["light"] = cap.light
		summary_items.append(item_sum)
	for i in items.size():
		var b: Dictionary = items[i]
		var bid := String(b.get("id", ""))
		if by_id.has(bid):
			b["capture"] = by_id[bid]
			items[i] = b
	last_capture = {
		"req_rev": req_rev,
		"scene": scene_key,
		"count": summary_items.size(),
		"headless": headless,
		"written": stamp,
		"status": "done",
		"items": summary_items,
	}
	if not framed.is_empty():
		last_capture["auto_framed"] = framed
	if int(request.get("rev", 0)) == req_rev and req_rev > 0:
		request.erase("status")
		request.erase("why")
	var err := _write_locked(stamp)
	Pins.drop_lock(path())
	return last_capture if err == OK else {}


## @handwave:action bookmark-hold-request — an agent's capture request the game holds for the person (they are at play): `request.status` "deferred" and its why go into bookmarks.json under <file>.lock, so `bookmarks capture --wait` can say so; `expired` instead writes a `last_capture` with status "expired" and count 0 when nobody let it run before `expires`
func hold_request(req_rev: int, why: String) -> bool:
	Pins.take_lock(path())
	if FileAccess.file_exists(path()):
		load_file(true)
	var ok := int(request.get("rev", 0)) == req_rev
	if ok:
		request["status"] = "deferred"
		request["why"] = why
		ok = _write_locked(_utc_iso()) == OK
	Pins.drop_lock(path())
	return ok


func expire_request(req_rev: int, scene_key: String, why: String) -> Dictionary:
	Pins.take_lock(path())
	if FileAccess.file_exists(path()):
		load_file(true)
	var stamp := _utc_iso()
	last_capture = {"req_rev": req_rev, "scene": scene_key, "count": 0, "headless": false, "written": stamp,
			"status": "expired", "why": why, "items": []}
	if int(request.get("rev", 0)) == req_rev:
		request.erase("status")
		request.erase("why")
	var err := _write_locked(stamp)
	Pins.drop_lock(path())
	return last_capture if err == OK else {}


# --- Stale views

static func is_stale(bm: Dictionary, patch_rev: int) -> bool:
	## Never captured, or the patch moved on since: a headless capture (no image) still counts as captured.
	var cap: Variant = bm.get("capture")
	if not (cap is Dictionary):
		return true
	return int((cap as Dictionary).get("patch_rev", 0)) < patch_rev


func stale_ids(scene: Dictionary, patch_rev: int) -> Array:
	var out: Array = []
	for b: Dictionary in for_scene(scene):
		if is_stale(b, patch_rev):
			out.append(String(b.get("id", "")))
	return out


# --- Passive auto-capture: the policy, the rules and the ring

func config() -> Dictionary:
	## AUTO_DEFAULTS, with the file's auto_capture over them; `unattended` is the file's (the Views toggle) or the
	## project setting's.
	var cfg := AUTO_DEFAULTS.duplicate()
	for k: Variant in auto_capture.keys():
		if cfg.has(k):
			cfg[k] = auto_capture[k]
	cfg["unattended"] = bool(auto_capture.get("unattended", false)) or bool(ProjectSettings.get_setting(UNATTENDED_SETTING, false))
	return cfg


func on(trigger: String) -> bool:
	return bool(config().get("on_" + trigger, false))


## @handwave:action bookmark-auto-set — the Views panel's Auto pills: turns on_enter, on_hitch, on_dark or unattended on or off in bookmarks.json's auto_capture under <file>.lock (`unattended` is set here only: the CLI and the MCP server refuse it)
func set_auto(changes: Dictionary) -> bool:
	Pins.take_lock(path())
	if FileAccess.file_exists(path()):
		load_file(true)
	for k: Variant in changes.keys():
		if AUTO_DEFAULTS.has(k) or String(k) == "unattended":
			auto_capture[k] = changes[k]
	var cfg := config()
	any_auto = bool(cfg.on_enter) or bool(cfg.on_hitch) or bool(cfg.on_dark)
	var err := _write_locked(_utc_iso())
	Pins.drop_lock(path())
	return err == OK


## @handwave:sensor auto-enter — on_enter's rule: true once per scene key a run, the first time it is asked after the scene came (the overlay asks ENTER_SETTLE_S later, so the room is built)
func enter_due(scene_key: String) -> bool:
	if scene_key == "" or not on("enter") or _entered.has(scene_key):
		return false
	_entered[scene_key] = true
	return true


## @handwave:sensor auto-hitch — on_hitch's rule: a frame of real time over hitch_ms, once a hitch_cooldown_s; the overlay leaves out paused and StageCam frames, the frames after a scene change, and the ones it caused (a picture's encode, a capture)
func hitch_due(frame_ms: float, now_s: float) -> bool:
	var cfg := config()
	if not bool(cfg.on_hitch) or frame_ms <= float(cfg.hitch_ms) or now_s - _last_hitch_s < float(cfg.hitch_cooldown_s):
		return false
	_last_hitch_s = now_s
	return true


## @handwave:sensor auto-dark — on_dark's rule: the light at the player under the meter's WEAK line (`weak`) for dark_s seconds; then not again for dark_cooldown_s, nor within dark_move_m of the last dark shot. A lit reading starts the dwell over
func dark_due(total: float, weak: float, at: Vector3, now_s: float) -> bool:
	var cfg := config()
	if not bool(cfg.on_dark) or total >= weak:
		_dark_since = -1.0
		return false
	if _dark_since < 0.0:
		_dark_since = now_s
	if now_s - _dark_since < float(cfg.dark_s) or now_s - _last_dark_s < float(cfg.dark_cooldown_s):
		return false
	if _last_dark_at != Vector3.INF and at.distance_to(_last_dark_at) < float(cfg.dark_move_m):
		return false
	_last_dark_s = now_s
	_last_dark_at = at
	_dark_since = -1.0
	return true


## @handwave:action bookmark-auto-shot — one passive shot into the ring: `shot_seq` up by one, the frame as captures/auto-<NNN>.png (none in a headless run), the row appended to auto_shots, and the oldest shots and their pictures dropped past max_shots; under <file>.lock. Returns the row
func add_shot(row: Dictionary, frame: Image = null) -> Dictionary:
	Pins.take_lock(path())
	if FileAccess.file_exists(path()):
		load_file(true)
	shot_seq += 1
	var entry := row.duplicate(true)
	entry["seq"] = shot_seq
	if not entry.has("time"):
		entry["time"] = _utc_iso()
	entry["image"] = _save_shot(frame, shot_seq) if frame != null and not frame.is_empty() else null
	shots.append(entry)
	var most := maxi(1, int(config().max_shots))
	while shots.size() > most:
		var gone: Dictionary = shots.pop_front()
		var img: Variant = gone.get("image")
		if img is String and String(img) != "" and FileAccess.file_exists(dir.path_join(String(img))):
			DirAccess.remove_absolute(dir.path_join(String(img)))
	var err := _write_locked(_utc_iso())
	Pins.drop_lock(path())
	return entry if err == OK else {}


func _save_shot(frame: Image, seq: int) -> String:
	Pins.guard(dir)
	var rel := "%s/auto-%03d.png" % [CAPTURE_DIR, seq]
	var to := dir.path_join(rel)
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var tmp := to + ".tmp.png"
	if frame.save_png(tmp) != OK:
		return ""
	return rel if DirAccess.rename_absolute(tmp, to) == OK else ""

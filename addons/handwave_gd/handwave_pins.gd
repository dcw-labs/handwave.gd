extends RefCounted
## Handwave's annotation pins: the person's notes on the world, in annotations.json beside the patch, for an agent to
## act on. A pin is world-anchored and scene-scoped; an agent sets "status": "done" (handwave.py pins resolve), and
## the overlay takes it off the world on its next poll. Archive Done moves resolved pins to annotations_archive.json.
## The file protocol (v2), shared with the patch and the Python tools: a whole-file write goes to a .tmp then a rename,
## under a short-lived <file>.lock, and carries a `rev` that only goes up. A reader that finds the lock, or half a file,
## keeps what it has and looks again on its next poll. A change is seen by the file's text, not its mtime, so two
## writes in one second are both read.
## The game is not the file's only writer: an agent adds pins of its own (`handwave.py add-pin`, `source` "agent").
## So no write here puts back the list this object holds: begin() takes the lock and reads the file again, the
## change is made to that, and end() writes it. A pin that came since the last poll is in what is written.

const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")

const FILE := "annotations.json"
const ARCHIVE_FILE := "annotations_archive.json"  # where Archive Done puts resolved pins: {version, rev, pins}
const VIEW_FILE := "view_pin.json"  # "go to this pin": written by the editor's panel, the CLI and the MCP server, read by the running game
const EDITOR_FILE := "editor_state.json"  # the editor's state; the game keeps one key in it, `hud` (write_hud_mode)
const PATCH_FILE := "handwave_patch.json"  # handwave_patch.gd's FILE: that script preloads this one, so the name is said again here. Change both
const CHECKLIST_FILE := "checklist.json"  # handwave_checklist.gd's FILE: packed into Export playtest… when present
const BOOKMARKS_FILE := "bookmarks.json"  # handwave_bookmarks.gd's FILE: packed into Export playtest… when present
const EXPORT_FOLDERS := ["pins", "captures"]  # what Export playtest packs beside the two files: what editor/patch_ops.gd's import_bundle takes
const VIEW_TTL_S := 30.0  # how long a request waits for a game: one that starts later does not jump
const TICKETS := "tickets"  # the [B] bundles' folder, beside the pins file: tickets/ticket-NNN/
const CROP := 384  # a pin's picture, px a side
## @handwave:ui-slot pin-tags — the tag pills of the note popover; a pin's "tags" holds the ones lit
const TAGS := ["Light", "Move", "Scale", "Swap", "Bug"]
const HOT_S := 2.0  # a file written this lately is read at each poll, whatever its modified time says
const LOCK_STALE_S := 5.0  # a lock older than this was left by a writer that died
const LOCK_WAIT_MS := 200  # how long a write waits for another writer's lock
const QA_TAG := "qa-agent"  # the tag of a pin a QA agent made. cli/patch.py (QA_TAG) is the same: change both
const SEVERITIES := ["info", "warn", "blocker"]  # how bad an agent's pin says it is. cli/patch.py (SEVERITIES): change both

var dir := ""
var pins: Array = []  # of Dictionary, oldest first (the file's order)
var rev := 0  # the file's rev as last read or written
var _seen := 0  # the hash of the file's text as last read or written (0: no file)
var _mtime := -1  # the file's modified time when its text was last compared
var changes := 0  # goes up at each read and each write of the file: what shows the pins is built again only then


func _init(out_dir := "") -> void:
	dir = out_dir if out_dir != "" else default_dir()
	load_file()


## @handwave:action out-dir — where the pins, the patch and the tickets go: --handwave-out=, else HandwaveAdapter.out_dir()
static func default_dir() -> String:
	return Adapter.active().out_dir()


static func out_dir_from_args() -> String:
	for arg: String in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with("--handwave-out="):
			return arg.trim_prefix("--handwave-out=").trim_suffix("/")
		if arg.begins_with("--stagehand-out="):
			return arg.trim_prefix("--stagehand-out=").trim_suffix("/")
	return ""


func path() -> String:
	return dir.path_join(FILE)


func load_file(mine := false) -> bool:
	## Reads the file. False when it is missing (no pins), locked or not whole JSON (a writer is at work): the pins held
	## then stay, and the next poll looks again. `mine`: this object holds the lock (begin()), so the lock is no reason
	## not to read.
	if not FileAccess.file_exists(path()):
		pins = []
		_seen = 0
		return false
	var got := read_json(path(), mine)
	var doc: Variant = got.get("doc")
	if not (doc is Dictionary) or not ((doc as Dictionary).get("pins") is Array):
		return false
	if int((doc as Dictionary).get("rev", 0)) < rev and int(got.hash) != _seen:
		push_warning("handwave.gd: %s went back from rev %d to %d" % [FILE, rev, int((doc as Dictionary).get("rev", 0))])
	pins = (doc as Dictionary).pins
	changes += 1
	rev = maxi(rev, int((doc as Dictionary).get("rev", 0)))
	_seen = int(got.hash)
	for pin: Variant in pins:
		if pin is Dictionary and (pin as Dictionary).has("id"):
			(pin as Dictionary).id = int((pin as Dictionary).id)
	return true


func poll() -> bool:
	## True when someone else changed the file since we read or wrote it (the pins are then re-read).
	if not FileAccess.file_exists(path()):
		if _seen == 0:
			return false
		load_file()
		return true
	if quiet(path(), _mtime) or locked(path()):
		return false
	var stamp := int(FileAccess.get_modified_time(path()))
	if FileAccess.get_file_as_string(path()).hash() == _seen:
		_mtime = stamp
		return false
	if not load_file():
		return false
	_mtime = stamp
	return true


func save(mine := false) -> Error:
	## The pins held, as the whole file. On its own it is for a file nobody else can have changed (the first write, a
	## file that was half written); a change to pins that are in the file goes between begin() and end().
	rev += 1
	changes += 1
	var doc := {"version": 1, "rev": rev, "written": Time.get_datetime_string_from_system(), "pins": pins}
	var text := JSON.stringify(doc, "  ", false)
	var err := write_atomic(path(), text, mine)
	if err == OK:
		_seen = text.hash()
	return err


## @handwave:action pin-merge-write — every change to annotations.json is one step under its lock: begin() takes <file>.lock and reads the file as it is now (an agent's add-pin a moment ago is in `pins` then), the caller changes `pins`, end() writes it with the next rev and drops the lock; end(false) drops the lock and writes nothing. put(), add(), remove(), swap() and archive_done() are made of it; a tool that adds several pins at once uses the pair itself
func begin() -> bool:
	## False: the file is there and is not whole JSON (a writer died in it). The pins held stay, and the lock is taken
	## all the same: end() then writes them, or end(false) lets go.
	take_lock(path())
	return load_file(true) or not FileAccess.file_exists(path())


func end(write := true) -> Error:
	var err := save(true) if write else OK
	drop_lock(path())
	return err


# --- The file protocol, shared with the patch

static func guard(dir: String) -> void:
	## The out folder is there and, when it is inside the project, holds an empty .gdignore: the editor imports none
	## of the pictures written into it (a pin's crop, a shelf preview, a ticket).
	DirAccess.make_dir_recursive_absolute(dir)
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var inside := dir.begins_with("res://") or (project != "" and (dir.simplify_path() + "/").begins_with(project + "/"))
	if inside and dir.simplify_path() != project and not FileAccess.file_exists(dir.path_join(".gdignore")):
		var ign := FileAccess.open(dir.path_join(".gdignore"), FileAccess.WRITE)
		if ign != null:
			ign.store_string("")
			ign.close()


static func quiet(file: String, seen_mtime: int) -> bool:
	## The file's modified time is the one its text was last compared at, and that is over HOT_S ago: nothing wrote it
	## since, so a poll need not read it. Inside HOT_S the text is read: a modified time counts whole seconds, and two
	## writes can share one.
	var m := int(FileAccess.get_modified_time(file))
	return m == seen_mtime and absf(Time.get_unix_time_from_system() - float(m)) > HOT_S


static func locked(to: String) -> bool:
	## Another writer holds <file>.lock, and it is fresh. The CLI's lock is a file, the game's an empty folder of that
	## name (take_lock). A lock whose time cannot be read counts as fresh: the next write takes it over.
	var lock := to + ".lock"
	if not (FileAccess.file_exists(lock) or DirAccess.dir_exists_absolute(lock)):
		return false
	var made := FileAccess.get_modified_time(lock)
	return made == 0 or Time.get_unix_time_from_system() - float(made) < LOCK_STALE_S


static func read_json(from: String, mine := false) -> Dictionary:
	## {doc (the parsed file, or null), hash (of its text)}. A locked file is not read (unless the lock is `mine`);
	## half a file is read once more.
	if not mine and locked(from):
		return {"doc": null, "hash": 0}
	for attempt in 2:
		var text := FileAccess.get_file_as_string(from)
		var json := JSON.new()  # an instance: half a file is expected here, and must not print an error
		if text != "" and json.parse(text) == OK and json.data != null:
			return {"doc": json.data, "hash": text.hash()}
		OS.delay_msec(15)
	return {"doc": null, "hash": 0}


static func take_lock(to: String) -> void:
	## <file>.lock is this process's alone: another writer's fresh one is waited out first (LOCK_WAIT_MS at most, then
	## taken over, as a stale one is). The lock is made as an empty folder: making a folder fails when a file or a
	## folder has the name, which is the one create-if-absent the engine has, so the game and the CLI (whose lock is
	## a file made with O_EXCL, and fails over a folder) never both hold it. The out folder is made, with its .gdignore.
	var base := to.get_base_dir()
	DirAccess.make_dir_recursive_absolute(base)
	if base.get_file().begins_with(".handwave") and not FileAccess.file_exists(base.path_join(".gdignore")):
		var ign := FileAccess.open(base.path_join(".gdignore"), FileAccess.WRITE)
		if ign != null:
			ign.store_string("")
			ign.close()
	var waited := 0
	var takeovers := 0
	while DirAccess.make_dir_absolute(to + ".lock") != OK and takeovers < 3:
		if locked(to) and waited < LOCK_WAIT_MS:
			OS.delay_msec(10)
			waited += 10
			continue
		DirAccess.remove_absolute(to + ".lock")  # stale, or waited out: its owner is gone or stuck
		takeovers += 1  # a folder no lock can be made in is written without one, as a folder with a stuck lock is
		waited = 0


static func drop_lock(to: String) -> void:
	DirAccess.remove_absolute(to + ".lock")


static func write_atomic(to: String, text: String, mine := false) -> Error:
	## The text to a .tmp, then a rename over the file, under <file>.lock: a reader never sees half a file. `mine`:
	## the caller holds the lock (take_lock) and drops it itself, so its read, its change and this write are one step.
	if not mine:
		take_lock(to)
	var tmp := to + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	var err: Error = FileAccess.get_open_error() if f == null else OK
	if f != null:
		f.store_string(text)
		f.close()
		err = DirAccess.rename_absolute(tmp, to)
	if not mine:
		drop_lock(to)
	return err


func tickets_dir() -> String:
	return dir.path_join(TICKETS)


static func ticket_name(n: int) -> String:
	return "ticket-%03d" % n


func next_ticket() -> int:
	## The number of the next [B] bundle: one past the highest tickets/ticket-NNN folder there is.
	var top := 0
	if not DirAccess.dir_exists_absolute(tickets_dir()):
		return 1
	for d: String in DirAccess.get_directories_at(tickets_dir()):
		if d.begins_with("ticket-") and d.trim_prefix("ticket-").is_valid_int():
			top = maxi(top, int(d.trim_prefix("ticket-")))
	return top + 1


func next_id() -> int:
	## One past the highest id in the file and in the archive: an archived pin's number is never given out again.
	var top := 0
	for pin: Variant in pins + _archive():
		if pin is Dictionary:
			top = maxi(top, int((pin as Dictionary).get("id", 0)))
	return top + 1


func archive_path() -> String:
	return dir.path_join(ARCHIVE_FILE)


func _archive() -> Array:
	var got: Variant = read_json(archive_path()).get("doc") if FileAccess.file_exists(archive_path()) else null
	return (got as Dictionary).pins if got is Dictionary and (got as Dictionary).get("pins") is Array else []


## @handwave:action done_pin_filter — a resolved pin ("status": "done" or "archived") is off the world and out of the drawer's default list; is_done() is the test, archive_done() (the drawer's Archive Done, `handwave.py pins clear-done`) moves the done pins into annotations_archive.json
static func is_done(pin: Dictionary) -> bool:
	return String(pin.get("status", "open")) in ["done", "archived"]


## @handwave:action qa-pin — a pin an agent or a script made, not the person: its `source` is "agent" (`handwave.py add-pin`, the MCP tool handwave_add_pin) or it carries the tag qa-agent. is_agent() is the test; severity() is how bad it says it is ("info", "warn", "blocker"). The drawer and the editor's panel badge such a pin and filter by it (All / Mine / QA Agent)
static func is_agent(pin: Dictionary) -> bool:
	## cli/patch.py's is_agent() is the same: change both.
	return str(pin.get("source", "")) == "agent" or (pin.get("tags") is Array and QA_TAG in (pin.tags as Array))


static func severity(pin: Dictionary) -> String:
	var said := str(pin.get("severity", ""))
	return said if said in SEVERITIES else SEVERITIES[0]


func archive_done() -> int:
	## Moves every resolved pin out of annotations.json into annotations_archive.json (appended, same file protocol).
	## Returns how many went. The archive is written first: a pin is in at least one of the two files at any time.
	begin()
	var gone := pins.filter(func(pin: Dictionary) -> bool: return is_done(pin))
	if gone.is_empty():
		end(false)
		return 0
	var old: Variant = read_json(archive_path()).get("doc") if FileAccess.file_exists(archive_path()) else null
	var doc: Dictionary = old if old is Dictionary and (old as Dictionary).get("pins") is Array else {"version": 1, "rev": 0, "pins": []}
	var stamp := Time.get_datetime_string_from_system()
	var held := (doc.pins as Array).map(func(pin: Dictionary) -> int: return int(pin.get("id", 0)))
	for pin: Dictionary in gone:
		if int(pin.id) in held:  # an undo brought it back and it was cleared again: one copy
			continue
		var kept := pin.duplicate(true)
		kept["archived"] = stamp
		(doc.pins as Array).append(kept)
	doc.rev = int(doc.get("rev", 0)) + 1
	doc.written = stamp
	if write_atomic(archive_path(), JSON.stringify(doc, "  ", false)) != OK:
		end(false)
		return 0
	pins = pins.filter(func(pin: Dictionary) -> bool: return not is_done(pin))
	end()
	return gone.size()


func find(id: int) -> Dictionary:
	for pin: Dictionary in pins:
		if int(pin.id) == id:
			return pin
	return {}


## @handwave:action pin-save — a pin into annotations.json: put(pin) replaces the pin that has its id (a note edited, a pin resolved, a ticket named), or adds it when no pin has; add(pin) is for a new pin (Ctrl+Click, [P]) and returns the id it went in with. Both read the file again under its lock first, so a pin an agent added a moment ago is kept
func put(pin: Dictionary) -> void:
	begin()
	_place(pin)
	end()


func _place(pin: Dictionary) -> void:
	for i in pins.size():
		if int((pins[i] as Dictionary).id) == int(pin.id):
			pins[i] = pin
			return
	pins.append(pin)


func add(pin: Dictionary) -> int:
	## A new pin. Its number was taken from the pins held when its note was opened; when another pin got that number
	## since (an agent's, in the file now), this one takes the next free number, and its picture's name follows.
	begin()
	if not find(int(pin.id)).is_empty():
		pin.id = next_id()
		if pin.has("image"):
			pin.image = "pins/pin-%03d.png" % int(pin.id)
	pins.append(pin)
	end()
	return int(pin.id)


func _drop(id: int) -> Dictionary:
	for i in pins.size():
		if int((pins[i] as Dictionary).id) == id:
			return pins.pop_at(i)
	return {}


func remove(id: int) -> Dictionary:
	begin()
	var gone := _drop(id)
	end(not gone.is_empty())
	return gone


## @handwave:action pin-undo — Ctrl+Z and Ctrl+Y on a pin step: swap(was) puts back only the pins the step changed. `was` is {id: the pin as it was, or null when there was none}; every other pin stays as the file holds it now, so an agent's pin that came after the step is not undone with it. Returns the same shape for the way back
func swap(was: Dictionary) -> Dictionary:
	begin()
	var back := {}
	for id: int in was:
		var now := find(id)
		var old: Variant = was[id]
		if old is Dictionary and not now.is_empty() and str(now.get("time", "")) != str((old as Dictionary).get("time", "")):
			# Its number went to another pin while it was away (an undone pin's number is free): it comes back under the next one.
			old = (old as Dictionary).duplicate(true)
			old.id = next_id()
			pins.append(old)
			back[int(old.id)] = null
			continue
		back[id] = now.duplicate(true) if not now.is_empty() else null
		if old is Dictionary:
			_place((old as Dictionary).duplicate(true))
		else:
			_drop(id)
	end()
	return back


func here(scene: Dictionary) -> Array:
	## The pins of the scene now built: the same scene key and, where the scene has rooms, the same room.
	return pins.filter(func(pin: Dictionary) -> bool:
		var at: Dictionary = pin.get("scene", {})
		return at.get("key", "") == scene.key and at.get("room") == scene.room)


func counts() -> Vector2i:
	## (open, done)
	var done := pins.filter(func(pin: Dictionary) -> bool: return is_done(pin)).size()
	return Vector2i(pins.size() - done, done)


static func anchor(pin: Dictionary) -> Variant:
	## Where a pin's disc goes: a Vector3 (the world: its hit, else its camera), a Vector2 (viewport pixels: an agent's
	## pin on the screen, `hit.position2d`), or null (an agent's pin that names a scene and no place: it is listed, not drawn).
	var hit: Variant = pin.get("hit")
	var cam: Variant = pin.get("camera")
	for p: Variant in [(hit as Dictionary).get("position") if hit is Dictionary else null, (cam as Dictionary).get("position") if cam is Dictionary else null]:
		if p is Array and (p as Array).size() == 3:
			return Vector3(float(p[0]), float(p[1]), float(p[2]))
	var flat: Variant = (hit as Dictionary).get("position2d") if hit is Dictionary else null
	return Vector2(float(flat[0]), float(flat[1])) if flat is Array and (flat as Array).size() == 2 else null


static func position_of(pin: Dictionary) -> Vector3:
	## Where the pin's hit was; a pin with no hit position stands where its camera was.
	var hit: Variant = pin.get("hit")
	var p: Variant = (hit as Dictionary).get("position") if hit is Dictionary else null
	if not (p is Array and (p as Array).size() == 3):
		var cam: Variant = pin.get("camera")
		p = (cam as Dictionary).get("position") if cam is Dictionary else null
	if not (p is Array and (p as Array).size() == 3):
		return Vector3.ZERO
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


## @handwave:action view-pin — the editor panel's ▶ In Game: write_view_pin(dir, pin) asks the running game (or the one about to start) to go to a pin: its scene, its camera, its target locked. `handwave.py view-pin <id>` writes the same file
static func write_view_pin(dir: String, pin: Dictionary, ttl := VIEW_TTL_S) -> Error:
	## view_pin.json, whole: {version, rev (one up from the file's), id, written, expires (unix seconds), pin}. The
	## game never writes it: it reads a rev once, and not after `expires`. cli/mirror.py writes the same shape: change both.
	var to := dir.path_join(VIEW_FILE)
	var was: Variant = read_json(to).get("doc") if FileAccess.file_exists(to) else null
	var doc := {"version": 1, "rev": (int((was as Dictionary).get("rev", 0)) if was is Dictionary else 0) + 1, "id": int(pin.get("id", 0)),
			"written": Time.get_datetime_string_from_system(), "expires": snappedf(Time.get_unix_time_from_system() + ttl, 0.001), "pin": pin}
	return write_atomic(to, JSON.stringify(doc, "  ", false))


static func v3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


## @handwave:sensor pin — what a pin records at the click: scene, camera, hit, src and the light reading; [P] adds "frame", "alpha", "spatial"; [B] adds "ticket"
static func make(id: int, note: String, tags: Array, scene: Dictionary, view: Dictionary, screen: Vector2, hit: Dictionary,
		src: Dictionary, reading: Dictionary, patched: bool) -> Dictionary:
	## A pin in the blueprint's schema (2.1), from what the overlay knows at the click.
	var cam: Camera3D = view.cam
	var node: Node3D = hit.get("node")
	var subject: Node3D = hit.get("subject")
	var lights: Array = []
	for row: Dictionary in (reading.get("lights", []) as Array).slice(0, 6):
		var l: Node = row.get("node")
		lights.append({"name": row.name, "key": String((l.get_meta(&"src", {}) as Dictionary).get("key", "")) if l != null else "",
				"type": row.type, "distance": snappedf(row.distance, 0.01), "range": row.range, "energy": row.energy, "color": "#" + String(row.color),
				"attenuation": snappedf(row.attenuation, 0.001), "ndl": snappedf(row.ndl, 0.01), "shadowed": row.shadowed,
				"state": row.state, "shadowed_by": row.get("by"), "contribution": snappedf(row.contribution, 0.001)})
	var where: Variant = Adapter.active().player_position(view)
	var player: Variant = {"position": v3(where)} if where is Vector3 else null
	return {
		"id": id, "status": "open", "source": "overlay", "note": note, "tags": tags, "time": Time.get_datetime_string_from_system(),
		"scene": scene_block(scene, src.get("place", scene.place) if not src.is_empty() else scene.place),
		"camera": {"position": v3(cam.global_position),
				"basis": [v3(cam.global_basis.x), v3(cam.global_basis.y), v3(cam.global_basis.z)], "fov": cam.fov,
				"projection": "orthogonal" if cam.projection == Camera3D.PROJECTION_ORTHOGONAL else "perspective",
				"viewport": [(view.viewport as Viewport).get_visible_rect().size.x, (view.viewport as Viewport).get_visible_rect().size.y],
				"screen": [roundi(screen.x), roundi(screen.y)]},
		"hit": {"class": node.get_class() if node != null else null,
				"path": String(node.get_path()) if node != null else null,
				"src": src if not src.is_empty() else null,
				"instance": {"index": hit.index, "of": hit.of} if hit.has("index") else null,
				"position": v3(hit.pos), "normal": v3(hit.normal),
				"node_transform": {"origin": v3(subject.global_position), "rotation_deg": v3(subject.global_rotation_degrees),
						"scale": v3(subject.scale)} if subject != null else null,
				"patched": patched},
		"light": {"normal_used": reading.get("tag", ""), "total": snappedf(reading.get("total", 0.0), 0.001),
				"verdict": "%s: %s" % [String(reading.get("verdict", "")).to_lower(), reading.get("summary", "")],
				"ambient": snappedf(reading.get("ambient", 0.0), 0.001), "lights": lights, "model": reading.get("model", "")},
		"player": player,
		"image": "pins/pin-%03d.png" % id,
	}


static func scene_block(scene: Dictionary, place: Variant) -> Dictionary:
	## A pin's "scene": the scene's key and where it was built from, the place, and the branch the project is on.
	var head := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join(".git"))
	if head.begins_with("gitdir:"):  # a worktree: .git is a file that names the real folder
		head = FileAccess.get_file_as_string(head.trim_prefix("gitdir:").strip_edges().path_join("HEAD"))
	else:
		head = FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join(".git/HEAD"))
	return {"key": scene.get("key", ""), "host": scene.get("host"), "file": scene.get("file"), "place": place, "district": scene.get("district"), "room": scene.get("room"),
			"seed": scene.get("seed"), "depth": scene.get("depth"), "git": head.strip_edges().trim_prefix("ref: refs/heads/")}


## @handwave:sensor moment — what Mark moment records at the press, with nothing pointed at: the scene, the camera (the place to come back to: `handwave.py view-pin`, the editor's ▶ In Game), the player, and `kind` "moment". Its note starts empty and its `hit` names no node; its picture is the whole frame
static func make_moment(id: int, scene: Dictionary, view: Dictionary, screen: Vector2) -> Dictionary:
	var cam := view.get("cam") as Camera3D
	var pin := {"id": id, "status": "open", "source": "overlay", "kind": "moment", "note": "", "tags": [], "time": Time.get_datetime_string_from_system(),
			"scene": scene_block(scene, scene.get("place")), "hit": {"class": null, "path": null, "src": null}, "image": "pins/pin-%03d.png" % id}
	if cam != null and is_instance_valid(cam):  # a 2D or UI scene has no camera: the pin names its scene, and its picture shows the rest
		var full := make(id, "", [], scene, view, screen, {"pos": cam.global_position, "normal": Vector3.UP}, {}, {}, false)
		pin["camera"] = full.camera
		pin["player"] = full.player
	return pin


static func crop(frame: Image, screen: Vector2) -> Image:
	## The frame's CROP px square round a window point, kept inside the frame (smaller when the frame is). null: no frame.
	if frame == null or frame.is_empty():
		return null
	var size := Vector2i(mini(CROP, frame.get_width()), mini(CROP, frame.get_height()))
	var at := Vector2i(clampi(roundi(screen.x) - size.x / 2, 0, frame.get_width() - size.x),
			clampi(roundi(screen.y) - size.y / 2, 0, frame.get_height() - size.y))
	return frame.get_region(Rect2i(at, size))


func save_crop(frame: Image, screen: Vector2, id: int, whole := false) -> String:
	## The frame cropped to CROP px round the click (`whole`: all of it, a moment's picture), saved atomically under pins/ (with .gdignore ensured). "" when there is no frame (a headless run).
	var cut := crop(frame, screen) if not whole else frame
	if cut == null or cut.is_empty():
		return ""
	var to := dir.path_join("pins/pin-%03d.png" % id)
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var gdignore := dir.path_join(".gdignore")
	if not FileAccess.file_exists(gdignore):
		var f := FileAccess.open(gdignore, FileAccess.WRITE)
		if f != null:
			f.close()
	var tmp := to + ".tmp.png"
	if cut.save_png(tmp) != OK:
		return ""
	return to if DirAccess.rename_absolute(tmp, to) == OK else ""


# --- The HUD's mode, kept in editor_state.json

## @handwave:action hud-mode — which HUD F2 opens: "playtest" (the compact bar; the default) or "tools" (the whole workspace). hud_mode(dir) reads it from editor_state.json's `hud`; write_hud_mode(dir, mode) sets that one key under the file's lock and leaves the rest of the file as the editor wrote it (editor/bridge.gd keeps the key when it writes its state)
static func hud_mode(dir: String) -> String:
	var path := dir.path_join(EDITOR_FILE)
	var doc: Variant = read_json(path).get("doc") if FileAccess.file_exists(path) else null
	return "tools" if doc is Dictionary and str((doc as Dictionary).get("hud", "")) == "tools" else "playtest"


static func write_hud_mode(dir: String, mode: String) -> Error:
	## With no editor's state there, the file says so: pid 0 and running false (cli/editor.py reads that as no editor).
	var path := dir.path_join(EDITOR_FILE)
	take_lock(path)
	var was: Variant = read_json(path, true).get("doc") if FileAccess.file_exists(path) else null
	var doc: Dictionary = was if was is Dictionary else {"version": 1, "rev": 0, "pid": 0, "running": false, "scenes": [], "acks": []}
	doc["hud"] = mode
	doc["rev"] = int(doc.get("rev", 0)) + 1
	var err := write_atomic(path, JSON.stringify(doc, "  ", false), true)
	drop_lock(path)
	return err


# --- Export playtest

## @handwave:action export-zip — the handwave folder as one .zip for another machine: annotations.json, handwave_patch.json, pins/ and captures/, at the .zip's top, which is what the editor's Import playtest (editor/patch_ops.gd, import_bundle) takes. export_summary(dir) counts what would go: {pins, shots, edits}
static func export_summary(dir: String) -> Dictionary:
	var notes: Variant = read_json(dir.path_join(FILE)).get("doc") if FileAccess.file_exists(dir.path_join(FILE)) else null
	var patch: Variant = read_json(dir.path_join(PATCH_FILE)).get("doc") if FileAccess.file_exists(dir.path_join(PATCH_FILE)) else null
	var todo: Variant = read_json(dir.path_join(CHECKLIST_FILE)).get("doc") if FileAccess.file_exists(dir.path_join(CHECKLIST_FILE)) else null
	var list: Array = (notes as Dictionary).pins if notes is Dictionary and (notes as Dictionary).get("pins") is Array else []
	var todo_items: Array = (todo as Dictionary).items if todo is Dictionary and (todo as Dictionary).get("items") is Array else []
	var edits := 0
	var scenes: Variant = (patch as Dictionary).get("scenes") if patch is Dictionary else null
	for key: String in (scenes as Dictionary) if scenes is Dictionary else {}:
		var part: Variant = scenes[key]
		for name: String in ["set", "add", "swap", "env"]:
			var held: Variant = (part as Dictionary).get(name) if part is Dictionary else null
			edits += (held as Dictionary).size() if held is Dictionary else ((held as Array).size() if held is Array else 0)
	return {"pins": list.size(), "edits": edits, "todos": todo_items.size(), "shots": list.filter(func(pin: Variant) -> bool:
			return pin is Dictionary and (pin as Dictionary).get("image") is String and FileAccess.file_exists(dir.path_join(String((pin as Dictionary).image)))).size()}


static func summary_words(got: Dictionary) -> String:
	## "6 pins · 5 screenshots · 3 scene edits"; the edits and todos are named only when there are some.
	var pins := int(got.get("pins", 0))
	var shots := int(got.get("shots", 0))
	var edits := int(got.get("edits", 0))
	var todos := int(got.get("todos", 0))
	return "%d pin%s · %d screenshot%s%s%s" % [pins, "" if pins == 1 else "s", shots, "" if shots == 1 else "s",
			" · %d scene edit%s" % [edits, "" if edits == 1 else "s"] if edits > 0 else "",
			" · %d todo%s" % [todos, "" if todos == 1 else "s"] if todos > 0 else ""]


static func export_zip(dir: String, to: String) -> Dictionary:
	## {ok, path, files, message} and export_summary's counts. Nothing is written when the folder holds no pin, no edit and no todo.
	var out := export_summary(dir)
	out.merge({"ok": false, "path": to, "files": 0, "message": ""})
	if int(out.pins) == 0 and int(out.edits) == 0 and int(out.todos) == 0:
		out.message = "no pins and no scene edits to export yet"
		return out
	var files: PackedStringArray = []
	for name: String in [FILE, PATCH_FILE, CHECKLIST_FILE, BOOKMARKS_FILE]:
		if FileAccess.file_exists(dir.path_join(name)):
			files.append(name)
	for folder: String in EXPORT_FOLDERS:
		for name: String in DirAccess.get_files_at(dir.path_join(folder)) if DirAccess.dir_exists_absolute(dir.path_join(folder)) else PackedStringArray():
			if not name.contains(".tmp"):
				files.append(folder + "/" + name)
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var zip := ZIPPacker.new()
	if zip.open(to) != OK:
		out.message = "%s could not be written" % to
		return out
	for name: String in files:
		zip.start_file(name)
		zip.write_file(FileAccess.get_file_as_bytes(dir.path_join(name)))
		zip.close_file()
	zip.close()
	out.ok = true
	out.files = files.size()
	return out

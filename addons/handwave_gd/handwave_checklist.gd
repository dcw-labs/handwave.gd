extends RefCounted
## Handwave's playtest todo checklist (checklist.json), the game's side: an ordered list of steps or recent changes an
## agent wrote for this run. Polled every 0.5 s with one stat check (handwave_pins.gd's protocol); zero cost when no
## file exists. Every status update from the overlay takes <file>.lock, reads the file again so no agent edit is lost,
## updates that one item, bumps rev, and writes atomically.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")

const FILE := "checklist.json"
const STATUSES := ["pending", "passed", "failed", "skipped"]  # cli/checklist.py (STATUSES) is the same: change both

var dir := ""
var title := ""
var by := ""
var items: Array = []  # of Dictionary, in order
var rev := 0
var changes := 0  # goes up on each read or write: the HUD rebuilds the todo drawer only when this changes
var _seen := 0
var _mtime := -1


func _init(out_dir := "") -> void:
	dir = out_dir if out_dir != "" else Pins.default_dir()
	load_file()


func path() -> String:
	return dir.path_join(FILE)


func load_file(mine := false) -> bool:
	if not FileAccess.file_exists(path()):
		if _seen == 0 and items.is_empty():
			return false
		title = ""
		by = ""
		items = []
		_seen = 0
		_mtime = -1
		changes += 1
		return true
	var got := Pins.read_json(path(), mine)
	var doc: Variant = got.get("doc")
	if not (doc is Dictionary) or not ((doc as Dictionary).get("items") is Array):
		return false
	var d := doc as Dictionary
	title = String(d.get("title", ""))
	by = String(d.get("by", ""))
	items = (d.items as Array).filter(func(it: Variant) -> bool: return it is Dictionary and String((it as Dictionary).get("id", "")) != "")
	for it: Dictionary in items:
		if it.has("pin") and it.pin != null:
			it.pin = int(it.pin)
		if it.has("fail_pin") and it.fail_pin != null:
			it.fail_pin = int(it.fail_pin)
	rev = maxi(rev, int(d.get("rev", 0)))
	_seen = int(got.hash)
	changes += 1
	return true


## @handwave:sensor checklist — checklist.json, looked at with one stat a poll: poll() is true when another writer changed it; counts() and summary() tally pending/passed/failed/skipped items
func poll() -> bool:
	if not FileAccess.file_exists(path()):
		if _seen == 0:
			return false
		title = ""
		by = ""
		items = []
		_seen = 0
		_mtime = -1
		changes += 1
		return true
	if Pins.quiet(path(), _mtime) or Pins.locked(path()):
		return false
	var stamp := int(FileAccess.get_modified_time(path()))
	if FileAccess.get_file_as_string(path()).hash() == _seen:
		_mtime = stamp
		return false
	if not load_file():
		return false
	_mtime = stamp
	return true


func find(id: String) -> Dictionary:
	for it: Dictionary in items:
		if String(it.get("id", "")) == id:
			return it
	return {}


func counts() -> Dictionary:
	var pending := 0
	var passed := 0
	var failed := 0
	var skipped := 0
	for it: Dictionary in items:
		match String(it.get("status", "pending")):
			"passed": passed += 1
			"failed": failed += 1
			"skipped": skipped += 1
			_: pending += 1
	return {"total": items.size(), "pending": pending, "passed": passed, "failed": failed, "skipped": skipped, "done": passed + failed + skipped}


func summary() -> Dictionary:
	var c := counts()
	return {"title": title, "total": int(c.total), "pending": int(c.pending), "passed": int(c.passed), "failed": int(c.failed), "skipped": int(c.skipped)}


## @handwave:action checklist-check — updates one playtest todo item's status ("pending", "passed", "failed", "skipped") in checklist.json under its lock, re-reading the file first so concurrent agent edits are preserved; optional `note` and `fail_pin` link a failure back to its pin
func set_status(id: String, status: String, note: Variant = null, fail_pin := -1) -> bool:
	if not (status in STATUSES):
		return false
	Pins.take_lock(path())
	var ok := _set_status(id, status, note, fail_pin)
	Pins.drop_lock(path())
	return ok


func _set_status(id: String, status: String, note: Variant, fail_pin: int) -> bool:
	if FileAccess.file_exists(path()) and not load_file(true):
		return false
	var it := find(id)
	if it.is_empty():
		return false
	var stamp := Time.get_datetime_string_from_system()
	it["status"] = status
	it["checked"] = stamp
	if note is String:
		if String(note).strip_edges() != "":
			it["note"] = String(note).strip_edges()
		else:
			it.erase("note")
	if fail_pin > 0:
		it["fail_pin"] = fail_pin
	elif status != "failed":
		it.erase("fail_pin")
	rev += 1
	changes += 1
	var doc := {"version": 1, "rev": rev, "written": stamp, "title": title, "by": by if by != "" else "agent", "items": items}
	var text := JSON.stringify(doc, "  ", false)
	if Pins.write_atomic(path(), text, true) != OK:
		return false
	_seen = text.hash()
	_mtime = int(FileAccess.get_modified_time(path()))
	return true

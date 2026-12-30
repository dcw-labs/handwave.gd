extends RefCounted
## Handwave's Live Agent Mirror (v0.5), the game's side: two more files in the folder of the pins and the patch.
## live_state.json is what the overlay shows now, for an agent to read: written whole (.tmp then rename, `rev` up by
## one) at most twice a second, and only when what it says is another thing than last time. proposals.json is what an
## agent would like to change: each pending one is a patch that is not applied yet, which the overlay draws as ghosts
## until the person chooses Accept, Tweak or Dismiss. With F2 closed only opt-in Live Tracking publishes changes.
## The file protocol is the pins' (handwave_pins.gd). No socket, no agent's name.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")

const STATE_FILE := "live_state.json"
const PROPOSALS_FILE := "proposals.json"
const STATE_MS := 500  # between two writes of the state: 2 Hz at most
const TRACK_MS := 1000  # between samples while playing with the overlay closed
const DECIDED := ["accepted", "tweaked", "dismissed"]

var dir := ""
var rev := 0  # live_state.json's rev as last written (or as found: it goes on from there)
var writes := 0  # how many times this run wrote the state
var proposals: Array = []  # proposals.json's list, as last read
var prop_rev := 0
var changes := 0  # goes up when the proposals were read again or one was decided
var _last := {}  # the snapshot last written
var _hash := 0
var _state_ms := -STATE_MS
var _seen := 0  # the hash of proposals.json's text as last read or written (0: no file)
var _mtime := -1


func _init(out_dir := "") -> void:
	dir = out_dir if out_dir != "" else Pins.default_dir()
	if FileAccess.file_exists(state_path()):
		var was: Variant = Pins.read_json(state_path()).get("doc")
		rev = int((was as Dictionary).get("rev", 0)) if was is Dictionary else 0


func state_path() -> String:
	return dir.path_join(STATE_FILE)


func proposals_path() -> String:
	return dir.path_join(PROPOSALS_FILE)


## @handwave:sensor player-track — the adapter's world position and, when available, the player's forward vector and body velocity. Missing values stay absent
static func player_sample(adapter: RefCounted, view: Dictionary) -> Dictionary:
	var out := {}
	var pos: Variant = adapter.player_position(view)
	if not (pos is Vector3 and pos.is_finite()):
		return out
	out.pos = Pins.v3(pos)
	var who: Node = adapter.find_player(view)
	if not is_instance_valid(who) or not who.is_inside_tree():
		return out
	if who is Node3D:
		out.facing = Pins.v3(-who.global_basis.z.normalized())
		if who is CharacterBody3D:
			out.velocity = Pins.v3(who.velocity)
		elif who is RigidBody3D:
			out.velocity = Pins.v3(who.linear_velocity)
	elif who is Node2D:
		var axis: Vector2 = who.global_transform.x.normalized()
		out.facing = Pins.v3(Vector3(axis.x, axis.y, 0.0))
		if who is CharacterBody2D or who is RigidBody2D:
			var v: Vector2 = who.velocity if who is CharacterBody2D else who.linear_velocity
			out.velocity = Pins.v3(Vector3(v.x, v.y, 0.0))
	return out


## @handwave:action live-state — the overlay's state for an agent: write_state(snapshot) puts it in live_state.json when it is another one than last time and STATE_MS passed since the last write (`now`: force it); close() writes the last one again with running false as the game leaves. A project adds what it knows to the snapshot in HandwaveOverlay._live_state()
func write_state(snapshot: Dictionary, now := false, at_ms := -1) -> bool:
	## `at_ms`: the time of the poll that asks (the overlay's own clock), so two polls STATE_MS apart both write.
	var ms := at_ms if at_ms >= 0 else Time.get_ticks_msec()
	var interval := TRACK_MS if snapshot.has("tracking") and not snapshot.mode.open else STATE_MS
	if not now and ms - _state_ms < interval:
		return false
	var sig := JSON.stringify(snapshot).hash()
	if sig == _hash and not _last.is_empty():
		return false
	if not _put(true, snapshot):
		return false
	_state_ms = ms
	_hash = sig
	_last = snapshot
	return true


func close() -> void:
	## The game leaves. A run with neither F2 nor Live Track has no snapshot to close.
	if not _last.is_empty():
		_put(false, _last)


func _put(running: bool, snapshot: Dictionary) -> bool:
	var path := state_path()
	Pins.take_lock(path)
	var was: Variant = Pins.read_json(path, true).get("doc") if FileAccess.file_exists(path) else null
	var next := maxi(rev, int(was.get("rev", 0)) if was is Dictionary else 0) + 1
	var doc := {"version": 1, "rev": next, "written": Time.get_datetime_string_from_system(), "pid": OS.get_process_id(), "running": running}
	doc.merge(snapshot)
	var ok := Pins.write_atomic(path, JSON.stringify(doc, "  ", false), true) == OK
	Pins.drop_lock(path)
	if ok:
		rev = next
		writes += 1
	return ok


## @handwave:sensor proposals — proposals.json, looked at with one stat a poll: poll() is true when it was read again (another writer changed it); pending(scene_key) are the ones not decided yet for a scene, the oldest first; find(id) is one of them; states(shown) is each proposal's id and its state in the game ("shown", "waiting", "accepted", "tweaked", "dismissed", "withdrawn") for the live state
func poll() -> bool:
	if not FileAccess.file_exists(proposals_path()):
		if _seen == 0:
			return false
		proposals = []
		_seen = 0
		changes += 1
		return true
	if Pins.quiet(proposals_path(), _mtime) or Pins.locked(proposals_path()):
		return false
	var stamp := int(FileAccess.get_modified_time(proposals_path()))
	if FileAccess.get_file_as_string(proposals_path()).hash() == _seen:
		_mtime = stamp
		return false
	if not _read():
		return false  # half a file: looked at again at the next poll
	_mtime = stamp
	return true


func _read(mine := false) -> bool:
	## `mine`: decide() holds the file's lock, so the lock is no reason not to read.
	var got := Pins.read_json(proposals_path(), mine)
	var doc: Variant = got.get("doc")
	if not (doc is Dictionary) or not ((doc as Dictionary).get("proposals") is Array):
		return false
	proposals = ((doc as Dictionary).proposals as Array).filter(func(p: Variant) -> bool: return p is Dictionary and String((p as Dictionary).get("id", "")) != "")
	prop_rev = maxi(prop_rev, int((doc as Dictionary).get("rev", 0)))
	_seen = int(got.hash)
	changes += 1
	return true


func pending(scene_key: String) -> Array:
	return proposals.filter(func(p: Dictionary) -> bool:
		return String(p.get("status", "pending")) == "pending" and String(p.get("scene", "")) == scene_key and p.get("patch") is Dictionary)


func find(id: String) -> Dictionary:
	for p: Dictionary in proposals:
		if String(p.get("id", "")) == id:
			return p
	return {}


func states(shown: String) -> Array:
	return proposals.map(func(p: Dictionary) -> Dictionary:
		var status := String(p.get("status", "pending"))
		return {"id": String(p.get("id", "")), "state": ("shown" if String(p.get("id", "")) == shown else "waiting") if status == "pending" else status})


## @handwave:action proposal-decide — the person's choice on a proposal goes into proposals.json: decide(id, "accepted" | "tweaked" | "dismissed", seen, reason, chosen_variant) takes the file's lock, reads the file as it is now (an agent may have added a proposal since the last poll), sets that one proposal's status, time, optional reason and optional chosen_variant and writes the list it just read with the next rev: no other proposal is touched, and none that came since is lost. False, and nothing is written: there is no such pending proposal any more (the agent withdrew it), or, with `seen` (the proposal as the person was shown it), its patch or variants changed (the agent brought it up to date with `propose --id`): what was on screen is not what the file would call accepted
func decide(id: String, status: String, seen: Dictionary = {}, reason := "", chosen_variant: Dictionary = {}) -> bool:
	Pins.take_lock(proposals_path())
	var done := _decide(id, status, seen, reason, chosen_variant)
	Pins.drop_lock(proposals_path())
	return done


func _decide(id: String, status: String, seen: Dictionary, reason := "", chosen_variant: Dictionary = {}) -> bool:
	if FileAccess.file_exists(proposals_path()) and not _read(true):
		return false
	var p := find(id)
	if p.is_empty() or String(p.get("status", "pending")) != "pending" or not (status in DECIDED):
		return false
	if not seen.is_empty() and (p.get("patch") != seen.get("patch") or p.get("variants") != seen.get("variants")):
		return false
	p["status"] = status
	p["decided"] = Time.get_datetime_string_from_system()
	var why := reason.strip_edges()
	if why != "":
		p["reason"] = why
	if not chosen_variant.is_empty():
		p["chosen_variant"] = chosen_variant
	prop_rev += 1
	changes += 1
	var text := JSON.stringify({"version": 1, "rev": prop_rev, "written": p.decided, "proposals": proposals}, "  ", false)
	if Pins.write_atomic(proposals_path(), text, true) != OK:
		return false
	_seen = text.hash()
	return true


func record_tweak(id: String, section: Dictionary) -> bool:
	## Saves the final patch entries for a proposal the person chose Tweak on, so the agent sees what changed.
	if id == "":
		return false
	Pins.take_lock(proposals_path())
	var done := _record_tweak(id, section)
	Pins.drop_lock(proposals_path())
	return done


func _record_tweak(id: String, section: Dictionary) -> bool:
	if not FileAccess.file_exists(proposals_path()) or not _read(true):
		return false
	var p := find(id)
	if p.is_empty() or String(p.get("status", "")) != "tweaked":
		return false
	var stamp := Time.get_datetime_string_from_system()
	p["tweaked_patch"] = section
	p["tweaked_at"] = stamp
	prop_rev += 1
	changes += 1
	var text := JSON.stringify({"version": 1, "rev": prop_rev, "written": stamp, "proposals": proposals}, "  ", false)
	if Pins.write_atomic(proposals_path(), text, true) != OK:
		return false
	_seen = text.hash()
	return true

extends RefCounted
## Handwave's freeform chat inbox (requests.json) and agent presence (agent_state.json), the game's side.
## Polled every 0.5 s with one stat check per file (handwave_pins.gd's protocol); zero disk reads when absent.
## Player messages append to requests.json under <file>.lock, re-reading the file first so concurrent agent
## replies are never lost. agent_state.json is read-only from the game and checked against Unix `expires`
## so a stopped listener immediately shows as offline.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")

const REQUESTS_FILE := "requests.json"
const AGENT_STATE_FILE := "agent_state.json"
const SENDERS := ["player", "agent"]  # cli/inbox.py (SENDERS) is the same: change both
const AGENT_STATUSES := ["listening", "working", "idle", "offline"]  # cli/inbox.py (AGENT_STATUSES)

var dir := ""
var messages: Array = []  # of Dictionary, in order
var rev := 0
var changes := 0  # bumps on each message or presence change: UI rebuilds only when this changes
var unread := 0  # agent replies received since mark_read()
var agent_state := {}
var agent_live := false
var agent_status := "offline"
var agent_summary := ""
var agent_by := ""
var agent_expires := 0.0
var _seen_req := 0
var _mtime_req := -1
var _seen_agent := 0
var _mtime_agent := -1


func _init(out_dir := "") -> void:
	dir = out_dir if out_dir != "" else Pins.default_dir()
	load_requests()
	load_agent_state()


func requests_path() -> String:
	return dir.path_join(REQUESTS_FILE)


func agent_state_path() -> String:
	return dir.path_join(AGENT_STATE_FILE)


func _utc_iso() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


func _next_msg_num() -> int:
	var top := 0
	for m: Variant in messages:
		if not (m is Dictionary):
			continue
		var id := String((m as Dictionary).get("id", ""))
		if id.begins_with("m") and id.substr(1).is_valid_int():
			top = maxi(top, int(id.substr(1)))
	return top + 1


func load_requests(mine := false) -> bool:
	var path := requests_path()
	if not FileAccess.file_exists(path):
		if _seen_req == 0 and messages.is_empty():
			return false
		messages = []
		_seen_req = 0
		_mtime_req = -1
		changes += 1
		return true
	var got := Pins.read_json(path, mine)
	var doc: Variant = got.get("doc")
	if not (doc is Dictionary) or not ((doc as Dictionary).get("messages") is Array):
		return false
	var d := doc as Dictionary
	messages = (d.messages as Array).filter(func(m: Variant) -> bool:
		return m is Dictionary and String((m as Dictionary).get("id", "")) != "" and String((m as Dictionary).get("text", "")) != "")
	for m: Dictionary in messages:
		if m.has("pin") and m.pin != null:
			m.pin = int(m.pin)
	rev = maxi(rev, int(d.get("rev", 0)))
	_seen_req = int(got.hash)
	changes += 1
	return true


func load_agent_state() -> bool:
	var path := agent_state_path()
	if not FileAccess.file_exists(path):
		if _seen_agent == 0 and not agent_live and agent_state.is_empty():
			return false
		agent_state = {}
		agent_live = false
		agent_status = "offline"
		agent_summary = ""
		agent_by = ""
		agent_expires = 0.0
		_seen_agent = 0
		_mtime_agent = -1
		changes += 1
		return true
	var got := Pins.read_json(path)
	var doc: Variant = got.get("doc")
	if not (doc is Dictionary) or String((doc as Dictionary).get("status", "")) == "":
		return false
	var d := doc as Dictionary
	agent_state = d
	agent_status = String(d.get("status", "offline"))
	agent_summary = String(d.get("summary", ""))
	agent_by = String(d.get("by", "agent"))
	agent_expires = float(d.get("expires", 0.0)) if d.has("expires") and d.expires != null else 0.0
	_seen_agent = int(got.hash)
	_apply_presence_clock()
	changes += 1
	return true


func _apply_presence_clock(now_unix := -1.0) -> bool:
	var was := agent_live
	if agent_state.is_empty() or agent_status == "offline":
		agent_live = false
	elif agent_expires > 0.0:
		var now_t := Time.get_unix_time_from_system() if now_unix < 0.0 else now_unix
		agent_live = now_t <= agent_expires
	else:
		agent_live = true
	if agent_live != was:
		changes += 1
		return true
	return false


## @handwave:sensor inbox — requests.json and agent_state.json, each looked at with one stat a poll: poll() returns {req_changed, new_replies, agent_changed}; presence_label() says whether an agent is listening, working, idle or offline
func poll(now_unix := -1.0) -> Dictionary:
	var req_changed := false
	var new_replies: Array = []
	var prev_ids := {}
	for m: Dictionary in messages:
		prev_ids[String(m.get("id", ""))] = true

	var rp := requests_path()
	if not FileAccess.file_exists(rp):
		if _seen_req != 0:
			req_changed = load_requests()
	elif not Pins.quiet(rp, _mtime_req) and not Pins.locked(rp):
		var stamp := int(FileAccess.get_modified_time(rp))
		if FileAccess.get_file_as_string(rp).hash() == _seen_req:
			_mtime_req = stamp
		elif load_requests():
			_mtime_req = stamp
			req_changed = true
			for m: Dictionary in messages:
				var id := String(m.get("id", ""))
				if String(m.get("from", "")) == "agent" and not prev_ids.has(id):
					new_replies.append(m)
					unread += 1

	var agent_changed := false
	var ap := agent_state_path()
	if not FileAccess.file_exists(ap):
		if _seen_agent != 0 or agent_live:
			agent_changed = load_agent_state()
	elif not Pins.quiet(ap, _mtime_agent) and not Pins.locked(ap):
		var stamp_a := int(FileAccess.get_modified_time(ap))
		if FileAccess.get_file_as_string(ap).hash() == _seen_agent:
			_mtime_agent = stamp_a
		elif load_agent_state():
			_mtime_agent = stamp_a
			agent_changed = true
	if _apply_presence_clock(now_unix):
		agent_changed = true
	return {"req_changed": req_changed, "new_replies": new_replies, "agent_changed": agent_changed}


## @handwave:action inbox-send — appends one player message to requests.json under <file>.lock, re-reading the file first so concurrent agent replies are preserved
func send(text: String, ctx: Dictionary = {}) -> Dictionary:
	var body := text.strip_edges()
	if body == "":
		return {}
	Pins.take_lock(requests_path())
	var entry := _send(body, ctx)
	Pins.drop_lock(requests_path())
	return entry


func _send(body: String, ctx: Dictionary) -> Dictionary:
	if FileAccess.file_exists(requests_path()) and not load_requests(true):
		return {}
	var stamp := _utc_iso()
	var entry := {
		"id": "m%d" % _next_msg_num(),
		"from": "player",
		"by": "overlay",
		"text": body,
		"time": stamp,
	}
	for field: String in ["scene", "target", "proposal", "checklist", "reply_to"]:
		var v := String(ctx.get(field, "")).strip_edges()
		if v != "":
			entry[field] = v
	if ctx.has("pin") and ctx.pin != null and int(ctx.pin) > 0:
		entry["pin"] = int(ctx.pin)
	if ctx.get("pos") is Array and (ctx.pos as Array).size() == 3:
		entry["pos"] = ctx.pos
	if ctx.get("camera") is Dictionary and not (ctx.camera as Dictionary).is_empty():
		entry["camera"] = ctx.camera
	if ctx.get("views") is Array and not (ctx.views as Array).is_empty():  # Ask's + Views: each saved view, captured just before
		entry["views"] = ctx.views
	messages.append(entry)
	rev += 1
	changes += 1
	var doc := {"version": 1, "rev": rev, "written": stamp, "messages": messages}
	var raw := JSON.stringify(doc, "  ", false)
	if Pins.write_atomic(requests_path(), raw, true) != OK:
		messages.pop_back()
		rev -= 1
		return {}
	_seen_req = raw.hash()
	_mtime_req = int(FileAccess.get_modified_time(requests_path()))
	return entry


func mark_read() -> void:
	if unread > 0:
		unread = 0
		changes += 1


func latest_reply() -> Dictionary:
	for i: int in range(messages.size() - 1, -1, -1):
		var m: Dictionary = messages[i]
		if String(m.get("from", "")) == "agent":
			return m
	return {}


func has_activity() -> bool:
	return agent_live or not messages.is_empty()


func presence_label() -> String:
	if not agent_live:
		return "No agent"
	if agent_status == "working":
		return "Agent working — %s" % agent_summary if agent_summary != "" else "Agent working"
	if agent_status == "idle":
		return "Agent idle"
	return "Agent listening"

@tool
extends Node
## The editor's end of the editor bridge: two files of the handwave folder, each with one writing side.
## editor_state.json is written here, whole (.tmp then rename, `rev` up by one), at most twice a second and only when
## what it says changed: this editor's pid, the open scenes with the active and the unsaved ones, the selection, and
## `acks`, the answer to each request served. One key of it is the running game's: `hud`, the HUD F2 opens
## (handwave_pins.gd, write_hud_mode). It is read back under the file's lock at each write and kept as it is. editor_queue.json is written by the CLI and the MCP server
## (cli/editor.py) and only read here: each request is one promotion for one open scene, as operations on node
## paths, which apply.gd makes into one undo action.
##
## A request is served in the scene's own tab. A scene in another tab is not in the tree and has no undo history in
## use: an edit there is not undone by Ctrl+Z in that scene and does not mark it unsaved. So the tab is made the
## active one first and the request is served at the next tick. Afterwards the scene is saved only when it had no
## unsaved edits before: the person's own unsaved work is theirs to save.
##
## plugin.gd does not load this script where no person sits at the editor (a headless run, an export from the command
## line). A windowed --import lives a frame or two and is not told apart by its arguments, so nothing is written
## before the first file scan is over and the editor has been up for WARM_S.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Apply := preload("res://addons/handwave_gd/editor/apply.gd")

const STATE_FILE := "editor_state.json"
const QUEUE_FILE := "editor_queue.json"
const POLL_S := 0.5  # between two looks at the queue and two writes of the state: 2 Hz at most
const WARM_S := 1.0
const ACKS := 20  # answers kept in the state
const PICKED := 16  # selected nodes listed

var dir := ""
var plugin: EditorPlugin
var rev := 0
var acks: Array = []
var _hash := 0
var _wrote := false
var _warm_ms := -1
var _mtime := -1  # the queue's modified time when it was last read
var _again := false  # a request waits for its tab or for a mouse button to come up: the queue is read at the next tick


static func resolve_dir() -> String:
	## The handwave folder, found the way cli/patch.py finds it (default_dir): change both. The environment, the two
	## names of the project setting, then what the project's adapter declares in its text. The adapter is read, not
	## run: it is the game's code, and the editor is no place for it.
	for name: String in ["HANDWAVE_OUT", "STAGEHAND_OUT"]:
		if OS.get_environment(name) != "":
			return _absolute(OS.get_environment(name))
	for key: String in ["handwave/output/dir", "handwave/out_dir"]:
		var set_to := String(ProjectSettings.get_setting(key, "")).strip_edges()
		if set_to != "" and not set_to.begins_with("user://"):
			return _absolute(set_to)
	var adapter: String = Pins.Adapter._find_project_adapter_path()
	if adapter != "":
		var text := FileAccess.get_file_as_string(adapter)
		for pattern: String in ["(?m)^\\s*const\\s+OUT_DIR\\b[^=\\n]*=\\s*\"([^\"]+)\"",
				"func\\s+out_dir\\s*\\([^)]*\\)[^:\\n]*:\\s*(?:#[^\\n]*\\n\\s*)*return\\s+\"([^\"]+)\""]:
			var found := RegEx.create_from_string(pattern).search(text)
			if found != null and not found.get_string(1).begins_with("user://"):
				return _absolute(found.get_string(1))
	return ProjectSettings.globalize_path("res://.handwave")


static func _absolute(path: String) -> String:
	## A folder as an absolute path: res:// as it is, a relative one inside the project.
	var full := path if path.contains("://") or path.is_absolute_path() else "res://" + path
	return ProjectSettings.globalize_path(full).trim_suffix("/")


func _ready() -> void:
	if dir == "":
		dir = resolve_dir()
	var timer := Timer.new()
	timer.wait_time = POLL_S
	timer.autostart = true
	timer.timeout.connect(_tick)
	add_child(timer)


func _tick() -> void:
	if _warm_ms < 0 or (not _wrote and EditorInterface.get_resource_filesystem().is_scanning()):
		_warm_ms = Time.get_ticks_msec()  # the first tick, or still in the first scan: an --import in a window ends here
		return
	if Time.get_ticks_msec() - _warm_ms < int(WARM_S * 1000.0):
		return
	_serve()
	write_state()


func close() -> void:
	## The editor leaves, or the plugin is turned off: the state it last wrote says so. One that never wrote writes none.
	if _wrote:
		write_state(false)


# --- editor_state.json

func state_path() -> String:
	return dir.path_join(STATE_FILE)


func unsaved_scenes() -> Variant:
	## The open scenes with unsaved edits, or null on an engine that has no get_unsaved_scenes().
	return EditorInterface.call("get_unsaved_scenes") if EditorInterface.has_method("get_unsaved_scenes") else null  # by name: an older engine must still parse this


func snapshot() -> Dictionary:
	var unsaved: Variant = unsaved_scenes()
	var root := EditorInterface.get_edited_scene_root()
	var scenes: Array = []
	for path: String in EditorInterface.get_open_scenes():
		if path != "":  # a scene that was never saved has no path, and no file to promote into
			scenes.append({"path": path, "unsaved": (path in unsaved) if unsaved != null else null})
	var picked: Array = []
	if root != null:
		for node: Node in EditorInterface.get_selection().get_selected_nodes().slice(0, PICKED):
			if node == root or root.is_ancestor_of(node):
				picked.append({"path": String(root.get_path_to(node)), "class": node.get_class()})
	return {"godot": String(Engine.get_version_info().get("string", "")), "project": ProjectSettings.globalize_path("res://").trim_suffix("/"),
			"active": root.scene_file_path if root != null else "", "scenes": scenes, "selection": picked,
			"playing": EditorInterface.is_playing_scene(), "acks": acks}


func write_state(running := true) -> bool:
	var shot := snapshot()
	var sig := JSON.stringify(shot).hash()
	if running and sig == _hash and _wrote:
		return false
	_hash = sig
	_wrote = true
	Pins.take_lock(state_path())  # the game keeps one key here, `hud` (Pins.write_hud_mode): read under the lock, it is written back as it is
	var was: Variant = Pins.read_json(state_path(), true).get("doc") if FileAccess.file_exists(state_path()) else null
	rev = maxi(rev, int((was as Dictionary).get("rev", 0)) if was is Dictionary else 0) + 1
	var doc := {"version": 1, "rev": rev, "written": Time.get_datetime_string_from_system(), "pid": OS.get_process_id(), "running": running}
	doc.merge(shot)
	if was is Dictionary and (was as Dictionary).has("hud"):
		doc["hud"] = (was as Dictionary).hud
	var ok := Pins.write_atomic(state_path(), JSON.stringify(doc, "  ", false), true) == OK
	Pins.drop_lock(state_path())
	return ok


# --- editor_queue.json

func _serve() -> void:
	## The oldest request that has no answer yet and whose time is not up: one a tick.
	var path := dir.path_join(QUEUE_FILE)
	if not FileAccess.file_exists(path) or Pins.locked(path) or (not _again and Pins.quiet(path, _mtime)):
		return
	var stamp := int(FileAccess.get_modified_time(path))
	var doc: Variant = Pins.read_json(path).get("doc")
	if not (doc is Dictionary) or not ((doc as Dictionary).get("requests") is Array):
		return  # half a file: looked at again at the next tick
	_mtime = stamp
	_again = false
	var answered := acks.map(func(ack: Dictionary) -> String: return String(ack.get("id", "")))
	for req: Variant in (doc as Dictionary).requests:
		if not (req is Dictionary) or String((req as Dictionary).get("id", "")) in answered:
			continue
		if float((req as Dictionary).get("expires", 0.0)) <= Time.get_unix_time_from_system():
			continue  # its sender stopped waiting: it is not applied, and not answered
		_handle(req)
		return


func _handle(req: Dictionary) -> void:
	var scene := String(req.get("scene", ""))
	if not (scene in EditorInterface.get_open_scenes()):
		_answer(req, "refused", "%s is not open in the editor any more: run promote again, and the file is written on disk" % scene)
		return
	var root := EditorInterface.get_edited_scene_root()
	if root == null or root.scene_file_path != scene:
		EditorInterface.open_scene_from_path(scene)  # already open: this only makes its tab the active one
		_again = true
		return
	if Input.get_mouse_button_mask() != 0:  # a drag is under way in the editor
		_again = true
		return
	var before: Variant = unsaved_scenes()
	var was_unsaved: Variant = (scene in before) if before != null else null
	var ops: Array = req.get("ops", []) if req.get("ops") is Array else []
	var got: Dictionary = Apply.new().run(plugin.get_undo_redo(), root, ops, "handwave.gd: %s" % String(req.get("note", "promote")))
	if not got.ok:
		_answer(req, "refused", String(got.message))
		return
	var saved := false
	var message := ""
	if was_unsaved == false:
		var err := EditorInterface.save_scene()
		saved = err == OK
		message = "" if saved else "save_scene gave error %d" % err
	_answer(req, "applied", message, int(got.ops), saved, was_unsaved)
	var said := "handwave.gd: %d promoted edit%s in %s, one undo step (Ctrl+Z)%s" % [int(got.ops), "" if int(got.ops) == 1 else "s", scene.get_file(),
			", saved" if saved else ", not saved: the scene had unsaved edits"]
	print(said)
	if EditorInterface.has_method("get_editor_toaster"):
		(EditorInterface.call("get_editor_toaster") as Object).call("push_toast", said)


func _answer(req: Dictionary, status: String, message: String, ops := 0, saved := false, was_unsaved: Variant = null) -> void:
	acks.append({"id": String(req.get("id", "")), "status": status, "scene": String(req.get("scene", "")), "ops": ops, "saved": saved,
			"unsaved_before": was_unsaved, "message": message, "time": Time.get_datetime_string_from_system()})
	acks = acks.slice(-ACKS)
	if status == "refused":
		print("handwave.gd: a promotion into %s was refused: %s" % [String(req.get("scene", "")).get_file(), message])
	write_state()

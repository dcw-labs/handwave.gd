@tool
extends VBoxContainer
## Scene Edits: handwave_patch.json in the editor, with no command line and no agent. The tab lists what the running
## game changed (moves, lights, adds, deletes, swaps, wires, the environment), scene by scene, each with what it was
## and what it becomes in the scene that is open. Apply writes an edit into the open scene as one undo action
## (Ctrl+Z; the scene shows as unsaved) and takes it out of the patch. Discard takes it out of the patch and leaves
## the scene alone, after a confirmation. Import playtest… merges a handwave folder or a .zip from another machine into
## this project's. Every scene is listed until This scene is turned on. A button that cannot act on the row picked is off.
##
## The patch is the game's live draft: what it holds, the running game applies on top of the scene. So an applied
## edit must leave it, or the game would apply it a second time (an add would show twice, a moved node's key would
## name a place it has left). The file is copied into history/ before every Apply, Discard and import, and Import
## reads such a copy back. Undo in the editor takes the edit out of the scene; it does not put it back in the patch.
##
## A place that a script builds at run time is in no scene file. Its edits are listed as a Runtime Patch: the game
## applies them from the patch each time it builds the place, and nothing here is broken. Focus on one opens the
## scene the project's map (EDITOR_SCENES) names for the place, with the 3D view on the edit; with no such scene,
## the builder line the edit or a pin names, in the script editor; with neither, it says what a Runtime Patch is.
##
## All the work is patch_ops.gd's, which uses no editor; the file is looked at once a second.

const Ops := preload("res://addons/handwave_gd/editor/patch_ops.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const POLL_S := 1.0
const COLS := ["Edit", "What changes", "State"]
const TITLE := "Scene Edits"

var plugin: EditorPlugin
var dir := ""
var pins_panel: Control  # the Pins tab: its store of annotations.json, and its View 3D
var _tree: Tree
var _about: RichTextLabel
var _status: Label
var _here_only: CheckBox
var _dialog: EditorFileDialog
var _confirm: ConfirmationDialog
var _apply_one: Button  # Apply (Ctrl+Z undoes): off for a Runtime Patch and a row that cannot be applied
var _apply_all: Button  # Apply All (This Scene): off with nothing of the open scene to apply
var _row_acts: Array[Button] = []  # Focus and Discard: off with nothing picked
var _doc := {}  # the patch as last read
var _rows: Array[Dictionary] = []  # the rows listed
var _hash := 0  # of the file's text as last read (0: no file)
var _mtime := -1
var _scene := ""  # the active scene the list was built for
var _dirty := true  # the list is older than the file or the scene: built again when the tab shows
var _listed := 0  # a hash of what the list shows: it is drawn again only when that changed
var _roots := {}  # a scene's root name -> its file, scanned once when a patch scene has no pin to name its file
var _scanned := false
var _doomed: Array = []  # the rows a Discard waits to be confirmed for
var _map := {}  # the project's map from a place built at run time to the scene it is looked at in (the Pins tab's editor_scenes), read at each build of the list


func setup(out_dir: String, host: EditorPlugin, pins: Control) -> void:
	plugin = host
	dir = out_dir
	pins_panel = pins
	if pins_panel != null:
		pins_panel.set("edits", self)  # its Import playtest… is this tab's importer
	name = "HandwaveEdits"
	custom_minimum_size = Vector2(0, 180)
	var bar := HBoxContainer.new()
	add_child(bar)
	_button(bar, "↻ Refresh", "Read handwave_patch.json now, and look for the scene files again", refresh)
	_button(bar, "Import playtest…", "Bring in a tester's notes: the .zip that the game's Export playtest… wrote, a handwave folder, or a patch .json from another machine "
			+ "(or a copy in history/). Nothing of this project is lost: pins and adds get the next free number", open_import)
	_here_only = CheckBox.new()
	_here_only.text = "This scene"
	_here_only.tooltip_text = "On: the edits of the scene that is open. Off: the edits of every scene"
	_here_only.button_pressed = false  # as on the Pins tab: Scene Edits (N) never opens on an empty list
	_here_only.toggled.connect(func(_on: bool) -> void: _rebuild())
	bar.add_child(_here_only)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(_status)
	_apply_all = _button(bar, "Apply All (This Scene)", "Write every edit of the open scene that can be applied into it, as one undo step (Ctrl+Z), and take them out of the patch", func() -> void: _say(apply_all()))
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	_tree = Tree.new()
	_tree.columns = COLS.size()
	_tree.column_titles_visible = true
	_tree.hide_root = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in COLS.size():
		_tree.set_column_title(i, COLS[i])
		_tree.set_column_expand(i, i == 1)
		_tree.set_column_custom_minimum_width(i, [190, 180, 130][i])
		_tree.set_column_clip_content(i, true)
	_tree.item_selected.connect(_show)
	_tree.item_activated.connect(_focus_picked)
	split.add_child(_tree)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(400, 0)
	split.add_child(side)
	_about = RichTextLabel.new()
	_about.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_about.selection_enabled = true
	_about.bbcode_enabled = true
	side.add_child(_about)
	var acts := HBoxContainer.new()
	side.add_child(acts)
	_row_acts.append(_button(acts, "Focus", "Open the edit's scene, select its node and put the 3D view on it. For a place a script builds at run time: the scene the project's EDITOR_SCENES names for it, "
			+ "else the builder line in the script editor", _focus_picked))
	_apply_one = _button(acts, "Apply (Ctrl+Z undoes)", "Write this edit into the open scene as one undo step, and take it out of the patch. On a scene's row: every edit of it that can be applied",
			func() -> void: _apply_picked())
	_row_acts.append(_button(acts, "Discard", "Take this edit out of the patch, after a confirmation. The scene file is not changed. On a scene's row: every edit of it", _discard_picked))
	_dialog = EditorFileDialog.new()
	_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_ANY
	_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_dialog.show_hidden_files = true  # the folder is .handwave
	_dialog.title = "Import playtest: the .zip the game's Export playtest wrote, a handwave folder, or a patch .json"
	_dialog.filters = PackedStringArray(["*.zip ; A zipped handwave folder", "*.json ; annotations.json, handwave_patch.json or a copy in history/"])
	for picked: StringName in [&"file_selected", &"dir_selected"]:
		_dialog.connect(picked, func(path: String) -> void:
			if pins_panel != null:  # the Pins tab says it too: Import playtest… is pressed there
				_say(String(pins_panel.call("import_playtest", path)))
			else:
				_say(import_bundle(path)))
	add_child(_dialog)
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(func() -> void: _say(discard(_doomed)))
	add_child(_confirm)
	var timer := Timer.new()
	timer.wait_time = POLL_S
	timer.autostart = true
	timer.timeout.connect(_poll)
	add_child(timer)
	visibility_changed.connect(func() -> void:
		if _dirty and is_visible_in_tree():
			_rebuild())
	var history := plugin.get_undo_redo()
	if history != null and history.has_signal(&"version_changed"):  # an edit or an undo in the scene: the "before" of a row is older than the scene
		history.connect(&"version_changed", func() -> void: _dirty = true)
	_read()
	_sync_acts()


func open_import() -> void:
	## The file dialog of Import playtest…, on this tab and on the Pins tab.
	_dialog.popup_centered_ratio(0.6)


func _button(to: Control, text: String, tip: String, run: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(run)
	to.add_child(b)
	return b


func _sync_acts() -> void:
	## A button that cannot act on what is picked is off: nothing picked, a Runtime Patch (no scene file holds it), an
	## edit that cannot be applied.
	var rows := picked_rows()
	for b: Button in _row_acts:
		b.disabled = rows.is_empty()
	_apply_one.disabled = rows.is_empty() or rows[0].get("runtime") == true or rows.all(func(row: Dictionary) -> bool: return row.why != "")
	var root := EditorInterface.get_edited_scene_root()
	_apply_all.disabled = not _rows.any(func(row: Dictionary) -> bool: return row.why == "" and is_open(root, String(row.scene), scene_file(String(row.scene))))


static func esc(text: String) -> String:
	## Plain text for a BBCode label: a "[" of a value or a path is not read as a tag.
	return text.replace("[", "[lb]")


func _say(text: String) -> void:
	## What an action did: on the bar, in the Output panel and as the editor's toast.
	_status.text = text
	_status.tooltip_text = text
	print("handwave.gd: " + text)
	if EditorInterface.has_method("get_editor_toaster"):  # by name: an older engine must still parse this
		(EditorInterface.call("get_editor_toaster") as Object).call("push_toast", text)


# --- the file

func _poll() -> void:
	var path := Ops.patch_path(dir)
	var root := EditorInterface.get_edited_scene_root()
	var changed := (root.scene_file_path if root != null else "") != _scene
	if not FileAccess.file_exists(path):
		changed = _read() or changed if _hash != 0 else changed
	elif not Pins.quiet(path, _mtime) and not Pins.locked(path):
		changed = _read() or changed
	if changed or _dirty:
		_dirty = true
		if is_visible_in_tree():
			_rebuild()


func _read() -> bool:
	## The patch file into _doc. True when it changed. A file that is locked or half written is read at the next poll.
	var path := Ops.patch_path(dir)
	var text := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var doc := Ops.read_patch(dir) if text != "" else {}
	if text != "" and doc.is_empty():
		return false
	_mtime = int(FileAccess.get_modified_time(path)) if text != "" else -1
	var mark := text.hash() if text != "" else 0
	if mark == _hash:
		return false
	_hash = mark
	_doc = doc
	_retitle()
	return true


func _retitle() -> int:
	## How many edits the patch holds, in the tab's title: seen while another tab is in front.
	var total := 0
	for section: Variant in (_doc.get("scenes", {}) as Dictionary).values():
		total += Ops.count(section) if section is Dictionary else 0
	var tabs := get_parent() as TabContainer
	if tabs != null:
		tabs.set_tab_title(get_index(), "%s (%d)" % [TITLE, total] if total > 0 else TITLE)
	return total


func refresh() -> void:
	_scanned = false
	_roots = {}
	_hash = -1
	_read()
	_rebuild()
	_status.text = "%s read" % Ops.patch_path(dir).get_file() if _hash != 0 else "no handwave_patch.json in %s yet" % dir


func scene_file(scene_key: String) -> String:
	## The .tscn a patch scene is in, or "": a pin's, else the scene whose root has the key's name (found once).
	var pins := _pins()
	var file := Ops.scene_file(scene_key, pins, _roots)
	if file == "" and not _scanned:
		_scanned = true
		_roots = Ops.root_names()
		file = Ops.scene_file(scene_key, pins, _roots)
	return file


func look_scene(scene_key: String) -> String:
	## The .tscn a patch scene is looked at in: the project's map first (a place a script builds), else its own file.
	return Ops.look_scene(scene_key, scene_file(scene_key), _map)


func _pins() -> Array:
	return pins_panel.get("store").get("pins") if pins_panel != null else []


static func is_open(root: Node, scene_key: String, file: String) -> bool:
	## The patch scene is the one in the editor: its root has the key's name, or its file is the scene's.
	return root != null and (String(root.name) == scene_key.get_slice("/", 0) or (file != "" and file == root.scene_file_path))


# --- the list

func _rebuild() -> void:
	_dirty = false
	var root := EditorInterface.get_edited_scene_root()
	_scene = root.scene_file_path if root != null else ""
	_map = pins_panel.call("editor_scenes") if pins_panel != null else {}
	var pins := _pins()
	var was := picked_id()
	var groups: Array = []  # [scene key, its file, it is the open scene, its rows, the scene it is looked at in]
	var mark := ""
	_rows.clear()
	for scene_key: String in (_doc.get("scenes", {}) as Dictionary):
		var section: Variant = _doc.scenes[scene_key]
		if not (section is Dictionary) or Ops.count(section) == 0:
			continue
		var file := scene_file(scene_key)
		var here := is_open(root, scene_key, file)
		if _here_only.button_pressed and not here:
			continue
		var rows := Ops.rows(root if here else null, scene_key, section, Ops.pin_paths(scene_key, pins))
		var look := Ops.look_scene(scene_key, file, _map)
		if not here and Ops.is_runtime(file, look):
			Ops.mark_runtime(rows)
		groups.append([scene_key, file, here, rows, look])
		_rows.append_array(rows)
		mark += "%s|%s|%s|%s\n" % [scene_key, file, here, look] + "".join(PackedStringArray(rows.map(func(row: Dictionary) -> String: return "%s|%s|%s|%s\n" % [row.id, row.title, row.lines, row.why])))
	if mark.hash() == _listed and _tree.get_root() != null:
		return  # an edit in the scene that changed no row: the list stays as it is, with its scroll and its pick
	_listed = mark.hash()
	_tree.clear()
	var top := _tree.create_item()
	var dim := get_theme_color(&"font_disabled_color", &"Editor")
	var ready := 0
	for group: Array in groups:
		var scene_key: String = group[0]
		var file: String = group[1]
		var here: bool = group[2]
		var rows: Array[Dictionary] = group[3]
		var look: String = group[4]
		var runtime: bool = not rows.is_empty() and rows[0].get("runtime") == true
		var can := rows.filter(func(row: Dictionary) -> bool: return row.why == "").size()
		var head := _tree.create_item(top)
		head.set_metadata(0, "scene\t" + scene_key)
		head.set_text(0, scene_key)
		head.set_text(1, "%s%s" % [Ops.RUNTIME, " · seen in %s" % look if look != "" else ""] if runtime else file)
		head.set_tooltip_text(1, _runtime_words(scene_key, look) if runtime else file)
		head.set_text(2, "%d edit%s, %d to apply" % [rows.size(), "" if rows.size() == 1 else "s", can] if here
				else "%d edit%s: %s" % [rows.size(), "" if rows.size() == 1 else "s", "live on play" if runtime else "double-click to open"])
		ready += can
		for row: Dictionary in rows:
			var item := _tree.create_item(head)
			item.set_metadata(0, String(row.id))
			item.set_text(0, String(row.title))
			item.set_text(1, "; ".join(PackedStringArray(row.lines)))
			item.set_text(2, "ready" if row.why == "" else String(row.why))
			item.set_tooltip_text(1, "\n".join(PackedStringArray(row.lines)))
			item.set_tooltip_text(2, _runtime_words(scene_key, look) if runtime else String(row.why))
			if row.why != "" and not runtime:  # a Runtime Patch is no fault: it is not dimmed
				for col in COLS.size():
					item.set_custom_color(col, dim)
			if String(row.id) == was:
				item.select(0)
		if "scene\t" + scene_key == was:
			head.select(0)
	var total := _retitle()
	_status.text = "%d edit%s in the patch, %d listed, %d to apply here" % [total, "" if total == 1 else "s", _rows.size(), ready]
	_status.tooltip_text = Ops.patch_path(dir)
	if _tree.get_selected() == null:
		_about.text = "[b]No edits yet.[/b]\nThe running game writes them: F2, then move a prop, tune a light or wire a zone. Import playtest… brings in a tester's." if total == 0 \
				else ("No edit of the open scene. Turn This scene off to list every scene's." if _rows.is_empty() else "Pick an edit: what it changes shows here.")
	else:
		_show()
	_sync_acts()


func shown() -> Array[Dictionary]:
	return _rows


func picked_id() -> String:
	var item := _tree.get_selected() if _tree != null else null
	return String(item.get_metadata(0)) if item != null else ""


func picked_rows() -> Array:
	## The row picked, or every row of the scene whose own line is picked.
	var id := picked_id()
	return _rows.filter(func(row: Dictionary) -> bool: return row.id == id or id == "scene\t" + String(row.scene))


func _show() -> void:
	var rows := picked_rows()
	if rows.is_empty():
		return
	var lines: PackedStringArray = []
	var runtime: bool = rows[0].get("runtime") == true
	var look := look_scene(String(rows[0].scene))
	var plural := func(n: int) -> String: return "%d edit%s" % [n, "" if n == 1 else "s"]
	if runtime and picked_id().begins_with("scene\t"):
		lines.append_array(["[b]%s   %s[/b]" % [esc(String(rows[0].scene)), Ops.RUNTIME], "%s." % plural.call(rows.size()), "", esc(_runtime_words(String(rows[0].scene), look)), "",
				"[b]Focus:[/b] %s." % esc(_focus_words(rows[0], look, true)), "[b]Discard:[/b] all %d leave the patch, and the game stops applying them." % rows.size()])
	elif picked_id().begins_with("scene\t"):
		var can := rows.filter(func(row: Dictionary) -> bool: return row.why == "").size()
		lines.append_array(["[b]%s   %s[/b]" % [esc(String(rows[0].scene)), esc(scene_file(String(rows[0].scene)))], "%s, %d can be applied to the open scene." % [plural.call(rows.size()), can], "",
				"[b]Apply:[/b] one undo step (Ctrl+Z); they leave the patch. Save with Ctrl+S.", "[b]Discard:[/b] all %d leave the patch; the scene file is not changed." % rows.size()])
	else:
		var row: Dictionary = rows[0]
		lines.append("[b]%s[/b]" % esc(String(row.title)))
		for line: String in PackedStringArray(row.lines):  # what it was -> what it becomes
			lines.append("[code]%s[/code]" % esc(line))
		for line: String in PackedStringArray(row.notes):
			lines.append(esc(line))
		lines.append("")
		if runtime:
			lines.append_array([esc(_runtime_words(String(row.scene), look)), "[b]Focus:[/b] %s." % esc(_focus_words(row, look, false))])
		elif row.why != "":
			lines.append("[b]Cannot be applied:[/b] %s." % esc(String(row.why)))
		else:
			lines.append("[b]Apply:[/b] %d change%s to the open scene, one undo step (Ctrl+Z)." % [(row.ops as Array).size(), "" if (row.ops as Array).size() == 1 else "s"])
			if not (row.left as Array).is_empty():
				lines.append("These stay in the patch: %s." % esc(", ".join(PackedStringArray(row.left))))
		if row.key != "":
			lines.append("[color=#%s]key[/color]  %s" % [get_theme_color(&"font_disabled_color", &"Editor").to_html(false), esc(String(row.key))])
	_about.text = "\n".join(lines)
	_sync_acts()


# --- Focus

func _focus_picked() -> void:
	var rows := picked_rows()
	if not rows.is_empty():
		_say(await focus(rows[0], picked_id().begins_with("scene\t")))


func focus(row: Dictionary, scene_only := false) -> String:
	## Opens the edit's scene, puts the 3D view on its place and selects its node (for an add: the node it goes
	## under). Returns one line that says what it did. A coroutine: the editor needs a frame after each step.
	## A place a script builds at run time has no scene of its own: the scene the project's map names for it is
	## opened, with the 3D view on the edit; with no such scene, the builder line in the script editor.
	var scene := String(row.scene)
	var file := scene_file(scene)
	var look := Ops.look_scene(scene, file, _map)
	if look == "":
		var built := _open_builder(row, false)
		return built if built != "" else "Runtime-only code-built scene (%s): its edits apply live from %s on play; 1-click Apply works on .tscn scenes" % [scene, Ops.patch_path(dir).get_file()]
	var id := String(row.id)
	var said := ""
	if row.at is Vector3 and not scene_only:
		var at: Vector3 = row.at
		said = await pins_panel.call("view_3d", {"id": 0, "scene": {"file": look}, "hit": {"position": [at.x, at.y, at.z]}})
	else:
		EditorInterface.open_scene_from_path(look)
		await get_tree().process_frame
	_rebuild()  # the scene is the open one now: its rows name their nodes
	var on_edit := "; the 3D view is on the edit" if said.begins_with("the 3D view is on") else ""
	var root := EditorInterface.get_edited_scene_root()
	var fresh := _rows.filter(func(r: Dictionary) -> bool: return r.id == id)
	var node := root.get_node_or_null(NodePath(String(fresh[0].node))) if root != null and not fresh.is_empty() and not scene_only and String(fresh[0].node) != "" else null
	if node != null:
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(node)
		EditorInterface.edit_node(node)
		if not (node is Node3D):
			EditorInterface.set_main_screen_editor("2D" if node is CanvasItem else "3D")
		return "%s selected in %s%s" % [root.get_path_to(node), look, on_edit]
	if look != file:  # the project's map sent the place here
		return "%s is open: %s is looked at here%s. %s: 1-click Apply works on .tscn scenes" % [look, scene, on_edit, Ops.RUNTIME]
	if scene_only:
		return "%s is open" % look
	var line := _open_builder(row, true)
	if line != "":
		return line
	return "%s is open; the edit names no node of it%s" % [look, " (a runtime shell: a script builds the place, and the edit applies live on play)" if said.contains("runtime shell") else ""]


func _open_builder(row: Dictionary, own_only: bool) -> String:
	## The builder line of a row's edit, opened in the script editor as the Pins tab's Jump does; "" when the edit,
	## its pin and (not `own_only`) its scene name none. Returns what was opened and what it is.
	var src := Ops.built_at(row, _pins(), [] if own_only else _rows)
	var at: String = pins_panel.call("open_site", src) if pins_panel != null and not src.is_empty() else ""
	if at == "":
		return ""
	if src.get("near") == true:
		return "%s is open: the script that builds %s at run time (the nearest line its edits and pins name). %s until the edit is written there" % [at, row.scene, Ops.RUNTIME]
	return "%s is open: the line that builds this node at run time. %s until the edit is written there" % [at, Ops.RUNTIME]


func _runtime_words(scene_key: String, look: String) -> String:
	## What a Runtime Patch is, for a row's tooltip and the side panel.
	return ("%s: a script builds %s at run time, so no scene file holds its edits. The running game applies them from %s each time it builds the place. "
			+ "1-click Apply (Ctrl+Z) works on the edits of .tscn scenes%s.") % [
			Ops.RUNTIME, scene_key, Ops.patch_path(dir).get_file(), "; this place can be looked at in %s" % look if look != "" else ""]


func _focus_words(row: Dictionary, look: String, scene_only: bool) -> String:
	## What Focus will do for a Runtime Patch row, before it is pressed.
	if look != "":
		return "opens %s%s" % [look, "" if scene_only or not (row.at is Vector3) else ", with the 3D view on the edit"]
	var src := Ops.built_at(row, _pins(), _rows)
	var site: Dictionary = pins_panel.call("builder_site", src) if pins_panel != null and not src.is_empty() else {}
	return "opens %s:%d, the script that builds it" % [site.path, int(site.line)] if not site.is_empty() else "no scene and no builder line is named for this place"


# --- Apply, Discard, Import

func _apply_picked() -> void:
	var rows := picked_rows()
	if rows.is_empty():
		return
	if rows[0].get("runtime") == true:
		_say("nothing to apply: %s is a %s. No scene file holds it; 1-click Apply works on .tscn scenes" % [rows[0].scene, Ops.RUNTIME])
		return
	if not is_open(EditorInterface.get_edited_scene_root(), String(rows[0].scene), scene_file(String(rows[0].scene))):
		_say(await focus(rows[0], true) + ". Look at its edits, then press Apply again")
		return
	_say(apply(rows))


func apply_all() -> String:
	var root := EditorInterface.get_edited_scene_root()
	if _dirty or root == null:
		_rebuild()
	return apply(_rows.filter(func(row: Dictionary) -> bool: return is_open(root, String(row.scene), scene_file(String(row.scene)))))


func apply(rows: Array) -> String:
	## The rows that can be applied, into the open scene as one undo action, then out of the patch. Returns one line
	## that says what it did. The scene is left unsaved: Ctrl+Z takes the edit back, Ctrl+S keeps it.
	var root := EditorInterface.get_edited_scene_root()
	var can := rows.filter(func(row: Dictionary) -> bool: return row.why == "")
	if root == null or can.is_empty():
		return "nothing to apply: no edit picked can go into the open scene" + (" (%s)" % rows[0].why if rows.size() == 1 else "")
	var got := Ops.apply(plugin.get_undo_redo(), root, can, "handwave.gd: %s" % (String(can[0].title) if can.size() == 1 else "%d scene edits" % can.size()))
	var done: Array = got.applied
	var said := "no edit was applied"
	if not done.is_empty():
		var cut := Ops.prune(dir, done)
		said = "%d edit%s applied to %s, one undo step (Ctrl+Z). Save with Ctrl+S. " % [done.size(), "" if done.size() == 1 else "s", root.scene_file_path.get_file() if root.scene_file_path != "" else String(root.name)]
		said += "Taken out of the patch (it is kept as it was in %s)" % String(cut.snapshot).get_file() if cut.ok else "NOT taken out of the patch: %s" % cut.message
	for refused: Dictionary in got.refused:
		said += ". Refused: %s (%s)" % [refused.row.title, refused.message]
	_read()
	_rebuild()
	return said


func _discard_picked() -> void:
	_doomed = picked_rows()
	if _doomed.is_empty():
		return
	var what := "this edit (%s)" % _doomed[0].title if _doomed.size() == 1 else "all %d edits of %s" % [_doomed.size(), _doomed[0].scene]
	_confirm.dialog_text = "Discard %s from the patch?\nThe scene file is not changed. The patch as it is now is kept in %s." % [what, dir.path_join(Ops.HISTORY)]
	_confirm.popup_centered()


func discard(rows: Array) -> String:
	## The rows out of the patch, with the scene left alone. Returns one line that says what it did.
	if rows.is_empty():
		return "nothing to discard"
	var cut := Ops.prune(dir, rows, true)
	_read()
	_rebuild()
	return "%d edit%s discarded from the patch; no scene was changed. The patch as it was is kept in %s" % [rows.size(), "" if rows.size() == 1 else "s", String(cut.snapshot).get_file()] if cut.ok \
			else "nothing was discarded: %s" % cut.message


func import_bundle(path: String) -> String:
	## A handwave folder, a .zip of one or one .json merged into this project's folder. Returns what came in.
	var got := Ops.import_bundle(path, dir)
	if not got.ok:
		return "nothing was imported: %s" % got.message
	if pins_panel != null:
		pins_panel.get("store").call("load_file")  # the Pins tab lists them at its next look
	if int(got.edits) > 0:
		_here_only.set_pressed_no_signal(false)  # they may be of any scene: list them all
	_read()
	_rebuild()
	return "%s, from %s" % [got.message, path]

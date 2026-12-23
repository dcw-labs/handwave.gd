@tool
extends VBoxContainer
## The pins of the running game, in the editor: a bottom panel that lists annotations.json, and discs for the pins
## of the open scene on the 3D viewport's overlay (drawn on the editor's own control: nothing is added to the scene).
## A pin with a builder line opens that script at the line; any other opens its scene and selects its node. Resolve
## is `handwave.py pins resolve`: the same write, through handwave_pins.gd. The file is looked at once a second.
## Load Open reads the file now and lists every open pin of the project, whatever scene is being edited. View 3D
## opens the scene a pin can be looked at in (the project's EDITOR_SCENES, else the pin's own scene file) and puts
## the 3D viewport's camera on the pin. ▶ In Game writes view_pin.json: the running game goes to the pin, or one is
## started and goes there. The project's adapter is read as text here and never run.
## A pin an agent added (`handwave.py add-pin`: source "agent", or the tag qa-agent) is marked [QA] with its severity,
## in its severity's colour; the Show box lists All, Mine (the person's own) or QA Agent, and Resolve is one click.
## The list is newest first, as the game's drawer; the tab's title counts the open pins. A click on the picture opens
## it large (Open External hands it to the system's viewer). The buttons that act on a pin are off with none picked.
## A pin's hitch telemetry (`perf`, from F4 and P in the game) and its measured span (`measure`, the Tape Measure)
## show in the list's Tags column and in the pin's details, in the editor's warning or error colour when a frame
## spiked or the span is too narrow or too low for the player: no command line and no agent needed to read them.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const POLL_S := 1.0
const COLS := ["#", "Scene", "Tags", "Note", "Built"]
const WHOSE := ["All", "Mine", "QA Agent"]  # the Show box: every pin, the person's own, an agent's (Pins.is_agent)
const DISC := 7.0
const MANIFEST := "res://handwave.manifest.json"
const FOCUS_SELECTION := 7  # the id of "Focus Selection" in a 3D viewport's view menu
const MARKER := "HandwavePinFocus"  # the node View 3D stands on the pin for a few frames: it has no owner, so it is in no saved scene

var plugin: EditorPlugin
var store: RefCounted  # a Pins of the handwave folder
var edits: Control  # the Scene Edits tab (it sets this): the importer and its file dialog are there
var _tree: Tree
var _picture: TextureRect
var _about: RichTextLabel
var _reply: LineEdit
var _status: Label
var _open_only: CheckBox
var _here_only: CheckBox
var _whose: OptionButton
var _overlay: CheckBox
var _acts: Array[Button] = []  # Jump, View 3D, ▶ In Game, Resolve: off while no pin is picked
var _lightbox: PopupPanel  # the pin's picture, large: a click on the thumbnail
var _lightbox_picture: TextureRect
var _scripts := {}  # a script's file name -> its res:// path, filled at the first jump
var _seen := -1  # the store's `changes` the list was built from
var _scene := ""  # the active scene the list was built for
var _scene_map := {}  # EDITOR_SCENES + manifest editor_scenes, cached per rebuild


func setup(dir: String, host: EditorPlugin) -> void:
	plugin = host
	store = Pins.new(dir)
	name = "HandwavePins"
	custom_minimum_size = Vector2(0, 180)
	var bar := HBoxContainer.new()
	add_child(bar)
	_button(bar, "↻ Load Open", "Read annotations.json now and list every open pin of the project, whatever scene is being edited", load_open)
	_button(bar, "Import playtest…", "Bring in a tester's notes: the .zip that the game's Export playtest… wrote (or a handwave folder). Its pins, their pictures and its scene edits join this project's; "
			+ "nothing of this project is lost", open_import)
	_open_only = _check(bar, "Open only", true)
	_here_only = _check(bar, "This scene", false)
	_whose = OptionButton.new()
	_whose.tooltip_text = "Whose pins are listed: every pin, the ones you made in the game, or the ones an agent added (a QA pass)"
	for word: String in WHOSE:
		_whose.add_item(word)
	_whose.item_selected.connect(func(_i: int) -> void: _rebuild())
	bar.add_child(_whose)
	_overlay = _check(bar, "Show in viewport", true)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(_status)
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
		_tree.set_column_expand(i, i == 3)
		_tree.set_column_custom_minimum_width(i, [64, 150, 110, 200, 190][i])
	_tree.item_selected.connect(_show)
	_tree.item_activated.connect(_jump_picked)
	split.add_child(_tree)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(460, 0)
	split.add_child(side)
	var top := HBoxContainer.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(top)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2(200, 120)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_STOP
	_picture.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_picture.tooltip_text = "Click: the picture, large"
	_picture.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			open_lightbox())
	top.add_child(_picture)
	_about = RichTextLabel.new()
	_about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_about.selection_enabled = true
	_about.bbcode_enabled = true
	top.add_child(_about)
	var go := HBoxContainer.new()  # where the pin is
	side.add_child(go)
	_acts.append(_button(go, "Jump", "The builder line that made it; else its scene, with its node selected (F frames it)", _jump_picked))
	_acts.append(_button(go, "View 3D", "Open the scene the pin can be looked at in, and put the 3D viewport's camera on the pin", _view_3d_picked))
	_acts.append(_button(go, "▶ In Game", "The running game goes to the pin: its place, its camera, its target locked. With no game running, one is started", _in_game_picked))
	var done := HBoxContainer.new()  # what was done about it
	side.add_child(done)
	_reply = LineEdit.new()
	_reply.placeholder_text = "what changed (optional); Enter resolves"
	_reply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reply.text_submitted.connect(func(_text: String) -> void: _resolve_picked())
	done.add_child(_reply)
	_acts.append(_button(done, "Resolve", "Mark the pin done: it leaves the game's screen", _resolve_picked))
	_lightbox = PopupPanel.new()
	var box := VBoxContainer.new()
	_lightbox.add_child(box)
	_lightbox_picture = TextureRect.new()
	_lightbox_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_lightbox_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_lightbox_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_lightbox_picture)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(foot)
	_button(foot, "Open External", "The picture in the system's own viewer", _open_picture)
	_button(foot, "Close", "Esc closes it too", _lightbox.hide)
	add_child(_lightbox)
	var timer := Timer.new()
	timer.wait_time = POLL_S
	timer.autostart = true
	timer.timeout.connect(_poll)
	add_child(timer)
	_rebuild()


func open_import() -> void:
	## Import playtest…: the Scene Edits tab's own file dialog, from here.
	if edits != null:
		edits.call("open_import")


func import_playtest(path: String) -> String:
	## A playtest .zip or folder merged in by the Scene Edits tab's importer; what came in is said here too, and listed.
	var said := String(edits.call("import_bundle", path)) if edits != null else "nothing was imported: the Scene Edits tab is not there"
	_rebuild()
	_status.text = said  # after the list, which writes its own count there
	_status.tooltip_text = said
	return said


func _check(to: Control, text: String, on: bool) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = on
	box.toggled.connect(func(_on: bool) -> void: _rebuild())
	to.add_child(box)
	return box


func _button(to: Control, text: String, tip: String, run: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(run)
	to.add_child(b)
	return b


func _poll() -> void:
	store.call("poll")
	var root := EditorInterface.get_edited_scene_root()
	var scene := root.scene_file_path if root != null else ""
	if int(store.get("changes")) != _seen or scene != _scene:
		_rebuild()


# --- the list

func shown() -> Array:
	## The pins the filters leave, oldest first.
	var root := EditorInterface.get_edited_scene_root()
	var here := root.scene_file_path if root != null else ""
	return (store.get("pins") as Array).filter(func(pin: Variant) -> bool:
		return pin is Dictionary and not (_open_only.button_pressed and Pins.is_done(pin)) and not (_here_only.button_pressed and _editor_scene_in(pin, _scene_map) != here) and _whose_pin(pin))


func _whose_pin(pin: Dictionary) -> bool:
	## The Show box takes the pin: All, Mine (the person's own) or QA Agent (an agent's).
	return _whose.selected <= 0 or Pins.is_agent(pin) == (_whose.selected == 2)


func severity_color(pin: Dictionary) -> Color:
	## An agent's pin by how bad it says it is, in the editor's own colours: info, warn, blocker.
	return get_theme_color([&"accent_color", &"warning_color", &"error_color"][Pins.SEVERITIES.find(Pins.severity(pin))], &"Editor")


static func scene_file(pin: Dictionary) -> String:
	return String((pin.get("scene", {}) as Dictionary).get("file", ""))


static func hit_path(pin: Dictionary) -> String:
	## The run-time path of the node a pin is on; "" for a pin on no node (a floor: the file holds null).
	var hit: Variant = pin.get("hit")
	var path: Variant = (hit as Dictionary).get("path") if hit is Dictionary else null
	return path if path is String else ""


static func perf_line(pin: Dictionary) -> Dictionary:
	## The pin's perf summary as one line and a level (0 calm, 1 a spike, 2 three spikes or more, or a frame of 100 ms
	## or more); {} for a pin with no sampled perf.
	var perf: Variant = pin.get("perf")
	if not (perf is Dictionary) or int((perf as Dictionary).get("samples", 0)) <= 0:
		return {}
	var p: Dictionary = perf
	var spikes := int(p.get("spikes", 0))
	var peak := float(p.get("max_ms", 0.0))
	var words := "p95 %.1f ms · peak %.1f ms" % [float(p.get("p95_ms", 0.0)), peak]
	if spikes > 0:
		words += " · %d spike%s" % [spikes, "" if spikes == 1 else "s"]
	var worst: Variant = p.get("worst")
	if worst is Dictionary and String((worst as Dictionary).get("site", "")) != "":
		words += " · at " + String((worst as Dictionary).site)
	var level := 0
	if spikes >= 3 or peak >= 100.0:
		level = 2
	elif spikes > 0:
		level = 1
	return {"text": words, "short": ("%d spike%s" % [spikes, "" if spikes == 1 else "s"]) if spikes > 0 else "", "level": level}


static func measure_line(pin: Dictionary) -> Dictionary:
	## The pin's measured span as one line and a level (0 PASS or CLEAR, 1 TIGHT, 2 BLOCKED or LOW, 0 with no grade);
	## {} for a pin with no span.
	var m: Variant = pin.get("measure")
	if not (m is Dictionary) or not (m as Dictionary).has("distance"):
		return {}
	var d: Dictionary = m
	var grade := String(d.get("grade", ""))
	var words := "%.2f m (XZ %.2f · ΔY %+.2f)" % [float(d.get("distance", 0.0)), float(d.get("horiz", 0.0)), float(d.get("vert", 0.0))]
	if grade != "":
		var height := String(d.get("axis", "")) == "height"
		words += " · %s vs player %.2f m %s" % [grade, float(d.get("player_height" if height else "player_width", 0.0)), "tall" if height else "wide"]
	return {"text": words, "short": "%.2f m%s" % [float(d.get("distance", 0.0)), " " + grade if grade != "" else ""],
			"level": {"TIGHT": 1, "BLOCKED": 2, "LOW": 2}.get(grade, 0)}


func level_color(level: int) -> Color:
	## The editor's own colours: calm (the plain font), warning (amber), error (red).
	return get_theme_color([&"font_color", &"warning_color", &"error_color"][clampi(level, 0, 2)], &"Editor")


static func src_of(pin: Dictionary) -> Dictionary:
	var src: Variant = (pin.get("hit", {}) as Dictionary).get("src")
	return src if src is Dictionary else {}


func _rebuild() -> void:
	var root := EditorInterface.get_edited_scene_root()
	_scene = root.scene_file_path if root != null else ""
	_scene_map = editor_scenes()
	_seen = int(store.get("changes"))
	var was := picked_id()
	_tree.clear()
	var top := _tree.create_item()
	var rows := shown()
	var newest := rows.duplicate()  # newest first, as the game's drawer lists them
	newest.reverse()
	for pin: Dictionary in newest:
		var src := src_of(pin)
		var item := _tree.create_item(top)
		item.set_metadata(0, int(pin.get("id", 0)))
		item.set_text(0, "#%d" % int(pin.get("id", 0)))
		item.set_text(1, String((pin.get("scene", {}) as Dictionary).get("key", "")))
		item.set_text(2, " ".join(PackedStringArray(pin.get("tags", []))))
		if Pins.is_agent(pin):
			item.set_text(0, "[QA] #%d" % int(pin.get("id", 0)))
			item.set_text(2, ("%s  %s" % [Pins.severity(pin), item.get_text(2)]).strip_edges())
			item.set_tooltip_text(0, "QA pin by %s · %s" % [str(pin.get("by", "an agent")), Pins.severity(pin)])
			for col: int in [0, 2]:
				item.set_custom_color(col, severity_color(pin))
		var perf := perf_line(pin)
		var span := measure_line(pin)
		var marks := PackedStringArray([item.get_text(2)])
		var level := 0
		for got: Dictionary in [perf, span]:
			if not got.is_empty() and String(got.short) != "":
				marks.append(String(got.short))
				level = maxi(level, int(got.level))
		item.set_text(2, "  ".join(marks).strip_edges())
		if level > 0 and not Pins.is_agent(pin):  # an agent's pin keeps its severity's colour
			item.set_custom_color(2, level_color(level))
		item.set_tooltip_text(2, "\n".join(PackedStringArray([String(perf.get("text", "")), String(span.get("text", ""))])).strip_edges())
		item.set_text(3, String(pin.get("note", "")))
		item.set_text(4, String(src.get("at", "")).get_slice("<", 0) if src.has("at") else scene_file(pin).get_file())
		item.set_tooltip_text(4, String(src.get("at", "")) + ("  in " + String(src.get("fn", "")) if src.has("fn") else ""))
		if Pins.is_done(pin):
			for col in COLS.size():
				item.set_custom_color(col, get_theme_color(&"font_disabled_color", &"Editor"))
		if int(pin.get("id", 0)) == was:
			item.select(0)
	var all: Array = store.get("pins")
	_status.text = "%d shown of %d" % [rows.size(), all.size()]
	_status.tooltip_text = String(store.get("dir")).path_join(Pins.FILE)
	_retitle()
	if _tree.get_selected() == null:
		_picture.texture = null
		_picture.visible = false
		_about.text = ("[b]No pins here yet.[/b]\nIn the running game: F4 marks a moment (no pause, no typing); F2, then Ctrl+Click, pins a note on a thing. "
				+ "A tester's .zip comes in with Import playtest….") if rows.is_empty() else "Pick a pin: its note, its place and its picture show here."
	_sync_acts()
	plugin.update_overlays()


func _retitle() -> int:
	## How many pins are open, in the tab's title: seen while another tab is in front.
	var open := (store.get("pins") as Array).filter(func(pin: Variant) -> bool: return pin is Dictionary and not Pins.is_done(pin)).size()
	var tabs := get_parent() as TabContainer
	if tabs != null:
		tabs.set_tab_title(get_index(), "Pins (%d)" % open if open > 0 else "Pins")
	return open


func _sync_acts() -> void:
	## The buttons that act on a pin are off while none is picked.
	var none := picked_id() < 0
	for b: Button in _acts:
		b.disabled = none
	_reply.editable = not none


static func esc(text: String) -> String:
	## Plain text for a BBCode label: a "[" of a note or a path is not read as a tag.
	return text.replace("[", "[lb]")


func picked_id() -> int:
	var item := _tree.get_selected() if _tree != null else null
	return int(item.get_metadata(0)) if item != null else -1


func picked() -> Dictionary:
	var pin: Variant = store.call("find", picked_id())
	return pin if pin is Dictionary else {}


func _show() -> void:
	var pin := picked()
	if pin.is_empty():
		return
	var src := src_of(pin)
	var lines := PackedStringArray(["[b]#%d  %s  %s[/b]" % [int(pin.id), String(pin.get("status", "open")), esc(String(pin.get("time", "")))], esc(String(pin.get("note", "")))])
	var field := func(name: String, value: String) -> String: return "[color=#%s]%s[/color]  %s" % [get_theme_color(&"font_disabled_color", &"Editor").to_html(false), name, esc(value)]
	if Pins.is_agent(pin):
		lines.append("[lb]QA]  by %s  severity %s" % [esc(str(pin.get("by", "an agent"))), Pins.severity(pin)])
		var found: Variant = pin.get("diagnostics")
		for name: Variant in (found as Dictionary) if found is Dictionary else {}:
			lines.append(field.call("diag", "%s %s" % [str(name), str((found as Dictionary)[name])]))
	if src.has("key"):
		lines.append(field.call("key", String(src.key)))
	if src.has("at"):
		lines.append(field.call("built", "%s%s" % [String(src.at), "  in " + String(src.fn) if src.has("fn") else ""]))
	lines.append(field.call("node", hit_path(pin) if hit_path(pin) != "" else "-"))
	var light: Dictionary = pin.get("light", {}) if pin.get("light") is Dictionary else {}
	if light.has("verdict"):
		lines.append(field.call("light", "%s  %s" % [str(light.get("total", "")), String(light.verdict)]))
	for row: Array in [["perf", perf_line(pin)], ["measure", measure_line(pin)]]:
		var got: Dictionary = row[1]
		if not got.is_empty():
			var said: String = field.call(row[0], String(got.text))
			lines.append(said if int(got.level) == 0 else "[color=#%s]%s[/color]" % [level_color(int(got.level)).to_html(false), said])
	if pin.has("reply"):
		lines.append(field.call("reply", String(pin.reply)))
	_about.text = "\n".join(lines)
	_sync_acts()
	var path := String(store.get("dir")).path_join(String(pin.get("image", "")))
	var image := Image.load_from_file(path) if pin.has("image") and FileAccess.file_exists(path) else null
	_picture.texture = ImageTexture.create_from_image(image) if image != null else null
	_picture.visible = image != null


func open_lightbox() -> void:
	## The picked pin's picture, large, in the editor; Open External gives it to the system's viewer.
	if _picture.texture == null:
		return
	_lightbox_picture.texture = _picture.texture
	var room := Vector2(EditorInterface.get_base_control().size) * 0.7
	var fit := Vector2(_picture.texture.get_size())
	fit *= minf(room.x / maxf(fit.x, 1.0), room.y / maxf(fit.y, 1.0))
	_lightbox_picture.custom_minimum_size = fit
	_lightbox.popup_centered()


func _open_picture() -> void:
	var pin := picked()
	var path := String(store.get("dir")).path_join(String(pin.get("image", "")))
	if pin.has("image") and FileAccess.file_exists(path):
		OS.shell_open(path)


func _resolve_picked() -> void:
	if resolve(picked_id(), _reply.text.strip_edges()):
		_reply.text = ""


func resolve(id: int, reply := "") -> bool:
	## The pin is done: the same fields `handwave.py pins resolve` writes. The file is read first.
	store.call("poll")
	var pin: Dictionary = store.call("find", id)
	if pin.is_empty() or Pins.is_done(pin):
		return false
	pin["status"] = "done"
	if reply != "":
		pin["reply"] = reply
	pin["resolved"] = Time.get_datetime_string_from_system()
	pin["resolved_by"] = "editor"
	store.call("put", pin)
	_rebuild()
	return true


func load_open() -> String:
	## The file as it is now, and every open pin of the project: Open only goes on, This scene goes off and Show is All, so a
	## scene that is an empty shell in the editor still lists them. With nothing picked, the newest open pin is.
	store.call("load_file")
	_open_only.set_pressed_no_signal(true)
	_here_only.set_pressed_no_signal(false)
	_whose.select(0)
	_rebuild()
	var rows := shown()
	var top := _tree.get_root()
	if _tree.get_selected() == null and top != null and top.get_child_count() > 0:
		top.get_child(0).select(0)  # the newest: the list is newest first
		_tree.scroll_to_item(_tree.get_selected())
	_show()
	_status.text = "Loaded %d open pin%s (%d total)" % [rows.size(), "" if rows.size() == 1 else "s", (store.get("pins") as Array).size()]
	return _status.text


# --- the jump

func _jump_picked() -> void:
	var pin := picked()
	if not pin.is_empty():
		_status.text = jump(pin)


func jump(pin: Dictionary) -> String:
	## Opens what made the pin's target and returns one line that says what it did.
	var at := open_site(src_of(pin))
	if at != "":
		return at
	var file := scene_file(pin)
	if not file.ends_with(".tscn") or not ResourceLoader.exists(file):
		return "pin #%d names no builder line and no scene file of this project" % int(pin.get("id", 0))
	EditorInterface.open_scene_from_path(file)
	var root := EditorInterface.get_edited_scene_root()
	var node := node_of(root, hit_path(pin))
	if node == null:
		return "%s is open; the pin's node is not in it (it is built at run time)" % file
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(node)
	EditorInterface.edit_node(node)
	EditorInterface.set_main_screen_editor("3D" if node is Node3D else "2D")
	return "%s selected in %s: F frames it" % [root.get_path_to(node), file]


func open_site(src: Dictionary) -> String:
	## Opens the builder line a `src` names (builder_site) in the script editor and returns "<path>:<line>"; "" when
	## it names no script of this project, and nothing is opened. The Scene Edits tab's Focus uses it too.
	var site := builder_site(src)
	if site.is_empty():
		return ""
	EditorInterface.edit_script(load(site.path), int(site.line))  # the line is counted from 1 here
	EditorInterface.set_main_screen_editor("Script")
	return "%s:%d" % [site.path, int(site.line)]


# --- View 3D

func _view_3d_picked() -> void:
	var pin := picked()
	if not pin.is_empty():
		_status.text = await view_3d(pin)


func editor_scenes() -> Dictionary:
	## The project's own map from a place to the scene it can be looked at in the editor, for places a script
	## builds at run time: `const EDITOR_SCENES := {"<key>": "res://....tscn"}` in the project's adapter (read as
	## text: double-quoted keys and values, one pair a line or several) and "editor_scenes" in
	## res://handwave.manifest.json, which has the last word. {} with neither.
	var out := {}
	var adapter: String = Pins.Adapter._find_project_adapter_path()
	var block := RegEx.create_from_string("(?s)\\bconst\\s+EDITOR_SCENES\\b[^=\\n]*=\\s*\\{(.*?)\\}").search(FileAccess.get_file_as_string(adapter)) if adapter != "" else null
	if block != null:
		var body := RegEx.create_from_string("(?m)^\\s*#.*$").sub(block.get_string(1), "", true)
		for pair: RegExMatch in RegEx.create_from_string("\"([^\"\\n]*)\"\\s*:\\s*\"([^\"\\n]*)\"").search_all(body):
			out[pair.get_string(1)] = pair.get_string(2)
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)) if FileAccess.file_exists(MANIFEST) else null
	if manifest is Dictionary and (manifest as Dictionary).get("editor_scenes") is Dictionary:
		for key: Variant in (manifest as Dictionary).editor_scenes:
			out[String(key)] = String((manifest as Dictionary).editor_scenes[key])
	return out


func editor_scene(pin: Dictionary) -> String:
	## The .tscn a pin is looked at in: the first of "<key>#<room>", "room:<room>", "<key>" and "<host>" that the
	## project's map names (a part the pin has not is left out), else the pin's own scene file. "": neither is a
	## scene of this project.
	return _editor_scene_in(pin, editor_scenes())


static func _editor_scene_in(pin: Dictionary, map: Dictionary) -> String:
	var scene: Dictionary = pin.get("scene", {}) if pin.get("scene") is Dictionary else {}
	var key := str(scene.get("key")) if scene.get("key") != null else ""
	var room := str(scene.get("room")) if scene.get("room") != null else ""
	var host := str(scene.get("host")) if scene.get("host") != null else ""
	for name: String in ["%s#%s" % [key, room] if key != "" and room != "" else "", "room:" + room if room != "" else "", key, host]:
		var mapped := String(map.get(name, "")) if name != "" else ""
		if mapped.ends_with(".tscn") and ResourceLoader.exists(mapped):
			return mapped
	var file := scene_file(pin)
	return file if file.ends_with(".tscn") and ResourceLoader.exists(file) else ""


func view_3d(pin: Dictionary) -> String:
	## Opens the pin's scene in the 3D editor with the viewport's camera on the pin, selects the pin's node, and
	## returns one line that says what it did. A coroutine: the editor needs a frame after each step. The camera is
	## moved by the viewport's own Focus Selection, on a node with no owner that stands on the pin for those frames
	## and is freed: the scene is not changed, and is not marked unsaved.
	var id := int(pin.get("id", 0))
	var file := editor_scene(pin)
	if file == "":
		return "pin #%d names no scene file of this project: name one for its place in the adapter's EDITOR_SCENES, or click ▶ In Game" % id
	EditorInterface.open_scene_from_path(file)
	EditorInterface.set_main_screen_editor("3D")
	await get_tree().process_frame
	var root := EditorInterface.get_edited_scene_root()
	if root == null or root.scene_file_path != file:
		return "%s did not open in the editor" % file
	if not (root is Node3D or not root.find_children("*", "Node3D", true, false).is_empty()):
		return "%s is a runtime shell (no 3D nodes in editor) — click ▶ In Game" % file
	var marker := Node3D.new()
	marker.name = MARKER
	root.add_child(marker)
	marker.global_position = Pins.position_of(pin)
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(marker)
	await get_tree().process_frame
	var focused := _focus_selection()
	await get_tree().process_frame
	await get_tree().process_frame
	selection.clear()
	root.remove_child(marker)
	marker.free()
	var node := node_of(root, hit_path(pin))
	if node != null:
		selection.add_node(node)
		EditorInterface.edit_node(node)
	var where := "the 3D view is on pin #%d" % id if focused else "pin #%d is at %s (this editor's 3D view has no Focus Selection to call)" % [id, str(Pins.position_of(pin))]
	return "%s in %s%s" % [where, file, "; %s selected" % root.get_path_to(node) if node != null else "; its node is built at run time"]


func _focus_selection() -> bool:
	## The first 3D viewport's own "Focus Selection", by its menu id: what F does there, with no key event. False
	## on an editor whose view menu has no such item.
	var port := EditorInterface.get_editor_viewport_3d(0)
	var view := port.get_parent().get_parent() if port != null and port.get_parent() != null else null
	if view == null:
		return false
	for menu: MenuButton in view.find_children("*", "MenuButton", true, false):
		var items := menu.get_popup()
		if items.get_item_index(FOCUS_SELECTION) >= 0:
			items.id_pressed.emit(FOCUS_SELECTION)
			return true
	return false


# --- ▶ In Game

func _in_game_picked() -> void:
	var pin := picked()
	if not pin.is_empty():
		_status.text = view_in_game(pin)


func view_in_game(pin: Dictionary) -> String:
	## view_pin.json for the pin, then a game to read it: the one that runs is left running (it looks at the file
	## twice a second), else one is started on the pin's scene file, or on the main scene when that is the pin's or
	## the pin names none. Returns one line that says which.
	var id := int(pin.get("id", 0))
	var scene: Dictionary = pin.get("scene", {}) if pin.get("scene") is Dictionary else {}
	var place := str(scene.get("key", "")) + ("#" + str(scene.room) if scene.get("room") != null and str(scene.room) != "" else "")
	var err := Pins.write_view_pin(String(store.get("dir")), pin)
	if err != OK:
		return "%s could not be written (error %d)" % [String(store.get("dir")).path_join(Pins.VIEW_FILE), err]
	if EditorInterface.is_playing_scene():
		return "Teleporting running game to pin #%d (%s)..." % [id, place]
	var main := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main.begins_with("uid://"):
		main = ResourceUID.get_id_path(ResourceUID.text_to_id(main)) if ResourceUID.has_id(ResourceUID.text_to_id(main)) else ""
	var file := scene_file(pin)
	if file.ends_with(".tscn") and ResourceLoader.exists(file) and file != main:
		EditorInterface.play_custom_scene(file)
	elif main != "":
		EditorInterface.play_main_scene()
	else:
		return "pin #%d names no scene file of this project, and the project has no main scene to run" % id
	return "Launching game to pin #%d (%s)..." % [id, place]


func builder_site(src: Dictionary) -> Dictionary:
	## {path, line} of the script line to open for a call chain ("a.gd:12<8<b.gd:3", outermost first): the first
	## frame whose line names the node's id, as `promote` picks it, else the first frame. {} when no script is found.
	var frames: Array = []
	var file := ""
	for part: String in String(src.get("at", "")).split("<", false):
		if part.contains(":"):
			file = part.get_slice(":", 0)
			part = part.get_slice(":", 1)
		var path := script_path(file)
		if path != "" and part.is_valid_int():
			frames.append({"path": path, "line": int(part)})
	var id := String(src.get("id", ""))
	for frame: Dictionary in frames:
		var lines := FileAccess.get_file_as_string(frame.path).split("\n")
		if id != "" and int(frame.line) <= lines.size() and lines[int(frame.line) - 1].contains('"%s"' % id):
			return frame
	return frames[0] if not frames.is_empty() else {}


func script_path(file: String) -> String:
	if _scripts.is_empty():
		_scan("res://")
	return String(_scripts.get(file, ""))


func _scan(folder: String) -> void:
	## Every .gd of the project by its file name (the first one found), not into hidden folders or the addons.
	for name: String in DirAccess.get_files_at(folder):
		if name.ends_with(".gd") and not _scripts.has(name):
			_scripts[name] = folder.path_join(name)
	for name: String in DirAccess.get_directories_at(folder):
		if not name.begins_with(".") and name != "addons":
			_scan(folder.path_join(name))


static func node_of(root: Node, pin_path: String) -> Node:
	## The node of the open scene a pin's run-time path names: below the scene's root, the deepest part that is in
	## this scene (a pin on a mesh inside an instanced model selects the instance). null: none of it is here.
	if root == null:
		return null
	var parts := Array(pin_path.split("/", false))
	var at := parts.find(String(root.name))
	if at < 0:
		return null
	var rest := parts.slice(at + 1)
	while not rest.is_empty():
		var node := root.get_node_or_null(NodePath("/".join(PackedStringArray(rest))))
		if node != null:
			while node != root and node.owner != root:  # a node inside an instanced scene is not this scene's: the instance is
				node = node.get_parent()
			return node
		rest.pop_back()
	return root


# --- the 3D viewport's overlay

func draw_3d(overlay: Control) -> void:
	## A disc and a number for each listed pin of the open scene, where its hit was. Called by the plugin for each 3D
	## viewport; the pin picked in the list is ringed.
	if not _overlay.button_pressed or _scene == "":
		return
	var cam := camera_of(overlay)
	if cam == null:
		return
	var view := Vector2(cam.get_viewport().get_visible_rect().size)
	var fit := overlay.size / view if view.x > 0.0 and view.y > 0.0 else Vector2.ONE
	var font := get_theme_default_font()
	var mine := get_theme_color(&"warning_color", &"Editor")
	for pin: Dictionary in shown():
		var color := severity_color(pin) if Pins.is_agent(pin) else mine
		var pos: Variant = (pin.get("hit", {}) as Dictionary).get("position")
		if _editor_scene_in(pin, _scene_map) != _scene or not (pos is Array) or (pos as Array).size() != 3:
			continue
		var world := Pins.position_of(pin)
		if cam.is_position_behind(world):
			continue
		var at := cam.unproject_position(world) * fit
		overlay.draw_circle(at, DISC, Color(color, 0.35 if Pins.is_done(pin) else 0.9))
		overlay.draw_arc(at, DISC + (3.0 if int(pin.get("id", 0)) == picked_id() else 0.0), 0.0, TAU, 24, Color.BLACK, 1.5, true)
		overlay.draw_string(font, at + Vector2(DISC + 4.0, 4.0), ("QA #%d" if Pins.is_agent(pin) else "#%d") % int(pin.get("id", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, color)


static func camera_of(overlay: Control) -> Camera3D:
	## The camera of the 3D viewport an overlay control belongs to (the editor has four).
	for i in 4:
		var view := EditorInterface.get_editor_viewport_3d(i)
		if view != null and overlay.get_parent() != null and overlay.get_parent().is_ancestor_of(view):
			return view.get_camera_3d()
	return null

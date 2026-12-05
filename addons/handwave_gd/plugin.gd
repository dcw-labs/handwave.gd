@tool
extends EditorPlugin
## Editor integration for handwave.gd: its ProjectSettings, the release-export stripper, two Project > Tools items
## that wire the autoload, and, where a person sits at the editor, the editor bridge and the `Handwave` bottom panel
## (editor/): its Pins tab and its Scene Edits tab, which reviews and applies the patch with no command line.
## Enabling the plugin changes nothing of the project: project.godot and override.cfg change only when one of the two
## menu items is clicked. A headless run (an import, an export, a script) and an export from the command line load no
## bridge and no panel and write no file, so they leave the project and the handwave folder as they were. In an
## open editor the bridge writes editor_state.json into the handwave folder. With no autoload yet, it says in the
## Output panel which menu item gives the game its F2, and the bottom panel shows a banner with the same two choices.

const BOOT := "res://addons/handwave_gd/handwave_boot.gd"
const STRIP := "res://addons/handwave_gd/editor/export_strip.gd"
const BRIDGE := "res://addons/handwave_gd/editor/bridge.gd"  # loaded by path, and only in an open editor: see inert()
const PANEL := "res://addons/handwave_gd/editor/pins_panel.gd"
const EDITS := "res://addons/handwave_gd/editor/edits_panel.gd"
const DOCK := "Handwave"  # the bottom panel's name
const AUTOLOAD := "Handwave"
const MENU_AUTOLOAD := "handwave.gd: Enable Autoload in project.godot"
const MENU_OVERRIDE := "handwave.gd: Write override.cfg Only"
const SETTINGS := [  # [name, default, type, hint, hint_string]
	["handwave/adapter/script", "", TYPE_STRING, PROPERTY_HINT_FILE, "*.gd"],
	["handwave/output/dir", "", TYPE_STRING, PROPERTY_HINT_DIR, ""],
	["handwave/provenance/mode", "always", TYPE_STRING, PROPERTY_HINT_ENUM, "always,on_open,off"],
	["handwave/export/keep_in_debug", false, TYPE_BOOL, PROPERTY_HINT_NONE, ""],
	["handwave/input/allow_collapsed_ctrl_click", true, TYPE_BOOL, PROPERTY_HINT_NONE, ""],  # off: a game that uses Ctrl+Click keeps it while the overlay is collapsed
]

var _strip: EditorExportPlugin
var _bridge: Node
var _panel: Control  # the Pins tab
var _edits: Control  # the Scene Edits tab
var _dock: VBoxContainer  # the bottom panel: the setup banner over the two tabs
var _tabs: TabContainer  # the two tabs
var _banner: PanelContainer  # shown while the game has no Handwave autoload: F2 needs one


func _enter_tree() -> void:
	_register_settings()
	_strip = (load(STRIP) as GDScript).new()
	add_export_plugin(_strip)
	add_tool_menu_item(MENU_AUTOLOAD, _enable_autoload)
	add_tool_menu_item(MENU_OVERRIDE, _write_override)
	if not ProjectSettings.has_setting("autoload/" + AUTOLOAD) and not FileAccess.file_exists("res://override.cfg"):
		print("handwave.gd: the plugin is on, and F2 needs the %s autoload too. Project > Tools > \"%s\" (the team), or \"%s\" (this checkout)." % [AUTOLOAD, MENU_AUTOLOAD, MENU_OVERRIDE])
	if not inert():
		_open_bridge()


static func inert() -> bool:
	## No person sits at this editor: a headless run (an import shows as "--editor" alone, so the display is the
	## test), or an export from the command line. The bridge and the panel are not loaded there.
	if DisplayServer.get_name() == "headless":
		return true
	for arg: String in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg == "--import" or arg.begins_with("--export"):
			return true
	return false


func _open_bridge() -> void:
	var bridge := load(BRIDGE) as GDScript
	var panel := load(PANEL) as GDScript
	var edits := load(EDITS) as GDScript
	if bridge == null or panel == null or edits == null:
		push_warning("handwave.gd: the editor bridge could not be loaded; the export strip and the settings work without it")
		return
	var dir := String(bridge.call("resolve_dir"))
	_bridge = bridge.new()
	_bridge.set("dir", dir)
	_bridge.set("plugin", self)
	add_child(_bridge)
	_dock = VBoxContainer.new()
	_dock.name = "HandwaveDock"
	_dock.custom_minimum_size = Vector2(0, 220)
	_banner = _setup_banner()
	_dock.add_child(_banner)
	_tabs = TabContainer.new()
	_tabs.name = "HandwaveTabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dock.add_child(_tabs)
	_panel = panel.new()
	_panel.call("setup", dir, self)
	_tabs.add_child(_panel)
	_tabs.set_tab_title(0, "Pins")
	_edits = edits.new()
	_tabs.add_child(_edits)
	_tabs.set_tab_title(1, "Scene Edits")
	_edits.call("setup", dir, self, _panel)
	add_control_to_bottom_panel(_dock, DOCK)
	set_force_draw_over_forwarding_enabled()  # the pins are drawn whatever is selected


func _forward_3d_force_draw_over_viewport(overlay: Control) -> void:
	if _panel != null:
		_panel.call("draw_3d", overlay)


func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_bottom_panel(_dock)
		_dock.queue_free()  # with its banner and its two tabs
		_dock = null
		_tabs = null
		_banner = null
		_panel = null
		_edits = null
	if _bridge != null:
		_bridge.call("close")
		_bridge.queue_free()
		_bridge = null
	remove_tool_menu_item(MENU_AUTOLOAD)
	remove_tool_menu_item(MENU_OVERRIDE)
	if _strip != null:
		remove_export_plugin(_strip)
		_strip = null


static func configured() -> bool:
	## The game has its Handwave autoload: in project.godot (the team's) or in override.cfg (this checkout's).
	return ProjectSettings.has_setting("autoload/" + AUTOLOAD) or FileAccess.file_exists("res://override.cfg")


func _setup_banner() -> PanelContainer:
	## A slim amber strip over the tabs: F2 needs the autoload, and the two menu items as buttons. It hides itself
	## once either is done.
	var amber := EditorInterface.get_editor_theme().get_color(&"warning_color", &"Editor")
	var box := StyleBoxFlat.new()
	box.bg_color = Color(amber, 0.18)
	box.border_color = amber
	box.border_width_left = 3
	box.set_content_margin_all(4)
	var strip := PanelContainer.new()
	strip.name = "HandwaveSetup"
	strip.add_theme_stylebox_override(&"panel", box)
	var row := HBoxContainer.new()
	strip.add_child(row)
	var say := Label.new()
	say.text = "Setup: F2 in the running game needs the %s autoload. Add it once:" % AUTOLOAD
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	say.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(say)
	for pair: Array in [["Enable for Team (project.godot)", "The autoload in project.godot: everyone who pulls the project gets F2. A release export strips all but the boot stub", _enable_autoload],
			["Local Only (override.cfg)", "The autoload in res://override.cfg: this checkout only. Keep override.cfg out of version control", _write_override]]:
		var b := Button.new()
		b.text = pair[0]
		b.tooltip_text = pair[1]
		b.pressed.connect(pair[2])
		row.add_child(b)
	strip.visible = not configured()
	return strip


func _toast(text: String) -> void:
	## What a setup step did: in the Output panel and as the editor's toast.
	print("handwave.gd: " + text)
	if EditorInterface.has_method("get_editor_toaster"):  # by name: an older engine must still parse this
		(EditorInterface.call("get_editor_toaster") as Object).call("push_toast", "handwave.gd: " + text)
	if _banner != null:
		_banner.visible = not configured()


static func _register_settings() -> void:
	## In memory only: a setting left at its default is not written to project.godot.
	for s: Array in SETTINGS:
		if not ProjectSettings.has_setting(s[0]):
			ProjectSettings.set_setting(s[0], s[1])
		ProjectSettings.set_initial_value(s[0], s[1])
		ProjectSettings.set_as_basic(s[0], true)
		ProjectSettings.add_property_info({"name": s[0], "type": s[2], "hint": s[3], "hint_string": s[4]})


func _enable_autoload() -> void:
	## For the whole team: [autoload] Handwave in project.godot. A release export strips all but the boot stub.
	if ProjectSettings.has_setting("autoload/" + AUTOLOAD):
		_toast("the %s autoload is already in project.godot" % AUTOLOAD)
		return
	add_autoload_singleton(AUTOLOAD, BOOT)
	_toast("added [autoload] %s=\"*%s\" to project.godot. Run the game and press F2" % [AUTOLOAD, BOOT])


func _write_override() -> void:
	## For this checkout only: the same autoload in res://override.cfg (keep it out of version control).
	var path := "res://override.cfg"
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(path) and cfg.load(path) != OK:
		push_warning("handwave.gd: %s could not be read; it is left as it is" % path)
		return
	cfg.set_value("autoload", AUTOLOAD, "*" + BOOT)
	var err := cfg.save(path)
	_toast("wrote [autoload] %s to %s. Add override.cfg to .gitignore; restart the editor or run the game, then press F2" % [AUTOLOAD, path] if err == OK
			else "%s could not be written (error %d)" % [path, err])

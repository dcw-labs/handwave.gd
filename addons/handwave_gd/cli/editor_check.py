#!/usr/bin/env python3
"""handwave.gd's editor bridge gate: one small Godot 4 project in a temporary folder, wired with `handwave.py init`,
and checked with the engine.

  handwave.py editor-check [--godot "<command>"] [--keep]

  1. headless    `--import` and `--editor --quit` with the plugin on: no bridge, no panel, no editor_state.json
  2. the applier editor/apply_check.gd on a plain UndoRedo: moves, adds, deletes, wires, swaps, undo and redo
  3. live        a real editor (it needs a display: run under one, or pass --godot "xvfb-run -a godot"): a promote
                 goes through it as one undo step and is saved; undo and redo; a scene in another tab; a scene with
                 unsaved edits; a refusal; a request past its time; the pins panel's jump and resolve; an agent's
                 pin (add-pin) marked [QA], the panel's All / Mine / QA Agent, its one-click Resolve; Load Open,
                 View 3D (the scene a pin is looked at in, the 3D viewport's camera on the pin, the scene not marked
                 unsaved) and ▶ In Game (view_pin.json, a game started and gone to the pin, a running one sent on
                 without a restart); and, with the editor gone, the file path again
  4. launch      where the repository's demo/ is beside the addon, and with a display: the launch vignette in a copy
                 of it, with a real game and a real editor. The tester's game pins FloatingCrate and exports one
                 .zip; the editor imports it, the pin selects the crate in demo_main.tscn, the developer's game
                 drops it onto the ground, and Scene Edits applies that as one undo step, saved in the scene file

$HANDWAVE_CHECK_SHOTS=<folder>: the launch part keeps three pictures there (hw7-playtest-export.png,
hw7-crate-grounded.png, hw7-editor-pin-fix.png).

The live part drives the editor through a second plugin that exists only in the temporary project
(addons/hw_driver): it takes one command at a time from a file and writes back what the editor holds. Nothing of
it is in handwave.gd. --keep leaves the project where it was made.
"""
import json
import os
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import editor  # noqa: E402
import init as installer  # noqa: E402
import mirror  # noqa: E402
import patch  # noqa: E402

CLI = os.path.join(HERE, "handwave.py")
DEMO = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.realpath(HERE)))), "demo")  # the repository's demo: not there in an installed addon
LAUNCH_NOTE = "I can walk underneath this"  # demo/demo_adapter.gd: LAUNCH_NOTE
LAUNCH_AT = [-1.4, 1.0, -0.8]  # FloatingCrate in demo/demo_main.tscn
LAUNCH_KEY = "prop:crate@-1.40,1.00,-0.80"
PROJECT = '''config_version=5

[application]

config/name="editor bridge check"
run/main_scene="res://levels/main.tscn"

[rendering]

renderer/rendering_method="gl_compatibility"
'''
MAIN = '''[gd_scene format=3]

[ext_resource type="PackedScene" path="res://props/crate.tscn" id="1_crate"]

[sub_resource type="Environment" id="Environment_abc12"]
ambient_light_source = 2
ambient_light_energy = 0.5

[node name="Main" type="Node3D"]

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("Environment_abc12")

[node name="Props" type="Node3D" parent="."]
transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 2, 0, 1)

[node name="Crate" parent="Props" instance=ExtResource("1_crate")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0)

[node name="Barrel" type="MeshInstance3D" parent="Props"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 4)

[node name="Lights" type="Node3D" parent="."]

[node name="BarLamp" type="OmniLight3D" parent="Lights"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -1.82, 1.38, -2.35)
light_energy = 2.6

[node name="Cam" type="Camera3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 2, 8)
'''
OTHER = '[gd_scene format=3]\n\n[node name="Other" type="Node3D"]\n'
SHELL = '[gd_scene format=3]\n\n[node name="Shell" type="Node"]\n'  # a scene whose world a script builds at run time: no 3D node in the editor
ADAPTER = '''extends "res://addons/handwave_gd/handwave_adapter.gd"
## The gate's adapter: a custom handwave folder and the map from a place built at run time to an editor scene.

const OUT_DIR := "res://.handwave_out"
const EDITOR_SCENES := {
	"Town#inn": "res://levels/main.tscn",
	# "Dungeon": "res://levels/main.tscn",
	"room:inn": "res://levels/other.tscn",
	"Town": "res://levels/other.tscn", "Shell": "res://levels/missing.tscn",
}


func out_dir() -> String:
	return ProjectSettings.globalize_path(OUT_DIR).trim_suffix("/")
'''
MANIFEST = '{"editor_scenes": {"room:cellar": "res://levels/main.tscn"}}\n'
PROP = '[gd_scene format=3]\n\n[node name="{name}" type="Node3D"]\n\n[node name="Mesh" type="MeshInstance3D" parent="."]\n'
BUILDER = 'extends Node\n\n\nfunc build() -> void:\n\t_put("Stool", Vector3(1, 0, 2))\n\n\nfunc _put(_id: String, _at: Vector3) -> void:\n\tpass\n'
PINS = {"version": 1, "rev": 1, "pins": [
    {"id": 1, "status": "open", "note": "the stool is in the wall", "tags": ["Move"], "scene": {"key": "Main", "file": "res://levels/main.tscn"},
     "hit": {"path": "/root/Main/Stool", "position": [1.0, 0.4, 2.0], "src": {"key": "prop:Stool@1.00,0.00,2.00", "at": "build_rooms.gd:5<4", "fn": "build", "id": "Stool"}}},
    {"id": 2, "status": "open", "note": "the bar is dark", "tags": ["Light"], "scene": {"key": "Main", "file": "res://levels/main.tscn"},
     "hit": {"path": "/root/Main/Lights/BarLamp/@Bulb@7", "position": [-1.82, 1.38, -2.35], "src": {"key": "light:BarLamp@-1.82,1.38,-2.35"}}}]}
LAMP_AT = [-1.82, 1.38, -2.35]
KEG_AT = [3.0, 0.0, -6.0]
FLAT = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]  # a camera that looks down -z
PINS2 = {"version": 1, "rev": 3, "pins": [
    dict(PINS["pins"][0], camera={"position": [1.0, 1.5, 6.0], "basis": FLAT, "fov": 55.0}),
    dict(PINS["pins"][1], status="done", reply="moved the lamp"),
    {"id": 3, "status": "open", "note": "look at the lamp", "tags": ["Light"], "scene": {"key": "Main", "host": "Main", "file": "res://levels/main.tscn", "room": None},
     "camera": {"position": [-1.82, 2.6, 1.4], "basis": FLAT, "fov": 40.0},
     "hit": {"path": "/root/Main/Lights/BarLamp", "position": LAMP_AT, "src": {"key": "light:BarLamp@-1.82,1.38,-2.35"}}},
    {"id": 4, "status": "open", "note": "the floor here", "tags": [], "scene": {"key": "Shell", "host": "Shell", "file": "res://levels/shell.tscn"},
     "hit": {"path": None, "src": None, "position": [0.0, 0.0, 0.0]}},
    {"id": 5, "status": "open", "note": "the keg in the inn", "tags": ["Move"], "scene": {"key": "Town", "host": "World", "room": "inn", "file": "res://levels/shell.tscn"},
     "hit": {"path": "/root/World/Inn/Keg", "position": KEG_AT, "src": {"key": "prop:Keg@3.00,0.00,-6.00"}}}]}
PLACES = [  # a pin's scene, and the scene View 3D opens for it
    ({"key": "Town", "room": "inn", "host": "World", "file": "res://levels/shell.tscn"}, "res://levels/main.tscn"),  # <key>#<room>
    ({"key": "Town", "room": "cellar", "host": "World"}, "res://levels/main.tscn"),  # room:<room>, from the manifest
    ({"key": "Dungeon", "room": "inn"}, "res://levels/other.tscn"),  # room:<room>, from the adapter
    ({"key": "Town", "room": "attic"}, "res://levels/other.tscn"),  # <key>
    ({"key": "Nowhere", "host": "Town", "room": None}, "res://levels/other.tscn"),  # <host>
    ({"key": "Shell", "host": "Shell", "file": "res://levels/shell.tscn"}, "res://levels/shell.tscn"),  # a mapped file that is not there: the pin's own
    ({"key": "Dungeon", "file": "res://levels/gone.tscn"}, ""),  # a commented-out line maps nothing, and the pin's file is not there
]
DRIVER_CFG = '[plugin]\n\nname="hw_driver"\ndescription="the editor bridge gate\'s hands"\nauthor="handwave.gd"\nversion="1"\nscript="plugin.gd"\n'
DRIVER = '''@tool
extends EditorPlugin
## The gate's hands in the editor: one command at a time from driver_cmd.json, and what the editor holds back into
## driver_out.json. Only in the gate's temporary project.

var _done := 0
var _wait := 0.0


func _process(delta: float) -> void:
	_wait += delta
	if _wait < 0.2:
		return
	_wait = 0.0
	var path := "res://.handwave/driver_cmd.json"
	var cmd: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not (cmd is Dictionary) or int(cmd.get("n", 0)) <= _done:
		return
	_done = int(cmd.n)
	var said: Variant = await _run(String(cmd.get("do", "")), cmd.get("arg"))
	await get_tree().process_frame
	await get_tree().process_frame
	var out := _report()
	out["n"] = _done
	out["said"] = said
	var file := FileAccess.open("res://.handwave/driver_out.tmp", FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path("res://.handwave/driver_out.tmp"), ProjectSettings.globalize_path("res://.handwave/driver_out.json"))


func _key(shift: bool) -> void:
	## Ctrl+Z (with Shift: redo) as the person presses it: the editor's own undo, with its bookkeeping, not the
	## history's raw one.
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_Z
		ev.physical_keycode = KEY_Z
		ev.ctrl_pressed = true
		ev.shift_pressed = shift
		ev.pressed = down
		Input.parse_input_event(ev)


func _history() -> UndoRedo:
	var ur := get_undo_redo()
	return ur.get_history_undo_redo(ur.get_object_history_id(EditorInterface.get_edited_scene_root()))


func _run(what: String, arg: Variant) -> Variant:
	var root := EditorInterface.get_edited_scene_root()
	var panel := EditorInterface.get_base_control().find_child("HandwavePins", true, false)
	match what:
		"open":
			EditorInterface.open_scene_from_path(String(arg))
		"save":
			return EditorInterface.save_scene()
		"undo":
			_key(false)
		"redo":
			_key(true)
		"move":  # an edit the person made and did not save: a node, by x
			var node := root.get_node(String(arg[0])) as Node3D
			var ur := get_undo_redo()
			ur.create_action("driver move")
			ur.add_do_property(node, "position", node.position + Vector3(float(arg[1]), 0, 0))
			ur.add_undo_property(node, "position", node.position)
			ur.commit_action()
		"rename":
			var node := root.get_node(String(arg[0]))
			var ur := get_undo_redo()
			ur.create_action("driver rename")
			ur.add_do_property(node, "name", String(arg[1]))
			ur.add_undo_property(node, "name", node.name)
			ur.commit_action()
		"jump":
			return panel.call("jump", panel.get("store").call("find", int(arg))) if panel != null else "no panel"
		"resolve":
			return panel.call("resolve", int(arg[0]), String(arg[1])) if panel != null else false
		"filter":  # the two boxes of the panel's bar: Open only, This scene
			(panel.get("_open_only") as CheckBox).button_pressed = bool(arg[0])
			(panel.get("_here_only") as CheckBox).button_pressed = bool(arg[1])
		"whose":  # the panel's Show box: 0 All, 1 Mine, 2 QA Agent
			(panel.get("_whose") as OptionButton).select(int(arg))
			panel.call("_rebuild")
		"load_open":
			return panel.call("load_open")
		"editor_scene":
			return (arg as Array).map(func(scene: Dictionary) -> String: return panel.call("editor_scene", {"id": 0, "scene": scene}))
		"view3d":
			return await panel.call("view_3d", panel.get("store").call("find", int(arg)))
		"in_game":
			return panel.call("view_in_game", panel.get("store").call("find", int(arg)))
		"import_playtest":  # the Pins tab's Import playtest…: the button, the dialog it opens, and the importer on a .zip
			var press: Array = panel.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).text == "Import playtest…")
			var dialog := _edits_tab().get("_dialog") as Window
			if not press.is_empty():
				(press[0] as Button).pressed.emit()
			await get_tree().process_frame
			var popped := dialog.visible
			dialog.hide()
			return {"button": press.size() == 1 and (press[0] as Button).visible and panel.is_ancestor_of(press[0]), "dialog": popped, "said": panel.call("import_playtest", String(arg))}
		"pins_ux":  # the Pins tab's title, its buttons with a pin picked and with none, the two tabs' Import playtest…, and Scene Edits' This scene as it starts
			var tabs := EditorInterface.get_base_control().find_child("HandwaveTabs", true, false) as TabContainer
			var edits := EditorInterface.get_base_control().find_child("HandwaveEdits", true, false) as Control
			var acts: Array = panel.get("_acts")
			var on := acts.all(func(b: Button) -> bool: return not b.disabled)
			(panel.get("_tree") as Tree).deselect_all()
			panel.call("_sync_acts")
			return {"title": tabs.get_tab_title(panel.get_index()), "on": on, "off": acts.all(func(b: Button) -> bool: return b.disabled), "here": (edits.get("_here_only") as CheckBox).button_pressed,
					"imports": tabs.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return (b as Button).text == "Import playtest…").size()}
		"edits_ux":  # the row picked on Scene Edits: whether Apply is off, and whether Discard asks first (the dialog is closed again, unanswered)
			var edits := EditorInterface.get_base_control().find_child("HandwaveEdits", true, false) as Control
			var apply_off := (edits.get("_apply_one") as Button).disabled
			edits.call("_discard_picked")
			var confirm := edits.get("_confirm") as ConfirmationDialog
			var asked := confirm.visible
			confirm.hide()
			return {"apply_off": apply_off, "asked": asked}
		"stop":
			EditorInterface.stop_playing_scene()
		"shot":  # the editor's window as a .png, with the Handwave panel up on its Pins tab
			var dock := EditorInterface.get_base_control().find_child("HandwaveDock", true, false) as Control
			var tabs := EditorInterface.get_base_control().find_child("HandwaveTabs", true, false) as TabContainer
			if dock != null and tabs != null and panel != null:
				make_bottom_panel_item_visible(dock)
				tabs.current_tab = panel.get_index()
			await get_tree().create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			return get_tree().root.get_texture().get_image().save_png(String(arg))
		"edits":  # the Scene Edits tab with every scene listed: each scene's line, and its rows' states
			return _edits_list(_edits_tab())
		"edits_about":  # the side panel for one row ([scene, part, key]) or one scene's line ([scene])
			var edits := _edits_tab()
			var tree := edits.get("_tree") as Tree
			var want := "scene\t%s" % arg[0] if (arg as Array).size() == 1 else "\t".join(PackedStringArray(arg))
			for head: TreeItem in tree.get_root().get_children():
				for item: TreeItem in [head] + head.get_children():
					if String(item.get_metadata(0)) == want:
						item.select(0)
			await get_tree().process_frame
			return (edits.get("_about") as RichTextLabel).get_parsed_text()
		"edits_focus":  # Focus on one row: [scene, part, key]
			var edits := _edits_tab()
			var rows: Array = (edits.call("shown") as Array).filter(func(row: Dictionary) -> bool: return row.id == "\t".join(PackedStringArray(arg)))
			return await edits.call("focus", rows[0]) if not rows.is_empty() else "no such row"
		"edits_apply":  # Apply on a scene's line: [scene]
			var edits := _edits_tab()
			for head: TreeItem in (edits.get("_tree") as Tree).get_root().get_children():
				if String(head.get_metadata(0)) == "scene\t%s" % arg[0]:
					head.select(0)
			await edits.call("_apply_picked")
			return (edits.get("_status") as Label).text
	return null


func _edits_tab() -> Control:
	## The Scene Edits tab, with the file read now and every scene listed.
	var edits := EditorInterface.get_base_control().find_child("HandwaveEdits", true, false) as Control
	(edits.get("_here_only") as CheckBox).set_pressed_no_signal(false)
	edits.call("refresh")
	return edits


func _edits_list(edits: Control) -> Dictionary:
	var out := {}
	var dim := edits.get_theme_color(&"font_disabled_color", &"Editor")
	for head: TreeItem in (edits.get("_tree") as Tree).get_root().get_children():
		out[head.get_text(0)] = {"file": head.get_text(1), "state": head.get_text(2),
				"rows": head.get_children().map(func(item: TreeItem) -> Array: return [item.get_text(2), item.get_custom_color(0) == dim])}
	return out


func _report() -> Dictionary:
	var root := EditorInterface.get_edited_scene_root()
	var out := {"active": root.scene_file_path if root != null else "", "unsaved": Array(EditorInterface.get_unsaved_scenes()), "nodes": {},
			"panel": EditorInterface.get_base_control().find_child("HandwavePins", true, false) != null, "selected": [], "script": "", "line": -1,
			"banner": (func(b: Node) -> Variant: return null if b == null else (b as Control).visible).call(EditorInterface.get_base_control().find_child("HandwaveSetup", true, false)),
			"undo": _history().get_current_action_name() if root != null else ""}
	if root != null:
		for path: String in ["Props/Crate", "Props/Barrel", "Lights/BarLamp", "Lights/Light_a1", "Lights/Lamp2", "Props/FloatingCrate"]:
			var node := root.get_node_or_null(path) as Node3D
			if node != null:
				var at := node.global_position
				out.nodes[path] = {"at": [snappedf(at.x, 0.001), snappedf(at.y, 0.001), snappedf(at.z, 0.001)], "owned": node.owner == root,
						"energy": node.get("light_energy"), "meta": node.get_meta(&"handwave_behavior") if node.has_meta(&"handwave_behavior") else null}
		var env := root.get_node_or_null("WorldEnvironment") as WorldEnvironment
		out["ambient"] = env.environment.ambient_light_energy if env != null and env.environment != null else null
		for node: Node in EditorInterface.get_selection().get_selected_nodes():
			out.selected.append(String(root.get_path_to(node)))
	var panel := EditorInterface.get_base_control().find_child("HandwavePins", true, false)
	if panel != null:
		out["pins"] = {"dir": String(panel.get("store").get("dir")), "shown": (panel.call("shown") as Array).map(func(pin: Dictionary) -> int: return int(pin.id)), "picked": panel.call("picked_id"),
				"status": (panel.get("_status") as Label).text, "about": (panel.get("_about") as RichTextLabel).get_parsed_text(),
				"open_only": (panel.get("_open_only") as CheckBox).button_pressed, "here_only": (panel.get("_here_only") as CheckBox).button_pressed,
				"whose": (panel.get("_whose") as OptionButton).selected,
				"rows": (panel.get("_tree") as Tree).get_root().get_children().map(func(item: TreeItem) -> Array: return [item.get_text(0), item.get_text(2)])}
	var cam := EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	var fwd := -cam.global_basis.z
	out["cam"] = {"pos": [cam.global_position.x, cam.global_position.y, cam.global_position.z], "fwd": [fwd.x, fwd.y, fwd.z]}
	out["marker"] = root != null and root.find_child("HandwavePinFocus", true, false) != null
	out["playing"] = EditorInterface.is_playing_scene()
	out["playing_scene"] = EditorInterface.get_playing_scene()
	var open := EditorInterface.get_script_editor().get_current_editor()
	var script := EditorInterface.get_script_editor().get_current_script()
	if open != null and script != null and open.get_base_editor() is CodeEdit:
		out["script"] = script.resource_path
		out["line"] = (open.get_base_editor() as CodeEdit).get_caret_line() + 1
	return out
'''


def make_project(root):
    for rel, text in (("project.godot", PROJECT), ("levels/main.tscn", MAIN), ("levels/other.tscn", OTHER), ("levels/shell.tscn", SHELL), ("handwave_adapter.gd", ADAPTER),
                      ("handwave.manifest.json", MANIFEST), ("props/crate.tscn", PROP.format(name="Crate")),
                      ("props/chest.tscn", PROP.format(name="Chest")), ("tools/build_rooms.gd", BUILDER), ("addons/hw_driver/plugin.cfg", DRIVER_CFG),
                      ("addons/hw_driver/plugin.gd", DRIVER), (".handwave_out/.gdignore", "")):
        os.makedirs(os.path.dirname(os.path.join(root, rel)), exist_ok=True)
        with open(os.path.join(root, rel), "w", encoding="utf-8") as f:
            f.write(text)
    installer.install(root, "copy", "project", "", lambda _line: None)
    installer.ini_set(os.path.join(root, "project.godot"), "editor_plugins", "enabled",
                      f'PackedStringArray("{installer.PLUGIN}", "res://addons/hw_driver/plugin.cfg")')


def cli(folder, root, *argv):
    """handwave.py as a program: (exit code, what it printed)."""
    env = {k: v for k, v in os.environ.items() if k not in ("HANDWAVE_OUT", "STAGEHAND_OUT")}
    got = subprocess.run([sys.executable, CLI, "--dir", folder] + list(argv), capture_output=True, text=True, timeout=90, cwd=root, env=env)
    return got.returncode, got.stdout + got.stderr


class Driver:
    """One command to the editor's driver plugin, and its report back."""

    def __init__(self, folder):
        self.folder, self.n = folder, 0

    def __call__(self, do="report", arg=None, timeout=30.0):
        self.n += 1
        tmp = os.path.join(self.folder, "driver_cmd.tmp")
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"n": self.n, "do": do, "arg": arg}, f)
        os.replace(tmp, os.path.join(self.folder, "driver_cmd.json"))
        deadline = time.time() + timeout
        while time.time() < deadline:
            try:
                with open(os.path.join(self.folder, "driver_out.json"), encoding="utf-8") as f:
                    got = json.load(f)
                if got.get("n") == self.n:
                    return got
            except (OSError, json.JSONDecodeError):
                pass
            time.sleep(0.1)
        return {"error": f"the editor's driver gave no answer to {do!r}"}


def near(got, want):
    return isinstance(got, list) and len(got) == 3 and all(abs(float(a) - b) < 0.002 for a, b in zip(got, want))


def at(report, path):
    return ((report.get("nodes") or {}).get(path) or {}).get("at")


def off_view(report, point):
    """How far a point is from the line the editor's 3D camera looks along, in metres; a point behind it is far."""
    cam = report.get("cam") or {}
    pos, fwd = cam.get("pos"), cam.get("fwd")
    if not (isinstance(pos, list) and isinstance(fwd, list)):
        return 1e9
    to = [p - c for p, c in zip(point, pos)]
    along = sum(a * b for a, b in zip(to, fwd))
    return 1e9 if along <= 0.0 else sum((a - along * b) ** 2 for a, b in zip(to, fwd)) ** 0.5


def wait_for(done, seconds):
    deadline = time.time() + seconds
    while time.time() < deadline:
        got = done()
        if got:
            return got
        time.sleep(0.2)
    return done()


def headless_checks(godot, root, folder, check, out):
    base = shlex.split(godot) + ["--headless", "--audio-driver", "Dummy", "--path", root]
    before = sorted(os.listdir(folder))
    try:
        imp = subprocess.run(base + ["--import"], capture_output=True, text=True, timeout=180)
        quit_ = subprocess.run(base + ["--editor", "--quit"], capture_output=True, text=True, timeout=180)
        app = subprocess.run(base + ["-s", "res://addons/handwave_gd/editor/apply_check.gd"], capture_output=True, text=True, timeout=180)
    except (OSError, subprocess.TimeoutExpired) as e:
        check(f"headless: Godot ran ({e})", False)
        return
    said = imp.stdout + imp.stderr + quit_.stdout + quit_.stderr
    check("headless: `--import` and `--editor --quit` with the plugin on load no bridge and no panel: no editor_state.json, nothing new in the handwave folder, "
          "and no script error", imp.returncode == 0 and sorted(os.listdir(folder)) == before and not os.path.exists(editor.state_path(folder))
          and "SCRIPT ERROR" not in said and "editor bridge could not be loaded" not in said)
    line = next((l for l in app.stdout.splitlines() if l.startswith("HANDWAVE_EDITOR_APPLY ")), "")
    out(f"NOTE {line or 'the applier check printed no result'}")
    for failed in [l for l in app.stdout.splitlines() if l.startswith("FAIL: ")]:
        out(f"NOTE   {failed}")
    check("applier: editor/apply_check.gd passes on a plain UndoRedo (moves, adds, deletes, wires, swaps, undo and redo, refusals)" + (f"  [{line}]" if line else ""),
          app.returncode == 0 and line.startswith("HANDWAVE_EDITOR_APPLY PASS "))


def live_checks(godot, root, folder, check, out):
    log_path = os.path.join(root, "editor.log")
    main = os.path.join(root, "levels", "main.tscn")
    with open(log_path, "w", encoding="utf-8") as log:
        proc = subprocess.Popen(shlex.split(godot) + ["--audio-driver", "Dummy", "--editor", "--path", root, "res://levels/main.tscn"], stdout=log, stderr=subprocess.STDOUT,
                                start_new_session=True)  # its own process group: a wrapper (xvfb-run), its display and the editor end together
    try:
        deadline = time.time() + 120
        ctx = None
        while time.time() < deadline and proc.poll() is None:
            ctx = editor.context(folder)
            if ctx and ctx["live"] and ctx.get("active") == "res://levels/main.tscn":
                break
            time.sleep(0.25)
        check("live: an open editor writes editor_state.json: its pid, the open scenes, the active one", bool(ctx) and ctx["live"] and isinstance(ctx.get("pid"), int)
              and ctx.get("active") == "res://levels/main.tscn" and ctx.get("scenes") == [{"path": "res://levels/main.tscn", "unsaved": False}])
        if not (ctx and ctx["live"]):
            out("NOTE the editor did not come up: the rest of the live part is skipped. Its log: " + log_path)
            return
        drive = Driver(os.path.join(root, ".handwave"))
        first = drive()
        check("live: the pins panel is in the editor and resolves the adapter's custom handwave folder",
              first.get("panel") is True and (first.get("pins") or {}).get("dir") == folder and near(at(first, "Props/Crate"), [2.0, 0.0, 0.0]))
        check("live: the panel's setup banner (F2 needs the autoload, two one-click fixes) is there and hidden: this project has its autoload in project.godot",
              first.get("banner") is False)
        code, said = cli(folder, root, "state")
        code2, said2 = cli(folder, root, "validate")
        check("state: the EDITOR line says the editor is live, which scene is active and what is open; the file fits its schema",
              f"EDITOR live pid {ctx['pid']}: active res://levels/main.tscn; open main.tscn" in said and code2 == 0 and "editor_state.json  (editor_state.schema.json)" in said2)

        # --- a promote goes through the editor: one undo step, saved because the scene was clean
        crate, lamp, barrel = "prop:crate@2.00,0.00,0.00", "light:BarLamp@-1.82,1.38,-2.35", "mesh:Barrel@6.00,0.00,1.00"
        patch.apply_ops(folder, "Main", "check", {"set": {crate: {"pos": [3.0, 0.0, 0.5]}, lamp: {"energy": 3.1, "behaviors": {"role": "door", "id": "cellar"}},
                                                    barrel: {"delete": True}},
                                               "add": [{"cat": "light", "pos": [4.2, 1.9, -2.7], "energy": 1.5, "range": 5.0, "color": "#ffb85c"}],
                                               "env": {"ambient_energy": 0.3}})
        code, dry = cli(folder, root, "promote", "Main")
        check("promote: a dry run says the edit will go to the open editor, and writes nothing", code == 0 and "--apply sends this edit there, as one undo step" in dry
              and open(main, encoding="utf-8").read() == MAIN and not os.path.exists(editor.queue_path(folder)))
        code, said = cli(folder, root, "promote", "Main", "--apply")
        got = drive()
        text = open(main, encoding="utf-8").read()
        check("promote --apply: a scene the editor holds is applied there, not written under it: LIVE, one undo step", code == 0
              and "LIVE  levels/main.tscn: Applied live in open Godot Editor (Ctrl+Z undoable)" in said and got.get("undo") == "handwave.gd: promote Main")
        check("promote --apply: the moved node, the light's energy and behaviour, the new light (owned by the scene), the deleted node and the ambient energy are all in the editor",
              near(at(got, "Props/Crate"), [3.0, 0.0, 0.5]) and abs(float(got["nodes"]["Lights/BarLamp"]["energy"]) - 3.1) < 1e-4
              and (got["nodes"]["Lights/BarLamp"]["meta"] or {}).get("role") == "door" and near(at(got, "Lights/Light_a1"), [4.2, 1.9, -2.7])
              and got["nodes"]["Lights/Light_a1"]["owned"] is True and "Props/Barrel" not in got["nodes"] and abs(float(got.get("ambient") or 0.0) - 0.3) < 1e-4)
        check("promote --apply: the scene had no unsaved edits, so the editor saved it: the file holds the promotion and the scene is not marked unsaved",
              "WROTE levels/main.tscn   (saved by the editor" in said and got.get("unsaved") == [] and 'name="Light_a1"' in text and "metadata/handwave_behavior" in text
              and 'name="Barrel"' not in text)
        code, said2 = cli(folder, root, "validate")
        check("validate: editor_queue.json and the state with its ack fit their schemas", code == 0 and "editor_queue.json  (editor_queue.schema.json)" in said2)
        back = drive("undo")
        check("undo: one Ctrl+Z in the scene takes the whole promotion back: the place, the values, the added light, the deleted node",
              near(at(back, "Props/Crate"), [2.0, 0.0, 0.0]) and abs(float(back["nodes"]["Lights/BarLamp"]["energy"]) - 2.6) < 1e-4
              and back["nodes"]["Lights/BarLamp"]["meta"] is None and "Lights/Light_a1" not in back["nodes"] and "Props/Barrel" in back["nodes"]
              and back["nodes"]["Props/Barrel"]["owned"] is True and abs(float(back.get("ambient") or 0.0) - 0.5) < 1e-4 and back.get("unsaved") == ["res://levels/main.tscn"])
        again = drive("redo")
        check("redo: and forward again", near(at(again, "Props/Crate"), [3.0, 0.0, 0.5]) and "Lights/Light_a1" in again["nodes"] and "Props/Barrel" not in again["nodes"])
        drive("save")
        cli(folder, root, "clear", "Main")

        # --- the scene is in another tab
        other = drive("open", "res://levels/other.tscn")
        patch.apply_ops(folder, "Main", "check", {"set": {lamp: {"energy": 4.0}}})
        code, said = cli(folder, root, "promote", "Main", "--apply", "--clear")
        got = drive()
        check("another tab: the editor makes the scene's own tab the active one, then applies there: its undo history, its unsaved mark, and it is saved",
              other.get("active") == "res://levels/other.tscn" and code == 0 and "LIVE  levels/main.tscn" in said and got.get("active") == "res://levels/main.tscn"
              and abs(float(got["nodes"]["Lights/BarLamp"]["energy"]) - 4.0) < 1e-4 and got.get("undo") == "handwave.gd: promote Main" and got.get("unsaved") == []
              and "light_energy = 4.0" in open(main, encoding="utf-8").read() and "Main" not in patch.load_patch(folder)["scenes"])

        # --- the scene has unsaved edits of the person's
        moved = drive("move", ["Props", 8.0])
        on_disk = open(main, encoding="utf-8").read()
        patch.apply_ops(folder, "Main", "check", {"set": {"prop:crate@3.00,0.00,0.50": {"pos": [5.0, 0.0, 5.0]}}})
        code, said = cli(folder, root, "promote", "Main", "--apply", "--clear")
        got = drive()
        check("unsaved: the promotion is applied beside the person's unsaved edit and the scene is left unsaved: the file on disk is as it was",
              near(at(moved, "Props/Crate"), [11.0, 0.0, 0.5]) and code == 0 and "LIVE  levels/main.tscn" in said and "levels/main.tscn is NOT saved" in said
              and got.get("unsaved") == ["res://levels/main.tscn"] and open(main, encoding="utf-8").read() == on_disk)
        check("unsaved: the node stands on the world place the patch names, through the parent as the editor has it now (not as the file has it)",
              near(at(got, "Props/Crate"), [5.0, 0.0, 5.0]))
        check("unsaved: --clear is refused while the file does not hold the promotion, and the next step is to save in the editor",
              "NOT CLEARED: levels/main.tscn is not saved in the editor yet" in said and "THEN save the scene in the editor (Ctrl+S)" in said
              and "Main" in patch.load_patch(folder)["scenes"])
        ctx = editor.context(folder)
        check("state: the scene is listed as unsaved", {"path": "res://levels/main.tscn", "unsaved": True} in (ctx.get("scenes") or []))
        drive("save")
        cli(folder, root, "clear", "Main")

        # --- a refusal: the node was renamed in the editor and not saved, so the file's path is not there
        drive("rename", ["Lights/BarLamp", "Lamp2"])
        on_disk = open(main, encoding="utf-8").read()
        patch.apply_ops(folder, "Main", "check", {"set": {lamp: {"energy": 9.0}}})
        code, said = cli(folder, root, "promote", "Main", "--apply")
        got = drive()
        check("refuse: an operation on a node the editor has renamed since the file was saved is refused: promote stops with a non-zero exit and names the node, "
              "and nothing changed in the editor or on disk", code != 0 and "STOP  levels/main.tscn is open in the Godot editor, and the editor refused the edit" in said
              and "no node Lights/BarLamp in the open scene" in said and "Nothing was written" in said and "LIVE" not in said
              and abs(float(got["nodes"]["Lights/Lamp2"]["energy"]) - 4.0) < 1e-4 and open(main, encoding="utf-8").read() == on_disk)
        drive("undo")
        cli(folder, root, "revert-scene", "Main")
        late = editor.request(folder, "res://levels/main.tscn", [{"op": "set", "node": "Lights/BarLamp", "prop": "light_energy", "value": "7.0"}], "check", "late", wait=0.0)
        got = drive()
        check("expired: a request whose time is up is never applied and never answered", late.get("status") == "timeout"
              and abs(float(got["nodes"]["Lights/BarLamp"]["energy"]) - 4.0) < 1e-4)

        # --- the pins panel
        patch.write(os.path.join(folder, patch.PINS_FILE), PINS)
        time.sleep(1.5)
        got = drive("jump", 1)
        check("pins: a pin with a builder line opens that script at the line that names the node (the chain's first frame that does)",
              got.get("script") == "res://tools/build_rooms.gd" and got.get("line") == 5 and str(got.get("said")) == "res://tools/build_rooms.gd:5")
        got = drive("jump", 2)
        check("pins: a pin with no builder line selects its node in its scene: the nearest node of the scene on the pin's run-time path",
              got.get("selected") == ["Lights/BarLamp"] and got.get("active") == "res://levels/main.tscn")
        got = drive("resolve", [2, "moved the lamp"])
        pins = {p["id"]: p for p in patch.load_pins(folder)["pins"]}
        check("pins: Resolve in the panel is `pins resolve`: status done, the reply, resolved_by editor, and the rev goes up",
              got.get("said") is True and pins[2]["status"] == "done" and pins[2].get("reply") == "moved the lamp" and pins[2].get("resolved_by") == "editor"
              and pins[1]["status"] == "open" and patch.load_pins(folder).get("rev") == 2)
        picked = {"path": "Lights/BarLamp", "class": "OmniLight3D"}
        deadline = time.time() + 5.0  # the state is written at the bridge's next tick
        while time.time() < deadline and picked not in (editor.context(folder).get("selection") or []):
            time.sleep(0.1)
        check("state: the selection is in the editor's state, as paths below the scene's root with their classes",
              picked in (editor.context(folder).get("selection") or []))
        panel_checks(drive, root, folder, main, log_path, check, out)
        edits_checks(drive, folder, check)
        hw6_checks(drive, folder, check)
    finally:
        for sig in (signal.SIGTERM, signal.SIGKILL):
            try:
                os.killpg(proc.pid, sig)
                proc.wait(timeout=20)
                break
            except (OSError, subprocess.TimeoutExpired):
                pass
        time.sleep(0.5)
    log = open(log_path, encoding="utf-8", errors="replace").read()
    check("live: the editor logged no script error, and no error from a script of the addon", "SCRIPT ERROR" not in log and "editor bridge could not be loaded" not in log
          and "res://addons/handwave_gd/" not in log)

    # --- with the editor gone, the file path again
    ctx = editor.context(folder)
    patch.apply_ops(folder, "Main", "check", {"set": {lamp: {"energy": 5.5}}})
    code, said = cli(folder, root, "promote", "Main", "--apply")
    check("closed: once the editor is gone its state says so, and promote --apply writes the .tscn on disk as before", ctx is not None and ctx["live"] is False
          and code == 0 and "WROTE levels/main.tscn" in said and "LIVE" not in said and "light_energy = 5.5" in open(main, encoding="utf-8").read())


def panel_checks(drive, root, folder, main, log_path, check, out):
    """v0.6.2: Load Open, View 3D and ▶ In Game, in the live editor."""
    def log():
        return open(log_path, encoding="utf-8", errors="replace").read()

    def game():
        """The running game's live state, when it is live and its StageCam is on."""
        got = mirror.load_state(folder)
        doc = got["state"] or {}
        return doc if got["live"] and (doc.get("mode") or {}).get("stage") else None

    # --- Load Open & This scene
    drive("open", "res://levels/main.tscn")
    drive("save")
    patch.write(os.path.join(folder, patch.PINS_FILE), PINS2)
    drive("filter", [True, True])
    on_main = wait_for(lambda: (lambda r: r if (r.get("pins") or {}).get("shown") == [1, 3, 5] else None)(drive()), 3.0)
    check("this scene: a pin whose scene.file is a runtime shell still shows under the scene EDITOR_SCENES maps it to",
          on_main is not None and (on_main.get("pins") or {}).get("shown") == [1, 3, 5])
    drive("open", "res://levels/other.tscn")  # a scene no pin is in, whichever of the two pin files the panel has read by now
    narrow = drive("filter", [True, True])
    got = drive("load_open")
    pins = got.get("pins") or {}
    check("load open: with This scene on, a scene no pin was made in lists none; Load Open reads the file now, lists every open pin of the project (Open only on, This scene off), "
          "picks the newest and shows it, and says how many",
          (narrow.get("pins") or {}).get("shown") == [] and got.get("said") == "Loaded 4 open pins (5 total)" and pins.get("status") == "Loaded 4 open pins (5 total)"
          and pins.get("shown") == [1, 3, 4, 5] and pins.get("picked") == 5 and str(pins.get("about", "")).startswith("#5  open") and "the keg in the inn" in pins.get("about", "")
          and pins.get("open_only") is True and pins.get("here_only") is False)
    ux = drive("pins_ux").get("said") or {}
    check("panel ux: the Pins list is newest first and the tab's title counts the open pins; Jump, View 3D, ▶ In Game and Resolve are on with a pin picked and off with none; "
          "both tabs say Import playtest…; Scene Edits starts with This scene off, as Pins does",
          [row[0] for row in (pins.get("rows") or [])] == ["#5", "#4", "#3", "#1"] and ux.get("title") == "Pins (4)" and ux.get("on") is True and ux.get("off") is True
          and ux.get("imports") == 2 and ux.get("here") is False)

    # --- View 3D
    got = drive("editor_scene", [scene for scene, _file in PLACES])
    check("view 3d: the scene a pin is looked at in is the first the project's map names for <key>#<room>, room:<room>, <key>, <host> (the adapter's EDITOR_SCENES read as "
          "text, the manifest's editor_scenes over it), else the pin's own scene file, else none", got.get("said") == [file for _scene, file in PLACES])
    on_disk = open(main, encoding="utf-8").read()
    before = drive()
    got = drive("view3d", 3)
    time.sleep(0.8)  # the viewport's camera glides to its place
    after = drive()
    check("view 3d: a pin's scene is opened in the 3D editor and the viewport's camera is put on the pin: the line it looks along goes through the pin's hit, and did not before",
          got.get("active") == "res://levels/main.tscn" and str(got.get("said", "")).startswith("the 3D view is on pin #3 in res://levels/main.tscn")
          and off_view(after, LAMP_AT) < 0.05 and off_view(before, LAMP_AT) > 0.5)
    check("view 3d: the pin's node is selected, the node that stood on the pin is gone, and the scene is not marked unsaved and not written",
          after.get("selected") == ["Lights/BarLamp"] and str(got.get("said", "")).endswith("; Lights/BarLamp selected") and after.get("marker") is False
          and before.get("unsaved") == [] and after.get("unsaved") == [] and open(main, encoding="utf-8").read() == on_disk)
    got = drive("view3d", 4)
    check("view 3d: a scene with no 3D node in the editor (its world is built at run time) and no entry in the map is opened, said to be a runtime shell, and nothing is changed",
          got.get("said") == "res://levels/shell.tscn is a runtime shell (no 3D nodes in editor) — click ▶ In Game" and got.get("active") == "res://levels/shell.tscn"
          and got.get("unsaved") == [] and got.get("marker") is False)
    got = drive("view3d", 5)
    time.sleep(0.8)
    after = drive()
    check("view 3d: a pin of a place the map names is looked at in the mapped scene: the camera is on the pin, and a node that is built at run time is said to be so",
          after.get("active") == "res://levels/main.tscn" and off_view(after, KEG_AT) < 0.05 and str(got.get("said", "")).endswith("; its node is built at run time")
          and after.get("selected") == [] and after.get("unsaved") == [] and after.get("marker") is False)

    # --- ▶ In Game: no game runs, so one is started and goes to the pin
    view_file = mirror.view_pin_path(folder)
    now = time.time()
    got = drive("in_game", 3)
    doc = patch.read(view_file, {})
    code, said = cli(folder, root, "validate")
    check("in game: view_pin.json is written whole for the pin (rev 1, its id, the pin as the file holds it, 30 s to go) and fits its schema; with no game running, "
          "the main scene is started", got.get("said") == "Launching game to pin #3 (Main)..." and doc.get("rev") == 1 and doc.get("id") == 3
          and doc.get("pin") == PINS2["pins"][2] and 29.0 < float(doc.get("expires", 0)) - now < 32.0 and code == 0 and "view_pin.json  (view_pin.schema.json)" in said)
    state = wait_for(game, 60.0)
    line = "HANDWAVE_VIEW_PIN id=pin-3 ok=true key=light:BarLamp@-1.82,1.38,-2.35 locked=true camera=true"
    wait_for(lambda: line in log(), 5.0)
    cam = (state or {}).get("camera") or {}
    check("in game: the game the editor started reads view_pin.json and goes to the pin: its overlay opens, the StageCam holds the game on the pin's camera, "
          "and the pin's target is locked", state is not None and near(cam.get("pos"), [-1.82, 2.6, 1.4]) and abs(float(cam.get("fov", 0)) - 40.0) < 0.01 and cam.get("stage") is True
          and ((state or {}).get("locked") or {}).get("key") == "light:BarLamp@-1.82,1.38,-2.35" and line in log() and drive().get("playing") is True)
    if state is None:
        out("NOTE the game did not report a StageCam: its log is in " + log_path)

    # --- ▶ In Game again: the game that runs is sent on, and is not started again
    pid = (state or {}).get("pid")
    got = drive("in_game", 1)
    moved = wait_for(lambda: (lambda s: s if s and near((s.get("camera") or {}).get("pos"), [1.0, 1.5, 6.0]) else None)(game()), 20.0)
    check("in game: with a game running, it is not started again: the same process goes to the next pin (rev 2), on its camera; a target that is not in the scene locks nothing",
          got.get("said") == "Teleporting running game to pin #1 (Main)..." and patch.read(view_file, {}).get("rev") == 2 and moved is not None and moved.get("pid") == pid
          and abs(float((moved.get("camera") or {}).get("fov", 0)) - 55.0) < 0.01 and "HANDWAVE_VIEW_PIN id=pin-1 ok=true key=prop:Stool@1.00,0.00,2.00 locked=false camera=true" in log())
    drive("stop")
    wait_for(lambda: drive().get("playing") is False, 20.0)

    # --- a pin whose scene file is not the main scene: that scene is the one started
    got = drive("in_game", 5)
    started = wait_for(lambda: (lambda r: r if r.get("playing") else None)(drive()), 20.0) or {}
    wait_for(lambda: "HANDWAVE_VIEW_PIN id=pin-5 ok=true" in log(), 30.0)
    check("in game: a pin whose scene file is not the project's main scene starts that scene; a scene with no 3D camera is gone to with no pose",
          got.get("said") == "Launching game to pin #5 (Town#inn)..." and started.get("playing_scene") == "res://levels/shell.tscn"
          and "HANDWAVE_VIEW_PIN id=pin-5 ok=true key=prop:Keg@3.00,0.00,-6.00 locked=false camera=false" in log())
    drive("stop")
    wait_for(lambda: drive().get("playing") is False, 20.0)

    # --- an agent's own pin (add-pin), in the panel
    before = {p["id"]: p for p in patch.load_pins(folder)["pins"]}
    code, said = cli(folder, root, "--by", "qa-agent", "add-pin", "--scene", "Main", "--note", "the lamp flickers at the door", "--pos", "1,1,1", "--severity", "blocker", "--tags", "Light")
    qa = max(before) + 1
    drive("whose", 2)
    got = wait_for(lambda: (lambda r: r if (r.get("pins") or {}).get("shown") == [qa] else None)(drive()), 5.0) or {}
    mine = (drive("whose", 1).get("pins") or {}).get("shown")
    drive("whose", 2)
    check("agent pins: a pin an agent adds while the editor is open is listed within a poll, marked [QA] with its severity before its tags; QA Agent lists it alone, "
          "Mine lists the person's open pins and not it; the pins that were there are as they were",
          code == 0 and f"PIN #{qa} Main" in said and (got.get("pins") or {}).get("rows") == [[f"[QA] #{qa}", "blocker  qa-agent Light"]]
          and mine == [i for i, p in before.items() if p.get("status", "open") == "open"]
          and all(p == before[p["id"]] for p in patch.load_pins(folder)["pins"] if p["id"] != qa))
    got = drive("resolve", [qa, "the lamp's flicker is off"])
    left = wait_for(lambda: (lambda r: r if (r.get("pins") or {}).get("shown") == [] else None)(drive()), 5.0)
    done = patch.find_pin(folder, qa) or {}
    opened = drive("load_open").get("pins") or {}
    check("agent pins: Resolve takes an agent's pin off the list in one click (done, by the editor, with the reply), every other pin is as it was, and Load Open lists All again",
          got.get("said") is True and left is not None and done.get("status") == "done" and done.get("resolved_by") == "editor" and done.get("reply") == "the lamp's flicker is off"
          and done.get("source") == "agent" and all(p == before[p["id"]] for p in patch.load_pins(folder)["pins"] if p["id"] != qa)
          and opened.get("whose") == 0 and opened.get("shown") == mine)


def hw6_checks(drive, folder, check):
    """HW-6: Import playtest… on the Pins tab, and the game's own key of editor_state.json kept by the editor."""
    bundle = os.path.join(os.path.dirname(folder), "playtest.zip")  # as the game's Export playtest… writes it: the files at the .zip's top
    moment = {"id": 901, "status": "open", "source": "overlay", "kind": "moment", "note": "the crate flickered", "tags": [], "time": "2026-11-23T10:00:00",
              "scene": {"key": "Main"}, "hit": {"class": None, "path": None, "src": None}, "image": "pins/pin-901.png"}
    with zipfile.ZipFile(bundle, "w") as z:
        z.writestr("annotations.json", json.dumps({"version": 1, "rev": 3, "pins": [moment]}))
        z.writestr("pins/pin-901.png", b"the frame of the press")
    drive("open", "res://levels/main.tscn")
    got = drive("import_playtest", bundle)
    said = got.get("said") or {}
    pin = patch.find_pin(folder, 901) or {}
    picture = os.path.join(folder, "pins", "pin-901.png")
    listed = drive("load_open").get("pins") or {}
    check("import playtest: the Pins tab has Import playtest…, which opens the importer's file dialog from there; a playtest .zip comes in through it: the moment with its number, its note and its picture, "
          "said on the Pins tab and listed there",
          said.get("button") is True and said.get("dialog") is True and str(said.get("said", "")).startswith("imported 1 pin (1 picture)") and pin.get("kind") == "moment"
          and pin.get("note") == "the crate flickered" and os.path.exists(picture) and open(picture, "rb").read() == b"the frame of the press"
          and str((got.get("pins") or {}).get("status", "")).startswith("imported 1 pin (1 picture)") and 901 in (listed.get("shown") or []))
    state_file = editor.state_path(folder)
    with patch.hold(state_file):  # as the running game does (handwave_pins.gd, write_hud_mode): one key, under the lock
        doc = patch.read(state_file, {})
        doc["hud"] = "tools"
        doc["rev"] = int(doc.get("rev", 0)) + 1
        patch.write(state_file, doc)
    drive("open", "res://levels/other.tscn")  # the editor has something new to say: it writes its state
    now = wait_for(lambda: (lambda d: d if d.get("active") == "res://levels/other.tscn" else None)(patch.read(state_file, {})), 8.0) or {}
    check("hud: the key the game keeps in editor_state.json (`hud`) is still there after the editor's next write of its state, and rev goes on from the game's write",
          now.get("hud") == "tools" and int(now.get("rev", 0)) > doc["rev"] and now.get("pid") == (editor.context(folder) or {}).get("pid") and now.get("running") is True)


def launch_checks(godot, tmp, check, out):
    """HW-7: the launch vignette in a copy of the repository's demo: a tester's game, one .zip, the editor, the developer's game, the scene file."""
    root = os.path.join(tmp, "demo")
    folder = os.path.join(root, ".handwave")  # the developer's handwave folder; the tester's is another machine's
    sent = os.path.join(tmp, "sent")
    shots = os.environ.get("HANDWAVE_CHECK_SHOTS", "")
    scene = os.path.join(root, "demo_main.tscn")
    shutil.copytree(DEMO, root, ignore=shutil.ignore_patterns(".godot", ".handwave", "override.cfg", "addons"))
    shutil.copytree(os.path.dirname(HERE), os.path.join(root, "addons", "handwave_gd"), ignore=shutil.ignore_patterns("__pycache__"))
    for rel, text in (("addons/hw_driver/plugin.cfg", DRIVER_CFG), ("addons/hw_driver/plugin.gd", DRIVER), (".handwave/.gdignore", "")):
        os.makedirs(os.path.dirname(os.path.join(root, rel)), exist_ok=True)
        with open(os.path.join(root, rel), "w", encoding="utf-8") as f:
            f.write(text)
    installer.ini_set(os.path.join(root, "project.godot"), "editor_plugins", "enabled", f'PackedStringArray("{installer.PLUGIN}", "res://addons/hw_driver/plugin.cfg")')
    installer.ini_set(os.path.join(root, "project.godot"), "rendering", "renderer/rendering_method", '"gl_compatibility"')  # a display with no GPU draws it
    was = open(scene, encoding="utf-8").read()
    if shots:
        os.makedirs(shots, exist_ok=True)

    def game(demo, shot, *more):
        """The demo's game with one of its launch demos: what it printed."""
        argv = shlex.split(godot) + ["--audio-driver", "Dummy", "--path", root, "res://demo_main.tscn", "--", f"--handwave-demo={demo}"] + list(more)
        if shots:
            argv.append("--handwave-shot=" + os.path.join(shots, shot))
        try:
            got = subprocess.run(argv, capture_output=True, text=True, timeout=120, env=dict(os.environ, HANDWAVE_EXPORT=sent))
        except (OSError, subprocess.TimeoutExpired) as e:
            return f"the game did not run: {e}"
        return got.stdout + got.stderr

    subprocess.run(shlex.split(godot) + ["--headless", "--audio-driver", "Dummy", "--path", root, "--import"], capture_output=True, text=True, timeout=180)

    # --- the tester: Ctrl+Click on the crate, the note, Export playtest…
    said = game("launch-export", "hw7-playtest-export.png", "--handwave-out=" + os.path.join(tmp, "tester"))
    zips = sorted(os.listdir(sent)) if os.path.isdir(sent) else []
    bundle = os.path.join(sent, zips[0]) if len(zips) == 1 else ""
    inside = sorted(name for name in zipfile.ZipFile(bundle).namelist() if not name.endswith("/")) if bundle else []
    check("launch: the tester's game (the demo, --handwave-demo=launch-export) pins FloatingCrate with the note and exports one .zip: annotations.json and the pin's picture, "
          "and no scene edit", f"HANDWAVE_LAUNCH launch-export pin=1 note={LAUNCH_NOTE} zip={bundle}" in said and bool(bundle)
          and inside == ["annotations.json", "pins/pin-001.png"] and not os.path.exists(os.path.join(folder, patch.PINS_FILE)))
    if not bundle:
        out("NOTE the tester's game wrote no .zip: the rest of the launch part is skipped. It said: " + said[-600:])
        return

    # --- the developer: the editor, Import playtest…, the pin
    log_path = os.path.join(tmp, "launch_editor.log")
    with open(log_path, "w", encoding="utf-8") as log:
        proc = subprocess.Popen(shlex.split(godot) + ["--audio-driver", "Dummy", "--editor", "--path", root, "res://demo_main.tscn"], stdout=log, stderr=subprocess.STDOUT,
                                start_new_session=True)
    try:
        ctx = wait_for(lambda: (lambda c: c if c and c["live"] and c.get("active") == "res://demo_main.tscn" else None)(editor.context(folder)) if proc.poll() is None else None, 120.0)
        if not ctx:
            check("launch: the editor opens the demo with demo_main.tscn", False)
            out("NOTE the editor did not come up on the demo: the rest of the launch part is skipped. Its log: " + log_path)
            return
        drive = Driver(folder)
        first = drive()
        got = drive("import_playtest", bundle)
        pins = patch.load_pins(folder)["pins"]
        pin = pins[0] if len(pins) == 1 else {}
        listed = drive("load_open").get("pins") or {}
        check("launch: the editor holds FloatingCrate as a node of demo_main.tscn, 1 m up; Import playtest… on the Pins tab takes the tester's .zip: the pin with its note, the crate's key "
              "and its picture, listed and picked", near(at(first, "Props/FloatingCrate"), LAUNCH_AT) and str((got.get("said") or {}).get("said", "")).startswith("imported 1 pin (1 picture)")
              and pin.get("note") == LAUNCH_NOTE and ((pin.get("hit") or {}).get("src") or {}).get("key") == LAUNCH_KEY and os.path.exists(os.path.join(folder, "pins", "pin-001.png"))
              and listed.get("shown") == [1] and listed.get("picked") == 1 and LAUNCH_NOTE in str(listed.get("about", "")))
        got = drive("jump", 1)
        check("launch: a double-click on the pin goes straight to the crate: demo_main.tscn is the open scene and Props/FloatingCrate is selected in it",
              got.get("said") == "Props/FloatingCrate selected in res://demo_main.tscn: F frames it" and got.get("selected") == ["Props/FloatingCrate"]
              and got.get("active") == "res://demo_main.tscn" and got.get("unsaved") == [])

        # --- the developer's game: the crate locked, Shift+G; then Scene Edits in the editor
        said = game("launch-fix", "hw7-crate-grounded.png")
        entry = ((patch.load_patch(folder)["scenes"].get("demo_room") or {}).get("set") or {}).get(LAUNCH_KEY) or {}
        rows = (drive("edits").get("said") or {}).get("demo_room") or {}
        about = str(drive("edits_about", ["demo_room", "set", LAUNCH_KEY]).get("said"))
        check("launch: in the developer's game the crate is dropped onto the ground (--handwave-demo=launch-fix): the patch holds its new place under its key, and the editor's "
              "Scene Edits tab lists it under demo_main.tscn as a move of Props/FloatingCrate, y 1 to y 0",
              "HANDWAVE_LAUNCH launch-fix y=0.00 edits=1" in said and near(entry.get("pos"), [LAUNCH_AT[0], 0.0, LAUNCH_AT[2]]) and rows.get("file") == "res://demo_main.tscn"
              and len(rows.get("rows") or []) == 1 and "pos  (-1.4, 1, -0.8) → (-1.4, 0, -0.8)" in about and "Props/FloatingCrate" in about)
        got = drive("edits_apply", ["demo_room"])
        check("launch: Apply lowers the crate in the open scene as one undo step and takes the edit out of the patch; the scene is unsaved and its file is as it was",
              str(got.get("said", "")).startswith("1 edit applied to demo_main.tscn, one undo step (Ctrl+Z). Save with Ctrl+S.") and near(at(got, "Props/FloatingCrate"), [LAUNCH_AT[0], 0.0, LAUNCH_AT[2]])
              and got.get("unsaved") == ["res://demo_main.tscn"] and open(scene, encoding="utf-8").read() == was and "demo_room" not in patch.load_patch(folder)["scenes"])
        back = drive("undo")
        again = drive("redo")
        drive("save")
        if shots:  # the editor as the developer has it now: the pin picked on the Pins tab, the 3D view on the lowered crate
            drive("load_open")
            drive("view3d", 1)
            time.sleep(0.8)
            err = drive("shot", os.path.join(shots, "hw7-editor-pin-fix.png")).get("said")
            out(f"NOTE pictures in {shots}: hw7-playtest-export.png, hw7-crate-grounded.png, hw7-editor-pin-fix.png (the editor's: err {err})")
        done = drive("resolve", [1, "lowered onto the floor"])
        text = open(scene, encoding="utf-8").read()
        check("launch: Ctrl+Z puts the crate back in the air and redo lowers it again; saved, demo_main.tscn holds the crate on the floor and nothing else changed in it; "
              "Resolve marks the pin done with the reply",
              near(at(back, "Props/FloatingCrate"), LAUNCH_AT) and near(at(again, "Props/FloatingCrate"), [LAUNCH_AT[0], 0.0, LAUNCH_AT[2]]) and done.get("unsaved") == []
              and "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -1.4, 0, -0.8)" in text
              and [l.split('"')[1] for l in text.splitlines() if l.startswith("[node ")] == ["DemoMain", "Props", "FloatingCrate"]
              and done.get("said") is True and (patch.find_pin(folder, 1) or {}).get("status") == "done" and (patch.find_pin(folder, 1) or {}).get("reply") == "lowered onto the floor")
    finally:
        for sig in (signal.SIGTERM, signal.SIGKILL):
            try:
                os.killpg(proc.pid, sig)
                proc.wait(timeout=20)
                break
            except (OSError, subprocess.TimeoutExpired):
                pass
        time.sleep(0.5)
    log = open(log_path, encoding="utf-8", errors="replace").read()
    check("launch: the editor logged no script error on the demo, and no error from a script of the addon", "SCRIPT ERROR" not in log and "editor bridge could not be loaded" not in log
          and "res://addons/handwave_gd/" not in log)


def edits_checks(drive, folder, check):
    """The Scene Edits tab on places a script builds at run time: what the list says, and where Focus goes."""
    stool = "prop:Stool@1.00,0.00,2.00"
    keg = "prop:Keg@3.00,0.00,-6.00"
    patch.apply_ops(folder, "Town/inn", "check", {"set": {keg: {"pos": [3.0, 0.0, -5.0]}}})  # the adapter's map names other.tscn for "Town"
    patch.apply_ops(folder, "Maze/seed7", "check", {"set": {stool: {"pos": [1.0, 0.0, 3.0], "src": {"at": "build_rooms.gd:5<4", "fn": "build"}}},
                                                    "add": [{"cat": "light", "pos": [0.0, 1.6, 0.0], "energy": 1.5, "range": 5.0}]})
    patch.apply_ops(folder, "Cave", "check", {"add": [{"cat": "light", "pos": [2.0, 1.6, 2.0], "energy": 1.5, "range": 5.0}]})
    listed = drive("edits").get("said") or {}
    runtime = "Runtime Patch (applies live on play)"
    check("runtime patch: a place no scene file holds is listed as a Runtime Patch, not as a fault: its line says so (and the scene the project's map names for it), "
          "its rows say so and are not dimmed",
          (listed.get("Town/inn") or {}).get("file") == runtime + " · seen in res://levels/other.tscn" and (listed.get("Town/inn") or {}).get("state") == "1 edit: live on play"
          and (listed.get("Maze/seed7") or {}).get("file") == runtime and (listed.get("Maze/seed7") or {}).get("rows") == [[runtime, False], [runtime, False]]
          and (listed.get("Cave") or {}).get("file") == runtime and (listed.get("Cave") or {}).get("rows") == [[runtime, False]])
    about = str(drive("edits_about", ["Maze/seed7", "set", stool]).get("said"))
    before = patch.load_patch(folder)
    ux = drive("edits_ux").get("said") or {}
    check("scene edits ux: on a Runtime Patch row Apply is off; Discard on one row asks first, and the patch is not changed until the answer is yes",
          ux.get("apply_off") is True and ux.get("asked") is True and patch.load_patch(folder) == before)
    whole = str(drive("edits_about", ["Town/inn"]).get("said"))
    check("runtime patch: the side panel says what a Runtime Patch is (a script builds the place, the game applies the edit on play, 1-click Apply is for .tscn scenes) "
          "and what Focus will open: the builder line for one, the mapped scene for the other",
          runtime + ": a script builds Maze/seed7 at run time, so no scene file holds its edits." in about and "1-click Apply (Ctrl+Z) works on the edits of .tscn scenes." in about
          and "Focus: opens res://tools/build_rooms.gd:5, the script that builds it." in about and "Cannot be applied" not in about
          and whole.startswith("Town/inn   " + runtime) and "Focus: opens res://levels/other.tscn." in whole)
    drive("open", "res://levels/main.tscn")
    got = drive("edits_focus", ["Town/inn", "set", keg])
    time.sleep(0.8)  # the viewport's camera glides to its place
    after = drive()
    check("focus: an edit of a place the project's map names (by the key's first part) opens that scene with the 3D view on the edit, and says the place is looked at there",
          after.get("active") == "res://levels/other.tscn" and off_view(after, [3.0, 0.0, -6.0]) < 0.05 and after.get("unsaved") == [] and after.get("marker") is False
          and got.get("said") == "res://levels/other.tscn is open: Town/inn is looked at here; the 3D view is on the edit. " + runtime + ": 1-click Apply works on .tscn scenes")
    got = drive("edits_focus", ["Maze/seed7", "set", stool])
    check("focus: an edit of a place with no scene opens the builder line its entry names, in the script editor, at the frame that names the node",
          got.get("script") == "res://tools/build_rooms.gd" and got.get("line") == 5
          and got.get("said") == "res://tools/build_rooms.gd:5 is open: the line that builds this node at run time. " + runtime + " until the edit is written there")
    drive("open", "res://levels/main.tscn")
    got = drive("edits_focus", ["Maze/seed7", "add", "a1"])
    check("focus: an add of such a place has no line of its own: the nearest builder line its scene's edits name is opened, and said to be that",
          got.get("script") == "res://tools/build_rooms.gd" and got.get("line") == 5
          and got.get("said") == "res://tools/build_rooms.gd:5 is open: the script that builds Maze/seed7 at run time (the nearest line its edits and pins name). "
          + runtime + " until the edit is written there")
    got = drive("edits_focus", ["Cave", "add", "a1"])
    said = drive("edits_apply", ["Cave"])
    check("focus: a place with no scene and no builder line says what it is and what works where; Apply on it writes nothing and says why; the patch is not changed",
          got.get("said") == "Runtime-only code-built scene (Cave): its edits apply live from handwave_patch.json on play; 1-click Apply works on .tscn scenes"
          and said.get("said") == "nothing to apply: Cave is a " + runtime + ". No scene file holds it; 1-click Apply works on .tscn scenes"
          and set(patch.load_patch(folder)["scenes"]) >= {"Town/inn", "Maze/seed7", "Cave"} and said.get("unsaved") == [])
    with patch.edit_patch(folder, "check") as doc:  # the patch as the checks after this one expect it
        for scene in ("Town/inn", "Maze/seed7", "Cave"):
            doc["scenes"].pop(scene, None)


def run(godot="godot", keep=False, out=print):
    passed, failed = 0, []

    def check(name, ok):
        nonlocal passed
        if ok:
            passed += 1
        else:
            failed.append(name)

    tmp = tempfile.mkdtemp(prefix="handwave-editor-")
    root = os.path.join(tmp, "game")
    folder = os.path.join(root, ".handwave_out")
    try:
        os.makedirs(root)
        make_project(root)
        headless_checks(godot, root, folder, check, out)
        if os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY") or "xvfb" in godot:
            live_checks(godot, root, folder, check, out)
            if os.path.isfile(os.path.join(DEMO, "demo_main.tscn")):
                launch_checks(godot, tmp, check, out)
            else:
                out("NOTE launch checks skipped: the repository's demo/ is not beside this addon")
        else:
            out("NOTE live checks skipped: no display. Run under one, or pass --godot \"xvfb-run -a godot\"")
    finally:
        if not keep:
            shutil.rmtree(tmp, ignore_errors=True)
    return passed, failed, tmp if keep else ""


def main(godot="godot", keep=False, out=print):
    passed, failed, kept = run(godot, keep, out)
    for name in failed:
        out(f"FAIL: {name}")
    if kept:
        out(f"NOTE the project is in {kept}")
    out(f"HANDWAVE_EDITOR_CHECK {'PASS' if not failed else 'FAIL'} {passed}/{passed + len(failed)}")
    return 0 if not failed else 1


if __name__ == "__main__":
    print(__doc__)

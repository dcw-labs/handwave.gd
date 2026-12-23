#!/usr/bin/env python3
"""handwave.gd's 60-second drop-in gate: three small Godot 4 projects that know nothing of handwave.gd, each made in
a temporary folder, wired with `handwave.py init`, and checked.

  handwave.py dropin [--godot "<command>"] [--keep]

  1. fps3d    a 3D first-person project: a level in levels/, props four folders down (models and scenes), an enemy
              scene, a HUD scene, a particle scene, a player that captures the mouse
  2. plat2d   a 2D platformer: a Camera2D, a CharacterBody2D hero, a coin, an enemy, a menu
  3. uimenu   a menu made of Controls

Without --godot it checks what needs no engine: what init wrote (the addon, the autoload, the editor plugin that
arms the export strip, .handwave/.gdignore, .gitignore), that a second init changes nothing, and the project brief
(--profile). With --godot "<command>" (for example --godot godot, or --godot "timeout 45 godot") it also imports
each project and runs it once headless with --handwave-dropin, and checks what the overlay found with no adapter:
the view's mode, a + Prop shelf with no level, UI or effect scene on it, the actors, the player, the ground, the
drop onto a table, the mouse, and the export strip. --keep leaves the projects where they were made.
"""
import json
import os
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import init as installer  # noqa: E402
import brief  # noqa: E402

PROJECT = '''config_version=5

[application]

config/name="{name}"
run/main_scene="{main}"

[rendering]

renderer/rendering_method="gl_compatibility"
'''
PLAYER_GD = '''extends CharacterBody3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
'''
LEVEL_3D = '''[gd_scene format=3]

[ext_resource type="PackedScene" path="res://props/table.tscn" id="1_table"]
[ext_resource type="PackedScene" path="res://assets/env/props/chair.tscn" id="2_chair"]
[ext_resource type="Script" path="res://scripts/player.gd" id="3_player"]

[sub_resource type="BoxShape3D" id="floor_shape"]
size = Vector3(20, 0.2, 20)

[sub_resource type="BoxMesh" id="floor_mesh"]
size = Vector3(20, 0.2, 20)

[sub_resource type="BoxMesh" id="bottle_mesh"]
size = Vector3(0.2, 0.3, 0.2)

[sub_resource type="CapsuleShape3D" id="player_shape"]

[sub_resource type="BoxShape3D" id="door_shape"]
size = Vector3(1, 2, 1)

[node name="Level01" type="Node3D"]

[node name="Env" type="WorldEnvironment" parent="."]

[node name="Sun" type="DirectionalLight3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 0.707107, 0.707107, 0, -0.707107, 0.707107, 0, 5, 0)

[node name="Camera" type="Camera3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.6, 6)
current = true

[node name="Floor" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.1, 0)

[node name="Shape" type="CollisionShape3D" parent="Floor"]
shape = SubResource("floor_shape")

[node name="Mesh" type="MeshInstance3D" parent="Floor"]
mesh = SubResource("floor_mesh")

[node name="Table" parent="." instance=ExtResource("1_table")]

[node name="ChairA" parent="." instance=ExtResource("2_chair")]
transform = Transform3D(0.5, 0, 0, 0, 0.5, 0, 0, 0, 0.5, 2, 0, 0)

[node name="ChairB" parent="." instance=ExtResource("2_chair")]
transform = Transform3D(0.5, 0, 0, 0, 0.5, 0, 0, 0, 0.5, 3, 0, 0)

[node name="Bottle" type="MeshInstance3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.6, 0)
mesh = SubResource("bottle_mesh")

[node name="DoorTrigger" type="Area3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -4, 1, 0)
metadata/handwave_behavior = {"role": "door", "id": "cellar"}

[node name="Shape" type="CollisionShape3D" parent="DoorTrigger"]
shape = SubResource("door_shape")

[node name="SpawnPoint" type="Marker3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -6, 0, 0)

[node name="Player" type="CharacterBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 4)
script = ExtResource("3_player")

[node name="Shape" type="CollisionShape3D" parent="Player"]
shape = SubResource("player_shape")
'''


def box_scene(root, kind, size, at_y, extra=""):
    """A small prop scene: a root of `kind` with a box mesh that stands on y = 0."""
    return f'''[gd_scene format=3]

[sub_resource type="BoxMesh" id="mesh"]
size = Vector3({size[0]}, {size[1]}, {size[2]})

[node name="{root}" type="{kind}"]

[node name="Mesh" type="MeshInstance3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, {at_y}, 0)
mesh = SubResource("mesh")
{extra}'''


def glb():
    """A valid binary glTF with one triangle: enough for the importer."""
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "Model"}],
           "meshes": [{"primitives": [{"attributes": {"POSITION": 0}}]}], "buffers": [{"byteLength": 36}],
           "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": 36}],
           "accessors": [{"bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3", "min": [0.0, 0.0, 0.0], "max": [1.0, 1.0, 0.0]}]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    data = struct.pack("<9f", 0, 0, 0, 1, 0, 0, 0, 1, 0)
    body = struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(data), b"BIN\0") + data
    return struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body


def write(root, rel, content):
    path = os.path.join(root, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb" if isinstance(content, bytes) else "w") as f:
        f.write(content)


def make_fps3d(root):
    write(root, "project.godot", PROJECT.format(name="Drop-In FPS", main="res://levels/level_01.tscn"))
    write(root, "levels/level_01.tscn", LEVEL_3D)
    write(root, "scripts/player.gd", PLAYER_GD)
    write(root, "props/table.tscn", box_scene("Table", "StaticBody3D", (1.2, 0.8, 0.8), 0.4))
    write(root, "assets/env/props/chair.tscn", box_scene("Chair", "StaticBody3D", (0.5, 1.0, 0.5), 0.5))
    write(root, "assets/env/props/barrel.glb", glb())
    write(root, "assets/env/props/crate.glb", glb())
    write(root, "assets/env/props/crate.tscn", '[gd_scene format=3]\n\n[ext_resource type="PackedScene" path="res://assets/env/props/crate.glb" id="1_crate"]\n\n'
          '[node name="Crate" type="StaticBody3D"]\n\n[node name="Model" parent="." instance=ExtResource("1_crate")]\n')
    write(root, "assets/env/props/wall_lamp.tscn", box_scene("WallLamp", "Node3D", (0.2, 0.4, 0.2), 0.2, '\n[node name="Glow" type="OmniLight3D" parent="."]\n'))
    write(root, "entities/goblin.tscn", box_scene("Goblin", "CharacterBody3D", (0.5, 1.0, 0.5), 0.5))
    write(root, "ui/hud.tscn", '[gd_scene format=3]\n\n[node name="Hud" type="CanvasLayer"]\n\n[node name="Health" type="Label" parent="."]\ntext = "HP"\n')
    write(root, "vfx/sparks.tscn", '[gd_scene format=3]\n\n[node name="Sparks" type="GPUParticles3D"]\n')
    write(root, ".gitignore", ".godot/\n")


def make_plat2d(root):
    write(root, "project.godot", PROJECT.format(name="Drop-In Platformer", main="res://main.tscn"))
    write(root, "main.tscn", '''[gd_scene format=3]

[ext_resource type="PackedScene" path="res://pickups/coin.tscn" id="1_coin"]

[sub_resource type="RectangleShape2D" id="ground_shape"]
size = Vector2(800, 40)

[node name="Main" type="Node2D"]

[node name="Camera" type="Camera2D" parent="."]
position = Vector2(400, 300)

[node name="Ground" type="StaticBody2D" parent="."]
position = Vector2(400, 560)

[node name="Shape" type="CollisionShape2D" parent="Ground"]
shape = SubResource("ground_shape")

[node name="Fill" type="Polygon2D" parent="Ground"]
polygon = PackedVector2Array(-400, -20, 400, -20, 400, 20, -400, 20)

[node name="Hero" type="CharacterBody2D" parent="."]
position = Vector2(200, 500)

[node name="Body" type="Polygon2D" parent="Hero"]
polygon = PackedVector2Array(-16, -32, 16, -32, 16, 32, -16, 32)

[node name="Coin" parent="." instance=ExtResource("1_coin")]
position = Vector2(500, 480)

[node name="Goal" type="Area2D" parent="."]
position = Vector2(700, 500)

[node name="Shape" type="CollisionShape2D" parent="Goal"]
shape = SubResource("ground_shape")

[node name="Checkpoint" type="Marker2D" parent="."]
position = Vector2(300, 500)
''')
    write(root, "pickups/coin.tscn", '[gd_scene format=3]\n\n[node name="Coin" type="Node2D"]\n\n[node name="Shape" type="Polygon2D" parent="."]\n'
          'polygon = PackedVector2Array(-8, -8, 8, -8, 8, 8, -8, 8)\n')
    write(root, "enemies/slime.tscn", '[gd_scene format=3]\n\n[node name="Slime" type="CharacterBody2D"]\n\n[node name="Art" type="AnimatedSprite2D" parent="."]\n')
    write(root, "ui/menu.tscn", '[gd_scene format=3]\n\n[node name="Menu" type="Control"]\n\n[node name="Play" type="Button" parent="."]\ntext = "Play"\n')


def make_uimenu(root):
    write(root, "project.godot", PROJECT.format(name="Drop-In Menu", main="res://menu.tscn"))
    write(root, "menu.tscn", '''[gd_scene format=3]

[node name="Menu" type="Control"]
layout_mode = 3
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0

[node name="Rows" type="VBoxContainer" parent="."]
layout_mode = 0
offset_left = 100.0
offset_top = 100.0
offset_right = 400.0
offset_bottom = 300.0

[node name="Title" type="Label" parent="Rows"]
layout_mode = 2
text = "Drop-In Menu"

[node name="Start" type="Button" parent="Rows"]
layout_mode = 2
text = "Start"

[node name="Quit" type="Button" parent="Rows"]
layout_mode = 2
text = "Quit"
''')
    write(root, "screens/options.tscn", '[gd_scene format=3]\n\n[node name="Options" type="PanelContainer"]\n\n[node name="Back" type="Button" parent="."]\ntext = "Back"\n')


PROJECTS = [("fps3d", make_fps3d, "3d", "Bottle"), ("plat2d", make_plat2d, "2d", ""), ("uimenu", make_uimenu, "ui", "")]
SHELF_3D = ["res://assets/env/props/barrel.glb", "res://assets/env/props/chair.tscn", "res://assets/env/props/crate.tscn",
            "res://assets/env/props/wall_lamp.tscn", "res://props/table.tscn"]
OFF_SHELF = ["res://levels/level_01.tscn", "res://ui/hud.tscn", "res://vfx/sparks.tscn", "res://entities/goblin.tscn", "res://assets/env/props/crate.glb"]


def static_checks(name, root, mode, check):
    """What init wrote and what the brief says, with no engine."""
    def read(rel):
        path = os.path.join(root, rel)
        return open(path, encoding="utf-8").read() if os.path.exists(path) else ""

    before = read("project.godot")
    quiet = []
    installer.install(root, "copy", "project", "", quiet.append)
    after = read("project.godot")
    check(f"{name}: init copies the addon, with the boot stub, the export strip and the CLI", all(os.path.isfile(os.path.join(root, "addons", "handwave_gd", rel))
          for rel in ("handwave_boot.gd", "plugin.cfg", "editor/export_strip.gd", "cli/handwave.py")) and not os.path.islink(os.path.join(root, "addons", "handwave_gd")))
    check(f"{name}: the Handwave autoload and the editor plugin are in project.godot, so F2 works and a release export strips the addon",
          installer.ini_get(os.path.join(root, "project.godot"), "autoload", "Handwave") == installer.AUTOLOAD_VALUE
          and installer.ini_get(os.path.join(root, "project.godot"), "editor_plugins", "enabled") == f'PackedStringArray("{installer.PLUGIN}")')
    kept = [line for line in after.split("\n") if not line.startswith(("Handwave=", "enabled=", "[autoload]", "[editor_plugins]")) and line]
    check(f"{name}: every line project.godot had is still there", kept == [line for line in before.split("\n") if line])
    check(f"{name}: .handwave/.gdignore is there and .handwave/ is ignored by git", os.path.isfile(os.path.join(root, ".handwave", ".gdignore"))
          and ".handwave/" in read(".gitignore").split("\n"))
    installer.install(root, "copy", "project", "", quiet.append)
    check(f"{name}: a second init changes nothing", read("project.godot") == after and read(".gitignore").count(".handwave/") == 1)
    p = brief.profile(root)
    check(f"{name}: the brief reads the project as {mode}, with handwave.gd wired and nothing to fix first", p["render"]["mode"] == mode and p["handwave"]["addon"]
          and p["handwave"]["autoload"] == "project.godot" and p["handwave"]["plugin"] and not any(hook == "handwave.py init" for hook, _why in p["suggest"]))
    if name == "fps3d":
        check("fps3d: the brief finds the player, the captured mouse, the level, the prop folder four levels down and the enemy as an actor",
              any("Player (CharacterBody3D)" in row for row in p["player"]["nodes"]) and p["player"]["captures_mouse"] == ["res://scripts/player.gd"]
              and p["levels"] == ["res://levels/level_01.tscn"] and p["catalog"]["prop_roots"][0] == "res://assets/env/props" and p["catalog"]["actor_roots"] == ["res://entities"]
              and p["catalog"]["kinds"].get("ui") == 1 and p["catalog"]["kinds"].get("vfx") == 1 and p["catalog"]["kinds"].get("wrapped") == 1)
    elif name == "plat2d":
        check("plat2d: the brief finds the hero and the enemy, and no 3D prop", any("Hero (CharacterBody2D)" in row for row in p["player"]["nodes"])
              and p["catalog"]["actor_roots"] == ["res://enemies"] and p["catalog"]["prop_roots"] == [] and p["catalog"]["kinds"].get("prop2d") == 1)
    else:
        check("uimenu: the brief finds Controls only: no prop, no actor, no player hook asked for", p["catalog"]["prop_roots"] == [] and p["catalog"]["actor_roots"] == []
              and not any(hook == "player_position" for hook, _why in p["suggest"]))
    check(f"{name}: the brief is quick (under 200 ms)", p["ms"] < 200.0)


def engine_report(godot, root, drop):
    """Imports the project, runs it once with --handwave-dropin, and returns what it printed as a dict ({} on failure)."""
    base = shlex.split(godot) + ["--headless", "--audio-driver", "Dummy", "--path", root]
    try:
        subprocess.run(base + ["--import"], capture_output=True, text=True, timeout=120)
        got = subprocess.run(base + ["--", "--handwave-dropin" + ("=" + drop if drop else "")], capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as e:
        return {"error": str(e)}
    for line in got.stdout.split("\n"):
        if line.startswith("HANDWAVE_DROPIN "):
            return json.loads(line[len("HANDWAVE_DROPIN "):])
    return {"error": (got.stdout + got.stderr)[-600:]}


def engine_checks(name, got, mode, check):
    pills = got.get("pills", {})
    check(f"{name} (engine): the overlay runs with no adapter and reads the scene as {mode}" + (f"  [{got['error']}]" if got.get("error") else ""),
          got.get("mode") == mode and got.get("adapter") == "default")
    check(f"{name} (engine): the out folder has its .gdignore, the editor plugin is on and the export strip takes the overlay but keeps the boot stub",
          got.get("gdignore") is True and got.get("plugin") is True and got.get("strip") is True)
    check(f"{name} (engine): F2 keeps a captured mouse mode aside for a pointer, and closing gives it back", got.get("mouse_kept") is True and got.get("mouse_back") is True)
    if name == "fps3d":
        kinds = got.get("kinds", {})
        check("fps3d (engine): + Prop lists the props four folders down and no level, UI, effect or actor scene; a .glb its .tscn wraps is listed once",
              got.get("props") == SHELF_3D and not any(path in got.get("props", []) for path in OFF_SHELF) and kinds.get("res://levels/level_01.tscn") == "level"
              and kinds.get("res://ui/hud.tscn") == "ui" and kinds.get("res://vfx/sparks.tscn") == "vfx" and kinds.get("res://assets/env/props/wall_lamp.tscn") == "light_prop")
        check("fps3d (engine): + Actor finds the goblin by its CharacterBody3D", got.get("actors") == ["goblin:scene"])
        check("fps3d (engine): the player is found by its name, and the ground under the origin is the floor's top", got.get("player") == "Player" and got.get("ground") == 0.0)
        check("fps3d (engine): [G] drops the bottle onto the table (0.80 m) and [Shift+G] onto the floor", got.get("drop") == 0.8 and got.get("drop_floor") == 0.0)
        check("fps3d (engine): In Scene holds the chair and the table that stand in the level", "res://assets/env/props/chair.tscn" in got.get("in_scene", [])
              and "res://props/table.tscn" in got.get("in_scene", []))
        check("fps3d (engine): [4] Wire finds the door's trigger volume (a box) and the spawn point, with no adapter",
              got.get("wire_mode") is True and "DoorTrigger:box" in got.get("zones", []) and "SpawnPoint:point" in got.get("zones", []) and pills.get("wire") is True)
        check("fps3d (engine): the 3D pills are shown", pills.get("stagecam") is True and pills.get("prop") is True and pills.get("overlap") is True)
    else:
        check(f"{name} (engine): the + Prop shelf is empty (no 3D prop, and no level or UI scene leaks onto it)", got.get("props") == [])
        check(f"{name} (engine): StageCam, + Prop, Overlap and Heat are not shown; Matte and Pins are", pills.get("stagecam") is False and pills.get("prop") is False
              and pills.get("overlap") is False and pills.get("heat") is False and pills.get("matte") is True and pills.get("pins") is True)
        if name == "plat2d":
            check("plat2d (engine): [4] Wire finds the goal's Area2D and the checkpoint's Marker2D", got.get("wire_mode") is True and "Goal:rect2d" in got.get("zones", [])
                  and "Checkpoint:point2d" in got.get("zones", []) and pills.get("wire") is True)
            check("plat2d (engine): the hero is the player and the slime is an actor", got.get("player") == "Hero" and got.get("actors") == ["slime:scene"])
        else:
            check("uimenu (engine): 4 Wire is not shown on a screen of Controls, and the mode is refused", pills.get("wire") is False and got.get("wire_mode") is False)


def run(godot="", keep=False, out=print):
    """Makes the three projects and checks them. Returns (passed, failed names, the folder when kept)."""
    passed, failed = 0, []

    def check(name, ok):
        nonlocal passed
        if ok:
            passed += 1
        else:
            failed.append(name)

    tmp = tempfile.mkdtemp(prefix="handwave-dropin-")
    try:
        for name, make, mode, drop in PROJECTS:
            root = os.path.join(tmp, name)
            os.makedirs(root)
            make(root)
            static_checks(name, root, mode, check)
            if godot:
                engine_checks(name, engine_report(godot, root, drop), mode, check)
    finally:
        if not keep:
            shutil.rmtree(tmp, ignore_errors=True)
    return passed, failed, tmp if keep else ""


def main(godot="", keep=False, out=print):
    passed, failed, kept = run(godot, keep, out)
    for name in failed:
        out(f"FAIL: {name}")
    if not godot:
        out("NOTE engine checks skipped: pass --godot \"<command>\" to import and run each project headless")
    if kept:
        out(f"NOTE the projects are in {kept}")
    out(f"HANDWAVE_DROPIN {'PASS' if not failed else 'FAIL'} {passed}/{passed + len(failed)}")
    return 0 if not failed else 1


if __name__ == "__main__":
    if len(sys.argv) == 1:
        print(__doc__)
    else:  # the gate on its own: dropin.py --godot "<command>" [--keep], as `handwave.py dropin`
        import argparse
        parser = argparse.ArgumentParser(description="the 60-second drop-in gate")
        parser.add_argument("--godot", default="")
        parser.add_argument("--keep", action="store_true")
        opts = parser.parse_args()
        sys.exit(main(opts.godot, opts.keep))

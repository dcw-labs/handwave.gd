#!/usr/bin/env python3
"""handwave.gd's project profile: what a Godot 4 project looks like to the overlay, as a brief for an agent.

  handwave.py --profile [<project_dir>] [--json]

It reads project.godot and the text of the project's .tscn and .gd files (no Godot, no import, nothing is written)
and prints: the render mode (3D, 2D, UI, a world in a SubViewport), the autoloads, where the player is, the shaders,
the folders that hold props and actors, how handwave.gd is wired, and the few adapter hooks worth filling in for this
game. It reads at most MAX_FILES files and HEAD bytes of each, so it stays quick on a large project.

A scene's kind is read from its [node] headers the way the runtime's catalog reads it (handwave_catalog.gd): a
level, a UI screen and a particle effect are no props; a body that walks, a skeleton or a sprite sheet is an actor.
"""
import json
import os
import re
import time

MAX_FILES = 4000
HEAD = 262144  # bytes of a file that are read
SKIP_DIRS = {".godot", ".git", ".handwave", "addons", "tests", "test", "audio", "sfx", "bgm", "music", "shaders", "fonts", "docs", "localization", "strings"}
LEVEL_TYPES = {"WorldEnvironment", "DirectionalLight3D", "Camera3D", "Camera2D", "NavigationRegion3D", "NavigationRegion2D"}
ACTOR_TYPES = {"CharacterBody3D", "CharacterBody2D", "Skeleton3D", "AnimatedSprite3D", "AnimatedSprite2D", "NavigationAgent3D", "NavigationAgent2D"}
BODY_TYPES = {"StaticBody3D", "RigidBody3D", "AnimatableBody3D", "CharacterBody3D", "Area3D", "StaticBody2D", "RigidBody2D", "CharacterBody2D"}
LIGHT_TYPES = {"OmniLight3D", "SpotLight3D"}
SHOWN_TYPES = {"MeshInstance3D", "Sprite3D", "AnimatedSprite3D", "MultiMeshInstance3D", "Sprite2D", "AnimatedSprite2D"}
PARTICLE_TYPES = {"GPUParticles3D", "CPUParticles3D", "GPUParticles2D", "CPUParticles2D"}
PROP_ROOTS = {"Node3D", "StaticBody3D", "RigidBody3D", "AnimatableBody3D", "MeshInstance3D", "Area3D", "Sprite3D", "OmniLight3D", "SpotLight3D"}
UI_ROOTS = {"Control", "CanvasLayer", "Window", "Popup", "PopupPanel", "Panel", "PanelContainer", "MarginContainer", "VBoxContainer", "HBoxContainer",
            "CenterContainer", "GridContainer", "ScrollContainer", "TabContainer", "ColorRect", "TextureRect", "Label", "Button", "AcceptDialog",
            "ConfirmationDialog", "NinePatchRect", "AspectRatioContainer", "FlowContainer", "HFlowContainer", "VFlowContainer", "SubViewportContainer"}
NODE2D_ROOTS = {"Node2D", "Sprite2D", "StaticBody2D", "RigidBody2D", "Area2D", "TileMapLayer", "TileMap", "AnimatedSprite2D", "Marker2D", "Polygon2D"}
MODEL_EXT = {".glb", ".gltf", ".fbx", ".obj"}
LEVEL_WORDS = ("room", "level", "levels", "map", "maps", "terrain", "skybox", "world", "stage", "stages", "cutscene")
ACTOR_WORDS = ("actor", "character", "char", "npc", "enemy", "enemies", "player", "hero", "mob", "monster", "creature", "unit", "rig", "skel", "guard",
               "boss", "goblin", "slime", "skeleton", "villager")
NODE_RE = re.compile(r'^\[node name="([^"]*)"([^\]]*)\]', re.M)
TYPE_RE = re.compile(r' type="([^"]*)"')
SETTING_RE = re.compile(r"^([\w/.\-]+)=(.*)$")


def words_of(name):
    """A file or folder name as lower-case words (split at _, -, a space and each capital)."""
    return [w.lower() for w in re.findall(r"[A-Z]?[a-z]+|[A-Z]+(?![a-z])|\d+", name)]


def has_word(name, words):
    parts = words_of(name)
    return any(p == w or p == w + "s" for p in parts for w in words)


def sniff_tscn(text):
    """{kind, nodes, root, types}: a scene's kind from its text, as handwave_catalog.gd decides it."""
    headers = NODE_RE.findall(text)
    types = set()
    root = ""
    for i, (_name, rest) in enumerate(headers):
        m = TYPE_RE.search(rest)
        kind = m.group(1) if m else ""
        if kind:
            types.add(kind)
        if i == 0 and ' parent="' not in rest:
            root = kind
    nodes = len(headers)
    sheet = any(int(n) > 1 for n in re.findall(r"^[hv]frames = (\d+)", text, re.M))
    animated = bool(types & ACTOR_TYPES) or sheet or ("AnimationPlayer" in types and bool(types & SHOWN_TYPES))
    kind = "other"
    if nodes == 0:
        pass
    elif len(text) >= HEAD or nodes > 45 or types & LEVEL_TYPES:
        kind = "level"
    elif root in UI_ROOTS:
        kind = "ui"
    elif root in PARTICLE_TYPES and not (types & BODY_TYPES) and "MeshInstance3D" not in types:
        kind = "vfx"
    elif animated:
        kind = "actor"
    elif root in NODE2D_ROOTS:
        kind = "prop2d"
    elif types & LIGHT_TYPES and nodes <= 15 and (nodes > 1 or root in LIGHT_TYPES):
        kind = "light_prop"
    elif nodes <= 40 and (root in PROP_ROOTS or root.startswith("CSG") or root == ""):
        kind = "prop"
    return {"kind": kind, "nodes": nodes, "root": root, "types": types}


def classify(rel, text=""):
    """The kind of a scene or a model by its path (and a scene's text)."""
    name, ext = os.path.splitext(os.path.basename(rel))
    folder = os.path.basename(os.path.dirname(rel))
    named_level = has_word(name, LEVEL_WORDS) or has_word(folder, LEVEL_WORDS)
    if ext == ".tscn":
        kind = sniff_tscn(text)["kind"]
        return "level" if named_level and kind in ("prop", "light_prop", "other") else kind
    if named_level:
        return "level"
    if has_word(name, ACTOR_WORDS) or any(has_word(part, ACTOR_WORDS) for part in os.path.dirname(rel).split("/")):
        return "actor"
    return "prop"


def dim_of(node_type):
    """ "3d", "2d" or "ui" for a node type that says which, else "". """
    if node_type.endswith("3D") or node_type in ("WorldEnvironment", "GridMap"):
        return "3d"
    if node_type.endswith("2D") or node_type in ("TileMapLayer", "TileMap"):
        return "2d"
    return "ui" if node_type in UI_ROOTS else ""


def read_head(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(HEAD)
    except OSError:
        return ""


def settings(project_file):
    """{section: {key: raw value}} of a project.godot or an override.cfg."""
    out, section = {}, ""
    for line in read_head(project_file).split("\n"):
        line = line.rstrip("\r")
        if line.startswith("["):
            section = line.strip("[]")
        else:
            m = SETTING_RE.match(line)
            if m:
                out.setdefault(section, {})[m.group(1)] = m.group(2)
    return out


def profile(root):
    """The project's brief as a dict. Reads; writes nothing."""
    began = time.perf_counter()
    root = os.path.abspath(root)
    conf = settings(os.path.join(root, "project.godot"))
    app = conf.get("application", {})
    main_scene = app.get("run/main_scene", "").strip('"')
    out = {"project": app.get("config/name", "").strip('"') or os.path.basename(root), "root": root, "main_scene": main_scene,
           "renderer": conf.get("rendering", {}).get("renderer/rendering_method", '"forward_plus"').strip('"'),
           "autoloads": {k: v.strip('"').lstrip("*") for k, v in conf.get("autoload", {}).items()}}
    counts = {"3d": 0, "2d": 0, "ui": 0}
    kinds, folders, players, shaders, levels = {}, {}, [], [], []
    signs = {"mouse_captured": [], "pauses": [], "player_group": [], "subviewport": []}
    seen, cut = 0, False
    for base, dirs, files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d.lower() not in SKIP_DIRS and not os.path.exists(os.path.join(base, d, ".gdignore")))
        for name in sorted(files):
            ext = os.path.splitext(name)[1].lower()
            rel = os.path.relpath(os.path.join(base, name), root).replace(os.sep, "/")
            if ext == ".gdshader":
                shaders.append("res://" + rel)
                continue
            if ext not in (".tscn", ".gd") and ext not in MODEL_EXT:
                continue
            if seen >= MAX_FILES:
                cut = True
                break
            seen += 1
            if ext in MODEL_EXT:
                kind = classify(rel)
                if os.path.exists(os.path.splitext(os.path.join(base, name))[0] + ".tscn") and kind == "prop":
                    kind = "wrapped"
            else:
                text = read_head(os.path.join(base, name))
                if ext == ".gd":
                    if "MOUSE_MODE_CAPTURED" in text:
                        signs["mouse_captured"].append("res://" + rel)
                    if re.search(r"get_tree\(\)\.paused\s*=", text):
                        signs["pauses"].append("res://" + rel)
                    if re.search(r'add_to_group\(\s*&?"[Pp]layer"', text):
                        signs["player_group"].append("res://" + rel)
                    continue
                got = sniff_tscn(text)
                kind = classify(rel, text)
                if "res://" + rel == main_scene:
                    kind = "level"
                for t in got["types"]:
                    dim = dim_of(t)
                    if dim:
                        counts[dim] += 1
                if "SubViewport" in got["types"]:
                    signs["subviewport"].append("res://" + rel)
                if re.search(r'groups=\[[^\]]*"[Pp]layer"', text):
                    signs["player_group"].append("res://" + rel)
                for node_name, rest in NODE_RE.findall(text):
                    m = TYPE_RE.search(rest)
                    if m and m.group(1) in ("CharacterBody3D", "CharacterBody2D") and re.search(r"player|hero", node_name, re.I):
                        players.append(f"res://{rel} :: {node_name} ({m.group(1)})")
                if kind == "level":
                    levels.append("res://" + rel)
            kinds[kind] = kinds.get(kind, 0) + 1
            if kind in ("prop", "light_prop", "actor"):
                bucket = folders.setdefault("res://" + os.path.dirname(rel), {"props": 0, "actors": 0})
                bucket["actors" if kind == "actor" else "props"] += 1
        if cut:
            break
    mode = max(("3d", "2d", "ui"), key=lambda k: counts.get(k, 0)) if any(counts.values()) else "unknown"
    out["render"] = {"mode": mode, "nodes": counts, "subviewport": signs["subviewport"][:5]}
    out["player"] = {"nodes": players[:5], "group": signs["player_group"][:5], "captures_mouse": signs["mouse_captured"][:5]}
    out["shaders"] = shaders[:12]
    out["levels"] = levels[:12]
    out["catalog"] = {"kinds": kinds,
                      "prop_roots": [f for f, n in sorted(folders.items(), key=lambda kv: -kv[1]["props"]) if n["props"]][:8],
                      "actor_roots": [f for f, n in sorted(folders.items(), key=lambda kv: -kv[1]["actors"]) if n["actors"]][:8]}
    plugins = conf.get("editor_plugins", {}).get("enabled", "")
    over = settings(os.path.join(root, "override.cfg")) if os.path.exists(os.path.join(root, "override.cfg")) else {}
    out["handwave"] = {"addon": os.path.isdir(os.path.join(root, "addons", "handwave_gd")),
                       "autoload": "project.godot" if "Handwave" in conf.get("autoload", {}) else "override.cfg" if "Handwave" in over.get("autoload", {}) else "",
                       "plugin": "res://addons/handwave_gd/plugin.cfg" in plugins,
                       "adapter": conf.get("handwave", {}).get("adapter/script", "").strip('"'),
                       "promote_config": os.path.exists(os.path.join(root, "handwave_promote.json")),
                       "manifest": os.path.exists(os.path.join(root, "handwave.manifest.json"))}
    out["suggest"] = suggestions(out, signs)
    out["files_read"] = seen
    out["truncated"] = cut
    out["ms"] = round((time.perf_counter() - began) * 1000.0, 1)
    return out


def suggestions(p, signs):
    """The hooks worth filling in for this project: [[hook, why], ...]. Few: every hook has a default that works."""
    tips = []
    hw = p["handwave"]
    if not hw["addon"] or not hw["autoload"]:
        tips.append(["handwave.py init", "handwave.gd is not wired into this project yet: run `python3 addons/handwave_gd/cli/handwave.py init`."])
    elif hw["autoload"] == "project.godot" and not hw["plugin"]:
        tips.append(["handwave.py init", "the editor plugin is off, so a release export keeps the addon's files: run init again, or turn it on in Project Settings > Plugins."])
    if len(p["levels"]) > 1:
        tips.append(["scene_key", f"{len(p['levels'])} level scenes: the default key is the scene root's name. Override it when two levels share a root name, or one scene holds several rooms."])
    if p["render"]["subviewport"]:
        tips.append(["detect_view", f"a SubViewport in {p['render']['subviewport'][0]}: the default takes the deepest visible one with a Camera3D. Override it only when that is the wrong one."])
    if not p["player"]["nodes"] and not p["player"]["group"] and p["render"]["mode"] != "ui":
        tips.append(["player_position", "no node in group \"player\" and no CharacterBody named Player or Hero was found: return the player's position, so the heat map and pins know where they stood."])
    if p["shaders"] and p["render"]["mode"] == "3d":
        tips.append(["sprite_shaders", f"{len(p['shaders'])} custom shader(s) ({p['shaders'][0]} ...): when sprites wear one that bends their normal, name it so the light meter reads them right."])
    if not p["catalog"]["prop_roots"] and p["render"]["mode"] == "3d":
        tips.append(["asset_roots", "the scan found no prop scene or model: name the folders in asset_roots(), or list files in res://handwave.manifest.json (\"include\")."])
    if signs["pauses"]:
        tips.append(["freeze_gameplay", f"the game pauses the tree itself ({signs['pauses'][0]}): implement freeze_gameplay() so typing a note stops play the game's way."])
    if p["player"]["captures_mouse"]:
        tips.append(["(none)", f"the game captures the mouse ({p['player']['captures_mouse'][0]}): F2 frees the pointer while the overlay is open and gives it back on close. Nothing to write."])
    return tips


def render(p):
    """The brief as Markdown."""
    hw = p["handwave"]
    lines = [f"# handwave.gd project brief: {p['project']}", "",
             f"- Project: `{p['root']}` (main scene `{p['main_scene'] or 'none'}`, renderer `{p['renderer']}`)",
             f"- Render mode: **{p['render']['mode']}** (3D nodes {p['render']['nodes'].get('3d', 0)}, 2D {p['render']['nodes'].get('2d', 0)}, UI {p['render']['nodes'].get('ui', 0)})"
             + (f"; a SubViewport in {', '.join('`%s`' % s for s in p['render']['subviewport'])}" if p["render"]["subviewport"] else ""),
             f"- Autoloads: {', '.join('`%s` (%s)' % kv for kv in p['autoloads'].items()) or 'none'}",
             f"- Player: {'; '.join(p['player']['nodes']) or 'no CharacterBody named Player or Hero'}"
             + (f"; group \"player\" in {', '.join(p['player']['group'])}" if p["player"]["group"] else "")
             + (f"; captures the mouse in {', '.join(p['player']['captures_mouse'])}" if p["player"]["captures_mouse"] else ""),
             f"- Shaders: {', '.join('`%s`' % s for s in p['shaders']) or 'none'}",
             f"- Levels (never on the + Prop shelf): {', '.join('`%s`' % s for s in p['levels']) or 'none found'}",
             f"- Scenes and models by kind: {', '.join('%s %d' % kv for kv in sorted(p['catalog']['kinds'].items())) or 'none'}",
             f"- Prop folders: {', '.join('`%s`' % f for f in p['catalog']['prop_roots']) or 'none'}",
             f"- Actor folders: {', '.join('`%s`' % f for f in p['catalog']['actor_roots']) or 'none'}",
             f"- handwave.gd: addon {'installed' if hw['addon'] else 'not installed'}, autoload {'in ' + hw['autoload'] if hw['autoload'] else 'not set'}, "
             f"editor plugin {'on' if hw['plugin'] else 'off'}, adapter {'`%s`' % hw['adapter'] if hw['adapter'] else 'none (the defaults)'}, "
             f"promote recipes {'yes' if hw['promote_config'] else 'no'}, manifest {'yes' if hw['manifest'] else 'no'}",
             "", "## What to fill in", ""]
    if not p["suggest"]:
        lines.append("Nothing: the defaults fit this project. Press F2.")
    for hook, why in p["suggest"]:
        lines.append(f"- `{hook}`: {why}")
    lines += ["", f"Read {p['files_read']} files in {p['ms']} ms" + (" (stopped at the file limit: the lists are partial)" if p["truncated"] else "") + "."]
    return "\n".join(lines)


def main(root, as_json=False, out=print):
    if not os.path.exists(os.path.join(root, "project.godot")):
        out(f"{root} is no Godot project (no project.godot). Name the project's folder: handwave.py --profile <project_dir>")
        return 1
    p = profile(root)
    out(json.dumps(p, indent=2) if as_json else render(p))
    return 0


if __name__ == "__main__":
    print(__doc__)

#!/usr/bin/env python3
"""handwave.gd's installer: put the addon into a Godot 4 project and wire it, on Windows, macOS and Linux.

  handwave.py init [<project_dir>] [--copy | --link] [--local | --autoload=project|override] [--scaffold-adapter=<slug>] [--mcp] [--skill] [--agents] [--out-dir=<folder>]

  <project_dir>             the Godot project (default: the one the working directory is in). A project that
                            already holds this addon (an AssetLib install, an unzip) is wired in place
  --copy                    copy addons/handwave_gd into the project (the default)
  --link                    symlink it instead: every project then runs this one checkout
  --autoload=project        the default: [autoload] Handwave in project.godot, for the whole team, and the addon's
                            editor plugin in [editor_plugins], so a release export strips the addon by itself
  --local                   short for --autoload=override: autoload in gitignored override.cfg; project.godot untouched
  --autoload=override       the autoload in override.cfg (ignored in git): project.godot is not touched, and only
                            this checkout gets the overlay
  --scaffold-adapter=<slug> write tools/handwave_<slug>/<slug>_handwave_adapter.gd (a HandwaveAdapter subclass to
                            fill in) and name it in project.godot's [handwave] section
  --mcp                     write the "handwave" stdio MCP server into .mcp.json and .agents/plugins/handwave/
                            (other servers already there are kept). Without --mcp/--agents no MCP file is written
  --skill                   write the operating manual into .agents/skills/handwave/SKILL.md
  --agents                  wire both agent methods (--mcp and --skill) together
  --out-dir=<folder>        set a custom handwave output folder (else adapter OUT_DIR, else .handwave)

It is safe to run again: every step looks at what is there first. Each line of project.godot that it does not set
keeps its bytes. install.sh is a wrapper round this.
"""
import json
import os
import re
import shutil
import sys

ADDON = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # addons/handwave_gd
AUTOLOAD_VALUE = '"*res://addons/handwave_gd/handwave_boot.gd"'
PLUGIN = "res://addons/handwave_gd/plugin.cfg"
SLUG_RE = re.compile(r"^[a-z][a-z0-9_]*$")

ADAPTER = '''extends "res://addons/handwave_gd/handwave_adapter.gd"
## handwave.gd's adapter for this project ({slug}): what the overlay should know about the game.
## Every method of HandwaveAdapter has a default that works on a game it knows nothing about: the props and the
## actors are found by a scan of res://, the player by its group or its name, the ground by a ray. Override only what
## this game knows better. What this project looks like to the overlay, and which hooks are worth filling in:
##     python3 addons/handwave_gd/cli/handwave.py --profile
## The full list of hooks:
##     python3 addons/handwave_gd/cli/handwave.py --customize
## Recipes: docs/CUSTOMIZE_WITH_AI.md in the handwave.gd repository.
## This file is debug tooling: it is stripped from release exports with the addon.


func scene_key(view: Dictionary) -> Dictionary:
	## The scene a pin or a patch is for. The default key is the name of the scene's root. Give rooms or levels
	## their own keys here ("Town/market"), so a patch made in one does not apply in another.
	return super.scene_key(view)


func asset_roots() -> PackedStringArray:
	## Folders the + Prop and Swap pickers list (two levels deep) for .tscn, .gltf and .glb. With none, the
	## zero-config scan of res:// fills the shelf.
	return PackedStringArray()


func theme_overrides() -> Dictionary:
	## Tokens of HandwaveTheme to replace, for example {{"CYAN": Color("ffd166")}}.
	return {{}}
'''


def ini_set(path, section, key, value):
    """Sets key=value inside [section] of an INI file, adding the section at the end when it is missing. Every other
    line keeps its bytes. Returns True when the file changed."""
    old = ""
    if os.path.exists(path):
        with open(path, encoding="utf-8", newline="") as f:
            old = f.read()
    lines = old.split("\n")
    if old.endswith("\n") or old == "":
        lines.pop()
    out, blank, inside, done = [], 0, False, False
    line, head = f"{key}={value}", f"[{section}]"
    for text in lines:
        if text.startswith("["):
            if inside and not done:
                out.append(line)
                done = True
            out += [""] * blank
            blank = 0
            inside = text.rstrip("\r") == head
            out.append(text)
        elif text.strip(" \t\r") == "":
            blank += 1
        else:
            out += [""] * blank
            blank = 0
            if inside and text.startswith(key + "="):
                if not done:
                    out.append(line)
                done = True
            else:
                out.append(text)
    if inside and not done:
        out.append(line)
        out += [""] * blank
    elif not done:
        out += ([""] if lines else []) + [head, "", line]
    else:
        out += [""] * blank
    new = "\n".join(out) + "\n"
    if new == old:
        return False
    with open(path, "w", encoding="utf-8", newline="") as f:  # in place: the file keeps its mode
        f.write(new)
    return True


def ini_get(path, section, key):
    """The raw value of key in [section], or None."""
    if not os.path.exists(path):
        return None
    inside = False
    with open(path, encoding="utf-8") as f:
        for text in f.read().split("\n"):
            if text.startswith("["):
                inside = text.rstrip("\r") == f"[{section}]"
            elif inside and text.startswith(key + "="):
                return text[len(key) + 1:].rstrip("\r")
    return None


def enable_plugin(project_file):
    """The addon's editor plugin in [editor_plugins] enabled, beside the plugins already there. True when added."""
    have = re.findall(r'"([^"]*)"', ini_get(project_file, "editor_plugins", "enabled") or "")
    if PLUGIN in have:
        return False
    ini_set(project_file, "editor_plugins", "enabled", "PackedStringArray(" + ", ".join(f'"{p}"' for p in have + [PLUGIN]) + ")")
    return True


def ignore_line(path, line, say):
    """Adds the line to a .gitignore when no line of the file is it already."""
    text = ""
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            text = f.read()
    if line in text.split("\n"):
        return
    with open(path, "a", encoding="utf-8") as f:
        f.write(("\n" if text and not text.endswith("\n") else "") + line + "\n")
    say(f"gitignore: {line}")


MCP_FILE = ".mcp.json"


def _resolve_out_setting(target, out_dir):
    import patch
    if out_dir:
        val = out_dir.strip()
        abs_out = os.path.abspath(os.path.join(target, val)) if not os.path.isabs(val) else val.rstrip("/") or "/"
        return val, abs_out
    custom = patch.adapter_out_dir(target)
    if custom:
        return custom, custom
    return ".handwave", os.path.join(target, ".handwave")


def _merge_mcp_file(path, entry, label, say):
    doc = {}
    if os.path.exists(path):
        try:
            with open(path, encoding="utf-8") as f:
                doc = json.load(f)
        except (OSError, json.JSONDecodeError) as e:
            sys.exit(f"handwave.py init --mcp: {path} is not JSON ({e}). Fix or remove it, then run this again.")
    if not isinstance(doc, dict) or not isinstance(doc.get("mcpServers", {}), dict):
        sys.exit(f"handwave.py init --mcp: {path} has no \"mcpServers\" object. Fix or remove it, then run this again.")
    servers = doc.setdefault("mcpServers", {})
    if servers.get("handwave") == entry:
        say(f"mcp: the handwave server is in {label} already")
        return False
    servers["handwave"] = entry
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(doc, f, indent=2)
        f.write("\n")
    return True


def _write_json_if_changed(path, doc):
    new = json.dumps(doc, indent=2) + "\n"
    if os.path.isfile(path):
        try:
            with open(path, encoding="utf-8") as f:
                if f.read() == new:
                    return False
        except OSError:
            pass
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(new)
    return True


def write_mcp(target, say, out_dir=""):
    """Write the stdio MCP server's entry into .mcp.json and .agents/plugins/handwave/ for workspace MCP clients."""
    env_out, abs_out = _resolve_out_setting(target, out_dir)
    rel_entry = {"command": "python3", "args": ["addons/handwave_gd/mcp/server.py"], "env": {"HANDWAVE_OUT": env_out}}
    if _merge_mcp_file(os.path.join(target, MCP_FILE), rel_entry, MCP_FILE, say):
        say(f"mcp: the handwave server in {MCP_FILE} (python3 addons/handwave_gd/mcp/server.py, stdio)")
    plugin_dir = os.path.join(target, ".agents", "plugins", "handwave")
    plugin_meta = {"name": "handwave", "displayName": "handwave.gd", "version": "0.5.1",
                   "description": "Godot 4 live scene, pin, wire and promote bridge for handwave.gd"}
    _write_json_if_changed(os.path.join(plugin_dir, "plugin.json"), plugin_meta)
    abs_entry = {"command": "python3",
                 "args": [os.path.join(target, "addons", "handwave_gd", "mcp", "server.py"), "--project", target, "--dir", abs_out],
                 "env": {"HANDWAVE_OUT": abs_out, "HANDWAVE_PROJECT": target}}
    if _merge_mcp_file(os.path.join(plugin_dir, "mcp_config.json"), abs_entry, ".agents/plugins/handwave/mcp_config.json", say):
        say("mcp: .agents/plugins/handwave/mcp_config.json")
    cursor_dir = os.path.join(target, ".cursor")
    if os.path.isdir(cursor_dir):
        if _merge_mcp_file(os.path.join(cursor_dir, "mcp.json"), abs_entry, ".cursor/mcp.json", say):
            say("mcp: .cursor/mcp.json")


def _skill_markdown():
    for candidate in (os.path.join(ADDON, "SKILL.md"), os.path.join(os.path.dirname(os.path.dirname(ADDON)), "SKILL.md")):
        if os.path.isfile(candidate):
            with open(candidate, encoding="utf-8") as f:
                return f.read()
    import handwave
    front = ("---\nname: handwave\ndescription: Work with handwave.gd, the in-game debug overlay for Godot 4. Use when the "
             "user has pinned notes in their running game, mentions F2 pins, .handwave/, annotations.json, "
             "handwave_patch.json or a ticket bundle, asks you to fix or move or light something they pointed at in "
             "the game, or asks you to adapt handwave.gd to their project.\n---\n\n")
    return front + handwave.SKILL


def write_skill(target, say):
    """Install the handwave operating manual into <target>/.agents/skills/handwave/SKILL.md (following symlinks)."""
    skill_dir = os.path.join(target, ".agents", "skills", "handwave")
    os.makedirs(skill_dir, exist_ok=True)
    dest = os.path.join(skill_dir, "SKILL.md")
    text = _skill_markdown()
    if os.path.isfile(dest):
        try:
            with open(dest, encoding="utf-8") as f:
                if f.read() == text:
                    say("skill: .agents/skills/handwave/SKILL.md is already current")
                    return
        except OSError:
            pass
    with open(dest, "w", encoding="utf-8") as f:
        f.write(text)
    say("skill: .agents/skills/handwave/SKILL.md")


def same(a, b):
    return os.path.exists(a) and os.path.exists(b) and os.path.realpath(a) == os.path.realpath(b)


def install(target, mode="copy", autoload="project", slug="", out=print, mcp=False, skill=False, agents=False, out_dir=""):
    """Returns 0, or exits with what is wrong."""
    if agents:
        mcp = True
        skill = True
    def say(words):
        out(f"  {words}")

    if not os.path.isdir(target):
        sys.exit(f"handwave.gd -> {target}: no such folder" if False else f"handwave.py init: no such folder: {target}")
    target = os.path.abspath(target)
    project_file = os.path.join(target, "project.godot")
    if not os.path.isfile(project_file):
        sys.exit(f"handwave.py init: {target} is no Godot project (no project.godot). Name the project's folder, or run this inside it.")
    if slug and not SLUG_RE.match(slug):
        sys.exit(f"handwave.py init: --scaffold-adapter takes a slug of a-z, 0-9 and _ (it becomes a folder and a file name), got {slug!r}")
    out(f"handwave.gd -> {target}")

    # 1. the addon
    dest = os.path.join(target, "addons", "handwave_gd")
    os.makedirs(os.path.join(target, "addons"), exist_ok=True)
    if same(os.path.join(target, "addons"), os.path.dirname(ADDON)) or (same(dest, ADDON) and not os.path.islink(dest)):
        say("addon: addons/handwave_gd is in this project already, nothing to copy")
    elif mode == "link":
        if os.path.islink(dest):
            os.unlink(dest)
        elif os.path.isdir(dest):
            shutil.rmtree(dest)
        try:
            os.symlink(ADDON, dest, target_is_directory=True)
        except OSError as e:
            sys.exit(f"handwave.py init: could not make the symlink ({e}). Run it again with --copy.")
        say(f"addon: addons/handwave_gd -> {ADDON} (a symlink)")
    else:
        if os.path.islink(dest):
            os.unlink(dest)
        elif os.path.isdir(dest):
            shutil.rmtree(dest)
        shutil.copytree(ADDON, dest, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        say("addon: addons/handwave_gd (a copy)")

    # 2. the output folder, kept out of git and out of the editor's import
    os.makedirs(os.path.join(target, ".handwave"), exist_ok=True)
    ignore = os.path.join(target, ".handwave", ".gdignore")
    if not os.path.exists(ignore):
        open(ignore, "w", encoding="utf-8").close()
    ignore_line(os.path.join(target, ".gitignore"), ".handwave/", say)

    # 3. the autoload, and with it the editor plugin that strips the addon from a release export
    if autoload == "override":
        ini_set(os.path.join(target, "override.cfg"), "autoload", "Handwave", AUTOLOAD_VALUE)
        ignore_line(os.path.join(target, ".gitignore"), "override.cfg", say)
        say("autoload: Handwave in override.cfg (project.godot is not touched)")
        if PLUGIN not in (ini_get(project_file, "editor_plugins", "enabled") or ""):
            say("release: the editor plugin is off. Turn it on (Project Settings > Plugins) or exclude addons/handwave_gd/* from your exports")
    else:
        ini_set(project_file, "autoload", "Handwave", AUTOLOAD_VALUE)
        say("autoload: Handwave in project.godot")
        enable_plugin(project_file)
        say("plugin: handwave.gd in [editor_plugins]: a release export strips the addon")

    # 4. the project's adapter
    if slug:
        folder, name = os.path.join(target, "tools", f"handwave_{slug}"), f"{slug}_handwave_adapter.gd"
        os.makedirs(folder, exist_ok=True)
        if os.path.exists(os.path.join(folder, name)):
            say(f"adapter: tools/handwave_{slug}/{name} is there already, left as it is")
        else:
            with open(os.path.join(folder, name), "w", encoding="utf-8") as f:
                f.write(ADAPTER.format(slug=slug))
            say(f"adapter: tools/handwave_{slug}/{name}")
        ini_set(project_file, "handwave", "adapter/script", f'"res://tools/handwave_{slug}/{name}"')
        say("setting: [handwave] adapter/script in project.godot")

    # 5. optional explicit output folder + MCP + agent skill
    if out_dir:
        cfg_file = os.path.join(target, "override.cfg") if autoload == "override" else project_file
        ini_set(cfg_file, "handwave", "out_dir", f'"{out_dir}"')
        say(f"setting: [handwave] out_dir in {os.path.basename(cfg_file)}")
    if skill:
        write_skill(target, say)
    if mcp:
        write_mcp(target, say, out_dir)

    out("""
Next:
  1. Run the game (a debug build) and press F2. Hover to inspect, Ctrl+Click to pin a note, F1 for help.
  2. Let your coding agent read the manual:      python3 addons/handwave_gd/cli/handwave.py --skill
  3. What the overlay sees in this project:      python3 addons/handwave_gd/cli/handwave.py --profile
  4. What can be customized for this game:       python3 addons/handwave_gd/cli/handwave.py --customize
  5. Pins and the live patch are in .handwave/ (or your adapter's OUT_DIR).
  6. Wire MCP + skill for any agent at once:     init --agents (or --mcp / --skill individually).""")
    return 0


def cmd_init(args):
    import promote  # the project the working directory is in
    autoload = "override" if args.local else args.autoload
    return install(args.project or promote.project_root(os.getcwd()), "link" if args.link else "copy", autoload,
                   args.scaffold_adapter or "", mcp=args.mcp, skill=args.skill, agents=args.agents, out_dir=args.out_dir or "")


def add_verb(sub):
    s = sub.add_parser("init", help="put the addon into a Godot 4 project and wire it (autoload, editor plugin, .handwave/)")
    s.add_argument("project", nargs="?", help="the Godot project's folder (default: the one you are in)")
    mode = s.add_mutually_exclusive_group()
    mode.add_argument("--copy", action="store_true", help="copy the addon into the project (the default)")
    mode.add_argument("--link", action="store_true", help="symlink it instead")
    s.add_argument("--local", action="store_true", help="short for --autoload=override (leaves project.godot untouched)")
    s.add_argument("--autoload", choices=["project", "override"], default="project", help="where the Handwave autoload goes (default: project.godot)")
    s.add_argument("--scaffold-adapter", default="", metavar="SLUG", help="write tools/handwave_<slug>/<slug>_handwave_adapter.gd")
    s.add_argument("--mcp", action="store_true", help="write the stdio MCP server into .mcp.json and .agents/plugins/handwave/")
    s.add_argument("--skill", action="store_true", help="write .agents/skills/handwave/SKILL.md for shell/CLI agents")
    s.add_argument("--agents", action="store_true", help="wire both agent methods (--mcp and --skill)")
    s.add_argument("--out-dir", default="", metavar="FOLDER", help="record a custom handwave folder in [handwave] out_dir")
    s.set_defaults(run=cmd_init)


if __name__ == "__main__":
    print(__doc__)

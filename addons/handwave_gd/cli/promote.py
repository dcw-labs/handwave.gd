#!/usr/bin/env python3
"""handwave.gd's builder baker: turn the live patch into edits of the builders, then drop what was baked.

patch.py changes what the open game shows now; this tells an agent what to write in a builder script so the change
is in the built scene, and takes the scene out of handwave_patch.json after the rebuild. It reads; only `clear`
writes. (A hand-authored .tscn is promoted by `handwave.py promote`, which edits the scene file through tscn.py
and hands every builder-made node to this module.)

  promote.py plan [scene]     for each patch entry: the node, the builder line that placed it, and the line to
                              write (a delete, a new Vector3 / deg_to_rad, an _omni or _put_* call). A `set` with
                              delete=true is a DELETE line: the script and the line of the call to take out; on one
                              piece of a batch (a key with #i) it is DELETE BATCH INSTANCE #i, with the call chain
  promote.py clear <scene>    copy the patch to <dir>/history/handwave_patch_rev<REV>_<slug>.json, then drop
                              <scene> from it (rev + 1, by promote.py). Run it after the rebuild: a `set` key a
                              rebuild moved is an orphan, and an `add` left in would show the thing twice
  promote.py --selftest       its own checks, in a temporary folder

A key resolves through the `metadata/src` a bake writes into its .tscn files, then through the pins in
annotations.json (a scene built at run time is in no .tscn), then through the entry's own `src` (the game writes
the builder's call chain beside each edit it makes). A key none of them knows is UNRESOLVED, with `maybe` lines:
the source lines that name the node's id, the ones at the key's place first. The folder is --dir, else $HANDWAVE_OUT, else
$STAGEHAND_OUT, else ./.handwave; --repo is the Godot project with the builders (default: the project the working
directory is in).

The recipes are the project's. <repo>/handwave_promote.json (or tools/handwave_*/promote.json) may hold:
  "scenes"        the baked .tscn files, relative to the repo (default: every .tscn that carries metadata/src)
  "source_roots"  the folders the builders are in (default: the whole project)
  "theme"         a script of colour constants, so a patch colour is written as <Class>.<NAME>
  "theme_class"   its name in code (default: its class_name)
  "helpers"       {"_helper": {"at": 2, "turn": 3, "sc": 4, "turn_deg": false, "color": 3, "energy": 4, "blocks": 5,
                  ...}}: the index of each argument of a builder helper that an edit can rewrite (`blocks`: the
                  argument a patch's `solid` sets)
  "prop_helpers"  [[regex of an asset path, "_helper", turn in degrees], ...]: the helper that loads an asset
  "write"         the line to write for a new thing, as a template: {"light": "...", "prop": "...", "scene": "...",
                  "actor": "..."} with {name} {pos} {color} {energy} {range} {shadow} {helper} {asset} {turn}
                  {scale} {blocks} {folder} {facing} {tail}

A patch `pos` is the node's origin and a _put_* helper takes the foot, so a plan moves x and z to the patch's
values and y by the difference. A change of 1 cm (0.1 degree) or less is marked [jitter <1cm?] and left out of the
EDIT line: a click on a pin nudges a node that little.
"""
import argparse
import io
import json
import math
import os
import re
import shutil
import sys
import tempfile
import time
from contextlib import redirect_stdout

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import patch  # noqa: E402  the same folder rules and atomic writes
import tscn  # noqa: E402  a value as a .tscn writes it

CONFIG_FILE = "handwave_promote.json"
SCENES = []  # the baked scenes, relative to the repo; empty: every .tscn that carries metadata/src
SOURCE_ROOTS = []  # the folders the builders are in; empty: the whole project
THEME = ""  # a script of colour constants, relative to the repo
THEME_CLASS = ""  # its name in code; empty: its class_name
JITTER_M = 0.01
JITTER_DEG = 0.1
COLOR_NEAR = 0.02  # per channel, 0..1
# helper -> index of each argument an edit can rewrite; turn_deg: the helper takes degrees
HELPERS = {
    "_put_model": {"at": 2, "turn": 3, "sc": 4, "blocks": 5},
    "_put_prefab": {"at": 2, "turn": 3, "sc": 4, "blocks": 5, "turn_deg": True},
    "_put_npc": {"at": 3, "blocks": 5}, "_box": {"at": 3},
    "_omni": {"at": 2, "color": 3, "energy": 4, "range": 5, "shadow": 6},
}
PROP_HELPERS = []  # (regex of an asset path, the builder helper that loads it, turn in degrees); none: _put_scene
WRITE = {  # the line a plan writes for a new thing; a project's own in the config's "write"
    "light": '_omni(lts, "{name}", {pos}, {color}, {energy}, {range}, {shadow})',
    "prop": '{helper}(props, "{name}", {pos}, {turn}, {scale}, {blocks})',
    "scene": '_put_scene(props, "{name}", "{asset}", {pos}, {turn}, {scale}, true, false)',
    "actor": '_put_npc(npcs, "{name}", "{folder}", {pos}, "{facing}", true{tail})',
}
_DEFAULTS = {"HELPERS": dict(HELPERS), "WRITE": dict(WRITE)}
_theme_class = ""  # the class_name read from the theme file


def project_root(start=None):
    """The Godot project the working directory is in (the nearest project.godot going up), else the project this
    file is installed in (addons/handwave_gd/cli/ under its root)."""
    at = os.path.abspath(start or os.getcwd())
    while True:
        if os.path.exists(os.path.join(at, "project.godot")):
            return at
        up = os.path.dirname(at)
        if up == at:
            break
        at = up
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))


REPO = project_root()


def skip_dirs(dirs):
    """os.walk: not into hidden folders, the addons, or a folder with a .gdignore."""
    dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d != "addons")


def config_path(repo):
    path = os.path.join(repo, CONFIG_FILE)
    if os.path.exists(path):
        return path
    tools = os.path.join(repo, "tools")
    for name in sorted(os.listdir(tools)) if os.path.isdir(tools) else []:
        path = os.path.join(tools, name, "promote.json")
        if name.startswith("handwave") and os.path.exists(path):
            return path
    return None


def load_config(repo):
    """The project's recipes into this module's tables (the defaults where the file, or a field, is missing).
    Returns the file read, or None."""
    global SCENES, SOURCE_ROOTS, THEME, THEME_CLASS, HELPERS, PROP_HELPERS, WRITE
    SCENES, SOURCE_ROOTS, THEME, THEME_CLASS, PROP_HELPERS = [], [], "", "", []
    HELPERS = dict(_DEFAULTS["HELPERS"])
    WRITE = dict(_DEFAULTS["WRITE"])
    _files.pop(repo, None)
    _baked.pop(repo, None)
    _lines.clear()
    path = config_path(repo)
    if path is None:
        return None
    with open(path, encoding="utf-8") as f:
        cfg = json.load(f)
    SCENES = [str(p) for p in cfg.get("scenes", [])]
    SOURCE_ROOTS = [str(p) for p in cfg.get("source_roots", [])]
    THEME = str(cfg.get("theme", ""))
    THEME_CLASS = str(cfg.get("theme_class", ""))
    HELPERS.update({str(k): dict(v) for k, v in (cfg.get("helpers") or {}).items()})
    PROP_HELPERS = [(re.compile(str(row[0])), str(row[1]), bool(row[2]) if len(row) > 2 else False)
                    for row in cfg.get("prop_helpers", [])]
    WRITE.update({str(k): str(v) for k, v in (cfg.get("write") or {}).items()})
    return path

ACTOR_RE = re.compile(r"/([^/]+)/anim/[^/]+\.png$")  # an HD-2D figure's art: <folder>/anim/idle_<facing>.png

NODE_RE = re.compile(r'^\[node name="([^"]+)"(.*)\]\s*$')
PARENT_RE = re.compile(r' parent="([^"]*)"')
XFORM_RE = re.compile(r"^transform = Transform3D\(([^)]*)\)")
PAIR_RE = re.compile(r'&?"(\w+)": "([^"]*)"')
CONST_RE = re.compile(r"^const (\w+)\s*(?::\s*Color\s*)?:?=\s*(.+?)\s*(?:#.*)?$")


# --- numbers

def num(v):
    """A GDScript float literal: 3 decimals at most, always with a point."""
    s = f"{float(v):.3f}".rstrip("0")
    if s.endswith("."):
        s += "0"
    return "0.0" if s in ("-0.0", "0.0") else s


def vec(p):
    return f"Vector3({num(p[0])}, {num(p[1])}, {num(p[2])})"


def is_jitter(delta, limit):
    """A change too small to be meant: up to and with the limit (a foot 1 cm under the floor is a click, not a choice)."""
    return 0.0 < abs(delta) <= limit + 1e-9


def angle_diff(a, b):
    return (a - b + 180.0) % 360.0 - 180.0


# --- the baked scenes and the pins

def parse_tscn(path, rel):
    """The tagged nodes of a baked scene: [{key, at, fn, cat, id, asset, place, node, file, root, origin, yaw, scale}]."""
    out = []
    root = ""
    cur = None
    in_src = False
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            m = NODE_RE.match(line)
            if m:
                parent = PARENT_RE.search(m.group(2))
                if parent is None:
                    root = m.group(1)
                where = m.group(1) if parent is None or parent.group(1) == "." else f"{parent.group(1)}/{m.group(1)}"
                cur = {"node": where, "file": rel, "root": root, "origin": None, "yaw": None, "scale": None}
                in_src = False
                continue
            if cur is None:
                continue
            if line.startswith("["):  # a resource or a connection: no node to tag
                cur = None
                continue
            m = XFORM_RE.match(line)
            if m:
                t = [float(x) for x in m.group(1).split(",")]
                if len(t) == 12:  # rows of the basis, then the origin
                    cur["origin"] = t[9:12]
                    cur["yaw"] = math.degrees(math.atan2(t[2], t[0]))
                    cur["scale"] = math.sqrt(t[0] ** 2 + t[3] ** 2 + t[6] ** 2)
                continue
            if line.startswith("metadata/src = {"):
                in_src = True
                cur["src"] = {}
            if in_src:
                for name, value in PAIR_RE.findall(line):
                    cur["src"][name] = value
                if line.rstrip().endswith("}"):
                    in_src = False
                    if "key" in cur["src"]:
                        entry = dict(cur)
                        entry.update(entry.pop("src"))
                        if entry["origin"] is None:
                            entry["origin"], entry["yaw"], entry["scale"] = [0.0, 0.0, 0.0], 0.0, 1.0
                        out.append(entry)
    return out


_baked = {}


def baked_scenes(repo):
    """The .tscn files a bake wrote: the config's list, else every scene in the project that carries metadata/src."""
    if SCENES:
        return SCENES
    if repo not in _baked:
        found = []
        for folder, dirs, names in os.walk(repo):
            skip_dirs(dirs)
            for n in sorted(names):
                if not n.endswith(".tscn"):
                    continue
                try:
                    with open(os.path.join(folder, n), encoding="utf-8") as f:
                        if "\nmetadata/src = {" in f.read():
                            found.append(os.path.relpath(os.path.join(folder, n), repo))
                except (OSError, UnicodeDecodeError):
                    pass
        _baked[repo] = found
    return _baked[repo]


def build_index(repo, folder):
    """key -> the places it is known from, baked scenes first, then pins."""
    index = {}
    for rel in baked_scenes(repo):
        path = os.path.join(repo, rel)
        if os.path.exists(path):
            for entry in parse_tscn(path, rel):
                index.setdefault(entry["key"], []).append(entry)
    pins = patch.read(os.path.join(folder, "annotations.json"), {"pins": []})
    for pin in pins.get("pins", []):
        hit = pin.get("hit") or {}
        src = hit.get("src") or {}
        if not src.get("key"):
            continue
        xf = hit.get("node_transform") or {}
        rot = xf.get("rotation_deg") or [0.0, 0.0, 0.0]
        scale = xf.get("scale") or [1.0, 1.0, 1.0]
        entry = {k: src[k] for k in ("key", "at", "fn", "cat", "id", "asset", "place") if k in src}
        entry.update({"node": hit.get("path", ""), "file": f"annotations.json pin #{pin.get('id')}", "root": "",
                      "pin_scene": (pin.get("scene") or {}).get("key", ""), "origin": xf.get("origin"),
                      "yaw": float(rot[1]), "scale": float(scale[0])})
        index.setdefault(entry["key"], []).append(entry)
    return index


def resolve(index, scene, key):
    """The best record for a patch key in a scene, or None. `#i` (an element of a batch) is not part of the node's key."""
    found = index.get(key.split("#")[0], [])
    root, _, place = scene.partition("/")
    for want in (lambda e: e["root"] == root and (not place or e.get("place", "") == place.lower()),
                 lambda e: e["root"] == root,
                 lambda e: e.get("pin_scene") == scene):
        for entry in found:
            if want(entry):
                return entry
    return None


def key_parts(key):
    """(cat, id, [x, y, z] or None) of "scope:cat:id@x,y,z~n#i"."""
    head, _, _tail = key.split("#")[0].rpartition("@")
    cat, _, ident = (head or key.split("#")[0]).rpartition(":")
    return cat, ident, patch.key_pos(key)


def from_src(key, fields):
    """A record for a key from its own patch entry: the game writes `src` ({at, fn}) beside each edit it makes."""
    src = fields.get("src") if isinstance(fields, dict) else None
    if not isinstance(src, dict) or not src.get("at"):
        return None
    cat, ident, pos = key_parts(key)
    return {"key": key.split("#")[0], "at": str(src["at"]), "fn": str(src.get("fn", "?")), "cat": cat, "id": ident, "asset": "-",
            "node": "(built at run time)", "file": "the patch entry's src", "root": "", "origin": pos, "yaw": None, "scale": None}


def same_kind(index, scene, key):
    """Keys of the same cat:id in the scene's file: where a moved node may have gone."""
    want = key.split("@")[0]
    root = scene.partition("/")[0]
    return sorted(k for k, found in index.items() if k.split("@")[0] == want and any(e["root"] == root for e in found))


# --- the builder's source

_files = {}


def find_source(repo, name):
    """The path, relative to the repo, of a builder script named in `at`."""
    if not _files.get(repo):
        table = {}
        for top in SOURCE_ROOTS or [""]:
            for folder, dirs, names in os.walk(os.path.join(repo, top)):
                skip_dirs(dirs)
                for n in sorted(names):
                    if n.endswith(".gd"):
                        table.setdefault(n, os.path.relpath(os.path.join(folder, n), repo))
        _files[repo] = table
    return _files[repo].get(name)


def places(text, entry):
    """True when a source line is the call that built this node: it names the node's id, and the x and z it gives as
    numbers are where the bake put the node."""
    if f'"{entry.get("id", "")}"' not in text:
        return False
    call = split_call(text)
    origin = entry.get("origin")
    if call is None or origin is None or "at" not in HELPERS[call[0]] or len(call[1]) <= HELPERS[call[0]]["at"]:
        return True
    parts = vector_parts(call[1][HELPERS[call[0]]["at"]])
    for i in (0, 2):
        try:
            if parts and abs(float(parts[i]) - origin[i]) > 0.006:
                return False
        except ValueError:
            pass  # an expression (a loop's variable): nothing to compare
    return True


_lines = {}


def source_lines(repo, rel):
    if (repo, rel) not in _lines:
        with open(os.path.join(repo, rel), encoding="utf-8") as f:
            _lines[(repo, rel)] = f.read().split("\n")
    return _lines[(repo, rel)]


def chain(repo, at):
    """Each frame of a call chain ("file.gd:12<8<other.gd:3"), outermost first: [(file, line number, the line)]."""
    out = []
    name = ""
    for part in str(at).split("<"):
        if ":" in part:
            name, _, part = part.partition(":")
        rel = find_source(repo, name) if name.endswith(".gd") else None
        text = ""
        if rel is not None and part.isdigit():
            lines = source_lines(repo, rel)
            text = lines[int(part) - 1].strip() if 0 < int(part) <= len(lines) else ""
        out.append((rel or name or "?", int(part) if part.isdigit() else 0, text))
    return out


def say_chain(repo, entry, say):
    """The whole call chain of a node, one frame a line: the outermost frame may be a dispatcher, and a batch's piece
    is named by none of them, so the reader picks the frame to edit."""
    frames = chain(repo, entry.get("at", ""))
    if len(frames) < 2:
        return
    for i, (rel, line_no, text) in enumerate(frames):
        say(f"      {'chain' if i == 0 else '     '} {rel}:{line_no}   {text[:150]}")


def candidates(repo, key, most=4):
    """Where a key no bake and no pin knows may be built: the source lines that name its id in quotes, the ones that
    also hold the key's x and z as numbers first. [(file, line number, the line, how many of x and z it holds)]."""
    _cat, ident, pos = key_parts(key)
    if not ident:
        return []
    find_source(repo, "")  # fills the table of scripts
    found = []
    for rel in sorted(set(_files.get(repo, {}).values())):
        for i, text in enumerate(source_lines(repo, rel)):
            if f'"{ident}"' not in text or text.lstrip().startswith("#"):
                continue
            numbers = [float(n) for n in re.findall(r"-?\d+\.\d+|-?\d+", text.split("#")[0])]
            # a key at the origin (a batch) has no place to look for: a 0 on a line says nothing
            score = sum(1 for axis in (0, 2) if pos and abs(pos[axis]) > 0.006 and any(abs(n - pos[axis]) <= 0.006 for n in numbers))
            found.append((rel, i + 1, text.strip(), score))
    found.sort(key=lambda row: -row[3])
    placed = [row for row in found if row[3] > 0]  # a line at the key's place says more than every line that names the id
    return (placed or found[:3])[:most]


def say_unresolved(repo, index, scene, key, say):
    near = same_kind(index, scene, key)
    if near:
        say(f"      same kind here: {', '.join(near[:6])}")
    for rel, line_no, text, score in candidates(repo, key):
        say(f"      maybe {rel}:{line_no}   {text[:150]}   [{('x and z' if score == 2 else 'x or z') + ' of the key are on this line' if score else 'names the id only'}]")


def call_site(repo, entry):
    """(file, line number, text, note) of the builder call that placed a node: the first frame of `at`, outermost
    first, whose line names the node's id (the outermost frames of a deep chain only pass the build on); with no id,
    or no frame that names it, the outermost frame. The line number is the bake's. When the builder was edited
    since, the call is found again by its id and its place; when no line builds the node any more, the text is empty
    and the note says so."""
    at = entry.get("at", "")
    first = at.split("<")[0]
    name, _, line_no = first.partition(":")
    rel = find_source(repo, name) if name.endswith(".gd") else None
    if rel is None or not line_no.isdigit():
        return (first or "?", 0, "", "")
    lines = source_lines(repo, rel)
    n = int(line_no)
    text = lines[n - 1] if 0 < n <= len(lines) else ""
    if places(text, entry):
        return (rel, n, text, "")
    frames = chain(repo, at)
    for f_rel, f_line, _text in frames[1:]:
        if f_line and f_rel.endswith(".gd") and os.path.exists(os.path.join(repo, f_rel)):
            f_lines = source_lines(repo, f_rel)
            raw = f_lines[f_line - 1] if f_line <= len(f_lines) else ""
            if entry.get("id") and places(raw, entry):
                return (f_rel, f_line, raw, "")
    if not entry.get("id"):  # a box, a batch: no line names it, and the chain below is the answer
        return (rel, n, text, "")
    hits = [i + 1 for i, l in enumerate(lines) if places(l, entry)]
    if len(hits) == 1:
        return (rel, hits[0], lines[hits[0] - 1], f"[moved: the bake saw line {line_no}; bake again to refresh the line numbers]")
    return (rel, n, "", f"[stale: line {line_no} no longer builds this node ({len(hits)} lines could). The builder changed "
            "after the bake: bake again, then plan]")


def split_call(text):
    """(helper, [args], start, end) of the first helper call in a source line, or None. start..end spans the arguments."""
    m = next((c for c in re.finditer(r"\b(\w+)\(", text) if c.group(1) in HELPERS), None)
    if not m:
        return None
    args, depth, start, quote = [], 0, m.end(), ""
    for i in range(m.end(), len(text)):
        c = text[i]
        if quote:
            quote = "" if c == quote else quote
        elif c in "\"'":
            quote = c
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                args.append(text[start:i].strip())
                return (m.group(1), args, m.end(), i)
            depth -= 1
        elif c == "," and depth == 0:
            args.append(text[start:i].strip())
            start = i + 1
    return None


def vector_parts(arg):
    m = re.fullmatch(r"Vector3\((.*)\)", arg.strip())
    if not m:
        return None
    parts = [p.strip() for p in m.group(1).split(",")]
    return parts if len(parts) == 3 else None


def shift_y(old, dy):
    """The old y argument moved by dy: a literal is added up, an expression keeps its words."""
    try:
        return num(float(old) + dy)
    except ValueError:
        return f"{old} {'+' if dy >= 0 else '-'} {num(abs(dy))}"


# --- theme colours

def theme_colors(repo):
    """The theme script's colour constants: name -> (r, g, b). {} when the project names no theme."""
    global _theme_class
    path = os.path.join(repo, THEME)
    _theme_class = THEME_CLASS
    if not THEME or not os.path.exists(path):
        return {}
    out, alias = {}, {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            named = re.match(r"^class_name\s+(\w+)", line)
            if named and not _theme_class:
                _theme_class = named.group(1)
            m = CONST_RE.match(line)
            if not m:
                continue
            name, value = m.group(1), m.group(2)
            c = re.match(r"Color8\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)", value)
            if c:
                out[name] = tuple(int(x) / 255.0 for x in c.groups())
                continue
            c = re.match(r"Color\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)", value)
            if c:
                out[name] = tuple(float(x) for x in c.groups())
                continue
            c = re.match(r"Color(?:\.html)?\(\s*\"#?([0-9a-fA-F]{6})", value)
            if c:
                out[name] = hex_rgb(c.group(1))
            elif re.fullmatch(r"[A-Z][A-Z0-9_]*", value):
                alias[name] = value
    for name, target in alias.items():
        if target in out:
            out.setdefault(name, out[target])
    return out


def hex_rgb(text):
    h = text.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def color_hint(colors, text):
    """'<Theme>.NAME' for a colour a theme constant is close to; else the nearest, with a word that it is not close.
    With no theme, the colour as it is."""
    try:
        rgb = hex_rgb(text)
    except (ValueError, IndexError):
        return f"? ({text!r} is no #rrggbb)"
    if not colors:
        return f"Color.html(\"{text}\")"
    theme = _theme_class or "Theme"
    best, best_d = "", 9.0
    for name, c in colors.items():
        d = max(abs(a - b) for a, b in zip(rgb, c))
        if d < best_d:
            best, best_d = name, d
    if best and best_d <= COLOR_NEAR:
        return f"{theme}.{best}"
    return f"Color.html(\"{text}\")  # [no theme colour: nearest {theme}.{best}, off by {best_d:.2f}]"


# --- plan

def plan_set(repo, index, colors, scene, key, fields, say):
    entry = resolve(index, scene, key) or from_src(key, fields)
    say(f"  SET {key}")
    if fields.get("delete") is True or ("#" in key and fields.get("hidden") is True):
        plan_delete(repo, index, scene, key, entry, fields, say)
        return
    pos2, rot2, sc2 = fields.get("pos"), fields.get("rot_deg"), fields.get("scale")
    if (isinstance(pos2, list) and len(pos2) == 2) or isinstance(rot2, (int, float)) or (isinstance(sc2, list) and len(sc2) == 2):
        say("      NOTE  a 2D or UI node: the builder plan knows the 3D helpers only. `handwave.py promote --apply` writes it into a .tscn;")
        say(f"            in a script, set position, rotation_degrees and scale by hand: {json.dumps(fields)}")
        return
    if entry is None:
        say("      UNRESOLVED: no baked node, no pin and no src in the entry has this key (a builder moved it, or the scene is built at run time).")
        say_unresolved(repo, index, scene, key, say)
        say(f"      values: {json.dumps(fields)}")
        return
    rel, line_no, text, moved = call_site(repo, entry)
    site = f"{rel}:{line_no}" if line_no else rel
    say(f"      node  {entry['node']}   ({entry['file']})")
    say(f"      at    {site}   fn {entry.get('fn', '?')}   asset {entry.get('asset', '-')}")
    if moved:
        say(f"      {moved}")
    if text.strip():
        say(f"      now   {text.strip()}")
    say_chain(repo, entry, say)
    if "#" in key:
        say(f"      NOTE  this is piece #{key.split('#')[1]} of a batch (a MultiMesh): the call above builds the whole batch. Its own place and size "
            f"are in the list that call is given, piece {key.split('#')[1]} counted from 0")
    if fields.get("hidden") is True:
        say(f"      DELETE builder call at {site}" if text.strip() or not moved else "      DELETE: the call is already gone, or moved")
        rest = sorted(k for k in fields if k not in ("hidden", "note"))
        if rest:
            say(f"      (its other fields do not matter once it is gone: {', '.join(rest)})")
        return
    call = split_call(text) if text else None
    args = list(call[1]) if call else []
    slots = HELPERS[call[0]] if call else {}
    changed = False
    notes = []

    if isinstance(fields.get("pos"), list):
        pos = [float(v) for v in fields["pos"]]
        was = entry.get("origin") or [float(v) for v in key.split("@")[1].split("#")[0].split(",")]
        delta = [pos[i] - was[i] for i in range(3)]
        tags = ["xyz"[i] for i in range(3) if is_jitter(delta[i], JITTER_M)]
        real = [i for i in range(3) if delta[i] != 0.0 and not is_jitter(delta[i], JITTER_M)]
        hint = f"   [jitter <1cm? {','.join(tags)} left as built]" if tags else ""
        if not real:
            say(f"      pos   {vec(pos)}   (was {vec(was)}){hint or '   [no change]'}: SKIP")
        else:
            say(f"      pos   {vec(pos)}   (was {vec(was)}){hint}")
            parts = vector_parts(args[slots["at"]]) if "at" in slots and len(args) > slots["at"] else None
            if parts:
                for i in real:
                    parts[i] = shift_y(parts[i], delta[i]) if i == 1 else num(pos[i])
                args[slots["at"]] = f"Vector3({', '.join(parts)})"
                changed = True
            elif text:
                notes.append("the call's position is not a Vector3(...) literal here: write the pos by hand")

    if isinstance(fields.get("rot_deg"), list):
        rot = [float(v) for v in fields["rot_deg"]]
        yaw = rot[1]
        was_yaw = entry.get("yaw")
        if abs(rot[0]) > JITTER_DEG or abs(rot[2]) > JITTER_DEG:
            notes.append(f"pitch {num(rot[0])} and roll {num(rot[2])} degrees: the helpers turn about y only, set inst.rotation_degrees by hand")
        if was_yaw is not None and abs(angle_diff(yaw, was_yaw)) <= JITTER_DEG:
            say(f"      rot   deg_to_rad({yaw:.2f})   (was {was_yaw:.2f} deg)   [jitter <0.1 deg? left as built]: SKIP")
        else:
            was_text = f"   (was {was_yaw:.2f} deg)" if was_yaw is not None else ""
            say(f"      rot   deg_to_rad({yaw:.2f}){was_text}")
            if "turn" in slots and len(args) > slots["turn"]:
                args[slots["turn"]] = f"{yaw:.2f}" if slots.get("turn_deg") else f"deg_to_rad({yaw:.2f})"
                changed = True
            elif call:
                notes.append(f"{call[0]} takes no turn: set rotation.y = deg_to_rad({yaw:.2f}) on the node it returns")

    if fields.get("scale") is not None:
        sc = fields["scale"]
        sc = [float(v) for v in sc] if isinstance(sc, list) else [float(sc)] * 3
        was_sc = entry.get("scale")
        if max(sc) - min(sc) > 0.001:
            say(f"      scale {vec(sc)}")
            notes.append("not one number: the helpers scale all three axes alike, set inst.scale by hand")
        elif was_sc is not None and abs(sc[0] - was_sc) < 0.001:
            say(f"      scale {num(sc[0])}   [no change]: SKIP")
        else:
            say(f"      scale {num(sc[0])}" + (f"   (was {num(was_sc)})" if was_sc is not None else ""))
            if "sc" in slots and len(args) > slots["sc"]:
                args[slots["sc"]] = num(sc[0])
                changed = True
            elif call:
                notes.append(f"{call[0]} takes no scale")

    for field, slot, show in (("energy", "energy", num), ("range", "range", num),
                              ("shadow", "shadow", lambda v: "true" if v else "false"),
                              ("color", "color", lambda v: color_hint(colors, str(v)))):
        if fields.get(field) is None:
            continue
        value = show(fields[field])
        say(f"      {field:<5} {value}")
        if slot in slots and len(args) > slots[slot]:
            args[slots[slot]] = value.split("  #")[0]
            changed = True
            if "  #" in value:
                notes.append(value.split("  # ")[1])
    if fields.get("attenuation") is not None:
        say(f"      atten {num(fields['attenuation'])}")
        if abs(float(fields["attenuation"]) - 1.48) > 0.005:
            notes.append(f"_omni sets omni_attenuation to 1.48: set .omni_attenuation = {num(fields['attenuation'])} on the light it returns")
    if any(fields.get(f) is not None for f in ("flicker", "flicker_hz", "flicker_style")):
        notes.append(flicker_note(fields))
    if fields.get("modulate") is not None:
        say(f"      tint  {fields['modulate']}")
        notes.append(f"set .modulate = Color(\"{fields['modulate']}\") on the node it returns")
    if fields.get("solid") is not None:
        want = "true" if fields["solid"] else "false"
        say(f"      solid {want}")
        if "blocks" in slots and len(args) > slots["blocks"]:
            args[slots["blocks"]] = want
            changed = True
        else:
            notes.append(solid_note(fields, call[0] if call else ""))
    notes += wire_notes(fields)
    if fields.get("hidden") is False:
        notes.append("hidden=false: the node shows, as built; nothing to bake")
    if fields.get("note"):
        say(f"      note  {fields['note']}")

    if changed and call:
        indent = text[:len(text) - len(text.lstrip())]
        new_line = text[:call[2]] + ", ".join(args) + text[call[3]:]
        say(f"      EDIT  {site}")
        say(f"            {indent}{new_line.strip()}")
    for note in notes:
        say(f"      NOTE  {note}")


def solid_note(fields, helper=""):
    """What a builder does for `solid`: the collider to add, or to take away."""
    if not fields.get("solid"):
        return "solid=false: the player walks through it. Take its collider (or its walk blocker) out where it is built" + (f"; {helper} has no `blocks` argument in the recipes" if helper else "")
    box = fields.get("solid_box")
    size = f"size {vec(box[3:])}, its middle at {vec(box[:3])} in the node's own space" if isinstance(box, list) and len(box) == 6 else "the size of its meshes"
    return (f"solid=true: give the node a collider: a StaticBody3D with one CollisionShape3D, a BoxShape3D ({size}); or what the game's own "
            "walkers read (a `blocks` argument, a blocker group). Name the helper's argument in the recipes (\"helpers\": {\"_helper\": {\"blocks\": n}}) "
            "and this plan writes it")


def plan_delete(repo, index, scene, key, entry, fields, say):
    """A `set` with delete=true on a builder-made node: the call to take out, as script:line and the line itself. One
    piece of a batch (a key with #i; hidden=true on it too): DELETE BATCH INSTANCE #i, with the batch's call chain."""
    piece = key.split("#")[1] if "#" in key else None
    if entry is None:
        say(f"      DELETE{' BATCH INSTANCE #' + piece if piece is not None else ''}  UNRESOLVED: no baked node, no pin and no src in the entry has this key "
            "(a builder moved it, or the scene is built at run time).")
        say_unresolved(repo, index, scene, key, say)
        if piece is not None:
            say("      NOTE  a batch that stands on the origin has the key of every other one (batch:<id>@0.00,0.00,0.00~n, n in tree order): pin the "
                "piece in the game (Ctrl+Click), and its pin gives this plan the call chain")
        return
    rel, line_no, text, moved = call_site(repo, entry)
    site = f"{rel}:{line_no}" if line_no else rel
    say(f"      node  {entry['node']}   ({entry['file']})")
    say(f"      at    {site}   fn {entry.get('fn', '?')}   asset {entry.get('asset', '-')}")
    if moved:
        say(f"      {moved}")
    if text.strip():
        say(f"      now   {text.strip()}")
    say_chain(repo, entry, say)
    if piece is not None:
        say(f"      DELETE BATCH INSTANCE #{piece}   {site}   take piece {piece} (counted from 0) out of the list this chain batches: "
            "the other pieces of the batch stay")
        say("      NOTE  the chain reads outermost first: the first line is the call in the scene's own function, the last is where the "
            "MultiMesh was added. A helper that builds one piece (a pier, a spire) is deleted by its own call; a list of boxes loses one row")
    elif text.strip():
        say(f"      DELETE  {site}   remove this call: the node is deleted")
        say("      NOTE  a call in a loop or a helper that places more than one thing: remove this one only (its key is its place)")
    else:
        say("      DELETE  the call is already gone, or moved: find it by the node's name and place")
    rest = sorted(k for k in fields if k not in ("delete", "note", "src", "hidden" if piece is not None else "delete"))
    if rest:
        say(f"      (its other fields do not matter once it is gone: {', '.join(rest)})")
    if fields.get("note"):
        say(f"      note  {fields['note']}")


def wire_notes(fields):
    """What a builder does for a node's behaviour and path: the two metas the overlay shows (and a game reads)."""
    notes = []
    if fields.get("behaviors"):
        notes.append(f"behaviour: set_meta(&\"handwave_behavior\", {tscn.variant(fields['behaviors'])}) on the node, or set the properties your own script has for it")
    if fields.get("waypoints"):
        points = ", ".join(vec(p) for p in fields["waypoints"])
        notes.append(f"path: set_meta(&\"handwave_waypoints\", [{points}]) on the node (world points), or feed them to your own patrol")
    return notes


def flicker_note(fields):
    """What a builder does for a light's flicker: the three metas the overlay drives (and a shipped game reads)."""
    metas = [f'set_meta("handwave_{f}", {json.dumps(fields[f])})' for f in ("flicker", "flicker_hz", "flicker_style") if fields.get(f) is not None]
    return "flicker: on the light it returns, " + "; ".join(metas)


def prop_helper(asset):
    for pattern, helper, degrees in PROP_HELPERS:
        m = pattern.search(asset)
        if m:
            return helper, m.group(1), degrees
    return None, os.path.splitext(os.path.basename(asset))[0], False


def plan_add(colors, entry, say):
    pos = [float(v) for v in entry.get("pos", [0.0, 0.0, 0.0])]
    ident = entry.get("id", "?")
    if entry.get("cat", "light") == "light":
        say(f"  ADD {ident} light ({entry.get('type', 'omni')}) at {vec(pos)}")
        color = color_hint(colors, str(entry.get("color", "#ffffff")))
        shadow = "true" if entry.get("shadow") else "false"
        own = WRITE["light"] != _DEFAULTS["WRITE"]["light"]  # the project's own line: the notes on _omni do not hold
        say("      WRITE " + WRITE["light"].format(name=f"Light_{ident}", pos=vec(pos), color=color.split("  #")[0],
                                               energy=num(entry.get("energy", 1.0)), range=num(entry.get("range", 5.0)), shadow=shadow))
        say("      NOTE  name it for what it lights; put it with the scene's other lights")
        if "  #" in color:
            say(f"      NOTE  {color.split('  # ')[1]}")
        if entry.get("type", "omni") != "omni":
            say("      NOTE  a spot light: build a SpotLight3D" + ("" if own else " by hand, _omni makes an OmniLight3D"))
        if own and entry.get("attenuation") is not None:
            say(f"      NOTE  attenuation {num(entry['attenuation'])}")
        elif abs(float(entry.get("attenuation", 1.48)) - 1.48) > 0.005:
            say(f"      NOTE  _omni sets omni_attenuation to 1.48: set .omni_attenuation = {num(entry['attenuation'])} on the light it returns")
        if float(entry.get("flicker") or 0.0) > 0.0:
            say(f"      NOTE  {flicker_note(entry)}")
        return
    if entry.get("cat") == "zone":
        shape = str(entry.get("zone", "box"))
        say(f"  ADD {ident} zone ({shape}) at {vec(pos)}")
        if shape == "point":
            say(f"      WRITE a Marker3D named Zone_{ident} at {vec(pos)}")
        elif shape == "sphere":
            say(f"      WRITE an Area3D named Zone_{ident} at {vec(pos)} with one CollisionShape3D: a SphereShape3D, radius {num(entry.get('radius', 1.0))}")
        else:
            size = [float(v) for v in entry.get("zone_size", [2.0, 2.0, 2.0])]
            say(f"      WRITE an Area3D named Zone_{ident} at {vec(pos)} with one CollisionShape3D: a BoxShape3D, size {vec(size)}, "
                f"lifted {num(size[1] * 0.5)} so the box stands on that point")
        for note in wire_notes(entry):
            say(f"      NOTE  {note}")
        return
    asset = str(entry.get("asset", ""))
    if entry.get("cat") == "actor" and ACTOR_RE.search(asset):
        plan_add_actor(entry, pos, say)
        return
    helper, name, degrees = prop_helper(asset)
    rot = [float(v) for v in entry.get("rot_deg", [0.0, 0.0, 0.0])]
    sc = entry.get("scale", [1.0, 1.0, 1.0])
    sc = [float(v) for v in sc] if isinstance(sc, list) else [float(sc)] * 3
    ground = bool(entry.get("ground", False))
    say(f"  ADD {ident} {entry.get('cat', 'prop')} {asset} at {vec(pos)}" + ("   ground: true" if ground else ""))
    at = list(pos)
    notes = []
    if ground:
        if is_jitter(at[1], JITTER_M):
            notes.append(f"y {num(at[1])} is the floor the foot stands on, not a mesh origin: written as 0.0 [jitter <1cm?]; "
                         "on a raised slab use the slab's top")
            at[1] = 0.0
        else:
            notes.append(f"ground: true: y = {num(at[1])} is the floor y under the foot; the helper lifts the mesh onto it")
    else:
        notes.append(f"ground: false: y = {num(at[1])} is the mesh origin, and a _put_* helper puts the mesh's lowest point at y: "
                     "check the height in a capture")
    turn = f"{rot[1]:.2f}" if degrees else f"deg_to_rad({rot[1]:.2f})"
    if abs(rot[0]) > JITTER_DEG or abs(rot[2]) > JITTER_DEG:
        notes.append(f"pitch {num(rot[0])} and roll {num(rot[2])} degrees: set inst.rotation_degrees by hand")
    if max(sc) - min(sc) > 0.001:
        notes.append(f"scale {vec(sc)} is not one number: set inst.scale by hand")
    kind = "prop" if helper else "scene"
    solid = entry.get("solid")
    say("      WRITE " + WRITE[kind].format(helper=helper, name=name, asset=asset, pos=vec(at), turn=turn, scale=num(sc[0]),
                                           blocks="false" if solid is False else "true"))
    if kind == "scene" and solid is not None:
        notes.append(solid_note(entry))
    if WRITE[kind] != _DEFAULTS["WRITE"][kind]:
        pass  # the project's own line: it knows its arguments
    elif helper:
        notes.append("the last argument is `blocks` (the patch's `solid`): false for a thing on a table")
    else:
        notes.append("no _put_* helper loads from this folder: _put_scene takes the full path")
    for note in notes:
        say(f"      NOTE  {note}")


def plan_add_actor(entry, pos, say):
    """An HD-2D figure + Actor placed: one _put_npc line. (A 3D actor's model goes the prop's way, through _put_scene.)"""
    asset = str(entry.get("asset", ""))
    folder = ACTOR_RE.search(asset).group(1)
    facing = str(entry.get("facing", "S"))
    name = "".join(part.capitalize() for part in re.split(r"[^A-Za-z0-9]+", str(entry.get("actor_id") or folder)) if part)
    rot = [float(v) for v in entry.get("rot_deg", [0.0, 0.0, 0.0])]
    sc = entry.get("scale", [1.0, 1.0, 1.0])
    sc = [float(v) for v in sc] if isinstance(sc, list) else [float(sc)] * 3
    say(f"  ADD {entry.get('id', '?')} actor {folder} at {vec(pos)}   facing {facing}")
    at = list(pos)
    notes = []
    if is_jitter(at[1], JITTER_M):
        if at[1] != 0.0:
            notes.append(f"y {num(at[1])} is the floor under the feet: written as 0.0 [jitter <1cm?]")
        at[1] = 0.0
    else:
        notes.append(f"y = {num(at[1])} is where the feet stand (a dais, a step): _put_npc takes it as it is")
    size = float(entry.get("sprite_scale", 1.0)) * sc[0]
    if max(sc) - min(sc) > 0.001:
        notes.append(f"scale {vec(sc)} is not one number: set the npc's scale by hand")
    tail = f", false, {num(round(size, 3))}" if abs(size - 1.0) > 0.001 else ""
    say("      WRITE " + WRITE["actor"].format(name=name, folder=folder, pos=vec(at), facing=facing, tail=tail))
    own = WRITE["actor"] != _DEFAULTS["WRITE"]["actor"]
    if not own:
        notes.append("name it for who it is; put it with the room's other _put_npc lines. true is `blocks`: the player walks round it")
    if tail and not own:
        notes.append(f"false is `hide_foot_shadow`; {num(round(size, 3))} is `scale_mult`, the sprite set's size")
    if any(abs(v) > JITTER_DEG for v in rot):
        notes.append(f"rot_deg {vec(rot)}: a figure is a billboard, it turns by its facing (\"{facing}\"), not by a rotation")
    if os.path.basename(asset) != f"idle_{facing}.png":
        notes.append(f"the set has no idle_{facing}.png: _put_npc falls back to idle_S.png")
    for note in notes:
        say(f"      NOTE  {note}")


def plan_swap(repo, index, scene, key, asset, say):
    entry = resolve(index, scene, key)
    say(f"  SWAP {key}")
    helper, name, _degrees = prop_helper(str(asset))
    if entry is None:
        say("      UNRESOLVED: no baked node and no pin has this key.")
        say_unresolved(repo, index, scene, key, say)
    else:
        rel, line_no, text, moved = call_site(repo, entry)
        say(f"      node  {entry['node']}   ({entry['file']})")
        say(f"      at    {rel}:{line_no}   fn {entry.get('fn', '?')}")
        if moved:
            say(f"      {moved}")
        if text.strip():
            say(f"      now   {text.strip()}")
        say(f"      REPLACE asset {entry.get('asset', '?')}")
    say(f"           with {asset}" + (f"   ({helper}(..., \"{name}\", ...))" if helper else ""))
    say("      NOTE  the stand-in keeps the old prop's foot, turn and height: its scale is old height / new height, "
        "so set sc to match and look at a capture")


def plan_env(env, say):
    for field, value in env.items():
        if field == "ambient_energy":
            say(f"  ENV ambient_energy = {num(value)}   WRITE the scene Environment's ambient_light_energy = {num(value)}")
        elif field == "sun_energy":
            say(f"  ENV sun_energy = {num(value)}   WRITE the first DirectionalLight3D's light_energy = {num(value)}")
        else:
            say(f"  ENV {field} = {value}")


# --- what a promotion changes for good, in plain words

def scope_at(repo, index, scene, key, fields):
    """file:line of the builder call that makes a key's node, or "" when nothing knows it."""
    entry = resolve(index, scene, key) or from_src(key, fields)
    if entry is None or not entry.get("at"):
        return ""
    rel, line_no, _text, _note = call_site(repo, entry)
    return f"{rel}:{line_no}" if line_no else str(entry["at"]).split("<")[0]


def scope_note(key, rel="", at="", new=False):
    """One sentence a person can act on: what making this entry permanent changes. `rel` is the .tscn it is written
    into ("": none), `at` the builder line that makes the node, `new` a thing the patch added. The overlay's card
    says the same about a locked node (HandwaveOverlay.promote_scope)."""
    if "#" in key:
        return f"Changes batch piece #{key.rpartition('#')[2]} only: " + (f"its batch is built at {at}, and that list is edited by you" if at
                                                                        else "its batch is built by a script, and that list is edited by you")
    if rel:
        return f"Adds a node to {rel}, wherever it is loaded" if new else f"Changes {rel} wherever it is loaded"
    if at:
        return f"Runtime-built script line {at}: edited by you, promote writes no script"
    if new:
        return "Runtime-built: a new line in the script that builds this scene, written by you"
    return "Runtime-built: no .tscn holds it and no builder line is known (pin it in the game to learn its line)"


def scope_rows(repo, index, scene, sec, rel=None, left=None):
    """[{scene, key, kind, scope_note}], one row for each entry of a scene's section. `rel` is the .tscn that promote
    writes (None: none), `left` what stays for the builder plan (tscn.promote_section's return; None: all of it)."""
    sets, adds, swaps, env = sec.get("set") or {}, sec.get("add") or [], sec.get("swap") or {}, sec.get("env") or {}
    left = left if left is not None else {"set": sets, "add": adds, "swap": swaps, "env": env}
    rows = []
    for key, fields in sets.items():
        kind = "delete" if fields.get("delete") is True else "set"
        rest = left["set"].get(key)
        if rel and rest is None:
            note = scope_note(key, rel)
        elif rel and rest is not fields:  # the node is in the file, and some of its fields have no place there
            note = f"{scope_note(key, rel)}; {', '.join(rest)} cannot be written there and go to the builder plan"
        else:
            note = scope_note(key, "", scope_at(repo, index, scene, key, fields))
        rows.append({"scene": scene, "key": key, "kind": kind, "scope_note": note})
    for entry in adds:
        in_file = bool(rel) and not any(e is entry for e in left["add"])
        rows.append({"scene": scene, "key": f"add:{entry.get('id', '?')}", "kind": "add", "scope_note": scope_note("add", rel if in_file else "", new=True)})
    for key in swaps:
        in_file = bool(rel) and key not in left["swap"]
        rows.append({"scene": scene, "key": key, "kind": "swap",
                     "scope_note": scope_note(key, rel) if in_file else scope_note(key, "", scope_at(repo, index, scene, key, sets.get(key) or {}))})
    if env:
        rows.append({"scene": scene, "key": "env", "kind": "env", "scope_note": f"Changes the environment in {rel} wherever it is loaded" if rel and not left["env"]
                     else "Runtime-built: the ambient and sun lines of the script that builds this scene, edited by you"})
    return rows


def say_scope(rows, say):
    for row in rows:
        say(f"  SCOPE {row['key']}: {row['scope_note']}")


def plan(folder, repo, scene=None, out=print):
    """Prints the plan. Returns how many entries it covers; -1 when the named scene has none."""
    doc = patch.load_patch(folder)
    load_config(repo)
    scenes = doc["scenes"]
    if scene is not None and scene not in scenes:
        out(f"no entries for {scene!r} in the patch (rev {doc.get('rev', 0)}); it has: {', '.join(scenes) or 'nothing'}")
        return -1
    index = build_index(repo, folder)
    colors = theme_colors(repo)
    total = 0
    for name, sec in scenes.items():
        if scene is not None and name != scene:
            continue
        sets, adds = sec.get("set") or {}, sec.get("add") or []
        swaps, env = sec.get("swap") or {}, sec.get("env") or {}
        count = len(sets) + len(adds) + len(swaps) + len(env)
        if count == 0:
            continue
        total += count
        out(f"{name}   (patch rev {doc.get('rev', 0)} by {doc.get('by', '?')}: set {len(sets)}, add {len(adds)}, "
            f"swap {len(swaps)}, env {len(env)})")
        wired = patch.counts(sec)
        if wired["zones"] or wired["behaviors"] or wired["paths"]:
            out(f"  WIRE  zones {wired['zones']}, behaviors {wired['behaviors']}, paths {wired['paths']}")
        say_scope(scope_rows(repo, index, name, sec), out)
        for key, fields in sets.items():
            plan_set(repo, index, colors, name, key, fields, out)
        for entry in adds:
            plan_add(colors, entry, out)
        for key, asset in swaps.items():
            plan_swap(repo, index, name, key, asset, out)
        plan_env(env, out)
        out(f"  THEN bake the scene again, look at a capture, and run: promote.py clear \"{name}\"")
    if total == 0:
        out("the patch is empty: nothing to promote")
    return total


# --- clear

def slug(scene):
    return re.sub(r"[^a-z0-9]+", "-", scene.lower()).strip("-") or "scene"


def clear(folder, scene, out=print):
    """Snapshots the patch file as it is, then drops one scene from it. Returns the snapshot's path, or None."""
    path = os.path.join(folder, "handwave_patch.json")
    doc = patch.load_patch(folder)
    if scene not in doc["scenes"]:
        out(f"no entries for {scene!r} in the patch; it has: {', '.join(doc['scenes']) or 'nothing'}")
        return None
    history = os.path.join(folder, "history")
    os.makedirs(history, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    snap = os.path.join(history, f"handwave_patch_rev{int(doc.get('rev', 0))}_{slug(scene)}.json")
    if os.path.exists(snap):  # never over an older snapshot
        snap = snap[:-5] + f"_{stamp}.json"
    shutil.copy2(path, snap)
    with open(snap, encoding="utf-8") as f:
        if scene not in json.load(f).get("scenes", {}):
            sys.exit(f"the snapshot {snap} does not hold {scene!r}: nothing was cleared")
    out(f"snapshot {snap} ({stamp})")
    del doc["scenes"][scene]
    patch.save_patch(folder, doc, "promote.py")
    return snap


# --- selftest

FIXTURE_TSCN = '''[gd_scene format=3]

[ext_resource type="PackedScene" path="res://x.gltf" id="1_a"]

[node name="SampleRooms" type="Node3D"]

[node name="Inn" type="Node3D" parent="."]

[node name="Props" type="Node3D" parent="Inn"]

[node name="Stool" type="Node3D" parent="Inn/Props" instance=ExtResource("1_a")]
transform = Transform3D(0.66, 0, 0, 0, 0.66, 0, 0, 0, 0.66, -2.82, 0, -2.02)
metadata/src = {
"asset": "res://sample/furniture/Stool.gltf",
"at": "build_rooms.gd:3<20",
"cat": "prop",
"fn": "_build_inn",
"id": "Stool",
&"key": "prop:Stool@-2.82,0.00,-2.02",
&"place": "inn"
}

[node name="Chair" type="Node3D" parent="Inn/Props" instance=ExtResource("1_a")]
transform = Transform3D(0.12368, 0, 0.64831, 0, 0.66, 0, -0.64831, 0, 0.12368, -1.26, 0, 0.72)
metadata/src = {
"asset": "res://sample/furniture/Chair.gltf",
"at": "build_rooms.gd:4<20",
"cat": "prop",
"fn": "_build_inn",
"id": "Chair",
&"key": "prop:Chair@-1.26,0.00,0.72",
&"place": "inn"
}

[node name="Lamp" type="Node3D" parent="Inn/Props" instance=ExtResource("1_a")]
transform = Transform3D(0.7, 0, 0, 0, 0.7, 0, 0, 0, 0.7, -1.82, 0.91, -2.4)
metadata/src = {
"asset": "res://sample/furniture/Lamp.gltf",
"at": "build_rooms.gd:5<20",
"cat": "prop",
"fn": "_build_inn",
"id": "Lamp",
&"key": "prop:Lamp@-1.82,0.91,-2.40",
&"place": "inn"
}

[node name="BarLamp" type="OmniLight3D" parent="Inn/Props"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -1.82, 1.38, -2.35)
light_energy = 2.6
metadata/src = {
"at": "build_rooms.gd:6<30",
"cat": "light",
"fn": "_build_inn",
"id": "BarLamp",
&"key": "light:BarLamp@-1.82,1.38,-2.35",
&"place": "inn"
}

[node name="Mayor" type="Node3D" parent="Inn/Props"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -0.95, 0, -0.52)
metadata/src = {
"asset": "res://sample/art/hd/mayor/anim/idle_SE.png",
"at": "build_rooms.gd:7<40",
"cat": "npc",
"fn": "_build_inn",
"id": "mayor",
&"key": "npc:mayor@-0.95,0.00,-0.52",
&"place": "inn"
}

[node name="Barrel" type="Node3D" parent="Inn/Props" instance=ExtResource("1_a")]
metadata/src = {
"asset": "res://sample/models/wine_barrel_01/wine_barrel_01.gltf",
"at": "build_rooms.gd:8<20",
"cat": "prop",
"fn": "_build_inn",
"id": "wine_barrel_01",
&"key": "prop:wine_barrel_01@0.00,0.00,0.00",
&"place": "inn"
}
'''

FIXTURE_BUILDER = '''extends Node
func _build_inn() -> void:
	_put_furniture(props, "Stool", Vector3(-2.82, 0.0, -2.02), 0.12, 0.66, true)
	_put_model(props, "Chair", Vector3(-1.26, 0.0, 0.72), PI * 0.44, 0.66, true)
	_put_furniture(props, "Lamp", Vector3(-1.82, bar_top - 0.008, -2.40), 0.0, 0.7, false)
	_omni(lts, "BarLamp", Vector3(-1.82, 1.38, -2.35), GameTheme.LAMP_AMBER, 2.6, 5.4, true)
	_put_npc(npcs, "Mayor", "mayor", Vector3(-0.95, 0.0, -0.52), "SE", true)
	_put_asset(props, "wine_barrel_01", Vector3(0.0, 0.0, 0.0), 0.2, 0.56, true)
'''

FIXTURE_CONFIG = {
    "scenes": ["levels/test_rooms.tscn"], "source_roots": ["tools", "game"], "theme": "game/theme.gd",
    "helpers": {name: {"at": 2, "turn": 3, "sc": 4, "blocks": 5} for name in ("_put_furniture", "_put_asset", "_put_prop")},
    "prop_helpers": [[r"/furniture/([^/]+)\.gltf$", "_put_furniture", False], [r"/models/([^/]+)/\1\.gltf$", "_put_asset", False],
                     [r"/kit/props/([^/]+)\.gltf$", "_put_prop", False], [r"/prefabs/([^/]+)\.tscn$", "_put_prefab", True]],
}

FIXTURE_THEME = '''class_name GameTheme
const BLACK_STONE := Color8(6, 9, 13)
const LAMP_AMBER := Color(1.0, 0.72, 0.36)  # gas lamps
const SUNSET_AMBER := Color(1.0, 0.46, 0.13)
const LAMP := LAMP_AMBER
'''


def selftest():
    passed, failed = 0, []

    def check(name, ok):
        nonlocal passed
        if ok:
            passed += 1
        else:
            failed.append(name)

    with tempfile.TemporaryDirectory() as tmp:
        repo, folder = os.path.join(tmp, "repo"), os.path.join(tmp, "handwave")
        for rel, text in (("levels/test_rooms.tscn", FIXTURE_TSCN), ("tools/art/build_rooms.gd", FIXTURE_BUILDER),
                          ("game/theme.gd", FIXTURE_THEME), (CONFIG_FILE, json.dumps(FIXTURE_CONFIG))):
            os.makedirs(os.path.dirname(os.path.join(repo, rel)), exist_ok=True)
            with open(os.path.join(repo, rel), "w", encoding="utf-8") as f:
                f.write(text)
        inn = {
            "set": {
                "prop:Stool@-2.82,0.00,-2.02": {"pos": [-2.82, 0.0, -2.048], "hidden": True},
                "prop:Chair@-1.26,0.00,0.72": {"pos": [-1.005, 0.0, 0.491], "rot_deg": [0.0, 87.958, 0.0]},
                "prop:Lamp@-1.82,0.91,-2.40": {"pos": [-1.5, 1.01, -2.4], "scale": [0.8, 0.8, 0.8]},
                "light:BarLamp@-1.82,1.38,-2.35": {"energy": 3.1, "range": 6.0, "color": "#ff7521", "shadow": False,
                                                    "attenuation": 1.2, "flicker": 0.4, "flicker_style": "torch"},
                "npc:mayor@-0.95,0.00,-0.52": {"pos": [-0.95, 0.007, -0.52]},
                "prop:Gone@1.00,0.00,1.00": {"pos": [2.0, 0.0, 1.0]},
            },
            "add": [
                {"id": "a1", "cat": "light", "type": "omni", "pos": [-0.825, 1.6, 0.83], "energy": 1.5, "range": 5.0,
                 "attenuation": 1.48, "color": "#ffb85c", "shadow": False},
                {"id": "a2", "cat": "prop", "asset": "res://sample/kit/props/Bag.gltf", "pos": [-4.021, -0.01, -0.599],
                 "rot_deg": [0.0, -94.588, 0.0], "scale": [0.7, 0.7, 0.7], "ground": True},
                {"id": "a3", "cat": "light", "pos": [0.0, 2.0, 0.0], "color": "#123456", "energy": 1.0, "range": 3.0},
                {"id": "a4", "cat": "actor", "actor_id": "smith", "facing": "SE", "asset": "res://sample/art/hd/smith/anim/idle_SE.png",
                 "pos": [-0.62, 0.004, -1.62], "rot_deg": [0, 0, 0], "scale": [1, 1, 1], "ground": True},
                {"id": "a5", "cat": "actor", "actor_id": "baker", "facing": "SW", "asset": "res://sample/art/baker/anim/idle_SW.png",
                 "pos": [1.54, 0.28, -2.04], "rot_deg": [0, 30.0, 0], "scale": [1, 1, 1], "ground": True, "sprite_scale": 1.8},
                {"id": "a6", "cat": "actor", "actor_id": "3d_hero", "facing": "S", "asset": "res://sample/art/actors/hero/hero.glb",
                 "pos": [0.5, 0.0, 0.5], "rot_deg": [0, 90.0, 0], "scale": [1, 1, 1], "ground": True},
            ],
            "swap": {"prop:wine_barrel_01@0.00,0.00,0.00": "res://sample/models/barrel_stove/barrel_stove.gltf"},
            "env": {"ambient_energy": 0.3, "sun_energy": 0.7},
        }
        other = {"set": {"prop:Lantern_A@3.00,0.10,4.12": {"pos": [4.4, 0.1, 3.3]}}, "add": [], "swap": {}, "env": {}}
        doc = {"version": 1, "rev": 72, "by": "handwave-runtime", "scenes": {"SampleRooms/Inn": inn, "Plaza": other}}
        patch.write(os.path.join(folder, "handwave_patch.json"), doc)
        patch.write(os.path.join(folder, "annotations.json"), {"version": 1, "pins": [{
            "id": 3, "scene": {"key": "Plaza"},
            "hit": {"path": "/root/Plaza/Lantern", "src": {"key": "prop:Lantern_A@3.00,0.10,4.12",
                                                                   "at": "bake_x.gd:12", "fn": "_plaza", "cat": "prop",
                                                                   "id": "Lantern_A"},
                    "node_transform": {"origin": [3.0, 0.1, 4.12], "rotation_deg": [0, 0, 0], "scale": [1, 1, 1]}}}]})

        buf = io.StringIO()
        with redirect_stdout(buf):
            count = plan(folder, repo, "SampleRooms/Inn")
        text = buf.getvalue()
        blocks = {b.split("\n")[0].strip(): b for b in re.split(r"\n(?=  (?:SET|ADD|SWAP|ENV|THEN) )", text)}

        def block(start):
            return next((b for head, b in blocks.items() if head.startswith(start)), "")

        check("plan counts the scene's entries", count == 15)
        said = []
        plan_set(repo, build_index(repo, folder), {}, "SampleRooms/Inn", "ui:Badge@300.00,200.00,0.00", {"pos": [320.0, 210.0], "rot_deg": 15.0}, said.append)
        check("a 2D or UI set: a note with its values, no builder edit", any("2D or UI" in line for line in said)
              and any("[320.0, 210.0]" in line for line in said) and not any("EDIT" in line for line in said))
        check("plan leaves other scenes out", "Plaza" not in text and "Lantern_A" not in text)
        said = []
        index = build_index(repo, folder)
        plan_set(repo, index, {}, "SampleRooms/Inn", "prop:Lamp@-1.82,0.91,-2.40", {"delete": True, "pos": [0.0, 0.0, 0.0]}, said.append)
        check("delete: a builder-made node is a DELETE line with the script and the line of its call, and no EDIT",
              any(line.strip().startswith("DELETE  tools/art/build_rooms.gd:5") for line in said) and any("node  Inn/Props/Lamp" in line for line in said)
              and any(line.strip().startswith("now   ") and "Lamp" in line for line in said) and not any("EDIT" in line for line in said)
              and any("do not matter once it is gone: pos" in line for line in said))
        said = []
        plan_set(repo, index, {}, "SampleRooms/Inn", "prop:Gone@1.00,0.00,1.00", {"delete": True}, said.append)
        check("delete: a key no node has is DELETE UNRESOLVED", any("DELETE  UNRESOLVED" in line for line in said))
        stool = block("SET prop:Stool")
        said = []
        plan_set(repo, index, {}, "SampleRooms/Inn", "npc:mayor@-0.95,0.00,-0.52", {"behaviors": {"role": "interact", "id": "mayor_talk", "once": True},
                                                                              "waypoints": [[1.0, 0.0, 2.0], [3.0, 0.0, 2.0]]}, said.append)
        check("wire: a builder-made node's behaviour and path are NOTE lines with the two metas to set, and no EDIT",
              any('set_meta(&"handwave_behavior", {"role": "interact", "id": "mayor_talk", "once": true})' in line for line in said)
              and any('set_meta(&"handwave_waypoints", [Vector3(1.0, 0.0, 2.0), Vector3(3.0, 0.0, 2.0)])' in line for line in said) and not any("EDIT" in line for line in said))
        said = []
        plan_add({}, {"id": "a7", "cat": "zone", "zone": "box", "pos": [1.0, 0.0, 2.0], "zone_size": [2.0, 3.0, 4.0], "behaviors": {"role": "trigger", "event": "enter_cellar"}}, said.append)
        plan_add({}, {"id": "a8", "cat": "zone", "zone": "sphere", "pos": [0.0, 1.0, 0.0], "radius": 1.5}, said.append)
        plan_add({}, {"id": "a9", "cat": "zone", "zone": "point", "pos": [0.0, 0.0, 0.0]}, said.append)
        check("zone: a builder plan writes an Area3D with a BoxShape3D or a SphereShape3D, or a Marker3D, and the behaviour to set",
              any("ADD a7 zone (box)" in line for line in said) and any("a BoxShape3D, size Vector3(2.0, 3.0, 4.0), lifted 1.5" in line for line in said)
              and any("a SphereShape3D, radius 1.5" in line for line in said) and any("a Marker3D named Zone_a9" in line for line in said)
              and any('"event": "enter_cellar"' in line for line in said))
        check("hidden: delete at the call site", "DELETE builder call at tools/art/build_rooms.gd:3" in stool)
        check("hidden: no edit line", "EDIT" not in stool)
        check("set resolves node, fn and asset", "node  Inn/Props/Stool" in stool and "fn _build_inn" in stool
              and "asset res://sample/furniture/Stool.gltf" in stool)
        chair = block("SET prop:Chair")
        check("pos and rot_deg: the edited line",
              '_put_model(props, "Chair", Vector3(-1.005, 0.0, 0.491), deg_to_rad(87.96), 0.66, true)' in chair)
        check("rot: the baked yaw is shown", "(was 79.20 deg)" in chair)
        lamp = block("SET prop:Lamp")
        check("pos: y moves by the difference, an expression keeps its words",
              'Vector3(-1.5, bar_top - 0.008 + 0.1, -2.40), 0.0, 0.8, false)' in lamp)
        light = block("SET light:BarLamp")
        check("light: energy, range, shadow and theme colour in the _omni line",
              '_omni(lts, "BarLamp", Vector3(-1.82, 1.38, -2.35), GameTheme.SUNSET_AMBER, 3.1, 6.0, false)' in light)
        check("light: attenuation is a note", "omni_attenuation = 1.2" in light)
        check("light: flicker is a note with the metas to set", 'NOTE  flicker: on the light it returns, set_meta("handwave_flicker", 0.4); '
              'set_meta("handwave_flicker_style", "torch")' in light)
        mayor = block("SET npc:mayor")
        check("jitter: a 7 mm lift is skipped", "[jitter <1cm? y left as built]: SKIP" in mayor and "EDIT" not in mayor)
        gone = block("SET prop:Gone")
        check("an unknown key is unresolved, with its values", "UNRESOLVED" in gone and '"pos": [2.0, 0.0, 1.0]' in gone)
        a1 = block("ADD a1")
        check("add light: an _omni line with the theme colour",
              '_omni(lts, "Light_a1", Vector3(-0.825, 1.6, 0.83), GameTheme.LAMP_AMBER, 1.5, 5.0, false)' in a1)
        a2 = block("ADD a2")
        check("add prop: the helper for its folder, grounded on the floor",
              '_put_prop(props, "Bag", Vector3(-4.021, 0.0, -0.599), deg_to_rad(-94.59), 0.7, true)' in a2)
        check("add prop: ground and jitter are said", "floor the foot stands on" in a2 and "[jitter <1cm?]" in a2)
        a3 = block("ADD a3")
        check("a colour far from the theme is flagged", "[no theme colour" in a3 and "GameTheme.BLACK_STONE" in a3)
        a4 = block("ADD a4")
        check("add actor: a _put_npc line, its feet on the floor",
              '_put_npc(npcs, "Smith", "smith", Vector3(-0.62, 0.0, -1.62), "SE", true)' in a4 and "facing SE" in a4)
        check("add actor: no prop helper line", "_put_scene" not in a4 and "_put_prop" not in a4)
        a5 = block("ADD a5")
        check("add actor: a raised floor is kept, and the sprite set's size is scale_mult",
              '_put_npc(npcs, "Baker", "baker", Vector3(1.54, 0.28, -2.04), "SW", true, false, 1.8)' in a5 and "scale_mult" in a5)
        check("add actor: a rotation is a note", "it turns by its facing" in a5)
        a6 = block("ADD a6")
        check("add actor: a 3D actor's model goes through _put_scene",
              '_put_scene(props, "hero", "res://sample/art/actors/hero/hero.glb", Vector3(0.5, 0.0, 0.5), deg_to_rad(90.00), 1.0, true, false)' in a6)
        swap = block("SWAP prop:wine_barrel_01")
        check("swap: old asset, new asset, call site", "REPLACE asset res://sample/models/wine_barrel_01/wine_barrel_01.gltf" in swap
              and "barrel_stove.gltf" in swap and "build_rooms.gd:8" in swap and '_put_asset(..., "barrel_stove", ...)' in swap)
        check("env: both values", "ambient_light_energy = 0.3" in text and "light_energy = 0.7" in text)

        buf = io.StringIO()
        with redirect_stdout(buf):
            plan(folder, repo)
        check("plan with no scene prints every scene, a pin resolves a key",
              "Plaza" in buf.getvalue() and "annotations.json pin #3" in buf.getvalue()
              and "bake_x.gd:12" in buf.getvalue())
        buf = io.StringIO()
        with redirect_stdout(buf):
            check("plan of a scene the patch lacks", plan(folder, repo, "Nowhere") == -1)

        # a builder edited after the bake: the call is found again by its id
        with open(os.path.join(repo, "tools/art/build_rooms.gd"), "w", encoding="utf-8") as f:
            f.write(FIXTURE_BUILDER.replace("func _build_inn", "# a new line\nfunc _build_inn"))
        buf = io.StringIO()
        with redirect_stdout(buf):
            plan(folder, repo, "SampleRooms/Inn")
        check("a moved call is found by its id and place", "DELETE builder call at tools/art/build_rooms.gd:4" in buf.getvalue()
              and "[moved: the bake saw line 3" in buf.getvalue())
        with open(os.path.join(repo, "tools/art/build_rooms.gd"), "w", encoding="utf-8") as f:
            f.write(FIXTURE_BUILDER.replace("Vector3(-1.26, 0.0, 0.72), PI * 0.44", "Vector3(-1.005, 0.0, 0.491), 1.5"))
        buf = io.StringIO()
        with redirect_stdout(buf):
            plan(folder, repo, "SampleRooms/Inn")
        stale = next((b for b in re.split(r"\n(?=  (?:SET|ADD|SWAP|ENV|THEN) )", buf.getvalue()) if "SET prop:Chair" in b), "")
        check("a call already edited is stale: no edit line", "[stale: line 4" in stale and "EDIT" not in stale)
        with open(os.path.join(repo, "tools/art/build_rooms.gd"), "w", encoding="utf-8") as f:
            f.write(FIXTURE_BUILDER)

        before = open(os.path.join(folder, "handwave_patch.json"), encoding="utf-8").read()
        buf = io.StringIO()
        with redirect_stdout(buf):
            snap = clear(folder, "SampleRooms/Inn")
        after = patch.load_patch(folder)
        check("clear: the snapshot is in history/, named by rev and scene",
              snap == os.path.join(folder, "history", "handwave_patch_rev72_samplerooms-inn.json") and os.path.exists(snap))
        check("clear: the snapshot is the patch as it was", snap is not None and open(snap, encoding="utf-8").read() == before)
        check("clear: the scene is gone", "SampleRooms/Inn" not in after["scenes"])
        check("clear: other scenes stay", after["scenes"].get("Plaza") == other)
        check("clear: rev and by", after["rev"] == 73 and after["by"] == "promote.py")
        check("clear: no .tmp left", not os.path.exists(os.path.join(folder, "handwave_patch.json.tmp")))
        buf = io.StringIO()
        with redirect_stdout(buf):
            again = clear(folder, "SampleRooms/Inn")
        check("clear twice: nothing to do, nothing written", again is None and patch.load_patch(folder)["rev"] == 73)
        doc2 = patch.load_patch(folder)
        doc2["rev"] = 71  # the next clear would make rev 72's name again
        doc2["scenes"]["SampleRooms/Inn"] = inn
        with redirect_stdout(io.StringIO()):
            patch.save_patch(folder, doc2, "test")
        with redirect_stdout(io.StringIO()):
            snap2 = clear(folder, "SampleRooms/Inn")
        check("clear: an older snapshot is never overwritten",
              snap2 != snap and os.path.exists(snap2) and open(snap, encoding="utf-8").read() == before)

        # --- v0.4.2: a scene built at run time (no bake, no pin): the entry's own src, the candidates, a batch's piece, solid
        yard = {
            "set": {
                "prop:Stool@-2.82,0.00,-2.02": {"solid": False},
                "prop:Chair@-1.26,0.00,0.72": {"solid": False, "src": {"at": "build_rooms.gd:2<4", "fn": "_build_inn"}},
                "prop:Lamp@-1.82,0.91,-2.40": {"solid": True, "solid_box": [0.0, 0.2, 0.0, 0.3, 0.4, 0.3], "src": {"at": "build_rooms.gd:2<5", "fn": "_build_inn"}},
                "light:BarLamp@-1.82,1.38,-2.35": {"solid": True, "src": {"at": "build_rooms.gd:6", "fn": "_build_inn"}},
                "batch:boxes@0.00,0.00,0.00~3#2": {"delete": True, "src": {"at": "build_rooms.gd:2<6", "fn": "_build_inn"}},
                "batch:boxes@0.00,0.00,0.00~4#0": {"hidden": True},
            },
            "add": [{"id": "a1", "cat": "prop", "asset": "res://sample/furniture/Stool.gltf", "pos": [1.0, 0.0, 1.0], "solid": False},
                    {"id": "a2", "cat": "prop", "asset": "res://sample/furniture/Stool.gltf", "pos": [2.0, 0.0, 1.0], "solid": True}],
            "swap": {}, "env": {},
        }
        doc3 = patch.load_patch(folder)
        doc3["scenes"]["Yard"] = yard
        with redirect_stdout(io.StringIO()):
            patch.save_patch(folder, doc3, "test")
        buf = io.StringIO()
        with redirect_stdout(buf):
            plan(folder, repo, "Yard")
        text = buf.getvalue()
        blocks = {b.split("\n")[0].strip(): b for b in re.split(r"\n(?=  (?:SET|ADD|SWAP|ENV|THEN) )", text)}
        stool, chair, lamp = block("SET prop:Stool"), block("SET prop:Chair"), block("SET prop:Lamp")
        check("unresolved: a key no bake, no pin and no src knows gets `maybe` lines: the source line that names its id at its place",
              "UNRESOLVED" in stool and "maybe tools/art/build_rooms.gd:3" in stool and "x and z of the key are on this line" in stool)
        check("src: an entry's own src resolves it; the frame that names the id is the call, and the chain is printed outermost first",
              "UNRESOLVED" not in chair and "at    tools/art/build_rooms.gd:4" in chair and "the patch entry's src" in chair
              and "chain tools/art/build_rooms.gd:2   func _build_inn() -> void:" in chair and "      tools/art/build_rooms.gd:4   _put_model(props, \"Chair\"" in chair)
        check("solid: on a helper with a `blocks` argument the EDIT line sets it (false here, true for the lamp)",
              "solid false" in chair and '_put_model(props, "Chair", Vector3(-1.26, 0.0, 0.72), PI * 0.44, 0.66, false)' in chair
              and '_put_furniture(props, "Lamp", Vector3(-1.82, bar_top - 0.008, -2.40), 0.0, 0.7, true)' in lamp)
        check("solid: on a call with no `blocks` argument a NOTE names the collider and its box, or the recipe to add",
              "NOTE  solid=true: give the node a collider: a StaticBody3D with one CollisionShape3D, a BoxShape3D" in block("SET light:BarLamp") and '"blocks": n' in block("SET light:BarLamp"))
        piece, lost = block("SET batch:boxes@0.00,0.00,0.00~3#2"), block("SET batch:boxes@0.00,0.00,0.00~4#0")
        check("batch: a deleted piece is DELETE BATCH INSTANCE #i with its call site and the whole chain",
              "DELETE BATCH INSTANCE #2   tools/art/build_rooms.gd:2" in piece and "take piece 2 (counted from 0)" in piece
              and "      tools/art/build_rooms.gd:6   _omni(lts" in piece and "remove this call" not in piece)
        check("batch: a hidden piece with no src and no pin is DELETE BATCH INSTANCE #i UNRESOLVED, with what to do", "DELETE BATCH INSTANCE #0  UNRESOLVED" in lost
              and "pin the piece in the game" in lost)
        check("add: a prop's WRITE line carries its solid as the helper's blocks", '_put_furniture(props, "Stool", Vector3(1.0, 0.0, 1.0), deg_to_rad(0.00), 1.0, false)' in block("ADD a1")
              and '_put_furniture(props, "Stool", Vector3(2.0, 0.0, 1.0), deg_to_rad(0.00), 1.0, true)' in block("ADD a2"))
        check("chain: each frame of a call chain with its file, line and text; a file's name is carried to the next frame",
              chain(repo, "build_rooms.gd:2<6<nope.gd:4") == [("tools/art/build_rooms.gd", 2, "func _build_inn() -> void:"),
                                                              ("tools/art/build_rooms.gd", 6, FIXTURE_BUILDER.split("\n")[5].strip()), ("nope.gd", 4, "")])

        # --- v0.4.3: a pitch (rot_deg's x) reaches a .tscn whole, and is a note where a builder helper turns about y only
        flat = tscn.Scene('[gd_scene format=3 uid="uid://bflip"]\n\n[node name="Room" type="Node3D"]\n\n'
                          '[node name="Slab" type="MeshInstance3D" parent="."]\n')
        flat.set_world(flat.node("Slab"), rot_deg=[90.0, 30.0, 0.0])
        line = next((l for l in flat.dump().split("\n") if l.startswith("transform = Transform3D(")), "")
        got = [float(v) for v in re.findall(r"-?\d+(?:\.\d+)?(?:e-?\d+)?", line.partition("(")[2])]
        c, sn = math.cos(math.radians(30.0)), math.sin(math.radians(30.0))
        check("rot_deg x, y and z: a .tscn node's transform is Ry * Rx * Rz (a prop flipped up 90 and turned 30)",
              len(got) == 12 and all(abs(a - b) < 1e-4 for a, b in zip(got, [c, sn, 0, 0, 0, -1, -sn, c, 0, 0, 0, 0])))
        said = []
        plan_set(repo, index, {}, "SampleRooms/Inn", "prop:Chair@-1.26,0.00,0.72", {"rot_deg": [90.0, 30.0, 0.0]}, said.append)
        check("rot_deg x in a builder call: the yaw goes into the call, the pitch is a note to set by hand",
              any("deg_to_rad(30.00)" in l for l in said) and any("pitch 90.0 and roll 0.0 degrees" in l and "by hand" in l for l in said))

        # --- v0.5: the promote scope, in plain words
        check("scope: an entry written into a scene file changes that file wherever it is loaded; a new node is added there",
              scope_note("prop:Chair@-1.26,0.00,0.72", "levels/inn.tscn") == "Changes levels/inn.tscn wherever it is loaded"
              and scope_note("add", "levels/inn.tscn", new=True) == "Adds a node to levels/inn.tscn, wherever it is loaded")
        check("scope: a node a script builds names its line, and says promote writes no script; a new thing there is a new line written by you",
              scope_note("prop:Chair@-1.26,0.00,0.72", "", "tools/art/build_rooms.gd:7") == "Runtime-built script line tools/art/build_rooms.gd:7: edited by you, promote writes no script"
              and "a new line in the script" in scope_note("add", new=True) and "no builder line is known" in scope_note("prop:Lost@0.00,0.00,0.00"))
        check("scope: one piece of a batch is that piece only, whatever file is named",
              scope_note("batch:boxes@0.00,0.00,0.00~35#14", "levels/inn.tscn").startswith("Changes batch piece #14 only")
              and "built at town.gd:40" in scope_note("batch:boxes@0.00,0.00,0.00#2", "", "town.gd:40"))
        sec = {"set": {"prop:Chair@-1.26,0.00,0.72": {"pos": [0.0, 0.0, 0.0]}, "prop:Gone@9.00,0.00,9.00": {"delete": True, "src": {"at": "build_rooms.gd:3", "fn": "_build"}}},
               "add": [{"id": "a1", "cat": "light", "pos": [0.0, 2.0, 0.0]}], "swap": {"prop:Chair@-1.26,0.00,0.72": "res://x.glb"}, "env": {"sun_energy": 0.5}}
        rows = scope_rows(repo, index, "SampleRooms/Inn", sec)
        in_file = scope_rows(repo, index, "SampleRooms/Inn", sec, "levels/inn.tscn", {"set": {}, "add": [], "swap": {}, "env": {}})
        partly = scope_rows(repo, index, "SampleRooms/Inn", sec, "levels/inn.tscn", {"set": {"prop:Chair@-1.26,0.00,0.72": {"pos": [0.0, 0.0, 0.0]}, "prop:Gone@9.00,0.00,9.00": sec["set"]["prop:Gone@9.00,0.00,9.00"]},
                                                                                     "add": [sec["add"][0]], "swap": dict(sec["swap"]), "env": dict(sec["env"])})
        check("scope rows: one row an entry (set, delete, add, swap, env) with its kind; with no scene file each is the builder's, by its line where one is known",
              [(r["key"], r["kind"]) for r in rows] == [("prop:Chair@-1.26,0.00,0.72", "set"), ("prop:Gone@9.00,0.00,9.00", "delete"), ("add:a1", "add"),
                                                        ("prop:Chair@-1.26,0.00,0.72", "swap"), ("env", "env")]
              and rows[0]["scope_note"].startswith("Runtime-built script line tools/art/build_rooms.gd:") and "build_rooms.gd:3" in rows[1]["scope_note"]
              and rows[2]["scope_note"].startswith("Runtime-built: a new line") and rows[4]["scope_note"].startswith("Runtime-built: the ambient and sun lines"))
        check("scope rows: what a scene file takes says so; what stays for the builder keeps its builder note, and a set the file takes in part names the fields left over",
              all("levels/inn.tscn" in r["scope_note"] and "Runtime-built" not in r["scope_note"] for r in in_file)
              and partly[0]["scope_note"] == "Changes levels/inn.tscn wherever it is loaded; pos cannot be written there and go to the builder plan"
              and partly[1]["scope_note"].startswith("Runtime-built script line") and partly[2]["scope_note"].startswith("Runtime-built: a new line")
              and partly[3]["scope_note"].startswith("Runtime-built script line") and partly[4]["scope_note"].startswith("Runtime-built: the ambient"))
        said = []
        with redirect_stdout(io.StringIO()):
            patch.apply_ops(folder, "SampleRooms/Inn", "t", {"set": {"prop:Chair@-1.26,0.00,0.72": {"pos": [0.0, 0.0, 0.0]}}})
        plan(folder, repo, "SampleRooms/Inn", said.append)
        check("plan: prints a SCOPE line for each entry before its builder edit", any(l.startswith("  SCOPE prop:Chair@-1.26,0.00,0.72: Runtime-built script line") for l in said))

    total = passed + len(failed)
    for name in failed:
        print(f"FAIL: {name}")
    print(f"PROMOTE_SELFTEST {'PASS' if not failed else 'FAIL'} {passed}/{total}")
    return 0 if not failed else 1


def main():
    if "--selftest" in sys.argv[1:]:
        sys.exit(selftest())
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--dir", default=None, help="the folder with the two JSON files")
    p.add_argument("--repo", default=None, help="the Godot project with the builders and the baked scenes (default: the one you are in)")
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("plan")
    s.add_argument("scene", nargs="?")
    s = sub.add_parser("clear")
    s.add_argument("scene")
    args = p.parse_args()
    args.dir = args.dir or patch.default_dir()
    args.repo = os.path.abspath(args.repo or project_root())
    if args.cmd == "plan":
        sys.exit(1 if plan(args.dir, args.repo, args.scene) < 0 else 0)
    sys.exit(0 if clear(args.dir, args.scene) else 1)


if __name__ == "__main__":
    main()

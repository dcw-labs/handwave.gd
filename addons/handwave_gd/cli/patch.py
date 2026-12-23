#!/usr/bin/env python3
"""handwave.gd live-patch verbs: read the pins and edit handwave_patch.json without Godot.

The running game polls the file every 0.5 s and applies it live, so a change here shows in the open game window
with no restart. Every write is whole-file to a .tmp then a rename, under an exclusive, short-lived <file>.lock,
and bumps `rev` (the pins file has a `rev` too). The read, the edit and the write of one verb all happen under
that lock, so two writers never lose each other's change. A read waits out another writer's lock or half a file.
The game follows the same rules (handwave_pins.gd), so neither side reads a torn file.

  patch.py pins [--open] [--tag qa-agent] [--source agent|overlay|all]
                                                  list the pins (only the open ones; only those with a tag; only
                                                  an agent's, or only the person's)
  patch.py add-pin --scene <scene> --note "..." [--target <key | node path>] [--pos x,y,z | --pos2d x,y]
                   [--tags a,b] [--severity info|warn|blocker] [--qa] [--screenshot <png>] [--diagnostics '<json>']
                                                  an agent's own pin, appended to annotations.json: the person's
                                                  pins are written back as they were read. `source` is "agent"; the
                                                  tag qa-agent goes on with --qa, or when --by names an agent
  patch.py pins resolve <id> [--reply "..."]      mark a pin done: it leaves the game's screen; the reply is kept
  patch.py pins clear-done                        move the done pins into annotations_archive.json
  patch.py resolve <id> [reply ...]               the same as pins resolve, the reply as plain words (aliases:
                                                  done, resolve-pin)
  patch.py tags [list [asset]]                    the person's own asset tags (asset_tags.json)
  patch.py tags add|remove <asset> <tag> ...      tag a res:// asset (or actor:<id>) for the shelf's search
  patch.py show                                   print the patch
  patch.py set <scene> <key> field=value ...      pos=x,y,z rot_deg=x,y,z (or rot=<yaw>) scale=<s> (or x,y,z)
                                                   a Node2D or a Control: pos=x,y rot_deg=<deg> scale=sx,sy
                                                  hidden=true energy=2.2 range=7.5 attenuation=1.4 color=#ffb45a
                                                  shadow=true note="..."
                                                  a light: flicker=0..1 flicker_hz=0.5..16
                                                  flicker_style=candle|torch|lightning
                                                  a sprite, a Node2D or a Control: modulate=#rrggbbaa
  patch.py add-light <scene> x y z [field=value]  energy range attenuation color shadow type=omni|spot
  patch.py add-prop <scene> <asset> x y z [...]   rot=<yaw> scale=<s> ground=false (default: foot on y)
  patch.py add-actor <scene> <actor_id> x y z [...]  facing=S asset=res://... (an id of the adapter's actor_catalog)
  patch.py add-zone <scene> <box|sphere|point> x y z [size=x,y,z | radius=r] [field=value]
                                                  a trigger volume (an Area3D with a box or a sphere) or a point (a
                                                  Marker3D); rot=<yaw>, and the wire fields below
  patch.py wire <scene> <key | add id> [role=door id=cellar action=open target=... once=true note="..."]
                                                  a node's behaviour: role is none, trigger, interact, door, spawn,
                                                  camera, patrol, loot or custom; any other name=value is kept too
                                                  (a project's own field); params.<name>=<value> goes in params;
                                                  waypoints="x,y,z;x,y,z" is its path; a name with no value
                                                  (id=) takes that field out; --clear takes all of it out
  patch.py summary [scene]                        each scene's entries in numbers: set, add, swap, env, zones,
                                                  behaviours, paths, deleted
  patch.py swap <scene> <key> <asset>             show another asset in a keyed prop's place
  patch.py hide <scene> <key>                     hide a keyed node (set hidden=true)
  patch.py delete <scene> <key | add id>          delete a thing: an add leaves the patch; a keyed node gets
                                                  delete=true (hidden, its process and collisions off in the game;
                                                  promote takes it out of its .tscn). revert puts it back
  patch.py dup <scene> <key | add id> [field=value]  a copy of an added thing, a keyed light or a pinned prop,
                                                  0.5 m along x unless pos= is given
  patch.py revert <scene> <key | add id | env>    drop an entry: the node goes back as it was built (alias: rm)
  patch.py revert-scene <scene>                   drop every entry of the scene
  patch.py env <scene> ambient_energy=0.3 sun_energy=0.7

<scene> is a pin's scene.key ("Main", "Town/station"); <key> is a pin's hit.src.key
("light:BarLamp@-1.82,1.38,-2.35"). Values are absolute (world space), never deltas.
The folder is --dir, else $HANDWAVE_OUT, else $STAGEHAND_OUT, else ./.handwave (or ./asset-dump/for-matt/handwave
when ./asset-dump/for-matt exists). handwave.py wraps these verbs and adds promote, tickets and repro.
"""
import argparse
import copy
import json
import os
import re
import sys
import time

FILE = "handwave_patch.json"
LEGACY_FILE = "stagehand_patch.json"  # read when FILE does not exist; never written
PINS_FILE = "annotations.json"
ARCHIVE_FILE = "annotations_archive.json"  # where clear-done puts the done pins: {version, rev, pins}
TAGS_FILE = "asset_tags.json"  # the person's own asset tags: {"res://...": ["tavern", "hero_prop"]}
FLICKER_STYLES = ("candle", "torch", "lightning")
VECTORS = {"pos", "rot_deg", "scale", "zone_size"}
NUMBERS = {"energy", "range", "attenuation", "ambient_energy", "sun_energy", "sprite_scale", "flicker", "flicker_hz", "radius"}
ZONES = ("box", "sphere", "point")
ROLES = ("none", "trigger", "interact", "door", "spawn", "camera", "patrol", "loot", "custom")
BOOLS = {"hidden", "shadow", "ground", "delete", "solid"}
QA_TAG = "qa-agent"  # the tag of a pin a QA agent made. handwave_pins.gd (QA_TAG) is the same: change both
SEVERITIES = ("info", "warn", "blocker")  # an agent's pin says how bad it is. handwave_pins.gd (SEVERITIES): change both
SOURCES = ("agent", "overlay")  # who made a pin: add-pin, or the person in the game
LOCK_STALE_S = 5.0  # a lock older than this was left by a writer that died
LOCK_WAIT_S = 2.0  # how long a writer waits for another writer's lock before it takes it over

_held = set()  # the paths this process holds the lock of


def find_project_root(start=None):
    """The Godot project containing `start` (nearest project.godot walking up), or None."""
    at = os.path.abspath(start or os.getcwd())
    while True:
        if os.path.isfile(os.path.join(at, "project.godot")):
            return at
        up = os.path.dirname(at)
        if up == at:
            return None
        at = up


def _ini_val(path, section_name, key):
    if not os.path.isfile(path):
        return None
    inside = False
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                s = line.rstrip("\r\n")
                if s.startswith("["):
                    inside = s.strip() == f"[{section_name}]"
                elif inside and s.startswith(key + "="):
                    val = s[len(key) + 1:].strip()
                    if len(val) >= 2 and val[0] == val[-1] == '"':
                        val = val[1:-1]
                    return val
    except OSError:
        return None
    return None


def _resolve_out(proj, val):
    val = (val or "").strip()
    if not val or val.startswith("user://"):
        return None
    if val.startswith("res://"):
        val = os.path.join(proj, val[6:])
    elif not os.path.isabs(val):
        val = os.path.join(proj, val)
    return val.rstrip("/") or "/"


def _read_text_safe(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def adapter_out_dir(project_dir=None):
    """Custom handwave folder declared by `[handwave] output/dir` (ProjectSettings handwave/output/dir), `[handwave] out_dir`,
    or the project's HandwaveAdapter (`OUT_DIR` / `out_dir()`). editor/bridge.gd finds the folder the same way: change both."""
    proj = find_project_root(project_dir)
    if not proj:
        return None
    for key in ("output/dir", "out_dir"):  # the two names of one setting; the game and the editor read both, in this order
        for cfg in ("override.cfg", "project.godot"):
            val = _ini_val(os.path.join(proj, cfg), "handwave", key)
            if val:
                resolved = _resolve_out(proj, val)
                if resolved:
                    return resolved
    candidates = []
    for cfg in ("override.cfg", "project.godot"):
        ref = _ini_val(os.path.join(proj, cfg), "handwave", "adapter/script")
        if ref:
            resolved = _resolve_out(proj, ref)
            if resolved:
                candidates.append(resolved)
    candidates.append(os.path.join(proj, "handwave_adapter.gd"))
    tools_dir = os.path.join(proj, "tools")
    if os.path.isdir(tools_dir):
        for folder in sorted(os.listdir(tools_dir)):
            if not folder.startswith("handwave"):
                continue
            base = os.path.join(tools_dir, folder)
            if not os.path.isdir(base):
                continue
            candidates.append(os.path.join(base, "adapter.gd"))
            for fname in sorted(os.listdir(base)):
                if fname.endswith("_handwave_adapter.gd"):
                    candidates.append(os.path.join(base, fname))
    seen = set()
    for path in candidates:
        real = os.path.realpath(path)
        if real in seen or not os.path.isfile(path):
            continue
        seen.add(real)
        text = _read_text_safe(path)
        m = re.search(r'^\s*const\s+OUT_DIR\b[^=\n]*=\s*"([^"]+)"', text, re.MULTILINE)
        if not m:
            m = re.search(r'func\s+out_dir\s*\([^)]*\)[^:\n]*:\s*(?:#[^\n]*\n\s*)*return\s+"([^"]+)"', text)
        if m:
            resolved = _resolve_out(proj, m.group(1))
            if resolved:
                return resolved
    return None


def default_dir(project_dir=None):
    """The folder when no --dir is given: $HANDWAVE_OUT, $STAGEHAND_OUT, project's adapter OUT_DIR, else .handwave."""
    for name in ("HANDWAVE_OUT", "STAGEHAND_OUT"):
        if os.environ.get(name):
            return os.environ[name].rstrip("/")
    proj = find_project_root(project_dir)
    if proj:
        found = adapter_out_dir(proj)
        if found:
            return found
        if os.path.isdir(os.path.join(proj, "asset-dump", "for-matt")):
            return os.path.join(proj, "asset-dump", "for-matt", "handwave")
        return os.path.join(proj, ".handwave")
    if project_dir:
        base = os.path.abspath(project_dir)
        if os.path.isdir(os.path.join(base, "asset-dump", "for-matt")):
            return os.path.join(base, "asset-dump", "for-matt", "handwave")
        return os.path.join(base, ".handwave")
    if os.path.isdir(os.path.join(os.getcwd(), "asset-dump", "for-matt")):
        return os.path.join(os.getcwd(), "asset-dump", "for-matt", "handwave")
    return os.path.join(os.getcwd(), ".handwave")


DEFAULT_DIR = default_dir()  # as it was at import; default_dir() is the live answer


def default_by():
    return os.environ.get("HANDWAVE_BY") or os.environ.get("STAGEHAND_BY") or "agent"


# --- the file protocol

def locked(path):
    """Another writer holds <path>.lock, and it is fresh."""
    if path in _held:
        return False
    try:
        return time.time() - os.path.getmtime(path + ".lock") < LOCK_STALE_S
    except OSError:
        return False


class hold:
    """`with hold(path):` takes <path>.lock for this process alone (O_EXCL). A fresh lock of another writer is waited
    out (LOCK_WAIT_S at most, then taken over); a stale one is removed. Inside, read() and write() of the same path
    do not wait for the lock, so a read, an edit and a write are one step no other writer can cut into. The game's
    lock is an empty folder of the same name (handwave_pins.gd, take_lock): O_EXCL fails over it as over a file."""

    def __init__(self, path):
        self.path = path
        self.mine = False

    def __enter__(self):
        if self.path in _held:
            return self
        os.makedirs(os.path.dirname(self.path) or ".", exist_ok=True)
        lock = self.path + ".lock"
        deadline = time.time() + LOCK_WAIT_S
        while True:
            try:
                fd = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                os.write(fd, f"python {os.getpid()}".encode())
                os.close(fd)
                break
            except FileExistsError:
                if locked(self.path) and time.time() < deadline:
                    time.sleep(0.02)
                    continue
                for drop in (os.remove, os.rmdir):  # stale, or waited out: the lock's owner is gone or stuck. The game's lock is a folder
                    try:
                        drop(lock)
                        break
                    except OSError:
                        pass
                deadline = time.time() + LOCK_WAIT_S  # another writer may take it first: that one is waited for too
        _held.add(self.path)
        self.mine = True
        return self

    def __exit__(self, *exc):
        if self.mine:
            _held.discard(self.path)
            try:
                os.remove(self.path + ".lock")
            except OSError:
                pass
        return False


def read(path, empty):
    """The JSON file, or `empty` when there is none. A lock or half a file is waited out (2 s at most)."""
    for _ in range(40):
        if locked(path):
            time.sleep(0.05)
            continue
        try:
            with open(path, encoding="utf-8") as f:
                return json.load(f)
        except FileNotFoundError:
            return empty
        except json.JSONDecodeError:
            time.sleep(0.05)
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write(path, doc):
    """The whole file to <path>.tmp, then a rename over <path>, under the lock."""
    with hold(path):
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(doc, f, indent=2)
            f.write("\n")
        os.replace(tmp, path)


def patch_path(folder):
    return os.path.join(folder, FILE)


def load_patch(folder):
    primary = patch_path(folder)
    legacy = os.path.join(folder, LEGACY_FILE)
    target = primary if os.path.exists(primary) or not os.path.exists(legacy) else legacy
    doc = read(target, {"version": 1, "rev": 0, "by": "", "scenes": {}})
    doc.setdefault("scenes", {})
    return doc


def save_patch(folder, doc, by):
    doc["rev"] = int(doc.get("rev", 0)) + 1
    doc["by"] = by
    write(patch_path(folder), doc)
    print(f"{FILE} rev {doc['rev']} by {by}")


class edit_patch:
    """`with edit_patch(folder, by) as doc:` reads the patch under its lock, and saves it (rev + 1) on a clean exit."""

    def __init__(self, folder, by):
        self.folder, self.by = folder, by
        self.lock = hold(patch_path(folder))

    def __enter__(self):
        self.lock.__enter__()
        try:
            self.doc = load_patch(self.folder)
        except BaseException:
            self.lock.__exit__()
            raise
        return self.doc

    def __exit__(self, kind, *exc):
        try:
            if kind is None:
                save_patch(self.folder, self.doc, self.by)
        finally:
            self.lock.__exit__()
        return False


def section(doc, scene):
    sec = doc["scenes"].setdefault(scene, {})
    sec.setdefault("set", {})
    sec.setdefault("add", [])
    sec.setdefault("swap", {})
    sec.setdefault("env", {})
    return sec


def fields(pairs):
    out = {}
    for pair in pairs:
        if "=" not in pair:
            sys.exit(f"expected field=value, got {pair!r}")
        name, value = pair.split("=", 1)
        try:
            if name == "rot":  # yaw only
                out["rot_deg"] = [0.0, float(value), 0.0]
            elif name in VECTORS:
                parts = [float(p) for p in value.split(",")]
                if name == "rot_deg" and len(parts) == 1:  # a Node2D's or a Control's turn is one number
                    out[name] = parts[0]
                    continue
                if len(parts) == 1:
                    parts = parts * 3
                if len(parts) not in (2, 3) or (name == "rot_deg" and len(parts) == 2):
                    sys.exit(f"{name} takes 1 or 3 numbers (2 for a 2D or UI node's pos and scale), got {value!r}")
                out[name] = parts
            elif name in NUMBERS:
                out[name] = float(value)
                if name == "flicker" and not 0.0 <= out[name] <= 1.0:
                    sys.exit(f"flicker is 0 (steady) to 1, got {value!r}")
                if name == "flicker_hz" and out[name] <= 0.0:
                    sys.exit(f"flicker_hz is above 0 (the HUD's slider: 0.5 to 16), got {value!r}")
            elif name == "solid_box":  # the collider's box in the node's own space: its middle, then its size
                parts = [float(p) for p in value.split(",")]
                if len(parts) != 6:
                    sys.exit(f"solid_box takes 6 numbers (cx,cy,cz,sx,sy,sz), got {value!r}")
                out[name] = parts
            elif name == "flicker_style":
                if value not in FLICKER_STYLES:
                    sys.exit(f"flicker_style is one of {', '.join(FLICKER_STYLES)}, got {value!r}")
                out[name] = value
            elif name == "modulate":
                h = value.lstrip("#").lower()
                if len(h) not in (6, 8) or any(c not in "0123456789abcdef" for c in h):
                    sys.exit(f"modulate takes #rrggbb or #rrggbbaa, got {value!r}")
                out[name] = "#" + (h if len(h) == 8 else h + "ff")
            elif name in BOOLS:
                out[name] = value.lower() in ("1", "true", "yes", "on")
            else:
                out[name] = value
        except ValueError:
            sys.exit(f"{name} takes a number, got {value!r}")
    return out


# --- pins

def load_pins(folder):
    doc = read(os.path.join(folder, PINS_FILE), {"version": 1, "pins": []})
    return doc if isinstance(doc.get("pins"), list) else {"version": 1, "pins": []}


def find_pin(folder, ident):
    for pin in load_pins(folder)["pins"]:
        if str(pin.get("id")) == str(ident).lstrip("#"):
            return pin
    return None


def is_open(pin):
    return pin.get("status", "open") == "open"


def is_done(pin):
    """Resolved: the game shows no disc for it and its drawer lists it only under Show Done."""
    return pin.get("status", "open") in ("done", "archived")


def is_agent(pin):
    """An agent's pin: add-pin made it (`source` "agent"), or it carries the qa-agent tag. handwave_pins.gd's
    is_agent() is the same: change both."""
    return pin.get("source") == "agent" or QA_TAG in (pin.get("tags") or [])


def pin_matches(pin, tag=None, source=None):
    """The pin passes the list's filters: it carries `tag`, and `source` ("agent", "overlay"; None or "all": any)
    made it."""
    if tag and tag not in (pin.get("tags") or []):
        return False
    return source in (None, "", "all") or is_agent(pin) == (source == "agent")


def next_pin_id(folder, pins):
    """One past the highest id in the file and in the archive: a number is never given out twice. handwave_pins.gd's
    next_id() counts the same way."""
    archived = read(os.path.join(folder, ARCHIVE_FILE), {}).get("pins")
    held = list(pins) + (archived if isinstance(archived, list) else [])
    return max([int(p.get("id", 0)) for p in held if isinstance(p, dict)] or [0]) + 1


def _numbers(value, n, name):
    if not isinstance(value, (list, tuple)) or len(value) != n or any(isinstance(v, bool) or not isinstance(v, (int, float)) for v in value):
        raise ValueError(f"{name} takes {n} numbers ({'x,y,z in world space' if n == 3 else 'x,y in viewport pixels'}), got {value!r}")
    return [float(v) for v in value]


def add_pin(folder, scene, note, by, target=None, pos=None, pos2d=None, tags=None, severity=None, qa=False, screenshot=None,
            diagnostics=None, room=None):
    """An agent's own pin, appended to annotations.json; returns the pin. The read, the edit and the write are one
    step under the file's lock, and every pin the file held is written back as it was read: a pin the person made
    a moment ago is kept. The pin: the next free id (next_pin_id), `source` "agent", `status` "open", `by`,
    `severity`, a UTC `time`, and the tags, with qa-agent among them when `qa` is true or `by` names an agent (it
    holds the word "agent"). `target` is a node key (<cat>:<id>@x,y,z, add:a1) or a node path; `pos` is world space
    (a key's own place when none is given), `pos2d` viewport pixels. `screenshot` is copied to pins/pin-NNN.<ext>.
    ValueError says what is wrong and what to do; nothing is written then."""
    scene, note, by = str(scene or "").strip(), str(note or "").strip(), str(by or "").strip() or default_by()
    if not scene or not note:
        raise ValueError("a pin needs a scene (a pin's scene.key, or `state`'s SCENE) and a note that says what is wrong")
    severity = severity or "info"
    if severity not in SEVERITIES:
        raise ValueError(f"severity is one of {', '.join(SEVERITIES)}, got {severity!r}")
    if pos is not None and pos2d is not None:
        raise ValueError("a pin has one place: pos (x,y,z in world space) or pos2d (x,y in viewport pixels), not both")
    if diagnostics is not None and not isinstance(diagnostics, dict):
        raise ValueError(f"diagnostics takes a JSON object ({{\"fps\": 41}}), got {diagnostics!r}")
    if screenshot and not os.path.isfile(screenshot):
        raise ValueError(f"no screenshot at {screenshot}: give the path of a picture that is there, or leave it out")
    target = str(target or "").strip()
    is_key = "@" in target or target.startswith("add:")
    hit = {"class": None, "path": target if target and not is_key else None, "src": {"key": target} if is_key else None}
    if pos is not None:
        hit["position"] = _numbers(pos, 3, "pos")
    elif pos2d is not None:
        hit["position2d"] = _numbers(pos2d, 2, "pos2d")
    elif is_key and key_pos(target) is not None:
        hit["position"] = key_pos(target)
    named = list(dict.fromkeys(str(t).strip() for t in tags or [] if str(t).strip()))
    if (qa or "agent" in by.lower()) and QA_TAG not in named:
        named.insert(0, QA_TAG)
    path = os.path.join(folder, PINS_FILE)
    with hold(path):
        doc = read(path, {"version": 1, "rev": 0, "pins": []})
        if not isinstance(doc, dict) or not isinstance(doc.get("pins"), list):
            raise ValueError(f"{path} is not a pins file ({{\"version\": 1, \"pins\": [...]}}): move it away, or fix it, and add the pin again")
        stamp = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        pin = {"id": next_pin_id(folder, doc["pins"]), "status": "open", "source": "agent", "by": by, "severity": severity, "note": note,
               "tags": named, "time": stamp, "scene": {"key": scene}, "hit": hit}
        if room not in (None, ""):
            pin["scene"]["room"] = room
        if diagnostics:
            pin["diagnostics"] = diagnostics
        if screenshot:
            pin["image"] = f"pins/pin-{pin['id']:03d}{os.path.splitext(screenshot)[1].lower() or '.png'}"
            to = os.path.join(folder, pin["image"])
            os.makedirs(os.path.dirname(to), exist_ok=True)
            with open(screenshot, "rb") as src, open(to + ".tmp", "wb") as out:
                out.write(src.read())
            os.replace(to + ".tmp", to)
        doc["pins"].append(pin)
        doc.setdefault("version", 1)
        doc["rev"] = int(doc.get("rev", 0)) + 1
        doc["written"] = time.strftime("%Y-%m-%dT%H:%M:%S")
        write(path, doc)
    return pin


def measure_words(m):
    """A Tape Measure span as one phrase: `measure 1.45 m (XZ 1.42, dY +0.10) PASS vs player 0.80 m wide`; "" for none."""
    if not isinstance(m, dict) or m.get("distance") is None:
        return ""
    try:
        words = f"measure {float(m['distance']):.2f} m (XZ {float(m.get('horiz', 0.0)):.2f}, dY {float(m.get('vert', 0.0)):+.2f})"
    except (TypeError, ValueError):
        return ""
    grade = str(m.get("grade") or "")
    if grade:
        tall = m.get("axis") == "height"
        size = m.get("player_height" if tall else "player_width")
        words += f" {grade}" + (f" vs player {float(size):.2f} m {'tall' if tall else 'wide'}" if isinstance(size, (int, float)) else "")
    return words


def diagnostics(pin):
    """One short phrase for each sensor reading a pin holds that says something: light, overlap, matte, frame, perf, measure; and
    each field of the `diagnostics` an agent's pin came with."""
    out = []
    light = pin.get("light") or {}
    if light.get("verdict") or light.get("total") is not None:
        out.append(f"light {light.get('total', '?')} {light.get('verdict', '')}".strip())
    for o in ((pin.get("spatial") or {}).get("overlaps") or [])[:3]:
        out.append(f"overlap {float(o.get('depth', 0.0)) * 100:.0f} cm with {o.get('with', '?')}")
    alpha = pin.get("alpha") or {}
    if alpha:
        words = f"matte {alpha.get('hex', '')}".strip()
        if alpha.get("fringe"):
            words += f" fringe {alpha['fringe']}"
        if alpha.get("verdict"):
            words += f": {alpha['verdict']}"
        out.append(words)
    frame = pin.get("frame") or {}
    if frame:
        words = f"frame {frame.get('index', '?')}/{frame.get('of', '?')}"
        if frame.get("phase"):
            words += f" ({frame['phase']})"
        kinds = sorted({str(e.get("kind", "")) for e in frame.get("events") or [] if e.get("kind")})
        if kinds:
            words += f" marks: {', '.join(kinds)}"
        out.append(words)
    perf = pin.get("perf")
    if isinstance(perf, dict) and perf.get("samples"):
        pwords = f"perf p95 {perf.get('p95_ms', '?')}ms peak {perf.get('max_ms', '?')}ms"
        if perf.get("spikes"):
            pwords += f" ({perf['spikes']} spike{'' if perf['spikes'] == 1 else 's'})"
        worst = perf.get("worst") if isinstance(perf.get("worst"), dict) else {}
        if worst.get("site"):
            pwords += f" at {worst['site']}"
        out.append(pwords)
    span = measure_words(pin.get("measure"))
    if span:
        out.append(span)
    own = pin.get("diagnostics")
    for name, value in (own.items() if isinstance(own, dict) else []):
        out.append(f"{name} {value if isinstance(value, str) else json.dumps(value)}")
    return out


def patch_words(sec, key):
    """What the live patch holds for a pin's target, as words: the person may have changed it in the game already."""
    if not key:
        return ""
    if key.startswith("add:"):
        add = next((a for a in sec.get("add") or [] if a.get("id") == key[4:]), None)
        return "" if add is None else f"an add: {add.get('cat', 'light')} {os.path.basename(str(add.get('asset', add.get('actor_id', ''))))}".rstrip()
    out = []
    fields = (sec.get("set") or {}).get(key)
    if fields:
        out.append("set " + ", ".join(k for k in fields if k not in ("src", "solid_box")))
    if key in (sec.get("swap") or {}):
        out.append(f"swap {os.path.basename(str(sec['swap'][key]))}")
    return "; ".join(out)


def cmd_pins(args):
    action = getattr(args, "action", None) or "list"
    if action == "clear-done":
        return cmd_clear_done(args)
    if action == "resolve":
        if not (args.id or "").lstrip("#").isdigit():
            sys.exit("pins resolve takes a pin's id: pins resolve 8 --reply \"what changed\"")
        args.id = int(args.id.lstrip("#"))
        args.reply = [args.reply] if args.reply else []
        return cmd_resolve(args)
    pins = load_pins(args.dir)["pins"]
    scenes = load_patch(args.dir)["scenes"]
    shown = 0
    for pin in pins:
        if (args.open and not is_open(pin)) or not pin_matches(pin, getattr(args, "tag", None), getattr(args, "source", None)):
            continue
        shown += 1
        hit = pin.get("hit") or {}
        src = hit.get("src") or {}
        scene = pin.get("scene") or {}
        tags = "".join(f"[{t}] " for t in pin.get("tags", []))
        place = f" ({scene['place']})" if scene.get("place") else ""
        moment = pin.get("kind") == "moment"  # Mark moment: nothing was pointed at, and the note may be empty
        print(f"#{pin['id']} {pin.get('status', 'open'):4} {scene.get('key', '')}{place}  {tags}{pin.get('note') or ('(a moment: no note yet)' if moment else '')}")
        if is_agent(pin):
            print(f"     by    {pin.get('by', '?')}  severity {pin.get('severity', 'info')}  source agent")
        print(f"     key   {src.get('key', '(none: a moment, see its camera and its picture)' if moment else '(floor)')}")
        if src.get("at"):
            fn = f" in {src['fn']}" if src.get("fn") else ""
            print(f"     built {src['at']}{fn}")
        at = f"screen {hit['position2d']}" if hit.get("position") is None and hit.get("position2d") else hit.get("position")
        if moment and at is None:
            at = f"camera {(pin.get('camera') or {}).get('position')}"
        print(f"     hit   {at}   node {hit.get('path') or '-'}")
        for words in diagnostics(pin):
            print(f"     diag  {words}")
        held = patch_words(scenes.get(scene.get("key", "")) or {}, src.get("key", ""))
        if held:
            print(f"     patch {held}")
        if pin.get("ticket"):
            print(f"     ticket {pin['ticket']}")
        if pin.get("reply"):
            print(f"     ↳ {pin['reply']}")
        if pin.get("image"):
            print(f"     img   {os.path.join(args.dir, pin['image'])}")
    if shown == 0:
        print("no open pins" if args.open else "no pins")


def cmd_add_pin(args):
    raw = args.diagnostics
    try:
        found = json.loads(_read_text_safe(raw[1:]) if raw.startswith("@") else raw) if raw else None
        pin = add_pin(args.dir, args.scene, args.note, args.by, args.target, [float(v) for v in args.pos.split(",")] if args.pos else None,
                      [float(v) for v in args.pos2d.split(",")] if args.pos2d else None, (args.tags or "").split(","), args.severity, args.qa,
                      args.screenshot, found, scalar(args.room) if args.room else None)
    except ValueError as e:  # a number that is none, JSON that is none, and what add_pin refuses
        sys.exit(f"add-pin: {e}. Nothing was written.")
    if args.json:
        print(json.dumps(pin, indent=2))
        return
    path = os.path.join(args.dir, PINS_FILE)
    print(f"PIN #{pin['id']} {args.scene}: {PINS_FILE} rev {read(path, {}).get('rev', 0)}  " + "".join(f"[{t}] " for t in pin["tags"])
          + f"{pin['severity']}  by {pin['by']}  {path}")
    print("THEN the open game shows it at its next poll (half a second), marked QA; the drawer's and the editor panel's QA Agent filter list it apart "
          "from the person's own pins")
    print(f"THEN when it is fixed: handwave.py pins resolve {pin['id']} --reply \"what changed\"   (it leaves the screen, as any pin does)")


def cmd_resolve(args):
    path = os.path.join(args.dir, PINS_FILE)
    with hold(path):
        doc = read(path, {"version": 1, "pins": []})
        for pin in doc.get("pins", []):
            if int(pin["id"]) == args.id:
                pin["status"] = "done"  # the word the game takes a pin off the screen on
                if args.reply:
                    pin["reply"] = " ".join(args.reply)
                pin["resolved"] = time.strftime("%Y-%m-%dT%H:%M:%S")
                pin["resolved_by"] = args.by
                doc["written"] = pin["resolved"]
                doc["rev"] = int(doc.get("rev", 0)) + 1
                write(path, doc)
                print(f"pin #{args.id} done")
                return
    sys.exit(f"no pin #{args.id}")


cmd_done = cmd_resolve


def cmd_clear_done(args):
    """The done pins out of annotations.json, appended to annotations_archive.json. The archive is written first, so
    a pin is in at least one of the two files at any time."""
    path = os.path.join(args.dir, PINS_FILE)
    archive = os.path.join(args.dir, ARCHIVE_FILE)
    with hold(path):
        doc = read(path, {"version": 1, "pins": []})
        gone = [pin for pin in doc.get("pins", []) if is_done(pin)]
        if not gone:
            print("no done pins")
            return
        stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
        with hold(archive):
            kept = read(archive, {"version": 1, "rev": 0, "pins": []})
            if not isinstance(kept.get("pins"), list):
                kept["pins"] = []
            held = {pin.get("id") for pin in kept["pins"]}
            kept["pins"] += [dict(pin, archived=stamp) for pin in gone if pin.get("id") not in held]
            kept["rev"] = int(kept.get("rev", 0)) + 1
            kept["written"] = stamp
            write(archive, kept)
        doc["pins"] = [pin for pin in doc["pins"] if not is_done(pin)]
        doc["written"] = stamp
        doc["rev"] = int(doc.get("rev", 0)) + 1
        write(path, doc)
    print(f"archived {len(gone)} done pin{'' if len(gone) == 1 else 's'} to {ARCHIVE_FILE}: " + " ".join(f"#{pin.get('id')}" for pin in gone))


# --- asset tags

def clean_tag(tag):
    """A tag as the game keeps it: lowercase, no '#', letters, digits, '_' and '-' (a space becomes '_')."""
    out = "".join(c if c.isascii() and (c.isalnum() or c in "_-") else ("_" if c == " " else "") for c in tag.strip().lower().lstrip("#"))
    return out.strip("_")


def cmd_tags(args):
    path = os.path.join(args.dir, TAGS_FILE)
    action = args.action or "list"
    if action == "list":
        doc = read(path, {})
        rows = [(a, t) for a, t in sorted(doc.items()) if isinstance(t, list) and (not args.asset or a == args.asset)]
        for asset, tags in rows:
            print(f"{asset}  " + " ".join(f"#{t}" for t in tags))
        if not rows:
            print(f"no tags for {args.asset}" if args.asset else "no asset tags")
        return
    tags = [t for t in (clean_tag(t) for t in args.tags) if t]
    if not args.asset or not tags:
        sys.exit(f"tags {action} takes an asset and one or more tags: tags {action} res://props/barrel.glb tavern")
    with hold(path):
        doc = read(path, {})
        mine = [t for t in doc.get(args.asset, []) if isinstance(t, str)] if isinstance(doc.get(args.asset), list) else []
        if action == "add":
            mine += [t for t in dict.fromkeys(tags) if t not in mine]
        else:
            mine = [t for t in mine if t not in tags]
        if mine:
            doc[args.asset] = mine
        else:
            doc.pop(args.asset, None)
        write(path, doc)
    print(f"{args.asset}  " + (" ".join(f"#{t}" for t in mine) if mine else "(no tags)"))


# --- patch verbs

def cmd_show(args):
    print(json.dumps(load_patch(args.dir), indent=2))


def solid_flag(args, values):
    """--solid / --no-solid onto a verb's fields (the same as solid=true / solid=false)."""
    if getattr(args, "solid", None) is not None:
        values["solid"] = bool(args.solid)
    return values


def cmd_set(args):
    """Absolute values on a keyed node, or on a thing the patch added (its id: a1, add:a1)."""
    values = solid_flag(args, fields(args.fields))
    if not values:
        sys.exit("set needs a field=value (pos=1,0,2 scale=1.2 ...) or --solid / --no-solid")
    with edit_patch(args.dir, args.by) as doc:
        sec = section(doc, args.scene)
        ident = args.key.removeprefix("add:")
        add = next((a for a in sec["add"] if a.get("id") == ident), None)
        if add is not None:
            add.update(values)
            print(f"SET add {ident}: {', '.join(sorted(values))}")
            return
        if args.key.startswith("add:"):
            sys.exit(f"no add {ident!r} in {args.scene!r}; it has: {', '.join(str(a.get('id')) for a in sec['add']) or 'none'}")
        sec["set"].setdefault(args.key, {}).update(values)


def next_id(adds):
    n = 1
    while any(a.get("id") == f"a{n}" for a in adds):
        n += 1
    return f"a{n}"


def _add(args, entry):
    with edit_patch(args.dir, args.by) as doc:
        adds = section(doc, args.scene)["add"]
        entry = dict(entry, id=next_id(adds))
        entry.update(solid_flag(args, fields(getattr(args, "fields", []))))
        adds.append(entry)
        print(f"add {entry['id']}")
    return entry["id"]


def cmd_add_light(args):
    _add(args, {"id": "", "cat": "light", "type": "omni", "pos": [args.x, args.y, args.z], "energy": 1.5,
                "range": 5.0, "attenuation": 1.48, "color": "#ffb85c", "shadow": False})


def cmd_add_prop(args):
    _add(args, {"id": "", "cat": "prop", "asset": args.asset, "pos": [args.x, args.y, args.z],
                "rot_deg": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "ground": True, "solid": True})


def cmd_add_actor(args):
    _add(args, {"id": "", "cat": "actor", "actor_id": args.actor_id, "facing": "S", "pos": [args.x, args.y, args.z],
                "rot_deg": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "ground": True})


def scalar(value):
    """A behaviour field's value from the command line: true / false, a number, else the words."""
    if value.lower() in ("true", "false"):
        return value.lower() == "true"
    try:
        return int(value) if value.lstrip("-").isdigit() else float(value)
    except ValueError:
        return value


def wire_fields(pairs, behaviors):
    """Applies role=door, params.x=1, waypoints="x,y,z;x,y,z" onto a behaviours dict. Returns (behaviours, waypoints or
    None when no pair named them)."""
    behaviors = copy.deepcopy(behaviors or {})
    waypoints = None
    for pair in pairs:
        if "=" not in pair:
            sys.exit(f"expected name=value, got {pair!r}")
        name, value = pair.split("=", 1)
        if name == "action":  # the drawer's word for it; the patch's key is `event`
            name = "event"
        if name == "waypoints":
            try:
                waypoints = [[float(v) for v in point.split(",")] for point in value.split(";") if point.strip()]
            except ValueError:
                sys.exit(f"waypoints takes x,y,z;x,y,z, got {value!r}")
            if any(len(p) != 3 for p in waypoints):
                sys.exit(f"each waypoint is x,y,z, got {value!r}")
        elif name == "role" and value not in ROLES + ("",):
            sys.exit(f"role is one of {', '.join(ROLES)}, got {value!r}")
        elif name.startswith("params."):
            params = behaviors.setdefault("params", {})
            if value == "":
                params.pop(name[7:], None)
            else:
                params[name[7:]] = scalar(value)
            if not params:
                behaviors.pop("params")
        elif value == "":
            behaviors.pop(name, None)
        else:
            behaviors[name] = value if name in ("role", "id", "event", "target", "note") else scalar(value)
    return behaviors, waypoints


def cmd_add_zone(args):
    if args.zone not in ZONES:
        sys.exit(f"a zone is one of {', '.join(ZONES)}, got {args.zone!r}")
    entry = {"id": "", "cat": "zone", "zone": args.zone, "pos": [args.x, args.y, args.z], "rot_deg": [0.0, 0.0, 0.0]}
    if args.zone == "box":
        entry["zone_size"] = [2.0, 2.0, 2.0]
    elif args.zone == "sphere":
        entry["radius"] = 1.0
    plain, wired = [], []
    for pair in args.fields:
        name = pair.split("=", 1)[0]
        if name == "size":
            pair = "zone_size=" + pair.split("=", 1)[1]
            name = "zone_size"
        (plain if name in VECTORS | NUMBERS | {"rot", "note"} else wired).append(pair)
    behaviors, waypoints = wire_fields(wired, {})
    if behaviors:
        entry["behaviors"] = behaviors
    if waypoints:
        entry["waypoints"] = waypoints
    args.fields = plain
    _add(args, entry)


def cmd_wire(args):
    """A node's `behaviors` and `waypoints`: on an add (its id) or in the key's `set`."""
    if not args.fields and not args.clear:  # no field: what the node has now, and nothing is written
        sec = load_patch(args.dir)["scenes"].get(args.scene, {})
        entry = next((a for a in sec.get("add") or [] if a.get("id") == args.key.removeprefix("add:")), None) or (sec.get("set") or {}).get(args.key) or {}
        print(f"WIRE {args.key} {json.dumps(entry.get('behaviors') or {})} waypoints {len(entry.get('waypoints') or [])}")
        return
    with edit_patch(args.dir, args.by) as doc:
        sec = section(doc, args.scene)
        ident = args.key.removeprefix("add:")
        entry = next((a for a in sec["add"] if a.get("id") == ident), None)
        if entry is None:
            if args.key.startswith("add:"):
                sys.exit(f"no add {ident!r} in {args.scene!r}; it has: {', '.join(str(a.get('id')) for a in sec['add']) or 'none'}")
            entry = sec["set"].setdefault(args.key, {})
        behaviors, waypoints = wire_fields(args.fields, {} if args.clear else entry.get("behaviors"))
        if args.clear:
            waypoints = [] if waypoints is None else waypoints
        entry["behaviors"] = behaviors
        if waypoints is not None:
            entry["waypoints"] = waypoints
        print(f"WIRE {args.key} {json.dumps(behaviors)}" + (f" waypoints {len(entry['waypoints'])}" if entry.get("waypoints") else ""))


def counts(sec):
    """A scene's entries in numbers."""
    sets, adds = sec.get("set") or {}, sec.get("add") or []
    wired = list(sets.values()) + adds
    return {"set": len(sets), "add": len(adds), "swap": len(sec.get("swap") or {}), "env": len(sec.get("env") or {}),
            "zones": sum(1 for a in adds if a.get("cat") == "zone"), "behaviors": sum(1 for e in wired if e.get("behaviors")),
            "paths": sum(1 for e in wired if e.get("waypoints")), "deleted": sum(1 for e in sets.values() if e.get("delete") is True),
            "solid": sum(1 for e in wired if e.get("solid") is True)}


def count_words(sec):
    n = counts(sec)
    return ", ".join(f"{name} {n[name]}" for name in ("set", "add", "swap", "env", "zones", "behaviors", "paths", "deleted", "solid"))


def cmd_summary(args):
    doc = load_patch(args.dir)
    if args.scene is not None and args.scene not in doc["scenes"]:
        sys.exit(f"no entries for {args.scene!r} in the patch; it has: {', '.join(doc['scenes']) or 'nothing'}")
    print(f"PATCH rev {doc.get('rev', 0)} by {doc.get('by', '?')}: {len(doc['scenes'])} scene{'' if len(doc['scenes']) == 1 else 's'}")
    for name, sec in doc["scenes"].items():
        if args.scene is None or name == args.scene:
            print(f"SCENE {name}: {count_words(sec)}")


def cmd_swap(args):
    with edit_patch(args.dir, args.by) as doc:
        section(doc, args.scene)["swap"][args.key] = args.asset


def cmd_hide(args):
    with edit_patch(args.dir, args.by) as doc:
        section(doc, args.scene)["set"].setdefault(args.key, {})["hidden"] = True


def no_add(sec, scene, ident):
    return f"no add {ident!r} in {scene!r}; it has: {', '.join(str(a.get('id')) for a in sec['add']) or 'none'}"


def delete_in(sec, scene, key):
    """Deletes a thing in a scene's section and returns the line that says so: an add (its id, with or without
    "add:") leaves `add`; any other key gets delete=true in `set`, and its swap goes. A key with #i is one piece of
    a batch: the game folds that piece away. ValueError: an add id the scene has not."""
    ident = key.removeprefix("add:")
    adds = [a for a in sec["add"] if a.get("id") != ident]
    if len(adds) != len(sec["add"]):
        sec["add"] = adds
        return f"DELETE add {ident}"
    if key.startswith("add:"):
        raise ValueError(no_add(sec, scene, ident))
    sec["set"].setdefault(key, {})["delete"] = True
    sec["swap"].pop(key, None)
    return f"DELETE set {key}" + ("   (one piece of a batch: it is folded away where it stood)" if "#" in key else "")


def cmd_delete(args):
    with edit_patch(args.dir, args.by) as doc:
        try:
            print(delete_in(section(doc, args.scene), args.scene, args.key))
        except ValueError as e:
            sys.exit(str(e))


def key_pos(key):
    """The x, y, z a key names ("cat:id@x,y,z", with or without #i or ~n), or None."""
    tail = key.rpartition("@")[2].split("#")[0].split("~")[0]
    try:
        parts = [float(p) for p in tail.split(",")]
    except ValueError:
        return None
    return parts if "@" in key and len(parts) == 3 else None


def cmd_dup(args):
    """A copy: of an add (by its id), of a keyed light, or of a keyed prop whose asset a pin or a swap names."""
    given = fields(args.fields)
    with edit_patch(args.dir, args.by) as doc:
        sec = section(doc, args.scene)
        adds = sec["add"]
        ident = args.key.removeprefix("add:")
        base = next((a for a in adds if a.get("id") == ident), None)
        if base is not None:
            entry = copy.deepcopy(base)
        else:
            at = key_pos(args.key)
            if at is None:
                sys.exit(f"{args.key!r} is no add id and no key with a position")
            was = dict(sec["set"].get(args.key, {}))
            pin = next((p for p in load_pins(args.dir)["pins"]
                        if ((p.get("hit") or {}).get("src") or {}).get("key") == args.key), None)
            src = ((pin or {}).get("hit") or {}).get("src") or {}
            xf = ((pin or {}).get("hit") or {}).get("node_transform") or {}
            head = args.key.split("@")[0].split(":")
            cat = src.get("cat") or (head[-2] if len(head) >= 2 else head[0])
            if cat == "light":
                entry = {"cat": "light", "type": "omni", "pos": at, "energy": 1.5, "range": 5.0, "attenuation": 1.48,
                         "color": "#ffb85c", "shadow": False}
                entry.update({k: v for k, v in was.items() if k in ("energy", "range", "attenuation", "color", "shadow")})
            else:
                asset = sec["swap"].get(args.key) or src.get("asset") or given.get("asset")
                if not asset or not str(asset).startswith("res://"):
                    sys.exit(f"no asset known for {args.key!r}: pin it in the game first, or pass asset=res://... "
                             "(or use add-prop)")
                entry = {"cat": "prop", "asset": asset, "pos": at, "rot_deg": xf.get("rotation_deg") or [0.0, 0.0, 0.0],
                         "scale": xf.get("scale") or [1.0, 1.0, 1.0], "ground": False}
                entry.update({k: v for k, v in was.items() if k in ("rot_deg", "scale")})
            if isinstance(was.get("pos"), list):
                entry["pos"] = list(was["pos"])
        if "pos" not in given:
            entry["pos"] = [float(entry["pos"][0]) + 0.5, float(entry["pos"][1]), float(entry["pos"][2])]
        entry.update(given)
        entry["id"] = next_id(adds)
        adds.append(entry)
        print(f"add {entry['id']}")


def revert_in(sec, key):
    """Drops what a section holds for a key (its set, its swap, the add it names, or "env"). False: it held nothing."""
    gone = sec["set"].pop(key, None) is not None
    gone = sec["swap"].pop(key, None) is not None or gone
    before = len(sec["add"])
    sec["add"] = [a for a in sec["add"] if a.get("id") != key.removeprefix("add:")]
    gone = gone or len(sec["add"]) != before
    if key == "env" and sec["env"]:
        sec["env"] = {}
        gone = True
    return gone


def cmd_revert(args):
    with edit_patch(args.dir, args.by) as doc:
        if not revert_in(section(doc, args.scene), args.key):
            sys.exit(f"nothing for {args.key!r} in {args.scene!r}")


cmd_rm = cmd_revert


def cmd_revert_scene(args):
    with edit_patch(args.dir, args.by) as doc:
        if args.scene not in doc["scenes"]:
            sys.exit(f"no entries for {args.scene!r} in the patch; it has: {', '.join(doc['scenes']) or 'nothing'}")
        del doc["scenes"][args.scene]


def cmd_env(args):
    with edit_patch(args.dir, args.by) as doc:
        section(doc, args.scene)["env"].update(fields(args.fields))


# --- a whole section at once (an agent's tool call, a proposal the person accepted)

def merge_section(sec, new):
    """Merges a section-shaped dict (set, add, swap, env) into a scene's section, as the game does when a proposal is
    accepted: a `set` joins the key's fields (a key that is an add's id joins that add), each `add` gets the next free
    id, `swap` and `env` join theirs. Returns the lines that say what went in."""
    said = []
    for key, values in (new.get("set") or {}).items():
        add = next((a for a in sec["add"] if a.get("id") == key.removeprefix("add:")), None)
        if add is None and key.startswith("add:"):
            raise ValueError(f"no add {key[4:]!r} here; it has: {', '.join(str(a.get('id')) for a in sec['add']) or 'none'}")
        (add if add is not None else sec["set"].setdefault(key, {})).update(values)
        said.append(f"SET {key}: {', '.join(sorted(values))}")
    for entry in new.get("add") or []:
        entry = dict(entry, id=next_id(sec["add"]))
        sec["add"].append(entry)
        said.append(f"ADD {entry['id']} {entry.get('cat', 'light')}")
    for key, asset in (new.get("swap") or {}).items():
        sec["swap"][key] = asset
        said.append(f"SWAP {key}: {asset}")
    if new.get("env"):
        sec["env"].update(new["env"])
        said.append(f"ENV {', '.join(sorted(new['env']))}")
    return said


def apply_ops(folder, scene, by, merge=None, wire=None, delete=None, revert=None):
    """Several edits of one scene as one write (one lock, one rev): a section to merge in, then `wire` ({key or add
    id: {field: value}}; null or "" takes a field out, "waypoints" is the path), then keys to delete, then keys to
    revert. Returns the lines that say what changed. ValueError: something was wrong, and nothing was written."""
    said = []
    with edit_patch(folder, by) as doc:
        sec = section(doc, scene)
        said += merge_section(sec, merge or {})
        for key, values in (wire or {}).items():
            ident = key.removeprefix("add:")
            entry = next((a for a in sec["add"] if a.get("id") == ident), None)
            if entry is None:
                if key.startswith("add:"):
                    raise ValueError(no_add(sec, scene, ident))
                entry = sec["set"].setdefault(key, {})
            behaviors = copy.deepcopy(entry.get("behaviors") or {})
            for name, value in values.items():
                if name == "waypoints":
                    entry["waypoints"] = value or []
                elif name == "role" and value not in ROLES + ("", None):
                    raise ValueError(f"role is one of {', '.join(ROLES)}, got {value!r}")
                elif value is None or value == "":
                    behaviors.pop(name, None)
                else:
                    behaviors[name] = value
            entry["behaviors"] = behaviors
            said.append(f"WIRE {key} {json.dumps(behaviors)}")
        for key in delete or []:
            said.append(delete_in(sec, scene, key))
        for key in revert or []:
            if not revert_in(sec, key):
                raise ValueError(f"nothing for {key!r} in {scene!r}: `show` prints what the patch holds")
            said.append(f"REVERT {key}")
        if not said:
            raise ValueError("nothing to apply: give a patch section, wire, delete or revert")
    return said


# --- the command line

def add_common(p):
    p.add_argument("--dir", default=None, help="the folder with annotations.json and handwave_patch.json")
    p.add_argument("--by", default=None, help="who writes (the patch's `by`; default $HANDWAVE_BY, else agent)")


def finish_common(args):
    args.dir = (args.dir or default_dir()).rstrip("/") or "/"
    args.by = args.by or default_by()
    return args


def add_solid(p):
    p.add_argument("--solid", dest="solid", action="store_true", default=None, help="the player walks into it: a collider (solid=true)")
    p.add_argument("--no-solid", dest="solid", action="store_false", help="the player walks through it (solid=false)")


def add_verbs(sub):
    """Registers the pin and patch verbs on an argparse subparsers object (patch.py's and handwave.py's)."""
    s = sub.add_parser("pins", help="list the pins (status, tags, key, builder line, diagnostics); resolve one; clear the done ones")
    s.add_argument("action", nargs="?", choices=["list", "resolve", "clear-done"], default="list")
    s.add_argument("id", nargs="?", help="resolve: the pin's id")
    s.add_argument("--reply", default="", help="resolve: what changed, shown with the pin under Show Done")
    s.add_argument("--open", action="store_true", help="only the open ones")
    s.add_argument("--tag", default=None, help="only the pins that carry this tag (qa-agent, Bug, ...)")
    s.add_argument("--source", choices=SOURCES + ("all",), default="all", help="only an agent's pins (add-pin), or only the person's (the game's overlay)")
    s.set_defaults(run=cmd_pins)
    s = sub.add_parser("add-pin", help="an agent's own pin, appended to annotations.json (source: agent); the person's pins are kept as they are")
    s.add_argument("--scene", required=True, help="the scene key: a pin's scene.key, or `state`'s SCENE")
    s.add_argument("--note", required=True, help="what is wrong, in a sentence")
    s.add_argument("--target", default=None, help="the node it is about: a key (<cat>:<id>@x,y,z, add:a1) or a node path")
    s.add_argument("--pos", default=None, help="x,y,z in world space: where the disc stands (default: the key's own place)")
    s.add_argument("--pos2d", default=None, help="x,y in viewport pixels: a pin on the screen (a HUD, a 2D scene)")
    s.add_argument("--tags", default="", help="comma-separated: Bug,Light,...")
    s.add_argument("--severity", choices=SEVERITIES, default="info")
    s.add_argument("--qa", action="store_true", help="tag it qa-agent (also done when --by names an agent)")
    s.add_argument("--by", default=argparse.SUPPRESS, help="who pins: a free string (qa-agent)")
    s.add_argument("--screenshot", default=None, help="a picture: copied to pins/pin-NNN.<ext>, the pin's `image`")
    s.add_argument("--diagnostics", default=None, help="what was measured, as a JSON object ('{\"fps\": 41}') or @<file>")
    s.add_argument("--room", default=None, help="the scene's room, in a game whose scenes have rooms (a pin's scene.room)")
    s.add_argument("--json", action="store_true", help="print the pin as it was written")
    s.set_defaults(run=cmd_add_pin)
    s = sub.add_parser("tags", help="the person's own asset tags: list, add, remove")
    s.add_argument("action", nargs="?", choices=["list", "add", "remove"], default="list")
    s.add_argument("asset", nargs="?", help="a res:// path, or actor:<id>")
    s.add_argument("tags", nargs="*")
    s.set_defaults(run=cmd_tags)
    s = sub.add_parser("resolve", aliases=["done", "resolve-pin"], help="mark a pin done, with an optional reply")
    s.add_argument("id", type=int)
    s.add_argument("reply", nargs="*")
    s.set_defaults(run=cmd_resolve)
    sub.add_parser("show", help="print the patch").set_defaults(run=cmd_show)
    s = sub.add_parser("set", help="absolute values on a keyed node, or on an add (a1, add:a1)")
    s.add_argument("scene")
    s.add_argument("key", help="a pin's hit.src.key, or an add's id (a1, add:a1)")
    s.add_argument("fields", nargs="*")
    add_solid(s)
    s.set_defaults(run=cmd_set)
    s = sub.add_parser("add-light", help="a new light")
    s.add_argument("scene")
    for axis in "xyz":
        s.add_argument(axis, type=float)
    s.add_argument("fields", nargs="*")
    s.set_defaults(run=cmd_add_light)
    s = sub.add_parser("add-prop", help="a new prop from an asset path")
    s.add_argument("scene")
    s.add_argument("asset")
    for axis in "xyz":
        s.add_argument(axis, type=float)
    s.add_argument("fields", nargs="*")
    add_solid(s)
    s.set_defaults(run=cmd_add_prop)
    s = sub.add_parser("add-actor", help="a new actor from the adapter's actor_catalog")
    s.add_argument("scene")
    s.add_argument("actor_id")
    for axis in "xyz":
        s.add_argument(axis, type=float)
    s.add_argument("fields", nargs="*")
    s.set_defaults(run=cmd_add_actor)
    s = sub.add_parser("add-zone", help="a trigger volume (box, sphere) or a point")
    s.add_argument("scene")
    s.add_argument("zone", help="box, sphere or point")
    for axis in "xyz":
        s.add_argument(axis, type=float)
    s.add_argument("fields", nargs="*", help="size=x,y,z radius=r rot=<yaw> role=... id=... action=... target=... once=true")
    s.set_defaults(run=cmd_add_zone)
    s = sub.add_parser("wire", help="a node's behaviour (role, id, action (the patch's `event`), target, once, note, params.*) and its waypoints")
    s.add_argument("scene")
    s.add_argument("key", help="a pin's hit.src.key, or an add's id (a1, add:a1)")
    s.add_argument("fields", nargs="*")
    s.add_argument("--clear", action="store_true", help="take the behaviour and the path out first")
    s.set_defaults(run=cmd_wire)
    s = sub.add_parser("summary", help="each scene's entries in numbers")
    s.add_argument("scene", nargs="?")
    s.set_defaults(run=cmd_summary)
    s = sub.add_parser("swap", help="another asset in a keyed prop's place")
    s.add_argument("scene")
    s.add_argument("key")
    s.add_argument("asset")
    s.set_defaults(run=cmd_swap)
    s = sub.add_parser("hide", help="hide a keyed node")
    s.add_argument("scene")
    s.add_argument("key")
    s.set_defaults(run=cmd_hide)
    s = sub.add_parser("delete", aliases=["del"], help="delete a thing: an add leaves the patch, a keyed node gets delete=true")
    s.add_argument("scene")
    s.add_argument("key", help="a pin's hit.src.key, or an add's id (a1, add:a1)")
    s.set_defaults(run=cmd_delete)
    s = sub.add_parser("dup", help="a copy of an add, a keyed light or a pinned prop")
    s.add_argument("scene")
    s.add_argument("key")
    s.add_argument("fields", nargs="*")
    s.set_defaults(run=cmd_dup)
    s = sub.add_parser("revert", aliases=["rm"], help="drop one entry: a key, an add id, or env")
    s.add_argument("scene")
    s.add_argument("key")
    s.set_defaults(run=cmd_revert)
    s = sub.add_parser("revert-scene", help="drop every entry of a scene")
    s.add_argument("scene")
    s.set_defaults(run=cmd_revert_scene)
    s = sub.add_parser("env", help="the scene's ambient and sun energy")
    s.add_argument("scene")
    s.add_argument("fields", nargs="+")
    s.set_defaults(run=cmd_env)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    add_common(p)
    add_verbs(p.add_subparsers(dest="cmd", required=True))
    args = finish_common(p.parse_args())
    args.run(args)


if __name__ == "__main__":
    main()

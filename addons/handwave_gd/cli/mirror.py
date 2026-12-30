#!/usr/bin/env python3
"""handwave.gd's Live Agent Mirror, the agent's side. Python 3 standard library only.

Two files of the handwave folder, beside the pins and the patch:

  live_state.json   written by the running overlay (at most twice a second, only when something changed): the scene,
                    the camera, the mode, the locked and hovered targets, the patch's counts, the open pins, the
                    zones with their behaviour, and what the person did with each proposal. Read here, never written.
  proposals.json    written here (and by the game, which sets a proposal's status): patches that are not applied yet.
                    The game draws a pending one as ghosts with Accept, Tweak and Dismiss. Every writer reads the
                    file again under its lock and changes one proposal: no writer puts back a list it read earlier.

  view_pin.json     written here and by the editor's pins panel (▶ In Game), never by the game: "go to this pin".
                    The running game looks at it twice a second and goes to each rev once, and not after `expires`.

Every read and write goes through patch.py's file protocol: nothing here opens a lock or a .tmp of its own.
handwave.py (`state`, `wires`, `propose`, `proposals`, `view-pin`) and mcp/server.py are thin layers on these functions.
"""
import json
import os
import re
import time

import patch

STATE_FILE = "live_state.json"
PROPOSALS_FILE = "proposals.json"
VIEW_FILE = "view_pin.json"
VIEW_TTL_S = 30.0  # how long a request waits for a game. handwave_pins.gd (VIEW_TTL_S, write_view_pin) is the same: change both
STATUSES = ("pending", "accepted", "tweaked", "dismissed", "withdrawn")
# What sets a behaviour off, by its role. handwave_zones.gd (WHEN) holds the same words: change both.
WHEN = {"trigger": "the player enters", "interact": "the player interacts", "door": "the door is used", "spawn": "the scene starts",
        "camera": "the shot is called", "patrol": "it patrols", "loot": "it is looted"}
WHEN_ELSE = "it fires"
ASKS = ("trigger", "interact", "custom")  # the roles that do nothing until an action is chosen. handwave_zones.gd (ASKS): change both


def state_path(folder):
    return os.path.join(folder, STATE_FILE)


def proposals_path(folder):
    return os.path.join(folder, PROPOSALS_FILE)


def view_pin_path(folder):
    return os.path.join(folder, VIEW_FILE)


# --- view_pin.json

def view_pin(folder, ident, ttl=VIEW_TTL_S):
    """Asks the running game to go to a pin: its place, its camera, its target locked. Writes view_pin.json whole
    ({version, rev, id, written, expires, pin}) and returns it. A game that starts before `expires` goes there too.
    ValueError when the folder has no such pin."""
    pin = patch.find_pin(folder, ident)
    if pin is None:
        have = ", ".join(f"#{p.get('id')}" for p in patch.load_pins(folder)["pins"]) or "none"
        raise ValueError(f"no pin {str(ident).lstrip('#')!r} in {folder}; there are: {have}")
    path = view_pin_path(folder)
    with patch.hold(path):
        was = patch.read(path, {})
        stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
        doc = {"version": 1, "rev": int(was.get("rev", 0) if isinstance(was, dict) else 0) + 1, "id": int(pin["id"]), "written": stamp,
               "expires": round(time.time() + float(ttl), 3), "pin": pin}
        patch.write(path, doc)
    return doc


# --- live_state.json

def pid_alive(pid):
    """False only when this machine can say the process is gone. Elsewhere (no pid, not POSIX) the answer is True."""
    if os.name != "posix" or not isinstance(pid, (int, float)) or int(pid) <= 0:
        return True  # Limit: no liveness test off POSIX (os.kill there ends the process); a crashed game reads as live until its next start
    try:
        os.kill(int(pid), 0)
    except ProcessLookupError:
        return False
    except OSError:
        return True
    return True


def load_state(folder):
    """{state (the file, or None), live, stale, why, editor}. `live` is true while the game runs with F2 open or Live Track on;
    else `stale` is true and `why` says what the state is: the last one of a game that left, or of a collapsed overlay.
    `editor` is what the open Godot editor shows (editor.context: live, the open scenes, the active one, the
    selection), or None when no editor wrote a state here."""
    import editor  # here, not at the top: editor.py imports this module
    path = state_path(folder)
    ctx = editor.context(folder)  # what the open Godot editor shows, or None: there with or without a running game
    if not os.path.exists(path):
        return {"state": None, "live": False, "stale": True, "editor": ctx,
                "why": f"no game is running here: {path} is not there. Start the game (a debug build) and press F2."}
    doc = patch.read(path, {})
    why = ""
    if doc.get("running") is False:
        why = f"the game left at {doc.get('written', '?')}: this is its last state. Start it and press F2 for a live one."
    elif not pid_alive(doc.get("pid")):
        why = (f"the game's process ({doc.get('pid')}) is not running on this machine: this is its last state, from "
               f"{doc.get('written', '?')}. Start the game and press F2 for a live one.")
    elif not (doc.get("mode") or {}).get("open", False) and not isinstance(doc.get("tracking"), dict):
        why = "the overlay is collapsed: this is the state it closed with. Press F2 in the game for a live one."
    return {"state": doc, "live": why == "", "stale": why != "", "why": why, "editor": ctx}


def target_words(t):
    """One line for a locked or hovered target."""
    if not t:
        return "none"
    light = t.get("light") or {}
    words = f"{t.get('key') or '(floor)'}  {t.get('class', '')} {t.get('name', '')}".rstrip()
    if t.get("pos"):
        words += "  pos " + ",".join(f"{float(v):g}" for v in t["pos"])
    if light:
        words += f"  light {light.get('total', '?')} {light.get('verdict', '')}".rstrip()
    if t.get("behaviors"):
        words += f"  behaviors {json.dumps(t['behaviors'])}"
    if t.get("scope"):
        words += f"  scope: {t['scope']}"
    return words


def state_lines(got):
    """The state as the lines `handwave.py state` prints."""
    import editor
    doc = got["state"]
    ctx = got.get("editor")
    if doc is None:
        return [f"STATE none: {got['why']}"] + ([editor.context_line(ctx)] if ctx is not None else [])
    scene, mode, cam, held = doc.get("scene") or {}, doc.get("mode") or {}, doc.get("camera") or {}, doc.get("patch") or {}
    out = [f"STATE rev {doc.get('rev', 0)} written {doc.get('written', '?')}  " + ("LIVE" if got["live"] else f"STALE: {got['why']}"),
           f"SCENE {scene.get('key', '?')}" + (f" ({scene['place']})" if scene.get("place") else "") + (f"  {scene['file']}" if scene.get("file") else ""),
           f"MODE open={str(bool(mode.get('open'))).lower()} stage={str(bool(mode.get('stage'))).lower()} tool={mode.get('tool', '?')}"
           f" placing_waypoints={str(bool(mode.get('placing_waypoints'))).lower()} picking_target={str(bool(mode.get('picking_target'))).lower()}"]
    track = doc.get("tracking")
    coords = lambda v: ",".join(f"{float(x):g}" for x in v) if isinstance(v, list) else "?"
    if isinstance(track, dict):
        pose = " ".join(f"{key} {coords(track[key])}" for key in ("pos", "facing", "velocity") if key in track)
        room = f"  room {scene['room']}" if scene.get("room") else ""
        out.append("TRACK " + (pose or "no player") + room)
    beacon = doc.get("beacon")
    if isinstance(beacon, dict):
        out.append(f"BEACON {beacon.get('label', '?')}  pos {coords(beacon.get('pos'))}  {beacon.get('distance_m', '?')} m")
    if isinstance(track, dict) and not mode.get("open"):
        return out + ["Tracking only. Open F2 to inspect targets, zones and proposals.", editor.context_line(ctx)]
    if cam:
        lens = f"fov {cam.get('fov')}" if cam.get("projection", "perspective") == "perspective" else f"size {cam.get('size')}"
        out.append(f"CAMERA pos {','.join(f'{float(v):g}' for v in cam.get('pos') or [])} rot_deg {','.join(f'{float(v):g}' for v in cam.get('rot_deg') or [])}"
                   f" {lens} stage={str(bool(cam.get('stage'))).lower()}")
    out.append(f"LOCKED {target_words(doc.get('locked'))}")
    out.append(f"HOVER {target_words(doc.get('hover'))}")
    out.append(f"PATCH rev {held.get('rev', 0)}: {held.get('entries', 0)} entries here, {held.get('orphans', 0)} orphans")
    out.append("PINS open: " + (", ".join(f"#{i}" for i in doc.get("pins") or []) or "none"))
    zones = doc.get("zones") or []
    out.append(f"ZONES {len(zones)}" + ("" if zones else "   (none in this scene)"))
    for z in zones:
        size = f" size {z['size']}" if z.get("size") else (f" radius {z['radius']}" if z.get("radius") is not None else "")
        out.append(f"  {z.get('kind', '?'):7} {z.get('name', '?')}  {z.get('key', '')}{size}" + (f"  path {len(z['waypoints'])}" if z.get("waypoints") else ""))
    props = doc.get("proposals") or []
    out.append("PROPOSALS " + (", ".join(f"{p.get('id')} {p.get('state')}" for p in props) or "none"))
    todo = doc.get("checklist")
    if isinstance(todo, dict) and int(todo.get("total", 0)) > 0:
        title = f" {todo['title']}:" if todo.get("title") else ""
        out.append(f"TODO{title} {todo.get('passed', 0)} passed, {todo.get('failed', 0)} failed, {todo.get('skipped', 0)} skipped, {todo.get('pending', 0)} pending (of {todo.get('total', 0)})")
    bms = doc.get("bookmarks")
    if isinstance(bms, dict) and (int(bms.get("total", 0)) > 0 or bms.get("auto")):
        act = f" active={bms['active']}" if bms.get("active") else ""
        stale = f" stale={bms['stale']}" if bms.get("stale") else ""
        auto = f" auto={','.join(bms['auto'])}" if bms.get("auto") else ""
        held = f" held_capture=rev{bms['pending_capture']}" if bms.get("pending_capture") else ""
        out.append(f"BOOKMARKS {bms.get('scene', 0)} here (of {bms.get('total', 0)}){act}{stale}{auto}{held}")
    perf = doc.get("perf")
    if isinstance(perf, dict) and int(perf.get("samples", 0)) > 0:
        sp = f"  {perf['spikes']} spike{'' if perf['spikes'] == 1 else 's'}" if perf.get("spikes") else ""
        worst = perf.get("worst") if isinstance(perf.get("worst"), dict) else {}
        site = f"  at {worst['site']}" if worst.get("site") else ""
        out.append(f"PERF p95 {perf.get('p95_ms', '?')}ms  peak {perf.get('max_ms', '?')}ms  max_draws {perf.get('max_draws', 0)}{sp}{site}")
    span = patch.measure_words(doc.get("measure"))
    if span:
        ends = doc["measure"]
        out.append("MEASURE " + span[len("measure "):] + f"  from {coords(ends.get('from'))} to {coords(ends.get('to'))}")
    out.append(editor.context_line(ctx))
    return out


# --- wires: a node's behaviour as When -> Action -> Target

def sentence(behaviors):
    """"When the player enters (once) -> Turn off -> Target Lantern". The action is the patch's `event`, as words; with
    none, a trigger, an interact and a custom say "Choose an action" and any other role says itself. A trigger's old
    "enter" says when, not what: it is no action. handwave_zones.gd's sentence() is the same."""
    b = behaviors or {}
    role = str(b.get("role") or "none")
    ident = str(b.get("id") or "")
    when = WHEN.get(role, WHEN_ELSE) + (" (once)" if b.get("once") is True else "")
    do = str(b.get("event") or "").replace("_", " ")
    if do == "enter" and role == "trigger":
        do = ""
    if do:
        do = do[0].upper() + do[1:]
    elif role in ASKS:
        do = "Choose an action"
    elif role == "none":
        do = ident or "Nothing yet"
    else:
        do = role[0].upper() + role[1:] + (" " + ident if ident else "")
    return f"When {when} -> {do} -> Target {b.get('target') or 'itself'}"


def wires(folder, scene=None):
    """{live, why, scene, wires, broken}: every node that carries behaviour or a path, from the running game's zones
    (when its state is for `scene`, or no scene is named) and from the patch. A row is {scene, key, name, kind,
    behaviors, waypoints (how many), source ("game" or "patch"), summary, target, status, reason}. status: "none" (no
    target), "ok" (the target is there and can do the action), "metadata" (it is there, and the game says it has no
    such action: `reason` says so, and the wire is metadata only), "missing" (the game looked and found no such node)
    or "unverified" (no game to ask)."""
    got = load_state(folder)
    doc = got["state"] or {}
    here = (doc.get("scene") or {}).get("key")
    rows, known = [], set()
    if doc and (scene is None or scene == here):
        for z in doc.get("zones") or []:
            b = z.get("behaviors") or {}
            if not b and not z.get("waypoints"):
                continue
            known.add((here, z.get("key")))
            target = str(b.get("target") or "")
            rows.append({"scene": here, "key": z.get("key", ""), "name": z.get("name", ""), "kind": z.get("kind", ""), "behaviors": b,
                         "waypoints": len(z.get("waypoints") or []), "source": "game", "summary": sentence(b), "target": target,
                         "status": "none" if not target else ("missing" if not z.get("target_ok") else
                                                              ("metadata" if z.get("target_status") == "metadata_only" else "ok")),
                         "reason": str(z.get("target_reason") or "")})
    names = {str(v) for z in doc.get("zones") or [] for v in (z.get("name"), z.get("key"), (z.get("behaviors") or {}).get("id")) if v}
    for name, sec in patch.load_patch(folder)["scenes"].items():
        if scene is not None and name != scene:
            continue
        held = [(key, e) for key, e in (sec.get("set") or {}).items()] + [(f"add:{a.get('id')}", a) for a in sec.get("add") or []]
        ids = names | {str(v) for key, e in held for v in (key, key.removeprefix("add:"), (e.get("behaviors") or {}).get("id")) if v}
        for key, entry in held:
            b = entry.get("behaviors") or {}
            if (not b and not entry.get("waypoints")) or (name, key) in known or entry.get("delete") is True:
                continue
            target = str(b.get("target") or "")
            rows.append({"scene": name, "key": key, "name": str(b.get("id") or key), "kind": str(entry.get("zone") or entry.get("cat") or "node"),
                         "behaviors": b, "waypoints": len(entry.get("waypoints") or []), "source": "patch", "summary": sentence(b), "target": target,
                         "status": "none" if not target else ("ok" if target in ids else "unverified"), "reason": ""})
    tracking_only = got["live"] and not (doc.get("mode") or {}).get("open")
    why = "tracking only. Press F2 for live wires." if tracking_only else got["why"]
    return {"live": got["live"] and not tracking_only, "why": why, "scene": scene or here, "wires": rows,
            "broken": sum(1 for r in rows if r["status"] == "missing")}


STATUS_WORDS = {"none": "", "ok": "   [target ok]", "metadata": "   [METADATA ONLY: the target has no such action]", "missing": "   [MISSING TARGET: no node has that id, name or key]",
                "unverified": "   [target unverified: no live game to ask]"}


def wire_lines(got):
    out = []
    if not got["live"]:
        out.append(f"NOTE  {got['why']}")
    for r in got["wires"]:
        path = f"   path {r['waypoints']}" if r["waypoints"] else ""
        out.append(f"WIRE {r['name']} ({r['scene']} {r['key']}, {r['kind']}, from the {r['source']})")
        said = f"   [METADATA ONLY: {r['reason']}]" if r["status"] == "metadata" and r.get("reason") else STATUS_WORDS[r["status"]]
        out.append(f"     {r['summary']}{said}{path}")
    if not got["wires"]:
        out.append("no wires: no node here carries behaviour or a path")
    elif got["broken"]:
        out.append(f"BROKEN {got['broken']}: set each target to a node's id, name or key (handwave.py wire <scene> <key> target=<id>), or pick it in the game")
    return out


# --- proposals.json

def load_proposals(folder):
    doc = patch.read(proposals_path(folder), {"version": 1, "rev": 0, "proposals": []})
    if not isinstance(doc.get("proposals"), list):
        doc["proposals"] = []
    return doc


def _normalize_variants(variants):
    if variants is None:
        return None
    if not isinstance(variants, list) or not variants:
        raise ValueError("variants must be a non-empty array of {label?, note?, patch} objects")
    out = []
    for idx, raw in enumerate(variants):
        if not isinstance(raw, dict) or not isinstance(raw.get("patch"), dict):
            raise ValueError(f"variant #{idx + 1} must be an object with a `patch` dict")
        label = str(raw.get("label") or "").strip()
        if not label:
            label = chr(ord("A") + idx) if idx < 26 else f"V{idx + 1}"
        item = {"label": label, "patch": raw["patch"]}
        if raw.get("note") is not None and str(raw.get("note")).strip():
            item["note"] = str(raw["note"]).strip()
        out.append(item)
    return out


def propose(folder, scene, note, section, by, pin=None, ident=None, force=False, variants=None):
    """Adds a pending proposal (a scene's section that is not applied yet) and returns its id. The read, the edit and
    the write are one step under the file's lock: the file is read again there, so every other proposal goes back
    as the file holds it now, with the status the game or another agent gave it. With no `ident` the id is the next
    p<n>: one is never given out twice. With `ident` the call can be made again: a new id is added; a pending one
    with that id is brought up to date in place (nothing is written when it already says the same); one the person
    decided, or that was withdrawn, is refused (ValueError) unless `force` makes it pending again. Optional
    `variants` is a list of {label?, note?, patch} options the person can step through in place."""
    path = proposals_path(folder)
    if ident is not None and not re.fullmatch(r"[\w.-]+", str(ident)):
        raise ValueError(f"a proposal's id is letters, digits, '_', '.' and '-' (lamp-fix, p7), got {ident!r}")
    norm_variants = _normalize_variants(variants)
    base_patch = section if section is not None else (norm_variants[0]["patch"] if norm_variants else None)
    with patch.hold(path):
        doc = load_proposals(folder)
        top = max([int(m.group(1)) for m in (re.fullmatch(r"p(\d+)", str(p.get("id", ""))) for p in doc["proposals"]) if m] or [0])
        stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
        entry = {"id": f"p{top + 1}" if ident is None else str(ident), "by": by, "note": note, "scene": scene, "status": "pending", "time": stamp,
                 "patch": base_patch}
        if norm_variants is not None:
            entry["variants"] = norm_variants
        if pin is not None:
            entry["pin"] = int(pin)
        found = next((p for p in doc["proposals"] if isinstance(p, dict) and str(p.get("id")) == entry["id"]), None)
        if found is None:
            doc["proposals"].append(entry)
        else:
            was = found.get("status", "pending")
            if was != "pending" and not force:
                raise ValueError(f"proposal {entry['id']} is {was}" + (f" (decided {found['decided']})" if found.get("decided") else "")
                                 + ": it is not made pending again behind the person's back. Propose it under another id, or pass --force (the tool's "
                                 "`force`) when the person asked to see it again")
            if was == "pending" and all(found.get(k) == entry.get(k) for k in ("by", "note", "scene", "patch", "pin", "variants")):
                return entry["id"]  # the same call again: nothing to write
            if was != "pending":
                entry["revived"] = stamp  # it was decided before: `was` says how
                entry["was"] = was
            found.pop("decided", None)
            found.pop("pin", None)
            found.pop("variants", None)
            if was != "pending":
                found.pop("reason", None)
                found.pop("tweaked_patch", None)
                found.pop("tweaked_at", None)
                found.pop("chosen_variant", None)
            found.update(entry, time=found.get("time", stamp), updated=stamp)
        doc["version"] = 1
        doc["rev"] = int(doc.get("rev", 0)) + 1
        doc["written"] = stamp
        patch.write(path, doc)
    return entry["id"]


def withdraw(folder, ident):
    """A pending proposal is taken back: its ghost leaves the game. ValueError when there is none, or it was decided."""
    path = proposals_path(folder)
    with patch.hold(path):
        doc = load_proposals(folder)
        found = next((p for p in doc["proposals"] if str(p.get("id")) == str(ident)), None)
        if found is None:
            raise ValueError(f"no proposal {ident!r}; there are: {', '.join(str(p.get('id')) for p in doc['proposals']) or 'none'}")
        if found.get("status", "pending") != "pending":
            raise ValueError(f"proposal {ident} is {found.get('status')}: only a pending one can be withdrawn")
        found["status"] = "withdrawn"
        found["decided"] = time.strftime("%Y-%m-%dT%H:%M:%S")
        doc["rev"] = int(doc.get("rev", 0)) + 1
        doc["written"] = found["decided"]
        patch.write(path, doc)


def proposal_lines(doc, pending_only=False):
    out = []
    for p in doc["proposals"]:
        status = p.get("status", "pending")
        if pending_only and status != "pending":
            continue
        sec = p.get("patch") or {}
        out.append(f"{p.get('id')} {status:9} {p.get('scene', '')}  by {p.get('by', '?')}" + (f"  pin #{p['pin']}" if p.get("pin") is not None else "")
                   + f"  {p.get('note', '')}")
        out.append(f"     patch {patch.count_words(sec)}" + (f"   decided {p['decided']}" if p.get("decided") else ""))
        if isinstance(p.get("variants"), list) and p["variants"]:
            labels = " | ".join(str(v.get("label") or f"#{i + 1}") for i, v in enumerate(p["variants"]) if isinstance(v, dict))
            chosen = p.get("chosen_variant")
            chosen_s = f"   chosen {chosen.get('label', '?')} (#{int(chosen.get('index', 0)) + 1})" if isinstance(chosen, dict) else ""
            out.append(f"     variants {labels}{chosen_s}")
        if p.get("reason"):
            out.append(f"     reason {p['reason']}")
        if isinstance(p.get("tweaked_patch"), dict) and p["tweaked_patch"]:
            out.append(f"     tweaked {patch.count_words(p['tweaked_patch'])}" + (f"   at {p['tweaked_at']}" if p.get("tweaked_at") else ""))
    return out or ["no pending proposals" if pending_only else "no proposals"]

#!/usr/bin/env python3
"""handwave.gd's editor bridge, the agent's side. Python 3 standard library only; no socket.

Two more files of the handwave folder. Each has one writing side, so neither can lose the other's change:

  editor_state.json   written by the open Godot editor (the plugin, at most twice a second, only when something
                      changed): its pid, the open scenes with the active one and the unsaved ones, the selection,
                      and `acks`: its answer to each request it has finished. Read here, never written.
  editor_queue.json   written here: `requests`, each one promotion for one scene the editor has open, as
                      operations on node paths, with the time after which it must not be applied any more.

`promote --apply` writes a .tscn on disk. A scene the editor holds open is not written there: the editor would
ask to reload it, or save its own copy over the promotion. Its edit is sent here instead. tscn.py makes the edit as
it always does, ops_between() reads the scene before and after it section by section into operations (set, unset,
add, remove, swap, env), and the editor applies them as one undo step. Nothing here resolves a key: tscn.py is the
only place that does.

Every read and write goes through patch.py's file protocol.
"""
import os
import re
import time

import mirror
import patch
import tscn

STATE_FILE = "editor_state.json"
QUEUE_FILE = "editor_queue.json"
WAIT_S = 15.0  # how long a request may wait for the editor: after it the editor must not apply it
GRACE_S = 2.0  # after that, how long the answer of an apply that began in time may still take
POLL_S = 0.1
RES_RE = re.compile(r'^\s*(Sub|Ext)Resource\("([^"]*)"\)\s*$')
TRANSFORM_PARTS = ("position", "rotation", "rotation_degrees", "scale")  # what `transform` holds all of


def state_path(folder):
    return os.path.join(folder, STATE_FILE)


def queue_path(folder):
    return os.path.join(folder, QUEUE_FILE)


# --- editor_state.json

def load(folder):
    """{state, live, why} of the editor's state, or None when no editor ever wrote one here. `live` is true while
    that editor runs on this machine."""
    path = state_path(folder)
    if not os.path.exists(path):
        return None
    doc = patch.read(path, {})
    if not doc.get("pid") and doc.get("running") is False and not doc.get("scenes"):
        return None  # the game wrote the file for its own key (`hud`): no editor wrote a state here
    why = ""
    if doc.get("running") is False:
        why = f"the editor closed at {doc.get('written', '?')}"
    elif not mirror.pid_alive(doc.get("pid")):
        why = f"the editor's process ({doc.get('pid')}) is not running on this machine: its state is from {doc.get('written', '?')}"
    return {"state": doc, "live": why == "", "why": why}


def context(folder):
    """What the editor shows, for `state` and the scene snapshot: {live, why, pid, project, active, scenes
    [{path, unsaved}], selection [{path, class}], playing, written}, or None when no editor wrote a state here."""
    got = load(folder)
    if got is None:
        return None
    doc = got["state"]
    out = {"live": got["live"], "why": got["why"]}
    out.update({k: doc.get(k) for k in ("pid", "project", "active", "scenes", "selection", "playing", "written")})
    return out


def context_line(ctx):
    """One line for `state`: EDITOR live pid 12: active res://a.tscn; open a.tscn*, b.tscn; selected Props/Crate."""
    if ctx is None:
        return "EDITOR none: no Godot editor with the handwave.gd plugin wrote a state here"
    if not ctx["live"]:
        return f"EDITOR closed: {ctx['why']}"
    scenes = ", ".join(os.path.basename(str(s.get("path", ""))) + ("*" if s.get("unsaved") else "") for s in ctx.get("scenes") or [])
    picked = ", ".join(f"{s.get('path')} ({s.get('class')})" for s in ctx.get("selection") or [])
    return (f"EDITOR live pid {ctx.get('pid')}: active {ctx.get('active') or 'no scene'}; open {scenes or 'none'}   (* unsaved)"
            f"; selected {picked or 'nothing'}" + ("; a game is playing" if ctx.get("playing") else ""))


def holds(folder, repo, rel):
    """True when a live editor of this project has the scene file open: its promotion goes through the editor."""
    got = load(folder)
    if got is None or not got["live"]:
        return False
    doc = got["state"]
    if doc.get("project") and os.path.realpath(str(doc["project"])) != os.path.realpath(repo):
        return False
    return any(s.get("path") == res_path(rel) for s in doc.get("scenes") or [])


def res_path(rel):
    return "res://" + rel.replace(os.sep, "/")


# --- a scene before and after tscn.py's edit, as operations on node paths

def _value(scene, was, text, where):
    """One property value as the editor takes it: {"value": <the .tscn's own text>}, {"load": <res:// path>} for an
    ext_resource, or {"new": {type, props}} for a sub_resource this edit made."""
    m = RES_RE.match(text)
    if m is None:
        if "SubResource(" in text or "ExtResource(" in text:
            raise ValueError(f"{where} holds a resource inside a value: the editor bridge has no operation for it")
        return {"value": text}
    kind, ident = m.groups()
    if kind == "Ext":
        path = scene.ext_path(ident)
        if not path:
            raise ValueError(f"{where} names ext_resource {ident!r}, which the scene has not")
        return {"load": path}
    made = next((s for s in scene.sections if s.kind == "sub_resource" and s.attr("id") == ident), None)
    if made is None or any(s.kind == "sub_resource" and s.attr("id") == ident for s in was.sections):
        raise ValueError(f"{where} points at sub_resource {ident!r}, which this edit did not make: the editor bridge has no operation for it")
    return {"new": {"type": made.attr("type", ""), "props": {name: _value(scene, was, made.get(name), where)["value"] for name, _i, _j in made.props()}}}


def _world(scene, path, prop):
    """The world transform a node's `transform` or `position` line gives it, as .tscn text, or None (a 2D node, or a
    parent that is not in the file). The editor places the node through its own live parents with it."""
    if prop not in ("transform", "position") or scene.is_flat(scene.node(path)):
        return None
    world = scene.world(path)
    return None if world is None else tscn.fmt_transform(world)


def _props(scene, was, path, names, where):
    out = []
    for name in names:
        row = dict(_value(scene, was, scene.node(path).get(name), f"{where}: {name}"), prop=name)
        world = _world(scene, path, name)
        if world is not None:
            row["world"] = world
        out.append(row)
    return out


def ops_between(was, now):
    """The operations that turn the scene `was` into `now` (two tscn.Scene of one file, before and after an edit):

      {"op": "set", "node", "prop", "value" | "load" | "new", ["world"]}     one property of a node
      {"op": "unset", "node", "prop"}                                       a property line that left: the default again
      {"op": "swap", "node", "instance"}                                    another scene in an instance's place
      {"op": "add", "parent", "name", "type" | "instance", "props": [...]}  a new node; parents come before children
      {"op": "remove", "node"}                                              a node, with what is under it
      {"op": "env", "prop", "value"}                                        the scene's own Environment

    `node` is a path below the scene's root ("." is the root). ValueError: the edit holds something no operation
    says (nothing tscn.promote_section writes today)."""
    old, new = was.nodes(), now.nodes()
    ops = []
    for path, section in new.items():
        if path not in old:
            continue
        before = {name: old[path].get(name) for name, _i, _j in old[path].props()}
        after = {name: section.get(name) for name, _i, _j in section.props()}
        if was.instance_path(old[path]) != now.instance_path(section):
            ops.append({"op": "swap", "node": path, "instance": now.instance_path(section)})
        whole = after.get("transform") != before.get("transform") and "transform" in after
        for name in before:
            if name not in after and not (whole and name in TRANSFORM_PARTS):
                ops.append({"op": "unset", "node": path, "prop": name})
        changed = [name for name in after if after[name] != before.get(name)]
        ops += [dict(row, op="set", node=path) for row in _props(now, was, path, changed, path)]
    for path, section in new.items():
        if path in old:
            continue
        op = {"op": "add", "parent": section.attr("parent", "."), "name": section.attr("name", "")}
        if now.instance_path(section):
            op["instance"] = now.instance_path(section)
        else:
            op["type"] = section.attr("type", "Node")
        op["props"] = _props(now, was, path, [name for name, _i, _j in section.props()], path)
        ops.append(op)
    gone = [path for path in old if path not in new]
    ops += [{"op": "remove", "node": path} for path in gone if not any(path.startswith(top + "/") for top in gone)]
    for section in now.sections:
        if section.kind != "sub_resource":
            continue
        before = next((s for s in was.sections if s.kind == "sub_resource" and s.attr("id") == section.attr("id")), None)
        if before is None or before.body == section.body:
            continue
        if section.attr("type") != "Environment":
            raise ValueError(f"the edit changes sub_resource {section.attr('id')!r} ({section.attr('type')}): the editor bridge has no operation for it")
        for name, _i, _j in section.props():
            if section.get(name) != before.get(name):
                ops.append({"op": "env", "prop": name, "value": section.get(name)})
    return ops


# --- editor_queue.json

def find_ack(folder, ident):
    got = load(folder)
    for ack in ((got or {}).get("state") or {}).get("acks") or []:
        if ack.get("id") == ident:
            return ack
    return None


def request(folder, scene, ops, by, note="", wait=None):
    """Sends one promotion to the editor and waits for its answer: the ack ({id, status "applied" or "refused",
    message, saved, ...}), or {"status": "timeout", "message"} when none came. The request holds its own deadline;
    the editor does not apply it after that, so an answer that never came is an edit that was never made."""
    wait = WAIT_S if wait is None else wait
    path = queue_path(folder)
    now = time.time()
    ident = f"e{int(now * 1000)}_{os.getpid()}"
    stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
    with patch.hold(path):
        doc = patch.read(path, {"version": 1, "rev": 0, "requests": []})
        kept = [r for r in doc.get("requests") or [] if isinstance(r, dict) and float(r.get("expires") or 0.0) > now]
        kept.append({"id": ident, "by": by, "note": note, "time": stamp, "expires": round(now + wait, 3), "scene": scene, "ops": ops})
        patch.write(path, {"version": 1, "rev": int(doc.get("rev", 0)) + 1, "written": stamp, "requests": kept})
    while True:
        ack = find_ack(folder, ident)
        if ack is not None:
            return ack
        got = load(folder)
        if got is None or not got["live"]:
            return {"id": ident, "status": "timeout", "message": "the editor closed before it answered" + (f" ({got['why']})" if got else "")}
        if time.time() >= now + wait + GRACE_S:
            return {"id": ident, "status": "timeout", "message": f"the editor did not answer within {wait:g} s (a dialog open in it, or it is busy)"}
        time.sleep(POLL_S)

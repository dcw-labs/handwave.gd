#!/usr/bin/env python3
"""handwave.gd's MCP server: the handwave folder as tools, for an agent that has tools and no shell.

  python3 addons/handwave_gd/mcp/server.py [--dir <folder>] [--project <dir>]  speak MCP over stdio (JSON-RPC 2.0)
  python3 addons/handwave_gd/mcp/server.py --selftest                           its checks, in a temporary folder: no Godot, no network

Python 3 standard library only. It holds no state and opens no port: each tool reads or writes one file of the
folder, through the same code as the CLI (cli/patch.py, cli/promote.py, cli/tscn.py, cli/mirror.py, cli/editor.py), so the lock,
the .tmp and rename, and `rev` are the CLI's. Stop it and nothing is lost; run two and they do not fight. It never
looks at who called it and calls no model.

The folder is --dir, else $HANDWAVE_OUT, else the project's configured adapter OUT_DIR / .handwave (when --project
or $HANDWAVE_PROJECT or the working directory is a Godot project). `handwave.py init --mcp` (or `--agents`) writes
both `.mcp.json` and `.agents/plugins/handwave/mcp_config.json`.

The tools: handwave_scene_snapshot, handwave_list_pins, handwave_add_pin, handwave_inspect_wires, handwave_propose_patch,
handwave_apply_patch, handwave_promote, handwave_view_pin, handwave_get_checklist, handwave_set_checklist,
handwave_get_events, handwave_reply, handwave_set_agent_status, handwave_list_bookmarks, handwave_set_bookmark,
handwave_view_bookmark, handwave_capture_bookmarks, handwave_set_auto_capture. Each has a CLI verb that does the same (`handwave.py --skill`).
"""
import argparse
import io
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
from contextlib import redirect_stderr, redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "cli"))
import handwave  # noqa: E402  the CLI: promote, the schemas, the checked propose
import checklist  # noqa: E402  checklist.json: playtest todo list
import bookmarks  # noqa: E402  bookmarks.json: camera bookmarks + capture
import inbox  # noqa: E402  requests.json, agent_state.json, unified events
import editor  # noqa: E402  editor_state.json, editor_queue.json
import mirror  # noqa: E402  live_state.json, proposals.json, wires
import patch  # noqa: E402  the file protocol and the patch

NAME = "handwave"
PROJECT = None  # set from --project / $HANDWAVE_PROJECT when launched from outside the project root
PROTOCOLS = ("2025-06-18", "2025-03-26", "2024-11-05")  # the newest first; a client that asks for another gets the newest
SECTION = {"type": "object", "description": "One scene's section, in the shape of handwave_patch.json: "
           '{"set": {"<key>": {"pos": [x, y, z], "rot_deg": [x, y, z], "scale": [x, y, z], "hidden": true, "delete": true, "energy": 2.0, '
           '"range": 6.0, "color": "#ffb45a", "behaviors": {"role": "door", "target": "cellar"}, "waypoints": [[x, y, z]]}}, '
           '"add": [{"cat": "light" | "prop" | "actor" | "zone", "pos": [x, y, z], ...}], "swap": {"<key>": "res://..."}, '
           '"env": {"ambient_energy": 0.3}}. Values are absolute, in world space. A <key> is a pin\'s key or a snapshot\'s locked.key.'}
TOOLS = [
    {"name": "handwave_scene_snapshot",
     "description": "What the running game shows now (live_state.json): the scene, the camera, the mode, the locked and hovered targets with "
                    "their light reading and behaviour, the patch's counts, the open pins, the zones, and what the person did with each proposal "
                    "(shown, accepted, tweaked, dismissed). Read only. A chosen walking guide adds beacon. "
                    "When collapsed the state is stale unless the player enabled Live Track (tracking contains the available player pose, "
                    "without live zones or proposals). "
                    "`editor` is what the open Godot editor shows (editor_state.json), with or without a running game: whether it is live, the open "
                    "scenes with the active and the unsaved ones, and the selected node paths; null when no editor is there.",
     "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False}},
    {"name": "handwave_list_pins",
     "description": "The notes the person pinned in the game (annotations.json) and the pins an agent added (handwave_add_pin), the open ones by "
                    "default: note, tags, scene, the target's key, the builder line that made it, what the sensors measured, the picture's path, what "
                    "the live patch already holds for it, and who made it (`source`: \"overlay\" is the person, \"agent\" an agent, with its `by` and "
                    "`severity`). Read only.",
     "inputSchema": {"type": "object", "properties": {"all": {"type": "boolean", "description": "Also the resolved pins."},
                                                      "scene": {"type": "string", "description": "Only the pins of this scene key."},
                                                      "tag": {"type": "string", "description": "Only the pins that carry this tag: qa-agent, Bug, Light, ..."},
                                                      "source": {"type": "string", "enum": ["agent", "overlay", "all"],
                                                                 "description": "Only an agent's pins, or only the person's own. Default: all."}},
                     "additionalProperties": False}},
    {"name": "handwave_add_pin",
     "description": "Pin a note of your own on the world, for the person to read in the game and in the editor: what a QA pass found. Appends one pin "
                    "to annotations.json under the file's lock; the person's pins are written back as they were read, and the pin gets the next free "
                    "id. It is marked `source: \"agent\"` and shown apart from the person's pins (a QA badge, a filter). The tag qa-agent goes on "
                    "with `qa: true`, or when `by` names an agent. Returns the pin's id and the file's path. It changes no scene.",
     "inputSchema": {"type": "object", "required": ["scene", "note"], "additionalProperties": False,
                     "properties": {"scene": {"type": "string", "description": "The scene key: a pin's scene, or the snapshot's scene.key."},
                                    "note": {"type": "string", "description": "What is wrong, in a sentence."},
                                    "target": {"type": "string", "description": "The node it is about: a key (<cat>:<id>@x,y,z, add:a1) or a node path."},
                                    "pos": {"type": "array", "items": {"type": "number"}, "minItems": 3, "maxItems": 3,
                                            "description": "[x, y, z] in world space: where the disc stands. Default: the key's own place."},
                                    "pos2d": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2,
                                              "description": "[x, y] in viewport pixels: a pin on the screen (a HUD, a 2D scene). Not with pos."},
                                    "tags": {"type": "array", "items": {"type": "string"}, "description": "Bug, Light, Move, Scale, Swap, or your own."},
                                    "severity": {"type": "string", "enum": ["info", "warn", "blocker"], "description": "Default: info."},
                                    "by": {"type": "string", "description": "Who pins; a free string (qa-agent). Default: agent."},
                                    "qa": {"type": "boolean", "description": "Tag it qa-agent whatever `by` is."},
                                    "screenshot": {"type": "string", "description": "A picture's path: copied to pins/pin-NNN.<ext>, the pin's image."},
                                    "diagnostics": {"type": "object", "description": "What was measured, as your own fields: {\"fps\": 41}."},
                                    "room": {"type": ["string", "number"], "description": "The scene's room, in a game whose scenes have rooms."}}}},
    {"name": "handwave_inspect_wires",
     "description": "Every node that carries behaviour or a path, as a When -> Action -> Target sentence, from the running game's zones and from the "
                    "patch. A target that no node has is flagged (status \"missing\"), and so is one the game has that cannot take the action (status \"metadata\", with "
                    "the reason). Read only.",
     "inputSchema": {"type": "object", "properties": {"scene": {"type": "string", "description": "A scene key; default: the scene on screen, and every scene of the patch."}},
                     "additionalProperties": False}},
    {"name": "handwave_propose_patch",
     "description": "Show a change in the running game before anything is applied: the game draws it as ghosts with Accept, Tweak and Dismiss, "
                    "and the person chooses. Writes proposals.json only. Returns the proposal's id; read the answer back with "
                    "handwave_scene_snapshot (proposals). Use this when the person has not asked for the change yet.",
     "inputSchema": {"type": "object", "required": ["scene", "note"], "additionalProperties": False,
                     "properties": {"scene": {"type": "string", "description": "The scene key: a pin's scene, or the snapshot's scene.key."},
                                    "note": {"type": "string", "description": "One sentence for the card in the game: what this is for."},
                                    "patch": SECTION,
                                    "variants": {"type": "array", "description": "Optional array of {label?, note?, patch} alternatives the person can cycle in place (A | B | C); `patch` may be omitted when `variants` is given.",
                                                 "items": {"type": "object", "required": ["patch"], "additionalProperties": False,
                                                           "properties": {"label": {"type": "string"}, "note": {"type": "string"}, "patch": SECTION}}},
                                    "pin": {"type": "integer", "description": "The pin this answers."},
                                    "by": {"type": "string", "description": "Who proposes; a free string. Default: agent."},
                                    "id": {"type": "string", "description": "The proposal's own id (lamp-fix). The same call again brings a pending "
                                           "one up to date and adds none; one the person decided is refused. Default: the next p<n>."},
                                    "force": {"type": "boolean", "description": "With id: make a decided or withdrawn proposal pending again. Only "
                                              "when the person asked to see it again."}}}},
    {"name": "handwave_apply_patch",
     "description": "Apply a change to the running game at once (handwave_patch.json; the game shows it within half a second and the person "
                    "can undo it by reverting). For a change the person already asked for. One call is one write: a section to merge in "
                    "(`patch`), behaviour fields to merge (`wire`), keys to delete, keys to revert. Nothing in the project's source changes.",
     "inputSchema": {"type": "object", "required": ["scene"], "additionalProperties": False,
                     "properties": {"scene": {"type": "string", "description": "The scene key."}, "patch": SECTION,
                                    "wire": {"type": "object", "description": 'Behaviour to merge, by key or add id: {"<key>": {"role": "door", '
                                             '"target": "cellar", "once": true, "waypoints": [[x, y, z]]}}. null takes a field out.',
                                             "additionalProperties": {"type": "object"}},
                                    "delete": {"type": "array", "items": {"type": "string"}, "description": "Keys or add ids to delete."},
                                    "revert": {"type": "array", "items": {"type": "string"}, "description": 'Keys, add ids or "env": the entry goes and the node is as built again.'},
                                    "by": {"type": "string", "description": "Who writes; a free string. Default: agent."}}}},
    {"name": "handwave_promote",
     "description": "Make the patch permanent. A dry run unless `apply` is true: it returns the diff of each scene file and the builder lines to "
                    "edit, and for every entry a plain `scope_note` that says what the promotion changes for good. With apply: true it writes "
                    ".tscn files only; a builder script is never written. A scene that the open Godot editor holds is not written on disk: its edit "
                    "is applied in that editor as one undo step (`live` lists it), and saved there unless the scene had unsaved edits (`unsaved`).",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"scene": {"type": "string", "description": "A scene key; default: every scene of the patch."},
                                    "apply": {"type": "boolean", "description": "Write the .tscn edits. Default false: a dry run."},
                                    "clear": {"type": "boolean", "description": "With apply: drop the scene from the patch when nothing is left for a builder."},
                                    "repo": {"type": "string", "description": "The Godot project; default: the one the server runs in."},
                                    "scene_file": {"type": "string", "description": "The scene's .tscn, when its root's name does not find it."},
                                    "parent": {"type": "string", "description": "The node path new nodes go under."},
                                    "editor": {"type": "boolean", "description": "false: write the .tscn on disk even when an open Godot editor holds the scene. "
                                               "Default true: the edit goes through that editor."}}}},
    {"name": "handwave_view_pin",
     "description": "The running game goes to a pin: the pin's place, the game paused with its free camera on the pin's own camera, and the pin's "
                    "target locked. Writes view_pin.json only; the game reads it within half a second, with its overlay collapsed too, and a game "
                    "started within `ttl` seconds goes there as well. Use it to show the person what a pin is about, or to look at a fix from the "
                    "pin's angle (handwave_scene_snapshot then gives the camera). It moves the person's view: ask first.",
     "inputSchema": {"type": "object", "required": ["id"], "additionalProperties": False,
                     "properties": {"id": {"type": "integer", "description": "The pin's id (handwave_list_pins)."},
                                    "ttl": {"type": "number", "description": "Seconds the request waits for a game. Default 30."}}}},
    {"name": "handwave_get_checklist",
     "description": "Read the playtest todo checklist for this run (checklist.json): title, counts (pending/passed/failed/skipped), and each "
                    "ordered step with its status, tester note, and any fail_pin id created when a step failed. Read only.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"pending_only": {"type": "boolean", "description": "Return only items still pending."}}}},
    {"name": "handwave_set_checklist",
     "description": "Write or update the playtest todo checklist shown in the running game's overlay (checklist.json). Use this before or "
                    "during a playtest run to list the steps or recent adjustments the tester should verify. Mode `replace` (default) sets a "
                    "fresh list for this run, `append` adds steps to the current list, `clear` empties it. Each item can be a plain string or "
                    "an object `{text, id?, scene?, target?, pin?, note?}`. Changes no scene.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"mode": {"type": "string", "enum": ["replace", "append", "clear"], "description": "Default: replace."},
                                    "title": {"type": "string", "description": "Short heading for this playtest run."},
                                    "items": {"type": "array",
                                              "description": "Ordered steps to test: plain strings or objects with `text` (and optional `id`, `scene`, `target`, `pin`, `note`).",
                                              "items": {"type": ["string", "object"]}},
                                    "by": {"type": "string", "description": "Who wrote the checklist; a free string. Default: agent."}}}},
    {"name": "handwave_get_events",
     "description": "Read-only, non-blocking poll of playtest signals since an optional cursor (`since`): new player chat messages "
                    "(requests.json), open player pins/moments (annotations.json), decided or tweaked proposals with reasons/tweaks "
                    "(proposals.json), and failed checklist steps (checklist.json), plus current agent presence and the next cursor.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"since": {"type": "string", "description": "Cursor from a previous handwave_get_events call (m=<n>,pin=<id>,prop=<rev>,todo=<rev>,shot=<seq>)."},
                                    "all": {"type": "boolean", "description": "Also include agent messages in the returned message events."}}}},
    {"name": "handwave_reply",
     "description": "Append an agent reply to requests.json under <file>.lock (shown inside the running game's overlay). Optionally link "
                    "the reply to a player message id (`reply_to`), a proposal, a pin, or a checklist item. Changes no scene.",
     "inputSchema": {"type": "object", "required": ["text"], "additionalProperties": False,
                     "properties": {"text": {"type": "string", "description": "The reply text for the person playing."},
                                    "reply_to": {"type": "string", "description": "Optional message id this replies to (m1, ...)."},
                                    "proposal": {"type": "string", "description": "Optional linked proposal id (p1, ...)."},
                                    "pin": {"type": "integer", "description": "Optional linked pin id."},
                                    "checklist": {"type": "string", "description": "Optional linked checklist item id (t1, ...)."},
                                    "scene": {"type": "string", "description": "Optional scene key."},
                                    "target": {"type": "string", "description": "Optional target node key."},
                                    "by": {"type": "string", "description": "Who replies; a free string. Default: agent."}}}},
    {"name": "handwave_set_agent_status",
     "description": "Update agent presence in agent_state.json so the running game's HUD shows whether an agent is listening, working, "
                    "idle, or offline, with an optional short summary and TTL heartbeat.",
     "inputSchema": {"type": "object", "required": ["status"], "additionalProperties": False,
                     "properties": {"status": {"type": "string", "enum": ["listening", "working", "idle", "offline"]},
                                    "summary": {"type": "string", "description": "Optional short status line shown in the HUD."},
                                    "ttl": {"type": "number", "description": "Heartbeat TTL in seconds. Default 20."},
                                    "by": {"type": "string", "description": "Who reports presence; a free string. Default: agent."}}}},
    {"name": "handwave_list_bookmarks",
     "description": "Read-only list of saved hero camera bookmarks (bookmarks.json), optionally filtered by `scene`, including each "
                    "bookmark's camera pose, latest HUD-less screenshot path (`image_path`), and center light reading.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"scene": {"type": "string", "description": "Only bookmarks of this scene key."}}}},
    {"name": "handwave_set_bookmark",
     "description": "Add, update, or remove a saved camera bookmark in bookmarks.json under <file>.lock. Mode `upsert` (default) adds or "
                    "updates a bookmark (falling back to live_state.json's scene/camera when omitted); mode `remove` deletes by `id`.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"mode": {"type": "string", "enum": ["upsert", "remove"], "description": "Default: upsert."},
                                    "id": {"type": "string", "description": "Bookmark slug id (required for remove; optional for upsert)."},
                                    "name": {"type": "string", "description": "Human-readable name (required for upsert)."},
                                    "scene": {"type": "string", "description": "Scene key (defaults to active live_state.json scene)."},
                                    "camera": {"type": "object", "description": "Camera pose {position?, pos?, rot_deg?, basis?, fov?, projection?, size?}. Defaults to live_state.json camera."},
                                    "note": {"type": "string", "description": "Optional short note about this camera angle."},
                                    "file": {"type": "string", "description": "Optional scene .tscn path."},
                                    "place": {"type": "string", "description": "Optional human-readable place name."},
                                    "by": {"type": "string", "description": "Who saved the bookmark; default: agent."}}}},
    {"name": "handwave_set_auto_capture",
     "description": "Read or set the game's passive auto-capture policy in bookmarks.json: a quiet shot of the frame on the first "
                    "arrival in a scene (`on_enter`), on a frame hitch (`on_hitch`, over `hitch_ms`), or when the player stands in "
                    "the dark (`on_dark`). Shots never move the camera, are ring-capped (`max_shots`, captures/auto-<NNN>.png) and "
                    "arrive in handwave_get_events as kind `capture`. With no setting it writes nothing and returns the policy and shots.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"on_enter": {"type": "boolean", "description": "Shot ~1 s after the first arrival in each scene."},
                                    "on_hitch": {"type": "boolean", "description": "Shot when a frame takes longer than hitch_ms."},
                                    "on_dark": {"type": "boolean", "description": "Shot when the player stays unlit for dark_s seconds."},
                                    "hitch_ms": {"type": "number", "description": "Frame time that counts as a hitch. Default 33."},
                                    "hitch_cooldown_s": {"type": "number", "description": "Seconds between hitch shots. Default 5."},
                                    "dark_s": {"type": "number", "description": "Seconds in the dark before a shot. Default 1.5."},
                                    "dark_cooldown_s": {"type": "number", "description": "Seconds between dark shots. Default 10."},
                                    "dark_move_m": {"type": "number", "description": "Metres from the last dark shot before another. Default 3."},
                                    "max_shots": {"type": "integer", "description": "The ring's size: the oldest picture goes. Default 20."}}}},
    {"name": "handwave_view_bookmark",
     "description": "Ask the running game to jump StageCam to a saved camera bookmark (writes a `view` request into bookmarks.json). "
                    "The game handles each request rev once while not expired. Changes no scene.",
     "inputSchema": {"type": "object", "required": ["id"], "additionalProperties": False,
                     "properties": {"id": {"type": "string", "description": "Bookmark id or exact name."},
                                    "ttl": {"type": "number", "description": "Seconds the request waits for a game. Default 30."}}}},
    {"name": "handwave_capture_bookmarks",
     "description": "Ask the running game to capture clean HUD-less PNG screenshots (captures/bm-*.png) and center light readings for "
                    "every saved bookmark in a scene (or one specific `id`). Optionally waits up to 15 s (`wait: true`) for completion. "
                    "A person at play is asked first (a toast with Run now): the result then says `deferred` until they let it run.",
     "inputSchema": {"type": "object", "additionalProperties": False,
                     "properties": {"scene": {"type": "string", "description": "Scene key; default: current scene in the running game."},
                                    "id": {"type": "string", "description": "Optional single bookmark id to capture."},
                                    "auto_frame": {"type": "boolean", "description": "Frame the starter views (Entry, Wide, Hero Light, Darkest Spot) again first. A scene with no views gets them anyway."},
                                    "ttl": {"type": "number", "description": "Seconds the request waits for a game. Default 30."},
                                    "wait": {"type": "boolean", "description": "Wait briefly for the running game to finish capturing. Default false."},
                                    "timeout": {"type": "number", "description": "With wait: max seconds to wait (capped at 15). Default 10."}}}},
]


class ToolError(Exception):
    """A tool could not do its work: the message says what to do next."""


def need(args, name, kind):
    value = args.get(name)
    if not isinstance(value, kind) or (isinstance(value, str) and not value.strip()):
        raise ToolError(f"`{name}` is required ({kind.__name__}). See the tool's inputSchema.")
    return value


def tool_scene_snapshot(folder, _args):
    return mirror.load_state(folder)


def tool_list_pins(folder, args):
    scenes = patch.load_patch(folder)["scenes"]
    out = []
    if args.get("source") not in (None, "all") + patch.SOURCES:
        raise ToolError(f"`source` is one of agent, overlay, all; got {args.get('source')!r}")
    for pin in patch.load_pins(folder)["pins"]:
        scene = pin.get("scene") or {}
        if (not args.get("all") and not patch.is_open(pin)) or (args.get("scene") and scene.get("key") != args["scene"]) \
                or not patch.pin_matches(pin, args.get("tag"), args.get("source")):
            continue
        hit = pin.get("hit") or {}
        src = hit.get("src") or {}
        out.append({"id": pin.get("id"), "status": pin.get("status", "open"), "note": pin.get("note", ""), "tags": pin.get("tags", []),
                    "scene": scene.get("key", ""), "place": scene.get("place", ""), "key": src.get("key", ""),
                    "built": {"at": src.get("at", ""), "fn": src.get("fn", "")} if src.get("at") else None,
                    "source": "agent" if patch.is_agent(pin) else "overlay", "by": pin.get("by"), "severity": pin.get("severity"),
                    "position": hit.get("position"), "position2d": hit.get("position2d"), "node": hit.get("path"), "diagnostics": patch.diagnostics(pin),
                    "patch": patch.patch_words(scenes.get(scene.get("key", "")) or {}, src.get("key", "")),
                    "image": os.path.join(folder, pin["image"]) if pin.get("image") else None, "reply": pin.get("reply")})
    return {"pins": out, "count": len(out)}


def tool_add_pin(folder, args):
    try:
        pin = patch.add_pin(folder, need(args, "scene", str), need(args, "note", str), args.get("by") or patch.default_by(), args.get("target"),
                            args.get("pos"), args.get("pos2d"), args.get("tags"), args.get("severity"), args.get("qa") is True,
                            args.get("screenshot"), args.get("diagnostics"), args.get("room"))
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    return {"id": pin["id"], "path": os.path.join(folder, patch.PINS_FILE), "source": pin["source"], "tags": pin["tags"], "severity": pin["severity"],
            "image": os.path.join(folder, pin["image"]) if pin.get("image") else None,
            "next": "The open game shows it at its next poll, marked QA; the person filters by QA Agent in the drawer and in the editor's panel. "
                    "When it is fixed, resolve it (handwave.py pins resolve <id>): it leaves the screen as any pin does."}


def tool_inspect_wires(folder, args):
    got = mirror.wires(folder, args.get("scene"))
    got["text"] = "\n".join(mirror.wire_lines(got))
    return got


def tool_propose_patch(folder, args):
    section = args.get("patch")
    variants = args.get("variants")
    if section is None and variants is None:
        raise ToolError("`patch` (object) or `variants` (non-empty array) is required.")
    if section is not None and not isinstance(section, dict):
        raise ToolError("`patch` must be a JSON object.")
    try:
        ident = handwave.propose(folder, need(args, "scene", str), need(args, "note", str), section,
                                 args.get("by") or patch.default_by(), args.get("pin"), args.get("id"), args.get("force") is True,
                                 variants=variants)
    except ValueError as e:
        raise ToolError(str(e))
    return {"id": ident, "status": "pending",
            "next": "The open game draws it as ghosts with Accept, Tweak and Dismiss (and variant pills if `variants` was passed). Read the person's choice in handwave_scene_snapshot: proposals."}


def tool_apply_patch(folder, args):
    section = args.get("patch")
    if section is not None:
        errors = handwave.section_errors(section)
        if errors:
            raise ToolError("`patch` does not fit the patch's shape: " + "; ".join(errors[:6]))
    try:
        said = patch.apply_ops(folder, need(args, "scene", str), args.get("by") or patch.default_by(), section, args.get("wire"),
                               args.get("delete"), args.get("revert"))
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    return {"applied": said, "rev": patch.load_patch(folder).get("rev", 0),
            "next": "The open game shows it within half a second. handwave_promote makes it permanent once the person agrees."}


def tool_promote(folder, args):
    ns = argparse.Namespace(dir=folder, by=patch.default_by(), scene=args.get("scene"), apply=args.get("apply") is True,
                            clear=args.get("clear") is True, repo=args.get("repo") or PROJECT, scene_file=args.get("scene_file"), parent=args.get("parent"),
                            no_editor=args.get("editor") is False)
    out = io.StringIO()
    with redirect_stdout(out):
        code = handwave.cmd_promote(ns)
    if code:
        raise ToolError(out.getvalue().strip() or "promote failed")
    lines = [line.strip() for line in out.getvalue().splitlines()]
    return {"applied": ns.apply, "wrote": [line.split("WROTE ", 1)[1].split("   ")[0] for line in lines if line.startswith("WROTE ")],
            "live": [line.split("LIVE  ", 1)[1].split(":")[0] for line in lines if line.startswith("LIVE  ")],
            "unsaved": [line.split("NOTE  ", 1)[1].split(" is NOT saved")[0] for line in lines if line.startswith("NOTE  ") and " is NOT saved" in line],
            "entries": getattr(ns, "scopes", []), "text": out.getvalue()}


def tool_view_pin(folder, args):
    ident = args.get("id")
    if isinstance(ident, bool) or not isinstance(ident, int):
        raise ToolError("`id` is required (int): a pin's id, from handwave_list_pins.")
    ttl = args.get("ttl")
    try:
        doc = mirror.view_pin(folder, ident, mirror.VIEW_TTL_S if not isinstance(ttl, (int, float)) or isinstance(ttl, bool) else ttl)
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    return {"id": doc["id"], "rev": doc["rev"], "expires": doc["expires"], "scene": (doc["pin"].get("scene") or {}).get("key", ""),
            "next": "A running game goes there within half a second: its place, the game paused on the pin's camera, the target locked. "
                    "handwave_scene_snapshot shows the camera and what is locked once its overlay is open. With no game running, one started before `expires` goes there."}


def tool_get_checklist(folder, args):
    doc = checklist.load_checklist(folder)
    pending_only = args.get("pending_only") is True
    items = [it for it in doc["items"] if isinstance(it, dict) and (not pending_only or it.get("status", "pending") == "pending")]
    return {"rev": doc.get("rev", 0), "written": doc.get("written"), "title": doc.get("title", ""), "by": doc.get("by"),
            "counts": checklist.counts(doc), "items": items, "text": "\n".join(checklist.checklist_lines(doc, pending_only))}


def tool_set_checklist(folder, args):
    mode = str(args.get("mode") or "replace")
    if mode not in ("replace", "append", "clear"):
        raise ToolError(f"`mode` must be replace, append or clear; got {mode!r}")
    by = args.get("by") or patch.default_by()
    if mode == "clear":
        doc = checklist.clear_checklist(folder, by=by)
    else:
        items = args.get("items")
        if not isinstance(items, list) or (mode == "replace" and not items):
            raise ToolError("`items` (non-empty array of strings or {text, ...} objects) is required for replace/append; use mode: \"clear\" to empty.")
        try:
            doc = checklist.set_checklist(folder, items, title=args.get("title"), by=by, append=(mode == "append"))
        except ValueError as e:
            raise ToolError(f"{e}. Nothing was written.")
    return {"rev": doc["rev"], "title": doc.get("title", ""), "counts": checklist.counts(doc), "items": doc["items"],
            "path": checklist.checklist_path(folder),
            "next": "The running game shows the checklist in its Todo drawer (Compact Playtest and Tools) within 0.5 s. "
                    "Read pass/fail progress and any linked fail_pin ids back with handwave_get_checklist."}


def tool_get_events(folder, args):
    try:
        got = inbox.collect_events(folder, since=args.get("since"), include_agent=args.get("all") is True)
    except ValueError as e:
        raise ToolError(str(e))
    got["text"] = "\n".join(inbox.event_lines(got))
    return got


def tool_reply(folder, args):
    text = need(args, "text", str)
    pin = args.get("pin")
    if pin is not None and (isinstance(pin, bool) or not isinstance(pin, int)):
        raise ToolError("`pin` must be an integer pin id.")
    try:
        msg, doc = inbox.reply_message(
            folder, text, reply_to=args.get("reply_to"), by=args.get("by") or patch.default_by(),
            proposal=args.get("proposal"), pin=pin, checklist_id=args.get("checklist"),
            scene=args.get("scene"), target=args.get("target"),
        )
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    return {"message": msg, "rev": doc["rev"], "path": inbox.requests_path(folder),
            "next": "The running game shows the reply within half a second."}


def tool_set_agent_status(folder, args):
    status = need(args, "status", str)
    ttl = args.get("ttl")
    if ttl is not None and (isinstance(ttl, bool) or not isinstance(ttl, (int, float))):
        raise ToolError("`ttl` must be a non-negative number.")
    try:
        doc = inbox.set_agent_status(
            folder, status, summary=str(args.get("summary") or ""),
            by=args.get("by") or patch.default_by(),
            ttl=inbox.DEFAULT_TTL if ttl is None else float(ttl),
        )
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    return {"state": doc, "path": inbox.agent_state_path(folder),
            "next": "The running game reads agent_state.json for presence and expiry."}


def tool_list_bookmarks(folder, args):
    info = bookmarks.list_bookmarks(folder, scene=args.get("scene"))
    info["text"] = "\n".join(bookmarks.bookmark_lines(info))
    return info


def tool_set_bookmark(folder, args):
    mode = str(args.get("mode") or "upsert")
    if mode not in ("upsert", "remove"):
        raise ToolError(f"`mode` must be upsert or remove; got {mode!r}")
    if mode == "remove":
        ident = need(args, "id", str)
        try:
            gone, doc = bookmarks.remove_bookmark(folder, ident)
        except ValueError as e:
            raise ToolError(f"{e}. Nothing was written.")
        return {"removed": gone, "rev": doc["rev"], "path": bookmarks.bookmarks_path(folder)}
    name = need(args, "name", str)
    try:
        entry, doc, updated = bookmarks.upsert_bookmark(
            folder, name, scene=args.get("scene"), camera=args.get("camera"), ident=args.get("id"),
            note=str(args.get("note") or ""), by=args.get("by") or patch.default_by(),
            scene_file=args.get("file"), place=args.get("place"),
        )
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    return {"bookmark": entry, "updated": updated, "rev": doc["rev"], "path": bookmarks.bookmarks_path(folder),
            "next": "The running game lists this bookmark in Views within half a second."}


def tool_view_bookmark(folder, args):
    ident = need(args, "id", str)
    ttl = args.get("ttl")
    if ttl is not None and (isinstance(ttl, bool) or not isinstance(ttl, (int, float))):
        raise ToolError("`ttl` must be a positive number.")
    try:
        req, chosen, doc = bookmarks.request_view(folder, ident, ttl=bookmarks.REQUEST_TTL_S if ttl is None else float(ttl))
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    return {"request": req, "bookmark": chosen, "rev": doc["rev"],
            "next": "The running game jumps StageCam to this bookmark within half a second."}


def tool_set_auto_capture(folder, args):
    try:
        got = bookmarks.set_auto_capture(folder, dict(args))
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    got["text"] = "\n".join(bookmarks.auto_lines(got))
    if got["wrote"]:
        got["next"] = "The running game picks the policy up within half a second; new shots arrive in handwave_get_events as kind `capture`."
    return got


def tool_capture_bookmarks(folder, args):
    ttl = args.get("ttl")
    if ttl is not None and (isinstance(ttl, bool) or not isinstance(ttl, (int, float))):
        raise ToolError("`ttl` must be a positive number.")
    wait = args.get("wait") is True
    timeout = args.get("timeout")
    if timeout is not None and (isinstance(timeout, bool) or not isinstance(timeout, (int, float))):
        raise ToolError("`timeout` must be a positive number.")
    cap_timeout = min(max(0.1, float(timeout if timeout is not None else 10.0)), 15.0)
    try:
        got = bookmarks.request_capture(
            folder, scene=args.get("scene"), ident=args.get("id"),
            ttl=bookmarks.REQUEST_TTL_S if ttl is None else float(ttl),
            wait=wait, timeout=cap_timeout, auto_frame=args.get("auto_frame") is True,
        )
    except ValueError as e:
        raise ToolError(f"{e}. Nothing was written.")
    got["next"] = "Read captured PNG paths and center light readings from `last_capture` or handwave_list_bookmarks."
    return got


RUN = {"handwave_scene_snapshot": tool_scene_snapshot, "handwave_list_pins": tool_list_pins, "handwave_add_pin": tool_add_pin,
       "handwave_inspect_wires": tool_inspect_wires,
       "handwave_propose_patch": tool_propose_patch, "handwave_apply_patch": tool_apply_patch, "handwave_promote": tool_promote,
       "handwave_view_pin": tool_view_pin, "handwave_get_checklist": tool_get_checklist, "handwave_set_checklist": tool_set_checklist,
       "handwave_get_events": tool_get_events, "handwave_reply": tool_reply, "handwave_set_agent_status": tool_set_agent_status,
       "handwave_list_bookmarks": tool_list_bookmarks, "handwave_set_bookmark": tool_set_bookmark,
       "handwave_set_auto_capture": tool_set_auto_capture,
       "handwave_view_bookmark": tool_view_bookmark, "handwave_capture_bookmarks": tool_capture_bookmarks}


def call_tool(folder, name, arguments):
    """A tools/call result: {content: [{type: "text", text: <JSON>}], isError}. What the CLI's code prints while it
    works is kept out of the protocol's stdout, and comes back as `log`."""
    if name not in RUN:
        return {"content": [{"type": "text", "text": f"no tool {name!r}; there are: {', '.join(RUN)}"}], "isError": True}
    log = io.StringIO()
    try:
        with redirect_stdout(log), redirect_stderr(log):
            result = RUN[name](folder, arguments if isinstance(arguments, dict) else {})
    except ToolError as e:
        return {"content": [{"type": "text", "text": str(e)}], "isError": True}
    except SystemExit as e:  # a CLI function that gave up: its message says what to do next
        return {"content": [{"type": "text", "text": str(e.code) if isinstance(e.code, str) else (log.getvalue().strip() or "the tool failed")}], "isError": True}
    except (OSError, ValueError, KeyError, TypeError) as e:
        return {"content": [{"type": "text", "text": f"{name} failed: {e}. Check the folder with handwave.py where and validate."}], "isError": True}
    if log.getvalue().strip() and "text" not in result:
        result["log"] = log.getvalue().strip()
    return {"content": [{"type": "text", "text": json.dumps(result, indent=2)}], "isError": False}


def handle(folder, msg):
    """The answer to one JSON-RPC message, or None for a notification."""
    if not isinstance(msg, dict) or msg.get("jsonrpc") != "2.0" or not isinstance(msg.get("method"), str):
        return {"jsonrpc": "2.0", "id": msg.get("id") if isinstance(msg, dict) else None, "error": {"code": -32600, "message": "not a JSON-RPC 2.0 request"}}
    if "id" not in msg:
        return None
    method, params = msg["method"], msg.get("params") if isinstance(msg.get("params"), dict) else {}
    if method == "initialize":
        asked = params.get("protocolVersion")
        result = {"protocolVersion": asked if asked in PROTOCOLS else PROTOCOLS[0], "capabilities": {"tools": {"listChanged": False}},
                  "serverInfo": {"name": NAME, "version": handwave.VERSION},
                  "instructions": "handwave.gd: a debug overlay in a running Godot game. Read pins and the live state, propose a change as ghosts, "
                                  "apply what the person asked for, promote what they approved. Values are absolute and in world space."}
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": TOOLS}
    elif method == "tools/call":
        result = call_tool(folder, params.get("name"), params.get("arguments"))
    else:
        return {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32601, "message": f"no method {method!r}: this server has initialize, ping, tools/list and tools/call"}}
    return {"jsonrpc": "2.0", "id": msg["id"], "result": result}


def serve(folder, lines, out):
    for line in lines:
        if not line.strip():
            continue
        try:
            answer = handle(folder, json.loads(line))
        except json.JSONDecodeError as e:
            answer = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": f"not JSON: {e}"}}
        if answer is not None:
            out.write(json.dumps(answer) + "\n")
            out.flush()


def selftest():
    passed, failed = 0, []

    def check(name, ok):
        nonlocal passed
        if ok:
            passed += 1
        else:
            failed.append(name)

    def call(folder, name, arguments=None, ident=7):
        got = handle(folder, {"jsonrpc": "2.0", "id": ident, "method": "tools/call", "params": {"name": name, "arguments": arguments or {}}})["result"]
        text = got["content"][0]["text"]
        return (json.loads(text) if not got["isError"] else text), got["isError"]

    def quiet(*args, **kw):  # patch.apply_ops prints the rev line a verb prints
        with redirect_stdout(io.StringIO()):
            return patch.apply_ops(*args, **kw)

    def load(folder, name):
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            return json.load(f)

    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.path.realpath(tmp)
        d = os.path.join(tmp, "out")
        os.makedirs(d)

        # --- the protocol
        got = handle(d, {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "t", "version": "0"}}})
        check("initialize: the asked protocol version, the tools capability, the server's name and the addon's version",
              got["id"] == 1 and got["result"]["protocolVersion"] == "2024-11-05" and "tools" in got["result"]["capabilities"]
              and got["result"]["serverInfo"] == {"name": "handwave", "version": handwave.VERSION})
        check("initialize: a version it does not know gets the newest it does",
              handle(d, {"jsonrpc": "2.0", "id": 2, "method": "initialize", "params": {"protocolVersion": "1999-01-01"}})["result"]["protocolVersion"] == PROTOCOLS[0])
        check("a notification gets no answer; ping gets an empty result", handle(d, {"jsonrpc": "2.0", "method": "notifications/initialized"}) is None
              and handle(d, {"jsonrpc": "2.0", "id": 3, "method": "ping"})["result"] == {})
        tools = handle(d, {"jsonrpc": "2.0", "id": 4, "method": "tools/list"})["result"]["tools"]
        check("tools/list: the eighteen tools, each with a description and an object inputSchema", [t["name"] for t in tools] == list(RUN)
              and len(tools) == 18 and all(t["description"] and t["inputSchema"]["type"] == "object" for t in tools))
        bad = handle(d, {"jsonrpc": "2.0", "id": 5, "method": "resources/list"})
        check("an unknown method is error -32601 and names the methods there are; a message that is no request is -32600",
              bad["error"]["code"] == -32601 and "tools/call" in bad["error"]["message"] and handle(d, {"id": 6})["error"]["code"] == -32600)
        text, err = call(d, "handwave_nope")
        check("tools/call: an unknown tool is an error result that lists the tools", err and "handwave_promote" in text)

        # --- the snapshot: no game, a live one, one that left
        got, err = call(d, "handwave_scene_snapshot")
        check("snapshot: with no live_state.json it says no game is running and what to do, as a result and not an error",
              not err and got["state"] is None and got["stale"] and "no game is running" in got["why"] and "F2" in got["why"])
        state = {"version": 1, "rev": 4, "written": "2026-11-18T10:00:00", "pid": os.getpid(), "running": True,
                 "scene": {"key": "Main", "place": "inn", "file": "res://main.tscn"},
                 "camera": {"pos": [0, 2, 5], "rot_deg": [-20, 0, 0], "projection": "perspective", "fov": 45.0, "size": 1.0, "stage": False},
                 "mode": {"open": True, "stage": False, "tool": "wire", "placing_waypoints": False, "picking_target": False},
                 "locked": {"key": "add:a1", "class": "Area3D", "name": "Handwave_a1_box", "behaviors": {"role": "door", "event": "open", "target": "cellar"},
                            "scope": "a new node in res://main.tscn"},
                 "hover": None, "patch": {"rev": 2, "entries": 1, "orphans": 0}, "pins": [3],
                 "zones": [{"key": "add:a1", "name": "Handwave_a1_box", "kind": "box", "size": [2, 2, 2], "behaviors": {"role": "door", "event": "open", "target": "cellar"},
                            "waypoints": [], "target_ok": False},
                           {"key": "zone:Hatch@1.00,0.00,1.00", "name": "Hatch", "kind": "box", "size": [1, 1, 1],
                            "behaviors": {"role": "trigger", "once": True, "target": "Handwave_a1_box"}, "waypoints": [[0, 0, 0]], "target_ok": True},
                           {"key": "zone:Bare@0.00,0.00,0.00", "name": "Bare", "kind": "point", "behaviors": {}, "waypoints": []}],
                 "proposals": [{"id": "p1", "state": "shown"}]}
        patch.write(mirror.state_path(d), state)
        got, err = call(d, "handwave_scene_snapshot")
        check("snapshot: a state whose process runs and whose overlay is open is live, and is the file",
              not err and got["live"] and not got["stale"] and got["state"]["scene"]["key"] == "Main" and got["state"]["locked"]["key"] == "add:a1")
        check("snapshot: the state fits its schema", handwave.schema_errors(state, handwave.load_schema("live_state")) == [])
        patch.write(mirror.state_path(d), dict(state, mode=dict(state["mode"], open=False)))
        collapsed, _ = call(d, "handwave_scene_snapshot")
        track = dict(state, mode=dict(state["mode"], open=False), tracking={"pos": [1, 2, 3]},
                     beacon={"label": "Lamp", "pos": [1, 2, 5], "distance_m": 2, "target": "Lamp", "checklist": "t1"})
        patch.write(mirror.state_path(d), track)
        followed, err = call(d, "handwave_scene_snapshot")
        check("snapshot: Live Track and the chosen beacon are readable while collapsed",
              not err and followed["live"] and followed["state"] == track
              and handwave.schema_errors(track, handwave.load_schema("live_state")) == [])
        patch.write(mirror.state_path(d), dict(state, running=False))
        left, _ = call(d, "handwave_scene_snapshot")
        gone = subprocess.Popen([sys.executable, "-c", "pass"])
        gone.wait()
        patch.write(mirror.state_path(d), dict(state, pid=gone.pid))
        dead, _ = call(d, "handwave_scene_snapshot")
        check("snapshot: a collapsed overlay, a game that left and a process that is gone are each stale, with the reason, and still give the last state",
              collapsed["stale"] and "collapsed" in collapsed["why"] and left["stale"] and "left at" in left["why"]
              and (os.name != "posix" or (dead["stale"] and "not running" in dead["why"])) and dead["state"]["rev"] == 4)
        patch.write(mirror.state_path(d), state)

        # --- pins
        patch.write(os.path.join(d, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [
            {"id": 3, "status": "open", "note": "too dark", "tags": ["Light"], "scene": {"key": "Main", "place": "inn"}, "image": "pins/pin-003.png",
             "hit": {"position": [1, 0, 2], "path": "/root/Main/Lamp", "src": {"key": "light:Lamp@1.00,2.00,2.00", "at": "main.gd:12", "fn": "_ready"}},
             "light": {"total": 0.12, "verdict": "dead: no light reaches"}},
            {"id": 4, "status": "done", "note": "fixed", "tags": [], "scene": {"key": "Cellar"}, "hit": {"position": [0, 0, 0]}}]})
        got, err = call(d, "handwave_list_pins")
        pin = got["pins"][0] if got.get("pins") else {}
        check("list_pins: the open pins, each with its note, tags, scene, key, builder line, diagnostics and picture", not err and got["count"] == 1
              and pin["id"] == 3 and pin["key"] == "light:Lamp@1.00,2.00,2.00" and pin["built"] == {"at": "main.gd:12", "fn": "_ready"}
              and pin["diagnostics"] == ["light 0.12 dead: no light reaches"] and pin["image"].endswith("pins/pin-003.png"))
        check("list_pins: all: true adds the resolved ones; scene narrows", call(d, "handwave_list_pins", {"all": True})[0]["count"] == 2
              and [p["id"] for p in call(d, "handwave_list_pins", {"all": True, "scene": "Cellar"})[0]["pins"]] == [4])

        # --- view_pin
        pins_was = handwave.read_text(os.path.join(d, patch.PINS_FILE))
        now = time.time()
        got, err = call(d, "handwave_view_pin", {"id": 3})
        doc = load(d, mirror.VIEW_FILE) if not err else {}
        check("view_pin: view_pin.json is written whole for the pin (rev 1, its id, the pin as the file holds it, 30 s to go), it fits its schema, and the pins are not touched",
              not err and got["id"] == 3 and got["rev"] == 1 and got["scene"] == "Main" and doc.get("rev") == 1 and doc.get("id") == 3
              and doc.get("pin") == patch.find_pin(d, 3) and 29.0 < doc.get("expires", 0) - now < 32.0 and got["expires"] == doc.get("expires")
              and handwave.schema_errors(doc, handwave.load_schema("view_pin")) == [] and handwave.read_text(os.path.join(d, patch.PINS_FILE)) == pins_was
              and not [n for n in os.listdir(d) if n.endswith((".lock", ".tmp"))])
        now = time.time()
        got, err = call(d, "handwave_view_pin", {"id": 4, "ttl": 5})
        text, err2 = call(d, "handwave_view_pin", {"id": 99})
        text3, err3 = call(d, "handwave_view_pin", {"id": "3"})
        check("view_pin: the rev goes up, a resolved pin can be gone to, ttl is the caller's; a pin that is not there and an id that is no number are errors that say what to do, and write nothing",
              not err and got["rev"] == 2 and got["id"] == 4 and 4.0 < got["expires"] - now < 7.0 and err2 and "no pin '99'" in text and "#3, #4" in text
              and "Nothing was written" in text and err3 and "`id` is required" in text3 and load(d, mirror.VIEW_FILE)["rev"] == 2)
        os.remove(mirror.view_pin_path(d))

        # --- apply
        got, err = call(d, "handwave_apply_patch", {"scene": "Main", "by": "tester", "patch": {
            "set": {"light:Lamp@1.00,2.00,2.00": {"energy": 3.0}}, "add": [{"cat": "zone", "zone": "box", "pos": [0, 0, 0], "zone_size": [2, 2, 2]}]}})
        doc = load(d, patch.FILE)
        check("apply_patch: a section is merged in one write: a set joins its key, an add gets the next id, rev goes up by one, by is the caller's",
              not err and got["applied"] == ["SET light:Lamp@1.00,2.00,2.00: energy", "ADD a1 zone"] and got["rev"] == 1 and doc["rev"] == 1 and doc["by"] == "tester"
              and doc["scenes"]["Main"]["add"][0]["id"] == "a1" and doc["scenes"]["Main"]["set"]["light:Lamp@1.00,2.00,2.00"] == {"energy": 3.0}
              and handwave.schema_errors(doc, handwave.load_schema("patch")) == [])
        got, err = call(d, "handwave_apply_patch", {"scene": "Main", "wire": {"a1": {"role": "door", "event": "open", "target": "cellar", "note": None},
                                                                              "prop:Crate@2.00,0.00,0.00": {"role": "loot", "waypoints": [[1, 0, 1]]}}})
        sec = load(d, patch.FILE)["scenes"]["Main"]
        check("apply_patch: wire merges behaviour fields onto an add by its id and onto a key, with a path", not err
              and sec["add"][0]["behaviors"] == {"role": "door", "event": "open", "target": "cellar"}
              and sec["set"]["prop:Crate@2.00,0.00,0.00"] == {"waypoints": [[1, 0, 1]], "behaviors": {"role": "loot"}})
        got, err = call(d, "handwave_apply_patch", {"scene": "Main", "delete": ["mesh:Old@0.00,0.00,0.00"], "revert": ["prop:Crate@2.00,0.00,0.00"]})
        sec = load(d, patch.FILE)["scenes"]["Main"]
        check("apply_patch: delete and revert, as the CLI's verbs", not err and sec["set"]["mesh:Old@0.00,0.00,0.00"] == {"delete": True}
              and "prop:Crate@2.00,0.00,0.00" not in sec["set"] and load(d, patch.FILE)["rev"] == 3)
        text, err = call(d, "handwave_apply_patch", {"scene": "Main", "patch": {"set": {"k@0,0,0": {"energy": 1}}}, "revert": ["nothing@0,0,0"]})
        text2, err2 = call(d, "handwave_apply_patch", {"scene": "Main", "patch": {"add": [{"cat": "light"}]}})
        text3, err3 = call(d, "handwave_apply_patch", {"patch": {"env": {"ambient_energy": 0.2}}})
        text4, err4 = call(d, "handwave_apply_patch", {"scene": "Main", "wire": {"a1": {"role": "wizard"}}})
        check("apply_patch: a call with one bad part writes nothing, and each error says what to do", err and "Nothing was written" in text
              and err2 and "missing 'pos'" in text2 and err3 and "`scene` is required" in text3 and err4 and "role is one of" in text4
              and load(d, patch.FILE)["rev"] == 3 and "k@0,0,0" not in load(d, patch.FILE)["scenes"]["Main"]["set"])

        # --- wires
        got, err = call(d, "handwave_inspect_wires")
        by_key = {r["key"]: r for r in got.get("wires", [])}
        check("inspect_wires: each wired node of the game as When -> Action -> Target; a target the game did not find is missing, one it found is ok",
              not err and got["live"] and by_key["add:a1"]["summary"] == "When the door is used -> Open -> Target cellar" and by_key["add:a1"]["status"] == "missing"
              and by_key["zone:Hatch@1.00,0.00,1.00"]["summary"] == "When the player enters (once) -> Choose an action -> Target Handwave_a1_box"
              and by_key["zone:Hatch@1.00,0.00,1.00"]["status"] == "ok" and got["broken"] == 1 and "zone:Bare@0.00,0.00,0.00" not in by_key
              and "MISSING TARGET" in got["text"] and "BROKEN 1" in got["text"])
        quiet(d, "Cellar", "t", wire={"prop:Lever@0.00,0.00,0.00": {"role": "interact", "id": "lever", "target": "gate"},
                                                 "prop:Gate@3.00,0.00,0.00": {"role": "door", "id": "gate"}})
        got, _ = call(d, "handwave_inspect_wires", {"scene": "Cellar"})
        by_key = {r["key"]: r for r in got["wires"]}
        check("inspect_wires: a scene the game is not in comes from the patch: a target that is another entry's id is ok, and the source says patch",
              len(got["wires"]) == 2 and by_key["prop:Lever@0.00,0.00,0.00"]["status"] == "ok" and by_key["prop:Lever@0.00,0.00,0.00"]["source"] == "patch"
              and by_key["prop:Gate@3.00,0.00,0.00"]["summary"] == "When the door is used -> Door gate -> Target itself" and by_key["prop:Gate@3.00,0.00,0.00"]["status"] == "none")
        os.remove(mirror.state_path(d))
        quiet(d, "Cellar", "t", wire={"prop:Lever@0.00,0.00,0.00": {"target": "nowhere"}})
        got, _ = call(d, "handwave_inspect_wires", {"scene": "Cellar"})
        check("inspect_wires: with no game to ask, a target nothing in the patch names is unverified, not missing",
              not got["live"] and {r["key"]: r["status"] for r in got["wires"]}["prop:Lever@0.00,0.00,0.00"] == "unverified" and got["broken"] == 0)

        # --- propose
        patch_rev = load(d, patch.FILE)["rev"]
        got, err = call(d, "handwave_propose_patch", {"scene": "Main", "note": "A warm light over the hearth", "pin": 3, "by": "helper",
                                                      "patch": {"set": {"prop:Bench@1.20,0.00,-3.40": {"pos": [2.1, 0.0, -3.4]}},
                                                                "add": [{"cat": "light", "pos": [4.2, 1.9, -2.7], "energy": 2.2, "range": 5.0, "color": "#ff9a3c"}]}})
        doc = load(d, mirror.PROPOSALS_FILE)
        check("propose_patch: a pending proposal goes into proposals.json with its id, note, scene, pin and patch; rev 1; no lock or .tmp is left",
              not err and got["id"] == "p1" and doc["rev"] == 1 and doc["proposals"][0]["status"] == "pending" and doc["proposals"][0]["by"] == "helper"
              and doc["proposals"][0]["pin"] == 3 and doc["proposals"][0]["patch"]["add"][0]["energy"] == 2.2
              and not [n for n in os.listdir(d) if n.endswith((".lock", ".tmp"))] and handwave.schema_errors(doc, handwave.load_schema("proposals")) == [])
        got2, _ = call(d, "handwave_propose_patch", {"scene": "Main", "note": "second", "patch": {"env": {"ambient_energy": 0.4}}})
        text, err = call(d, "handwave_propose_patch", {"scene": "Main", "note": "bad", "patch": {"add": [{"cat": "light", "pos": [0, 0]}]}})
        text2, err2 = call(d, "handwave_propose_patch", {"scene": "Main", "patch": {"env": {"ambient_energy": 0.4}}})
        text3, err3 = call(d, "handwave_propose_patch", {"scene": "Main", "note": "empty", "patch": {}})
        check("propose_patch: ids go up; a patch that does not fit, a missing note and an empty patch are refused and nothing is written",
              got2["id"] == "p2" and err and "does not fit" in text and err2 and "`note` is required" in text2 and err3 and "empty" in text3
              and load(d, mirror.PROPOSALS_FILE)["rev"] == 2)
        check("propose_patch: the live patch is not touched by a proposal", load(d, patch.FILE)["rev"] == patch_rev and "prop:Bench@1.20,0.00,-3.40" not in load(d, patch.FILE)["scenes"]["Main"]["set"])

        # --- promote
        repo = os.path.join(tmp, "repo")
        os.makedirs(repo)
        with open(os.path.join(repo, "project.godot"), "w", encoding="utf-8") as f:
            f.write("config_version=5\n")
        with open(os.path.join(repo, "main.tscn"), "w", encoding="utf-8", newline="") as f:
            f.write(handwave.FIXTURE_SCENE)
        with open(os.path.join(repo, "town.gd"), "w", encoding="utf-8") as f:
            f.write("extends Node3D\nfunc _ready():\n\t_put(\"Stall\", Vector3(4, 0, 4))\n")
        p = os.path.join(tmp, "promote")
        quiet(p, "Main", "t", {"set": {"light:BarLamp@-1.82,1.38,-2.35": {"energy": 3.1}}})
        quiet(p, "Town", "t", {"set": {"prop:Stall@4.00,0.00,4.00": {"pos": [5.0, 0.0, 4.0], "src": {"at": "town.gd:3", "fn": "_ready"}},
                                                  "batch:boxes@0.00,0.00,0.00#14": {"delete": True}},
                                         "add": [{"cat": "light", "pos": [0.0, 2.0, 0.0]}]})
        before = handwave.read_text(os.path.join(repo, "main.tscn"))
        got, err = call(p, "handwave_promote", {"repo": repo})
        notes = {(e["scene"], e["key"]): e["scope_note"] for e in got.get("entries", [])} if not err else {}
        check("promote: a dry run by default: the diff, nothing written, and a scope_note for every entry", not err and got["applied"] is False and got["wrote"] == []
              and "DRY RUN" in got["text"] and handwave.read_text(os.path.join(repo, "main.tscn")) == before and len(got["entries"]) == 4)
        check("promote: the scope notes say what changes for good: a scene file wherever it is loaded, a script line, one piece of a batch, a new builder line",
              notes.get(("Main", "light:BarLamp@-1.82,1.38,-2.35")) == "Changes main.tscn wherever it is loaded"
              and notes.get(("Town", "prop:Stall@4.00,0.00,4.00"), "").startswith("Runtime-built script line town.gd:3")
              and notes.get(("Town", "batch:boxes@0.00,0.00,0.00#14"), "").startswith("Changes batch piece #14 only")
              and notes.get(("Town", "add:a1")) == "Runtime-built: a new line in the script that builds this scene, written by you"
              and "SCOPE light:BarLamp@-1.82,1.38,-2.35: Changes main.tscn wherever it is loaded" in got["text"])
        got, err = call(p, "handwave_promote", {"repo": repo, "scene": "Main", "apply": True})
        check("promote: apply: true writes the .tscn and says which; a builder script is never written", not err and got["applied"] is True and got["wrote"] == ["main.tscn"]
              and "light_energy = 3.1" in handwave.read_text(os.path.join(repo, "main.tscn"))
              and handwave.read_text(os.path.join(repo, "town.gd")).endswith("Vector3(4, 0, 4))\n"))
        text, err = call(p, "handwave_promote", {"repo": repo, "scene": "Nowhere"})
        check("promote: a scene the patch has not is an error that lists the scenes it has", err and "Main" in text and "Town" in text)

        # --- v0.6: the open Godot editor: its state in the snapshot, and a promotion through it
        got, err = call(p, "handwave_scene_snapshot")
        check("scene_snapshot: with no editor, `editor` is null", not err and got["editor"] is None)
        patch.write(editor.state_path(p), {"version": 1, "rev": 1, "written": "2026-11-18T12:00:00", "pid": os.getpid(), "running": True, "project": repo,
                                           "active": "res://main.tscn", "scenes": [{"path": "res://main.tscn", "unsaved": False}],
                                           "selection": [{"path": "Lights/BarLamp", "class": "OmniLight3D"}], "playing": False, "acks": []})
        got, err = call(p, "handwave_scene_snapshot")
        check("scene_snapshot: with an editor open, `editor` says it is live, which scene is active, which are open and unsaved, and what is selected: with no game running too",
              not err and got["state"] is None and got["editor"]["live"] is True and got["editor"]["active"] == "res://main.tscn"
              and got["editor"]["scenes"] == [{"path": "res://main.tscn", "unsaved": False}] and got["editor"]["selection"] == [{"path": "Lights/BarLamp", "class": "OmniLight3D"}])
        answer = {"status": "applied", "saved": True, "unsaved_before": False, "message": ""}
        stop = threading.Event()

        def plays():
            seen = set()
            while not stop.is_set():
                for req in patch.read(editor.queue_path(p), {}).get("requests") or []:
                    if req["id"] not in seen:
                        seen.add(req["id"])
                        doc = patch.read(editor.state_path(p), {})
                        doc["acks"] = doc["acks"] + [dict(answer, id=req["id"], scene=req["scene"], ops=len(req["ops"]))]
                        patch.write(editor.state_path(p), dict(doc, rev=doc["rev"] + 1))
                time.sleep(0.02)
        threading.Thread(target=plays, daemon=True).start()
        quiet(p, "Main", "t", {"set": {"light:BarLamp@-1.82,1.38,-2.35": {"energy": 4.4}}})
        before = handwave.read_text(os.path.join(repo, "main.tscn"))
        got, err = call(p, "handwave_promote", {"repo": repo, "scene": "Main", "apply": True})
        check("promote: a scene the open editor holds goes through the editor, not under it: `live` names it, the text says one undo step, and the tool wrote no file itself",
              not err and got["live"] == ["main.tscn"] and got["wrote"] == ["main.tscn"] and got["unsaved"] == [] and "Ctrl+Z undoable" in got["text"]
              and handwave.read_text(os.path.join(repo, "main.tscn")) == before)
        answer.update(saved=False, unsaved_before=True)
        got, err = call(p, "handwave_promote", {"repo": repo, "scene": "Main", "apply": True})
        check("promote: a scene with unsaved edits in the editor is applied there and listed as `unsaved`: the file does not hold it yet",
              not err and got["live"] == ["main.tscn"] and got["wrote"] == [] and got["unsaved"] == ["main.tscn"])
        answer.update(status="refused", message="operation 1 (set): no node Lights/BarLamp in the open scene")
        text, err = call(p, "handwave_promote", {"repo": repo, "scene": "Main", "apply": True})
        check("promote: the editor's refusal is an error result with its reason, and nothing is written", err and "the editor refused the edit" in text
              and "no node Lights/BarLamp" in text and handwave.read_text(os.path.join(repo, "main.tscn")) == before)
        got, err = call(p, "handwave_promote", {"repo": repo, "scene": "Main", "apply": True, "editor": False})
        stop.set()
        check("promote: editor: false writes the .tscn on disk, as with no editor", not err and got["live"] == [] and got["wrote"] == ["main.tscn"]
              and "light_energy = 4.4" in handwave.read_text(os.path.join(repo, "main.tscn")))
        os.remove(editor.state_path(p))

        # --- an agent's own pins, and proposals under an id of their own
        qa = os.path.join(tmp, "qa")
        person = {"id": 3, "status": "open", "source": "overlay", "note": "too dark", "tags": ["Light"], "scene": {"key": "Main"}, "hit": {"position": [1, 0, 2]}}
        patch.write(os.path.join(qa, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [person]})
        got, err = call(qa, "handwave_add_pin", {"scene": "Main", "note": "the crate floats over the floor", "target": "prop:Crate@2.00,0.00,0.00", "severity": "warn",
                                                 "tags": ["Bug"], "by": "qa-agent", "diagnostics": {"gap_cm": 12}})
        doc = load(qa, patch.PINS_FILE)
        check("add_pin: the pin is appended to annotations.json (the person's pin is as it was), with the next id, source agent, the qa-agent tag, its severity and diagnostics; "
              "the result is its id and the file's path; the file fits its schema and no lock or .tmp is left",
              not err and got["id"] == 4 and got["path"] == os.path.join(qa, patch.PINS_FILE) and got["source"] == "agent" and got["tags"] == ["qa-agent", "Bug"]
              and doc["pins"][0] == person and doc["rev"] == 2 and doc["pins"][1]["by"] == "qa-agent" and doc["pins"][1]["status"] == "open"
              and doc["pins"][1]["hit"]["src"] == {"key": "prop:Crate@2.00,0.00,0.00"} and doc["pins"][1]["hit"]["position"] == [2.0, 0.0, 0.0]
              and doc["pins"][1]["diagnostics"] == {"gap_cm": 12} and doc["pins"][1]["time"].endswith("Z")
              and handwave.schema_errors(doc, handwave.load_schema("annotations")) == [] and not [n for n in os.listdir(qa) if n.endswith((".lock", ".tmp"))])
        got2, err2 = call(qa, "handwave_add_pin", {"scene": "Main", "note": "the HUD's clock is cut off", "pos2d": [1240, 12], "by": "tester", "qa": True, "severity": "blocker"})
        text3, err3 = call(qa, "handwave_add_pin", {"note": "no scene"})
        text4, err4 = call(qa, "handwave_add_pin", {"scene": "Main"})
        text5, err5 = call(qa, "handwave_add_pin", {"scene": "Main", "note": "n", "pos": [1, 2]})
        text6, err6 = call(qa, "handwave_add_pin", {"scene": "Main", "note": "n", "severity": "fatal"})
        check("add_pin: a place on the screen, and qa: true tags it whoever pins; a missing scene or note, two numbers for pos and an unknown severity are errors that say "
              "what to do, and write nothing", not err2 and got2["id"] == 5 and got2["tags"] == ["qa-agent"] and load(qa, patch.PINS_FILE)["pins"][2]["hit"]["position2d"] == [1240.0, 12.0]
              and err3 and "`scene` is required" in text3 and err4 and "`note` is required" in text4 and err5 and "pos takes 3 numbers" in text5 and "Nothing was written" in text5
              and err6 and "severity is one of info, warn, blocker" in text6 and load(qa, patch.PINS_FILE)["rev"] == 3)
        listed, _ = call(qa, "handwave_list_pins")
        by_tag, _ = call(qa, "handwave_list_pins", {"tag": "qa-agent"})
        agents, _ = call(qa, "handwave_list_pins", {"source": "agent"})
        own, _ = call(qa, "handwave_list_pins", {"source": "overlay"})
        both, _ = call(qa, "handwave_list_pins", {"source": "all", "tag": "Bug"})
        text, err = call(qa, "handwave_list_pins", {"source": "robot"})
        check("list_pins: every pin says who made it (source, and an agent's by and severity); tag and source narrow the list; a source it does not know is an error",
              [(p["id"], p["source"], p["by"], p["severity"]) for p in listed["pins"]] == [(3, "overlay", None, None), (4, "agent", "qa-agent", "warn"), (5, "agent", "tester", "blocker")]
              and [p["id"] for p in by_tag["pins"]] == [4, 5] and [p["id"] for p in agents["pins"]] == [4, 5] and [p["id"] for p in own["pins"]] == [3]
              and [p["id"] for p in both["pins"]] == [4] and listed["pins"][1]["diagnostics"] == ["gap_cm 12"] and listed["pins"][2]["position2d"] == [1240.0, 12.0]
              and err and "`source` is one of agent, overlay, all" in text)
        sun = {"env": {"sun_energy": 0.5}}
        got, err = call(qa, "handwave_propose_patch", {"scene": "Main", "note": "a warmer sun", "patch": sun, "id": "sun-fix"})
        again, err2 = call(qa, "handwave_propose_patch", {"scene": "Main", "note": "a warmer sun", "patch": sun, "id": "sun-fix"})
        doc = load(qa, mirror.PROPOSALS_FILE)
        doc["proposals"][0].update(status="dismissed", decided="2026-11-18T10:05:00")  # as the game writes it when the person presses Dismiss
        patch.write(mirror.proposals_path(qa), dict(doc, rev=doc["rev"] + 1))
        text, err3 = call(qa, "handwave_propose_patch", {"scene": "Main", "note": "a warmer sun", "patch": sun, "id": "sun-fix"})
        forced, err4 = call(qa, "handwave_propose_patch", {"scene": "Main", "note": "they asked to see it again", "patch": sun, "id": "sun-fix", "force": True})
        doc = load(qa, mirror.PROPOSALS_FILE)
        check("propose_patch: with an id of its own the same call again adds no proposal and writes nothing; one the person dismissed is refused with what to do; force makes it "
              "pending again and says what it was", not err and got["id"] == "sun-fix" and not err2 and again["id"] == "sun-fix" and err3 and "proposal sun-fix is dismissed" in text
              and "`force`" in text and not err4 and forced["id"] == "sun-fix" and len(doc["proposals"]) == 1 and doc["rev"] == 3 and doc["proposals"][0]["status"] == "pending"
              and doc["proposals"][0]["was"] == "dismissed" and handwave.schema_errors(doc, handwave.load_schema("proposals")) == [])
        v_got, v_err = call(qa, "handwave_propose_patch", {"scene": "Main", "note": "Two moods", "id": "moods", "variants": [
            {"label": "Warm", "patch": {"env": {"sun_energy": 0.55}}}, {"label": "Cool", "patch": {"env": {"sun_energy": 0.95}}}]})
        v_doc = load(qa, mirror.PROPOSALS_FILE)
        v_entry = next((p for p in v_doc["proposals"] if p["id"] == "moods"), {})
        check("propose_patch variants: accepts variants without top-level patch, stores normalized labels, and fits schema",
              not v_err and v_got["id"] == "moods" and len(v_entry.get("variants") or []) == 2
              and v_entry.get("patch") == {"env": {"sun_energy": 0.55}} and handwave.schema_errors(v_doc, handwave.load_schema("proposals")) == [])

        # --- playtest todo checklist tools
        td = os.path.join(tmp, "mcp_todo")
        os.makedirs(td)
        got0, err0 = call(td, "handwave_get_checklist")
        got1, err1 = call(td, "handwave_set_checklist", {"title": "Combat & Lighting", "items": ["Check lantern trigger", {"text": "Verify west nook", "scene": "Main", "target": "NookWall"}]})
        got2, err2 = call(td, "handwave_set_checklist", {"mode": "append", "items": ["Check HUD scale"]})
        checklist.check_item(td, "t1", "passed")
        got3, err3 = call(td, "handwave_get_checklist", {"pending_only": True})
        got4, err4 = call(td, "handwave_set_checklist", {"mode": "clear"})
        bad_cl, err5 = call(td, "handwave_set_checklist", {"items": []})
        check("checklist tools: get (empty, read-only), set (replace + append), pending_only filter, clear, and empty-items error; fits schema",
              not err0 and got0["counts"]["total"] == 0 and not err1 and got1["rev"] == 1 and got1["counts"]["total"] == 2
              and not err2 and got2["rev"] == 2 and got2["counts"]["total"] == 3 and got2["items"][1]["target"] == "NookWall"
              and not err3 and len(got3["items"]) == 2 and got3["counts"]["passed"] == 1
              and not err4 and got4["counts"]["total"] == 0 and got4["rev"] == 4
              and err5 and "`items`" in bad_cl and handwave.schema_errors(load(td, checklist.FILE), handwave.load_schema("checklist")) == [])

        # --- inbox events, reply, and agent status tools
        ib = os.path.join(tmp, "mcp_inbox")
        os.makedirs(ib)
        ev0, e0 = call(ib, "handwave_get_events")
        st0, e1 = call(ib, "handwave_set_agent_status", {"status": "working", "summary": "Checking lights", "ttl": 30})
        inbox.append_message(ib, "player", "Dim the hearth", scene="Main")
        ev1, e2 = call(ib, "handwave_get_events", {"since": ev0["cursor"]})
        rep, e3 = call(ib, "handwave_reply", {"reply_to": "m1", "text": "Sent proposal p1", "proposal": "p1"})
        ev2, e4 = call(ib, "handwave_get_events", {"since": ev1["cursor"]})
        bad_ev, e5 = call(ib, "handwave_get_events", {"since": "bogus"})
        check("inbox tools: get_events (read-only + cursor), set_agent_status, reply (linked), and bad-cursor error; fit schemas",
              not e0 and ev0["count"] == 0 and not ev0["agent"]["live"]
              and not e1 and st0["state"]["status"] == "working"
              and not e2 and ev1["count"] == 1 and ev1["events"][0]["id"] == "m1" and ev1["agent"]["live"]
              and not e3 and rep["message"]["id"] == "m2" and rep["message"]["reply_to"] == "m1" and rep["message"]["proposal"] == "p1"
              and not e4 and ev2["count"] == 0 and e5 and "bad cursor" in bad_ev
              and handwave.schema_errors(load(ib, inbox.REQUESTS_FILE), handwave.load_schema("requests")) == []
              and handwave.schema_errors(load(ib, inbox.AGENT_STATE_FILE), handwave.load_schema("agent_state")) == [])

        # --- camera bookmarks tools
        bmd = os.path.join(tmp, "mcp_bm")
        os.makedirs(bmd)
        b0, be0 = call(bmd, "handwave_list_bookmarks")
        b1, be1 = call(bmd, "handwave_set_bookmark", {"name": "Hero Entry", "scene": "Main", "camera": {"position": [0, 2.2, 6], "rot_deg": [-10, 0, 0], "fov": 72}, "note": "Wide entry"})
        b2, be2 = call(bmd, "handwave_view_bookmark", {"id": "hero-entry"})
        b3, be3 = call(bmd, "handwave_capture_bookmarks", {"scene": "Main"})
        b4, be4 = call(bmd, "handwave_list_bookmarks", {"scene": "Main"})
        b5, be5 = call(bmd, "handwave_set_bookmark", {"mode": "remove", "id": "hero-entry"})
        b_bad, be6 = call(bmd, "handwave_view_bookmark", {"id": "missing"})
        check("bookmark tools: list (empty, read-only), upsert, view, capture, scene filter, remove, and missing-id error; fit schema",
              not be0 and b0["count"] == 0 and not be1 and b1["bookmark"]["id"] == "hero-entry"
              and not be2 and b2["request"]["kind"] == "view" and not be3 and b3["request"]["kind"] == "capture"
              and not be4 and b4["count"] == 1 and not be5 and b5["removed"]["id"] == "hero-entry"
              and be6 and "no bookmark" in b_bad
              and handwave.schema_errors(load(bmd, bookmarks.BOOKMARKS_FILE), handwave.load_schema("bookmarks")) == [])
        a0, ae0 = call(bmd, "handwave_set_auto_capture")
        a1, ae1 = call(bmd, "handwave_set_auto_capture", {"on_hitch": True, "hitch_ms": 45, "max_shots": 5})
        a2, ae2 = call(bmd, "handwave_set_auto_capture", {"unattended": True})
        a3, ae3 = call(bmd, "handwave_set_auto_capture", {"max_shots": 0})
        a4, ae4 = call(bmd, "handwave_capture_bookmarks", {"scene": "Nowhere", "auto_frame": True})
        check("auto-capture tool: no setting reads only; it sets on_hitch, hitch_ms and max_shots (the CLI's `bookmarks auto`); `unattended` "
              "and a ring of 0 are refused; a capture of a scene with no views is written with auto_frame; the file fits its schema",
              not ae0 and a0["wrote"] is False and a0["auto_capture"]["on_hitch"] is False
              and not ae1 and a1["wrote"] is True and a1["auto_capture"]["on_hitch"] is True and a1["auto_capture"]["hitch_ms"] == 45.0
              and a1["auto_capture"]["max_shots"] == 5 and "AUTO  hitch" in a1["text"]
              and ae2 and "unattended" in a2 and ae3 and "max_shots" in a3
              and not ae4 and a4["request"]["auto_frame"] is True
              and bookmarks.load_bookmarks(bmd)["auto_capture"]["on_hitch"] is True
              and handwave.schema_errors(load(bmd, bookmarks.BOOKMARKS_FILE), handwave.load_schema("bookmarks")) == [])

        # --- over real stdio, and what the source holds
        asked = [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}}, {"jsonrpc": "2.0", "method": "notifications/initialized"},
                 {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "handwave_apply_patch", "arguments": {"scene": "Main", "patch": {"env": {"sun_energy": 0.7}}}}},
                 {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "handwave_propose_patch", "arguments": {"scene": "Main", "note": "n", "patch": {"env": {"sun_energy": 0.5}}}}}]
        env = dict(os.environ, HANDWAVE_OUT=os.path.join(tmp, "stdio"))
        run = subprocess.run([sys.executable, os.path.abspath(__file__)], input="".join(json.dumps(m) + "\n" for m in asked) + "not json\n",
                             capture_output=True, text=True, env=env, cwd=tmp, timeout=60)
        answers = [json.loads(line) for line in run.stdout.splitlines()]
        check("stdio: one JSON message a line in, one out; nothing else reaches stdout (what a verb prints comes back in the result); the folder is $HANDWAVE_OUT",
              run.returncode == 0 and [a.get("id") for a in answers] == [1, 2, 3, None] and answers[0]["result"]["protocolVersion"] == "2025-06-18"
              and json.loads(answers[1]["result"]["content"][0]["text"])["log"].startswith("handwave_patch.json rev 1")
              and json.loads(answers[2]["result"]["content"][0]["text"])["id"] == "p1" and answers[3]["error"]["code"] == -32700
              and os.path.exists(os.path.join(tmp, "stdio", patch.FILE)) and os.path.exists(os.path.join(tmp, "stdio", mirror.PROPOSALS_FILE)))
        asked = [{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "handwave_add_pin", "arguments": {"scene": "Main", "note": "seen by a QA pass", "pos": [1, 2, 3]}}},
                 {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "handwave_list_pins", "arguments": {"tag": "qa-agent", "source": "agent"}}}]
        run = subprocess.run([sys.executable, os.path.abspath(__file__), "--dir", os.path.join(tmp, "stdio_qa")], input="".join(json.dumps(m) + "\n" for m in asked),
                             capture_output=True, text=True, cwd=tmp, timeout=60)
        answers = [json.loads(json.loads(line)["result"]["content"][0]["text"]) for line in run.stdout.splitlines()]
        check("stdio: add_pin and then list_pins by tag and source, over the wire: the pin made is the pin listed", run.returncode == 0 and len(answers) == 2
              and answers[0]["id"] == 1 and answers[0]["path"] == os.path.join(tmp, "stdio_qa", patch.PINS_FILE) and answers[1]["count"] == 1
              and answers[1]["pins"][0]["id"] == 1 and answers[1]["pins"][0]["note"] == "seen by a QA pass" and answers[1]["pins"][0]["position"] == [1.0, 2.0, 3.0])
        run = subprocess.run([sys.executable, os.path.abspath(__file__), "--dir", os.path.join(tmp, "flag")], capture_output=True, text=True, cwd=tmp, timeout=60,
                             input=json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "handwave_apply_patch",
                                                                                                             "arguments": {"scene": "Main", "patch": {"env": {"sun_energy": 0.7}}}}}) + "\n")
        check("--dir wins over the environment and the working directory", run.returncode == 0 and os.path.exists(os.path.join(tmp, "flag", patch.FILE)))
        # --project: resolves custom adapter OUT_DIR and defaults handwave_promote repo even from outside cwd
        ad_proj = os.path.join(tmp, "adproj")
        ad_out = os.path.join(tmp, "shared_hw")
        os.makedirs(os.path.join(ad_proj, "tools", "handwave_g"))
        os.makedirs(ad_out)
        with open(os.path.join(ad_proj, "project.godot"), "w", encoding="utf-8") as f:
            f.write('config_version=5\n[handwave]\nadapter/script="res://tools/handwave_g/g_handwave_adapter.gd"\n')
        with open(os.path.join(ad_proj, "main.tscn"), "w", encoding="utf-8", newline="") as f:
            f.write(handwave.FIXTURE_SCENE)
        with open(os.path.join(ad_proj, "tools", "handwave_g", "g_handwave_adapter.gd"), "w", encoding="utf-8") as f:
            f.write(f'extends "res://addons/handwave_gd/handwave_adapter.gd"\nconst OUT_DIR := "{ad_out}"\n')
        quiet(ad_out, "Main", "t", {"set": {"light:BarLamp@-1.82,1.38,-2.35": {"energy": 2.9}}})
        patch.write(os.path.join(ad_out, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [
            {"id": 9, "status": "open", "note": "outside cwd", "tags": [], "scene": {"key": "Main"}, "hit": {"position": [0, 0, 0], "src": {"key": "light:BarLamp@-1.82,1.38,-2.35"}}}]})
        proj_calls = [{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "handwave_list_pins", "arguments": {}}},
                      {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "handwave_promote", "arguments": {"scene": "Main"}}}]
        clean_env = {k: v for k, v in os.environ.items() if k not in ("HANDWAVE_OUT", "STAGEHAND_OUT", "HANDWAVE_PROJECT")}
        run = subprocess.run([sys.executable, os.path.abspath(__file__), "--project", ad_proj],
                             input="".join(json.dumps(m) + "\n" for m in proj_calls), capture_output=True, text=True, env=clean_env, cwd=tmp, timeout=60)
        p_ans = [json.loads(line) for line in run.stdout.splitlines()]
        p_pins = json.loads(p_ans[0]["result"]["content"][0]["text"]) if len(p_ans) == 2 else {}
        p_prom = json.loads(p_ans[1]["result"]["content"][0]["text"]) if len(p_ans) == 2 else {}
        check("--project resolves adapter OUT_DIR and defaults promote repo even when cwd is outside the project",
              run.returncode == 0 and len(p_ans) == 2 and p_pins.get("count") == 1 and p_pins["pins"][0]["id"] == 9
              and "light_energy = 2.9" in p_prom.get("text", "") and "Changes main.tscn wherever it is loaded" in p_prom.get("text", ""))
        source = handwave.read_text(os.path.abspath(__file__)) + "".join(handwave.read_text(os.path.join(HERE, "..", "cli", n)) for n in ("mirror.py", "checklist.py", "bookmarks.py", "inbox.py", "patch.py", "editor.py"))
        imports = {line.split()[1].split(".")[0] for line in source.splitlines() if line.startswith(("import ", "from "))}
        check("the server and what it stands on import the standard library and the CLI's own modules only: no socket, no HTTP, no package",
              imports <= {"argparse", "copy", "io", "json", "os", "re", "subprocess", "sys", "tempfile", "threading", "time", "contextlib", "handwave", "mirror", "checklist", "bookmarks", "inbox", "patch", "editor", "tscn"})
        vendors = ["cl" + "aude", "co" + "dex", "anti" + "gravity", "gem" + "ini", "anth" + "ropic", "open" + "ai", "wind" + "surf", "cop" + "ilot"]
        check("no vendor's name is in the server or the mirror", not [v for v in vendors if v in source.lower()])

    total = passed + len(failed)
    for name in failed:
        print(f"FAIL: {name}")
    print(f"HANDWAVE_MCP_SELFTEST {'PASS' if not failed else 'FAIL'} {passed}/{total}")
    return 0 if not failed else 1


def main(argv=None):
    global PROJECT
    argv = sys.argv[1:] if argv is None else argv
    if "--selftest" in argv:
        return selftest()
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--dir", default=None, help="the handwave folder (default: $HANDWAVE_OUT, adapter OUT_DIR, else .handwave)")
    p.add_argument("--project", default=None, help="the Godot project's folder (default: $HANDWAVE_PROJECT, else cwd)")
    args = p.parse_args(argv)
    proj = args.project or os.environ.get("HANDWAVE_PROJECT") or None
    PROJECT = os.path.abspath(proj) if proj else None
    if args.dir:
        folder = args.dir
    elif os.environ.get("HANDWAVE_OUT") or os.environ.get("STAGEHAND_OUT"):
        folder = patch.default_dir()
    elif PROJECT:
        folder = patch.default_dir(PROJECT)
    else:
        folder = patch.default_dir()
    serve(folder.rstrip("/") or "/", sys.stdin, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main())

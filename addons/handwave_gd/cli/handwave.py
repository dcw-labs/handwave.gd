#!/usr/bin/env python3
"""handwave.py: the agent CLI of handwave.gd. Python 3 stdlib only; no Godot, no socket, no daemon.

The game writes pins (annotations.json) and ticket bundles; this CLI reads them, edits handwave_patch.json (the
open game applies it within half a second), and promotes approved changes into scene files or builder scripts.

  handwave.py pins [--open] [--tag qa-agent] [--source agent|overlay|all]
                                                the pins: status, tags, key, builder line, diagnostics, and what the
                                                live patch already holds for the target (`patch set pos, scale`);
                                                only those with a tag; only an agent's own, or only the person's
  handwave.py add-pin --scene <scene> --note "..." [--target <key | node path>] [--pos x,y,z | --pos2d x,y]
                      [--tags a,b] [--severity info|warn|blocker] [--qa] [--by <who>] [--screenshot <png>]
                      [--diagnostics '<json>' | @file] [--room <room>] [--json]
                                                a pin of the agent's own, appended to annotations.json (source: agent,
                                                the tag qa-agent with --qa or a --by that names an agent): the person's
                                                pins stay as they are; the game and the editor mark it [QA]
  handwave.py pins resolve <id> [--reply "..."] mark a pin done: it leaves the game's screen (also: resolve <id> words,
                                                resolve-pin <id> words)
  handwave.py pins clear-done                   move the done pins into annotations_archive.json
  handwave.py tags [list [asset]]               the person's own asset tags (asset_tags.json)
  handwave.py tags add|remove <asset> <tag>...  tag a res:// asset (or actor:<id>) for the shelf's search
  handwave.py show                              print the live patch
  handwave.py set <scene> <key> field=value...  pos=x,y,z rot_deg=x,y,z rot=<yaw> scale=<s> hidden=true
                                                (a Node2D or a Control: pos=x,y rot_deg=<deg> scale=sx,sy)
                                                energy= range= attenuation= color=#rrggbb shadow=true
                                                flicker=0..1 flicker_hz=0.5..16 flicker_style=candle|torch|lightning
                                                modulate=#rrggbbaa (a sprite, a Node2D or a Control)
                                                --solid | --no-solid (solid=true|false): a collider on a prop;
                                                <key> may be an add's id (a1, add:a1)
  handwave.py add-light <scene> x y z [field=value...]
  handwave.py add-prop <scene> <asset> x y z [field=value...] [--no-solid]     a new prop is solid
  handwave.py add-actor <scene> <actor_id> x y z [facing=S ...]
  handwave.py add-zone <scene> <box|sphere|point> x y z [size=x,y,z | radius=r] [role=... id=...]
  handwave.py wire <scene> <key | add id> [role=door id=... action=... target=... once=true params.k=v]
                                                [waypoints="x,y,z;x,y,z"] [--clear]   a node's behaviour and path
  handwave.py summary [scene]                   each scene's entries in numbers (zones, behaviours, paths too)
  handwave.py swap <scene> <key> <asset>
  handwave.py hide <scene> <key>
  handwave.py delete <scene> <key | add id>     an add leaves the patch; a built node, or one piece of a batch
                                                (a key with #i), gets delete=true (alias: del)
  handwave.py dup <scene> <key | add id> [field=value...]
  handwave.py revert <scene> <key | add id | env>      (alias: rm)
  handwave.py revert-scene <scene>
  handwave.py env <scene> ambient_energy=0.3 sun_energy=0.7
  handwave.py promote [scene] [--apply] [--clear] [--repo <dir>] [--scene-file <tscn>] [--parent <node path>] [--no-editor]
                                                a hand-authored .tscn: the edit as a diff (--apply writes it);
                                                a builder-made node: the line to change in the builder script;
                                                a world built at run time: the call chain, or `maybe` lines.
                                                A scene the open Godot editor holds is not written on disk: --apply
                                                sends the edit to that editor, one undo step there (LIVE); it saves
                                                the scene unless it had unsaved edits. --no-editor writes the file
  handwave.py clear <scene>                     snapshot the patch to history/, then drop the scene from it
  handwave.py state [--json]                    the running game's live_state.json: scene, camera, mode, the locked
                                                and hovered targets, patch counts, zones, proposals and any beacon.
                                                With F2 closed, Live Track shares player data. Otherwise the closed
                                                state is stale, as is the last snapshot of a stopped game. EDITOR:
                                                what the open Godot editor shows (editor_state.json): the open
                                                scenes, the active one, the unsaved ones, the selected nodes
  handwave.py wires [scene] [--json]            every node that carries behaviour, as When -> Action -> Target, from
                                                the running game and the patch; a target no node has is flagged
  handwave.py propose <scene> --note "..." (--patch '<json>' | --patch @file | --patch - | --from-dir <folder>)
                                                [--pin <id>]   a patch that is not applied yet: the game draws it
                                                as ghosts with Accept, Tweak and Dismiss. Prints the proposal's id
                                                [--id <id>]    under the caller's own id: the same call again brings
                                                a pending one up to date and adds none; one the person decided is
                                                refused, unless --force makes it pending again
  handwave.py proposals [--pending] [--json]    the proposals and what the person did with each
  handwave.py proposals withdraw <id>           take a pending proposal back
  handwave.py todo [list] [--pending] [--json]  the playtest todo list (checklist.json): ordered steps for this run
  handwave.py todo set [--title "..."] [--append] [--items '<json>' | @file | -] [step ...]
                                                write (or append to) the run's playtest todo list; the game shows it
  handwave.py todo add "<text>" [--scene <s>] [--target <key>] [--pin <id>] [--id <id>] [--note "..."] [--title "..."]
                                                add one playtest todo step (or update a pending one with --id)
  handwave.py todo check <id> <pending|passed|failed|skipped> [--note "..."] [--pin <fail_pin>]
                                                set one step's status under lock
  handwave.py todo rm <id> | clear              remove one step, or clear the playtest todo list
  handwave.py events [--since <cursor>] [--all] [--json]
                                                read-only: new player messages, pins/moments, proposal decisions and failed checklist items
  handwave.py listen [--timeout 600] [--since <cursor>] [--summary "..."] [--ttl 20] [--json]
                                                wait for the next playtest event while keeping agent_state.json alive
  handwave.py reply <msg-id | -> "<text>" [--proposal <id>] [--pin <id>] [--checklist <id>] [--json]
                                                append an agent reply to requests.json under lock
  handwave.py ask "<text>" [--scene <s>] [--target <key>] [--pin <id>] [--proposal <id>] [--checklist <id>] [--json]
                                                append a player message to requests.json under lock
  handwave.py agent-status [listening|working|idle|offline] [--summary "..."] [--ttl 20] [--json]
                                                read (with no status) or update agent_state.json presence
  handwave.py init [<project>] [--copy|--link] [--autoload=project|override] [--scaffold-adapter=<slug>] [--mcp] [--skill] [--agents] [--out-dir=<dir>]
                                                put the addon into a Godot 4 project and wire it: the autoload, the
                                                editor plugin (it strips the addon from a release), .handwave/;
                                                --mcp also writes the stdio MCP server's entry into .mcp.json
  handwave.py --profile [<project>] [--json]    what a project looks like to the overlay, and the hooks worth
                                                filling in for it (a brief for an agent; reads, writes nothing)
  handwave.py dropin [--godot "<command>"]      the 60-second drop-in gate: three projects with no adapter
  handwave.py editor-check [--godot "<command>"]  the editor bridge's gate: needs Godot, and a display for its live part
  handwave.py tickets                           the exported ticket bundles, each with the pins on its target
  handwave.py issue <ticket | pin id | dir>     a Markdown issue body for Gitea / GitHub ("pin:3" forces a pin)
  handwave.py repro <ticket | pin id>           the godot command that restores the ticket's pose
  handwave.py view-pin <id> [--ttl 30] [--json] the running game goes to a pin: its place, the StageCam on the pin's
                                                camera, its target locked (view_pin.json; a game started within
                                                --ttl seconds goes there too)
  handwave.py validate                          check the folder's JSON files against the schemas
  handwave.py where                             the folder and the project in use
  handwave.py --skill                           the operating manual for an agent
  handwave.py --customize [--json]              the map of extension points (@handwave: tags) in the addon
  handwave.py --selftest                        this CLI's checks, in a temporary folder
  handwave.py --version                         the version of handwave.gd this CLI belongs to

The folder is --dir, else $HANDWAVE_OUT, else $STAGEHAND_OUT, else ./.handwave. <scene> is a pin's scene.key; <key> is its hit.src.key. Values are absolute.
These verbs only read: pins (the list), show, summary, state, wires, proposals (the list), todo (the list), events, agent-status (with no status), tickets, issue, repro,
validate, where, and promote without --apply or --clear. Every other verb writes the folder (propose and proposals
withdraw write proposals.json only; todo set/add/check/rm/clear write checklist.json only; reply and ask write requests.json only; agent-status <state> writes agent_state.json only; listen writes agent_state.json only; view-pin writes view_pin.json only; add-pin writes annotations.json and the
picture it was given, and no other pin). Run from outside the project, promote takes --repo <dir>.
An agent with tools and no shell uses addons/handwave_gd/mcp/server.py: the same files through stdio MCP.
"""
import argparse
import difflib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import textwrap
import threading
import time
from contextlib import redirect_stderr, redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import patch  # noqa: E402  the file protocol and the live verbs
import mirror  # noqa: E402  live_state.json, proposals.json, wires
import checklist  # noqa: E402  checklist.json: the playtest todo list for the current run
import bookmarks  # noqa: E402  bookmarks.json: saved camera views and multi-angle capture
import inbox  # noqa: E402  requests.json, agent_state.json, and unified events/listen
import editor  # noqa: E402  editor_state.json, editor_queue.json: a promotion through the open Godot editor
import promote  # noqa: E402  the builder plan and clear
import tscn  # noqa: E402  the .tscn section patcher
import init as installer  # noqa: E402  `init`: the addon into a project
import brief  # noqa: E402  `--profile`: what a project looks like to the overlay
import dropin  # noqa: E402  `dropin`: the three-project drop-in gate
import editor_check  # noqa: E402  `editor-check`: the editor bridge in a real editor

ADDON = os.path.dirname(HERE)  # addons/handwave_gd
VERSION = "0.2.0"  # plugin.cfg's version
SCHEMAS = {"annotations": "annotations.schema.json", "patch": "patch.schema.json", "ticket": "ticket.schema.json",
           "live_state": "live_state.schema.json", "proposals": "proposals.schema.json", "checklist": "checklist.schema.json",
           "bookmarks": "bookmarks.schema.json",
           "requests": "requests.schema.json", "agent_state": "agent_state.schema.json",
           "editor_state": "editor_state.schema.json", "editor_queue": "editor_queue.schema.json", "view_pin": "view_pin.schema.json"}
TAG_KINDS = ["hook", "sensor", "action", "ui-slot", "theme-token"]
TAG_RE = re.compile(r"^(.*?)##\s*@handwave:([\w-]+)\s+([\w./\-]+)\s*(?:—|–|--|-|:)?\s*(.*?)\s*$")

SKILL = """# handwave.gd: operating manual for an agent

handwave.gd is a debug overlay inside a running Godot 4 game. A person plays, presses F2, points at a thing and
pins a note on it. You read the pin, try a fix live through one JSON file, and only then change the source.
You never need to start Godot: everything below is files and this CLI (Python 3 stdlib). With tools and no shell,
the MCP server beside it does the same (see "With MCP and no shell").

    HW="python3 addons/handwave_gd/cli/handwave.py"      # run from the Godot project's root

## The loop

1. `$HW pins --open`: each pin has a note, tags, the scene key, the target's key, the builder line that made it
   (`built file.gd:line in fn`) and what the sensors measured (`diag light / overlap / matte / frame`).
   Look at the pin's picture (`img`) before you act.
   A `patch` line under a pin means the live patch already holds an entry for that target: the person changed
   it in the game. Read `$HW show` before you plan: what they did by hand is to be promoted, not done again.
2. Try the fix live: `set`, `add-light`, `add-prop`, `add-actor`, `swap`, `hide`, `delete`, `dup`, `env`. The open game
   shows it within 0.5 s. Nothing in the project changes. Wrong? `revert <scene> <key>` puts the node back.
3. When the person says it looks right, make it permanent: `$HW promote "<scene>"` prints a diff for a
   hand-authored .tscn (`--apply` writes it) and the exact builder line to edit for a node made by code.
4. After the scene is reloaded or rebuilt: `$HW clear "<scene>"` (snapshot to history/, drop the scene's entries).
5. `$HW pins resolve <id> --reply "what changed"`: the pin leaves the game's screen (a short green toast says so);
   the person finds it and your reply under the drawer's Show Done. `$HW pins clear-done` archives the done ones.

## Commands

    $HW pins [--open]                               $HW show
    $HW pins resolve <id> --reply "what changed"    $HW pins clear-done
    $HW pins [--tag qa-agent] [--source agent|overlay|all]     # only the pins with a tag; only an agent's, or only the person's
    $HW add-pin --scene "<scene>" --note "what is wrong" [--target "<key | node path>"] [--pos x,y,z | --pos2d x,y]
                [--tags Bug,Light] [--severity info|warn|blocker] [--qa] [--by qa-agent] [--screenshot shot.png]
                [--diagnostics '{"fps": 41}']       # a pin of your own, beside the person's (see "Pinning what you found")
    $HW set "<scene>" "<key>" pos=1,0,2 rot=90 scale=1.2 hidden=true energy=3 range=6 color=#ffb45a shadow=true
    $HW set "<scene>" "<light key>" flicker=0.4 flicker_hz=8 flicker_style=candle|torch|lightning   # flicker=0: steady
    $HW set "<scene>" "<sprite, 2D or UI key>" modulate=#ff8040ff
    $HW tags add res://props/barrel.glb tavern hero_prop       $HW tags list       $HW tags remove <asset> <tag>
    $HW add-light "<scene>" x y z energy=2 range=6 color=#ffb85c type=omni|spot
    $HW add-prop "<scene>" res://path/model.glb x y z rot=45 scale=0.6 ground=true     # solid: --no-solid for none
    $HW set "<scene>" "<key | a1>" --solid          # a collider on a prop (--no-solid: walked through); an add by its id
    $HW add-actor "<scene>" <actor_id> x y z facing=S          # ids come from the adapter's actor_catalog()
    $HW swap "<scene>" "<key>" res://path/other.glb
    $HW hide "<scene>" "<key>"          $HW dup "<scene>" "<key or add id>" pos=x,y,z
    $HW delete "<scene>" "<key | a1>"   # an add leaves the patch; a built node gets delete=true: gone in the game
                                        # now, out of its .tscn at `promote --apply`, a DELETE line for a builder;
                                        # a key with #i is one piece of a batch: DELETE BATCH INSTANCE #i
    $HW revert "<scene>" "<key | a1 | env>"         $HW revert-scene "<scene>"
    $HW env "<scene>" ambient_energy=0.3 sun_energy=0.7
    $HW add-zone "<scene>" box|sphere|point x y z size=2,2,2 role=trigger event=enter_cellar   # a trigger volume or a point
    $HW wire "<scene>" "<key | a1>" role=door id=cellar target=cellar_key once=true          # a node's behaviour
    $HW wire "<scene>" "<key | a1>" waypoints="1,0,2;4,0,2;4,0,6"                              # its patrol path
    $HW summary ["<scene>"]                         # set, add, swap, env, zones, behaviors, paths, deleted, solid
    $HW promote ["<scene>"] [--apply] [--clear] [--no-editor]       $HW clear "<scene>"
    $HW state [--json]                  # what the person looks at now (live_state.json); STALE when no game runs
    $HW wires ["<scene>"] [--json]      # each behaviour as When -> Action -> Target; a target that is missing or cannot take the action is flagged
    $HW propose "<scene>" --note "why" --patch '{"set": {"<key>": {"pos": [2.1, 0, -3.4]}}, "add": [{"cat": "light", "pos": [4.2, 1.9, -2.7]}]}'
    $HW propose "<scene>" --note "why" --from-dir /tmp/scratch     # a section built with the live verbs and --dir
    $HW propose "<scene>" --note "why" --id lamp-fix --patch '...'   # under your own id: safe to send again; refused once decided (--force)
    $HW proposals [--pending]           $HW proposals withdraw <id>
    $HW todo [list] [--pending] [--json]            # the playtest todo checklist for this run (checklist.json)
    $HW todo set --title "..." "Step 1" "Step 2"    # replace the run's todo list (--append, or --items '<json>')
    $HW todo add "<text>" [--scene <s>] [--target <key>] [--pin <id>]   $HW todo check <id> passed|failed|skipped   $HW todo clear
    $HW tickets        $HW issue <ticket-001 | pin id>        $HW repro <ticket-001 | pin id>
    $HW view-pin <id> [--ttl 30]        # the running game goes to the pin: its place, its camera, its target locked
    $HW validate       $HW where       $HW --customize       $HW --selftest
    $HW init [<project>] [--mcp] [--skill] [--agents]   # wire addon, .mcp.json/.agents plugins, and skill manual
    $HW --profile [<project>] [--json]  # what a project looks like to the overlay, and the few hooks worth filling in

## The JSON bridge

- The folder: `--dir`, else `$HANDWAVE_OUT`, else `[handwave] output/dir` or `out_dir`, else your adapter's `OUT_DIR`, else `./.handwave/`. `$HW where` prints it.
- `annotations.json` + `pins/pin-NNN.png`: the person's pins, written by the game. On those you change only `status`
  and `reply`, with `resolve`. You add pins of your own with `add-pin`: `source` says who made a pin (`overlay` the
  person, `agent` you). Every writer reads the file again under its lock and changes one pin: none is lost.
  `annotations_archive.json` holds the done pins that `pins clear-done` (or the drawer's Archive Done) moved out.
- `asset_tags.json`: the person's own tags, `{"res://...": ["tavern"]}`. `thumbs/<sha12>.png`: the shelf's rendered
  previews (a cache: safe to delete).
- `handwave_patch.json`: per scene `set` {key: fields}, `add` [entries], `swap` {key: asset}, `env`. Use the verbs;
  do not hand-edit. Each write is .tmp + rename under `<file>.lock` and bumps `rev`. `rev` only goes up.
- `tickets/ticket-NNN/`: `ticket.md`, `repro.json`, `crop.png`, `full.png`, written when the person presses B.
- `<scene>` is a pin's `scene.key`. `<key>` is its `hit.src.key`: `<cat>:<id>@<x>,<y>,<z>` (`#i` an element of a
  batch, `~n` a twin on one spot, `add:a1` a thing the patch added). Quote both in the shell.
- Values are absolute and in world space: `pos=1,0,2` puts the node there. Never a delta.
- `live_state.json`: written by the game while its overlay is open (scene, camera, mode, the locked and hovered
  targets, the patch's counts, zones, the proposals' states). A chosen Guide adds `beacon`. With F2 closed,
  only the player's optional Live Track updates the scene and player pose at most once per second.
  Read with `state`. Never write this file or enable tracking for the player.
- `proposals.json`: patches that are not applied yet. You add one with `propose`; the game sets its `status`.
  Other agents write it too: every write reads the file again under its lock and changes one proposal.
- `editor_state.json`: written by the open Godot editor (the handwave.gd plugin): the open scenes, the active one,
  the unsaved ones, the selection. `state` prints it as `EDITOR`. `editor_queue.json` is `promote --apply`'s. Write neither.
- `view_pin.json`: "go to this pin", written by `view-pin` and by the editor panel's ▶ In Game, read by the game.
  The running game goes there within half a second (collapsed too): the pin's place, the StageCam on the pin's
  camera (the game is paused there), its target locked. Use it to show the person what a pin is about, or to
  look at your fix from the pin's own angle (`state` then gives the camera). It moves the person's view: ask first.

## Propose or apply

- The person asked for it: apply it (`set`, `add-*`, `wire`, `delete`).
- It is your idea, or you are not sure what they meant: `$HW propose` it, with a note. The open game draws it as
  gold ghosts with a card: Accept, Tweak, Dismiss. Then read `$HW proposals`:
  `accepted`: it is in the live patch. `tweaked`: it is in the live patch and the person changed it by hand, so
  read `$HW show` first; their values are the ones to promote. `dismissed`: do not propose it again.
  Still `pending`: they have not looked. Do not apply it behind their back.
- `$HW state` tells you which scene is on screen (`SCENE`) and what is locked. Propose for that scene.
- A proposal's patch has the shape of one scene's section of handwave_patch.json. An add needs no id.
- `--id lamp-fix` (the tool's `id`) when you may send a proposal twice: the second call brings the pending one up
  to date and adds none. Once the person accepted, tweaked or dismissed it, the call is refused; `--force` makes it
  pending again, only when the person asked to see it again.

## Pinning what you found

- A QA pass or a check of your own fix finds things nobody pinned: `$HW --by qa-agent add-pin --scene "<scene>"
  --note "..." --target "<key>" --severity warn`. The person reads it in the game (a cyan disc marked QA, a [QA]
  row) and in the editor's Pins tab, each with All / Mine / QA Agent, and resolves it with a click.
- `--target` is a key or a node path; with a key and no `--pos` the disc stands on the key's own place. `--pos` is
  world space, `--pos2d` viewport pixels (a HUD, a 2D screen). With no place the pin is listed and has no disc.
- `--severity`: `info`, `warn`, `blocker`. The pin gets `source: "agent"` and, when `--by` names an agent or with
  `--qa`, the tag `qa-agent`. It is appended under the file's lock: the person's pins stay as they are.
- Yours: `$HW pins --source agent`. Fixed: `$HW pins resolve <id> --reply "..."`, as any pin.
- A pin is a note. It changes no scene: `propose` a fix, or apply one they asked for.

## Wires

- `$HW wires` prints each node that carries behaviour as `When <trigger> -> <Action> -> Target <target>`, from
  the running game and from the patch. The action is the patch's `event` (`$HW wire ... action=turn_off` writes it).
  `[MISSING TARGET]`: no node has that id, name or key. Fix it with `$HW wire "<scene>" "<key>" target=<id>`, or
  tell the person to press Choose replacement in the Behavior drawer.
- `[METADATA ONLY: <why>]`: the target is there and the game runs no such action on it (`open` on a table). The
  wire is words in the patch: nothing happens in the game until its code handles that action, or the target changes.
- `When ... -> Choose an action -> ...`: the node has a role and no action yet.
- A target names a node by its behaviour's `id`, else its node name, else its key.

## With MCP and no shell

`addons/handwave_gd/mcp/server.py` speaks MCP over stdio (Python 3, no packages, no port). `$HW init --mcp` writes
its entry into `.mcp.json` and `.agents/plugins/handwave/mcp_config.json`; `$HW init --skill` writes this manual
to `.agents/skills/handwave/SKILL.md`; `$HW init --agents` wires both so any shell or MCP client starts here:

    {"mcpServers": {"handwave": {"command": "python3", "args": ["addons/handwave_gd/mcp/server.py"],
                                 "env": {"HANDWAVE_OUT": ".handwave"}}}}

    handwave_scene_snapshot   = state --json            handwave_list_pins     = pins --open (tag, source)
    handwave_add_pin          = add-pin (scene and note are needed; returns the pin's id and the file's path)
    handwave_inspect_wires    = wires --json            handwave_propose_patch = propose
    handwave_apply_patch      = set / add-* / wire / delete / revert, in one write
    handwave_promote          = promote (apply: true is --apply; a dry run without it; editor: false is --no-editor)
    handwave_view_pin         = view-pin <id>
    handwave_get_checklist    = todo --json (read-only: title, counts, steps, tester notes, fail_pin ids)
    handwave_set_checklist    = todo set / clear (replace, append, or clear checklist.json shown in the overlay)
    handwave_get_events       = events --json (read-only: new player messages, pins/moments, proposal decisions, failed todos,
                                 passive capture shots + cursor)
    handwave_reply            = reply (append an agent reply to requests.json, optionally linked to a proposal/pin/checklist)
    handwave_set_agent_status = agent-status <status> (update agent_state.json presence shown in the overlay)
    handwave_list_bookmarks   = bookmarks --json (read-only: saved hero views, latest PNG paths, center light readings)
    handwave_set_bookmark     = bookmarks add / rm (upsert or remove a saved camera bookmark; defaults to live_state camera)
    handwave_view_bookmark    = bookmarks view <id> (jump StageCam in the running game to a saved camera view)
    handwave_capture_bookmarks = bookmarks capture (HUD-less captures/bm-*.png + center light readings; optional wait;
                                 a scene with no views gets starter views first; auto_frame is --auto-frame; a person
                                 at play is asked first: `deferred`)
    handwave_set_auto_capture = bookmarks auto (passive shots on arrival, frame hitch, dark spot; ring-capped captures/auto-*.png;
                                 new shots arrive in events as kind `capture`)

Every rule here holds for the tools. `handwave_promote` returns a `scope_note` for each entry.

## Reading a folder of pins (triage)

- Read only: `pins`, `show`, `summary`, `state`, `wires`, `proposals`, `tickets`, `issue`, `repro`, `validate`,
  `where`, and `promote` with no `--apply` and no `--clear`. Every other verb writes. To study a folder you must not change, copy it and pass
  `--dir <the copy>`; from outside the project, `promote` also takes `--repo <the project>`.
- Sort each pin first: it is about **the scene** (move, light, swap, delete: a patch, then a promote), about **the
  game's rules** (a change in code), or about **the tool** ("I can't delete this", "how do I ..."). A pin about
  the tool gets a reply that says how, or a bug report for handwave.gd. It gets no patch.
- `built a.gd:2797<1164<427 in fn` is a call chain, outermost first: line 2797 is in `fn`, the last number is
  where the node was added. A deep chain starts in a dispatcher; the line to edit is the first one that names
  the thing. `promote` prints each frame with its source line.
- A key is where the builder put the node, so it holds while the scene is built the same way. `~n` (a twin on
  one spot) is tree order: after a builder edit, take the key from a new pin. Batches that all stand on the
  origin share one key and differ only by `~n`.
- `hit` is where the pointer's ray met the thing. The node's own place is in its key and in `hit.node_transform`.
- A ticket made with B alone has no note. `tickets` lists the pins on the same target; the words are there.
- A scene whose world is built at run time (its `scene.file` is a shell scene) is in no .tscn. `promote` writes
  nothing for it and plans from the pins, from each entry's own `src` (the game writes the builder's chain beside
  every edit it makes) and, for a key none of them knows, from `maybe` lines: source lines that name the id.

## Promotion paths

- A node of a hand-authored .tscn: `promote` edits only that node's section (transform, visible, light_energy,
  omni_range, light_color, modulate, a new node, a new ext_resource). Read the diff, then `--apply`. A light's flicker
  is written as `metadata/handwave_flicker`, `_hz` and `_style`: the overlay drives it in a debug build; a game that
  ships the effect reads those three in its own light script.
- A node made by a builder script (its pin shows `built file.gd:line`): `promote` prints `EDIT file.gd:line` with
  the new call. You make that edit. Run `promote` before editing: line numbers are from the last build.
- One piece of a batch (`#i`): `DELETE BATCH INSTANCE #i` with the chain: take that piece out of the list the
  call batches. `solid`: a `StaticBody3D` + `CollisionShape3D` in a .tscn (sized by `solid_box`, which the game
  measures), the helper's `blocks` argument in a builder (name it in the recipes), else a NOTE.
- A project with its own placement data: follow its adapter's notes in docs/CUSTOMIZE_WITH_AI.md.
- A scene the open Godot editor holds is not written on disk: `--apply` sends the edit to the editor, one undo
  step there. `LIVE <file>: Applied live in open Godot Editor (Ctrl+Z undoable)`, then `WROTE <file> (saved by the
  editor)`, or `NOTE <file> is NOT saved` (the scene had the person's unsaved edits: they save with Ctrl+S; do not
  `clear` or commit before). `STOP ... the editor refused the edit` or `gave no answer`: nothing was written; the
  reason names a node the person renamed or deleted and did not save. `--no-editor` only when the person says so.
- Every entry has a `SCOPE` line: what making it permanent changes. Say it to the person before `--apply`:
  `Changes levels/inn.tscn wherever it is loaded`, `Changes batch piece #14 only`,
  `Runtime-built script line town.gd:3` (you edit that line; promote writes no script).

## Safety rules

- Patch first, promote second. Do not edit a .tscn or a builder for a pin until the live patch was seen, unless
  the pin asks for a rule change in code.
- Never edit a baked .tscn (its nodes carry `metadata/src`): the next build overwrites it. Edit the builder.
- Never edit by hand a .tscn the editor has open (`$HW state`: `EDITOR`): `promote --apply` goes through the editor.
- `clear` only after the reload or rebuild: a promoted `add` left in the patch shows twice.
- One pin, one `resolve` with one honest reply. Do not resolve what you did not fix.
- A change the person did not ask for goes through `propose`, not `set`.
- Do not start a second Godot while the person's game is open unless asked. Do not post issues unless asked:
  `issue` only prints Markdown.
- Never commit `.handwave/` or `override.cfg`. Never edit `addons/handwave_gd/*.gd` to fit a game: write a
  `HandwaveAdapter` subclass (`$HW --customize` lists every hook).
- To check a fix on your own: `$HW repro <ticket>` prints the launch command; add `--handwave-shot=<png>`.
"""


# --- the project's scenes

def read_text(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def scene_root(path):
    """The name of a .tscn file's root node, or ""."""
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                if line.startswith("[node "):
                    m = re.match(r'\[node name="([^"]+)"', line)
                    return m.group(1) if m and " parent=" not in line else ""
    except (OSError, UnicodeDecodeError):
        pass
    return ""


def scene_file(repo, pins, scene, given=None):
    """(the .tscn of a patch scene relative to the repo, or None; a note or "")."""
    if given:
        rel = given[len("res://"):] if given.startswith("res://") else os.path.relpath(os.path.abspath(given), repo)
        return (rel, "") if os.path.exists(os.path.join(repo, rel)) else (None, f"--scene-file {given}: no such file")
    for pin in pins:
        at = pin.get("scene") or {}
        rel = str(at.get("file") or "")[len("res://"):]
        if at.get("key") == scene and rel.endswith(".tscn") and os.path.exists(os.path.join(repo, rel)):
            return rel, ""
    want = scene.split("/")[0]
    found = []
    for folder, dirs, names in os.walk(repo):
        promote.skip_dirs(dirs)
        for n in sorted(names):
            if n.endswith(".tscn") and scene_root(os.path.join(folder, n)) == want:
                found.append(os.path.relpath(os.path.join(folder, n), repo))
    if not found:
        return None, ""
    return found[0], (f"{len(found)} scenes have the root {want!r}: took the first; --scene-file picks another" if len(found) > 1 else "")


def holds_scene(repo, rel, scene, pins):
    """True when a .tscn can hold a patch scene's nodes: its root is the scene key's first part or the world's host
    (a pin's scene.host), or it has a node of that name. A shell scene that only runs a world its script builds at
    run time has none of these: nothing of that world is in the file."""
    names = {scene.split("/")[0]} | {str((p.get("scene") or {}).get("host") or "") for p in pins if (p.get("scene") or {}).get("key") == scene}
    names.discard("")
    try:
        text = read_text(os.path.join(repo, rel))
    except OSError:
        return False
    return any(f'[node name="{name}"' in text for name in names)


def entry_count(sec):
    return len(sec.get("set") or {}) + len(sec.get("add") or []) + len(sec.get("swap") or {}) + len(sec.get("env") or {})


def cmd_promote(args):
    repo = os.path.abspath(args.repo or promote.project_root())
    doc = patch.load_patch(args.dir)
    scenes = doc["scenes"]
    if args.scene is not None and args.scene not in scenes:
        print(f"no entries for {args.scene!r} in the patch (rev {doc.get('rev', 0)}); it has: {', '.join(scenes) or 'nothing'}")
        return 1
    promote.load_config(repo)
    index = promote.build_index(repo, args.dir)
    colors = promote.theme_colors(repo)
    pins = patch.load_pins(args.dir)["pins"]
    total = 0
    scopes = args.scopes = []  # one row an entry: what its promotion changes for good (the MCP tool returns them)
    for name, sec in list(scenes.items()):
        if (args.scene is not None and name != args.scene) or entry_count(sec) == 0:
            continue
        total += entry_count(sec)
        print(f"{name}   (patch rev {doc.get('rev', 0)} by {doc.get('by', '?')}: set {len(sec.get('set') or {})}, "
              f"add {len(sec.get('add') or [])}, swap {len(sec.get('swap') or {})}, env {len(sec.get('env') or {})})")
        wired = patch.counts(sec)
        if wired["zones"] or wired["behaviors"] or wired["paths"]:
            print(f"  WIRE  zones {wired['zones']}, behaviors {wired['behaviors']}, paths {wired['paths']}")
        rel, note = scene_file(repo, pins, name, args.scene_file)
        left = None
        wrote = unsaved = False
        if rel is not None and not args.scene_file and not holds_scene(repo, rel, name, pins):
            print(f"  FILE  {rel} runs this scene, but has no node named for it ({name.split('/')[0]}): its world is built at run time, so "
                  "nothing is written there and every entry goes to the builder plan (--scene-file <tscn> names a file to write)")
            rel = None
        elif rel is None:
            print(f"  FILE  {note or 'no .tscn has this scene (it is built at run time, or pass --scene-file)'}")
        else:
            path = os.path.join(repo, rel)
            old = read_text(path)
            scene = tscn.Scene(old)
            print(f"  FILE  {rel}" + ("   (baked by a builder: its nodes go to the builder plan)" if scene.is_baked() else ""))
            if note:
                print(f"  NOTE  {note}")
            pin_paths = {((p.get("hit") or {}).get("src") or {}).get("key", ""): (p.get("hit") or {}).get("path") or ""
                         for p in pins if (p.get("scene") or {}).get("key") == name}
            try:
                left = tscn.promote_section(scene, sec, repo, pin_paths, args.parent, print)
            except ValueError as e:
                print(f"  STOP  {e}")
                return 1
            new = scene.dump()
            scopes += promote.scope_rows(repo, index, name, sec, rel, left)
            if new != old:
                print("  DIFF")
                for line in difflib.unified_diff(old.splitlines(), new.splitlines(), f"a/{rel}", f"b/{rel}", lineterm=""):
                    print(f"    {line}")
                live = not getattr(args, "no_editor", False) and editor.holds(args.dir, repo, rel)
                if args.apply and live:
                    sent = send_to_editor(args, name, rel, old, scene)
                    if sent is None:
                        return 1
                    wrote, unsaved = sent, not sent
                elif args.apply:
                    tscn.write_atomic(path, new)
                    wrote = True
                    print(f"  WROTE {rel}")
                elif live:
                    print(f"  DRY RUN: nothing written. The open Godot editor has {rel}: --apply sends this edit there, as one undo step")
                else:
                    print(f"  DRY RUN: nothing written. --apply writes {rel}")
        if left is None:  # no .tscn to write: all of it is the builder's
            left = {k: sec.get(k) or ([] if k == "add" else {}) for k in ("set", "add", "swap", "env")}
            scopes += promote.scope_rows(repo, index, name, sec)
        promote.say_scope([row for row in scopes if row["scene"] == name], print)
        rest = entry_count(left)
        if rest:
            print(f"  BUILDER PLAN  ({rest} entr{'y' if rest == 1 else 'ies'}; a builder is edited by you, nothing is written)")
            for key, fields in left["set"].items():
                promote.plan_set(repo, index, colors, name, key, fields, print)
            for entry in left["add"]:
                promote.plan_add(colors, entry, print)
            for key, asset in left["swap"].items():
                promote.plan_swap(repo, index, name, key, asset, print)
            promote.plan_env(left["env"], print)
        if wrote and not rest and args.clear:
            promote.clear(args.dir, name)
        elif wrote and args.clear:
            print(f"  NOT CLEARED: {rest} entr{'y' if rest == 1 else 'ies'} still need a builder edit")
        elif unsaved and args.clear:
            print(f"  NOT CLEARED: {rel} is not saved in the editor yet, so the game still needs the patch")
        if unsaved:
            print(f"  THEN save the scene in the editor (Ctrl+S), reload it in the game (Shift+F5), look at it, and run: handwave.py clear \"{name}\"")
        elif wrote and not (args.clear and not rest):
            print(f"  THEN reload the scene in the game (Shift+F5), look at it, and run: handwave.py clear \"{name}\"")
        elif rest:
            print(f"  THEN edit the builder, build the scene again, look at a capture, and run: handwave.py clear \"{name}\"")
    if total == 0:
        print("the patch is empty: nothing to promote")
    return 0


def send_to_editor(args, name, rel, old, scene):
    """One scene file's edit through the Godot editor that has it open. True: applied and saved there (the file
    holds it). False: applied, and left unsaved beside the person's own unsaved edits. None: refused or not
    answered, and nothing was written anywhere."""
    try:
        ops = editor.ops_between(tscn.Scene(old), scene)
    except ValueError as e:
        print(f"  STOP  {rel} is open in the Godot editor, and this edit cannot go through it: {e}")
        print("        Nothing was written. Close the scene in the editor and run promote again, or pass --no-editor to write the file on disk")
        return None
    ack = editor.request(args.dir, editor.res_path(rel), ops, args.by, f"promote {name}")
    if ack.get("status") != "applied":
        print(f"  STOP  {rel} is open in the Godot editor, and the editor {'refused the edit' if ack.get('status') == 'refused' else 'gave no answer'}: {ack.get('message', '')}")
        print("        Nothing was written, there or on disk. Fix what it names and run promote again; --no-editor writes the file on disk "
              "(the editor then asks to reload it, and unsaved edits there are at risk)")
        return None
    print(f"  LIVE  {rel}: Applied live in open Godot Editor (Ctrl+Z undoable): {len(ops)} operation{'' if len(ops) == 1 else 's'}, one undo step")
    print("  NOTE  the editor writes the scene in its own formatting when it saves: the diff above is what the file path would write")
    if ack.get("saved"):
        print(f"  WROTE {rel}   (saved by the editor: the scene had no unsaved edits before)")
        return True
    print(f"  NOTE  {rel} is NOT saved: " + ("the scene already had unsaved edits in the editor, and those are the person's to save" if ack.get("unsaved_before") is not False
                                            else f"the editor could not save it ({ack.get('message', '')})") + ". The file on disk is as it was")
    return False


def cmd_clear(args):
    return 0 if promote.clear(args.dir, args.scene) else 1


# --- tickets, issues, repro

def tickets_dir(folder):
    return os.path.join(folder, "tickets")


def find_bundle(folder, ident):
    """The folder of a ticket bundle (it holds repro.json), or None. `ident`: 3, ticket-3, ticket-003, a folder, a
    repro.json path."""
    ident = str(ident)
    if os.path.isfile(ident) and ident.endswith(".json"):
        return os.path.dirname(os.path.abspath(ident))
    if os.path.isfile(os.path.join(ident, "repro.json")):
        return os.path.abspath(ident)
    base = tickets_dir(folder)
    if os.path.isfile(os.path.join(base, ident, "repro.json")):
        return os.path.join(base, ident)
    m = re.fullmatch(r"(?:ticket-)?0*(\d+)", ident)
    if m and os.path.isdir(base):
        for name in sorted(os.listdir(base)):
            n = re.fullmatch(r"ticket-0*(\d+)", name)
            if n and n.group(1) == m.group(1) and os.path.isfile(os.path.join(base, name, "repro.json")):
                return os.path.join(base, name)
    return None


def load_repro(bundle):
    doc = patch.read(os.path.join(bundle, "repro.json"), {})
    doc.setdefault("id", os.path.basename(bundle))
    return doc


def shown_path(folder, path):
    """A path fit for an issue body: relative to the working directory, else to the handwave folder. Never absolute."""
    rel = os.path.relpath(path, os.getcwd())
    return rel if not rel.startswith("..") else os.path.relpath(path, folder)


def vec3(v):
    return "(" + ", ".join(f"{float(x):g}" for x in v) + ")" if isinstance(v, list) and v else "-"


def diag_lines(diag):
    """One line for each reading of a ticket's or a pin's diagnostics."""
    out = []
    light = diag.get("light") or {}
    if light:
        words = [f"total {light['total']}" if light.get("total") is not None else "", str(light.get("verdict", "")),
                 str(light.get("summary", ""))]
        out.append("Light: " + " · ".join(w for w in words if w))
    overlaps = diag.get("overlap") or diag.get("overlaps") or []
    for o in overlaps if isinstance(overlaps, list) else []:
        clear = f", clears by {vec3(o['mtv'])}" if o.get("mtv") else ""
        out.append(f"Overlap: {float(o.get('depth', 0.0)) * 100:.0f} cm with {o.get('with', '?')}"
                   + (f" ({o['kind']})" if o.get("kind") else "") + clear)
    matte = diag.get("matte") or diag.get("alpha") or {}
    if matte:
        words = [str(matte.get("hex", "")), f"rgba {matte['rgba8']}" if matte.get("rgba8") else "",
                 f"{matte['fringe']} fringe texels" if matte.get("fringe") else "", str(matte.get("verdict", ""))]
        out.append("Matte: " + " · ".join(w for w in words if w))
    frame = diag.get("frame") or {}
    if frame:
        out.append(f"Frame: {frame.get('index', '?')}/{frame.get('of', '?')}" + (f" · {frame['phase']}" if frame.get("phase") else ""))
    for name, value in diag.items():
        if name not in ("light", "overlap", "overlaps", "matte", "alpha", "frame") and value not in (None, {}, [], ""):
            out.append(f"{name}: {json.dumps(value)}")
    return out


def headline(note, diag):
    if note:
        return str(note).splitlines()[0]
    light = diag.get("light") or {}
    verdict = str(light.get("verdict", "")).lower()
    for o in (diag.get("overlap") or diag.get("overlaps") or [])[:1]:
        return f"overlaps {o.get('with', '?')} by {float(o.get('depth', 0.0)) * 100:.0f} cm"
    if verdict.startswith(("dead", "weak")):
        return f"light is {verdict.split(':')[0]}"
    if (diag.get("matte") or {}).get("fringe"):
        return f"{diag['matte']['fringe']} fringe texels"
    return "needs triage"


def repro_command(doc, ident):
    scene = (doc.get("scene") or {}).get("file") or ""
    return f"godot --path . {scene + ' ' if scene else ''}-- --handwave-repro={ident}"


def pin_command(pin):
    scene = (pin.get("scene") or {}).get("file") or ""
    return f"godot --path . {scene + ' ' if scene else ''}-- --handwave"


def issue_from_ticket(folder, bundle):
    doc = load_repro(bundle)
    ident = doc["id"]
    scene, target, diag = doc.get("scene") or {}, doc.get("target") or {}, doc.get("diagnostics") or {}
    src = target.get("src") or {}
    cam, player = doc.get("camera") or {}, doc.get("player") or {}
    out = [f"# [{scene.get('key', '?')}] {target.get('key') or target.get('path') or 'view'} — {headline(doc.get('note'), diag)}", ""]
    if doc.get("note"):
        out += [str(doc["note"]), ""]
    crop = os.path.join(bundle, "crop.png")
    if os.path.exists(crop):
        out += [f"![crop]({shown_path(folder, crop)})", ""]
    out += ["## Target", ""]
    out.append(f"- Scene: `{scene.get('key', '?')}`" + (f" (`{scene['file']}`)" if scene.get("file") else "")
               + (f", place `{scene['place']}`" if scene.get("place") else ""))
    if target.get("key"):
        out.append(f"- Key: `{target['key']}`")
    if target.get("path"):
        out.append(f"- Node: `{target['path']}`")
    if target.get("pos"):
        out.append(f"- World position: {vec3(target['pos'])}")
    if src.get("at"):
        out.append(f"- Built at: `{src['at']}`" + (f" in `{src['fn']}`" if src.get("fn") else "") + " (the call chain, outermost first)")
    if src.get("cat") or src.get("asset"):
        out.append(f"- Kind: {src.get('cat', '?')} `{src.get('id', '')}`" + (f", asset `{src['asset']}`" if src.get("asset") else ""))
    for pin in target_pins(folder, doc):
        out.append(f"- Pin #{pin.get('id')} on this target ({pin.get('status', 'open')}): {pin.get('note', '')}")
    out += ["", "## Diagnostics", ""]
    lines = diag_lines(diag)
    out += [f"- {line}" for line in lines] or ["- no sensor reading was active"]
    if doc.get("frozen_delta"):
        out.append(f"- Frozen {doc['frozen_delta']} frames from live (Replay)")
    out += ["", "## View", ""]
    if cam:
        out.append(f"- Camera: pos {vec3(cam.get('pos'))}, rot {vec3(cam.get('rot_deg'))} deg, fov {cam.get('fov', '?')}")
    if player.get("pos"):
        out.append(f"- Player: {vec3(player['pos'])}")
    files = [n for n in ("crop.png", "full.png", "repro.json", "ticket.md") if os.path.exists(os.path.join(bundle, n))]
    out.append(f"- Bundle: `{shown_path(folder, bundle)}/` ({', '.join(files) or 'repro.json'})")
    out += ["", "## Reproduce", "", "```sh", repro_command(doc, ident), "```", "",
            f"Created {doc.get('created', '?')} · handwave.gd ticket `{ident}`"]
    return "\n".join(out)


def issue_from_pin(folder, pin):
    scene, hit = pin.get("scene") or {}, pin.get("hit") or {}
    src, cam = hit.get("src") or {}, pin.get("camera") or {}
    diag = {"light": pin.get("light") or {}, "overlap": (pin.get("spatial") or {}).get("overlaps") or [],
            "matte": pin.get("alpha") or {}, "frame": pin.get("frame") or {}}
    if not (diag["light"].get("verdict") or diag["light"].get("total")):
        diag["light"] = {}
    tags = "".join(f"[{t}] " for t in pin.get("tags", []))
    out = [f"# [{scene.get('key', '?')}] {src.get('key') or hit.get('path') or 'floor'} — {tags}{headline(pin.get('note'), diag)}", ""]
    image = os.path.join(folder, pin.get("image") or "")
    if pin.get("image") and os.path.exists(image):
        out += [f"![pin #{pin.get('id')}]({shown_path(folder, image)})", ""]
    out += ["## Target", ""]
    out.append(f"- Scene: `{scene.get('key', '?')}`" + (f" (`{scene['file']}`)" if scene.get("file") else "")
               + (f", place `{scene['place']}`" if scene.get("place") else "") + (f", git `{scene['git']}`" if scene.get("git") else ""))
    if src.get("key"):
        out.append(f"- Key: `{src['key']}`")
    if hit.get("path"):
        out.append(f"- Node: `{hit['path']}` ({hit.get('class', '?')})")
    if hit.get("position"):
        out.append(f"- World position: {vec3(hit['position'])}")
    if src.get("at"):
        out.append(f"- Built at: `{src['at']}`" + (f" in `{src['fn']}`" if src.get("fn") else ""))
    if src.get("asset"):
        out.append(f"- Kind: {src.get('cat', '?')} `{src.get('id', '')}`, asset `{src['asset']}`")
    out += ["", "## Diagnostics", ""]
    out += [f"- {line}" for line in diag_lines(diag)] or ["- no sensor reading on this pin"]
    out += ["", "## View", ""]
    if cam:
        out.append(f"- Camera: pos {vec3(cam.get('position'))}, fov {cam.get('fov', '?')}, {cam.get('projection', 'perspective')}")
    if (pin.get("player") or {}).get("position"):
        out.append(f"- Player: {vec3(pin['player']['position'])}")
    out += ["", "## Reproduce", "", "```sh", pin_command(pin), "```", "",
            f"Open pin #{pin.get('id')} in the drawer. For an exact pose, press B on the pin in the game: it writes a ticket "
            "bundle that `--handwave-repro` restores.", "", f"Pinned {pin.get('time', '?')} · handwave.gd pin #{pin.get('id')}"]
    return "\n".join(out)


def pick_pin(folder, ident):
    m = re.fullmatch(r"(?:pin:|#)?(\d+)", str(ident))
    return patch.find_pin(folder, m.group(1)) if m else None


def cmd_issue(args):
    ident = args.id
    bundle = None if ident.startswith("pin:") else find_bundle(args.dir, ident)
    if bundle:
        print(issue_from_ticket(args.dir, bundle))
        return 0
    pin = pick_pin(args.dir, ident)
    if pin:
        print(issue_from_pin(args.dir, pin))
        return 0
    sys.exit(f"no ticket bundle and no pin for {ident!r} in {args.dir}")


def target_pins(folder, doc):
    """The pins of a ticket's scene on the ticket's target. A ticket made with B alone has no note: these have the words."""
    key = (doc.get("target") or {}).get("key")
    scene = (doc.get("scene") or {}).get("key")
    return [p for p in patch.load_pins(folder)["pins"] if key and ((p.get("hit") or {}).get("src") or {}).get("key") == key
            and (p.get("scene") or {}).get("key") == scene]


def cmd_tickets(args):
    base = tickets_dir(args.dir)
    names = sorted(n for n in os.listdir(base) if os.path.isfile(os.path.join(base, n, "repro.json"))) if os.path.isdir(base) else []
    if not names:
        print("no ticket bundles: press B in the game to export one (`issue <pin id>` prints a body from a pin)")
        return 0
    for name in names:
        doc = load_repro(os.path.join(base, name))
        scene, target = doc.get("scene") or {}, doc.get("target") or {}
        print(f"{doc['id']}  {doc.get('created', '?')}  {scene.get('key', '?')}  {target.get('key') or target.get('path') or 'view'}")
        for line in diag_lines(doc.get("diagnostics") or {}):
            print(f"     diag  {line}")
        for pin in target_pins(args.dir, doc):
            print(f"     pin   #{pin.get('id')} {pin.get('status', 'open')}: {pin.get('note', '')}")
        files = [n for n in ("ticket.md", "crop.png", "full.png") if os.path.exists(os.path.join(base, name, n))]
        print(f"     files {os.path.join(base, name)}/ (repro.json{''.join(', ' + f for f in files)})")
    return 0


def cmd_repro(args):
    ident = args.id
    bundle = None if ident.startswith("pin:") else find_bundle(args.dir, ident)
    if bundle:
        doc = load_repro(bundle)
        inside = os.path.dirname(bundle) == tickets_dir(args.dir)
        print(repro_command(doc, doc["id"] if inside else os.path.join(bundle, "repro.json")))
        return 0
    pin = pick_pin(args.dir, ident)
    if pin:
        cam = pin.get("camera") or {}
        print(pin_command(pin))
        print(f"# pin #{pin.get('id')} has no ticket bundle: this opens its scene with the overlay on. Camera was at "
              f"{vec3(cam.get('position'))}, fov {cam.get('fov', '?')}; target {((pin.get('hit') or {}).get('src') or {}).get('key', '(floor)')}.")
        print("# Press B on the pin in the game to export a bundle with an exact pose.")
        return 0
    sys.exit(f"no ticket bundle and no pin for {ident!r} in {args.dir}")


def cmd_view_pin(args):
    try:
        doc = mirror.view_pin(args.dir, args.id, args.ttl)
    except ValueError as e:
        sys.exit(f"view-pin: {e}")
    if args.json:
        print(json.dumps(doc, indent=2))
        return 0
    pin = doc["pin"]
    scene = pin.get("scene") or {}
    place = str(scene.get("key", "")) + (f"#{scene['room']}" if scene.get("room") not in (None, "") else "")
    print(f"VIEW pin #{doc['id']} {place}: {mirror.VIEW_FILE} rev {doc['rev']}, for {args.ttl:g} s")
    print("THEN a running game (a debug build with the addon) goes there within half a second, its overlay collapsed or open: "
          "the pin's place, the StageCam on the pin's camera, its target locked")
    print(f"THEN with no game running, start one within {args.ttl:g} s and it goes there too: {pin_command(pin)}")
    return 0


def cmd_where(args):
    repo = promote.project_root()
    print(f"folder   {args.dir}" + ("" if os.path.isdir(args.dir) else "   (not there yet: the game makes it on its first pin)"))
    for name in (patch.PINS_FILE, patch.FILE, patch.LEGACY_FILE):
        path = os.path.join(args.dir, name)
        if os.path.exists(path):
            doc = patch.read(path, {})
            size = len(doc.get("pins", [])) if name == patch.PINS_FILE else len(doc.get("scenes", {}))
            print(f"         {name}  rev {doc.get('rev', 0)}  {size} {'pins' if name == patch.PINS_FILE else 'scenes'}")
    print(f"project  {repo}" + ("" if os.path.exists(os.path.join(repo, 'project.godot')) else "   (no project.godot here)"))
    print(f"recipes  {promote.config_path(repo) or 'none (handwave_promote.json): the defaults'}")
    print("editor   " + editor.context_line(editor.context(args.dir)).removeprefix("EDITOR "))
    print(f"addon    {ADDON}")
    return 0


# --- schemas (a small validator: type, required, properties, additionalProperties, items, enum, minimum, maximum, anyOf, $ref)

def schema_errors(value, schema, root=None, at="$"):
    root = root if root is not None else schema
    if "$ref" in schema:
        target = root
        for part in schema["$ref"].lstrip("#/").split("/"):
            target = target[part]
        return schema_errors(value, target, root, at)
    if "anyOf" in schema:
        tries = [schema_errors(value, s, root, at) for s in schema["anyOf"]]
        return [] if any(not t for t in tries) else min(tries, key=len)
    kinds = schema.get("type")
    if kinds is not None:
        names = {"object": dict, "array": list, "string": str, "boolean": bool, "null": type(None)}
        ok = False
        for kind in kinds if isinstance(kinds, list) else [kinds]:
            if kind == "number":
                ok = ok or (isinstance(value, (int, float)) and not isinstance(value, bool))
            elif kind == "integer":
                ok = ok or (isinstance(value, int) and not isinstance(value, bool)) or (isinstance(value, float) and value.is_integer())
            else:
                ok = ok or isinstance(value, names[kind])
        if not ok:
            return [f"{at}: expected {kinds}, got {type(value).__name__}"]
    out = []
    if "enum" in schema and value not in schema["enum"]:
        out.append(f"{at}: {value!r} is not one of {schema['enum']}")
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        if "minimum" in schema and value < schema["minimum"]:
            out.append(f"{at}: {value!r} is under {schema['minimum']}")
        if "maximum" in schema and value > schema["maximum"]:
            out.append(f"{at}: {value!r} is over {schema['maximum']}")
    if isinstance(value, dict):
        for name in schema.get("required", []):
            if name not in value:
                out.append(f"{at}: missing {name!r}")
        props = schema.get("properties", {})
        extra = schema.get("additionalProperties")
        for name, item in value.items():
            if name in props:
                out += schema_errors(item, props[name], root, f"{at}.{name}")
            elif isinstance(extra, dict):
                out += schema_errors(item, extra, root, f"{at}.{name}")
            elif extra is False:
                out.append(f"{at}: unknown field {name!r}")
    if isinstance(value, list) and not schema.get("minItems", 0) <= len(value) <= schema.get("maxItems", len(value)):
        out.append(f"{at}: {len(value)} items, expected {schema.get('minItems', 0)} to {schema.get('maxItems', 'any number')}")
    if isinstance(value, list) and isinstance(schema.get("items"), dict):
        for i, item in enumerate(value):
            out += schema_errors(item, schema["items"], root, f"{at}[{i}]")
    return out


def load_schema_file(name):
    with open(os.path.join(ADDON, "schema", name), encoding="utf-8") as f:
        return json.load(f)


def load_schema(name):
    return load_schema_file(SCHEMAS[name])


def cmd_validate(args):
    checks = [(os.path.join(args.dir, patch.PINS_FILE), "annotations"), (os.path.join(args.dir, patch.ARCHIVE_FILE), "annotations"),
              (patch.patch_path(args.dir), "patch"), (mirror.state_path(args.dir), "live_state"), (mirror.proposals_path(args.dir), "proposals"),
              (checklist.checklist_path(args.dir), "checklist"),
              (bookmarks.bookmarks_path(args.dir), "bookmarks"),
              (inbox.requests_path(args.dir), "requests"), (inbox.agent_state_path(args.dir), "agent_state"),
              (editor.state_path(args.dir), "editor_state"), (editor.queue_path(args.dir), "editor_queue"), (mirror.view_pin_path(args.dir), "view_pin")]
    base = tickets_dir(args.dir)
    for name in sorted(os.listdir(base)) if os.path.isdir(base) else []:
        checks.append((os.path.join(base, name, "repro.json"), "ticket"))
    bad = seen = 0
    for path, kind in checks:
        if not os.path.exists(path):
            continue
        seen += 1
        errors = schema_errors(patch.read(path, {}), load_schema(kind))
        print(f"{'ok  ' if not errors else 'FAIL'} {path}  ({SCHEMAS[kind]})")
        for line in errors[:12]:
            print(f"     {line}")
        bad += bool(errors)
    if seen == 0:
        print(f"nothing to validate in {args.dir}")
    return 1 if bad else 0


# --- the Live Agent Mirror: the game's state, its wires, and proposals (mirror.py)

def section_errors(section):
    """What is wrong with a scene's section (set, add, swap, env) an agent hands in, against the patch's schema. An
    add needs no id yet: it gets one when it goes into the patch."""
    if not isinstance(section, dict) or not any(section.get(k) for k in ("set", "add", "swap", "env")):
        return ['the patch is empty: give {"set": {key: fields}, "add": [entries], "swap": {key: asset}, "env": {field: value}}']
    probe = dict(section)
    if isinstance(section.get("add"), list):
        probe["add"] = [dict(a, id=a.get("id") or "a0") if isinstance(a, dict) else a for a in section["add"]]
    schema = load_schema("patch")
    return schema_errors(probe, schema["$defs"]["scene"], schema, "patch")


def propose(folder, scene, note, section, by, pin=None, ident=None, force=False, variants=None):
    """A checked proposal into proposals.json; its id. ValueError says what is wrong and what to do next."""
    if variants is not None:
        if not isinstance(variants, list) or not variants:
            raise ValueError("variants must be a non-empty JSON array of {label?, note?, patch} objects")
        for idx, v in enumerate(variants):
            if not isinstance(v, dict) or not isinstance(v.get("patch"), dict):
                raise ValueError(f"variant #{idx + 1} must be an object with a `patch` dict")
            verrs = section_errors(v["patch"])
            if verrs:
                raise ValueError(f"variant #{idx + 1}'s patch does not fit the patch's shape (docs/SCHEMAS.md): " + "; ".join(verrs[:6]))
        if section is None:
            section = variants[0]["patch"]
    errors = section_errors(section)
    if errors:
        raise ValueError("the proposal's patch does not fit the patch's shape (docs/SCHEMAS.md): " + "; ".join(errors[:6]))
    if not str(scene).strip() or not str(note).strip():
        raise ValueError("a proposal needs a scene (a pin's scene.key, or `state`'s SCENE) and a note that says what it is for")
    return mirror.propose(folder, scene, note, section, by, pin, ident, force, variants=variants)


def cmd_state(args):
    got = mirror.load_state(args.dir)
    print(json.dumps(got, indent=2) if args.json else "\n".join(mirror.state_lines(got)))
    return 0 if got["state"] is not None else 1


def cmd_wires(args):
    got = mirror.wires(args.dir, args.scene)
    print(json.dumps(got, indent=2) if args.json else "\n".join(mirror.wire_lines(got)))
    return 0


def cmd_propose(args):
    section = None
    variants = None
    if args.variants:
        raw_v = args.variants
        try:
            text_v = sys.stdin.read() if raw_v == "-" else (read_text(raw_v[1:]) if raw_v.startswith("@") else raw_v)
            variants = json.loads(text_v)
        except (OSError, json.JSONDecodeError) as e:
            sys.exit(f"propose: --variants takes a JSON array of {{\"label\": \"...\", \"patch\": {{...}}}} objects, @<file>, or - ({e})")
    if args.from_dir:
        section = patch.load_patch(args.from_dir)["scenes"].get(args.scene)
        if section is None:
            sys.exit(f"--from-dir {args.from_dir}: its patch has no scene {args.scene!r}. Build the change there first: "
                     f"handwave.py --dir {args.from_dir} set \"{args.scene}\" <key> pos=...")
    elif args.patch:
        raw = args.patch
        try:
            text = sys.stdin.read() if raw == "-" else (read_text(raw[1:]) if raw.startswith("@") else raw)
            section = json.loads(text)
        except (OSError, json.JSONDecodeError) as e:
            sys.exit(f"propose: --patch takes a scene's section as JSON ('{{\"set\": {{...}}, \"add\": [...]}}'), @<file>, or - for stdin ({e})")
    elif variants is None:
        sys.exit("propose: pass --patch, --from-dir, or --variants")
    try:
        ident = propose(args.dir, args.scene, args.note, section, args.by, args.pin, args.id, args.force, variants=variants)
    except ValueError as e:
        sys.exit(f"propose: {e}")
    shown_sec = section if section is not None else (variants[0]["patch"] if variants else {})
    print(f"PROPOSE {ident} {args.scene}: {patch.count_words(shown_sec)}" + (f" ({len(variants)} variants)" if variants else ""))
    print(f"THEN the open game shows it as ghosts with Accept, Tweak and Dismiss; read the answer with: handwave.py proposals")
    return 0


def cmd_proposals(args):
    if args.action == "withdraw":
        if not args.id:
            sys.exit("proposals withdraw takes a proposal's id: proposals withdraw p3")
        try:
            mirror.withdraw(args.dir, args.id)
        except ValueError as e:
            sys.exit(f"proposals: {e}")
        print(f"WITHDRAW {args.id}")
        return 0
    doc = mirror.load_proposals(args.dir)
    if args.json:
        print(json.dumps(doc, indent=2))
    else:
        print("\n".join(mirror.proposal_lines(doc, args.pending)))
    return 0


def cmd_todo(args):
    action = getattr(args, "todo_cmd", None) or "list"
    if action == "list":
        doc = checklist.load_checklist(args.dir)
        if args.json:
            out = dict(doc, counts=checklist.counts(doc))
            if args.pending:
                out["items"] = [it for it in out["items"] if isinstance(it, dict) and it.get("status", "pending") == "pending"]
            print(json.dumps(out, indent=2))
        else:
            print("\n".join(checklist.checklist_lines(doc, args.pending)))
        return 0
    if action == "set":
        raw_items = []
        if args.items:
            try:
                text = sys.stdin.read() if args.items == "-" else (read_text(args.items[1:]) if args.items.startswith("@") else args.items)
                parsed = json.loads(text)
            except (OSError, json.JSONDecodeError) as e:
                sys.exit(f"todo set: --items takes a JSON array of strings or objects, @<file>, or - for stdin ({e})")
            if not isinstance(parsed, list):
                sys.exit("todo set: --items must be a JSON array")
            raw_items.extend(parsed)
        raw_items.extend(args.steps or [])
        if not raw_items and not args.append:
            sys.exit("todo set: pass at least one step (or --items '[...]'); use `todo clear` to empty the list")
        try:
            doc = checklist.set_checklist(args.dir, raw_items, title=args.title, by=args.by, append=args.append)
        except ValueError as e:
            sys.exit(f"todo set: {e}")
        if args.json:
            print(json.dumps(dict(doc, counts=checklist.counts(doc)), indent=2))
        else:
            c = checklist.counts(doc)
            print(f"TODO set rev {doc['rev']}: {c['total']} item{'' if c['total'] == 1 else 's'}" + (f"  ({doc['title']})" if doc.get("title") else ""))
            print("THEN the running game shows them in the overlay's Todo drawer (Compact Playtest and Tools); read progress with: handwave.py todo")
        return 0
    if action == "add":
        try:
            item, doc = checklist.add_item(args.dir, args.text, by=args.by, scene=args.scene, target=args.target,
                                           pin=args.pin, ident=args.id, note=args.note, title=args.title)
        except ValueError as e:
            sys.exit(f"todo add: {e}")
        if args.json:
            print(json.dumps({"item": item, "rev": doc["rev"], "counts": checklist.counts(doc)}, indent=2))
        else:
            print(f"TODO add {item['id']} rev {doc['rev']}: {item['text']}")
        return 0
    if action == "check":
        try:
            item, doc = checklist.check_item(args.dir, args.id, args.status, note=args.note, fail_pin=args.pin)
        except ValueError as e:
            sys.exit(f"todo check: {e}")
        if args.json:
            print(json.dumps({"item": item, "rev": doc["rev"], "counts": checklist.counts(doc)}, indent=2))
        else:
            print(f"TODO check {item['id']} -> {item['status']} (rev {doc['rev']})")
        return 0
    if action == "rm":
        try:
            doc = checklist.remove_item(args.dir, args.id)
        except ValueError as e:
            sys.exit(f"todo rm: {e}")
        print(f"TODO rm {args.id} (rev {doc['rev']})")
        return 0
    if action == "clear":
        doc = checklist.clear_checklist(args.dir, by=args.by)
        print(f"TODO clear (rev {doc['rev']})")
        return 0
    sys.exit(f"todo: unknown subcommand {action!r}")


def cmd_events(args):
    try:
        got = inbox.collect_events(args.dir, since=args.since, include_agent=args.all)
    except ValueError as e:
        sys.exit(f"events: {e}")
    if args.json:
        print(json.dumps(got, indent=2))
    else:
        print("\n".join(inbox.event_lines(got)))
    return 0


def cmd_listen(args):
    try:
        got = inbox.listen(args.dir, timeout=args.timeout, interval=args.interval, since=args.since,
                           by=args.by, summary=args.summary or "", ttl=args.ttl)
    except ValueError as e:
        sys.exit(f"listen: {e}")
    except KeyboardInterrupt:
        return 130
    if args.json:
        print(json.dumps(got, indent=2))
    else:
        print("\n".join(inbox.event_lines(got)))
    return 0


def cmd_reply(args):
    reply_to = None if args.reply_to in (None, "", "-") else args.reply_to
    try:
        msg, doc = inbox.reply_message(args.dir, args.text, reply_to=reply_to, by=args.by,
                                       proposal=args.proposal, pin=args.pin, checklist_id=args.checklist,
                                       scene=args.scene, target=args.target)
    except ValueError as e:
        sys.exit(f"reply: {e}")
    if args.json:
        print(json.dumps({"message": msg, "rev": doc["rev"], "path": inbox.requests_path(args.dir)}, indent=2))
    else:
        ref = f" -> {msg['reply_to']}" if msg.get("reply_to") else ""
        print(f"REPLY {msg['id']}{ref} rev {doc['rev']}: {msg['text']}")
    return 0


def cmd_ask(args):
    try:
        msg, doc = inbox.append_message(args.dir, "player", args.text, by=args.by or "overlay",
                                        scene=args.scene, target=args.target, pin=args.pin,
                                        proposal=args.proposal, checklist_id=args.checklist)
    except ValueError as e:
        sys.exit(f"ask: {e}")
    if args.json:
        print(json.dumps({"message": msg, "rev": doc["rev"], "path": inbox.requests_path(args.dir)}, indent=2))
    else:
        print(f"ASK {msg['id']} rev {doc['rev']}: {msg['text']}")
    return 0


def cmd_agent_status(args):
    if not args.status:
        info = inbox.load_agent_state(args.dir)
        if args.json:
            print(json.dumps(info, indent=2))
        else:
            print("\n".join(inbox.agent_state_lines(info)))
        return 0
    try:
        doc = inbox.set_agent_status(args.dir, args.status, summary=args.summary or "", by=args.by, ttl=args.ttl)
    except ValueError as e:
        sys.exit(f"agent-status: {e}")
    if args.json:
        print(json.dumps(doc, indent=2))
    else:
        print(f"AGENT {doc['status']} rev {doc['rev']} (ttl {doc['ttl']}s)" + (f": {doc['summary']}" if doc.get("summary") else ""))
    return 0


def _parse_vec3_flag(raw, flag):
    parts = [p.strip() for p in str(raw).split(",")]
    if len(parts) != 3:
        sys.exit(f"bookmarks add: {flag} expects x,y,z (got {raw!r})")
    try:
        return [float(p) for p in parts]
    except ValueError:
        sys.exit(f"bookmarks add: {flag} expects numbers x,y,z (got {raw!r})")


def cmd_bookmarks(args):
    action = getattr(args, "bm_cmd", None) or "list"
    if action == "list":
        info = bookmarks.list_bookmarks(args.dir, scene=args.scene)
        if args.json:
            print(json.dumps(info, indent=2))
        else:
            print("\n".join(bookmarks.bookmark_lines(info)))
        return 0
    if action == "add":
        cam = None
        if args.pos or args.rot or args.fov is not None:
            cam = {}
            if args.pos:
                cam["position"] = _parse_vec3_flag(args.pos, "--pos")
            if args.rot:
                cam["rot_deg"] = _parse_vec3_flag(args.rot, "--rot")
            if args.fov is not None:
                cam["fov"] = args.fov
        try:
            entry, doc, updated = bookmarks.upsert_bookmark(
                args.dir, args.name, scene=args.scene, camera=cam, ident=args.id,
                note=args.note or "", by=args.by, scene_file=args.file, place=args.place,
            )
        except ValueError as e:
            sys.exit(f"bookmarks add: {e}")
        if args.json:
            print(json.dumps({"bookmark": entry, "updated": updated, "rev": doc["rev"], "path": bookmarks.bookmarks_path(args.dir)}, indent=2))
        else:
            verb = "updated" if updated else "added"
            print(f"BOOKMARK {verb} [{entry['id']}] {entry['name']} (scene {entry['scene']['key']}, rev {doc['rev']})")
        return 0
    if action == "rm":
        try:
            gone, doc = bookmarks.remove_bookmark(args.dir, args.id)
        except ValueError as e:
            sys.exit(f"bookmarks rm: {e}")
        if args.json:
            print(json.dumps({"removed": gone, "rev": doc["rev"]}, indent=2))
        else:
            print(f"BOOKMARK removed [{gone['id']}] {gone['name']} (rev {doc['rev']})")
        return 0
    if action == "view":
        try:
            req, chosen, doc = bookmarks.request_view(args.dir, args.id, ttl=args.ttl)
        except ValueError as e:
            sys.exit(f"bookmarks view: {e}")
        if args.json:
            print(json.dumps({"request": req, "bookmark": chosen, "rev": doc["rev"]}, indent=2))
        else:
            print(f"BOOKMARK view [{chosen['id']}] {chosen['name']} (req rev {req['rev']}, expires in {args.ttl:g}s)")
            print("THEN the running game jumps StageCam to this angle within half a second.")
        return 0
    if action == "capture":
        try:
            got = bookmarks.request_capture(
                args.dir, scene=args.scene, ident=args.id, ttl=args.ttl,
                wait=args.wait, timeout=args.timeout, auto_frame=args.auto_frame,
            )
        except ValueError as e:
            sys.exit(f"bookmarks capture: {e}")
        if args.json:
            print(json.dumps(got, indent=2))
        else:
            req = got["request"]
            if got.get("completed") and (got.get("last_capture") or {}).get("status") == "expired":
                lc = got["last_capture"]
                print(f"BOOKMARK capture not run (req rev {req['rev']}): {lc.get('why', 'the request expired in the game')}")
                print("THEN ask the person to open Tools or StageCam, or to press Run now on the game's toast, and capture again.")
            elif got.get("completed"):
                lc = got.get("last_capture") or {}
                framed = lc.get("auto_framed") or []
                print(f"BOOKMARK captured {lc.get('count', 0)} view(s) (req rev {req['rev']})"
                      + (f", framed {len(framed)} starter view(s): {', '.join(framed)}" if framed else ""))
                for it in lc.get("items") or []:
                    img = it.get("image_path") or it.get("image") or "(headless)"
                    light = it.get("light") if isinstance(it.get("light"), dict) else {}
                    ls = f"  light {light.get('total', '?')} {light.get('verdict', '')}".rstrip() if light else ""
                    print(f"  [{it.get('id')}] {it.get('name', '')}  {img}{ls}")
            elif got.get("timed_out") and got.get("deferred"):
                print(f"BOOKMARK capture held by the game (req rev {req['rev']}): {got.get('why') or 'the player is at play'}")
                print("THEN it runs when the person presses Run now, or opens Tools or StageCam, before the request expires.")
            elif got.get("timed_out"):
                print(f"BOOKMARK capture requested (req rev {req['rev']}), timed out waiting for running game after {args.timeout:g}s")
            else:
                scope = f"[{req['id']}]" if req.get("id") else (f"scene {req['scene']}" if req.get("scene") else "current scene")
                print(f"BOOKMARK capture requested for {scope} (req rev {req['rev']}, expires in {args.ttl:g}s)")
                print("THEN the running game hides the HUD, captures each angle into captures/bm-*.png, and records light readings in bookmarks.json.")
        return 1 if got.get("timed_out") or (got.get("last_capture") or {}).get("status") == "expired" else 0
    if action == "auto":
        changes = {}
        for flag, value in ((args.on, True), (args.off, False)):
            for name in [n.strip() for n in (flag or "").split(",") if n.strip()]:
                if name not in bookmarks.AUTO_TRIGGERS:
                    sys.exit(f"bookmarks auto: unknown criterion {name!r}; criteria: {', '.join(bookmarks.AUTO_TRIGGERS)}")
                changes[f"on_{name}"] = value
        for key in ("hitch_ms", "hitch_cooldown_s", "dark_s", "dark_cooldown_s", "dark_move_m", "max_shots"):
            if getattr(args, key) is not None:
                changes[key] = getattr(args, key)
        try:
            got = bookmarks.set_auto_capture(args.dir, changes)
        except ValueError as e:
            sys.exit(f"bookmarks auto: {e}")
        if args.json:
            print(json.dumps(got, indent=2))
        else:
            if got["wrote"]:
                print(f"BOOKMARK auto-capture set (rev {got['rev']})")
            print("\n".join(bookmarks.auto_lines(got)))
            if got["wrote"]:
                print("THEN the running game picks the policy up within half a second; new shots show in `events` as `capture`.")
        return 0
    sys.exit(f"bookmarks: unknown subcommand {action!r}")


# --- the customization map

def scan_tags(root):
    """Every `## @handwave:<kind> <id> — <desc>` under a folder of .gd files: [{kind, id, desc, file, line, anchor}]."""
    out = []
    for folder, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and d != "cli")
        for n in sorted(names):
            if not n.endswith(".gd"):
                continue
            path = os.path.join(folder, n)
            with open(path, encoding="utf-8") as f:
                lines = f.read().split("\n")
            for i, line in enumerate(lines):
                m = TAG_RE.match(line)
                if not m:
                    continue
                kind, ident, desc = m.group(2), m.group(3), [m.group(4)] if m.group(4) else []
                if m.group(1).strip():  # a tag at the end of the line of code it describes
                    anchor = m.group(1).strip().rstrip(":")
                else:
                    j = i + 1
                    while j < len(lines) and lines[j].strip().startswith("##") and not TAG_RE.match(lines[j]):
                        desc.append(lines[j].strip().lstrip("#").strip())
                        j += 1
                    while j < len(lines) and (lines[j].strip().startswith("#") or not lines[j].strip()):
                        j += 1
                    anchor = lines[j].strip().rstrip(":") if j < len(lines) else ""
                out.append({"kind": kind, "id": ident, "desc": " ".join(d for d in desc if d),
                            "file": os.path.relpath(path, root), "line": i + 1, "anchor": anchor})
    return out


def scan_fallback(root, tags):
    """What the core offers even where no tag is written yet: the adapter's public methods as hooks, the theme's
    tokens, and each core script as a sensor / action / ui-slot owner."""
    have = {(t["kind"], t["id"]) for t in tags}
    out = []
    adapter = os.path.join(root, "handwave_adapter.gd")
    if os.path.exists(adapter):
        with open(adapter, encoding="utf-8") as f:
            lines = f.read().split("\n")
        for i, line in enumerate(lines):
            m = re.match(r"^func ([a-z]\w*)\(", line)
            if not m or ("hook", m.group(1)) in have:
                continue
            doc = []
            j = i + 1
            while j < len(lines) and lines[j].strip().startswith("##"):
                doc.append(lines[j].strip().lstrip("#").strip())
                j += 1
            out.append({"kind": "hook", "id": m.group(1), "desc": " ".join(doc), "file": "handwave_adapter.gd", "line": i + 1,
                        "anchor": line.rstrip(":"), "untagged": True})
    theme = os.path.join(root, "handwave_theme.gd")
    if os.path.exists(theme):
        with open(theme, encoding="utf-8") as f:
            for i, line in enumerate(f.read().split("\n")):
                m = re.match(r"^static var ([A-Z][A-Z0-9_]*|swatches|swatch_prefix|custom_color_tip)\s*:?=\s*(.+?)\s*(?:#\s*(.*))?$", line)
                if m and ("theme-token", m.group(1)) not in have:
                    out.append({"kind": "theme-token", "id": m.group(1), "desc": m.group(3) or "", "file": "handwave_theme.gd",
                                "line": i + 1, "anchor": f"{m.group(1)} = {m.group(2)}", "untagged": True})
    roles = {"sensor": ("pick", "src", "light", "matte", "overlap", "scrubber"), "action": ("patch", "pins", "gizmo", "ticket", "repro"),
             "ui-slot": ("ui", "overlay")}
    for kind, stems in roles.items():
        if any(t["kind"] == kind for t in tags):
            continue
        for stem in stems:
            path = os.path.join(root, f"handwave_{stem}.gd")
            if not os.path.exists(path):
                continue
            with open(path, encoding="utf-8") as f:
                doc = next((l.lstrip("#").strip() for l in f.read().split("\n")[:12] if l.startswith("## ")), "")
            out.append({"kind": kind, "id": stem, "desc": doc, "file": f"handwave_{stem}.gd", "line": 1,
                        "anchor": f"handwave_{stem}.gd (the whole script: no tag yet)", "untagged": True})
    return out


CUSTOMIZE_HEAD = """handwave.gd customization map   ({root})
{tagged} tagged extension points (## @handwave:<kind> <id> — <what it is for>){untagged}

HOW AN AGENT CUSTOMIZES handwave.gd FOR A PROJECT
  1. Never edit addons/handwave_gd/*.gd for one game. Make a subclass of HandwaveAdapter in the project:
       res://tools/handwave_<game>/<game>_handwave_adapter.gd     (install.sh --scaffold-adapter=<game> writes it)
     It is found by the setting handwave/adapter/script, then res://handwave_adapter.gd, then res://tools/handwave_*/.
  2. Override only the hooks below that the game knows better than the default. Each default works on an unknown game.
  3. Colours and fonts: return {{TOKEN: Color, ...}} from theme_overrides(). Builder recipes for promote: a
     handwave_promote.json in the project root. Recipes with code: docs/CUSTOMIZE_WITH_AI.md.
  4. Check: python3 addons/handwave_gd/cli/handwave.py --selftest   and
            godot --headless --path . -- --handwave-selfcheck
"""
KIND_TITLES = {"hook": "HOOKS  (@handwave:hook)  override in your HandwaveAdapter subclass",
               "sensor": "SENSORS  (@handwave:sensor)  what the overlay measures; extend through the adapter's hooks they call",
               "action": "ACTIONS  (@handwave:action)  what the overlay and the CLI can do to the scene and the files",
               "ui-slot": "UI SLOTS  (@handwave:ui-slot)  where the HUD draws; lay out round the game with hud_obstacles()",
               "theme-token": "THEME TOKENS  (@handwave:theme-token)  replace by name in theme_overrides()"}


def customize(root=None, as_json=False, out=print):
    root = root or ADDON
    tags = scan_tags(root)
    extra = scan_fallback(root, tags)
    rows = tags + extra
    if as_json:
        out(json.dumps({"root": root, "tagged": len(tags), "points": rows}, indent=2))
        return 0
    untagged = f"; {len(extra)} more read from the core's own signatures (marked ~)" if extra else ""
    out(CUSTOMIZE_HEAD.format(root=root, tagged=len(tags), untagged=untagged))
    kinds = TAG_KINDS + sorted({r["kind"] for r in rows} - set(TAG_KINDS))
    n = 0
    for kind in kinds:
        mine = [r for r in rows if r["kind"] == kind]
        if not mine:
            continue
        out(f"{KIND_TITLES.get(kind, kind.upper())}   [{len(mine)}]")
        for r in mine:
            n += 1
            mark = "~" if r.get("untagged") else " "
            out(f"  {n:3}{mark} {r['id']:<24} {r['file']}:{r['line']}")
            if r["anchor"]:
                out(f"       {'':<24} {r['anchor']}")
            for words in textwrap.wrap(r["desc"], 92):
                out(f"       {'':<24} {words}")
        out("")
    if not rows:
        out("no handwave_*.gd scripts here: is this the addon's folder?")
        return 1
    return 0


# --- selftest

FIXTURE_SCENE = '''[gd_scene load_steps=4 format=3 uid="uid://btestscene"]

[ext_resource type="PackedScene" uid="uid://bcrate" path="res://props/crate.glb" id="1_crate"]
[ext_resource type="Script" path="res://main.gd" id="2_main"]

[sub_resource type="Environment" id="Environment_abc12"]
ambient_light_source = 2
ambient_light_energy = 0.5

[node name="Main" type="Node3D"]
script = ExtResource("2_main")
metadata/doc = "a string over lines
[node name=\\"Ghost\\" parent=\\".\\"]
ends here"
metadata/rows = {
"grid": [[1, 2], [3, 4]],
"name": "inn"
}

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("Environment_abc12")

[node name="Sun" type="DirectionalLight3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 0.707107, 0.707107, 0, -0.707107, 0.707107, 0, 5, 0)
light_energy = 1.2

[node name="Props" type="Node3D" parent="."]
transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 2, 0, 1)

[node name="Crate" parent="Props" instance=ExtResource("1_crate")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0)

[node name="Barrel" type="MeshInstance3D" parent="Props"]

[node name="Lights" type="Node3D" parent="."]

[node name="BarLamp" type="OmniLight3D" parent="Lights"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -1.82, 1.38, -2.35)
light_color = Color(1, 0.72, 0.36, 1)
light_energy = 2.6
omni_range = 5.4

[connection signal="ready" from="." to="." method="_on_ready"]
'''

FIXTURE_SCENE_2D = '''[gd_scene format=3 uid="uid://bflatscene"]

[node name="Menu" type="Node"]

[node name="Layer" type="Node2D" parent="."]
position = Vector2(10, 20)

[node name="Coin" type="Sprite2D" parent="Layer"]
position = Vector2(100, 80)

[node name="Hud" type="Control" parent="."]
layout_mode = 3
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0

[node name="Badge" type="ColorRect" parent="Hud"]
layout_mode = 0
offset_left = 300.0
offset_top = 200.0
offset_right = 340.0
offset_bottom = 220.0
'''

FIXTURE_PIN = {
    "id": 3, "status": "open", "note": "the bar is dark", "tags": ["Light", "Bug"], "time": "2026-11-16T10:00:00",
    "scene": {"key": "Main", "host": "Main", "file": "res://levels/main.tscn", "place": "lights", "district": None, "room": None,
              "seed": None, "depth": None, "git": "main"},
    "camera": {"position": [0.0, 4.0, 6.0], "basis": [[1, 0, 0], [0, 0.8, -0.6], [0, 0.6, 0.8]], "fov": 36.0,
               "projection": "perspective", "viewport": [1280, 720], "screen": [640, 360]},
    "hit": {"class": "OmniLight3D", "path": "/root/Main/Lights/BarLamp",
            "src": {"at": "main.gd:42<12", "fn": "_build_bar", "cat": "light", "id": "BarLamp", "asset": "procedural", "place": "lights",
                    "key": "light:BarLamp@-1.82,1.38,-2.35"},
            "instance": None, "position": [-1.82, 1.38, -2.35], "normal": [0, 1, 0],
            "node_transform": {"origin": [-1.82, 1.38, -2.35], "rotation_deg": [0, 0, 0], "scale": [1, 1, 1]}, "patched": False},
    "light": {"normal_used": "surface", "total": 0.08, "verdict": "dead: no light reaches this spot", "ambient": 0.02, "lights": [], "model": ""},
    "spatial": {"layer": ["visual"], "overlaps": [{"with": "CounterEdge", "kind": "solid", "depth": 0.14, "mtv": [0.0, 0.0, -0.14], "source": "visual-obb"}]},
    "alpha": {"hex": "#3a2a1fcc", "fringe": 4, "verdict": "soft edge"},
    "frame": {"index": 103, "of": 120, "phase": "her turn", "events": [{"at": -2, "kind": "alpha", "node": "kit"}]},
    "player": {"position": [0.0, 0.0, 1.8]}, "image": "pins/pin-003.png",
}

FIXTURE_REPRO = {
    "version": 1, "id": "ticket-001", "created": "2026-11-16T10:05:00",
    "scene": {"key": "Main", "file": "res://levels/main.tscn", "host": "Main", "place": "props"},
    "camera": {"pos": [0.0, 4.0, 6.0], "rot_deg": [-35.0, 0.0, 0.0], "fov": 36.0},
    "player": {"pos": [0.0, 0.0, 1.8]},
    "target": {"key": "prop:crate@2.00,0.00,0.00", "path": "/root/Main/Props/Crate",
               "src": {"at": "main.gd:42<12", "fn": "_build_props", "cat": "prop", "id": "crate", "asset": "res://props/crate.glb"},
               "pos": [2.0, 0.0, 0.0]},
    "frozen_delta": -17,
    "diagnostics": {"light": {"total": 0.08, "verdict": "DEAD", "summary": "no light reaches this spot"},
                    "overlap": [{"with": "NorthWall", "kind": "solid", "depth": 0.14, "mtv": [0.0, 0.0, 0.17]}],
                    "matte": {"hex": "#3a2a1fcc", "rgba8": [58, 42, 31, 204], "fringe": 4}},
    "adapter_repro": {},
}

FIXTURE_TAGGED = '''extends RefCounted
## @handwave:hook scene_key — Name the scene a pin is for.
## Return {key, host, file, place}.
func scene_key(view: Dictionary) -> Dictionary:
	return {}

## @handwave:sensor light-meter - N.L and falloff of every light in range
static func measure(view: Dictionary) -> Dictionary:
	return {}

## @handwave:theme-token CYAN — focus and keys
static var CYAN := Color("3fd0e6")
## @handwave:action clear-overlap: move the locked prop out of what it overlaps
func clear_overlap() -> void:
	pass
## @handwave:ui-slot bottom-bar — the action pills
func build_bar() -> void:
	var hint := Label.new()  ## @handwave:ui-slot card-hint — the card's last line
'''


def _run(argv, env=None, cwd=None):
    """main(argv) in this process: (exit code, everything it printed)."""
    buf = io.StringIO()
    code = 0
    old_env, old_cwd = dict(os.environ), os.getcwd()
    try:
        for name in ("HANDWAVE_OUT", "STAGEHAND_OUT", "HANDWAVE_BY", "STAGEHAND_BY"):
            os.environ.pop(name, None)
        os.environ.update(env or {})
        if cwd:
            os.chdir(cwd)
        with redirect_stdout(buf), redirect_stderr(buf):
            try:
                code = main(list(argv)) or 0
            except SystemExit as e:
                code = e.code if isinstance(e.code, int) else 0 if e.code is None else 1
                if isinstance(e.code, str):
                    buf.write(e.code + "\n")
    finally:
        os.chdir(old_cwd)
        os.environ.clear()
        os.environ.update(old_env)
    return code, buf.getvalue()


def selftest():
    passed, failed = 0, []

    def check(name, ok):
        nonlocal passed
        if ok:
            passed += 1
        else:
            failed.append(name)

    def load(folder, name=patch.FILE):
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            return json.load(f)

    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.path.realpath(tmp)
        me = os.path.abspath(__file__)

        # --- where the folder is
        proj = os.path.join(tmp, "proj")
        os.makedirs(proj)
        d = os.path.join(tmp, "out")
        code, _ = _run(["--dir", d, "set", "Main", "light:A@0.00,1.00,0.00", "energy=2"])
        check("--dir: the patch is written there", code == 0 and load(d)["scenes"]["Main"]["set"]["light:A@0.00,1.00,0.00"] == {"energy": 2.0})
        e1 = os.path.join(tmp, "env1")
        _run(["set", "Main", "k@0,0,0", "energy=1"], env={"HANDWAVE_OUT": e1, "STAGEHAND_OUT": os.path.join(tmp, "never")})
        check("$HANDWAVE_OUT wins over $STAGEHAND_OUT", os.path.exists(os.path.join(e1, patch.FILE)) and not os.path.exists(os.path.join(tmp, "never")))
        e2 = os.path.join(tmp, "env2")
        _run(["set", "Main", "k@0,0,0", "energy=1"], env={"STAGEHAND_OUT": e2})
        check("$STAGEHAND_OUT is the legacy fallback", os.path.exists(os.path.join(e2, patch.FILE)))
        _run(["set", "Main", "k@0,0,0", "energy=1"], cwd=proj)
        check("default: ./.handwave", os.path.exists(os.path.join(proj, ".handwave", patch.FILE)))
        nested = os.path.join(proj, "assets", "art")
        os.makedirs(nested)
        with open(os.path.join(proj, "project.godot"), "w", encoding="utf-8") as f:
            f.write("config_version=5\n")
        code, out = _run(["where"], cwd=nested)
        check("default from a project subfolder: use the project root",
              code == 0 and f"folder   {os.path.join(proj, '.handwave')}" in out)
        code, out = _run(["--dir", d, "where"], cwd=proj)
        check("where: the folder and its files", code == 0 and f"folder   {d}" in out and "handwave_patch.json  rev 1" in out)

        # --- legacy file
        lg = os.path.join(tmp, "legacy")
        os.makedirs(lg)
        with open(os.path.join(lg, patch.LEGACY_FILE), "w", encoding="utf-8") as f:
            json.dump({"version": 1, "rev": 7, "by": "old", "scenes": {"Main": {"set": {"old@1,1,1": {"energy": 9.0}}}}}, f)
        code, out = _run(["--dir", lg, "show"])
        check("show falls back to the legacy patch file", code == 0 and json.loads(out)["rev"] == 7)
        _run(["--dir", lg, "set", "Main", "new@0,0,0", "energy=1"])
        doc = load(lg)
        check("a write goes to handwave_patch.json and keeps the legacy entries",
              doc["rev"] == 8 and set(doc["scenes"]["Main"]["set"]) == {"old@1,1,1", "new@0,0,0"})
        check("the legacy file is left as it was", load(lg, patch.LEGACY_FILE)["rev"] == 7)
        _run(["--dir", lg, "set", "Main", "new@0,0,0", "energy=2"])
        check("handwave_patch.json is preferred once it exists", load(lg)["rev"] == 9 and json.loads(_run(["--dir", lg, "show"])[1])["rev"] == 9)

        # --- the verbs
        d = os.path.join(tmp, "verbs")
        key = "light:BarLamp@-1.82,1.38,-2.35"
        code, out = _run(["--dir", d, "--by", "tester", "set", "Main", key, "energy=3.1", "range=6", "color=#ff7521", "shadow=true",
                          "pos=1,2,3", "rot=90", "scale=2", "note=brighter"])
        doc = load(d)
        check("set: typed fields", doc["scenes"]["Main"]["set"][key] == {
            "energy": 3.1, "range": 6.0, "color": "#ff7521", "shadow": True, "pos": [1.0, 2.0, 3.0], "rot_deg": [0.0, 90.0, 0.0],
            "scale": [2.0, 2.0, 2.0], "note": "brighter"})
        check("set: rev 1, by, and the line it prints", doc["rev"] == 1 and doc["by"] == "tester" and "handwave_patch.json rev 1 by tester" in out)
        _run(["--dir", d, "set", "Main", key, "energy=3.4"])
        doc = load(d)
        check("set again: fields merge, rev goes up, by is the default", doc["scenes"]["Main"]["set"][key]["energy"] == 3.4
              and doc["scenes"]["Main"]["set"][key]["range"] == 6.0 and doc["rev"] == 2 and doc["by"] == "agent")
        flat_key, d2 = "ui:Badge@300.00,200.00,0.00", os.path.join(tmp, "verbs_2d")
        _run(["--dir", d2, "set", "Main", flat_key, "pos=320,210", "rot_deg=15", "scale=1.5,1.5"])
        check("set: a 2D or UI node's pos [x, y], rot_deg number and scale [sx, sy], and the schema takes them",
              load(d2)["scenes"]["Main"]["set"][flat_key] == {"pos": [320.0, 210.0], "rot_deg": 15.0, "scale": [1.5, 1.5]}
              and schema_errors(load(d2), load_schema("patch")) == [])
        code, out = _run(["--dir", d, "set", "Main", key, "energy=bright"])
        check("set: a bad number is refused and nothing is written", code != 0 and "takes a number" in out and load(d)["rev"] == 2)
        code, out = _run(["--dir", d, "add-light", "Main", "0", "2", "0", "energy=2.5", "type=spot"])
        a1 = load(d)["scenes"]["Main"]["add"][0]
        check("add-light: defaults and fields", "add a1" in out and a1["cat"] == "light" and a1["pos"] == [0.0, 2.0, 0.0]
              and a1["energy"] == 2.5 and a1["type"] == "spot" and a1["range"] == 5.0)
        _run(["--dir", d, "add-prop", "Main", "res://props/barrel.glb", "2", "0", "3", "rot=45", "scale=0.5"])
        a2 = load(d)["scenes"]["Main"]["add"][1]
        check("add-prop: asset, turn, scale, grounded", a2 == {"id": "a2", "cat": "prop", "asset": "res://props/barrel.glb", "pos": [2.0, 0.0, 3.0],
                                                              "rot_deg": [0.0, 45.0, 0.0], "scale": [0.5, 0.5, 0.5], "ground": True, "solid": True})
        _run(["--dir", d, "add-actor", "Main", "guard", "1", "0", "1", "facing=SE"])
        a3 = load(d)["scenes"]["Main"]["add"][2]
        check("add-actor: an actor entry by id and facing", a3["id"] == "a3" and a3["cat"] == "actor" and a3["actor_id"] == "guard"
              and a3["facing"] == "SE" and a3["pos"] == [1.0, 0.0, 1.0])
        _run(["--dir", d, "swap", "Main", "prop:crate@2.00,0.00,0.00", "res://props/chest.tscn"])
        _run(["--dir", d, "hide", "Main", "mesh:Barrel@2.00,0.00,1.00"])
        _run(["--dir", d, "env", "Main", "ambient_energy=0.3", "sun_energy=0.7"])
        sec = load(d)["scenes"]["Main"]
        check("swap, hide and env", sec["swap"] == {"prop:crate@2.00,0.00,0.00": "res://props/chest.tscn"}
              and sec["set"]["mesh:Barrel@2.00,0.00,1.00"] == {"hidden": True} and sec["env"] == {"ambient_energy": 0.3, "sun_energy": 0.7})
        dd = os.path.join(tmp, "delete")
        _run(["--dir", dd, "add-light", "Main", "0", "2", "0"])
        _run(["--dir", dd, "add-prop", "Main", "res://props/barrel.glb", "2", "0", "3"])
        _run(["--dir", dd, "swap", "Main", "prop:crate@2.00,0.00,0.00", "res://props/chest.tscn"])
        code, out = _run(["--dir", dd, "delete", "Main", "add:a1"])
        code2, out2 = _run(["--dir", dd, "delete", "Main", "prop:crate@2.00,0.00,0.00"])
        sec = load(dd)["scenes"]["Main"]
        check("delete: an add leaves the patch by its id; a keyed node gets delete=true and loses its swap", code == 0 and "DELETE add a1" in out
              and [a["id"] for a in sec["add"]] == ["a2"] and code2 == 0 and "DELETE set prop:crate@2.00,0.00,0.00" in out2
              and sec["set"] == {"prop:crate@2.00,0.00,0.00": {"delete": True}} and sec["swap"] == {} and schema_errors(load(dd), load_schema("patch")) == [])
        rev = load(dd)["rev"]
        code, out = _run(["--dir", dd, "delete", "Main", "add:a9"])
        code2, out2 = _run(["--dir", dd, "delete", "Main", "batch:Mugs@1.00,0.00,1.00#2"])
        check("delete: an add id the scene does not have is refused and nothing is written", code != 0 and "no add" in out and load(dd)["rev"] == rev + 1)  # the piece below is the one write
        check("delete: one piece of a batch (a key with #i) gets delete=true, and the line says it is a piece", code2 == 0 and "one piece of a batch" in out2
              and load(dd)["scenes"]["Main"]["set"]["batch:Mugs@1.00,0.00,1.00#2"] == {"delete": True} and patch.counts(load(dd)["scenes"]["Main"])["deleted"] == 2)
        _run(["--dir", dd, "revert", "Main", "prop:crate@2.00,0.00,0.00"])
        _run(["--dir", dd, "revert", "Main", "batch:Mugs@1.00,0.00,1.00#2"])
        check("delete: revert puts a deleted node, and a deleted piece, back", load(dd)["scenes"]["Main"]["set"] == {})

        # --- solid: the flags, an add by its id, the summary, the schema
        ds = os.path.join(tmp, "solid")
        _run(["--dir", ds, "add-prop", "Main", "res://props/barrel.glb", "2", "0", "3"])
        _run(["--dir", ds, "add-prop", "Main", "res://props/mug.glb", "2", "1", "3", "--no-solid"])
        adds = load(ds)["scenes"]["Main"]["add"]
        check("add-prop: a new prop is solid; --no-solid makes one that is walked through", adds[0]["solid"] is True and adds[1]["solid"] is False)
        code, out = _run(["--dir", ds, "set", "Main", "prop:crate@2.00,0.00,0.00", "--solid", "solid_box=0,0.5,0,1,1,1"])
        code2, out2 = _run(["--dir", ds, "set", "Main", "add:a2", "--solid"])
        code3, out3 = _run(["--dir", ds, "set", "Main", "a1", "solid=false", "scale=0.7"])
        sec = load(ds)["scenes"]["Main"]
        check("set: --solid and --no-solid are solid=true and solid=false; solid_box takes the box's middle and size",
              code == 0 and sec["set"]["prop:crate@2.00,0.00,0.00"] == {"solid": True, "solid_box": [0.0, 0.5, 0.0, 1.0, 1.0, 1.0]})
        check("set: an add is named by its id (a1, add:a1) and its own entry is written, not a `set`", code2 == 0 and "SET add a2" in out2 and code3 == 0
              and sec["add"][1]["solid"] is True and sec["add"][0]["solid"] is False and sec["add"][0]["scale"] == [0.7, 0.7, 0.7] and list(sec["set"]) == ["prop:crate@2.00,0.00,0.00"])
        code, out = _run(["--dir", ds, "set", "Main", "add:a9", "--solid"])
        code2, out2 = _run(["--dir", ds, "set", "Main", "prop:crate@2.00,0.00,0.00"])
        code3, out3 = _run(["--dir", ds, "set", "Main", "prop:crate@2.00,0.00,0.00", "solid_box=1,2,3"])
        check("set: an add id the scene does not have, no field at all, and a solid_box of three numbers are refused", code != 0 and "no add" in out
              and code2 != 0 and "--solid" in out2 and code3 != 0 and "6 numbers" in out3)
        code, out = _run(["--dir", ds, "summary", "Main"])
        sec["set"]["prop:crate@2.00,0.00,0.00"]["src"] = {"at": "build.gd:12<4", "fn": "_build"}
        check("summary: solid entries are counted; the schema takes solid, solid_box and an entry's src", code == 0 and "solid 2" in out
              and schema_errors({"version": 1, "rev": 1, "scenes": {"Main": sec}}, load_schema("patch")) == []
              and schema_errors({"version": 1, "rev": 1, "scenes": {"Main": {"set": {"k@0,0,0": {"solid_box": [1, 2, 3]}}, "add": [], "swap": {}, "env": {}}}}, load_schema("patch")) != [])
        _run(["--dir", d, "dup", "Main", "a2"])
        _run(["--dir", d, "dup", "Main", key, "pos=0,1,0"])
        adds = load(d)["scenes"]["Main"]["add"]
        check("dup of an add: a copy with a new id, half a metre along x", adds[3]["id"] == "a4" and adds[3]["asset"] == a2["asset"]
              and adds[3]["pos"] == [2.5, 0.0, 3.0] and adds[1]["pos"] == [2.0, 0.0, 3.0])
        check("dup of a keyed light: a light with the patched values, at the given place", adds[4]["cat"] == "light"
              and adds[4]["energy"] == 3.4 and adds[4]["color"] == "#ff7521" and adds[4]["pos"] == [0.0, 1.0, 0.0])
        code, out = _run(["--dir", d, "dup", "Main", "prop:unknown@9.00,0.00,9.00"])
        check("dup of a prop with no known asset is refused", code != 0 and "no asset known" in out)
        rev = load(d)["rev"]
        _run(["--dir", d, "revert", "Main", "a4"])
        _run(["--dir", d, "rm", "Main", "add:a5"])
        _run(["--dir", d, "revert", "Main", "env"])
        _run(["--dir", d, "revert", "Main", "mesh:Barrel@2.00,0.00,1.00"])
        sec = load(d)["scenes"]["Main"]
        check("revert (and rm): an add by id, add:<id>, env, a key", [a["id"] for a in sec["add"]] == ["a1", "a2", "a3"]
              and sec["env"] == {} and "mesh:Barrel@2.00,0.00,1.00" not in sec["set"] and load(d)["rev"] == rev + 4)
        code, out = _run(["--dir", d, "revert", "Main", "nothing@0,0,0"])
        check("revert of nothing: an error, no write", code != 0 and "nothing for" in out and load(d)["rev"] == rev + 4)
        code, out = _run(["--dir", d, "show"])
        check("show prints the patch", code == 0 and json.loads(out) == load(d))
        _run(["--dir", d, "set", "Other", "k@0,0,0", "energy=1"])
        _run(["--dir", d, "revert-scene", "Main"])
        check("revert-scene drops one scene and keeps the rest", list(load(d)["scenes"]) == ["Other"])
        code, out = _run(["--dir", d, "revert-scene", "Main"])
        check("revert-scene of a scene the patch lacks is an error", code != 0 and "no entries for 'Main'" in out)

        # --- the lock and the rev
        names = os.listdir(d)
        check("no .tmp and no .lock are left behind", not any(n.endswith((".tmp", ".lock")) for n in names))
        d = os.path.join(tmp, "lock")
        os.makedirs(d)
        lock = os.path.join(d, patch.FILE + ".lock")
        with open(lock, "w") as f:
            f.write("godot 1")
        os.utime(lock, (time.time() - 60, time.time() - 60))
        began = time.time()
        code, _ = _run(["--dir", d, "set", "Main", "k@0,0,0", "energy=1"])
        check("a stale lock is taken over at once", code == 0 and time.time() - began < 1.0 and not os.path.exists(lock) and load(d)["rev"] == 1)
        with open(lock, "w") as f:
            f.write("godot 1")
        threading.Timer(0.3, lambda: os.remove(lock)).start()
        began = time.time()
        code, _ = _run(["--dir", d, "set", "Main", "k@0,0,0", "energy=2"])
        waited = time.time() - began
        check("a fresh lock of another writer is waited out", code == 0 and 0.25 <= waited < 1.9 and load(d)["rev"] == 2)
        with open(os.path.join(d, patch.FILE), "w") as f:
            f.write('{"version": 1, "rev": 2, "sce')
        threading.Timer(0.2, lambda: patch.write(os.path.join(d, patch.FILE), {"version": 1, "rev": 5, "by": "game", "scenes": {}})).start()
        code, out = _run(["--dir", d, "show"])
        check("half a file is read again, not as an error", code == 0 and json.loads(out)["rev"] == 5)
        procs = [subprocess.Popen([sys.executable, me, "--dir", d, "set", "Main", f"k{i}@0,0,0", f"energy={i}"],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) for i in range(8)]
        codes = [p.wait() for p in procs]
        doc = load(d)
        check("eight writers at once: no edit is lost and rev counts each",
              codes == [0] * 8 and all(f"k{i}@0,0,0" in doc["scenes"]["Main"]["set"] for i in range(8)) and doc["rev"] == 13)
        got = subprocess.run([sys.executable, me, "pins"], cwd=tmp, capture_output=True, text=True, env={**os.environ, "HANDWAVE_OUT": d})
        check("run directly from another folder: the modules import", got.returncode == 0 and "no pins" in got.stdout)

        # --- pins
        d = os.path.join(tmp, "pins")
        done = dict(FIXTURE_PIN, id=4, status="done", note="old", reply="fixed", hit={"position": [0, 0, 0], "src": None, "path": None})
        patch.write(os.path.join(d, patch.PINS_FILE), {"version": 1, "rev": 4, "written": "x", "pins": [FIXTURE_PIN, done]})
        code, out = _run(["--dir", d, "pins"])
        check("pins: status, scene, tags and note", "#3 open Main (lights)  [Light] [Bug] the bar is dark" in out and "#4 done" in out)
        check("pins: key and builder line", "key   light:BarLamp@-1.82,1.38,-2.35" in out and "built main.gd:42<12 in _build_bar" in out)
        check("pins: active diagnostics", "diag  light 0.08 dead: no light reaches this spot" in out
              and "diag  overlap 14 cm with CounterEdge" in out and "diag  matte #3a2a1fcc fringe 4: soft edge" in out
              and "diag  frame 103/120 (her turn) marks: alpha" in out)
        check("pins: a floor pin and a reply", "key   (floor)" in out and "↳ fixed" in out)
        code, out = _run(["--dir", d, "pins", "--open"])
        check("pins --open leaves the done ones out", "#3 open" in out and "#4" not in out)
        code, out = _run(["--dir", d, "--by", "tester", "resolve", "3", "lamp", "raised", "to", "3.1"])
        doc = load(d, patch.PINS_FILE)
        check("resolve: status done, the reply, rev + 1", code == 0 and "pin #3 done" in out and doc["pins"][0]["status"] == "done"
              and doc["pins"][0]["reply"] == "lamp raised to 3.1" and doc["rev"] == 5 and doc["pins"][0]["resolved_by"] == "tester")
        check("resolve keeps every other field of the pin", {k: v for k, v in doc["pins"][0].items() if k not in ("status", "reply", "resolved", "resolved_by")}
              == {k: v for k, v in FIXTURE_PIN.items() if k != "status"})
        code, out = _run(["--dir", d, "done", "4", "again"])
        check("done is resolve's alias", code == 0 and load(d, patch.PINS_FILE)["pins"][1]["reply"] == "again")
        code, out = _run(["--dir", d, "resolve", "99"])
        check("resolve of a pin that is not there: an error, no write", code != 0 and "no pin #99" in out and load(d, patch.PINS_FILE)["rev"] == 6)
        check("pins --open with none open", "no open pins" in _run(["--dir", d, "pins", "--open"])[1])

        # --- tscn.py: a hand-authored scene
        repo = os.path.join(tmp, "game")
        os.makedirs(os.path.join(repo, "levels"))
        os.makedirs(os.path.join(repo, "props"))
        open(os.path.join(repo, "project.godot"), "w").close()
        main_tscn = os.path.join(repo, "levels", "main.tscn")
        with open(main_tscn, "w", encoding="utf-8") as f:
            f.write(FIXTURE_SCENE)
        with open(os.path.join(repo, "props", "barrel.glb.import"), "w", encoding="utf-8") as f:
            f.write('[remap]\n\nimporter="scene"\ntype="PackedScene"\nuid="uid://bbarrel"\n')
        with open(os.path.join(repo, "props", "chest.tscn"), "w", encoding="utf-8") as f:
            f.write('[gd_scene format=3 uid="uid://bchest"]\n\n[node name="Chest" type="Node3D"]\n')
        scene = tscn.Scene(FIXTURE_SCENE)
        check("tscn: an untouched scene dumps byte for byte", scene.dump() == FIXTURE_SCENE)
        check("tscn: a header-like line inside a string or a dictionary starts no section",
              list(scene.nodes()) == [".", "WorldEnvironment", "Sun", "Props", "Props/Crate", "Props/Barrel", "Lights", "Lights/BarLamp"]
              and "[[1, 2], [3, 4]]" in scene.node(".").get("metadata/rows"))
        world = scene.world("Props/Crate")
        check("tscn: a child's world place goes through its parent's transform", all(abs(a - b) < 1e-6 for a, b in zip(world[1], [2.0, 0.0, 0.0])))
        check("tscn: a key finds its node by place, and by id where two stand on one spot",
              tscn.find_by_key(scene, "prop:crate@2.00,0.00,0.00") is scene.node("Props/Crate")
              and tscn.find_by_key(scene, "mesh:Barrel@2.00,0.00,1.00") is scene.node("Props/Barrel")
              and tscn.find_by_key(scene, "prop:crate@9.00,0.00,0.00") is None
              and tscn.find_by_key(scene, "prop:crate@9.00,0.00,0.00", "/root/Main/Props/Crate/Mesh") is scene.node("Props/Crate"))

        def changed(old, new):
            """(lines removed, lines added) between two texts."""
            ops = [l for l in difflib.ndiff(old.split("\n"), new.split("\n")) if l[:2] in ("- ", "+ ")]
            return [l[2:] for l in ops if l[0] == "-"], [l[2:] for l in ops if l[0] == "+"]

        scene = tscn.Scene(FIXTURE_SCENE)
        scene.set_world(scene.node("Props/Crate"), pos=[3.0, 0.0, 0.5])
        gone, new = changed(FIXTURE_SCENE, scene.dump())
        check("tscn move: only the node's transform line changes, in its parent's space",
              gone == ["transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0)"]
              and new == ["transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.5, 0, 1)"])
        scene = tscn.Scene(FIXTURE_SCENE)
        scene.set_world(scene.node("Props/Crate"), rot_deg=[0.0, 180.0, 0.0], scale=[2.0, 2.0, 2.0])
        gone, new = changed(FIXTURE_SCENE, scene.dump())
        check("tscn rotate and scale: a world turn becomes the local basis, the origin stays",
              len(gone) == 1 and new == ["transform = Transform3D(0, 0, 2, 0, 2, 0, -2, 0, 0, 1, 0, 0)"])
        scene = tscn.Scene(FIXTURE_SCENE)
        scene.set_world(scene.node("Props/Barrel"), pos=[2.0, 0.5, 1.0])
        gone, new = changed(FIXTURE_SCENE, scene.dump())
        check("tscn: a node with no transform line gets one, after its header", gone == []
              and new == ["transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.5, 0)"]
              and '[node name="Barrel" type="MeshInstance3D" parent="Props"]\ntransform = ' in scene.dump())

        flat = tscn.Scene(FIXTURE_SCENE_2D)
        coin, badge = flat.node("Layer/Coin"), flat.node("Hud/Badge")
        check("tscn 2d: a canvas key finds a Node2D and a Control by their 2D place", tscn.find_by_key(flat, "sprite2d:Coin@110.00,100.00,0.00") is coin
              and tscn.find_by_key(flat, "ui:Badge@300.00,200.00,0.00") is badge and tscn.find_by_key(flat, "ui:Badge@1.00,2.00,0.00") is None)
        said = []
        left = tscn.apply_set(flat, coin, {"pos": [150.0, 90.0], "rot_deg": 90.0, "scale": [2.0, 2.0]}, said.append)
        left += tscn.apply_set(flat, badge, {"pos": [320.0, 210.0], "scale": 1.5, "hidden": True}, said.append)
        gone, new = changed(FIXTURE_SCENE_2D, flat.dump())
        check("tscn 2d: a Node2D's position moves in its parent's space; rotation and scale are written", left == []
              and "position = Vector2(140, 70)" in new and "rotation = 1.570796" in new and "scale = Vector2(2, 2)" in new, )
        check("tscn ui: a Control's four offsets move by what the patch moved it, and nothing else changes",
              gone == ["position = Vector2(100, 80)", "offset_left = 300.0", "offset_top = 200.0", "offset_right = 340.0", "offset_bottom = 220.0"]
              and all(line in new for line in ("offset_left = 320.0", "offset_top = 210.0", "offset_right = 360.0", "offset_bottom = 230.0",
                                                "scale = Vector2(1.5, 1.5)", "visible = false")) and len(new) == 9)

        gone_scene = FIXTURE_SCENE.replace('[node name="Barrel" type="MeshInstance3D" parent="Props"]\n', '[node name="Barrel" type="MeshInstance3D" parent="Props"]\n\n'
                                           '[node name="Lid" type="MeshInstance3D" parent="Props/Barrel"]\n').replace(
            '[connection signal="ready" from="." to="." method="_on_ready"]\n', '[connection signal="ready" from="." to="." method="_on_ready"]\n'
            '[connection signal="ready" from="Props/Barrel/Lid" to="." method="_on_lid"]\n')
        scene = tscn.Scene(gone_scene)
        removed, links = scene.remove_node(scene.node("Props/Barrel"))
        gone, new = changed(gone_scene, scene.dump())
        check("tscn delete: a node goes with every node under it and the connections that name them; no other line changes",
              removed == ["Props/Barrel", "Props/Barrel/Lid"] and links == 1 and new == []
              and [l for l in gone if l] == ['[node name="Barrel" type="MeshInstance3D" parent="Props"]', '[node name="Lid" type="MeshInstance3D" parent="Props/Barrel"]',
                                             '[connection signal="ready" from="Props/Barrel/Lid" to="." method="_on_lid"]']
              and tscn.Scene(scene.dump()).dump() == scene.dump() and '[connection signal="ready" from="." to="." method="_on_ready"]' in scene.dump()
              and list(scene.nodes()) == [".", "WorldEnvironment", "Sun", "Props", "Props/Crate", "Lights", "Lights/BarLamp"])
        try:
            scene.remove_node(scene.node("."))
            root_kept = False
        except ValueError:
            root_kept = True
        check("tscn delete: the scene's root is refused", root_kept)

        # --- solid, and one piece of a batch, in a .tscn
        scene = tscn.Scene(FIXTURE_SCENE)
        said = []
        solid_sec = {"set": {"prop:crate@2.00,0.00,0.00": {"solid": True, "solid_box": [0.0, 0.5, 0.0, 1.0, 1.0, 1.0], "src": {"at": "x.gd:1", "fn": "f"}},
                             "mesh:Barrel@2.00,0.00,1.00": {"solid": True},
                             "batch:Mugs@2.00,0.00,1.00#1": {"delete": True}},
                     "add": [{"id": "a1", "cat": "prop", "asset": "res://props/crate.glb", "pos": [0.0, 0.0, 0.0], "solid": True, "solid_box": [0.0, 0.25, 0.0, 0.5, 0.5, 0.5]}],
                     "swap": {}, "env": {}}
        left = tscn.promote_section(scene, solid_sec, repo, {"batch:Mugs@2.00,0.00,1.00#1": "/root/Main/Props/Barrel"}, None, said.append)
        text = scene.dump()
        check("tscn solid: solid=true with a solid_box is a StaticBody3D named Collider with a CollisionShape3D and a BoxShape3D of that size, lifted to the box's middle; an add gets one too",
              '[node name="Collider" type="StaticBody3D" parent="Props/Crate"]' in text and '[node name="Shape" type="CollisionShape3D" parent="Props/Crate/Collider"]' in text
              and "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.5, 0)" in text and 'shape = SubResource("BoxShape3D_hw1")' in text and "size = Vector3(1, 1, 1)" in text
              and "size = Vector3(0.5, 0.5, 0.5)" in text and text.count('type="StaticBody3D"') == 2 and "metadata/src" not in text and tscn.Scene(text).dump() == text)
        check("tscn solid: with no solid_box nothing is written for it: a SKIP line says how to get one, and the field stays for the builder plan",
              any("SKIP  Props/Barrel: solid has no solid_box" in line for line in said) and left["set"].get("mesh:Barrel@2.00,0.00,1.00") == {"solid": True})
        check("tscn batch: one piece of a batch is never written into a .tscn (its node is not moved or removed): it goes to the builder plan",
              left["set"].get("batch:Mugs@2.00,0.00,1.00#1") == {"delete": True} and tscn.Scene(text).node("Props/Barrel") is not None)
        said = []
        tscn.promote_section(scene, {"set": {"prop:crate@2.00,0.00,0.00": {"solid": False}, "mesh:Barrel@2.00,0.00,1.00": {"solid": False}}, "add": [], "swap": {}, "env": {}},
                             repo, {}, None, said.append)
        check("tscn solid: solid=false disables the CollisionShape3D nodes under the node; a node with none in this file is a SKIP",
              "disabled = true" in scene.dump() and any("SET   Props/Crate/Collider/Shape: disabled = true" in line for line in said)
              and any("SKIP  Props/Barrel: solid=false" in line for line in said))
        tscn.promote_section(scene, {"set": {"prop:crate@2.00,0.00,0.00": {"solid": True}}, "add": [], "swap": {}, "env": {}}, repo, {}, None, said.append)
        check("tscn solid: solid=true on a node that has a collider in the file turns its shape on again and writes no second body",
              "disabled = true" not in scene.dump() and scene.dump().count('parent="Props/Crate"]') == 1)

        # --- a world built at run time inside a shell scene: nothing of it is in the file
        shell_text = ('[gd_scene load_steps=2 format=3]\n\n[ext_resource type="PackedScene" path="res://props/crate.glb" id="1_crate"]\n\n[node name="Shell" type="Control"]\n\n'
                      '[node name="Background" type="ColorRect" parent="."]\nlayout_mode = 1\n\n[node name="Town" type="Node3D" parent="."]\n\n'
                      '[node name="Crate" parent="Town" instance=ExtResource("1_crate")]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 4, 0, 4)\n')
        shell = tscn.Scene(shell_text)
        check("tscn key: a 3D key at the origin is not the window's background; a canvas key, or an entry with 2D values, is",
              tscn.find_by_key(shell, "batch:boxes@0.00,0.00,0.00") is not shell.node("Background") and tscn.find_by_key(shell, "batch:boxes@7.00,0.00,0.00") is None
              and tscn.find_by_key(shell, "ui:Background@0.00,0.00,0.00") is shell.node("Background")
              and tscn.find_by_key(shell, "hud:Background@0.00,0.00,0.00", "", True) is shell.node("Background"))
        check("tscn key: a pin's path names a node of the file, or the instance it is inside; a node added at run time under a node of the file is in no file",
              tscn.find_by_key(shell, "x:y@9.00,9.00,9.00", "/root/Shell/Town") is shell.node("Town")
              and tscn.find_by_key(shell, "x:y@9.00,9.00,9.00", "/root/Shell/Town/Crate/Mesh") is shell.node("Town/Crate")
              and tscn.find_by_key(shell, "x:y@9.00,9.00,9.00", "/root/Shell/Town/@Node3D@5/@MeshInstance3D@6") is None)
        shell_file = os.path.join(repo, "levels", "shell.tscn")
        with open(shell_file, "w", encoding="utf-8", newline="") as f:
            f.write(shell_text)
        dw = os.path.join(tmp, "runtime_world")
        patch.write(os.path.join(dw, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [{
            "id": 1, "status": "open", "scene": {"key": "World/plaza", "host": "World", "file": "res://levels/shell.tscn"},
            "hit": {"path": "/root/Shell/Town/@Node3D@5/@MultiMeshInstance3D@6", "src": {"key": "batch:boxes@0.00,0.00,0.00", "at": "town.gd:9<4", "fn": "_plaza", "cat": "batch", "id": "boxes"}}}]})
        _run(["--dir", dw, "set", "World/plaza", "batch:boxes@0.00,0.00,0.00", "pos=-19,2.2,-3.5", "hidden=true"])
        _run(["--dir", dw, "add-prop", "World/plaza", "res://props/crate.glb", "1", "0", "1"])
        code, out = _run(["--dir", dw, "promote", "World/plaza", "--repo", repo, "--apply"])
        check("promote: a scene whose world is built at run time inside a shell scene writes nothing into that shell (no node moved, hidden or added): the FILE line says so and every entry is in the builder plan",
              code == 0 and "levels/shell.tscn runs this scene" in out and "built at run time" in out and "DIFF" not in out and "WROTE" not in out
              and "BUILDER PLAN  (2 entries" in out and read_text(shell_file) == shell_text)
        os.remove(shell_file)
        dd = os.path.join(tmp, "promote_delete")
        del_tscn = os.path.join(repo, "levels", "main.tscn")
        patch.write(os.path.join(dd, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [FIXTURE_PIN]})
        _run(["--dir", dd, "delete", "Main", "mesh:Barrel@2.00,0.00,1.00"])
        _run(["--dir", dd, "set", "Main", "prop:crate@2.00,0.00,0.00", "pos=3,0,0.5"])
        code, out = _run(["--dir", dd, "promote", "Main", "--repo", repo])
        check("promote: a deleted node is a DELETE line and a removed [node] block in the diff; a dry run writes nothing", code == 0
              and "  DELETE mesh:Barrel@2.00,0.00,1.00" in out and "DELETE node Props/Barrel" in out and '-[node name="Barrel" type="MeshInstance3D" parent="Props"]' in out
              and "BUILDER PLAN" not in out and read_text(del_tscn) == FIXTURE_SCENE)
        code, out = _run(["--dir", dd, "promote", "Main", "--repo", repo, "--apply"])
        text = read_text(del_tscn)
        gone, new = changed(FIXTURE_SCENE, text)
        check("promote --apply: the deleted node's block is out of the .tscn, the moved node is written, the rest keeps its bytes", code == 0 and "WROTE" in out
              and '[node name="Barrel"' not in text and tscn.Scene(text).node("Props/Barrel") is None and tscn.Scene(text).node("Props/Crate") is not None
              and [l for l in gone if l] == ["transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0)", '[node name="Barrel" type="MeshInstance3D" parent="Props"]']
              and len(new) == 1 and tscn.Scene(text).dump() == text)
        with open(del_tscn, "w", encoding="utf-8", newline="") as f:
            f.write(FIXTURE_SCENE)

        d = os.path.join(tmp, "promote")
        patch.write(os.path.join(d, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [FIXTURE_PIN]})
        for argv in (["set", "Main", "prop:crate@2.00,0.00,0.00", "pos=3,0,0.5", "rot_deg=0,180,0"],
                     ["set", "Main", "mesh:Barrel@2.00,0.00,1.00", "hidden=true"],
                     ["set", "Main", key, "energy=3.1", "range=6", "color=#ff7521", "shadow=true", "attenuation=1.2"],
                     ["add-light", "Main", "0", "2", "0", "energy=2", "range=4", "color=#ffb85c"],
                     ["add-prop", "Main", "res://props/barrel.glb", "2", "0", "3"],
                     ["swap", "Main", "prop:crate@2.00,0.00,0.00", "res://props/chest.tscn"],
                     ["env", "Main", "ambient_energy=0.3", "sun_energy=0.7"]):
            _run(["--dir", d] + argv)
        code, out = _run(["--dir", d, "promote", "Main", "--repo", repo])
        check("promote: a dry run prints the file, the diff, and writes nothing", code == 0 and "FILE  levels/main.tscn" in out
              and "--- a/levels/main.tscn" in out and "DRY RUN" in out and read_text(main_tscn) == FIXTURE_SCENE)
        check("promote: no builder plan for a hand-authored scene", "BUILDER PLAN" not in out and "UNRESOLVED" not in out)
        code, out = _run(["--dir", d, "promote", "Main", "--repo", repo, "--apply"])
        text = read_text(main_tscn)
        gone, new = changed(FIXTURE_SCENE, text)
        check("promote --apply: the scene file is written", code == 0 and "WROTE levels/main.tscn" in out and text != FIXTURE_SCENE)
        check("promote: a move and a turn of a child", "transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 0.5, 0, 1)" in new)
        check("promote: hidden is visible = false", '[node name="Barrel" type="MeshInstance3D" parent="Props"]\nvisible = false\n' in text)
        check("promote: a light's energy, range, colour, shadow and attenuation",
              all(l in new for l in ["light_energy = 3.1", "omni_range = 6.0", "light_color = Color(1, 0.4588, 0.1294, 1)",
                                     "shadow_enabled = true", "omni_attenuation = 1.2"]))
        check("promote: a new light node under Lights, before the connections",
              '[node name="Light_a1" type="OmniLight3D" parent="Lights"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 2, 0)\n'
              'light_color = Color(1, 0.7216, 0.3608, 1)\nlight_energy = 2.0\nomni_range = 4.0\nomni_attenuation = 1.48\n' in text
              and text.index('name="Light_a1"') < text.index("[connection "))
        check("promote: a new prop is an ext_resource with its uid and an instance node in its parent's space",
              '[ext_resource type="PackedScene" uid="uid://bbarrel" path="res://props/barrel.glb" id="3_hw1"]\n[ext_resource' in text
              and '[node name="barrel" parent="Props" instance=ExtResource("3_hw1")]\ntransform = Transform3D(0, 0, -1, 0, 1, 0, 1, 0, 0, -2, 0, 0)\n' in text)
        check("promote: a swap changes only the instance in the node's header",
              '[node name="Crate" parent="Props" instance=ExtResource("4_hw1")]' in text
              and '[ext_resource type="PackedScene" uid="uid://bchest" path="res://props/chest.tscn" id="4_hw1"]\n\n[sub_resource' in text)
        check("promote: env onto the Environment and the sun", "ambient_light_energy = 0.3" in new and "light_energy = 0.7" in new)
        check("promote: load_steps counts the new resources", text.startswith('[gd_scene load_steps=6 format=3 uid="uid://btestscene"]\n'))
        kept = ["metadata/doc = \"a string over lines", "[node name=\\\"Ghost\\\" parent=\\\".\\\"]", '"grid": [[1, 2], [3, 4]],',
                'script = ExtResource("2_main")', "ambient_light_source = 2", 'environment = SubResource("Environment_abc12")',
                '[connection signal="ready" from="." to="." method="_on_ready"]',
                "transform = Transform3D(1, 0, 0, 0, 0.707107, 0.707107, 0, -0.707107, 0.707107, 0, 5, 0)"]
        check("promote: every line it did not edit keeps its bytes", all(l in text.split("\n") for l in kept)
              and sorted(gone) == sorted(['[gd_scene load_steps=4 format=3 uid="uid://btestscene"]', "ambient_light_energy = 0.5", "light_energy = 1.2",
                                          "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0)", "light_color = Color(1, 0.72, 0.36, 1)",
                                          "light_energy = 2.6", "omni_range = 5.4", '[node name="Crate" parent="Props" instance=ExtResource("1_crate")]']))
        again = tscn.Scene(text)
        check("promote: the written scene parses again, with the new nodes",
              again.dump() == text and again.node("Lights/Light_a1") is not None and again.node("Props/barrel") is not None)
        check("promote --apply leaves the patch for clear", "Main" in load(d)["scenes"] and 'handwave.py clear "Main"' in out)
        code, out = _run(["--dir", d, "clear", "Main"])
        hist = os.listdir(os.path.join(d, "history"))
        check("clear: a snapshot in history/, the scene gone, rev + 1", code == 0 and len(hist) == 1 and hist[0].endswith("_main.json")
              and "Main" not in load(d)["scenes"] and load(d)["by"] == "promote.py")
        check("clear of a scene the patch lacks", _run(["--dir", d, "clear", "Main"])[0] == 1)
        _run(["--dir", d, "add-light", "Main", "1", "2", "1"])
        code, out = _run(["--dir", d, "promote", "--repo", repo, "--apply", "--clear", "--parent", "Props"])
        check("promote --apply --clear --parent: written under the named node, then cleared",
              code == 0 and '[node name="Light_a1" type="OmniLight3D" parent="Props"]' in read_text(main_tscn) and "Main" not in load(d)["scenes"])
        check("promote of an empty patch", "nothing to promote" in _run(["--dir", d, "promote", "--repo", repo])[1])
        code, out = _run(["--dir", d, "promote", "Nowhere", "--repo", repo])
        check("promote of a scene the patch lacks", code == 1 and "no entries for 'Nowhere'" in out)

        # --- promote: a scene a builder baked goes to the builder plan, with the project's recipes
        for rel, body in (("levels/test_rooms.tscn", promote.FIXTURE_TSCN), ("tools/art/build_rooms.gd", promote.FIXTURE_BUILDER),
                          ("game/theme.gd", promote.FIXTURE_THEME), (promote.CONFIG_FILE, json.dumps(promote.FIXTURE_CONFIG))):
            os.makedirs(os.path.dirname(os.path.join(repo, rel)), exist_ok=True)
            with open(os.path.join(repo, rel), "w", encoding="utf-8") as f:
                f.write(body)
        d = os.path.join(tmp, "baked")
        _run(["--dir", d, "set", "SampleRooms/Inn", "prop:Chair@-1.26,0.00,0.72", "pos=-1.005,0,0.491", "rot_deg=0,87.958,0"])
        _run(["--dir", d, "add-prop", "SampleRooms/Inn", "res://sample/kit/props/Bag.gltf", "-4.021", "-0.01", "-0.599", "rot=-94.588", "scale=0.7"])
        _run(["--dir", d, "set", "SampleRooms/Inn", "light:BarLamp@-1.82,1.38,-2.35", "color=#ff7521"])
        code, out = _run(["--dir", d, "promote", "SampleRooms/Inn", "--repo", repo, "--apply"])
        check("promote: a baked scene is not edited", code == 0 and "baked by a builder" in out
              and read_text(os.path.join(repo, "levels/test_rooms.tscn")) == promote.FIXTURE_TSCN and "WROTE" not in out)
        check("promote: the builder plan gives the edited call",
              "BUILDER PLAN" in out and "EDIT  tools/art/build_rooms.gd:4" in out
              and '_put_model(props, "Chair", Vector3(-1.005, 0.0, 0.491), deg_to_rad(87.96), 0.66, true)' in out)
        check("promote: handwave_promote.json gives the prop helper and the theme's name",
              '_put_prop(props, "Bag", Vector3(-4.021, 0.0, -0.599), deg_to_rad(-94.59), 0.7, true)' in out and "GameTheme.SUNSET_AMBER" in out)
        os.remove(os.path.join(repo, promote.CONFIG_FILE))
        code, out = _run(["--dir", d, "promote", "SampleRooms/Inn", "--repo", repo])
        check("promote with no recipes file: baked scenes are found, the helper is _put_scene, a colour is plain",
              "EDIT  tools/art/build_rooms.gd:4" in out and '_put_scene(props, "Bag", "res://sample/kit/props/Bag.gltf"' in out
              and 'Color.html("#ff7521"), 2.6' in out and "GameTheme.SUNSET_AMBER" not in out)

        with open(os.path.join(repo, promote.CONFIG_FILE), "w", encoding="utf-8") as f:
            json.dump({"helpers": {"spawn_prop": {"at": 2, "turn": 3, "sc": 4, "turn_deg": True}},
                       "write": {"light": 'spawn_lamp(room, "{name}", {pos}, {color}, {energy}, {range}, {shadow})',
                                 "scene": 'spawn_prop(room, "{name}", {pos}, {turn}, {scale})'}}, f)
        with open(os.path.join(repo, "tools/art/build_rooms.gd"), "w", encoding="utf-8") as f:
            f.write(promote.FIXTURE_BUILDER.replace('_put_model(props, "Chair", Vector3(-1.26, 0.0, 0.72), PI * 0.44, 0.66, true)',
                                                    'spawn_prop(room, "Chair", Vector3(-1.26, 0.0, 0.72), 79.2, 0.66)'))
        _run(["--dir", d, "add-light", "SampleRooms/Inn", "0", "2", "0", "energy=2", "range=4"])
        code, out = _run(["--dir", d, "promote", "SampleRooms/Inn", "--repo", repo])
        check("promote: a project's own helper is edited in its own argument order, turn in degrees",
              'spawn_prop(room, "Chair", Vector3(-1.005, 0.0, 0.491), 87.96, 0.66)' in out)
        check("promote: a project's own lines for new things",
              'WRITE spawn_lamp(room, "Light_a2", Vector3(0.0, 2.0, 0.0), Color.html("#ffb85c"), 2.0, 4.0, false)' in out
              and 'WRITE spawn_prop(room, "Bag", Vector3(-4.021, 0.0, -0.599), deg_to_rad(-94.59), 0.7)' in out and "_put_scene" not in out)
        os.remove(os.path.join(repo, promote.CONFIG_FILE))

        # --- tickets, issue, repro
        d = os.path.join(tmp, "tickets")
        patch.write(os.path.join(d, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [FIXTURE_PIN]})
        check("tickets with none", "no ticket bundles" in _run(["--dir", d, "tickets"])[1])
        bundle = os.path.join(d, "tickets", "ticket-001")
        patch.write(os.path.join(bundle, "repro.json"), FIXTURE_REPRO)
        open(os.path.join(bundle, "crop.png"), "wb").close()
        code, out = _run(["--dir", d, "tickets"])
        check("tickets: id, time, scene, target and readings", "ticket-001  2026-11-16T10:05:00  Main  prop:crate@2.00,0.00,0.00" in out
              and "diag  Overlap: 14 cm with NorthWall (solid), clears by (0, 0, 0.17)" in out)
        on_crate = dict(FIXTURE_PIN, id=7, note="this crate is in the wall", hit=dict(FIXTURE_PIN["hit"], src=dict(FIXTURE_PIN["hit"]["src"], key="prop:crate@2.00,0.00,0.00")))
        dl = os.path.join(tmp, "tickets_linked")
        patch.write(os.path.join(dl, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [FIXTURE_PIN, on_crate]})
        patch.write(os.path.join(dl, "tickets", "ticket-001", "repro.json"), FIXTURE_REPRO)
        _run(["--dir", dl, "set", "Main", "prop:crate@2.00,0.00,0.00", "pos=3,0,0.5", "--solid"])
        code, out = _run(["--dir", dl, "tickets"])
        code2, out2 = _run(["--dir", dl, "issue", "ticket-001"])
        code3, out3 = _run(["--dir", dl, "pins"])
        check("tickets and issue: a ticket names the pins on its target (a ticket made with B alone has no note of its own)",
              code == 0 and "pin   #7 open: this crate is in the wall" in out and "pin   #3" not in out
              and code2 == 0 and "Pin #7 on this target (open): this crate is in the wall" in out2 and "outermost first" in out2)
        check("pins: a pin whose target the live patch already holds says which fields (the person may have fixed it in the game)",
              code3 == 0 and "patch set pos, solid" in out3 and out3.count("     patch ") == 1)

        def folder_state(folder):
            return sorted((os.path.relpath(os.path.join(base, n), folder), os.path.getsize(os.path.join(base, n)), os.stat(os.path.join(base, n)).st_mtime_ns)
                          for base, _dirs, names in os.walk(folder) for n in names)

        was = folder_state(dl)
        codes = [_run(["--dir", dl] + verb)[0] for verb in (["pins"], ["pins", "--open"], ["show"], ["summary"], ["tickets"], ["issue", "ticket-001"], ["issue", "7"],
                                                         ["repro", "ticket-001"], ["validate"], ["where"], ["promote", "Main", "--repo", repo])]
        check("read-only verbs: pins, show, summary, tickets, issue, repro, validate, where and a promote dry run leave every file of the folder as it was (no write, no lock, no new file)",
              all(code == 0 for code in codes) and folder_state(dl) == was)
        code, out = _run(["--dir", d, "issue", "1"], cwd=d)
        check("issue from a bundle: a title with the scene, the key and the alert",
              out.startswith("# [Main] prop:crate@2.00,0.00,0.00 — overlaps NorthWall by 14 cm\n"))
        check("issue: provenance, node and place", "- Built at: `main.gd:42<12` in `_build_props`" in out
              and "- Node: `/root/Main/Props/Crate`" in out and "- World position: (2, 0, 0)" in out
              and "- Scene: `Main` (`res://levels/main.tscn`), place `props`" in out)
        check("issue: sensor readings and the frozen frame", "- Light: total 0.08 · DEAD · no light reaches this spot" in out
              and "- Matte: #3a2a1fcc · rgba [58, 42, 31, 204] · 4 fringe texels" in out and "- Frozen -17 frames from live" in out)
        check("issue: the picture and the bundle by relative paths", "![crop](tickets/ticket-001/crop.png)" in out
              and "- Bundle: `tickets/ticket-001/` (crop.png, repro.json)" in out and tmp not in out)
        check("issue: the repro command", "```sh\ngodot --path . res://levels/main.tscn -- --handwave-repro=ticket-001\n```" in out)
        check("issue takes ticket-001, ticket-1 and the folder alike", _run(["--dir", d, "issue", "ticket-001"], cwd=d)[1] == out
              and _run(["--dir", d, "issue", "ticket-1"], cwd=d)[1] == out and _run(["--dir", d, "issue", bundle], cwd=d)[1] == out)
        code, out = _run(["--dir", d, "issue", "3"])
        check("issue from a pin when no bundle has the number",
              out.startswith("# [Main] light:BarLamp@-1.82,1.38,-2.35 — [Light] [Bug] the bar is dark\n")
              and "- Built at: `main.gd:42<12` in `_build_bar`" in out and "- Overlap: 14 cm with CounterEdge (solid)" in out
              and "godot --path . res://levels/main.tscn -- --handwave" in out and "git `main`" in out)
        check("issue pin:<id> forces the pin", _run(["--dir", d, "issue", "pin:3"])[1] == out)
        code, out = _run(["--dir", d, "issue", "77"])
        check("issue of nothing known is an error", code != 0 and "no ticket bundle and no pin" in out)
        code, out = _run(["--dir", d, "repro", "ticket-001"])
        check("repro: the exact launch command", code == 0 and out.strip() == "godot --path . res://levels/main.tscn -- --handwave-repro=ticket-001")
        code, out = _run(["--dir", d, "repro", "3"])
        check("repro of a pin: its scene with the overlay on, and where the camera was",
              out.startswith("godot --path . res://levels/main.tscn -- --handwave\n") and "(0, 4, 6)" in out)

        # --- v0.3.1: done pins, asset tags, flicker, tint
        d31 = os.path.join(tmp, "v031")
        pins_now = lambda: [(p["id"], p["status"]) for p in load(d31, patch.PINS_FILE)["pins"]]  # noqa: E731
        patch.write(os.path.join(d31, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [FIXTURE_PIN, dict(FIXTURE_PIN, id=8), dict(FIXTURE_PIN, id=9)]})
        code, out = _run(["--dir", d31, "pins", "resolve", "8", "--reply", "moved the lamp"])
        doc = load(d31, patch.PINS_FILE)
        check("pins resolve <id> --reply: done, with the reply, rev + 1", code == 0 and "pin #8 done" in out and doc["rev"] == 2
              and doc["pins"][1]["status"] == "done" and doc["pins"][1]["reply"] == "moved the lamp" and doc["pins"][0]["status"] == "open")
        code, out = _run(["--dir", d31, "pins", "resolve"])
        check("pins resolve with no id: an error that shows the form", code != 0 and "pins resolve 8 --reply" in out and load(d31, patch.PINS_FILE)["rev"] == 2)
        code, out = _run(["--dir", d31, "pins", "list", "--open"])
        check("pins list --open: the done pin is not listed", code == 0 and "#3 open" in out and "#9 open" in out and "#8" not in out)
        code, out = _run(["--dir", d31, "pins", "clear-done"])
        kept = load(d31, patch.ARCHIVE_FILE)
        check("pins clear-done: the done pin moves to annotations_archive.json, whole, with when", code == 0 and "archived 1 done pin" in out and "#8" in out
              and pins_now() == [(3, "open"), (9, "open")] and load(d31, patch.PINS_FILE)["rev"] == 3 and kept["rev"] == 1 and len(kept["pins"]) == 1
              and kept["pins"][0]["id"] == 8 and kept["pins"][0]["reply"] == "moved the lamp" and kept["pins"][0]["status"] == "done" and "archived" in kept["pins"][0]
              and kept["pins"][0]["hit"] == FIXTURE_PIN["hit"])
        code, out = _run(["--dir", d31, "pins", "clear-done"])
        check("pins clear-done with none done: said, and nothing written", code == 0 and "no done pins" in out and load(d31, patch.PINS_FILE)["rev"] == 3
              and load(d31, patch.ARCHIVE_FILE)["rev"] == 1)
        _run(["--dir", d31, "resolve", "9", "fixed"])
        _run(["--dir", d31, "pins", "clear-done"])
        kept = load(d31, patch.ARCHIVE_FILE)
        check("pins clear-done appends to the archive", [p["id"] for p in kept["pins"]] == [8, 9] and kept["rev"] == 2 and pins_now() == [(3, "open")])
        check("no lock is left by the pin verbs", not any(n.endswith(".lock") or n.endswith(".tmp") for n in os.listdir(d31)))

        asset = "res://props/barrel.glb"
        code, out = _run(["--dir", d31, "tags", "add", asset, "Tavern", "#hero prop", "tavern"])
        check("tags add: clean lowercase tags, once each, in asset_tags.json", code == 0 and "#tavern #hero_prop" in out
              and load(d31, patch.TAGS_FILE) == {asset: ["tavern", "hero_prop"]})
        _run(["--dir", d31, "tags", "add", "actor:fix_foe", "boss"])
        code, out = _run(["--dir", d31, "tags", "list"])
        check("tags list: every tagged asset", code == 0 and out.splitlines() == ["actor:fix_foe  #boss", f"{asset}  #tavern #hero_prop"])
        check("tags (no action) lists; tags list <asset> lists one", _run(["--dir", d31, "tags"])[1] == out
              and _run(["--dir", d31, "tags", "list", asset])[1].splitlines() == [f"{asset}  #tavern #hero_prop"])
        code, out = _run(["--dir", d31, "tags", "remove", asset, "tavern"])
        check("tags remove: the tag goes", code == 0 and load(d31, patch.TAGS_FILE)[asset] == ["hero_prop"])
        _run(["--dir", d31, "tags", "remove", asset, "hero_prop"])
        check("tags remove of the last tag drops the asset", load(d31, patch.TAGS_FILE) == {"actor:fix_foe": ["boss"]})
        check("tags add with no tag: an error", _run(["--dir", d31, "tags", "add", asset])[0] != 0)

        code, out = _run(["--dir", d31, "set", "Main", key, "flicker=0.4", "flicker_hz=9", "flicker_style=torch", "scale=1.25"])
        check("set: a light's flicker, its speed and its style; scale as one number", code == 0
              and load(d31)["scenes"]["Main"]["set"][key] == {"flicker": 0.4, "flicker_hz": 9.0, "flicker_style": "torch", "scale": [1.25, 1.25, 1.25]})
        check("set: a flicker_style that is none of the three, a flicker over 1 and a zero speed are refused, and nothing is written",
              all(_run(["--dir", d31, "set", "Main", key, bad])[0] != 0 for bad in ("flicker_style=strobe", "flicker=1.5", "flicker_hz=0")) and load(d31)["rev"] == 1)
        _run(["--dir", d31, "set", "Main", "sprite2d:Coin@110.00,100.00,0.00", "modulate=#FF8040"])
        check("set: modulate is kept as #rrggbbaa", load(d31)["scenes"]["Main"]["set"]["sprite2d:Coin@110.00,100.00,0.00"] == {"modulate": "#ff8040ff"}
              and _run(["--dir", d31, "set", "Main", "k@0,0,0", "modulate=orange"])[0] != 0)
        _run(["--dir", d31, "add-light", "Main", "0", "2", "0", "flicker=0.8", "flicker_hz=3", "flicker_style=lightning"])
        added = load(d31)["scenes"]["Main"]["add"][0]
        check("add-light: flicker fields on the new light", (added["flicker"], added["flicker_hz"], added["flicker_style"]) == (0.8, 3.0, "lightning"))
        if os.path.isdir(os.path.join(ADDON, "schema")):
            check("schemas: the flicker patch and the archive are valid; a wrong style and a flicker over 1 are named",
                  schema_errors(load(d31), load_schema("patch")) == [] and schema_errors(load(d31, patch.ARCHIVE_FILE), load_schema("annotations")) == []
                  and len(schema_errors({"version": 1, "rev": 1, "scenes": {"Main": {"set": {"k": {"flicker_style": "strobe", "flicker": 2}}}}}, load_schema("patch"))) == 2
                  and _run(["--dir", d31, "validate"])[1].count("ok  ") == 3)
        lit = tscn.Scene(FIXTURE_SCENE)
        said = []
        left = tscn.apply_set(lit, lit.node("Lights/BarLamp"), load(d31)["scenes"]["Main"]["set"][key], said.append)
        tscn.add_entry(lit, added, "", None, said.append)
        gone, new = changed(FIXTURE_SCENE, lit.dump())
        check("promote: a light's flicker is three metadata lines, on a kept light and on a new one", left == []
              and all(l in new for l in ["metadata/handwave_flicker = 0.4", "metadata/handwave_flicker_hz = 9.0", 'metadata/handwave_flicker_style = "torch"',
                                         "metadata/handwave_flicker = 0.8", "metadata/handwave_flicker_hz = 3.0", 'metadata/handwave_flicker_style = "lightning"'])
              and tscn.Scene(lit.dump()).dump() == lit.dump())
        check("promote: flicker on a node that is no light is left, with a SKIP", tscn.apply_set(lit, lit.node("Props/Barrel"), {"flicker": 0.5}, said.append) == ["flicker"]
              and any("SKIP" in line and "flicker is a light's" in line for line in said))
        flat = tscn.Scene(FIXTURE_SCENE_2D)
        left = tscn.apply_set(flat, flat.node("Layer/Coin"), {"modulate": "#ff8040ff"}, said.append)
        check("promote: a 2D node's modulate is its Color", left == [] and "modulate = Color(1, 0.502, 0.251, 1)" in flat.dump())
        code, out = _run(["--version"])
        with open(os.path.join(ADDON, "plugin.cfg"), encoding="utf-8") as f:
            check("--version: the plugin's version", code == 0 and out.strip() == f"handwave.gd {VERSION}" and f'version="{VERSION}"' in f.read())

        # --- schemas
        schema_dir = os.path.join(ADDON, "schema")
        if os.path.isdir(schema_dir):
            check("schemas: the three files are JSON with a $schema and a title",
                  all("$schema" in load_schema(k) and "title" in load_schema(k) for k in SCHEMAS))
            check("schemas: the fixtures and the CLI's own patch are valid",
                  schema_errors({"version": 1, "rev": 1, "pins": [FIXTURE_PIN]}, load_schema("annotations")) == []
                  and schema_errors(FIXTURE_REPRO, load_schema("ticket")) == []
                  and schema_errors(load(os.path.join(tmp, "baked")), load_schema("patch")) == [])
            bad = dict(FIXTURE_REPRO, camera={"pos": "here"})
            bad.pop("scene")
            errors = schema_errors(bad, load_schema("ticket"))
            check("schemas: a missing field and a wrong type are named", any("missing 'scene'" in e for e in errors) and any("$.camera.pos" in e for e in errors))
            code, out = _run(["--dir", d, "validate"])
            check("validate: the folder's files against the schemas", code == 0 and out.count("ok  ") == 2 and "ticket.schema.json" in out)
            patch.write(os.path.join(d, patch.FILE), {"version": 1, "rev": "three", "scenes": {"Main": {"add": {}}}})
            code, out = _run(["--dir", d, "validate"])
            check("validate: a broken patch fails with the place", code == 1 and "FAIL" in out and "$.rev" in out and "$.scenes.Main.add" in out)
        else:
            failed.append("schemas: addons/handwave_gd/schema/ is missing")

        # --- --skill and --customize
        code, out = _run(["--skill"])
        check("--skill: the manual, with every verb and the rules", code == 0 and out.startswith("# handwave.gd: operating manual")
              and all(w in out for w in ["view-pin", "view_pin.json", "handwave_view_pin", "pins --open", "add-light", "add-prop", "add-actor", "swap", "hide", "delete", "dup", "revert-scene", "env", "add-zone", "wire", "summary",
                                         "promote", "clear", "tickets", "issue", "repro", "resolve", "pins clear-done", "tags add", "flicker_style", "## The JSON bridge",
                                         "## Promotion paths", "## Safety rules", "--customize", "state", "wires", "propose", "proposals withdraw", "init [<project>] [--mcp]",
                                         "## Propose or apply", "## With MCP and no shell", "handwave_propose_patch", "SCOPE", "add-pin", "handwave_add_pin", "qa-agent",
                                         "## Pinning what you found", "--source agent", "--id lamp-fix", "--force"]))
        fake = os.path.join(tmp, "addon")
        os.makedirs(os.path.join(fake, "editor"))
        with open(os.path.join(fake, "handwave_fake.gd"), "w", encoding="utf-8") as f:
            f.write(FIXTURE_TAGGED)
        with open(os.path.join(fake, "editor", "strip.gd"), "w", encoding="utf-8") as f:
            f.write("## @handwave:hook export_keep — files a release keeps\nfunc keep() -> Array:\n\treturn []\n")
        tags = scan_tags(fake)
        check("--customize: every tag kind is read, in sub-folders too, with its file and line",
              [(t["kind"], t["id"], t["line"]) for t in tags] == [("hook", "scene_key", 2), ("sensor", "light-meter", 7), ("theme-token", "CYAN", 11),
                                                                 ("action", "clear-overlap", 13), ("ui-slot", "bottom-bar", 16), ("ui-slot", "card-hint", 18),
                                                                 ("hook", "export_keep", 1)]
              and tags[6]["file"] == os.path.join("editor", "strip.gd"))
        check("--customize: the description (over lines) and the declaration under the tag",
              tags[0]["desc"] == "Name the scene a pin is for. Return {key, host, file, place}."
              and tags[0]["anchor"] == "func scene_key(view: Dictionary) -> Dictionary" and tags[1]["desc"] == "N.L and falloff of every light in range"
              and tags[3]["desc"] == "move the locked prop out of what it overlaps" and tags[2]["anchor"] == 'static var CYAN := Color("3fd0e6")')
        check("--customize: a tag at the end of a line of code describes that line",
              tags[5]["anchor"] == "var hint := Label.new()" and tags[5]["desc"] == "the card's last line")
        buf = io.StringIO()
        customize(fake, out=lambda s: buf.write(s + "\n"))
        check("--customize: an indexed map, grouped by kind", "7 tagged extension points" in buf.getvalue() and "HOOKS  (@handwave:hook)" in buf.getvalue()
              and "THEME TOKENS" in buf.getvalue() and re.search(r"\n\s+1  scene_key\s+handwave_fake\.gd:2\n", buf.getvalue()) is not None)
        code, out = _run(["--customize"])
        check("--customize on the addon itself: the adapter's hooks and the theme's tokens, tagged or not",
              code == 0 and "HOW AN AGENT CUSTOMIZES" in out and all(w in out for w in ["scene_key", "theme_overrides", "actor_catalog",
                                                                                        "gather_spatial_volumes", "measure_light", "CYAN", "SENSORS", "ACTIONS", "UI SLOTS"]))
        code, out = _run(["--customize", "--json"])
        points = json.loads(out)["points"] if code == 0 else []
        check("--customize --json: the same map for a program", len(points) >= 40 and {"kind", "id", "desc", "file", "line", "anchor"} <= set(points[0]))
        # --- v0.4.0: zones, behaviours, paths
        w = os.path.join(tmp, "wire")
        patch.write(os.path.join(w, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [FIXTURE_PIN]})
        code, out = _run(["--dir", w, "add-zone", "Main", "box", "1", "0", "2", "size=2,3,4", "rot=90", "role=trigger", "event=enter_cellar", "once=true"])
        _run(["--dir", w, "add-zone", "Main", "sphere", "0", "1", "0", "radius=1.5"])
        _run(["--dir", w, "add-zone", "Main", "point", "3", "0", "3", "role=spawn", "id=player_start"])
        zones = load(w)["scenes"]["Main"]["add"]
        check("add-zone: a box with its size, turn and behaviour, a sphere with its radius, a point", code == 0 and "add a1" in out
              and zones[0] == {"id": "a1", "cat": "zone", "zone": "box", "pos": [1.0, 0.0, 2.0], "rot_deg": [0.0, 90.0, 0.0], "zone_size": [2.0, 3.0, 4.0],
                               "behaviors": {"role": "trigger", "event": "enter_cellar", "once": True}}
              and zones[1]["zone"] == "sphere" and zones[1]["radius"] == 1.5 and "zone_size" not in zones[1]
              and zones[2] == {"id": "a3", "cat": "zone", "zone": "point", "pos": [3.0, 0.0, 3.0], "rot_deg": [0.0, 0.0, 0.0], "behaviors": {"role": "spawn", "id": "player_start"}})
        code, out = _run(["--dir", w, "wire", "Main", "prop:crate@2.00,0.00,0.00", "role=door", "id=cellar", "target=cellar_key", "once=true", "talk_id=innkeeper_01",
                          "params.cost=12", "waypoints=1,0,2;4,0,2"])
        wired = load(w)["scenes"]["Main"]["set"]["prop:crate@2.00,0.00,0.00"]
        check("wire: a keyed node's behaviour (the default fields, a project's own, params) and its path go in its set", code == 0 and out.startswith("WIRE prop:crate")
              and wired == {"behaviors": {"role": "door", "id": "cellar", "target": "cellar_key", "once": True, "talk_id": "innkeeper_01", "params": {"cost": 12}},
                            "waypoints": [[1.0, 0.0, 2.0], [4.0, 0.0, 2.0]]} and schema_errors(load(w), load_schema("patch")) == [])
        _run(["--dir", w, "wire", "Main", "a2", "role=camera", "id=", "target="])
        _run(["--dir", w, "wire", "Main", "prop:crate@2.00,0.00,0.00", "talk_id=", "params.cost="])
        sec = load(w)["scenes"]["Main"]
        check("wire: an add is wired by its id; a name with no value takes that field out", sec["add"][1]["behaviors"] == {"role": "camera"}
              and sec["set"]["prop:crate@2.00,0.00,0.00"]["behaviors"] == {"role": "door", "id": "cellar", "target": "cellar_key", "once": True})
        rev = load(w)["rev"]
        code, out = _run(["--dir", w, "wire", "Main", "a1", "role=wizard"])
        code2, out2 = _run(["--dir", w, "add-zone", "Main", "cone", "0", "0", "0"])
        code3, out3 = _run(["--dir", w, "wire", "Main", "a1"])
        check("wire: an unknown role or zone shape is refused and nothing is written; with no field it prints what the node has", code != 0 and "role is one of" in out
              and code2 != 0 and "box, sphere, point" in out2 and code3 == 0 and '"event": "enter_cellar"' in out3 and load(w)["rev"] == rev)
        code, out = _run(["--dir", w, "summary"])
        check("summary: each scene's entries in numbers, with zones, behaviours and paths", code == 0
              and "SCENE Main: set 1, add 3, swap 0, env 0, zones 3, behaviors 4, paths 1, deleted 0" in out and out.startswith("PATCH rev"))
        wire_scene = FIXTURE_SCENE.replace('[node name="Main" type="Node3D"]\nscript = ExtResource("2_main")', '[node name="Main" type="Node3D"]\nscript = ExtResource("2_main")') \
            .replace('[node name="Barrel" type="MeshInstance3D" parent="Props"]\n', '[node name="Barrel" type="MeshInstance3D" parent="Props"]\nscript = ExtResource("2_main")\n')
        with open(main_tscn, "w", encoding="utf-8", newline="") as f:
            f.write(wire_scene)
        with open(os.path.join(repo, "main.gd"), "w", encoding="utf-8") as f:
            f.write("extends Node3D\n@export var talk_id := \"\"\n@export_range(0, 9) var tier: int = 0\nvar once := false\n")
        _run(["--dir", w, "wire", "Main", "mesh:Barrel@2.00,0.00,1.00", "role=interact", "talk_id=innkeeper_01", "tier=3", "once=true"])
        code, out = _run(["--dir", w, "promote", "Main", "--repo", repo, "--apply"])
        text = read_text(main_tscn)
        gone, new = changed(wire_scene, text)
        check("promote: a box zone is an Area3D with a CollisionShape3D child and a BoxShape3D sub_resource, lifted to stand on its point; a sphere and a Marker3D too",
              code == 0 and "WIRE  zones 3, behaviors 5, paths 1" in out
              and '[sub_resource type="BoxShape3D" id="BoxShape3D_hw1"]\nsize = Vector3(2, 3, 4)\n' in text and '[sub_resource type="SphereShape3D" id="SphereShape3D_hw1"]\nradius = 1.5\n' in text
              and '[node name="Zone_a1" type="Area3D" parent="."]\n' in text
              and '[node name="Shape" type="CollisionShape3D" parent="Zone_a1"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.5, 0)\nshape = SubResource("BoxShape3D_hw1")\n' in text
              and '[node name="Shape" type="CollisionShape3D" parent="Zone_a2"]\nshape = SubResource("SphereShape3D_hw1")\n' in text
              and '[node name="player_start" type="Marker3D" parent="."]\n' in text and text.index("[sub_resource type=\"BoxShape3D\"") < text.index('[node name="Main"'))
        check("promote: behaviour and path bake into metadata, on a zone and on a keyed node; a field the node's script exports is written as that property too",
              'metadata/handwave_behavior = {"role": "trigger", "event": "enter_cellar", "once": true}' in new
              and 'metadata/handwave_behavior = {"role": "door", "id": "cellar", "target": "cellar_key", "once": true}' in new
              and "metadata/handwave_waypoints = [Vector3(1, 0, 2), Vector3(4, 0, 2)]" in new
              and 'metadata/handwave_behavior = {"role": "interact", "talk_id": "innkeeper_01", "tier": 3, "once": true}' in new
              and 'talk_id = "innkeeper_01"' in new and "tier = 3" in new and "once = true" not in new and "role = " not in "\n".join(new))
        again = tscn.Scene(text)
        check("promote: the scene with zones parses again, load_steps counts the two shapes, and no line it did not edit changed", again.dump() == text
              and again.node("Zone_a1/Shape") is not None and text.startswith('[gd_scene load_steps=6 format=3') and gone == ['[gd_scene load_steps=4 format=3 uid="uid://btestscene"]'])
        with open(main_tscn, "w", encoding="utf-8", newline="") as f:
            f.write(FIXTURE_SCENE)

        # --- v0.3.3: init, --profile, the drop-in gate
        game = os.path.join(tmp, "newgame")
        dropin.make_fps3d(game)
        with open(os.path.join(game, "project.godot"), "a", encoding="utf-8") as f:
            f.write('\n[editor_plugins]\n\nenabled=PackedStringArray("res://addons/other/plugin.cfg")\n')
        before = read_text(os.path.join(game, "project.godot"))
        code, out = _run(["init", game])
        after = read_text(os.path.join(game, "project.godot"))
        check("init: the addon is copied, the autoload is in project.godot and the editor plugin joins the project's own, so the export strip is armed",
              code == 0 and os.path.isfile(os.path.join(game, "addons", "handwave_gd", "editor", "export_strip.gd"))
              and installer.ini_get(os.path.join(game, "project.godot"), "autoload", "Handwave") == installer.AUTOLOAD_VALUE
              and installer.ini_get(os.path.join(game, "project.godot"), "editor_plugins", "enabled")
              == 'PackedStringArray("res://addons/other/plugin.cfg", "res://addons/handwave_gd/plugin.cfg")' and "release export strips the addon" in out)
        check("init: .handwave/.gdignore, .handwave/ in .gitignore, and every line project.godot had keeps its bytes",
              os.path.isfile(os.path.join(game, ".handwave", ".gdignore")) and ".handwave/" in read_text(os.path.join(game, ".gitignore")).split("\n")
              and all(line in after.split("\n") for line in before.split("\n") if line and not line.startswith("enabled=")))
        code, out = _run(["init", game])
        check("init: a second run changes nothing", code == 0 and read_text(os.path.join(game, "project.godot")) == after)
        code, out = _run(["init"], cwd=game)
        check("init: with no folder named it takes the project you are in, and an addon that is there already is wired in place", code == 0
              and read_text(os.path.join(game, "project.godot")) == after)
        solo = os.path.join(tmp, "sologame")
        dropin.make_uimenu(solo)
        solo_before = read_text(os.path.join(solo, "project.godot"))
        code, out = _run(["init", solo, "--autoload=override", "--scaffold-adapter=solo"])
        check("init --autoload=override: the autoload is in override.cfg (ignored by git), project.godot gets only the adapter's setting, and the note says to turn the plugin on",
              code == 0 and installer.ini_get(os.path.join(solo, "override.cfg"), "autoload", "Handwave") == installer.AUTOLOAD_VALUE
              and "override.cfg" in read_text(os.path.join(solo, ".gitignore")) and "[autoload]" not in read_text(os.path.join(solo, "project.godot"))
              and "[editor_plugins]" not in read_text(os.path.join(solo, "project.godot")) and "the editor plugin is off" in out
              and read_text(os.path.join(solo, "project.godot")).startswith(solo_before.rstrip("\n")))
        check("init --scaffold-adapter: the adapter extends HandwaveAdapter and [handwave] adapter/script names it",
              read_text(os.path.join(solo, "tools", "handwave_solo", "solo_handwave_adapter.gd")).startswith('extends "res://addons/handwave_gd/handwave_adapter.gd"')
              and installer.ini_get(os.path.join(solo, "project.godot"), "handwave", "adapter/script") == '"res://tools/handwave_solo/solo_handwave_adapter.gd"')
        code, out = _run(["init", tmp])
        code2, out2 = _run(["init", game, "--scaffold-adapter=Bad Slug"])
        check("init: a folder that is no Godot project, and a bad slug, are refused with what to do", code != 0 and "no Godot project" in out and code2 != 0 and "slug" in out2)
        ini = os.path.join(tmp, "x.cfg")
        with open(ini, "w", encoding="utf-8", newline="") as f:
            f.write("; a comment\r\n[a]\n\nk=1\nother = kept as it is\n\n\n[b]\nz=9\n")
        installer.ini_set(ini, "a", "k", "2")
        installer.ini_set(ini, "a", "new", "3")
        installer.ini_set(ini, "c", "last", '"x"')
        check("init: an INI key is set in place, a new key ends its section, a new section ends the file, and every other line keeps its bytes",
              read_text(ini) == '; a comment\r\n[a]\n\nk=2\nother = kept as it is\nnew=3\n\n\n[b]\nz=9\n\n[c]\n\nlast="x"\n'
              and not installer.ini_set(ini, "a", "k", "2"))
        code, out = _run(["--profile", game])
        check("--profile: a brief for an agent: the render mode, the player, the levels kept off the shelf, the prop folder, how handwave.gd is wired",
              code == 0 and out.startswith("# handwave.gd project brief: Drop-In FPS") and "Render mode: **3d**" in out and "Player (CharacterBody3D)" in out
              and "`res://levels/level_01.tscn`" in out and "`res://assets/env/props`" in out and "autoload in project.godot, editor plugin on" in out
              and "captures the mouse" in out)
        code, out = _run(["--profile", game, "--json"])
        doc = json.loads(out) if code == 0 else {}
        check("--profile --json: the same brief for a program, read in under 200 ms", doc.get("render", {}).get("mode") == "3d" and doc.get("ms", 999) < 200
              and doc.get("catalog", {}).get("actor_roots") == ["res://entities"] and isinstance(doc.get("suggest"), list))
        raw = os.path.join(tmp, "rawgame")
        dropin.make_plat2d(raw)
        code, out = _run(["--profile", raw])
        check("--profile: a project handwave.gd is not in yet is told to run init; a folder that is no project fails", code == 0 and "handwave.py init" in out
              and "Render mode: **2d**" in out and _run(["--profile", tmp])[0] == 1)
        check("sniff: a level, a UI screen, an effect, an actor, a light prop and a prop are told apart by a scene's text, as the runtime's catalog does",
              [brief.sniff_tscn(t)["kind"] for t in (dropin.LEVEL_3D, '[node name="M" type="Control"]\n', '[node name="S" type="GPUParticles3D"]\n',
                                                     '[node name="G" type="CharacterBody3D"]\n', dropin.box_scene("L", "Node3D", (1, 1, 1), 0, '\n[node name="Glow" type="OmniLight3D" parent="."]\n'),
                                                     dropin.box_scene("T", "StaticBody3D", (1, 1, 1), 0))] == ["level", "ui", "vfx", "actor", "light_prop", "prop"])
        gate_passed, gate_failed, _kept = dropin.run()
        check("dropin: three projects with no adapter (3D FPS, 2D platformer, UI menu) are wired by init and pass every check that needs no engine"
              + (": " + "; ".join(gate_failed) if gate_failed else ""), gate_passed >= 24 and not gate_failed)
        code, out = _run(["dropin"])
        check("dropin: the verb prints HANDWAVE_DROPIN PASS n/n and says the engine checks were skipped", code == 0 and "HANDWAVE_DROPIN PASS 24/24" in out and "--godot" in out)
        # --- v0.5: the Live Agent Mirror (state, wires, propose, proposals), init --mcp, the promote scope
        m = os.path.join(tmp, "mirror")
        code, out = _run(["--dir", m, "state"])
        check("state: with no game it exits non-zero and says to start the game and press F2; nothing is written, not even the folder",
              code == 1 and out.startswith("STATE none: no game is running") and "F2" in out and not os.path.exists(m))
        state = {"version": 1, "rev": 9, "written": "2026-11-18T10:00:00", "pid": os.getpid(), "running": True, "scene": {"key": "Main", "place": "inn", "file": "res://main.tscn"},
                 "camera": {"pos": [0.0, 2.0, 5.0], "rot_deg": [-20.0, 0.0, 0.0], "projection": "perspective", "fov": 45.0, "size": 1.0, "stage": True},
                 "mode": {"open": True, "stage": True, "tool": "wire", "placing_waypoints": False, "picking_target": True, "view": "3d"},
                 "locked": {"key": "zone:Door@1.00,0.00,1.00", "class": "Area3D", "name": "Door", "pos": [1.0, 0.0, 1.0], "light": {"total": 0.42, "verdict": "WEAK"},
                            "behaviors": {"role": "door", "id": "cellar", "event": "open", "target": "Hatch", "once": True}, "patched": True,
                            "scope": "res://main.tscn, wherever it is loaded"},
                 "hover": None, "patch": {"rev": 3, "entries": 2, "orphans": 0}, "pins": [3, 5],
                 "zones": [{"key": "zone:Door@1.00,0.00,1.00", "name": "Door", "kind": "box", "size": [1.0, 2.0, 1.0],
                            "behaviors": {"role": "door", "id": "cellar", "event": "open", "target": "Hatch", "once": True}, "waypoints": [], "target_ok": True},
                           {"key": "zone:Plate@3.00,0.00,1.00", "name": "Plate", "kind": "sphere", "radius": 1.5, "behaviors": {"role": "trigger", "target": "vault"},
                            "waypoints": [[1.0, 0.0, 1.0], [2.0, 0.0, 1.0]], "target_ok": False}],
                 "proposals": [{"id": "p1", "state": "shown"}]}
        patch.write(mirror.state_path(m), state)
        code, out = _run(["--dir", m, "state"])
        check("state: the live state as labelled lines: scene, mode, camera, the locked target with its light, behaviour and scope, the patch, pins, zones, proposals",
              code == 0 and "STATE rev 9" in out and out.splitlines()[0].endswith("LIVE") and "SCENE Main (inn)  res://main.tscn" in out
              and "MODE open=true stage=true tool=wire placing_waypoints=false picking_target=true" in out and "CAMERA pos 0,2,5 rot_deg -20,0,0 fov 45.0 stage=true" in out
              and "LOCKED zone:Door@1.00,0.00,1.00  Area3D Door  pos 1,0,1  light 0.42 WEAK" in out and "scope: res://main.tscn, wherever it is loaded" in out
              and "HOVER none" in out and "PATCH rev 3: 2 entries here, 0 orphans" in out and "PINS open: #3, #5" in out and "ZONES 2" in out and "PROPOSALS p1 shown" in out)
        code, out = _run(["--dir", m, "state", "--json"])
        check("state --json: {state, live, stale, why} for a program, and the state fits its schema", code == 0 and json.loads(out)["live"] is True
              and json.loads(out)["state"]["rev"] == 9 and schema_errors(state, load_schema("live_state")) == [])
        tracking = dict(state, mode=dict(state["mode"], open=False), scene={"key": "Main", "room": "west"},
                        tracking={"pos": [1, 0, 2], "facing": [0, 0, -1], "velocity": [2, 0, 0]},
                        beacon={"label": "QA #3", "pin": 3, "pos": [4, 0, 2], "distance_m": 3}, zones=[], proposals=[])
        patch.write(mirror.state_path(m), tracking)
        code, out = _run(["--dir", m, "state"])
        check("state: opt-in tracking is live while closed, with the player's pose, room and beacon but no wire scan",
              code == 0 and "LIVE" in out and "TRACK pos 1,0,2 facing 0,0,-1 velocity 2,0,0  room west" in out
              and "BEACON QA #3  pos 4,0,2  3 m" in out and "ZONES" not in out and not mirror.wires(m)["live"]
              and not schema_errors(tracking, load_schema("live_state"))
              and bool(schema_errors(dict(tracking, tracking={"pos": [1, 2]}), load_schema("live_state"))))
        patch.write(mirror.state_path(m), dict(tracking, running=False))
        check("state: tracking ends with the game", mirror.load_state(m)["stale"])
        patch.write(mirror.state_path(m), dict(state, running=False))
        code, out = _run(["--dir", m, "state"])
        check("state: the last state of a game that left is marked STALE with the reason, and still printed", code == 0 and "STALE: the game left at 2026-11-18T10:00:00" in out
              and "SCENE Main" in out)
        patch.write(mirror.state_path(m), state)
        code, out = _run(["--dir", m, "wires"])
        check("wires: each wired node as When -> Action -> Target; a target the game found is ok, one it did not is MISSING, and the count of broken ones ends the list",
              code == 0 and "WIRE Door (Main zone:Door@1.00,0.00,1.00, box, from the game)" in out
              and "When the door is used (once) -> Open -> Target Hatch   [target ok]" in out
              and "When the player enters -> Choose an action -> Target vault   [MISSING TARGET: no node has that id, name or key]   path 2" in out and "BROKEN 1" in out)
        held = json.loads(json.dumps(state))
        held["zones"][0].update({"target_status": "metadata_only", "target_reason": "Hatch has no 'open' action"})
        held["zones"][1].update({"behaviors": {"role": "trigger", "event": "turn_off", "target": "Lamp"}, "target_ok": True, "target_status": "compatible", "target_reason": ""})
        patch.write(mirror.state_path(m), held)
        code, out = _run(["--dir", m, "wires"])
        code2, out2 = _run(["--dir", m, "wires", "--json"])
        check("wires: a target the game has that cannot take the action is METADATA ONLY with the game's reason, never ok; one that can is ok; the state with both fields fits its schema",
              code == 0 and "When the door is used (once) -> Open -> Target Hatch   [METADATA ONLY: Hatch has no 'open' action]" in out and "Target Hatch   [target ok]" not in out
              and "When the player enters -> Turn off -> Target Lamp   [target ok]" in out and "BROKEN" not in out
              and [(r["status"], r["reason"]) for r in json.loads(out2)["wires"]] == [("metadata", "Hatch has no 'open' action"), ("ok", "")]
              and schema_errors(held, load_schema("live_state")) == [])
        patch.write(mirror.state_path(m), state)
        _run(["--dir", m, "wire", "Cellar", "prop:Lever@0.00,0.00,0.00", "role=interact", "action=pull", "target=gate"])
        _run(["--dir", m, "add-zone", "Cellar", "box", "3", "0", "0", "role=door", "id=gate"])
        code, out = _run(["--dir", m, "wires", "Cellar"])
        code2, out2 = _run(["--dir", m, "wires", "--json"])
        rows = json.loads(out2)["wires"] if code2 == 0 else []
        check("wires <scene>: a scene the game is not in comes from the patch; a target that is another entry's id is ok; `wire ... action=` writes the patch's `event`; --json has every row of the game and the patch",
              code == 0 and "WIRE prop:Lever@0.00,0.00,0.00 (Cellar prop:Lever@0.00,0.00,0.00, node, from the patch)" in out
              and "When the player interacts -> Pull -> Target gate   [target ok]" in out and "WIRE gate (Cellar add:a1, box, from the patch)" in out
              and "from the game" not in out and len(rows) == 4 and {r["source"] for r in rows} == {"game", "patch"}
              and load(m)["scenes"]["Cellar"]["set"]["prop:Lever@0.00,0.00,0.00"]["behaviors"] == {"role": "interact", "event": "pull", "target": "gate"})
        code, out = _run(["--dir", os.path.join(tmp, "nowires"), "wires"])
        check("wires: with no game and no patch it says so and writes nothing", code == 0 and "NOTE  no game is running" in out and "no wires" in out
              and not os.path.exists(os.path.join(tmp, "nowires")))
        section = {"set": {"prop:Bench@1.20,0.00,-3.40": {"pos": [2.1, 0.0, -3.4]}}, "add": [{"cat": "light", "pos": [4.2, 1.9, -2.7], "energy": 2.2, "range": 5.0}]}
        patch_rev = load(m)["rev"]
        code, out = _run(["--dir", m, "--by", "helper", "propose", "Main", "--note", "A warm light, and the bench out of the doorway", "--pin", "3", "--patch", json.dumps(section)])
        doc = load(m, mirror.PROPOSALS_FILE)
        check("propose: a pending proposal with its id, by, note, scene, pin and patch goes into proposals.json (rev 1); the live patch is not touched",
              code == 0 and out.startswith("PROPOSE p1 Main: set 1, add 1") and "Accept, Tweak and Dismiss" in out and doc["rev"] == 1
              and doc["proposals"] == [dict(doc["proposals"][0], id="p1", by="helper", note="A warm light, and the bench out of the doorway", scene="Main", pin=3,
                                            status="pending", patch=section)] and load(m)["rev"] == patch_rev and schema_errors(doc, load_schema("proposals")) == [])
        with open(os.path.join(tmp, "section.json"), "w", encoding="utf-8") as f:
            json.dump({"env": {"ambient_energy": 0.4}}, f)
        code, out = _run(["--dir", m, "propose", "Main", "--note", "from a file", "--patch", "@" + os.path.join(tmp, "section.json")])
        scratch = os.path.join(tmp, "scratch")
        _run(["--dir", scratch, "set", "Main", "light:BarLamp@-1.82,1.38,-2.35", "energy=3"])
        _run(["--dir", scratch, "add-zone", "Main", "sphere", "1", "0", "1", "radius=2", "role=trigger", "target=Hatch"])
        code2, out2 = _run(["--dir", m, "propose", "Main", "--note", "built with the live verbs", "--from-dir", scratch])
        doc = load(m, mirror.PROPOSALS_FILE)
        check("propose: --patch @file and --from-dir (a scene built with the live verbs in a scratch folder) give p2 and p3",
              code == 0 and "PROPOSE p2" in out and code2 == 0 and "PROPOSE p3 Main: set 1, add 1, swap 0, env 0, zones 1, behaviors 1" in out2
              and doc["proposals"][2]["patch"]["add"][0]["behaviors"] == {"role": "trigger", "target": "Hatch"} and doc["rev"] == 3)
        code, out = _run(["--dir", m, "propose", "Main", "--note", "bad", "--patch", '{"add": [{"cat": "light"}]}'])
        code2, out2 = _run(["--dir", m, "propose", "Main", "--note", "bad", "--patch", "{not json"])
        code3, out3 = _run(["--dir", m, "propose", "Main", "--note", "bad", "--from-dir", scratch + "_none"])
        code4, out4 = _run(["--dir", m, "propose", "Main", "--note", "bad", "--patch", "{}"])
        check("propose: a patch that does not fit the schema, text that is not JSON, a folder with no such scene and an empty patch are refused with what to do; nothing is written",
              code != 0 and "missing 'pos'" in out and code2 != 0 and "as JSON" in out2 and code3 != 0 and "Build the change there first" in out3
              and code4 != 0 and "empty" in out4 and load(m, mirror.PROPOSALS_FILE)["rev"] == 3)
        doc = load(m, mirror.PROPOSALS_FILE)
        doc["proposals"][0].update(status="accepted", decided="2026-11-18T10:05:00")  # as the game writes it when the person presses Accept
        doc["rev"] += 1
        patch.write(mirror.proposals_path(m), doc)
        code, out = _run(["--dir", m, "proposals"])
        code2, out2 = _run(["--dir", m, "proposals", "--pending"])
        check("proposals: each proposal with what the person did; --pending leaves the decided ones out", code == 0 and "p1 accepted  Main  by helper  pin #3" in out
              and "decided 2026-11-18T10:05:00" in out and "p2 pending" in out and code2 == 0 and "p1 " not in out2 and "p3 pending" in out2)
        code, out = _run(["--dir", m, "proposals", "withdraw", "p2"])
        code2, out2 = _run(["--dir", m, "proposals", "withdraw", "p1"])
        code3, out3 = _run(["--dir", m, "proposals", "withdraw", "p9"])
        doc = load(m, mirror.PROPOSALS_FILE)
        check("proposals withdraw: a pending one is withdrawn (rev + 1); a decided one and an unknown id are refused", code == 0 and out.strip() == "WITHDRAW p2"
              and doc["proposals"][1]["status"] == "withdrawn" and doc["rev"] == 5 and code2 != 0 and "only a pending one" in out2 and code3 != 0 and "there are: p1, p2, p3" in out3)
        code, out = _run(["--dir", m, "proposals", "--json"])
        check("proposals --json: the file", code == 0 and json.loads(out)["rev"] == 5)
        code, out = _run(["--dir", m, "validate"])
        check("validate: live_state.json and proposals.json are checked against their schemas", code == 0 and "live_state.json  (live_state.schema.json)" in out
              and "proposals.json  (proposals.schema.json)" in out and "FAIL" not in out)
        patch.write(mirror.proposals_path(m), dict(doc, proposals=[{"id": "p1"}]))
        code, out = _run(["--dir", m, "validate"])
        check("validate: a proposal with no scene, status and patch fails", code == 1 and "missing 'patch'" in out)
        frozen = os.path.join(tmp, "frozen")
        _run(["--dir", frozen, "set", "Main", "k@0,0,0", "energy=1"])
        patch.write(mirror.state_path(frozen), state)
        patch.write(mirror.proposals_path(frozen), {"version": 1, "rev": 1, "proposals": []})
        listing = sorted(os.listdir(frozen))
        stamps = {n: os.path.getmtime(os.path.join(frozen, n)) for n in listing}
        for verb in (["state"], ["wires"], ["proposals"], ["proposals", "--pending"], ["state", "--json"]):
            _run(["--dir", frozen] + verb)
        check("read-only: state, wires and proposals (the list) write nothing, not even a lock file",
              sorted(os.listdir(frozen)) == listing and all(os.path.getmtime(os.path.join(frozen, n)) == stamps[n] for n in listing))
        check("sentence: When -> Action -> Target from a behaviour: the role says when, the action (the patch's `event`) says what, as words; with none a role that needs one asks for it "
              "and any other says itself; a trigger's old \"enter\" is no action; no target is itself",
              mirror.sentence({"role": "loot", "id": "chest_3"}) == "When it is looted -> Loot chest_3 -> Target itself"
              and mirror.sentence({}) == "When it fires -> Nothing yet -> Target itself"
              and mirror.sentence({"role": "custom", "event": "ring", "target": "bell", "once": True}) == "When it fires (once) -> Ring -> Target bell"
              and mirror.sentence({"role": "trigger", "event": "turn_off", "target": "Lantern"}) == "When the player enters -> Turn off -> Target Lantern"
              and mirror.sentence({"role": "trigger", "event": "enter", "target": "Table"}) == "When the player enters -> Choose an action -> Target Table"
              and mirror.sentence({"role": "door", "id": "gate"}) == "When the door is used -> Door gate -> Target itself")
        ms = os.path.join(tmp, "merge")
        said = patch.merge_section(patch.section({"scenes": {}}, "Main"), {"set": {"k@0,0,0": {"energy": 1.0}}})
        with redirect_stdout(io.StringIO()):
            patch.apply_ops(ms, "Main", "t", {"add": [{"cat": "light", "pos": [0.0, 1.0, 0.0]}]})
            patch.apply_ops(ms, "Main", "t", {"set": {"add:a1": {"energy": 4.0}, "a1": {"range": 7.0}}, "add": [{"cat": "light", "pos": [1.0, 1.0, 0.0]}], "swap": {"p@1,0,0": "res://x.glb"},
                                              "env": {"sun_energy": 0.5}})
        sec = load(ms)["scenes"]["Main"]
        try:
            with redirect_stdout(io.StringIO()):
                patch.apply_ops(ms, "Main", "t", {"set": {"add:a9": {"energy": 1.0}}})
            refused = False
        except ValueError:
            refused = True
        check("merge: a section joins the patch as the game's Accept does: a set on an add's id joins that add, a new add gets the next id, swap and env join; an add id "
              "the scene has not is refused and nothing is written", said == ["SET k@0,0,0: energy"] and sec["add"][0] == {"cat": "light", "pos": [0.0, 1.0, 0.0], "id": "a1", "energy": 4.0, "range": 7.0}
              and sec["add"][1]["id"] == "a2" and sec["set"] == {} and sec["swap"] == {"p@1,0,0": "res://x.glb"} and sec["env"] == {"sun_energy": 0.5} and refused and load(ms)["rev"] == 2)
        sp = os.path.join(tmp, "scope")
        with open(main_tscn, "w", encoding="utf-8", newline="") as f:
            f.write(FIXTURE_SCENE)
        lamp = "light:BarLamp@-1.82,1.38,-2.35"
        _run(["--dir", sp, "set", "Main", lamp, "energy=3.1"])
        _run(["--dir", sp, "add-light", "Main", "0", "2", "0"])
        _run(["--dir", sp, "delete", "Yard", "batch:boxes@0.00,0.00,0.00#14"])
        code, out = _run(["--dir", sp, "promote", "--repo", repo])
        check("promote: every entry has a SCOPE line in plain words: a scene file wherever it is loaded, a new node there, one piece of a batch",
              code == 0 and f"  SCOPE {lamp}: Changes levels/main.tscn wherever it is loaded" in out and "  SCOPE add:a1: Adds a node to levels/main.tscn, wherever it is loaded" in out
              and "  SCOPE batch:boxes@0.00,0.00,0.00#14: Changes batch piece #14 only" in out and read_text(main_tscn) == FIXTURE_SCENE)
        mg = os.path.join(tmp, "mcpgame")
        dropin.make_uimenu(mg)
        code, out = _run(["init", mg])
        bare = not os.path.exists(os.path.join(mg, ".mcp.json"))
        with open(os.path.join(mg, ".mcp.json"), "w", encoding="utf-8") as f:
            json.dump({"mcpServers": {"other": {"command": "x"}}, "kept": 1}, f)
        code2, out2 = _run(["init", mg, "--mcp"])
        doc = json.loads(read_text(os.path.join(mg, ".mcp.json")))
        once = read_text(os.path.join(mg, ".mcp.json"))
        code3, out3 = _run(["init", mg, "--mcp"])
        check("init --mcp: opt-in: no .mcp.json without the flag; with it the handwave server (python3, the server's path, $HANDWAVE_OUT) joins the project's own servers, "
              "and a second run changes nothing", code == 0 and bare and code2 == 0 and "mcp: the handwave server in .mcp.json" in out2
              and doc == {"mcpServers": {"other": {"command": "x"}, "handwave": {"command": "python3", "args": ["addons/handwave_gd/mcp/server.py"], "env": {"HANDWAVE_OUT": ".handwave"}}},
                          "kept": 1} and code3 == 0 and "already" in out3 and read_text(os.path.join(mg, ".mcp.json")) == once
              and os.path.isfile(os.path.join(mg, "addons", "handwave_gd", "mcp", "server.py")))
        with open(os.path.join(mg, ".mcp.json"), "w", encoding="utf-8") as f:
            f.write("{broken")
        code, out = _run(["init", mg, "--mcp"])
        check("init --mcp: a .mcp.json that is not JSON is left as it is, and the error says to fix or remove it", code != 0 and "is not JSON" in out
              and read_text(os.path.join(mg, ".mcp.json")) == "{broken")
        ag = os.path.join(tmp, "agentsgame")
        ag_out = os.path.join(tmp, "agents_out")
        dropin.make_uimenu(ag)
        os.makedirs(os.path.join(ag, "tools", "handwave_ag"))
        os.makedirs(ag_out)
        with open(os.path.join(ag, "tools", "handwave_ag", "ag_handwave_adapter.gd"), "w", encoding="utf-8") as f:
            f.write(f'extends "res://addons/handwave_gd/handwave_adapter.gd"\nconst OUT_DIR := "{ag_out}"\n')
        code, out = _run(["init", ag, "--agents"])
        ag_mcp = json.loads(read_text(os.path.join(ag, ".mcp.json")))
        ag_plg = json.loads(read_text(os.path.join(ag, ".agents", "plugins", "handwave", "mcp_config.json")))
        code2, out2 = _run(["where"], cwd=ag, env={k: v for k, v in os.environ.items() if k not in ("HANDWAVE_OUT", "STAGEHAND_OUT")})
        check("init --agents: writes .mcp.json, .agents/plugins/handwave and .agents/skills/handwave/SKILL.md using the adapter OUT_DIR",
              code == 0 and ag_mcp["mcpServers"]["handwave"]["env"]["HANDWAVE_OUT"] == ag_out
              and ag_plg["mcpServers"]["handwave"]["env"] == {"HANDWAVE_OUT": ag_out, "HANDWAVE_PROJECT": ag}
              and "--project" in ag_plg["mcpServers"]["handwave"]["args"]
              and os.path.isfile(os.path.join(ag, ".agents", "skills", "handwave", "SKILL.md"))
              and code2 == 0 and ag_out in out2)
        # --- v0.6: the editor bridge (editor_state.json, editor_queue.json): a promotion through the open Godot editor
        eg = os.path.join(tmp, "edgame")
        ed = os.path.join(eg, ".handwave")
        os.makedirs(os.path.join(eg, "levels"))
        os.makedirs(os.path.join(eg, "props"))
        open(os.path.join(eg, "project.godot"), "w").close()
        ed_tscn = os.path.join(eg, "levels", "main.tscn")
        with open(ed_tscn, "w", encoding="utf-8") as f:
            f.write(FIXTURE_SCENE.replace('light_energy = 1.2\n', 'light_energy = 1.2\nvisible = false\n'))
        ed_text = read_text(ed_tscn)
        with open(os.path.join(eg, "props", "chest.tscn"), "w", encoding="utf-8") as f:
            f.write('[gd_scene format=3 uid="uid://bchest"]\n\n[node name="Chest" type="Node3D"]\n')
        was, now = tscn.Scene(ed_text), tscn.Scene(ed_text)
        lamp, crate, barrel, sun = "light:BarLamp@-1.82,1.38,-2.35", "prop:crate@2.00,0.00,0.00", "mesh:Barrel@2.00,0.00,1.00", "light:Sun@0.00,5.00,0.00"
        sec = {"set": {crate: {"pos": [3.0, 0.0, 0.5]}, lamp: {"energy": 3.1, "behaviors": {"role": "door", "id": "cellar"}, "waypoints": [[1.0, 0.0, 2.0]]},
                       barrel: {"delete": True}, sun: {"hidden": False}},
               "add": [{"id": "a1", "cat": "light", "pos": [4.2, 1.9, -2.7], "energy": 1.5, "range": 5.0, "color": "#ffb85c"},
                       {"id": "a2", "cat": "zone", "zone": "box", "pos": [1.0, 0.0, 2.0], "zone_size": [2.0, 3.0, 4.0], "behaviors": {"role": "trigger"}},
                       {"id": "a3", "cat": "prop", "asset": "res://props/chest.tscn", "pos": [0.0, 0.0, 0.0]}],
               "swap": {crate: "res://props/chest.tscn"}, "env": {"ambient_energy": 0.3, "sun_energy": 0.7}}
        left = tscn.promote_section(now, sec, eg, say=lambda _line: None)
        ops = editor.ops_between(was, now)
        by = {}
        for op in ops:
            by.setdefault(op["op"], []).append(op)
        sets = {(op["node"], op["prop"]): op for op in by.get("set", [])}
        adds = {op["name"]: op for op in by.get("add", [])}
        check("editor ops: tscn.py's own edit, read section by section: a moved node is one `set transform` that carries its world transform, with no `unset` of what "
              "transform holds; a light value and the two wire metas are sets in the .tscn's own text",
              entry_count(left) == 0 and sets[("Props/Crate", "transform")]["world"] == "Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 3, 0, 0.5)"
              and sets[("Props/Crate", "transform")]["value"] == "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.5, 0, 1)"
              and sets[("Lights/BarLamp", "light_energy")] == {"op": "set", "node": "Lights/BarLamp", "prop": "light_energy", "value": "3.1"}
              and sets[("Lights/BarLamp", "metadata/handwave_behavior")]["value"] == '{"role": "door", "id": "cellar"}'
              and sets[("Lights/BarLamp", "metadata/handwave_waypoints")]["value"] == "[Vector3(1, 0, 2)]")
        check("editor ops: a new light is an `add` under the parent tscn.py chose, with its class and its values; a zone is an Area3D and, under it, a shape whose "
              "resource is `new` (a class and its values, not an id of the file); a prop is an `add` of a scene to instance",
              adds["Light_a1"]["parent"] == "Lights" and adds["Light_a1"]["type"] == "OmniLight3D"
              and {"prop": "light_energy", "value": "1.5"} in adds["Light_a1"]["props"] and adds["Light_a1"]["props"][0]["world"].endswith("4.2, 1.9, -2.7)")
              and adds["Zone_a2"]["type"] == "Area3D" and adds["Shape"]["parent"] == "Zone_a2"
              and {"prop": "shape", "new": {"type": "BoxShape3D", "props": {"size": "Vector3(2, 3, 4)"}}} in adds["Shape"]["props"]
              and adds["chest"]["instance"] == "res://props/chest.tscn" and "type" not in adds["chest"]
              and [op["name"] for op in by["add"]].index("Zone_a2") < [op["name"] for op in by["add"]].index("Shape"))
        check("editor ops: a swap names the scene to instance, a delete is one `remove`, a line that left the file is an `unset`, the ambient energy is an `env` "
              "and the sun's is a set on its node",
              by["swap"] == [{"op": "swap", "node": "Props/Crate", "instance": "res://props/chest.tscn"}] and by["remove"] == [{"op": "remove", "node": "Props/Barrel"}]
              and by["unset"] == [{"op": "unset", "node": "Sun", "prop": "visible"}] and by["env"] == [{"op": "env", "prop": "ambient_light_energy", "value": "0.3"}]
              and sets[("Sun", "light_energy")]["value"] == "0.7")
        check("editor ops: an untouched scene gives none, and every operation fits the queue's schema", editor.ops_between(was, tscn.Scene(ed_text)) == []
              and schema_errors({"version": 1, "rev": 1, "requests": [{"id": "e1", "scene": "res://levels/main.tscn", "expires": 1.0, "ops": ops}]}, load_schema("editor_queue")) == [])
        odd = tscn.Scene(ed_text)
        odd.node("Lights/BarLamp").set("shape", 'SubResource("Environment_abc12")')
        try:
            editor.ops_between(was, odd)
            refused = False
        except ValueError as e:
            refused = "did not make" in str(e)
        check("editor ops: an edit that points at a resource the file already had has no operation: it is refused, not guessed", refused)

        def ed_state(**more):
            doc = {"version": 1, "rev": 1, "written": "2026-11-18T12:00:00", "pid": os.getpid(), "running": True, "godot": "4.7", "project": eg, "active": "res://levels/main.tscn",
                   "scenes": [{"path": "res://levels/main.tscn", "unsaved": False}, {"path": "res://levels/other.tscn", "unsaved": True}],
                   "selection": [{"path": "Props/Crate", "class": "Node3D"}], "playing": False, "acks": []}
            doc.update(more)
            patch.write(editor.state_path(ed), doc)
            return doc

        def ed_plays(answer):
            """A thread that plays the editor: for each new request in the queue, the ack `answer(request)` gives (None: no answer)."""
            stop = threading.Event()

            def loop():
                seen = set()
                while not stop.is_set():
                    for req in patch.read(editor.queue_path(ed), {}).get("requests") or []:
                        if req["id"] in seen:
                            continue
                        seen.add(req["id"])
                        ack = answer(req)
                        if ack is not None:
                            doc = patch.read(editor.state_path(ed), {})
                            doc["acks"] = (doc.get("acks") or []) + [dict({"id": req["id"], "scene": req["scene"], "ops": len(req["ops"])}, **ack)]
                            doc["rev"] = int(doc.get("rev", 0)) + 1
                            patch.write(editor.state_path(ed), doc)
                    time.sleep(0.02)
            threading.Thread(target=loop, daemon=True).start()
            return stop

        _run(["--dir", ed, "set", "Main", lamp, "energy=3.1"])
        code, out = _run(["--dir", ed, "promote", "Main", "--apply", "--repo", eg])
        check("editor: with no editor_state.json promote --apply writes the .tscn on disk, as before", code == 0 and "WROTE levels/main.tscn" in out and "LIVE" not in out
              and "light_energy = 3.1" in read_text(ed_tscn) and not os.path.exists(editor.queue_path(ed)))
        with open(ed_tscn, "w", encoding="utf-8") as f:
            f.write(ed_text)
        state = ed_state()
        check("editor: holds() is true only for a live editor of this project that has the scene open: not a closed one, not one whose process is gone, not another "
              "project's, not a scene it has not open", editor.holds(ed, eg, "levels/main.tscn") and not editor.holds(ed, eg, "levels/cellar.tscn")
              and not editor.holds(ed, proj, "levels/main.tscn"))
        gone = subprocess.Popen([sys.executable, "-c", "pass"])
        gone.wait()
        ed_state(pid=gone.pid)
        dead = editor.holds(ed, eg, "levels/main.tscn") if os.name == "posix" else False
        ed_state(running=False)
        closed = editor.context(ed)
        check("editor: an editor that closed (running false) or whose process is gone is not live, and its state says why", not dead and not editor.holds(ed, eg, "levels/main.tscn")
              and closed["live"] is False and "the editor closed at 2026-11-18T12:00:00" in closed["why"])
        ed_state()
        code, out = _run(["--dir", ed, "state"])
        code2, out2 = _run(["--dir", ed, "state", "--json"])
        ctx = json.loads(out2)["editor"]
        check("state: with an editor open and no game, EDITOR says what it shows: live, the active scene, the open scenes with the unsaved one marked, the selection",
              code == 1 and out.splitlines()[0].startswith("STATE none: no game is running")
              and f"EDITOR live pid {os.getpid()}: active res://levels/main.tscn; open main.tscn, other.tscn*   (* unsaved); selected Props/Crate (Node3D)" in out
              and ctx["live"] is True and ctx["active"] == "res://levels/main.tscn" and ctx["selection"] == [{"path": "Props/Crate", "class": "Node3D"}]
              and ctx["scenes"][1] == {"path": "res://levels/other.tscn", "unsaved": True} and "acks" not in ctx)
        code, out = _run(["--dir", m, "state", "--json"])
        check("state: with no editor the snapshot's `editor` is null", code == 0 and json.loads(out)["editor"] is None)
        code, out = _run(["--dir", ed, "where"])
        check("where: says whether an editor is there", code == 0 and f"editor   live pid {os.getpid()}: active res://levels/main.tscn" in out)
        code, out = _run(["--dir", ed, "validate"])
        check("validate: editor_state.json is checked against its schema", code == 0 and "editor_state.json  (editor_state.schema.json)" in out
              and schema_errors(state, load_schema("editor_state")) == [] and schema_errors(dict(state, acks=[{"id": "e1", "status": "maybe"}]), load_schema("editor_state")) != [])

        # --- HW-6: a moment (Mark moment's pin), and the game's own key in editor_state.json
        hw6 = os.path.join(tmp, "hw6")
        os.makedirs(hw6)
        moment = {"id": 5, "status": "open", "source": "overlay", "kind": "moment", "note": "", "tags": [], "time": "2026-11-23T10:00:00", "scene": {"key": "Main"},
                  "hit": {"class": None, "path": None, "src": None}, "camera": {"position": [1.0, 2.0, 3.0], "basis": [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]], "fov": 70.0},
                  "image": "pins/pin-005.png"}
        patch.write(os.path.join(hw6, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [moment]})
        hud = {"version": 1, "rev": 1, "pid": 0, "running": False, "scenes": [], "acks": [], "hud": "tools"}
        patch.write(editor.state_path(hw6), hud)
        code, out = _run(["--dir", hw6, "pins"])
        check("moment: a pin of Mark moment (no note, nothing pointed at) is listed as one, with its camera for a place; it is the person's, not an agent's",
              code == 0 and "#5 open Main  (a moment: no note yet)" in out and "key   (none: a moment" in out and "hit   camera [1.0, 2.0, 3.0]" in out
              and not patch.is_agent(moment) and "source agent" not in out)
        code, out = _run(["--dir", hw6, "validate"])
        check("moment: it fits annotations.schema.json (kind moment, an empty note, a hit that names nothing); another kind does not",
              code == 0 and schema_errors({"version": 1, "rev": 1, "pins": [moment]}, load_schema("annotations")) == []
              and schema_errors({"version": 1, "rev": 1, "pins": [dict(moment, kind="selfie")]}, load_schema("annotations")) != [])
        code, out = _run(["--dir", hw6, "state", "--json"])
        check("hud: editor_state.json as the game alone wrote it (pid 0, not running, `hud` tools) fits its schema, is no editor to `state`, and `hud` is playtest or tools only",
              json.loads(out)["editor"] is None and editor.load(hw6) is None and schema_errors(hud, load_schema("editor_state")) == []
              and schema_errors(dict(hud, hud="loud"), load_schema("editor_state")) != []
              and editor.load(ed) is not None and schema_errors(dict(state, hud="playtest"), load_schema("editor_state")) == [])

        code, out = _run(["--dir", ed, "promote", "Main", "--repo", eg])
        check("editor: a dry run of a scene the editor holds says --apply will go through the editor, and writes nothing: no queue, no lock",
              code == 0 and "DRY RUN: nothing written. The open Godot editor has levels/main.tscn: --apply sends this edit there, as one undo step" in out
              and not os.path.exists(editor.queue_path(ed)) and not any(n.endswith((".lock", ".tmp")) for n in os.listdir(ed)))
        got = []
        stop = ed_plays(lambda req: got.append(req) or {"status": "applied", "saved": True, "unsaved_before": False, "message": ""})
        code, out = _run(["--dir", ed, "promote", "Main", "--apply", "--clear", "--repo", eg])
        stop.set()
        check("editor: promote --apply of a scene the editor holds is sent to the editor and not written under it: LIVE, one undo step; saved there, it counts as "
              "written, and --clear drops the scene from the patch", code == 0
              and "LIVE  levels/main.tscn: Applied live in open Godot Editor (Ctrl+Z undoable): 1 operation, one undo step" in out
              and "WROTE levels/main.tscn   (saved by the editor" in out and read_text(ed_tscn) == ed_text and "Main" not in load(ed)["scenes"])
        check("editor: the request names the scene by its res:// path, holds the operations, who sent it and the time after which it must not be applied",
              len(got) == 1 and got[0]["scene"] == "res://levels/main.tscn" and got[0]["note"] == "promote Main"
              and got[0]["ops"] == [{"op": "set", "node": "Lights/BarLamp", "prop": "light_energy", "value": "3.1"}]
              and 0.0 < got[0]["expires"] - time.time() <= editor.WAIT_S and schema_errors(load(ed, editor.QUEUE_FILE), load_schema("editor_queue")) == [])
        _run(["--dir", ed, "set", "Main", lamp, "energy=3.1"])
        stop = ed_plays(lambda req: {"status": "applied", "saved": False, "unsaved_before": True, "message": ""})
        code, out = _run(["--dir", ed, "promote", "Main", "--apply", "--clear", "--repo", eg])
        stop.set()
        check("editor: a scene that had unsaved edits in the editor is applied and left unsaved: promote says the file is as it was, does not clear the patch, and "
              "the next step is to save in the editor", code == 0 and "LIVE  levels/main.tscn" in out and "levels/main.tscn is NOT saved: the scene already had unsaved edits" in out
              and "WROTE" not in out and "NOT CLEARED: levels/main.tscn is not saved in the editor yet" in out
              and "THEN save the scene in the editor (Ctrl+S), reload it in the game" in out and "Main" in load(ed)["scenes"] and read_text(ed_tscn) == ed_text)
        stop = ed_plays(lambda req: {"status": "refused", "message": "operation 1 (set): no node Lights/BarLamp in the open scene"})
        code, out = _run(["--dir", ed, "promote", "Main", "--apply", "--repo", eg])
        stop.set()
        check("editor: a refusal is a non-zero exit with the editor's reason and what to do next, and nothing is written there or on disk: never a silent fall back",
              code == 1 and "STOP  levels/main.tscn is open in the Godot editor, and the editor refused the edit: operation 1 (set): no node Lights/BarLamp" in out
              and "Nothing was written" in out and "--no-editor" in out and "WROTE" not in out and "LIVE" not in out and read_text(ed_tscn) == ed_text)
        waits = (editor.WAIT_S, editor.GRACE_S)
        editor.WAIT_S, editor.GRACE_S = 0.3, 0.2
        began = time.time()
        code, out = _run(["--dir", ed, "promote", "Main", "--apply", "--repo", eg])
        check("editor: an editor that gives no answer by the request's own deadline is an error, not a wait for ever and not a write on disk",
              code == 1 and "the editor gave no answer: the editor did not answer within 0.3 s" in out and read_text(ed_tscn) == ed_text and time.time() - began < 5.0)
        time.sleep(0.35)
        late = editor.request(ed, "res://levels/main.tscn", [], "t", wait=0.3)
        editor.WAIT_S, editor.GRACE_S = waits
        queue = load(ed, editor.QUEUE_FILE)
        check("editor: a request whose time is up leaves the queue at the next write (the one that got no answer is gone, the three whose time is not up are "
              "there), so the queue does not grow; an id is never given out twice; the rev goes up",
              late["status"] == "timeout" and [r["id"] for r in queue["requests"]][-1] == late["id"] and len(queue["requests"]) == 4
              and all(r["expires"] > time.time() for r in queue["requests"][:3]) and queue["rev"] == 5 and len({r["id"] for r in queue["requests"]}) == 4)
        code, out = _run(["--dir", ed, "promote", "Main", "--apply", "--no-editor", "--repo", eg])
        check("editor: --no-editor writes the .tscn on disk even though the editor holds the scene, and sends nothing", code == 0 and "WROTE levels/main.tscn" in out
              and "LIVE" not in out and "light_energy = 3.1" in read_text(ed_tscn) and load(ed, editor.QUEUE_FILE)["rev"] == 5)
        code, out = _run(["--dir", ed, "validate"])
        check("validate: editor_queue.json is checked against its schema", code == 0 and "editor_queue.json  (editor_queue.schema.json)" in out)

        # --- v0.6.2: view-pin
        vp = os.path.join(tmp, "viewpin")
        floor = {"id": 4, "status": "open", "note": "a floor", "tags": [], "scene": {"key": "Town", "room": "inn", "file": ""}, "hit": {"path": None, "src": None, "position": [0, 0, 0]}}
        patch.write(os.path.join(vp, patch.PINS_FILE), {"version": 1, "rev": 7, "pins": [FIXTURE_PIN, floor]})
        pins_text = read_text(os.path.join(vp, patch.PINS_FILE))
        now = time.time()
        code, out = _run(["--dir", vp, "view-pin", "3"])
        doc = load(vp, mirror.VIEW_FILE) if os.path.exists(mirror.view_pin_path(vp)) else {}
        check("view-pin: view_pin.json is written whole: version 1, rev 1, the pin's id, the pin as annotations.json holds it, and the time after which no game goes to it "
              "(30 s); the lines say what a running game does and how to start one; no lock or .tmp is left",
              code == 0 and "VIEW pin #3 Main: view_pin.json rev 1, for 30 s" in out and out.count("THEN ") == 2 and "godot --path . res://levels/main.tscn -- --handwave" in out
              and doc.get("version") == 1 and doc.get("rev") == 1 and doc.get("id") == 3 and doc.get("pin") == FIXTURE_PIN and 29.0 < doc.get("expires", 0) - now < 32.0
              and schema_errors(doc, load_schema("view_pin")) == [] and not [n for n in os.listdir(vp) if n.endswith((".lock", ".tmp"))])
        now = time.time()
        code, out = _run(["--dir", vp, "view-pin", "#4", "--ttl", "5", "--json"])
        doc = load(vp, mirror.VIEW_FILE)
        check("view-pin: the rev goes up by one, #<id> names a pin too, --ttl is the request's own time and --json prints the file",
              code == 0 and json.loads(out) == doc and doc["rev"] == 2 and doc["id"] == 4 and doc["pin"] == floor and 4.0 < doc["expires"] - now < 7.0)
        code, out = _run(["--dir", vp, "view-pin", "99"])
        check("view-pin: a pin the folder has not is refused with the pins there are; nothing is written, and view-pin writes no other file",
              code != 0 and "no pin '99'" in out and "#3, #4" in out and load(vp, mirror.VIEW_FILE)["rev"] == 2
              and read_text(os.path.join(vp, patch.PINS_FILE)) == pins_text and sorted(os.listdir(vp)) == [patch.PINS_FILE, mirror.VIEW_FILE])
        code, out = _run(["--dir", vp, "validate"])
        patch.write(mirror.view_pin_path(vp), {"version": 1, "rev": 0, "id": 3, "expires": "soon", "by": "x"})
        code2, out2 = _run(["--dir", vp, "validate"])
        check("validate: view_pin.json is checked against its schema; a rev under 1, a time that is no number, a missing pin and a field it has not are named",
              code == 0 and "view_pin.json  (view_pin.schema.json)" in out and "FAIL" not in out and code2 == 1 and "$.rev" in out2 and "$.expires" in out2
              and "missing 'pin'" in out2 and "unknown field 'by'" in out2)
        game_side = read_text(os.path.join(ADDON, "handwave_pins.gd"))
        check("view-pin: the game's side names the same file, the same 30 s and the same fields (handwave_pins.gd's write_view_pin, for the editor's panel)",
              f'const VIEW_FILE := "{mirror.VIEW_FILE}"' in game_side and f"const VIEW_TTL_S := {mirror.VIEW_TTL_S}" in game_side
              and all(f'"{k}":' in game_side.split("static func write_view_pin")[1].split("\n\n")[0] for k in ("version", "rev", "id", "written", "expires", "pin")))
        manifest = load_schema_file("manifest.schema.json") if os.path.isdir(schema_dir) else {}
        check("manifest: editor_scenes (a place to the .tscn View 3D opens for it) fits the manifest's schema, and a value that is no path does not",
              schema_errors({"editor_scenes": {"Town#inn": "res://rooms/inn.tscn", "room:inn": "res://rooms/inn.tscn"}}, manifest) == []
              and schema_errors({"editor_scenes": {"Town": 3}}, manifest) != [])
        check("manifest: wire_recipes (the Behavior drawer's one-click wires: an id, a label, the behaviours it writes, what to click) fit the manifest's schema; one with no id does not",
              schema_errors({"wire_recipes": [{"id": "open_door", "label": "Open a door when I interact", "behaviors": {"role": "interact", "event": "open"}, "pick": "a door",
                                               "preview": "When you interact, it opens {target}.", "refuse": "{target} cannot open."}]}, manifest) == []
              and schema_errors({"wire_recipes": [{"label": "No id"}]}, manifest) != [])

        gate = os.path.join(tmp, "edcheck")
        os.makedirs(gate)
        editor_check.make_project(gate)
        code, out = _run(["editor-check", "--help"])
        check("editor-check: the gate's project has the addon and both plugins on, a scene tscn.py reads, a builder and pins for the panel; the plugin that drives "
              "the editor is in that project only, never in the addon", code == 0 and "--godot" in out
              and installer.ini_get(os.path.join(gate, "project.godot"), "editor_plugins", "enabled")
              == f'PackedStringArray("{installer.PLUGIN}", "res://addons/hw_driver/plugin.cfg")'
              and list(tscn.Scene(read_text(os.path.join(gate, "levels", "main.tscn"))).nodes()) == [".", "WorldEnvironment", "Props", "Props/Crate", "Props/Barrel", "Lights", "Lights/BarLamp", "Cam"]
              and os.path.isfile(os.path.join(gate, "addons", "handwave_gd", "editor", "bridge.gd")) and os.path.isfile(os.path.join(gate, "tools", "build_rooms.gd"))
              and schema_errors(editor_check.PINS, load_schema("annotations")) == [] and schema_errors(editor_check.PINS2, load_schema("annotations")) == [] and not os.path.exists(os.path.join(os.path.dirname(ADDON), "hw_driver")))

        demo_scene = os.path.join(editor_check.DEMO, "demo_main.tscn")  # the launch loop's crate: said in the demo's scene, its adapter and the gate
        if os.path.isfile(demo_scene):
            launch = tscn.Scene(read_text(demo_scene))
            adapter_text = read_text(os.path.join(editor_check.DEMO, "demo_adapter.gd"))
            check("editor-check: the launch loop's FloatingCrate is a node of the demo's scene file where the gate and the demo's adapter say it is (their key finds it there), "
                  "the adapter has the three launch demos and the gate's note, and the gate's driver takes the editor's picture",
                  tscn.find_by_key(launch, editor_check.LAUNCH_KEY) is launch.node("Props/FloatingCrate") and launch.node("Props/FloatingCrate") is not None
                  and editor_check.LAUNCH_KEY == "prop:crate@%.2f,%.2f,%.2f" % tuple(editor_check.LAUNCH_AT) and f'"{editor_check.LAUNCH_KEY}"' in adapter_text
                  and f'const LAUNCH_NOTE := "{editor_check.LAUNCH_NOTE}"' in adapter_text and 'const LAUNCH_DEMOS := ["launch", "launch-export", "launch-fix"]' in adapter_text
                  and '"shot":' in editor_check.DRIVER and '"Props/FloatingCrate"' in editor_check.DRIVER and "HANDWAVE_CHECK_SHOTS" in editor_check.__doc__)

        # --- v0.6: the folder's two setting names
        og = os.path.join(tmp, "outgame")
        os.makedirs(og)
        env_none = {k: v for k, v in os.environ.items() if k not in ("HANDWAVE_OUT", "STAGEHAND_OUT")}
        with open(os.path.join(og, "project.godot"), "w", encoding="utf-8") as f:
            f.write('config_version=5\n\n[handwave]\n\nout_dir=".hw_alias"\n')
        code, out = _run(["where"], cwd=og, env=env_none)
        with open(os.path.join(og, "project.godot"), "w", encoding="utf-8") as f:
            f.write('config_version=5\n\n[handwave]\n\nout_dir=".hw_alias"\noutput/dir="res://.hw_setting"\n')
        code2, out2 = _run(["where"], cwd=og, env=env_none)
        check("folder: `[handwave] out_dir` and `[handwave] output/dir` (ProjectSettings handwave/output/dir) are one setting with two names; output/dir is read first, "
              "as the game and the editor read them", code == 0 and f"folder   {os.path.join(og, '.hw_alias')}" in out and code2 == 0
              and f"folder   {os.path.join(og, '.hw_setting')}" in out2)
        gd = read_text(os.path.join(ADDON, "handwave_adapter.gd")) + read_text(os.path.join(ADDON, "editor", "bridge.gd"))
        check("folder: the game's adapter and the editor's bridge name the same two settings in the same order", gd.count('["handwave/output/dir", "handwave/out_dir"]') == 2)
        plugin = read_text(os.path.join(ADDON, "plugin.gd"))
        check("plugin: the bridge and the panel are loaded by path and only where a person sits at the editor: plugin.gd preloads nothing, so a headless import "
              "parses what it parsed before", "preload(" not in plugin and 'DisplayServer.get_name() == "headless"' in plugin and "if not inert():" in plugin)

        # --- agent pins (add-pin) and proposals that no writer loses
        ap = os.path.join(tmp, "agentpins")
        human = dict(FIXTURE_PIN, id=1, note="the person's own", source="overlay")
        patch.write(os.path.join(ap, patch.PINS_FILE), {"version": 1, "rev": 4, "written": "2026-11-18T10:00:00", "pins": [human, dict(human, id=2, status="done", reply="moved")]})
        patch.write(os.path.join(ap, patch.ARCHIVE_FILE), {"version": 1, "rev": 1, "pins": [dict(human, id=6, status="done", archived="2026-11-18T09:00:00")]})
        code, out = _run(["--dir", ap, "add-pin", "--scene", "Main", "--note", "the lamp over the bar is dark", "--target", "light:BarLamp@-1.82,1.38,-2.35",
                          "--tags", "Bug,Light,Bug", "--severity", "warn", "--diagnostics", '{"fps": 41, "why": "no light reaches"}'])
        doc = load(ap, patch.PINS_FILE)
        pin = doc["pins"][-1]
        check("add-pin: an agent's pin is appended to annotations.json: the next number past the file and the archive, source agent, status open, a UTC time, its severity, "
              "the key as its target and the key's own place, its tags with qa-agent first (the default --by names an agent), its diagnostics; rev + 1, the file fits its schema, "
              "no lock or .tmp is left", code == 0 and f"PIN #7 Main: annotations.json rev 5  [qa-agent] [Bug] [Light] warn  by agent" in out and out.count("THEN ") == 2
              and pin == {"id": 7, "status": "open", "source": "agent", "by": "agent", "severity": "warn", "note": "the lamp over the bar is dark", "tags": ["qa-agent", "Bug", "Light"],
                          "time": pin["time"], "scene": {"key": "Main"}, "hit": {"class": None, "path": None, "src": {"key": "light:BarLamp@-1.82,1.38,-2.35"}, "position": [-1.82, 1.38, -2.35]},
                          "diagnostics": {"fps": 41, "why": "no light reaches"}}
              and re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", pin["time"]) and doc["rev"] == 5 and schema_errors(doc, load_schema("annotations")) == []
              and not [n for n in os.listdir(ap) if n.endswith((".lock", ".tmp"))])
        check("add-pin: the pins the person made are written back as they were read", doc["pins"][:2] == [human, dict(human, id=2, status="done", reply="moved")])
        shot = os.path.join(tmp, "shot.PNG")
        with open(shot, "wb") as f:
            f.write(b"\x89PNG not a real picture")
        with open(os.path.join(tmp, "diag.json"), "w", encoding="utf-8") as f:
            json.dump({"overlap_cm": 12}, f)
        code, out = _run(["--dir", ap, "add-pin", "--by", "tester", "--scene", "Map/plaza", "--room", "inn", "--note", "the minimap covers the health bar", "--pos2d", "40,30",
                          "--screenshot", shot, "--diagnostics", "@" + os.path.join(tmp, "diag.json"), "--json"])
        flat = json.loads(out) if code == 0 else {}
        code2, out2 = _run(["--dir", ap, "--by", "tester", "add-pin", "--scene", "Main", "--note", "a person's script, tagged by hand", "--qa", "--target", "/root/Main/Props/Crate", "--pos", "1,0.5,2",
                            "--severity", "blocker"])
        byhand = load(ap, patch.PINS_FILE)["pins"][-1]
        check("add-pin: --pos2d is a place on the screen, --room the scene's room, --screenshot is copied to pins/pin-NNN.<ext> as the pin's image, --diagnostics @file is read, "
              "--json prints the pin; a --by that names no agent gets no qa-agent tag, and is still source agent",
              code == 0 and flat.get("id") == 8 and flat["hit"] == {"class": None, "path": None, "src": None, "position2d": [40.0, 30.0]} and flat["scene"] == {"key": "Map/plaza", "room": "inn"}
              and flat["image"] == "pins/pin-008.png" and open(os.path.join(ap, "pins", "pin-008.png"), "rb").read() == open(shot, "rb").read() and flat["diagnostics"] == {"overlap_cm": 12}
              and flat["tags"] == [] and flat["by"] == "tester" and flat["source"] == "agent" and patch.is_agent(flat))
        check("add-pin: --qa tags it qa-agent whoever pins; a node path is the target's path, --pos its place; --by is read before the verb and after it",
              code2 == 0 and byhand["id"] == 9 and byhand["tags"] == ["qa-agent"] and byhand["by"] == "tester" and byhand["severity"] == "blocker"
              and byhand["hit"] == {"class": None, "path": "/root/Main/Props/Crate", "src": None, "position": [1.0, 0.5, 2.0]})
        rev = load(ap, patch.PINS_FILE)["rev"]
        refused = [_run(["--dir", ap, "add-pin", "--scene", "Main", "--note", "n"] + more) for more in (
            ["--pos", "1,2"], ["--pos", "1,2,x"], ["--pos", "1,2,3", "--pos2d", "4,5"], ["--severity", "fatal"], ["--diagnostics", "[1, 2]"], ["--diagnostics", "{not json"],
            ["--screenshot", os.path.join(tmp, "no_such.png")])] + [_run(["--dir", ap, "add-pin", "--scene", " ", "--note", "n"]), _run(["--dir", ap, "add-pin", "--scene", "Main"])]
        check("add-pin: two numbers for --pos, a word for a number, both places, an unknown severity, diagnostics that are no object, a picture that is not there, an empty scene "
              "and no note are refused with what to do, and nothing is written", all(c != 0 for c, _ in refused) and "pos takes 3 numbers" in refused[0][1]
              and "not both" in refused[2][1] and "takes a JSON object" in refused[4][1] and "no screenshot at" in refused[6][1] and "Nothing was written" in refused[6][1]
              and "needs a scene" in refused[7][1] and load(ap, patch.PINS_FILE)["rev"] == rev and not os.path.exists(os.path.join(ap, "pins", "pin-010.png")))
        code, out = _run(["--dir", ap, "pins", "--open", "--tag", "qa-agent"])
        code2, out2 = _run(["--dir", ap, "pins", "--source", "agent"])
        code3, out3 = _run(["--dir", ap, "pins", "--source", "overlay"])
        code4, out4 = _run(["--dir", ap, "pins", "--tag", "Nope"])
        check("pins: --tag lists the pins that carry a tag, --source agent an agent's and --source overlay the person's; an agent's pin has a line with who pinned it and how bad it is, "
              "its diagnostics as diag lines, a place on the screen as its hit; a pin the person made has no such line",
              code == 0 and [line.split()[0] for line in out.splitlines() if line.startswith("#")] == ["#7", "#9"] and "     by    agent  severity warn  source agent" in out
              and "     diag  fps 41" in out and "     diag  why no light reaches" in out and [line.split()[0] for line in out2.splitlines() if line.startswith("#")] == ["#7", "#8", "#9"]
              and "     hit   screen [40.0, 30.0]   node -" in out2 and f"     img   {os.path.join(ap, 'pins', 'pin-008.png')}" in out2
              and [line.split()[0] for line in out3.splitlines() if line.startswith("#")] == ["#1", "#2"] and "source agent" not in out3 and code4 == 0 and out4.strip() == "no pins")
        listing = sorted(os.listdir(ap))
        stamps = {n: os.path.getmtime(os.path.join(ap, n)) for n in listing}
        for verb in (["pins", "--tag", "qa-agent"], ["pins", "--source", "agent", "--open"], ["validate"]):
            _run(["--dir", ap] + verb)
        check("read-only: pins with --tag and --source writes nothing, not even a lock file",
              sorted(os.listdir(ap)) == listing and all(os.path.getmtime(os.path.join(ap, n)) == stamps[n] for n in listing))
        code, out = _run(["--dir", ap, "--by", "helper", "resolve-pin", "7", "the", "lamp", "is", "lit"])
        code2, out2 = _run(["--dir", ap, "pins", "resolve", "9", "--reply", "moved the crate"])
        done = {p["id"]: p for p in load(ap, patch.PINS_FILE)["pins"]}
        code3, out3 = _run(["--dir", ap, "pins", "--open", "--source", "agent"])
        code4, out4 = _run(["--dir", ap, "pins", "clear-done"])
        code5, out5 = _run(["--dir", ap, "add-pin", "--scene", "Main", "--note", "after the archive"])
        check("resolve-pin: an agent's pin is resolved as any pin is (resolve-pin, resolve, pins resolve): done, with its reply, off the open list; clear-done archives it, and its number "
              "is not given out again", code == 0 and code2 == 0 and done[7]["status"] == "done" and done[7]["reply"] == "the lamp is lit" and done[7]["resolved_by"] == "helper"
              and done[9]["reply"] == "moved the crate" and done[7]["source"] == "agent" and [line.split()[0] for line in out3.splitlines() if line.startswith("#")] == ["#8"]
              and code4 == 0 and "#2 #7 #9" in out4 and code5 == 0 and "PIN #10 Main" in out5
              and [p["id"] for p in load(ap, patch.PINS_FILE)["pins"]] == [1, 8, 10] and {p["id"] for p in load(ap, patch.ARCHIVE_FILE)["pins"]} == {6, 2, 7, 9})
        game_pins = read_text(os.path.join(ADDON, "handwave_pins.gd"))
        check("agent pins: the game names the same tag and the same severities, tells an agent's pin the same way, and marks its own pins source overlay",
              f'const QA_TAG := "{patch.QA_TAG}"' in game_pins and "const SEVERITIES := [" + ", ".join(f'"{s}"' for s in patch.SEVERITIES) + "]" in game_pins
              and 'str(pin.get("source", "")) == "agent" or' in game_pins and '"source": "overlay"' in game_pins and "func add(pin: Dictionary) -> int:" in game_pins)

        def as_game(path, change):
            """One write as the running game makes it (handwave_pins.gd): <file>.lock as an empty folder, the file read again under it, one change, .tmp, rename."""
            while True:
                try:
                    os.mkdir(path + ".lock")
                    break
                except FileExistsError:
                    time.sleep(0.003)
            try:
                with open(path, encoding="utf-8") as f:
                    doc = json.load(f)
                said = change(doc)
                if said is not False:
                    doc["rev"] = int(doc.get("rev", 0)) + 1
                    with open(path + ".tmp", "w", encoding="utf-8") as f:
                        json.dump(doc, f)
                    os.replace(path + ".tmp", path)
                return said
            finally:
                os.rmdir(path + ".lock")

        def workers(code_text, folder, n):
            """n processes, each a writer of its own: the lock is between processes."""
            return [subprocess.Popen([sys.executable, "-c", "import sys\nsys.path.insert(0, sys.argv[1])\nimport mirror, patch\nd, w = sys.argv[2], sys.argv[3]\n" + code_text,
                                      HERE, folder, str(w)], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE) for w in range(n)]

        both = os.path.join(tmp, "bothpins")
        pins_path = os.path.join(both, patch.PINS_FILE)
        patch.write(pins_path, {"version": 1, "rev": 0, "pins": []})

        def person(i):
            def change(doc):
                doc["pins"].append(dict(FIXTURE_PIN, id=max([p["id"] for p in doc["pins"]] or [0]) + 1, note=f"person {i}", source="overlay"))
            return change
        agents = workers("for i in range(8):\n    patch.add_pin(d, 'Main', f'agent {w}-{i}', 'qa-agent', pos=[int(w), 0, i], severity='warn')\n", both, 4)
        mine = 0
        while mine < 12 or any(p.poll() is None for p in agents):  # the person pins for as long as the agents do
            as_game(pins_path, person(mine))
            mine += 1
            time.sleep(0.002)
        errors = [p.communicate()[1].decode() for p in agents]
        doc = load(both, patch.PINS_FILE)
        notes = sorted(p["note"] for p in doc["pins"])
        check("add-pin beside the game: four agents (each its own process) pin while the game writes the person's pins, the game's lock a folder and the CLI's a file: "
              "every pin of both is in the file, each number once, and the rev counts every write" + (": " + "; ".join(e.strip()[-200:] for e in errors if e.strip()) if any(e.strip() for e in errors) else ""),
              all(p.returncode == 0 for p in agents) and notes == sorted([f"person {i}" for i in range(mine)] + [f"agent {w}-{i}" for w in range(4) for i in range(8)])
              and len({p["id"] for p in doc["pins"]}) == 32 + mine and doc["rev"] == 32 + mine and sum(1 for p in doc["pins"] if patch.is_agent(p)) == 32
              and schema_errors(doc, load_schema("annotations")) == [] and not [n for n in os.listdir(both) if n.endswith((".lock", ".tmp"))])
        os.mkdir(pins_path + ".lock")
        old = time.time() - 30
        os.utime(pins_path + ".lock", (old, old))
        code, out = _run(["--dir", both, "add-pin", "--scene", "Main", "--note", "after a game that died with the lock"])
        check("lock: a stale lock the game left (a folder) is taken over, and the write goes in", code == 0 and f"PIN #{33 + mine}" in out and not os.path.exists(pins_path + ".lock"))

        pr = os.path.join(tmp, "merge")
        sec = {"env": {"sun_energy": 0.5}}
        code, out = _run(["--dir", pr, "--by", "helper", "propose", "Main", "--note", "a warmer sun", "--id", "sun-fix", "--pin", "3", "--patch", json.dumps(sec)])
        _run(["--dir", pr, "propose", "Main", "--note", "another agent's", "--patch", json.dumps({"env": {"ambient_energy": 0.2}})])
        code2, out2 = _run(["--dir", pr, "--by", "helper", "propose", "Main", "--note", "a warmer sun", "--id", "sun-fix", "--pin", "3", "--patch", json.dumps(sec)])
        doc = load(pr, mirror.PROPOSALS_FILE)
        first_time = doc["proposals"][0]["time"]
        check("propose --id: the proposal goes in under its own id; the same call again adds none and writes nothing; an id without --id is still the next p<n>",
              code == 0 and "PROPOSE sun-fix Main" in out and code2 == 0 and "PROPOSE sun-fix Main" in out2 and [p["id"] for p in doc["proposals"]] == ["sun-fix", "p1"] and doc["rev"] == 2
              and doc["proposals"][0]["pin"] == 3 and schema_errors(doc, load_schema("proposals")) == [])
        code, out = _run(["--dir", pr, "--by", "helper", "propose", "Main", "--note", "a warmer sun, less of it", "--id", "sun-fix", "--patch", json.dumps({"env": {"sun_energy": 0.4}})])
        doc = load(pr, mirror.PROPOSALS_FILE)
        check("propose --id: a pending proposal is brought up to date in place (its note, its patch, no pin now), with the time it was first proposed; the other proposal is as it was",
              code == 0 and len(doc["proposals"]) == 2 and doc["rev"] == 3 and doc["proposals"][0]["note"] == "a warmer sun, less of it" and doc["proposals"][0]["patch"] == {"env": {"sun_energy": 0.4}}
              and "pin" not in doc["proposals"][0] and doc["proposals"][0]["time"] == first_time and doc["proposals"][0]["status"] == "pending" and "updated" in doc["proposals"][0]
              and doc["proposals"][1] == dict(doc["proposals"][1], id="p1", note="another agent's", status="pending", patch={"env": {"ambient_energy": 0.2}}))

        def decide(ident, status):
            def change(doc):
                found = next((p for p in doc["proposals"] if p["id"] == ident and p["status"] == "pending"), None)
                if found is None:
                    return False
                found.update(status=status, decided="2026-11-18T10:05:00")
            return change
        as_game(mirror.proposals_path(pr), decide("sun-fix", "dismissed"))
        as_game(mirror.proposals_path(pr), decide("p1", "accepted"))
        was = read_text(mirror.proposals_path(pr))
        code, out = _run(["--dir", pr, "propose", "Main", "--note", "again", "--id", "sun-fix", "--patch", json.dumps(sec)])
        code2, out2 = _run(["--dir", pr, "propose", "Main", "--note", "again", "--id", "p1", "--patch", json.dumps(sec)])
        code3, out3 = _run(["--dir", pr, "propose", "Main", "--note", "bad id", "--id", "a b", "--patch", json.dumps(sec)])
        check("propose --id: a proposal the person dismissed or accepted is not made pending again: the call is refused with its status and what to do, and the file is as it was; "
              "an id with a space is refused", code != 0 and "proposal sun-fix is dismissed (decided 2026-11-18T10:05:00)" in out and "--force" in out and code2 != 0
              and "proposal p1 is accepted" in out2 and code3 != 0 and "a proposal's id is" in out3 and read_text(mirror.proposals_path(pr)) == was)
        code, out = _run(["--dir", pr, "--by", "helper", "propose", "Main", "--note", "the person asked to see it again", "--id", "sun-fix", "--force", "--patch", json.dumps(sec)])
        doc = load(pr, mirror.PROPOSALS_FILE)
        check("propose --id --force: the dismissed proposal is pending again and says what it was; the accepted one keeps its status, its time and who proposed it",
              code == 0 and doc["proposals"][0]["status"] == "pending" and doc["proposals"][0]["was"] == "dismissed" and "revived" in doc["proposals"][0] and "decided" not in doc["proposals"][0]
              and doc["proposals"][0]["note"] == "the person asked to see it again" and doc["proposals"][1]["status"] == "accepted" and doc["proposals"][1]["decided"] == "2026-11-18T10:05:00"
              and doc["proposals"][1]["by"] == "agent" and doc["rev"] == 6 and schema_errors(doc, load_schema("proposals")) == [])
        fb = {"version": 1, "rev": 1, "proposals": [
            {"id": "fb1", "scene": "Main", "status": "dismissed", "by": "agent", "note": "warm", "reason": "too orange", "patch": sec},
            {"id": "fb2", "scene": "Main", "status": "tweaked", "by": "agent", "note": "lamp", "patch": sec,
             "tweaked_patch": {"env": {"sun_energy": 0.45}}, "tweaked_at": "2026-11-18T10:06:00"}]}
        fb_lines = "\n".join(mirror.proposal_lines(fb))
        check("proposals feedback: proposal_lines prints dismiss reason and tweaked_patch summary, and schema accepts them",
              "reason too orange" in fb_lines and "tweaked set 0, add 0, swap 0, env 1" in fb_lines and "2026-11-18T10:06:00" in fb_lines
              and schema_errors(fb, load_schema("proposals")) == [])
        vars_json = json.dumps([{"label": "Warm", "note": "amber", "patch": {"env": {"sun_energy": 0.6}}},
                                {"label": "Cool", "patch": {"env": {"sun_energy": 0.9}}}])
        code_v, out_v = _run(["--dir", pr, "propose", "Main", "--note", "Sun options", "--id", "sun-opts", "--variants", vars_json])
        vdoc = load(pr, mirror.PROPOSALS_FILE)
        vprop = next((p for p in vdoc["proposals"] if p["id"] == "sun-opts"), {})
        vlines = "\n".join(mirror.proposal_lines(vdoc))
        check("propose --variants: validates each variant, sets default patch to variant 0, prints variant labels, and passes schema",
              code_v == 0 and len(vprop.get("variants") or []) == 2 and vprop.get("patch") == {"env": {"sun_energy": 0.6}}
              and "variants Warm | Cool" in vlines and schema_errors(vdoc, load_schema("proposals")) == [])

        cp = os.path.join(tmp, "bothproposals")
        prop_path = mirror.proposals_path(cp)
        patch.write(prop_path, {"version": 1, "rev": 0, "proposals": []})
        agents = workers("for i in range(6):\n    mirror.propose(d, 'Main', f'agent {w}-{i}', {'env': {'sun_energy': 0.5}}, f'agent-{w}')\n", cp, 3)
        chose = {}

        def choose(doc):
            found = next((p for p in doc["proposals"] if p["status"] == "pending"), None)
            if found is None:
                return False
            found.update(status=("accepted", "dismissed", "tweaked")[len(chose) % 3], decided="2026-11-18T10:05:00")
            chose[found["id"]] = found["status"]
        while any(p.poll() is None for p in agents) or as_game(prop_path, choose) is not False:
            as_game(prop_path, choose)
            time.sleep(0.002)
        errors = [p.communicate()[1].decode() for p in agents]
        doc = load(cp, mirror.PROPOSALS_FILE)
        check("propose beside the game: three agents (each its own process) propose while the game writes the person's choices: all 18 proposals are in the file under 18 ids, "
              "every choice the game wrote is still there, and the rev counts every write" + (": " + "; ".join(e.strip()[-200:] for e in errors if e.strip()) if any(e.strip() for e in errors) else ""),
              all(p.returncode == 0 for p in agents) and sorted(p["id"] for p in doc["proposals"]) == sorted(f"p{n}" for n in range(1, 19))
              and sorted(p["note"] for p in doc["proposals"]) == sorted(f"agent {w}-{i}" for w in range(3) for i in range(6)) and len(chose) == 18
              and {p["id"]: p["status"] for p in doc["proposals"]} == chose and doc["rev"] == 36 and schema_errors(doc, load_schema("proposals")) == []
              and not [n for n in os.listdir(cp) if n.endswith((".lock", ".tmp"))])
        game_mirror = read_text(os.path.join(ADDON, "handwave_mirror.gd"))
        check("proposals: the game's decision takes the file's lock, reads the file again under it, and writes with the lock held (handwave_mirror.gd, decide)",
              "Pins.take_lock(proposals_path())" in game_mirror and "not _read(true)" in game_mirror and "Pins.write_atomic(proposals_path(), text, true)" in game_mirror
              and "DirAccess.make_dir_absolute(to + \".lock\")" in game_pins)

        # --- playtest todo checklist (checklist.json)
        td = os.path.join(tmp, "todo_run")
        os.makedirs(td)
        code, out = _run(["--dir", td, "todo"])
        check("todo: empty folder is read-only (writes no file and no lock)", code == 0 and "no playtest todo items" in out and os.listdir(td) == [])
        code, out = _run(["--dir", td, "todo", "set", "--title", "Lantern & walk speed", "Walk into LanternZone", "Check FloatingCrate height"])
        doc = load(td, checklist.FILE)
        check("todo set: positional steps write checklist.json with rev 1, title, ordered t1..t2 and pass schema",
              code == 0 and "TODO set rev 1: 2 items" in out and doc["title"] == "Lantern & walk speed"
              and [(i["id"], i["text"], i["status"]) for i in doc["items"]] == [("t1", "Walk into LanternZone", "pending"), ("t2", "Check FloatingCrate height", "pending")]
              and schema_errors(doc, load_schema("checklist")) == [] and not [n for n in os.listdir(td) if n.endswith((".lock", ".tmp"))])
        code, out = _run(["--dir", td, "todo", "add", "Test west nook light", "--scene", "demo_room", "--target", "NookWall", "--pin", "4", "--id", "nook-light"])
        code2, out2 = _run(["--dir", td, "todo", "check", "t1", "passed", "--note", "turned off cleanly"])
        code3, out3 = _run(["--dir", td, "todo", "check", "t2", "failed", "--note", "still floating", "--pin", "7"])
        code4, out4 = _run(["--dir", td, "todo", "list", "--pending"])
        code5, out5 = _run(["--dir", td, "validate"])
        doc = load(td, checklist.FILE)
        check("todo add/check/list/validate: custom id, scene/target/pin, passed/failed + fail_pin, --pending narrows, validate passes",
              code == 0 and code2 == 0 and code3 == 0 and code4 == 0 and code5 == 0
              and [i["id"] for i in doc["items"]] == ["t1", "t2", "nook-light"]
              and doc["items"][0]["status"] == "passed" and doc["items"][1]["status"] == "failed" and doc["items"][1]["fail_pin"] == 7
              and "nook-light" in out4 and "t1" not in out4 and "checklist.schema.json" in out5 and schema_errors(doc, load_schema("checklist")) == [])
        code, out = _run(["--dir", td, "todo", "rm", "t1"])
        code2, out2 = _run(["--dir", td, "todo", "clear"])
        doc = load(td, checklist.FILE)
        check("todo rm/clear: removes item and clear empties items while keeping rev moving forward",
              code == 0 and code2 == 0 and doc["items"] == [] and doc["rev"] == 6 and schema_errors(doc, load_schema("checklist")) == [])
        game_cl = read_text(os.path.join(ADDON, "handwave_checklist.gd"))
        check("checklist: the game's status write takes the file's lock, re-reads under it, and writes atomically (handwave_checklist.gd)",
              "Pins.take_lock(path())" in game_cl and "load_file(true)" in game_cl and "Pins.write_atomic(path(), text, true)" in game_cl)

        # --- chat inbox (requests.json), presence (agent_state.json), and unified events/listen
        ib = os.path.join(tmp, "inbox")
        os.makedirs(ib)
        code, out = _run(["--dir", ib, "events", "--json"])
        ev0 = json.loads(out)
        check("events: read-only on an empty folder (writes no files, returns zero events, offline agent, cursor)",
              code == 0 and ev0["count"] == 0 and ev0["cursor"] == "m=0,pin=0,prop=0,todo=0,shot=0"
              and not ev0["agent"]["live"] and os.listdir(ib) == [])
        code, out = _run(["--dir", ib, "agent-status", "listening", "--summary", "Ready", "--ttl", "30", "--json"])
        st1 = json.loads(out)
        code2, out2 = _run(["--dir", ib, "agent-status", "--json"])
        st_read = json.loads(out2)
        stale_ttl = inbox.load_agent_state(ib, now=st1["expires"] + 5.0)
        patch.write(inbox.agent_state_path(ib), dict(st1, pid=999999))
        stale_pid = inbox.load_agent_state(ib)
        inbox.set_agent_status(ib, "listening", summary="Back", ttl=30)
        check("agent-status: writes agent_state.json under lock, passes schema, reads live while fresh and stale on expired ttl or dead pid",
              code == 0 and code2 == 0 and st_read["live"] and st_read["state"]["summary"] == "Ready"
              and not stale_ttl["live"] and "expired" in stale_ttl["why"]
              and (os.name != "posix" or (not stale_pid["live"] and "no longer running" in stale_pid["why"]))
              and schema_errors(st1, load_schema("agent_state")) == [])
        code, out = _run(["--dir", ib, "ask", "Make this nook warmer", "--scene", "Main", "--target", "light:Nook@0,1,0", "--json"])
        ask1 = json.loads(out)
        code2, out2 = _run(["--dir", ib, "reply", "m1", "Proposed p1 with warmer fill", "--proposal", "p1", "--json"])
        rep1 = json.loads(out2)
        bad_code, bad_out = _run(["--dir", ib, "reply", "m99", "missing"])
        code3, out3 = _run(["--dir", ib, "validate"])
        req_doc = load(ib, inbox.REQUESTS_FILE)
        check("ask/reply/validate: appends player + agent messages with monotonic ids, validates reply_to, and passes requests + agent_state schemas",
              code == 0 and ask1["message"]["id"] == "m1" and ask1["message"]["from"] == "player"
              and code2 == 0 and rep1["message"]["id"] == "m2" and rep1["message"]["reply_to"] == "m1" and rep1["message"]["proposal"] == "p1"
              and bad_code != 0 and "no message 'm99'" in bad_out and code3 == 0
              and "requests.schema.json" in out3 and "agent_state.schema.json" in out3
              and schema_errors(req_doc, load_schema("requests")) == [])
        code, out = _run(["--dir", ib, "events", "--json"])
        ev1 = json.loads(out)
        cur1 = ev1["cursor"]
        # Seed a player pin, a dismissed proposal with reason, and a failed checklist item, then check events --since
        patch.write(os.path.join(ib, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [
            {"id": 5, "status": "open", "note": "floating crate", "tags": ["Move"], "source": "overlay", "scene": {"key": "Main"},
             "hit": {"position": [1, 1, 0], "src": {"key": "prop:Crate@1.00,1.00,0.00"}}}]})
        mirror.propose(ib, "Main", "Warm lamp", {"env": {"sun_energy": 0.6}}, "agent", ident="p1")
        pdoc = mirror.load_proposals(ib)
        pdoc["proposals"][0].update(status="dismissed", decided="2026-11-18T10:10:00", reason="too orange")
        patch.write(mirror.proposals_path(ib), dict(pdoc, rev=pdoc["rev"] + 1))
        checklist.set_checklist(ib, ["Check crate height"], by="agent")
        checklist.check_item(ib, "t1", "failed", note="still high", fail_pin=5)
        code, out = _run(["--dir", ib, "events", "--since", cur1, "--json"])
        ev2 = json.loads(out)
        kinds = [e["kind"] for e in ev2["events"]]
        check("events --since: wakes on player pin, dismissed proposal (with reason), and failed checklist item while skipping older messages",
              code == 0 and set(kinds) == {"pin", "proposal", "checklist"} and "message" not in kinds
              and any(e["kind"] == "proposal" and e.get("reason") == "too orange" for e in ev2["events"])
              and any(e["kind"] == "checklist" and e.get("fail_pin") == 5 for e in ev2["events"]))
        # listen() wakes from another thread when a player message arrives, and updates agent_state to working
        got_listen = {}
        def _run_listen():
            got_listen["res"] = inbox.listen(ib, timeout=4.0, interval=0.05, by="tester", ttl=15)
        t_listen = threading.Thread(target=_run_listen)
        t_listen.start()
        time.sleep(0.15)
        inbox.append_message(ib, "player", "Try a cooler tint", scene="Main")
        t_listen.join(timeout=5.0)
        res_l = got_listen.get("res") or {}
        st_after = inbox.load_agent_state(ib)
        check("listen: blocks until a new player message arrives, returns only the new event, and flips agent_state to working",
              not t_listen.is_alive() and res_l.get("timed_out") is False and res_l.get("count") == 1
              and res_l["events"][0]["kind"] == "message" and res_l["events"][0]["text"] == "Try a cooler tint"
              and st_after["live"] and st_after["state"]["status"] == "working")
        res_to = inbox.listen(ib, timeout=0.08, interval=0.03, by="tester", ttl=15)
        st_idle = inbox.load_agent_state(ib)
        check("listen: times out cleanly with zero events and sets agent_state to idle",
              res_to["timed_out"] is True and res_to["count"] == 0 and st_idle["live"] and st_idle["state"]["status"] == "idle")
        game_ib = read_text(os.path.join(ADDON, "handwave_inbox.gd"))
        check("inbox: the game's send takes the file's lock, re-reads under it, and writes atomically (handwave_inbox.gd)",
              "Pins.take_lock(requests_path())" in game_ib and "load_requests(true)" in game_ib and "Pins.write_atomic(requests_path(), raw, true)" in game_ib)

        # --- camera bookmarks (bookmarks.json): CRUD, live_state fallback, view & capture requests
        bm_dir = os.path.join(tmp, "bookmarks")
        os.makedirs(bm_dir)
        code, out = _run(["--dir", bm_dir, "bookmarks", "--json"])
        bm0 = json.loads(out)
        check("bookmarks: read-only on an empty folder (writes no files, returns count 0)",
              code == 0 and bm0["count"] == 0 and os.listdir(bm_dir) == [])
        code, out = _run(["--dir", bm_dir, "bookmarks", "add", "Hero Entry", "--scene", "Main",
                          "--pos", "0,2.2,6", "--rot", "-12,0,0", "--fov", "70", "--note", "Room reveal", "--json"])
        bm1 = json.loads(out)
        patch.write(mirror.state_path(bm_dir), {
            "version": 1, "rev": 1, "written": "2026-12-18T18:00:00", "pid": os.getpid(), "running": True,
            "scene": {"key": "Main", "file": "res://main.tscn", "place": "Tavern"},
            "camera": {"pos": [2.0, 1.8, -3.0], "rot_deg": [-5.0, 180.0, 0.0], "fov": 65.0, "projection": "perspective", "size": 10.0, "stage": True},
            "mode": {"open": True, "stage": True, "tool": "select"},
            "patch": {"rev": 0, "entries": 0, "orphans": 0}, "pins": [], "zones": [], "proposals": [],
            "bookmarks": {"scene": 1, "total": 1, "active": "hero-entry"},
        })
        code2, out2 = _run(["--dir", bm_dir, "bookmarks", "add", "Hearth Close", "--json"])
        bm2 = json.loads(out2)
        code3, out3 = _run(["--dir", bm_dir, "bookmarks", "view", "hero-entry", "--ttl", "25", "--json"])
        bmv = json.loads(out3)
        code4, out4 = _run(["--dir", bm_dir, "bookmarks", "capture", "--scene", "Main", "--json"])
        bmc = json.loads(out4)
        code5, out5 = _run(["--dir", bm_dir, "validate"])
        bm_doc = load(bm_dir, bookmarks.BOOKMARKS_FILE)
        check("bookmarks add/view/capture/validate: explicit pose + live_state fallback, unique slugs, view/capture requests, and schema validation",
              code == 0 and bm1["bookmark"]["id"] == "hero-entry" and bm1["bookmark"]["camera"]["fov"] == 70.0
              and code2 == 0 and bm2["bookmark"]["id"] == "hearth-close" and bm2["bookmark"]["camera"]["position"] == [2.0, 1.8, -3.0]
              and code3 == 0 and bmv["request"]["kind"] == "view" and bmv["request"]["id"] == "hero-entry"
              and code4 == 0 and bmc["request"]["kind"] == "capture" and bmc["request"]["rev"] == 2
              and code5 == 0 and "bookmarks.schema.json" in out5 and schema_errors(bm_doc, load_schema("bookmarks")) == [])
        cap_wait = {}
        def _wait_cap():
            cap_wait["res"] = bookmarks.request_capture(bm_dir, scene="Main", wait=True, timeout=3.0, interval=0.05)
        t_cap = threading.Thread(target=_wait_cap)
        t_cap.start()
        time.sleep(0.12)
        cur_bm = bookmarks.load_bookmarks(bm_dir)
        req_rev = cur_bm["request"]["rev"]
        cur_bm["rev"] += 1
        cur_bm["last_capture"] = {"req_rev": req_rev, "scene": "Main", "count": 2, "headless": False, "written": "2026-12-18T18:01:00Z",
                                  "items": [{"id": "hero-entry", "name": "Hero Entry", "image": "captures/bm-Main-hero-entry.png", "captured_at": "2026-12-18T18:01:00Z"}]}
        patch.write(bookmarks.bookmarks_path(bm_dir), cur_bm)
        t_cap.join(timeout=4.0)
        code_rm, _ = _run(["--dir", bm_dir, "bookmarks", "rm", "hearth-close", "--json"])
        bm_after = bookmarks.list_bookmarks(bm_dir)
        check("bookmarks capture --wait & rm: wakes on matching last_capture.req_rev and rm deletes cleanly",
              not t_cap.is_alive() and (cap_wait.get("res") or {}).get("completed") is True
              and cap_wait["res"]["last_capture"]["count"] == 2
              and code_rm == 0 and bm_after["count"] == 1 and bm_after["bookmarks"][0]["id"] == "hero-entry")

        # --- passive auto-capture policy, carried keys, zero-view capture, auto-frame flag, stale views
        bm_ev0 = inbox.collect_events(bm_dir)["cursor"]
        code_a0, out_a0 = _run(["--dir", bm_dir, "bookmarks", "auto", "--json"])
        before_auto = os.path.getmtime(bookmarks.bookmarks_path(bm_dir))
        code_a1, out_a1 = _run(["--dir", bm_dir, "bookmarks", "auto", "--on", "hitch,dark", "--hitch-ms", "40", "--max-shots", "3", "--json"])
        a1 = json.loads(out_a1)
        code_a2, out_a2 = _run(["--dir", bm_dir, "bookmarks", "auto", "--on", "fog"])
        code_a3 = 0
        try:
            bookmarks.set_auto_capture(bm_dir, {"unattended": True})
        except ValueError:
            code_a3 = 1
        _run(["--dir", bm_dir, "bookmarks", "add", "Back Door", "--scene", "Main", "--pos", "1,2,3", "--rot", "0,90,0"])
        _run(["--dir", bm_dir, "bookmarks", "rm", "back-door"])
        code_af, out_af = _run(["--dir", bm_dir, "bookmarks", "capture", "--scene", "Empty", "--auto-frame", "--json"])
        af = json.loads(out_af) if code_af == 0 else {}
        kept = bookmarks.load_bookmarks(bm_dir)
        check("bookmarks auto: no flag reads only; --on/--hitch-ms/--max-shots set the policy; an unknown criterion and `unattended` are refused; "
              "add, rm and a capture request carry auto_capture; a scene with no views may be captured (--auto-frame on the request)",
              code_a0 == 0 and json.loads(out_a0)["wrote"] is False and code_a1 == 0 and a1["wrote"] is True
              and a1["auto_capture"]["on_hitch"] is True and a1["auto_capture"]["on_dark"] is True and a1["auto_capture"]["on_enter"] is False
              and a1["auto_capture"]["hitch_ms"] == 40.0 and a1["auto_capture"]["max_shots"] == 3 and before_auto <= os.path.getmtime(bookmarks.bookmarks_path(bm_dir))
              and code_a2 != 0 and "unknown criterion" in out_a2 and code_a3 == 1
              and kept["auto_capture"]["on_hitch"] is True and kept["auto_capture"]["hitch_ms"] == 40.0
              and af.get("request", {}).get("auto_frame") is True and af["request"]["scene"] == "Empty")
        # The game's side of a passive shot and of a held request, as handwave_bookmarks.gd writes them.
        cur_bm = bookmarks.load_bookmarks(bm_dir)
        cur_bm["rev"] += 1
        cur_bm["shot_seq"] = 2
        cur_bm["auto_shots"] = [
            {"seq": 1, "trigger": "enter", "scene": "Main", "image": None, "time": "2026-12-18T18:02:00Z"},
            {"seq": 2, "trigger": "hitch", "scene": "Main", "image": "captures/auto-002.png", "time": "2026-12-18T18:02:05Z",
             "frame_ms": 48.2, "perf": {"draw_calls": 210, "primitives": 90000, "objects": 140, "nodes_added": 12}},
        ]
        cur_bm["request"]["status"] = "deferred"
        cur_bm["request"]["why"] = "the player is at play"
        cur_bm["bookmarks"][0]["capture"] = {"image": None, "captured_at": "2026-12-18T18:01:00Z", "patch_rev": 0}
        patch.write(bookmarks.bookmarks_path(bm_dir), cur_bm)
        ev_shots = inbox.collect_events(bm_dir, since=bm_ev0)
        ev_again = inbox.collect_events(bm_dir, since=ev_shots["cursor"])
        ev_old = inbox.collect_events(bm_dir, since="m=0,pin=0,prop=0,todo=0")
        code_ev, out_ev = _run(["--dir", bm_dir, "events", "--since", bm_ev0])
        listed = bookmarks.list_bookmarks(bm_dir)
        patch.write(patch.patch_path(bm_dir), {"version": 1, "rev": 3, "by": "test", "scenes": {}})
        listed_after = bookmarks.list_bookmarks(bm_dir)
        code_ls, out_ls = _run(["--dir", bm_dir, "bookmarks"])
        check("bookmarks events: passive shots arrive as `capture` events past the cursor's shot=<seq> (and an old four-key cursor still parses); "
              "a view captured at the patch's rev is fresh and stale once the patch moves on; the list prints STALE and SHOT lines",
              ev_shots["count"] == 2 and [e["kind"] for e in ev_shots["events"]] == ["capture", "capture"]
              and ev_shots["events"][1]["trigger"] == "hitch" and ev_shots["events"][1]["frame_ms"] == 48.2
              and ev_shots["events"][1]["image_path"] == os.path.join(bm_dir, "captures/auto-002.png")
              and ev_shots["cursor"].endswith(",shot=2") and ev_again["count"] == 0 and ev_old["count"] >= 2
              and code_ev == 0 and "SHOT  #2 hitch [Main] 48.2 ms" in out_ev
              and listed["stale"] == 0 and listed_after["stale"] == 1 and listed_after["bookmarks"][0]["stale"] is True
              and code_ls == 0 and "STALE 1 of 1" in out_ls and "SHOT  #1 enter" in out_ls and "AUTO  hitch, dark" in out_ls)
        held = bookmarks.request_capture(bm_dir, scene="Main", wait=True, timeout=0.3, interval=0.05)
        cur_bm = bookmarks.load_bookmarks(bm_dir)
        cur_bm["rev"] += 1
        cur_bm["request"]["status"] = "deferred"
        cur_bm["request"]["why"] = "the player is at play"
        patch.write(bookmarks.bookmarks_path(bm_dir), cur_bm)
        held2 = {}
        def _wait_held():
            held2["res"] = bookmarks.request_capture(bm_dir, scene="Main", wait=True, timeout=0.6, interval=0.05)
        t_held = threading.Thread(target=_wait_held)
        t_held.start()
        time.sleep(0.15)
        cur_bm = bookmarks.load_bookmarks(bm_dir)
        cur_bm["rev"] += 1
        cur_bm["request"]["status"] = "deferred"
        cur_bm["request"]["why"] = "the player is at play"
        patch.write(bookmarks.bookmarks_path(bm_dir), cur_bm)
        t_held.join(timeout=2.0)
        code_val, out_val = _run(["--dir", bm_dir, "validate"])
        check("bookmarks capture --wait: no game is `timed_out` and not deferred; a game that holds the request for the person says "
              "`deferred` with its why; the folder still fits the schema (auto_capture, auto_shots, request.status)",
              held["timed_out"] is True and held["deferred"] is False
              and (held2.get("res") or {}).get("deferred") is True and held2["res"]["why"] == "the player is at play"
              and code_val == 0 and schema_errors(bookmarks.load_bookmarks(bm_dir), load_schema("bookmarks")) == [])
        # An Ask with `+ Views`: the message carries the views, and events shows them.
        vw_dir = os.path.join(tmp, "ask_views")
        os.makedirs(vw_dir)
        vw_cur = inbox.collect_events(vw_dir)["cursor"]
        inbox.append_message(vw_dir, "player", "How does the room read?", scene="Main",
                             views=[{"id": "auto-wide", "name": "Wide", "image": "captures/bm-main-auto-wide.png",
                                     "light": {"total": 0.4, "verdict": "good"}}])
        vw_ev = inbox.collect_events(vw_dir, since=vw_cur)
        bad_views = 0
        try:
            inbox.append_message(vw_dir, "player", "x", views=[{"name": "no id"}])
        except ValueError:
            bad_views = 1
        check("ask views: a player message keeps its attached views (id, name, image, light); events returns them; a view with no id is refused; requests.json fits its schema",
              vw_ev["count"] == 1 and vw_ev["events"][0]["views"][0]["id"] == "auto-wide" and bad_views == 1
              and "view [auto-wide] Wide" in "\n".join(inbox.event_lines(vw_ev))
              and schema_errors(load(vw_dir, inbox.REQUESTS_FILE), load_schema("requests")) == [])

        # --- perf telemetry on pins, tickets and live_state
        pf_dir = os.path.join(tmp, "perf_telemetry")
        os.makedirs(os.path.join(pf_dir, "tickets", "ticket-001"))
        pf_pin = dict(FIXTURE_PIN, id=1, perf={
            "samples": 60, "avg_ms": 14.2, "p95_ms": 18.0, "max_ms": 48.5, "spikes": 2, "warns": 3,
            "max_draws": 140, "max_added": 19,
            "worst": {"frame_ms": 48.5, "draws": 140, "primitives": 12000, "objects": 90, "nodes_added": 19, "site": "dungeon.gd:312", "offset_s": -0.42},
        })
        patch.write(os.path.join(pf_dir, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [pf_pin]})
        pf_repro = dict(FIXTURE_REPRO, diagnostics=dict(FIXTURE_REPRO["diagnostics"], perf=pf_pin["perf"]))
        patch.write(os.path.join(pf_dir, "tickets", "ticket-001", "repro.json"), pf_repro)
        pf_state = {
            "version": 1, "rev": 1, "written": "2026-12-18T19:00:00", "pid": os.getpid(), "running": True,
            "scene": {"key": "Main", "file": "res://main.tscn", "place": "Tavern"},
            "mode": {"open": True, "stage": False, "tool": "select"},
            "patch": {"rev": 0, "entries": 0, "orphans": 0}, "pins": [1], "zones": [], "proposals": [],
            "perf": {"samples": 60, "p95_ms": 18.0, "max_ms": 48.5, "spikes": 2, "warns": 3, "max_draws": 140,
                     "worst": {"frame_ms": 48.5, "draws": 140, "nodes_added": 19, "site": "dungeon.gd:312"}},
        }
        patch.write(mirror.state_path(pf_dir), pf_state)
        code_p, out_p = _run(["--dir", pf_dir, "pins", "--open"])
        code_s, out_s = _run(["--dir", pf_dir, "state"])
        code_v, out_v = _run(["--dir", pf_dir, "validate"])
        check("perf telemetry: pins diagnostics, state PERF line, and schema validation pass across annotations, tickets, and live_state",
              code_p == 0 and "perf p95 18.0ms peak 48.5ms (2 spikes) at dungeon.gd:312" in out_p
              and code_s == 0 and "PERF p95 18.0ms  peak 48.5ms  max_draws 140  2 spikes  at dungeon.gd:312" in out_s
              and code_v == 0 and "annotations.schema.json" in out_v and "ticket.schema.json" in out_v and "live_state.schema.json" in out_v)

        # --- Tape Measure spans on pins and in live_state
        ms_dir = os.path.join(tmp, "tape_measure")
        os.makedirs(ms_dir)
        ms_span = {"from": [0.0, 0.0, 0.0], "to": [1.42, 0.1, 0.29], "distance": 1.45, "horiz": 1.42, "vert": 0.1,
                   "player_width": 0.8, "player_height": 1.8, "axis": "width", "grade": "PASS"}
        ms_low = dict(ms_span, to=[0.0, 1.5, 0.0], distance=1.5, horiz=0.0, vert=1.5, axis="height", grade="LOW")
        patch.write(os.path.join(ms_dir, patch.PINS_FILE), {"version": 1, "rev": 1, "pins": [
            dict(FIXTURE_PIN, id=1, measure=ms_span), dict(FIXTURE_PIN, id=2, measure=ms_low), dict(FIXTURE_PIN, id=3, measure="not a span")]})
        patch.write(mirror.state_path(ms_dir), {
            "version": 1, "rev": 1, "written": "2026-12-19T10:00:00", "pid": os.getpid(), "running": True,
            "scene": {"key": "Main", "file": "res://main.tscn"}, "mode": {"open": True, "stage": False, "tool": "select"},
            "patch": {"rev": 0, "entries": 0, "orphans": 0}, "pins": [1, 2], "zones": [], "proposals": [], "measure": ms_span})
        code_mp, out_mp = _run(["--dir", ms_dir, "pins", "--open"])
        code_ms, out_ms = _run(["--dir", ms_dir, "state"])
        bad_grade = schema_errors(dict(ms_span, grade="WIDE"), load_schema("live_state")["properties"]["measure"])
        ms_pins = load(ms_dir, patch.PINS_FILE)
        ms_pins["pins"] = ms_pins["pins"][:2]
        check("tape measure: a pin's span reads distance, XZ, dY and its grade against the player in `pins`; `state` prints a MEASURE line while live_state holds a span; "
              "a span that is not one is passed over; both schemas take a span and refuse an unknown grade",
              code_mp == 0 and "measure 1.45 m (XZ 1.42, dY +0.10) PASS vs player 0.80 m wide" in out_mp
              and "measure 1.50 m (XZ 0.00, dY +1.50) LOW vs player 1.80 m tall" in out_mp and "not a span" not in out_mp
              and code_ms == 0 and "MEASURE 1.45 m (XZ 1.42, dY +0.10) PASS vs player 0.80 m wide  from 0,0,0 to 1.42,0.1,0.29" in out_ms
              and schema_errors(ms_pins, load_schema("annotations")) == [] and schema_errors(load(ms_dir, mirror.STATE_FILE), load_schema("live_state")) == []
              and len(bad_grade) == 1)

        words = ["cl" + "aude", "co" + "dex", "anti" + "gravity", "gem" + "ini", "anth" + "ropic", "open" + "ai", "wind" + "surf"]
        named = []
        for folder, dirs, names in os.walk(os.path.dirname(os.path.dirname(ADDON))):
            dirs[:] = [x for x in dirs if x not in (".git", ".godot", ".handwave", "__pycache__")]
            for n in names:
                if n.endswith((".py", ".gd", ".md", ".json", ".sh", ".cfg", ".tscn")):
                    text = read_text(os.path.join(folder, n)).lower()
                    named += [f"{n}: {w}" for w in words if w in text]
        check("agent-agnostic: no file of the addon, the demo or the documents names a vendor" + (": " + "; ".join(named[:6]) if named else ""), not named)
        code, out = _run([])
        check("no arguments: the usage, and a non-zero exit", code != 0 and "usage:" in out)

    total = passed + len(failed)
    for name in failed:
        print(f"FAIL: {name}")
    print(f"HANDWAVE_CLI_SELFTEST {'PASS' if not failed else 'FAIL'} {passed}/{total}")
    return 0 if not failed else 1


# --- the command line

def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if "--selftest" in argv:
        return selftest()
    if "--version" in argv:
        print(f"handwave.gd {VERSION}")
        return 0
    if "--skill" in argv:
        print(SKILL, end="")
        return 0
    if "--customize" in argv:
        return customize(as_json="--json" in argv)
    if "--profile" in argv:
        rest = [a for a in argv if not a.startswith("--")]
        return brief.main(os.path.abspath(rest[0]) if rest else promote.project_root(), as_json="--json" in argv)
    p = argparse.ArgumentParser(prog="handwave.py", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    patch.add_common(p)
    sub = p.add_subparsers(dest="cmd", required=True, metavar="<command>")
    patch.add_verbs(sub)
    s = sub.add_parser("promote", help="the patch into a .tscn (a diff; --apply writes) or as builder edits")
    s.add_argument("scene", nargs="?")
    s.add_argument("--apply", action="store_true", help="write the .tscn edits (builders are never written)")
    s.add_argument("--clear", action="store_true", help="with --apply: clear the scene from the patch when nothing is left")
    s.add_argument("--repo", default=None, help="the Godot project (default: the one you are in)")
    s.add_argument("--scene-file", default=None, help="the .tscn of the scene, when it cannot be found by its root's name")
    s.add_argument("--parent", default=None, help="the node path new nodes go under (default: Lights / Props / Actors, else the root)")
    s.add_argument("--no-editor", action="store_true", help="write the .tscn on disk even when an open Godot editor holds the scene (default: the edit goes "
                   "through that editor, as one undo step)")
    s.set_defaults(run=cmd_promote)
    s = sub.add_parser("clear", help="snapshot the patch to history/, then drop a scene from it")
    s.add_argument("scene")
    s.set_defaults(run=cmd_clear)
    s = sub.add_parser("state", help="the running game's live state (live_state.json), and whether it is stale")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_state)
    s = sub.add_parser("wires", help="each node's behaviour as When -> Action -> Target; a target that is missing or cannot take the action is flagged")
    s.add_argument("scene", nargs="?")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_wires)
    s = sub.add_parser("propose", help="a patch that is not applied yet: the game shows it as ghosts with Accept, Tweak and Dismiss")
    s.add_argument("scene")
    s.add_argument("--note", required=True, help="what the proposal is for: the card in the game shows it")
    s.add_argument("--patch", default=None, help="the scene's section as JSON, @<file>, or - for stdin")
    s.add_argument("--variants", default=None, help="JSON array of {label?, note?, patch} options to cycle in place (A | B | C), @<file>, or -")
    s.add_argument("--from-dir", default=None, help="take the scene's section from another folder's patch (one you built with the live verbs and --dir)")
    s.add_argument("--pin", type=int, default=None, help="the pin this answers")
    s.add_argument("--id", default=None, help="the proposal's own id (lamp-fix): the same call again brings a pending one up to date and adds none; "
                   "one the person decided is refused")
    s.add_argument("--force", action="store_true", help="with --id: make a decided or withdrawn proposal pending again")
    s.set_defaults(run=cmd_propose)
    s = sub.add_parser("proposals", help="the proposals and what the person did with each; withdraw a pending one")
    s.add_argument("action", nargs="?", choices=["list", "withdraw"], default="list")
    s.add_argument("id", nargs="?")
    s.add_argument("--pending", action="store_true", help="only the ones not decided yet")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_proposals)
    s = sub.add_parser("todo", help="playtest todo checklist for this run (checklist.json): list, set, add, check, rm, clear")
    s.add_argument("--pending", action="store_true", help="only the pending items (with bare `todo`)")
    s.add_argument("--json", action="store_true", help="JSON output (with bare `todo`)")
    s.set_defaults(run=cmd_todo, todo_cmd="list")
    tsub = s.add_subparsers(dest="todo_cmd", metavar="<action>")
    ts = tsub.add_parser("list", help="list the playtest todo steps and their status (read-only)")
    ts.add_argument("--pending", action="store_true", help="only the pending items")
    ts.add_argument("--json", action="store_true")
    ts.set_defaults(run=cmd_todo, todo_cmd="list")
    ts = tsub.add_parser("set", help="replace (or --append) the playtest todo checklist")
    ts.add_argument("steps", nargs="*", help="step descriptions as positional arguments")
    ts.add_argument("--title", default=None, help="short heading for this playtest run")
    ts.add_argument("--items", default=None, help="JSON array of strings or {text, id?, scene?, target?, pin?, note?}, @<file>, or -")
    ts.add_argument("--append", action="store_true", help="append to existing items instead of replacing the list")
    ts.add_argument("--json", action="store_true")
    ts.set_defaults(run=cmd_todo, todo_cmd="set")
    ts = tsub.add_parser("add", help="append one playtest todo step (or update a pending one with --id)")
    ts.add_argument("text", help="what the playtester should test or check")
    ts.add_argument("--scene", default=None, help="optional scene key")
    ts.add_argument("--target", default=None, help="optional node key or name to locate")
    ts.add_argument("--pin", type=int, default=None, help="optional existing pin id to verify")
    ts.add_argument("--id", default=None, help="optional custom id (letters, digits, '_', '.', '-')")
    ts.add_argument("--note", default=None, help="optional extra context")
    ts.add_argument("--title", default=None, help="optional checklist title")
    ts.add_argument("--json", action="store_true")
    ts.set_defaults(run=cmd_todo, todo_cmd="add")
    ts = tsub.add_parser("check", help="update one step's status (pending, passed, failed, skipped)")
    ts.add_argument("id", help="item id (t1, ...)")
    ts.add_argument("status", choices=list(checklist.STATUSES))
    ts.add_argument("--note", default=None, help="optional note")
    ts.add_argument("--pin", type=int, default=None, help="optional linked fail_pin id")
    ts.add_argument("--json", action="store_true")
    ts.set_defaults(run=cmd_todo, todo_cmd="check")
    ts = tsub.add_parser("rm", help="remove one step by id")
    ts.add_argument("id", help="item id (t1, ...)")
    ts.set_defaults(run=cmd_todo, todo_cmd="rm")
    ts = tsub.add_parser("clear", help="clear the playtest todo checklist")
    ts.set_defaults(run=cmd_todo, todo_cmd="clear")
    s = sub.add_parser("events", help="read-only: human signals since a cursor (messages, pins/moments, proposal decisions, failed todos)")
    s.add_argument("--since", default=None, help="cursor from an earlier events/listen call (m=<n>,pin=<id>,prop=<rev>,todo=<rev>,shot=<seq>)")
    s.add_argument("--all", action="store_true", help="include agent messages too")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_events)
    s = sub.add_parser("listen", help="block until a new playtest event arrives while keeping agent_state.json alive")
    s.add_argument("--timeout", type=float, default=600.0, help="seconds to wait before timing out (default 600)")
    s.add_argument("--interval", type=float, default=inbox.DEFAULT_POLL_INTERVAL, help="poll interval in seconds (default 0.25)")
    s.add_argument("--since", default=None, help="optional cursor; wakes immediately if events already arrived since it")
    s.add_argument("--summary", default="", help="short status text shown in the game HUD while listening")
    s.add_argument("--ttl", type=float, default=inbox.DEFAULT_TTL, help="presence heartbeat TTL in seconds (default 20)")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_listen)
    s = sub.add_parser("reply", help="append an agent reply to requests.json under lock")
    s.add_argument("reply_to", help="message id to reply to (m1, ...), or '-' for a top-level agent note")
    s.add_argument("text", help="reply text")
    s.add_argument("--proposal", default=None, help="optional linked proposal id")
    s.add_argument("--pin", type=int, default=None, help="optional linked pin id")
    s.add_argument("--checklist", default=None, help="optional linked checklist item id")
    s.add_argument("--scene", default=None, help="optional scene key")
    s.add_argument("--target", default=None, help="optional target key")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_reply)
    s = sub.add_parser("ask", help="append a player message to requests.json under lock")
    s.add_argument("text", help="question or request text")
    s.add_argument("--scene", default=None, help="optional scene key")
    s.add_argument("--target", default=None, help="optional locked/hovered node key")
    s.add_argument("--pin", type=int, default=None, help="optional linked pin id")
    s.add_argument("--proposal", default=None, help="optional linked proposal id")
    s.add_argument("--checklist", default=None, help="optional linked checklist item id")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_ask)
    s = sub.add_parser("agent-status", help="read or update agent_state.json presence")
    s.add_argument("status", nargs="?", choices=list(inbox.AGENT_STATUSES), default=None, help="omit to read; pass status to update")
    s.add_argument("--summary", default="", help="short status summary shown in the overlay")
    s.add_argument("--ttl", type=float, default=inbox.DEFAULT_TTL, help="heartbeat TTL in seconds (default 20)")
    s.add_argument("--json", action="store_true")
    s.set_defaults(run=cmd_agent_status)
    s = sub.add_parser("bookmarks", help="saved camera angles (bookmarks.json): list, add, rm, view, capture")
    s.add_argument("--scene", default=None, help="only bookmarks of this scene key (with bare `bookmarks`)")
    s.add_argument("--json", action="store_true", help="JSON output (with bare `bookmarks`)")
    s.set_defaults(run=cmd_bookmarks, bm_cmd="list")
    bsub = s.add_subparsers(dest="bm_cmd", metavar="<action>")
    bs = bsub.add_parser("list", help="list saved camera bookmarks and their latest captures (read-only)")
    bs.add_argument("--scene", default=None, help="only bookmarks of this scene key")
    bs.add_argument("--json", action="store_true")
    bs.set_defaults(run=cmd_bookmarks, bm_cmd="list")
    bs = bsub.add_parser("add", help="save or update a camera bookmark (defaults to live_state.json camera if --pos is omitted)")
    bs.add_argument("name", help="human-readable name (e.g. 'Hero Entry')")
    bs.add_argument("--scene", default=None, help="scene key (default: active scene from live_state.json)")
    bs.add_argument("--id", default=None, help="optional slug id to add or update")
    bs.add_argument("--pos", default=None, help="camera position x,y,z")
    bs.add_argument("--rot", default=None, help="camera rotation degrees rx,ry,rz")
    bs.add_argument("--fov", type=float, default=None, help="camera vertical FOV in degrees")
    bs.add_argument("--note", default="", help="optional short note about what this angle inspects")
    bs.add_argument("--file", default=None, help="optional scene .tscn path")
    bs.add_argument("--place", default=None, help="optional human-readable place label")
    bs.add_argument("--json", action="store_true")
    bs.set_defaults(run=cmd_bookmarks, bm_cmd="add")
    bs = bsub.add_parser("rm", help="remove a saved camera bookmark by id or name")
    bs.add_argument("id", help="bookmark id or exact name")
    bs.add_argument("--json", action="store_true")
    bs.set_defaults(run=cmd_bookmarks, bm_cmd="rm")
    bs = bsub.add_parser("view", help="jump the running game's StageCam to a saved bookmark")
    bs.add_argument("id", help="bookmark id or exact name")
    bs.add_argument("--ttl", type=float, default=bookmarks.REQUEST_TTL_S, help="seconds the request waits for a game (default 30)")
    bs.add_argument("--json", action="store_true")
    bs.set_defaults(run=cmd_bookmarks, bm_cmd="view")
    bs = bsub.add_parser("capture", help="capture HUD-less PNGs and center light readings for all bookmarks of a scene (or one --id)")
    bs.add_argument("--scene", default=None, help="scene key (default: current scene)")
    bs.add_argument("--id", default=None, help="capture only this bookmark id")
    bs.add_argument("--ttl", type=float, default=bookmarks.REQUEST_TTL_S, help="seconds the request waits for a game (default 30)")
    bs.add_argument("--wait", action="store_true", help="wait for the running game to finish capturing")
    bs.add_argument("--timeout", type=float, default=15.0, help="seconds to wait with --wait (default 15)")
    bs.add_argument("--auto-frame", action="store_true", help="frame the starter views (Entry, Wide, Hero Light, Darkest Spot) again first")
    bs.add_argument("--json", action="store_true")
    bs.set_defaults(run=cmd_bookmarks, bm_cmd="capture")
    bs = bsub.add_parser("auto", help="the passive auto-capture policy (arrival, hitch, dark spot) and its ring of shots; no flag: read-only")
    bs.add_argument("--on", default=None, help="criteria to turn on: enter,hitch,dark")
    bs.add_argument("--off", default=None, help="criteria to turn off: enter,hitch,dark")
    bs.add_argument("--hitch-ms", dest="hitch_ms", type=float, default=None, help="a frame longer than this is a hitch (default 33)")
    bs.add_argument("--hitch-cooldown", dest="hitch_cooldown_s", type=float, default=None, help="seconds between hitch shots (default 5)")
    bs.add_argument("--dark-s", dest="dark_s", type=float, default=None, help="seconds the player stands in the dark before a shot (default 1.5)")
    bs.add_argument("--dark-cooldown", dest="dark_cooldown_s", type=float, default=None, help="seconds between dark-spot shots (default 10)")
    bs.add_argument("--dark-move", dest="dark_move_m", type=float, default=None, help="metres from the last dark shot before another (default 3)")
    bs.add_argument("--max-shots", dest="max_shots", type=int, default=None, help="the ring's size; the oldest picture goes (default 20)")
    bs.add_argument("--json", action="store_true")
    bs.set_defaults(run=cmd_bookmarks, bm_cmd="auto")
    sub.add_parser("tickets", help="the exported ticket bundles").set_defaults(run=cmd_tickets)
    s = sub.add_parser("issue", help="a Markdown issue body from a ticket bundle or a pin")
    s.add_argument("id")
    s.set_defaults(run=cmd_issue)
    s = sub.add_parser("repro", help="the godot command that restores a ticket's pose")
    s.add_argument("id")
    s.set_defaults(run=cmd_repro)
    s = sub.add_parser("view-pin", help="the running game goes to a pin: its place, its camera, its target locked (view_pin.json)")
    s.add_argument("id", help="a pin's id (8, #8)")
    s.add_argument("--ttl", type=float, default=mirror.VIEW_TTL_S, help="seconds the request waits for a game (default 30)")
    s.add_argument("--json", action="store_true", help="print view_pin.json as it was written")
    s.set_defaults(run=cmd_view_pin)
    sub.add_parser("validate", help="check the folder's JSON files against the schemas").set_defaults(run=cmd_validate)
    sub.add_parser("where", help="the folder and the project in use").set_defaults(run=cmd_where)
    installer.add_verb(sub)
    s = sub.add_parser("dropin", help="the 60-second drop-in gate: three projects with no adapter, wired by init and checked")
    s.add_argument("--godot", default="", help="the Godot command, to also import and run each project headless (\"godot\", \"timeout 45 godot\")")
    s.add_argument("--keep", action="store_true", help="leave the three projects in the temporary folder")
    s.set_defaults(run=lambda a: dropin.main(a.godot, a.keep))
    s = sub.add_parser("editor-check", help="the editor bridge's gate: inert under a headless import, the applier's checks, and a live promote in a real editor")
    s.add_argument("--godot", default="godot", help="the Godot command (\"godot\", \"timeout 120 godot\")")
    s.add_argument("--keep", action="store_true", help="leave the project in the temporary folder")
    s.set_defaults(run=lambda a: editor_check.main(a.godot, a.keep))
    args = patch.finish_common(p.parse_args(argv))
    return args.run(args) or 0


if __name__ == "__main__":
    sys.exit(main())

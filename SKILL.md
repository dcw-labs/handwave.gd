---
name: handwave
description: Work with handwave.gd, the in-game debug overlay for Godot 4. Use when the user has pinned notes in their running game, mentions F2 pins, .handwave/, annotations.json, handwave_patch.json or a ticket bundle, asks you to fix or move or light something they pointed at in the game, or asks you to adapt handwave.gd to their project.
---

# handwave.gd: operating skill

This file is plain Markdown with a name and a description at its top. Put it where your agent reads skills, rules
or instructions from, or tell the agent to read it. The same text, kept current with the code, is printed by:

```sh
python3 addons/handwave_gd/cli/handwave.py --skill
```

Prefer that command when the addon is installed: it matches the installed version.

## What it is

handwave.gd is a debug overlay inside a running Godot 4 game. A person plays, presses `F2`, points at a thing and
pins a note on it. You read the pin, try a fix live through one JSON file, and only then change the source. You do
not need to start Godot. Everything is files and one CLI (Python 3, standard library only). With tools and no
shell, use the MCP server instead (see "With MCP and no shell"): the same files, the same rules.

```sh
HW="python3 addons/handwave_gd/cli/handwave.py"      # run from the Godot project's root
```

## The loop

1. **Read.** `$HW pins --open`. Each pin has a note, tags, the scene key, the target's key, the builder line that
   made it (`built file.gd:line in fn`) and what the sensors measured (`diag light / overlap / matte / frame`).
   Open the pin's picture (`img`) and look at it before you act. A `patch` line under a pin means the live patch
   already holds an entry for that target: the person changed it in the game. Read `$HW show` before you plan.
   What they did by hand is to be promoted, not done again.
2. **Try it live.** `set`, `add-light`, `add-prop`, `add-actor`, `swap`, `hide`, `dup`, `env`. The open game shows
   the change within 0.5 s. Nothing in the project changes. Wrong? `revert "<scene>" "<key>"` puts the node back.
3. **Promote.** When the person says it looks right: `$HW promote "<scene>"` prints a diff for a hand-authored
   `.tscn` (`--apply` writes it) and the exact builder line to edit for a node made by code.
4. **Clear.** After the scene is reloaded or rebuilt: `$HW clear "<scene>"` snapshots the patch to `history/` and
   drops the scene's entries.
5. **Resolve.** `$HW pins resolve <id> --reply "what changed"`. The pin leaves the game's screen; the person finds
   it and your reply in the drawer under Show Done. `$HW pins clear-done` archives the resolved pins.

## Commands

```sh
$HW pins [--open] [--tag qa-agent] [--source agent|overlay|all]   # the pins; only those with a tag; only an agent's, or only the person's
$HW add-pin --scene "<scene>" --note "what is wrong" [--target "<key | node path>"] [--pos x,y,z | --pos2d x,y] [--tags Bug,Light]
            [--severity info|warn|blocker] [--qa] [--by qa-agent] [--screenshot shot.png] [--diagnostics '{"fps": 41}']   # a pin of your own
$HW show                                           # the live patch
$HW set "<scene>" "<key>" pos=1,0,2 rot=90 scale=1.2 hidden=true energy=3 range=6 attenuation=1.4 color=#ffb45a shadow=true
$HW set "<scene>" "<2D or UI key>" pos=320,210 rot_deg=15 scale=1.5,1.5   # a Node2D or a Control: canvas pixels, one angle
$HW add-light "<scene>" x y z energy=2 range=6 color=#ffb85c type=omni|spot
$HW add-prop "<scene>" res://path/model.glb x y z rot=45 scale=0.6 ground=true   # a new prop is solid; --no-solid for none
$HW set "<scene>" "<key | a1>" --solid            # a collider on a prop (--no-solid: walked through); an add by its id
$HW add-actor "<scene>" <actor_id> x y z facing=S  # ids come from the project adapter's actor_catalog()
$HW swap "<scene>" "<key>" res://path/other.glb
$HW add-zone "<scene>" box|sphere|point x y z size=2,2,2 role=trigger event=enter_cellar   # a trigger volume or a point
$HW wire "<scene>" "<key | a1>" role=door id=cellar target=cellar_key once=true          # a node's behaviour; name= takes a field out
$HW wire "<scene>" "<key | a1>" waypoints="1,0,2;4,0,2"                                   # its patrol path; --clear takes all of it out
$HW summary ["<scene>"]                            # each scene's entries in numbers
$HW hide "<scene>" "<key>"
$HW delete "<scene>" "<key | a1>"                  # an add leaves the patch; a built node gets delete=true (alias: del)
$HW delete "<scene>" "batch:boxes@0.00,0.00,0.00~35#0"   # a key with #i: one piece of a batch is folded away
$HW dup "<scene>" "<key or add id>" pos=x,y,z
$HW revert "<scene>" "<key | a1 | env>"            # alias: rm
$HW revert-scene "<scene>"
$HW env "<scene>" ambient_energy=0.3 sun_energy=0.7
$HW promote ["<scene>"] [--apply] [--clear] [--scene-file <tscn>] [--parent <node path>] [--no-editor]
$HW clear "<scene>"
$HW pins resolve <id> --reply "what changed"       # also: resolve <id> words...  (aliases: done, resolve-pin)
$HW pins clear-done                                # the done pins into annotations_archive.json
$HW state [--json]                                 # what the person looks at now (live_state.json); says when it is stale
$HW wires ["<scene>"] [--json]                     # each behaviour as When -> Action -> Target; a target that is missing or cannot take the action is flagged
$HW propose "<scene>" --note "why" --patch '{"set": {"<key>": {"pos": [2.1, 0, -3.4]}}, "add": [{"cat": "light", "pos": [4.2, 1.9, -2.7]}]}'
$HW propose "<scene>" --note "why" --from-dir /tmp/scratch   # a section you built with the live verbs and --dir /tmp/scratch
$HW propose "<scene>" --note "why" --id lamp-fix --patch '...'   # under your own id: safe to send again; refused once the person decided (--force)
$HW proposals [--pending]                          # what the person did with each: accepted, tweaked, dismissed
$HW proposals withdraw <id>                        # take a pending one back
$HW todo [list] [--pending] [--json]               # the playtest todo checklist for this run (checklist.json)
$HW todo set --title "..." "Step 1" "Step 2"       # replace the run's checklist (--append, or --items '<json>')
$HW todo add "<text>" [--scene <s>] [--target <key>] [--pin <id>]   # append one step (or update pending --id)
$HW todo check <id> pending|passed|failed|skipped [--note "..."]    # update one step's status under lock
$HW todo rm <id> | clear                           # remove one step, or clear the checklist
$HW set "<scene>" "<light key>" flicker=0.4 flicker_hz=8 flicker_style=candle|torch|lightning   # flicker=0: steady
$HW set "<scene>" "<sprite, 2D or UI key>" modulate=#ff8040ff                                  # a tint
$HW tags [list [asset]]                            # the person's own asset tags
$HW tags add|remove <res:// asset | actor:id> <tag> ...
$HW tickets                                        # exported ticket bundles, each with the pins on its target
$HW issue <ticket-001 | pin id>                    # a Markdown issue body, printed
$HW repro <ticket-001 | pin id>                    # the godot command that restores the pose
$HW view-pin <id> [--ttl 30] [--json]              # the running game goes to the pin: its place, its camera, its target locked
$HW bookmarks [list] [--scene <s>] [--json]        # saved hero camera views and their latest captures (bookmarks.json)
$HW bookmarks add "<name>" [--scene <s>] [--pos x,y,z --rot rx,ry,rz --fov 75] [--note "..."]   # save or update a view (defaults to live_state camera)
$HW bookmarks rm <id>                              # remove a saved view
$HW bookmarks view <id> [--ttl 30]                 # jump StageCam in the running game to a saved view
$HW bookmarks capture [--scene <s>] [--id <id>] [--auto-frame] [--wait] [--timeout 15]   # capture HUD-less PNGs (captures/bm-*.png) and center light readings for every view
$HW bookmarks auto [--on enter,hitch,dark] [--off ...] [--hitch-ms 33] [--max-shots 20] [--json]   # passive shots; no flag: read-only
$HW validate                                       # the folder's JSON against the schemas
$HW init [<project>] [--link] [--autoload=override] [--scaffold-adapter=<slug>] [--mcp] [--skill] [--agents]   # put the addon into a project and wire it
$HW --profile [<project>] [--json]                 # what the project looks like to the overlay; which hooks to fill in
$HW where                                          # which folder and project are in use
$HW --customize                                    # every extension point of the addon
```

## The JSON bridge

- **The folder** is `--dir`, else `$HANDWAVE_OUT`, else `[handwave] output/dir` or `[handwave] out_dir` in the project's settings, else the project's `HandwaveAdapter` `OUT_DIR`, else `./.handwave/`. `$HW where` prints it.
- **`annotations.json`** and `pins/pin-NNN.png` hold the person's pins, written by the game. On those you change
  only `status` and `reply`, and only with `resolve`. You add pins of your own with `add-pin` (see "Pinning what
  you found"): `source` says who made a pin, `"overlay"` the person and `"agent"` you.
- **`handwave_patch.json`** holds, per scene: `set` {key: fields}, `add` [entries], `swap` {key: asset}, `env`. Use
  the verbs. Do not hand-edit: each write is `.tmp` + rename under `<file>.lock` and bumps `rev`, which only goes up.
- **`tickets/ticket-NNN/`** has `ticket.md`, `repro.json`, `crop.png` and `full.png`, written when the person
  presses `B`.
- **`<scene>`** is a pin's `scene.key`. **`<key>`** is its `hit.src.key`: `<cat>:<id>@<x>,<y>,<z>`. `#i` is an
  element of a batch, `~n` a twin on one spot, `add:a1` a thing the patch added. Quote both in the shell.
- **Values are absolute, in world space.** `pos=1,0,2` puts the node there. Never a delta. A `Node2D` or a
  `Control` (a key that ends `,0.00`, cat `sprite2d`, `ui`, ...) takes `pos=x,y` in canvas pixels, `rot_deg=<deg>`
  and `scale=sx,sy`.
- **`solid`** on a `set` or an `add`: the player walks into the prop (`--solid`) or through it (`--no-solid`).
  The game gives a prop with no collider a `StaticBody3D` with one box; a game with its own walkers answers in
  `HandwaveAdapter.set_solid`.
- **`live_state.json`** gives you the scene, camera, mode, targets, patch counts, zones and proposal states
  while the overlay is open. Read it with `state`. A player who chooses **Guide** adds a `beacon` with a destination
  and distance. You can offer a destination by referencing a pin or target in a reply or checklist step.
  Only the player can enable **F6 → Live Track**. With F2 closed, this keeps the scene and available player pose
  live at up to 1 Hz. Camera, targets, zones and proposals need F2 open. Treat a closed snapshot without
  `tracking`, or one from a stopped game, as stale. Never write this file.
- **`proposals.json`** holds patches that are not applied yet. You add one with `propose`; the game sets its
  `status` when the person chooses. Never set a status yourself. Other agents write it too: every write reads
  the file again under its lock and changes one proposal, so nobody's is lost.
- **`editor_state.json`** is written by the open Godot editor (the handwave.gd plugin): the open scenes, the
  active one, the unsaved ones, the selected nodes. `state` prints it as the `EDITOR` line; it is there with no
  game running. Its `hud` key (`playtest` or `tools`) is the game's own: which HUD `F2` opens.
  **`editor_queue.json`** is written by `promote --apply` alone. Never write either yourself.
- **`view_pin.json`** is "go to this pin": written by `view-pin` and by the editor panel's `▶ In Game`, read by
  the game. See "Going to a pin".
- Field reference: `docs/SCHEMAS.md`; machine-readable: `addons/handwave_gd/schema/`.

## Propose or apply

- **The person asked for it** ("move the bench out of the doorway"): apply it. `set`, `add-*`, `wire`, `delete`.
- **It is your idea**, or you are not sure which of two things they meant: `propose` it, with a note that says
  what it is for. The game draws it as gold ghosts with a card. Then read `proposals`:
  - `accepted`: it is in the live patch. Go on to `promote` when they say it is right.
  - `tweaked`: it is in the live patch and the person changed it by hand. Read `show` before you do anything
    else: their values are the ones to promote.
  - `dismissed`: do not propose the same thing again. Ask, or try something else.
  - still `pending`: the overlay is closed or they have not looked. Do not apply it behind their back.
- A proposal's `patch` has the shape of one scene's section of `handwave_patch.json`. An add needs no `id`.
- Give a proposal your own id (`--id lamp-fix`, the tool's `id`) when you may send it twice: the second call
  brings the pending one up to date and adds none. Once the person accepted, tweaked or dismissed it, the call is
  refused. `--force` makes it pending again: only when the person asked to see it again.
- `$HW state` first tells you which scene is on screen (`SCENE`) and what is locked: propose for that scene.

## Wires

`$HW wires` prints each node that carries behaviour as one sentence, from the running game and from the patch:

```
WIRE CellarDoor (Main zone:CellarDoor@1.00,0.00,1.00, box, from the game)
     When the door is used (once) -> Open -> Target Hatch   [target ok]
WIRE Plate (Main add:a2, sphere, from the patch)
     When the player enters -> Choose an action -> Target vault   [MISSING TARGET: no node has that id, name or key]
WIRE LanternZone (Main node:LanternZone@-4.40,1.00,2.60, box, from the game)
     When the player enters -> Open -> Target Table   [METADATA ONLY: Table has no 'open' action]
```

The middle word is the action: the patch's `event` (`$HW wire "<scene>" "<key>" action=turn_off` writes it).
`Choose an action`: the node has a role and no action yet. A `target` names another node by its behaviour's `id`,
else its node name, else its key. Fix a missing one with `$HW wire "<scene>" "<key>" target=<id>`, or tell the
person to press `Choose replacement` in the Behavior drawer and click it. `METADATA ONLY`: the target is there and
the game runs no such action on it. Nothing happens in the game until its code handles that action
(`HandwaveAdapter.supported_actions()` says what it does), or the wire gets another target.
`[target unverified]` means no game is running to ask. A wire the person made with a `Recipe` pill of the drawer
(`Switch a light when I enter`) is an ordinary wire: role, action and target in one patch entry, read here as any other.
So is `Place wired light` (`L` on a trigger zone): one `add` of a light named `WiredLight_<id>` and the zone's wire to it.

## With MCP and no shell

`addons/handwave_gd/mcp/server.py` speaks MCP over stdio (Python 3, no packages, no port). `$HW init --mcp` writes
its entry into the project's `.mcp.json` and `.agents/plugins/handwave/mcp_config.json`; `$HW init --skill`
writes this manual into `.agents/skills/handwave/SKILL.md`, and `$HW init --agents` wires both so shell and MCP
agents share the same live folder. Any MCP client that reads those files starts it. By hand:

```json
{"mcpServers": {"handwave": {"command": "python3", "args": ["addons/handwave_gd/mcp/server.py"],
                             "env": {"HANDWAVE_OUT": ".handwave"}}}}
```

| Tool | The same as | Writes |
|---|---|---|
| `handwave_scene_snapshot` | `state --json` (with `editor`: what the open Godot editor shows) | nothing |
| `handwave_list_pins` | `pins --open` (`all: true` for every pin; `tag`, `source` narrow it) | nothing |
| `handwave_add_pin` | `add-pin` (`scene` and `note` are needed; returns the pin's `id` and the file's `path`) | `annotations.json`, and the picture's copy |
| `handwave_inspect_wires` | `wires --json` | nothing |
| `handwave_propose_patch` | `propose` (`id`, `force`: `--id`, `--force`) | `proposals.json` |
| `handwave_apply_patch` | `set`, `add-*`, `wire`, `delete`, `revert`, in one write | `handwave_patch.json` |
| `handwave_promote` | `promote` (`apply: true` is `--apply`; `editor: false` is `--no-editor`) | `.tscn` files, only with `apply: true`; a scene the editor holds goes through the editor (`live`, `unsaved`) |
| `handwave_view_pin` | `view-pin <id>` (`ttl`: seconds the request waits for a game) | `view_pin.json` |
| `handwave_get_checklist` | `todo --json` (`pending_only: true` for pending steps) | nothing |
| `handwave_set_checklist` | `todo set` / `todo clear` (`mode`: `replace`, `append`, `clear`) | `checklist.json` |
| `handwave_get_events` | `events --json` (`since` cursor for new messages, pins/moments, proposal decisions, failed todos, passive `capture` shots) | nothing |
| `handwave_reply` | `reply <msg-id> "<text>"` (optionally linked to `proposal`, `pin`, `checklist`) | `requests.json` |
| `handwave_set_agent_status` | `agent-status <status>` (`listening`, `working`, `idle`, `offline`) | `agent_state.json` |
| `handwave_list_bookmarks` | `bookmarks --json` (optional `scene` filter; returns saved poses, screenshot paths, center light readings) | nothing |
| `handwave_set_bookmark` | `bookmarks add` / `rm` (`mode`: `upsert` or `remove`; defaults to `live_state.json` camera when omitted) | `bookmarks.json` |
| `handwave_view_bookmark` | `bookmarks view <id>` (jumps StageCam in the running game to a saved view) | `bookmarks.json` |
| `handwave_capture_bookmarks` | `bookmarks capture` (HUD-less PNGs in `captures/bm-*.png` + center light readings; optional `wait`; `auto_frame` is `--auto-frame`) | `bookmarks.json` |
| `handwave_set_auto_capture` | `bookmarks auto` (`on_enter`, `on_hitch`, `on_dark`, `hitch_ms`, `max_shots`, cooldowns; no setting: read-only) | `bookmarks.json` |

Every rule in this file holds for the tools too. `handwave_promote` returns a `scope_note` for each entry: read
it to the person before you apply.

## Pinning what you found

A QA pass, a playtest script or a check of your own fix finds things nobody pinned. Pin them: the person reads
them in the game and in the editor, beside their own.

```sh
$HW --by qa-agent add-pin --scene "Main" --note "the lamp over the bar is dark" --target "light:BarLamp@-1.82,1.38,-2.35" \
    --severity warn --tags Bug,Light --diagnostics '{"light_total": 0.08}'
$HW --by qa-agent add-pin --scene "Main" --note "the minimap covers the health bar" --pos2d 1240,12 --severity blocker --screenshot shot.png
```

- `--scene` is a scene key (`$HW state`: `SCENE`). `--target` is a key or a node path; with a key and no `--pos`
  the disc stands on the key's own place. `--pos` is world space. `--pos2d` is viewport pixels, for a HUD or a 2D
  screen. With no place at all the pin is listed and has no disc.
- `--severity`: `info` (worth a look), `warn` (wrong), `blocker` (cannot ship). One honest level.
- The pin gets `source: "agent"` and, since `--by` names an agent, the tag `qa-agent`. The game shows it as a
  cyan disc marked `QA`; its drawer and the editor's `Pins` tab list `All`, `Mine` or `QA Agent`. A playtester's
  HUD starts on `Mine`: your pin is behind `QA Agent (N)` there, and its disc shows when the person clicks it.
- A pin with `"kind": "moment"` is the person's `Mark moment` (`F4`): no node was pointed at and the note may be
  empty. Read its picture (the whole frame) and its `camera`; `view-pin <id>` goes there.
- A pin with `perf` carries the frames around it (`p95_ms`, `max_ms`, `spikes`, `worst.site`: the builder line of
  the worst frame's new nodes). A pin with `measure` carries the person's Tape Measure span: `distance`, `horiz`,
  `vert` and a `grade` against the player (`PASS`, `TIGHT`, `BLOCKED` for a gap; `CLEAR`, `LOW` for headroom).
  `pins` prints both; `state` prints a kept span as `MEASURE`.
- It is appended under the file's lock: the person's pins are written back as they were read. Never edit
  `annotations.json` by hand.
- Read yours back with `$HW pins --source agent` (the tool: `source: "agent"`), the person's with
  `--source overlay`. Resolve one when it is fixed, as any pin: `$HW pins resolve <id> --reply "..."`. The person
  resolves one with a click.
- A pin is a note. It changes no scene. To show a fix, `propose` it; to make one they asked for, apply it.

## Reading a folder of pins (triage)

- **What only reads:** `pins` (the list), `show`, `summary`, `state`, `wires`, `proposals` (the list), `todo` (the list), `events`, `agent-status` (with no status), `tickets`,
  `issue`, `repro`, `validate`, `where`, and `promote` with no `--apply` and no `--clear`. Every other verb writes the folder. To study a folder you
  must not change, copy it and pass `--dir <the copy>`. From outside the project, `promote` takes
  `--repo <the project>`.
- **Sort each pin first.** It is about the scene (move, light, swap, delete: a patch, then a promote), about the
  game's rules (a change in code), or about the tool ("I can't delete this", "how do I ..."). A pin about the
  tool gets a reply that says how, or a bug report for handwave.gd. It gets no patch.
- **The chain.** `built a.gd:2797<1164<427 in fn` reads outermost first: line 2797 is in `fn`, the last number
  is where the node was added. A deep chain starts in a dispatcher; the line to edit is the first one that names
  the thing. `promote` prints each frame with its source line.
- **Keys.** A key is where the builder put the node, so it holds while the scene is built the same way. `~n`
  (a twin on one spot) is tree order: after a builder edit, take the key from a new pin. Batches that all stand
  on the origin share one key and differ only by `~n`.
- **`hit` is not the node's place.** `hit` is where the pointer's ray met the thing. The node's own place is in
  its key and in `hit.node_transform`.
- **A ticket with no note.** `B` alone records the place and the readings. `tickets` lists the pins on the same
  target; the person's words are there.
- **A world built at run time.** When a pin's `scene.file` is a shell scene that only runs the world, nothing of
  that world is in a `.tscn`: `promote` writes nothing and plans from the pins, from each entry's own `src` (the
  game writes the builder's chain beside every edit it makes) and, for a key none of them knows, from `maybe`
  lines: the source lines that name the node's id, the ones at the key's place first.

## Promotion paths

| The node | What `promote` does | What you do |
|---|---|---|
| In a hand-authored `.tscn` | Edits only that node's section: `transform`, `visible`, `light_energy`, `omni_range`, `light_color`, a new node, a new `ext_resource`; a `Node2D`'s `position`, `rotation`, `scale`, a `Control`'s offsets. Prints the diff. | Read the diff. `--apply`. Ask for a scene reload (`Shift+F5`), then `clear`. |
| Made by a builder script (the pin shows `built file.gd:line`) | Prints `EDIT file.gd:line` and the new call, or `DELETE`, or a `WRITE` line for a new thing. Writes nothing. | Make that edit. Rebuild. Then `clear`. Run `promote` before you edit: its line numbers are from the last build. |
| One piece of a batch (`#i`) | Prints `DELETE BATCH INSTANCE #i` with the call chain. Never touches a `.tscn`. | Take that piece out of the list the call batches. |
| In a world built at run time | Prints `FILE ... runs this scene, but ... built at run time`, then the builder plan. Writes nothing. | Use the chain, or the `maybe` lines, to find the call. Rebuild. Then `clear`. |
| Placed from the game's own data | Prints the values. | Follow the project's notes; see `docs/CUSTOMIZE_WITH_AI.md`. |

`promote` prints a `SCOPE` line for every entry: what making it permanent changes. Say it to the person before
`--apply`:

- `Changes levels/inn.tscn wherever it is loaded`: every place that uses that scene file changes.
- `Changes batch piece #14 only`: one instance of a batch; the list the builder batches is edited by you.
- `Runtime-built script line town.gd:3`: a script builds it; you edit that line, `promote` writes no script.

A change of 1 cm or 0.1 degree or less is marked `[jitter <1cm?]` and left out: a click on a pin nudges a node that
little.

### A scene that is open in the Godot editor

`promote --apply` does not write a `.tscn` that the open editor holds: the editor would ask to reload it, or the
person would save their copy over yours. It sends the edit to the editor (the handwave.gd plugin), which applies
it as one undo step. You do nothing different; read what it prints:

- `LIVE levels/inn.tscn: Applied live in open Godot Editor (Ctrl+Z undoable)`: it is in the editor.
- `WROTE levels/inn.tscn (saved by the editor ...)`: the scene had no unsaved edits, so the editor saved it. The
  file holds the promotion. The editor writes its own formatting, so the file's diff is wider than the one printed.
- `NOTE levels/inn.tscn is NOT saved`: the scene had unsaved edits of the person's. The file on disk is as it
  was. Tell the person to save in the editor (Ctrl+S). Do not `clear` the scene and do not commit until they have.
- `STOP ... the editor refused the edit: ...` (a non-zero exit): nothing was written, there or on disk. The reason
  names a node. Mostly it was renamed, moved or deleted in the editor and not saved: ask the person to save, then
  run `promote` again.
- `STOP ... the editor gave no answer`: a dialog is open in the editor, or it is busy. Nothing was written. Run it
  again. `--no-editor` writes the file on disk whatever the editor holds: only when the person says so.

`$HW state` says before you promote: `EDITOR live pid 4711: active res://levels/inn.tscn; open inn.tscn*, ...`
(`*` is unsaved). The person also sees the pins in the editor, in the `Pins` tab of the `Handwave` bottom panel, and can
resolve one there: a pin may be `done` with `resolved_by: "editor"`. The `Scene Edits` tab beside it applies or
discards patch entries by hand: an entry you wrote may be gone from the patch with `by: "editor"`.

## Going to a pin

`$HW view-pin <id>` (the tool: `handwave_view_pin`) sends the running game to a pin: the pin's place, the game
paused with the StageCam on the pin's camera, the pin's target locked. It writes `view_pin.json` and nothing else.
The game reads it within half a second, with its overlay collapsed too; a game started within `--ttl` seconds
(30 by default) goes there as well. The panel's `▶ In Game` button writes the same file.

- Use it to look at a fix from the angle the pin was made at: `$HW view-pin 8`, then `$HW state` (the camera, what
  is locked), or a picture if you may take one.
- It moves the person's view and pauses their game. Ask first, unless they asked you to show them the pin.
- `VIEW pin #8 ...` is the write, not the arrival. `$HW state` shows `MODE ... stage=true` and the pin's camera
  once the game is there. No change after a few seconds: no game is running, or its build has no overlay.
- A game with rooms, levels or seeds gets to the pin's place through its adapter's `restore_repro`. Without that
  hook the camera is posed in whatever place the game is in.

## Camera views

`bookmarks.json` holds the scene's saved views. A capture (`$HW bookmarks capture --wait`) visits each one in the
running game and writes a HUD-less picture and the light at its centre.

- **No views yet is fine.** A capture of a 3D scene with none frames four starter views first, from the room
  itself: `auto-entry` (the game's camera), `auto-wide`, `auto-light` (the strongest light) and `auto-dark` (the
  dimmest floor cell). `--auto-frame` frames them again. They are ordinary views: `rm` or replace any of them.
- **Stale views.** `bookmarks` marks a view `(stale)` when it was never captured or the patch changed since. After a
  fix, capture again before you judge it.
- **The person comes first.** While they play, the game does not take their camera: it holds the request,
  `request.status` reads `deferred`, and a toast offers `Run now`. `--wait` then ends with `held by the game`; the
  capture runs when they press it or open Tools or StageCam. Unanswered, it expires as a `last_capture` with
  `status: "expired"`. Only the person can set `Unattended`; the CLI and the tools refuse it.
- **Ask with views.** A message sent with `+ Views` carries `views: [{id, name, image, light}]`: open the pictures
  (relative to the folder) before you answer.
- **Passive shots.** `$HW bookmarks auto --on hitch,dark` turns on quiet shots of the player's own frame: the first
  arrival in a scene, a frame over `hitch_ms` (with draw calls and nodes added), a spot the player stands unlit in.
  They never move the camera, keep at most `max_shots` pictures (`captures/auto-<NNN>.png`), and arrive in `events`
  and `listen` as `capture` events (the cursor's `shot=` part). Turn on what you will look at, and off when done.

## Safety rules

- **Patch first, promote second.** Do not edit a `.tscn` or a builder for a pin until the person has seen the live
  patch, unless the pin asks for a rule change in code.
- **Never edit a baked `.tscn`** (its nodes carry `metadata/src`). The next build overwrites it. Edit the builder.
- **Never edit by hand a `.tscn` the editor has open** (`$HW state`: `EDITOR ... open`). `promote --apply` sends the
  edit through the editor; a file written under it is lost at the person's next save.
- **`clear` only after the reload or rebuild.** A promoted `add` left in the patch shows twice.
- **One pin, one `resolve`, one honest reply.** Do not resolve what you did not fix. Say what changed, with numbers.
- **Propose what was not asked for.** A change the person did not ask for goes through `propose`, not `set`.
- **Do not start a second Godot** while the person's game is open, unless asked.
- **Do not post issues** unless asked. `issue` only prints Markdown.
- **Never commit** `.handwave/` or `override.cfg`.
- **Never edit `addons/handwave_gd/*.gd` to fit one game.** Write a `HandwaveAdapter` subclass in the project.

## Checking your own fix

```sh
$HW repro ticket-001
# godot --path . res://levels/inn.tscn -- --handwave-repro=ticket-001
```

Add `--handwave-shot=/tmp/after.png` to take one capture and quit, then look at the picture. Only do this when the
person's game is closed or they asked for it.

## Adapting handwave.gd to a project

When asked to "teach handwave about our game":

1. `$HW --customize` lists every hook, sensor, action, UI slot and theme token, with file, line and purpose.
2. Read `docs/CUSTOMIZE_WITH_AI.md` for recipes: scene keys, 2D and UI views, custom light models, prop and actor
   catalogues, builder recipes for `promote`, HUD colours, keep-out volumes.
3. Write or extend the project's adapter (`res://tools/handwave_<game>/<game>_handwave_adapter.gd`). Override only
   what the game knows better than the default.
4. Verify: `$HW --selftest` and `godot --headless --path . -- --handwave-selfcheck`.

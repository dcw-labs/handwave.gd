# Roadmap

What handwave.gd has shipped, release by release, and what comes next. The detail of each shipped release is in
[CHANGELOG.md](../CHANGELOG.md); how the parts work is in [MECHANICS.md](MECHANICS.md) and
[VISION_AND_ARCHITECTURE.md](VISION_AND_ARCHITECTURE.md).

The rule that every release keeps: **the files are the interface.** The running game and the coding agent share a
folder of JSON files and nothing else. No socket, no daemon, and no agent's name in the code. Any agent that can
read and write a file can drive handwave.gd; v0.5 added a second way in for agents that have no shell, and it is
made of the same files.

Until 0.6 the rule also said "no editor dock". 0.6 puts two things in the editor, and the rule is now this: **the
editor is a third reader and writer of the same files, and nothing needs it.** The game, the CLI and the MCP
server work with the editor closed and with the plugin off. The editor is not a control surface for an agent: the
one write it takes from one is a promotion of a patch that was shown in the running game.

| Release | Name | State | What it is for |
|---|---|---|---|
| v0.1 | Point and pin | Shipped | See what a thing is and where it came from; leave a note on it for the agent |
| v0.2 | Sensors and the adapter | Shipped | Measure overlap, texels and time; run on any game through one seam |
| v0.3 | Carbon UX, then zero-config | Shipped (0.3.0 to 0.3.3) | Dress a room by hand, at speed; drop into any project and press F2 |
| v0.4 | Handpass | Shipped (0.4.0) | Wire behaviour: trigger zones, points, patrol paths, a node's gameplay metadata |
| v0.5 | Live Agent Mirror | Shipped (0.5.0) | An agent-agnostic MCP server, the game's live state, the agent's proposals shown in the game as ghosts, and `4 Wire` worked by hand |
| v0.6 | Open editor bridge | Shipped (0.6.0 to 0.6.4) | A promotion into a scene the editor has open lands in the editor as one undo step, not under it; the pins in the editor, with a jump to the builder line; from a pin to its place, in the editor's 3D view and in the running game |
| v1.0 | Public FOSS release | Shipped (1.0.0) | Playtester front door (`F4` Mark moment, Compact Playtest, `.zip` export/import), editor `Scene Edits` tab, agent QA pins (`add-pin`), 1-click setup banner, HUD & editor panel polish, and `@tool` demo room preview |

## v0.1: point and pin (shipped)

- `F2` opens an overlay in the running game. Hover shows a node; a click locks it.
- The picker needs no colliders: it meets a mouse ray with meshes, billboard texels, batch instances and light
  bulbs.
- Provenance: the script line that built each node, captured when the node is added.
- The light meter: each light's energy, distance, falloff, facing and shadow at a point, and why a spot is dark.
- Pins: `Ctrl+Click` writes a note, a picture and the sensor readings to `annotations.json`.
- The live patch: `handwave_patch.json` holds absolute values (`set`, `add`, `swap`, `env`); the game applies it
  within half a second, and taking an entry out puts the node back. A gizmo writes the same file.
- The CLI (`patch.py`): every live verb, with whole-file writes under a lock.

## v0.2: sensors and the adapter (shipped)

- `HandwaveAdapter`: every question the overlay asks a game goes through one class with working defaults. The
  core names no game.
- Replay (`F3`): the last 120 frames of the watched actors, to freeze and step through.
- The matte loupe (`M`): the 9 x 9 texels under the cursor, with fringe and draw order.
- Layer V (`O`): props that cut into each other, and the move that clears them (`C`).
- Tickets (`B`) and `--handwave-repro`: a bundle with a picture and the camera, and the command that goes back.
- `promote`: the patch into a `.tscn` as a diff (`--apply` writes it), or the builder line to change.
- The release strip: an export carries the boot stub and nothing else.

## v0.3: Carbon UX, then zero-config (shipped)

- **0.3.0** Co-Play Peek (the game keeps its keys) and the StageCam; Ghost Stamp; the docked asset shelf; `set`
  on 2D and UI nodes.
- **0.3.1** Resolved pins leave the screen; prop previews and tags; the Size row; light flicker; tint.
- **0.3.2** Delete, with undo and redo, in the game, in the CLI and in `promote`; a collapsed overlay that costs
  nothing a frame; the `F1` help card.
- **0.3.3** `handwave.py init` on any platform; `--profile`; a catalog of the project's props and actors read
  from the scenes' text, with no adapter; In Scene; the drop onto a surface, a ghost on a wall, a lamp's paired
  light, the drag's deadzone, snap and copy; floating and sunk props; the compare key; the Edits list; the
  three-project drop-in gate.

## v0.4.0: Handpass (shipped)

Props and lights say what a room looks like. Handpass says what it does.

- **`4 Wire`.** A mode on the strip (in 3D and 2D; not on a screen of Controls). It draws what no mesh shows:
  each `Area3D` and `Area2D` as its shape, each `Marker3D` and `Marker2D` as a cross, each node that carries
  behaviour as a tag, each patrol path as numbered pucks joined by dashes. A zone has its role's colour.
- **`+ Zone`.** A box or a sphere trigger volume (an `Area3D` with one shape) or a point (a `Marker3D`), stamped
  onto a surface like a prop, moved and turned with the gizmo, sized in the drawer. In the patch it is an `add`
  with `cat: "zone"` and `zone_size` or `radius`.
- **The Behavior drawer.** For the locked node in `4 Wire`, or after the card's `Wire` pill: `role` (`none`,
  `trigger`, `interact`, `door`, `spawn`, `camera`, `patrol`, `loot`, `custom`), `id`, `event`, `target`, `once`,
  `note`, and free `params`. A project adds its own fields (a `talk_id`, a `shop_id`, a faction) in
  `HandwaveAdapter.behavior_schema()` or under `"behaviors"` in `handwave.manifest.json`.
- **Paths.** `+ Waypoints`, then each click adds a point; drag a puck to move it. `waypoints` in the patch is
  `[[x, y, z], ...]` in world space. Undo and redo cover every step.
- **The CLI.** `add-zone`, `wire` and `summary`. `promote --apply` writes a zone as an `Area3D`, a
  `CollisionShape3D` and a shape sub-resource (or a `Marker3D`), and writes behaviour and paths as
  `metadata/handwave_behavior` and `metadata/handwave_waypoints`. A behaviour field that the node's own script
  exports is written as that property too. Metadata never breaks a scene: a node with no script for it carries it
  and nothing else changes.

What a game does with the metadata is the game's own code: read `get_meta("handwave_behavior")` where it builds
its triggers, or let `promote` fill the properties its scripts already export.

Not in 0.4.0: a zone on a 2D canvas is drawn but is not created or picked there; a shape other than a box or a
sphere on an existing `Area3D` is drawn as its bounding box.

## v0.4.3: flip up and angle snap (shipped)

- **Pitch.** A red ring on the gizmo turns the locked node about x; `X` and `Flip +90` stand a flat prop up.
- **Angle Snap.** `Off`, 5, 15, 45, 90 degrees on the strip, for every turn; `Snap Angles` on the card.

## v0.4.2: dogfood (shipped)

An agent read a folder of live pins with nothing but these documents, and a person played a town built at run
time from batches. What that found is fixed.

- **One piece of a batch** can be deleted, hidden, moved, turned and sized, and comes back as it was built.
- **A transform comes back to the bit** after Revert, `Ctrl+Z` and Revert Scene, under any parent.
- **`Solid`** on the card, `solid` in the patch, `HandwaveAdapter.set_solid`: a collider on a prop.
- **`Mute`** (`Ctrl+M`), the heat-map on every level where the view looks, and a guard on every filled polygon.
- **`promote`** writes nothing into a shell scene for a world built at run time, resolves a key through the
  entry's own `src`, prints the call chain, and offers `maybe` lines for a key nothing knows.
- **The agent's manual** says which verbs only read, how to sort a pin, how to read a call chain, and what a
  ticket with no note is.

## v0.5.0: Live Agent Mirror (shipped)

Before 0.5 the agent's side was the CLI: it needed a shell. Many people talk to an agent that has tools and no
shell, or want the agent's idea shown in the game before anything is written. 0.5 has both, and it works the same
from any MCP client and from any shell: **no vendor's name, API or format appears anywhere in it.**

### The design in one picture

```
running game (debug build)                 .handwave/                         any MCP client, any shell
  overlay writes  ------------------------> live_state.json   <---- reads ----  mcp/server.py   (stdio, Python 3,
  overlay watches <------------------------ proposals.json    <---- writes ---  cli/handwave.py  no packages)
  overlay writes  ------------------------> annotations.json  <---- reads ----
  overlay reads / writes <----------------> handwave_patch.json <-- writes ---
```

The MCP server holds no state and opens no port. Each tool reads or writes one of the files, with the same lock,
`.tmp` and rename, and `rev` rules as the CLI, because it calls the CLI's code. Stop the server and nothing is
lost; run two and they do not fight. The CLI works beside it, on the same files.

### What shipped

- **The server.** `addons/handwave_gd/mcp/server.py`: MCP over stdio (JSON-RPC 2.0, one message a line):
  `initialize`, `ping`, `tools/list`, `tools/call`. `handwave.py init --mcp` writes its entry into a project's
  `.mcp.json`; `init` without the flag writes no MCP file.
- **The tools**, each with a CLI verb that does the same:

| Tool | CLI | Reads or writes | What it returns or does |
|---|---|---|---|
| `handwave_scene_snapshot` | `state` | reads `live_state.json` | The scene, the camera, the mode, the locked and hovered targets with their readings, the patch's counts, the zones, the proposals' states. Live Track can share player movement with F2 closed. Otherwise a closed overlay or a stopped game gives the last state marked stale with the reason |
| `handwave_list_pins` | `pins` | reads `annotations.json` | The pins (open ones by default): note, tags, scene, target key, builder line, diagnostics, the picture's path |
| `handwave_inspect_wires` | `wires` | reads `live_state.json` and the patch | Each behaviour as `When -> Action -> Target`; a target that is missing or cannot take the action is flagged |
| `handwave_propose_patch` | `propose` | writes `proposals.json` | A scene, a note, an optional pin id and a patch section. The game shows it as ghosts with `Accept`, `Tweak` and `Dismiss`. Returns the proposal's id |
| `handwave_apply_patch` | `set`, `add-*`, `wire`, `delete`, `revert` | writes `handwave_patch.json` | Applies entries at once, as one write. For a change the person already asked for |
| `handwave_promote` | `promote` | reads the patch; with `apply: true`, writes `.tscn` files | The diff, the builder plan, and a `scope_note` for each entry. Never a builder script |

- **`live_state.json`** and **`proposals.json`**: their fields are in [SCHEMAS.md](SCHEMAS.md).
- **Ghosts.** A pending proposal for the scene on screen is drawn, not applied; `Accept`, `Tweak` and `Dismiss`
  are on its card, and the choice is written back for the agent to read. With the overlay closed, proposals wait.
- **The promote scope.** Every entry says, in plain words, what its promotion changes for good.
- **`4 Wire` by hand.** Role recipes, a field shown by role, `Details`, `+ Param`, the `Pick` eyedropper, wires
  with arrowheads and a missing-target badge, size handles on a zone, and `Test`.

### What makes it agent-agnostic

- **Transport:** stdio MCP is the one transport every MCP client speaks. No HTTP, no port, no token.
- **No client detection:** the server never looks at who called it. `by` in a proposal is a free string.
- **No required server:** every tool is a thin layer on a file. An agent with a shell and no MCP uses the CLI; a
  script with neither writes `proposals.json` itself, with the lock. All three see the same game.
- **No model in the loop:** the server calls no model and needs no key.

## v0.6.0: the open editor bridge (shipped)

`promote --apply` wrote a `.tscn` on disk while the editor could have that scene open, with unsaved edits. Since
0.5 an agent with no shell can do that with nobody watching. 0.6 closes it, with files only.

```
open Godot editor (the plugin)               .handwave/                          any shell, any MCP client
  bridge writes  ------------------------->  editor_state.json  <---- reads ----  handwave.py state, promote
  bridge reads   <-------------------------  editor_queue.json  <---- writes ---  handwave.py promote --apply
  pins panel reads / resolves <----------->  annotations.json                     (handwave_promote, apply: true)
```

- **Routing.** No live editor, or the scene is not open in it: the file is written on disk, as before. The editor
  has it open: the edit is sent to the editor and applied as one undo action. A refusal, or no answer by the
  request's own deadline, is an error, and nothing is written anywhere. `--no-editor` is the override.
- **One promote engine.** `tscn.py` makes the edit; `cli/editor.py` reads the scene before and after it into six
  operations on node paths; `editor/apply.gd` applies them. The editor resolves no key.
- **Saved or not.** A scene with no unsaved edits is saved after the apply. One with unsaved edits is left
  unsaved, and `promote` says so and does not clear the patch.
- **Another tab** is made the active one first: a scene's undo history and its unsaved mark work only there.
- **The editor in the snapshot.** `state` and `handwave_scene_snapshot` say which scenes are open, which is
  active, which are unsaved and what is selected, with or without a running game.
- **Pins in the editor.** A bottom panel lists the pins; a click opens the builder line or selects the node;
  discs in the 3D viewport; Resolve.
- **Inert** in a headless run and in an export from the command line.

**The line it does not cross.** handwave.gd is not an editor remote control. There is no tool and no verb that
makes a node of a given type under a given parent. The producers of editor operations are `promote --apply` and
the person's own click in the editor's Scene Edits tab, and their only input is the patch: things that were on
screen in the running game, placed by a person or accepted from a ghost. Scripts, reparenting, new scenes, project settings and running the game are not operations, and are
not planned.

Not in 0.6.0: the editor's camera in the state, a pin overlay on the 2D canvas, and framing a pin's node from the
panel (the editor has no API for its 3D camera).

**0.6.2: from a pin to its place.** The panel's `Load Open` lists every open pin of the project. `View 3D` opens
the scene a pin can be looked at in (the pin's own, or the one the project's `EDITOR_SCENES` names for a place
that is built at run time) and puts the 3D viewport's camera on the pin: the editor has no API for that camera,
so the viewport's own `Focus Selection` is called on a node with no owner that stands on the pin for a few frames.
`▶ In Game`, `handwave.py view-pin` and `handwave_view_pin` write `view_pin.json`; the running game goes to the
pin (its place through `HandwaveAdapter.restore_repro`, the StageCam on the pin's camera, its target locked), and
a game started in time goes there too. Still files and nothing else, and still no remote control: the request
names a pin the person made, and the game only moves its own view.

**0.6.3: a wire that says what it can do.** The Behavior drawer's field is `Action` (the patch's `event`), a
target is green only when the game can run the action on it (`HandwaveAdapter.supported_actions()`), amber when
the wire is metadata only and red when no node has the name. `Fired by`, `Affects` and `Signals` show what the
locked node is wired to, with its real Godot signal connections read-only. `Change target` previews the new wire
with the old one kept on screen, as one undo step. The demo's `LanternZone` turns a light off for real.

**0.6.4: a first wire in two minutes.** The demo's top bar has `Try the lantern`, a skippable exercise on that
zone: walk in, `Change target`, walk in, `Undo target`. A zone with no wire has a `Recipe` pill, `Switch a light
when I enter`: the pointer previews the sentence over a light and the reason over anything else, and one click
writes role, action and target as one undo step. A project declares its own in `HandwaveAdapter.wire_recipes()`
or under `"wire_recipes"` in `handwave.manifest.json`.

**1.0.0: the patch in the editor, with no command line.** The bottom panel is `Handwave`, with two tabs. `Pins`
is the panel as it was (now newest first, with `Pins (N)` on the tab, a clickable screenshot lightbox, two-row actions,
and `Enter` to resolve). `Scene Edits` lists `handwave_patch.json` scene by scene, each entry with what it was and
what it becomes in the open scene. `Apply` and `Apply All (This Scene)` write entries into the open scene as one
undo step and take them out of the patch; `Discard` asks first and leaves the scene; `Import playtest…`
merges a handwave folder or a `.zip` from another machine. `editor/patch_ops.gd` reads a key and makes the
operations by the rules of `cli/tscn.py`, so a team with no agent and a team with one get the same nodes.

**1.0.0: an agent's own pins, playtest todo checklists, and files no writer loses.** A QA agent (or a script) pins what it found:
`handwave.py add-pin` and the MCP tool `handwave_add_pin` append a pin to `annotations.json` with
`source: "agent"`, a `severity` (`info`, `warn`, `blocker`) and the tag `qa-agent`. The game and the editor's
`Pins` tab mark it `[QA]`, list `All`, `Mine` or `QA Agent`, and resolve it in one click. `pins --tag`,
`pins --source` and the tool's `tag` and `source` read them apart.

Playtest todo checklists (`checklist.json`) let an agent or developer push ordered test steps into a run (`todo set`,
`handwave_set_checklist`). The overlay opens a `Todo (done/total)` drawer where hovering a step reveals its full text
and context note, Pass / Fail (which auto-pins a frame and links `fail_pin`) / Skip write back under lock, and
`Pin HUD` keeps a click-through corner card on screen while `F2` is closed.

Under it, the two files that the game and agents both write are merged and never put back. The game's pin
writes and its `Accept`, `Tweak` and `Dismiss` read the file again under its lock and change one pin or one
proposal; `propose` does the same on its side. The game's lock is a folder named `<file>.lock`, which is
exclusive against the CLI's file of that name. `propose --id` makes a proposal safe to send twice, and does not
make one the person dismissed pending again without `--force`.

| Tool | CLI | Reads or writes | What it returns or does |
|---|---|---|---|
| `handwave_add_pin` | `add-pin` | writes `annotations.json` | Appends an agent's pin; returns its id and the file's path |
| `handwave_list_pins` | `pins --tag`, `--source` | reads `annotations.json` | The same list, narrowed by a tag or by who made the pin |
| `handwave_propose_patch` | `propose --id`, `--force` | writes `proposals.json` | A proposal under the caller's own id: repeatable, and refused once the person decided |
| `handwave_get_checklist` / `handwave_set_checklist` | `todo` / `todo set` | reads / writes `checklist.json` | Ordered playtest todo steps with context notes, Pass/Fail/Skip status, and linked `fail_pin` |

Still files and nothing else: an agent's pin is a note. It changes no scene.

## Active QA & co-building (Option A, lean)

Pins, proposals and checklists stay the core objects. Freeform chat and agent presence ride on two tiny files using the
same lock / `.tmp` + rename / `rev` protocol, with no sockets and no LLM client in the game:

- **`requests.json`** — freeform human/agent chat log only (optional references to `pin`, `proposal`, `checklist`,
  `scene`, `target`). Spatial capture stays on `annotations.json`.
- **`agent_state.json`** — single-writer presence file written by the agent/listener (`pid`, `status`, `summary`,
  `ttl`, `written`), checked for both TTL freshness and PID liveness so a dead listener shows `No agent`.
- **CLI vs. MCP split** — `handwave.py listen --timeout` blocks in the CLI (waking on new messages, pins/moments,
  proposal `dismissed`/`tweaked`, and checklist `failed`); MCP tools stay fast and stateless with a `--since` cursor.

Planned slices:

1. **Smarter existing loop** (done): diffed/attributed patch toast (`Focus` + `Undo`) in `_poll_files()`,
   proposal `reason` on Dismiss, and `tweaked_patch` feedback after `Tweak`.
2. **`requests.json`, `agent_state.json` and unified `listen`** (done): schemas, `cli/inbox.py`, CLI verbs
   (`events`, `listen`, `reply`, `ask`, `agent-status`), stateless MCP tools (`handwave_get_events`,
   `handwave_reply`, `handwave_set_agent_status`), and selftests.
3. **In-game `handwave_inbox.gd`, Ask box and `Pin HUD` presence** (done): `F6` (`handwave_ask`) quick Ask
   card (open or collapsed) with live agent presence, recent thread, clickable Pin/Target/Proposal links,
   removable Scene/Target/+Pin-frame chips, Compact Playtest proposal preview (`Proposal (N)` + `Review`),
   and presence/reply/proposal lines in the click-through `Pin HUD` corner card.
4. **Walking-and-building QoL** (done): `Shift+F5` reload-where-I-stand (`capture_reload_pose` /
   `restore_reload_pose` restores player position/rotation, StageCam/camera, and locked node), proposal variants
   (`--variants` / MCP `variants`, clickable option pills, `[` / `]` cycle in Tools, `chosen_variant` saved back),
   and `◀` / `▶` stepping between multiple pending proposals.
5. **Camera Bookmarks & Capture All Angles** (done): `bookmarks.json`, `handwave_bookmarks.gd`, in-game `Views`
   panel (`Alt+B` save, `Alt+1–9` / `◀` `▶` jump, `↻` update pose, `Ask` linked to view, HUD-less `Capture All`
   into `captures/bm-*.png` with center light readings), CLI `bookmarks [list|add|rm|view|capture --wait]`, and
   MCP `handwave_list_bookmarks` / `handwave_set_bookmark` / `handwave_view_bookmark` / `handwave_capture_bookmarks`.
6. **Views in the loop** (done): `Auto-frame` starter views (Entry, Wide, Hero Light, Darkest Spot) from the floors,
   the lights and a light probe, also when a capture meets a scene with none; stale views (`↻` on `Views`,
   `Capture All`, Ask's chip) after an edit; `Angles [1] [2] ...` on the proposal card beside the variants; Ask's
   `+ Views (N)` chip captures what is stale and attaches `views` to the message; a pin row's `☆` Save as View; an
   agent's capture waits for a person at play (`deferred`, a `Run now` toast, `Unattended` in Views or
   `handwave/bookmarks/unattended_capture`); passive shots on arrival, hitch and dark spot (`bookmarks auto`,
   `handwave_set_auto_capture`), ring-capped in `captures/auto-<NNN>.png` and read as `capture` events.
7. **`F3` Perf & Hitch Ticks + Spike Autopsy** (done): always-warm zero-allocation 120-frame perf ring (`frame_ms`,
   `draws`, `primitives`, `objects`, `nodes_added`, spawn `site`), amber (`>= 16.67 ms`) and red (`>= 33.3 ms`,
   `MARK_SPIKE`) ticks on the `F3` scrub timeline with contextual `◀ Spike` / `Spike ▶` jump pills (hidden when
   smooth), and automatic rolling perf telemetry on `F4` moments, `P` frame pins, `B` tickets, and `live_state.json`.
8. **Carry Mode + 2-Click Tape Measure** (done): the card's `Carry` pill (and `R` in StageCam) hides the locked 3D
   node and carries a see-through stand-in on the pointer through Ghost Stamp's surface snap, overlap colour and
   light reading, in Live too (the game keeps its letters: wheel turns, `PgUp` / `PgDn` lift, `Click` drops as one
   undo step with a lamp's paired light, `RightClick` / `Esc` / `Playtest` put it back with nothing written). The
   strip's `Measure` pill (`U` in StageCam) draws a span from two clicks with its XZ and height legs, graded
   against the scene's player collider (`PASS` / `TIGHT` / `BLOCKED` for a gap, `CLEAR` / `LOW` for headroom); a
   kept span goes into `live_state.json` and onto the next `F4` moment, `Ctrl+Click` pin or `Pin span`, and reads
   in `handwave.py pins` and `state` (`MEASURE`).
9. **AI / No-AI symmetry** (done): a view's `Ask` and `Unattended` show only while an agent is active; `F1` reads
   human-first with agent rows marked optional; the editor's `Pins` tab shows a pin's perf (spikes in the editor's
   warning or error colour, the worst frame's builder line) and its measured span with no command line.
10. **World Beacons and Live Tracking** (done). Walk to a pin, checklist target or reply with `Guide`.
    `F6 → Live Track` opts into player updates at up to 1 Hz with the overlay closed, for this run only.

## Later

Not scheduled. In the order they would change what a person can do:

- Zones on a 2D canvas: create, pick and size an `Area2D` in the game; wires and proposals' ghosts there.
- Size handles on a zone the scene built (a `zone_size` on a `set`), and a rotate handle for a box.
- A proposal's `swap` and `env` shown as ghosts, and a way to step through several pending proposals.
- Path keys for things that move (`path:<node path>`).
- Physics and navigation layers for the spatial sensor.
- An `EngineDebugger` relay for a debug build on a device that shares no disk with the agent.

Deliberately not planned: a network server inside the game, any posting of issues by the game itself, and
general editing of the editor's scene by an agent (see the line 0.6 does not cross).

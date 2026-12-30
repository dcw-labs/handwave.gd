# handwave.gd: vision and architecture

This document says why handwave.gd exists, how it is built, what holds today and what is planned. It brings
together three earlier papers (a product vision, a product and UX memo, and an engine blueprint, all from
2026-11-15) and updates them for the addon as it now stands in `addons/handwave_gd/`.

## 1. The idea: co-play, not prompting

Most AI help for game development makes you leave the game. You see a barrel clipping a door frame, you stop, and
you describe it in a chat window: "the barrel on the left is in the wall". The agent then guesses which node you
meant, which line placed it, and by how much it is off.

Web development solved this already. Tools that let you click an element in the live page and hand the agent its
selector, its source component and its box beat pasted screenshots by a wide margin, because the agent gets a
handle and a measurement, not a picture and a guess.

handwave.gd does the same for a running Godot game:

> Play normally. Point, freeze or scrub in context. The overlay captures what the thing is, where it came from and
> what its sensors read. The agent tries a fix through a JSON file and the open game shows it in half a second.
> What you approve is promoted into the scene file or the builder script.

How it differs from what exists:

| | Screenshot in a chat | Editor-side MCP servers and copilots | Godot's remote scene tree | handwave.gd |
|---|---|---|---|---|
| Where you work | A chat window | The editor's dock | The editor's debugger panel | The running game window |
| How a thing is named | "that dark guy near the bar" | A static `.tscn` node path | A click in a tree | A ray pick with a stable key, and the call site that built the node |
| Code-built and generated content | Not seen | Not seen | The generator's line is lost | Seen: the script stack is captured when a node is added |
| What is measured | Pixels | Inspector properties | Inspector properties | Light N·L and falloff, overlap depth and the vector that clears it, texel RGBA and fringe, draw order, 120 frames of actor state |
| The loop | Edit, restart, walk back | Editor RPC, run again | Tweaks lost on quit | A live patch file, a non-destructive revert, an explicit promote |
| Transport | Copy and paste | A socket server | Editor IPC | Atomic JSON files and a stdlib CLI |

One rule follows from the idea and shapes the whole tool: **patch first, promote second.** An agent does not edit a
scene or a builder until a person has seen the fix in the running game.

## 2. Principles

1. **The running game is the control surface.** Everything starts from pointing at what is on screen.
2. **Files are the product.** Two JSON files and a folder of pictures are the whole interface between the game and
   an agent. Any agent that can read a file and run a command can use it, with the game running or not.
3. **The core knows no game.** Every question about a specific game goes through one adapter class with working
   defaults.
4. **Deterministic handles.** A node has a key that is the same on every run, and a provenance that names a file
   and a line.
5. **Sensors over screenshots.** Where a question has a number (how dark, how deep, which texel, which frame), the
   overlay measures it and writes the number into the pin.
6. **Nothing ships.** A release build contains no part of the overlay that runs.
7. **Made to be customized by an agent.** Every extension point is tagged in the source and listed by one command.

## 3. Architecture

```
 running game (debug build)                          .handwave/                         coding agent
+---------------------------------------+     +---------------------------+     +----------------------------+
| handwave_boot.gd   debug guard        |     | annotations.json          | --> | handwave.py pins           |
|   -> handwave_overlay.gd              | --> | pins/pin-NNN.png          |     |                            |
|        input, state, edits, undo      |     |                           |     |                            |
|   handwave_ui.gd       HUD            | <-- | handwave_patch.json       | <-- | handwave.py set / add-* /  |
|   handwave_pick.gd     picker         | --> |   (polled every 0.5 s)    |     |   swap / hide / dup / env  |
|   handwave_src.gd      keys, call site|     |                           |     |                            |
|   handwave_light.gd    light meter    | --> | tickets/ticket-NNN/       | --> | handwave.py issue / repro  |
|   handwave_overlap.gd  Layer V        |     |   ticket.md  repro.json   |     |                            |
|   handwave_matte.gd    texel loupe    |     |   crop.png   full.png     |     | handwave.py promote        |
|   handwave_scrubber.gd 120-frame ring |     | history/                  | <-- |   -> .tscn (tscn.py)       |
|   handwave_gizmo.gd    transform gizmo|     +---------------------------+     |   -> builder edits         |
|   HandwaveAdapter  <- the game's own  |                                       |      (promote.py)          |
|   HandwaveTheme       subclass        |                                       +----------------------------+
+---------------------------------------+
```

### 3.1 The runtime

| Script | Role |
|---|---|
| `handwave_boot.gd` | The autoload. About twenty lines, no preloads. Frees itself unless this is a debug build, then loads the overlay by path. |
| `handwave_overlay.gd` | State, the input tiers, edits and undo, pins, the freeze, the demos. |
| `handwave_ui.gd` | The HUD and the canvas the world-anchored line work is drawn on. |
| `handwave_pick.gd` | View discovery; ray against boxes, triangles, billboard texels, batch instances and light bulbs; 2D items and `Control`s. No colliders needed. |
| `handwave_src.gd` | Provenance: the call-site capture in `node_added`, the asset, the place, the stable key. |
| `handwave_light.gd` | The light meter, the useful radius of a light, the heat-map's cells. |
| `handwave_overlap.gd` | Layer V: oriented footprints, the separating-axis test, the move that clears an overlap. |
| `handwave_matte.gd` | The texel loupe: 9 x 9 RGBA, fringe and leak texels, the alpha cut, the draw order. |
| `handwave_scrubber.gd` | The 120-frame ring: record, change marks, replay as state, freeze and release. |
| `handwave_pins.gd`, `handwave_patch.gd` | The two files: read, write, poll, apply, originals, orphans. |
| `handwave_ticket.gd`, `handwave_repro.gd` | The ticket bundle and `--handwave-repro`. |
| `handwave_zones.gd` | `4 Wire`: zones, behaviour metadata, paths, a target's lookup, wires and size handles. |
| `handwave_beacon.gd` | The player's chosen 3D destination, its projection and distance. |
| `handwave_mirror.gd` | Live Tracking and the Live Agent Mirror, `live_state.json` (what the overlay shows) and `proposals.json` (an agent's patches, not applied yet). |
| `handwave_gizmo.gd` | The transform gizmo and the clipped world-to-screen helpers. |
| `handwave_adapter.gd`, `handwave_theme.gd` | The seam to the game; the HUD's tokens. |
| `handwave_selfcheck.gd` | `--handwave-selfcheck`: the runtime's own checks on built-in fixtures. |
| `plugin.gd`, `editor/export_strip.gd` | The editor plugin: project settings and the export filter. |
| `editor/bridge.gd`, `editor/apply.gd` | The editor bridge: `editor_state.json`, `editor_queue.json`, and a promotion applied to the open scene as one undo action. Loaded only where a person sits at the editor. |
| `editor/pins_panel.gd` | The pins in the editor: the `Pins` tab of the `Handwave` bottom panel, the jump to a builder line or a node, the discs on the 3D viewport, `Load Open`, `View 3D` (the 3D viewport's camera on a pin) and `▶ In Game` (`view_pin.json`). |
| `editor/edits_panel.gd`, `editor/patch_ops.gd` | The patch in the editor, with no command line: the `Scene Edits` tab lists `handwave_patch.json` scene by scene with before and after, `Apply` writes an entry into the open scene as one undo action (through `apply.gd`) and takes it out of the patch, `Discard` takes it out only, `Import playtest…` merges another machine's folder or `.zip`. `patch_ops.gd` reads a key and makes the operations by the rules of `cli/tscn.py`, and uses no editor. |

### 3.2 Keys and provenance

When the game adds a 3D node, the overlay captures the script stack and keeps the frames that built it:
`at` is the call chain, outermost first (`world.gd:2772<2691<922`), and `fn` the builder function. A scene written
by a build step can carry the same record in `metadata/src`, so a node has the same provenance in the running game
and in its baked `.tscn`.

Every subject gets a key: `<cat>:<id>@<x>,<y>,<z>`. The category and id come from the node's class, scene file or
texture (or from the adapter), and the position is where the builder put it, to two decimals. So the key is stable
across runs for anything a builder or a scene places. Suffixes: `#i` an element of a `MultiMesh` batch, `~n` the
second and later nodes on one spot, `add:<id>` a thing the patch added. A key that no node has any more (a builder
moved the prop) is shown as an orphan with an offer to re-attach it, never dropped silently.

Known limit: the position in a key is taken when the node is first seen. That is right for placed things and wrong
for things that walk. Path-based keys for moving nodes are planned (section 6).

### 3.3 The picker and the sensors

The picker needs no physics. For each visual node it tests the ray against the local-space bounding box, then the
box faces or the triangle mesh; a billboard sprite is tested on its plane and by the alpha of the texel under the
cursor; a batch is tested per instance; a light has a screen-sized bulb. `Alt+Click` walks the stack of everything
under the cursor. With no 3D camera the picker works on 2D canvas items and on `Control` nodes.

The sensors each answer one question with a number and one line of cause:

- **Light meter.** For a point and the normal it is really shaded with: every light's distance, falloff, N·L and
  whether it is shadowed, a total, and a verdict (`GOOD`, `WEAK`, `DEAD`).
- **Layer V.** Oriented boxes in the floor plane with a height span, from each subject's meshes in its own space,
  so a turned prop is not swollen. Two solids that cut in more than 4 cm are an overlap, with the depth and the
  least move that clears it. Adapters add volumes no mesh shows: doors, walk lanes, blockers.
- **Matte loupe.** The source image's texel under the cursor and its 9 x 9 neighbours; fringe texels (partly
  transparent beside clear, or with dark or saturated colour) and leaks (colour under zero alpha); the alpha cut;
  the draw order among the sprites on that pixel, and any pair drawn in the wrong order for their depth.
- **Replay ring.** The last 120 frames of up to 32 watched actors in flat arrays sized once. A scrubbed frame is
  written back into the real nodes, so the game's own renderer draws the past frame and every other sensor works
  on it. Frames where something changed are marked on the timeline.

Replay restores state, not a simulation: it is exact for pose, frame, visibility and draw order, and it does not
rewind particles, freed nodes or shader time.

### 3.4 The file bridge

The folder is `res://.handwave/` by default (`--handwave-out=`, `$HANDWAVE_OUT` and the setting
`handwave/output/dir`, also written `[handwave] out_dir`, override it, in that order; an exported debug build uses
`user://handwave`). The CLI and the editor plugin resolve the same folder from the project root; both read the
project's adapter as text for an `OUT_DIR`, and neither runs it.

Both JSON files follow one protocol:

- A write is the whole file to `<file>.tmp`, then a rename, under a short-lived `<file>.lock`. A lock older than
  5 s is stale.
- Each file has a `rev` that only goes up.
- A reader that finds the lock, or half a file, waits and reads again.
- The game sees a change by the file's text, not its modification time, so two writes in one second are both
  applied.
- Before the game saves an edit of its own it reads the file again and keeps what another writer added.
- The CLI holds the lock across the read, the edit and the write of one verb, so two agents cannot lose each
  other's change.

Why files and not a socket:

| | Atomic JSON and a CLI | A socket into the game |
|---|---|---|
| Works when the game is not running | Yes: pins are read, patches wait | No |
| Survives a restart, a crash, a scene reload | Yes: the file is the state | Reconnect logic on both sides |
| Usable by any agent | Yes: read a file, run a command | A client for each protocol |
| Review and undo | Text you can diff; delete an entry to revert | State inside a process |
| Ports, firewalls, sandboxes | None | A port that agent sandboxes often block |
| Latency | One poll, 0.5 s | Tens of milliseconds |

Half a second does not matter when the other side is an agent that thinks for seconds. The edits that must feel
instant, a person dragging the gizmo, never go through the file: they happen in the game and are saved after.

The patch is non-destructive. For every node it touches, the game keeps the original values, so removing an entry,
or the file, puts the node back within one poll. Nothing in the patch edits a scene file or a script.

### 3.5 The CLI

`addons/handwave_gd/cli/`, Python 3 standard library only:

| File | Role |
|---|---|
| `handwave.py` | The one entry point: pins, live verbs, promote, clear, tickets, issue, repro, validate, `--skill`, `--customize`, `--selftest`. |
| `patch.py` | The file protocol and the live verbs. |
| `tscn.py` | A section-preserving patcher for text scenes. |
| `promote.py` | The builder planner, the project's recipes, the promote scope, `clear`. |
| `mirror.py` | The agent's side of the Live Agent Mirror: the state, wires as sentences, proposals. |
| `editor.py` | The agent's side of the editor bridge: the editor's state, the queue, a scene's edit as operations on node paths. |
| `editor_check.py` | `editor-check`: the bridge in a headless run and in a real editor. |

`addons/handwave_gd/mcp/server.py` is the same folder for an agent that has tools and no shell: MCP over stdio,
eight tools, each a thin layer on the modules above. It holds no state, opens no port and names no client.

It is Python and not GDScript on purpose: an agent runs it with no engine, no window and no display, while the
person's game keeps running.

### 3.6 Promotion

A live patch holds absolute world values on keys. Promotion writes them where the thing is really defined.

| The node | Path | Why |
|---|---|---|
| Is in a hand-authored `.tscn` and no build step wrote it | **Scene path**: `tscn.py` edits the node's section | The scene file is the source |
| Carries a call site (built by code, or baked: its `.tscn` has `metadata/src`) | **Builder path**: `promote.py` names the line and the new call | The scene is a build product; the next build overwrites it |
| Is placed from the game's own data | The values are printed; the game's tools write them | Only the game knows the format |

**The scene path.** `tscn.py` splits the file into sections at header lines, tracking brackets and strings so a
`[` inside a multi-line value starts nothing. It finds the node by the world position in the key (through the
transforms of its parents in the file), then by id where two nodes share a spot, then by a pin's node path. A world
position and rotation become the node's local `transform` through the inverse of its parent's world transform.
Lights get `light_energy`, `omni_range`, `light_color` and the rest by their real property names. An added prop is
a new `ext_resource` line (with the uid read from the asset's `.import` file) and a new instance node; a swap
changes one `instance=` in a header. Every other line keeps its bytes. The result is shown as a unified diff, and
written only with `--apply`.

**Through the open editor.** A `.tscn` that the open editor holds is not written on disk: the editor would ask to
reload it, or its own next save would write over the promotion. `tscn.py` still makes the edit, in memory.
`editor.py` reads the scene before and after it, section by section, into operations on node paths (`set`,
`unset`, `add`, `remove`, `swap`, `env`) and puts them in `editor_queue.json` with a deadline. The plugin applies
them to the open scene as one undo action, after it checked every one, and answers in `editor_state.json`. The
editor resolves nothing: a moved node carries its world transform, and the local one is worked out through the
parents the editor has now. A scene in another tab is made the active one first, because a scene's undo history and
its unsaved mark exist only there. A scene with no unsaved edits is saved afterwards; one with unsaved edits is
left for the person to save. The file the editor saves is in Godot's own formatting, so byte preservation holds on
the file path only.

**The builder path.** The key resolves to a record in a baked scene's `metadata/src`, or in a pin. `promote.py`
reads the builder's source at the recorded line, finds the helper call there, and rewrites only the arguments that
changed: an `EDIT` line with the new position, turn or scale, a `DELETE` for a hidden or a deleted node, a `WRITE` line for a
new light, prop or actor. Which helpers exist and which argument is which comes from the project's
`handwave_promote.json`. A call that moved since the last build is found again by its id and marked; one that no
longer matches is marked stale and not edited. A change of 1 cm or 0.1 degree or less is left out as jitter. The
CLI never writes a builder: an agent or a person makes the edit.

**Clear.** After the reload or rebuild, `clear` copies the whole patch to `history/` and drops the scene from it.
It never writes over an older snapshot.

Limits of the scene path, stated plainly: it computes transforms from the file, so a node whose parent is inside an
instanced sub-scene is reported and left alone (promote it in the sub-scene's own file); `ground: true` on an
added prop means the game lifted the mesh onto the floor at run time, and the scene file gets the origin, so the
height needs a look after a reload.

### 3.7 Tickets and repro

`B` writes a bundle to `tickets/ticket-NNN/`: `ticket.md` (ready to paste into an issue), `repro.json` (scene,
camera, player, target, sensor readings, the adapter's own state), `crop.png` and `full.png`. The Markdown is also
put on the clipboard. The game opens no network connection and holds no token: posting an issue is a person's
decision, made with their own tools. `handwave.py issue` prints the same body from a bundle, or from a pin.

`--handwave-repro=<id>` loads the bundle's scene, restores the camera, locks the target and opens the HUD, so a
teammate or an agent lands on the same view with one command; with `--handwave-shot=<png>` it takes one picture
and quits, which is how an agent checks its own fix.

Repro restores a pose, not a simulation. It is exact for placement, lighting, clipping and UI. Random state is
restored only where the game owns it and its adapter stores it.

### 3.8 The adapter seam

`HandwaveAdapter` is one class, `extends RefCounted`, with a method for every question the core has about a game:
which view to work in, what a scene is called, where the ground is, what counts as a builder frame, what a node
is, how a sprite shader bends its normals, what is in the prop and actor catalogues, where doors are, how to freeze
gameplay, where the game's HUD is. Each method has a default that works on an unknown game. A project overrides
what it knows better, in a file in its own tree, found by a project setting or by path and loaded with `load()`,
so the core compiles and runs with no adapter present.

The decoupling is checked, not asserted: the runtime selfcheck runs in a bare demo project that has none of any
game's classes. A core script that named one would not parse there.

`HandwaveTheme` is the same idea for looks: the core reads tokens, and an adapter may replace any of them.

### 3.9 Extension tags

Each extension point carries `## @handwave:<kind> <id> — <purpose>` above its declaration, with kinds `hook`,
`sensor`, `action`, `ui-slot` and `theme-token`. `handwave.py --customize` scans the addon and prints them as an
indexed map; adapter methods and theme tokens without a tag are listed from their signatures. An agent asked to
adapt the overlay to a game starts from that map, not from reading 9,000 lines. The contract is in `AGENTS.md`;
the recipes are in `docs/CUSTOMIZE_WITH_AI.md`.

## 4. The release guarantee

Three locks, each sufficient alone:

| Lock | Mechanism | Covers |
|---|---|---|
| The build | `handwave_boot.gd` frees itself unless `OS.is_debug_build()`. It has no preloads, so a release parses twenty lines and stops. | A release that somehow kept the files |
| The export | The editor plugin's export filter skips `addons/handwave_gd/**` (except the boot stub), the adapter's folder and the output folder for release exports, and for debug exports unless `handwave/export/keep_in_debug` is set. | The pack's contents |
| The project | `install.sh --autoload=override` puts the autoload in the untracked `override.cfg`. | `project.godot` itself |

The boot stub is kept in the export on purpose. With the autoload in `project.godot`, a release that lacked the
script would log a failed autoload at start. A stub that is present and does nothing is the honest version of
"zero": no overlay code runs or ships, and nothing errors.

With F2 closed and no active guides, tracking or other HUD elements, the overlay skips layout, captures one script stack for
each 3D node added, and does one `stat` of each of its files every 0.5 s (the scene is walked only when `F2` opens or
a patch is put on). Its timers use the wall clock, so they keep
time while the tree is paused or `Engine.time_scale` is zero. The setting `handwave/provenance/mode` decides when
the stack is captured: `always` (the default) from the start, `on_open` from the first `F2` (zero idle cost, at the
price of `untagged` nodes built earlier), `off` never.

## 5. What holds today

- 3D inspect, pick-through, provenance and keys; the light meter, rings and heat-map; pins with pictures.
- The live patch: set, add (light, prop, actor), swap, env, revert, orphans; the gizmo; 50 steps of undo.
- The 120-frame replay with change marks; the matte loupe; Layer V overlaps and the clearing move.
- The adapter and theme seams, with a selfcheck that runs with no game present.
- The CLI: every live verb, exclusive locking, `.tscn` promotion, the builder planner with project recipes,
  tickets, issues, repro commands, schema validation, the skill text and the customization map.
- The installer, with copy and symlink modes and both autoload modes.
- Ticket bundles, `--handwave-repro`, zero-config 2D and UI picking, the export filter and the demo project arrive
  with the runtime work that accompanies this document.

## 6. What is planned

Ordered by how much they change what a person can do:

1. **Live patching for 2D and UI.** Today 2D items and `Control`s can be picked and pinned. Patch fields for them
   (`offset_*`, `anchor_*`, `modulate`, a 2D transform) and the matching `.tscn` promotion come next.
2. **Path keys for things that move.** `path:<node path>` for nodes with a script or a physics body above them.
3. **Physics and navigation layers for the spatial sensor.** Layer P: the engine's own depenetration answer
   (`test_move`) and a visual-against-collider mismatch report. Layer N: off-mesh distance and door paths from the
   navigation map. Layer V stays the base because it needs no colliders.
4. **Clearance between two clicked things**, with a verdict against the player's width.
5. **A plan resolved by the running game**, so promotion can cross instanced sub-scenes: the game knows every
   parent transform and owner, and can write values with the engine's own formatter.
6. **Another transport over the same files**: an `EngineDebugger` relay for a debug build on a handheld or a
   phone that shares no disk with the agent. (The stdio MCP server for agents that have no shell shipped in 0.5.)
   Neither holds state; the files stay the truth.
7. **Idle cost**: an incremental node set and a provenance budget per frame for games that spawn constantly.

Deliberately not planned: a network server inside the game, any posting of issues by the game itself, and general
editing of the editor's scene by an agent. The editor takes one kind of write from an agent: a promotion of a patch
that was shown in the running game.

## 7. Engine facts the design rests on

- `Engine.capture_script_backtraces()` works inside `SceneTree.node_added` with no debugger attached (Godot 4.5
  and later). That is what makes provenance possible. The type name it returns is a parse error on older engines,
  which sets the version floor.
- `override.cfg` autoloads extend the project's own. That is what makes the untracked install mode possible.
- An autoload that is the tree's last child runs its `_process` after the game's, so the ring records each frame's
  final state.
- `get_tree().paused` is the freeze, not `Engine.time_scale = 0`: only a pause stops the game from reading input.
- A `.tscn` is line-oriented and its property values are written by one formatter, so a careful text edit of one
  section is the same as what the editor would save.
- The root of a scene in an editor tab that is not the active one is outside the scene tree. An undo action on its
  nodes goes into the editor's global history and does not mark the scene unsaved. So the bridge makes the tab the
  active one before it applies.
- A headless `--import` runs the enabled editor plugins, and its arguments show `--editor` and no `--import`. The
  display server's name is what tells a headless run.

## 8. Origin

handwave.gd began as an in-house overlay for one game's lighting and prop work, and was pulled out into a
standalone addon once the seam to that game was a single adapter class. The game still uses it, through its own
adapter, like any other project. That is the standing test of the design: the game that made the tool runs on the
public build with nothing private left in the core.

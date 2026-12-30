# Changelog

## Unreleased

- The new [handwave.gd logo](docs/BRAND.md) puts a pin in a waving glove. Box Weird, the floating crate
  from the demo, joins the README as our mascot.
- **World Beacons.** Choose `Guide` on a 3D pin, Todo step or Ask reply. Walk back with a distance marker
  and an off-screen arrow. It leaves the camera and game controls alone.
- **Live Tracking.** Turn on `Live Track` in `F6` for this run. With the HUD closed, `state` and
  `handwave_scene_snapshot` show position, facing, velocity and room when available. Updates are capped at 1 Hz.
- **StageCam free-fly.** Hover picking now pauses while right-click flying in `StageCam`, preventing the
  inspector card from flickering under the captured cursor.
- **Project defaults.** The CLI uses the project's `.handwave/` unless configured otherwise. To continue using
  a custom folder, set `HANDWAVE_OUT`. Runtime patches identify their writer as `handwave-runtime`.
  Put project-specific builder helpers in `handwave_promote.json`.

## 0.2.0

Fresh public release (`0.2.0`, re-versioned from the initial `1.0.0` snapshot) adding live agent inbox & presence,
native camera views & passive auto-capture, `F3` perf/hitch telemetry, carry mode, and a 2-click tape measure.

- **Live agent inbox, presence & proposal variants.** Added `requests.json` and `agent_state.json` with `F6` quick
  Ask box, live presence in `Pin HUD`, CLI `events`/`listen`/`reply`/`ask`/`agent-status`, stateless MCP tools,
  proposal variants (`--variants`, `[`/`]` cycle), and `Shift+F5` reload-where-I-stand.
- **Native camera views & respectful capture.** Added `bookmarks.json` and the `Views` panel (`Alt+B`, `Alt+1–9`,
  `Auto-frame` starter views, HUD-less `Capture All`, stale view badges, `+ Views (N)` in Ask, deferred/unattended
  agent capture, and ring-capped passive auto-capture on arrival, hitch, and dark spots).
- **`F3` perf & hitch ticks + spike autopsy.** Always-warm 120-frame perf ring with amber/red hitch ticks on the
  `F3` scrub timeline, `◀ Spike` / `Spike ▶` jumps, and automatic rolling perf telemetry on moments, frame pins,
  tickets, and `live_state.json`.
- **Carry mode, 2-click tape measure & No-AI symmetry.** Added `Carry` (`R` in StageCam; surface snap, foot-landing
  for `+ Prop` adds, and hidden card verbs while carrying), `Measure` (`U` in StageCam; two-click XZ/height span
  graded against the player collider and saved to pins/live state), human-first `F1` help, and perf/span details in
  the editor's `Pins` tab.

## 1.0.0

First public release: ready for others — the first run, the keys a game keeps, a HUD and editor panel that fit, and
one focused repository.

- **Setup banner.** The editor's `Handwave` panel shows an amber banner while the game has no `Handwave` autoload,
  with `Enable for Team (project.godot)` and `Local Only (override.cfg)`; it hides once either is done. Both, and the
  two `Project > Tools` items, confirm with the editor's toast.
- **The game keeps its clicks.** Collapsed, a middle click is the game's, and so is a `Ctrl+RightClick` that is on
  no pin. `Ctrl+Click` pins collapsed as before; `handwave/input/allow_collapsed_ctrl_click` off gives it to the game.
  `F2` and `F3` are the Input Map actions `handwave_toggle` and `handwave_scrub` (like `handwave_mark_moment`).
- `handwave/provenance/mode` works: `always` (the default), `on_open`, `off`. The export strip reads both names of
  the output folder setting and leaves `handwave.manifest.json` out of a release. The selfcheck is loaded only by
  `--handwave-selfcheck` and the drop-in check.
- **HUD.** The card scrolls instead of running off a short window, takes the click when a node is locked (no more
  fade and misclick between its pills; it fades only while a handle is dragged), shows the light meter as one line
  (`Light: 0.82 GOOD ▸`, opened by a click or `L Light`), and hides verbs that do not apply. The strip's `F2 Peek` is
  `Live`, the sensor pills show their keys in StageCam only, and the strip wraps on a narrow window. `F1` help is in
  two parts, Playtest and Tools, scrolls, and has a `?` pill on the Playtest bar. `Esc` closes the pins drawer.
  A normal scene node's card says `from scene (.tscn)`; `Layer V` reads `Overlap` everywhere a person sees it.
- **Editor panel.** Pins: newest first, `Pins (N)` on the tab, a larger picture that opens in a lightbox
  (`Open External`), the actions on two rows and off with no pin picked, `Enter` in the reply resolves. Scene
  Edits: `Import playtest…` as on Pins, `This scene` off at the start, `Discard` asks first, `Apply` is off on a
  Runtime Patch. Both side panels are formatted.
- **Playtest todo checklist (`checklist.json`).** Push ordered verification steps into a running playtest via
  `handwave.py todo set` (or MCP `handwave_set_checklist` / `handwave_get_checklist`, bringing the stdio MCP server
  to 10 tools). In-game, `Todo (done/total)` opens the checklist drawer where hovering any item shows its full text,
  scene, target, and context note; **Pass**, **Fail** (auto-pins a frame and links `fail_pin` back to the step), and
  **Skip** write under lock, and **`Pin HUD`** keeps a slim click-through corner card on screen while `F2` is closed.
- **Installer & release 1.0.0.** `install.sh` and `handwave.py init` accept `--local` as a short alias for
  `--autoload=override`. `plugin.cfg`, the CLI (`--version`), and `README.md` are at 1.0.0, with the Wave-Pin icon
  (`addons/handwave_gd/icon.svg`, `docs/media/handwave-icon.svg`) and refreshed 1.0 hero GIF
  (`docs/media/handwave-hero.gif`).

The launch loop, in the demo: a tester's note found again in the Godot editor, with no agent and no terminal.

- **The demo has a fourth bug: `FloatingCrate`**, a crate 1 m over the floor that the player walks under. It is
  a node of `demo_main.tscn` (the rest of the room is built in code), so the editor can open it. `Ctrl+Click`
  pins it, `Export playtest…` sends the pin, the editor's `Pins` tab imports it and a double-click selects the
  crate; lowered in the game (`Shift+G`), the move is on `Scene Edits` for `Apply`.
- The demos `launch`, `launch-export` and `launch-fix` (the demo adapter's) play that loop and take one picture
  each. `handwave.py editor-check` runs it end to end in a copy of the demo: a real game, the `.zip`, a real
  editor, the saved scene file. `$HANDWAVE_CHECK_SHOTS=<folder>` keeps its three pictures.
- **Fixed:** a double-click on a pin made on a prop that a scene instances selected a mesh inside the instance.
  It selects the instance, which is the node the open scene holds.
- `README.md` leads with that loop (Clip 1) and has the agent's workflow second (Clip 2).

The playtester's front door: one key for a moment, a bar of four pills, the person's pins first, one file to send.

- **`Mark moment` (`F4`, the input action `handwave_mark_moment`)** works with the HUD closed. At the press the
  frame on the screen is saved whole as the pin's picture and a pin goes into `annotations.json` with the scene,
  the camera and the player's place: `"kind": "moment"`, an empty note, a `hit` that names no node. Nothing has
  to be under the pointer, the game is not paused, and no key is taken. The toast `Moment saved · Add note`
  takes one click on `Add note` to write on that pin; the picture stays the frame of the press. A project binds
  the action in its Input Map to another key or to a pad button. `Ctrl+Click` pins a thing, as before.
- **`F2` opens Compact Playtest**: `Mark moment`, `Pin object`, `Review pins (N)`, `Tools`. The card, the bottom
  bar, the sensors and an agent's proposals are not shown there, and `Space`, `1`, `2`, `4`, `L`, `H`, `O`, `M`,
  `K`, `V`, the StageCam's and the gizmo's keys and a plain click are the game's. **`Tools`** opens the workspace
  that `F2` opened before, with its keys; its `Playtest` pill goes back. The choice is kept in
  `editor_state.json` as `hud` (`playtest` or `tools`), one key that the game sets under the file's lock and the
  editor keeps when it writes its state. A file the game alone wrote has `pid` 0 and is no editor to
  `handwave.py state`.
- **The person's pins first.** Compact Playtest lists `Mine`; Tools lists `All`. `QA Agent (N)` is in the drawer
  only while an agent's pin is open. It lists the findings and puts no disc on the world: a click on a finding's
  row shows that one disc, and `All` shows every disc. No toast announces an agent's pin in Compact Playtest.
- **`Export playtest…`** at the foot of the Review drawer says what it packs (`N pins · M screenshots · K scene
  edits`) and writes `handwave-playtest-<date>-<time>.zip` on the Desktop (else Documents; `$HANDWAVE_EXPORT`
  and the new adapter hook `export_dir()` name another folder). The toast names the file; its path is on the
  clipboard.
- **`Import playtest…`** is on the editor's `Pins` tab. It is the importer of `Import QA Bundle...`, and what
  came in is said on the `Pins` tab too.
- `handwave.py pins` lists a moment as one (`(a moment: no note yet)`, its camera for a place). The demos
  `playtest`, `moment` and `review` make the three pictures of this HUD.

A copy that stands where its original stands, one click to archive, and a half turn.

- **`Dup` (`Ctrl+D`, `Alt` on a handle) copies the locked thing where it stands.** The copy's place, turn and size
  are the locked thing's own, in the world. One piece of a batch is copied from the piece's place, not from its
  `MultiMeshInstance3D`'s origin (the floor), as a prop of the asset its `src` names, else of the file its mesh
  came from. A prop under a scaled parent keeps its size.
- **`Archive Done (M)`** is the drawer's pill for the resolved pins (it was `Clear Done`). It is there only while
  a pin is resolved, counts them, and one click moves them into `annotations_archive.json`, as
  `handwave.py pins clear-done` does. The two files have the shapes they had.
- **`Flip 180` (`V` in StageCam)** turns the locked 3D node half a turn about y. On one piece of a batch (a key
  with `#i`) the handles, the keys and `Flip 180` change that piece alone; its `set` holds the world `pos` and
  `rot_deg`, `Ctrl+Z` and `Ctrl+Y` step through them, and the next run puts the piece there again.

An agent's own pins, and two files that no writer loses a line of.

**QA pins**

- **`handwave.py add-pin --scene <scene> --note "..."`** appends an agent's pin to `annotations.json`: the next
  free number, `source: "agent"`, `status: "open"`, a UTC `time`, `by`, and a `severity` (`info`, `warn`,
  `blocker`). `--target` is a node key or a node path, `--pos x,y,z` a place in the world (a key's own place by
  default), `--pos2d x,y` a place on the screen, `--tags a,b` its tags, `--screenshot` a picture (copied to
  `pins/pin-NNN.<ext>`), `--diagnostics` a JSON object, `--room` the scene's room. The tag `qa-agent` goes on
  with `--qa`, or when `--by` names an agent.
- **`handwave_add_pin`** is the same as an MCP tool: it needs `scene` and `note`, and returns the pin's id and
  the file's path. The server has eight tools.
- **`pins --tag <tag>`** and **`pins --source agent|overlay|all`**; `handwave_list_pins` takes `tag` and `source`
  and says for each pin its `source`, `by` and `severity`. `resolve-pin` is one more name for `resolve`.
- **In the game.** An agent's pin has a cyan disc ringed in its severity's colour with `QA` over it, and a `[QA]`
  badge on its drawer row. The drawer's second line is `All`, `Mine`, `QA Agent (N)`; a pin the choice leaves out
  has no disc. A row's `✓` resolves the pin in one click, and `Ctrl+Z` opens it again. A pin on the screen
  (`pos2d`) is drawn at its pixels; a pin with no place is listed only.
- **In the editor.** The `Pins` tab marks an agent's pin `[QA]` with its severity, in the severity's colour, has
  a box with `All`, `Mine` and `QA Agent`, and shows who pinned it and its diagnostics. `Load Open` sets the box
  to `All`.
- The game's own pins say `"source": "overlay"`.

**Files with several writers**

- **`annotations.json`.** The game no longer writes back the list it holds. Every pin write takes the file's
  lock, reads the file again and changes one pin in what it read. A new pin whose number an agent's pin took
  while its note was open gets the next number, and its picture's name follows. `Ctrl+Z` and `Ctrl+Y` put back
  only the pins their step changed: a pin an agent added since stays.
- **`proposals.json`.** `Accept`, `Tweak` and `Dismiss` take the lock, read the file again and set one status: a
  proposal an agent added since the last poll is kept as it is.
- **`propose --id <id>`** (the tool's `id`). The same call again brings a pending proposal up to date in place
  and adds none; when nothing differs, nothing is written. A proposal the person accepted, tweaked or dismissed,
  or one that was withdrawn, is refused with its status. `--force` (`force`) makes it pending again, with
  `revived` and `was`.
- `Accept` and `Tweak` on a proposal whose patch an agent changed after its ghosts were drawn apply nothing: the
  proposal stays pending, the toast says so, and the new ghosts show at the next poll.
- **The lock is one writer's.** The game and the editor make `<file>.lock` as an empty folder, the one
  create-if-absent the engine has; the CLI makes it as a file with `O_EXCL`. Each fails over the other's, and
  each takes over a stale one of either kind.
- The editor's `Import QA Bundle...` holds the pins file's lock from its read to its write.

A wired light in one key, and a review tab that knows a place a script builds.

**The Behavior drawer**

- **`Place wired light at cursor [L]`.** With a trigger zone locked in `4 Wire`, `L` puts a new light 1.6 m over
  the place under the pointer (just off the face of a wall), with `+ Light`'s energy and range, and wires the
  zone to toggle it. The light and the wire are one undo step: `Ctrl+Z` takes both back, `Ctrl+Y` puts both
  back. The game reads the wire at the next walk in: no restart. The pill in the drawer's `Light` row puts the
  light on the cursor as a ghost, and the next click places and wires it.
- `L` works while `Switch a light when I enter` waits for its click, and the prompt names it. A click on a node
  that cannot take the recipe is refused in words as before, and writes nothing.
- In a game with no code to toggle a light, the light is placed and wired all the same, and the toast says the
  wire is metadata only and why.
- With no trigger zone locked, `L` is the light rings, as before.
- An add may hold `name`: its node has that name in the running game and in the scene a promotion writes. The
  wired light is `WiredLight_<id>`, so the wire still names it after `promote --apply` or `Apply`.

**`Scene Edits` on a place a script builds**

- Its edits are listed as `Runtime Patch (applies live on play)`, not as a fault: the scene's line, each row
  and the side panel say what that is, and that `Apply` is for `.tscn` scenes.
- **`Focus`** no longer stops at "no scene file holds it". It opens the scene the project's `EDITOR_SCENES`
  names for the place (its key, else the key's first part), with the 3D view on the edit. With no such scene it
  opens the builder line the entry's `src` or a pin names, in the script editor, as the Pins tab's `Jump` does;
  an add gets the nearest line its place names. With neither, it says the place is run-time only.
- A node that is not in the open scene and has a builder line: `Focus` opens that line.

**The whole review in the Godot editor: no agent, no Python, no terminal.**

**The `Handwave` bottom panel**

- The bottom panel is `Handwave`, with two tabs. `Pins` is the `Handwave Pins` panel as it was.
- **`Scene Edits`** lists `handwave_patch.json` scene by scene: moves, lights, adds, deletes, swaps, wires and
  the environment, each with what it was and what it becomes in the open scene (`energy 2.6 → 3.1`). `This scene`
  lists the open scene, or every scene. The tab's title holds the number of edits. The file is looked at once a
  second; `↻ Refresh` reads it now.
- **`Apply`** writes one edit into the open scene as one undo step (`Ctrl+Z`; the scene shows as unsaved) and
  takes it out of the patch. **`Apply All (This Scene)`** does that for every edit of the open scene, as one undo
  step: a row the scene refuses is named and left out, and the rest goes in. A field a node cannot take stays in
  the patch.
- **`Discard`** takes an edit out of the patch and leaves the scene file alone.
- **`Focus`** opens the edit's scene, selects its node and puts the 3D view on it.
- **`Import QA Bundle...`** merges a handwave folder, a `.zip` of one, or one `.json` into the project's folder:
  a pin keeps its number when it is free and gets the next one when it is not (with its picture), an add gets the
  next free id, a `set` joins its key's entry, and the same bundle twice brings nothing twice.
- The patch is copied into `history/` before every Apply, Discard and import, and the import reads such a copy
  back. An undo in the editor takes an edit out of the scene; it does not put it back in the patch.
- An entry of a node that a script builds at run time, or of one piece of a batch, says why it cannot be applied
  and names the script line.

**Under it**

- `editor/patch_ops.gd` reads a patch key against the open scene and makes `apply.gd`'s operations by the rules
  of `cli/tscn.py`: `handwave.py promote --apply` and `Apply` make the same nodes. It uses no editor, and
  `editor/apply_check.gd` runs its checks (`editor/edits_check.gd`) on a plain `UndoRedo`.
- `editor/apply.gd`: a value for a node that the same request brings into the scene (a swap's new instance) is
  put on that node before it enters the tree. An undo no longer writes it on a node that has left the tree, which
  made the editor log a path error.
- `by` in `handwave_patch.json` is `editor` after an Apply, a Discard or an import.

## 0.6.4

A first wire in two minutes: the demo teaches its lantern switch step by step, and a zone becomes a light switch
in one click.

**The Behavior drawer**

- **`Recipe`: `Switch a light when I enter`.** A zone with no action and no target shows the pill. A click arms
  the eyedropper: over a light the beam says `When you enter this zone, it toggles HearthFire.`; over a node that
  cannot take it, `Table cannot toggle a light.`, an amber box and no beam, and a click there writes nothing. The
  click on a light writes role, action and target as one undo step (`Ctrl+Z` or `Undo target` takes all three
  back); `Esc` writes nothing. The pill is dim, with what is missing in its tooltip, when no node of the scene
  can toggle.
- An undo of a wire on a zone that `+ Zone` added takes the metadata off the node too.

**For a game**

- `HandwaveAdapter.wire_recipes(subject)`, and `"wire_recipes"` in `res://handwave.manifest.json`: a project's
  own one-click wires, `{id, label, behaviors, pick, target_class, preview, refuse}`. A recipe writes ordinary
  `behaviors`: `handwave.py wires` and `handwave_inspect_wires` read it as any other wire.
- `HandwaveAdapter.keeps_click(view, screen)`: a click the game keeps while F2 is open, for a button of its own
  HUD that must work with the overlay up. Default: none.

**The demo**

- **`Try the lantern`** on the top bar: walk into `LanternZone` (`Lantern` goes dark), move the wire to
  `HearthFire` with `Change target`, walk in again (`HearthFire` goes dark), `Undo target`, and a last walk. The
  lamps are lit again before each walk, and `Skip` ends it at any step. All of it is in `demo/`.
- `SpareZone` is wired to nothing, for the recipe. `--handwave-demo=lesson | lesson-wire | wire-recipe |
  wire-recipe-refused | wire-recipe-applied` take the stills.
- `docs/QUICKSTART_STE.md` uses the drawer's names: `Action`, `▶ Try action`, `Change target`, `Undo target`,
  `Signals`.

## 0.6.3

`4 Wire` says what fires a node, what it affects, and whether the wire can do anything. Before, the drawer's
`Event` field read as `When the player enters -> Do enter`, a target was ticked green because a node had its name
(`open -> Table`), and `Test` only read the sentence back.

**The Behavior drawer**

- **`Action`, not `Event`.** The field's label is `Action` and its pills are `turn_off`, `turn_on`, `toggle`,
  `open`, `close`, `talk`. The patch's key is still `event`: no patch changes. The sentence is `When the player
  enters -> Turn off -> Target Lantern`; a trigger, an interact or a custom with no action says `Choose an action`,
  and a trigger's old `enter` reads the same way.
- **A target's three states.** Green `✓ Lantern` with `▶ Try action`: the game runs the action and says what was
  seen. Amber `Metadata only — Table has no 'open' action` with `Show wire`: the node is there, nothing runs it,
  and no tick is shown. Red `missing target` with `Choose replacement`.
- **`Fired by`, `Affects`, `Signals`.** The wires that end on the locked node, the node its own wire ends on (a
  chip locks the node at the other end), and its real Godot signal connections, read-only. The wires that end on
  the locked node are drawn as bright as its own.
- **`Change target`.** The node stays locked and its old wire stays on screen, dim and dashed, while the pointer
  previews the new one (amber over a node that cannot take the action). A click is one undo step: `Undo target`
  or `Ctrl+Z` puts the old target back. `Esc` or a right-click cancels. The prompt says what to click: `Select a
  light`, `Click a target`, `Point at new target to preview · Click to apply · Esc cancels`.

**For a game**

- `HandwaveAdapter.supported_actions(node)` and `action_compatible(action, node)`: what a node can do. With no
  adapter: the node's meta `handwave_actions`, and each common verb it has a method for.
- `test_behavior()`'s `target` holds `target_node`, the node the wire ends on.
- `HandwaveAdapter.selfcheck(hand)`: the project's own checks, run by `--handwave-selfcheck` after the core's.
- `live_state.json`: a zone with a target has `target_status` and `target_reason` beside `target_ok`.
  `handwave.py wires` prints `[METADATA ONLY: <reason>]`, and its rows have status `metadata` and `reason`.
  `handwave.py wire ... action=<verb>` writes `event`.

**The demo**

- `LanternZone` turns `Lantern` off when the player walks into it: the zone's metadata, read by `demo_main.gd`
  when `body_entered` fires. Change its target to `HearthFire` and the next walk in turns that one off. A zone
  added with `+ Zone` fires too. `--handwave-demo=wire-toolbelt | wire-metadata | wire-retarget` take the stills.

## 0.6.2

From a pin to the place it was made, in one click. The editor's pins panel listed pins and opened a builder line
or a node; it could not show where a pin was. In a game whose world a script builds at run time, the scene the
editor has open is an empty shell, so the panel showed no pin at all with `This scene` on, and a pin's node was
never there to select.

**The pins panel**

- **`Load Open`.** Reads `annotations.json` at once, turns `Open only` on and `This scene` off, lists every open
  pin of the project whatever scene is being edited, picks the newest and shows its picture and its lines.
- **`View 3D`.** Opens the scene the pin can be looked at in and puts the 3D viewport's camera on the pin: the
  line it looks along goes through the pin's hit. The pin's node is selected when the scene holds it. The scene is
  the pin's own scene file, or, for a place that is built at run time, the one the project names for it: a
  `const EDITOR_SCENES := {"<key>": "res://....tscn"}` in the project's adapter (read as text, never run), or
  `"editor_scenes"` in `res://handwave.manifest.json`. The keys tried are `<scene key>#<room>`, `room:<room>`,
  `<scene key>` and `<host>`. A scene with no 3D node and no entry is said to be a runtime shell, and nothing is
  changed.
- The camera is moved by the viewport's own `Focus Selection`, with no key event: a node with no owner stands on
  the pin for a few frames, is focused and is freed. It is in no saved scene, and the scene is not marked unsaved.
- **`▶ In Game`.** Writes `view_pin.json`. A game that runs is not started again: it goes to the pin. With none
  running, one is started (the pin's scene file when it is not the main scene) and goes there.
- A pin on no node (a floor) no longer stops the panel with a script error: its `hit.path` is `null`.

**`view_pin.json`: the running game goes to a pin**

- One request, the newest: `{version, rev, id, written, expires, pin}`. Written by the panel, by
  `handwave.py view-pin <id> [--ttl 30]` and by the MCP tool `handwave_view_pin`; read by the game, which never
  writes it. Same file protocol as the patch. Schema: `schema/view_pin.schema.json`; `validate` checks it.
- The game looks at the file twice a second by its modified time, with the overlay collapsed too. A `rev` is gone
  to once, and never after `expires`. A game that just started builds its scene first, then looks.
- Going to a pin: the overlay opens (a freeze is left), the pin's scene is loaded when another is up, the game's
  own state is restored by `HandwaveAdapter.restore_repro` when the adapter has it (a coroutine: a room, a level,
  a seed), the StageCam holds the game on the pin's camera, the pin's target is locked by its key, else its path,
  a pulse rises from its hit, and a toast names the pin.
- The request is started at the start of the next frame: a game that takes its world out of the tree at once
  is not read by what is left of the overlay's frame (the rest of its `_process`, the HUD's draw).

**Repro**

- `pose_camera` reads a pin's camera (`position`, `basis` as its three axes, `fov`) as well as a ticket's (`pos`,
  `rot_deg`, `fov`). The basis is made square again: the file keeps three decimals.
- `--handwave-repro=<id>` and a pin gone to both hold the StageCam before the pose goes on: the tree is paused and
  the camera is the overlay's, so a camera rig of the game's does not move it back on the next frame. A 2D or UI
  view is not paused by a repro.

**Checked by**

- `handwave.py --selftest`: `view-pin` (the file, the rev, `--ttl`, `--json`, a pin that is not there), its schema
  and `validate`, the same fields and the same 30 s on the game's side, `editor_scenes` in the manifest's schema.
- `mcp/server.py --selftest`: `handwave_view_pin`, and seven tools.
- The runtime selfcheck: a pin's camera read back, `view_pin.json` as it is written, and, on real frames through
  the overlay's own poll while collapsed, a pin gone to with a restore that takes the camera out of the tree.
- `handwave.py editor-check`, in a real editor: `Load Open`; `View 3D` (the mapped scene, the camera on the pin, a
  runtime shell, the scene not marked unsaved); `▶ In Game` (a game started and gone to the pin, the running one
  sent on by the same process, a scene that is not the main scene).

## 0.6.0

The open editor bridge. `promote --apply` wrote a `.tscn` on disk, also when the Godot editor had that scene open:
the editor then asked to reload it, or the person saved their own copy over the promotion. Since 0.5 an agent with
no shell can call `handwave_promote(apply: true)` with nobody at the keyboard, so this had to be closed. It is
still files and nothing else: no socket, no daemon.

**Promotion through the open editor**

- **`editor_state.json`.** The editor plugin writes what the editor shows: its pid, the open scenes with the
  active and the unsaved ones, the selected nodes, whether a game is playing, and `acks`. Whole file, `.tmp` then
  rename, `rev` up by one, at most twice a second and only when it changed. `running` is false in the state it
  writes as it closes.
- **`editor_queue.json`.** The CLI and the MCP server write requests: one promotion for one open scene, as
  operations on node paths, with the time after which it must not be applied. Each of the two files has one
  writing side, so neither side can lose the other's change.
- **`promote --apply` routes itself.** No live editor, or the scene is not open in it: the `.tscn` is written on
  disk, as before. A live editor has the scene open: the edit goes there, as **one undo action** (`LIVE <file>:
  Applied live in open Godot Editor (Ctrl+Z undoable)`). The editor refuses, or gives no answer by the request's
  deadline: a non-zero exit with the reason, and nothing is written there or on disk. `--no-editor` (`editor:
  false` in the tool) writes the file on disk whatever the editor holds.
- **One promote engine.** `tscn.py` makes the edit as it always did. `cli/editor.py` reads the scene before and
  after it, section by section, into six operations: `set`, `unset`, `add`, `remove`, `swap`, `env`. The editor
  (`editor/apply.gd`) applies those and knows no patch, no key and no pin. What `promote` learns to write later
  reaches the editor with no second implementation.
- **Saved, or not.** A scene with no unsaved edits is saved by the editor after the apply: the file holds the
  promotion, and Ctrl+Z still takes it back. A scene that had unsaved edits is left unsaved: those are the
  person's to save. `promote` says which, does not `--clear` a scene whose file does not hold the promotion yet,
  and its `THEN` line starts with "save the scene in the editor".
- **Another tab.** A scene in a tab that is not the active one is made the active one first. Its nodes are in the
  tree, its own undo history is in use and it is marked unsaved only then; an edit of a scene in another tab is not
  undone by Ctrl+Z in that scene and shows no unsaved mark.
- **A moved node lands where the patch says.** A `transform` carries the node's world transform; the editor works
  the local one out through the parents it has now, so a parent moved and not saved is honoured.
- **All or nothing.** Every operation is checked against the open scene first. A node that was renamed, moved or
  deleted in the editor since the file was saved refuses the whole request and is named; nothing changes.
- **The state in the snapshot.** `handwave.py state` prints an `EDITOR` line, and `state --json` and
  `handwave_scene_snapshot` carry `editor`: live or not, the open scenes, the active one, the unsaved ones, the
  selected node paths. It is there with no game running. `where` says whether an editor is there.

**Pins in the editor**

- **The `Handwave Pins` bottom panel** lists `annotations.json`: open or all, this scene or every scene, with the
  pin's picture, note, key, builder line and reply.
- **Jump.** A pin with a builder line opens that script at the line: the first frame of the chain that names the
  node's id (the frame `promote` edits), else the outermost. A pin with none opens its scene and selects its
  node, or the nearest node of the scene on the pin's run-time path. `F` frames it: the editor has no API to move
  its 3D camera.
- **Resolve** in the panel is `pins resolve`: the same fields, through the same code, `resolved_by: "editor"`.
- **Discs in the 3D viewport** for the listed pins of the open scene, drawn on the editor's overlay (nothing is
  added to the scene), whatever is selected. A toggle in the panel turns them off.

**The folder**

- `[handwave] out_dir` (what `init --out-dir` writes) and `handwave/output/dir` (the project setting) are one
  setting with two names. Before 0.6 the CLI read only the first and the game only the second, so a project set
  up with `--out-dir` had a CLI and a game that looked in two folders. The CLI, the game and the editor now read
  both, `output/dir` first. The editor finds the folder as the CLI does, from the settings and the text of the
  project's adapter; it never runs the adapter.

**Where it stays out**

- A headless run (`--import`, a script, `--editor --quit`) and an export from the command line load no bridge and
  no panel and write no file: `plugin.gd` loads both by path, only where a person sits at the editor. A headless
  `--import` shows no `--import` in its arguments, so the display is the test. A windowed `--import` writes
  nothing either: the bridge waits for the first file scan and one second more.
- Everything new is under `addons/handwave_gd/editor/` and is left out of an export with the rest of the addon.

**Checks**

- `handwave.py editor-check --godot "<command>"`: a headless import leaves no `editor_state.json`; the applier's
  own checks (`editor/apply_check.gd`: moves, adds, deletes, wires, swaps, undo, redo, refusals) on a plain
  `UndoRedo`; then a real editor under a display: a live promote, Ctrl+Z and redo, a scene in another tab, a scene
  with unsaved edits, a refusal, a request past its deadline, the panel's jump and resolve, and the file path
  again once the editor is gone.
- The CLI's and the server's selftests play the editor from a thread: the queue, the acks, each fall back.
- `cli/dropin.py --godot "<command>"` runs the drop-in gate on its own (it printed its help before); `handwave.py
  dropin` is the same.

Not in 0.6.0: the editor's camera in the state; a pin overlay on the 2D canvas (the game makes a pin from a 3D
view); framing a pin's node from the panel.

## 0.5.1

Agent-agnostic wiring across both MCP and Skill+CLI workflows, plus three viewport/transform/collider fixes from
live playtesting:

- **Universal `--agents` init + adapter `OUT_DIR` discovery.** `init --mcp` writes both `.mcp.json` and a
  self-contained workspace plugin in `.agents/plugins/handwave/{plugin.json,mcp_config.json}` (with `--project` and
  absolute `--dir` so workspace-unaware MCP hosts launch cleanly from any working directory); `init --skill` writes
  the operating manual to `.agents/skills/handwave/SKILL.md` (following symlinked `.agents/skills` cleanly);
  `init --agents` wires both together; `--out-dir` records a custom folder under `[handwave] out_dir`. CLI
  `default_dir()` and `mcp/server.py --project` automatically read `HandwaveAdapter`'s `OUT_DIR` / `out_dir()`.
- **SubViewport root & `@`-name scene key fix.** `HandwaveAdapter.detect_view()` picks the first `Node3D`, `Node2D`
  or `Control` child of a `SubViewport` instead of a leading `WorldEnvironment`, and `scene_key()` unwraps
  auto-named `@...` root nodes via their attached script name so patched props stay pinned across scene reloads.
- **Transform, batch & partial-undo precision.** `Patch.write_node()` computes local rotation without shearing under
  scaled/rotated parents, `_exact()` preserves scale when undoing rotation, `_write_instance()` / `_values()`
  handle `MultiMeshInstance3D` nodes under non-identity parents, and the Size slider always snapshots on non-held
  changes.
- **Grounded prop collider ordering.** `_apply_adds()` snaps a grounded prop to Y before registering its collider via
  `HandwaveAdapter.set_solid`, so room/street blocker volumes match its grounded height; the card's `Solid` pill
  and `F1` help spell out collider behaviour clearly.

## 0.5.0

Two things: any agent can now talk to the overlay, with or without a shell, and `4 Wire` is worked by hand in the
game. No vendor's name, API or format is in any of it; the files are still the interface.

**The Live Agent Mirror**

- **`live_state.json`.** While the overlay is open it writes what it shows: the scene, the camera, the mode (open,
  StageCam, the tool, placing waypoints, picking a target), the locked and hovered targets (key, class, name,
  asset, builder line, transform, light reading, behaviour, path), the patch's counts, the open pins, every zone
  and carrier with whether its target is found, and each proposal's state. Whole file, `.tmp` then rename, `rev`
  up by one, at most twice a second and only when what it says changed. Collapsed, it is not written and costs
  nothing a frame. Closing writes one last state with `mode.open` false; leaving writes `running` false.
- **`proposals.json` and ghosts.** An agent writes a patch that is not applied yet. The open game draws the first
  pending one for the scene on screen, with nothing in the scene changed: an added prop, actor or zone as a gold
  ghost, an added light as a bulb and a ring, a moved node as a ghost at the proposed transform with dashes from
  where it stands, a changed light with its range now and as proposed, a deleted node in a red box, a proposed
  target as a dashed wire. A card shows the note and three pills. `Accept` merges the patch into
  `handwave_patch.json` as one undo step; `Tweak` does the same and locks its first node with its handles and its
  Behavior drawer; `Dismiss` changes nothing. The choice goes into `proposals.json` and the live state.
- **An MCP server.** `addons/handwave_gd/mcp/server.py`: stdio, JSON-RPC 2.0, one message a line, Python 3
  standard library only, no port. Its tools are `handwave_scene_snapshot`, `handwave_list_pins`,
  `handwave_inspect_wires`, `handwave_propose_patch`, `handwave_apply_patch` and `handwave_promote` (a dry run
  unless `apply` is true). Every write goes through the CLI's own code. `handwave.py init --mcp` (and
  `install.sh --mcp`) writes its entry into `.mcp.json`; without the flag no MCP file is written.
- **The same from the CLI.** `state`, `wires`, `propose`, `proposals` and `proposals withdraw`. `state`, `wires`
  and the `proposals` list only read. `validate` checks the two new files against their schemas.
- **The promote scope.** `promote` prints a `SCOPE` line for every entry, and the MCP tool returns it as
  `scope_note`: `Changes levels/inn.tscn wherever it is loaded`, `Changes batch piece #14 only`,
  `Runtime-built script line town.gd:3`. The card of a patched node says the same under `Permanent scope:`, and
  each row of the `Edits` list carries it.

**`4 Wire` by hand**

- **Recipes.** A node with no role shows seven pills: `Interact`, `Step Trigger`, `Door / Portal`, `Patrol Route`,
  `Spawn`, `Camera`, `Loot`. One click sets the role; `Patrol Route` also starts `+ Waypoints`.
- **Only the fields a role uses.** A schema field may name `roles`; the drawer hides it for the others. `id`,
  `once` and `note` sit under a `Details` toggle that lists the ones that are set. A field may offer `suggestions`
  as pills. The drawer's first line is the behaviour as one sentence: `When ... -> Do ... -> Target ...`.
- **`+ Param`.** A behaviour's free `params` are added, edited and removed in the drawer. The line that sent you
  to a terminal is gone.
- **`Pick`.** The pill beside `Target` (and `K`) turns the pointer into an eyedropper: the hovered node shows a
  beam from the locked one, and a click writes the word that names it (its behaviour's id, else its node name,
  else its key). A prop, a zone, a point, an actor, a light and a camera can all be targets.
- **Wires.** Each behaviour with a target is drawn as an arc in its role's colour, with an arrowhead and a
  `role:event` tag, in `4 Wire` and for a wired node locked in `1 Select`. A target that no node has is red dashes
  and a `missing target` badge, in the world, in the drawer and in `handwave.py wires`.
- **Size handles.** A locked box zone has a gold handle on each side face and its top, a sphere one on its
  equator. A drag moves that face in steps of 0.25 m (`Alt`: 1 cm) and the face across stays; one drag is one
  undo step. The drawer's sliders stay.
- **`Test`.** A pulse runs the node's wire, or its path, and a toast says the behaviour as one sentence. A game's
  adapter overrides `HandwaveAdapter.test_behavior` to fire it for real.
- A `Camera3D` is a point in `4 Wire` (not the one the view looks through). A node that is being freed is no
  longer gathered. In `4 Wire` the light meter's lines are not drawn over the wires.

**Checks.** `mcp/server.py --selftest` (30), and new lines in `handwave.py --selftest`, `promote.py --selftest`,
`install.sh --selftest` and the runtime selfcheck, which draws the wires, the handles and a proposal's ghosts on
real frames with no error and no sliver.

Not in 0.5.0: wires and proposals on a 2D canvas; size handles on a zone the scene built (its size is the
scene's); a ghost of a proposed `swap` or `env` (the card counts them).

## 0.4.3

- **Pitch: turn about x.** The gizmo has a second ring, upright and red (the X arrow's colour; the yaw ring stays
  rose). A drag on it turns the locked 3D node about x, across its heading: `rot_deg`'s x changes and its y and z
  stay, so a flat prop tips up the way it faces. A lamp's light goes over with it. Seen edge-on the ring is drawn
  as a line and is not grabbed.
- **Flip.** `X` in StageCam and `Flip +90` on the card's new `Turn` row stand the locked node up a quarter turn;
  `Shift+X` and `Flip −90` take one back. Four flips are a full turn.
- **Angle Snap.** A `Snap` pill on the strip and `T` in StageCam go through `Off`, 5, 15, 45 and 90 degrees. A
  chosen step holds for the yaw ring, the pitch ring, `,` `.` and the ghost's `Q` `E` and wheel: each turn lands
  on a multiple of it. With `Off`, `Shift` on a ring still turns in 15s, and the keys are as before. The step is
  the session's and is in no file.
- **Snap Angles.** On the card's `Turn` row: the locked node's x, y and z are rounded to the step (15 with `Off`).
- `promote.py --selftest` checks that a three-axis `rot_deg` reaches a `.tscn` as Ry * Rx * Rz and that a pitch is
  a note for a builder helper. The runtime and the CLI already applied all three axes; no file shape changed.

## 0.4.2

From a playtest of a town built at run time out of batches, and from an agent that triaged the pins with nothing
but these documents.

- **Delete one piece of a batch.** `Del`, the card's `Delete` and `handwave.py delete` work on a key with `#i` (one
  instance of a `MultiMeshInstance3D`). The piece is folded to a zero basis where it stood: it draws nothing, no
  ray meets it, the batch's box does not grow. `Ctrl+Z`, `Revert` and `Revert Scene` give it back as it was built;
  `Ctrl+Y` deletes it again. `Hide` works on a piece too (before, it wrote `hidden` and nothing happened).
  `promote` prints `DELETE BATCH INSTANCE #i` with the builder's call chain, and never writes a piece into a `.tscn`.
- **Fix: a transform comes back to the bit.** Three faults made "undo does not undo" on sized and turned things.
  A piece of a batch that was turned and is not a cube was sheared by every edit (the scale was applied in the
  batch's space, not the piece's), and its undo was built from that shear. A node was given back from values
  rounded to three decimals. And each world value was written through the node's global setters, which work the
  whole transform out again through the parent, so a node under a scaled or turned parent crept a little with
  every edit. Now the node's own transform (or the piece's) is kept at the first touch and given back from there,
  and a turn is written into the basis and a place into the origin, and nothing else.
- **`Solid`.** A prop's collider. `solid: true | false` on a `set` and on a prop's `add`; the card's
  `Solid: On` / `Solid: Off` pill; `handwave.py set ... --solid | --no-solid`; `add-prop` and `+ Prop` make a solid
  prop (`--no-solid` for one that is walked through). New hooks `HandwaveAdapter.is_solid(node)` and
  `set_solid(node, solid)`. The default: a node with physics shapes of its own has them disabled and given back;
  a node with none gets a `StaticBody3D` named `_HandwaveSolid` with one `BoxShape3D` round its meshes. The patch
  keeps that box as `solid_box`. `promote --apply` writes a `StaticBody3D` and a `CollisionShape3D` into a `.tscn`;
  for a builder it sets the helper's `blocks` argument (new recipe key `"blocks"`, new template word `{blocks}`).
- **`Mute`.** A pill on the strip and `Ctrl+M`: the game's Master bus is muted, and given back as it was on the
  second press and when the overlay leaves the tree.
- **Fix: `Invalid polygon data, triangulation failed`.** A handle that points at the camera has no direction on
  screen, so its arrow head was three points on one spot. Every filled polygon of the HUD now goes through one
  guard (finite points, an area over 2 px², not crossed over itself); such a handle is drawn as a dot.
- **Fix: the heat-map in a large, terraced scene.** Its window was 14 x 12 m round the player or the locked
  node, and its own floor search looked 2 m down from y 1.2, so a terrace at y 3.8 had no cells and a view flown
  across a town showed a strip, or nothing. The window is now where the view looks and as wide as the ground the
  view shows (to 20 x 20 m), and every level a step leads to is sampled: a street, the stair, the terrace.
  `HandwaveAdapter.walk_cells` gets that window.
- **Fix: `promote` could write a run-time world into its shell scene.** For a world that a script builds inside
  a scene that only runs it, `promote --apply` took that scene as the file to write: a batch at the origin was
  matched to the window's background, a pinned node to an ancestor that was in the file, and an added prop was
  written under the root. Now nothing is written there, and the `FILE` line says why. A 3D key is never matched
  to a `Control` or a `Node2D`; a pin's path names a node of the file or the instance it is inside, never a parent.
- **`promote` for a world built at run time.** An edit the game makes carries the builder's call chain in its own
  entry (`src`: `at`, `fn`), so the plan needs no bake and no pin. The plan prints each frame of a chain with its
  source line, picks the frame that names the node, and for a key nothing knows prints `maybe` lines: the source
  lines that name the id, the ones at the key's place first.
- **CLI.** `set` takes an add by its id (`a1`, `add:a1`) and writes the add's own entry. `pins` shows what the live
  patch already holds for a pin's target. `tickets` and `issue` show the pins on a ticket's target. `summary` counts
  `solid`. `validate` checks an array's length.
- **`ticket.md`** names the open pins on its target and the live patch's fields for it, says when it has no note,
  reads the chain outermost first (it said innermost), names `[M]` for the loupe (it said `[A]`), and ends with
  the commands an agent runs next.
- **The agent's manual** (`SKILL.md`, `handwave.py --skill`) has a triage section: which verbs only read, how to
  sort a pin (the scene, the rules, the tool), how to read a call chain, what `~n` and `hit` mean, a ticket with
  no note, a world built at run time.
- **The selfcheck** runs one part on real frames (the gizmo pointing at the camera and seen edge-on, bad polygons
  inside a real draw) and fails when the engine logged an error. With a renderer (`xvfb-run`) the checks of one
  piece of a batch run too.

## 0.4.1

- **Fix:** editing the behaviour or the path of a node that carried no `handwave_behavior` or `handwave_waypoints`
  metadata printed a Godot `get_meta` error. The patch now asks `has_meta` first.
- **Fix:** with `F2` open in Co-Play Peek (before `Space`), `1`, `2` and `4` switch Select, Pin and Wire and are
  not passed to the game. Every other single key is still the game's, and so are these three when `F2` is closed.
- **Fix:** a scene change that freed the view's camera, viewport or host between two looks printed `Trying to cast
  a freed object`. Each frame now finds the view again when one of them is gone.

## 0.4.0

Handpass: wire what a scene does. The plan for what comes next is in [docs/ROADMAP.md](docs/ROADMAP.md).

- **`4 Wire`.** A mode on the strip, in 3D and 2D (not on a screen of Controls). It draws each `Area3D` and
  `Area2D` as its shape, each `Marker3D` and `Marker2D` as a cross, each node that carries behaviour, and each
  path as numbered pucks joined by dashes, in the role's colour. In this mode a click meets a zone, which has no
  mesh.
- **`+ Zone`.** A box or a sphere trigger volume (an `Area3D` with one shape) or a point (a `Marker3D`), stamped
  onto a surface, moved and turned with the gizmo, sized in the drawer. New patch add: `cat: "zone"`, with `zone`
  (`box`, `sphere`, `point`), `zone_size` or `radius`.
- **The Behavior drawer.** For the locked node in `4 Wire`, or after the card's new `Wire` pill: `role`, `id`,
  `event`, `target`, `once`, `note`. New hook `HandwaveAdapter.behavior_schema(subject)` and `"behaviors"` in
  `handwave.manifest.json` add a project's own fields (a string, an enum's pills, a bool, a float). New patch
  field `behaviors` on a `set` and on an `add`; on the node it is meta `handwave_behavior`.
- **Paths.** `+ Waypoints`, `− Last`, `Clear`, and a drag on a puck. New patch field `waypoints`
  (`[[x, y, z], ...]`, world); on the node it is meta `handwave_waypoints`. Undo and redo cover every step.
- **CLI.** `handwave.py add-zone`, `wire` and `summary`. `promote` prints a `WIRE` line with the counts.
  `promote --apply` writes a zone as an `Area3D`, a `CollisionShape3D` and a `BoxShape3D` or `SphereShape3D`
  sub-resource (or a `Marker3D`), and behaviour and paths as `metadata/handwave_behavior` and
  `metadata/handwave_waypoints`; a behaviour field the node's own script exports is written as that property too.
  For a node a builder made, the plan prints the two metas to set.
- **The drop-in gate** also checks that `4 Wire` finds a trigger volume and a point in the 3D project, an `Area2D`
  and a `Marker2D` in the 2D one, and is not offered in the UI one.
- `docs/ROADMAP.md`: v0.1 to v0.4 as shipped, and the plan for v0.5, an agent-agnostic MCP server over the same
  files with the agent's proposals shown in the game as ghosts.

## 0.3.3

Drop it into a project and press F2; and the hand-pass verbs a real room asked for.

- **`handwave.py init`.** The installer in Python, for Windows, macOS and Linux:
  `handwave.py init [<project>] [--copy|--link] [--autoload=project|override] [--scaffold-adapter=<slug>]`. With
  `--autoload=project` it also turns the addon's editor plugin on in `[editor_plugins]`, so a release export
  strips the addon. An addon that is in the project already is wired in place. `install.sh` is now a wrapper
  round it.
- **`handwave.py --profile`.** A brief of a project for an agent (Markdown, or `--json`): the render mode, the
  autoloads, the player, the shaders, the levels, the prop and actor folders, how handwave.gd is wired, and the
  few hooks worth filling in. It reads text only and writes nothing.
- **First boot.** `F2` frees a captured or hidden mouse and gives the game's mode back on close. The out folder
  gets its `.gdignore` when the overlay starts. With the editor plugin off, one line says how to turn it on.
- **Defaults for a game it knows nothing about.** `ground_height()`: group `floor_step`, else a ray onto a wide
  collider or a wide flat mesh. `player_position()`: group `player` or `Player`, else a `CharacterBody` named
  Player or Hero. `describe_volume()`: a node under `Architecture`, `Walls`, `Floors`, `Structure` or `Rooms`, or
  4 m long, does not move. The host's HUD: every `CanvasLayer` under the root too.
- **The zero-config catalog** (`handwave_catalog.gd`). `+ Prop` and `+ Actor` list the whole project, eight
  folders down, from each scene's text: levels, UI screens and effects stay off the shelf, actors are found by
  what is in them, a wrapped `.glb` is listed once, a `MeshLibrary`'s items are props. Kept in
  `<out>/catalog_cache.json`; corrected by `res://handwave.manifest.json`. A zero-config actor now comes back
  whole after a reload (`HandwavePatch.actor_entry`).
- **In Scene.** The shelf's first pill after `All`: what the room already holds, and its lights. A new copy of an
  asset starts at the median scale of the copies in the scene.
- **Tags and previews.** Vendor and exporter marks (`kb3d`, `grp`, `lod0`, ...) are no tags. The rows in view are
  rendered first, one every 4 frames while the StageCam flies, and an asset with nothing to show is not tried
  again after a restart.
- **`G` drops onto the surface under the prop** (a table, a bar); `Shift+G` goes to the ground. The card's pill
  is `G Drop`.
- **`N`: Surface Align.** A ghost on a wall turns to it and stands flush; the add is written with
  `ground: false`. On at once for an asset named wall, sconce, painting, sign, banner or mirror.
- **A lamp's light moves with it.** Drag a lamp and the light within 0.45 m of it goes too (`Alt`: the lamp
  alone); a cyan line shows the pair. The light drawer has `Copy` and `Paste`.
- **The drag.** A 4 px deadzone, `Shift` for 15 degree steps on the ring, `Alt` + drag for a copy.
- **`O Overlap` also finds floating and sunk props**, and `◀` `▶` go to each finding.
- **`` ` `` (hold): the scene as built.** `Edits (N)` in the bar lists the scene's patch entries, each with look
  and revert.
- **A 2D or UI scene** shows no pill that needs a 3D world. `M Matte` is dimmed over a mesh.
- **`handwave.py dropin`**: the 60-second drop-in gate. Three temporary projects with no adapter (a 3D
  first-person game, a 2D platformer, a UI menu) are wired by `init` and checked; with `--godot` each one is
  imported and run headless, and the game's new flag `--handwave-dropin` reports what the overlay found.

## 0.3.2

Delete, an idle frame that costs nothing, and help in the game.

- **Delete.** `Del` or `Backspace` with a node locked, or the card's red `Delete` pill. A thing the patch added
  leaves `add` and is freed. A node the game built gets `delete: true` in its `set` (a new patch field): it is
  hidden, its process is off, every collision object at or under it is off its layers, and no ray stops on it.
  `Ctrl+Z` gives it back whole. The strip shows `Deleted (N)`; a click restores them all. A text box that has the
  keys (the game's own too) keeps `Del` and `Backspace`.
- **Redo.** `Ctrl+Y` (or `Ctrl+Shift+Z`) puts back what `Ctrl+Z` took, until the next edit.
- **CLI.** `handwave.py delete <scene> <key | add id>` (alias `del`). `promote --apply` removes a deleted node's
  `[node]` block from its `.tscn`, with the nodes under it and the `[connection]` lines that name them. For a
  node a builder made, the plan prints `DELETE  <script>:<line>` and the call to remove.
- **Idle cost.** Collapsed, the overlay walks nothing and casts nothing: the scene is walked when `F2` opens, when
  a patch is put on, or when the running scene is another one that has patch entries. The patch and the pins
  files are looked at with one `stat` each; the text is read only when the modified time changed or the file was
  written in the last 2 s. Open, the hover is picked again only when the mouse, the camera or the scene changed,
  and its light reading casts no shadow ray; a lock reads the light in full, and keeps that reading until the node
  or a light changes (`Meter.measure(..., cast_shadows)`).
- **HUD cost.** Pill looks are made once and written only when a state changes. The panels are laid out, and the
  line work is drawn, only when what they depend on changed. The host's own HUD is looked at when `F2` opens, when
  the window or the scene changes, and once a second.
- **Matte.** With the loupe on a mesh, a light or a bare `Control`, the panel says
  `Hover a 2D or 3D sprite to inspect edge pixels.`
- **Help.** `F1`, or the strip's `? Help` pill: one card with every tool and its key. `docs/QUICKSTART_STE.md` is
  the same walk through every feature, in short steps.

## 0.3.1

Polish from a play test.

- **Resolved pins leave the screen.** A pin with `status` `done` (or `archived`) has no disc in the world. When
  an agent resolves one, a green toast says so for 2.2 s. The pins drawer lists the open pins (`Open (N)`);
  `Show Done (M)` adds the resolved ones with their replies; `Clear Done` moves them into
  `annotations_archive.json`. CLI: `handwave.py pins resolve <id> [--reply "..."]` and `handwave.py pins clear-done`.
- **Prop previews.** A 3D prop's shelf row shows a picture: `<asset>.thumb.png` or `<asset>.png` beside the asset,
  else a 64 x 64 render made once and cached in `<out>/thumbs/<sha12>.png`. A headless run keeps the category tile.
- **Asset tags.** Tags from the asset's path, from the adapter (`get_asset_tags`, a new hook) and from
  `<out>/asset_tags.json`. The shelf has tag filter pills, `#tag` search, two tags on each row and `[+#]` to add
  one. CLI: `handwave.py tags [list | add | remove]`.
- **Size.** The card has a `Size` row (`[−]`, a 0.20x to 4.00x slider, `[+]`, a readout, `[1x]`) and the gizmo has
  a gold scale knob, in 3D and 2D. Both write the patch's `scale`.
- **Light flicker.** `Flicker` and `Speed` sliders and `Candle`, `Torch` and `Lightning` styles in the light
  drawer. New patch fields `flicker`, `flicker_hz`, `flicker_style` on a `set` and on an added light. The base
  energy is never touched and a flickering light saves nothing. `promote --apply` writes
  `metadata/handwave_flicker`, `metadata/handwave_flicker_hz` and `metadata/handwave_flicker_style`.
- **Colour.** The light drawer has a `Color` row with the swatches, a larger custom picker and the hex. A locked
  sprite, `Node2D` or `Control` has a `Tint` row; new patch field `modulate` (`#rrggbbaa`).
- `handwave.py --version`. `handwave.py validate` also checks `annotations_archive.json`, and reads `minimum` and
  `maximum` in a schema.
- New demo: `--handwave-demo=polish`.

## 0.3.0

The Carbon UX pass: Co-Play Peek and the StageCam, Ghost Stamp, the docked asset shelf, the two HUD clusters, the
guarded Revert Scene, `set` on 2D and UI nodes, and the exit teardown fix.

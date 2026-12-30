# Rules for working in this repository

For coding agents and people alike. To *use* handwave.gd in a game, read [SKILL.md](SKILL.md) instead. To adapt it
to a game, read [docs/CUSTOMIZE_WITH_AI.md](docs/CUSTOMIZE_WITH_AI.md).

## What this is

handwave.gd is a Godot 4 addon: a debug overlay that runs inside a game, plus a Python CLI and a stdio MCP server
that agents drive. The game and the agent share a folder of JSON files and nothing else.

```
running game (debug build)                     .handwave/                          coding agent
  handwave_boot.gd  -> handwave_overlay.gd       annotations.json + pins/   --->     cli/handwave.py pins
  F4 Mark moment; F2: Playtest bar or Tools      annotations.json + pins/   --->     cli/handwave.py pins
  Tools / Playtest: the `hud` key                editor_state.json          <-->     (kept by editor/bridge.gd)
  Export playtest…: one .zip (Pins.export_zip)   handwave-playtest-*.zip    --->     (the Pins tab's Import playtest…)
  QA pins: a [QA] badge, All / Mine / QA Agent   annotations.json           <---     cli/handwave.py add-pin
  picker, sensors, HUD, gizmo                    handwave_patch.json        <---     cli/handwave.py set / add-* / swap
  HandwaveAdapter (the game's own subclass)      tickets/ticket-NNN/        --->     cli/handwave.py issue / repro
                                                                                     cli/handwave.py promote -> .tscn, builders
  handwave_mirror.gd (F2 open or Live Track)     live_state.json            --->     cli/handwave.py state / wires
  ghosts, Accept / Tweak / Dismiss               proposals.json             <---     cli/handwave.py propose
  handwave_repro.gd: goes to a pin               view_pin.json              <---     cli/handwave.py view-pin
                                                                                     mcp/server.py: the same, as MCP tools
open Godot editor (the plugin, optional)
  editor/bridge.gd                               editor_state.json          --->     cli/handwave.py state, promote
  editor/apply.gd: one undo action               editor_queue.json          <---     cli/handwave.py promote --apply
  editor/pins_panel.gd                           annotations.json           <-->     (the pins, listed; Resolve)
  editor/pins_panel.gd: ▶ In Game                view_pin.json              --->     (read by the running game)
  editor/edits_panel.gd: Scene Edits             handwave_patch.json        <-->     (the patch, listed; Apply, Discard, Import playtest…)
```

The editor is a third reader and writer of the folder. Nothing needs it: the game, the CLI and the server work
with it closed and with the plugin off.

## Layout and ownership

| Path | Holds | Rule |
|---|---|---|
| `addons/handwave_gd/handwave_boot.gd` | The autoload stub | No `preload`, no class names from other scripts. It must parse alone in a release build. |
| `addons/handwave_gd/handwave_*.gd` | The runtime core | Names no game class, no game path, no game colour. What it must ask a game goes through `HandwaveAdapter`. |
| `addons/handwave_gd/handwave_adapter.gd` | `HandwaveAdapter`: every hook, each with a working default | A new hook needs a default that is right for an unknown game, and a `@handwave:hook` tag. Signatures are a public API: add, do not change. |
| `addons/handwave_gd/handwave_theme.gd` | `HandwaveTheme` tokens | The core reads tokens only. A new colour is a new token with a `@handwave:theme-token` tag. |
| `addons/handwave_gd/plugin.gd`, `editor/export_strip.gd` | The editor plugin and the export filter | Editor-only code stays here. The runtime works with the plugin disabled. `plugin.gd` preloads nothing: it loads the bridge and the two tabs of the `Handwave` bottom panel by path, and only where `inert()` is false. Over the tabs, a setup banner shows while the game has no `Handwave` autoload (project.godot or override.cfg), with the two menu items as buttons. |
| `addons/handwave_gd/editor/bridge.gd` | The editor's end of the bridge: writes `editor_state.json`, serves `editor_queue.json` | It keeps the game's `hud` key: each write reads the file under its lock first. Not loaded in a headless run or an export from the command line; writes nothing before the first file scan is over. It runs no game code: the project's adapter is read as text. `cli/editor.py` reads and writes the same shapes, and `resolve_dir()` is `cli/patch.py`'s `default_dir()`: change both. |
| `addons/handwave_gd/editor/apply.gd` | Six operations on node paths, as one undo action | It knows no patch, no key and no pin: `cli/tscn.py` resolves, `cli/editor.py` makes the operations. Every operation is checked before any is applied. A new operation comes with a line in `editor/apply_check.gd`. |
| `addons/handwave_gd/editor/pins_panel.gd` | The pins in the editor: the list, the jump, the viewport's discs, Resolve, `Load Open`, `View 3D`, `▶ In Game`, `Import playtest…` | `Import playtest…` is the Scene Edits tab's importer and dialog (`edits_panel.gd` sets `edits`): no import code here. It writes `annotations.json` and `view_pin.json` only through `handwave_pins.gd`. It draws on the editor's overlay and leaves no node in a scene: `View 3D` stands one `Node3D` with no owner on the pin for a few frames and frees it, and the scene must not be marked unsaved by it. The project's adapter is read as text (`EDITOR_SCENES`), never run. |
| `addons/handwave_gd/editor/patch_ops.gd` | The patch for the open scene, with no command line: an entry as a row (what it changes, the operations for `apply.gd`), rows applied as one undo action, an entry taken out of the file, another machine's folder or `.zip` merged in; for a place a script builds at run time, the scene it is looked at in (`look_scene`) and the builder line of an entry (`built_at`) | It uses no editor (`EditorInterface` is not named in it): `editor/edits_check.gd` runs it on a plain `UndoRedo`. It reads a key and makes the operations by the rules of `cli/tscn.py` (`find_by_key`, `promote_section`): change both. It writes `handwave_patch.json` and `annotations.json` by the file protocol, and copies the patch into `history/` before every write. It never runs the project's adapter. |
| `addons/handwave_gd/editor/edits_panel.gd` | The `Scene Edits` tab: the list, `Focus`, `Apply`, `Apply All (This Scene)`, `Discard`, `Import playtest…` | It holds no patch logic: that is `patch_ops.gd`. A place a script builds at run time is a `Runtime Patch`, never a fault: `Focus` goes to the scene the project's map names, else to the builder line (the Pins tab's `open_site`), and no builder script is written. An Apply goes through `apply.gd` and the editor's own undo history, leaves the scene unsaved, and takes the applied entry out of the patch; a Discard asks first and changes no scene. A new button comes with a check in `editor/edits_check.gd`. |
| `addons/handwave_gd/cli/` | `handwave.py`, `patch.py`, `promote.py`, `tscn.py`, `mirror.py`, `checklist.py`, `editor.py`, `init.py`, `brief.py`, `dropin.py`, `editor_check.py` | Python 3 standard library only. See "The CLI contract". |
| `addons/handwave_gd/mcp/server.py` | The stdio MCP server: `initialize`, `tools/list`, `tools/call` | Standard library only, no socket, no state. A tool is a thin layer on `cli/`: it holds no file-protocol code of its own. Each tool has a CLI verb that does the same. No vendor's name, no client detection. |
| `addons/handwave_gd/handwave_pins.gd` | The pins and the file protocol's game side: the lock, the `.tmp` and rename, `rev` | `annotations.json` has other writers (an agent's `add-pin`, the editor): no write puts back the list held. A change goes between `begin()` and `end()`: the lock, the file read again, one pin changed, the write. The lock is an empty folder named `<file>.lock` (`take_lock`); `cli/patch.py`'s `hold` is a file of that name: change both. `QA_TAG`, `SEVERITIES` and `is_agent()` are in `cli/patch.py` too. A moment (`make_moment`) is a pin with `kind: "moment"`, an empty note and a `hit` that names nothing: what reads a pin must take it. `write_hud_mode` sets one key of `editor_state.json` (`hud`) under that file's lock and no other. `export_zip` packs what `editor/patch_ops.gd`'s `import_bundle` takes: change both. |
| `addons/handwave_gd/handwave_beacon.gd` | World Beacons, one player-chosen 3D destination | Guide moves no camera, changes no game node and never enables tracking. Clear it when the destination goes away or the room changes. |
| `addons/handwave_gd/handwave_mirror.gd` | The Live Agent Mirror: writes `live_state.json`, watches `proposals.json` | Poll proposals only while open. Publish changed state up to 2 Hz while open. With F2 closed, only player-enabled Live Track updates it, at most 1 Hz. Mode changes and exit take effect immediately. A decision (`decide`) takes the lock, reads `proposals.json` again and sets one proposal's status. `cli/mirror.py` reads the same shapes: change both. |
| `addons/handwave_gd/handwave_checklist.gd` | The playtest todo checklist: watches and updates `checklist.json` | Quiet when no file or no items exist. Status updates (`set_status`) take `<file>.lock`, re-read `checklist.json`, update one item and write atomically. `cli/checklist.py` reads and writes the same shapes (`STATUSES`): change both. |
| `addons/handwave_gd/handwave_inbox.gd` | Freeform chat (`requests.json`) and agent presence (`agent_state.json`) | Polled with one stat per file; zero disk reads when absent. Player messages append under `<file>.lock` after re-reading so concurrent agent replies survive. `agent_state.json` is read-only from the game and checked against `expires`. `cli/inbox.py` reads and writes the same shapes: change both. |
| `addons/handwave_gd/handwave_bookmarks.gd` | Saved hero camera views, multi-angle captures and opt-in passive auto-capture (`bookmarks.json`, `captures/bm-*.png`, `captures/auto-*.png`) | Polled with one stat per poll; zero cost when absent and when all passive auto-capture criteria are off. Every write preserves unknown top-level keys, writes integer counters as whole numbers, takes `<file>.lock` and re-reads first. `cli/bookmarks.py` reads and writes the same shapes: change both. |
| `addons/handwave_gd/handwave_repro.gd` | A ticket's repro and a pin gone to: the scene, the game's own state (`HandwaveAdapter.restore_repro`, optional), the StageCam on the camera, the target locked | `view_pin.json` is read by the game and never written by it; `handwave_pins.gd` (`write_view_pin`, for the editor's panel) and `cli/mirror.py` (`view_pin`) write the same shape: change both. It is looked at while the overlay is collapsed too, by one stat a poll. A request starts at the start of the next frame, never inside the overlay's `_process`. |
| `addons/handwave_gd/handwave_zones.gd` | `4 Wire`: zones, behaviour metadata, waypoints, wires, size handles | A zone is an `Area3D` with one shape, or a `Marker3D`. A node's behaviour is metadata (`handwave_behavior`, `handwave_waypoints`): a scene never breaks on it. `cli/tscn.py` writes the same two names. `sentence()` and `WHEN` are also in `cli/mirror.py`: change both. |
| `addons/handwave_gd/handwave_catalog.gd` | The zero-config scan: what `+ Prop` and `+ Actor` list with no adapter | It reads text and loads nothing. `cli/brief.py` decides a scene's kind the same way: change both. |
| `addons/handwave_gd/schema/` | JSON Schemas of the eight files of the out folder, and of `handwave.manifest.json` | Change a file's shape and its schema in the same commit. `docs/SCHEMAS.md` follows. |
| `install.sh` | The installer: a wrapper round `handwave.py init` | Idempotent. Every step is covered by `install.sh --selftest`. The work is in `cli/init.py`. |
| `demo/` | A small project that shows every feature | Its adapter is the reference example. No binary assets. The room is built in code; `Props/FloatingCrate` alone is in `demo_main.tscn`, for the editor's half of the launch loop. |
| `README.md`, `SKILL.md`, `docs/` | The documents | Describe what the code does today. A changed key, verb or flag changes them in the same commit. |

A project's own adapter is not in this repository. It lives in the game: `res://tools/handwave_<game>/`.

## The `@handwave:` tag contract

Every place where a game or an agent can extend handwave.gd carries a doc comment directly above its declaration:

```gdscript
## @handwave:<kind> <id> — <one line: what it is for, and when to override or use it>
## More lines of `##` may follow; they are read as part of the description.
func scene_key(view: Dictionary) -> Dictionary:
```

| Kind | On | `<id>` | Example |
|---|---|---|---|
| `@handwave:hook` | A method of `HandwaveAdapter` a project overrides | The method's name | `## @handwave:hook ground_height — the walkable ground under a point; override when the game has its own height field` |
| `@handwave:sensor` | A function that measures something (light, overlap, texels, frames, provenance) | A short kebab-case name | `## @handwave:sensor light-meter — per-light N·L, falloff and shadow at a point` |
| `@handwave:action` | Something the overlay does to the scene or the files (an edit, a ticket, a clear) | A short kebab-case name | `## @handwave:action clear-overlap — moves the locked prop out of what it overlaps` |
| `@handwave:ui-slot` | A region of the HUD (a bar, a card, a picker, the drawer) | A short kebab-case name | `## @handwave:ui-slot bottom-bar — the action pills` |
| `@handwave:theme-token` | A token of `HandwaveTheme` | The token's name | `## @handwave:theme-token CYAN — focus, keys, the hover box` |

Rules:

- One tag per extension point, on the line above the `func`, `var` or `const` it describes. Inside a function, a
  tag may instead end the line of code it describes (`var bar := HBoxContainer.new()  ## @handwave:ui-slot ...`).
  `<id>` is unique within its kind. The separator after the id is an em dash; a hyphen or a colon is also read.
- The description is written for an agent that has never seen the code: say what the thing returns or does and
  when a project would touch it. No history, no ticket numbers.
- A tag is a promise. Renaming a tagged method, or changing what a tagged hook returns, is a breaking change.
- `python3 addons/handwave_gd/cli/handwave.py --customize` prints every tag as an indexed map (`--json` for a
  program). Adapter methods and theme tokens that have no tag yet are still listed, marked `~`. Run it after you
  add a tag and read your own line.

## The CLI contract

- **No dependencies.** Python 3 standard library only, no `pip install`, no compiled parts. It runs where there is
  no Godot, no display and no network.
- **Runs from anywhere.** `handwave.py` adds its own folder to `sys.path`, so `python3 addons/handwave_gd/cli/handwave.py`
  from a project root and `./handwave.py` in its folder both work, through a symlinked addon too.
- **The folder.** `--dir`, else `$HANDWAVE_OUT`, else the pre-rename environment variable, else `./.handwave`.
  `handwave.py where` prints the answer. The runtime resolves the same folder (`HandwaveAdapter.out_dir()`).
- **The file protocol.** A write is the whole file to `<file>.tmp`, then a rename, under an exclusive `<file>.lock`
  (stale after 5 s). The read, the edit and the write of one verb happen under that lock. `rev` goes up by one with
  every write and never down. The runtime (`handwave_pins.gd`) follows the same rules. Do not write these files any
  other way.
- **Names.** The patch is `handwave_patch.json`. The pre-rename file name is read when that file does not exist and
  is never written.
- **Values are absolute.** A patch holds world-space values, never deltas.
- **Promotion never surprises.** `promote` prints a diff and writes nothing; `--apply` writes `.tscn` edits only. A
  builder script is never written by the CLI. `clear` snapshots the patch to `history/` before it drops a scene.
- **`tscn.py` preserves bytes.** It edits inside one section. Every line it does not edit is written back as it
  was read: no re-ordering, no id renumbering, no re-formatting.
- **Output is for agents.** Plain text, stable labels (`SET`, `ADD`, `EDIT`, `DELETE`, `NOTE`, `THEN`), no colour codes.
  A failure exits non-zero and says what to do next.
- **Every verb has a selftest line.** A new verb, flag or file field comes with a check in `--selftest`.
- **Read-only verbs stay read-only.** `pins` (the list), `show`, `summary`, `state`, `wires`, `proposals` (the
  list), `tickets`, `issue`, `repro`, `validate`, `where` and `promote` without `--apply` or `--clear` write
  nothing, not even a lock file. An agent runs them on a folder it must not change.
- **The CLI and the MCP server are one thing.** A new tool comes with a verb, and a new verb that an agent needs
  comes with a tool. Both call the same function in `cli/`. Neither names a vendor or looks at who called it.
- **A proposal is not a patch.** `propose` writes `proposals.json` only. `handwave_patch.json` changes when the
  person presses `Accept` or `Tweak` in the game, or when an agent applies what the person asked for.
- **A file with several writers is merged.** `annotations.json` and `proposals.json` are written by the game, the
  editor and agents. A write reads the file again under its lock and changes one pin or one proposal; no writer
  puts back a list it read earlier. `add-pin` appends and touches no other pin. `propose --id` does not make a
  proposal the person decided pending again without `--force`.
- **An agent's pin is a note.** `add-pin` writes `annotations.json` (and the picture it was given) only, with
  `source: "agent"`. It changes no scene and no patch.
- **Going to a pin changes no scene.** `view-pin` writes `view_pin.json` only: the pin as `annotations.json` holds
  it, a `rev` one up, and the time after which no game goes to it. The game moves its own view and pauses; it
  writes no file for it.
- **A scene the editor holds goes through the editor.** `promote --apply` does not write a `.tscn` that a live
  editor of the project has open: it sends the edit to `editor_queue.json` and waits for the ack. A refusal or no
  answer is a non-zero exit, and nothing is written there or on disk; there is no silent fall back. `--no-editor`
  is the only way to the file. Each of the two editor files has one writing side: the CLI never writes
  `editor_state.json`, the editor never writes `editor_queue.json`. One key of `editor_state.json` is the
  running game's, `hud`: the game sets it under the file's lock, and the editor keeps it when it writes.
- **Compact Playtest takes no game key.** With `tools` off and no StageCam or freeze, the overlay handles `F1`,
  the `handwave_toggle` (`F2`), `handwave_scrub` (`F3`) and `handwave_mark_moment` (`F4`) actions, `Ctrl+Z`, `Ctrl+Y`,
  an `Esc` that closes something, and the one click of `Pin object`. A new single-key shortcut goes behind
  `hands_on()`. Collapsed, a middle click and a `Ctrl+RightClick` off every pin are the game's, and `Ctrl+Click`
  pins only while `handwave/input/allow_collapsed_ctrl_click` is on.
- **A moment is saved at the press.** `Mark moment` asks nothing, pauses nothing and keeps the frame of the
  press: a note added later never takes the picture again.
- **The editor is no remote control.** The producers of editor operations are `promote --apply` and the
  person's own click in the editor's Scene Edits tab, both from the patch. No verb and no tool makes a node,
  attaches a script, reparents, or changes a setting in the editor.
- **`promote` writes only where the scene is.** A world that a script builds at run time inside a shell scene is
  in no `.tscn`: nothing is written there. One piece of a batch (`#i`) is never written into a `.tscn`.

## UX and QoL rules

Every feature in handwave.gd serves two users at once — the person walking around inside the running game and the
agent reading the folder — and must feel native to the existing loop rather than bolted on:

- **Zero blank-page ceremony.** Do not make the person stop playing to set up a feature before it is useful. Seed
  sensible defaults from what the running scene already knows (e.g. `Auto-frame` from floors, lights and player),
  and stay visually absent while unused (no extra bar clutter in solo playtest).
- **Weave into the moment of decision.** Put controls where the person already acts (angle pills on the Proposal
  card, `+ Views` on `F6 Ask`, `☆ Save as View` on Pins, `Focus` / `Open` pills on toasts) instead of adding yet
  another standalone drawer.
- **Never interrupt active gameplay.** Compact Playtest takes no bare game keys. An agent request that would take
  over the camera or pause a live run defers with a non-blocking consent toast while the person is actively playing,
  and an agent may never flip off its own consent gate (`unattended`).
- **Keep passive automation quiet and bounded.** Auto-capture and sensors start off or zero-cost when idle, guard
  against self-induced spikes and spam with cooldowns and distance checks, and ring-cap files on disk.
- **Make staleness and reversibility obvious.** Show when edits outdate earlier captures (`↻`), push external patch
  edits onto `Ctrl+Z`, and preserve the person's spot across reloads (`Shift+F5`).
- **Dual-use by default.** Every in-game instrument feeds structured, grounded data (paths, light readings, metrics,
  provenance) to the CLI and stateless MCP tools over the same JSON files.
- **AI / No-AI symmetry.** Every feature stands on its own for a person playing alone or a team with no agent: what it
  records shows in the game and in the Godot editor's panels (the `Pins` tab, `Scene Edits`) with no CLI. A control
  that only an agent answers (a view's `Ask`, `Unattended`) stays hidden until an agent is active
  (`HandwaveUi.agent_active()`); `F6` still opens `Ask` when pressed.

## Verification

Run the ones your change can affect, and say in your report which you ran and what they printed.

```sh
python3 addons/handwave_gd/cli/handwave.py --selftest      # HANDWAVE_CLI_SELFTEST PASS n/n
python3 addons/handwave_gd/cli/promote.py --selftest       # PROMOTE_SELFTEST PASS n/n
python3 addons/handwave_gd/mcp/server.py --selftest        # HANDWAVE_MCP_SELFTEST PASS n/n
bash install.sh --selftest                                 # INSTALL_SELFTEST PASS n/n
python3 addons/handwave_gd/cli/handwave.py dropin --godot "godot"   # HANDWAVE_DROPIN PASS n/n (three temporary projects, no adapter)
python3 addons/handwave_gd/cli/handwave.py editor-check --godot "xvfb-run -a -s '-screen 0 1280x720x24' godot"   # HANDWAVE_EDITOR_CHECK PASS n/n (a real editor; it needs a display)
godot --headless --audio-driver Dummy --path demo -s res://addons/handwave_gd/editor/apply_check.gd   # HANDWAVE_EDITOR_APPLY PASS n/n (the applier and the Scene Edits tab's patch_ops, no editor)
godot --headless --audio-driver Dummy --path demo --import
godot --headless --audio-driver Dummy --path demo res://demo_main.tscn -- --handwave-selfcheck   # HANDWAVE_SELFCHECK PASS n/n
xvfb-run -a godot --rendering-driver opengl3 --audio-driver Dummy --path demo res://demo_main.tscn -- --handwave-selfcheck   # with a renderer: the batch checks run, and a bad polygon is an error
```

- Never start Godot on a project that has no `run/main_scene`: it opens a desktop dialog and hangs a headless run.
- A change to the runtime is not verified by the CLI's selftest, and the other way round.
- The headless renderer keeps no `MultiMesh` transforms and draws nothing: the checks of one piece of a batch
  print `skip` there. Run the selfcheck with a renderer (the `xvfb-run` line) after a change to `handwave_patch.gd`,
  `handwave_pick.gd`, `handwave_gizmo.gd`, `handwave_zones.gd` or the HUD's line work (wires, handles, ghosts).
- A change under `editor/`, in `plugin.gd` or in `cli/editor.py` is verified by `editor-check`, with a display:
  without one it runs the headless part only and says so. The CLI's selftest plays the editor from a thread; it
  does not prove the editor's side.
- `editor-check` also plays the launch loop in a copy of `demo/` (a game, its `.zip`, an editor, the saved
  scene): `FloatingCrate` is the one node `demo/demo_main.tscn` holds, and its place is said again in
  `cli/editor_check.py` (`LAUNCH_AT`, `LAUNCH_KEY`) and `demo/demo_adapter.gd`: change all three.
  `HANDWAVE_CHECK_SHOTS=<folder>` keeps its three pictures.
- A headless `--import` must stay what it was: no bridge, no panel, no file. `editor-check` looks. Do not add a
  `preload` to `plugin.gd`.
- The selfcheck fails when the engine logged an error while it ran (`log: the engine logged no error`). Do not
  silence it: find the error.
- A world value goes into the part it names: `handwave_patch.gd` writes a turn into the basis and a place into
  the origin. Do not use `global_position` or `global_rotation` there: they work the whole transform out again
  through the parent, and a node would not come back as it was built.
- The decoupling gate: no game's class, path or name anywhere under `addons/handwave_gd/` or `demo/`. The runtime
  selfcheck in the bare `demo/` project is what proves it.
- The agent-agnostic gate: no vendor's or product's name in any file of the repository. `handwave.py --selftest`
  and `mcp/server.py --selftest` both look.

## Style

- GDScript: typed, tabs, `##` doc comments that say why. Load other handwave scripts by `preload` constant, except
  in `handwave_boot.gd` and where a script may be stripped (then `load()` by path).
- Python: one file per concern, functions over classes, no third-party imports, lines up to about 130 columns.
- Prose: plain, direct, concrete. Write what the code does today. No emojis.
- Comments describe the code as it is, not how it got there.

## Git

- Stage explicit paths. Never `git add -A`: other agents may be working in sibling worktrees and folders.
- Commit only what you changed. Never commit `.handwave/`, `override.cfg`, `.godot/` or `__pycache__/`.
- Message format: `feat|fix|docs|test|refactor: <what changed>`.
- Do not push, tag or open issues unless asked.

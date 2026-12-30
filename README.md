<p align="center">
  <img src="docs/media/handwave-banner.png" alt="handwave.gd — Play. QA. Move. Adjust. Wire. Pin." width="900">
</p>

<h3 align="center">Stop triaging bug reports from blurry screenshots and vibes.</h3>

<p align="center">
  <strong>handwave.gd</strong> is an in-game debug, QA, and live level-editing overlay for <strong>Godot 4.5+</strong>.<br>
  Kinda like <code>BugIt</code> from Unreal if it didn't just stop at coordinates.
</p>

<p align="center">
  <img src="docs/media/handwave-hero.gif" alt="handwave.gd 5-step loop: Ctrl+Click pin and World Beacon, free-fly StageCam and tape measure, live edit and Ctrl+Z undo, Godot Editor jump and Apply, and opt-in AI competing ghost proposals" width="880">
</p>

One key (`F4`) or one click (`Ctrl+Click`) inside your running game saves a screenshot and an exact ticket back to the
crime scene: the scene file, camera pose, player position, node under the cursor, and sensor readings. Open the `Handwave`
bottom panel in the Godot editor, double-click the pin, and you are staring straight at the broken node.

**Play. QA. Move. Adjust. Wire. Pin.**
Then hand it to engineering so they can hate you — with exact node paths and coordinates.
Or hand it to a coding agent so it can hate you instead.
**Now everyone is upset, and we all win.** Remember: no one loses with high-quality games.

MIT licensed. Zero third-party dependencies. Automatically stripped from release exports.

---

## Setup in 30 seconds

**Option 1 — In Godot (no terminal):** Copy `addons/handwave_gd/` into your project, enable **handwave.gd** in
`Project Settings > Plugins`, and click **`Enable for Team`** (or **`Local Only`**) on the setup banner in the
`Handwave` bottom panel.

**Option 2 — One command (macOS / Linux / Git Bash):**

```sh
git clone --depth 1 https://github.com/dcw-labs/handwave.gd.git /tmp/hw && bash /tmp/hw/install.sh /path/to/your/game
```

Add **`--local`** to keep `project.godot` untouched (wires into gitignored `override.cfg` so your PR stays clean), or
**`--agents`** to also configure MCP + `SKILL.md`. On Windows, run `python /tmp/hw/addons/handwave_gd/cli/handwave.py init C:\path\to\game` (Python 3 stdlib only).

Run your game and press **`F2`** (or **`F4`** to mark a moment with zero pause). No adapter, no config file, no server
required — the overlay automatically discovers your 3D, 2D, or UI view, your player, walkable floor, and props.

<details>
<summary>All installer options (<code>--copy</code>, <code>--link</code>, <code>--local</code>, <code>--agents</code>, <code>--mcp</code>, <code>--skill</code>, <code>--scaffold-adapter</code>)</summary>

`install.sh` wraps `handwave.py init` (Python 3 standard library only, cross-platform). If you already unzipped the addon
into `addons/handwave_gd/`, run `python3 addons/handwave_gd/cli/handwave.py init` inside the project to wire it in place.

| Option | What it does |
|---|---|
| `--copy` | Copy the addon into the project (default). |
| `--link` | Symlink it instead — one checkout, `git pull` updates every project. |
| `--local` | Short for `--autoload=override`: autoload in gitignored `override.cfg`, `project.godot` untouched. |
| `--autoload=project` | Add the `Handwave` autoload to `project.godot` and enable the editor plugin (default). |
| `--agents` | Wire both agent integrations (`--mcp` + `--skill`) at once. |
| `--mcp` | Write a `.mcp.json` + `.agents/plugins/handwave/` entry for the stdio MCP server. |
| `--skill` | Copy `SKILL.md` into `.agents/skills/handwave/SKILL.md` for shell/CLI agents. |
| `--scaffold-adapter=<slug>` | Create `tools/handwave_<slug>/<slug>_handwave_adapter.gd` to teach Handwave about your game. |

Re-running `init` / `install.sh` is safe and idempotent.

</details>

---

## Play. QA. Move. Adjust. Wire. Pin.

Whether you are shipping solo, wrangling a small indie team, or surviving a 40-person studio sprint, handwave.gd saves
real time in QA, UX, and design — right inside the running game:

| Verb | What you do in-game | Why it saves your sanity |
|---|---|---|
| **Play** | Walk around normally (`F2` opens **Compact Playtest** without stealing your game's keys). | Playtesters don't need a manual and never fight the overlay for controls. |
| **QA** | **`F4`** marks the exact frame with zero pause (`Moment saved`). **`F3`** freezes and scrubs the last **120 frames**. **`M`** opens a **9x9 pixel loupe** with RGBA, draw order, and sprite fringe halos ringed. | Repro timing bugs, combat hit-frames, and bad alpha fringes without recording 2 GB of video. |
| **Move** | Open **Tools** → click any prop for a live gizmo, or **`Carry`** it on the pointer and walk it where it goes. **`Shift+G`** drops floating props to the floor. **`Measure`** checks a doorway or a ceiling against the player in two clicks. **`O`** flags solid-on-solid overlaps and floating props; **`C`** pops a clipping prop cleanly out of the wall. | Fix "this crate is floating 1 m in the air" where you actually saw it, with 50-step `Ctrl+Z`. |
| **Adjust** | **`H`** paints a walkable **light heat-map** across the floor. **`L`** draws light falloff rings; click any light to tune energy, range, color, and live candle/torch/lightning flicker. | Spot dark dead-zones and light a room live without guessing Inspector numbers. |
| **Wire** | **`4 Wire`** draws trigger volumes, patrol waypoints, and glowing arcs from triggers to targets. Click **`Change target`** (or **`L`** to place a new wired light) and walk straight into the zone to test it. | Rewire triggers and prototype interactions with zero code and full `Ctrl+Z`. |
| **Pin** | **`Ctrl+Click`** any node, type a note, hit **`Enter`**. Click **`Export playtest…`** to pack every note, screenshot, and live edit into one `.zip` on your Desktop. | No more *"hey a box is floating somewhere near the wall idk"* screenshots in chat. |

Hold **backtick** (`` ` ``) at any time to peek at the unedited scene, then release to bring your edits back. Press
**`B`** to cut a complete bug-ticket bundle (`ticket.md`, `repro.json`, crop + full frame, Markdown on your clipboard).

---

## The Clear Divide: Pure Godot or Optional AI

The running game, the Godot editor, and any coding agent never open a socket and never talk directly. They share one
plain folder of JSON files (`.handwave/`). **Pick whichever half fits how you work — or use both.**

### Option A: Pure Godot (zero AI, zero Python, zero terminal)

Allergic to AI? Great. Never touch the CLI. The entire QA-to-editor loop lives inside Godot:

1. **Tester plays & pins.** Run a debug build, hit `F4` (`Mark moment`) or `Ctrl+Click` on broken nodes, optionally drop
   or re-light things in `Tools`.
2. **Tester sends one file.** `F2` → `Review pins (N)` → **`Export playtest…`** writes one
   `handwave-playtest-<date>-<time>.zip` to the Desktop (notes, screenshots, and any live scene edits).
3. **Developer imports it in Godot.** Open the **`Handwave`** bottom panel → **`Pins`** tab → **`Import playtest…`**.
   Double-click any pin: Godot opens the right `.tscn` with the exact node selected (or opens the builder script line if
   your level is procedural). Hit **`▶ In Game`** to jump the running game straight back to the pin's camera pose.
4. **Developer applies edits as one Undo step.** Switch to the **`Scene Edits`** tab to review diffs
   (`pos (-1.4, 1, -0.8) → (-1.4, 0, -0.8)`, light tweaks, wires). Click **`Apply`** (or **`Apply All (This Scene)`**)
   to write them into the open `.tscn` as **one `Ctrl+Z` undo step**, then **`Ctrl+S`** to save — or **`Discard`** to
   reject.

Every `Apply`, `Discard`, and import snapshots the previous patch into `.handwave/history/` first, so nothing is ever
lost by accident.

### Option B: Optional AI Agent (CLI or stdio MCP)

Using a coding agent? Hand it facts instead of begging it to guess coordinates in a 3D scene it can't see.

```sh
HW="python3 addons/handwave_gd/cli/handwave.py"
$HW pins --open                                              # read-only: note, key, builder line, light/overlap diag
#1 open demo_room (props)  I can walk underneath this
     key   prop:crate@-1.40,1.00,-0.80

$HW set demo_room "prop:crate@-1.40,1.00,-0.80" pos=-1.4,0,-0.8   # crate drops live in the running game ~0.5s later
$HW promote demo_room --apply                                     # writes into demo_main.tscn (through open editor as 1 undo step)
$HW pins resolve 1 --reply "lowered onto the floor"
```

What your agent gets over the exact same `.handwave/` folder:

- **Read the room:** `pins --open`, `state` (live camera + locked node + zones), `wires` (every `When -> Action -> Target`
  with broken targets flagged), `tickets`, and `repro`.
- **Propose before touching:** `propose` renders the agent's idea inside your running game as **gold ghosts** with a
  card — you click **`Accept`**, **`Tweak`**, or **`Dismiss`**. Nothing changes until you say so.
- **Agent QA pins:** An agent can leave its own findings with `add-pin`, tagged `[QA]` behind a separate `QA Agent (N)`
  pill so it never pollutes your own notes.
- **Editor-safe promotion:** `promote --apply` never silently stomps on a `.tscn` you have open in Godot — it routes the
  change through the open editor as one `Ctrl+Z` step (and leaves unsaved scenes unsaved so you keep control).
- **Playtest todo checklists:** Write ordered steps for a test run with `todo set` (or `handwave_set_checklist`); the
  overlay shows a `Todo (done/total)` drawer where hovering any item reveals its full context/note, clicking **Pass** /
  **Fail** (auto-pins a frame and links `fail_pin`) / **Skip** writes back to `checklist.json`, and **`Pin HUD`** keeps
  a slim click-through corner card visible even while `F2` is closed.
- **No shell? Use MCP:** `addons/handwave_gd/mcp/server.py` exposes the exact same 10 tools over stdio with Python 3's
  standard library — no port, no daemon, no API key. Give your agent its manual with `$HW --skill` (or [SKILL.md](SKILL.md)).

**It is literally just a folder of JSON files:**

```text
.handwave/
├── annotations.json + pins/   # Pins, screenshots, camera poses, node keys, diagnostics
├── checklist.json             # Playtest todo steps, hover context notes, pass/fail status & linked fail_pin
├── handwave_patch.json        # Live world-space edits, lights, props, zones & wires
├── live_state.json            # What the HUD shows, or a player sample with Live Track on
├── proposals.json             # Agent suggestions waiting for Accept / Tweak / Dismiss
├── tickets/ticket-NNN/        # One-key bug bundles (ticket.md, repro.json, frames)
└── editor_state.json / editor_queue.json  # Safe handshake with an open Godot editor
```

---

## Try the 4-bug demo room

No assets to download — `demo/` is a self-contained stone & timber room built in code with four bugs left in on purpose
so you can kick every tire in two minutes:

```sh
godot --path demo              # play the room right now
godot --editor --path demo     # open it in the editor to try the Handwave bottom panel
```

1. **`FloatingCrate`** — hanging 1 m in the air so you can walk right underneath it. `Ctrl+Click` to pin, `Export playtest…`,
   open in the editor's `Pins` tab, or drop it live with `Shift+G`.
2. **`ClippingCrate`** — glowing crate tilted straight into `NorthWall`. Press `O` to flag the overlap, `C` to pop it
   cleanly out of the wall.
3. **West nook dark spot** — shaded behind `NookWall`. Press `H` for the light heat-map and `L` for light rings.
4. **`Sentinel`** — patrolling `Sprite3D` with an intentional dark matte fringe. Press `F3` to scrub 120 frames and `M`
   to inspect the fringe texels in the 9x9 loupe.
5. **Bonus live wire:** Click **`Try the lantern`** on the demo's top bar to walk into `LanternZone`, press `4 Wire`,
   retarget the trigger from `Lantern` to `HearthFire`, and watch it work live with zero code.

Want to script the launch loop automatically?

```sh
godot --path demo -- --handwave-demo=launch-export --handwave-shot=tester.png
godot --path demo -- --handwave-demo=launch-fix --handwave-shot=fixed.png
```

---

## Zero release bytes

A debug overlay should never accidentally ship in your release build. handwave.gd guards against it with **three
independent locks**:

1. **The boot stub (`handwave_boot.gd`).** About 20 lines with zero preloads. Its very first line is
   `if not OS.is_debug_build(): queue_free()`. In a release build nothing else is loaded, parsed, or run.
2. **The export strip plugin.** With the `handwave.gd` editor plugin enabled (`Project Settings > Plugins`), release
   exports automatically strip `addons/handwave_gd/` (leaving only the stub), your adapter folder, `handwave.manifest.json`
   and `.handwave/` (or the folder `handwave/output/dir` names).
3. **The `--autoload=override` option.** Keeps the autoload in gitignored `override.cfg` so `project.godot` doesn't even
   mention handwave.gd.

In a debug build, the idle overlay skips HUD layout and checks its files every half second. Live Tracking starts
off each run. Only the player can turn it on. Set `handwave/provenance/mode` to `always`, `on_open` (capture builder
lines from the first `F2`) or `off`. Turn off `handwave/input/allow_collapsed_ctrl_click` if your game uses `Ctrl+Click` itself.

---

## Teaching handwave.gd about your game (optional)

Zero-config works out of the box (`+ Prop` scans `res://` as plain text without loading scenes; `res://handwave.manifest.json`
lets you tune `include`, `exclude`, `actors`, and `scale`).

When you want custom level keys, custom lighting meters, keep-out zones, wire recipes, or custom HUD colors, subclass
`HandwaveAdapter` in **your own project** (`tools/handwave_<game>/`). You never fork or edit the addon core.

```sh
python3 addons/handwave_gd/cli/handwave.py --customize   # indexed map of every extension hook & theme token
python3 addons/handwave_gd/cli/handwave.py --profile     # scans your project and suggests which hooks pay off
```

Full adapter recipes and code: [docs/CUSTOMIZE_WITH_AI.md](docs/CUSTOMIZE_WITH_AI.md).

---

## Reference & deep dives

Prefer the full manual? Everything is documented in `docs/` ([Quick start](docs/QUICKSTART_STE.md),
[Mechanics & sensors](docs/MECHANICS.md), [File schemas](docs/SCHEMAS.md),
[Customize with AI](docs/CUSTOMIZE_WITH_AI.md), [Vision & architecture](docs/VISION_AND_ARCHITECTURE.md)), or expand
the quick references below.

<details>
<summary><strong>Full keybindings & HUD controls</strong></summary>

`F4` (`handwave_mark_moment` Input Map action, keyboard or gamepad) works with the HUD open or closed and never pauses
the game. `F2` opens **Compact Playtest** (`Mark moment`, `Pin object`, `Review pins (N)`, `Tools`). Clicking **`Tools`**
opens the full workspace (remembered across runs via `editor_state.json`), which has two states: **Live** (the strip's
`Live` pill; the game keeps running and keeps `WASD` + game keys) and **StageCam** (`Space`: pauses the game, free-fly
camera, single-key shortcuts active; the sensor pills show their keys, `L Light`, `O Overlap`, only here). `F2`, `F3` and
`F4` are the Input Map actions `handwave_toggle`, `handwave_scrub` and `handwave_mark_moment`: bind them to other keys
or pad buttons in the project.

| When | Input | What it does |
|---|---|---|
| Always | `F2` | Open the HUD (Compact Playtest, or Tools if chosen last) or collapse it |
| | `F6` | Open Ask. **Live Track** shows your coordinates and shares changes through `live_state.json` up to once a second with the HUD closed. Choose **Stop tracking** in the same panel. It starts off each run |
| | `F4` (`handwave_mark_moment`) | Mark moment: saves the frame and where you stand with no pause. Toast offers optional `Add note` |
| | `Ctrl+Click` | Pin a note on the thing under the cursor: type, `Enter`. Collapsed too, unless `handwave/input/allow_collapsed_ctrl_click` is off |
| HUD open | `Guide` | Start a **World Beacon** from Review pins, a Todo step or an Ask reply with a 3D destination. Follow the gold arrow and distance with `F2` closed. Choose `Stop beacon` on the bar to clear it |
| | middle-click | Pin a note, as `Ctrl+Click` (collapsed, a middle click is always the game's) |
| | `Ctrl+Click` on a `#N` disc | Re-open that pin's note (empty + `Enter` deletes it) |
| | `Ctrl+Right-Click` on a disc | Delete the pin (anywhere else the click is the game's) |
| | `F2` held + `Backspace` | Delete the last pin of this scene |
| | `F3` | Freeze on this frame and open the 120-frame Replay strip; again: live |
| In a note | type, `Enter` / `Esc` | Save / cancel (keys do not leak to the game). Tag pills: `Light Move Scale Swap Bug` |
| Compact Playtest | `Mark moment` / `Pin object` | Same as `F4` / next click pins what is under the cursor (`Esc` cancels) |
| | `Review pins (N)` | Drawer with your pins, `QA Agent (N)` filter when an agent pinned, and `Export playtest…` |
| | `Tools` | Switch to full workspace (`Playtest` pill switches back) |
| Tools (Live) | hover / click | Inspect / lock node (shows card + gizmo handles). `Esc` closes the pins drawer, then unlocks |
| | drag arrow, square, or ring | Move on axis, move on floor, rotate yaw (flat rose ring) or pitch (upright red ring); 2D/UI gets X/Y/XY handles |
| | wheel over handles | Scale 5% |
| | `Alt+Click` | Pick through to the next object behind the cursor (`Layer 2/4`) |
| | `Shift` + hover or click | Meter the spot as if a sprite stood there |
| | `Ctrl+Shift+Click` | Freeze, lock target under cursor, and open the 9x9 loupe |
| | `Space` | StageCam on / off |
| | `Shift+F5` | Reload shaders and scene from disk |
| | `Ctrl+Z` / `Ctrl+Y` / `Ctrl+D` | Undo (50 steps) / redo / duplicate locked node (or one MultiMesh instance) |
| | hold `` ` `` (backtick) | Peek at the unedited scene; release to restore edits |
| | `Shift` + drag ring | Snap rotation to 15-degree steps while Angle Snap is Off |
| | `Alt` + drag arrow or square | Drag a duplicate (on a lamp: move lamp without its paired light) |
| | `Del` or `Backspace` | Delete locked node (patch add removed, scene node hidden & promoted as delete, MultiMesh piece folded away; `Ctrl+Z` restores) |
| | `Ctrl+M` | Mute / unmute the Master audio bus |
| | `F1` | In-game help card, Playtest and Tools keys (`Esc` closes; the Playtest bar's `?` opens it too) |
| StageCam | hold right-click + `WASD` `Q` `E` | Free-fly camera (`Shift`: 2.5x, wheel: speed, `Home`: reset to game camera) |
| | `1` `2` `4` | Select / Pin / Wire mode |
| | `K` | With Behavior drawer open: eyedropper to pick wire target (`Esc` cancels) |
| | `L` | Toggle all light bulbs and floor falloff rings (with trigger zone locked in `4 Wire`: place wired light at cursor) |
| | `H` | Toggle floor light heat-map (0.5 m grid, up to 20 x 20 m) |
| | `M` | Toggle 9x9 texel matte loupe (RGBA, alpha cut, draw order, fringe highlight) |
| | `O` | Toggle Overlap: the bounds check for overlapping, floating and sunk props (`◀` `▶` cycle findings) |
| | `C` / `Shift+C` | Clear overlap on locked prop (+3 cm) / part movable neighbors away from it |
| | `G` / `Shift+G` | Drop locked node onto surface below it / straight to ground |
| | `R` | Carry the locked node on the pointer (the card's `Carry` pill does it in Live too): `Click` drops it as one undo step, wheel or `Q` `E` turn, `R` `F` or `PgUp` `PgDn` lift, `N` hangs it on a wall, `Right-Click` or `Esc` puts it back |
| | `U` | Tape Measure (the strip's `Measure` pill): two clicks span `A` to `B` with distance, XZ and height, graded against the player (`PASS` / `TIGHT` / `BLOCKED`, `CLEAR` / `LOW`); `F4`, `Ctrl+Click` or `Pin span` saves it on a pin, `Esc` clears |
| | `B` | Write ticket bundle (`ticket.md`, `repro.json`, crop + full frame) and copy Markdown |
| | `P` | Pin this frozen frame (with actor state, texel, and sort rank) |
| | `F5` | Reload patch and pins from disk |
| | arrows, `PgUp` / `PgDn` | Nudge locked node 0.05 m (`Shift` 5x, `Alt` 0.01 m; 2D/UI: 1 px) |
| | `,` `.` / `-` `=` | Rotate 15 degrees (`Shift` 5) or Angle Snap step / scale 5% |
| | `X` / `Shift+X` / `V` | Flip +90 / -90 about X / Flip 180 about Y |
| | `T` | Cycle Angle Snap: `Off`, 5, 15, 45, 90 degrees |
| Ghost Stamp | mouse / `Click` / `Shift+Click` | Preview with `CLEAR`/`OVERLAP` + light badge / place once / keep stamping |
| | `Q` `E` / `R` `F` / `0` / `N` | Rotate / height offset / reset height / toggle Surface Align (`Right-Click` or `Esc` cancels) |
| Frozen (`F3`) | `,` `.` / `[` `]` / `Space` | Jump to state-change marks / step 1 frame (`Shift`: 10) / play or pause ring |
| | drag timeline / right-click + `WASD` | Scrub directly / orbit StageCam around the frozen frame (`F3` or `Esc` resumes live) |

</details>

<details>
<summary><strong>Pure Godot <code>Scene Edits</code> behavior & Runtime Patches</strong></summary>

| Button | Open `.tscn` scene | `handwave_patch.json` |
|---|---|---|
| `Apply`, `Apply All (This Scene)` | Applies move, light tweak, add, delete, swap, or wire (`metadata/handwave_behavior`) as one undo step; marks scene unsaved | Removes applied entry |
| `Ctrl+Z` after `Apply` | Reverts the edit in the scene | Entry stays out (previous patch is backed up in `.handwave/history/`) |
| `Discard` | Unchanged | Removes entry (previous patch backed up in `.handwave/history/`) |

Scenes built procedurally by scripts at run time are listed cleanly as **`Runtime Patch (applies live on play)`** — never
as an error. `Focus` opens the mapped editor scene (`EDITOR_SCENES`) or jumps straight to the builder script line in the
script editor.

</details>

<details>
<summary><strong>Game CLI flags, MCP tools & self-checks</strong></summary>

Pass flags after `--` when launching your game:

| Flag | What it does |
|---|---|
| `--handwave` | Start with the HUD open |
| `--handwave-out=<dir>` | Override the `.handwave/` folder (CLI uses `--dir` or `$HANDWAVE_OUT`) |
| `--handwave-repro=<ticket>` | Restore a ticket's scene, camera, and target |
| `--handwave-shot=<png>` | Capture one frame and quit |
| `--handwave-demo=<name>` | Run built-in overlay demos (`scrubber`, `overlap`, `stamp`, `polish`, `delete`, `wire`, `proposal`, `playtest`, `moment`, `review`) or adapter demos (`launch`, `launch-export`, `launch-fix`) |
| `--handwave-selfcheck` | Run runtime self-checks and quit |
| `--handwave-dropin[=<node>]` | Print zero-config discovery JSON (`HANDWAVE_DROPIN {...}`) and quit |

**Stdio MCP server (`addons/handwave_gd/mcp/server.py`):** 10 tools (`handwave_scene_snapshot`, `handwave_list_pins`,
`handwave_add_pin`, `handwave_inspect_wires`, `handwave_propose_patch`, `handwave_apply_patch`, `handwave_promote`,
`handwave_view_pin`, `handwave_get_checklist`, `handwave_set_checklist`), standard library only. `.mcp.json` snippet
generated by `handwave.py init --mcp` (or `install.sh <game> --agents`):

```json
{"mcpServers": {"handwave": {"command": "python3", "args": ["addons/handwave_gd/mcp/server.py"],
                             "env": {"HANDWAVE_OUT": ".handwave"}}}}
```

**Verification suite:**

```sh
python3 addons/handwave_gd/cli/handwave.py --selftest
python3 addons/handwave_gd/cli/promote.py --selftest
python3 addons/handwave_gd/mcp/server.py --selftest
bash install.sh --selftest
python3 addons/handwave_gd/cli/handwave.py dropin --godot godot
python3 addons/handwave_gd/cli/handwave.py editor-check --godot "xvfb-run -a godot"
godot --headless --path demo -s res://addons/handwave_gd/editor/apply_check.gd
godot --headless --path demo res://demo_main.tscn -- --handwave-selfcheck
```

</details>

<details>
<summary><strong>Repository layout</strong></summary>

| Path | What lives here |
|---|---|
| `addons/handwave_gd/handwave_boot.gd` | Autoload stub: debug guard, zero preloads |
| `addons/handwave_gd/handwave_overlay.gd`, `handwave_ui.gd` | Core state, input, edits, and HUD |
| `addons/handwave_gd/handwave_adapter.gd`, `handwave_theme.gd` | Game adapter hooks and HUD theme tokens |
| `addons/handwave_gd/handwave_pick.gd`, `handwave_src.gd` | Picking, provenance, and stable node keys |
| `addons/handwave_gd/handwave_light.gd`, `handwave_overlap.gd`, `handwave_matte.gd`, `handwave_scrubber.gd` | Sensors: light meter, geometry overlaps, 9x9 loupe, 120-frame replay |
| `addons/handwave_gd/handwave_pins.gd`, `handwave_patch.gd`, `handwave_ticket.gd`, `handwave_repro.gd` | Pins, live patch, ticket bundles, repro |
| `addons/handwave_gd/handwave_zones.gd` | `4 Wire` trigger volumes, behavior metadata, waypoints, and size handles |
| `addons/handwave_gd/handwave_mirror.gd`, `handwave_beacon.gd`, `handwave_checklist.gd` | World Beacons, Live Tracking, Live Agent Mirror (`live_state.json`, `proposals.json`) and Playtest Todo (`checklist.json`) |
| `addons/handwave_gd/handwave_thumbs.gd`, `handwave_tags.gd`, `handwave_catalog.gd` | Prop previews, tags, and zero-config project scanner |
| `addons/handwave_gd/plugin.gd`, `editor/` | Editor plugin, export stripper, bridge (`bridge.gd`, `apply.gd`), `Handwave` bottom panel (`pins_panel.gd`, `edits_panel.gd`, `patch_ops.gd`) |
| `addons/handwave_gd/cli/` | Stdlib-only Python CLI (`handwave.py`, `patch.py`, `promote.py`, `tscn.py`, `mirror.py`, `checklist.py`, `editor.py`, `init.py`, `brief.py`, `dropin.py`, `editor_check.py`) |
| `addons/handwave_gd/mcp/server.py` | Stdio MCP server exposing the `.handwave/` folder as 10 tools |
| `addons/handwave_gd/schema/` | JSON Schemas for all `.handwave/` files and `handwave.manifest.json` |
| `demo/` | Self-contained 4-bug demo room and reference adapter |
| `docs/` | [Quick start](docs/QUICKSTART_STE.md), [customize with AI](docs/CUSTOMIZE_WITH_AI.md), [mechanics](docs/MECHANICS.md), [schemas](docs/SCHEMAS.md), [vision](docs/VISION_AND_ARCHITECTURE.md) |

</details>

<details>
<summary><strong>Known limits</strong></summary>

- **3D vs. 2D/UI live patching:** Live patches cover 3D nodes (transforms, visibility, lights, added props/lights/actors/zones,
  swaps, environment energy, behavior/paths, `solid` colliders, and individual `MultiMesh` instances). 2D and UI nodes can
  be inspected and pinned, and 2D zones render in `4 Wire`, but live patching, wires, size handles, and proposal ghosts are
  3D-only for now.
- **Zone size handles:** Available on zones added by the patch; zones baked in a `.tscn` keep the scene's collider size.
- **Procedural scenes & batches:** Nodes built by scripts at run time live in no `.tscn` — `promote` prints the builder
  plan and `Scene Edits` lists them as `Runtime Patch` (`Focus` opens the builder script line). `MultiMesh` pieces are not
  written into `.tscn` files.
- **Replay ring:** Rewinds watched actors (up to 32) by restoring node state — not particles, freed nodes, or shader `TIME`.
- **Sensors:** The overlap check uses oriented bounding boxes (a chair tucked under a table reads as an overlap). The light meter
  compares light falloff and N·L without glow, fog, or tonemapping.
- **Editor specifics:** `Scene Edits` applies to the open scene's own nodes (edits inside instanced sub-scenes apply when
  that sub-scene is open). Promoting through an open editor saves using Godot's own `.tscn` formatting. On Windows, a
  crashed editor or game reads as live until restarted (`--no-editor` bypasses the bridge). `tickets/` are not included in
  playtest `.zip` imports.

</details>

---

## License

MIT — see [LICENSE](LICENSE). Version 0.2.0 ([CHANGELOG](CHANGELOG.md), [ROADMAP](docs/ROADMAP.md)).

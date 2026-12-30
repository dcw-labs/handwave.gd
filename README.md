<p align="center">
  <img src="docs/media/handwave-banner.svg" alt="handwave.gd" width="900">
</p>

<h3 align="center">Stop triaging bug reports from blurry screenshots and vibes.</h3>

<p align="center">
  <strong>handwave.gd</strong> is an in-game debug, QA, and live level-editing overlay for <strong>Godot 4.5+</strong>.<br>
  Kinda like Unreal's <code>BugIt</code>, if it didn't stop at coordinates.
</p>

<p align="center">
  <img src="docs/media/handwave-hero.gif" alt="handwave.gd 5-step loop: Ctrl+Click pin and World Beacon, free-fly StageCam and tape measure, live edit and Ctrl+Z undo, Godot Editor jump and Apply, and opt-in AI competing ghost proposals" width="880">
</p>

https://github.com/user-attachments/assets/03bfa17d-374a-4cc6-a72e-2f07d87bf57f

<details>
<summary><strong>Watch the 3:20 narrated tour — chapter index</strong></summary>

| Time | What happens |
| --- | --- |
| `0:00` | Pin a floating crate (`Box weird.`) and follow a **World Beacon** back to it. |
| `0:25` | Mark a moment (`F4`), scrub 120 frames (`F3`), jump to a hitch, and inspect a sprite alpha fringe (`M`). |
| `0:45` | Freeze into free-fly **StageCam** (`Space`), swoop under props and up to the rafters, measure headroom (`U`), and clear an overlap (`O`/`C`). |
| `1:12` | Spawn and edit props live — scale a barrel too far, accidentally delete the floor, and undo the whole mess with `Ctrl+Z`. |
| `1:30` | Check the light heat-map (`H`), tune a lantern (`L`), and rewire a trigger zone live (`4 Wire`). |
| `1:51` | Save **Camera Views**, auto-frame the room, catch a hitch with passive auto-capture, and fail a checklist step into a pin. |
| `2:09` | Export a playtest `.zip`, import it in Godot's `Handwave` panel, jump straight to the crate, `Apply`, and `Ctrl+Z`. |
| `2:31` | Opt-in AI: `Live Track` with `F2` closed, `F6 Ask` + views over CLI/MCP, and competing `Floor` / `Table` ghost proposals. |
| `3:04` | Grab the crate yourself in **Carry Mode** and drop it on the floor. |

*Recorded in the included Godot demo and editor. The hitch is deliberate; a script uses the CLI to play the agent's part.*

</details>

Hit `F4` or `Ctrl+Click` inside your running game to save a screenshot and an exact ticket back to the crime scene:
scene file, camera pose, player position, node path, and live sensor readings. Open the `Handwave` bottom panel in
Godot, double-click the pin, and you're staring straight at the broken node.

**Play. QA. Move. Adjust. Wire. Pin.**
Click **Export** and hand the single `.zip` to engineering so they can sigh and hate you — with exact node paths,
screenshots, and coordinates.
Or hand the folder to a coding agent so it can hate you instead.
**Now everyone is mildly upset, and everyone wins.**

MIT licensed · Zero third-party dependencies · Automatically stripped from release builds.

---

## Setup in 30 seconds

**Option 1 — Inside Godot (no terminal):** Copy `addons/handwave_gd/` into your project, enable **handwave.gd** in
`Project Settings > Plugins`, and click **`Enable for Team`** (or **`Local Only`**) on the setup banner in the
`Handwave` bottom panel.

**Option 2 — One command (macOS / Linux / Git Bash):**

```sh
git clone --depth 1 https://github.com/dcw-labs/handwave.gd.git /tmp/hw && bash /tmp/hw/install.sh /path/to/your/game
```

Add **`--local`** to keep `project.godot` untouched (wires the autoload into gitignored `override.cfg` so your PR stays
clean), or **`--agents`** to also configure the stdio MCP server and `SKILL.md`. On Windows, run
`python /tmp/hw/addons/handwave_gd/cli/handwave.py init C:\path\to\game` (Python 3 stdlib only).

Run your game and press **`F2`** (or **`F4`** mid-play with zero pause). No adapter, no config file, no server
required — Handwave automatically discovers your 3D, 2D, or UI view, your player, walkable floor, and props.

<details>
<summary>All installer options (<code>--copy</code>, <code>--link</code>, <code>--local</code>, <code>--agents</code>, <code>--mcp</code>, <code>--skill</code>, <code>--scaffold-adapter</code>)</summary>

`install.sh` wraps `handwave.py init` (Python 3 standard library only, cross-platform). If you already copied the addon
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

Everything runs inside your live game — built for solo devs, indie teams, and studio QA alike:

| Capability | What you do in-game | Why it saves your sanity |
|---|---|---|
| **Play & Navigate** | **`F2`** opens **Compact Playtest** without stealing your game's keys. Click **`Guide`** on any 3D pin, checklist step, or reply to drop a golden **World Beacon** (distance + off-screen arrow) while you keep playing. | Playtesters never fight the overlay for controls, and beacons walk you right back to a bug without hijacking your camera. |
| **QA without pausing** | **`F4`** silently saves the exact frame mid-run (`Moment saved`). **`F3`** freezes and scrubs the last **120 frames** with live perf/hitch ticks (`◀ Spike` / `Spike ▶`). **`M`** opens a **9×9 pixel loupe** with live RGBA, draw order, and ringed sprite alpha fringes. **`B`** cuts a full repro ticket bundle. | Catch timing bugs, framerate stalls, and crusty sprite halos the moment they happen — without recording 2 GB of video. |
| **Free-fly & Measure** | **`Space`** enters **StageCam**: freezes the game in place and unlocks a full `RMB + WASD / Q E` free-fly camera. **`U`** measures gaps and headroom in two clicks against your actual player collider (`PASS`/`TIGHT`/`BLOCKED`, `CLEAR`/`LOW`). | Fly under floating props, peek behind walls, and check real player clearance anywhere your controller won't let you go. |
| **Move & Edit live** | Click any node for live gizmo handles, **`R`** to **Carry** it on the pointer, **`Shift+G`** to drop floating props to the floor, **`O`** to flag wall overlaps & floating props, and **`C`** to pop clipping props clean out. Spawn props/lights/actors from `+ Prop` / `+ Light` / `+ Actor`. | Mess up the room on accident — even delete the floor — and smash **50-step `Ctrl+Z`**. Every edit is a reversible patch, your `.tscn` stays untouched, `` ` `` peeks at the original scene, and **`Shift+F5`** reloads right where you're standing. |
| **Light & Wire** | **`H`** paints a walkable floor **light heat-map**. **`L`** shows falloff rings and live energy, range, color, and candle/torch/lightning flicker sliders. **`4 Wire`** draws trigger volumes, waypoints, and target arcs — click **`Change target`** (or **`L`** to place a wired light) and walk in to test live. | Spot dead-dark corners, tune mood lighting in motion, and rewire triggers with zero code and full `Ctrl+Z`. |
| **Views & Checklists** | Save **Camera Views** (`Alt+B`, `Alt+1–9`) or click **`Auto-frame`** to pick starter room angles, then shoot all of them HUD-less in one click (`↻` flags stale shots after edits). Arm passive **auto-capture** on hitches, dark spots, or arrival. Run structured playtests with the **Todo checklist** (`Pin HUD` stays visible with `F2` closed; failing a step auto-pins the target). | Consistent before/after angles, automatic hitch evidence, and guided QA runs where every failed check produces a real pin. |
| **Pin & Export** | **`Ctrl+Click`** any node, write your note (`"Box weird."`), press **`Enter`**. Click **`Export playtest…`** to pack every pin, screenshot, checklist, and live edit into one `.zip`. | No more *"hey a box is weird somewhere near the wall idk"* screenshots in chat. |

---

## Pure Godot — or Opt-In AI (Zero Lock-In)

The running game, the Godot editor, and any coding agent never open a socket and never talk directly. They read and
write one plain folder of JSON files (`.handwave/`). **Everything works 100% solo with zero AI — use either workflow,
or both.**

### Option A: Pure Godot (zero AI, zero Python, zero terminal)

Allergic to AI? Great — skip the CLI completely. The whole loop lives inside Godot:

1. **Play & pin.** Run a debug build, tap `F4` (`Mark moment`) or `Ctrl+Click` broken nodes, run a `Todo` checklist,
   or tweak placements and lighting live in `Tools`.
2. **Export one file.** `F2` → `Review pins (N)` → **`Export playtest…`** writes one
   `handwave-playtest-<date>-<time>.zip` containing notes, screenshots, checklist results, and live scene edits.
3. **Import in Godot.** Open the **`Handwave`** bottom panel → **`Pins`** tab → **`Import playtest…`**. Double-click
   any pin and Godot opens the right `.tscn` with the exact node selected (or jumps to the builder script line if the
   room is procedural). Click **`▶ In Game`** to send the running game straight back to that pin's camera pose.
4. **Apply as one Undo step.** Switch to **`Scene Edits`** to inspect every diff
   (`pos (-1.4, 1, -0.8) → (-1.4, 0, -0.8)`, light tweaks, wires). Click **`Apply`** (or **`Apply All (This Scene)`**)
   to land them in the open `.tscn` as **one native `Ctrl+Z` undo step**, then `Ctrl+S` to save — or **`Discard`** to
   drop them.

Every `Apply`, `Discard`, and import snapshots the previous patch into `.handwave/history/` first, so nothing is lost
by accident.

### Option B: Opt-In AI Agent (CLI or 18-tool stdio MCP)

Don't like AI? Skip this part. Otherwise, hand your coding agent exact node paths, telemetry, and camera angles instead
of begging it to guess coordinates in a 3D scene it can't see:

```sh
HW="python3 addons/handwave_gd/cli/handwave.py"
$HW events                                                      # player F6 asks, attached views, pins & failed todos
$HW pins --open                                                 # note, node key, builder line, light/overlap diagnostics
$HW propose demo_room --id crate-fix --variants @options.json   # renders competing A/B/C ghosts live in-game
$HW promote demo_room --apply                                   # writes approved edits (through open editor as 1 undo step)
$HW resolve 1 --reply "lowered onto the floor"
```

What your agent gets over the exact same `.handwave/` folder:

- **Opt-in Live Tracking (`F6 → Live Track`):** Starts **off** every session, only toggleable by the player, with an
  obvious on-screen badge. Shares player position, facing, velocity, and room via `live_state.json` at ≤1 Hz even while
  `F2` is closed.
- **In-game chat with screenshots (`F6 Ask`):** Ask from inside the running game, attach the current target, pin, or
  all saved **`+ Views (N)`** hero screenshots (`requests.json`), and see live agent presence (`agent_state.json`).
- **Competing ghost proposals (`A/B/C`):** Agents never silently wreck your scene. `propose --variants` renders
  competing placements as live translucent ghosts with angle switcher pills — preview each option (`[` / `]`), click
  **`Accept`**, **`Tweak`**, or **`Dismiss`**.
- **Agent QA pins & checklists:** Agents can leave `[QA]`-badged pins (`add-pin`) behind a separate `QA Agent` filter
  and push structured playtest checklists (`todo set`).
- **Editor-safe promotion:** `promote --apply` never silently stomps on a `.tscn` open in Godot — it routes edits
  through the live editor as one `Ctrl+Z` undo step (leaving unsaved scenes unsaved).
- **18-tool stdio MCP server:** `addons/handwave_gd/mcp/server.py` exposes the exact same capabilities over stdio with
  Python 3's standard library — no port, no daemon, no API key. Give your agent its manual via `$HW --skill` (or
  [SKILL.md](SKILL.md)).

**It is literally just a folder of JSON files:**

```text
.handwave/
├── annotations.json + pins/       # Pins, moments, screenshots, camera poses, node keys & diagnostics
├── bookmarks.json + captures/     # Saved hero camera views, multi-angle shots & passive auto-captures
├── checklist.json                 # Playtest todo steps, pass/fail status & linked fail_pin
├── handwave_patch.json + history/ # Reversible world-space edits, lights, props, zones & wires
├── live_state.json                # Live HUD snapshot, or player sample when Live Track is on
├── proposals.json                 # Competing agent ghost proposals waiting for Accept / Tweak / Dismiss
├── requests.json + agent_state.json # In-game F6 Ask thread & live agent presence
├── tickets/ticket-NNN/            # One-key bug bundles (ticket.md, repro.json, crop + full frame)
└── editor_state.json / editor_queue.json / view_pin.json  # Safe handshake with an open Godot editor
```

---

## Try the 4-bug demo room

<img align="right" src="docs/media/box-weird.svg" alt="Box Weird, a crate floating above its own shadow" width="92">

Meet **Box Weird**, our mascot. We fixed the floating crate. Then we hit `Ctrl+Z` so you could try it.

The self-contained room in [`demo/`](demo/) has four deliberate bugs and a light switch with questionable judgement.

```sh
godot --path demo              # play the room right now
godot --editor --path demo     # open it in Godot to try the Handwave bottom panel
```

1. **`FloatingCrate`** — hanging 1 m in the air so you can walk right underneath it. `Ctrl+Click` to pin, hit `Guide`
   for a World Beacon, fly under it in `Space` StageCam, measure it with `U`, or drop it live with `Shift+G` / `R` Carry.
2. **`ClippingCrate`** — glowing crate tilted straight into `NorthWall`. Press `O` to flag the overlap, `C` to pop it
   cleanly out of the wall.
3. **West nook dark spot** — shaded behind `NookWall`. Press `H` for the light heat-map and `L` for light rings.
4. **`Sentinel`** — patrolling `Sprite3D` with an intentional dark matte fringe. Press `F3` to scrub 120 frames and `M`
   to inspect the fringe texels in the 9×9 loupe.
5. **Bonus live wire:** Click **`Try the lantern`** on the demo's top bar to walk into `LanternZone`, press `4 Wire`,
   re-point the trigger from `Lantern` to `HearthFire`, and watch it work live with zero code.

Want to script the launch loop automatically?

```sh
godot --path demo -- --handwave-demo=launch-export --handwave-shot=tester.png
godot --path demo -- --handwave-demo=launch-fix --handwave-shot=fixed.png
```

---

## Zero release bytes

A debug overlay should never accidentally ship in a release build. handwave.gd guards against it with **three
independent locks**:

1. **The boot stub (`handwave_boot.gd`).** ~20 lines, zero preloads. Its very first line is
   `if not OS.is_debug_build(): queue_free()`. In a release build nothing else is loaded, parsed, or run.
2. **The export strip plugin.** With `handwave.gd` enabled in `Project Settings > Plugins`, release exports strip
   `addons/handwave_gd/` (leaving only the stub), your adapter folder, `handwave.manifest.json`, and `.handwave/`.
3. **The `--local` (`--autoload=override`) option.** Keeps the autoload in gitignored `override.cfg` so `project.godot`
   doesn't even mention handwave.gd.

In a debug build, the collapsed overlay skips HUD layout and only runs a lightweight 0.5 s `stat` check. Live Tracking
and passive auto-capture start off every session. Tune provenance with `handwave/provenance/mode` (`always`, `on_open`,
or `off`), or turn off `handwave/input/allow_collapsed_ctrl_click` if your game uses `Ctrl+Click` itself.

---

## Teaching handwave.gd about your game (optional)

Zero-config works out of the box (`+ Prop` scans `res://` as plain text without loading scenes; `res://handwave.manifest.json`
lets you tune `include`, `exclude`, `actors`, and `scale`).

When you want custom level keys, custom lighting meters, keep-out zones, wire recipes, or custom HUD colors, subclass
`HandwaveAdapter` in **your own project** (`tools/handwave_<game>/`). You never fork or edit the addon core:

```sh
python3 addons/handwave_gd/cli/handwave.py --customize   # indexed map of every extension hook & theme token
python3 addons/handwave_gd/cli/handwave.py --profile     # scans your project and suggests which hooks pay off
```

Full adapter recipes and code: [docs/CUSTOMIZE_WITH_AI.md](docs/CUSTOMIZE_WITH_AI.md).

---

## Reference & deep dives

Full manuals live in `docs/`: [Quick start](docs/QUICKSTART_STE.md) · [Mechanics & sensors](docs/MECHANICS.md) ·
[File schemas](docs/SCHEMAS.md) · [Customize with AI](docs/CUSTOMIZE_WITH_AI.md) ·
[Vision & architecture](docs/VISION_AND_ARCHITECTURE.md) · [Roadmap](docs/ROADMAP.md) ·
[Logo & mascot](docs/BRAND.md).

<details>
<summary><strong>Full keybindings & HUD controls</strong></summary>

`F2`, `F3`, `F4`, and `F6` use the Input Map actions `handwave_toggle`, `handwave_scrub`, `handwave_mark_moment`, and
`handwave_ask` (bind them to other keys or gamepad buttons in your project). `F2` opens **Compact Playtest** without
taking bare game keys; clicking **`Tools`** opens the full workspace (**Live** keeps game movement keys; **`Space`
StageCam** pauses the game, unlocks free-fly, and enables single-key shortcuts).

| When | Input | What it does |
|---|---|---|
| Always | `F2` | Open or collapse the HUD (Compact Playtest, or Tools if used last) |
| | `F4` | Mark moment: saves the frame and position with zero pause (toast offers `Add note`) |
| | `F6` | Open **Ask** (chat + `+ Views (N)` + opt-in **Live Track** toggle, off every run) |
| | `Ctrl+Click` | Pin a note on what's under the cursor (`Enter` saves; works collapsed unless disabled in Project Settings) |
| HUD open | `Guide` | Start a **World Beacon** from Review pins, a Todo step, or an Ask reply (`Stop beacon` clears it) |
| | middle-click | Pin a note, same as `Ctrl+Click` (collapsed, middle-click stays the game's) |
| | `Ctrl+Click` / `Ctrl+Right-Click` on `#N` disc | Re-open pin note (empty + `Enter` deletes) / delete pin |
| | `F2` held + `Backspace` | Delete the last pin in this scene |
| | `F3` | Freeze and open the 120-frame Replay & perf-hitch strip (again: resume live) |
| | `F1` | In-game help card (`Playtest` and `Tools` keys) |
| Tools (Live) | hover / click | Inspect / lock node (shows card + gizmo handles; `Esc` closes drawers, then unlocks) |
| | drag arrow, square, or ring | Move on axis/floor, rotate yaw or pitch (`Shift`: 15° snap; `Alt`: drag duplicate) |
| | wheel over handles | Scale 5% |
| | `Alt+Click` | Pick through to the next object behind the cursor (`Layer 2/4`) |
| | `Shift` + hover/click | Meter light as if a sprite stood at that point |
| | `Ctrl+Shift+Click` | Freeze, lock target under cursor, and open the 9×9 matte loupe |
| | `Space` | Enter / exit **StageCam** free-fly pause |
| | `Alt+B` / `Alt+1`–`9` | Save current camera angle as a **View** / jump StageCam to saved views 1–9 |
| | `[` / `]` | Cycle competing proposal variants (`A`/`B`/`C`) when a multi-variant proposal is up |
| | `Shift+F5` | Reload shaders and scene from disk while preserving your spot, camera, and selection |
| | `Ctrl+Z` / `Ctrl+Y` / `Ctrl+D` | Undo (50 steps) / redo / duplicate locked node (or one `MultiMesh` instance) |
| | hold `` ` `` (backtick) | Peek at the unedited scene; release to restore edits |
| | `Del` or `Backspace` | Delete locked node (`Ctrl+Z` restores; `Deleted (N)` chip restores all) |
| | `Ctrl+M` | Mute / unmute the Master audio bus |
| StageCam | hold right-click + `WASD` `Q` `E` | Free-fly camera (`Shift`: 2.5×, wheel: speed, `Home`: reset to game camera) |
| | `1` `2` `4` | Select / Pin / Wire mode |
| | `L` / `H` / `M` / `O` / `U` | Light rings (or place wired light in `4 Wire`) / Light heat-map / 9×9 Matte loupe / Overlap check / Tape Measure |
| | `C` / `Shift+C` | Clear overlap on locked prop (+3 cm) / part movable neighbors away from it |
| | `G` / `Shift+G` | Drop locked node onto surface below it / straight to ground |
| | `R` | **Carry Mode** (`Click` drops, wheel/`Q`/`E` turns, `R`/`F` or `PgUp`/`PgDn` lifts, `N` hangs on wall, `Right-Click`/`Esc` cancels) |
| | `K` | With Behavior drawer open: eyedropper to pick wire target (`Esc` cancels) |
| | `B` / `P` / `F5` | Write ticket bundle / Pin frozen frame / Reload patch & pins from disk |
| | arrows, `PgUp` / `PgDn` | Nudge locked node 0.05 m (`Shift` 5×, `Alt` 0.01 m; 2D/UI: 1 px) |
| | `,` `.` / `-` `=` / `X` `V` / `T` | Rotate / scale 5% / flip ±90° X or 180° Y / cycle Angle Snap (`Off`, 5°, 15°, 45°, 90°) |
| Ghost Stamp | `Click` / `Shift+Click` / `Q` `E` / `R` `F` / `N` | Place once / keep stamping / rotate / height offset / toggle Surface Align (`Right-Click`/`Esc` cancels) |
| Frozen (`F3`) | `,` `.` / `[` `]` / `Space` / right-drag + `WASD` | Jump state marks / step 1 frame (`Shift`: 10) / play-pause ring / orbit StageCam (`F3`/`Esc` resumes) |

</details>

<details>
<summary><strong>Pure Godot <code>Scene Edits</code> behavior & Runtime Patches</strong></summary>

| Button | Open `.tscn` scene | `handwave_patch.json` |
|---|---|---|
| `Apply`, `Apply All (This Scene)` | Applies move, light tweak, add, delete, swap, or wire (`metadata/handwave_behavior`) as one undo step; marks scene unsaved | Removes applied entry |
| `Ctrl+Z` after `Apply` | Reverts the edit in the scene | Entry stays out (previous patch is backed up in `.handwave/history/`) |
| `Discard` | Unchanged | Removes entry (previous patch is backed up in `.handwave/history/`) |

Scenes built procedurally by scripts at run time are listed cleanly as **`Runtime Patch (applies live on play)`** — never
as an error. `Focus` opens the mapped editor scene (`EDITOR_SCENES`) or jumps straight to the builder script line in the
script editor.

</details>

<details>
<summary><strong>Game CLI flags, 18 MCP tools & verification suite</strong></summary>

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

**Stdio MCP server (`addons/handwave_gd/mcp/server.py`):** 18 tools, Python 3 standard library only —
`handwave_scene_snapshot`, `handwave_list_pins`, `handwave_add_pin`, `handwave_inspect_wires`, `handwave_propose_patch`,
`handwave_apply_patch`, `handwave_promote`, `handwave_view_pin`, `handwave_get_checklist`, `handwave_set_checklist`,
`handwave_get_events`, `handwave_reply`, `handwave_set_agent_status`, `handwave_list_bookmarks`, `handwave_set_bookmark`,
`handwave_set_auto_capture`, `handwave_view_bookmark`, and `handwave_capture_bookmarks`.

`.mcp.json` snippet generated by `handwave.py init --mcp` (or `install.sh <game> --agents`):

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
python3 addons/handwave_gd/cli/handwave.py editor-check --godot "xvfb-run -a -s '-screen 0 1280x720x24' godot"
godot --headless --audio-driver Dummy --path demo -s res://addons/handwave_gd/editor/apply_check.gd
godot --headless --audio-driver Dummy --path demo res://demo_main.tscn -- --handwave-selfcheck
xvfb-run -a godot --rendering-driver opengl3 --audio-driver Dummy --path demo res://demo_main.tscn -- --handwave-selfcheck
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
| `addons/handwave_gd/handwave_light.gd`, `handwave_overlap.gd`, `handwave_matte.gd`, `handwave_scrubber.gd` | Sensors: light meter, geometry overlaps, 9×9 loupe, 120-frame replay & hitch telemetry |
| `addons/handwave_gd/handwave_pins.gd`, `handwave_patch.gd`, `handwave_ticket.gd`, `handwave_repro.gd` | Pins, live patch, ticket bundles, repro |
| `addons/handwave_gd/handwave_zones.gd` | `4 Wire` trigger volumes, behavior metadata, waypoints, and size handles |
| `addons/handwave_gd/handwave_beacon.gd`, `handwave_mirror.gd`, `handwave_checklist.gd`, `handwave_inbox.gd`, `handwave_bookmarks.gd` | World Beacons, Live Tracking & Mirror, Playtest Todo checklists, `F6 Ask` inbox & presence, Camera Views & auto-capture |
| `addons/handwave_gd/handwave_thumbs.gd`, `handwave_tags.gd`, `handwave_catalog.gd` | Prop previews, tags, and zero-config project scanner |
| `addons/handwave_gd/plugin.gd`, `editor/` | Editor plugin, export stripper, bridge (`bridge.gd`, `apply.gd`), `Handwave` bottom panel (`pins_panel.gd`, `edits_panel.gd`, `patch_ops.gd`) |
| `addons/handwave_gd/cli/` | Stdlib-only Python CLI (`handwave.py`, `patch.py`, `promote.py`, `tscn.py`, `mirror.py`, `checklist.py`, `inbox.py`, `bookmarks.py`, `editor.py`, `init.py`, `brief.py`, `dropin.py`, `editor_check.py`) |
| `addons/handwave_gd/mcp/server.py` | Stdio MCP server exposing the `.handwave/` folder as 18 tools |
| `addons/handwave_gd/schema/` | 13 JSON Schemas for all `.handwave/` files and `handwave.manifest.json` |
| `demo/` | Self-contained 4-bug demo room and reference adapter |
| `docs/` | [Quick start](docs/QUICKSTART_STE.md), [customize with AI](docs/CUSTOMIZE_WITH_AI.md), [mechanics](docs/MECHANICS.md), [schemas](docs/SCHEMAS.md), [vision](docs/VISION_AND_ARCHITECTURE.md), [roadmap](docs/ROADMAP.md) |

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

MIT — see [LICENSE](LICENSE) · [CHANGELOG](CHANGELOG.md) · [ROADMAP](docs/ROADMAP.md).

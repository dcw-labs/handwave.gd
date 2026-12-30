# File formats

Five JSON files carry everything between the running game and an agent, two more carry a promotion into the
open Godot editor, and one sends the running game to a pin. They live in the handwave folder
(`.handwave/` in the project by default; `handwave.py where` prints it).

| File | Written by | Schema |
|---|---|---|
| `annotations.json` | the game (the person's pins); an agent adds its own with `add-pin` (the CLI) or `handwave_add_pin` (the MCP server), and sets `status` and `reply` | `addons/handwave_gd/schema/annotations.schema.json` |
| `handwave_patch.json` | the CLI and the game | `addons/handwave_gd/schema/patch.schema.json` |
| `tickets/ticket-NNN/repro.json` | the game | `addons/handwave_gd/schema/ticket.schema.json` |
| `live_state.json` | the game, with the overlay open or Live Track enabled | `addons/handwave_gd/schema/live_state.schema.json` |
| `proposals.json` | an agent (the CLI, the MCP server); the game sets `status` | `addons/handwave_gd/schema/proposals.schema.json` |
| `editor_state.json` | the Godot editor (the plugin), while it is open | `addons/handwave_gd/schema/editor_state.schema.json` |
| `editor_queue.json` | `promote --apply` (the CLI, the MCP server) | `addons/handwave_gd/schema/editor_queue.schema.json` |
| `view_pin.json` | the editor's pins panel (`▶ In Game`), `view-pin` (the CLI), `handwave_view_pin` (the MCP server) | `addons/handwave_gd/schema/view_pin.schema.json` |
| `checklist.json` | an agent (`todo`, `handwave_set_checklist`); the game sets each step's `status`, `note`, `fail_pin` | `addons/handwave_gd/schema/checklist.schema.json` |
| `requests.json` | the game (`Ask`) and agents (`reply`, `handwave_reply`) | `addons/handwave_gd/schema/requests.schema.json` |
| `agent_state.json` | an agent (`listen`, `agent-status`, `handwave_set_agent_status`) | `addons/handwave_gd/schema/agent_state.schema.json` |
| `bookmarks.json` | the game (`Views`, `Alt+B`, `Auto-frame`, `Capture All`, a pin's star, the passive shots) and agents (`bookmarks`, `handwave_set_bookmark`, `handwave_view_bookmark`, `handwave_capture_bookmarks`, `handwave_set_auto_capture`) | `addons/handwave_gd/schema/bookmarks.schema.json` |

`python3 addons/handwave_gd/cli/handwave.py validate` checks the files in the folder against these schemas.

**The protocol, for all of them.** A write is the whole file to `<file>.tmp`, then a rename, under `<file>.lock`
(stale after 5 s). `rev` goes up by one with every write. Vectors are arrays of three numbers. Positions are in
world space, in metres; rotations are in degrees. Use the CLI's verbs to write; they follow the protocol.

**A file with more than one writer is merged, never put back.** `annotations.json` and `proposals.json` are
written by the game, by the editor and by any number of agents. Each of them takes `<file>.lock`, reads the file
again under it, changes its own part (one pin, one proposal) and writes what it just read. Nobody writes a list
it read earlier, so a pin or a proposal that another writer added a moment ago is in what is written. The lock is
one writer's alone: the CLI makes it as a file with `O_EXCL`; the game and the editor make it as an empty folder
of the same name, because making a folder is the one create-if-absent Godot has. Each fails over the other's.

## Keys

A **scene key** names what a pin or a patch section belongs to: the running scene's root name by default
(`Main`), or what the project's adapter returns (`Town/market`).

A **node key** names one thing in a scene: `<cat>:<id>@<x>,<y>,<z>`, the position to two decimals, as the builder
or the scene placed it.

| Form | Meaning |
|---|---|
| `light:BarLamp@-1.82,1.38,-2.35` | A node: category, id, original world position |
| `prop:crate@2.00,0.00,0.00~2` | The second node with that key on one spot |
| `batch:boxes@0.00,0.00,0.00#14` | Element 14 of a `MultiMesh` batch |
| `batch:boxes@0.00,0.00,0.00~35#0` | Element 0 of the 35th batch that stands on that spot. `~n` is tree order: it holds while the scene is built the same way |
| `s4411:prop:chest@3.00,0.00,1.00` | A key with an adapter's scope prefix (a generated level) |
| `add:a1` | A thing the patch added, by its add id |

## `annotations.json`

```json
{"version": 1, "rev": 12, "written": "2026-11-16T10:00:00", "pins": [ ... ]}
```

One pin:

| Field | Type | Meaning |
|---|---|---|
| `id` | integer | The pin's number, `#N` on screen. One past the highest in the file and in the archive: never given out twice |
| `status` | `"open"` \| `"done"` \| `"archived"` | An agent sets `done` with `handwave.py pins resolve`. A pin that is not `open` has no disc in the game |
| `note` | string | What the person typed, or what the agent found. `""` on a moment nobody wrote on yet |
| `kind` | `"moment"` | Only on a pin of `Mark moment` (`F4`): nothing was pointed at. Its `hit` has `class`, `path` and `src` null and no `position`; `camera` and `player` are the place to come back to; a scene with no camera has no `camera` |
| `tags` | string[] | `Light`, `Move`, `Scale`, `Swap`, `Bug`; `qa-agent` on a pin a QA agent made; an agent's own words |
| `time` | string | When it was pinned: local time on the person's pins, UTC with a `Z` on an agent's |
| `source` | `"overlay"` \| `"agent"` | Who made it: the person in the game, or an agent with `add-pin`. A pin with no `source` is the person's, unless it carries the tag `qa-agent` |
| `by`, `severity` | string | On an agent's pin: who pinned it (a free string), and `info`, `warn` or `blocker` |
| `diagnostics` | object | On an agent's pin: what it measured, as its own fields (`{"fps": 41}`) |
| `reply` | string | The agent's answer, shown under the pin |
| `resolved`, `resolved_by` | string | Set by `resolve` |
| `archived` | string | When `pins clear-done` or the drawer's Archive Done moved it into `annotations_archive.json` |
| `scene.key` | string | The scene key. The `<scene>` of every CLI verb |
| `scene.file` | string | `res://` path of the running scene |
| `scene.host`, `scene.place` | string | The world's root node; where the target is, in the game's words |
| `scene.district`, `scene.room`, `scene.seed`, `scene.depth` | any \| null | Filled by the project's adapter |
| `scene.git` | string | The branch at the time |
| `camera.position`, `camera.basis` | vec3, vec3[3] | The camera's place and its three axes |
| `camera.fov`, `camera.projection` | number, string | `perspective` or `orthogonal` |
| `camera.viewport`, `camera.screen` | number[2] | The viewport's size; the click, in pixels |
| `hit.class`, `hit.path` | string \| null | The hit node's class and its path in the running tree |
| `hit.src` | object \| null | Provenance, below. null for a pin on bare floor |
| `hit.instance` | `{index, of}` \| null | For an element of a batch |
| `hit.position`, `hit.normal` | vec3 | Where the ray hit, and the surface normal there |
| `hit.position2d` | number[2] | An agent's pin on the screen (`add-pin --pos2d`): viewport pixels. Such a pin has no `hit.position` |
| `hit.node_transform` | `{origin, rotation_deg, scale}` \| null | The subject's transform when pinned |
| `hit.patched` | boolean | The patch had an entry for it |
| `light` | object | The light meter's reading, below |
| `spatial` | object | Layer V, when `O` was on: `layer`, `overlaps[]` |
| `alpha` | object | The matte loupe's reading, on pins made with `P` |
| `frame` | object | The replay frame, on pins made with `P` (includes optional `perf` for that frame) |
| `perf` | object | Rolling 2-second perf summary (`samples`, `avg_ms`, `p95_ms`, `max_ms`, `spikes`, `warns`, `max_draws`, `max_added`, `worst`), attached to `F4` moments and `P` frame pins when sampled |
| `measure` | object | The Tape Measure's span kept on screen when the pin or the moment was made: `from`, `to` (world points), `distance`, `horiz` (the XZ part), `vert` (signed, B over A), `player_width`, `player_height` (the scene's player collider, its bounds, or 0.8 by 1.8 m), `axis` (`width`: mostly level; `height`: mostly upright; `point`: under 0.05 m both ways) and `grade` (`PASS` at the width + 0.15 m or more, `TIGHT` down to the width, `BLOCKED` under it; `CLEAR` at the height or more, `LOW` under it; `""` for a point) |
| `player.position` | vec3 | Where the player stood; `player` is null without an adapter |
| `image` | string | `pins/pin-NNN.png`: a 384 px crop round the click; on a moment, the whole frame as it was at the press; on an agent's pin, the copy of its `--screenshot` |

`hit.src`:

| Field | Meaning |
|---|---|
| `key` | The node key |
| `at` | The builder's call site, outermost first: `file.gd:line<line<other.gd:line`. `untagged` when none was captured |
| `fn` | The builder function |
| `cat`, `id` | Category (`light`, `prop`, `sprite`, `card`, `mesh`, `box`, `batch`, `node`, or the adapter's) and id |
| `asset` | `res://` path, or `procedural` |
| `place` | Where it is, in the game's words |

`light`: `total` (energy units; under 0.15 is weak), `verdict` (`good` \| `weak` \| `dead`, then the cause),
`ambient`, `normal_used`, `model`, and `lights[]` (up to six: `name`, `key`, `type`, `distance`, `range`, `energy`,
`color`, `attenuation`, `ndl`, `shadowed`, `shadowed_by`, `state`, `contribution`).

`spatial.overlaps[]`: `with` (the other thing), `kind`, `depth` (metres), `mtv` (the least move that clears it),
`source`.

`alpha`: `texel`, `frame_rect`, `uv`, `rgba`, `rgba8`, `hex`, `fringe` and `leak` (counts), `sort` (`z_index`,
`sorting_offset`, `render_priority`, `rank`, `of`, `order`), `cut` (`mode`, `threshold`, `billboard`, `filter`,
`material`), `verdict`.

`frame`: `index` and `of` (place in the ring), `offset_s`, `phase`, `round`, `frozen`, `events[]` (`at`, `kind`,
`node`: what changed within ten frames), and `actor` (the pinned actor's recorded state).

### An agent's own pin

```sh
handwave.py --by qa-agent add-pin --scene Main --note "the lamp over the bar is dark" \
    --target "light:BarLamp@-1.82,1.38,-2.35" --severity warn --tags Bug,Light --diagnostics '{"fps": 41}'
```

```json
{"id": 13, "status": "open", "source": "agent", "by": "qa-agent", "severity": "warn",
 "note": "the lamp over the bar is dark", "tags": ["qa-agent", "Bug", "Light"], "time": "2026-11-21T22:41:47Z",
 "scene": {"key": "Main"},
 "hit": {"class": null, "path": null, "src": {"key": "light:BarLamp@-1.82,1.38,-2.35"}, "position": [-1.82, 1.38, -2.35]},
 "diagnostics": {"fps": 41}}
```

| Flag (the tool's field) | What it writes |
|---|---|
| `--scene` (`scene`), `--note` (`note`) | `scene.key`, `note`. Both are needed |
| `--target` (`target`) | A key (`<cat>:<id>@x,y,z`, `add:a1`) goes into `hit.src.key`, and its own place is the pin's `hit.position` when no `--pos` is given. Anything else is a node path, in `hit.path` |
| `--pos x,y,z` (`pos`) | `hit.position`, in world space |
| `--pos2d x,y` (`pos2d`) | `hit.position2d`, in viewport pixels: a pin on the screen. Not with `--pos` |
| `--tags a,b` (`tags`) | `tags`. `qa-agent` goes first when `--qa` is given or `--by` names an agent (it holds the word `agent`; the default `--by` is `agent`) |
| `--severity` (`severity`) | `info` (the default), `warn` or `blocker` |
| `--by` (`by`) | `by`. Before the verb or after it |
| `--screenshot <file>` (`screenshot`) | The picture is copied to `pins/pin-NNN.<ext>`; `image` names the copy |
| `--diagnostics '<json>'` or `@file` (`diagnostics`) | `diagnostics`, a JSON object |
| `--room` (`room`) | `scene.room`, in a game whose scenes have rooms: the game draws a pin where both the key and the room are the scene's |

The write is one step under the file's lock: the pins that were in the file are written back as they were read,
and the new one is appended with the next free number. A pin with neither a place nor a key that names one is
listed in the drawer and in the editor's panel and has no disc. `handwave.py pins --tag qa-agent`,
`pins --source agent|overlay|all` and the tool's `tag` and `source` narrow the list. `pins resolve <id>`
(`resolve`, `resolve-pin`) takes an agent's pin off the screen as it does any pin.

The game writes its own pins the same way. A new pin's number is taken when its note opens; when an agent's pin
got that number before `Enter`, the person's pin takes the next one. `Ctrl+Z` puts back only the pins its step
changed.

## `handwave_patch.json`

```json
{
  "version": 1, "rev": 31, "by": "agent",
  "scenes": {
    "Main": {
      "set":  {"light:BarLamp@-1.82,1.38,-2.35": {"energy": 3.1, "range": 6.0}},
      "add":  [{"id": "a1", "cat": "light", "type": "omni", "pos": [-0.8, 1.6, 0.8], "energy": 1.5, "range": 5.0,
                "attenuation": 1.48, "color": "#ffb85c", "shadow": false}],
      "swap": {"prop:crate@2.00,0.00,0.00": "res://props/chest.tscn"},
      "env":  {"ambient_energy": 0.3, "sun_energy": 0.7}
    }
  }
}
```

| Field | Meaning |
|---|---|
| `rev` | Up by one with every write |
| `by` | The last writer: `handwave-runtime` is the game, `agent` the CLI's default (`--by` or `$HANDWAVE_BY`), `promote.py` a clear, `editor` the editor's Scene Edits tab (an Apply, a Discard, an import) |
| `scenes.<scene key>` | One section for each scene |

`set`: node key to fields. Each is an absolute value; a field left out is not touched.

| Field | Type | Applies to | CLI |
|---|---|---|---|
| `pos` | vec3 | The node's world position | `pos=x,y,z` |
| `rot_deg` | vec3 | World rotation in degrees | `rot_deg=x,y,z`, or `rot=<yaw>` |
| `scale` | vec3 \| number | The node's own scale | `scale=<s>` or `scale=x,y,z` |
| `pos` | vec2 | A `Node2D`'s or a `Control`'s global position, canvas pixels | `pos=x,y` |
| `rot_deg` | number | Its rotation in degrees | `rot_deg=<deg>` |
| `scale` | vec2 | Its own scale | `scale=sx,sy` |
| `hidden` | boolean | `visible = not hidden` | `hidden=true`, or the `hide` verb |
| `delete` | boolean | `true`: the node is deleted (hidden, its process off, its collisions off, never picked). On a key with `#i`: that piece of the batch is folded away | the `delete` verb, or `delete=true` |
| `solid` | boolean | `true`: the player walks into the node; `false`: through it (`HandwaveAdapter.set_solid`) | `--solid`, `--no-solid`, or `solid=true` |
| `solid_box` | number[6] | The collider's box in the node's own space: its middle, then its size. The game measures it | `solid_box=cx,cy,cz,sx,sy,sz` |
| `src` | object | `{at, fn}`: the builder's call chain for the node, written by the game beside its own edits. It changes nothing | none |
| `energy` | number | A light's `light_energy` | `energy=3.1` |
| `range` | number | `omni_range` / `spot_range` | `range=6` |
| `attenuation` | number | `omni_attenuation` / `spot_attenuation` | `attenuation=1.4` |
| `color` | `#rrggbb` | `light_color` | `color=#ffb45a` |
| `shadow` | boolean | `shadow_enabled` | `shadow=true` |
| `flicker` | number, 0 to 1 | A light's flicker amount; 0 is steady. `energy` stays the base | `flicker=0.4` |
| `flicker_hz` | number, above 0 | The flicker's speed in Hz (the HUD's slider: 0.5 to 16) | `flicker_hz=8` |
| `flicker_style` | `candle` \| `torch` \| `lightning` | The flicker's curve | `flicker_style=torch` |
| `modulate` | `#rrggbbaa` | The `modulate` of a `SpriteBase3D`, a `Node2D` or a `Control` | `modulate=#ff8040ff` |
| `behaviors` | object | The node's gameplay metadata (below); kept on the node as meta `handwave_behavior` | the `wire` verb |
| `waypoints` | array of vec3 | The node's path, world points in order; meta `handwave_waypoints` | `wire ... waypoints="x,y,z;x,y,z"` |
| `note` | string | For whoever promotes it; the game ignores it | `note="..."` |

A `Node2D` or a `Control` is named by its canvas key, `<cat>:<id>@<x>,<y>,0` (`sprite2d:Coin@100.00,80.00,0.00`,
`ui:Badge@300.00,200.00,0.00`), and takes the 2D shapes of `pos`, `rot_deg` and `scale`, and `hidden`. In a
`.tscn`, `promote --apply` moves a `Node2D`'s `position` (or a `Control`'s four offsets) by what the patch moved
it, and writes `rotation`, `scale` and `modulate`; a parent's rotation or scale is not followed.

`behaviors` holds `role` (`none`, `trigger`, `interact`, `door`, `spawn`, `camera`, `patrol`, `loot`, `custom`),
`id`, `event` (the action: `turn_off`, `open`; the Behavior drawer and `handwave.py wire ... action=` call it Action), `target`, `once` (boolean), `note`, `params` (an object of free name to value pairs), and any field
a project declares (`HandwaveAdapter.behavior_schema()`, or `"behaviors"` in `handwave.manifest.json`). A field at
its default is left out. An `add` may hold `behaviors` and `waypoints` too. In a `.tscn`, `promote --apply` writes
`metadata/handwave_behavior = {...}` and `metadata/handwave_waypoints = [Vector3(...), ...]` on the node, and
writes a behaviour field as a property as well when the node's own script exports a variable of that name.

An `add` with `cat: "zone"` is a trigger volume or a point: `zone` is `box`, `sphere` or `point`; a box has
`zone_size` (`[x, y, z]`, metres) and stands on `pos`; a sphere has `radius` and `pos` is its middle. `promote
--apply` writes an `Area3D` with a `CollisionShape3D` child and a `BoxShape3D` or `SphereShape3D` sub-resource, or
a `Marker3D`.

A `set` with `delete: true` takes a built node out of the game without freeing it: the node is hidden, its
`process_mode` is `DISABLED`, and every `CollisionObject3D` and `CollisionObject2D` at or under it has
`collision_layer` and `collision_mask` 0. What it was is kept on the node (meta `handwave_deleted`), so taking
the field out, or the entry, or the whole patch, gives the node back as it was. In a `.tscn`, `promote --apply`
removes the node's `[node]` block, the blocks of the nodes under it and the `[connection]` lines that name them;
for a node a builder made, the plan prints `DELETE  <script>:<line>` with the call to remove. A thing the patch
added is deleted by taking it out of `add`.

A `set` on one piece of a batch (a key with `#i`, an instance of a `MultiMesh`) takes `pos`, `rot_deg` and `scale`
in the batch's own space, and `hidden` and `delete`. The game keeps the piece's transform as it was built and works
the piece out from that and the entry each time, so an entry that goes gives the built transform back exactly.
`hidden: true` or `delete: true` gives the piece a zero basis where it stood: it draws nothing, no ray meets it,
and the batch's box does not grow. `promote` never writes a piece into a `.tscn` (a piece is a row of the
`MultiMesh`'s buffer, not a line of text): the plan prints `DELETE BATCH INSTANCE #i` with the builder's call
chain. A batch that stands on the origin has the key of every other one there: its entry resolves through a pin
on the piece, or through the `src` the game writes.

`solid: true` on a `set` or on a prop's `add` gives the node a collider; `solid: false` takes it away. The game
asks `HandwaveAdapter.set_solid(node, solid)`. Its default: a node with physics shapes of its own has them
disabled, and given back as they were; a node with none gets a `StaticBody3D` named `_HandwaveSolid` with one
`BoxShape3D` round its meshes (in group `handwave`: never picked, and no footprint of its own). An entry that goes
gives the node back as it was built. `solid_box` is that box, `[cx, cy, cz, sx, sy, sz]` in the node's own space;
the game writes it when Solid is turned on in the HUD or a prop is stamped. In a `.tscn`, `promote --apply`
writes a `StaticBody3D` named `Collider` with a `CollisionShape3D` and a `BoxShape3D` sub-resource of that size
(with no `solid_box` it writes nothing and says how to get one); `solid: false` sets `disabled = true` on the
node's `CollisionShape3D` nodes in that file. For a node a builder made, the plan sets the helper's `blocks`
argument when the recipes name it (`"helpers": {"_put": {"blocks": 5}}`), else prints a NOTE with the box.

`src` on a `set` is `{"at": "town.gd:2797<1164<427", "fn": "_district"}`: the call chain of the builder that made
the node, outermost first. The game writes it beside every edit it makes to a node that has one. `promote` reads
it for a node that is in no baked `.tscn` and under no pin.

In a `.tscn`, `promote --apply` writes a light's flicker as `metadata/handwave_flicker`,
`metadata/handwave_flicker_hz` and `metadata/handwave_flicker_style` on the light's node. The overlay drives a
light that carries them; a game that ships the effect reads them in its own light script. A 3D sprite's `modulate`
is written on a `Sprite3D`, an `AnimatedSprite3D` or a `Label3D` node; on an instanced scene it is left, with a
`SKIP` line.

`add`: a list of new things.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | `a1`, `a2`, ...: unique in the scene |
| `cat` | `light` \| `prop` \| `actor` | What it is |
| `pos`, `rot_deg`, `scale` | vec3 | As in `set` |
| `name` | string | The node's name, in the running game and in the scene a promotion writes. `Place wired light` writes `WiredLight_<id>`, so the wire that names the light holds after a promotion. None: `Handwave_<id>` in the game |
| `type` | `omni` \| `spot` | A light's kind; with `energy`, `range`, `attenuation`, `color`, `shadow`, `flicker`, `flicker_hz`, `flicker_style` |
| `asset` | string | A prop's scene or model (`res://...tscn`, `.glb`, `.gltf`); an actor's art |
| `ground` | boolean | true: `pos.y` is the floor under the foot, and the game lifts the mesh onto it |
| `solid`, `solid_box` | boolean, number[6] | A prop's collider, as in `set`. `+ Prop` and `add-prop` write `solid: true` |
| `actor_id`, `facing` | string | An id of the adapter's `actor_catalog()`, and the way it faces |
| `sprite_scale` | number | A sprite figure's own size factor |

`swap`: node key to the `res://` asset shown in that prop's place.

`env`: `ambient_energy` (the `Environment`'s `ambient_light_energy`) and `sun_energy` (the first
`DirectionalLight3D`'s `light_energy`).

Removing an entry, a section or the whole file puts the nodes back as they were built, within one poll.
`history/handwave_patch_rev<REV>_<scene>.json` are the snapshots `clear` makes before it drops a scene. The
editor's Scene Edits tab makes one before each Apply, Discard and import (`..._import.json`), and its
`Import playtest…` reads one back.

`recent_assets.json` is the game's own: `{"version": 1, "recent": ["prop:res://props/crate.tscn", "actor:sentinel"]}`,
the last 6 picks of the asset shelf, the newest first. Nothing else reads it; deleting it empties the `Recent` strip.

`annotations_archive.json` has the shape of `annotations.json` (`version`, `rev`, `written`, `pins`) and the same
file protocol. It holds the resolved pins that Archive Done or `handwave.py pins clear-done` moved out, each with an
`archived` time. `handwave.py validate` checks it against the annotations schema.

`asset_tags.json` is a flat map of the person's own asset tags: `{"res://props/barrel.glb": ["tavern", "hero_prop"],
"actor:sentinel": ["boss"]}`. A key is a prop's `res://` path or `actor:<id>`. Tags are lower case, of letters,
digits, `_` and `-`. The shelf's rows and `handwave.py tags add | remove | list` write and read it, each write
whole and under `<file>.lock`.

`thumbs/<sha12>.png` are the shelf's rendered 64 x 64 prop previews; `<sha12>` is the first 12 hex digits of the
SHA-256 of the asset's `res://` path. It is a cache: deleting it makes the game render them again.

## `res://handwave.manifest.json` and `catalog_cache.json`

Two files of the zero-config catalog (`handwave_catalog.gd`). Neither is needed.

`res://handwave.manifest.json` is yours, in the project's root, and is read at the game's start. Its schema is
`addons/handwave_gd/schema/manifest.schema.json`.

| Field | Type | Meaning |
|---|---|---|
| `include` | array of `res://` paths | A file, or a folder: each scene or model there is on the `+ Prop` shelf, whatever the scan decided |
| `exclude` | array of `res://` paths | A file or a folder that is on no shelf |
| `actors` | array of `res://` paths | A file or a folder that goes to `+ Actor` |
| `scale` | object: `res://` path to number | The size a new copy of that asset starts at |
| `editor_scenes` | object: place to `res://` path of a `.tscn` | For places a script builds at run time: the scene the editor panel's `View 3D` opens for a pin. A key is `<scene key>#<room>`, `room:<room>`, a scene key or a host, tried in that order. The `Scene Edits` tab's `Focus` reads it by the patch's scene key, then by the key's first part. The same map can be `const EDITOR_SCENES` in the project's adapter; this one has the last word |
| `behaviors` | array of field definitions | Fields the Behavior drawer shows beside the defaults (or in place of one, by `key`): `{key, label, type ("enum", "string", "bool", "float", "target"), options, default, min, max, roles, suggestions, detail}`. `roles`: the roles the field shows for (none: all). `suggestions`: values offered as pills. `detail: true`: under the `Details` toggle. `target` is a string with the `Pick` pill |
| `wire_recipes` | array of recipes | One-click wires the Behavior drawer offers beside the built-in ones (or in place of one, by `id`): `{id, label, behaviors, pick, target_class, preview, refuse}`. `behaviors`: the fields a click writes (`role`, `event`). `pick`: what the person is asked to click (`a door`). `target_class`: an engine class the target must be. `preview` and `refuse`: the line over a node that can take the action and over one that cannot; `{target}` is its name. A recipe writes ordinary `behaviors` and a `target` into the patch, as one edit |

`exclude` wins over `actors`, and `actors` over `include`.

`<out>/catalog_cache.json` is the overlay's own: `{version, files: {path: {kind, nodes, tags, mtime}}}`. A file
whose modified time is the one in the cache is not read again. Delete it at any time.

## `tickets/ticket-NNN/repro.json`

Written when `B` is pressed. Beside it: `ticket.md` (the issue body), `crop.png` (384 px round the target) and
`full.png` (the whole frame, with the HUD hidden).

```json
{
  "version": 1,
  "id": "ticket-001",
  "created": "2026-11-16T10:05:00",
  "scene": {"key": "Main", "file": "res://levels/main.tscn", "host": "Main", "place": "props"},
  "camera": {"pos": [0.0, 4.0, 6.0], "rot_deg": [-35.0, 0.0, 0.0], "fov": 36.0},
  "player": {"pos": [0.0, 0.0, 1.8]},
  "target": {"key": "prop:crate@2.00,0.00,0.00", "path": "/root/Main/Props/Crate", "src": {"at": "main.gd:42<12"}, "pos": [2.0, 0.0, 0.0]},
  "frozen_delta": 0,
  "diagnostics": {"light": {}, "overlap": [], "matte": {}},
  "adapter_repro": {}
}
```

| Field | Type | Meaning |
|---|---|---|
| `version` | integer | 1 |
| `id` | string | `ticket-NNN`: the folder's name and the value of `--handwave-repro` |
| `created` | string | ISO time in UTC (it ends in `Z`). A pin's `time` is local time with no zone: the two differ by the machine's offset |
| `scene` | object | `key`, `file` (the scene to load), `host`, `place` |
| `camera` | object | `pos`, `rot_deg`, `fov`: restored on repro |
| `player` | object \| null | `pos`: where the player stood |
| `target` | object | What was locked or hovered: `key`, `path`, `src` (as a pin's `hit.src`), `pos`. Empty for a ticket on the whole view |
| `frozen_delta` | integer | 0 when live; `-N` when Replay was frozen N frames back |
| `diagnostics.light` | object | The light meter at the target: `total`, `verdict`, `summary`, `lights` |
| `diagnostics.overlap` | object[] | Layer V: `with`, `kind`, `depth` (m), `mtv` |
| `diagnostics.matte` | object | The loupe, when it was open: `hex`, `rgba8`, `fringe`, `sort`, `cut`, `verdict` |
| `adapter_repro` | object | What the project's adapter needs to get back here (a room, a seed, a save slot). `{}` without one |

Reproduce:

```sh
python3 addons/handwave_gd/cli/handwave.py repro ticket-001
# godot --path . res://levels/main.tscn -- --handwave-repro=ticket-001
```

`handwave.py issue ticket-001` prints a Markdown issue body from this file; `handwave.py tickets` lists the
bundles.

## `live_state.json` (v1)

The game writes a changed snapshot under the file lock, `.tmp` then rename. With F2 open the limit is 2 Hz.
With F2 closed only Live Track updates the file, at most once per second. Mode changes and exit write immediately.
An agent reads it (`handwave.py state`, `handwave_scene_snapshot`) and never writes it.

```json
{
  "version": 1, "rev": 41, "written": "2026-11-18T10:00:00", "pid": 31337, "running": true,
  "scene": {"key": "Main", "place": "inn", "file": "res://levels/inn.tscn", "host": "Main"},
  "camera": {"pos": [0.0, 7.2, 8.6], "rot_deg": [-34.1, 0.0, 0.0], "projection": "perspective", "fov": 45.0, "size": 1.0, "stage": false},
  "mode": {"open": true, "stage": false, "tool": "wire", "placing_waypoints": false, "picking_target": false, "view": "3d"},
  "locked": {"key": "add:a1", "class": "Area3D", "name": "Handwave_a1_box", "asset": "patch", "src": {"at": "handwave_patch.json", "fn": "add"},
             "pos": [-2.3, 0.0, -1.0], "rot_deg": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0],
             "light": {"total": 0.27, "verdict": "GOOD", "summary": "1 lights reach it, 0 behind, 1 shadowed."},
             "behaviors": {"role": "door", "event": "open", "target": "Table"}, "waypoints": [], "patched": true,
             "scope": "a new node in res://levels/inn.tscn, wherever it is loaded"},
  "hover": null,
  "patch": {"rev": 12, "entries": 4, "orphans": 0, "set": 1, "add": 3, "swap": 0, "env": 0},
  "pins": [3, 5],
  "zones": [{"key": "add:a1", "name": "Handwave_a1_box", "kind": "box", "pos": [-2.3, 1.0, -1.0], "size": [2.0, 2.0, 1.5],
             "behaviors": {"role": "door", "event": "open", "target": "Table"}, "waypoints": [], "target_ok": true,
             "target_status": "metadata_only", "target_reason": "Table has no 'open' action"}],
  "proposals": [{"id": "p1", "state": "shown"}]
}
```

| Field | Type | Meaning |
|---|---|---|
| `version`, `rev`, `written` | integer, integer, string | The format's version (1), the write counter (never down, across runs too), the time |
| `pid`, `running` | integer, boolean | The game's process id; `running` is false in the last state a game writes as it leaves |
| `scene` | object | `key`, `place`, `file`, `host`: as a pin's `scene`. `key` is the `<scene>` of every verb |
| `camera` | object \| null | `pos`, `rot_deg`, `projection` (`perspective`, `orthogonal`), `fov`, `size`, and `stage` (it is the StageCam). null in a 2D or UI view |
| `tracking` | object | Only while Live Track is enabled. `pos`, `facing` and `velocity` are world-space triples. A 2D player uses zero for z. Unavailable vectors are omitted. An empty object means no player was found. The adapter’s room, if known, appears in `scene.room` as a string |
| `beacon` | object | The chosen 3D destination has `label`, `pos` and `distance_m`, plus `pin`, `checklist` or `target` when applicable. Distance is from the player or, if unavailable, the camera |
| `mode.open`, `mode.stage` | boolean | The overlay is open; the StageCam holds the game |
| `mode.tool` | `"select"` \| `"pin"` \| `"wire"` | The strip's mode |
| `mode.placing_waypoints`, `mode.picking_target` | boolean | The next click lays a waypoint; the next click names a target |
| `mode.view` | `"3d"` \| `"2d"` \| `"ui"` | What the view is |
| `locked`, `hover` | object \| null | The target: `key`, `class`, `name`, `asset`, `src` ({`at`, `fn`}, the builder line), `pos`, `rot_deg`, `scale` (two numbers and one angle for a 2D or UI node), `light` ({`total`, `verdict`, `summary`}), `behaviors`, `waypoints`, `patched`. `locked.scope` (when patched): what a promotion changes for good. The bare floor is `{key: "", name: "floor", pos}` |
| `patch` | object | The live patch's `rev`; `entries`, `set`, `add`, `swap`, `env` for this scene; `orphans` |
| `pins` | integer[] | The ids of the open pins |
| `zones` | object[] | Every trigger volume, point and node that carries behaviour or a path: `key`, `name`, `kind` (`box`, `sphere`, `point`, `area`, `carrier`, and `rect2d`, `circle2d`, `point2d` on a canvas), `pos` (where it stood at the last walk of the world), `size` or `radius`, `behaviors`, `waypoints`, and, when it has a target, `target_ok` (the scene has a node with that id, name or key), `target_status` (`compatible`, `metadata_only`: the node is there and the game runs no such action on it, `missing`) and `target_reason` (why it is not compatible) |
| `proposals` | object[] | Each proposal's `id` and its `state` in the game: `shown` (its ghosts are on screen), `waiting` (pending: another scene's, or behind the one shown), `accepted`, `tweaked`, `dismissed`, `withdrawn` |
| `bookmarks` | object | While views exist or a passive criterion is on: `scene` (views here), `total`, `active` (the view StageCam rests on), `last_capture_rev`, `stale` (views here not captured since the patch changed), `auto` (the criteria that are on), `pending_capture` (the rev of a capture held for the person; 0 for none) |
| `perf` | object | Once 5 live frames are sampled: `samples`, `p95_ms`, `max_ms`, `spikes`, `warns`, `max_draws`, `worst` ({`frame_ms`, `draws`, `nodes_added`, `site`}). `handwave.py state` prints it as `PERF` |
| `measure` | object | Only while Measure is on and a span is kept: the span as a pin's `measure` holds it. `handwave.py state` prints it as `MEASURE` |

With `mode.open` false and `tracking` present, `camera`, `locked` and `hover` are null. The empty `zones` and
`proposals` arrays mean those lists were not sampled. Open F2 for live wires. Stopping tracking removes
`tracking` and, while closed, `beacon`. The HUD can keep guiding the player locally.

**Stale.** A reader treats the state as stale when the file is missing, `running` is false, the process `pid` is
gone, or `mode.open` is false and `tracking` is absent. `handwave.py state` prints the reason.
The MCP tool returns `stale: true` and `why`.

## `proposals.json` (v1)

Patches that are not applied yet. An agent adds one; the game draws a pending one as ghosts and writes the
person's choice back.

```json
{
  "version": 1, "rev": 7, "written": "2026-11-18T10:05:00",
  "proposals": [
    {"id": "p3", "by": "agent", "note": "A warm light over the hearth, and the bench out of the doorway",
     "scene": "Main", "pin": 12, "status": "pending", "time": "2026-11-18T10:04:10",
     "patch": {
       "set": {"prop:Bench@1.20,0.00,-3.40": {"pos": [2.1, 0.0, -3.4]}},
       "add": [{"cat": "light", "pos": [4.2, 1.9, -2.7], "energy": 2.2, "range": 5.0, "color": "#ff9a3c"}]
     }}
  ]
}
```

| Field | Type | Meaning |
|---|---|---|
| `id` | string | `p1`, `p2`, ...: never given out twice. Or the agent's own, with `propose --id lamp-fix` (the tool's `id`): letters, digits, `_`, `.`, `-` |
| `by` | string | Who proposed it: a free string (`--by`, `$HANDWAVE_BY`, the tool's `by`) |
| `note` | string | What it is for. The card in the game shows it |
| `scene` | string | The scene key it is for. It shows only while that scene is on screen |
| `pin` | integer | The pin it answers (optional) |
| `status` | `"pending"` \| `"accepted"` \| `"tweaked"` \| `"dismissed"` \| `"withdrawn"` | An agent writes `pending` (and `withdrawn`, with `proposals withdraw`). The game writes the other three when the person chooses |
| `time`, `decided` | string | When it was proposed; when it was decided or withdrawn |
| `updated` | string | When `propose --id` last changed it in place |
| `revived`, `was` | string | When `propose --id --force` made it pending again, and the status it had before |
| `reason` | string | Optional feedback from the person on why a proposal was `dismissed` or `tweaked` |
| `tweaked_patch`, `tweaked_at` | object, string | After `Tweak`, the final patch entries for the proposal's touched keys and when they were recorded |
| `variants` | array of `{label?, note?, patch}` | Optional alternatives the person can cycle in place (`A \| B \| C` pills, or `[` / `]` in Tools) before accepting or tweaking |
| `chosen_variant` | `{index, label}` | Which variant the person chose when accepting or tweaking a multi-variant proposal |
| `patch` | object | One scene's section, in the shape of `handwave_patch.json`'s: `set`, `add`, `swap`, `env`. An add needs no `id`: it gets the next free one when the proposal is accepted |

What the game does with each part of `patch` while it is pending: a `set` with `pos`, `rot_deg` or `scale` is a
ghost at that transform; `delete` is a red box, `hidden` an amber one; a light's `range`, `energy` or `color` is
its range now and as proposed; `behaviors` with a `target` is a dashed wire; an `add` is a ghost (a light: a bulb
and a ring); a `swap` is a label; `env` is counted on the card.

`Accept` and `Tweak` merge `patch` into the scene's section of `handwave_patch.json`: a `set` joins its key's
fields, an `add` gets an id, `swap` and `env` join theirs. The patch then holds it like any other edit.

**Who writes what.** `propose` reads the file under its lock and adds one proposal; every other proposal goes
back as the file holds it, with the status, `decided` and `by` it has. The game's `Accept`, `Tweak` and `Dismiss`
read the file again under the lock and set one proposal's `status` and `decided`; a proposal an agent added since
the game's last poll is kept. `rev` goes on from the file's own.

**`propose --id <id>`** makes the call safe to repeat. An id the file has not: a new proposal under it. A pending
proposal with that id: it is brought up to date in place (`note`, `scene`, `patch`, `pin`, `by`; `time` stays,
`updated` is set), and when it already says the same, nothing is written. One that is `accepted`, `tweaked`,
`dismissed` or `withdrawn`: the call is refused with its status, and the file is as it was. `--force` (the
tool's `force`) makes it `pending` again, with `revived` and `was`; use it only when the person asked to see it
again. The game accepts only what it drew: an `Accept` on a proposal whose patch changed after its ghosts were
built applies nothing and leaves it `pending`.

## `editor_state.json` (v1)

Written by the editor plugin (`editor/bridge.gd`) while the editor is open: whole, at most twice a second, only
when it changed. Not written by a headless run or an export. An agent reads it through `state` and
`handwave_scene_snapshot` (`editor`), and never writes it.

One key is the running game's: `hud`, `"playtest"` or `"tools"`, the HUD that `F2` opens (absent: `playtest`).
The game sets it when the person presses `Tools` or `Playtest`: under the file's lock it reads the file, sets
the key, adds one to `rev` and writes the file. The editor reads the key back under the same lock at each of its
writes. With no editor's state there, the game writes `pid` 0, `running` false and empty `scenes` and `acks`;
`state` reads such a file as no editor.

```json
{
  "version": 1, "rev": 12, "written": "2026-11-18T12:09:50", "pid": 4711, "running": true,
  "godot": "4.7.2-stable (official)", "project": "/home/me/game",
  "active": "res://levels/inn.tscn",
  "scenes": [{"path": "res://levels/inn.tscn", "unsaved": false}, {"path": "res://levels/cellar.tscn", "unsaved": true}],
  "selection": [{"path": "Lights/BarLamp", "class": "OmniLight3D"}],
  "playing": false,
  "acks": [{"id": "e1795021778718_4802", "status": "applied", "scene": "res://levels/inn.tscn", "ops": 6, "saved": true,
            "unsaved_before": false, "message": "", "time": "2026-11-18T12:09:39"}]
}
```

| Field | Meaning |
|---|---|
| `pid`, `running` | The state is live while `running` is true and that process runs on this machine. The state the editor writes as it closes has `running` false |
| `active` | The scene in the active tab, or `""` |
| `scenes` | The open scenes that have a file. `unsaved`: it has edits that are not saved; `null` on an engine that has no `get_unsaved_scenes()` |
| `selection` | The selected nodes of the active scene, 16 at most, as paths below its root (`.` is the root) |
| `playing` | A game started from this editor is running |
| `acks` | The answer to each request served, the last 20. `status` is `applied` (every operation, as one undo action) or `refused` (none of them; `message` names the operation and says why). `saved`: the editor saved the scene after it, which it does only when `unsaved_before` is false |

In `state --json` and the snapshot, `editor` is `{live, why, pid, project, active, scenes, selection, playing,
written}`, or `null` when no editor wrote a state in the folder.

## `editor_queue.json` (v1)

Written by `promote --apply` when the open editor holds the scene (`cli/editor.py`); read by the editor. Do not
write it by hand: the operations are made from the edit `tscn.py` would write into the file.

```json
{
  "version": 1, "rev": 3, "written": "2026-11-18T12:09:38",
  "requests": [{
    "id": "e1795021778718_4802", "by": "agent", "note": "promote Main", "time": "2026-11-18T12:09:38",
    "expires": 1795021793.718, "scene": "res://levels/inn.tscn",
    "ops": [
      {"op": "set", "node": "Props/Crate", "prop": "transform", "value": "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.5, 0, 1)",
       "world": "Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 3, 0, 0.5)"},
      {"op": "set", "node": "Lights/BarLamp", "prop": "metadata/handwave_behavior", "value": "{\"role\": \"door\"}"},
      {"op": "unset", "node": "Sun", "prop": "visible"},
      {"op": "add", "parent": "Lights", "name": "Light_a1", "type": "OmniLight3D",
       "props": [{"prop": "light_energy", "value": "1.5"}]},
      {"op": "add", "parent": "Zone_a2", "name": "Shape", "type": "CollisionShape3D",
       "props": [{"prop": "shape", "new": {"type": "BoxShape3D", "props": {"size": "Vector3(2, 3, 4)"}}}]},
      {"op": "add", "parent": "Props", "name": "chest", "instance": "res://props/chest.tscn", "props": []},
      {"op": "swap", "node": "Props/Crate", "instance": "res://props/chest.tscn"},
      {"op": "remove", "node": "Props/Barrel"},
      {"op": "env", "prop": "ambient_light_energy", "value": "0.3"}
    ]
  }]
}
```

| Field | Meaning |
|---|---|
| `id` | Never given out twice. The ack with this id in `editor_state.json` is the answer |
| `expires` | Unix seconds. The editor does not apply the request at or after this time: its sender has stopped waiting. The next write of the queue drops it |
| `scene` | The `res://` path of the `.tscn`, which the editor has open |
| `ops` | Operations on node paths below the scene's root. A `value` is the `.tscn`'s own text. `load` is a `res://` resource. `new` is a built-in resource to make (a shape). `world`, on a `transform` or a `position`, is the node's world transform: the editor works the local one out through the parents it has now |

The editor checks every operation against the open scene before it applies any. One that fails (a node that is
not there, a property the node has not, a value that does not read) refuses the whole request.

## `view_pin.json` (v1)

"Go to this pin": one request, the newest. Written by the editor's pins panel (`▶ In Game`), by
`handwave.py view-pin <id> [--ttl 30]` and by the MCP tool `handwave_view_pin`; read by the running game, which
never writes it.

```json
{
  "version": 1, "rev": 4, "id": 36, "written": "2026-11-18T14:21:07", "expires": 1795029697.412,
  "pin": {
    "id": 36, "status": "open", "note": "the bed floats", "tags": ["Move"],
    "scene": {"key": "Town/harbour", "host": "Town", "file": "res://main.tscn", "place": "harbour/inn", "district": "harbour", "room": "inn", "seed": null, "depth": null},
    "camera": {"position": [1.5, 3.2, 6.4], "basis": [[1, 0, 0], [0, 0.94, 0.342], [0, -0.342, 0.94]], "fov": 38.0, "projection": "perspective"},
    "hit": {"path": "/root/Main/Town/Inn/Bed", "position": [0.4, 0.0, -0.8], "src": {"key": "prop:Bed@0.40,0.00,-0.80"}}
  }
}
```

| Field | Meaning |
|---|---|
| `rev` | One up with every write. The game goes to a `rev` once |
| `id` | The pin's id |
| `expires` | Unix seconds: 30 s after the write, or the writer's own (`--ttl`, `ttl`). No game goes to the pin after it. A game that starts before it does |
| `pin` | The pin, whole, as `annotations.json` holds it. The game reads `scene` (the place: its file, and what the adapter's `restore_repro` needs), `camera` (`position`, `basis` as the camera's x, y and z axes, `fov`) and `hit` (`src.key`, else `path`: the target to lock; `position`: where the pulse rises) |

The game looks at the file twice a second, with its overlay collapsed too. Going to a pin opens the overlay, loads
the pin's scene file when another scene is up, awaits `HandwaveAdapter.restore_repro(view, {}, document)` when the
project's adapter has it (the document is `{id: "pin-36", scene, camera, target: {key, path}}`, a ticket's shape),
holds the StageCam on the pin's camera (the game is paused there), and locks the target. It prints
`HANDWAVE_VIEW_PIN id=pin-36 ok=true key=... locked=... camera=... scene_changed=...`. The arrival shows in
`live_state.json`: `mode.stage` is true and `camera` is the pin's.

`live_state.json` may also carry an optional `checklist` summary (`{title, total, pending, passed, failed, skipped}`) while `checklist.json` has items.

## `checklist.json` (v1)

An ordered playtest todo list for the current run. An agent writes it (`handwave.py todo set` / `add` / `clear`, or `handwave_set_checklist`); the running game polls it every 0.5 s, shows a `Todo (done/total)` drawer in both Compact Playtest and Tools (plus an optional click-through `Pin HUD` corner card while collapsed), and writes each step's status back under `<file>.lock`.

```json
{
  "version": 1, "rev": 2, "written": "2026-11-29T08:40:00Z",
  "title": "Walk speed & lantern trigger tweaks", "by": "agent",
  "items": [
    {"id": "t1", "text": "Walk into LanternZone and confirm Lantern toggles off", "status": "passed",
     "scene": "demo_room", "target": "LanternZone", "checked": "2026-11-29T08:42:10"},
    {"id": "t2", "text": "Confirm FloatingCrate sits on the floor", "status": "failed",
     "note": "still floating 1m up", "fail_pin": 14, "checked": "2026-11-29T08:43:05"}
  ]
}
```

| Field | Type | Meaning |
|---|---|---|
| `version`, `rev`, `written` | integer, integer, string | Format version (1), monotonic write counter, timestamp |
| `title`, `by` | string | Optional run heading and writer name |
| `items[].id` | string | `t1`, `t2`, ... or a caller-chosen slug (`[\w.-]+`) |
| `items[].text` | string | What the playtester should test or verify |
| `items[].status` | `"pending"` \| `"passed"` \| `"failed"` \| `"skipped"` | Current state; updated under `<file>.lock` by the game or `todo check` |
| `items[].scene`, `target`, `pin` | string, string, integer | Optional scene key, node key/name, or existing pin id for `⌖` jump |
| `items[].note`, `fail_pin` | string, integer | Optional context/feedback note, and the pin id created when a tester failed the step |

## `requests.json` (v1)

Freeform human/agent chat log for the current playtest run. Both the game (`from: "player"`) and agents (`from: "agent"`, via `reply` / `handwave_reply`) append under `<file>.lock`, re-reading the file first so concurrent writes are never lost. Spatial capture stays in `annotations.json`; messages link to a pin, proposal, checklist item, scene or target key when relevant.

```json
{
  "version": 1, "rev": 2, "written": "2026-12-18T14:30:05Z",
  "messages": [
    {"id": "m1", "from": "player", "by": "overlay", "text": "Make this nook warmer", "time": "2026-12-18T14:30:00Z",
     "scene": "DemoMain", "target": "light:Nook@1.00,1.60,-2.00"},
    {"id": "m2", "from": "agent", "by": "agent", "text": "Proposed p3 with a warmer fill light", "time": "2026-12-18T14:30:05Z",
     "reply_to": "m1", "proposal": "p3"}
  ]
}
```

| Field | Type | Meaning |
|---|---|---|
| `version`, `rev`, `written` | integer, integer, string | Format version (1), monotonic write counter, UTC ISO timestamp |
| `messages[].id` | string | `m1`, `m2`, ... or a caller-chosen slug (`[\w.-]+`) |
| `messages[].from`, `by` | `"player"` \| `"agent"`, string | Sender side and free writer name |
| `messages[].text`, `time` | string, string | Message text and UTC ISO timestamp |
| `messages[].scene`, `target`, `pos`, `camera` | string, string, vec3, object | Optional scene/aim context |
| `messages[].pin`, `proposal`, `checklist`, `reply_to` | integer, string, string, string | Optional links to existing pins, proposals, checklist steps, or parent message |
| `messages[].views` | array | Optional, from Ask's `+ Views` chip: `[{id, name, image, light}]`, each saved view of the scene, captured just before the send (`image` is relative to the folder, null in a headless run) |

`events` and `listen` (`handwave_get_events`) read this file with `annotations.json`, `proposals.json`,
`checklist.json` and `bookmarks.json`'s `auto_shots`. Their cursor is `m=<n>,pin=<id>,prop=<rev>,todo=<rev>,shot=<seq>`;
a cursor without `shot=` (written before it existed) still parses, as `shot=0`.

## `agent_state.json` (v1)

Single-writer presence file written by `handwave.py listen`, `handwave.py agent-status`, or `handwave_set_agent_status`. The game reads it without locking or writing, checking both `expires` and `pid` liveness so a stopped listener immediately shows as offline.

```json
{
  "version": 1, "rev": 3, "pid": 48120, "by": "agent",
  "status": "listening", "summary": "Waiting for playtest input",
  "ttl": 20.0, "expires": 1797604225.0, "written": "2026-12-18T14:30:05Z"
}
```

| Field | Type | Meaning |
|---|---|---|
| `version`, `rev`, `written` | integer, integer, string | Format version (1), monotonic write counter, UTC ISO timestamp |
| `pid`, `by` | integer, string | Listener/agent process id and free writer name |
| `status` | `"listening"` \| `"working"` \| `"idle"` \| `"offline"` | Current presence state |
| `summary` | string | Optional short status text for the game HUD |
| `ttl`, `expires` | number, number | Heartbeat window in seconds and Unix epoch expiry timestamp |

## `bookmarks.json` (v1)

Saved hero camera views per scene, their latest HUD-less PNG captures (`captures/bm-<scene>-<id>.png`) and center-ray light readings, optional `view` / `capture` requests from the CLI or MCP server, the passive auto-capture policy (`auto_capture`) and its ring of shots (`auto_shots`). Shared under `<file>.lock` with atomic `.tmp` + rename writes and monotonic `rev`. Every writer, the game's and the CLI's, carries the top-level keys it does not change.

```json
{
  "version": 1, "rev": 4, "written": "2026-12-18T18:05:10Z",
  "bookmarks": [
    {
      "id": "entry-wide", "name": "Entry Wide",
      "scene": {"key": "DemoMain", "file": "res://demo_main.tscn", "place": "Demo Room"},
      "camera": {"position": [0.0, 2.2, 6.0], "rot_deg": [-12.0, 0.0, 0.0], "fov": 75.0, "projection": "perspective"},
      "note": "Room entry composition", "by": "overlay", "time": "2026-12-18T18:05:00Z",
      "capture": {
        "image": "captures/bm-demomain-entry-wide.png", "captured_at": "2026-12-18T18:05:10Z", "patch_rev": 2,
        "light": {"total": 0.82, "verdict": "ok", "summary": "lit by WarmLamp", "at": [0.0, 1.0, 0.0]}
      }
    }
  ],
  "request": {"rev": 2, "kind": "capture", "id": null, "scene": "DemoMain", "written": "2026-12-18T18:05:08Z", "expires": 1797617138.0},
  "last_capture": {"req_rev": 2, "scene": "DemoMain", "count": 1, "headless": false, "written": "2026-12-18T18:05:10Z", "status": "done", "items": []},
  "auto_capture": {"on_enter": false, "on_hitch": true, "on_dark": true, "hitch_ms": 33.0, "max_shots": 20},
  "shot_seq": 7,
  "auto_shots": [
    {"seq": 7, "trigger": "hitch", "scene": "DemoMain", "image": "captures/auto-007.png", "time": "2026-12-18T18:09:02Z",
     "frame_ms": 48.2, "perf": {"draw_calls": 210, "primitives": 90412, "objects": 140, "nodes_added": 12},
     "camera": {"position": [0.0, 7.2, 8.6], "rot_deg": [-34.1, 0.0, 0.0], "fov": 45.0}, "player": [-0.8, 0.35, 2.4]}
  ]
}
```

| Field | Type | Meaning |
|---|---|---|
| `version`, `rev`, `written` | integer, integer, string | Format version (1), monotonic write counter, UTC ISO timestamp |
| `bookmarks[].id`, `name` | string, string | Unique slug id and human-readable label |
| `bookmarks[].scene` | object | `{key, file?, place?, room?}` |
| `bookmarks[].camera` | object | `{position/pos, rot_deg?, basis?, fov?, projection?, size?}` |
| `bookmarks[].note`, `by`, `time` | string, string, string | Optional inspection note, writer name, UTC ISO timestamp |
| `bookmarks[].capture` | object \| null | Latest HUD-less screenshot relative path (`captures/bm-*.png`), timestamp, `patch_rev`, and center `light` reading. A view is stale when it has none or its `patch_rev` is under the patch's `rev`; a new pose drops it |
| `bookmarks[].auto` | `"entry"` \| `"wide"` \| `"light"` \| `"dark"` | Set on a starter view Auto-frame made (ids `auto-entry`, `auto-wide`, `auto-light`, `auto-dark`); an ordinary view otherwise |
| `bookmarks[].from_pin` | integer | The pin whose camera the view was saved from (a pin row's star, Save as View) |
| `request` | object \| null | `{rev, kind: "view"\|"capture", id?, scene?, auto_frame?, written, expires}` consumed once per `rev` while unexpired. A capture of a scene with no views frames the starter views first. The game adds `status: "deferred"` and `why` when it holds a capture for a person at play |
| `last_capture` | object \| null | `{req_rev, scene, count, headless, written, status, why?, auto_framed?, items[]}` written by the running game: `status` `done` when the capture ran, `expired` when a held request ran out |
| `auto_capture` | object | The passive policy: `on_enter`, `on_hitch`, `on_dark` (all false by default), `hitch_ms` (33), `hitch_cooldown_s` (5), `dark_s` (1.5), `dark_cooldown_s` (10), `dark_move_m` (3), `max_shots` (20), and `unattended`, which the game alone writes |
| `shot_seq` | integer | The last passive shot's number; never down, though the ring drops old shots |
| `auto_shots` | array | The ring, oldest first: `{seq, trigger: "enter"\|"hitch"\|"dark", scene, image, time, camera?, player?, frame_ms?, perf?, light?}`; the oldest shot and its picture go past `max_shots` |

## Versioning

`version` is 1 in all twelve files. A field may be added without a version change; readers ignore fields they do
not know. Removing a field, or changing what one means, raises `version` and the schema together.

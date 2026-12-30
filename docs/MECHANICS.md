# Mechanics: how each part decides

The README says what handwave.gd does. This page says how each part reaches its answer, what it leaves out, and
what the marks and colours mean. Read it when a reading surprises you.

## The inspector card

- **Identity.** Class, name or id, category and place, the asset file.
- **Provenance (`src`).** `at` is the builder's call site, outermost first (`world.gd:2772<2691<922`); `fn` is the
  builder function; `key` is the stable handle (`<cat>:<id>@<x>,<y>,<z>`, `#i` for an element of a batch). The key
  is the place the builder chose, so it is the same in the running game and in a baked `.tscn`. `untagged` means no
  call site was captured: the node was there before the overlay armed.
- **Subject.** A click on a mesh inside a prop selects the prop: the outermost scene instance the node is in, else
  the nearest parent a build step tagged, else the node itself.

## The light meter

For the hit point and the normal the surface is really shaded with, each light in range gets a row: distance,
falloff, N·L, and a state.

| State | Meaning |
|---|---|
| `GOOD` | It lights the spot |
| `BACK` | Only a sprite shader's backlight term reaches the spot |
| `BEHIND` | The surface faces away from it |
| `SHADOW` | Something is between them; the card names what |
| `RANGE` | The spot is past the light's range |

The verdict is `DEAD` (no direct light), `WEAK` (a total under 0.15) or `GOOD`, with one line that names the cause.
A mesh is metered with its surface normal, a billboard sprite with its billboard normal (or what the adapter's
`sprite_shaders()` says the shader does). `Shift` + hover meters a floor spot as if a sprite stood there. The
numbers are energy units for comparing spots and lights; glow, fog and tonemap are not in them.

**In the world.** A cyan box on what you hover, an amber one on what is locked. A line to each light in range:
amber when it lights the spot, grey dashes when the spot faces away, red with a cross when shadowed (the cross is
on what blocks it). With the Light sensor on (`L`), every light shows its bulb, a solid amber ring where it still
gives 0.15 and a dashed ring where its range ends. With it off, only the locked light, the hovered light and a
light on the ghost show, so a room of lights stays quiet while you look at something else.

**The heat-map (`H`)** samples the walkable floor every 0.5 m, as a sprite standing there.

- Its window is where the view looks: the ground under the middle of the view (a little below it), not the
  player. So a StageCam flown across a town takes the map with it. The window is as wide as the ground the view
  shows, from 14 x 12 m to 20 x 20 m.
- With an adapter's `walk_cells`, the game says which points are floor. Without one, a ray goes down each column
  from 12 m over the window's middle and every level it meets is kept: a mesh or a batch piece that faces up, is
  no prop and no blocker, and has 1.6 m free over it. The walk then starts at the player (when inside the
  window, else at the middle) and takes each neighbour cell that is 0.6 m higher or lower at most with no blocker
  between. So a street, the stair up from it and the terrace it leads to are all sampled; a roof, and the floor
  past a wall, are not.

## Replay (`F3`)

- While the adapter reports a fight (or any scene it marks as worth a replay), the ring records by itself: the
  last 120 frames of every actor. In any other scene the first `F3` arms it for the sprites in view.
- `F3` pauses the tree (the game's own pause state is given back as it was) and the overlay stays live.
- A scrubbed frame is **replayed as state**: position, scale, turn, `visible`, `modulate`, `z_index` or
  `sorting_offset`, texture, `frame` / `hframes` / `vframes` / `region_rect`, flips, six float shader uniforms and
  the camera are written back into the real nodes. The game's own renderer draws the past frame and every inspector
  works on it.
- The timeline marks the frames where something changed:

  | Mark | What changed |
  |---|---|
  | amber | A state (an animation clip) |
  | cyan | A texture |
  | magenta | An alpha |
  | red | A visibility |
  | ivory | A flash: a shader uniform named like `flash`, `tint`, `alpha`, `hit` |
  | green | The draw order |

- Lock an actor and its own row shows under the marks: how solid it was drawn, red where it was hidden.
- `Rec` on the strip stops and starts recording. Recording allocates nothing: flat arrays, sized once.
- Not rewound: nodes outside the watch set (32 at most), freed nodes, particles, shader `TIME`.

## The matte loupe (`M`)

`M` is read in StageCam and in `F3`'s freeze only (in Live it is the game's key, and the pill reads `Matte`); the pill
works in any state.

It reads the sprite's source image at the exact texel under the cursor and shows the 9 x 9 block on a checker, the
centre ringed. It works on a 3D sprite or card, a `Sprite2D`, a `TextureRect`, and otherwise on the screen.

It prints the hex and RGBA (0 to 255), the texel in the sheet and in its cell, the UV, the frame and the animation
state, `sorting_offset` / `render_priority` (3D) or canvas layer and `z_index` (2D), billboard, alpha cut and
threshold, filter, the material's shader, and the draw order among the sprites under the same pixel
(`draw 1/2  hero > door_far`).

| Ring | Name | Rule |
|---|---|---|
| magenta | fringe | Alpha between 0.02 and 0.95 beside a clear texel, or with dark or saturated RGB. This is what shows as a halo |
| amber | leak | Near-zero alpha with colour in it |

A pair the renderer draws in the wrong order for their depth at that pixel is named: "A draws over B but is 0.31 m
behind it here".

## Layer V (`O`) and Clear (`C`)

- A footprint is an oriented box in the floor plane with a height span, from the subject's meshes and collision
  shapes in its own space. A turned prop is not swollen.
- Two solid footprints that cut in more than 4 cm over a shared height are an overlap. The card says
  `OVERLAP: 14 cm with CounterEdge`.
- Not counted: floor slabs, rugs and decals; a parent with its child; wall on wall; anything that starts more than
  0.9 m over the floor under it (a wall clock, a bottle on a bar).
- The adapter adds volumes no mesh shows: each door's entry as a keep-out zone (`DOOR:`), walk lanes (`LANE:`,
  flagged when under their needed width), and the game's own walk blockers as grey outlines.
- With no overlap, the card gives the nearest squeeze: `GAP: 42 cm to ...`.
- Red is solid on solid. Amber is a door or a lane.
- `C` moves the locked prop by the least move in the floor plane that takes it clear, plus 3 cm. When it overlaps
  two things at once (a corner), the move is solved over several passes so that leaving one wall does not push it
  into the next. `Ctrl+Z` undoes it.
- It reads boxes, not triangles: a chair pushed under a table reads as an overlap.

## The playtest front door

- **Mark moment.** The overlay's `_input` asks each event whether it presses the action `handwave_mark_moment`
  (`F4` when the project's Input Map has no action of that name; a key or a pad button when it has), with the
  HUD open or collapsed, and not while a note is typed. With nothing of Handwave's on the screen, the frame is
  read at once from the window as it was last drawn, so the picture is the frame the player saw at the press.
  With the HUD or a toast up, the overlay is hidden for the next frame and that frame is read. The picture is
  the whole frame, not a crop. The pin (`Pins.make_moment`) has `kind: "moment"`, an empty note, the scene, the
  camera (place, basis, fov), the player, and a `hit` with no node and no place; a scene with no camera is
  marked by its scene alone. Its disc stands where the camera stood. The tree is not paused and nothing takes
  the keys. The toast is in the top-right corner while the HUD is closed; it takes no click, but for its
  `Add note` pill. That pill opens the pin's note as the drawer's pencil does: the picture is not taken again,
  and `Enter` on an empty note leaves the moment as it is. A captured mouse cannot click the pill: press `F2`,
  then the pencil in `Review pins`.
- **Compact Playtest** is what `F2` opens while `tools` is off: the bar's four pills and, on request, the
  drawer. The overlay takes `F1`, `F2`, `F3`, the mark action, `Ctrl+Z`, `Ctrl+Y`, `Esc` when it closes
  something of its own, and one click while `Pin object` is armed. Every other key and click is passed on
  (`set_input_as_handled` is not called). Nothing is hovered, locked or drawn but the pins, and no proposal is
  read.
- **Tools** (`set_tools`) shows the workspace and gives it its keys. Going back lets go of the lock, a ghost, the
  sensors, StageCam and a proposal. The choice is one key of `editor_state.json`, `hud`: the game takes the
  file's lock, reads the file, sets the key, adds one to `rev` and writes it; the editor reads the key back under
  the same lock at each of its own writes. `▶ In Game`, `view-pin`, a ticket's repro and the workspace's demos
  open Tools for that run only.
- **Whose pins.** The drawer starts on `Mine` in Compact Playtest and on `All` in Tools. A person's pin has a
  disc while it is listed. An agent's pin has a disc under `All`, or once its row was clicked; `QA Agent (N)`
  lists and marks nothing by itself, and is there only while an agent's pin is open.
- **Export playtest…** (`Pins.export_zip`) packs `annotations.json`, `handwave_patch.json`, `pins/` and
  `captures/` at the top of one `.zip`, after a pending patch write. No live state, editor state, ticket or
  history goes in. The folder is `HandwaveAdapter.export_dir()`: `$HANDWAVE_EXPORT`, else the Desktop, else
  Documents, else the handwave folder. With no pin and no edit nothing is written. The editor's importer finds
  the two files at the top of the `.zip`, or in whatever folder inside it holds them.

## Pins

A pin is anchored in the world and belongs to a scene key. It stores the scene, the camera, the hit node with its
provenance, the light reading and a 384 px picture. A pin made with `P` also stores the replay frame, the texel
reading and, with Layer V on, the overlaps.

An agent marks a pin done (`handwave.py pins resolve <id> --reply "..."`). On the next poll the game shows a green
toast for 2.2 s (`✓ Pin #8 resolved — cleared from screen`) and the pin has no disc any more: a resolved pin
(`status` `done` or `archived`) is not drawn and cannot be clicked. The drawer lists the open pins (`Open (N)`).
Its `Show Done (M)` pill adds the resolved ones, greyed, each with its reply, and gives their discs back while it
is lit. `Archive Done` (and `handwave.py pins clear-done`) moves the resolved pins out of `annotations.json` and
appends them to `annotations_archive.json`, which has the same shape. The archive is written first, so a pin is
always in one of the two files. A new pin's number is one past the highest in both, so a number is never reused.

**An agent's pins.** `handwave.py add-pin` and the MCP tool `handwave_add_pin` append a pin with `source: "agent"`,
a `severity` and, for a QA pass, the tag `qa-agent`. The game reads it at its next poll. Its disc is cyan and
ringed in its severity's colour (info cyan, warn amber, blocker red) with `QA` over it; its drawer row starts with
a `[QA]` badge. The drawer's second line is `All`, `Mine`, `QA Agent (N)`: a person's pin that a choice leaves
out has no disc either, and an agent's pin has its disc under `All` or once its row was clicked. A pin with `hit.position2d` is drawn at those viewport pixels; one with no place is listed and not
drawn. The row's `✓` resolves a pin in one click (`done`, `resolved_by: "overlay"`), and `Ctrl+Z` opens it again.
The editor's `Pins` tab marks the same pins `[QA]` with the severity, has the same three choices in a box, and its
`Resolve` is the one click there.

**No writer loses a pin.** Every write of `annotations.json` by the game (`handwave_pins.gd`: `put`, `add`,
`remove`, `swap`, `archive_done`) takes the file's lock, reads the file again, changes one pin in what it read and
writes that. A new pin (`add`) whose number an agent's pin took since its note opened gets the next number. Undo
and redo (`swap`) put back only the pins their step changed, so an agent's pin that came after the step stays;
a pin whose number went to another pin while it was undone comes back under the next number.

## The live patch

- Per scene: `set` (absolute values on a key), `add` (a light, a prop or an actor), `swap`, `env`.
- The game polls the file every 0.5 s. It keeps each touched node's original values, so removing an entry puts the
  node back as it was built, with no restart. Nothing in the patch edits a builder or a scene file.
- A transform comes back to the bit. At the first touch of `pos`, `rot_deg` or `scale` the node's own transform
  is kept. A field that leaves the entry (Revert, `Ctrl+Z`, Revert Scene, a `revert` from the CLI) gives that
  part back from the kept transform, not from the file's three decimals. A world value is written into the part
  it names and no other: a turn into the basis, a place into the origin. So a node under a scaled or turned
  parent does not creep, and a scale edit never leaves a skew behind.
- One piece of a batch (a key with `#i`) is worked out from its kept transform and the entry each time: its own
  size, then its turn. `hidden` or `delete` folds it to a zero basis where it stood.
- `solid` asks `HandwaveAdapter.set_solid`. The default collider is a child of the prop, so it moves, turns and
  scales with it, and goes when the entry goes.
- A key the patch names that no node has (a builder moved the prop) shows as an orphan chip `[!N]` in the bar, with
  a re-attach to the nearest node of the same kind. It is never dropped without a word.
- A placed actor is an `add` with `"cat": "actor"`, made and locked at once, with its handles. The patch makes it
  again after a reload.
- A `set` also names a `Node2D` or a `Control`, by its canvas key (`<cat>:<id>@<x>,<y>,0`): `pos` is `[x, y]` (its
  global position, canvas pixels), `rot_deg` one number, `scale` `[sx, sy]`. The canvas is walked for keys only
  when the patch names a key no 3D node has. A `Control` inside a `Container` is laid out again by it.
- Before one of your own edits goes into the file, the game reads the file again, and a save keeps any scene
  another writer added since (a toast says so). For a scene both changed inside the 0.3 s before a save, your edit
  in the game wins.

## Peek and StageCam

- **Live** (the strip's `Live` pill, `F2` in Tools): the tree is not paused. The overlay takes `F2`, `F3`, `Space`, `Shift+F5`, `Ctrl+Z`,
  `Ctrl+D`, `Ctrl+M`, `1`, `2` and `4` (the modes on the strip), `Esc` when it has something to close, and the pointer. Every
  other key reaches the game. A game that
  polls `Input` sees its keys in any case: nothing is toggled by them.
- **StageCam** (`Space`): the tree is paused (a pause the game had already is kept and given back) and a
  `Camera3D` of the overlay's own becomes the viewport's camera, with the game camera's transform, projection,
  fov, size and clip planes. Leaving StageCam, or closing `F2`, makes the game's camera current again and puts
  the pause back as it was. In a 2D or UI view StageCam is the pause alone.
- In `F3`'s freeze, a right-drag brings the StageCam (it leaves with the freeze). The scrubber records and writes
  back the game's own camera, never the StageCam, so stepping frames does not move your view.
- A game whose camera script runs while the tree is paused and calls `make_current()` each frame takes the view
  back; give that camera `PROCESS_MODE_PAUSABLE`.

## Ghost Stamp

`+ Prop`, `+ Actor` and `+ Light` build the real thing as a preview under the overlay's rig: meshes under one
see-through material, sprites at 0.55 alpha, no shadows, no colliders, never a pick candidate. Each frame the mouse
ray is cast against the scene: the ghost stands on the first surface hit, else on the walkable ground, else on
`y = 0`. Twice a second the scene's footprints are gathered again; each frame the ghost's own footprint is tested
against them (`CLEAR`, or `OVERLAP n` with the deepest cut, and the ghost turns red), and the light a figure would
get there is metered (a light's ghost is a real light, and counts). A click writes one `add` at that place;
nothing is written before it. `HandwaveOverlay.place_at(entry, at, yaw)` writes the same `add` with no ghost.

## The shelf

`+ Prop`, `Swap` and `+ Actor` open a shelf docked at the left edge (12 to 260 px): a filter box, category pills
(`All`, then the categories by name), the `Recent` strip and the rows. Each of the three keeps the category it was
left on. Props come from the adapter's `asset_roots()` and get their category from `categorize_asset(path)`.
Actors come from `actor_catalog()`, and `instantiate_actor(entry)` makes one the way the game does.

A row's 48 x 48 preview is an actor's first frame (one instance is made off the tree and its sprite's texture, frame
grid and region are read). A prop's preview is a picture, looked for in this order: `<asset>.thumb.png` beside the
asset, `<asset>.png` beside it, then `<out>/thumbs/<sha12>.png`, where `sha12` is the first 12 hex digits of the
SHA-256 of the asset's `res://` path (a cached picture older than its asset is not used). With none, the row shows
its category's tile and a render is queued: one asset at a time is put in a 64 x 64 `SubViewport` with its own
world, a dark ground colour, a key and a rim light and an orthogonal camera fitted to its bounds from a 3/4 angle;
two frames later the picture is saved to the cache and the row's icon changes. A run with no renderer (`--headless`)
queues nothing and keeps the tiles. The scene is instanced to be drawn, so a prop's `_ready` runs once there.

An asset's tags are, in this order: yours (`<out>/asset_tags.json`, `{"res://...": ["tavern", "hero_prop"]}`), the
adapter's (`get_asset_tags(path)`), and the words of its path: the file's words first, then its folders', lower
case, split at `_`, `-` and camelCase, without digits at the end, without words under three letters and without
generic ones (`res`, `assets`, `models`, `glb`, ...), six at most. Under the filter box are the eight most used
tags of the shelf as pills, yours first; a lit pill keeps only the rows with that tag. The filter box takes words:
`#bar` is the start of a tag, `bar` is a part of the name or of a tag, and every word must be found. A row shows
its first two tags and `[+#]`, which opens a box for a tag of your own (Enter adds it). A click on one of your own
tags (gold) removes it; a click on any other filters by it. A shelf builds 200 rows at most and asks for a filter
past that. `Recent` holds the last 6 picks, in
`recent_assets.json` in the output folder.

## The zero-config catalog

With no `asset_roots()` and no `actor_catalog()` in an adapter, the shelves are filled by a scan of `res://`
(`handwave_catalog.gd`). It goes eight folders down and stops at 1500 files. It never enters `.godot`, `addons`,
`tests`, `audio`, `shaders`, `fonts`, `docs` or a folder with a `.gdignore`.

- A `.tscn` is read as text (its first 256 KB), never loaded. Its `[node]` headers give the root's type, the types
  in it and how many nodes it has.
- A **level** has a `WorldEnvironment`, a `DirectionalLight3D`, a camera or a `NavigationRegion`, or more than 45
  nodes, or is the project's main scene, or is named for one (`level`, `map`, `stage`, `world`, ...). A **UI**
  scene has a `Control`, a `CanvasLayer` or a `Window` at its root. An **effect** is a particle node alone. None of
  these is ever on a shelf.
- An **actor** has a `CharacterBody3D` or `2D`, a `Skeleton3D`, an animated sprite, a `NavigationAgent`, a sprite
  sheet (`hframes` or `vframes` over 1), or an `AnimationPlayer` with a mesh or a sprite.
- A **prop** is what is left with a 3D root and 40 nodes at most. One with an omni or a spot light and 15 nodes at
  most is a light prop: it is listed under `Lighting`, and stamping it places the fixture and its light.
- A model (`.glb`, `.gltf`, `.fbx`, `.obj`) is a prop, unless its name or its folder says actor or level. A model
  that a `.tscn` of the same name stands beside is listed once, as the scene: the scene has the collider.
- A text `MeshLibrary` (`.tres`) gives one prop for each item (`res://kit.tres#3`).
- A folder with `anim.json` or an `idle*` image is one sprite actor.

The answers are kept in `<out>/catalog_cache.json` by each file's modified time. `In Scene` is not from the scan:
it is every scene file, model and mesh resource that stands in the view now, with the median scale of its copies,
and each distinct light. A new copy of an asset starts at the manifest's `scale`, else that median, else
`new_prop_scale()`.

## Hand-pass verbs

- **Drop (`G`).** A ray goes down from the middle of the locked node's box, with the node itself left out. The
  node's foot goes onto the first thing the ray meets: a table, a bar, a shelf. With nothing under it, onto the
  ground. `Shift+G` goes to the ground and passes the furniture.
- **The default ground.** A mesh in group `floor_step` wins. Else a physics ray goes down from head height (the
  player's feet + 1.5 m, or the camera): a collider counts as ground when it does not move and is 1.5 m wide and
  long (a box shape's size, a CSG shape's box, or the mesh the body belongs to); a `GridMap` and a shape with no
  simple size count too; a narrower collider is furniture and the ray goes on through it. The wide flat meshes of
  the view count as ground as well, for a world with no colliders.
- **Surface Align (`N`).** With a ghost on the cursor and the mouse on a wall (a normal that leans under 60
  degrees from flat), the ghost turns its own +z out of the wall and its box's back goes onto the surface. The add
  is written with `ground: false`. `R` and `F` still move it up and down the wall, `Q` and `E` turn it.
- **A lamp's light.** A prop is a lamp when its name or its asset's has `lamp`, `lantern`, `candle`, `torch`,
  `sconce`, `hearth`, `chandelier` or `brazier`. Its light is the nearest omni or spot light that is not under it
  and stands within 0.45 m of its box. A drag of the lamp writes the light's `pos` too (and takes it round on a
  turn), as one undo step. `Alt` held: the lamp alone.
- **The drag.** A press on a handle changes nothing until the mouse went 4 px. `Shift` on a ring turns in steps
  of 15 degrees while Angle Snap is Off; a chosen step (`T`, the strip's `Snap` pill: 5, 15, 45, 90) holds with no
  `Shift`, for both rings, `,` `.` and the ghost's `Q` `E` and wheel. The step is the session's: no file holds it.
- **Pitch.** The upright red ring turns the node about x, across its heading: `rot_deg`'s x changes, its y and z
  stay, so a flat prop tips up the way it faces. `X` and the card's `Flip +90` add a quarter turn, `Shift+X` and
  `Flip −90` take one off; four are a full turn. `V` and `Flip 180` turn it half round about y, where it stands. A ring seen edge-on cannot be read and is not grabbed: use `X`.
  `Snap Angles` on the card rounds x, y and z to the step (15 with Off). A 3D `rot_deg` is `[x, y, z]` degrees in
  Godot's YXZ order; `promote --apply` writes all three into a `.tscn`, and prints a pitch as a note for a builder
  helper that turns about y only. `Alt` at the press on an arrow or the square makes a copy where the node stands and drags that.
- **Floating and sunk.** `O` also flags a movable prop whose foot is over 5 cm above the highest thing under its
  middle (`FLOATING`) or over 5 cm under the floor (`SUNK`). A thing against a structure (a clock on a wall) hangs
  there and is not flagged. `◀` `▶` go through the overlaps, then these.
- **Compare (`` ` ``).** While the key is held the patch's scenes are set aside in memory and the scene is applied
  with none: every node is as it was built. No file is read or written until the key is let go, and no edit is
  taken.

## Wire (`4`): zones, behaviour and paths

- `4 Wire` gathers the view's `Area3D`, `Area2D`, `Marker3D`, `Marker2D` and `Camera3D` nodes (not the camera
  the view looks through) and every node with meta `handwave_behavior` or `handwave_waypoints`
  (`handwave_zones.gd`), at each walk of the world while the mode is on, 600 at most. A node that is being freed
  is left out. Out of the mode the same list is gathered only for the live state and for a target's lookup, after
  a walk or an edit.
- An `Area3D` is drawn as its first shape: a box, a sphere (three rings), or any other shape's bounding box. A
  point is a cross. A node that only carries behaviour gets a tag over it. The colour is the role's: trigger
  amber, interact and door cyan, spawn green, camera blue, patrol gold, loot rose, custom magenta.
- A zone has no mesh, so the picker cannot meet it. In `4 Wire` the mouse ray is also tested against the zones,
  and a zone comes before what stands inside it. In `1 Select` a zone is not picked.
- A zone the patch adds stands on its `pos` (a box's shape is lifted half its height). Its size is in the add
  (`zone_size`, `radius`), not in the node's scale. A locked box has a gold handle on each side face and its top;
  a sphere has one on its equator; the gizmo's scale knob is not shown for them. A drag on a handle measures how
  far the mouse went along that face's axis from the face across, which stays: `zone_size` and `pos` change in
  one edit (the top changes the height alone). The extent lands on 0.25 m (`Alt`: 1 cm) and is 0.25 m at least. A
  zone the scene built has no handles: its size is the scene's.
- The drawer's fields come from `HandwaveAdapter.behavior_schema(subject)`. It writes the whole `behaviors`
  object each time; a field at its default is left out. What the node shows is the patch's entry, else the meta
  the node was built with. Taking the entry out gives the built meta back.
- `+ Waypoints` makes each click on the world a waypoint (the first surface under the mouse, else the ground),
  until `Esc` or a right-click. A press on a puck holds it; the drag is one undo step. Waypoints are world points.
- **Role and fields.** A schema field may name `roles`: its row shows only for those. A field marked `detail`
  sits under the `Details` toggle, which lists the set ones while it is closed. A node with no role shows the
  `Start as` pills (`Zones.RECIPES`); one is `set_behavior("role", ...)`, and `Patrol Route` also starts
  `+ Waypoints`.
- **Wire recipes.** `wire_recipes()` is what `HandwaveAdapter.wire_recipes(subject)` gives (`Zones.WIRE_RECIPES`,
  then the manifest's `"wire_recipes"`), for a node with no action and no target: a `trigger` recipe on a volume
  only, and none of another role than the node's. Each row has `ok`: some node under the host can take it (it is
  of the recipe's `target_class` and `action_compatible()` says yes), asked once a walk of the world. A recipe
  arms the same eyedropper as `Pick` (`toggle_pick_target("target", recipe)`). `pick_preview(node)` is what the
  beam says. A click on a node that can take it is one `edit()`: the recipe's `behaviors` and the target, one
  undo step. A click on one that cannot writes nothing and says the `refuse` line; `Esc` writes nothing.
- **The sentence.** `Zones.sentence()` reads a behaviour as `When <the role's trigger, "(once)"> -> <the action> ->
  Target <the target, else itself>`. The action is the patch's `event` as words (`turn_off` is `Turn off`); the
  drawer's label for it is `Action`. With no action a trigger, an interact and a custom say `Choose an action`,
  any other role says itself (`Door cellar`). A trigger's old `enter` says when, not what: it reads as no action.
  The drawer's first line, the default `Try action` toast and `handwave.py wires` use the same words.
- **A target's status.** `wire_status()` is `missing` (no node has the word), `compatible` or `metadata_only`,
  by `HandwaveAdapter.action_compatible(action, node)`: the default asks `supported_actions(node)`, which with no
  adapter is the node's meta `handwave_actions` and each common verb the node has a method for. The drawer's mark
  is green, amber or red by it, and its first pill is `▶ Try action`, `Show wire` (a pulse and the reason; the
  adapter is not asked) or `Choose replacement` (the eyedropper).
- **Change target.** The eyedropper with the node locked. While it is on, the node's own wire is drawn dim and
  dashed with `now: <target>`, and the hovered node shows the new wire as an arc (amber when it cannot take the
  action). The click is one `set_behavior`, so one undo step; `Undo target` shows while that edit is the last.
- **Connections.** `connections()` gives the locked node's incoming wires (each zone or carrier whose target
  resolves to it), its own outgoing wire with its status, and `Zones.signals_of(node)`: its Godot signal
  connections from `get_signal_connection_list()` and `get_incoming_connections()`. They are read, never changed.
  The engine's own wiring (a method named `Class::method`), a far end that is no node, and handwave's own scripts
  are left out. It is looked up again after an edit or a walk of the world.
- **Target.** A `target` is a word. It is looked up among the zones and carriers by a behaviour's `id`, then by a
  node's name, then by its key; then as a patch key; then as a node name anywhere under the host. The answer is
  kept until the world is walked or an edit is made. `Pick` writes the first of those three words that names the
  clicked node back: its id, else its name, else its key.
- **Wires.** Each behaviour with a target is an arc from the node to its target, lifted by a quarter of its length
  (0.5 to 3 m), with an arrowhead and a `role:event` tag at its top, in the role's colour. No node for the word:
  a short red dashed stub and `missing target: <word>`. The arcs are drawn in `4 Wire`, and for a wired node
  locked in `1 Select`. In `4 Wire` the light meter's lines are not drawn.
- **Params.** `params` is a free object in `behaviors`. A value typed in the drawer reads as `true`, `false`, a
  number, else text, as `handwave.py wire ... params.<name>=<value>` reads it.
- **Try action.** `HandwaveAdapter.test_behavior(target, behaviors)` returns a line; the default is the sentence,
  and it touches nothing in the game. `target` holds `target_node`, the node the wire ends on. The overlay sends a
  pulse along the wire (else along the path) for 1.2 s and shows the line. Nothing is written.
- handwave.gd does not run behaviour. It writes metadata; the game reads it.

## World Beacons

Choose `Guide` from a pin, a pending Todo step or an Ask reply. This replaces the current destination only if
the new one resolves in the current 3D scene and room. A hit stays at its recorded position. A moment uses the
player’s recorded position when available, falling back to the camera. A named target follows its node.
A weak reference lets the game free that node normally.

The HUD projects the point into the game viewport. A diamond marks a visible point. A screen-edge arrow
indicates the direction to turn, including when the point is behind the camera. Distance uses the player or,
if no player is available, the camera. These are straight-line distances. The guide works with F2 closed.
`Stop beacon` clears it. Leaving the room, removing the target or completing the pin or step also clears it.

## The Live Agent Mirror: state and proposals

- **When.** At each poll (every 0.5 s) while the overlay is open, `handwave_mirror.gd` looks at
  `proposals.json` (one `stat`; its text is read only when its modified time moved) and hands the overlay's
  snapshot to `write_state()`. Closing F2 ends proposal polling.
- **Live Tracking** starts off each run. Choose `F6 → Live Track` to see coordinates and share the player’s
  position, facing and body velocity when available. With F2 closed, only this option samples the player at
  up to 1 Hz. The snapshot skips camera, target, zone and proposal inspection. A chosen guide contributes
  its label, destination and distance. `F6 → Stop tracking` immediately removes the tracking fields.
- **`live_state.json`** is written only on change, at up to 2 Hz while open. Mode changes write immediately.
  Each write increments the file's `rev` under its lock. Closing the overlay sets `mode.open` false.
  Leaving the tree writes the last snapshot with `running` false. `pid` is the game's process: a reader on the same machine tells a crashed game from a running one (not
  on Windows).
- **What is in it** is what the HUD shows: nothing is measured for it. A zone's `pos` is where it stood at the
  last walk of the world. `target_ok` is the same lookup the wires use; `target_status` and
  `target_reason` are `action_compatible()`'s answer for the node found.
- **Stale.** `handwave.py state` and the MCP snapshot call a state stale when there is no file, `running` is
  false, the process is gone, or `mode.open` is false and `tracking` is absent. They still return it, with the reason.
- **A proposal** is a section-shaped patch with `status: "pending"`. The overlay shows the first pending one
  whose `scene` is the scene key on screen; the others wait. Its ghosts are built again when the proposal, the
  scene or the world is another one.
- **Ghosts are not edits.** A moved node's ghost is a copy of its meshes alone (no script of the game runs in it;
  a node with no mesh is a box of its bounds), under the overlay's rig, at the proposed transform. An added prop,
  actor or zone is built as the patch would build it, also under the rig. A light is line work only: no light is
  added to the scene. Nothing of the scene's own is moved, hidden or lit, the patch holds nothing new, and no
  ghost can be picked.
- **A decision is one proposal's.** `decide()` takes the file's lock, reads `proposals.json` again under it, sets
  the one status and writes what it read: a proposal an agent added since the last poll is in it, untouched.
  `Accept` and `Tweak` hand it the proposal as it was drawn: when the agent changed its patch since
  (`propose --id`), nothing is applied and nothing is written, the toast says so, and the new ghosts show at the
  next poll.
- **Accept** reads `proposals.json` again, sets the status, then merges the section into the patch
  (`Patch.merge_section`: a `set` joins its key, an `add` gets the next id) as one undo step, and writes the
  live state at once. **Tweak** is the same with status `tweaked`, and locks the first key it touched; when that
  entry has behaviour, or is a zone, the Behavior drawer opens too. **Dismiss** writes the status only.
  `Ctrl+Z` after `Accept` takes the patch back; the status stays, since the person did accept.
- **A proposal the agent withdrew** between two polls: `Accept` finds it is no longer pending, applies nothing
  and says so.
- **The promote scope** on the card (`Permanent scope:`) is worked out from what the game knows: a key with `#i`
  is one piece of a batch; an entry's own `src`, else the node's builder line, is a script line; a thing the
  patch added goes into the scene file the host belongs to, else it is a new builder line; any other node is the
  scene file that owns it. `handwave.py promote` works the same out from the files and prints `SCOPE` lines.

## The editor bridge: a promotion into an open scene

- **When.** In an open editor (not a headless run, not an export from the command line) the plugin's bridge
  looks at `editor_queue.json` every 0.5 s (one `stat`; its text is read only when its modified time moved) and
  writes `editor_state.json` when what it says changed. It writes nothing before the first file scan is over and
  one second has passed, so an `--import` in a window leaves no file.
- **Which way `promote --apply` goes.** Through the editor when `editor_state.json` says `running`, its process
  is alive on this machine, its `project` is the project promoted, and the scene's `res://` path is in `scenes`.
  Else the file is written on disk. On Windows the process cannot be tested: an editor that crashed reads as open
  until the next one starts, and `--no-editor` is the way round.
- **The operations** are the difference between the scene as the file has it and the scene after `tscn.py`'s
  edit, node by node: a property line that changed is a `set`, one that left is an `unset`, a new node section is
  an `add`, one that left is a `remove`, another `instance=` is a `swap`, a changed `Environment` is an `env`.
  When `transform` changed, the `unset` of `position`, `rotation` and `scale` is left out: `transform` holds them.
- **One request a tick, the oldest first.** A request waits (and is looked at again at the next tick) while its
  scene's tab is not the active one, and while a mouse button is down in the editor.
- **Its deadline** is in the request: 15 s after it was sent. The editor looks at the clock just before it
  applies. The CLI waits 2 s more than the deadline for the answer of an apply that began in time.
- **Checked, then applied.** Every operation is checked against the open scene, and its undo values are read,
  before the first one is registered. A failure frees the nodes it had made and registers nothing.
- **Where a moved node lands.** `world` is the transform the node has in the world after the edit, worked out
  from the file. The editor multiplies it by the inverse of the node's parent's world transform as the editor has
  it. With no unsaved move above the node this is the file's local transform; with one, the node still stands
  where the patch says.
- **Undo** takes back the whole request: one action in the scene's own history, named `handwave.gd: promote
  <scene>`. A deleted node comes back at its index with its owner; a swapped instance comes back with the
  children the scene gave it.
- **Saved** only when `get_unsaved_scenes()` did not list the scene before the apply. On an engine without that
  call the scene is never saved by the bridge.
- **`unset` is the class's default**, not the value an instanced scene gives its own node. They differ only when
  a sub-scene hides or disables its own root.
- **The pins panel** reads `annotations.json` once a second. A builder chain's file name is looked up among the
  project's scripts (not the addons, not hidden folders); the first one of that name is taken.
- **`View 3D`** has no camera to set: the editor gives a plugin none for its 3D viewport. A `Node3D` with no
  owner is added under the scene's root at the pin's hit (its camera's place for a pin with no hit), selected,
  and the first 3D viewport's `Focus Selection` is called by its menu id (7), which puts the camera's pivot on
  the selection and keeps its angle and distance. The node is freed two frames later and the pin's own node is
  selected. A node with no owner is in no saved scene and no undo history, so the scene is not marked unsaved.
  A scene with no `Node3D` at all is left as it is and named a runtime shell.
- **`EDITOR_SCENES`** is read from the project's adapter as text: the first `const EDITOR_SCENES := { ... }`,
  its double-quoted `"key": "res://path.tscn"` pairs, whole-line comments left out. The adapter is the game's
  code and is never run in the editor. `"editor_scenes"` in `res://handwave.manifest.json` is laid over it.
- **`Scene Edits` on a place a script builds.** A patch scene is such a place when no `.tscn` holds it (no pin
  names a file, no scene's root has its name), or when the map above names another scene for it. Its rows are
  marked `Runtime Patch` and hold no operation. `Focus` asks `patch_ops.look_scene()`: the map for the scene
  key, then for the key's first part, then the scene's own file. With none it asks `patch_ops.built_at()` for a
  builder line: the entry's own `src`, a pin made on the same key, then the nearest line another entry or a pin
  of the place names. The Pins tab's `open_site()` opens it, as `Jump` does.

## Going to a pin

`view_pin.json` holds one request. Its writers (the panel, `view-pin`, `handwave_view_pin`) read the file's `rev`
and write one more; the game only reads.

- **The poll** is the one that looks at the patch and the pins: twice a second, collapsed too, one stat of the
  file. The text is read when the modified time changed, or the file is under two seconds old (a modified time
  counts whole seconds).
- **Once.** The game keeps the last `rev` it went to. A `rev` at or under it, a request past `expires`, and a
  request that arrives while one is under way are not gone to; the last waits for the next poll (one that has
  been under way for 20 s is taken for dead, and the next starts). A folder that lost the file starts from 1 again.
- **A game that just started** gives its scene 20 frames before the first look, as a repro does.
- **The order.** A freeze (F3) is left and the StageCam given back, so the game's clock runs while it restores.
  Then the pin's scene file when another is up (an overlay that is an autoload only), the adapter's
  `restore_repro(view, {}, document)` when it has one, the StageCam taken afresh from the game's camera and
  posed, the target locked, the pulse and the toast. The request is started at the start of the next frame: a
  restore that takes the game's world out of the tree does so before the overlay's frame, not inside one.
- **The pose** is the pin's `camera.position` and `camera.basis` (three axes, made square again) and its `fov` on
  a perspective camera. A view with no 3D camera is opened and named in the toast, and nothing is posed or paused.

## Size, tint and flicker

The card's `Size` row and the gizmo's gold knob both write the patch's `scale`, like `-` and `=`. The slider's
value is the scale's x; a node whose scale is not uniform (the readout ends in `*`) keeps its shape, each axis
scaled by the same share. The range is 0.20x to 4.00x; a node outside it can still be scaled by the keys and the
knob. `[1x]` writes 1, 1, 1. The knob sits up and right of the gizmo's origin: 140 px right or up doubles the size
it had at the grab, 140 px left or down halves it, and the cursor shows the size while it is held. A drag of the
slider or of the knob is one undo step.

`Tint` shows for a `SpriteBase3D`, a `Node2D` or a `Control` and writes `modulate` as `#rrggbbaa`. `Reset` takes
the field out of the entry, so the node has the colour it was built with.

A light's `flicker` (0 to 1), `flicker_hz` and `flicker_style` are kept on the light as metadata
(`handwave_flicker`, `handwave_flicker_hz`, `handwave_flicker_style`). A light with `flicker` above 0 keeps its base
energy in meta `energy` and is in group `handwave_flicker`; each frame the overlay sets
`light_energy = base x flicker_factor(style, flicker, hz, time)` for every light in the group. Only `light_energy`
is written: the base, the `Energy` slider, the light meter (it reads the base) and the patch never see the
flicker, so nothing is saved while a light flickers. `candle` is a slow sine with a little drift, within half the
amount either way; `torch` is two octaves of smooth noise, within the amount either way; `lightning` holds near
the base, and on a random one step in six flashes to as much as 1 + 4.5 x amount, and on one in ten drops by the
amount. At `flicker` 0 the light leaves the group and has its base energy again. A light in a scene file that
carries the three metadata lines (as `promote --apply` writes them) flickers the same way while the overlay runs.
The overlay is not in a release: a game that ships the effect reads the three values in its own light script.

## The HUD's layout

The strip sits at the top left, the bar at the bottom centre, the shelf and the pins drawer in the left column, the
card at the top right. Each keeps clear of the game's own HUD: every visible `Control` of a `CanvasLayer` in the
running scene counts (a window-wide layout node is opened and its children taken), plus what the adapter's
`hud_obstacles()` names. The card also keeps clear of the strip, the bar, the shelf and the drawer. It passes
clicks through to the world, so it fades to 0.35 while the pointer is within 40 px of it and not on one of its
pills.

## Details that explain odd behaviour

- The wire boxes, light lines, rings, pin discs and the gizmo are world-anchored but drawn on the overlay's canvas,
  not as 3D nodes: thin lines stay sharp over a low-resolution 3D viewport. The heat-map, a locked light's range
  sphere, the StageCam and the ghost are real 3D nodes, in the group `handwave`. All of them hang under one rig
  node that is the overlay's own child (inside the game's `SubViewport` when its world is drawn there). On the way
  out of the tree the overlay removes no node from another parent and frees none that has one: at quit the root is
  busy removing its children, and doing either crashes the engine.
- A moved prop keeps the walk blocker its game gave it until the scene is built again. The card says so.
- `Mute` (`Ctrl+M`) mutes the Master bus and keeps what the bus was. The second press, and the overlay leaving
  the tree, give that back: a game that had its sound off keeps it off. Nothing is written.
- Every filled polygon of the HUD's line work (an arrow's head, the floor square, a footprint, a zone's floor)
  goes through one guard: each point is finite, the area is over 2 px², and the shape does not cross itself. A
  handle that points at the camera is drawn as a dot. A shape seen edge-on keeps its outline and loses its fill.
  Without the guard the renderer logs `Invalid polygon data, triangulation failed` for such a shape.
- `F2` in a game that captured or hid the mouse (a first-person camera) shows the pointer for as long as the
  overlay is open and puts the game's mouse mode back when it closes. A game that captures it again each frame is
  freed again each frame.
- The out folder gets an empty `.gdignore` when the overlay starts, if it is inside the project: the editor then
  imports none of the pictures written there.
- Timers are wall-clock: the poll, the save and the re-apply keep time while the tree is paused, in a hit-stop
  (`Engine.time_scale` 0) and at a low frame rate.
- Collapsed and idle, the overlay walks nothing, casts nothing and lays out no HUD. Every 0.5 s it does one `stat` of the
  patch file and one of the pins file (the text is read only when the modified time changed, or the file was
  written in the last 2 s), and, when the tree changed, finds the view and the scene's key again without walking
  the world. The world is walked when `F2` opens, when a patch is put on, and when the running scene is another
  one that has patch entries.
- Open, the hover is picked again only when the mouse, the camera, `Shift` or the scene changed: a still mouse
  over a still view casts no ray. A hover's light reading has no shadow test (the card says so); a click locks
  the node and reads the light in full, and that reading is kept until the node or a light changes. A thing the
  game moves under a still pointer is seen at the next mouse move.
- The HUD writes a pill's look only when its state changes, lays its panels out only when one showed, hid or grew
  (or the window or the host's HUD changed), and draws the line work only when what it shows changed.
- A deleted node (`delete: true`) stays in the tree and in the picker's candidates, hidden: that is how the patch
  finds it to give it back. No ray stops on a hidden node. A deleted or hidden piece of a batch is listed on its
  `MultiMeshInstance3D` (meta `handwave_gone`): the picker and a node's box pass over it. Layer V reads no batch.
- While a note has the keys, the game must not read them. The adapter's `freeze_gameplay()` does that the game's
  way; without it the tree is paused.
- The arrow keys nudge the locked node in StageCam only. For that time the overlay sets the meta
  `handwave_arrows` on the tree's root (`get_tree().root.has_meta(&"handwave_arrows")`), for a game that polls the
  arrows while paused.
- In a test run (a scene or a script under `res://tests/`) the overlay stays dormant unless a `--handwave` flag is
  given.

## Demos and captures

`--handwave-demo=<name>` with `--handwave-shot=<png>` drives the overlay for one capture and quits. The core's own
demos are `scrubber` (it waits for motion in the ring, freezes on it and opens the loupe), `overlap` (Layer V
on, an overlapping prop locked), `stamp` (the shelf, the pins drawer, a locked light, the heat-map and a prop's
ghost, seen from the StageCam), `polish` (the shelf with rendered previews and tags, a locked light with its
`Size` row, its scale knob and its flicker drawer), `delete`, `wire` (zones with their wires, one of them broken,
a patrol path, a locked zone's size handles and the Behavior drawer) and `proposal` (an agent's proposal as
ghosts, with its card), and `playtest`, `moment` and `review` (the compact bar; `Mark moment`'s toast with the
HUD closed; the Review drawer with `QA Agent (N)` and `Export playtest…`). A project adds its own through the adapter's `run_demo()`. Pass `--handwave-out=<dir>`
with a demo that writes (`wire`, `proposal`, `moment`, `review`), so the project's own folder is left alone.

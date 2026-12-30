# Customize handwave.gd with an AI agent

handwave.gd runs on a project it knows nothing about. This document is for the agent (or person) who makes it know
one project well. Each recipe is a small override in one file that belongs to the game.

## The rules

1. **Do not edit `addons/handwave_gd/`.** The core names no game class. Everything it needs to ask a game goes
   through `HandwaveAdapter`, and every method there has a default. Your work is a subclass.
2. **Override only what the game knows better.** An empty adapter is a valid adapter.
3. **The adapter is debug tooling.** It is loaded by path in debug builds and stripped from release exports with
   the addon. It may name any class of the game. Game code must never depend on it.
4. **Start from the map.** The addon tags every extension point in its source. Print them:

   ```sh
   python3 addons/handwave_gd/cli/handwave.py --customize          # for reading
   python3 addons/handwave_gd/cli/handwave.py --customize --json   # for a program
   ```

   Each row is a kind (`hook`, `sensor`, `action`, `ui-slot`, `theme-token`), an id, the file and line, the
   declaration, and what it is for. The signatures there are the truth for the installed version; where this
   document and that output differ, the output wins.

## Before you write anything: the defaults, and the brief

With no adapter at all the overlay already knows a good deal about a project, so most adapters are short:

| It needs | The default |
|---|---|
| The view | The deepest visible `SubViewport` with a `Camera3D`, else the window: 3D, 2D or UI. |
| The props for `+ Prop` | A scan of `res://`, eight folders down, read from each scene's text: levels, UI screens and bare particle effects are left out. `In Scene` holds what the room has. |
| The actors for `+ Actor` | A scene with a `CharacterBody`, a skeleton, an animated sprite or a sprite sheet; a model or a folder named for actors; a folder of frames (`anim.json`, `idle*.png`). |
| The player | The node in group `player` or `Player`, else a `CharacterBody3D` or `2D` with `player` or `hero` in its name. |
| The ground | A mesh in group `floor_step`, else a ray down from head height onto a wide collider or a wide flat mesh. |
| What does not move | A node under a parent named `Architecture`, `Walls`, `Floors`, `Structure` or `Rooms`, or with a footprint 4 m long. |
| The game's HUD | Every `CanvasLayer` under the root (an autoloaded HUD too) and under the running scene. |

Ask the CLI what this project looks like and which hooks are worth your time:

```sh
python3 addons/handwave_gd/cli/handwave.py --profile            # a brief: render mode, player, levels, prop folders, what to fill in
python3 addons/handwave_gd/cli/handwave.py --profile --json     # the same for a program
```

To correct the zero-config lists without code, write `res://handwave.manifest.json`:

```json
{"include": ["res://buildings/tower.tscn"], "exclude": ["res://assets/old"], "actors": ["res://npcs/vendor.tscn"],
 "scale": {"res://assets/kit/barrel.glb": 0.42}}
```

Each entry of `include`, `exclude` and `actors` is a file or a folder. `include` puts a scene on the `+ Prop` shelf
whatever its text says; `scale` is the size a new copy starts at.

## Step 0: the adapter file

```sh
python3 addons/handwave_gd/cli/handwave.py init /path/to/project --scaffold-adapter=mygame
```

writes `res://tools/handwave_mygame/mygame_handwave_adapter.gd` and names it in `project.godot`:

```ini
[handwave]

adapter/script="res://tools/handwave_mygame/mygame_handwave_adapter.gd"
```

The overlay looks for an adapter in this order: the setting `handwave/adapter/script`, then
`res://handwave_adapter.gd`, then `res://tools/handwave*/adapter.gd` or `*_handwave_adapter.gd`. The first one
found is used. Without any, the defaults run.

The file starts like this:

```gdscript
extends "res://addons/handwave_gd/handwave_adapter.gd"
## handwave.gd's adapter for My Game.


func matches_scene(root: Node) -> bool:
	## Optional. Return false for scenes this adapter does not know (a tools scene, a test): the defaults then run.
	return root is GameWorld
```

Extend by path, as above. It parses even before the editor has registered the addon's class names.

After each recipe, check that the adapter still loads:

```sh
godot --headless --path . --quit-after 30 -- --handwave 2>&1 | grep -E "SCRIPT ERROR|Parse Error"   # expect nothing
```

## Recipe 1: scene keys for rooms and levels

A pin and a patch belong to a **scene key**. The default key is the name of the running scene's root node. That is
right for one scene per level. It is wrong when one scene holds many rooms, or when levels are generated: a patch
made in the inn must not apply in the smithy.

```gdscript
func scene_key(view: Dictionary) -> Dictionary:
	var out := super.scene_key(view)             # {key, host, file, place, district, room, seed, depth}
	var world := view.get("host") as GameWorld
	if world != null:
		out.key = "World/%s" % world.current_room.id      # "World/inn"
		out.room = world.current_room.id
		out.seed = world.level_seed                       # null when the level is hand-made
	return out


func place_of(n: Node3D, view: Dictionary) -> String:
	## Where a node is, in the game's words. It shows on the card and in every pin.
	var room := GameWorld.room_of(n)
	return room.id if room != null else super.place_of(n, view)


func key_scope(view: Dictionary) -> String:
	## A prefix for keys made in a generated level. A patch on such a key is for looking, not for keeping.
	var world := view.get("host") as GameWorld
	return "s%d" % world.level_seed if world != null and world.is_generated else ""
```

Keys must be stable across runs. Do not put a frame count, a time or an instance id in one.

## Recipe 2: the view: a 3D world in a SubViewport, a 2D game, a UI screen

The overlay works in one **view**: a viewport, its camera, and the node the world hangs under (the host). The
default takes the deepest visible `SubViewport` that has a current `Camera3D`, else the root viewport. With no
`Camera3D` it falls back to the viewport's `Camera2D` (2D mode), and with neither to the UI.

Override `detect_view` when the default picks the wrong one: a minimap viewport, a picture-in-picture camera, a
world that is a child of a shell scene.

```gdscript
func detect_view(tree: SceneTree) -> Dictionary:
	var view := super.detect_view(tree)          # {viewport, cam, box, kind, host}
	var shell := tree.current_scene as GameShell
	if shell == null:
		return view
	view.viewport = shell.world_viewport         # the SubViewport the world is drawn in
	view.cam = shell.world_viewport.get_camera_3d()
	view.box = shell.world_viewport.get_parent() as Control   # its SubViewportContainer: maps the mouse into it
	view.host = shell.world                      # nodes under the host are what can be picked
	view.kind = "town"                           # your word for it; your other hooks can branch on it
	return view
```

For a 2D game, leave `cam` null and let the default fill in the `Camera2D`. The picker then tests sprites, tile
map cells, polygons and 2D lights under the cursor, and `Control` nodes above them. To pick 3D things that the
default gather does not see (nodes that are not `VisualInstance3D` children of the viewport), return them from
`gather_extras(view)`.

Two more hooks keep the HUD and the game out of each other's way:

```gdscript
func hud_obstacles(view: Dictionary, tree: SceneTree) -> Array[Rect2]:
	## More of the game's own HUD, top or bottom. handwave.gd finds the visible Controls of a CanvasLayer in the
	## running scene by itself; return here what it cannot see (drawn in code, or inside a SubViewport). Its strip,
	## bar and card lay out round these rects.
	return [GameHud.instance.status_band.get_global_rect()]


func keeps_click(view: Dictionary, screen: Vector2) -> bool:
	## While F2 is open the pointer is handwave.gd's, over the game's HUD too. Return true where a button of your
	## own must still be pressed (a tutorial's Skip): handwave.gd picks nothing there. In StageCam the game is held,
	## so give that button PROCESS_MODE_ALWAYS.
	return GameHud.instance.skip_button.get_global_rect().has_point(screen)


func freeze_gameplay(view: Dictionary, on: bool) -> bool:
	## While a note is typed, the game must not read the keys. Return true when you stopped it yourself;
	## false lets handwave.gd pause the tree.
	GameInput.enabled = not on
	return true
```

The seams of v0.3, by tag (`handwave.py --customize` prints each with its file and line): `stagecam` (Director
Pause and the free camera), `ghost_stamp` (placement on the cursor, and `place_at()` for a script),
`asset_shelf` (the docked shelf and its `Recent` strip), `shelf-thumb` (a row's preview), `part_neighbours`
(`Shift+C`'s solver), `hud_clusters` and `card-verbs` (where a new pill goes: a session verb in the bar, a node's
verb on its card), `patch_2d_ui` (a `set` on a `Node2D` or a `Control`) and `world-rig` (the parent for any 3D
helper of your own).

The seams of v0.3.1: `done_pin_filter` (what counts as a resolved pin, the drawer's Show Done and Archive Done),
`prop_thumbnails` (where a prop's preview is looked for and how it is rendered), `asset_tags` (an asset's tags,
the shelf's search and its tag pills), `get_asset_tags` (the hook that gives an asset your game's own tags),
`scale_slider` (the card's `Size` row and `scale_to()`), `scale-knob` (the gizmo's handle), `tint` (a sprite's
`modulate`) and `light_flicker` (the flicker curves, the driver and the drawer's row).

The seams of v0.4: `behavior_schema` (the Behavior drawer's fields: add your game's own here), `zones` (what `4
Wire` gathers), `zone-build` (the node a zone add makes), `add-zone`, `wire` (the edits), `wire-layer` and
`behavior-drawer` (the drawing and the drawer).

```gdscript
func behavior_schema(subject: Node) -> Array[Dictionary]:
	## The defaults (role, id, event, target, once, note), then this game's own fields.
	var fields := super(subject)
	fields.append({"key": "talk_id", "label": "Talk", "type": "string", "default": ""})
	fields.append({"key": "faction", "label": "Faction", "type": "enum", "options": ["town", "wild"], "default": "town"})
	return fields
```

A field may also hold `"roles"` (the roles it shows for; none: every role), `"suggestions"` (values offered as
pills), `"detail": true` (it sits under the `Details` toggle) and the type `"target"` (a string with the `Pick`
pill: the person clicks the node it names):

```gdscript
	fields.append({"key": "talk_id", "label": "Talk", "type": "string", "default": "", "roles": ["interact"], "suggestions": ["innkeeper_01", "guard_02"]})
	fields.append({"key": "key_item", "label": "Needs", "type": "target", "default": "", "roles": ["door"]})
```

The same without code, in `res://handwave.manifest.json`: `{"behaviors": [{"key": "talk_id", "type": "string"}]}`.
Your game reads what was wired with `node.get_meta("handwave_behavior", {})` and
`node.get_meta("handwave_waypoints", [])`; when a node's script exports a variable named like a field, `promote
--apply` fills that property too.

The seams of v0.5: `test_behavior` (the drawer's `Try action` pill), `role-recipes` (the one-click roles), `wire-target`
and `wire-resolve` (what a `target` names), `wire-sentence` (a behaviour as one line), `pick-target`, `wire-params`,
`zone-handles` and `zone-resize` (a zone's size in the world), `wire-link` (how a wire is drawn),
`live-state-snapshot` (what `live_state.json` holds: add your game's own block there), `proposal-ghosts` and
`proposal` (a proposal on screen, and the card's three pills), `promote-scope` (the card's `Permanent scope:`).

By default `Try action` fires nothing: it shows the behaviour as a sentence and sends a pulse along the wire. To
make it open the door or start the talk in the running game, override the hook and return what happened:

```gdscript
func test_behavior(target: Dictionary, behaviors: Dictionary) -> String:
	var node := target.get("subject") as Node
	if node != null and node.has_method("interact") and String(behaviors.get("role", "")) in ["interact", "door"]:
		node.call("interact")
		return "Fired %s on %s" % [behaviors.get("event", "interact"), node.name]
	return super(target, behaviors)
```

A one-click wire of your own is a row of `wire_recipes()`. It shows in the drawer's `Recipe` row on a node with
no action and no target (a `trigger` one on a volume only), lit when some node of the scene can take its action.
The person clicks it, then clicks a node: role, action and target are written as one undo step.

```gdscript
func wire_recipes(subject: Node) -> Array[Dictionary]:
	return super(subject) + [{"id": "open_door", "label": "Open a door when I interact", "behaviors": {"role": "interact", "event": "open"},
			"pick": "a door", "preview": "When you interact, it opens {target}.", "refuse": "{target} cannot open."}]
```

The same without code: `{"wire_recipes": [{"id": "open_door", ...}]}` in `res://handwave.manifest.json`. One with
the id of a built-in recipe (`light_switch`) replaces it. `target_class` names an engine class the target must
be. With no `preview` the beam says the wire's sentence, and with no `refuse` your `action_compatible()` reason.
The seams: `wire_recipes` (the hook), `wire-recipes` (the built-in list), `wire-recipe` (the overlay's part) and
`wire-recipe-pills` (the row).

The seams of v0.6.3: `supported_actions` and `action_compatible` (what a node can do, so a wire's target is marked
green only when the game runs its action), `wire-status`, `wire-connections` and `godot-signals` (what the drawer's
`Fired by`, `Affects` and `Signals` rows read), `wire-change` and `undo-target`, and `selfcheck` (the project's own
checks in `--handwave-selfcheck`). Say what your nodes can do, and run it on the wire's target:

```gdscript
func supported_actions(node: Node) -> Array[String]:
	return ["turn_off", "turn_on", "toggle"] if node is Light3D else super(node)


func test_behavior(target: Dictionary, behaviors: Dictionary) -> String:
	var light := target.get("target_node") as Light3D  # the node the wire ends on
	if light == null or behaviors.get("event") != "turn_off":
		return super(target, behaviors)
	light.visible = false
	return "%s turned off" % light.name
```

`demo/demo_adapter.gd` and `demo/demo_main.gd` are the whole loop: the zone's metadata, the code that runs it when
the player walks in, and the adapter that tells the drawer about it.

The seams of v0.3.3: `catalog` (the zero-config scan and how a scene's text is read), `fallback_assets` (the prop
list with no `asset_roots()`), `in_scene` (the room's own palette and scales), `snap` (the surface drop),
`surface-align` (a ghost on a wall), `light-pair` (which light is a lamp's; `LAMP_WORDS`), `drag` (the deadzone, the
snap, the copy), `overlap-lint` (floating and sunk), `compare` (the scene as built), `edits-list`, `light-copy`,
`mouse-free`, and `dropin` (the report `--handwave-dropin` prints).

The seams of v0.3.2: `delete` (Del on the locked node) and `patch_delete` (what "deleted" does to a built node:
add your own teardown where your game reads meta `handwave_deleted`), `restore-deleted` and `deleted-chip` (the
strip's `Deleted (N)`), `help` and `help-rows` (the F1 card: add a row for a key of your own).

```gdscript
func get_asset_tags(res_path: String) -> PackedStringArray:
	## Tags the shelf cannot read off a path: here, the set a prop belongs to.
	return PackedStringArray(["tavern"]) if res_path.contains("/inn/") else PackedStringArray()
```

To give a prop a picture of your own, save a PNG beside it as `<asset>.thumb.png`: the shelf uses it and renders
nothing for that asset.

## Recipe 3: the player, the ground and what blocks

```gdscript
func player_position(view: Dictionary) -> Variant:
	## Stored in every pin and ticket, and used to start a bare-floor pick.
	var player := Player.instance
	return player.global_position if player != null else null


func ground_height(view: Dictionary, x: float, z: float, fallback: float) -> float:
	## The walkable ground under a point. `G` (foot on the ground) and added props use it.
	## The default takes the top of a visible mesh in the group "floor_step".
	return Terrain.height_at(x, z)


func is_blocker(n: Node, host: Node) -> bool:
	## True for a prop, a wall or a figure (or a node inside one): the heat-map does not count it as floor.
	return n.is_in_group(&"solid") or super.is_blocker(n, host)


func walk_cells(view: Dictionary, around: Vector3, step: float, half: Vector2) -> Variant:
	## Grid points on walkable ground by the game's own rules, for the heat-map. null: the picker's flood fill.
	## `around` is where the view looks and `half` is as wide as the ground it shows (7 x 6 m to 10 x 10 m): give
	## every level in that window (a street and the terrace over it), not only the one at around.y.
	return NavGrid.walkable_points(around, step, half)


func is_solid(node: Node) -> bool:
	## The card's Solid pill reads this, and the patch keeps it as the value to give back.
	return Walk.blocks(node)


func set_solid(node: Node, solid: bool) -> void:
	## The patch's `solid` (the card's Solid pill, `handwave.py set ... --solid`). Called only when is_solid() gives
	## the other answer, and again with the built answer when the entry goes.
	if solid:
		Walk.add_blocker(node)
	else:
		Walk.remove_blocker(node)
```

Override `is_solid` and `set_solid` together, and only when the game's walkers do not read physics bodies (a
group of blockers, a table of footprints, a nav grid). The default needs no code: a prop with physics shapes of
its own has them disabled and given back; a prop with none gets a `StaticBody3D` named `_HandwaveSolid` with one
box round its meshes. A game that uses both calls `default_set_solid(node, solid)` first.

## Recipe 4: custom shader normals and the light meter

The light meter reads Godot's lights and computes N·L against the surface normal. Two cases need the game's help.

**A sprite shader that bends its normals.** A billboard sprite lit by a custom shader is not shaded with its
geometric normal. Tell the meter what the shader does, by shader path:

```gdscript
func sprite_shaders() -> Dictionary:
	## shader path -> [share of the normal that points straight up (0..1), backlight (0..1), a tag for the card]
	return {
		"res://shaders/character_sprite.gdshader": [0.82, 0.25, "char 82% up"],
		"res://shaders/foliage_card.gdshader": [1.0, 0.0, "foliage up"],
	}
```

The card then shows the tag and meters the sprite the way it is drawn: a light behind the card that still reaches
it through the shader's backlight reads `BACK`, not `BEHIND`.

**A lighting model of your own.** If the game lights a scene outside Godot's lights (a light grid, a baked probe
field, a 2D lightmap), answer the whole reading:

```gdscript
func measure_light(view: Dictionary, at: Vector3, target: Dictionary) -> Dictionary:
	## {} lets the built-in meter run. Otherwise the reading the card, the heat-map and the pins use.
	if view.get("kind") != "cave":
		return {}
	var sample := LightGrid.sample(at)           # the game's own lighter
	return {
		"total": sample.energy,                  # compared with 0.15: under it the spot is WEAK
		"ambient": sample.ambient,
		"verdict": "GOOD" if sample.energy >= 0.15 else ("WEAK" if sample.energy > 0.0 else "DEAD"),
		"summary": "light grid cell %s" % [sample.cell],     # one line that names the cause
		"lights": [],                            # rows for the card: name, type, distance, range, energy, ndl, state
		"tag": "grid",                           # which normal or model was used
		"model": "light-grid",
	}
```

Keep the verdict words (`GOOD`, `WEAK`, `DEAD`): the HUD colours and the pins rely on them. The exact row shape of
`lights` is in the `@handwave:sensor` rows of `--customize`.

## Recipe 5: the `+ Prop` and `Swap` catalogue

```gdscript
func asset_roots() -> PackedStringArray:
	## Folders the pickers list, two levels deep, for .tscn, .gltf and .glb.
	return PackedStringArray(["res://props", "res://kits/dungeon"])


func categorize_asset(asset_path: String) -> String:
	## The picker's category pill for an asset. The default sorts by words in the file name
	## (Lighting, Containers, Furniture, Architecture), then "Props", then "Other".
	if asset_path.begins_with("res://kits/dungeon/traps/"):
		return "Traps"
	return super.categorize_asset(asset_path)


func new_prop_scale(asset: String) -> float:
	## The size a prop from the picker starts at. Kits modelled in centimetres need this.
	return 0.01 if asset.begins_with("res://kits/dungeon/") else 1.0


func add_parent(view: Dictionary) -> Node3D:
	## Where a node the patch adds is parented. Default: the host.
	return (view.get("host") as GameWorld).current_room.props_root
```

A node the game builds can also be named better than its class does:

```gdscript
func categorize(node: Node3D) -> Dictionary:
	## {cat, id, asset}, any of them. They become the node's key: <cat>:<id>@x,y,z.
	if node is Pickup:
		return {"cat": "pickup", "id": (node as Pickup).item_id}
	return {}
```

## Recipe 6: the `+ Actor` catalogue

```gdscript
func actor_catalog() -> Array[Dictionary]:
	## What + Actor can place. kind is "glb" for a 3D model or scene, "hd2d" for a sprite figure.
	var out: Array[Dictionary] = []
	for id: String in CharacterDb.ids():
		var c := CharacterDb.get_character(id)
		out.append({"id": id, "label": c.display_name, "category": "Townfolk" if c.is_npc else "Enemies",
				"asset": c.scene_path, "kind": "glb", "scale": 1.0, "facing": "S"})
	return out


func instantiate_actor(entry: Dictionary) -> Node3D:
	## A node for one catalogue entry, not yet in the tree. Build it the way the game does, so it looks right:
	## same scene, same script, same shader. null: nothing to place.
	var scene := load(String(entry.asset)) as PackedScene
	if scene == null:
		return null
	var actor := scene.instantiate() as Node3D
	actor.set_meta(&"preview", true)             # your game's way to keep AI and collisions off
	return actor
```

A placed actor is an `add` entry with `"cat": "actor"` in the patch (`actor_id`, `facing`, `pos`). The agent's
side is `handwave.py add-actor "<scene>" <id> x y z facing=SE`.

For the Replay strip, tell the scrubber what is worth recording and what the actors are called:

```gdscript
func probe_combat(view: Dictionary) -> Dictionary:
	## While this is active the ring records by itself. Otherwise F3 arms it for the sprites in view.
	var fight := Fight.current
	if fight == null:
		return super.probe_combat(view)
	return {"active": true, "actors": fight.fighters.slice(0, 32), "phase": fight.phase_name, "round": fight.round,
			"turn": fight.turn_owner, "label": fight.title}


func actor_state(node: Node) -> String:
	## Called for every actor on every recorded frame: return a String the game already holds.
	return (node as Fighter).state_name if node is Fighter else ""
```

## Recipe 7: builder recipes for `promote`

`handwave.py promote` writes hand-authored `.tscn` scenes itself. For a node made by code it prints the edit of the
builder call, and to do that well it must know the game's builder helpers. In `"helpers"`, each name is the
index of an argument: `at`, `turn`, `sc`, `color`, `energy`, `range`, `shadow`, and `blocks` (the argument the
patch's `solid` sets). In a `"write"` template, `{blocks}` is `true` or `false` for a new prop. That is data, not code: a
`handwave_promote.json` in the project root (or `tools/handwave_<game>/promote.json`).

Say the game builds rooms with calls like these:

```gdscript
spawn_prop(room, "barrel", Vector3(1.2, 0.0, 0.4), 45.0, 0.55)       # parent, id, position, yaw in degrees, scale
spawn_lamp(room, "BarLamp", Vector3(-1.8, 1.4, -2.3), Palette.AMBER, 2.6, 5.4, true)
```

```json
{
  "source_roots": ["game", "tools"],
  "scenes": ["levels/inn_baked.tscn"],
  "theme": "game/palette.gd",
  "helpers": {
    "spawn_prop": {"at": 2, "turn": 3, "sc": 4, "turn_deg": true},
    "spawn_lamp": {"at": 2, "color": 3, "energy": 4, "range": 5, "shadow": 6}
  },
  "prop_helpers": [
    ["/props/([^/]+)\\.glb$", "spawn_prop", true]
  ],
  "write": {
    "light": "spawn_lamp(room, \"{name}\", {pos}, {color}, {energy}, {range}, {shadow})",
    "prop": "{helper}(room, \"{name}\", {pos}, {turn}, {scale})"
  }
}
```

| Field | Meaning |
|---|---|
| `source_roots` | Folders the builder scripts are in. Default: the whole project. |
| `scenes` | `.tscn` files a build step writes, whose nodes carry `metadata/src`. Default: every `.tscn` in the project that has it. |
| `theme` | A script of colour constants. A patch colour close to one is written as `<Class>.<NAME>`, not as a literal. |
| `theme_class` | The name to write before the constant. Default: the script's `class_name`. |
| `helpers` | For each builder helper: the index of each argument an edit can rewrite. `at` the position, `turn` the yaw, `sc` the scale, `color`, `energy`, `range`, `shadow`. `turn_deg: true` when the helper takes degrees. |
| `prop_helpers` | Rows of `[regex of an asset path, helper, turn in degrees]`. The first match names the helper for a new prop of that asset; group 1 of the regex is the id it is called with. |
| `write` | The line to print for a new thing, as a template. `light`: `{name} {pos} {color} {energy} {range} {shadow}`. `prop` (an asset a `prop_helpers` row matched): `{helper} {name} {asset} {pos} {turn} {scale}`. `scene` (any other asset): the same fields. `actor` (a sprite figure): `{name} {folder} {pos} {facing} {tail}`. Without it, the lines follow the reference helpers `_omni`, `_put_*`, `_put_scene` and `_put_npc`. |

A helper is found by its name followed by `(` in the line the pin's `built` field points to. With this file,
`promote` prints lines an agent can apply as they are:

```
  SET prop:barrel@1.20,0.00,0.40
      at    game/rooms/inn.gd:88   fn _build_bar
      now   spawn_prop(room, "barrel", Vector3(1.2, 0.0, 0.4), 45.0, 0.55)
      EDIT  game/rooms/inn.gd:88
            spawn_prop(room, "barrel", Vector3(1.6, 0.0, 0.4), 60.00, 0.55)
```

For `built` to point at the right line, the overlay must know which stack frames are builders:

```gdscript
func frame_role(file: String, fn: String) -> int:
	## One frame of the script stack when a node is added. ROLE_KEEP: this line built it. ROLE_SKIP: says nothing
	## (a pool, a helper every spawn goes through). ROLE_OUTER: only started the build (_ready).
	if file == "res://game/util/spawn_pool.gd":
		return ROLE_SKIP
	return super.frame_role(file, fn)
```

Check the recipes without touching the game: `python3 addons/handwave_gd/cli/handwave.py where` names the recipes
file in use, and `promote` on a test patch shows the lines.

## Recipe 8: HUD theme tokens

The HUD reads its colours and fonts from `HandwaveTheme` tokens. Replace any of them by name:

```gdscript
func theme_overrides() -> Dictionary:
	return {
		"CYAN": Color("ffd166"),                 # focus, keys, the hover box
		"AMBER": Color("ef8354"),                # locked, weak, a warning
		"INK": Color("14110f"),                  # panel fill
		"font": load("res://ui/fonts/body.ttf"),
		"font_bold": load("res://ui/fonts/body_bold.ttf"),
		"swatches": {"LAMP": Palette.AMBER, "MOON": Palette.MOON, "FORGE": Palette.FORGE},   # a locked light's colour buttons
		"swatch_prefix": "Palette.",             # shown before a swatch's name
		"custom_color_tip": "not a Palette colour: add one before you ship it",
	}
```

The token names and what each colours are the `@handwave:theme-token` rows of `--customize`. Unknown names are
ignored. Keep contrast: the HUD sits over the game's own picture.

## Recipe 9: spatial keep-out volumes

Layer V (`O`) finds props that overlap each other from their meshes. It cannot see what has no mesh: the space a
door needs to swing, the lane a player must be able to walk, an invisible blocker. Give it those:

```gdscript
func gather_spatial_volumes(view: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var room := (view.get("host") as GameWorld).current_room
	for door: Door in room.doors:
		out.append({
			"name": "DOOR: %s" % door.name,
			"kind": "door",                      # "door", "lane" or "blocker"
			"at": Vector2(door.global_position.x, door.global_position.z),      # centre, x and z
			"half": Vector2(0.6, 0.9),           # half extents, in the volume's own axes
			"angle": door.global_rotation.y,     # radians about y
			"y0": door.global_position.y, "y1": door.global_position.y + 2.0,   # the height span it covers
		})
	for lane: Path3D in room.walk_lanes:
		out.append({"name": "LANE: %s" % lane.name, "kind": "lane", "at": Vector2(lane.position.x, lane.position.z),
				"half": Vector2(lane.length * 0.5, 0.4), "angle": lane.rotation.y, "y0": 0.0, "y1": 1.8,
				"need": 0.75})                   # metres a lane must keep clear
	return out


func describe_volume(node: Node3D, volume: Dictionary) -> Dictionary:
	## The footprint Layer V made for a node, with what the game knows. Return {} to leave the node out.
	if node.is_in_group(&"rug"):
		return {}
	if node is Wall:
		volume.kind = "structure"
		volume.movable = false
	return volume
```

A prop that stands in a door volume shows amber, and its card says `DOOR: north exit`. `C` moves a locked prop out
by the least distance.

## Recipe 10: getting back to a spot (tickets and repro)

A ticket's `repro.json` stores the scene file, the camera and the target. That is enough for a hand-authored scene.
A game with rooms, seeds or save state needs more to get back to the same place. The ticket exporter asks the
adapter for it through an optional method and stores the answer as `adapter_repro`; the repro loader hands it back
on `--handwave-repro=<id>`. The method names and signatures for your version are in `--customize` (look for
`repro`). Keep the record small and plain JSON: a room id, a seed, a save slot.

The same loader takes a pin: the editor panel's `▶ In Game`, `handwave.py view-pin <id>` and the MCP tool
`handwave_view_pin` send the running game to the place a pin was made. Give the adapter `restore_repro` and the
game gets there; without it only the camera is posed, in whatever place the game is in.

```gdscript
func restore_repro(view: Dictionary, extra: Variant, doc: Dictionary) -> void:
	## Optional, and not in HandwaveAdapter: it is called only when the adapter has it, and awaited. `doc.scene`
	## is what scene_key() returned when the pin or the ticket was made; `extra` is a ticket's adapter_repro ({}
	## for a pin). Put the game there, and return when it stands: handwave.gd then holds its StageCam on the camera.
	var scene: Dictionary = doc.get("scene", {})
	var room := str(scene.get("room")) if scene.get("room") != null else ""  # the file holds null for a field with no value
	if room != "" and room != GameWorld.instance.room:
		await GameWorld.instance.enter_room(room)
```

- It may take one, two or three arguments: `(view)`, `(view, extra)`, `(view, extra, doc)`.
- Make it safe to call for a place the game is already in: a person presses `▶ In Game` on pin after pin.
- The game runs while the hook does (the StageCam is given back first), and is paused when it returns.
- Never write a save the player owns from here. Start what you need on a save of its own.

A game that builds its world at run time has an empty shell scene in the editor, so the panel's `View 3D` has
nothing to show for a pin there. Name a scene for each place, in the adapter:

```gdscript
const EDITOR_SCENES := {
	"Town/harbour": "res://levels/harbour_preview.tscn",  # a pin's scene.key
	"room:inn": "res://levels/rooms/inn.tscn",  # room:<a pin's scene.room>
}
```

The panel reads the constant as text and runs nothing: write it as one literal, with double-quoted keys and
`res://` paths. For a pin it tries `<scene key>#<room>`, `room:<room>`, `<scene key>` and `<host>`, then the
pin's own scene file. The same map can be `"editor_scenes"` in `res://handwave.manifest.json`, which has the
last word.

The `Scene Edits` tab uses the same map. `Focus` on a change of a place that a script builds opens the scene the
map names for the patch's scene key, or for the key's first part: `"Maze": "res://levels/maze_editor.tscn"`
serves `Maze/seed12` and every other seed. With no entry, `Focus` opens the builder line the change names.

## Recipe 11: a demo of your own

`--handwave-demo=<name>` runs a scripted demo. The core has a few; the adapter can add the game's own, which is
how you make a repeatable capture for a bug report or a check an agent can run:

```gdscript
func run_demo(hand: Node, demo: String) -> Dictionary:
	## {} = not mine. {"quit": code} ends the run. {"shot": true} goes on to the capture (--handwave-shot=<png>).
	if demo != "inn-lamps":
		return {}
	await GameWorld.instance.enter_room("inn")
	hand.open = true
	return {"shot": true}
```

## Verify

```sh
python3 addons/handwave_gd/cli/handwave.py --customize | head -30     # the map still prints
python3 addons/handwave_gd/cli/handwave.py --selftest                 # the CLI
godot --headless --path . -- --handwave-selfcheck                     # the runtime, with built-in fixtures
godot --headless --path . --quit-after 30 -- --handwave               # your adapter loads: no SCRIPT ERROR
```

Then play: `F2`, hover a prop and read its card. The scene key, the place, the category and the builder line should
all be in the game's own words. Pin one thing and run `handwave.py pins --open`: what the agent sees is what you
just taught it.

## Adding an extension point to the core

If a game needs to answer a question the adapter does not ask yet, that is a change to handwave.gd itself, not to
the game:

1. Add a method to `HandwaveAdapter` with a default that is right for an unknown game.
2. Tag it: `## @handwave:hook <name> — <what it is for, when to override>`.
3. Call it from the core through `HandwaveAdapter.active()`.
4. Add a line to the runtime selfcheck for the default.

The tag contract is in [AGENTS.md](../AGENTS.md).

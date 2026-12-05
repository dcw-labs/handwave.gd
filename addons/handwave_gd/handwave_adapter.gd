class_name HandwaveAdapter
extends RefCounted
## Handwave's seam to the game it runs in (v2). The core (addons/handwave_gd/) names no game class: everything it
## must ask the game goes through one of these methods, and each has a default that works in a scene it knows nothing
## about. A project puts its own subclass via ProjectSettings ("handwave/adapter/script"), res://handwave_adapter.gd,
## or res://tools/handwave_*/; it is loaded by path, so the core still compiles when no adapter exists.
## Core scripts reach the adapter in use with HandwaveAdapter.active().

const ROLE_KEEP := 0  # a frame that built the node
const ROLE_SKIP := 1  # a frame that says nothing (an engine helper, Handwave itself)
const ROLE_OUTER := 2  # a frame that only started the build (_ready): dropped from the end of a chain
const ASSET_WORDS := [  # categorize_asset's defaults: [category, words], the first group that matches wins
	["Lighting", ["lamp", "lantern", "candle", "torch", "chandelier", "sconce"]],
	["Containers", ["barrel", "crate", "chest", "box", "bag", "basket", "bucket", "pot", "sack"]],
	["Furniture", ["table", "chair", "stool", "bench", "bed", "shelf", "shelves", "cabinet", "desk", "bookcase"]],
	["Architecture", ["wall", "door", "window", "roof", "stair", "pillar", "beam", "railing", "floor", "arch"]],
]

const CATALOG := "res://addons/handwave_gd/handwave_catalog.gd"  # the zero-config scan, loaded by path: it names this class
const MODEL_EXT := ["tscn", "scn", "glb", "gltf", "fbx"]
const STRUCTURE_NAMES := ["architecture", "walls", "floors", "structure", "rooms"]  # a node under a parent named so is no prop to push about
const STRUCTURE_M := 4.0  # a footprint this long is a piece of the building
const PLAYER_GROUPS := [&"player", &"Player"]
const PLAYER_NAMES := ["player", "hero"]  # a CharacterBody3D or 2D with one of these in its name
const PLAYER_WALK := 4000  # nodes the look for a player walks
const PLAYER_RETRY_MS := 2000  # after no player was found, before the next look
const GROUND_REACH := 100.0  # m the look for the ground goes down
const GROUND_HEAD := 1.5  # m over the player's feet it starts from
const FLOOR_MIN := 1.5  # m: a collider this wide and this long (or wider) is ground; a narrower one is furniture
const IMAGE_EXT := ["png", "webp", "jpg", "jpeg", "svg"]
const ACTOR_WORDS := ["actor", "character", "char", "npc", "enemy", "enemies", "player", "hero", "mob", "monster", "creature", "unit"]
const ACTOR_MOST := 200  # entries fallback_actor_catalog() stops at
const SOLID_BODY := "_HandwaveSolid"  # the StaticBody3D default_set_solid() gives a prop that has no collider of its own
const SOLID_WAS := &"handwave_solid_was"  # on a node whose own shapes were turned off: [[shape's instance id, was disabled]]
const SOLID_MIN := 0.02  # m: the thinnest side a collider box gets

static var _base: HandwaveAdapter
static var _project: HandwaveAdapter
static var _current: HandwaveAdapter
static var _looked := false

var _player: WeakRef  # the player node last found
var _player_ms := -PLAYER_RETRY_MS  # when it was last looked for
var _floorish := {}  # a collider's instance id -> it is ground (wide), not furniture


static func active() -> HandwaveAdapter:
	## The adapter in use: the project's when it has one, else the defaults.
	if _current == null:
		_resolve()
		_current = _project if _project != null else _base
	return _current


static func use(root: Node) -> HandwaveAdapter:
	## Picks the adapter for the scene now running: the project's when it claims the scene, else the defaults.
	_resolve()
	_current = _project if _project != null and _project.matches_scene(root) else _base
	return _current


static func force(adapter: HandwaveAdapter) -> void:
	## A check puts its own adapter in use; null gives the choice back to active().
	_current = adapter


static func _find_project_adapter_path() -> String:
	## Discover project-local adapter without hardcoding any game name or path inside addons/handwave_gd/.
	if ProjectSettings.has_setting("handwave/adapter/script"):
		var configured := String(ProjectSettings.get_setting("handwave/adapter/script", "")).strip_edges()
		if configured != "" and ResourceLoader.exists(configured):
			return configured
	if ResourceLoader.exists("res://handwave_adapter.gd"):
		return "res://handwave_adapter.gd"
	var tools_dir := DirAccess.open("res://tools")
	if tools_dir != null:
		var dirs := tools_dir.get_directories()
		dirs.sort()
		for folder: String in dirs:
			if not folder.begins_with("handwave"):
				continue
			var base := "res://tools/" + folder
			if ResourceLoader.exists(base + "/adapter.gd"):
				return base + "/adapter.gd"
			var files := DirAccess.get_files_at(base)
			files.sort()
			for fname: String in files:
				if fname.ends_with("_handwave_adapter.gd") and ResourceLoader.exists(base + "/" + fname):
					return base + "/" + fname
	return ""


static func _resolve() -> void:
	if _looked:
		return
	_looked = true
	_base = (load("res://addons/handwave_gd/handwave_adapter.gd") as GDScript).new()
	var project_path := _find_project_adapter_path()
	if project_path != "" and ResourceLoader.exists(project_path):
		var script := load(project_path) as GDScript
		var made: Variant = script.new() if script != null and script.can_instantiate() else null
		if made is HandwaveAdapter:
			_project = made


# --- The eight methods of the v2 contract, and the picker's three (categorize_asset, actor_catalog, instantiate_actor)

## @handwave:hook matches_scene — override when one project holds several kinds of scene and this adapter knows only some: return false for the rest and the defaults take over.
func matches_scene(_root: Node) -> bool:
	## True when this adapter knows the running scene.
	return true


## @handwave:hook theme_overrides — override to give the HUD the game's own look: return {"CYAN": Color, "swatches": {...}, "font": Font, ...} (the keys are the @handwave:theme-token names).
func theme_overrides() -> Dictionary:
	## Tokens of HandwaveTheme to replace: {"CYAN": Color, "swatches": {...}, "font": Font, ...}.
	return {}


## @handwave:hook asset_roots — override to name the folders the + Prop and Swap lists scan; with none, a universal project can call fallback_asset_roots() here.
func asset_roots() -> PackedStringArray:
	## Folders the test bar's + Prop and Swap lists scan (two levels) for .tscn, .gltf and .glb.
	return PackedStringArray()


static func catalog() -> Dictionary:
	## The zero-config scan of the project (HandwaveCatalog.scan): {props, actors, info, scale}.
	return (load(CATALOG) as GDScript).call(&"scan")


## @handwave:hook fallback_assets — the zero-config prop list, used when asset_roots() names no folder: every prop scene and model of res:// (eight folders down), with levels, UI screens and bare particle effects left out. Override to add to it or to filter it; res://handwave.manifest.json does the same with no code.
func fallback_assets() -> PackedStringArray:
	return PackedStringArray(catalog().get("props", []))


## @handwave:hook fallback_asset_roots — the folders of the zero-config prop list (fallback_assets()); kept for an adapter that returns it from asset_roots().
func fallback_asset_roots() -> PackedStringArray:
	## The folder of each prop the zero-config scan found, each one once.
	var out := PackedStringArray()
	for path: String in fallback_assets():
		var dir := path.get_slice("#", 0).get_base_dir()
		if not (dir in out):
			out.append(dir)
	return out


static func has_assets(dir: String, extensions: Array) -> bool:
	## True when the folder itself holds a file with one of the extensions (an exported build's ".remap" counts).
	for file: String in DirAccess.get_files_at(dir):
		if file.trim_suffix(".remap").get_extension().to_lower() in extensions:
			return true
	return false


## @handwave:hook categorize_asset — override when the game's props follow its own naming: return the picker's category for an asset path.
func categorize_asset(asset_path: String) -> String:
	## The picker's category for a prop of asset_roots(), from its file name and its folder.
	var name := asset_path.get_file().get_basename()
	for group: Array in ASSET_WORDS:
		if has_word(name, group[1]):
			return group[0]
	for part: String in asset_path.get_base_dir().to_lower().split("/", false):
		if part.begins_with("prop"):
			return "Props"
	return "Other"


static func has_word(name: String, words: Array) -> bool:
	## True when a word of `name` (split at "_", "-", a space and each capital) is one of `words`, its plural, or ends
	## with it ("bookshelf" for "shelf"); a word of six letters or more may also sit anywhere in the name.
	var parts: PackedStringArray = []
	var part := ""
	for i in name.length():
		var ch := name[i]
		var upper := ch != ch.to_lower()
		if ch in ["_", "-", " "] or (upper and part != "" and part[-1] == part[-1].to_lower()):
			if part != "":
				parts.append(part.to_lower())
			part = ""
		if not (ch in ["_", "-", " "]):
			part += ch
	if part != "":
		parts.append(part.to_lower())
	var whole := name.to_lower()
	for word: String in words:
		var w := word.to_lower()
		if w.length() >= 6 and w in whole:
			return true
		for p: String in parts:
			if p == w or p == w + "s" or p.ends_with(w):
				return true
	return false


## @handwave:hook get_asset_tags — override to give an asset the game's own tags (its set, its biome, its tier) for the shelf's search and filter pills; they join the person's own tags and the words of the path.
func get_asset_tags(_res_path: String) -> PackedStringArray:
	return PackedStringArray()


## @handwave:hook actor_catalog — override to list the figures + Actor can place; with none, a universal project can return fallback_actor_catalog() here.
func actor_catalog() -> Array[Dictionary]:
	## The figures + Actor can place: {id, label, category, asset, kind ("hd2d" or "glb"), scale, facing}.
	return []


## @handwave:hook instantiate_actor — override to build an actor the game's own way (its rig, its shader); a universal project returns default_instantiate_actor(entry).
func instantiate_actor(_entry: Dictionary) -> Node3D:
	## A node for an entry of actor_catalog(), not yet in the tree. null: this game has no actors to place.
	return null


## @handwave:hook fallback_actor_catalog — call from actor_catalog() for a zero-config cast (scenes, models and images in folders named for actors); override to change what counts as an actor.
func fallback_actor_catalog() -> Array[Dictionary]:
	## Zero-config figures, for a project whose adapter has no catalog (HandwaveCatalog): each scene whose text shows
	## a body that walks, a skeleton, an animated sprite or a sprite sheet; each model whose name or folder says actor
	## (ACTOR_WORDS); each folder of frames (anim.json, or an idle image). Entries have the shape of actor_catalog(),
	## with kind "scene", "glb" or "sprite" (a Sprite3D); default_instantiate_actor() makes them. At most ACTOR_MOST.
	var out: Array[Dictionary] = []
	for entry: Variant in catalog().get("actors", []):
		if entry is Dictionary and out.size() < ACTOR_MOST:
			out.append(entry)
	return out


## @handwave:hook default_instantiate_actor — call from instantiate_actor() to spawn a .tscn, .glb, Sprite3D or Sprite2D from a catalog entry with no game code (static: it cannot be overridden).
static func default_instantiate_actor(entry: Dictionary) -> Node3D:
	## A node for a catalog entry, with no game code: a .tscn or .scn instanced, a .glb or .gltf loaded (imported, or
	## read from disk), an image as a Sprite3D that stands on its feet and turns to the camera (kind "sprite", "hd2d"
	## or none) or as a Sprite2D (kind "sprite2d"). A 2D scene or sprite comes inside a Node3D holder (meta
	## "handwave_2d"), since the return is a Node3D. The entry may hold "texture" (a Texture2D) in place of "asset",
	## "pixel_size" (0.01) and "scale". null when nothing can be made. Not yet in the tree.
	var asset := String(entry.get("asset", ""))
	var kind := String(entry.get("kind", ""))
	var ext := asset.get_extension().to_lower()
	var made: Node = null
	if ext in MODEL_EXT:
		if ResourceLoader.exists(asset):
			var packed := load(asset) as PackedScene
			made = packed.instantiate() if packed != null and packed.can_instantiate() else null
		elif ext in ["glb", "gltf"] and FileAccess.file_exists(asset):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_file(asset, state) == OK:
				made = doc.generate_scene(state)
	else:
		var tex := entry.get("texture") as Texture2D
		if tex == null and asset != "":
			if ResourceLoader.exists(asset):
				tex = load(asset) as Texture2D
			elif FileAccess.file_exists(asset):
				var img := Image.load_from_file(asset)
				tex = ImageTexture.create_from_image(img) if img != null else null
		if tex == null:
			return null
		if kind == "sprite2d":
			var flat := Sprite2D.new()
			flat.name = "Sprite"
			flat.texture = tex
			flat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			made = flat
		else:
			var card := Sprite3D.new()
			card.name = "Sprite"
			card.texture = tex
			card.pixel_size = float(entry.get("pixel_size", 0.01))
			card.offset = Vector2(0.0, tex.get_height() * 0.5)  # its feet at the node's origin
			card.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			made = card
	if made == null:
		return null
	var scale := float(entry.get("scale", 1.0))
	var out := made as Node3D
	var name := String(entry.get("id", entry.get("label", "")))
	if out == null or made is Sprite3D:  # a holder: the actor's own node, with the art under it
		out = Node3D.new()
		out.add_child(made)
		if not (made is Node3D):
			out.set_meta(&"handwave_2d", true)
	if name != "":
		out.name = name.validate_node_name()
	if not is_equal_approx(scale, 1.0) and scale > 0.0:
		if made is Node2D:
			(made as Node2D).scale *= scale
		elif made is Control:
			(made as Control).scale *= scale
		else:
			out.scale *= scale
	return out


## @handwave:hook detect_view — override when the game's world is in a viewport the default cannot find, or to add what it knows (the world's "kind", "host", "mode", bounds) to the view.
func detect_view(tree: SceneTree) -> Dictionary:
	## The view to work in: the deepest visible SubViewport with a current Camera3D (the last one in tree order when two
	## are as deep), else the root viewport. {viewport, cam, box (its container, or null), kind, host}. A subclass adds
	## what it knows (its world's kind, its host, bounds).
	var found := {"viewport": tree.root, "depth": -1}
	_scan_ports(tree.root, 0, found)
	if int(found.depth) < 0 and tree.root.get_camera_3d() == null:  # no 3D anywhere: a 2D game drawn in a SubViewport
		_scan_ports_2d(tree.root, 0, found)
	var port: Viewport = found.viewport
	var view := {"viewport": port, "cam": port.get_camera_3d(), "box": null, "kind": "scene", "host": tree.current_scene}
	if port is SubViewport and port.get_parent() is Control:
		view.box = port.get_parent()
	if port != tree.root:
		view.host = _viewport_host(port)
	return view


static func _viewport_host(port: Viewport) -> Node:
	## First spatial/canvas root inside a SubViewport, skipping a bare WorldEnvironment or Handwave helper.
	for c: Node in port.get_children():
		if String(c.name).begins_with("_Handwave"):
			continue
		if c is Node3D or c is Node2D or c is Control:
			return c
	return port.get_child(0) if port.get_child_count() > 0 else port


static func _scan_ports(n: Node, depth: int, found: Dictionary) -> void:
	for c: Node in n.get_children():
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c is SubViewport:
			var box := c.get_parent() as Control
			if box != null and box.is_visible_in_tree() and (c as SubViewport).get_camera_3d() != null and depth >= int(found.depth):
				found.viewport = c
				found.depth = depth
			_scan_ports(c, depth + 1, found)
		elif not (c is Node3D):  # a 3D world holds no viewport we look for: do not walk thousands of props
			_scan_ports(c, depth, found)


static func _scan_ports_2d(n: Node, depth: int, found: Dictionary) -> void:
	## As _scan_ports, for a SubViewport that holds a Camera2D (a pixel-perfect 2D game in a container).
	for c: Node in n.get_children():
		if c is CanvasItem and not (c as CanvasItem).visible:
			continue
		if c is SubViewport:
			var box := c.get_parent() as Control
			if box != null and box.is_visible_in_tree() and (c as SubViewport).get_camera_2d() != null and depth >= int(found.depth):
				found.viewport = c
				found.depth = depth
			_scan_ports_2d(c, depth + 1, found)
		elif not (c is Node3D):
			_scan_ports_2d(c, depth, found)


## @handwave:hook gather_extras — override to hand the picker nodes that are not VisualInstance3D children of the view (a proxy, a node in another viewport).
func gather_extras(_view: Dictionary) -> Array[Node3D]:
	## Nodes the picker must also test that are not VisualInstance3D children of the view's viewport.
	return []


## @handwave:hook describe_node — override to add the game's words to a 3D node's src: "label", "role", stats, any field a pin should carry.
func describe_node(_node: Node3D, base: Dictionary) -> Dictionary:
	## The node's src, with what the game knows on top: "label" (a friendly name), "role", and any other field.
	return base


## @handwave:hook describe_canvas_item — override to add the game's words to a Node2D's or a Control's src (a 2D enemy's name, a HUD widget's screen and role).
func describe_canvas_item(_node: CanvasItem, base: Dictionary) -> Dictionary:
	## describe_node, for a Node2D or a Control (a 2D game's sprite, a HUD widget): the src with what the game knows.
	return base


## @handwave:hook gather_spatial_volumes — override to give Layer V the volumes no mesh shows: doors, lanes, blockers.
func gather_spatial_volumes(_view: Dictionary) -> Array[Dictionary]:
	## Volumes for Layer V that no mesh shows: {name, kind ("door", "lane", "blocker"), at (Vector2, x and z), half
	## (Vector2), angle (rad, a Node3D's rotation.y), y0, y1, need (m, a lane's clear width)}.
	return []


## @handwave:hook probe_combat — override to tell the scrubber a fight (or any scene worth a replay) is running and who its actors are, 3D or 2D.
func probe_combat(_view: Dictionary) -> Dictionary:
	## The fight (or any scene worth a replay) now running: {active, actors (Array of Node, at most 32), phase, round,
	## turn, label}. Not active: the scrubber records only when it is armed with F3.
	return {"active": false, "actors": [], "phase": "", "round": 0, "turn": "", "label": ""}


## @handwave:hook describe_volume — override to tell Layer V what a subject is ("prop", "structure", "floor", ...), whether it is solid, whether it can move; {} leaves it out.
func describe_volume(node: Node3D, volume: Dictionary) -> Dictionary:
	## Layer V's volume for a subject, with what the game knows: its "kind" ("prop", "structure", "floor", "decal",
	## "mounted"), "solid" and "movable". {} leaves the subject out. Default: a subject under a parent named for the
	## building (STRUCTURE_NAMES), or with a footprint STRUCTURE_M long that the patch did not add, is a structure
	## and does not move.
	if not bool(volume.get("movable", false)) or String(volume.get("kind", "")) != "prop":
		return volume
	var half: Vector2 = volume.get("half", Vector2.ZERO)
	var fixed := maxf(half.x, half.y) * 2.0 >= STRUCTURE_M and not node.is_in_group(&"handwave_added")
	var up := node.get_parent()
	for i in 6:
		if up == null or fixed:
			break
		fixed = String(up.name).to_lower() in STRUCTURE_NAMES
		up = up.get_parent()
	if fixed:
		volume.kind = "structure"
		volume.movable = false
	return volume


## @handwave:hook behavior_schema — the fields the Behavior drawer ([4] Wire) shows for a node: override to add the game's own (a talk_id, a shop_id, a faction pill) or to give a kind of node its own set. Each is {key, label, type ("enum", "string", "bool", "float", "target": a string with the Pick button), options (an enum's), default, min, max (a float's)}, and may hold "roles" (the roles it shows for; none: all), "suggestions" (values offered as pills) and "detail" (true: under the Details toggle).
func behavior_schema(_subject: Node) -> Array[Dictionary]:
	## Default: role, id, event, target, once and note, then the fields res://handwave.manifest.json declares under
	## "behaviors" (one with a key the defaults have replaces it). What the drawer writes is the node's `behaviors`
	## in the patch; a field at its default is left out.
	return _laid_over("DEFAULT_SCHEMA", catalog().get("behaviors", []), "key")


## @handwave:hook wire_recipes — the Behavior drawer's one-click wires for a node: override to add the game's own ("Open a door when I interact") or to drop one. Each is {id, label, behaviors (the fields a click writes: role and event), pick ("a door": what the person is asked to click), target_class (an engine class the target must be; none: any node), preview and refuse (the line shown over a node that can take the action and over one that cannot; {target} is that node's name)}. The drawer shows a recipe on a node with no action and no target, a "trigger" one on a volume only, and lit only when some node of the scene can take its action (action_compatible). One click on a node that can then writes role, action and target as one undo step.
func wire_recipes(_subject: Node) -> Array[Dictionary]:
	## Default: Zones.WIRE_RECIPES (Switch a light when I enter), then the ones res://handwave.manifest.json declares
	## under "wire_recipes" (one with an id the defaults have replaces it).
	return _laid_over("WIRE_RECIPES", catalog().get("wire_recipes", []), "id")


static func _laid_over(constant: String, extras: Variant, key: String) -> Array[Dictionary]:
	## A list of Zones' own (a constant's rows, copied), with a project's rows laid over it: one whose `key` a row has
	## replaces that row, any other is one more.
	var out: Array[Dictionary] = []
	for row: Dictionary in (load("res://addons/handwave_gd/handwave_zones.gd") as GDScript).get_script_constant_map().get(constant, []):
		out.append(row.duplicate(true))
	for extra: Variant in extras if extras is Array else []:
		if not (extra is Dictionary) or String((extra as Dictionary).get(key, "")) == "":
			continue
		var at := -1
		for i in out.size():
			if out[i].get(key) == (extra as Dictionary)[key]:
				at = i
		if at >= 0:
			out[at] = extra
		else:
			out.append(extra)
	return out


## @handwave:hook test_behavior — the Behavior drawer's Try action pill: override to fire the locked node's behaviour for real in the running game (turn the light off, open the door, start the talk) and return one line that says what was seen to happen ("Lantern turned off"). `target` is the overlay's locked target ({subject, node, key, src, ...}) with `target_node`: the node its behaviour's target names (null: none); `behaviors` its fields as the drawer shows them (the action is `event`). The overlay sends a pulse along the node's wire or path and shows the line you return, whatever it is.
func test_behavior(_target: Dictionary, behaviors: Dictionary) -> String:
	## Default: nothing in the game is touched. The line is the behaviour as one sentence: When -> Action -> Target.
	return String((load("res://addons/handwave_gd/handwave_zones.gd") as GDScript).call(&"sentence", behaviors))


## @handwave:hook supported_actions — the actions a node can take in this game, as a behaviour's action names them (["turn_off", "turn_on", "toggle"] for a light, ["open", "close"] for a door, [] for a table): override to say what the game's own code runs. The Behavior drawer marks a wire's target green only when its action is one of these.
func supported_actions(node: Node) -> Array[String]:
	## Default, for a game this knows nothing of: what the node's meta `handwave_actions` lists, and each common verb
	## (Zones.VERBS) the node has a method for. A light has neither: its wire is metadata until an adapter says more.
	var out: Array[String] = []
	if node == null or not is_instance_valid(node):
		return out
	var own: Variant = node.get_meta(&"handwave_actions", [])
	for a: Variant in own if own is Array else []:
		out.append(String(a))
	for verb: String in (load("res://addons/handwave_gd/handwave_zones.gd") as GDScript).get_script_constant_map().get("VERBS", []):
		if node.has_method(verb) and not (verb in out):
			out.append(verb)
	return out


## @handwave:hook action_compatible — whether a node can take an action: {ok, status ("compatible", "metadata_only": the node is there and nothing in the game runs that action on it, "missing": no node), reason (one line for the drawer and `handwave.py wires`)}. Override for a rule supported_actions() cannot say (an action that needs a key, a node that is busy).
func action_compatible(action: String, node: Node) -> Dictionary:
	## Default: no action is nothing to refuse; else the action is one of supported_actions(node).
	if node == null or not is_instance_valid(node):
		return {"ok": false, "status": "missing", "reason": "no such node"}
	if action == "" or action in supported_actions(node):
		return {"ok": true, "status": "compatible", "reason": ""}
	return {"ok": false, "status": "metadata_only", "reason": "%s has no '%s' action" % [node.name, action]}


# --- Replay: what a frame holds for one actor, and the game's own state round a freeze

## @handwave:hook actor_label — override to name an actor on the Replay strip and in a pin (a unit's display name, not its node name).
func actor_label(node: Node) -> String:
	## What an actor is called on the Replay strip and in a pin.
	return String(node.name)


## @handwave:hook combat_phase — override to name the fight's phase on each recorded frame; return a String the game already holds.
func combat_phase(_view: Dictionary) -> String:
	## The fight's phase now ("her turn", "foes' turn"). Called each recorded frame: return a String the game holds.
	return ""


## @handwave:hook combat_round — override to give the fight's round number on each recorded frame.
func combat_round(_view: Dictionary) -> int:
	return 0


## @handwave:hook actor_state — override to name an actor's animation state on each recorded frame ("hurt", "idle"); return a String the game already holds.
func actor_state(_node: Node) -> String:
	## The actor's animation state now ("hurt", "idle"). It is called each recorded frame: return a String the game
	## already holds, do not build one.
	return ""


## @handwave:hook capture_combat — override to snapshot game state at a replay freeze (timers, turn queues) that restore_combat() puts back.
func capture_combat(_view: Dictionary) -> Dictionary:
	## Game state to put back when the scrubber lets go (called once, at the freeze).
	return {}


## @handwave:hook restore_combat — override with capture_combat(): put the game's state back when the scrubber lets go.
func restore_combat(_view: Dictionary, _snapshot: Dictionary) -> void:
	pass


# --- Where files go

## @handwave:hook out_dir — override only when annotations.json and handwave_patch.json must live somewhere the flags, env and ProjectSettings cannot say.
func out_dir() -> String:
	## Folder of annotations.json and handwave_patch.json. Override order:
	## --handwave-out= / --stagehand-out= -> $HANDWAVE_OUT / $STAGEHAND_OUT -> ProjectSettings "handwave/output/dir", then
	## "handwave/out_dir" (`[handwave] out_dir`, which `handwave.py init --out-dir` writes) -> res://.handwave (or
	## user://handwave in exported builds). cli/patch.py and editor/bridge.gd read the two settings in the same order.
	var env := OS.get_environment("HANDWAVE_OUT")
	if env == "":
		env = OS.get_environment("STAGEHAND_OUT")
	if env != "":
		return env.trim_suffix("/")
	for key: String in ["handwave/output/dir", "handwave/out_dir"]:
		var configured := String(ProjectSettings.get_setting(key, "")).strip_edges()
		if configured != "":  # a plain folder name is inside the project, as the CLI reads it
			return ProjectSettings.globalize_path(configured if configured.contains("://") or configured.is_absolute_path() else "res://" + configured).trim_suffix("/")
	if not OS.has_feature("template"):
		return ProjectSettings.globalize_path("res://.handwave")
	return OS.get_user_data_dir().path_join("handwave")


## @handwave:hook export_dir — the folder Export playtest writes its .zip into; override to send it somewhere a tester's build can reach better (a shared drive, the game's own folder).
func export_dir() -> String:
	## $HANDWAVE_EXPORT, else the Desktop, else Documents, else the handwave folder itself.
	if OS.get_environment("HANDWAVE_EXPORT") != "":
		return OS.get_environment("HANDWAVE_EXPORT").trim_suffix("/")
	for where: int in [OS.SYSTEM_DIR_DESKTOP, OS.SYSTEM_DIR_DOCUMENTS]:
		var folder := OS.get_system_dir(where)
		if folder != "" and DirAccess.dir_exists_absolute(folder):
			return folder
	return out_dir()


# --- What a node is

## @handwave:hook frame_role — override to tell provenance which script frames built a node (ROLE_KEEP), which say nothing (ROLE_SKIP) and which only started the build (ROLE_OUTER).
func frame_role(file: String, fn: String) -> int:
	## One script stack frame, when a node is added: did this line build it? `file` is a res:// path.
	if file.begins_with("res://addons/handwave_gd") or file.begins_with("res://addons/") or file.begins_with("res://tools/handwave") or file.begins_with("res://tools/stagehand"):
		return ROLE_SKIP
	return ROLE_OUTER if fn in ["_ready", "_init", "_enter_tree", "_process", "_physics_process"] else ROLE_KEEP


## @handwave:hook categorize — override to name a 3D node better than its class does: return any of {cat, id, asset}.
func categorize(_node: Node3D) -> Dictionary:
	## {cat, id, asset}, any of them, for a node the game can name better than its class does. {}: the defaults.
	return {}


## @handwave:hook place_of — override to say where a node is in the game's words (a room, a district) instead of the host's first-level child.
func place_of(n: Node3D, view: Dictionary) -> String:
	## Where the node is, in the game's words. Default: the first-level child of the host it is under.
	var host: Node = view.get("host")
	var at: Node = n
	while at != null and at.get_parent() != host:
		at = at.get_parent()
	return String(at.name).to_lower() if at != null and at.get_child_count() > 0 else ""


## @handwave:hook place_is_live — override to return true where a node's place changes while it lives (a streamed or seeded world).
func place_is_live(_view: Dictionary) -> bool:
	## True where a node's place can change while it lives (it is then worked out again, over a bake's).
	return false


## @handwave:hook key_scope — override to prefix the keys of a seeded or generated level, so they are not kept as if they were stable.
func key_scope(_view: Dictionary) -> String:
	## A prefix for keys made in this view ("d3s1112" in a seeded level), or "".
	return ""


## @handwave:hook scene_key — override to key pins and patches by the game's own idea of a scene (a room, a seed, a depth), not just the host's name.
func scene_key(view: Dictionary) -> Dictionary:
	## The scene a pin or a patch is for: {key, host, file, place, district, room, seed, depth}.
	var out := {"key": "", "host": "", "file": "", "place": "", "district": null, "room": null, "seed": null, "depth": null}
	var port := view.get("viewport") as Viewport
	var tree: SceneTree = port.get_tree() if port != null else null
	out.file = tree.current_scene.scene_file_path if tree != null and tree.current_scene != null else ""
	var host: Node = view.get("host")
	out.host = _host_label(host)
	out.key = out.host
	return out


static func _host_label(host: Node) -> String:
	## Stable host identifier: unwraps auto-generated "@Class@NNNN" names via the host's script or class name.
	if host == null:
		return ""
	var raw := String(host.name)
	if not raw.begins_with("@"):
		return raw
	var scr := host.get_script() as Script
	if scr != null:
		var global := String(scr.get_global_name())
		if global != "":
			return global
		if scr.resource_path != "":
			return scr.resource_path.get_file().get_basename().to_pascal_case()
	var body := raw.trim_prefix("@")
	var at := body.find("@")
	return body.substr(0, at) if at > 0 else body


## @handwave:hook refine_hit — override when a mesh hit can be named better (a welded mesh's piece): set hit.kind, hit.index, hit.of, hit.note.
func refine_hit(_hit: Dictionary, _node: Node3D) -> void:
	## A mesh hit the game can say more about: set hit.kind, hit.index, hit.of, hit.note.
	pass


## @handwave:hook can_edit — override to lock a target the gizmo must not move: return the reason, or "".
func can_edit(_target: Dictionary) -> String:
	## Why the locked target cannot be moved, or "".
	return ""


## @handwave:hook new_prop_scale — override when the game's props are not at 1:1: the size a prop from the + Prop list starts at.
func new_prop_scale(_asset: String) -> float:
	## The size a prop from the + Prop list starts at.
	return 1.0


# --- The ground and the walk

## @handwave:hook ground_height — override when the walkable ground is not a mesh in group "floor_step" (a heightmap, a nav grid): return its height at x, z.
func ground_height(view: Dictionary, x: float, z: float, fallback: float) -> float:
	## The walkable ground's height. Default, in this order: the top of a visible mesh in group "floor_step" over the
	## point; else the first ground a ray finds going down from head height (the player's feet + GROUND_HEAD, or the
	## camera): a collider that is wide enough to be ground (a floor body, a GridMap, a CSG shape with collision), or
	## one of the view's wide flat meshes ("floors", which the overlay lists); a body that moves and a narrow collider
	## (a table, a crate) are passed through. Else `fallback`.
	var best := fallback
	var port := view.get("viewport") as Viewport
	if port == null or not port.is_inside_tree():
		return best
	var found := false
	for n: Node in port.get_tree().get_nodes_in_group(&"floor_step"):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var box := mi.global_transform * mi.mesh.get_aabb()
		if x >= box.position.x and x <= box.end.x and z >= box.position.z and z <= box.end.z:
			best = maxf(best, box.end.y) if found else box.end.y
			found = true
	if found:
		return best
	var top := ground_top(view)
	var world := port.find_world_3d()
	var space := world.direct_space_state if world != null else null
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, top - GROUND_REACH, z))
		var skip: Array[RID] = []
		for i in 8:
			query.exclude = skip
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			if is_ground(hit.get("collider")):
				best = (hit.position as Vector3).y
				found = true
				break
			skip.append(hit.rid)
	for raw: Variant in view.get("floors", []):
		var slab: AABB = raw
		if x >= slab.position.x and x <= slab.end.x and z >= slab.position.z and z <= slab.end.z and slab.end.y <= top + 0.01 and (not found or slab.end.y > best):
			best = slab.end.y
			found = true
	return best


## @handwave:hook ground_top — the height the default look for the ground starts from; override when head height over the player (or the camera) is the wrong place to start, for example in a game seen from above a roof.
func ground_top(view: Dictionary) -> float:
	## The height the default look for the ground starts from: head height over the player, else the camera's.
	var who := find_player(view) as Node3D
	if who != null:
		return who.global_position.y + GROUND_HEAD
	var cam := view.get("cam") as Camera3D
	return cam.global_position.y if cam != null and is_instance_valid(cam) else GROUND_REACH * 0.5


## @handwave:hook is_ground — whether a collider the default ground ray met is ground or furniture; override when the game tells its floors another way (a group, a collision layer).
func is_ground(collider: Variant) -> bool:
	## A collider a thing can stand on as the floor: not a body that moves, not ours, and FLOOR_MIN wide and long (a
	## box shape's size, a CSG shape's or the mesh it wraps's box). A shape with no simple size (a trimesh with no
	## mesh beside it, a height map, a GridMap) counts as ground.
	var node := collider as Node3D
	if node == null or node is CharacterBody3D or node is RigidBody3D or node.is_in_group(&"handwave"):
		return false
	var id := node.get_instance_id()
	if not _floorish.has(id):
		if _floorish.size() > 2000:
			_floorish.clear()
		var size := Vector3.INF
		if node is VisualInstance3D:  # a CSG shape with collision
			size = ((node as VisualInstance3D).global_transform * (node as VisualInstance3D).get_aabb()).size
		elif node.get_parent() is MeshInstance3D and (node.get_parent() as MeshInstance3D).mesh != null:  # the body a mesh was given
			var owner := node.get_parent() as MeshInstance3D
			size = (owner.global_transform * owner.mesh.get_aabb()).size
		elif node is CollisionObject3D:
			var box := AABB()
			var any := false
			for c: Node in node.get_children():
				var shape := (c as CollisionShape3D).shape if c is CollisionShape3D else null
				if shape is BoxShape3D:
					var part := (c as CollisionShape3D).global_transform * AABB(-(shape as BoxShape3D).size * 0.5, (shape as BoxShape3D).size)
					box = part if not any else box.merge(part)
					any = true
				elif shape != null:
					any = false
					break
			if any:
				size = box.size
		_floorish[id] = size.x >= FLOOR_MIN and size.z >= FLOOR_MIN
	return _floorish[id]


## @handwave:hook ground_base — override to start a bare-floor pick from the player's feet rather than y = 0.
func ground_base(_view: Dictionary) -> float:
	## The height a bare-floor pick starts from (the player's feet, where the game has one).
	return 0.0


## @handwave:hook player_position — override to return the player's world position (Vector3), so the heat map and the walk start there.
func player_position(view: Dictionary) -> Variant:
	## The player's world position (Vector3), or null. Default: find_player()'s node; a 2D one gives (x, y, 0).
	var who := find_player(view)
	if who is Node3D:
		return (who as Node3D).global_position
	if who is Node2D:
		return Vector3((who as Node2D).global_position.x, (who as Node2D).global_position.y, 0.0)
	return null


## @handwave:hook find_player — the player's node for the defaults of player_position() and ground_top(); override when the player is found another way (a singleton, another group).
func find_player(view: Dictionary) -> Node:
	## The player's node, with no game code: the first node in group "player" or "Player", else a CharacterBody3D or
	## CharacterBody2D of the running scene with "player" or "hero" in its name. Kept once found; after a miss the
	## scene is looked at again PLAYER_RETRY_MS later, PLAYER_WALK nodes at most.
	var kept: Variant = _player.get_ref() if _player != null else null
	if kept is Node and (kept as Node).is_inside_tree():
		return kept
	var port := view.get("viewport") as Viewport
	var now := Time.get_ticks_msec()
	if port == null or not port.is_inside_tree() or now - _player_ms < PLAYER_RETRY_MS:
		return null
	_player_ms = now
	var tree := port.get_tree()
	var who: Node = null
	for group: StringName in PLAYER_GROUPS:
		if who == null:
			who = tree.get_first_node_in_group(group)
	if who == null and tree.current_scene != null:
		var queue: Array[Node] = [tree.current_scene]
		var seen := 0
		while not queue.is_empty() and seen < PLAYER_WALK and who == null:
			var n: Node = queue.pop_back()
			seen += 1
			if (n is CharacterBody3D or n is CharacterBody2D) and PLAYER_NAMES.any(func(word: String) -> bool: return word in String(n.name).to_lower()):
				who = n
			queue.append_array(n.get_children())
	_player = weakref(who) if who != null else null
	return who


## @handwave:hook is_blocker — override when props and blockers are not scene instances or in group "blocker": true keeps a node out of the floor.
func is_blocker(n: Node, host: Node) -> bool:
	## The node is a prop, a blocker or a figure (or inside one): not floor.
	while n != null and n != host:
		if n.scene_file_path != "" or n.is_in_group(&"blocker"):
			return true
		n = n.get_parent()
	return false


## @handwave:hook walk_cells — override to hand the light heat map the game's own walkable grid (Array[Vector3]); null keeps the picker's flood fill.
func walk_cells(_view: Dictionary, _around: Vector3, _step: float, _half: Vector2) -> Variant:
	## Grid points on walkable ground by the game's own rules (Array[Vector3]), or null for the picker's flood fill.
	return null


# --- Light

## @handwave:hook sprite_shaders — override to tell the light meter how the game's sprite shaders bend the normal: path -> [up share, backlight, tag].
func sprite_shaders() -> Dictionary:
	## A sprite shader's path -> [share of the normal that is straight up, backlight, tag].
	return {}


## @handwave:hook measure_light — override when the game lights its world itself (a baked or custom lighter): return a whole reading in the meter's shape, or {}.
func measure_light(_view: Dictionary, _at: Vector3, _target: Dictionary) -> Dictionary:
	## A whole light reading from the game's own lighter (the shape of the meter's measure()), or {} for the meter.
	return {}


# --- Edits, reload, freeze, HUD

## @handwave:hook is_solid — whether a node blocks the walk now (the card's Solid pill reads it, and the patch keeps it as the value to give back); override together with set_solid when the game's walkers do not use physics bodies.
func is_solid(node: Node) -> bool:
	## Default: the node has the collider default_set_solid() made, or a physics body at or under it with a shape
	## that is not disabled.
	return default_is_solid(node)


## @handwave:hook set_solid — makes a node block the walk, or lets it be walked through (the patch's `solid`, the card's Solid pill, `handwave.py set ... --solid`); override when the game's walkers read something else than physics bodies (a "blocker" group, a table of footprints): put the node in, or take it out, there. It is called only when is_solid() gives the other answer, and again with the first answer when the entry goes.
func set_solid(node: Node, solid: bool) -> void:
	## Default (default_set_solid): a node with physics shapes of its own has them disabled or given back as they
	## were; a node with none gets, or loses, a StaticBody3D named "_HandwaveSolid" with one box the size of its
	## meshes. A game that overrides this and also uses physics calls default_set_solid(node, solid) first.
	default_set_solid(node, solid)


static func default_is_solid(node: Node) -> bool:
	return node != null and (node.has_node(SOLID_BODY) or solid_shapes(node).any(func(s: CollisionShape3D) -> bool: return not s.disabled))


static func default_set_solid(node: Node, solid: bool) -> void:
	var n := node as Node3D
	if n == null or n is Light3D or n is Area3D or n is Marker3D:
		return
	var shapes := solid_shapes(n)
	if not shapes.is_empty():  # the node's own colliders: turned off and given back, never replaced
		if not solid:
			if not n.has_meta(SOLID_WAS):
				n.set_meta(SOLID_WAS, shapes.map(func(s: CollisionShape3D) -> Array: return [s.get_instance_id(), s.disabled]))
			for s: CollisionShape3D in shapes:
				s.disabled = true
			return
		for row: Array in n.get_meta(SOLID_WAS, []):
			var s := instance_from_id(int(row[0])) as CollisionShape3D
			if s != null and is_instance_valid(s):
				s.disabled = bool(row[1])
		n.remove_meta(SOLID_WAS)
		if not shapes.any(func(s: CollisionShape3D) -> bool: return not s.disabled):  # each was off as built: on now
			for s: CollisionShape3D in shapes:
				s.disabled = false
		return
	var mine := n.get_node_or_null(SOLID_BODY)
	if not solid:
		if mine != null:
			n.remove_child(mine)
			mine.queue_free()
		return
	var box := solid_box(n)
	if mine != null or not box.has_volume() and box.size == Vector3.ZERO:
		return  # it has ours already, or nothing to wrap
	var body := StaticBody3D.new()
	body.name = SOLID_BODY
	body.add_to_group(&"handwave")  # ours: never picked, never a footprint of its own
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = box.size.max(Vector3.ONE * SOLID_MIN)
	shape.shape = form
	shape.position = box.get_center()
	body.add_child(shape)
	n.add_child(body)


static func solid_shapes(node: Node, out: Array = []) -> Array:
	## Every CollisionShape3D of a physics body at or under the node (a trigger Area3D's shapes are not solid), ours
	## left out.
	for c: Node in node.get_children():
		if String(c.name) == SOLID_BODY:
			continue
		if c is CollisionShape3D and node is PhysicsBody3D:
			out.append(c)
		solid_shapes(c, out)
	return out


static func solid_box(node: Node3D) -> AABB:
	## The box of every mesh, sprite and batch at or under the node, in the node's own space (its scale is not in
	## it): what default_set_solid() wraps, and what the patch keeps as `solid_box` for `promote`.
	var acc := [AABB(), false]
	_solid_box(node, Transform3D.IDENTITY, acc)
	return acc[0]


static func _solid_box(n: Node, to: Transform3D, acc: Array) -> void:
	if n is GeometryInstance3D and not n.is_in_group(&"handwave"):
		var box := (n as GeometryInstance3D).get_aabb()
		for i in 8:
			var p := to * box.get_endpoint(i)
			acc[0] = AABB(p, Vector3.ZERO) if not acc[1] else (acc[0] as AABB).expand(p)
			acc[1] = true
	for c: Node in n.get_children():
		if not c.is_in_group(&"handwave"):
			_solid_box(c, to * (c as Node3D).transform if c is Node3D else to, acc)


## @handwave:hook add_parent — override to choose where a node the patch adds lives (a props layer, not the host).
func add_parent(view: Dictionary) -> Node3D:
	## Where a node the patch adds lives.
	return view.get("host") as Node3D


## @handwave:hook reload_extra — override to re-read the game's own resources from disk before Shift+F5 reloads the scene.
func reload_extra() -> void:
	## Shift+F5: resources to read again from disk before the scene reloads.
	pass


## @handwave:hook freeze_gameplay — override to stop the game reading keys while a note is typed without pausing the tree; return true when handled.
func freeze_gameplay(_view: Dictionary, _on: bool) -> bool:
	## A note has the keys: stop the game from reading them. True when handled; false: Handwave pauses the tree.
	return false


## @handwave:hook hud_obstacles — override to give the rects of the game's own HUD that Handwave cannot see (drawn in code, or in a SubViewport), top or bottom, so its strip, bar and card lay out round them. A CanvasLayer's Controls are found without it.
func hud_obstacles(_view: Dictionary, _tree: SceneTree) -> Array[Rect2]:
	## More of the game's own HUD, in window pixels, for Handwave's panels to keep clear of.
	return []


## @handwave:hook keeps_click — whether a mouse click at a window point stays the game's while F2 is open: true, and Handwave picks nothing there, so the game's own button under the pointer is pressed. Override for a HUD button that must work with the overlay up (a tutorial's Skip, a pause menu). In StageCam the game is held: give that button PROCESS_MODE_ALWAYS.
func keeps_click(_view: Dictionary, _screen: Vector2) -> bool:
	## Default: no click is kept. While F2 is open the pointer is Handwave's, over the game's HUD too.
	return false


## @handwave:hook hold_director — override when a cutscene or director runs with PROCESS_MODE_ALWAYS while the tree is paused; called with true on StageCam or Freeze and false when both release.
func hold_director(_view: Dictionary, _on: bool) -> void:
	## Freeze or release a PROCESS_MODE_ALWAYS director alongside StageCam or Scrubber.
	pass


## @handwave:hook director_live — override to return true when a PROCESS_MODE_ALWAYS director is actively advancing while the tree is paused, so Scrubber keeps recording its frames.
func director_live(_view: Dictionary) -> bool:
	## True while a director advances under a paused tree and Scrubber should record it.
	return false


## @handwave:hook capture_frame — override to snapshot extra per-frame state (cutscene clocks, shader offsets, 3D rig animation times) into the 120-frame scrubber ring.
func capture_frame(_view: Dictionary) -> Variant:
	## Extra per-frame snapshot kept in the scrubber ring; null stores nothing.
	return null


## @handwave:hook apply_frame — override to restore a snapshot returned by capture_frame() when scrubbing, playing back, or releasing F3.
func apply_frame(_view: Dictionary, _data: Variant) -> void:
	## Restore an extra per-frame snapshot recorded by capture_frame().
	pass


## @handwave:hook selfcheck — override to add the project's own checks to --handwave-selfcheck, run after the core's on real frames with this adapter in use: return one [what, passed, got] for each. May await.
func selfcheck(_hand: Node) -> Array:
	return []


## @handwave:hook run_demo — override to add the project's own --handwave-demo=<name> runs; {} means not mine.
func run_demo(_hand: Node, _demo: String) -> Dictionary:
	## --stagehand-demo=<name>: the project's own demo. {} = not mine; {"quit": code} ends the run; {"shot": true} goes
	## on to the screenshot. May await.
	return {}

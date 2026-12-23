extends RefCounted
## Handwave's provenance: what a node is and which line of a builder put it there. One Dictionary in meta "src":
## {at, fn, cat, id, asset, place, key}. `at` and `fn` come from the script stack inside SceneTree.node_added (probed on
## 4.7.2: the builder's frames are there, innermost first); a baked scene carries what its bake wrote. asset, place and
## key are worked out when a node is first seen. The key, <cat>:<id>@<x>,<y>,<z>, is the handle a pin and a patch share.

## Which frames count as builders, the categories and the places are the game's: HandwaveAdapter (frame_role,
## categorize, place_of, scene_key). index() and call_site() are also called by the bakes: a public contract.

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")

const CHAIN := 4  # frames kept, innermost last
const ADDED := &"handwave_added"  # nodes a patch made
const CANVAS_MOST := 4000  # nodes index_canvas() walks

static var _armed := false


## @handwave:sensor arm — starts the call-site capture on SceneTree.node_added (3D, 2D and UI nodes); which nodes are worth a capture is decided in _on_node_added() and wants_canvas().
static func arm(tree: SceneTree) -> void:
	## Capture call sites from now on. Costs one stack capture a node added (a 3D visual or scene, a visible 2D or UI
	## node built in code or instanced); only a debug build has the stack.
	if _armed or not OS.is_debug_build():
		return
	_armed = true
	tree.node_added.connect(_on_node_added)


static func _on_node_added(n: Node) -> void:
	if n.has_meta(&"src"):
		return
	if n is Node3D:
		if not (n is VisualInstance3D) and n.scene_file_path == "":
			return
	elif n is CanvasItem:
		if not wants_canvas(n):
			return
	else:
		return
	var chain := call_site()
	if chain.is_empty():
		return
	n.set_meta(&"src", {"at": chain[0], "fn": chain[1]})


static func wants_canvas(n: CanvasItem) -> bool:
	## A Node2D or a Control worth a call site: it shows, it is not Handwave's, and it is a scene instance's root or
	## was built in code. A node that came inside a packed scene (it has an owner) is left out: its instance's root
	## carries the line, so a screen of widgets costs one capture, not hundreds.
	if not n.visible or (n.scene_file_path == "" and n.owner != null):
		return false
	var up: Node = n
	while up != null:  # Handwave's HUD builds lists of rows: none of them is the game's
		if Pick.is_own(up):
			return false
		up = up.get_parent()
	return true


## @handwave:sensor call_site — the builder's script line for a node being added ("file.gd:120<88", fn); which frames count is HandwaveAdapter.frame_role.
static func call_site(skip := 0) -> Array:
	## ["builder.gd:2795<1322<470", "_place_lamp"] for the builder frames on the stack now, or []. `skip` drops that many
	## of the innermost builder frames (a bake's own tagging helper).
	var adapter := Adapter.active()
	var frames: Array = []  # [file, line, function, role], innermost first
	for trace: ScriptBacktrace in Engine.capture_script_backtraces(false):
		for i in trace.get_frame_count():
			var role := adapter.frame_role(trace.get_frame_file(i), trace.get_frame_function(i))
			if role != Adapter.ROLE_SKIP:
				frames.append([trace.get_frame_file(i).get_file(), trace.get_frame_line(i), trace.get_frame_function(i), role])
	frames = frames.slice(skip)
	while frames.size() > 1 and int(frames[-1][3]) == Adapter.ROLE_OUTER:
		frames.pop_back()
	if frames.is_empty():
		return []
	frames = frames.slice(0, CHAIN)
	frames.reverse()
	var at := "%s:%d" % [frames[0][0], frames[0][1]]
	var file: String = frames[0][0]
	for i in range(1, frames.size()):
		at += "<%d" % frames[i][1] if frames[i][0] == file else "<%s:%d" % [frames[i][0], frames[i][1]]
		file = frames[i][0]
	return [at, String(frames[0][2])]


## @handwave:sensor subject — the 3D thing a hit node belongs to (its prop, its tagged parent); subject_of() does the same for 2D and UI.
static func subject(n: Node3D, view: Dictionary) -> Node3D:
	## The thing a hit node belongs to: the outermost scene instance it is inside (a prop), else the nearest parent a bake
	## tagged (an NPC over its Sprite), else the node itself. Never the host or the scene's root.
	var stop: Node = view.host
	var scene: Node = n.get_tree().current_scene if n.is_inside_tree() else null
	if scene != null and scene.is_ancestor_of(stop):  # the host is inside the scene (a world inside a shell scene): the host is the limit
		scene = null
	var prop: Node3D = null
	var tagged: Node3D = null
	var up: Node = n
	while up != null and up != stop and up != scene and not (up is Viewport):
		if up is Node3D:
			if up.scene_file_path != "" or up.is_in_group(ADDED):
				prop = up
			elif tagged == null and up != n and up.has_meta(&"src") and (up.get_meta(&"src") as Dictionary).has("cat"):
				tagged = up
		up = up.get_parent()
	if prop != null:
		return prop
	if tagged != null and not (n is Light3D):
		return tagged
	return n


static func subject_of(n: Node, view: Dictionary) -> Node:
	## subject(), for any node: a Node3D's as before; a Node2D's or a Control's is the nearest scene instance it is
	## inside (Pick.canvas_subject), else the node itself.
	if n is Node3D:
		return subject(n, view)
	return Pick.canvas_subject(n, view.get("host"))


## @handwave:sensor describe — a node's full src {at, fn, cat, id, asset, place, key} for Node3D, Node2D and Control; the game adds fields in HandwaveAdapter.describe_node and describe_canvas_item, categories in _cat_of() and _cat_of_canvas().
static func describe(n: Node, view: Dictionary) -> Dictionary:
	## The node's full src, written back to its meta. The key is made once, from where the node stands when first seen.
	## A Node3D, a Node2D or a Control: a canvas node's key holds its 2D position (x, y, 0), and the game adds to it in
	## HandwaveAdapter.describe_canvas_item (a Node3D's in describe_node).
	var adapter := Adapter.active()
	var n3 := n as Node3D
	var src: Dictionary = (n.get_meta(&"src") as Dictionary).duplicate() if n.has_meta(&"src") else {}
	var known: Dictionary = adapter.categorize(n3) if n3 != null and not (src.has("cat") and src.has("id") and src.has("asset")) else {}
	if not src.has("cat"):
		src.cat = String(known.get("cat", _cat_of(n)))
	if not src.has("id"):
		src.id = String(known["id"]) if known.has("id") else _id_of(n, String(src.cat))
	if not src.has("asset"):
		src.asset = String(known["asset"]) if known.has("asset") else asset_of(n)
	if not src.has("place") or adapter.place_is_live(view):  # a baked node keeps the place its bake wrote
		src.place = adapter.place_of(n3, view) if n3 != null else _place_of_canvas(n, view)
	if not src.has("key"):
		src.key = key_for(String(src.cat), String(src.id), position_of(n))
		var scope := adapter.key_scope(view)  # a seeded level: a key there is for looking, not for keeping
		if scope != "":
			src.key = "%s:%s" % [scope, src.key]
	if n3 != null:
		src = adapter.describe_node(n3, src)
	elif n is CanvasItem:
		src = adapter.describe_canvas_item(n, src)
	n.set_meta(&"src", src)
	return src


static func position_of(n: Node) -> Vector3:
	## Where a node stands, for its key: a Node3D's world position; a Node2D's or a Control's global 2D position as
	## (x, y, 0); any other node: the origin.
	if n is Node3D:
		return world_pos(n)
	if n is Node2D:
		var at := (n as Node2D).global_position if n.is_inside_tree() else (n as Node2D).position
		return Vector3(at.x, at.y, 0.0)
	if n is Control:
		var at := (n as Control).global_position if n.is_inside_tree() else (n as Control).position
		return Vector3(at.x, at.y, 0.0)
	return Vector3.ZERO


static func _place_of_canvas(n: Node, view: Dictionary) -> String:
	## A canvas node's place: the first-level child of the host (else of the running scene) it is under.
	var host: Node = view.get("host")
	if host == null or not (host == n or host.is_ancestor_of(n)):
		host = n.get_tree().current_scene if n.is_inside_tree() else null
	var at: Node = n
	while at != null and at.get_parent() != host:
		at = at.get_parent()
	return String(at.name).to_lower() if at != null and at != n else ""


static func world_pos(n: Node3D) -> Vector3:
	## The node's world position, in the tree or not (a bake builds its scene outside the tree).
	if n.is_inside_tree():
		return n.global_position
	var xf := n.transform
	var up := n.get_parent()
	while up != null:
		if up is Node3D:
			xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf.origin


static func key_for(cat: String, id: String, at: Vector3) -> String:
	return "%s:%s@%.2f,%.2f,%.2f" % [cat, id, snappedf(at.x, 0.01) + 0.0, snappedf(at.y, 0.01) + 0.0, snappedf(at.z, 0.01) + 0.0]


## @handwave:sensor index — key -> subject for a view's 3D nodes, the handle pins and patches share; the key's shape is key_for().
static func index(view: Dictionary, nodes: Array[Node3D]) -> Dictionary:
	## key -> subject, for every subject in the view. A second node with a taken key gets ~2, ~3 in tree order. Run before a
	## patch moves anything, so a key is the place the builder chose.
	var out := {}
	var seen := {}
	for raw in nodes:  # untyped: a scene change may have freed one, and it is tested before it is a Node3D
		if not is_instance_valid(raw):
			continue
		var n := raw as Node3D
		if n == null or n.is_queued_for_deletion():  # a node on its way out keeps no key from the one that takes its place
			continue
		var s := subject(n, view)
		if seen.has(s) or s.has_meta(&"swap_of") or s.is_queued_for_deletion():  # a swap's stand-in answers to the prop it stands for
			continue
		seen[s] = true
		var src := describe(s, view)
		var key := String(src.key)
		if out.has(key) and out[key] != s:  # a twin at one spot: the first keeps the key, this one is numbered
			key = key.get_slice("~", 0)
			var k := 2
			while out.has("%s~%d" % [key, k]):
				k += 1
			key = "%s~%d" % [key, k]
			src.key = key
			s.set_meta(&"src", src)
		out[key] = s
	return out


## @handwave:sensor index_canvas — key -> node for the scene's Node2Ds and Controls, so a patch `set` finds a 2D or UI node; walked only when a patch names a key no 3D node has.
static func index_canvas(view: Dictionary) -> Dictionary:
	## key -> node, for every Node2D and Control that is its own subject (a scene instance's root, or a node inside
	## none), in tree order, CANVAS_MOST nodes at most. A second node with a taken key is numbered ~2, ~3, as index() does.
	var out := {}
	var port := view.get("viewport") as Node
	if port != null and port.is_inside_tree():
		_index_canvas(port.get_tree().root, view, out, [CANVAS_MOST])
	return out


static func _index_canvas(n: Node, view: Dictionary, out: Dictionary, budget: Array) -> void:
	for c: Node in n.get_children():
		budget[0] = int(budget[0]) - 1
		if int(budget[0]) < 0:
			return
		if Pick.is_own(c):
			continue
		if (c is Node2D or c is Control) and Pick.canvas_subject(c, view.get("host")) == c:
			var src := describe(c, view)
			var key := String(src.key)
			if out.has(key) and out[key] != c:
				key = key.get_slice("~", 0)
				var k := 2
				while out.has("%s~%d" % [key, k]):
					k += 1
				key = "%s~%d" % [key, k]
				src.key = key
				c.set_meta(&"src", src)
			out[key] = c
		_index_canvas(c, view, out, budget)


static func _cat_of(n: Node) -> String:
	if n is CanvasItem:
		return _cat_of_canvas(n)
	if n is Light3D:
		return "light"
	if n is Sprite3D:
		return "sprite"
	if n is MultiMeshInstance3D:
		return "batch"
	if n.scene_file_path != "":
		return "prop"
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if Pick.card_material(mi) != null:
			return "card"
		if mi.mesh is BoxMesh:
			return "box"
		return "mesh"
	return "node"


static func _cat_of_canvas(n: CanvasItem) -> String:
	## A canvas node's category: "light2d", "sprite2d", "tile2d", "ui", "prop2d" (a 2D scene instance), "canvas2d".
	if n is Light2D:
		return "light2d"
	if n is Sprite2D or n is AnimatedSprite2D:
		return "sprite2d"
	if n is TileMapLayer:
		return "tile2d"
	if n is Control:
		return "ui"
	return "prop2d" if n.scene_file_path != "" else "canvas2d"


static func _id_of(n: Node, cat: String) -> String:
	var path := n.scene_file_path
	if path != "":
		return path.get_file().get_basename().get_slice("__", 0)
	if n is CanvasItem:
		var name2 := String(n.name)
		if not name2.begins_with("@") and not name2.begins_with("_"):
			return name2
		var art := _texture_of_canvas(n)
		return art.resource_path.get_file().get_basename() if art != null and art.resource_path != "" else ""
	if n is Sprite3D and (n as Sprite3D).texture != null:
		return (n as Sprite3D).texture.resource_path.get_file().get_basename()
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var card := Pick.card_material(mi)
		if card != null and card.albedo_texture != null:
			return card.albedo_texture.resource_path.get_file().get_basename()
		if mi.mesh != null and mi.mesh.resource_name != "":
			return mi.mesh.resource_name
	if n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		if mm != null and mm.mesh != null and mm.mesh.resource_name != "":
			return mm.mesh.resource_name
		if n.has_meta(&"src"):
			var fn := String((n.get_meta(&"src") as Dictionary).get("at", "")).get_slice("<", 0)
			if fn != "" and String(n.name).begins_with("@"):
				return "boxes"
	var name := String(n.name)
	return "" if name.begins_with("@") or name.begins_with("_") else name


static func _texture_of_canvas(n: Node) -> Texture2D:
	## The art a canvas node shows: a Sprite2D's texture, an AnimatedSprite2D's frame, a Control's picture.
	if n is Sprite2D:
		return (n as Sprite2D).texture
	if n is AnimatedSprite2D:
		var a := n as AnimatedSprite2D
		return a.sprite_frames.get_frame_texture(a.animation, a.frame) if a.sprite_frames != null and a.sprite_frames.has_animation(a.animation) else null
	if n is Control:
		return Pick.ui_texture(n)
	return null


static func asset_of(n: Node) -> String:
	if n.scene_file_path != "":
		return n.scene_file_path
	if n is CanvasItem:
		var art := _texture_of_canvas(n)
		if art == null:
			for c: Node in n.get_children():  # a figure built in code: the art is its sprite's
				art = _texture_of_canvas(c)
				if art != null:
					break
		if art != null and art.resource_path != "" and not ("::" in art.resource_path):
			return art.resource_path
		if n is TileMapLayer and (n as TileMapLayer).tile_set != null and (n as TileMapLayer).tile_set.resource_path != "":
			return (n as TileMapLayer).tile_set.resource_path
		return "procedural"
	if n is Sprite3D and (n as Sprite3D).texture != null:
		return (n as Sprite3D).texture.resource_path
	for c: Node in n.get_children():  # a baked NPC: the art is its Sprite's
		if c is Sprite3D and (c as Sprite3D).texture != null:
			return (c as Sprite3D).texture.resource_path
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var card := Pick.card_material(mi)
		if card != null and card.albedo_texture != null:
			return card.albedo_texture.resource_path
		if mi.mesh.resource_path != "" and not ("::" in mi.mesh.resource_path):
			return mi.mesh.resource_path
	return "procedural"


static func place_of(n: Node3D, view: Dictionary) -> String:
	## Where it is, in the game's words (HandwaveAdapter.place_of).
	return Adapter.active().place_of(n, view)


## @handwave:sensor scene_of — the scene a pin or a patch is for; its fields come from HandwaveAdapter.scene_key.
static func scene_of(view: Dictionary) -> Dictionary:
	## The scene a pin or a patch is for: {key, host, file, place, district, room, seed, depth} (HandwaveAdapter.scene_key).
	return Adapter.active().scene_key(view)

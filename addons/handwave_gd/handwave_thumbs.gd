extends Node
## The shelf's prop previews: a 64 x 64 PNG for each 3D asset. A picture that is already on disk is used as it is
## (a sidecar beside the asset, or the cache in <out>/thumbs/); an asset with none is rendered once in a small
## offscreen SubViewport with its own world, saved to the cache, and handed to the shelf (`rendered`). One asset is
## under way at a time, so a long shelf fills in over a few seconds without a hitch. With no renderer (--headless)
## nothing is rendered and a row keeps its category tile.
## This is a plain Node on purpose: the view finder (HandwaveAdapter.detect_view) only takes a SubViewport whose
## parent is a Control, so a preview's viewport is never mistaken for the game's world.

const SIZE := 64
const WAIT := 2  # frames between adding the viewport and reading it back
const KINDS := ["glb", "gltf", "tscn", "scn", "fbx", "obj", "mesh", "res", "tres"]
const INDEX := ".index.json"  # in thumbs/: the assets that have nothing 3D to show, by modified time, so a restart renders none of them again

signal rendered(asset: String, tex: Texture2D)

var dir := ""  # the out folder: the cache is its thumbs/
var can_render := DisplayServer.get_name() != "headless"
var _known := {}  # asset -> Texture2D, or null when it has none (yet)
var _queue: PackedStringArray = []
var _job := {}  # {asset, port, frames}
var spacing := 1  # frames between two renders; the overlay makes it 4 while the StageCam flies
var _rest := 0
var _empty := {}  # asset -> its modified time when it rendered to nothing
var _empty_read := false


func _init(out_dir: String) -> void:
	dir = out_dir
	name = "HandwaveThumbs"


static func cache_name(asset: String) -> String:
	## <sha12 of the res:// path>.png
	return asset.sha256_text().left(12) + ".png"


func cache_path(asset: String) -> String:
	return dir.path_join("thumbs").path_join(cache_name(asset))


static func sidecars(asset: String) -> PackedStringArray:
	return PackedStringArray([asset.get_basename() + ".thumb.png", asset.get_basename() + ".png"])


static func load_png(from: String) -> Texture2D:
	## A picture by path: an imported one as the resource it is, any other read from the file. null: none.
	if from.begins_with("res://") and ResourceLoader.exists(from, "Texture2D"):
		return load(from) as Texture2D
	if not FileAccess.file_exists(from):
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(from))
	return ImageTexture.create_from_image(img) if img != null and not img.is_empty() else null


## @handwave:sensor prop_thumbnails — a prop's preview picture: find() looks for <asset>.thumb.png, <asset>.png, then <out>/thumbs/<sha12 of the res:// path>.png (not older than the asset); thumb() returns it or queues a 64 x 64 render (a 3/4 view on a dark studio ground, key and rim light) that is saved to that cache and announced by `rendered`. Drop a .thumb.png beside an asset to give it a picture of your own.
func find(asset: String) -> Texture2D:
	for side: String in sidecars(asset):
		var tex := load_png(side)
		if tex != null:
			return tex
	var cached := cache_path(asset)
	if FileAccess.file_exists(cached) and FileAccess.get_modified_time(cached) >= FileAccess.get_modified_time(asset.get_slice("#", 0)):
		return load_png(cached)
	return null


func thumb(asset: String) -> Texture2D:
	## The asset's picture, or null while it has none: a render is then queued (once), where there is a renderer.
	if not _known.has(asset):
		_known[asset] = find(asset)
		if _known[asset] == null and can_render and asset.get_slice("#", 0).get_extension().to_lower() in KINDS and not is_empty(asset):
			_queue.append(asset)
			set_process(true)
	return _known[asset]


func front(assets: PackedStringArray) -> void:
	## These go first (the rows the shelf shows now), in this order; the rest of the queue keeps its own.
	var first: PackedStringArray = []
	for asset: String in assets:
		var at := _queue.find(asset)
		if at >= 0:
			_queue.remove_at(at)
			first.append(asset)
	_queue = first + _queue


func is_empty(asset: String) -> bool:
	## The asset rendered to nothing before (a 2D scene, a script alone) and has not changed since.
	if not _empty_read:
		_empty_read = true
		var from := dir.path_join("thumbs").path_join(INDEX)
		var json := JSON.new()
		if FileAccess.file_exists(from) and json.parse(FileAccess.get_file_as_string(from)) == OK and json.data is Dictionary and (json.data as Dictionary).get("empty") is Dictionary:
			_empty = (json.data as Dictionary).empty
	return _empty.has(asset) and int(_empty[asset]) == int(FileAccess.get_modified_time(asset.get_slice("#", 0)))


func _mark_empty(asset: String) -> void:
	_empty[asset] = int(FileAccess.get_modified_time(asset.get_slice("#", 0)))
	DirAccess.make_dir_recursive_absolute(dir.path_join("thumbs"))
	var f := FileAccess.open(dir.path_join("thumbs").path_join(INDEX), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"empty": _empty}, "  "))
		f.close()


func pending() -> int:
	return _queue.size() + (0 if _job.is_empty() else 1)


func _process(_delta: float) -> void:
	if not _job.is_empty():
		_job.frames = int(_job.frames) + 1
		if int(_job.frames) >= WAIT:
			_finish()
		return
	if _queue.is_empty():
		set_process(false)
		return
	_rest += 1
	if _rest < spacing:  # paced: a render loads a scene on the main thread
		return
	_rest = 0
	var asset := _queue[0]
	_queue.remove_at(0)
	_start(asset)


func _start(asset: String) -> void:
	var file := asset.get_slice("#", 0)
	var res: Resource = load(file) if ResourceLoader.exists(file) else null
	var node: Node = null
	if res is PackedScene:
		node = (res as PackedScene).instantiate()
	elif res is Mesh or (res is MeshLibrary and "#" in asset):
		node = MeshInstance3D.new()
		(node as MeshInstance3D).mesh = res if res is Mesh else (res as MeshLibrary).get_item_mesh(int(asset.get_slice("#", 1)))
	if node == null:
		_mark_empty(asset)
		return
	node.process_mode = Node.PROCESS_MODE_DISABLED  # a picture: its scripts do not run on
	var port := SubViewport.new()
	port.size = Vector2i(SIZE, SIZE)
	port.own_world_3d = true
	port.world_3d = World3D.new()
	port.msaa_3d = Viewport.MSAA_4X
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(port)
	port.add_child(node)
	var box := AABB()
	var first := true
	for n: Node in [node] + node.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g == null or not g.visible:
			continue
		var b := g.global_transform * g.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first or box.size.length() < 0.0001:  # nothing 3D to show (a 2D scene, an empty one)
		port.queue_free()
		_mark_empty(asset)
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.09, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.45
	var cam := Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var radius := box.size.length() * 0.5
	cam.size = radius * 2.1
	cam.near = 0.01
	cam.far = radius * 8.0 + 10.0
	port.add_child(cam)
	cam.look_at_from_position(box.get_center() + Vector3(1.0, 0.8, 1.0).normalized() * (radius * 3.0 + 1.0), box.get_center())
	cam.current = true
	for l: Array in [[Vector3(-42.0, -28.0, 0.0), 1.5, Color(1.0, 0.96, 0.9)], [Vector3(-18.0, 150.0, 0.0), 0.8, Color(0.6, 0.75, 1.0)]]:  # key, rim
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		sun.light_color = l[2]
		port.add_child(sun)
	_job = {"asset": asset, "port": port, "frames": 0}


func _finish() -> void:
	var asset := String(_job.asset)
	var port: SubViewport = _job.port
	_job = {}
	var tex := port.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	port.queue_free()
	if img == null or img.is_empty() or _blank(img):  # no readback (a dummy renderer): the row keeps its tile
		return
	DirAccess.make_dir_recursive_absolute(cache_path(asset).get_base_dir())
	img.save_png(cache_path(asset))
	var made := ImageTexture.create_from_image(img)
	_known[asset] = made
	rendered.emit(asset, made)


static func _blank(img: Image) -> bool:
	## One flat colour: nothing was drawn.
	var first := img.get_pixel(0, 0)
	for y in range(2, img.get_height(), 6):
		for x in range(2, img.get_width(), 6):
			if not img.get_pixel(x, y).is_equal_approx(first):
				return false
	return true

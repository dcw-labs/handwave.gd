@tool
extends Node3D
## handwave.gd's demo: a warm stone & timber room, built in code (no asset files), with four bugs left in on purpose:
##   1. ClippingCrate, a glowing crate tilted into NorthWall      -> [O] shows the overlap, [C] clears it
##   2. a west nook no light reaches                              -> [H] heat-map, [L] light rings, the dead-zone meter
##   3. Sentinel, a Sprite3D whose sheet has a dark matte fringe  -> F3 freezes 120 frames, [M] opens the 9 x 9 loupe
##   4. FloatingCrate, a crate 1 m over the floor: walk under it  -> Ctrl+Click pins it, Export playtest… sends the
##      pin, and the editor's Pins tab opens it. It is the one node demo_main.tscn holds, so the editor can select
##      it and lower it (the launch loop: README, Clip 1; --handwave-demo=launch in the adapter).
## F2 opens Handwave and the game keeps its keys (walk with WASD or the arrows). Space is StageCam: the game is held, a
## free camera flies, and the single keys above work.
## One wire is live: LanternZone, the amber box in the west of the room, turns Lantern off when the player walks in.
## [4] Wire shows it; Change target moves it to HearthFire, and the next walk in turns that one off. The top bar's
## Try the lantern pill walks a newcomer through exactly that, in four steps (Skip ends it at any of them).
## SpareZone, in the south-east, is wired to nothing: lock it in [4] Wire and its Recipe pill, Switch a light when I
## enter, wires it to the light you click.

const ROOM := Vector2(12.0, 8.0)  # x, z
const WALL_H := 3.0
const SPEED := 3.5
const CRATE := preload("res://props/crate.tscn")
const BARREL := preload("res://props/barrel.tscn")
const TABLE := preload("res://props/table.tscn")
const LIGHT_ACTIONS: Array[String] = ["turn_off", "turn_on", "toggle"]  # what run_action() does to a light
const BEHAVIOR := &"handwave_behavior"  # the metadata [4] Wire writes: the game reads it when a zone fires
const HUD_TEXT := "F2: handwave.gd | F4: Mark moment | Ctrl+Click: Pin\nF3: Scrub | WASD: Walk"  # two lines: the bar ends left of Handwave's card
const LAMPS: Array[String] = ["Lantern", "HearthFire"]  # the two lights the lesson's wire goes between
## Try the lantern, stage by stage: [what was just seen, what to do now]. {a} is the light the wire is on at the
## start, {b} the other. Stages 0, 2 and 4 wait for a walk into LanternZone, 1 and 3 for the wire to be moved.
const LESSON := [
	["1 of 4", "Walk into the glowing amber box by the west wall (WASD or the arrows) and watch {a}."],
	["2 of 4 · {a} went dark: that box is a trigger zone, wired to it", "Press F2, then 4 (Wire). Click the amber LanternZone, press Change target, then click {b}."],
	["3 of 4 · the wire is on {b} now, and both lights are lit again", "Walk out of the amber box and back in, and watch {b}."],
	["4 of 4 · {b} went dark: same zone, new target", "In the Behavior drawer press Undo target (or Ctrl+Z): the wire goes back to {a}."],
	["4 of 4 · the wire is back on {a}, and both lights are lit again", "Walk out of the amber box and back in once more."],
	["done · {a} went dark: you rewired a trigger and put it back, with no code", "Next: lock SpareZone (south-east) in 4 Wire and press Switch a light when I enter."],
]
const LESSON_WIDE := 470.0  # the lesson's words wrap at this, so the bar ends left of Handwave's card

var _player: CharacterBody3D
var _sentinel: Node3D
var _time := 0.0
var last_action := ""  # what the last zone that fired did ("Lantern turned off")
var lesson := -1  # Try the lantern: -1 off, 0..4 the stage that is waited for (LESSON), 5 done
var _pair := LAMPS  # [{a}, {b}] of the lesson that runs
var _zone: Area3D  # LanternZone
var _bar: Control  # the top bar
var _words: Label
var _pill: Button
var _marks: Control


func _ready() -> void:
	var stone := _material(Color(0.56, 0.53, 0.5), Color(0.36, 0.34, 0.33), true)
	var timber := _material(Color(0.47, 0.31, 0.17), Color(0.33, 0.21, 0.11), false)
	var arch := _group("Arch")
	_box(arch, "Floor", Vector3(ROOM.x, 0.2, ROOM.y), Vector3(0, -0.1, 0), _material(Color(0.5, 0.42, 0.34), Color(0.38, 0.31, 0.25), true))
	_box(arch, "NorthWall", Vector3(ROOM.x + 0.3, WALL_H, 0.3), Vector3(0, WALL_H * 0.5, -ROOM.y * 0.5), stone)
	_box(arch, "WestWall", Vector3(0.3, WALL_H, ROOM.y), Vector3(-ROOM.x * 0.5, WALL_H * 0.5, 0), stone)
	_box(arch, "EastWall", Vector3(0.3, WALL_H, ROOM.y), Vector3(ROOM.x * 0.5, WALL_H * 0.5, 0), stone)
	_box(arch, "NookWall", Vector3(0.3, WALL_H, 2.8), Vector3(-3.4, WALL_H * 0.5, -2.6), stone)  # the west nook's screen
	_box(arch, "NorthBeam", Vector3(ROOM.x, 0.3, 0.36), Vector3(0, WALL_H - 0.15, -ROOM.y * 0.5 + 0.3), timber)
	for x: float in [-5.6, -1.6, 2.4, 5.6]:
		_box(arch, "Post", Vector3(0.3, WALL_H - 0.3, 0.3), Vector3(x, (WALL_H - 0.3) * 0.5, -ROOM.y * 0.5 + 0.3), timber)
	_box(arch, "Hearth", Vector3(1.6, 1.1, 0.7), Vector3(4.2, 0.55, -3.5), _material(Color(0.3, 0.28, 0.27), Color(0.2, 0.19, 0.18), true))

	var props := _group("Props")
	_prop(props, CRATE, "Crate", Vector3(3.0, 0, 2.2), 12.0)
	_prop(props, BARREL, "Barrel", Vector3(5.1, 0, 0.4), 0.0)
	_prop(props, BARREL, "BarrelB", Vector3(4.5, 0, 1.3), 0.0)
	_prop(props, TABLE, "Table", Vector3(0.8, 0, -1.2), -8.0)
	var crate := _prop(props, CRATE, "ClippingCrate", Vector3(-0.4, 0.04, -3.55), 24.0)  # bug 1: 0.9 m wide, 0.3 m from the wall's face
	crate.rotation_degrees.z = 9.0
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.9, 0.55, 0.2)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.5, 0.15)
	glow.emission_energy_multiplier = 1.6
	(crate.get_node(^"Body") as MeshInstance3D).material_override = glow

	var lighting := _group("Lighting")
	_light(lighting, "HearthFire", Vector3(4.2, 1.5, -2.7), Color(1.0, 0.62, 0.32), 3.2, 9.0)
	_light(lighting, "Lantern", Vector3(0.6, 2.5, 0.6), Color(1.0, 0.84, 0.62), 2.2, 8.0)  # bug 2: NookWall shades the nook from both
	var env := WorldEnvironment.new()
	env.name = "Environment"
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.035, 0.03, 0.04)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.45, 0.55)
	env.environment.ambient_light_energy = 0.12
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	lighting.add_child(env)

	if Engine.is_editor_hint():
		# Show the room geometry, props and lights in the 3D editor viewport without running gameplay or marking the scene unsaved.
		set_process(false)
		set_physics_process(false)
		return

	var actors := _group("Actors")
	_player = CharacterBody3D.new()
	_player.name = "Player"
	_player.add_to_group(&"player")
	_player.position = Vector3(-0.8, 0.35, 2.4)
	var body := BoxMesh.new()
	body.size = Vector3.ONE * 0.7
	body.material = _material(Color(0.25, 0.6, 0.75), Color(0.18, 0.45, 0.6), false)
	var mesh := MeshInstance3D.new()
	mesh.name = "Cube"
	mesh.mesh = body
	_player.add_child(mesh)
	_player.add_child(_shape(body.size))
	actors.add_child(_player)
	_sentinel = make_actor(Color(1.0, 0.75, 0.35))  # bug 3: see sentinel_texture()
	_sentinel.name = "Sentinel"
	_sentinel.position = Vector3(-2.0, 0, 1.0)
	actors.add_child(_sentinel)

	var zones := _group("Zones")
	_zone = _add_zone(zones, "LanternZone", Vector3(2.0, 2.0, 2.0), Vector3(-4.4, 1.0, 2.6), {"role": "trigger", "event": "turn_off", "target": "Lantern"})
	_add_zone(zones, "SpareZone", Vector3(1.6, 2.0, 1.6), Vector3(1.4, 1.0, 3.0), {})  # wired to nothing: a recipe's to wire
	get_tree().node_added.connect(_listen)  # a zone [4] Wire adds while the game runs fires too

	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 45.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 7.2, 8.6), Vector3(0, 0.7, -1.0))
	cam.current = true
	_hud()


func _physics_process(_delta: float) -> void:
	var dir := Vector2(
			float(Input.is_physical_key_pressed(KEY_D) or Input.is_action_pressed(&"ui_right")) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_action_pressed(&"ui_left")),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_action_pressed(&"ui_down")) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_action_pressed(&"ui_up")))
	dir = dir.limit_length(1.0)
	_player.velocity = Vector3(dir.x, 0.0, dir.y) * SPEED
	_player.move_and_slide()


func _process(delta: float) -> void:
	_time += delta
	var sprite := _sentinel.get_node(^"Sprite") as Sprite3D
	_sentinel.position.x = -2.0 + sin(_time * 0.6) * 1.6  # the patrol
	sprite.position.y = 0.78 + sin(_time * 3.0) * 0.06  # the bob
	sprite.frame = int(_time * 6.0) % 4
	sprite.flip_h = cos(_time * 0.6) < 0.0


# --- Wires: a trigger zone's behaviour is metadata; this is the code that runs it

func _listen(n: Node) -> void:
	if n is Area3D and not (n as Area3D).body_entered.is_connected(_on_zone_entered):
		(n as Area3D).body_entered.connect(_on_zone_entered.bind(n))


func _on_zone_entered(body: Node, zone: Area3D) -> void:
	## The player walked into a zone: its action is done to its target, as the metadata says now (a wire changed in
	## [4] Wire is read here the next time).
	var b: Variant = zone.get_meta(BEHAVIOR, {})
	if body != _player or not (b is Dictionary) or String(b.get("role", "")) != "trigger" or (b.get("once") == true and zone.has_meta(&"fired")):
		return
	zone.set_meta(&"fired", true)
	var target := String(b.get("target", ""))
	var node: Node = find_child(target, true, false) if target != "" else zone  # Limit: a target is a node's name here; look up ids and keys too if the demo grows them
	last_action = run_action(String(b.get("event", "")), node)
	if zone == _zone and node is Light3D and not (node as Light3D).visible:
		_lesson_check(String(node.name))


# --- Try the lantern: the top bar's guided exercise. All of it is here: Handwave knows nothing of it.

func lesson_start() -> void:
	var on := String((_zone.get_meta(BEHAVIOR, {}) as Dictionary).get("target", ""))
	_pair = LAMPS if on != LAMPS[1] else ([LAMPS[1], LAMPS[0]] as Array[String])  # a wire left on HearthFire starts there
	_lesson_go(0)


func lesson_end() -> void:
	## Skip, and Close when it is done: the lamps are lit and the bar lists the keys again. The wire stays as it is.
	_lesson_go(-1)


func _lesson_go(stage: int) -> void:
	lesson = stage
	if stage % 2 == 0 or stage < 0:  # before each walk, and at the end: both lamps lit, so the one that goes dark is seen to
		for lamp: String in LAMPS:
			(find_child(lamp, true, false) as Light3D).visible = true
	_words.text = HUD_TEXT if stage < 0 else ("Try the lantern · %s\n%s" % LESSON[stage]).format({"a": _pair[0], "b": _pair[1]})
	_words.autowrap_mode = TextServer.AUTOWRAP_OFF if stage < 0 else TextServer.AUTOWRAP_WORD_SMART
	# Four lines at every step: the bar is one size while the lesson runs, so Handwave lays its panels out round it once.
	_words.custom_minimum_size = Vector2.ZERO if stage < 0 else Vector2(LESSON_WIDE, (_words.get_line_height() + 3.0) * 4.0)
	_pill.text = "Try the lantern" if stage < 0 else ("Close" if stage == 5 else "Skip")
	_marks.queue_redraw()
	_bar_fit.call_deferred()


func _bar_fit() -> void:
	## The bar is as large as its words now, in the middle of the top edge.
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_bar.position.y = 10.0


func _lesson_check(fired := "") -> void:
	## Each frame, and when LanternZone turned a light off (`fired`: that light). A walk stage is over when the light
	## it waits for went dark; a wire stage when the zone's wire is on the light it waits for.
	if lesson < 0 or lesson > 4:
		return
	_marks.queue_redraw()  # the zone's outline pulses
	var want := _pair[(lesson / 2 + lesson % 2) % 2]  # a, b, b, a, a
	if (fired if lesson % 2 == 0 else String((_zone.get_meta(BEHAVIOR, {}) as Dictionary).get("target", ""))) == want:
		_lesson_go(lesson + 1)


func _lesson_pressed() -> void:
	## The bar's pill: Try the lantern, then Skip, then Close.
	if lesson < 0:
		lesson_start()
	else:
		lesson_end()


func _draw_marks() -> void:
	## While the lesson runs: LanternZone as a pulsing amber box, and the name of each lamp over it.
	var cam := get_viewport().get_camera_3d()
	if lesson < 0 or lesson > 4 or cam == null:
		return
	var font := ThemeDB.fallback_font
	var amber := Color(1.0, 0.72, 0.2, 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006))
	var shape := _zone.get_node(^"Shape") as CollisionShape3D
	var half := (shape.shape as BoxShape3D).size * 0.5
	var corners: Array[Vector3] = []
	for i in 8:
		corners.append(shape.global_transform * (half * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)))
	for i in 8:
		for bit: int in [1, 2, 4]:
			if i & bit == 0 and not cam.is_position_behind(corners[i]) and not cam.is_position_behind(corners[i | bit]):
				_marks.draw_line(cam.unproject_position(corners[i]), cam.unproject_position(corners[i | bit]), amber, 3.0, true)
	var top := _zone.global_position + Vector3.UP * (half.y + 0.25)
	if not cam.is_position_behind(top):
		_tag(font, cam.unproject_position(top), "walk in here" if lesson % 2 == 0 else "LanternZone", Color(amber, 1.0))
	for lamp: String in LAMPS:
		var at := (find_child(lamp, true, false) as Node3D).global_position
		if not cam.is_position_behind(at):
			_tag(font, cam.unproject_position(at) + Vector2(0.0, -14.0), lamp, Color(1.0, 0.9, 0.7, 0.95))


func _tag(font: Font, at: Vector2, words: String, tint: Color) -> void:
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_marks.draw_rect(Rect2(at.x - wide * 0.5 - 6.0, at.y - 15.0, wide + 12.0, 21.0), Color(0.08, 0.06, 0.05, 0.8))
	_marks.draw_string(font, Vector2(at.x - wide * 0.5, at.y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)


static func supported_actions(node: Node) -> Array[String]:
	return LIGHT_ACTIONS if node is Light3D else ([] as Array[String])


static func run_action(action: String, node: Node) -> String:
	## Does an action to a node and says what was seen; "" when this room has no code for it (nothing is touched).
	if not (action in supported_actions(node)):
		return ""
	var light := node as Light3D
	light.visible = action == "turn_on" or (action == "toggle" and not light.visible)
	return "%s turned %s" % [light.name, "on" if light.visible else "off"]


# --- Builders. Each node is made by one of these, so Handwave's "built at" names the line in _ready that asked.

func _group(group_name: String) -> Node3D:
	## A group of the room; one the scene file holds already (Props, with FloatingCrate) is used as it is.
	var n := get_node_or_null(group_name) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = group_name
		add_child(n)
	return n


func _box(parent: Node, box_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	## A box you cannot walk through.
	var mi := MeshInstance3D.new()
	mi.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	mi.mesh = mesh
	mi.position = at
	var solid := StaticBody3D.new()
	solid.name = "Solid"
	solid.add_child(_shape(size))
	mi.add_child(solid)
	parent.add_child(mi, true)
	return mi


func _shape(size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	return shape


func _add_zone(parent: Node, zone_name: String, size: Vector3, at: Vector3, behavior: Dictionary) -> Area3D:
	## A trigger volume with its behaviour as metadata, as [4] Wire and `handwave.py promote` write it; {} is a zone
	## that does nothing yet.
	var zone := Area3D.new()
	zone.name = zone_name
	zone.position = at
	zone.add_child(_shape(size))
	if not behavior.is_empty():
		zone.set_meta(BEHAVIOR, behavior)
	parent.add_child(zone)
	_listen(zone)
	return zone


func _prop(parent: Node, scene: PackedScene, prop_name: String, at: Vector3, yaw_deg: float) -> Node3D:
	var n := scene.instantiate() as Node3D
	n.name = prop_name
	n.position = at
	n.rotation_degrees.y = yaw_deg
	parent.add_child(n)
	return n


func _light(parent: Node, light_name: String, at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = light_name
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.shadow_enabled = true
	parent.add_child(l)
	return l


func _hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	_bar = bar
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.05, 0.82)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8.0)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	bar.add_theme_stylebox_override(&"panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	bar.add_child(row)
	_words = Label.new()
	_words.name = "Controls"
	_words.add_theme_color_override(&"font_color", Color(0.96, 0.88, 0.74))
	_words.add_theme_font_size_override(&"font_size", 15)
	row.add_child(_words)
	_pill = Button.new()  # Try the lantern, then Skip, then Close
	_pill.name = "Lesson"
	_pill.focus_mode = Control.FOCUS_NONE  # Space and the arrows stay the game's
	_pill.process_mode = Node.PROCESS_MODE_ALWAYS  # pressed in StageCam too, where the game is held; the adapter's keeps_click() keeps its click from Handwave
	_pill.pressed.connect(_lesson_pressed)
	_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN  # on the bar's first line, whatever its height
	_pill.add_theme_font_size_override(&"font_size", 15)
	_pill.add_theme_color_override(&"font_color", Color(1.0, 0.78, 0.3))
	row.add_child(_pill)
	_marks = Control.new()  # the lesson's marks over the world: under the bar, and no click is its
	_marks.name = "Marks"
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	layer.add_child(_marks)
	layer.add_child(bar)
	_lesson_go(-1)
	get_tree().process_frame.connect(_lesson_check)  # each frame, held or not: the wire is moved while Handwave has the game


# --- Procedural art (static: the demo's adapter makes its actors with these too)

static func _material(light: Color, dark: Color, blocks: bool) -> StandardMaterial3D:
	## Stone blocks (or timber grain) as a 32 x 32 texture, laid on by world position.
	var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(light)
	for y in 32:
		for x in 32:
			var row := y / 8
			var joint := (y % 8 == 0 or (x + row * 8) % 16 == 0) if blocks else (y % 8 == 0)
			var grain := rng.randf_range(-0.04, 0.04) + (0.0 if blocks else sin(x * 0.9 + row) * 0.03)
			img.set_pixel(x, y, dark if joint else light.lightened(grain) if grain > 0.0 else light.darkened(-grain))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.75
	m.roughness = 0.9
	return m


static func sentinel_texture(tint: Color) -> ImageTexture:
	## A 4-frame sheet, 16 x 24 a frame: a hooded figure whose eye pulses. Bug 3 is here: the texels round the figure
	## are black at 55 % alpha, not clear, so it wears a dark fringe. [M] names them.
	var img := Image.create(64, 24, false, Image.FORMAT_RGBA8)
	for f in 4:
		var ox := f * 16
		img.fill_rect(Rect2i(ox + 3, 3, 10, 20), Color(0, 0, 0, 0.55))  # the fringe
		img.fill_rect(Rect2i(ox + 4, 8, 8, 14), tint.darkened(0.45))  # robe
		img.fill_rect(Rect2i(ox + 5, 4, 6, 6), tint.darkened(0.25))  # hood
		img.fill_rect(Rect2i(ox + 6, 6, 4, 2), Color(0.1, 0.08, 0.1))  # face
		img.fill_rect(Rect2i(ox + 7 + (f % 2), 6, 1, 1), tint.lightened(0.2 + 0.2 * f))  # eye
		img.fill_rect(Rect2i(ox + 4 + f % 2, 22, 3, 1), tint.darkened(0.6))  # feet, stepping
		img.fill_rect(Rect2i(ox + 9 - f % 2, 22, 3, 1), tint.darkened(0.6))
	return ImageTexture.create_from_image(img)


static func make_actor(tint: Color) -> Node3D:
	## A figure: a billboard Sprite over a FootShadow. Not in the tree yet.
	var actor := Node3D.new()
	var sprite := Sprite3D.new()
	sprite.name = "Sprite"
	sprite.texture = sentinel_texture(tint)
	sprite.hframes = 4
	sprite.pixel_size = 0.065
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.position.y = 0.78
	actor.add_child(sprite)
	var shadow := MeshInstance3D.new()
	shadow.name = "FootShadow"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.34
	disc.bottom_radius = 0.34
	disc.height = 0.01
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0, 0, 0, 0.45)
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = dark
	shadow.mesh = disc
	shadow.position.y = 0.012
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	actor.add_child(shadow)
	return actor

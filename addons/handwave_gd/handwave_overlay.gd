extends CanvasLayer
## Handwave: a dev overlay to point at anything in a running 3D scene and see what it is, which line built it
## and why it is dark; to pin a note on it for an agent; and to move, light and swap things live through
## handwave_patch.json. Never in project.godot: an [autoload] line in the untracked override.cfg, or --stagehand on a
## scene that loads it. F2 opens it. Layout, colours and the input tiers are the UX spec of 1115; README.md has the keys.
## v2: the core names no game class. What the game knows comes from a HandwaveAdapter (handwave_adapter.gd), found by
## path. F3 freezes the game and scrubs its last 120 frames (handwave_scrubber.gd), [M] reads the texels under the
## cursor (handwave_matte.gd), [O] shows overlaps and [C] clears the locked prop's (handwave_overlap.gd).
## v3: [B] bundles what is on screen as an issue (handwave_ticket.gd), and --handwave-repro=<id> reads one back
## (handwave_repro.gd). `rg "@handwave:"` lists every action, HUD slot and sensor a project can hang its own on.
## v0.3: F2 is Co-Play Peek: the game runs and keeps every key but F2, F3, Space and Esc. Space is Director Pause with
## the free-fly StageCam, where the single keys work. A click locks a node and shows its gizmo at once; + Prop, + Actor
## and + Light hand a ghost to the cursor (Ghost Stamp). Every 3D helper of ours hangs under one rig node.
## v0.3.2: Del deletes the locked node, Ctrl+Y redoes, F1 is the help card. Collapsed, a frame costs nothing: the
## world is walked only when the overlay is open or a patch is put on, and the files are looked at with one stat each.
## v0.3.3: it works on a project it was just dropped into. F2 frees a captured mouse; + Prop and + Actor list what
## the zero-config catalog found (handwave_catalog.gd) and what the room already holds (In Scene); G drops onto the
## surface under a prop, N hangs a ghost on a wall, a lamp's light moves with it, ` shows the scene as built.
## v0.4: [4] Wire shows what behaviour hangs on (trigger volumes, points, nodes with behaviour metadata, patrol paths:
## handwave_zones.gd); + Zone stamps a box, a sphere or a point; the Behavior drawer writes a node's `behaviors` and
## `waypoints` into the patch.
## v0.5: the Live Agent Mirror (handwave_mirror.gd). While the overlay is open it writes live_state.json for an agent
## and draws each pending proposal of proposals.json as ghosts, with Accept, Tweak and Dismiss. [4] Wire has a target
## eyedropper ([K]), arched wires to each target, size handles on a zone, role recipes, a param editor and Test.
## v0.6.2: view_pin.json ("go to this pin", from the editor's panel, the CLI or the MCP server) is looked at twice a
## second, collapsed too; a new one opens the overlay and handwave_repro.gd goes to the pin.

const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")
const T := preload("res://addons/handwave_gd/handwave_theme.gd")
const Scrub := preload("res://addons/handwave_gd/handwave_scrubber.gd")
const Matte := preload("res://addons/handwave_gd/handwave_matte.gd")
const Overlap := preload("res://addons/handwave_gd/handwave_overlap.gd")

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Src := preload("res://addons/handwave_gd/handwave_src.gd")
const Meter := preload("res://addons/handwave_gd/handwave_light.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Patch := preload("res://addons/handwave_gd/handwave_patch.gd")
const Gizmo := preload("res://addons/handwave_gd/handwave_gizmo.gd")
const Ui := preload("res://addons/handwave_gd/handwave_ui.gd")
const SELFCHECK := "res://addons/handwave_gd/handwave_selfcheck.gd"  # loaded by _selfcheck() and _dropin() only: a game run never parses it
const Ticket := preload("res://addons/handwave_gd/handwave_ticket.gd")
const Repro := preload("res://addons/handwave_gd/handwave_repro.gd")
const Tags := preload("res://addons/handwave_gd/handwave_tags.gd")
const Catalog := preload("res://addons/handwave_gd/handwave_catalog.gd")
const Zones := preload("res://addons/handwave_gd/handwave_zones.gd")
const Beacon := preload("res://addons/handwave_gd/handwave_beacon.gd")
const Mirror := preload("res://addons/handwave_gd/handwave_mirror.gd")
const Checklist := preload("res://addons/handwave_gd/handwave_checklist.gd")
const Inbox := preload("res://addons/handwave_gd/handwave_inbox.gd")
const Bookmarks := preload("res://addons/handwave_gd/handwave_bookmarks.gd")

enum Mode { SELECT = 1, PIN = 2, WIRE = 4 }  # what a plain click on the world does: lock a node (and show its gizmo), drop a pin, or lock a node or a zone for its behaviour

const POLL_MS := 500  # between looks at the patch and the pins files, and at the fight
const VIEW_PIN_STUCK_MS := 20000  # a pin gone to that has not ended by now is taken for dead (the game's restore failed): the next one may start
const SAVE_AFTER_MS := 300  # after the last edit before the patch is written
const OVERLAP_MS := 500  # between Layer V passes while it shows
const UNDO := 50
const HOVER_PX2 := 0.25  # the mouse moved (px, squared) before the hover is picked again
const DEADZONE_PX := 4.0  # a press on a handle is a drag once the mouse went this far: a click turns nothing
const YAW_SNAP := 15.0  # degrees a ring snaps to while Shift is held and Angle Snap is Off
const SNAPS := [0.0, 5.0, 15.0, 45.0, 90.0]  # the Angle Snap presets, degrees; 0 is Off
const PAIR_M := 0.45  # a light this near a lamp prop's box moves with it
const LAMP_WORDS := ["lamp", "lantern", "candle", "torch", "sconce", "hearth", "chandelier", "brazier"]
const WALL_WORDS := ["wall", "sconce", "painting", "sign", "banner", "mirror"]  # an asset named so starts with Surface Align on
const FLOOR_FLAT := 0.25  # a wide mesh is a floor when it is this flat against its shorter side (and 0.6 m at most counts in any case)
const IN_SCENE := "In Scene"  # the shelf's pill for what the room already holds
const IN_SCENE_EXT := ["tscn", "scn", "glb", "gltf", "fbx", "obj", "tres", "res", "mesh"]
const RECENT := 6  # assets the shelf's Recent strip keeps
const RECENT_FILE := "recent_assets.json"
const LOOK := 0.0035  # StageCam: radians a mouse pixel
const GHOST_ALPHA := 0.55
const LIGHT_LIFT := 1.6  # a new light stands this far over the floor it is put on, m
const LIGHT_OFF := 0.3  # and this far off a wall's face
const HEAT_HALF := Vector2(7.0, 6.0)  # the heat-map's least half extent, m (x, z)
const HEAT_MOST := 10.0  # and its most, on each axis: 41 x 41 cells at 0.5 m
const FLY_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E]
const PULSE_MS := 1200  # how long Test's pulse takes along a wire or a path
const MARK := &"handwave_mark_moment"  # the input action of Mark moment: a project (or the player's own remap) binds it in the Input Map, to a key or a pad button; with none, F4
const MARK_KEY := KEY_F4
const TOGGLE := &"handwave_toggle"  # opens and closes the overlay: a project may bind it in the Input Map; with none, F2
const SCRUB := &"handwave_scrub"  # F3's freeze and scrub, the same way; with none, F3
const ASK := &"handwave_ask"  # opens the compact Ask box for freeform chat with a listening agent; with none, F6
const ASK_KEY := KEY_F6
const COLLAPSED_CTRL_CLICK := "handwave/input/allow_collapsed_ctrl_click"
const PROVENANCE := "handwave/provenance/mode"
const MOMENT_TOAST := 4.0  # how long "Moment saved · Add note" can be clicked, s
const EXPORT_TOAST := 8.0  # and how long the exported .zip's path shows
const AUTO_DARK_MS := 750  # between light probes at the player while on_dark is on
const RUN_NOW_TOAST := 12.0  # how long an agent's "Run now" can be clicked, s
const PLAYTEST_DEMOS := ["playtest", "moment", "review"]  # --handwave-demo= names that show Compact Playtest
const TOOLS := {Mode.SELECT: "select", Mode.PIN: "pin", Mode.WIRE: "wire"}
const PLAYER_W := 0.8  # the Tape Measure's player, m, when the scene has none to read
const PLAYER_H := 1.8
const MEASURE_SLACK := 0.15  # a gap this much wider than the player is PASS; narrower, down to the player, TIGHT
const MEASURE_MIN := 0.05  # a span shorter than this on both axes grades nothing  # a mode's name in live_state.json

@export var weak := Meter.WEAK  # the meter's WEAK line
@export var heat_step := 0.5  # the heat-map's grid, m

var open := false
var tools := false  # the HUD F2 opens: false, Compact Playtest (four pills, and every bare key and click is the game's); true, Tools (the whole workspace). Kept in editor_state.json (Pins.hud_mode)
var mode := Mode.SELECT
var heat := false
var light_on := false  # [L]: every light's bulb and floor rings show
var stage := false  # Director Pause: the tree is paused and (in 3D) the StageCam is the view's camera
var stage_speed := 4.0  # StageCam's flight, m/s
var snap_deg := 0.0  # Angle Snap: the step every turn lands on (a ring's drag, , and ., the ghost's Q E and wheel); 0 is Off
var ghost := {}  # Ghost Stamp: {entry, node, yaw, lift, at, overlap, depth, reading, volumes, volumes_ms}; Carry adds {rot, solid, carry}
var measuring := false  # U, the strip's Measure pill: a click sets an end of the tape
var measure := {}  # the tape: {a, b (Vector3), done (B is kept), span (span())}; {} while no end is set
var _player_dims := {}  # the player's width and height as read from its collider: {id, size (Vector2)}
var recent: Array = []  # the shelf's Recent strip: "prop:<res path>" or "actor:<id>", the newest first
var view := {}
var nodes: Array[Node3D] = []:  # the view's 3D candidates (Pick.gather)
	set(value):
		nodes = value
		_nodes_rev += 1
		lights.clear()
		for n in nodes:  # untyped, and tested first: `is` is an error on a freed node
			if is_instance_valid(n) and n is Light3D:
				lights.append(n)
var lights: Array[Light3D] = []  # the lights among `nodes`: the HUD's rings and the locked reading's cache look at these only
var help_on := false  # F1: the help card
var muted := false  # Ctrl+M, the strip's Mute pill: the Master bus is muted by us
var _mute_was := false  # the Master bus's own mute before that, to give back
var comparing := false  # ` is held: the scene shows as built, the patch is set aside (not saved, not polled)
var lints: Array[Dictionary] = []  # Layer V's floating and sunk props (Overlap.lint)
var zones: Array[Dictionary] = []  # [4] Wire's volumes, points and behaviour carriers (Zones.gather), while it is on
var wire_open := false  # the card's Wire pill: the Behavior drawer shows in any mode
var placing_waypoints := false  # each click on the world adds a waypoint to the locked node's path
var _wp_drag := -1  # the waypoint the mouse holds
var picking_target := ""  # the behaviour field ("target") the next click on a node fills in; "": not picking
var _recipe := {}  # the wire recipe that pick is for ({}: a plain pick); read it through wire_recipe(), which knows when the pick is over
var _takers := {}  # a wire recipe's id -> some node of the scene can take it; kept until the next walk of the world
var _takers_rev := -1
var mirror: Mirror  # live_state.json and proposals.json
var beacon: Beacon
var tracking := false  # the person opts in for this run, never a value read from a file
var track_sample := {}
var _next_track_ms := 0
var checklist: Checklist  # checklist.json: the playtest todo list for this run
var inbox: Inbox  # requests.json and agent_state.json: freeform chat and agent presence
var bookmarks: Bookmarks  # bookmarks.json: saved hero camera views and multi-angle capture
var active_bookmark := ""  # id of the bookmark StageCam currently rests on
var _capturing_bookmarks := false
var _handling_bm_req := false
var _pending_capture := {}  # an agent's capture request held for the person at play: their Run now, or Tools or StageCam, lets it run
var _unwatched := false  # a selfcheck run: an agent's capture never waits for a person
var _ask_busy := false  # Ask's + Views is capturing before it sends
var _auto_busy := false  # a passive shot is being taken
var _auto_scene_key := ""  # the scene the passive criteria last saw
var _auto_enter_at_ms := -1  # when the arrival's shot is due; -1: none
var _auto_settle_ms := 0  # before this, after a scene came, no hitch or dark spot counts
var _auto_quiet_until_ms := 0  # before this no hitch counts: a frame we made long ourselves (a capture, a picture's encode, a patch put on)
var _auto_skip_frames := 0  # and these next frames do not count either, however long the work took
var _perf_skip_frames := 0  # same guard for the always-warm perf ring so Handwave work never paints fake hitch ticks
var _auto_dark_next_ms := 0  # the next light probe at the player
var _auto_lights: Array[Node3D] = []  # the running scene's lights, for the probe while collapsed (no walk of the world then)
var _auto_lights_id := 0
var _auto_lights_ms := 0
var _nodes_added := 0  # nodes that came to or left the tree since the last frame: a hitch shot says how many
var _nodes_added_frame := 0
var _nodes_added_site := ""  # first provenance site ("file.gd:line") seen among nodes added this frame (Spike Autopsy)
var _nodes_added_site_frame := ""
var proposal := {}  # the pending proposal on screen: {id, by, note, items (what is drawn), words, waiting, lost, at}
var playtest_proposal := false  # Compact Playtest: true while previewing a pending proposal without leaving Playtest
var _ask_from_closed := false  # true when F6 opened Ask while F2 was closed, so Send/Esc returns straight to gameplay
var _prop_nodes: Array[Node3D] = []  # its ghost nodes, under the rig
var _prop_sig := 0  # what the ghosts were built from
var _prop_told := ""  # the proposal a toast last announced
var _prop_index := 0  # which pending proposal of this scene is shown (step_proposal)
var _prop_variant := 0  # which option of a multi-variant proposal is shown (select_proposal_variant)
var _tweaked_prop := {}  # after Tweak: {id, scene, keys, dirty} so later edits record tweaked_patch back into proposals.json
var _pulse := {}  # Try action's pulse: {t0 (msec), path (PackedVector3Array), tint}
var _retarget_rev := -1  # _edit_rev as a picked target left it: while they are the same, Undo target takes that pick back
var _links := {}  # connections() of the locked node
var _links_sig: Array = []
var _edit_rev := 0  # goes up with each edit: what was looked up in the scene (zones, targets) is looked up again
var _zones_all: Array[Dictionary] = []  # every zone and carrier, in any mode (all_zones)
var _zones_sig: Array = []
var _zone_rows: Array = []  # the same, as live_state.json holds them
var _zone_rows_sig: Array = []
var _targets := {}  # a target's word -> the node it names (its instance id; 0: none)
var _targets_sig: Array = []
var _drag_zone := {}  # a zone's size, pos and scale when a size handle was pressed
var draw_rev := 0  # goes up when something the HUD shows was read again (a pick, a reading, an edit, the files)
var scene := {}
var hover := {}  # the target under the mouse: {hit, node, subject, src, key, box, shade, reading, layer, of}
var locked := {}  # the click-locked target
var pins: Pins
var patch: Patch
var tags: Tags  # the shelf's asset tags (asset_tags.json, the adapter's, the path's words)
var gizmo := Gizmo.new()
var ui: Ui
var _mouse := Vector2.ZERO
var _dirty := true
var adapter: Adapter
var scrub := Scrub.new()
var recording := false  # the ring takes a frame each frame
var combat := {}  # the adapter's last probe_combat
var matte_on := false
var matte := {}  # the loupe's reading (handwave_matte.gd)
var overlap_on := false
var volumes: Array[Dictionary] = []  # Layer V's footprints
var faults: Array[Dictionary] = []  # and what cuts into what
var _applying := false
# Timers are wall-clock msec (Time.get_ticks_msec), not summed deltas: they keep time when the tree is paused, when
# Engine.time_scale is 0 (a hitstop) and at a low frame rate. -1: not due.
var _last_ms := 0
var _last_poll_ms := -POLL_MS
var _reapply_due_ms := -1
var _save_due_ms := -1
var _heat_due_ms := -1
var _overlap_due_ms := -1
var _tick := 0
var _state_of := Callable()
var _note_paused := false  # we paused the tree for a note (no adapter took the freeze)
var _matte_shot := false  # a screen read for the loupe is under way
var _undo: Array = []  # {kind: "patch", scenes} | {kind: "pin", pins}
var _redo: Array = []  # what Ctrl+Z took back, for Ctrl+Y; a new edit empties it
var _look_due := true  # collapsed: the tree changed, so which view and which scene is looked at again (no walk)
var _gone := false  # a node left the tree: what was freed with it leaves the lists at the next look (_drop_freed)
var _scene_id := 0  # the running scene's instance id, as last seen
var _root_kids := -1  # the root's child count, as last seen while open
var _port_cam := 0  # the view's viewport's current Camera3D (its instance id), as last seen at a poll
var _hover_stale := true  # the hover must be picked again though the mouse and the camera stand still
var _hover_mouse := Vector2.INF  # where the mouse was at the last hover pick
var _hover_cam := Transform3D()  # and the camera
var _hover_shift := false
var _locked_sig := 0  # what the locked reading was measured from (_light_sig)
var _matte_sig := 0  # what the loupe's reading was taken from
var _mouse_was := -1  # the game's mouse mode (captured, hidden) that F2 set aside for a pointer; -1: none
var _nodes_rev := 0  # goes up with each walk of the world
var _in_scene: Array[Dictionary] = []  # in_scene(), as last worked out
var _in_scene_rev := -1
var _grab_mouse := Vector2.ZERO  # where a handle was pressed
var _drag_live := false  # the press went past DEADZONE_PX: it is a drag
var _dup_drag := false  # Alt was held at the press: the first move makes a copy and drags that
var _pair := {}  # the light that moves with the dragged lamp: {light, key, from (Vector3), about (Vector3)}
var _compare_kept: Variant = null  # the patch's scenes while ` is held
var _fault_at := -1  # which fault frame_fault() showed last
static var _light_clip := {}  # Copy on a light's drawer: its look, for Paste
var _cycle := {"at": Vector2.INF, "k": 0}  # Alt+Click pick-through: where, and which layer
var _pin_draft := {}  # the pin being written: {id, hit target, screen, tags, edit}
var _pin_focus := -1  # the pin a drawer row selected
var _drag_before: Variant = null  # the patch before a gizmo drag, for one undo step
var _drag_from := {}  # the locked node's values when a drag began
var _heat_node: MultiMeshInstance3D
var _sphere: MeshInstance3D
var _rig: Node3D  # the parent of every 3D helper of ours: the heat-map, the range sphere, the StageCam, the ghost
var _view_pin_rev := 0  # the rev of view_pin.json that was gone to last: each is gone to once
var _view_pin_mtime := -1  # the file's modified time when it was last read
var _viewing_pin := false  # a pin is being gone to (a scene change, the game's own restore): no second one starts
var _viewing_ms := 0  # when that began
var _stage_cam: Camera3D
var _stage_from: Camera3D  # the game's camera while the StageCam is current
var _stage_via_scrub := false  # the StageCam came with a right-drag in F3: it goes when F3 goes
var _paused_by_handwave := false  # StageCam paused the tree: it is given back as it was
var _director_held := false  # hold_director() is active while StageCam or Scrubber freezes the view
var _fly := false  # the right button is held in StageCam: WASD QE fly, the mouse looks
var _fly_moved := false
var _fly_mouse := Input.MOUSE_MODE_VISIBLE
var _frozen: Node  # not null while a note has the keys and the game is held (by the adapter, or by a pause already on)
var _f2_down := false
var _demo := ""
var _shot := ""
var _repro := ""  # --handwave-repro=<id>: the ticket to restore
var _ticket_busy := false  # a [B] bundle is being written (it waits one frame for its picture)
var _assets: PackedStringArray = []
var _asset_cats := {}  # asset path -> the picker's category
var _harness_dormant := false


func _ready() -> void:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	if not OS.is_debug_build():
		queue_free()
		return
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)  # handwave_boot.gd sets this script on a node already in the tree and calls _ready by hand: the engine's own switch for _input is not thrown then
	for bind: Array in [[MARK, MARK_KEY], [TOGGLE, KEY_F2], [SCRUB, KEY_F3], [ASK, ASK_KEY]]:
		if not InputMap.has_action(bind[0]):  # the project's own binding stands; with none, F4, F2, F3 and F6
			InputMap.add_action(bind[0])
			var key := InputEventKey.new()
			key.physical_keycode = bind[1]
			InputMap.action_add_event(bind[0], key)
	if "--handwave-selfcheck" in args or "--stagehand-selfcheck" in args:
		_unwatched = true
		_selfcheck.call_deferred()
		return
	for arg: String in args:
		if arg.begins_with("--handwave-dropin"):  # the 60-second drop-in check: what the overlay finds in this project, as one line
			adapter = Adapter.use(get_tree().current_scene)
			_state_of = Callable(adapter, "actor_state")
			_activate_runtime()
			_dropin.call_deferred(arg.trim_prefix("--handwave-dropin").trim_prefix("="))
			return
	adapter = Adapter.use(get_tree().current_scene)  # the project's adapter, found by path; the defaults without one
	T.apply(adapter.theme_overrides())
	_state_of = Callable(adapter, "actor_state")
	for arg: String in args:
		if arg.begins_with("--handwave-demo="):
			_demo = arg.trim_prefix("--handwave-demo=")
		elif arg.begins_with("--stagehand-demo="):
			_demo = arg.trim_prefix("--stagehand-demo=")
		elif arg.begins_with("--handwave-shot="):
			_shot = arg.trim_prefix("--handwave-shot=")
		elif arg.begins_with("--stagehand-shot="):
			_shot = arg.trim_prefix("--stagehand-shot=")
		elif arg == "--handwave" or arg == "--stagehand":
			open = true
	_repro = Repro.id_from_args(args)
	if _is_test_harness(args):
		_harness_dormant = true
		set_process(false)
		return
	_activate_runtime()
	if _demo != "":
		_run_demo.call_deferred()
	elif _repro != "":
		_run_repro.call_deferred()


func _is_test_harness(args: PackedStringArray) -> bool:
	for arg: String in args:
		if arg.begins_with("--handwave") or arg.begins_with("--stagehand"):
			return false
	var tree_script := get_tree().get_script() as Script
	if tree_script != null and String(tree_script.resource_path).begins_with("res://tests/"):
		return true
	var cur := get_tree().current_scene
	if cur != null and String(cur.scene_file_path).begins_with("res://tests/"):
		return true
	for arg: String in args:
		if arg.begins_with("res://tests/") or arg.begins_with("tests/"):
			return true
	return false


func _activate_runtime() -> void:
	_harness_dormant = false
	var out := Pins.out_dir_from_args()
	Pins.guard(out if out != "" else Pins.default_dir())  # before the first picture is written: the editor must import none
	Catalog.use(out if out != "" else Pins.default_dir())
	pins = Pins.new(out)
	patch = Patch.new(out)
	tags = Tags.new(out)
	mirror = Mirror.new(out)
	checklist = Checklist.new(out)
	inbox = Inbox.new(out)
	bookmarks = Bookmarks.new(out)
	tools = Pins.hud_mode(pins.dir) == "tools"
	_load_recent()
	if provenance_mode() == "always":
		Src.arm(get_tree())
	if not get_tree().node_added.is_connected(_on_tree_changed):
		get_tree().node_added.connect(_on_tree_changed)
	if not get_tree().node_removed.is_connected(_on_node_removed):
		get_tree().node_removed.connect(_on_node_removed)
	if ui == null:
		ui = Ui.new(self)
		add_child(ui)
	ui.visible = false
	set_process(true)
	var plugins: Variant = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	if not (plugins is PackedStringArray and "res://addons/handwave_gd/plugin.cfg" in (plugins as PackedStringArray)):
		print("handwave.gd: its editor plugin is off, so a release export keeps the addon's files. Turn it on in Project Settings > Plugins, or run: python3 addons/handwave_gd/cli/handwave.py init")


func _stop_rumble() -> void:
	for pad: int in Input.get_connected_joypads():
		Input.stop_joy_vibration(pad)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_stop_rumble()
		if scrub != null and scrub.frozen and is_inside_tree():
			_scrub_exit()
		if stage and is_inside_tree():
			_stage_exit()
		if _director_held and adapter != null:
			_director_held = false
			adapter.hold_director(view, false)
		if Engine.time_scale <= 0.0:
			Engine.time_scale = 1.0


func _exit_tree() -> void:
	## Nothing here takes a node out of another parent or frees a node that has one. At quit the root is busy removing
	## its children: a remove_child() on it fails, and a free() of a node that still has a parent crashes the engine.
	## The rig is our own child and is freed with us. When it sits in a game's SubViewport it is queued: a deferred
	## free is safe, and at quit that viewport frees it itself.
	_stop_rumble()
	if _fly:
		Input.mouse_mode = _fly_mouse
	if _mouse_was >= 0:
		Input.mouse_mode = _mouse_was as Input.MouseMode
		_mouse_was = -1
	if _paused_by_handwave and is_inside_tree():
		get_tree().paused = false
	_paused_by_handwave = false
	if _director_held and adapter != null:
		adapter.hold_director(view, false)
	_director_held = false
	if muted:  # the game's sound as it was before our Mute
		muted = false
		if AudioServer.bus_count > 0:
			AudioServer.set_bus_mute(0, _mute_was)
	if mirror != null:
		mirror.close()  # the last state says the game left
	_prop_nodes.clear()  # under the rig: freed with it
	proposal.clear()
	stage = false
	_fly = false
	if _rig != null and is_instance_valid(_rig) and _rig.get_parent() != null and _rig.get_parent() != self:
		_rig.queue_free()
	_rig = null
	_heat_node = null
	_sphere = null
	_stage_cam = null
	_stage_from = null
	if carrying():  # the node itself is the game's: it shows again (its stand-in goes with the rig)
		_carry_restore(ghost.carry)
	ghost.clear()
	if scrub != null:
		scrub.clear()
	locked.clear()
	hover.clear()
	volumes.clear()
	faults.clear()
	nodes = []  # by the setter: the lights go with them
	view.clear()
	gizmo.release()


func _dropin(drop: String) -> void:
	for i in 20:
		await get_tree().process_frame
	var check: Variant = load(SELFCHECK)
	print("HANDWAVE_DROPIN %s" % JSON.stringify(check.dropin(self, drop)))
	get_tree().quit(0)


func _selfcheck() -> void:
	await get_tree().process_frame
	var check: Variant = load(SELFCHECK)
	check.begin()
	check.checks(self)
	await check.drawn(self)  # on real frames, after the checks that step the overlay by hand
	await check.project(self)  # the project's own (HandwaveAdapter.selfcheck), with its adapter and its scene
	var failed: int = check.finish()
	get_tree().quit(1 if failed > 0 else 0)


func _on_node_removed(n: Node) -> void:
	_gone = true
	_on_tree_changed(n)


func _on_tree_changed(n: Node) -> void:
	_nodes_added += 1
	if _nodes_added_site == "" and is_instance_valid(n) and not Pick.is_own(n):
		if n.has_meta(&"src"):
			var s: Variant = n.get_meta(&"src")
			if s is Dictionary and String((s as Dictionary).get("at", "")) != "":
				_nodes_added_site = String((s as Dictionary).at)
		elif n.scene_file_path != "":
			_nodes_added_site = n.scene_file_path.get_file()
	if ui != null and ui.thumbs != null and ui.thumbs.is_ancestor_of(n):  # a preview being rendered: not the game's world
		return
	if n is Node3D and not n.is_in_group(Pick.GROUP) and not (_rig != null and is_instance_valid(_rig) and _rig.is_ancestor_of(n)):  # the rig's are ours
		_dirty = true
		_look_due = true
		if not _applying and patch.count(String(scene.get("key", ""))) > 0:  # a builder made nodes again: the patch goes back on
			_reapply_due_ms = Time.get_ticks_msec() + 100


# --- Frame

func _process(_delta: float) -> void:
	if ui == null:
		return
	if get_index() != get_parent().get_child_count() - 1:  # last under the root: our _input runs before the game's
		get_parent().move_child(self, -1)
	_sanitize_view()
	_drop_freed()
	var now := Time.get_ticks_msec()
	var dt := clampf(float(now - _last_ms) / 1000.0, 0.0, 0.25) if _last_ms > 0 else 0.0  # real time: a paused or slowed game does not stall the HUD
	var frame_ms := float(now - _last_ms) if _last_ms > 0 else 0.0  # unclamped: a hitch is a long frame
	_last_ms = now
	_nodes_added_frame = _nodes_added
	_nodes_added = 0
	_nodes_added_site_frame = _nodes_added_site
	_nodes_added_site = ""
	_tick += 1
	Meter.flicker_tick(get_tree(), float(now) / 1000.0)  # real time: a light flickers in StageCam too, while it is tuned
	var poll_due := now - _last_poll_ms >= POLL_MS
	var busy := open or not _pin_draft.is_empty() or scrub.frozen
	var running := get_tree().current_scene
	var running_id := running.get_instance_id() if running != null else 0
	if running_id != _scene_id:  # another scene runs
		stop_beacon()
		_scene_id = running_id
		_dirty = true
		_look_due = true
		if carrying():
			cancel_ghost()
		measure = {}  # its ends were in the other scene
	if poll_due and (busy or recording or beacon != null or tracking) and not stage:  # the game made another camera current, or took the view's viewport away: no node was added
		var port: Variant = view.get("viewport")
		var port_cam: Camera3D = (port as Viewport).get_camera_3d() if port != null and is_instance_valid(port) else null
		var port_cam_id := port_cam.get_instance_id() if port_cam != null else 0
		if port_cam_id != _port_cam or _freed(port):
			_port_cam = port_cam_id
			_dirty = true
			_look_due = true
	if poll_due and (tracking or beacon != null) and not _look_due:
		# An adapter can change rooms without changing the tree. Reuse the view while it is current.
		var here := Src.scene_of(view)
		if here.get("key") != scene.get("key") or here.get("room") != scene.get("room"):
			_dirty = true
			_look_due = true
		else:
			scene = here
	if busy:
		var kids := get_tree().root.get_child_count()
		if kids != _root_kids:  # a node came to or left the root (a HUD layer, a viewport): one count, no walk
			_root_kids = kids
			_dirty = true
		if _dirty:
			_refresh_view()
	elif _look_due and poll_due:  # collapsed: never a walk of the world, unless the scene it finds has a patch to put on
		_scene_look()
	if _reapply_due_ms >= 0 and now >= _reapply_due_ms:
		_reapply_due_ms = -1
		_quiet_hitch()
		if _dirty:
			_refresh_view()
		_apply_patch()
	if poll_due:
		_last_poll_ms = now
		if not comparing:
			_poll_files()
		_probe_combat()
	if beacon != null and not beacon.update(self):
		stop_beacon()
	if poll_due and mirror != null and not scene.is_empty():
		if open:
			_sync_proposals()
			mirror.write_state(_live_state(), false, now)
		elif tracking and now >= _next_track_ms:
			_publish_track(now)
	if bookmarks != null and bookmarks.any_auto:  # all three criteria off: nothing is looked at
		_auto_tick(now, frame_ms)
	if not _pulse.is_empty() and now - int(_pulse.t0) > PULSE_MS:
		_pulse = {}
		draw_rev += 1
	if (open or ui.ask_open) and not _fly:
		_free_mouse()
	if comparing and not (open and Input.is_physical_key_pressed(KEY_QUOTELEFT)):  # the key went up where we did not see it
		compare(false)
	if _save_due_ms >= 0 and now >= _save_due_ms and not comparing:
		_save_due_ms = -1
		patch.save()
		_flush_tweaked_proposal()
		if patch.merged > 0:
			ui.toast("Saved over a newer file: kept %d scene%s another writer added" % [patch.merged, "" if patch.merged == 1 else "s"], true)
	if _heat_due_ms >= 0 and now >= _heat_due_ms:
		_heat_due_ms = -1
		_build_heat()
	_freeze(_typing())
	var arrows := open and stage and not locked.is_empty() and locked.get("subject") != null and not scrub.frozen
	if arrows != get_tree().root.has_meta(&"handwave_arrows"):
		if arrows:
			get_tree().root.set_meta(&"handwave_arrows", true)
		else:
			get_tree().root.remove_meta(&"handwave_arrows")
	ui.visible = open or ui.ask_open or not _pin_draft.is_empty() or ui.toast_left > 0.0 or scrub.frozen or ui.todo_peek_active() or beacon != null or tracking
	var live_perf := {}
	if not scrub.frozen and not stage and not get_tree().paused and not comparing:
		if _perf_skip_frames > 0:
			_perf_skip_frames -= 1
		elif frame_ms > 0.0 and now >= _auto_quiet_until_ms:
			var p_draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var p_prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			var p_objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
			scrub.record_perf(frame_ms, p_draws, p_prims, p_objs, _nodes_added_frame, _nodes_added_site_frame, now)
			live_perf = {"frame_ms": frame_ms, "draws": p_draws, "primitives": p_prims, "objects": p_objs,
					"nodes_added": _nodes_added_frame, "site": _nodes_added_site_frame}
	if scrub.frozen:
		scrub.play_tick(_game_cam(), view, adapter)
	elif recording and not stage and (not get_tree().paused or adapter.director_live(view)):  # after the game's own _process: this frame's final state
		scrub.record(_game_cam(), adapter.combat_phase(view), adapter.combat_round(view), _state_of, adapter.capture_frame(view), live_perf)
	if view.get("viewport") == null or not is_instance_valid(view.viewport):
		if ui.visible:
			ui.refresh(dt)
		return
	if not open and not ui.visible and not recording and ghost.is_empty() and not (_sphere != null and is_instance_valid(_sphere) and _sphere.visible):
		return  # collapsed and idle: nothing below has work
	var has_3d := view.get("cam") != null and is_instance_valid(view.cam)
	var on_ui := open and _over_ui()
	if open and not _fly and not gizmo.dragging and _pin_draft.is_empty() and not on_ui and (hands_on() or mode == Mode.PIN):
		# The hover is picked again only when what it depends on moved: the mouse, the camera, Shift (meter as a sprite)
		# or the scene (_hover_stale). A still mouse over a still view costs no ray.
		var cam_xf := (view.cam as Camera3D).global_transform if has_3d else Transform3D()
		var shift := Input.is_key_pressed(KEY_SHIFT)
		if _tick % 3 == 0 and (_hover_stale or _mouse.distance_squared_to(_hover_mouse) >= HOVER_PX2 or cam_xf != _hover_cam or shift != _hover_shift):
			_hover_stale = false
			_hover_mouse = _mouse
			_hover_cam = cam_xf
			_hover_shift = shift
			_hover_pick()
	elif (_fly or on_ui or not (hands_on() or mode == Mode.PIN)) and not hover.is_empty():
		hover = {}
		_hover_stale = true
		draw_rev += 1
	if not locked.is_empty():
		if _freed(locked.get("subject")):  # freed in this very frame, after _drop_freed looked
			locked = {}
			draw_rev += 1
		elif _tick % 12 == 0 and _light_sig(locked) != _locked_sig:  # the reading is kept until the node or a light changed
			_remeasure(locked)
	if _movable(locked):  # a locked node always has its handles
		if locked.subject is Node3D and has_3d:
			gizmo.place(view, _anchor(locked), upright_euler(_values(locked).rot).y)
			if not gizmo.dragging:
				gizmo.handles = _zone_handles()
				gizmo.hover(view, _mouse)
		elif locked.subject is CanvasItem:
			gizmo.handles.clear()
			gizmo.place2(((locked.hit as Dictionary).rect as Rect2).get_center() if (locked.hit as Dictionary).has("rect") else _canvas_screen(locked.subject))
			if not gizmo.dragging:
				gizmo.hover2(_mouse)
	if _fly and stage and _stage_cam != null and is_instance_valid(_stage_cam):
		stage_fly(Vector3(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
				float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)),
				float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))), Vector2.ZERO, dt, Input.is_key_pressed(KEY_SHIFT))
	if carrying():  # carried only while its node is alive, locked and in a 3D view: anything else puts it back
		var c: Dictionary = ghost.carry
		if _freed(c.node) or _freed(ghost.get("node")) or locked.get("subject") != c.node or not has_3d or not open:
			cancel_ghost()
		elif (c.node as Node3D).visible:  # a patch put on again showed it: one of the two is drawn
			(c.node as Node3D).visible = false
	if has_3d and not ghost.is_empty() and not _fly and not _over_ui():
		_ghost_track()
	if has_3d and measuring and not _fly and not _over_ui() and _tick % 2 == 0:
		_measure_track()
	if has_3d and overlap_on and open and now >= _overlap_due_ms:
		_refresh_overlap()
	if has_3d and matte_on and open and _tick % 3 == 1:
		var matte_sig := [_mouse, (view.cam as Camera3D).global_transform, locked.get("key", ""), locked.get("screen"), scrub.at, scrub.frozen].hash()
		if matte_sig != _matte_sig or matte.is_empty():  # the texels are read again when the mouse, the camera, the lock or the frame is another
			_matte_sig = matte_sig
			_refresh_matte()
			draw_rev += 1
	if has_3d or _sphere != null:
		_place_sphere()
	if ui.visible:  # collapsed, with no toast: the HUD lays nothing out and draws nothing
		ui.thumbs.spacing = 4 if _fly else 1  # a preview loads a scene on the main thread: fewer of them while the camera flies
		ui.refresh(dt)


func _find_view() -> void:
	## Which adapter and which view (no walk of the world: detect_view passes over every Node3D).
	var chosen := Adapter.use(get_tree().current_scene)
	if chosen != adapter:  # another scene, another adapter (or none): its look and its state names
		adapter = chosen
		T.apply(adapter.theme_overrides())
		_state_of = Callable(adapter, "actor_state")
		if ui != null:
			ui.restyle()
	view = Pick.find_view(get_tree())
	if stage and view.get("cam") != null and _stage_cam != null and is_instance_valid(_stage_cam) and _stage_cam.current:
		view.cam = _stage_cam  # an adapter may name the game's own camera: while it flies, the StageCam is the view's


func _scene_look() -> void:
	## Collapsed, after the tree changed: the view and the scene's key are found again, which costs no walk. The world
	## is walked (_refresh_view) only when the scene is another one and the patch holds entries for it; else that waits
	## for F2. _dirty stays set, so the open overlay walks before it shows anything.
	_look_due = false
	_find_view()
	var now := Src.scene_of(view)
	if now.get("key") == scene.get("key") and now.get("room") == scene.get("room"):
		return
	if patch.count(String(now.get("key", ""))) > 0:
		_refresh_view()
		return
	scene = now
	locked = {}
	hover = {}
	nodes = []
	cancel_ghost()


func _refresh_view() -> void:
	_quiet_hitch()  # a walk of the world: our long frame
	_dirty = false
	_look_due = false
	_hover_stale = true
	draw_rev += 1
	_find_view()
	_gather()
	for l: Light3D in lights:  # a light a scene file gives a flicker (metadata/handwave_flicker, as promote writes it)
		if l.has_meta(&"handwave_flicker") and not l.is_in_group(Meter.FLICKER_GROUP):
			Meter.arm_flicker(l)
	var now := Src.scene_of(view)
	if now.get("key") != scene.get("key") or now.get("room") != scene.get("room"):
		scene = now
		locked = {}
		hover = {}
		cancel_ghost()
		measure = {}  # its ends were in the other scene
		_flush_tweaked_proposal()
		_tweaked_prop = {}
		active_bookmark = ""
		_clear_proposal()  # another scene: its own proposals show at the next poll
		_apply_patch()
		if view.get("cam") != null:
			_heat_soon(50)
			_overlap_due_ms = 0
	scene = now


func _poll_files() -> void:
	var before_scenes: Dictionary = (patch.doc.scenes as Dictionary).duplicate(true)
	if patch.poll():
		var rev := int(patch.doc.rev)
		var by := String(patch.doc.get("by", ""))
		var diff := patch_diff_summary(String(scene.get("key", "")), before_scenes, patch.doc.scenes as Dictionary, by, rev)
		if by != Patch.WRITER and not before_scenes.is_empty():
			_push_undo({"kind": "patch", "scenes": before_scenes})
		var n := _apply_patch()
		var msg := String(diff.text) if String(diff.text) != "" else "Applied patch rev %d · %d change%s" % [rev, n, "" if n == 1 else "s"]
		var focus_key := String(diff.focus_key)
		if not patch.orphans.is_empty():
			ui.toast(msg, true)
		elif focus_key != "" and focus_key != "env" and node_of(focus_key) != null:
			ui.toast_action(msg + " · Ctrl+Z undoes", "Focus", locate.bind(focus_key), 5.0)
		else:
			ui.toast(msg + (" · Ctrl+Z undoes" if by != Patch.WRITER else ""))
		_heat_soon(50)
		_overlap_due_ms = 0
		_hover_stale = true
		draw_rev += 1
		_quiet_hitch()  # the nodes the patch moved: our own long frame, no hitch
	var was_open := pins.pins.filter(func(pin: Dictionary) -> bool: return not Pins.is_done(pin)).map(func(pin: Dictionary) -> int: return int(pin.id))
	var had := pins.pins.map(func(pin: Dictionary) -> int: return int(pin.id))
	if pins.poll():
		draw_rev += 1
		var came := pins.pins.filter(func(pin: Dictionary) -> bool: return Pins.is_agent(pin) and not Pins.is_done(pin) and not (int(pin.id) in had))
		if not came.is_empty() and tools:  # Compact Playtest says nothing of an agent's pins. An agent pinned something (`handwave.py add-pin`): said once, as it arrives
			ui.toast("QA: %d new pin%s from %s · Pins drawer, QA Agent" % [came.size(), "" if came.size() == 1 else "s", str((came[-1] as Dictionary).get("by", "an agent"))])
		var cleared := pins.pins.filter(func(pin: Dictionary) -> bool: return Pins.is_done(pin) and int(pin.id) in was_open)
		if cleared.size() == 1:
			ui.toast("✓ Pin #%d resolved — cleared from screen" % int((cleared[0] as Dictionary).id), false, true)
		elif cleared.size() > 1:
			ui.toast("✓ %d pins resolved — cleared from screen" % cleared.size(), false, true)
	if checklist != null and checklist.poll():
		draw_rev += 1
		if not checklist.items.is_empty() and (open or ui.todo_pinned):
			var c := checklist.counts()
			if int(c.pending) > 0:
				ui.toast("Playtest todo: %d item%s to test" % [int(c.pending), "" if int(c.pending) == 1 else "s"])
	if inbox != null:
		var ib := inbox.poll()
		if bool(ib.req_changed) or bool(ib.agent_changed):
			draw_rev += 1
		var replies: Array = ib.get("new_replies", [])
		if not replies.is_empty():
			if ui != null and ui.ask_open:
				inbox.mark_read()
			elif ui != null:
				var last: Dictionary = replies[-1]
				var preview := String(last.get("text", "")).strip_edges()
				if preview.length() > 64:
					preview = preview.substr(0, 61) + "..."
				ui.toast_action("Agent: \"%s\"" % preview, "Open", open_ask, 6.0)
	if _tick > Repro.SETTLE:  # a game that just started builds its scene first
		_poll_view_pin()
		if bookmarks != null:
			var bm_pol := bookmarks.poll()
			if bool(bm_pol.changed):
				draw_rev += 1
			var bm_req: Dictionary = bm_pol.get("request", {}) if bm_pol.get("request") is Dictionary else {}
			if not bm_req.is_empty() and not _handling_bm_req and not _capturing_bookmarks:
				_handling_bm_req = true
				_handle_bookmark_request(bm_req)
			_poll_pending_capture()


## @handwave:action view-pin-poll — twice a second, collapsed too: view_pin.json (the editor panel's ▶ In Game, `handwave.py view-pin <id>`) is looked at by its modified time; a rev that was not gone to yet and whose time is not up opens the overlay and goes to its pin (handwave_repro.gd's view_pin)
func _poll_view_pin() -> void:
	var path := pins.dir.path_join(Pins.VIEW_FILE)
	if not FileAccess.file_exists(path):
		_view_pin_rev = 0  # the folder was cleared: the next file counts from 1 again
		return
	if (_viewing_pin and Time.get_ticks_msec() - _viewing_ms < VIEW_PIN_STUCK_MS) or Pins.locked(path) or Pins.quiet(path, _view_pin_mtime):
		return
	var stamp := int(FileAccess.get_modified_time(path))
	var doc: Variant = Pins.read_json(path).get("doc")
	if not (doc is Dictionary):
		return  # half a file: looked at again at the next poll
	_view_pin_mtime = stamp
	if int((doc as Dictionary).get("rev", 0)) <= _view_pin_rev or float((doc as Dictionary).get("expires", 0.0)) <= Time.get_unix_time_from_system() \
			or not ((doc as Dictionary).get("pin") is Dictionary):
		return
	_view_pin_rev = int((doc as Dictionary).rev)
	_viewing_pin = true
	_viewing_ms = Time.get_ticks_msec()
	_go_to_pin((doc as Dictionary).pin)


func _go_to_pin(pin: Dictionary) -> void:
	## A coroutine: the pin's scene and the game's own state may take frames. It starts at the next frame's start,
	## where a game's own coroutines go on too: the game may take its world out of the tree at once, and what is left
	## of this frame (the rest of _process, the HUD's draw) still reads the view it has.
	await get_tree().process_frame
	if scrub.frozen:
		toggle_scrub()
	if not open:
		set_open(true)
	if not tools:  # a developer asked for it (the editor's ▶ In Game, view-pin): the workspace, for this run
		set_tools(true, false)
	var got: Dictionary = await Repro.view_pin(self, pin)
	_viewing_pin = false
	print("HANDWAVE_VIEW_PIN id=%s ok=%s key=%s locked=%s camera=%s scene_changed=%s%s" % [got.id, got.ok, got.key, got.locked, got.camera, got.scene,
			" why=%s" % got.why if String(got.why) != "" else ""])


func pulse_at(at: Vector3) -> void:
	## Test's pulse, on a point: it rises 1.2 m from it.
	_pulse = {"t0": Time.get_ticks_msec(), "path": PackedVector3Array([at, at + Vector3.UP * 1.2]), "tint": T.CYAN}
	draw_rev += 1


func _save_soon() -> void:
	_save_due_ms = Time.get_ticks_msec() + SAVE_AFTER_MS
	_heat_soon(SAVE_AFTER_MS)
	_overlap_due_ms = 0


func _heat_soon(ms: int) -> void:
	if heat:
		_heat_due_ms = Time.get_ticks_msec() + ms


func _apply_patch() -> int:
	if view.get("viewport") == null or scene.is_empty():  # a 2D or UI view too: its `set` entries name Node2Ds and Controls
		return 0
	if _dirty and patch.count(String(scene.key)) > 0 and view.get("cam") != null:  # collapsed, the walk was put off: the patch needs every node
		_gather()
		_dirty = false
	_applying = true
	var n := patch.apply(view, nodes, scene.key)
	_applying = false
	if _dirty and view.get("cam") != null:  # an add or a swap made nodes: they are candidates from now
		_gather()
		_dirty = false
	return n


func _gather() -> void:
	## Walks the view's world: the picker's candidates, and (for HandwaveAdapter.ground_height) the wide flat meshes
	## a thing can stand on, as "floors" in the view.
	var none: Array[Node3D] = []
	nodes = Pick.gather(view) if view.get("cam") != null else none
	var floors: Array[AABB] = []
	for n: Node3D in nodes:
		if not (n is MeshInstance3D or n is CSGShape3D) or not n.is_visible_in_tree() or (n is MeshInstance3D and ((n as MeshInstance3D).mesh == null or Pick.card_material(n) != null)):
			continue
		var box := n.global_transform * (n as VisualInstance3D).get_aabb()
		if box.size.x >= Adapter.FLOOR_MIN and box.size.z >= Adapter.FLOOR_MIN and box.size.y <= maxf(0.6, minf(box.size.x, box.size.z) * FLOOR_FLAT):
			floors.append(box)
	view["floors"] = floors
	_regather_zones()


## @handwave:action mouse-free — F2 in a game that captured or hid the mouse: the pointer is shown while the overlay is open, and the game's mouse mode comes back when it closes
func _free_mouse(mode: int = Input.mouse_mode) -> void:
	## `mode`: the game's mouse mode now (a check passes one in: a headless run holds none).
	if mode != Input.MOUSE_MODE_CAPTURED and mode != Input.MOUSE_MODE_CONFINED_HIDDEN:
		return
	if _mouse_was < 0:
		_mouse_was = mode
		if ui != null:
			ui.toast("Mouse freed while Handwave is open · F2 gives it back to the game")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _typing() -> bool:
	return ui != null and get_viewport().gui_get_focus_owner() is LineEdit and ui.is_ancestor_of(get_viewport().gui_get_focus_owner())


func _text_has_keys() -> bool:
	## A text box has the keys, ours or the game's own (a console, a name field): Del and Backspace are its to use.
	var at := get_viewport().gui_get_focus_owner()
	return at is LineEdit or at is TextEdit


func _freeze(on: bool) -> void:
	## While a note or a filter has the keys, the game must not read them. The adapter stops what it knows how to stop;
	## with no adapter for it, the tree is paused (and given back as it was). The scrubber's own pause is left alone.
	if on == (_frozen != null or _note_paused):
		return
	if on:
		if adapter.freeze_gameplay(view, true):
			_frozen = self  # the adapter holds it
		elif not scrub.frozen and not get_tree().paused:
			_note_paused = true
			get_tree().paused = true
		else:
			_frozen = self
	else:
		if _note_paused:
			_note_paused = false
			get_tree().paused = false
		else:
			adapter.freeze_gameplay(view, false)
		_frozen = null


func _over_ui() -> bool:
	var at := get_viewport().gui_get_hovered_control()
	return at != null and ui.is_ancestor_of(at) and at.mouse_filter != Control.MOUSE_FILTER_IGNORE


# --- Picking and targets

func _hits_at(screen: Vector2) -> Array[Dictionary]:
	if view.get("cam") == null:
		return Pick.pick_all(get_tree(), view, nodes, screen, ui)
	var r := Pick.ray(view, screen)
	var hits := Pick.cast(view, nodes, r[0], r[1])
	if wiring():  # a zone has no mesh: it is met here, and it comes before what stands inside it
		var met := Zones.hit(zones, r[0], r[1])
		met.append_array(hits)
		hits = met
	if hits.is_empty():
		var ground := Pick.floor_hit(view, r[0], r[1])
		if not ground.is_empty():
			hits.append(ground)
	return hits


func _hover_pick() -> void:
	## The target under the mouse, with the quick light reading (no shadow rays): a click reads it in full.
	var hits := _hits_at(_mouse)
	hover = _target(hits[0], 0, hits.size(), Input.is_key_pressed(KEY_SHIFT), true) if not hits.is_empty() else {}
	draw_rev += 1


func _target(hit: Dictionary, k: int, of: int, as_sprite := false, peek := false) -> Dictionary:
	## Everything the inspector shows about a hit (3D, 2D or UI). `peek`: a passing hover, metered without shadow rays.
	var raw: Variant = hit.get("node")
	var node: Node = raw if raw is Node else null
	var subject: Node = null
	if node != null:
		subject = Src.subject(node as Node3D, view) if node is Node3D else Src.subject_of(node, view)
	var t := {"hit": hit, "node": node, "subject": subject, "src": {}, "key": "", "layer": k, "of": of, "as_sprite": as_sprite}
	hit.subject = subject
	if subject != null:
		t.src = Src.describe(subject, view)
		t.key = String(subject.get_meta(&"swap_of", t.src.key))
		if hit.has("index"):
			t.key += "#%d" % hit.index
		if subject is Node3D:
			t.box = _box_of(t)
	_remeasure(t, not peek)
	return t


func _box_of(t: Dictionary) -> AABB:
	var hit: Dictionary = t.hit
	if hit.kind == "batch":
		var mm := (t.node as MultiMeshInstance3D).multimesh
		return (t.node as Node3D).global_transform * mm.get_instance_transform(int(hit.index)) * mm.mesh.get_aabb()
	if hit.kind == "merged":
		return AABB((hit.pos as Vector3) - Vector3.ONE * 0.3, Vector3.ONE * 0.6)
	var as_zone := Zones.describe(t.subject)
	if not as_zone.is_empty() and as_zone.has("xf") and String(as_zone.kind) != "carrier":
		return Zones.bounds(as_zone)
	return Pick.bounds(t.subject)


func _anchor(t: Dictionary) -> Vector3:
	## Where the gizmo sits: the node's origin, or the batch element's.
	var hit: Dictionary = t.hit
	if hit.kind == "batch":
		var mm := (t.node as MultiMeshInstance3D).multimesh
		return ((t.node as Node3D).global_transform * mm.get_instance_transform(int(hit.index))).origin
	return (t.subject as Node3D).global_position


## @handwave:sensor light — the meter's reading of a target (Meter.measure, or HandwaveAdapter.measure_light); `weak` is its WEAK line
func _remeasure(t: Dictionary, cast_shadows := true) -> void:
	## `cast_shadows` false: the hover's reading, from distances and angles alone. The locked target's is the full one,
	## and it is kept until _light_sig() says the node or a light changed.
	draw_rev += 1
	if is_same(t, locked):
		_locked_sig = _light_sig(t)
	var hit: Dictionary = t.hit
	var raw_node: Variant = t.get("node")
	if not is_instance_valid(raw_node):  # none, or freed by a scene change: the spot is read as a sprite standing there
		raw_node = null
	if not (raw_node is Node3D) and not hit.has("pos"):
		if hit.get("kind", "") == "ui":
			t.shade = {}
			t.reading = {}
			return
		var port := view.get("viewport") as Viewport
		if port != null and hit.has("pos2d"):
			t.shade = {}
			t.reading = Meter.measure_2d(port, hit.pos2d)
		else:
			t.shade = {}
			t.reading = {}
		return
	var node: Node3D = raw_node as Node3D
	var at: Vector3 = hit.pos
	var shade: Dictionary
	if node is Light3D:  # a light: what it and its neighbours do for a sprite standing under it
		at = Vector3(node.global_position.x, Pick.floor_y(view, node.global_position.x, node.global_position.z, 0.0) + Meter.SPRITE_Y, node.global_position.z)
		shade = Meter.sprite_shading(view, nodes)
		shade.tag = "sprite · lit"
	elif t.as_sprite or node == null:
		at = (hit.pos as Vector3) + Vector3(0.0, Meter.SPRITE_Y, 0.0)
		shade = Meter.sprite_shading(view, nodes)
	else:
		shade = Meter.shading(view, node, hit.normal)
	var own := adapter.measure_light(view, at, t)  # a world with its own lighter: the reading is its own
	if not own.is_empty():
		t.reading = own
		return
	t.shade = shade
	t.reading = Meter.measure(view, nodes, at, shade, {"exclude": t.subject, "weak": weak}, cast_shadows)


func _light_sig(t: Dictionary) -> int:
	## What a target's light reading depends on, as one number: where the node stands, and each light's place, turn,
	## base energy, reach, falloff, shadow switch and visibility. A flicker changes none of them. A 2D or UI target's
	## reading has no rays: it is read again twice a second.
	var sub: Variant = t.get("subject")
	if not is_instance_valid(sub) or not (sub is Node3D):
		return _tick / 30
	var parts: Array = [(sub as Node3D).global_transform, weak, (t.hit as Dictionary).get("pos"), lights.size()]
	for raw in lights:  # untyped, and tested before it is a Light3D: a scene change may have freed one
		if not is_instance_valid(raw):
			continue
		var l := raw as Light3D
		parts.append(l.global_transform)
		parts.append(Meter.base_energy(l))
		parts.append(l.shadow_enabled)
		parts.append(l.is_visible_in_tree())
		if l is OmniLight3D:
			parts.append(Vector2((l as OmniLight3D).omni_range, (l as OmniLight3D).omni_attenuation))
		elif l is SpotLight3D:
			parts.append(Vector3((l as SpotLight3D).spot_range, (l as SpotLight3D).spot_attenuation, (l as SpotLight3D).spot_angle))
	return parts.hash()


func _lock(t: Dictionary) -> void:
	if not bool((t.get("reading", {}) as Dictionary).get("shadows", true)):  # it came from a hover: now in full
		_remeasure(t)
	if t.get("subject") is CanvasItem:
		Src.index_canvas(view)  # a twin's key is numbered there, the way a patch will find it
		t.key = String((t.subject.get_meta(&"src", {}) as Dictionary).get("key", t.key))
		t.at2 = _canvas_screen(t.subject)
	locked = t
	locked.pair = paired_light(t)
	_locked_sig = _light_sig(t)
	draw_rev += 1
	_pin_focus = -1
	picking_target = ""
	gizmo.release()
	gizmo.handles = _zone_handles()
	ui.sync_light()


func _lock_node(n: Node3D) -> void:
	## Locks a node we know (a new light, a demo's target), as if its middle had been clicked.
	var box := Pick.bounds(n)
	var at := n.global_position if n is Light3D else box.get_center()
	if n is Area3D or n is Marker3D:
		at = n.global_position
	_lock(_target({"node": n, "kind": "light" if n is Light3D else ("zone" if n is Area3D or n is Marker3D else "mesh"), "t": 0.0, "pos": at, "normal": Vector3.UP}, 0, 1))


# --- Input. Compact Playtest (F2 open, `tools` off) takes F1, F2, F3, Esc when it closes something, Ctrl+Z and Ctrl+Y,
# and the click of Pin object: every other key and click is the game's. Tools adds Live (the game runs):
# Space, 1 2 4, K, L and the pointer. Director state (StageCam, or F3's freeze) adds the single keys. A note or a
# filter being typed has every key. Mark moment's action and the pin clicks work collapsed too.

func director() -> bool:
	## The game is held by us (StageCam, or F3's freeze): the single keys are Handwave's.
	return stage or scrub.frozen


## @handwave:action hands-on — true while the developer's workspace has the keys and the pointer: Tools, StageCam, or F3's freeze. False in Compact Playtest: Space, the digits, the letters and a plain click are then the game's
func hands_on() -> bool:
	return tools or director()


func _input(event: InputEvent) -> void:
	if ui == null:
		if _harness_dormant and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and is_key(event as InputEventKey, TOGGLE):
			_key(event)
		return
	_sanitize_view()  # input comes before _process: a node freed at the end of the last frame is let go before a key or a click names it
	_drop_freed()
	if event.is_action_pressed(MARK) and not _typing() and _pin_draft.is_empty():  # a key or a pad button, open or collapsed
		mark_moment()
		_eat()
		return
	if event.is_action_pressed(ASK) and not _typing() and _pin_draft.is_empty():  # F6, open or collapsed: quick Ask box
		toggle_ask()
		_eat()
		return
	if event is InputEventMouseMotion:
		if _fly:  # the mouse looks; the cursor stays where the drag began
			var by := (event as InputEventMouseMotion).relative
			if by.length() > 1.0:
				_fly_moved = true
			stage_fly(Vector3.ZERO, by, 0.0)
			_eat()
			return
		_mouse = (event as InputEventMouseMotion).position
		if _wp_drag >= 0:
			var spot: Variant = _world_under(_mouse)
			if spot != null:
				move_waypoint(_wp_drag, spot)
			_eat()
			return
		if gizmo.dragging:
			_drag_to(_mouse)
			_eat()
		return
	if event is InputEventKey:
		if _key(event):
			_eat()
	elif event is InputEventMouseButton:
		if not _fly:
			_mouse = (event as InputEventMouseButton).position
		if _button(event):
			_eat()


static func is_key(event: InputEventKey, action: StringName) -> bool:
	## The key of one of our Input Map actions (handwave_toggle, handwave_scrub), pressed or let go, whatever else is held.
	return InputMap.has_action(action) and event.is_action(action)


## @handwave:action keys — the key map; true when the key was Handwave's. Peek: F1, F2, F3, Shift+F5, Space, Ctrl+Z, Ctrl+Y, Ctrl+D, Ctrl+M, Del and Backspace (with a node locked), Esc (when it closes something: a carried node, a measured span, the tape), and while the Behavior drawer shows K (the eyedropper) and, on a trigger zone, L (Place wired light). StageCam or F3: also 1 2 L H O M C Shift+C G P B U F5 Home and the locked node's nudges (R carries it). A project adds a key in the last match.
func _key(event: InputEventKey) -> bool:
	var code := event.physical_keycode
	if is_key(event, TOGGLE):
		_f2_down = event.pressed
	if _typing() or not _pin_draft.is_empty():  # the text has the keys; Esc cancels
		if event.pressed and code == KEY_ESCAPE:
			if ui.ask_open:
				close_ask()
			ui.close_popups()
			_cancel_pin()
			return true
		return false
	if not event.pressed:
		if code == KEY_QUOTELEFT and comparing:
			compare(false)
			return true
		return false
	if is_key(event, TOGGLE) and not event.echo:
		if _harness_dormant:
			_activate_runtime()
		set_open(not open)
		return true
	if code == KEY_BACKSPACE and _f2_down:
		_drop_last_pin()
		return true
	if code == KEY_F5 and event.shift_pressed:
		reload_scene_code()
		return true
	if is_key(event, SCRUB) and not event.echo:  # freeze and scrub, open or collapsed
		toggle_scrub()
		return true
	if not open and not scrub.frozen:  # collapsed: F2, F3 and the pin clicks only
		return false
	if code == KEY_F1:
		if not event.echo:
			toggle_help()
		return true
	if not hands_on():  # Compact Playtest: what is left is the game's, but for an undo and an Esc that closes something of ours
		if event.ctrl_pressed and code in [KEY_Z, KEY_Y]:
			if code == KEY_Y or event.shift_pressed:
				redo()
			else:
				undo()
			return true
		if code == KEY_ESCAPE:
			if ui.ask_open:
				close_ask()
				return true
			if ui.close_popups() or ui.close_todo() or ui.close_drawer():
				return true
			if mode == Mode.PIN:  # Pin object, not used
				set_mode(Mode.SELECT)
				return true
		return false
	if code == KEY_QUOTELEFT and open and not event.ctrl_pressed:
		if not event.echo:
			compare(true)
		return true
	if event.alt_pressed and not event.ctrl_pressed and not event.shift_pressed and not event.meta_pressed:
		if code >= KEY_1 and code <= KEY_9 and view.get("cam") != null:
			if not event.echo:
				view_bookmark_index(code - KEY_1)
			return true
		if code == KEY_B and view.get("cam") != null:
			if not event.echo:
				save_bookmark()
			return true
	if code in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT] and not event.ctrl_pressed and not event.alt_pressed and not proposal.is_empty():
		var delta := -1 if code == KEY_BRACKETLEFT else 1
		if (proposal.get("variants", []) as Array).size() > 1:
			if not event.echo:
				cycle_proposal_variant(delta)
			return true
		if int(proposal.get("total", 1)) > 1:
			if not event.echo:
				step_proposal(delta)
			return true
	if _fly and code in FLY_KEYS:  # StageCam reads them from Input each frame
		return true
	if not ghost.is_empty() and _ghost_key(code, event):
		return true
	if scrub.frozen and not event.ctrl_pressed and _scrub_key(code, event):  # the scrubber has its keys first (Space plays)
		return true
	if code == KEY_SPACE and not event.ctrl_pressed and not event.alt_pressed:
		if not event.echo:
			toggle_stage()
		return true
	if event.ctrl_pressed:
		if code == KEY_Z and event.shift_pressed or code == KEY_Y:
			redo()
			return true
		if code == KEY_Z:
			undo()
			return true
		if code == KEY_D and not locked.is_empty():
			duplicate_locked()
			return true
		if code == KEY_M and not event.shift_pressed and not event.alt_pressed:
			if not event.echo:
				toggle_mute()
			return true
		return false
	if code in [KEY_DELETE, KEY_BACKSPACE] and not locked.is_empty() and locked.get("subject") != null and not carrying():
		if _text_has_keys():  # the game's own text box: the key is its
			return false
		if not event.echo:
			delete_locked()
		return true
	if code == KEY_ESCAPE:  # the nearest thing to close; with none, Esc is the game's
		if ui.close_popups() or ui.close_bookmarks() or ui.close_todo() or ui.close_drawer():
			return true
		if picking_target != "":
			picking_target = ""
			draw_rev += 1
			return true
		if placing_waypoints:
			placing_waypoints = false
			return true
		if measuring:  # the span first, then the tape itself
			if not clear_measure():
				toggle_measure()
			return true
		if not locked.is_empty():
			locked = {}
			draw_rev += 1
			gizmo.release()
			return true
		if matte_on:
			matte_on = false
			return true
		if stage:
			_stage_exit()
			return true
		return false
	if open and code in [KEY_1, KEY_2, KEY_4] and not _text_has_keys() and not (event.ctrl_pressed or event.alt_pressed or event.shift_pressed or event.meta_pressed):
		set_mode(code - KEY_0)  # the strip shows these three, so they are ours whenever F2 is open, in Live too
		return true
	if open and code == KEY_K and can_pick_target() and not _text_has_keys() and not (event.ctrl_pressed or event.alt_pressed or event.shift_pressed or event.meta_pressed):
		if not event.echo:  # the Behavior drawer's Pick pill names this key, so it is ours while that drawer shows
			toggle_pick_target()
		return true
	if open and code == KEY_L and can_wire_light() and not _text_has_keys() and not (event.ctrl_pressed or event.alt_pressed or event.shift_pressed or event.meta_pressed):
		if not event.echo:  # the Behavior drawer's Place wired light pill names this key; with no trigger zone locked, L is the light rings'
			wire_light_here()
		return true
	if not director():  # Live: every other key is the game's
		return false
	if code == KEY_HOME and stage:
		stage_home()
		return true
	if not locked.is_empty() and locked.get("subject") != null and not carrying() and _locked_key(code, event):
		return true
	match code:
		KEY_1, KEY_2, KEY_4:
			set_mode(code - KEY_0)
		KEY_L:
			toggle_light()
		KEY_H:
			toggle_heat()
		KEY_M:
			toggle_matte()
		KEY_O:
			toggle_overlap()
		KEY_C:
			if event.shift_pressed:
				part_neighbours()
			else:
				clear_overlap()
		KEY_P:
			pin_frame()
		KEY_G:
			snap_to_ground(event.shift_pressed)
		KEY_T:
			if not event.echo:
				cycle_snap()
		KEY_U:
			if not event.echo and view.get("cam") != null:
				toggle_measure()
		KEY_B:
			if not event.echo:
				file_issue()
		KEY_F5:
			reload()
		_:
			return false
	return true


func set_open(on: bool) -> void:
	## F2. Closing gives back everything that was taken: the ghost, the StageCam, the pause.
	open = on
	draw_rev += 1
	if open:
		_dirty = true  # the world is walked before the first frame it shows
		_hover_stale = true
		_last_poll_ms = -POLL_MS  # the files and the live state at the next frame, not half a second on
		_free_mouse()
		if provenance_mode() == "on_open":  # from the first open on: a node built before it has no builder line
			Src.arm(get_tree())
		return
	compare(false)
	if _mouse_was >= 0:
		Input.mouse_mode = _mouse_was as Input.MouseMode
		_mouse_was = -1
	help_on = false
	hover = {}
	gizmo.release()
	playtest_proposal = false
	active_bookmark = ""
	_ask_from_closed = false
	if ui.ask_open:
		ui.close_ask()
	ui.close_bookmarks()
	ui.close_popups()
	cancel_ghost()
	picking_target = ""
	measuring = false
	measure = {}
	_clear_proposal()
	if stage:
		_stage_exit()
	if tracking:
		_publish_track(Time.get_ticks_msec(), true)
	elif mirror != null and mirror.writes > 0:  # the last open snapshot is stale
		mirror.write_state(_live_state(), true)


## @handwave:action hud-tools — the compact bar's Tools pill and the workspace's Playtest pill: set_tools(true) opens the whole workspace (the strip, the card, the bottom bar, the sensors, the single keys), set_tools(false) goes back to Compact Playtest and lets go of what the workspace held (the lock, a ghost, the sensors, a proposal). The choice is kept in editor_state.json (`hud`), so the next run opens the same HUD; `remember` false changes this run only
func set_tools(on: bool, remember := true) -> void:
	tools = on
	draw_rev += 1
	_hover_stale = true
	if ui != null:
		ui.pin_filter = 0 if on else 1  # Tools lists every pin; Playtest the person's own
	if not on:
		locked = {}
		hover = {}
		gizmo.release()
		cancel_ghost()
		picking_target = ""
		placing_waypoints = false
		playtest_proposal = false
		active_bookmark = ""
		_clear_proposal()
		if ui != null:
			ui.close_bookmarks()
			ui.close_popups()
		if stage:
			_stage_exit()
		if mode == Mode.WIRE:
			set_mode(Mode.SELECT)
		if light_on:
			toggle_light()
		if heat:
			toggle_heat()
		if overlap_on:
			toggle_overlap()
		matte_on = false
		measuring = false
		measure = {}
	if remember and pins != null:
		Pins.write_hud_mode(pins.dir, "tools" if on else "playtest")


## @handwave:action pin-object — the compact bar's Pin object pill: the next click on the world pins what is under it (its note opens), as Ctrl+Click does at any time; a second press, or Esc, lets go
func pin_object() -> void:
	set_mode(Mode.SELECT if mode == Mode.PIN else Mode.PIN)
	if mode == Mode.PIN:
		ui.toast("Click what you want to pin · Esc cancels")


## @handwave:action nudge — the locked node's keys in StageCam: arrows, PgUp/PgDn, , . turn (one Angle Snap step when a step is chosen), X and Shift+X flip up and back, V turns it half round, - = scale (each a patch edit), R carries it (begin_carry); a Node2D or a Control moves in canvas pixels
func _locked_key(code: Key, event: InputEventKey) -> bool:
	if not _movable(locked):
		return false
	var flat := locked.subject is CanvasItem
	var step := (1.0 if flat else Gizmo.NUDGE) * (5.0 if event.shift_pressed else 1.0)
	if event.alt_pressed:
		step = 0.1 if flat else 0.01
	var right := Vector3.RIGHT
	var away := Vector3.DOWN  # on a canvas, "away" is up the screen: -y
	if flat:
		away = Vector3(0.0, -1.0, 0.0)
	else:
		var cam := view.get("cam") as Camera3D
		if cam == null:
			return false
		right = Vector3(cam.global_basis.x.x, 0.0, cam.global_basis.x.z).normalized()
		away = Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized()
	match code:
		KEY_LEFT: _nudge(-right * step)
		KEY_RIGHT: _nudge(right * step)
		KEY_UP: _nudge(away * step)
		KEY_DOWN: _nudge(-away * step)
		KEY_PAGEUP:
			if flat:
				return false
			_nudge(Vector3.UP * step)
		KEY_PAGEDOWN:
			if flat:
				return false
			_nudge(Vector3.DOWN * step)
		KEY_COMMA, KEY_PERIOD:
			var yaw: float = (_values(locked).rot as Vector3).y
			_turn(_stepped(yaw, -1.0 if code == KEY_COMMA else 1.0, 5.0 if event.shift_pressed else Gizmo.YAW_STEP) - yaw)
		KEY_X:
			if flat:
				return false
			if not event.echo:
				flip_up(-1.0 if event.shift_pressed else 1.0)
		KEY_V:
			if flat:
				return false
			if not event.echo:
				flip_yaw()
		KEY_MINUS: _scale_by(1.0 / Gizmo.SCALE_STEP)
		KEY_EQUAL: _scale_by(Gizmo.SCALE_STEP)
		KEY_R:
			if flat:
				return false
			if not event.echo:
				begin_carry()
		_: return false
	return true


## @handwave:action provenance-mode — when the builder line of a node built in code is captured: the ProjectSetting handwave/provenance/mode. `always` (the default) from the start of the run; `on_open` from the first F2 on, so a game pays nothing until then; `off` never, and a pin names its scene file only
func provenance_mode() -> String:
	return String(ProjectSettings.get_setting(PROVENANCE, "always"))


## @handwave:action collapsed-ctrl-click — true when Ctrl+Click pins (and Ctrl+Shift+Click freezes) with the overlay collapsed: the ProjectSetting handwave/input/allow_collapsed_ctrl_click, on by default. A game whose own controls use Ctrl+Click turns it off; with the overlay open the click always pins
func collapsed_ctrl_click() -> bool:
	return bool(ProjectSettings.get_setting(COLLAPSED_CTRL_CLICK, true))


## @handwave:action pointer — true when the click was Handwave's. Click locks (and grabs a handle of the locked node), Alt+Click picks through, Ctrl+Click pins, Ctrl+Shift+Click freezes, Ctrl+RightClick drops a pin; with a ghost: Click stamps, Shift+Click stamps and stays, RightClick cancels (a carried node: Click drops it, RightClick puts it back); with Measure on, Click sets an end of the tape; in StageCam a held right button flies
func _button(event: InputEventMouseButton) -> bool:
	var b := event.button_index
	if not event.pressed:
		if b == MOUSE_BUTTON_LEFT and _wp_drag >= 0:
			_wp_drag = -1
			_drag_before = null
			return true
		if b == MOUSE_BUTTON_LEFT and gizmo.dragging:
			gizmo.release()
			_drag_before = null
			return true
		if b == MOUSE_BUTTON_RIGHT and _fly:
			var tapped := not _fly_moved
			_fly_stop()
			if tapped:  # a right click that flew nowhere: the ghost's cancel
				cancel_ghost()
			return true
		return false
	if _over_ui() or (open and adapter.keeps_click(view, event.position)):  # ours has it, or the game keeps it (its own HUD button)
		return false
	if not _pin_draft.is_empty():  # a click outside the note cancels it
		_cancel_pin()
		return true
	var ctrl_click := event.ctrl_pressed and (open or collapsed_ctrl_click())  # collapsed, a game that uses Ctrl+Click turns it off
	var middle := b == MOUSE_BUTTON_MIDDLE and open  # collapsed, a middle click is always the game's
	if _dirty and (ctrl_click or middle):  # collapsed, a pin click: the walk that was put off
		_refresh_view()
	var has_3d := view.get("cam") != null
	if has_3d:
		if b == MOUSE_BUTTON_LEFT and ctrl_click and event.shift_pressed:  # freeze, and straight to the texels under the cursor
			freeze_at(event.position)
			return true
		if (b == MOUSE_BUTTON_LEFT and ctrl_click) or middle:
			_begin_pin(event.position)
			return true
		if b == MOUSE_BUTTON_RIGHT and event.ctrl_pressed:  # only on a pin's disc: elsewhere the click is the game's
			var id := _pin_at(event.position)
			if id >= 0:
				delete_pin(id)
				return true
			return false
	if not open or view.get("viewport") == null:
		return false
	if not hands_on():  # Compact Playtest: a click is the game's, but for the one Pin object waits for
		if b == MOUSE_BUTTON_LEFT and mode == Mode.PIN and has_3d:
			_begin_pin(event.position)
			set_mode(Mode.SELECT)
			return true
		return false
	if b == MOUSE_BUTTON_RIGHT:
		if director() and has_3d:  # hold to fly; in F3 the StageCam comes with the first drag
			if not stage:
				_stage_enter()
				_stage_via_scrub = true
			_fly_start()
			return true
		if not ghost.is_empty():
			cancel_ghost()
			return true
		if picking_target != "":
			picking_target = ""
			draw_rev += 1
			return true
		if placing_waypoints:
			placing_waypoints = false
			return true
		return false
	if b in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var up := b == MOUSE_BUTTON_WHEEL_UP
		if _fly:
			stage_speed = clampf(stage_speed * (1.25 if up else 0.8), 0.25, 60.0)
			ui.mini("Fly %.1f m/s" % stage_speed, _mouse)
			return true
		if not ghost.is_empty():
			ghost.yaw = _stepped(float(ghost.yaw), 1.0 if up else -1.0, Gizmo.YAW_STEP)
			return true
		if _movable(locked) and event.position.distance_to(_gizmo_screen()) < Gizmo.ARM_PX:
			_scale_by(Gizmo.SCALE_STEP if up else 1.0 / Gizmo.SCALE_STEP)
			return true
		return false
	if b != MOUSE_BUTTON_LEFT:
		return false
	if not ghost.is_empty():
		stamp_ghost(event.shift_pressed)
		return true
	if measuring and has_3d:  # the tape: each click is an end
		measure_click(event.position)
		return true
	if picking_target != "" and has_3d:  # the eyedropper: the click names the target, it locks nothing
		pick_target_at(event.position)
		return true
	if wiring() and has_3d and not locked.is_empty():
		var at_puck := waypoint_at(event.position)
		if at_puck >= 0:  # a press on a puck holds it: the mouse moves it over the ground
			_wp_drag = at_puck
			_drag_before = patch.doc.scenes.duplicate(true)
			return true
		if placing_waypoints:
			var spot: Variant = _world_under(event.position)
			if spot != null:
				add_waypoint(spot)
			return true
	if _grab_gizmo(event.position, event.alt_pressed):
		return true
	if mode == Mode.PIN and has_3d:
		_begin_pin(event.position)
		return true
	var hits := _hits_at(event.position)
	draw_rev += 1
	if hits.is_empty():
		locked = {}
		return true
	var k := 0
	if event.alt_pressed:  # pick through: the next layer under the same spot
		k = (int(_cycle.k) + 1) % hits.size() if event.position.distance_to(_cycle.at) <= 6.0 else mini(1, hits.size() - 1)
		_cycle = {"at": event.position, "k": k}
		ui.mini("Layer %d/%d" % [k + 1, hits.size()], event.position)
	else:
		_cycle = {"at": event.position, "k": 0}
	var t := _target(hits[k], k, hits.size(), event.shift_pressed)
	if t.subject == null and not event.shift_pressed:
		locked = {}
		return true
	_lock(t)
	return true


static func _movable(t: Dictionary) -> bool:
	## The target has a node the gizmo can move: a Node3D, a Node2D or a Control.
	var sub: Variant = t.get("subject")
	return sub != null and is_instance_valid(sub) and (sub is Node3D or sub is Node2D or sub is Control)


func _gizmo_screen() -> Vector2:
	## Where the locked node's handles meet, in the window (far off when it is behind the camera).
	if gizmo.flat:
		return gizmo.origin2
	return Pick.to_screen(view, gizmo.origin) if view.get("cam") != null and not Gizmo.behind(view, gizmo.origin) else Vector2.INF


func _grab_gizmo(at: Vector2, alt := false) -> bool:
	## A press on a handle of the locked node starts a drag: no mode to choose first.
	if not _movable(locked):
		return false
	var held := gizmo.grab2(at) if gizmo.flat else (view.get("cam") != null and gizmo.grab(view, at))
	if held:
		_drag_before = patch.doc.scenes.duplicate(true)
		_drag_from = _values(locked)
		_grab_mouse = at
		_drag_live = false
		_dup_drag = alt and not gizmo.flat and gizmo.part in ["x", "y", "z", "xz"]
		_pair = {}
		if gizmo.part.begins_with("size:"):  # a zone's size handle: what the zone was, to size it from
			var entry := _wire_entry(locked)
			var size: Variant = entry.get("zone_size")
			var at_pos: Variant = entry.get("pos")
			_drag_zone = {"size": Patch._v3(size) if size is Array else Zones.SIZE, "pos": Patch._v3(at_pos) if at_pos is Array else (locked.subject as Node3D).global_position,
					"scale": (locked.subject as Node3D).global_basis.get_scale(), "axis": gizmo._handle.axis, "i": int(gizmo._handle.i)}
		var lamp := paired_light(locked) if not _dup_drag and gizmo.part != "scale" and not gizmo.part.begins_with("size:") else null
		if lamp != null:
			_pair = {"light": lamp, "key": String(lamp.get_meta(&"swap_of", Src.describe(lamp, view).key)), "from": lamp.global_position, "about": _anchor(locked)}
	return held


static func is_lamp(n: Node) -> bool:
	## A prop that carries a light by its name or its asset's: a lamp, a lantern, a candle, a torch, a sconce, a hearth.
	return n != null and (Adapter.has_word(String(n.name), LAMP_WORDS) or Adapter.has_word(String(n.get_meta(&"asset", n.scene_file_path)).get_file().get_basename(), LAMP_WORDS))


## @handwave:sensor light-pair — the light that belongs to a lamp prop: the nearest Light3D that is not under the prop and stands within PAIR_M of its box (paired_light). A drag of the prop moves and turns that light with it, as one undo step; Alt held leaves the light where it is. What counts as a lamp is is_lamp() (LAMP_WORDS)
func paired_light(t: Dictionary) -> Light3D:
	var sub := t.get("subject") as Node3D if is_instance_valid(t.get("subject")) else null
	if sub == null or sub is Light3D or not t.has("box") or not is_lamp(sub):
		return null
	var reach := (t.box as AABB).grow(PAIR_M)
	var mid := (t.box as AABB).get_center()
	var best: Light3D = null
	for raw in lights:  # untyped, and tested before it is a Light3D: a scene change may have freed one
		if not is_instance_valid(raw):
			continue
		var l := raw as Light3D
		if not (l is DirectionalLight3D) and l.is_visible_in_tree() and not sub.is_ancestor_of(l) and reach.has_point(l.global_position) \
				and (best == null or l.global_position.distance_squared_to(mid) < best.global_position.distance_squared_to(mid)):
			best = l
	return best


func _pair_write(at: Vector3) -> void:
	## The paired light's place into the patch (not yet applied: the prop's own edit applies both).
	var key := String(_pair.key)
	if key.begins_with("add:"):
		var add := patch.find_add(scene.key, key.trim_prefix("add:"))
		if not add.is_empty():
			add.pos = Pins.v3(at)
	else:
		patch.set_fields(scene.key, key, {"pos": Pins.v3(at)})


func _canvas_screen(n: CanvasItem) -> Vector2:
	## A canvas node's origin, as a window position.
	return Pick.from_view(view, n.get_global_transform_with_canvas().origin)


func _eat() -> void:
	get_viewport().set_input_as_handled()


# --- Edits to the locked node (each is a patch entry: nothing is session-only)

func _values(t: Dictionary) -> Dictionary:
	## The locked node's transform as the patch would hold it: world values, or the batch's own for an element. A
	## Node2D's or a Control's are its global 2D values, carried as (x, y, 0), (0, degrees, 0) and (sx, sy, 1).
	var hit: Dictionary = t.hit
	if hit.kind == "batch":
		var mmi := t.node as MultiMeshInstance3D
		var whole := mmi.global_transform if mmi.is_inside_tree() else Transform3D.IDENTITY
		var xf := mmi.multimesh.get_instance_transform(int(hit.index))
		var shown: Variant = patch.instance_shown(String(scene.get("key", "")), String(t.get("key", "")), whole) if patch != null else null
		if shown is Transform3D:  # a piece the patch hides has a zero basis: its values are the ones it shows with
			xf = shown
		var world_xf := whole * xf
		var e := world_xf.basis.orthonormalized().get_euler() if not is_zero_approx(world_xf.basis.determinant()) else Vector3.ZERO
		return {"pos": world_xf.origin, "rot": Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z)), "scale": xf.basis.get_scale()}
	var raw_sub: Variant = t.get("subject")
	if raw_sub is CanvasItem:
		var v := Patch.canvas_values(raw_sub)
		return {"pos": Vector3(v.pos.x, v.pos.y, 0.0), "rot": Vector3(0.0, v.rot, 0.0), "scale": Vector3(v.scale.x, v.scale.y, 1.0)}
	var n: Node3D = raw_sub as Node3D
	return {"pos": n.global_position, "rot": n.global_rotation_degrees, "scale": n.scale}


func _flat() -> bool:
	return locked.get("subject") is CanvasItem


func _pos_field(p: Vector3) -> Dictionary:
	return {"pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]} if _flat() else {"pos": Pins.v3(p)}


func _rot_field(r: Vector3) -> Dictionary:
	return {"rot_deg": snappedf(r.y, 0.01)} if _flat() else {"rot_deg": Pins.v3(r)}


func _scale_field(sc: Vector3) -> Dictionary:
	return {"scale": [snappedf(sc.x, 0.001), snappedf(sc.y, 0.001)]} if _flat() else {"scale": Pins.v3(sc)}


func _can_edit() -> bool:
	if not _movable(locked) or comparing:
		return false
	var why := adapter.can_edit(locked)
	if why != "":
		ui.toast(why, true)
		return false
	return true


func _only_3d(what: String) -> bool:
	## True (with a toast) when the locked node is a Node2D or a Control and `what` is a 3D verb.
	if _flat():
		ui.toast("%s works on a 3D node" % what, true)
		return true
	return false


## @handwave:action edit — every live change to the locked node goes through here into handwave_patch.json
func edit(fields: Dictionary, snapshot := true) -> void:
	## Writes fields for the locked node into the patch, applies it, and saves soon.
	if not _can_edit():
		return
	_sync_patch()
	if snapshot:
		_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	var key: String = locked.key
	if key.begins_with("add:"):
		patch.find_add(scene.key, key.trim_prefix("add:")).merge(fields, true)
	else:
		patch.set_fields(scene.key, key, _with_src(fields, locked))
	_after_edit()


func _with_src(fields: Dictionary, t: Dictionary) -> Dictionary:
	## The fields, with the node's provenance beside them (`src`: {at, fn}): a scene built at run time is in no
	## .tscn, so the entry itself tells `promote` which builder line made the node. It changes nothing in the game.
	var src: Dictionary = t.get("src", {})
	var at := String(src.get("at", ""))
	if at == "" or at == "untagged" or at == Patch.FILE:
		return fields
	var out := fields.duplicate()
	out["src"] = {"at": at, "fn": String(src.get("fn", ""))}
	return out


func _sync_patch() -> void:
	## Before an edit goes into doc: take in what another writer put in the file since the last poll, so the edit lands
	## on the newest patch and the save does not stomp it.
	if _save_due_ms < 0 and patch.poll():
		_apply_patch()


func _after_edit() -> void:
	_edit_rev += 1
	if not _tweaked_prop.is_empty() and String(_tweaked_prop.get("scene", "")) == String(scene.get("key", "")):
		_tweaked_prop["dirty"] = true
	_apply_patch()
	_save_soon()
	_hover_stale = true
	draw_rev += 1
	if locked.is_empty() or locked.get("subject") == null or not is_instance_valid(locked.subject):
		return
	if _flat():  # the outline follows the node (a turn or a scale leaves its shape as it was picked)
		var now := _canvas_screen(locked.subject)
		if (locked.hit as Dictionary).has("rect"):
			(locked.hit as Dictionary).rect = Rect2(((locked.hit as Dictionary).rect as Rect2).position + now - (locked.get("at2", now) as Vector2), ((locked.hit as Dictionary).rect as Rect2).size)
		locked.at2 = now
		return
	locked.box = _box_of(locked)
	locked.pair = paired_light(locked)
	if (locked.hit as Dictionary).kind != "batch":
		(locked.hit as Dictionary).pos = (locked.subject as Node3D).global_position if locked.node is Light3D else (locked.box as AABB).get_center()
	_remeasure(locked)


func _local(delta: Vector3) -> Vector3:
	## World delta as world delta (Patch converts world coordinates for batch elements through their parent transform).
	return delta


func _nudge(delta: Vector3) -> void:
	if _can_edit():
		edit(_pos_field((_values(locked).pos as Vector3) + _local(delta)))


func _turn(deg: float) -> void:
	if _can_edit():
		var rot: Vector3 = _values(locked).rot
		edit(_rot_field(Vector3(rot.x, wrapf(rot.y + deg, -180.0, 180.0), rot.z)))


## @handwave:action pitch — the locked 3D node's turn about x: flip_up(1) stands a flat prop up (x + 90 degrees, [X], the card's Flip +90), flip_up(-1) lays it back ([Shift+X], Flip −90), the gizmo's red ring drags it. Its y and z stay as they are, so it tips the way it faces; the patch's `rot_deg` holds all three
func flip_up(way := 1.0) -> void:
	if _can_edit() and not _only_3d("Flip"):
		var rot := upright_euler(_values(locked).rot)
		edit(_rot_field(Vector3(wrapf(rot.x + 90.0 * way, -180.0, 180.0), rot.y, rot.z)))


## @handwave:action flip-yaw — the locked 3D node, or one piece of a batch, turned half a turn about the world's y: it faces the other way where it stands ([V] in StageCam, the card's Flip 180). Its `rot_deg` in the patch holds the turn; a second press turns it back
func flip_yaw() -> void:
	if not _only_3d("Flip 180"):
		_turn(180.0)


static func upright_euler(rot: Vector3) -> Vector3:
	## The same turn, in degrees, with its roll within a quarter turn. A node pitched past 90 degrees reads back with
	## its y and z half a turn round (x 135 reads as 45, 180, 180): a further pitch on those would tip it the other way.
	if absf(wrapf(rot.z, -180.0, 180.0)) <= 90.0:
		return rot
	return Vector3(wrapf(180.0 - rot.x, -180.0, 180.0), wrapf(rot.y + 180.0, -180.0, 180.0), wrapf(rot.z + 180.0, -180.0, 180.0))


## @handwave:action angle-snap — the step a turn lands on: cycle_snap() goes Off, 5, 15, 45, 90 degrees ([T] in StageCam, the strip's Snap pill). A chosen step holds for the yaw ring, the pitch ring, the , and . keys and the ghost's Q, E and wheel; with Off, Shift held on a ring snaps to 15. snap_angles() (the card's Snap Angles) rounds the locked node's x, y and z to the step (15 with Off). The step is the session's: no file holds it
func cycle_snap() -> void:
	snap_deg = SNAPS[(SNAPS.find(snap_deg) + 1) % SNAPS.size()]
	draw_rev += 1
	ui.toast("Angle Snap %d°: rings, , . and the ghost turn in steps of it" % roundi(snap_deg) if snap_deg > 0.0 else "Angle Snap off: hold Shift on a ring for 15° steps")


func snap_label() -> String:
	return "Snap %d°" % roundi(snap_deg) if snap_deg > 0.0 else "Snap Off"


func snap_step(shift := false) -> float:
	## What a ring's drag snaps to: the chosen step; with Off, YAW_SNAP while Shift is held, else nothing (0).
	return snap_deg if snap_deg > 0.0 else (YAW_SNAP if shift else 0.0)


func _stepped(angle: float, way: float, free: float) -> float:
	## An angle one key press on (`way` is 1 or -1): `free` degrees with Angle Snap off, else one step, onto its multiple.
	return wrapf(snappedf(angle + way * snap_deg, snap_deg) if snap_deg > 0.0 else angle + way * free, -180.0, 180.0)


func snap_angles() -> void:
	if not _can_edit():
		return
	var by := snap_step(true)
	var rot: Vector3 = _values(locked).rot
	edit(_rot_field(Vector3(wrapf(snappedf(rot.x, by), -180.0, 180.0), wrapf(snappedf(rot.y, by), -180.0, 180.0), wrapf(snappedf(rot.z, by), -180.0, 180.0))))


func _scale_by(f: float) -> void:
	if _can_edit():
		edit(_scale_field((_values(locked).scale as Vector3) * f))


## @handwave:action scale_slider — the locked node's size: scale_to(x) makes its scale's x that value and keeps the shape (the card's Size slider), reset_scale() is 1, 1, 1 (the [1x] pill), _scale_by() is one step (- =, the [−] [+] pills, the wheel on the gizmo); each is the patch's `scale`
func scale_to(size: float, snapshot := true) -> void:
	if not _movable(locked):
		return
	var sc: Vector3 = _values(locked).scale
	var from := sc.x if absf(sc.x) > 0.0001 else 1.0
	edit(_scale_field(sc * (size / from)), snapshot)


func reset_scale() -> void:
	if _movable(locked):
		edit(_scale_field(Vector3.ONE))


## @handwave:action tint — a locked sprite's, Node2D's or Control's `modulate` ("#rrggbbaa" in its `set`): the card's Tint picker; reset_tint() takes the field out again, so the node has the colour it was built with
func can_tint() -> bool:
	var sub: Variant = locked.get("subject")
	return sub != null and is_instance_valid(sub) and (sub is SpriteBase3D or sub is CanvasItem)


func reset_tint() -> void:
	if not can_tint() or not _can_edit():
		return
	var key: String = locked.key
	if key.begins_with("add:"):  # an add has no built colour to go back to
		edit({"modulate": "#ffffffff"})
		return
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	var sets: Dictionary = patch.section(scene.key).get("set", {})
	if sets.has(key):
		(sets[key] as Dictionary).erase("modulate")
		if Patch.bare(sets[key]):
			sets.erase(key)
	_after_edit()


## @handwave:action drag — a press on a handle of the locked node: nothing changes until the mouse went DEADZONE_PX (a click turns nothing); a ring (yaw or pitch) snaps to the Angle Snap step, or with Off to YAW_SNAP degrees while Shift is held; Alt at the press drags a copy (the node stays); a lamp's paired light moves with it
func _drag_to(mouse: Vector2, snap := Input.is_key_pressed(KEY_SHIFT), alone := Input.is_key_pressed(KEY_ALT)) -> void:
	var flat := gizmo.flat
	if not _drag_live:
		if mouse.distance_to(_grab_mouse) < DEADZONE_PX:
			return
		_drag_live = true
		if _dup_drag:  # the copy stands where the node stood, and takes the drag from here
			_dup_drag = false
			var was: Variant = locked.get("subject")
			duplicate_locked(0.0)
			if locked.get("subject") != was and _movable(locked):
				gizmo.place(view, _anchor(locked))
				if gizmo.grab(view, _grab_mouse):  # where the node was pressed: the copy is dragged from there
					_drag_before = null  # the copy's own undo step holds the drag too
					_drag_from = _values(locked)
			if not gizmo.dragging:
				return
	var change := {"scale": gizmo.scale_factor(mouse)} if gizmo.part == "scale" else ({"move2": gizmo.drag2(mouse)} if flat else gizmo.drag(view, mouse))
	if change.is_empty() or not _can_edit():
		return
	if _drag_before != null:  # one undo step a drag
		_push_undo({"kind": "patch", "scenes": _drag_before})
		_drag_before = null
	var with_light: bool = not _pair.is_empty() and not alone and is_instance_valid(_pair.get("light"))
	if with_light:
		_sync_patch()  # before the light's place is written: a newer file is taken in first, as edit() does
	if change.has("scale"):
		var sc: Vector3 = (_drag_from.scale as Vector3) * float(change.scale)
		edit(_scale_field(sc), false)
		ui.mini("%.2fx" % sc.x, mouse)
	elif change.has("size"):
		_resize_zone(String(change.size), float(change.extent), alone, mouse)
	elif flat:  # window pixels, in the node's own canvas (its CanvasLayer and Camera2D are in that transform)
		var by := (locked.subject as CanvasItem).get_canvas_transform().affine_inverse().basis_xform(Pick.to_view(view, change.move2) - Pick.to_view(view, Vector2.ZERO))
		edit(_pos_field((_drag_from.pos as Vector3) + Vector3(by.x, by.y, 0.0)), false)
	elif change.has("move"):
		if with_light:
			_pair_write((_pair.from as Vector3) + (change.move as Vector3))
		edit(_pos_field((_drag_from.pos as Vector3) + _local(change.move)), false)
	elif change.has("pitch_deg"):
		var rot := upright_euler(_drag_from.rot)
		var pitch := rot.x + float(change.pitch_deg)
		var by := snap_step(snap)
		if by > 0.0:
			pitch = snappedf(pitch, by)
			ui.mini("x %d° (snap)" % roundi(wrapf(pitch, -180.0, 180.0)), mouse)
		if with_light:  # the light goes over with the prop
			_pair_write((_pair.about as Vector3) + ((_pair.from as Vector3) - (_pair.about as Vector3)).rotated(gizmo.pitch_axis, deg_to_rad(pitch - rot.x)))
		edit(_rot_field(Vector3(wrapf(pitch, -180.0, 180.0), rot.y, rot.z)), false)
	else:
		var rot: Vector3 = _drag_from.rot
		var yaw := rot.y + float(change.yaw_deg)
		var by := snap_step(snap)
		if by > 0.0:
			yaw = snappedf(yaw, by)
			ui.mini("%d° (snap)" % roundi(wrapf(yaw, -180.0, 180.0)), mouse)
		if with_light:  # the light goes round the prop with it
			_pair_write((_pair.about as Vector3) + ((_pair.from as Vector3) - (_pair.about as Vector3)).rotated(Vector3.UP, deg_to_rad(yaw - rot.y)))
		edit(_rot_field(Vector3(rot.x, wrapf(yaw, -180.0, 180.0), rot.z)), false)


## @handwave:action snap — [G], the card's G Drop pill: the locked node's foot onto the highest surface under it (a table, a bar, a shelf), else the ground; [Shift+G] (snap_to_ground(true)): straight to the ground, past the furniture
func snap_to_ground(floor_only := false) -> void:
	## The surface is the first thing a ray meets going down from the middle of the node's box (the node itself left
	## out); with nothing under it, or `floor_only`, the walkable ground (HandwaveAdapter.ground_height).
	if not _can_edit() or _only_3d("Drop"):
		return
	var pos: Vector3 = _values(locked).pos
	var world := _anchor(locked)
	var box: AABB = locked.box
	var foot := box.position.y
	var ground := Pick.floor_y(view, world.x, world.z, 0.0)
	var onto := "the ground"
	if not floor_only:
		var mid := box.get_center()
		var hits := Pick.cast(view, nodes, Vector3(mid.x, maxf(foot + 0.05, mid.y), mid.z), Vector3.DOWN, {"lights": false, "boards": false, "exclude": locked.subject})
		if not hits.is_empty():
			ground = (hits[0].pos as Vector3).y
			var under := Src.subject(hits[0].node as Node3D, view)
			onto = String(under.name) if not String(under.name).begins_with("@") else under.get_class()
	edit({"pos": Pins.v3(pos + _local(Vector3(0.0, ground - foot, 0.0)))})
	ui.toast("Dropped onto %s · y %.2f%s" % [onto, ground, "" if floor_only else " · Shift+G: the ground"])


## @handwave:action hide — the card's Hide pill
func hide_locked() -> void:
	if not _can_edit():
		return
	if "#" in String(locked.key):  # one piece of a batch: the entry says whether it shows (the batch's node shows on)
		var entry: Dictionary = (patch.section(scene.key).get("set", {}) as Dictionary).get(locked.key, {})
		edit({"hidden": entry.get("hidden") != true})
	else:
		edit({"hidden": bool((locked.subject as Node).get("visible"))})


## @handwave:action delete — Del, Backspace, the card's Delete pill: the locked node goes. One the patch added leaves `add` and is freed; one the game built gets `delete: true` in its `set` (hidden, its process and its collisions off, never picked) and `promote` takes it out of its scene; one piece of a batch (a key with #i) gets `delete: true` too and is folded away where it stood. Ctrl+Z puts any of them back as it was; Ctrl+Y deletes it again
func delete_locked() -> void:
	if not _can_edit():
		return
	var key: String = locked.key
	var label := _name_of(locked) if not ("#" in key) else "piece %s of %s" % [key.get_slice("#", 1), _name_of(locked)]
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	if key.begins_with("add:"):
		patch.revert(scene.key, key)
	else:
		patch.set_fields(scene.key, key, _with_src({"delete": true}, locked))
		(patch.section(scene.key).get("swap", {}) as Dictionary).erase(key)  # a swapped prop: its stand-in goes with it
	locked = {}
	hover = {}
	gizmo.release()
	_after_edit()
	ui.sync_light()
	ui.toast("Deleted %s · Ctrl+Z puts it back" % label)


func deleted_here() -> int:
	## How many nodes of the scene on screen the patch deletes.
	return patch.deleted(String(scene.get("key", ""))).size() if patch != null else 0


## @handwave:action restore-deleted — the strip's Deleted (N) chip: every node of this scene the patch deletes comes back (one undo step)
func restore_deleted() -> void:
	if deleted_here() == 0:
		return
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	var n := patch.restore_deleted(scene.key)
	_after_edit()
	ui.toast("Restored %d deleted node%s · Ctrl+Z deletes %s again" % [n, "" if n == 1 else "s", "it" if n == 1 else "them"])


## @handwave:action help — F1, the strip's ? pill: the help card (every tool and its key, in short sentences)
func toggle_help() -> void:
	help_on = not help_on


## @handwave:action revert — the card's Revert pill
func revert_locked() -> void:
	if locked.is_empty() or locked.get("subject") == null:
		return
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	patch.revert(scene.key, locked.key)
	var was_add := String(locked.key).begins_with("add:")
	_after_edit()
	if was_add:
		locked = {}
	ui.sync_light()


## @handwave:action duplicate — Ctrl+D, the card's Dup pill: a copy of the locked thing as an `add`, where that thing stands in the world. One piece of a batch is copied from where the piece stands (not from its batch's origin), as a prop of the piece's asset
func duplicate_locked(aside := 0.5) -> void:
	## Ctrl+D: a copy as an `add`, half a metre to the camera's right (`aside` metres: 0 for a copy in place).
	if locked.is_empty() or locked.get("subject") == null or _only_3d("Dup"):
		return
	var n: Node3D = locked.subject
	var cam: Camera3D = view.cam
	var now := _values(locked)  # the locked thing's own place: a piece of a batch has its own, its batch's node stands elsewhere
	var at: Vector3 = (now.pos as Vector3) + Vector3(cam.global_basis.x.x, 0.0, cam.global_basis.x.z).normalized() * aside
	var entry := {}
	if n is Light3D:
		entry = light_entry(at, n as Light3D)
	else:
		var asset := dup_asset(locked)
		if asset == "":
			ui.toast("Only a light or a prop from a scene file can be duplicated", true)
			return
		var piece: bool = (locked.hit as Dictionary).kind == "batch"
		var size: Vector3 = (now.scale as Vector3) * (locked.node as Node3D).global_basis.get_scale() if piece else n.global_basis.get_scale()
		entry = {"cat": "prop", "asset": asset, "pos": Pins.v3(at), "rot_deg": Pins.v3(now.rot), "scale": Pins.v3(size)}
	_add(entry)


static func dup_asset(t: Dictionary) -> String:
	## The file a copy of a target is made from, or "": an add's asset, a scene instance's file; for one piece of a
	## batch the asset its src names, else the file its mesh came from.
	var n: Node3D = t.subject
	if n.is_in_group(Src.ADDED):
		return String(n.get_meta(&"asset", ""))
	if (t.hit as Dictionary).kind != "batch":
		return n.scene_file_path
	var mm := (t.node as MultiMeshInstance3D).multimesh
	for file: String in [String((t.get("src", {}) as Dictionary).get("asset", "")), mm.mesh.resource_path.get_slice("::", 0) if mm != null and mm.mesh != null else ""]:
		if file != "" and ResourceLoader.exists(file) and (load(file) is PackedScene or load(file) is Mesh):
			return file
	return ""


## @handwave:action compare — hold ` (backtick): the scene shows as it was built, with the patch set aside; let go and the edits are back. Nothing is written and no file is read while it is held
func compare(on: bool) -> void:
	if on == comparing or patch == null:
		return
	if on:
		if scene_edits() == 0:
			ui.toast("No patch edits in this scene to compare")
			return
		if _save_due_ms >= 0:  # what was just edited is saved before it is set aside
			_save_due_ms = -1
			patch.save()
		comparing = true
		_compare_kept = patch.doc.scenes
		patch.doc.scenes = {}
		locked = {}
		hover = {}
		gizmo.release()
		ui.toast("Before: the scene as built · let go of ` for your edits")
	else:
		comparing = false
		patch.doc.scenes = _compare_kept
		_compare_kept = null
	_apply_patch()
	_hover_stale = true
	draw_rev += 1


## @handwave:action edits-list — the bar's Edits (N) chip: edits() lists the scene's patch entries ({key, kind, words, scope: what a promotion of it changes for good}); locate(key) locks the node an entry names and looks at it with the StageCam; revert_key(key) drops that one entry (one undo step)
func edits() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sec := patch.section(String(scene.get("key", ""))) if patch != null else {}
	var sets: Dictionary = sec.get("set", {})
	for key: String in sets:
		var fields: Dictionary = sets[key]
		out.append({"key": key, "kind": "delete" if fields.get("delete") == true else "set", "words": ", ".join(fields.keys().filter(func(f: String) -> bool: return not (f in Patch.QUIET))),
				"scope": scope_words(key, fields)})
	for add: Dictionary in sec.get("add", []):
		out.append({"key": "add:%s" % add.get("id", ""), "kind": "add", "words": "%s %s" % [add.get("cat", "light"), String(add.get("asset", add.get("actor_id", ""))).get_file()],
				"scope": scope_words("add:%s" % add.get("id", ""), add)})
	var swaps: Dictionary = sec.get("swap", {})
	for key: String in swaps:
		out.append({"key": key, "kind": "swap", "words": String(swaps[key]).get_file(), "scope": scope_words(key, sets.get(key, {}))})
	return out


func node_of(key: String) -> Node:
	## The live node a patch key names in this scene: an add's, else the keyed node.
	if key.begins_with("add:"):
		var made: Variant = (patch._made.get(scene.key, {}) as Dictionary).get(key.trim_prefix("add:"))
		return made if made != null and is_instance_valid(made) else null
	var index := Src.index(view, nodes) if view.get("cam") != null else {}
	if not index.has(key.get_slice("#", 0)):
		index.merge(Src.index_canvas(view))
	var got: Variant = index.get(key.get_slice("#", 0))
	return got if got != null and is_instance_valid(got) else null


func locate(key: String) -> bool:
	var node := node_of(key)
	if node == null:
		ui.toast("No node has %s now" % key, true)
		return false
	if node is Node3D and view.get("cam") != null:
		_lock_node(node)
		look_at_point(Pick.bounds(node).get_center())
	else:
		ui.toast("%s is %s" % [key, node.get_path()])
	return true


func revert_key(key: String) -> void:
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	patch.revert(scene.key, key)
	if not locked.is_empty() and String(locked.get("key", "")) == key:
		locked = {}
	_after_edit()
	ui.sync_light()


func look_at_point(at: Vector3) -> void:
	## The StageCam flies to look at a point from 4 m, on the heading it had.
	if not stage:
		_stage_enter()
	if _stage_cam != null and is_instance_valid(_stage_cam):
		_stage_cam.global_position = at + _stage_cam.global_basis.z.normalized() * 4.0


## @handwave:action frame-fault — the strip's ◀ ▶ beside O Overlap: the StageCam looks at the next (or the one before) of Layer V's findings, overlaps first, then floating and sunk props, and locks its node
func frame_fault(step: int) -> void:
	if not overlap_on:
		toggle_overlap()
	var all: Array[Dictionary] = faults + lints
	if all.is_empty():
		ui.toast("Overlap found nothing to look at")
		return
	_fault_at = posmod(_fault_at + step, all.size())
	var f: Dictionary = all[_fault_at]
	var vol: Dictionary = f.a
	var node := vol.get("node") as Node3D if is_instance_valid(vol.get("node")) else null
	if node != null:
		_lock_node(node)
	look_at_point(Vector3(vol.at.x, (float(vol.y0) + float(vol.y1)) * 0.5, vol.at.y))
	ui.toast("%d/%d · %s" % [_fault_at + 1, all.size(), Overlap.words(f)], true)


static func light_entry(at: Vector3, like: Light3D = null) -> Dictionary:
	var entry := {"cat": "light", "type": "omni", "pos": Pins.v3(at), "energy": 1.5, "range": 5.0, "attenuation": 1.48,
			"color": "#" + T.LIGHT_WARM.to_html(false), "shadow": false}
	if like != null:
		entry.energy = Meter.base_energy(like)
		entry.color = "#" + like.light_color.to_html(false)
		entry.shadow = like.shadow_enabled
		if like is OmniLight3D:
			entry.range = (like as OmniLight3D).omni_range
			entry.attenuation = (like as OmniLight3D).omni_attenuation
		elif like is SpotLight3D:
			entry.type = "spot"
			entry.range = (like as SpotLight3D).spot_range
			entry.attenuation = (like as SpotLight3D).spot_attenuation
		if float(like.get_meta(&"handwave_flicker", 0.0)) > 0.0:
			entry.flicker = float(like.get_meta(&"handwave_flicker"))
			entry.flicker_hz = float(like.get_meta(&"handwave_flicker_hz", Meter.FLICKER_HZ))
			entry.flicker_style = String(like.get_meta(&"handwave_flicker_style", "candle"))
	return entry


## @handwave:action light-copy — the light drawer's Copy and Paste pills: copy_light() keeps the locked light's look (energy, range, attenuation, color, shadow, flicker); paste_light() puts it on the locked light as one patch edit
func copy_light() -> void:
	var l := locked.get("subject") as Light3D if not locked.is_empty() else null
	if l == null:
		return
	_light_clip = light_entry(Vector3.ZERO, l)
	for field: String in ["cat", "type", "pos"]:
		_light_clip.erase(field)
	if not _light_clip.has("flicker"):
		_light_clip.flicker = 0.0
	ui.toast("Copied the look of %s · Paste puts it on another light" % _name_of(locked))


func paste_light() -> void:
	if _light_clip.is_empty():
		ui.toast("Copy a light's look first", true)
		return
	if locked.get("subject") is Light3D:
		edit(_light_clip.duplicate())
		ui.sync_light()
		ui.toast("Pasted: energy %.2f · range %.1f · %s" % [float(_light_clip.energy), float(_light_clip.range), _light_clip.color])


func can_paste_light() -> bool:
	return not _light_clip.is_empty()


func wiring() -> bool:
	## [4] Wire is on, or a card's Wire pill opened the Behavior drawer: zones are gathered, drawn and picked.
	return mode == Mode.WIRE or wire_open


func toggle_wire() -> void:
	## The card's Wire pill: the Behavior drawer for the locked node, whatever the mode.
	wire_open = not wire_open
	picking_target = ""
	_regather_zones()
	draw_rev += 1


func _regather_zones() -> void:
	## The zones for the mode as it is now: gathered while [4] Wire shows them, let go when it does not.
	var none_z: Array[Dictionary] = []
	zones = Zones.gather(view) if wiring() and view.get("viewport") != null else none_z


static func zone_entry(shape: String) -> Dictionary:
	var entry := {"cat": "zone", "zone": shape if shape in Zones.SHAPES else "box", "pos": [0, 0, 0], "rot_deg": [0, 0, 0]}
	if entry.zone == "box":
		entry.zone_size = Pins.v3(Zones.SIZE)
	elif entry.zone == "sphere":
		entry.radius = Zones.RADIUS
	return entry


## @handwave:action add-zone — the + Zone pill: a box or a sphere trigger volume (an Area3D), or a point (a Marker3D), on the cursor (Ghost Stamp); the add is cat "zone" with zone_size or radius. [4] Wire goes on, so the new zone shows
func add_zone(shape: String) -> void:
	if mode != Mode.WIRE:
		set_mode(Mode.WIRE)
	begin_ghost(zone_entry(shape))


## @handwave:action wire — a node's gameplay metadata in the patch: behaviors() and waypoints() read the locked node's (the patch's entry, else the node's own meta); set_behavior(key, value) writes one field (a field at its schema default is left out); set_zone_size() resizes a zone the patch added; add_waypoint(), move_waypoint(), pop_waypoint() and clear_waypoints() edit its path. Each is one undo step
func behaviors(t: Dictionary = locked) -> Dictionary:
	var got: Variant = _wire_entry(t).get("behaviors")
	if not (got is Dictionary) and t.get("subject") != null and is_instance_valid(t.subject):
		got = (t.subject as Node).get_meta(Zones.BEHAVIOR, {})
	return (got as Dictionary).duplicate(true) if got is Dictionary else {}


func waypoints(t: Dictionary = locked) -> Array:
	var got: Variant = _wire_entry(t).get("waypoints")
	if not (got is Array) and t.get("subject") != null and is_instance_valid(t.subject):
		got = (t.subject as Node).get_meta(Zones.WAYPOINTS, [])
	return Zones.points(got)


func _wire_entry(t: Dictionary) -> Dictionary:
	## The patch's entry for a target: its add, or its set; {} when the patch has none.
	var key := String(t.get("key", ""))
	if key == "" or scene.is_empty():
		return {}
	if key.begins_with("add:"):
		return patch.find_add(scene.key, key.trim_prefix("add:"))
	var entry: Variant = (patch.section(scene.key).get("set", {}) as Dictionary).get(key)
	return entry if entry is Dictionary else {}


func behavior_schema() -> Array[Dictionary]:
	var sub: Variant = locked.get("subject")
	return adapter.behavior_schema(sub if is_instance_valid(sub) and sub is Node else null)


func set_behavior(field: String, value: Variant) -> void:
	if locked.is_empty() or locked.get("subject") == null or "#" in String(locked.get("key", "")):
		return
	var now := behaviors()
	var fallback: Variant = null
	for def: Dictionary in behavior_schema():
		if def.key == field:
			fallback = def.get("default")
	if value == null or value == fallback or (value is String and value == "" and not (fallback is String and fallback != "")):
		now.erase(field)
	else:
		now[field] = value
	if now == behaviors():
		return
	edit({"behaviors": now})


func set_zone_size(size: Variant) -> void:
	## A Vector3 (a box's extents) or a number (a sphere's radius), for a zone the patch added.
	if String(locked.get("key", "")).begins_with("add:") and String(_wire_entry(locked).get("cat", "")) == "zone":
		edit({"zone_size": Pins.v3(size)} if size is Vector3 else {"radius": snappedf(maxf(float(size), 0.05), 0.01)})


func _set_waypoints(list: Array, snapshot := true) -> void:
	edit({"waypoints": list.map(func(p: Vector3) -> Array: return Pins.v3(p))}, snapshot)


func add_waypoint(at: Vector3) -> void:
	if not locked.is_empty() and locked.get("subject") != null:
		_set_waypoints(waypoints() + [at])


func move_waypoint(index: int, at: Vector3) -> void:
	var list := waypoints()
	if index < 0 or index >= list.size():
		return
	list[index] = at
	if _drag_before != null:  # one undo step a drag
		_push_undo({"kind": "patch", "scenes": _drag_before})
		_drag_before = null
	_set_waypoints(list, false)


func pop_waypoint() -> void:
	var list := waypoints()
	if not list.is_empty():
		list.pop_back()
		_set_waypoints(list)


func clear_waypoints() -> void:
	if not waypoints().is_empty():
		_set_waypoints([])
	placing_waypoints = false


func waypoint_at(screen: Vector2) -> int:
	## The locked node's waypoint whose puck is under a window point, or -1.
	if view.get("cam") == null or locked.is_empty():
		return -1
	var list := waypoints()
	for i in list.size():
		if not Gizmo.behind(view, list[i]) and Pick.to_screen(view, list[i]).distance_to(screen) <= 12.0:
			return i
	return -1


func _world_under(screen: Vector2) -> Variant:
	## The world point under a window point: the first surface, else the ground, else null.
	var r := Pick.ray(view, screen)
	var hits := Pick.cast(view, nodes, r[0], r[1], {"lights": false, "exclude": locked.get("subject")})
	if not hits.is_empty():
		return hits[0].pos
	var ground := Pick.floor_hit(view, r[0], r[1])
	return ground.pos if not ground.is_empty() else null


## @handwave:action add-light — the + Light pill: a light on the cursor (Ghost Stamp)
func add_light() -> void:
	begin_ghost(light_entry(Vector3.ZERO))


static func prop_entry(asset: String, size := 1.0) -> Dictionary:
	return {"cat": "prop", "asset": asset, "pos": [0, 0, 0], "rot_deg": [0, 0, 0], "scale": [size, size, size], "ground": true, "solid": true}


## @handwave:action add-prop — the + Prop shelf (HandwaveAdapter.asset_roots, categorize_asset): the prop on the cursor (Ghost Stamp)
func add_prop(asset: String) -> void:
	remember("prop:" + asset)
	begin_ghost(prop_entry(asset, scene_scale(asset)))


func scene_scale(asset: String) -> float:
	## The size a new copy of an asset starts at: what res://handwave.manifest.json says ("scale"), else the median
	## scale of the copies already in the scene, else HandwaveAdapter.new_prop_scale().
	var listed: Variant = (Catalog.scan().get("scale", {}) as Dictionary).get(asset)
	if listed is float or listed is int:
		return float(listed)
	for row: Dictionary in in_scene():
		if row.get("asset", "") == asset:
			return float(row.scale)
	return adapter.new_prop_scale(asset)


## @handwave:sensor in_scene — what the room already holds, for the shelf's In Scene pill: each scene file, model or mesh resource that stands in the view ({asset, scale (the median of its copies), count}) and each distinct light ({light (a light_entry), name}); worked out again only after a walk of the world
func in_scene() -> Array[Dictionary]:
	if _in_scene_rev == _nodes_rev:
		return _in_scene
	_in_scene_rev = _nodes_rev
	_in_scene = []
	var scales := {}
	var seen := {}
	var looks := {}
	for raw in nodes:  # untyped: a scene change may have freed one, and it is tested before it is a Node3D
		if not is_instance_valid(raw):
			continue
		var n := raw as Node3D
		if n is Light3D:
			if (n is OmniLight3D or n is SpotLight3D) and view.get("host") != null:
				var entry := light_entry(Vector3.ZERO, n as Light3D)
				var look := "%s|%.2f|%.1f|%s" % [entry.color, float(entry.energy), float(entry.range), entry.get("flicker_style", "")]
				if not looks.has(look):
					looks[look] = {"light": entry, "name": Meter.light_name(n as Light3D)}
			continue
		var sub := Src.subject(n, view)
		if seen.has(sub):
			continue
		seen[sub] = true
		var asset := String(sub.get_meta(&"asset", "")) if sub.is_in_group(Src.ADDED) else sub.scene_file_path
		if asset == "" and sub is MeshInstance3D and (sub as MeshInstance3D).mesh != null and not ("::" in (sub as MeshInstance3D).mesh.resource_path):
			asset = (sub as MeshInstance3D).mesh.resource_path
		if not asset.begins_with("res://") or not (asset.get_slice("#", 0).get_extension().to_lower() in IN_SCENE_EXT) or Catalog.kind_of("", asset) in ["level", "ui", "vfx", "prop2d", "excluded"]:
			continue
		(scales.get_or_add(asset, []) as Array).append(absf(sub.scale.x))
	var assets_here := scales.keys()
	assets_here.sort()
	for asset: String in assets_here:
		var sizes: Array = scales[asset]
		sizes.sort()
		_in_scene.append({"asset": asset, "scale": snappedf(float(sizes[sizes.size() / 2]), 0.001), "count": sizes.size()})
	for look: String in looks:
		_in_scene.append(looks[look])
	return _in_scene


static func actor_record(entry: Dictionary) -> Dictionary:
	## A figure of the adapter's actor_catalog(), as an `add` the patch keeps.
	var record := {"cat": "actor", "actor_id": String(entry.get("id", "")), "facing": String(entry.get("facing", "S")), "asset": String(entry.get("asset", "")),
			"pos": [0, 0, 0], "rot_deg": [0, 0, 0], "scale": [1, 1, 1], "ground": true}
	if not is_equal_approx(float(entry.get("scale", 1.0)), 1.0):
		record.sprite_scale = float(entry.scale)  # the sprite set's own size (the catalog's): promote.py bakes it as scale_mult
	return record


## @handwave:action add-actor — the + Actor shelf (HandwaveAdapter.actor_catalog, instantiate_actor): the figure on the cursor (Ghost Stamp)
func add_actor(entry: Dictionary) -> void:
	remember("actor:" + String(entry.get("id", "")))
	begin_ghost(actor_record(entry))


func scene_edits() -> int:
	## How many patch entries the scene on screen has.
	return patch.count(String(scene.get("key", ""))) if patch != null else 0


## @handwave:action revert-scene — the guarded Revert Scene pill (the HUD asks twice; this does it)
func revert_scene() -> void:
	## Drops every patch entry of this scene (one undo step): moved nodes go back, added ones go.
	if scene_edits() == 0:
		ui.toast("This scene has no patch edits")
		return
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	var n := scene_edits()
	patch.clear_scene(scene.key)
	if not locked.is_empty() and locked.get("subject") != null and (locked.subject as Node).is_in_group(Src.ADDED):
		locked = {}  # the patch made it: it goes with the patch
	_after_edit()
	ui.sync_light()
	ui.toast("Reverted the scene: %d patch entr%s dropped · Ctrl+Z puts them back" % [n, "y" if n == 1 else "ies"])


## @handwave:action swap — the card's Swap pill and its shelf
func swap_locked(asset: String) -> void:
	if not _can_edit() or _only_3d("Swap"):
		return
	remember("prop:" + asset)
	if String(locked.key).begins_with("add:") or "#" in String(locked.key):
		ui.toast("Swap works on a prop the builder placed", true)
		return
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	(patch.section(scene.key, true).swap as Dictionary)[locked.key] = asset
	_after_edit()


func _add(entry: Dictionary) -> String:
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	var id := patch.add_entry(scene.key, entry)
	_apply_patch()
	_save_soon()
	var made: Variant = (patch._made.get(scene.key, {}) as Dictionary).get(id)
	if made != null and is_instance_valid(made):
		if entry.get("solid") == true and not entry.has("solid_box"):
			entry["solid_box"] = _solid_box_field(made)  # measured once it stands: `promote` sizes the baked collider from it
		_lock_node(made)
	return id


func _solid_box_field(n: Node3D) -> Array:
	var box := Adapter.solid_box(n)
	return Pins.v3(box.get_center()) + Pins.v3(box.size)


## @handwave:action solid — the card's Solid pill: the locked prop blocks the walk, or does not (the patch's `solid`, through HandwaveAdapter.set_solid; by default a StaticBody3D with one box round its meshes, or its own shapes off and on). `solid_box` beside it is that box in the node's own space, for `promote`. Ctrl+Z, Revert and Revert Scene give the node back as it was built
func toggle_solid() -> void:
	if not _can_edit() or _only_3d("Solid"):
		return
	var n := locked.subject as Node3D
	if "#" in String(locked.key) or n is Light3D or n is Area3D or n is Marker3D:
		ui.toast("Solid works on a prop: not on a light, a zone or one piece of a batch", true)
		return
	var on := not adapter.is_solid(n)
	edit({"solid": true, "solid_box": _solid_box_field(n)} if on else {"solid": false})
	ui.toast("Solid: %s · %s" % ["On" if on else "Off", "the player walks into it" if on else "the player walks through it"])


## @handwave:action mute — Ctrl+M, the strip's Mute pill: the game's Master bus is muted, and given back as it was (a game that had it muted keeps it so) on the second press and when the overlay leaves the tree. Nothing is written
func toggle_mute() -> void:
	if AudioServer.bus_count == 0:
		return
	if not muted:
		_mute_was = AudioServer.is_bus_mute(0)
	muted = not muted
	AudioServer.set_bus_mute(0, true if muted else _mute_was)
	draw_rev += 1
	ui.toast("Muted the game's sound · Ctrl+M gives it back" if muted else "Sound is back")


## @handwave:action env — the Env sliders (ambient, sun)
func set_env(field: String, value: float) -> void:
	_sync_patch()
	(patch.section(scene.key, true).env as Dictionary)[field] = snappedf(value, 0.01)
	_apply_patch()
	_save_soon()


func reattach(orphan: Dictionary) -> void:
	if String(orphan.near) == "":
		return
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	patch.reattach(scene.key, orphan.key, orphan.near)
	_apply_patch()
	_save_soon()


## @handwave:action reload — [F5]
func reload() -> void:
	## [F5]: read both files now.
	patch.read()
	var n := _apply_patch()
	pins.load_file()
	ui.toast("Applied patch rev %d · %d change%s" % [patch.doc.rev, n, "" if n == 1 else "s"], not patch.orphans.is_empty())
	_heat_soon(50)
	_overlap_due_ms = 0


## @handwave:action reload-scene — [Shift+F5] (HandwaveAdapter.reload_extra)
func reload_scene_code() -> void:
	## [Shift+F5]: reload the adapter's shaders and the current scene from disk, without restarting Godot.
	if scrub.frozen:
		_scrub_exit()
	adapter.reload_extra()
	var cs := get_tree().current_scene
	if cs != null and cs.scene_file_path != "":
		var packed := ResourceLoader.load(cs.scene_file_path, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
		if packed != null:
			var saved := Repro.capture_reload_pose(self)
			var old_id := cs.get_instance_id()
			if stage:
				_stage_exit()
			locked = {}
			hover = {}
			scene = {}
			view = {}
			_dirty = true
			get_tree().change_scene_to_packed(packed)
			_finish_reload_pose(saved, old_id)
			return
	reload()
	ui.toast("Reloaded shaders & handwave.gd files")


func _finish_reload_pose(saved: Dictionary, old_id: int) -> void:
	var got: Dictionary = await Repro.restore_reload_pose(self, saved, old_id)
	if not bool(got.get("ok", false)):
		return
	var bits: Array[String] = []
	if bool(got.get("player", false)):
		bits.append("position")
	elif bool(got.get("camera", false)):
		bits.append("camera")
	if bool(got.get("locked", false)):
		bits.append("lock")
	ui.toast("Reloaded scene & shaders" + (" · restored " + " & ".join(bits) if not bits.is_empty() else " from disk"))


func _push_undo(step: Dictionary) -> void:
	_undo.append(step)
	_redo.clear()
	if _undo.size() > UNDO:
		_undo.pop_front()


func _restore(step: Dictionary) -> Dictionary:
	## Puts a step's state back (the patch's scenes, or the pins) and returns the state it replaced: the step that
	## takes this one back again.
	draw_rev += 1
	if step.kind == "pin":  # only the pins the step changed: one an agent added since is not undone with it
		return {"kind": "pin", "was": pins.swap(step.was)}
	var were := {"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)}
	patch.doc.scenes = step.scenes
	_after_edit()
	if not locked.is_empty() and locked.get("subject") != null and (not is_instance_valid(locked.subject) or (locked.subject as Node).is_queued_for_deletion()
			or (locked.subject as Node).has_meta(Patch.DELETED) or String(locked.get("key", "")) in patch.deleted(String(scene.get("key", "")))):
		locked = {}
	ui.sync_light()
	return were


## @handwave:action undo — Ctrl+Z: patch edits and pins, UNDO steps; redo() (Ctrl+Y, Ctrl+Shift+Z) puts back what it took, until the next edit
func undo() -> void:
	if _undo.is_empty():
		ui.toast("Nothing to undo")
		return
	var step: Dictionary = _undo.pop_back()
	_redo.append(_restore(step))
	ui.toast("Undo: pins restored" if step.kind == "pin" else "Undo")


func redo() -> void:
	if _redo.is_empty():
		ui.toast("Nothing to redo")
		return
	var step: Dictionary = _redo.pop_back()
	_undo.append(_restore(step))
	ui.toast("Redo: pins restored" if step.kind == "pin" else "Redo")


## @handwave:action mode — [1] Select (a click locks a node and shows its card and its handles), [2] Pin (a click drops a note pin)
func set_mode(m: int) -> void:
	mode = (m if m in [Mode.SELECT, Mode.PIN, Mode.WIRE] else Mode.SELECT) as Mode
	if mode == Mode.WIRE and Pick.mode_of(view) == "ui":  # a screen of Controls has nothing to wire
		mode = Mode.SELECT
	placing_waypoints = false
	picking_target = ""
	_wp_drag = -1
	_regather_zones()
	draw_rev += 1
	gizmo.release()


## @handwave:sensor light-markers — [L]: every light's bulb and its two floor rings; off, only the locked, hovered or ghost light shows
func toggle_light() -> void:
	light_on = not light_on


## @handwave:sensor heat-map — [H]: the light meter on the walkable floor (Meter.heat_cells, `heat_step`)
func toggle_heat() -> void:
	heat = not heat
	_build_heat()


## @handwave:action asset_shelf — the shelf's Recent strip: remember("prop:<res path>" or "actor:<id>") puts a pick first; kept in <out>/recent_assets.json, RECENT at most
func remember(tag: String) -> void:
	recent.erase(tag)
	recent.push_front(tag)
	recent = recent.slice(0, RECENT)
	if patch != null:
		Pins.write_atomic(patch.dir.path_join(RECENT_FILE), JSON.stringify({"version": 1, "recent": recent}, "  ", false))


func _load_recent() -> void:
	var got: Variant = Pins.read_json(patch.dir.path_join(RECENT_FILE)).get("doc") if FileAccess.file_exists(patch.dir.path_join(RECENT_FILE)) else null
	recent = ((got as Dictionary).get("recent", []) as Array).slice(0, RECENT) if got is Dictionary and (got as Dictionary).get("recent") is Array else []


# --- v0.5: [4] Wire by hand: a target picked in the world, recipes, params, Test, a zone's size handles

func all_zones() -> Array[Dictionary]:
	## Every zone and carrier of the view, in any mode: a target's lookup and the live state need them outside
	## [4] Wire too. Gathered again only after a walk of the world or an edit; in [4] Wire the list it draws is this one.
	var sig := [_nodes_rev, _edit_rev, wiring()]
	if sig != _zones_sig:
		_zones_sig = sig
		var none: Array[Dictionary] = []
		_zones_all = Zones.gather(view) if view.get("viewport") != null and is_instance_valid(view.viewport) else none
		if wiring():
			zones = _zones_all
	return _zones_all


## @handwave:sensor wire-resolve — the node a behaviour's `target` names in the scene on screen: resolve_target(target, from) looks among the zones and carriers (an id, a node's name, a key: Zones.resolve_target), then for a patch key (node_of), then for a node of that name anywhere under the host; null: no node has it, and the wire is drawn broken. target_word(node) is the word that names a node back: its behaviour's id, else its name, else its key
func resolve_target(target: String, from: Node = null) -> Node:
	if target == "":
		return null
	var sig := [_nodes_rev, _edit_rev]
	if sig != _targets_sig:
		_targets_sig = sig
		_targets.clear()
	var slot := "%s|%d" % [target, from.get_instance_id() if from != null else 0]
	if _targets.has(slot):
		var kept: Object = instance_from_id(int(_targets[slot])) if int(_targets[slot]) != 0 else null
		return kept as Node if kept != null and is_instance_valid(kept) else null
	var found := Zones.resolve_target(all_zones(), target, from)
	if found == null and ("@" in target or target.begins_with("add:")):
		found = node_of(target)
	var host := view.get("host") as Node
	if found == null and host != null and is_instance_valid(host) and not ("*" in target or "?" in target or "/" in target):
		found = host.find_child(target, true, false)
		if found != null and found.is_in_group(Pick.GROUP):
			found = null
	if found == from:
		found = null
	_targets[slot] = found.get_instance_id() if found != null else 0
	return found


func target_word(n: Node) -> String:
	var from: Node = locked.get("subject")
	var b: Variant = n.get_meta(Zones.BEHAVIOR, {})
	var id := String((b as Dictionary).get("id", "")) if b is Dictionary else ""
	if id != "" and resolve_target(id, from) == n:
		return id
	if not String(n.name).begins_with("@") and resolve_target(String(n.name), from) == n:
		return String(n.name)
	return String(n.get_meta(&"swap_of", Src.describe(n, view).key))


func can_pick_target() -> bool:
	## The Behavior drawer shows for a locked node in a 3D view: its Pick pill and [K] work.
	return wiring() and view.get("cam") != null and not locked.is_empty() and locked.get("subject") != null and is_instance_valid(locked.subject) \
			and not ("#" in String(locked.get("key", "")))


## @handwave:action pick-target — the Behavior drawer's Pick pill and [K]: toggle_pick_target(field) turns the pointer into an eyedropper for a behaviour field of type "target"; the hovered node shows a beam from the locked one, and a click on it (pick_target_at) writes the word that names it (its behaviour's id, else its node name, else its key) into that field as one patch edit. Esc or a right click ends it and writes nothing
func toggle_pick_target(field := "target", recipe := {}) -> void:
	if not can_pick_target():
		return
	if not recipe.is_empty() and not bool(recipe.get("ok", true)):  # a recipe no node of the scene can take: the reason, and no pick
		ui.toast(String(recipe.get("reason", "")), true)
		return
	picking_target = "" if picking_target == field and recipe == _recipe else field
	_recipe = recipe
	placing_waypoints = false
	draw_rev += 1
	ui.release_wire_focus()  # K and the next click are the eyedropper's, not a text box's
	if picking_target != "":
		ui.toast(pick_prompt())


func pick_prompt() -> String:
	## What the eyedropper asks for, at the point of action: a new target for a wire that has one (the old wire stays
	## on screen), else the kind of thing the action is done to, when Zones.ACTION_NOUN knows it.
	var b := behaviors()
	var r := wire_recipe()
	if not r.is_empty():
		return "%s: click %s%s · Esc cancels" % [r.get("label", r.get("id", "")), r.get("pick", "a target"),
				" · L places a new one here" if String(r.get("target_class", "")) == "Light3D" and can_wire_light() else ""]
	if String(b.get(picking_target if picking_target != "" else "target", "")) != "":
		return "Point at new target to preview · Click to apply · Esc cancels"
	var noun := String(Zones.ACTION_NOUN.get(Zones.action(b), ""))
	return ("Select %s" % noun if noun != "" else "Click a target") + " · Esc cancels"


func pick_target_at(screen: Vector2) -> bool:
	for hit: Dictionary in _hits_at(screen):
		var raw: Variant = hit.get("node")
		if not (raw is Node):
			continue
		var sub: Node = Src.subject(raw as Node3D, view) if raw is Node3D else Src.subject_of(raw, view)
		if sub != null and sub != locked.get("subject"):
			return pick_target(sub)
	ui.toast("Nothing to target there · Esc cancels", true)
	return false


func pick_target(n: Node) -> bool:
	if locked.is_empty() or n == null or n == locked.get("subject"):
		return false
	var field := picking_target if picking_target != "" else "target"
	var word := target_word(n)
	var was := String(behaviors().get(field, ""))
	var r := wire_recipe()
	if not r.is_empty():  # a recipe: its fields and the target are one edit, and a node that cannot take it is no target
		var fit := pick_preview(n)
		if not bool(fit.ok):
			ui.toast(String(fit.words), true)
			return false
		var now := behaviors()
		now.merge(r.get("behaviors", {}), true)
		now[field] = word
		picking_target = ""
		edit({"behaviors": now})
		draw_rev += 1
		_retarget_rev = _edit_rev
		ui.toast("%s · Ctrl+Z takes it back" % fit.words)
		return true
	picking_target = ""
	set_behavior(field, word)
	draw_rev += 1
	if word != was:
		_retarget_rev = _edit_rev
	ui.toast("Target: %s · Ctrl+Z %s" % [word, "restores %s" % was if was != "" and was != word else "takes it back"])
	return true


## @handwave:action wire-recipe — the Behavior drawer's one-click wires (HandwaveAdapter.wire_recipes): wire_recipes(target) is the ones the locked node is offered, each with `ok` (some node of the scene can take it) and `reason` (what is missing when none can): none once the node has an action or a target, a "trigger" one on a volume only, and one of another role than the node's not at all. toggle_pick_target("target", recipe) arms the eyedropper for one (wire_recipe() is that one while the pick is on); pick_preview(node) is {ok, words}: what a click on a node would do, as the beam says it (a recipe's `preview` line, or its `refuse` line for a node that cannot take it; with no recipe the word a click writes). A click on a node that can writes the recipe's fields and the target as one undo step; one that cannot writes nothing and says why; Esc writes nothing
func wire_recipes(t: Dictionary = locked) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sub: Variant = t.get("subject")
	var b := behaviors(t)
	if not is_instance_valid(sub) or not (sub is Node) or Zones.action(b) != "" or String(b.get("target", "")) != "" or view.get("cam") == null:  # the eyedropper is a 3D view's
		return out
	var role := String(b.get("role", ""))
	var volume := String(Zones.describe(sub).get("kind", "")) in ["box", "sphere", "area"]
	if _takers_rev != _nodes_rev:
		_takers_rev = _nodes_rev
		_takers.clear()
	for r: Dictionary in adapter.wire_recipes(sub):
		var id := String(r.get("id", ""))
		var as_role := String(_recipe_fields(r).get("role", ""))
		if id == "" or (role != "" and role != "none" and role != as_role) or (as_role == "trigger" and not volume):
			continue
		if not _takers.has(id):
			var host := view.get("host") as Node
			_takers[id] = host != null and is_instance_valid(host) and _any_takes(r, host, sub, [Zones.WALK])
		var row := r.duplicate(true)
		row["ok"] = _takers[id]
		row["reason"] = "" if row.ok else "Needs %s that can '%s': no node of this scene takes that action yet (the game's adapter says what can, in supported_actions)" % [
				r.get("pick", "a node"), _recipe_fields(r).get("event", "")]
		out.append(row)
	return out


func wire_recipe() -> Dictionary:
	return _recipe if picking_target != "" else {}


static func _recipe_fields(r: Dictionary) -> Dictionary:
	return r.behaviors if r.get("behaviors") is Dictionary else {}


func _recipe_fit(r: Dictionary, n: Node) -> Dictionary:
	## Whether a node can be a recipe's target: it is of the recipe's class, and the game runs the recipe's action on it.
	var kind := String(r.get("target_class", ""))
	if kind != "" and not n.is_class(kind):
		return {"ok": false, "status": "metadata_only", "reason": "%s is no %s" % [n.name, kind]}
	return adapter.action_compatible(String(_recipe_fields(r).get("event", "")), n)


func _any_takes(r: Dictionary, under: Node, but: Node, budget: Array) -> bool:
	# Limit: every node under the host is asked, once a walk of the world (Zones.WALK at most); keep a list of takers by action if a large scene shows it
	for c: Node in under.get_children():
		budget[0] = int(budget[0]) - 1
		if int(budget[0]) < 0:
			return false
		if c.is_in_group(Pick.GROUP):
			continue
		if (c != but and bool(_recipe_fit(r, c).get("ok", false))) or _any_takes(r, c, but, budget):
			return true
	return false


func pick_preview(over: Node) -> Dictionary:
	var r := wire_recipe()
	var word := target_word(over)
	if r.is_empty():
		var fit: Dictionary = adapter.action_compatible(Zones.action(behaviors()), over)
		return {"ok": bool(fit.get("ok", false)), "words": word + ("" if bool(fit.get("ok", false)) else " (metadata only: %s)" % fit.get("reason", ""))}
	var takes := _recipe_fit(r, over)
	var b := behaviors()
	b.merge(_recipe_fields(r), true)
	b["target"] = word
	var line := String(r.get("preview" if bool(takes.get("ok", false)) else "refuse", "")).format({"target": word})
	if line == "":
		line = Zones.sentence(b) if bool(takes.get("ok", false)) else String(takes.get("reason", ""))
	return {"ok": bool(takes.get("ok", false)), "words": line}


## @handwave:action wire-light — Place wired light: [L] in the Behavior drawer of a trigger zone, and the drawer's pill. A new light (light_entry(): what + Light makes) and the zone's wire to it (Zones.LIGHT_SWITCH: role trigger, action toggle, target the light) go into the patch as one undo step, so Ctrl+Z takes both back. The light's add carries `name` (WiredLight_<id>): its node has that name in the game and in the scene a promotion writes, so the wire still names it there. can_wire_light() is when it is offered: the drawer shows for a box, a sphere or an area whose role is none or trigger. wire_light_here() puts the light under the pointer (LIGHT_LIFT over a floor or the top of a thing, LIGHT_OFF off a wall's face), and says so when nothing is under it; wire_light_ghost() (the pill: the pointer is on the HUD) puts a light on the cursor as a ghost whose click does the same; wire_light_at(at) does it at a world point and returns the add's id. The zone stays locked and its old wire, if it had one, is replaced. The toast reads the new wire as the drawer does: a light the game runs no toggle on is wired as metadata only, with the reason
func can_wire_light() -> bool:
	return can_pick_target() and String(Zones.describe(locked.subject).get("kind", "")) in ["box", "sphere", "area"] and String(behaviors().get("role", "")) in ["", "none", "trigger"]


func wire_light_here() -> String:
	if not can_wire_light():
		return ""
	if _over_ui():
		wire_light_ghost()
		return ""
	cancel_ghost()
	var at: Variant = _light_spot(_mouse)
	if at == null:
		ui.toast("Place wired light: point at the floor or a surface, then press L", true)
		return ""
	return wire_light_at(at)


func wire_light_ghost() -> void:
	if not can_wire_light():
		return
	picking_target = ""  # the pointer carries a light now, not the eyedropper
	begin_ghost(light_entry(Vector3.ZERO))
	if not ghost.is_empty():
		ghost["wire"] = true
		ui.toast("Place wired light: click where the light goes · R F height · RightClick cancels")


func wire_light_at(at: Vector3) -> String:
	if not can_wire_light() or not _can_edit():
		return ""
	_sync_patch()
	var before: Dictionary = patch.doc.scenes.duplicate(true)
	var entry := light_entry(at)
	var id := patch.add_entry(scene.key, entry)
	entry["name"] = "WiredLight_%s" % id  # its node's name, here and in the scene a promotion writes: the wire names it, and holds after one
	_apply_patch()
	var light := node_of("add:" + id)
	if light == null:  # the game gave no place to put it (HandwaveAdapter.add_parent): nothing stays
		patch.doc.scenes = before
		_apply_patch()
		ui.toast("The light could not be made here: nothing was placed", true)
		return ""
	_push_undo({"kind": "patch", "scenes": before})  # one step: the wire below joins it
	var now := behaviors()
	now.merge(Zones.LIGHT_SWITCH, true)
	now["target"] = target_word(light)
	picking_target = ""
	edit({"behaviors": now}, false)
	_retarget_rev = _edit_rev
	var fit := wire_status()
	if bool(fit.ok):
		ui.toast("Light placed and wired: %s · Ctrl+Z takes both back" % Zones.sentence(now), false, true)
	else:
		ui.toast("Light placed and wired, as metadata only — %s: this game runs no '%s' on it yet · Ctrl+Z takes both back" % [fit.reason, Zones.action(now)], true)
	return id


func _light_spot(screen: Vector2) -> Variant:
	## Where a new light goes for a window point: over the floor or the top of the thing under it, just off the face
	## of a wall; null with nothing under it.
	var r := Pick.ray(view, screen)
	var hits := Pick.cast(view, nodes, r[0], r[1], {"lights": false, "exclude": locked.get("subject")})
	var hit: Dictionary = hits[0] if not hits.is_empty() else Pick.floor_hit(view, r[0], r[1])
	if hit.is_empty():
		return null
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	return (hit.pos as Vector3) + (Vector3.UP * LIGHT_LIFT if normal.y > 0.5 else normal * LIGHT_OFF)


## @handwave:action undo-target — the Behavior drawer's Undo target pill: while the last edit is a picked target (can_undo_target), undo_target() takes that one step back, as Ctrl+Z does, and the wire is on its old target again
func can_undo_target() -> bool:
	return _retarget_rev == _edit_rev and not _undo.is_empty()


func undo_target() -> void:
	if can_undo_target():
		undo()


## @handwave:sensor wire-status — whether the locked node's wire can do what it says: wire_status(target) is {ok, status, reason, node, target, action}. status "missing": the behaviour's target names no node; "compatible": the node it names (the node itself with no target) can take the action, by HandwaveAdapter.action_compatible; "metadata_only": the node is there and the game runs no such action on it, so the wire is words in the patch and nothing more
func wire_status(t: Dictionary = locked) -> Dictionary:
	var b := behaviors(t)
	var word := String(b.get("target", ""))
	var sub: Variant = t.get("subject")
	var from: Node = sub if is_instance_valid(sub) and sub is Node else null
	var to: Node = resolve_target(word, from) if word != "" else from
	var out := {"ok": false, "status": "missing", "reason": "no node has the id, name or key '%s'" % word, "node": null, "target": word, "action": Zones.action(b)}
	if to != null:
		out.merge(adapter.action_compatible(Zones.action(b), to), true)
		out.node = to
	return out


## @handwave:sensor wire-connections — what the locked node is wired to, for the Behavior drawer's Fired by, Affects and Signals rows: connections(target) is {incoming: every node whose behaviour's target is this one ({node, name, words: its sentence}), outgoing: this node's own wire, when it has a target ({node (null: missing), target, status, reason, words}), signals: its real Godot signal connections (Zones.signals_of), read and never changed}. Looked up again after an edit or a walk of the world
func connections(t: Dictionary = locked) -> Dictionary:
	var sub: Variant = t.get("subject")
	if not is_instance_valid(sub) or not (sub is Node):
		return {"incoming": [], "outgoing": [], "signals": []}
	var sig := [_nodes_rev, _edit_rev, (sub as Node).get_instance_id()]  # Limit: a signal connected later shows at the next edit or walk; add a timer if a game wires signals late
	if sig == _links_sig:
		return _links
	_links_sig = sig
	_links = {"incoming": [], "outgoing": [], "signals": Zones.signals_of(sub)}
	for z: Dictionary in all_zones():
		var n: Variant = z.get("node")
		if not is_instance_valid(n) or not (n is Node) or n == sub:
			continue
		var b: Variant = (n as Node).get_meta(Zones.BEHAVIOR, {})
		var word := String((b as Dictionary).get("target", "")) if b is Dictionary else ""
		if word != "" and resolve_target(word, n) == sub:
			(_links.incoming as Array).append({"node": n, "name": String((n as Node).name), "words": Zones.sentence(b)})
	var mine := behaviors(t)
	if String(mine.get("target", "")) != "":
		var st := wire_status(t)
		(_links.outgoing as Array).append({"node": st.node, "target": st.target, "status": st.status, "reason": st.reason, "words": Zones.sentence(mine)})
	return _links


## @handwave:action wire-locate — a chip of the Behavior drawer's Fired by and Affects rows: locate_node(node) locks the node at the other end of a wire, so its own drawer shows
func locate_node(n: Variant) -> void:
	if is_instance_valid(n) and n is Node3D:
		_lock_node(n)
		draw_rev += 1


## @handwave:action role-recipe — the Behavior drawer's recipe pills for a node with no role (Zones.RECIPES): apply_recipe(role) sets the role as one patch edit; Patrol Route also starts + Waypoints, so the next clicks lay its path
func apply_recipe(role: String) -> void:
	set_behavior("role", role)
	if role == "patrol" and view.get("cam") != null and not locked.is_empty():
		placing_waypoints = true
		ui.toast("Patrol Route: click the ground for each waypoint · Esc ends")


## @handwave:action wire-params — a behaviour's free `params`: set_param(name, value) puts one in (null or "" takes it out; the last one out takes `params` out); param_value(words) reads what was typed as true, false, a number, else the words, as `handwave.py wire ... params.<name>=<value>` does
func set_param(name: String, value: Variant) -> void:
	name = name.strip_edges()
	if name == "" or locked.is_empty() or locked.get("subject") == null or "#" in String(locked.get("key", "")):
		return
	var now := behaviors()
	var params: Dictionary = (now.params as Dictionary).duplicate() if now.get("params") is Dictionary else {}
	if value == null or (value is String and value == ""):
		params.erase(name)
	else:
		params[name] = value
	if params.is_empty():
		now.erase("params")
	else:
		now["params"] = params
	if now != behaviors():
		edit({"behaviors": now})


static func param_value(words: String) -> Variant:
	var w := words.strip_edges()
	if w.to_lower() in ["true", "false"]:
		return w.to_lower() == "true"
	if w.is_valid_int():
		return int(w)
	return float(w) if w.is_valid_float() else w


## @handwave:action wire-test — the Behavior drawer's first pill, by wire_status(): wire_primary() is Try action for a compatible wire (test_behavior(): HandwaveAdapter.test_behavior(locked with `target_node`, behaviors) says what happened, by default the behaviour as one sentence; a pulse runs the node's wire to its target, else its path), Show wire for a metadata-only one (show_wire(): the pulse and the reason, and no game code is asked for anything), Choose replacement for a missing target (the Pick eyedropper). Nothing is written
func wire_primary() -> String:
	match String(wire_status().status):
		"missing":
			toggle_pick_target()
			return ""
		"metadata_only":
			return show_wire()
	return test_behavior()


func test_behavior() -> String:
	if locked.is_empty() or locked.get("subject") == null or not is_instance_valid(locked.subject):
		return ""
	var b := behaviors()
	var target := String(b.get("target", ""))
	var to := resolve_target(target, locked.subject)
	var asked := locked.duplicate()
	asked["target_node"] = to
	var words := adapter.test_behavior(asked, b)
	if words == "":
		words = Zones.sentence(b)
	_send_pulse(b, to)
	var missing := target != "" and to == null
	ui.toast("▶ %s%s" % [words, "  · ⚠ missing target" if missing else ""], missing)
	return words


func show_wire() -> String:
	if locked.is_empty() or locked.get("subject") == null or not is_instance_valid(locked.subject):
		return ""
	var st := wire_status()
	_send_pulse(behaviors(), st.node if st.node != locked.subject else null)
	var words := "Metadata only — %s · nothing ran" % st.reason if st.status == "metadata_only" else Zones.sentence(behaviors())
	ui.toast(words, st.status != "compatible")
	return words


func _send_pulse(b: Dictionary, to: Variant) -> void:
	if locked.subject is Node3D and view.get("cam") != null:
		var from := Zones.anchor(locked.subject)
		var path := PackedVector3Array([from, from + Vector3.UP * 1.2])
		if to is Node3D:
			path = Zones.arc(from, Zones.anchor(to))
		elif not waypoints().is_empty():
			path = PackedVector3Array([from] + waypoints())
		_pulse = {"t0": Time.get_ticks_msec(), "path": path, "tint": Zones.color({"kind": "carrier", "behaviors": b})}
		draw_rev += 1


func zone_sizable(t: Dictionary = locked) -> bool:
	## The target is a box or a sphere zone the patch added: its size is the add's to change.
	var entry := _wire_entry(t)
	return String(t.get("key", "")).begins_with("add:") and String(entry.get("cat", "")) == "zone" and String(entry.get("zone", "")) in ["box", "sphere"]


func _zone_handles() -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	if comparing or locked.is_empty() or not is_instance_valid(locked.get("subject")) or not (locked.subject is Node3D) or not zone_sizable():
		return none
	return Zones.handles(Zones.describe(locked.subject))


## @handwave:action zone-resize — a drag on a locked zone's size handle (HandwaveGizmo.handles): a box's side face moves and the face across stays, so `zone_size` and `pos` change together; its top changes the height alone; a sphere's handle is its `radius`. Each lands on Zones.ZONE_SNAP (0.25 m; Alt held: 1 cm), never under Zones.ZONE_MIN, and a whole drag is one undo step
func _resize_zone(id: String, extent: float, free := false, at := Vector2.INF) -> void:
	var step := 0.01 if free else Zones.ZONE_SNAP
	var scale: Vector3 = _drag_zone.get("scale", Vector3.ONE)
	if id == "r":
		var radius := maxf(snappedf(extent / maxf(scale.x, 0.0001), step), Zones.ZONE_MIN)
		edit({"radius": radius}, false)
		if at.is_finite():
			ui.mini("radius %.2f m" % radius, at)
		return
	var i := int(_drag_zone.get("i", 0))
	var size: Vector3 = _drag_zone.get("size", Zones.SIZE)
	var was := size[i]
	size[i] = maxf(snappedf(extent / maxf(scale[i], 0.0001), step), Zones.ZONE_MIN)
	var fields := {"zone_size": Pins.v3(size)}
	if i != 1:  # a side: the middle goes half the change, toward the face that moved
		fields["pos"] = Pins.v3((_drag_zone.pos as Vector3) + (_drag_zone.axis as Vector3) * (size[i] - was) * scale[i] * 0.5)
	edit(fields, false)
	if at.is_finite():
		ui.mini("%.2f × %.2f × %.2f m" % [size.x, size.y, size.z], at)


## @handwave:sensor promote-scope — what making an edit permanent changes, in plain words, for the card's "Permanent scope" line and the Edits list: promote_scope(target) for a locked node, scope_words(key, entry) for a patch entry. One piece of a batch is that piece only; a node a script built is that script's line (the entry's own src, else the node's); a thing the patch added is a new node in the scene file the host is in, else a new builder line; any other node is the scene file it is saved in, wherever that file is loaded. `handwave.py promote` prints the same as SCOPE lines
func promote_scope(t: Dictionary = locked) -> String:
	return scope_words(String(t.get("key", "")), _wire_entry(t), t.get("subject"), t.get("src", {}))


func scope_words(key: String, entry: Dictionary, node: Variant = null, src: Dictionary = {}) -> String:
	var at := String((entry.src as Dictionary).get("at", "")) if entry.get("src") is Dictionary else ""
	if at == "":
		at = String(src.get("at", ""))
	at = "" if at in ["untagged", Patch.FILE] else at.get_slice("<", 0)
	if "#" in key:
		return "batch piece #%s only%s" % [key.get_slice("#", 1), " (its batch is built at %s)" % at if at != "" else ""]
	if key.begins_with("add:"):
		var host := view.get("host") as Node
		var file := ""
		if host != null and is_instance_valid(host):
			file = host.scene_file_path if host.scene_file_path != "" else (host.owner.scene_file_path if host.owner != null else "")
		return "a new node in %s, wherever it is loaded" % file if file != "" else "a new line in the script that builds this scene, written by you"
	if at != "":
		return "script line %s (built at run time, edited by you)" % at
	var saved := ""
	if is_instance_valid(node) and node is Node:
		saved = (node as Node).owner.scene_file_path if (node as Node).owner != null else (node as Node).scene_file_path
	if saved == "":
		saved = String(scene.get("file", ""))
	return "%s, wherever it is loaded" % saved if saved != "" else "not known yet: `handwave.py promote` finds it"


# --- v0.5: the Live Agent Mirror: the state an agent reads, and its proposals as ghosts

## @handwave:action world-beacon — guide the player to one pin, pending checklist item or reply reference without entering StageCam
func guide_to(ref: Dictionary) -> bool:
	if _dirty or scene.is_empty():
		_refresh_view()
	var next := Beacon.new()
	if not next.start(self, ref):
		ui.toast("No destination here. Check the room, pin or target.", true)
		return false
	beacon = next
	draw_rev += 1
	ui.close_drawer()
	ui.close_todo()
	if ui.ask_open:
		close_ask()
	return true


func stop_beacon() -> void:
	if beacon != null:
		beacon = null
		draw_rev += 1


## @handwave:action live-tracking — F6 toggles player telemetry for this run. Stopping replaces the last sample immediately, even with F2 closed
func toggle_tracking() -> void:
	tracking = not tracking
	draw_rev += 1
	if tracking and not open:
		_scene_look()
	if not tracking:
		track_sample = {}
	if open:
		mirror.write_state(_live_state(), true)
	else:
		_publish_track(Time.get_ticks_msec(), true)


func _publish_track(now: int, force := false) -> void:
	## No zone scan, target inspection, camera sample, proposal poll or performance digest during play.
	_next_track_ms = now + Mirror.TRACK_MS
	var out := _state_base()
	out.merge({"camera": null, "locked": null, "hover": null, "zones": [], "proposals": []})
	mirror.write_state(out, force, now)


func _state_base() -> Dictionary:
	var key := String(scene.get("key", ""))
	var sec := patch.section(key)
	var out := {
		"scene": {"key": key, "place": String(scene.get("place", "")), "file": String(scene.get("file", "")), "host": String(scene.get("host", ""))},
		"mode": {"open": open, "stage": stage, "tool": TOOLS.get(mode, "select"), "placing_waypoints": placing_waypoints, "picking_target": picking_target != "",
				"view": Pick.mode_of(view)},
		"patch": {"rev": int(patch.doc.get("rev", 0)), "entries": patch.count(key), "orphans": patch.orphans.size(), "set": (sec.get("set", {}) as Dictionary).size(),
				"add": (sec.get("add", []) as Array).size(), "swap": (sec.get("swap", {}) as Dictionary).size(), "env": (sec.get("env", {}) as Dictionary).size()},
		"pins": pins.pins.filter(func(pin: Dictionary) -> bool: return not Pins.is_done(pin)).map(func(pin: Dictionary) -> int: return int(pin.id)),
	}
	if tracking:
		track_sample = Mirror.player_sample(adapter, view)
		out.tracking = track_sample
		if scene.get("room") != null:
			out.scene.room = str(scene.room)
	if beacon != null and (open or tracking):
		out.beacon = beacon.record()
	return out


## @handwave:sensor live-state-snapshot — what live_state.json holds (handwave_mirror.gd writes it): _live_state() gives the scene, the camera, the mode, the locked and hovered targets (_state_target: key, class, name, asset, builder line, transform, light reading, behaviour, path, and for a patched one its promote scope), the patch's counts, the open pins, every zone and carrier with whether its target is found and can take its action (_state_zones: target_ok, target_status, target_reason), and each proposal's state. A project adds its own block here
func _live_state() -> Dictionary:
	var cam: Variant = view.get("cam")
	var out := _state_base()
	out.merge({"camera": null, "locked": _state_target(locked, true), "hover": _state_target(hover, false),
			"zones": _state_zones() if open else [], "proposals": mirror.states(String(proposal.get("id", "")))})
	if checklist != null and not checklist.items.is_empty():
		out["checklist"] = checklist.summary()
	if inbox != null and not inbox.messages.is_empty():
		out["inbox"] = {"messages": inbox.messages.size(), "unread": inbox.unread}
	if bookmarks != null and (not bookmarks.items.is_empty() or bookmarks.any_auto):
		out["bookmarks"] = {
			"scene": bookmarks.for_scene(scene).size(),
			"total": bookmarks.items.size(),
			"active": active_bookmark,
			"last_capture_rev": int(bookmarks.last_capture.get("req_rev", 0)),
			"stale": stale_views().size(),
			"auto": Bookmarks.AUTO_TRIGGERS.filter(func(t: String) -> bool: return bookmarks.on(t)),
			"pending_capture": int(_pending_capture.get("rev", 0)),
		}
	var span := measure_record()
	if not span.is_empty():  # only while a span is kept on screen
		out["measure"] = span
	if scrub != null:
		var perf_digest := scrub.perf_live_digest()
		if not perf_digest.is_empty():
			out["perf"] = perf_digest
	if is_instance_valid(cam) and cam is Camera3D:
		var c := cam as Camera3D
		out.camera = {"pos": Pins.v3(c.global_position), "rot_deg": Pins.v3(c.global_rotation_degrees),
				"projection": "orthogonal" if c.projection == Camera3D.PROJECTION_ORTHOGONAL else "perspective", "fov": snappedf(c.fov, 0.01), "size": snappedf(c.size, 0.01),
				"stage": stage and c == _stage_cam}
	return out


func _state_target(t: Dictionary, with_scope: bool) -> Variant:
	if t.is_empty() or not (t.get("hit") is Dictionary):
		return null
	var hit: Dictionary = t.hit
	var sub: Variant = t.get("subject")
	if sub == null or not is_instance_valid(sub):
		return {"key": "", "class": "", "name": "floor", "pos": Pins.v3(hit.pos)} if hit.get("pos") is Vector3 else null
	var src: Dictionary = t.get("src", {})
	var v := _values(t)
	var flat := sub is CanvasItem
	var reading: Dictionary = t.get("reading", {})
	var key := String(t.get("key", ""))
	var out := {"key": key, "class": (sub as Node).get_class(), "name": String((sub as Node).name), "asset": String(src.get("asset", "")),
			"src": {"at": String(src.at), "fn": String(src.get("fn", ""))} if src.has("at") else null,
			"pos": [snappedf(v.pos.x, 0.01), snappedf(v.pos.y, 0.01)] if flat else Pins.v3(v.pos),
			"rot_deg": snappedf(v.rot.y, 0.01) if flat else Pins.v3(v.rot),
			"scale": [snappedf(v.scale.x, 0.001), snappedf(v.scale.y, 0.001)] if flat else Pins.v3(v.scale),
			"light": {"total": snappedf(float(reading.get("total", 0.0)), 0.001), "verdict": String(reading.get("verdict", "")), "summary": String(reading.get("summary", ""))}
					if not reading.is_empty() else null,
			"behaviors": behaviors(t), "waypoints": waypoints(t).map(func(p: Vector3) -> Array: return Pins.v3(p)),
			"patched": key.begins_with("add:") or patch.is_patched(String(scene.get("key", "")), key)}
	if with_scope and bool(out.patched):
		out["scope"] = promote_scope(t)
	return out


func _state_zones() -> Array:
	## Each zone and carrier as the live state holds it. Built again only after a walk of the world or an edit: a
	## zone's `pos` is where it stood then.
	var sig := [_nodes_rev, _edit_rev]
	if sig == _zone_rows_sig:
		return _zone_rows
	_zone_rows_sig = sig
	_zone_rows = []
	for z: Dictionary in all_zones():
		var n: Variant = z.get("node")
		if not is_instance_valid(n) or not (n is Node):
			continue
		var b: Variant = (n as Node).get_meta(Zones.BEHAVIOR, {})
		var row := {"key": String((n as Node).get_meta(&"swap_of", Src.describe(n, view).key)), "name": String((n as Node).name), "kind": String(z.kind),
				"behaviors": (b as Dictionary).duplicate(true) if b is Dictionary else {},
				"waypoints": Zones.points((n as Node).get_meta(Zones.WAYPOINTS, [])).map(func(p: Vector3) -> Array: return Pins.v3(p))}
		if z.has("xf"):
			row["pos"] = Pins.v3((z.xf as Transform3D).origin)
		if z.get("size") is Vector3 and String(z.kind) == "box":
			row["size"] = Pins.v3(z.size)
		if String(z.kind) == "sphere":
			row["radius"] = snappedf(float(z.radius), 0.001)
		var target := String((row.behaviors as Dictionary).get("target", ""))
		if target != "":
			var to := resolve_target(target, n)
			row["target_ok"] = to != null
			var fit: Dictionary = adapter.action_compatible(Zones.action(row.behaviors), to) if to != null else {"status": "missing", "reason": "no node has that id, name or key"}
			row["target_status"] = String(fit.get("status", ""))
			row["target_reason"] = String(fit.get("reason", ""))
		_zone_rows.append(row)
	return _zone_rows


func pending_proposal_count() -> int:
	if mirror == null or scene.is_empty():
		return 0
	return mirror.pending(String(scene.get("key", ""))).size()


func toggle_playtest_proposal() -> void:
	## Compact Playtest: toggles showing the active proposal's gold ghost and card without leaving Playtest.
	if not open:
		set_open(true)
	playtest_proposal = not playtest_proposal
	_prop_sig = 0
	_sync_proposals()
	draw_rev += 1


func _proposal_variants(p: Dictionary) -> Array:
	var raw: Variant = p.get("variants")
	if not (raw is Array) or (raw as Array).is_empty():
		return []
	var out: Array = []
	for i: int in (raw as Array).size():
		var v: Variant = (raw as Array)[i]
		if v is Dictionary and (v as Dictionary).get("patch") is Dictionary:
			var label := String((v as Dictionary).get("label", "")).strip_edges()
			if label == "":
				label = String.chr(65 + i) if i < 26 else "V%d" % (i + 1)
			out.append({"label": label, "note": String((v as Dictionary).get("note", "")), "patch": (v as Dictionary).patch})
	return out


func select_proposal_variant(idx: int) -> void:
	if proposal.is_empty():
		return
	var vars: Array = proposal.get("variants", [])
	if vars.is_empty():
		return
	var next := posmod(idx, vars.size())
	if next == _prop_variant:
		return
	_prop_variant = next
	_prop_sig = 0
	_sync_proposals()
	draw_rev += 1


func cycle_proposal_variant(delta: int) -> void:
	select_proposal_variant(_prop_variant + delta)


func step_proposal(delta: int) -> void:
	var total := pending_proposal_count()
	if total <= 1:
		return
	_prop_index = posmod(_prop_index + delta, total)
	_prop_variant = 0
	_prop_sig = 0
	_sync_proposals()
	draw_rev += 1


func _sync_proposals() -> void:
	## At each poll while the overlay is open: proposals.json is looked at (one stat). In Tools (or when Playtest
	## Proposal preview is toggled on), the selected pending proposal (and its chosen variant) of the scene on screen
	## is drawn as ghosts. In Compact Playtest with preview off, ghosts stay hidden and a clickable toast + bar pill
	## announce the proposal.
	var read := mirror.poll()
	var mine := mirror.pending(String(scene.get("key", ""))) if not scene.is_empty() else []
	if mine.is_empty():
		_prop_index = 0
		_prop_variant = 0
		playtest_proposal = false
	else:
		_prop_index = clampi(_prop_index, 0, mine.size() - 1)
	var active: Dictionary = mine[_prop_index] if not mine.is_empty() else {}
	var vars := _proposal_variants(active) if not active.is_empty() else []
	_prop_variant = clampi(_prop_variant, 0, maxi(vars.size() - 1, 0))
	if not tools and not playtest_proposal:
		_clear_proposal()
		if not active.is_empty() and _prop_told != String(active.get("id", "")):
			_prop_told = String(active.get("id", ""))
			ui.toast_action("Proposal %s from %s" % [String(active.get("id", "")), String(active.get("by", "agent"))], "Review", toggle_playtest_proposal, 6.0)
		return
	var sig := [String(active.get("id", "")), JSON.stringify(active.get("patch", {})).hash(), JSON.stringify(active.get("variants", [])).hash(),
			_prop_index, _prop_variant, mine.size(), _nodes_rev, String(scene.get("key", ""))].hash()
	if sig == _prop_sig and not (read and active.is_empty() != proposal.is_empty()):
		return
	_prop_sig = sig
	_clear_proposal()
	if active.is_empty():
		return
	proposal = _build_proposal(active, mine.size() - 1, mine.size(), _prop_index, _prop_variant)
	draw_rev += 1
	if _prop_told != String(active.get("id", "")):
		_prop_told = String(active.get("id", ""))
		ui.toast("Proposal %s from %s: Accept, Tweak or Dismiss" % [proposal.id, proposal.by])


func _clear_proposal() -> void:
	for n in _prop_nodes:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_prop_nodes.clear()
	if not proposal.is_empty():
		proposal = {}
		draw_rev += 1
	_prop_sig = 0


func _ghost_add(n: Node3D) -> void:
	## A proposal's ghost under the rig: see-through, in the proposal's gold, never a pick candidate, casting nothing.
	n.name = "HandwaveProposal"
	_ghost_look(n, T.GOLD)
	_applying = true
	_world_rig().add_child(n, true)
	_applying = false
	_prop_nodes.append(n)


func _ghost_copy(sub: Node3D) -> Node3D:
	## A stand-in for a node the proposal moves, made of its meshes alone: no script of the game runs in it. A node
	## with no mesh (a sprite, a light) is a box of its bounds.
	var root := Node3D.new()
	var inv := sub.global_transform.affine_inverse()
	var meshes: Array[Node] = sub.find_children("*", "MeshInstance3D", true, false)
	if sub is MeshInstance3D:
		meshes.push_front(sub)
	for m: Node in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.is_in_group(Pick.GROUP):
			continue
		var g := MeshInstance3D.new()
		g.mesh = mi.mesh
		g.transform = inv * mi.global_transform
		root.add_child(g)
	if root.get_child_count() == 0:
		var box := Pick.bounds(sub)
		var g := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = box.size.max(Vector3.ONE * 0.1)
		g.mesh = cube
		g.position = inv * box.get_center()
		root.add_child(g)
	return root


## @handwave:sensor proposal-ghosts — a pending proposal as things to draw, with nothing in the scene changed: _build_proposal(p, waiting, total, idx, variant_idx) reads its active patch (or chosen variant's patch) into `items`: {kind "move" (a ghost of the node at the proposed transform, and where it stands now), "delete", "hide", "light" (its range now and as proposed), "add_light", "add" (a ghost of the prop, the actor or the zone), "swap", "wire" (a proposed target)}. A key no node has is counted in `lost`. The HUD draws them (HandwaveUi._draw_proposal) and shows the card
func _build_proposal(p: Dictionary, waiting: int, total := 1, idx := 0, variant_idx := 0) -> Dictionary:
	# Limit: node_of() indexes the view once a key; a proposal of hundreds of keys wants one index for all of them
	var vars := _proposal_variants(p)
	var active_var: Dictionary = vars[clampi(variant_idx, 0, vars.size() - 1)] if not vars.is_empty() else {}
	var sec: Dictionary = active_var.patch if not active_var.is_empty() else p.patch
	var note_text := String(active_var.get("note", "")) if not active_var.is_empty() and String(active_var.get("note", "")) != "" else String(p.get("note", ""))
	var items: Array[Dictionary] = []
	var lost := 0
	var counts := {}
	var sets: Variant = sec.get("set", {})
	for key: String in (sets as Dictionary) if sets is Dictionary else {}:
		var fields: Variant = (sets as Dictionary)[key]
		var node := node_of(key) as Node3D
		if not (fields is Dictionary) or node == null or view.get("cam") == null:
			lost += 1
			continue
		var f: Dictionary = fields
		var as_zone := Zones.describe(node)
		var box := Zones.bounds(as_zone) if as_zone.has("xf") and String(as_zone.kind) != "carrier" else Pick.bounds(node)
		if f.get("delete") == true or f.get("hidden") == true:
			var gone := "delete" if f.get("delete") == true else "hide"
			items.append({"kind": gone, "node": node, "box": box})
			counts[gone] = int(counts.get(gone, 0)) + 1
			continue
		if Patch.XFORM.any(func(field: String) -> bool: return f.has(field)) and not ("#" in key):
			var ghost_node := _ghost_copy(node)
			_ghost_add(ghost_node)
			ghost_node.global_transform = node.global_transform
			var moved := {}
			for field: String in Patch.XFORM:
				if f.has(field):
					moved[field] = f[field]
			Patch.write_node(ghost_node, moved)  # Limit: `scale` is the node's own; under a scaled parent the ghost is that much off in size
			items.append({"kind": "move", "node": node, "ghost": ghost_node, "from": box.get_center(), "to": ghost_node.global_transform * (node.global_transform.affine_inverse() * box.get_center())})
			counts["move"] = int(counts.get("move", 0)) + 1
		if node is Light3D and (f.has("range") or f.has("energy") or f.has("color")):
			var now_range := (node as OmniLight3D).omni_range if node is OmniLight3D else ((node as SpotLight3D).spot_range if node is SpotLight3D else 0.0)
			items.append({"kind": "light", "node": node, "range": float(f.get("range", now_range)), "was": now_range,
					"words": ", ".join(["range", "energy", "color"].filter(func(field: String) -> bool: return f.has(field)).map(func(field: String) -> String: return "%s %s" % [field, f[field]]))})
			counts["light"] = int(counts.get("light", 0)) + 1
		if f.get("behaviors") is Dictionary:
			items.append({"kind": "wire", "node": node, "behaviors": f.behaviors})
			counts["wire"] = int(counts.get("wire", 0)) + 1
	var adds: Variant = sec.get("add", [])
	for raw: Variant in (adds as Array) if adds is Array else []:
		if not (raw is Dictionary) or not ((raw as Dictionary).get("pos") is Array) or ((raw as Dictionary).pos as Array).size() < 3 or view.get("cam") == null:
			lost += 1
			continue
		var entry: Dictionary = (raw as Dictionary).duplicate(true)
		var cat := String(entry.get("cat", "light"))
		counts["add"] = int(counts.get("add", 0)) + 1
		if cat == "light":
			items.append({"kind": "add_light", "at": Patch._v3(entry.pos), "range": float(entry.get("range", 5.0)), "color": Color.from_string(String(entry.get("color", "")), T.LIGHT_WARM)})
			continue
		var made := patch._build_add(entry)
		if made == null:
			lost += 1
			continue
		made.remove_from_group(Src.ADDED)  # a preview, not an add: no key
		made.remove_meta(&"src")
		_ghost_add(made)
		Patch.write_node(made, entry)
		if cat == "prop" and entry.get("ground", false):
			made.global_position.y = float((entry.pos as Array)[1]) + made.global_position.y - Pick.bounds(made).position.y
		items.append({"kind": "add", "ghost": made, "cat": cat, "id": String((entry.get("behaviors", {}) as Dictionary).get("id", "")) if entry.get("behaviors") is Dictionary else ""})
		if entry.get("behaviors") is Dictionary:
			items.append({"kind": "wire", "node": made, "behaviors": entry.behaviors})
			counts["wire"] = int(counts.get("wire", 0)) + 1
	var swaps: Variant = sec.get("swap", {})
	for key: String in (swaps as Dictionary) if swaps is Dictionary else {}:
		var node := node_of(key) as Node3D
		if node == null:
			lost += 1
			continue
		items.append({"kind": "swap", "node": node, "box": Pick.bounds(node), "asset": String((swaps as Dictionary)[key]).get_file()})
		counts["swap"] = int(counts.get("swap", 0)) + 1
	if sec.get("env") is Dictionary and not (sec.env as Dictionary).is_empty():
		counts["env"] = 1
	for item: Dictionary in items:  # a proposed wire: where it starts, and where its target is (a ghost of this proposal, else a node of the scene)
		if item.kind != "wire":
			continue
		var target := String((item.behaviors as Dictionary).get("target", ""))
		item["from"] = Zones.anchor(item.node)
		item["target"] = target
		var to: Node = null
		for other: Dictionary in items:
			if other.kind == "add" and target != "" and String(other.get("id", "")) == target and other.ghost != item.node:
				to = other.ghost
		if to == null:
			to = resolve_target(target, item.node)
		if to is Node3D:
			item["to"] = Zones.anchor(to)
	var words: PackedStringArray = []
	for kind: String in ["move", "add", "light", "delete", "hide", "swap", "wire", "env"]:
		if counts.has(kind):
			words.append("%d %s" % [counts[kind], kind])
	var at: Variant = null
	for item: Dictionary in items:
		if at == null:
			at = _item_at(item)
	var var_labels: Array[String] = []
	for v: Dictionary in vars:
		var_labels.append(String(v.label))
	return {"id": String(p.get("id", "")), "by": String(p.get("by", "agent")), "note": note_text, "items": items, "lost": lost, "waiting": waiting,
			"total": maxi(total, 1), "index": idx, "variants": var_labels, "variant": clampi(variant_idx, 0, maxi(vars.size() - 1, 0)),
			"active_patch": sec, "words": " · ".join(words) + (" · %d not in this scene" % lost if lost > 0 else ""), "at": at}


static func _item_at(item: Dictionary) -> Variant:
	## Where one of a proposal's items is in the world (the card stands by the first), or null.
	for field: String in ["to", "at"]:
		if item.get(field) is Vector3:
			return item[field]
	if item.get("box") is AABB:
		return (item.box as AABB).get_center()
	for field: String in ["ghost", "node"]:
		if is_instance_valid(item.get(field)) and item[field] is Node3D:
			return (item[field] as Node3D).global_position
	return null


## @handwave:action proposal — the proposal card's three pills. accept_proposal() merges the proposal's patch into handwave_patch.json as one undo step (Patch.merge_section), sets its status "accepted" in proposals.json and writes the live state at once; accept_proposal(true) is Tweak: the same, with status "tweaked", and the first node of it is locked with its handles (and its Behavior drawer, when the proposal wires it) for the person to finish by hand; subsequent edits on those keys record tweaked_patch back into proposals.json. dismiss_proposal(reason) writes nothing but the status "dismissed" and optional reason. The next pending proposal of the scene shows after any of them
func accept_proposal(tweak := false) -> bool:
	if proposal.is_empty() or comparing:
		return false
	var id := String(proposal.id)
	var p := mirror.find(id)
	var active_patch: Variant = proposal.get("active_patch", p.get("patch"))
	var var_labels: Array = proposal.get("variants", [])
	var chosen := {}
	if not var_labels.is_empty():
		var vi := clampi(int(proposal.get("variant", 0)), 0, var_labels.size() - 1)
		chosen = {"index": vi, "label": String(var_labels[vi])}
	if p.is_empty() or not (active_patch is Dictionary) or not mirror.decide(id, "tweaked" if tweak else "accepted", p, "", chosen):
		ui.toast("Proposal %s changed while it was shown: nothing was applied · its new ghosts show next" % id
				if String(mirror.find(id).get("status", "")) == "pending" else "Proposal %s is gone: the agent withdrew it" % id, true)
		_clear_proposal()
		return false
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	_tweaked_prop = {}
	var keys := patch.merge_section(String(scene.key), (active_patch as Dictionary).duplicate(true))
	_prop_variant = 0
	_clear_proposal()
	_after_edit()
	ui.sync_light()
	if tweak and not keys.is_empty():
		if not tools:
			set_tools(true, false)  # tweaking locks the node with gizmo handles
		_tweaked_prop = {"id": id, "scene": String(scene.key), "keys": keys.duplicate(), "dirty": false}
		var node := node_of(keys[0])
		if node is Node3D and view.get("cam") != null:
			_lock_node(node)
			if not _wire_entry(locked).get("behaviors", {}).is_empty() or node is Area3D or node is Marker3D:
				wire_open = true  # the Behavior drawer is ready too
				_regather_zones()
		ui.toast("Tweak %s: %s is locked · drag its handles to finish · Ctrl+Z takes the whole proposal back" % [id, keys[0]])
	else:
		ui.toast("Accepted %s: %d change%s · Ctrl+Z takes it back" % [id, keys.size(), "" if keys.size() == 1 else "s"])
	_sync_proposals()
	mirror.write_state(_live_state(), true)
	return true


func _flush_tweaked_proposal() -> bool:
	## Writes the final patch state of the keys touched by the last Tweak proposal back to proposals.json.
	if _tweaked_prop.is_empty() or not bool(_tweaked_prop.get("dirty", false)) or mirror == null:
		return false
	var sc := String(_tweaked_prop.get("scene", ""))
	var sec := patch.section(sc)
	var keys: Array = _tweaked_prop.get("keys", [])
	var slice := {}
	var sets := {}
	var adds: Array = []
	var swaps := {}
	for raw_key: Variant in keys:
		var k := String(raw_key)
		if k == "env":
			if sec.has("env") and not (sec.env as Dictionary).is_empty():
				slice["env"] = (sec.env as Dictionary).duplicate(true)
		elif k.begins_with("add:"):
			var aid := k.trim_prefix("add:")
			for a: Variant in sec.get("add", []):
				if a is Dictionary and String((a as Dictionary).get("id", "")) == aid:
					adds.append((a as Dictionary).duplicate(true))
		elif k.begins_with("swap:"):
			var sk := k.trim_prefix("swap:")
			if (sec.get("swap", {}) as Dictionary).has(sk):
				swaps[sk] = (sec.swap as Dictionary)[sk]
		else:
			if (sec.get("set", {}) as Dictionary).has(k):
				sets[k] = ((sec.set as Dictionary)[k] as Dictionary).duplicate(true)
			if (sec.get("swap", {}) as Dictionary).has(k):
				swaps[k] = (sec.swap as Dictionary)[k]
	if not sets.is_empty():
		slice["set"] = sets
	if not adds.is_empty():
		slice["add"] = adds
	if not swaps.is_empty():
		slice["swap"] = swaps
	_tweaked_prop["dirty"] = false
	return mirror.record_tweak(String(_tweaked_prop.get("id", "")), slice)


func dismiss_proposal(reason := "") -> bool:
	if proposal.is_empty():
		return false
	var id := String(proposal.id)
	var why := reason.strip_edges()
	mirror.decide(id, "dismissed", {}, why)
	_prop_variant = 0
	_clear_proposal()
	_sync_proposals()
	mirror.write_state(_live_state(), true)
	ui.toast("Dismissed %s%s: nothing was changed" % [id, " (%s)" % why if why != "" else ""])
	return true


# --- Freeform Ask & agent inbox

func _ask_default_context() -> Dictionary:
	if scene.is_empty():
		_scene_look()
	var ctx := {"scene": String(scene.get("key", "")), "target": "", "target_name": "", "pos": [], "camera": {}}
	var t: Dictionary = locked if not locked.is_empty() else hover
	if not t.is_empty():
		var k := String(t.get("key", ""))
		if k != "":
			ctx["target"] = k
			var sub: Variant = t.get("subject")
			ctx["target_name"] = String((sub as Node).name) if sub != null and is_instance_valid(sub) else _short_patch_label(k)
		var hit: Dictionary = t.get("hit", {}) if t.get("hit") is Dictionary else {}
		if hit.get("pos") is Vector3:
			ctx["pos"] = Pins.v3(hit.pos)
	var cam: Variant = view.get("cam")
	if is_instance_valid(cam) and cam is Camera3D:
		var c := cam as Camera3D
		ctx["camera"] = {"pos": Pins.v3(c.global_position), "rot_deg": Pins.v3(c.global_rotation_degrees), "fov": snappedf(c.fov, 0.01)}
	if not proposal.is_empty():
		ctx["proposal"] = String(proposal.get("id", ""))
	return ctx


## @handwave:action ask — opens the compact Ask card (F6 / handwave_ask, open or collapsed) with removable Scene / Target / Pin-frame context chips and live agent presence
func open_ask() -> void:
	if ui == null or inbox == null:
		return
	if not open:
		_ask_from_closed = true
	inbox.mark_read()
	ui.open_ask(_ask_default_context())
	draw_rev += 1


func close_ask() -> void:
	if ui == null:
		return
	var was_closed := _ask_from_closed
	_ask_from_closed = false
	ui.close_ask()
	if was_closed and not open and _mouse_was >= 0:
		Input.mouse_mode = _mouse_was as Input.MouseMode
		_mouse_was = -1
	draw_rev += 1


func toggle_ask() -> void:
	if ui != null and ui.ask_open:
		close_ask()
	else:
		open_ask()


func send_ask(text: String, opts: Dictionary = {}) -> Dictionary:
	if inbox == null:
		return {}
	var body := text.strip_edges()
	if body == "":
		return {}
	var ctx := {}
	if bool(opts.get("use_scene", true)) and String(opts.get("scene", "")) != "":
		ctx["scene"] = String(opts.scene)
	if bool(opts.get("use_target", true)) and String(opts.get("target", "")) != "":
		ctx["target"] = String(opts.target)
		if opts.get("pos") is Array and (opts.pos as Array).size() == 3:
			ctx["pos"] = opts.pos
	if opts.get("camera") is Dictionary and not (opts.camera as Dictionary).is_empty():
		ctx["camera"] = opts.camera
	if String(opts.get("proposal", "")) != "":
		ctx["proposal"] = String(opts.proposal)
	if bool(opts.get("views", false)):  # + Views: capture what is stale first, then send (send_ask_views)
		if _ask_busy:
			return {}
		send_ask_views(body, opts)
		return {"pending": true}
	if opts.get("views_list") is Array and not (opts.views_list as Array).is_empty():
		ctx["views"] = opts.views_list
	if bool(opts.get("pin_frame", false)) and pins != null:
		if scene.is_empty():
			_scene_look()
		var screen := get_viewport().get_visible_rect().size * 0.5
		var pin := Pins.make_moment(pins.next_id(), scene, view, screen)
		pin.note = body
		var pid := pins.add(pin)
		_push_undo({"kind": "pin", "was": {pid: null}})
		_snap_crop(pid, screen, true)
		ctx["pin"] = pid
	var sent := inbox.send(body, ctx)
	if sent.is_empty():
		ui.toast("Could not write requests.json", true)
		return {}
	draw_rev += 1
	if inbox.agent_live:
		ui.toast("Sent %s to agent%s%s" % [String(sent.id), " · pinned #%d" % int(ctx.pin) if ctx.has("pin") else "",
				" · %d view%s" % [(ctx.views as Array).size(), "" if (ctx.views as Array).size() == 1 else "s"] if ctx.has("views") else ""])
	else:
		ui.toast("Saved %s · no agent listening (run handwave.py listen)" % String(sent.id), true)
	if _ask_from_closed:
		close_ask()
	return sent


# --- Camera Bookmarks & Capture All Angles

func _handle_bookmark_request(req: Dictionary) -> void:
	await get_tree().process_frame
	var kind := String(req.get("kind", ""))
	if kind == "view":
		var bid := String(req.get("id", ""))
		if bid != "":
			if not open:
				set_open(true)
			if not tools:
				set_tools(true, false)
			await view_bookmark(bid)
	elif kind == "capture":
		var gate := capture_gate(stage, open and tools, bool(bookmarks.config().unattended), _unwatched or DisplayServer.get_name() == "headless")
		if gate == "now":
			await _run_capture_request(req)
		else:
			_defer_capture(req)
	_handling_bm_req = false


## @handwave:action capture-gate — whether an agent's capture request may take the camera now ("now") or must ask the person first ("ask"): now in StageCam, in the open Tools workspace, with Unattended on (Views, or the project setting handwave/bookmarks/unattended_capture), or in a run nobody watches (headless, the selfcheck). A person at play keeps their camera: a toast offers Run now
static func capture_gate(staged: bool, workspace: bool, unattended: bool, unwatched: bool) -> String:
	return "now" if staged or workspace or unattended or unwatched else "ask"


func _defer_capture(req: Dictionary) -> void:
	_pending_capture = req.duplicate(true)
	if bookmarks != null:
		bookmarks.hold_request(int(req.get("rev", 0)), "the player is at play: the game asked them (Run now) instead of taking the camera")
	if ui != null:
		var key := str(req.scene) if req.get("scene") is String and str(req.scene) != "" else str(scene.get("key", ""))
		var n := 1 if req.get("id") is String and str(req.id) != "" else bookmarks.for_scene({"key": key}).size() if bookmarks != null else 0
		var what := "starter view captures" if n == 0 else "%d view capture%s" % [n, "" if n == 1 else "s"]
		ui.toast_action("Agent wants %s ·" % what, "Run now", run_pending_capture, RUN_NOW_TOAST)
	draw_rev += 1


## @handwave:action run-pending-capture — the toast's Run now: runs the agent's capture request the game held for the person (it also runs by itself when they open Tools or StageCam before it expires)
func run_pending_capture() -> Dictionary:
	if _pending_capture.is_empty() or _capturing_bookmarks:
		return {}
	var req := _pending_capture
	_pending_capture = {}
	return await _run_capture_request(req)


func _poll_pending_capture() -> String:
	## Twice a second while a request is held: it expires (a last_capture with status "expired" tells the agent), or
	## the person came to the workspace (Tools or StageCam) and it runs. Returns what happened: "", "expired", "run".
	if _pending_capture.is_empty() or _capturing_bookmarks or bookmarks == null:
		return ""
	if float(_pending_capture.get("expires", 0.0)) > 0.0 and Time.get_unix_time_from_system() > float(_pending_capture.expires):
		bookmarks.expire_request(int(_pending_capture.get("rev", 0)), String(_pending_capture.get("scene", "")) if _pending_capture.get("scene") is String else "",
				"the player was at play and nobody pressed Run now before the request expired")
		_pending_capture = {}
		draw_rev += 1
		return "expired"
	if capture_gate(stage, open and tools, bool(bookmarks.config().unattended), false) == "now":
		run_pending_capture()
		return "run"
	return ""


func _run_capture_request(req: Dictionary) -> Dictionary:
	return await capture_bookmarks(String(req.get("scene", "")) if req.get("scene") is String else "", String(req.get("id", "")) if req.get("id") is String else "",
			int(req.get("rev", 0)), bool(req.get("auto_frame", false)))


func stale_views() -> Array:
	## This scene's views that were never captured, or not since the patch last changed.
	if bookmarks == null or patch == null:
		return []
	return bookmarks.stale_ids(scene, int(patch.doc.get("rev", 0)))


## @handwave:action bookmark-save-view — saves the current 3D camera pose into bookmarks.json under <file>.lock (Alt+B or Views > + Save View)
func save_bookmark(name := "", note := "", id := "") -> Dictionary:
	if bookmarks == null:
		return {}
	if _dirty or scene.is_empty():
		_refresh_view()
	var cam := view.get("cam") as Camera3D
	if cam == null or not is_instance_valid(cam):
		if ui != null:
			ui.toast("Camera views need a 3D camera", true)
		return {}
	var saved := bookmarks.save_bookmark(name, scene, cam, note, id)
	if saved.is_empty():
		if ui != null:
			ui.toast("Could not save camera view", true)
		return {}
	active_bookmark = String(saved.id)
	draw_rev += 1
	var here := bookmarks.for_scene(scene)
	var idx := -1
	for i in here.size():
		if String((here[i] as Dictionary).get("id", "")) == active_bookmark:
			idx = i
			break
	if ui != null:
		var key_hint := " (Alt+%d)" % (idx + 1) if idx >= 0 and idx < 9 else ""
		ui.toast("Saved view: %s%s" % [String(saved.name), key_hint])
	return saved


## @handwave:action save-pin-as-view — a pin row's star: the pin's camera (its place, basis and lens) becomes a saved view of the pin's scene, `from_pin` set, so a good playtest angle comes back with Alt+1–9 and goes into Capture All
func save_pin_as_view(id: int) -> Dictionary:
	if bookmarks == null or pins == null:
		return {}
	var pin := pins.find(id)
	var cam: Dictionary = pin.get("camera", {}) if pin.get("camera") is Dictionary else {}
	var pin_scene: Dictionary = pin.get("scene", {}) if pin.get("scene") is Dictionary else {}
	if pin.is_empty() or not (cam.get("position") is Array) or str(pin_scene.get("key", "")) == "":
		if ui != null:
			ui.toast("Pin #%d has no 3D camera to save as a view" % id, true)
		return {}
	var pose := {"position": cam.position, "fov": cam.get("fov", 75.0), "projection": cam.get("projection", "perspective")}
	if cam.get("basis") is Array:
		pose["basis"] = cam.basis
	if cam.get("rot_deg") is Array:
		pose["rot_deg"] = cam.rot_deg
	var note := String(pin.get("note", "")).strip_edges()
	var label := "Pin #%d%s" % [id, ": " + (note.substr(0, 24) + ("…" if note.length() > 24 else "")) if note != "" else ""]
	var saved := bookmarks.save_pose(label, pin_scene, pose, note, "pin-%d" % id, "overlay", {"from_pin": id})
	if saved.is_empty():
		if ui != null:
			ui.toast("Could not save pin #%d as a view" % id, true)
		return {}
	draw_rev += 1
	if ui != null:
		var idx := bookmarks.for_scene(pin_scene).map(func(b: Dictionary) -> String: return String(b.get("id", ""))).find(String(saved.id))
		ui.toast("Saved pin #%d as view: %s%s" % [id, String(saved.name), " (Alt+%d)" % (idx + 1) if idx >= 0 and idx < 9 else ""])
	return saved


func update_bookmark(id: String) -> Dictionary:
	if bookmarks == null:
		return {}
	var cur := bookmarks.find(id)
	if cur.is_empty():
		return {}
	var updated := save_bookmark(String(cur.get("name", id)), String(cur.get("note", "")), String(cur.get("id", id)))
	if not updated.is_empty() and ui != null:
		ui.toast("Updated view pose: %s" % String(updated.name))
	return updated


func delete_bookmark(id: String) -> bool:
	if bookmarks == null:
		return false
	var cur := bookmarks.find(id)
	var label := String(cur.get("name", id))
	if not bookmarks.remove(id):
		return false
	if active_bookmark == id:
		active_bookmark = ""
	draw_rev += 1
	if ui != null:
		ui.toast("Removed view: %s" % label)
	return true


## @handwave:action bookmark-view — jumps StageCam to a saved camera bookmark by id or name (Alt+1..9 or Views row click)
func view_bookmark(id: String) -> Dictionary:
	if bookmarks == null:
		return {"ok": false, "why": "bookmarks unavailable"}
	if _dirty or scene.is_empty():
		_refresh_view()
	var bm := bookmarks.find(id)
	if bm.is_empty():
		if ui != null:
			ui.toast("No saved view: %s" % id, true)
		return {"ok": false, "why": "no bookmark %s" % id}
	if scrub.frozen:
		toggle_scrub()
	var got: Dictionary = await Repro.view_bookmark(self, bm)
	if bool(got.ok):
		active_bookmark = String(bm.id)
		draw_rev += 1
	return got


func view_bookmark_index(idx: int) -> Dictionary:
	if bookmarks == null:
		return {"ok": false}
	if _dirty or scene.is_empty():
		_refresh_view()
	var here := bookmarks.for_scene(scene)
	if idx < 0 or idx >= here.size():
		return {"ok": false}
	return await view_bookmark(String((here[idx] as Dictionary).id))


func step_bookmark(delta: int) -> Dictionary:
	if bookmarks == null:
		return {"ok": false}
	if _dirty or scene.is_empty():
		_refresh_view()
	var here := bookmarks.for_scene(scene)
	if here.is_empty():
		return {"ok": false}
	var cur := -1
	for i in here.size():
		if String((here[i] as Dictionary).get("id", "")) == active_bookmark:
			cur = i
			break
	var next_i := posmod((0 if cur < 0 else cur) + delta, here.size()) if cur >= 0 else (0 if delta >= 0 else here.size() - 1)
	return await view_bookmark(String((here[next_i] as Dictionary).id))


func ask_about_bookmark(id: String) -> void:
	if bookmarks == null or ui == null or inbox == null:
		return
	var bm := bookmarks.find(id)
	if bm.is_empty():
		return
	var ctx := _ask_default_context()
	var sc: Dictionary = bm.get("scene", {}) if bm.get("scene") is Dictionary else {}
	if String(sc.get("key", "")) != "":
		ctx["scene"] = String(sc.key)
	var cam: Dictionary = bm.get("camera", {}) if bm.get("camera") is Dictionary else {}
	if not cam.is_empty():
		ctx["camera"] = cam
	inbox.mark_read()
	ui.open_ask(ctx, "Review view '%s': " % String(bm.get("name", id)))
	draw_rev += 1


func _measure_view_center() -> Dictionary:
	## Light meter reading at the center ray of the active 3D camera, for Capture All Angles.
	var cam := view.get("cam") as Camera3D
	var port := view.get("viewport") as Viewport
	if cam == null or not is_instance_valid(cam) or port == null or not is_instance_valid(port):
		return {}
	var center := port.get_visible_rect().size * 0.5
	var r := Pick.ray(view, center)
	var hits := Pick.cast(view, nodes, r[0], r[1])
	var hit: Dictionary
	if not hits.is_empty():
		hit = hits[0]
	else:
		hit = Pick.floor_hit(view, r[0], r[1])
	if hit.is_empty() or not (hit.get("pos") is Vector3):
		return {}
	var node := hit.get("node") as Node3D if hit.get("node") is Node3D else null
	var shade := Meter.shading(view, node, hit.get("normal", Vector3.UP)) if node != null else Meter.sprite_shading(view, nodes)
	var reading := Meter.measure(view, nodes, hit.pos, shade, {"weak": weak}, true)
	if reading.is_empty():
		return {}
	return {
		"total": snappedf(float(reading.get("total", 0.0)), 0.001),
		"verdict": String(reading.get("verdict", "")).to_lower(),
		"summary": String(reading.get("summary", "")),
		"at": Pins.v3(hit.pos),
	}


## @handwave:action bookmark-capture-all — hides the overlay, visits every saved camera bookmark of the scene via StageCam, captures HUD-less PNGs (captures/bm-*.png) and center light readings, restores the camera and writes bookmarks.json
func capture_bookmarks(scene_key := "", only_id := "", req_rev := 0, reframe := false, stale_only := false) -> Dictionary:
	if bookmarks == null or _capturing_bookmarks:
		return {}
	_capturing_bookmarks = true
	while _auto_busy:  # a passive shot has the overlay hidden for a frame: what it gives back is the state to keep
		await get_tree().process_frame
	if _dirty or scene.is_empty():
		_refresh_view()
	var target_scene := scene_key.strip_edges() if scene_key.strip_edges() != "" else String(scene.get("key", ""))
	var framed: Array = []
	var here_scene := target_scene == String(scene.get("key", ""))
	if here_scene and only_id.strip_edges() == "" and view.get("cam") != null and (reframe or bookmarks.for_scene(scene).is_empty()):
		framed = auto_frame_bookmarks(false).map(func(b: Dictionary) -> String: return String(b.get("id", "")))  # no empty wall: starter views first
	var todo_list: Array = []
	if only_id.strip_edges() != "":
		var one := bookmarks.find(only_id)
		if not one.is_empty():
			todo_list.append(one)
			if target_scene == "":
				var sc: Dictionary = one.get("scene", {}) if one.get("scene") is Dictionary else {}
				target_scene = String(sc.get("key", ""))
	else:
		for b: Dictionary in bookmarks.items:
			var sc: Dictionary = b.get("scene", {}) if b.get("scene") is Dictionary else {}
			if target_scene == "" or String(sc.get("key", "")) == target_scene:
				if not stale_only or Bookmarks.is_stale(b, int(patch.doc.get("rev", 0))):
					todo_list.append(b)
	var headless := DisplayServer.get_name() == "headless"
	if todo_list.is_empty():
		var empty_res := bookmarks.record_captures([], target_scene, req_rev, headless, int(patch.doc.get("rev", 0))) if req_rev > 0 else {}
		_capturing_bookmarks = false
		if ui != null and req_rev == 0:
			ui.toast("No saved views in this scene yet", true)
		return empty_res
	if view.get("cam") == null:
		var no_cam := bookmarks.record_captures([], target_scene, req_rev, headless, int(patch.doc.get("rev", 0))) if req_rev > 0 else {}
		_capturing_bookmarks = false
		if ui != null:
			ui.toast("Capture All needs a 3D camera", true)
		return no_cam

	var was_open := open
	var was_stage := stage
	var was_visible := visible
	var was_active := active_bookmark
	var was_cam_xf := _stage_cam.global_transform if was_stage and _stage_cam != null and is_instance_valid(_stage_cam) else Transform3D()
	var was_cam_fov := _stage_cam.fov if was_stage and _stage_cam != null and is_instance_valid(_stage_cam) else 75.0
	var was_cam_proj := _stage_cam.projection if was_stage and _stage_cam != null and is_instance_valid(_stage_cam) else Camera3D.PROJECTION_PERSPECTIVE
	var was_cam_size := _stage_cam.size if was_stage and _stage_cam != null and is_instance_valid(_stage_cam) else 10.0

	var hidden_helpers: Array = []
	for helper: Variant in [_heat_node, _sphere, ghost.get("node")]:
		if helper is Node3D and is_instance_valid(helper) and (helper as Node3D).visible:
			(helper as Node3D).visible = false
			hidden_helpers.append(helper)

	visible = false
	if not was_stage:
		_stage_enter(true)

	var results: Array = []
	for bm: Dictionary in todo_list:
		var bid := String(bm.get("id", ""))
		Repro.pose_camera(view, bm.get("camera", {}))
		await get_tree().process_frame
		if not headless:
			await get_tree().process_frame
		var frame := _frame_now()
		var rel_img := bookmarks.save_image(frame, target_scene, bid)
		var light := _measure_view_center()
		results.append({
			"id": bid,
			"name": String(bm.get("name", bid)),
			"image": rel_img,
			"captured_at": Time.get_datetime_string_from_system(true) + "Z",
			"light": light,
		})

	if was_stage:
		if _stage_cam != null and is_instance_valid(_stage_cam):
			_stage_cam.global_transform = was_cam_xf
			_stage_cam.projection = was_cam_proj
			_stage_cam.fov = was_cam_fov
			_stage_cam.size = was_cam_size
	else:
		_stage_exit()
		open = was_open

	for helper: Variant in hidden_helpers:
		if is_instance_valid(helper):
			(helper as Node3D).visible = true
	visible = was_visible
	active_bookmark = was_active

	var summary := bookmarks.record_captures(results, target_scene, req_rev, headless, int(patch.doc.get("rev", 0)), framed)
	_capturing_bookmarks = false
	_quiet_hitch()  # the frames this took are ours: no hitch shot of them
	draw_rev += 1
	if ui != null:
		var n := results.size()
		if headless:
			ui.toast("Captured %d view%s (light readings; headless)" % [n, "" if n == 1 else "s"], false, true)
		else:
			ui.toast("✓ Captured %d view%s · captures/bm-*.png" % [n, "" if n == 1 else "s"], false, true)
	return summary


## @handwave:action auto-frame — zero-setup starter views for the scene, from what the overlay already knows: Entry (the game's own camera), Wide (an elevated diagonal over the floor's bounds), Hero Light (the locked node, else the strongest light) and Darkest Spot (the dimmest floor cell of a coarse light probe, so a gap in the lighting shows itself). Fixed ids (auto-entry, auto-wide, auto-light, auto-dark) in one write: a second run updates them, and each is a view like any other to tweak or delete. Returns the views saved
func auto_frame_bookmarks(say := true) -> Array:
	if bookmarks == null:
		return []
	if _dirty or scene.is_empty():
		_refresh_view()
	var game_cam := _game_cam()
	if game_cam == null or not is_instance_valid(game_cam) or view.get("cam") == null:
		if ui != null and say:
			ui.toast("Auto-frame needs a 3D camera", true)
		return []
	var fov := game_cam.fov if game_cam.projection == Camera3D.PROJECTION_PERSPECTIVE else 70.0
	var box := AABB()
	var have := false
	for f: AABB in view.get("floors", []):
		box = f if not have else box.merge(f)
		have = true
	if not have:
		var looked := 0
		for n: Node3D in nodes:
			if (n is MeshInstance3D or n is CSGShape3D) and is_instance_valid(n) and n.is_visible_in_tree():
				var nb := n.global_transform * (n as VisualInstance3D).get_aabb()
				box = nb if not have else box.merge(nb)
				have = true
				looked += 1
				if looked >= 400:
					break
	var fwd := -game_cam.global_basis.z
	if not have:
		box = AABB(game_cam.global_position + fwd * 6.0 - Vector3(5.0, game_cam.global_position.y, 5.0), Vector3(10.0, 0.1, 10.0))
	var center := box.get_center()
	var ground_y := box.position.y + (box.size.y if box.size.y < 1.0 else 0.0)
	var focus := Vector3(center.x, ground_y + 0.6, center.z)
	var reach := clampf(maxf(box.size.x, box.size.z) * 0.5 + 1.0, 2.0, 40.0)
	var away := Vector3(game_cam.global_position.x - center.x, 0.0, game_cam.global_position.z - center.z)
	if away.length() < 0.5:
		away = Vector3(-fwd.x, 0.0, -fwd.z)
	away = (away.normalized() if away.length() > 0.001 else Vector3.BACK).rotated(Vector3.UP, deg_to_rad(35.0))
	var rows: Array = []
	rows.append({"id": "auto-entry", "name": "Entry", "camera": Bookmarks.camera_dict(game_cam),
			"note": "Where the game's camera stood", "extra": {"auto": "entry"}})
	var dist := clampf(reach / tan(deg_to_rad(fov * 0.5)) * 0.9, 3.0, 60.0)
	rows.append({"id": "auto-wide", "name": "Wide", "camera": _pose_dict(focus + away * dist * 0.8 + Vector3.UP * dist * 0.6, focus, fov),
			"note": "Elevated diagonal over the room's floor", "extra": {"auto": "wide"}})
	var hero: Variant = null
	var hero_word := ""
	var hero_reach := 4.0
	if not locked.is_empty() and locked.get("subject") is Node3D and is_instance_valid(locked.subject):
		hero = _anchor(locked)
		hero_word = "The locked %s" % _name_of(locked)
	else:
		var best := -1.0
		for l: Light3D in lights:
			if not is_instance_valid(l) or not l.is_visible_in_tree() or l is DirectionalLight3D:
				continue
			var r := (l as OmniLight3D).omni_range if l is OmniLight3D else ((l as SpotLight3D).spot_range if l is SpotLight3D else 0.0)
			var score := Meter.base_energy(l) * maxf(r, 0.5)
			if score > best:
				best = score
				var lp := l.global_position
				var floor_at := Vector3(lp.x, adapter.ground_height(view, lp.x, lp.z, ground_y), lp.z)
				if l is SpotLight3D:
					floor_at = lp - l.global_basis.z * minf(r, 4.0)
				hero = lp.lerp(floor_at, 0.5)
				hero_word = "The strongest light, %s" % Meter.light_name(l)
				hero_reach = r
	if hero is Vector3:
		var to := Vector3((hero as Vector3).x - center.x, 0.0, (hero as Vector3).z - center.z)
		var side := to.normalized() if to.length() > 0.3 else away
		var d := clampf(hero_reach * 0.8, 2.5, 8.0)
		rows.append({"id": "auto-light", "name": "Hero Light", "camera": _pose_dict((hero as Vector3) - side * d + Vector3.UP * d * 0.5, hero, fov),
				"note": hero_word, "extra": {"auto": "light"}})
	var step := clampf(maxf(box.size.x, box.size.z) / 8.0, 0.75, 4.0)
	var half := Vector2(clampf(box.size.x * 0.5, 1.0, 30.0), clampf(box.size.z * 0.5, 1.0, 30.0))
	var cells := Meter.heat_cells(view, nodes, Vector3(center.x, ground_y, center.z), step, half)
	if not cells.is_empty():
		var dim: Dictionary = cells[0]
		for c: Dictionary in cells:
			if float(c.total) < float(dim.total):
				dim = c
		var at: Vector3 = dim.at
		var back := Vector3(center.x - at.x, 0.0, center.z - at.z)
		var from_side := back.normalized() if back.length() > 0.3 else away
		rows.append({"id": "auto-dark", "name": "Darkest Spot", "camera": _pose_dict(at + from_side * 4.0 + Vector3.UP * 2.4, at + Vector3.UP * 0.4, fov),
				"note": "Dimmest floor cell: %.2f %s" % [float(dim.total), String(dim.verdict).to_lower()], "extra": {"auto": "dark"}})
	for r: Dictionary in rows:
		r["scene"] = scene
		r["by"] = "auto-frame"
	var saved := bookmarks.save_many(rows)
	_quiet_hitch()
	draw_rev += 1
	if ui != null and say:
		ui.toast("Auto-framed %d starter view%s · Alt+1–%d · Capture All shoots them" % [saved.size(), "" if saved.size() == 1 else "s", saved.size()], false, true)
	return saved


static func _pose_dict(from: Vector3, at: Vector3, fov: float) -> Dictionary:
	## A camera pose at `from` looking at `at`, as bookmarks.json holds it (rot_deg and basis say the same turn).
	var eye := from
	if absf((at - eye).normalized().y) > 0.999:
		eye += Vector3(0.0, 0.0, 0.05)
	var xf := Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)
	var e := xf.basis.get_euler()
	return {"position": Pins.v3(eye), "rot_deg": Pins.v3(Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))),
			"basis": [Pins.v3(xf.basis.x), Pins.v3(xf.basis.y), Pins.v3(xf.basis.z)], "fov": snappedf(fov, 0.01), "projection": "perspective"}


## @handwave:action ask-with-views — Ask's + Views chip at Send: this scene's stale views are captured first (none saved in a 3D scene: Auto-frame, then all), and the message carries each view's {id, name, image, light} so an agent sees the whole room at once
func send_ask_views(text: String, opts: Dictionary) -> Dictionary:
	if _ask_busy:
		return {}
	_ask_busy = true
	var plain := opts.duplicate(true)
	plain["views"] = false
	var shot := {}
	if bookmarks != null and view.get("cam") != null:
		if bookmarks.for_scene(scene).is_empty():
			shot = await capture_bookmarks("", "", 0, true)
		elif not stale_views().is_empty():
			shot = await capture_bookmarks("", "", 0, false, true)
	var list: Array = []
	if bookmarks != null:
		for b: Dictionary in bookmarks.for_scene(scene):
			var row := {"id": String(b.get("id", "")), "name": String(b.get("name", ""))}
			var cap: Variant = b.get("capture")
			row["image"] = (cap as Dictionary).get("image") if cap is Dictionary else null
			if cap is Dictionary and (cap as Dictionary).get("light") is Dictionary:
				row["light"] = (cap as Dictionary).light
			list.append(row)
	plain["views_list"] = list
	_ask_busy = false
	return send_ask(text, plain)


## @handwave:action auto-capture-tick — the passive criteria, each frame while one is on (bookmarks.json's auto_capture): the arrival in a scene (ENTER_SETTLE_S after it came, once a run), a hitch (a frame of real time over hitch_ms) and a dark spot (a light probe at the player, AUTO_DARK_MS apart). Never while paused, in StageCam, frozen, comparing or writing a pin, nor in the frames after a scene change or one we made long ourselves. A shot moves no camera and pauses nothing
func _auto_tick(now: int, frame_ms: float) -> void:
	if _auto_busy or _capturing_bookmarks or ui == null:
		return
	if stage or scrub.frozen or comparing or get_tree().paused or not _pin_draft.is_empty():
		_auto_quiet_until_ms = maxi(_auto_quiet_until_ms, now + 250)  # the frame after a pause is long: not a hitch
		return
	var key := String(scene.get("key", ""))
	var place := key + ("#%s" % str(scene.room) if key != "" and scene.get("room") != null else "")  # a scene's rooms are each an arrival
	if place != _auto_scene_key:
		_auto_scene_key = place
		_auto_settle_ms = now + int(Bookmarks.ENTER_SETTLE_S * 1000.0)
		_auto_enter_at_ms = _auto_settle_ms if bookmarks.enter_due(place) else -1
		return
	if key == "":
		return
	if _auto_enter_at_ms >= 0 and now >= _auto_enter_at_ms:
		_auto_enter_at_ms = -1
		_auto_shoot("enter", {})
		return
	if now < _auto_settle_ms:
		return
	if _auto_skip_frames > 0:
		_auto_skip_frames -= 1
		return
	if now >= _auto_quiet_until_ms and frame_ms > 0.0 and bookmarks.hitch_due(frame_ms, float(now) / 1000.0):
		var hperf := {
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
			"nodes_added": _nodes_added_frame,
		}
		if _nodes_added_site_frame != "":
			hperf["site"] = _nodes_added_site_frame
		_auto_shoot("hitch", {"frame_ms": snappedf(frame_ms, 0.1), "perf": hperf})
		return
	if bookmarks.on("dark") and now >= _auto_dark_next_ms:
		_auto_dark_next_ms = now + AUTO_DARK_MS
		_auto_dark_probe(now)


## @handwave:sensor auto-dark-probe — on_dark's light probe: the meter at the player (as a sprite standing there, shadows cast) against the running scene's lights; a scene with no light or no player is not probed
func _auto_dark_probe(now: int, at: Variant = null) -> Dictionary:
	var where: Variant = at if at is Vector3 else (adapter.player_position(view) if not view.is_empty() else null)
	if not (where is Vector3) or view.get("cam") == null:
		return {}
	var ls := _auto_light_list(now)
	if ls.is_empty():
		return {}
	var reading := Meter.measure(view, ls, (where as Vector3) + Vector3(0.0, Meter.SPRITE_Y, 0.0), Meter.sprite_shading(view, ls), {"weak": weak}, true)
	if reading.is_empty():
		return {}
	var light := {"total": snappedf(float(reading.get("total", 0.0)), 0.001), "verdict": String(reading.get("verdict", "")).to_lower(),
			"summary": String(reading.get("summary", ""))}
	if bookmarks.dark_due(float(reading.get("total", 0.0)), weak, where, float(now) / 1000.0):
		_auto_shoot("dark", {"light": light, "player": Pins.v3(where)})
	return light


func _auto_light_list(now: int) -> Array[Node3D]:
	## The lights the probe meters: the walked ones while open, else the running scene's, found again on a scene
	## change and every 5 s (no walk of the world each probe).
	var out: Array[Node3D] = []
	if open and not lights.is_empty():
		for l: Light3D in lights:
			out.append(l)
		return out
	var run := get_tree().current_scene
	if run != null and (run.get_instance_id() != _auto_lights_id or now >= _auto_lights_ms):
		_auto_lights_id = run.get_instance_id()
		_auto_lights_ms = now + 5000
		_auto_lights.clear()
		for n: Node in run.find_children("*", "Light3D", true, false):
			if not (_rig != null and is_instance_valid(_rig) and _rig.is_ancestor_of(n)):
				_auto_lights.append(n as Node3D)
	for l: Node3D in _auto_lights:
		if is_instance_valid(l):
			out.append(l)
	return out


func _quiet_hitch(ms := 600) -> void:
	## Our own work makes the next frame long (a walk of the world, a picture's encode, a patch, a bundle): no hitch shot
	## of it. Both a time and a frame count, as the work may take longer than the time.
	_auto_quiet_until_ms = maxi(_auto_quiet_until_ms, Time.get_ticks_msec() + ms)
	_auto_skip_frames = 2
	_perf_skip_frames = 2


func _auto_shoot(trigger: String, extra: Dictionary) -> Dictionary:
	## One passive shot: the frame as the player sees it (with our HUD up, the next frame drawn without it), the
	## scene, the game's camera and the player, into bookmarks.json's ring. No camera moves, nothing pauses.
	if bookmarks == null or _auto_busy:
		return {}
	_auto_busy = true
	var frame: Image = null
	if DisplayServer.get_name() != "headless":
		if ui != null and ui.visible:
			visible = false
			await RenderingServer.frame_post_draw
			frame = _frame_now()
			visible = true
		else:
			frame = _frame_now()
	var row := {"trigger": trigger, "scene": String(scene.get("key", ""))}
	var gc := _game_cam()
	if gc != null:
		row["camera"] = {"position": Pins.v3(gc.global_position), "rot_deg": Pins.v3(gc.global_rotation_degrees), "fov": snappedf(gc.fov, 0.01)}
	if not extra.has("player") and not view.is_empty():
		var who: Variant = adapter.player_position(view)
		if who is Vector3:
			row["player"] = Pins.v3(who)
	row.merge(extra, true)
	var got := bookmarks.add_shot(row, frame)
	_quiet_hitch()  # the picture's encode made this frame long
	_auto_busy = false
	draw_rev += 1
	return got


static func _short_patch_label(key: String) -> String:
	if key == "env":
		return "env"
	if key.begins_with("add:"):
		return key
	var head := key.get_slice("@", 0)
	return head.get_slice(":", 1) if ":" in head else head


static func _short_delta(field: String, before: Variant, after: Variant) -> String:
	if field == "pos" and before is Array and after is Array and (before as Array).size() >= 3 and (after as Array).size() >= 3:
		var parts: Array[String] = []
		var axes := ["X", "Y", "Z"]
		for i: int in 3:
			var d := float(after[i]) - float(before[i])
			if absf(d) >= 0.01:
				parts.append("%s%.2f%s" % ["+" if d > 0.0 else "", d, axes[i]])
		if not parts.is_empty():
			return "pos " + " ".join(parts)
	if field in ["energy", "range", "attenuation", "flicker", "flicker_hz"] and (before is int or before is float) and (after is int or after is float):
		var d := float(after) - float(before)
		if absf(d) >= 0.01:
			return "%s %s%.2f" % [field, "+" if d > 0.0 else "", d]
	return field


static func patch_diff_summary(scene_key: String, before_scenes: Dictionary, after_scenes: Dictionary, by: String, rev: int) -> Dictionary:
	## Summarizes what changed between two patch snapshots for a toast: {text, focus_key, count}.
	var who := "Patch rev %d" % rev if by == "" or by == Patch.WRITER else ("Agent" if by == "agent" else by)
	var before_sec: Dictionary = before_scenes.get(scene_key, {}) if before_scenes.get(scene_key) is Dictionary else {}
	var after_sec: Dictionary = after_scenes.get(scene_key, {}) if after_scenes.get(scene_key) is Dictionary else {}
	var changes: Array[Dictionary] = []
	var bset: Dictionary = before_sec.get("set", {}) if before_sec.get("set") is Dictionary else {}
	var aset: Dictionary = after_sec.get("set", {}) if after_sec.get("set") is Dictionary else {}
	for k: String in aset:
		if not bset.has(k):
			var fields: Array[String] = []
			if aset[k] is Dictionary:
				for f: String in (aset[k] as Dictionary):
					if f != "src":
						fields.append(f)
			changes.append({"key": k, "desc": "%s %s" % [_short_patch_label(k), ", ".join(fields) if not fields.is_empty() else "set"]})
		elif aset[k] != bset[k]:
			var bits: Array[String] = []
			if bset[k] is Dictionary and aset[k] is Dictionary:
				var bd := bset[k] as Dictionary
				var ad := aset[k] as Dictionary
				for f: String in ad:
					if f != "src" and (not bd.has(f) or bd[f] != ad[f]):
						bits.append(_short_delta(f, bd.get(f), ad[f]))
				for f: String in bd:
					if f != "src" and not ad.has(f):
						bits.append("-%s" % f)
			changes.append({"key": k, "desc": "%s %s" % [_short_patch_label(k), ", ".join(bits) if not bits.is_empty() else "updated"]})
	for k: String in bset:
		if not aset.has(k):
			changes.append({"key": k, "desc": "reverted %s" % _short_patch_label(k)})
	var badd := {}
	for item: Variant in (before_sec.get("add", []) if before_sec.get("add") is Array else []):
		if item is Dictionary and String((item as Dictionary).get("id", "")) != "":
			badd[String((item as Dictionary).id)] = item
	var aadd := {}
	for item: Variant in (after_sec.get("add", []) if after_sec.get("add") is Array else []):
		if item is Dictionary and String((item as Dictionary).get("id", "")) != "":
			aadd[String((item as Dictionary).id)] = item
	for id: String in aadd:
		if not badd.has(id):
			var label := String((aadd[id] as Dictionary).get("name", ""))
			if label == "":
				label = String((aadd[id] as Dictionary).get("cat", "add"))
			changes.append({"key": "add:" + id, "desc": "added %s (%s)" % [label, id]})
		elif aadd[id] != badd[id]:
			changes.append({"key": "add:" + id, "desc": "updated add:%s" % id})
	for id: String in badd:
		if not aadd.has(id):
			changes.append({"key": "add:" + id, "desc": "removed add:%s" % id})
	var bswap: Dictionary = before_sec.get("swap", {}) if before_sec.get("swap") is Dictionary else {}
	var aswap: Dictionary = after_sec.get("swap", {}) if after_sec.get("swap") is Dictionary else {}
	for k: String in aswap:
		if bswap.get(k) != aswap[k]:
			changes.append({"key": k, "desc": "swapped %s" % _short_patch_label(k)})
	for k: String in bswap:
		if not aswap.has(k):
			changes.append({"key": k, "desc": "unswapped %s" % _short_patch_label(k)})
	var benv: Dictionary = before_sec.get("env", {}) if before_sec.get("env") is Dictionary else {}
	var aenv: Dictionary = after_sec.get("env", {}) if after_sec.get("env") is Dictionary else {}
	if benv != aenv:
		var ebits: Array[String] = []
		for f: String in aenv:
			if not benv.has(f) or benv[f] != aenv[f]:
				ebits.append(f)
		for f: String in benv:
			if not aenv.has(f):
				ebits.append("-%s" % f)
		changes.append({"key": "env", "desc": "env %s" % ", ".join(ebits)})
	if changes.is_empty():
		var other := 0
		for sk: String in after_scenes:
			if sk != scene_key and after_scenes[sk] != before_scenes.get(sk):
				other += 1
		for sk: String in before_scenes:
			if sk != scene_key and not after_scenes.has(sk):
				other += 1
		if other > 0:
			return {"text": "%s: updated %d other scene%s" % [who, other, "" if other == 1 else "s"], "focus_key": "", "count": other}
		return {"text": "", "focus_key": "", "count": 0}
	if changes.size() == 1:
		return {"text": "%s: %s" % [who, String(changes[0].desc)], "focus_key": String(changes[0].key), "count": 1}
	var first := String(changes[0].desc)
	return {"text": "%s: %s (+%d more)" % [who, first, changes.size() - 1], "focus_key": "", "count": changes.size()}


# --- Pins

func _begin_pin(screen: Vector2) -> void:
	var id := _pin_at(screen)
	if id >= 0:  # an existing pin: its note opens again
		edit_pin(id, screen)
		return
	var hits := _hits_at(screen)
	if hits.is_empty():
		ui.toast("Nothing to pin here", true)
		return
	var t := _target(hits[0], 0, hits.size())
	_pin_draft = {"id": pins.next_id(), "edit": false, "screen": screen, "tags": [], "target": t,
			"label": _name_of(t) if t.subject != null else "floor"}
	var span := measure_record()
	if not span.is_empty():  # a kept span goes on the pin: the door and its width are one note
		_pin_draft["measure"] = span
	hover = t
	ui.open_pin(_pin_draft, "")


## @handwave:action pin-edit — a pin's note opened again: Ctrl+Click on its disc, or the drawer row's pencil
func edit_pin(id: int, screen := Vector2.INF) -> void:
	var pin := pins.find(id)
	if pin.is_empty():
		return
	if not screen.is_finite():  # from the drawer: by the pin when it is in view, else mid-window
		screen = Vector2(get_viewport().get_visible_rect().size) * 0.5
		if view.get("cam") != null and pin in pins.here(scene) and not Gizmo.behind(view, Pins.position_of(pin)):
			screen = Pick.to_screen(view, Pins.position_of(pin))
	_reveal(id)
	_pin_draft = {"id": id, "edit": true, "screen": screen, "tags": (pin.get("tags", []) as Array).duplicate(), "label": _pin_label(pin)}
	ui.open_pin(_pin_draft, String(pin.get("note", "")))


## @handwave:action pin-frame-cam — the drawer row's target: the StageCam flies to look at the pin from 4 m, on the heading it had
func frame_pin(id: int) -> void:
	var pin := pins.find(id)
	if pin.is_empty():
		return
	_reveal(id)
	if not (pin in pins.here(scene)):
		ui.toast("Pin #%d is in another scene: %s" % [id, (pin.get("scene", {}) as Dictionary).get("place", "?")], true)
		return
	if not (Pins.anchor(pin) is Vector3):  # an agent's pin on the screen, or one that names a scene and no place
		ui.toast("Pin #%d has no place in the world to look at" % id, true)
		return
	if view.get("cam") == null:
		ui.toast("Pin #%d is at %s" % [id, str(Pins.position_of(pin))])
		return
	if not stage:
		_stage_enter()
	if _stage_cam != null and is_instance_valid(_stage_cam):
		_stage_cam.global_position = Pins.position_of(pin) + _stage_cam.global_basis.z.normalized() * 4.0


func _cancel_pin() -> void:
	_pin_draft = {}
	ui.close_pin()


## @handwave:action pin — Ctrl+Click then Enter: a note pinned on the world (handwave_pins.gd)
func commit_pin(note: String) -> void:
	## Enter in the note: the pin, its light reading and its picture are saved; the keys go back to the game at once.
	var draft := _pin_draft
	_pin_draft = {}
	ui.close_pin()
	if draft.is_empty():
		return
	if draft.edit:
		var pin := pins.find(int(draft.id))
		if pin.is_empty():  # another writer took it out while its note was open
			return
		_push_undo(_pin_step([int(draft.id)]))
		if note.strip_edges() == "" and str(pin.get("kind", "")) != "moment":  # a moment stands with no note: its picture is the note
			pins.remove(int(draft.id))
			return
		pin.note = note
		pin.tags = draft.tags
		pins.put(pin)
		return
	if draft.has("todo_id"):  # a failed playtest todo step: save a moment pin and link fail_pin back onto the step
		var todo_id := String(draft.todo_id)
		var todo_text := String(draft.get("todo_text", ""))
		var final_note := note.strip_edges() if note.strip_edges() != "" else ("Failed: " + todo_text)
		var pin := Pins.make_moment(int(draft.id), scene, view, draft.screen)
		pin.note = final_note
		pin.tags = (draft.tags as Array).duplicate()
		var id := pins.add(pin)
		_push_undo({"kind": "pin", "was": {id: null}})
		_snap_crop(id, draft.screen, true)
		if checklist != null:
			checklist.set_status(todo_id, "failed", final_note, id)
		draw_rev += 1
		ui.toast("✗ Todo failed · pinned #%d" % id, true)
		return
	if note.strip_edges() == "" and (draft.tags as Array).is_empty():
		return
	var t: Dictionary = draft.target
	var pin := Pins.make(int(draft.id), note, draft.tags, scene, view, draft.screen, t.hit, t.src, t.get("reading", {}),
			t.key != "" and patch.is_patched(scene.key, t.key))
	if t.key != "" and not (pin.hit.src == null):
		(pin.hit.src as Dictionary).key = t.key
	pin.merge(draft.get("extra", {}), true)  # Pin This Frame: its "frame", "alpha" and "spatial" blocks
	if draft.has("measure"):
		pin["measure"] = draft.measure
	var id := pins.add(pin)  # the file is read again first: an agent's pin that took the draft's number keeps it, and this one gets the next
	_push_undo({"kind": "pin", "was": {id: null}})
	_snap_crop(id, draft.screen)


func _pin_step(ids: Array) -> Dictionary:
	## The undo step of a change to these pins: each as it is now, or null for one that is not there (Pins.swap).
	var was := {}
	for id: int in ids:
		var pin := pins.find(id)
		was[id] = pin.duplicate(true) if not pin.is_empty() else null
	return {"kind": "pin", "was": was}


func _snap_crop(id: int, screen: Vector2, whole := false) -> void:
	## The pin's picture: one frame with the overlay hidden.
	_quiet_hitch()
	if DisplayServer.get_name() == "headless":  # nothing is drawn: there is no picture to wait for
		return
	visible = false
	await RenderingServer.frame_post_draw
	var frame := _frame_now()
	visible = true
	pins.save_crop(frame, screen, id, whole)


func _frame_now() -> Image:
	## The window as it was last drawn, or null (a headless run draws nothing).
	if DisplayServer.get_name() == "headless":
		return null
	var tex := get_tree().root.get_texture()
	return tex.get_image() if tex != null else null


## @handwave:action mark-moment — the flagship of a playtest: the `handwave_mark_moment` input action (F4 unless the project's Input Map binds it, to a key or a pad button), open or collapsed, and the compact bar's Mark moment pill. At the press, with nothing asked: the frame the player is looking at is kept whole as the pin's picture, and a pin with the scene, the camera and the player (Pins.make_moment), the perf summary and a kept Measure span goes into annotations.json with an empty note. The game is not paused and no key is taken. The toast's Add note opens the note of that pin; its picture stays the one of the press. Returns the pin's id, or -1 with no scene to mark
func mark_moment() -> int:
	if pins == null or ui == null:
		return -1
	if _dirty or scene.is_empty():  # collapsed: the look at the scene that was put off
		_refresh_view()
	if scene.is_empty() or _freed(view.get("viewport")):
		ui.toast("No scene to mark yet", true)
		return -1
	_quiet_hitch()  # the picture's encode
	var frame: Image = _frame_now() if not ui.visible else null  # nothing of ours is on the screen: the last frame drawn is the one the player saw
	var moment := Pins.make_moment(pins.next_id(), scene, view, _mouse)
	if scrub != null:
		var ps := scrub.perf_summary(false)
		if not ps.is_empty():
			moment["perf"] = ps
	var span := measure_record()
	if not span.is_empty():
		moment["measure"] = span
	var id := pins.add(moment)
	_push_undo({"kind": "pin", "was": {id: null}})
	draw_rev += 1
	if frame != null:
		pins.save_crop(frame, _mouse, id, true)
	else:
		_snap_crop(id, _mouse, true)  # the HUD or a toast was up: the next frame, with the overlay hidden
	ui.toast_action("Moment saved ·", "Add note", edit_pin.bind(id), MOMENT_TOAST)
	return id


## @handwave:action export-playtest — the Review drawer's Export playtest…: the handwave folder as one .zip (Pins.export_zip: annotations.json, the pins' pictures, handwave_patch.json when there are scene edits) in HandwaveAdapter.export_dir(), the Desktop unless a project says otherwise. The toast names the file, and its path is on the clipboard. The editor's Pins tab takes it with Import playtest…. Returns the .zip's path, or ""
func export_playtest(to_dir := "") -> String:
	_quiet_hitch()
	if _save_due_ms >= 0 and not comparing:  # an edit not written yet goes too
		_save_due_ms = -1
		patch.save()
	var folder := to_dir if to_dir != "" else adapter.export_dir()
	var got := Pins.export_zip(pins.dir, folder.path_join("handwave-playtest-%s.zip" % Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")))
	if not got.ok:
		ui.toast("Nothing exported: %s" % got.message, true)
		return ""
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(String(got.path))
	ui.toast("✓ Playtest exported · %s · %s (path copied)" % [Pins.summary_words(got), got.path], false, true)
	ui.toast_left = EXPORT_TOAST
	return String(got.path)


## @handwave:action todo-check — marks a playtest todo step passed or skipped (clicking the same status again toggles back to pending) in checklist.json
func check_todo(id: String, status: String) -> bool:
	if checklist == null:
		return false
	var cur := checklist.find(id)
	if cur.is_empty():
		return false
	var next_status := "pending" if String(cur.get("status", "pending")) == status else status
	if not checklist.set_status(id, next_status):
		return false
	draw_rev += 1
	if next_status == "passed":
		ui.toast("✓ Passed: %s" % Ui._clip(String(cur.get("text", id)), 44), false, true)
	elif next_status == "skipped":
		ui.toast("– Skipped: %s" % Ui._clip(String(cur.get("text", id)), 44))
	else:
		ui.toast("Reset to pending: %s" % Ui._clip(String(cur.get("text", id)), 44))
	return true


## @handwave:action todo-fail — marks a playtest todo step failed and opens the quick pin note popover linked to it (Enter saves a screenshot pin and writes fail_pin onto the step; Esc keeps it failed with no pin). Clicking again on an already-failed step resets it to pending
func fail_todo(id: String) -> bool:
	if checklist == null or pins == null or ui == null:
		return false
	var cur := checklist.find(id)
	if cur.is_empty():
		return false
	if String(cur.get("status", "pending")) == "failed":
		if not checklist.set_status(id, "pending"):
			return false
		draw_rev += 1
		ui.toast("Reset to pending: %s" % Ui._clip(String(cur.get("text", id)), 44))
		return true
	if _dirty or scene.is_empty():
		_refresh_view()
	if not checklist.set_status(id, "failed"):
		return false
	draw_rev += 1
	var text := String(cur.get("text", id))
	var screen := ui.size * 0.5 if ui.size.x > 0.0 else Vector2(400.0, 260.0)
	_pin_draft = {"id": pins.next_id(), "edit": false, "todo_id": id, "todo_text": text, "screen": screen, "tags": ["Bug"],
			"label": "Failed · " + Ui._clip(text, 34)}
	ui.open_pin(_pin_draft, "")
	ui.toast("Marked failed · type why and Enter to pin a frame, or Esc to skip note", true)
	return true


## @handwave:action todo-locate — jumps to a playtest todo step's linked pin (frame_pin) or scene target node (resolve_target + StageCam frame + pulse)
func locate_todo(id: String) -> bool:
	if checklist == null:
		return false
	var cur := checklist.find(id)
	if cur.is_empty():
		return false
	var pin_id := int(cur.get("pin", 0)) if cur.get("pin") != null else 0
	if pin_id <= 0 and cur.get("fail_pin") != null:
		pin_id = int(cur.get("fail_pin", 0))
	if pin_id > 0:
		frame_pin(pin_id)
		return true
	var target := String(cur.get("target", ""))
	if target == "":
		return false
	if _dirty or nodes.is_empty():
		_refresh_view()
	var node := resolve_target(target)
	if node == null or not is_instance_valid(node):
		ui.toast("Target '%s' is not in this scene" % target, true)
		return false
	if node is Node3D:
		if tools:
			_lock_node(node as Node3D)
		var at := (node as Node3D).global_position
		pulse_at(at)
		if view.get("cam") != null:
			if not stage:
				_stage_enter()
			if _stage_cam != null and is_instance_valid(_stage_cam):
				_stage_cam.global_position = at + _stage_cam.global_basis.z.normalized() * 4.0
		draw_rev += 1
		return true
	return false


func _reveal(id: int) -> void:
	## A pin chosen in the drawer: it is the one in focus, and an agent's pin shows its disc from here on.
	_pin_focus = id
	ui.qa_shown[id] = true
	draw_rev += 1


## @handwave:action pin-delete — Ctrl+RightClick on a pin or its drawer row, F2+Backspace for the last
func delete_pin(id: int) -> void:
	_push_undo(_pin_step([id]))
	pins.remove(id)
	ui.toast("Pin #%d deleted · Ctrl+Z puts it back" % id)


## @handwave:action pin-resolve — the drawer row's tick: the pin is done in one click (status "done", resolved_by "overlay"), as `handwave.py pins resolve` and the editor panel's Resolve write it; it leaves the world and the list, Show Done lists it, Ctrl+Z opens it again. For an agent's QA pin the person has read, and for the person's own
func resolve_pin(id: int) -> void:
	pins.poll()
	var pin := pins.find(id)
	if pin.is_empty() or Pins.is_done(pin):
		return
	_push_undo(_pin_step([id]))
	pin.status = "done"
	pin.resolved = Time.get_datetime_string_from_system()
	pin.resolved_by = "overlay"
	pins.put(pin)
	ui.toast("✓ Pin #%d resolved · Ctrl+Z opens it again" % id, false, true)


## @handwave:action pin-clear-done — the drawer's Archive Done (N) pill: every resolved pin goes from annotations.json into annotations_archive.json (Ctrl+Z puts them back in the list)
func clear_done_pins() -> void:
	pins.poll()
	var step := _pin_step(pins.pins.filter(func(pin: Dictionary) -> bool: return Pins.is_done(pin)).map(func(pin: Dictionary) -> int: return int(pin.id)))
	var n := pins.archive_done()
	if n == 0:
		ui.toast("No resolved pins to archive")
		return
	_push_undo(step)
	ui.toast("✓ %d resolved pin%s archived to %s" % [n, "" if n == 1 else "s", Pins.ARCHIVE_FILE], false, true)


func _drop_last_pin() -> void:
	var mine := pins.here(scene).filter(func(pin: Dictionary) -> bool: return not Pins.is_done(pin))
	if not mine.is_empty():
		delete_pin(int((mine[-1] as Dictionary).id))


func _pin_at(screen: Vector2) -> int:
	## The pin whose disc is under the point, or -1.
	for pin: Dictionary in pins.here(scene) if not scene.is_empty() else []:
		var at: Variant = pin_screen(pin)  # a resolved pin, or one the drawer's filter leaves out, has no disc
		if at is Vector2 and ui.pin_marked(pin) and (at as Vector2).distance_to(screen) <= Ui.PIN_R + 2.0:
			return int(pin.id)
	return -1


func pin_screen(pin: Dictionary) -> Variant:
	## Where a pin's disc is on the window, or null: it is behind the camera, the view has no camera for a pin in the
	## world, or the pin has no place (Pins.anchor).
	if view.is_empty():
		return null
	var at: Variant = Pins.anchor(pin)
	if at is Vector2:
		return Pick.from_view(view, at)
	if at is Vector3 and view.get("cam") != null and not Gizmo.behind(view, at):
		return Pick.to_screen(view, at)
	return null


func select_pin(id: int) -> void:
	_reveal(id)


func _pin_label(pin: Dictionary) -> String:
	var src: Variant = (pin.get("hit", {}) as Dictionary).get("src")
	return String((src as Dictionary).get("id", "")) if src is Dictionary and String((src as Dictionary).get("id", "")) != "" else "floor"


func _name_of(t: Dictionary) -> String:
	var src: Dictionary = t.src
	if String(src.get("id", "")) != "":
		return String(src.id)
	var n: Node3D = t.subject
	return String(n.name) if not String(n.name).begins_with("@") else n.get_class()


# --- 3D helpers that are real nodes. Each hangs under one rig, so none is ever taken out of a parent that is not ours.

## @handwave:action world-rig — the one Node3D every 3D helper of Handwave hangs under (the heat-map, the range sphere, the StageCam, the ghost); a project's own helper mesh goes under _world_rig() too, so it is never picked and is freed with the overlay
func _world_rig() -> Node3D:
	## The rig is the overlay's own child when the view is the window's viewport: a Node3D under a plain Node draws in
	## that viewport's world, and it is freed with the overlay. A world in a SubViewport gets the rig inside it.
	var want: Node = self
	var port := view.get("viewport") as Viewport
	if port != null and is_instance_valid(port) and port != get_viewport():
		want = port
	if _rig == null or not is_instance_valid(_rig):
		_rig = Node3D.new()
		_rig.name = "HandwaveRig"
		_rig.process_mode = Node.PROCESS_MODE_ALWAYS
		_rig.add_to_group(Pick.GROUP)
	if _rig.get_parent() != want:
		_applying = true
		if _rig.get_parent() != null:
			_rig.get_parent().remove_child(_rig)
		want.add_child(_rig)
		_applying = false
	return _rig


func _rig_add(n: Node3D) -> void:
	n.add_to_group(Pick.GROUP)
	_applying = true
	_world_rig().add_child(n)
	_applying = false


func _build_heat() -> void:
	if _heat_node != null and is_instance_valid(_heat_node):
		_heat_node.queue_free()
	_heat_node = null
	if not heat or view.get("cam") == null:
		return
	var window := heat_window()
	var cells := Meter.heat_cells(view, nodes, window.around, heat_step, window.half, window.from)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var tile := PlaneMesh.new()
	tile.size = Vector2.ONE * heat_step * 0.98
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	tile.material = m
	mm.mesh = tile
	mm.instance_count = cells.size()
	for i in cells.size():
		var cell: Dictionary = cells[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, (cell.at as Vector3) + Vector3(0.0, 0.03, 0.0)))
		# 0.26 at most, and darkened: an unshaded tile is far brighter than a lamp-lit floor, so a bright tint would bury it
		mm.set_instance_color(i, Color(Ui.verdict_color(cell.verdict).darkened(0.5), 0.14 + 0.12 * clampf(float(cell.total) / 1.5, 0.0, 1.0) if cell.verdict == "GOOD" else 0.26))
	_heat_node = MultiMeshInstance3D.new()
	_heat_node.multimesh = mm
	_heat_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig_add(_heat_node)


## @handwave:sensor heat-window — where the heat-map samples: heat_window() gives {around, half, from}. `around` is the ground the view's middle looks at (so a StageCam flown across a town takes the map with it), at the height of what it sees there; `half` (x, z) is fitted to the ground the view shows, from HEAT_HALF to HEAT_MOST; `from` is where the walk starts: the player when inside that window, else `around`
func heat_window() -> Dictionary:
	var port_size := Vector2(get_viewport().get_visible_rect().size)
	var box: Control = view.get("box")
	var rect := Rect2(box.global_position, box.size) if box != null else Rect2(Vector2.ZERO, port_size)
	var around := Vector3.ZERO
	var who: Variant = adapter.player_position(view)
	var hits := _hits_at(rect.position + rect.size * Vector2(0.5, 0.6))
	if not hits.is_empty():
		around = hits[0].pos
	elif who is Vector3:
		around = who
	elif not locked.is_empty():
		around = (locked.hit as Dictionary).pos
	var half := HEAT_HALF
	var ground := Plane(Vector3.UP, around.y)
	for corner: Vector2 in [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0)]:
		var r := Pick.ray(view, rect.position + rect.size * corner)
		var at: Variant = ground.intersects_ray(r[0], r[1])
		if at is Vector3:  # a corner that looks at the sky adds nothing
			half = half.max(Vector2(absf((at as Vector3).x - around.x), absf((at as Vector3).z - around.z)))
	half = half.min(Vector2.ONE * HEAT_MOST)
	var from := around
	if who is Vector3 and absf((who as Vector3).x - around.x) <= half.x and absf((who as Vector3).z - around.z) <= half.y:
		from = who
	return {"around": around, "half": half, "from": from}


func _place_sphere() -> void:
	## The range of the locked light (or of the light on the ghost), as a faint sphere seen from inside. Shown for
	## that one light only: a room of lights adds no spheres.
	var sub: Variant = locked.get("subject") if not locked.is_empty() else null
	var l := sub as Light3D if sub != null and is_instance_valid(sub) else null
	if not ghost.is_empty() and is_instance_valid(ghost.get("node")) and ghost.node is Light3D:
		l = ghost.node
	var reach := (l as OmniLight3D).omni_range if l is OmniLight3D else ((l as SpotLight3D).spot_range if l is SpotLight3D else 0.0)
	if not open or reach <= 0.0:
		if _sphere != null and is_instance_valid(_sphere):
			_sphere.visible = false
		return
	if _sphere == null or not is_instance_valid(_sphere):
		_sphere = MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(T.BLUE, 0.05)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.no_depth_test = true
		ball.material = m
		_sphere.mesh = ball
		_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig_add(_sphere)
	_world_rig()  # the view moved to another viewport: the rig follows it
	_sphere.visible = true
	_sphere.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * reach), l.global_position)


# --- Space: Director Pause and the StageCam

## @handwave:action stagecam — Space, the StageCam pill: pauses the tree and flies a camera of our own (toggle_stage, stage_fly, stage_home); the game's camera and its pause come back on the way out
func toggle_stage() -> void:
	if stage:
		_stage_exit()
	else:
		_stage_enter()


func _sync_director_hold() -> void:
	var want := (stage or (scrub != null and scrub.frozen)) and is_inside_tree()
	if want == _director_held:
		return
	_director_held = want
	if adapter != null:
		adapter.hold_director(view, want)


func _stage_enter(quiet := false) -> void:
	## The tree is paused (its own pause is kept, to give back) and, in a 3D view, a camera of ours takes the game
	## camera's place exactly: same pose, lens and clip planes. A 2D or UI view is paused only.
	if view.is_empty() or _dirty:
		_refresh_view()
	_stop_rumble()
	open = true
	stage = true
	_stage_via_scrub = false
	_paused_by_handwave = not get_tree().paused
	get_tree().paused = true
	var cam := view.get("cam") as Camera3D
	if cam != null and cam != _stage_cam:
		_stage_from = cam
		if _stage_cam == null or not is_instance_valid(_stage_cam):
			_stage_cam = Camera3D.new()
			_stage_cam.name = "StageCam"
			_stage_cam.process_mode = Node.PROCESS_MODE_ALWAYS
			_rig_add(_stage_cam)
		_world_rig()
		stage_home()
		_stage_cam.make_current()
		view.cam = _stage_cam
	_sync_director_hold()
	if ui != null and not quiet:
		ui.toast("StageCam: paused · hold right button + WASD QE to fly · Home resets · Space: back")


func _stage_exit() -> void:
	stage = false
	active_bookmark = ""
	_stage_via_scrub = false
	_fly_stop()
	if _stage_cam != null and is_instance_valid(_stage_cam) and _stage_cam.current:
		if _stage_from != null and is_instance_valid(_stage_from) and _stage_from.is_inside_tree():
			_stage_from.make_current()
			view.cam = _stage_from
		else:
			_stage_cam.clear_current()
			_dirty = true
	_stage_from = null
	if _paused_by_handwave:
		if scrub.frozen:
			scrub._was_paused = false  # F3 still holds the tree: it gives back the pause we took
		else:
			get_tree().paused = false
	_paused_by_handwave = false
	_sync_director_hold()


func _game_cam() -> Camera3D:
	## The game's own camera: the one the scrubber records and writes back, whatever the StageCam is doing.
	if stage and _stage_from != null and is_instance_valid(_stage_from):
		return _stage_from
	var cam: Variant = view.get("cam")
	return cam as Camera3D if cam != null and is_instance_valid(cam) else null  # a scene change may have freed it since the last look


static func _freed(v: Variant) -> bool:
	## An object that was freed. It is known by this alone: `v == null` is true for it, and `v is T`, `v as T` and
	## a typed variable are errors on it.
	return typeof(v) == TYPE_OBJECT and not is_instance_valid(v)


func _drop_freed() -> void:
	## A scene change can free a node the overlay still names: the game went into a fight and the room's lights are
	## gone. A freed target is let go (the lock, the hover, the ghost, the dragged lamp's light). After a node left
	## the tree, what was freed leaves the candidates (and so `lights`), the zones and Layer V's volumes; the walk
	## that finds the new world waits for _dirty as before. A node freed outside the tree sends no signal: every
	## loop over these lists still tests an entry before it casts it.
	if _freed(locked.get("subject")) or _freed(locked.get("node")):
		locked = {}
		gizmo.release()
		gizmo.handles.clear()
		draw_rev += 1
	elif _freed(locked.get("pair")):
		locked.pair = null
	if _freed(hover.get("subject")) or _freed(hover.get("node")):
		hover = {}
		_hover_stale = true
		draw_rev += 1
	if _freed(ghost.get("node")):
		ghost = {}
	if _freed(_pair.get("light")):
		_pair = {}
	if not _gone:
		return
	_gone = false
	var live: Array[Node3D] = nodes.filter(is_instance_valid)  # Limit: one pass over the candidates on a frame a node left the tree; count the removals of candidates if a huge world shows it
	if live.size() != nodes.size():
		nodes = live  # by the setter: the lights, and what is cached by _nodes_rev
		draw_rev += 1
	var named := func(d: Dictionary) -> bool: return not _freed(d.get("node"))
	if not zones.all(named) or not _zones_all.all(named):
		zones = zones.filter(named)
		_zones_all = _zones_all.filter(named)
	if not volumes.all(named):  # the faults and the lints name the same volumes: Layer V looks again
		volumes.clear()
		faults.clear()
		lints.clear()
		_overlap_due_ms = 0


func _sanitize_view() -> void:
	## A scene change can free the view's camera, viewport or host between two looks. The view is found again at once
	## (no walk of the world); what is still freed in it (an adapter's own entry) becomes null, so nothing casts it.
	var freed := false
	for v: Variant in view.values():
		if typeof(v) == TYPE_OBJECT and not is_instance_valid(v):
			freed = true
	if not freed:
		return
	_find_view()
	for k: Variant in view.keys():
		if typeof(view[k]) == TYPE_OBJECT and not is_instance_valid(view[k]):
			view[k] = null
	_dirty = true  # the world is walked again when the overlay next needs it
	_look_due = true
	draw_rev += 1


func stage_home() -> void:
	## [Home]: the StageCam back on the game camera's pose and lens.
	var from := _stage_from
	if from == null or not is_instance_valid(from) or _stage_cam == null or not is_instance_valid(_stage_cam):
		return
	_stage_cam.global_transform = from.global_transform
	for field: StringName in [&"projection", &"fov", &"size", &"near", &"far", &"keep_aspect", &"cull_mask", &"h_offset", &"v_offset", &"frustum_offset",
			&"environment", &"attributes"]:
		_stage_cam.set(field, from.get(field))


func stage_fly(dir: Vector3, look: Vector2, dt: float, fast := false) -> void:
	## One step of flight: `dir` is right, up (the world's) and back in the camera's own frame; `look` is mouse pixels.
	if _stage_cam == null or not is_instance_valid(_stage_cam):
		return
	if look != Vector2.ZERO:
		var e := _stage_cam.global_rotation
		_stage_cam.global_rotation = Vector3(clampf(e.x - look.y * LOOK, -1.5, 1.5), e.y - look.x * LOOK, 0.0)
		active_bookmark = ""
	if dir != Vector3.ZERO:
		var b := _stage_cam.global_basis
		_stage_cam.global_position += (b.x * dir.x + Vector3.UP * dir.y + b.z * dir.z).normalized() * stage_speed * (2.5 if fast else 1.0) * dt
		_fly_moved = true
		active_bookmark = ""


func _fly_start() -> void:
	if _fly:
		return
	_fly = true
	_fly_moved = false
	_fly_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _fly_stop() -> void:
	if _fly:
		_fly = false
		Input.mouse_mode = _fly_mouse


# --- Ghost Stamp: + Prop, + Actor and + Light put a preview on the cursor; a click writes the `add`

## @handwave:action ghost_stamp — the placement of a new prop, actor or light: begin_ghost(entry) puts a preview on the cursor, ghost_place(at) moves it and reads its overlap and light, stamp_ghost(stay) writes the add; place_at(entry, at, yaw) places with no ghost (a script, a test)
func begin_ghost(entry: Dictionary) -> void:
	cancel_ghost()
	if view.get("cam") == null:
		ui.toast("A new prop, actor or light needs a 3D view", true)
		return
	var node := patch._build_add(entry)
	if node == null:
		ui.toast("%s could not be made" % String(entry.get("asset", entry.get("actor_id", "It"))).get_file(), true)
		return
	node.remove_from_group(Src.ADDED)  # a preview, not an add: no key, never a pick candidate (it is under the rig)
	node.remove_meta(&"src")
	node.name = "HandwaveGhost"
	_ghost_look(node, T.CYAN)
	_applying = true
	_world_rig().add_child(node)
	_applying = false
	ghost = {"entry": entry, "node": node, "yaw": 0.0, "lift": LIGHT_LIFT if entry.get("cat", "light") == "light" else 0.0, "at": Vector3.ZERO, "overlap": 0,
			"depth": 0.0, "reading": {}, "volumes": [], "volumes_ms": -OVERLAP_MS, "normal": Vector3.UP, "mount": false,
			"wall": entry.get("cat", "") == "prop" and Adapter.has_word(String(entry.get("asset", "")).get_file().get_basename(), WALL_WORDS)}
	if ui != null:
		ui.release_filter()  # Q and E are the ghost's now, not a filter's text
		ui.toast("Ghost: Click places · Shift+Click stays · Q E turn · R F height · N: on a wall%s · RightClick cancels" % (" (on)" if bool(ghost.wall) else ""))
	_ghost_track()


func _ghost_look(n: Node, tint: Color) -> void:
	## The preview's look: every mesh under one see-through material, every sprite at GHOST_ALPHA; nothing casts a shadow.
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if n is SpriteBase3D:
		(n as SpriteBase3D).modulate.a = GHOST_ALPHA
	elif n is MeshInstance3D or n is MultiMeshInstance3D or n is CSGShape3D:
		var m := (n as GeometryInstance3D).material_override as StandardMaterial3D
		if m == null or not m.has_meta(&"handwave_ghost"):
			m = StandardMaterial3D.new()
			m.set_meta(&"handwave_ghost", true)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true
			m.emission_energy_multiplier = 0.35
			(n as GeometryInstance3D).material_override = m
		m.albedo_color = Color(tint.lightened(0.35), GHOST_ALPHA)
		m.emission = tint
	elif n is CollisionObject3D:  # a preview blocks nobody
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0
	for c: Node in n.get_children():
		_ghost_look(c, tint)


func _ghost_track() -> void:
	## The ghost under the cursor: on the first surface the mouse ray meets, else on the walkable ground, else on y = 0.
	if ghost.is_empty() or view.get("cam") == null:
		return
	var r := Pick.ray(view, _mouse)
	var hits := Pick.cast(view, nodes, r[0], r[1])
	var at: Variant = null
	var normal := Vector3.UP
	if not hits.is_empty():
		at = hits[0].pos
		normal = hits[0].get("normal", Vector3.UP)
	else:
		var ground := Pick.floor_hit(view, r[0], r[1])
		at = ground.pos if not ground.is_empty() else Plane(Vector3.UP, 0.0).intersects_ray(r[0], r[1])
	if at != null:
		ghost_place(at, normal)


## @handwave:action surface-align — [N] with a ghost on the cursor (on at once for an asset named wall, sconce, painting, sign, banner or mirror): on a wall the ghost turns to the wall's normal and its back stands flush on it; the add is written with ground: false, so it stays where it hangs
func ghost_place(at: Vector3, normal := Vector3.UP) -> void:
	## Stands the ghost at a world point (plus its height offset, turned by its yaw) and reads what a drop there would
	## give: how many things it would cut into (Layer V) and the light a figure would get.
	if ghost.is_empty() or not is_instance_valid(ghost.get("node")):
		ghost = {}
		return
	var node: Node3D = ghost.node
	var entry: Dictionary = ghost.entry
	var pos := at + Vector3(0.0, float(ghost.lift), 0.0)
	ghost.at = at
	ghost.normal = normal
	var out := Vector3(normal.x, 0.0, normal.z)
	ghost.mount = bool(ghost.get("wall", false)) and absf(normal.y) < 0.5 and out.length() > 0.001
	_ghost_turn(node, float(ghost.yaw))
	node.global_position = pos
	if bool(ghost.mount):  # on a wall: its own +z out of the wall, the back of its box on the surface
		out = out.normalized()
		_ghost_turn(node, rad_to_deg(atan2(out.x, out.z)) + float(ghost.yaw) - (ghost.get("rot", Vector3.ZERO) as Vector3).y)
		var box := Pick.bounds(node)
		var back := INF
		for i in 8:
			back = minf(back, (box.get_endpoint(i) - pos).dot(out))
		node.global_position = pos - out * back
	elif entry.get("cat", "") == "prop" and entry.get("ground", false):  # as the patch will: the foot on pos.y
		node.global_position.y = pos.y + node.global_position.y - Pick.bounds(node).position.y
	if carrying():
		_carry_pair()
	var now := Time.get_ticks_msec()
	if now - int(ghost.volumes_ms) >= OVERLAP_MS:
		ghost.volumes_ms = now
		ghost.volumes = Overlap.gather(view, nodes, at)
		var lit: Array[Node3D] = nodes.duplicate()
		if node is Light3D:
			lit.append(node)
		ghost.reading = Meter.measure(view, lit, Vector3(pos.x, at.y + Meter.SPRITE_Y, pos.z), Meter.sprite_shading(view, lit), {"weak": weak})
	var vol := Overlap.volume_of(node) if bool(ghost.get("solid", true)) else {}  # a carried light or zone takes no room
	var cuts: Array[Dictionary] = []
	if not vol.is_empty():
		vol.movable = true
		vol.kind = "prop"
		vol.solid = true
		cuts = Overlap._faults(vol, ghost.volumes, node)
	ghost.overlap = cuts.size()
	ghost.depth = float(cuts[0].depth) if not cuts.is_empty() else 0.0
	_ghost_look(node, T.RED if not cuts.is_empty() else T.CYAN)


func _ghost_key(code: Key, event: InputEventKey) -> bool:
	if carrying():
		if not director() and not code in [KEY_ESCAPE, KEY_PAGEUP, KEY_PAGEDOWN]:  # Live: the game keeps its letters (Q E R F N 0 move a player)
			return false
		if bool(ghost.carry.get("fresh", false)):  # the R that began the carry, held: its repeats are not a lift
			if event.echo:
				return true
			ghost.carry.fresh = false
	match code:
		KEY_Q, KEY_E:
			ghost.yaw = _stepped(float(ghost.yaw), -1.0 if code == KEY_Q else 1.0, 45.0 if event.shift_pressed else Gizmo.YAW_STEP)
		KEY_R:
			ghost.lift = float(ghost.lift) + (0.5 if event.shift_pressed else 0.1)
		KEY_F:
			ghost.lift = float(ghost.lift) - (0.5 if event.shift_pressed else 0.1)
		KEY_PAGEUP:
			ghost.lift = float(ghost.lift) + (0.5 if event.shift_pressed else 0.1)
		KEY_PAGEDOWN:
			ghost.lift = float(ghost.lift) - (0.5 if event.shift_pressed else 0.1)
		KEY_0:
			ghost.lift = 0.0
		KEY_N:
			if not event.echo:
				ghost.wall = not bool(ghost.get("wall", false))
				ui.toast("Surface Align on: point at a wall and the ghost stands flush on it" if bool(ghost.wall) else "Surface Align off: the ghost stands on the floor")
		KEY_ESCAPE:
			cancel_ghost()
			return true
		_:
			return false
	ghost_place(ghost.at, ghost.get("normal", Vector3.UP))
	return true


func stamp_ghost(stay := false) -> String:
	## Click: the ghost becomes an `add` where it stands (its id is returned). Shift+Click (`stay`): the ghost stays
	## on the cursor for the next one.
	if ghost.is_empty():
		return ""
	if carrying():
		return drop_carry()
	var id := ""
	if bool(ghost.get("mount", false)) and is_instance_valid(ghost.get("node")):  # hung on a wall: where the ghost stands, not on the ground
		var record: Dictionary = (ghost.entry as Dictionary).duplicate(true)
		record.ground = false
		record.pos = Pins.v3((ghost.node as Node3D).global_position)
		record.rot_deg = [0.0, snappedf((ghost.node as Node3D).global_rotation_degrees.y, 0.01), 0.0]
		id = _add(record)
	elif ghost.get("wire") == true:  # Place wired light: the light and the locked zone's wire to it, as one step
		id = wire_light_at((ghost.at as Vector3) + Vector3(0.0, float(ghost.lift), 0.0))
	else:
		id = place_at(ghost.entry, (ghost.at as Vector3) + Vector3(0.0, float(ghost.lift), 0.0), float(ghost.yaw))
	if stay:
		ghost.volumes_ms = -OVERLAP_MS  # the one just placed is a neighbour of the next
	else:
		cancel_ghost()
	return id


func cancel_ghost() -> void:
	## RightClick, Esc: the preview goes, nothing is written. A carried node shows again where it stood.
	if carrying():
		_carry_restore(ghost.carry)
	if not ghost.is_empty() and is_instance_valid(ghost.get("node")):
		(ghost.node as Node).queue_free()
	ghost = {}


func place_at(entry: Dictionary, at: Vector3, yaw_deg := 0.0) -> String:
	## Writes an `add` at a world point (a prop's or an actor's foot, a light's bulb) with a yaw, makes it, locks it,
	## and returns its id. `entry` is as light_entry(), prop_entry() or actor_record() make it; it is not changed.
	var record := entry.duplicate(true)
	record.pos = Pins.v3(at)
	if not is_zero_approx(yaw_deg) and record.get("cat", "light") != "light":
		record.rot_deg = [0.0, snappedf(yaw_deg, 0.01), 0.0]
	return _add(record)


func _ghost_turn(node: Node3D, yaw_deg: float) -> void:
	## The ghost's turn about the world's y. A carried node keeps its own tip (x) and roll (z) and its scale.
	if not carrying():
		node.global_rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
		return
	var base: Vector3 = ghost.get("rot", Vector3.ZERO)
	node.global_basis = Basis.from_euler(Vector3(deg_to_rad(base.x), deg_to_rad(yaw_deg), deg_to_rad(base.z))) * Basis.from_scale(ghost.carry.scale)


# --- Carry: the locked node rides the pointer as a ghost; a click puts it down as one patch edit

func carrying() -> bool:
	return ghost.has("carry")


## @handwave:action carry — [R] in StageCam with a node locked, and the card's Carry pill (Live too): the locked 3D node (a prop, a light, a zone; not one piece of a batch) is hidden and a see-through stand-in rides the pointer on Ghost Stamp's machinery: the surface under the pointer, red where it would cut into something, the light there (a carried light lights the room as it goes). The wheel turns it and PgUp PgDn lift it anywhere; in StageCam Q E turn, R F lift, N stands it on a wall. Click drops it: its pos (and rot_deg when it turned) as one undo step, a lamp's paired light with it. RightClick, Esc, F2, Playtest or a scene change put it back and write nothing. In Live the game keeps every letter: only Esc and PgUp PgDn are taken
func begin_carry() -> bool:
	cancel_ghost()
	if view.get("cam") == null or not _movable(locked) or not (locked.subject is Node3D):
		ui.toast("Carry takes a locked 3D node", true)
		return false
	if "#" in String(locked.get("key", "")):  # the subject is the whole batch: hiding it would hide every piece
		ui.toast("One piece of a batch moves by its handles: Carry takes whole nodes", true)
		return false
	if not _can_edit():
		return false
	var sub: Node3D = locked.subject
	var thing := not (sub is Light3D or sub is Area3D or sub is Marker3D)  # it stands on something and takes room
	var lamp := paired_light(locked)  # before the hide: it looks at what shows
	var preview := _carry_copy(sub)
	_ghost_look(preview, T.CYAN)
	_applying = true
	_world_rig().add_child(preview)
	_applying = false
	preview.global_transform = sub.global_transform
	var rot := upright_euler(sub.global_rotation_degrees)
	var here := sub.global_position
	var lift := 0.0
	if not thing:  # a light or a zone keeps its height over the floor under it
		lift = maxf(here.y - Pick.floor_y(view, here.x, here.z, here.y), 0.0)
	ghost = {"entry": {"cat": "prop" if thing else "carry", "ground": thing}, "node": preview, "yaw": rot.y, "rot": rot, "solid": thing,
			"lift": lift, "at": here - Vector3(0.0, lift, 0.0), "overlap": 0, "depth": 0.0, "reading": {}, "volumes": [], "volumes_ms": -OVERLAP_MS,
			"normal": Vector3.UP, "mount": false, "wall": false,
			"carry": {"target": locked, "node": sub, "visible": sub.visible, "from": here, "from_rot": rot, "scale": sub.global_basis.get_scale(), "fresh": true,
					"pair": lamp, "pair_from": lamp.global_position if lamp != null else Vector3.ZERO,
					"pair_key": String(lamp.get_meta(&"swap_of", Src.describe(lamp, view).key)) if lamp != null else ""}}
	sub.visible = false
	if ui != null:
		ui.release_filter()
		ui.toast(("Carry %s: Click drops · wheel turns · Q E R F N · RightClick or Esc puts it back" if director()
				else "Carry %s: aim and Click drops · wheel turns · PgUp PgDn height · RightClick or Esc puts it back") % _name_of(locked))
	draw_rev += 1
	if view.get("viewport") != null and not _over_ui():
		_ghost_track()
	return true


func _carry_copy(sub: Node3D) -> Node3D:
	## The carried node's stand-in: its meshes alone (no script, no collider, no group of the game's). A light is a
	## light of its own settings, so the room shows the light where it would go; a small ball shows where it is.
	if not (sub is Light3D):
		var copy := _ghost_copy(sub)
		copy.name = "HandwaveCarry"
		return copy
	var light := sub.duplicate(0) as Light3D
	for c: Node in light.get_children():
		light.remove_child(c)
		c.free()
	for m: StringName in light.get_meta_list():
		light.remove_meta(m)
	light.name = "HandwaveCarry"
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	ball.mesh = mesh
	light.add_child(ball)
	return light


func _carry_pair() -> void:
	## A carried lamp's paired light goes with its stand-in, turned with it (put back by _carry_restore, written by drop_carry).
	var c: Dictionary = ghost.carry
	var lamp: Variant = c.get("pair")
	if lamp == null or _freed(lamp) or not is_instance_valid(ghost.get("node")):
		return
	var node: Node3D = ghost.node
	var turn := deg_to_rad(float(ghost.yaw) - (c.from_rot as Vector3).y)
	(lamp as Light3D).global_position = node.global_position + ((c.pair_from as Vector3) - (c.from as Vector3)).rotated(Vector3.UP, turn)


func _carry_restore(c: Dictionary) -> void:
	if not _freed(c.get("node")) and c.get("node") != null:
		(c.node as Node3D).visible = bool(c.visible)
	var lamp: Variant = c.get("pair")
	if lamp != null and not _freed(lamp):
		(lamp as Light3D).global_position = c.pair_from


func drop_carry() -> String:
	## Click while carrying: the node where its stand-in stands, as one patch edit (one undo step with its paired
	## light). Returns its key, or "" when nothing was written.
	if not carrying():
		return ""
	var c: Dictionary = ghost.carry
	var preview: Node3D = ghost.node if is_instance_valid(ghost.get("node")) else null
	if preview == null or _freed(c.node):
		cancel_ghost()
		return ""
	var to_pos := preview.global_position
	var foot := Pick.bounds(preview).position.y
	var hung := bool(ghost.get("mount", false))
	var e := preview.global_basis.orthonormalized().get_euler()
	var to_rot := Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))
	var from_rot: Vector3 = c.from_rot
	var turned := not Basis.from_euler(Vector3(deg_to_rad(from_rot.x), deg_to_rad(from_rot.y), deg_to_rad(from_rot.z))).is_equal_approx(preview.global_basis.orthonormalized())
	var lamp: Variant = c.get("pair")
	var lamp_to := (lamp as Light3D).global_position if lamp != null and not _freed(lamp) else Vector3.INF
	cancel_ghost()  # the node shows again and the light stands where it was: the patch puts both where they go
	locked = c.target
	if not _can_edit():
		return ""
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	if lamp_to.is_finite() and String(c.pair_key) != "":
		_pair = {"light": lamp, "key": String(c.pair_key)}
		_pair_write(lamp_to)
		_pair = {}
	var fields := _pos_field(to_pos)
	if turned:
		fields.merge(_rot_field(to_rot))
	var key := String(locked.get("key", ""))
	var add := patch.find_add(scene.key, key.trim_prefix("add:")) if key.begins_with("add:") else {}
	if add.get("cat", "") == "prop" and add.get("ground", false) == true:  # the patch reads its y as the foot's
		if hung:
			fields["ground"] = false
		else:
			(fields.pos as Array)[1] = snappedf(foot, 0.001)
	edit(fields, false)
	ui.toast("Put %s down at %.2f, %.2f, %.2f%s · Ctrl+Z takes it back" % [_name_of(locked), to_pos.x, to_pos.y, to_pos.z, " with its light" if lamp_to.is_finite() else ""])
	return String(locked.get("key", ""))


# --- Tape Measure: two clicks, a span, graded against the player

## @handwave:action measure — [U] in StageCam, the strip's Measure pill (a 3D view; never in Compact Playtest): toggle_measure() turns the tape on or off. While on, the first click on a surface is A, the pointer is B, the second click keeps A to B on screen (a third starts again), Esc clears the span and then the tape. A kept span goes into live_state.json (`measure`) and onto the next F4 moment, Ctrl+Click pin or Pin span
func toggle_measure() -> void:
	if not measuring and view.get("cam") == null:
		ui.toast("Measure needs a 3D view", true)
		return
	measuring = not measuring
	measure = {}
	draw_rev += 1
	if measuring:
		ui.toast("Measure: click a surface for A, then B · graded against the player · Esc clears")


func clear_measure() -> bool:
	if measure.is_empty():
		return false
	measure = {}
	draw_rev += 1
	return true


func measure_click(screen: Vector2) -> void:
	var at: Variant = _measure_point(screen)
	if at == null:
		ui.toast("Nothing to measure from here", true)
		return
	measure_at(at)


func measure_at(at: Vector3) -> void:
	## One end of the tape at a world point: A, or B when A is waiting (the span is then kept), or a new A after a kept span.
	if measure.is_empty() or bool(measure.get("done", false)):
		measure = {"a": at, "b": at, "done": false}
	else:
		measure["b"] = at
		measure["done"] = true
	var size := player_size()
	measure["span"] = span(measure.a, measure.b, size.x, size.y)
	draw_rev += 1
	if bool(measure.done) and ui != null:
		ui.toast(span_words(measure.span))


func _measure_point(screen: Vector2) -> Variant:
	for h: Dictionary in _hits_at(screen):
		if h.get("pos") is Vector3:
			return h.pos
	return null


func _measure_track() -> void:
	## B follows the pointer until the second click.
	if measure.is_empty() or bool(measure.get("done", false)):
		return
	var at: Variant = _measure_point(_mouse)
	if at != null and not (at as Vector3).is_equal_approx(measure.b):
		measure["b"] = at
		var size := player_size()
		measure["span"] = span(measure.a, at, size.x, size.y)
		draw_rev += 1


func measure_record() -> Dictionary:
	## The kept span as pins and live_state.json hold it; {} while none is kept.
	return (measure.span as Dictionary).duplicate() if bool(measure.get("done", false)) and measure.get("span") is Dictionary else {}


## @handwave:sensor player-size — the player's width and height for the Tape Measure's grade, read from HandwaveAdapter.find_player: its first CollisionShape3D (a capsule, a cylinder, a box or a sphere, with its scale), else its visual bounds, else PLAYER_W by PLAYER_H (0.8 by 1.8 m). Read once a player
func player_size() -> Vector2:
	var p: Node = adapter.find_player(view) if adapter != null and not view.is_empty() else null
	if not (p is Node3D):
		return Vector2(PLAYER_W, PLAYER_H)
	if int(_player_dims.get("id", 0)) != p.get_instance_id():
		_player_dims = {"id": p.get_instance_id(), "size": player_dims(p as Node3D)}
	return _player_dims.size


static func player_dims(p: Node3D) -> Vector2:
	var shapes: Array[Node] = p.find_children("*", "CollisionShape3D", true, false)
	if p is CollisionShape3D:
		shapes.push_front(p)
	for raw: Node in shapes:
		var cs := raw as CollisionShape3D
		if cs.disabled or cs.shape == null:
			continue
		var sc := cs.global_basis.get_scale().abs()
		var across := maxf(sc.x, sc.z)
		var shape := cs.shape
		if shape is CapsuleShape3D:
			return Vector2((shape as CapsuleShape3D).radius * 2.0 * across, (shape as CapsuleShape3D).height * sc.y)
		if shape is CylinderShape3D:
			return Vector2((shape as CylinderShape3D).radius * 2.0 * across, (shape as CylinderShape3D).height * sc.y)
		if shape is BoxShape3D:
			var size := (shape as BoxShape3D).size * sc
			return Vector2(maxf(size.x, size.z), size.y)
		if shape is SphereShape3D:
			return Vector2.ONE * (shape as SphereShape3D).radius * 2.0 * maxf(across, sc.y)
	var box := Pick.bounds(p)
	if box.size.y > 0.1:
		return Vector2(maxf(box.size.x, box.size.z), box.size.y)
	return Vector2(PLAYER_W, PLAYER_H)


## @handwave:sensor tape-measure — span(a, b, width, height): a span as pins and live_state.json hold it: from, to, distance, horiz (the XZ part), vert (signed y), player_width, player_height, axis and grade. Mostly level (horiz at least MEASURE_MIN and not under |vert|) is a gap, axis "width": PASS when it is the player's width plus MEASURE_SLACK or more, TIGHT down to the width, BLOCKED under it. Mostly upright is a clearance, axis "height": CLEAR at the player's height or more, LOW under it. Shorter than MEASURE_MIN both ways: axis "point", grade ""
static func span(a: Vector3, b: Vector3, width: float, height: float) -> Dictionary:
	var d := b - a
	var horiz := Vector2(d.x, d.z).length()
	var axis := "point"
	var grade := ""
	if absf(d.y) > horiz and absf(d.y) >= MEASURE_MIN:
		axis = "height"
		grade = "CLEAR" if absf(d.y) >= height else "LOW"
	elif horiz >= MEASURE_MIN:
		axis = "width"
		grade = "PASS" if horiz >= width + MEASURE_SLACK else ("TIGHT" if horiz >= width else "BLOCKED")
	return {"from": Pins.v3(a), "to": Pins.v3(b), "distance": snappedf(d.length(), 0.01), "horiz": snappedf(horiz, 0.01), "vert": snappedf(d.y, 0.01),
			"player_width": snappedf(width, 0.01), "player_height": snappedf(height, 0.01), "axis": axis, "grade": grade}


static func span_words(m: Dictionary) -> String:
	## One line for the HUD and the toast: 1.45 m (XZ 1.42 · ΔY +0.10) · PASS >= 0.80 m player
	var words := "%.2f m (XZ %.2f · ΔY %+.2f)" % [float(m.get("distance", 0.0)), float(m.get("horiz", 0.0)), float(m.get("vert", 0.0))]
	var w := float(m.get("player_width", PLAYER_W))
	var h := float(m.get("player_height", PLAYER_H))
	match String(m.get("grade", "")):
		"PASS": words += " · PASS >= %.2f m player" % w
		"TIGHT": words += " · TIGHT >= %.2f m player (PASS from %.2f)" % [w, w + MEASURE_SLACK]
		"BLOCKED": words += " · BLOCKED < %.2f m player" % w
		"CLEAR": words += " · CLEAR >= %.2f m player" % h
		"LOW": words += " · LOW < %.2f m player" % h
	return words


func assets() -> PackedStringArray:
	## Every prop the test bar can add or swap in: scanned once (falling back to universal res:// scan when no adapter roots).
	if _assets.is_empty():
		var roots := adapter.asset_roots()
		if roots.is_empty():  # no adapter names a folder: the zero-config scan (levels, UI and effects left out)
			_assets = adapter.fallback_assets()
		for base: String in roots:
			_scan_assets(base, 0)
		_assets.sort()
	return _assets


func asset_category(asset: String) -> String:
	if not _asset_cats.has(asset):
		var named := adapter.categorize_asset(asset if not ("#" in asset) else Catalog.item_name(asset))
		_asset_cats[asset] = "Lighting" if named == "Other" and Catalog.kind_of("", asset) == "light_prop" else named
	return _asset_cats[asset]


func actors() -> Array[Dictionary]:
	## Every figure + Actor can place (the adapter's catalog, or fallback scan when empty).
	var own := adapter.actor_catalog()
	return own if not own.is_empty() else adapter.fallback_actor_catalog()


func _scan_assets(base: String, depth: int) -> void:
	var d := DirAccess.open(base)
	if d == null:
		return
	for f: String in d.get_files():
		if f.get_extension() in ["tscn", "gltf", "glb"]:
			_assets.append(base.path_join(f))
	if depth < 1:
		for sub: String in d.get_directories():
			_scan_assets(base.path_join(sub), depth + 1)


# --- Demo: only with --stagehand-demo=<mode> on the command line. It drives the real picks and takes one shot.
# "scrubber", "overlap" and "stamp" are the core's own; any other name is the project adapter's (run_demo).

## @handwave:action demo — --handwave-demo=<mode> [--handwave-shot=<png>]: "scrubber", "overlap", "stamp" (the shelf, a ghost and the StageCam), "polish" (previews, tags, the Size row, the flicker drawer), "delete" (a deleted prop, the card's Delete pill, the loupe's hint on a mesh), "wire" (zones with their wires, a zone's size handles, the Behavior drawer), "proposal" (an agent's proposal as ghosts, with its card), or the adapter's run_demo
func _run_demo() -> void:
	for i in 40:
		await get_tree().process_frame
	var got: Dictionary = await adapter.run_demo(self, _demo)
	if got.has("quit"):
		get_tree().quit(int(got.quit))
		return
	open = true
	set_tools(not (_demo in PLAYTEST_DEMOS), false)  # every other demo shows the workspace
	_refresh_view()
	match _demo:
		"scrubber":
			await _demo_scrubber()
		"overlap":
			await _demo_overlap()
		"stamp":
			await _demo_stamp()
		"polish":
			await _demo_polish()
		"delete":
			await _demo_delete()
		"wire":
			await _demo_wire()
		"proposal":
			await _demo_proposal()
		"playtest", "moment", "review":
			await _demo_playtest()
	for i in 12:
		await get_tree().process_frame
	if _shot != "":
		await RenderingServer.frame_post_draw
		var err := get_tree().root.get_texture().get_image().save_png(_shot)
		print("HANDWAVE_SHOT mode=%s path=%s err=%d locked=%s" % [_demo, _shot, err, locked.get("key", "")])
	get_tree().quit(0)


func _demo_scrubber() -> void:
	## Waits until the ring holds a frame where an actor just changed state in full view (a swing, a hit), freezes,
	## steps back to it, locks that actor on its outline and opens the loupe there.
	_probe_combat()
	if not recording:
		scrub.armed = true
		_probe_combat()
	for i in 1200:
		await get_tree().process_frame
		if i < 50 or scrub.count < 30 or i % 5 != 0:
			continue
		scrub.scan()
		if _demo_frame() >= 0 or i > 900:
			break
	_scrub_enter()
	var want := _demo_frame()
	var who: Node3D = null
	if want >= 0:
		who = scrub.slot_node(scrub.mark_slot[scrub.ring(want)]) as Node3D
		scrub_to(want)
	await get_tree().process_frame
	_refresh_view()
	var tries: Array = [who]
	for s in Scrub.ACTORS:
		tries.append(scrub.slot_node(s))
	for pass_no in 2:  # first an actor the HUD does not cover, then any
		for n: Variant in tries:
			if n is Node3D and (n as Node3D).is_visible_in_tree() and (pass_no == 1 or _clear_of_hud(Pick.to_screen(view, Pick.bounds(n).get_center()))) \
					and matte.is_empty() and _lock_edge(n):
				who = n
				matte_on = true
				_refresh_matte()
	matte_on = true
	_refresh_matte()
	print("HANDWAVE_DEMO scrubber frames=%d at=%d marks=%s actor=%s state=%s watched=%d matte=%s fringe=%s" % [scrub.count, scrub.at, Scrub.mark_words(scrub.mark(scrub.at)),
			adapter.actor_label(who) if who != null else "-", scrub.state(scrub.at, scrub.slot_of(who)), scrub.watched(), matte.get("hex", "-"), matte.get("fringe", "-")])
	for i in 6:
		await get_tree().process_frame


func _demo_stamp() -> void:
	## v0.3 in one picture: the two clusters, the shelf docked left, a light locked with its handles and its range
	## sphere, the heat-map, and a prop's ghost on the cursor, seen from the StageCam a little off the game's view.
	toggle_heat()
	for n: Node3D in nodes:
		if n is OmniLight3D and locked.is_empty():
			_lock_node(n)
	if pins.pins.is_empty():
		_demo_pin((locked.hit as Dictionary).pos if not locked.is_empty() else Vector3.ZERO, "too dark by the hearth", ["Light"])
	ui.drawer_open = true
	ui._open_list("add")
	_stage_enter()
	stage_fly(Vector3(0.6, 0.3, -1.0), Vector2(-30.0, 6.0), 0.35)
	var list := assets()
	if not list.is_empty():
		add_prop(list[0])
	_mouse = Vector2(get_viewport().get_visible_rect().size) * Vector2(0.56, 0.66)
	for i in 8:
		await get_tree().process_frame
	print("HANDWAVE_DEMO stamp stage=%s paused=%s ghost=%s overlap=%s shelf=%s heat=%s sphere=%s rig=%s" % [stage, get_tree().paused, not ghost.is_empty(),
			ghost.get("overlap", "-"), ui._list.visible, _heat_node != null, _sphere != null and _sphere.visible, _rig.get_parent().name if _rig != null else "-"])


func _demo_polish() -> void:
	## v0.3.1 in one picture: the shelf with rendered previews and tag pills, a light locked with its Size row, its
	## scale knob, and the light drawer's Flicker, Speed, style and Color rows.
	var mid := Vector2(get_viewport().get_visible_rect().size) * Vector2(0.52, 0.42)
	var pick: Node3D = null
	for n: Node3D in nodes:  # the light nearest the middle of the window: its handles and its scale knob are in view
		if n is OmniLight3D and (pick == null or Pick.to_screen(view, n.global_position).distance_to(mid) < Pick.to_screen(view, pick.global_position).distance_to(mid)):
			pick = n
	if pick != null:
		_lock_node(pick)
		edit({"flicker": 0.6, "flicker_hz": 9.0, "flicker_style": "lightning"})
		ui.sync_light()
	var list := assets()
	if not list.is_empty():
		tags.add(list[0], "hero_prop")
	ui._open_list("add")
	ui.release_filter()
	for i in 240:  # the previews render one at a time
		await get_tree().process_frame
		if i > 20 and ui.thumbs.pending() == 0:
			break
	print("HANDWAVE_DEMO polish shelf=%s rows=%d thumbs=%d tags=%s flicker=%s size_row=%s" % [ui._list.visible, ui._rows_box.get_child_count(),
			DirAccess.get_files_at(patch.dir.path_join("thumbs")).size() if DirAccess.dir_exists_absolute(patch.dir.path_join("thumbs")) else 0,
			",".join(tags.top(Array(list), Array(list), 4)), get_tree().get_nodes_in_group(Meter.FLICKER_GROUP).size(), ui._size_row.visible])


func _demo_delete() -> void:
	## v0.3.2 in one picture: one prop deleted (the strip's Deleted (1) chip), another locked with the red Delete pill
	## on its card, and the loupe on it, which is a mesh: the card says where to point it.
	var mid := Vector2(get_viewport().get_visible_rect().size) * Vector2(0.45, 0.55)
	var props: Array[Node3D] = []
	for n: Node3D in nodes:
		var sub := Src.subject(n, view)
		if n is MeshInstance3D and n.is_visible_in_tree() and not Matte.is_sprite(n) and not (sub in props) and Pick.bounds(sub).get_longest_axis_size() < 2.5 \
				and _clear_of_hud(Pick.to_screen(view, Pick.bounds(sub).get_center())):
			props.append(sub)
	props.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return Pick.to_screen(view, a.global_position).distance_to(mid) < Pick.to_screen(view, b.global_position).distance_to(mid))
	var gone := ""
	if props.size() > 1:
		_lock_node(props[-1])
		gone = String(locked.key)
		delete_locked()
	if not props.is_empty():
		_demo_click(Pick.bounds(props[0]).get_center())
	_mouse = Pick.to_screen(view, Pick.bounds(props[0]).get_center()) if not props.is_empty() else mid
	toggle_matte()
	for i in 8:
		await get_tree().process_frame
	print("HANDWAVE_DEMO delete deleted=%s chip=%d locked=%s delete_pill=%s matte_hint=%s help_pill=%s" % [gone, deleted_here(), locked.get("key", "-"),
			ui._card_buttons["Delete"].is_visible_in_tree(), Matte.HINT in ui._matte_text.text, ui._help_pill.is_visible_in_tree()])


func _demo_playtest() -> void:
	## HW-6 in three pictures. playtest: the compact bar F2 opens. moment: the HUD closed and Mark moment pressed, its
	## toast in the corner. review: the drawer over the compact bar, with a moment, a note, an agent's findings behind
	## QA Agent (N), and Export playtest… at its foot.
	if _demo == "moment":
		set_open(false)
		for i in 4:
			await get_tree().process_frame
		mark_moment()
	elif _demo == "review":
		mark_moment()
		for i in 4:
			await get_tree().process_frame
		var cam := view.get("cam") as Camera3D
		var ahead := cam.global_position - cam.global_basis.z * 4.0 if cam != null else Vector3.ZERO
		var here := {"key": scene.get("key", ""), "room": scene.get("room")}
		pins.add({"id": pins.next_id(), "status": "open", "source": "overlay", "note": "the stair is too dark to read", "tags": ["Light"], "time": Time.get_datetime_string_from_system(),
				"scene": here, "hit": {"class": null, "path": null, "src": null, "position": Pins.v3(ahead)}})
		for words: String in ["frame time spikes at the door", "the lamp clips into the wall"]:
			pins.add({"id": pins.next_id(), "status": "open", "source": "agent", "by": "qa-agent", "severity": "warn", "note": words, "tags": [Pins.QA_TAG],
					"time": Time.get_datetime_string_from_system(), "scene": here, "hit": {"class": null, "path": null, "src": null, "position": Pins.v3(ahead + Vector3.RIGHT)}})
		ui.drawer_open = true
		ui.toast_left = 0.0
	for i in 8:
		await get_tree().process_frame
	print("HANDWAVE_DEMO %s tools=%s open=%s pins=%d toast=%s" % [_demo, tools, open, pins.pins.size(), ui._toast_label.text if ui.toast_left > 0.0 else "-"])


func _demo_frame() -> int:
	## The newest frame, clear of the ring's ends, where an actor in full view changed its state, its texture or a
	## flash: mid-swing, or as a blow lands. -1: none yet.
	for index in range(scrub.count - 4, 4, -1):
		if scrub.mark(index) & (Scrub.MARK_STATE | Scrub.MARK_TEX | Scrub.MARK_FLASH) == 0:
			continue
		var slot := scrub.mark_slot[scrub.ring(index)]
		var rec := scrub.read(index, slot)
		if not rec.is_empty() and bool(rec.visible) and float(rec.alpha) > 0.5 and not (String(rec.state) in ["", "idle", "defeated"]) \
				and _clear_of_hud(Pick.to_screen(view, (rec.position as Vector3) + Vector3(0.0, 0.4, 0.0))):
			return index
	return -1


func _clear_of_hud(screen: Vector2) -> bool:
	## A window point the card, the bar and the strip do not cover: where a demo's subject must stand to be seen.
	var window := Vector2(get_viewport().get_visible_rect().size)
	return Rect2(60.0, 150.0, window.x - 480.0, window.y - 320.0).has_point(screen)


func _lock_edge(n: Node3D) -> bool:
	## Locks a sprite at a texel on its outline (the first place a row of rays meets it), where a fringe shows. False
	## when no ray meets it (it is hidden behind another, or drawn clear).
	var box := Pick.bounds(n)
	var cam: Camera3D = view.cam
	var right := cam.global_basis.x.normalized()
	for row: float in [0.55, 0.4, 0.7, 0.25, 0.85]:
		var mid := box.get_center() + Vector3(0.0, (row - 0.5) * box.size.y, 0.0)
		var half := maxf(box.size.x, box.size.z) * 0.6
		for step in 121:
			var screen := Pick.to_screen(view, mid + right * lerpf(-half, half, step / 120.0))
			var hits := _hits_at(screen)
			if not hits.is_empty() and hits[0].get("node") == n and (hits[0] as Dictionary).has("uv"):
				_mouse = screen
				_lock(_target(hits[0], 0, hits.size()))
				locked.screen = screen
				hover = locked
				return true
	return false


func _demo_overlap() -> void:
	## Layer V on, and the movable prop of the deepest overlap locked, so the card shows its reading.
	overlap_on = true
	_refresh_overlap()
	var pick: Node3D = null
	for f: Dictionary in faults:
		for side: String in ["a", "b"]:
			var v: Dictionary = f[side]
			if pick == null and bool(v.get("movable", false)) and v.get("node") is Node3D and f.kind == Overlap.SOLID_ON_SOLID \
					and _clear_of_hud(Pick.to_screen(view, Vector3(v.at.x, float(v.y0), v.at.y))):
				pick = v.node
	if pick != null:
		_lock_node(pick)
	print("HANDWAVE_DEMO overlap volumes=%d faults=%d locked=%s" % [volumes.size(), faults.size(), pick.name if pick != null else "-"])
	for f: Dictionary in faults.slice(0, 12):
		print("  %s  %s  <->  %s  %.3f m" % [f.kind, (f.a as Dictionary).name, (f.b as Dictionary).name, float(f.depth)])
	for i in 6:
		await get_tree().process_frame


func add_parent_room() -> Node:
	return Patch.add_parent(view).get_parent() if view.kind == "scene" and Patch.add_parent(view) != null else null


# --- F3: the frame scrubber

## @handwave:sensor replay-ring — what the ring records and when (HandwaveAdapter.probe_combat, group "handwave_watch")
func _probe_combat() -> void:
	## At each poll: is a fight on? The ring records when it is (or once F3 armed it), and its watch set is kept current.
	combat = adapter.probe_combat(view) if not view.is_empty() else {}
	var was := recording
	recording = scrub.rec and (bool(combat.get("active", false)) or scrub.armed) and not scrub.frozen
	if not recording:
		return
	var actors: Array = combat.get("actors", [])
	if actors.is_empty():
		if _dirty:  # the ring was armed by hand: its default watch set is read off the world
			_refresh_view()
		actors = _default_watch()
	scrub.watch(actors)
	if not was and bool(combat.get("active", false)):
		scrub.clear()  # a new fight: its own ring


func _default_watch() -> Array:
	## With no fight to name its actors: the sprites of the view, the nearest to the camera first, and anything in group
	## "handwave_watch".
	var out: Array = []
	var cam := view.get("cam") as Camera3D
	for n in nodes:  # untyped, and tested first: a scene change may have freed one
		if is_instance_valid(n) and n is SpriteBase3D and (n as Node3D).is_visible_in_tree():
			out.append(n)
	if cam != null:
		var eye := cam.global_position
		out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	for n: Node in get_tree().get_nodes_in_group(&"handwave_watch"):
		if Scrub.watchable(n) and not (n in out):
			out.push_front(n)
	if out.is_empty() and view.get("viewport") != null:
		out.append_array(Scrub.watch_candidates_2d(view.viewport, Scrub.ACTORS))
	return out.slice(0, Scrub.ACTORS)


## @handwave:action replay — [F3]: freeze and scrub the last 120 frames (handwave_scrubber.gd)
func toggle_scrub() -> void:
	if scrub.frozen:
		_scrub_exit()
	else:
		_scrub_enter()


func _scrub_enter() -> void:
	## Pauses the game on this frame and opens the ring. With nothing recorded yet (no fight, F3 not pressed before),
	## this frame is recorded now and recording is armed for the next freeze.
	if view.is_empty() or _dirty:
		_refresh_view()
	_stop_rumble()
	if scrub.count == 0 or not recording:
		scrub.armed = true
		_probe_combat()
		if scrub.count == 0:
			scrub.record(_game_cam(), adapter.combat_phase(view), adapter.combat_round(view), _state_of, adapter.capture_frame(view))
	open = true
	gizmo.release()
	scrub.freeze(get_tree(), adapter.capture_combat(view))
	_sync_director_hold()
	recording = false
	ui.toast("Frozen · %d frame%s · [ ] step · Space plays · , . marks · M texels · P pin · right-drag flies · F3 live" % [scrub.count, "" if scrub.count == 1 else "s"])


func _scrub_exit() -> void:
	if stage and _stage_via_scrub:  # the camera a right-drag brought goes with the freeze
		_stage_exit()
	var game := scrub.release(get_tree(), _game_cam(), view, adapter)
	if stage and not get_tree().paused:  # StageCam was on before F3, or was asked for by name: it holds the tree from here
		get_tree().paused = true
		_paused_by_handwave = true
	_sync_director_hold()
	adapter.restore_combat(view, game)
	_last_poll_ms = -POLL_MS  # look at the fight again at once: recording goes on
	ui.toast("Live")


func _scrub_key(code: Key, event: InputEventKey) -> bool:
	var by := 10 if event.shift_pressed else 1
	match code:
		KEY_BRACKETLEFT, KEY_LEFT:
			scrub_step(-by)
		KEY_BRACKETRIGHT, KEY_RIGHT:
			scrub_step(by)
		KEY_COMMA:
			scrub_mark(-1)
		KEY_PERIOD:
			scrub_mark(1)
		KEY_HOME:
			scrub_to(0)
		KEY_END:
			scrub_to(scrub.count - 1)
		KEY_SPACE:
			scrub_play()
		KEY_ESCAPE:
			if ui.close_popups():
				return true
			_scrub_exit()
		_:
			return false
	return true


func scrub_to(index: int) -> void:
	if not scrub.frozen:
		return
	scrub.playing = false
	scrub.show(index, _game_cam(), view, adapter)
	_after_scrub()


func scrub_step(by: int) -> void:
	if scrub.frozen:
		scrub.step(by, _game_cam(), view, adapter)
		_after_scrub()


func scrub_mark(way: int) -> void:
	if scrub.frozen:
		scrub_to(scrub.next_mark(scrub.at, way))


## @handwave:action replay-spike — jumps the frozen F3 scrubber directly to the previous or next hitch frame (frame_ms >= Scrub.SPIKE_MS)
func scrub_spike(way: int) -> void:
	if scrub.frozen:
		scrub_to(scrub.next_spike(scrub.at, way))


func scrub_play() -> void:
	if scrub.frozen:
		scrub.toggle_play()


func toggle_rec() -> void:
	scrub.rec = not scrub.rec
	ui.toast("Rec on: the ring records in a fight, or once F3 arms it" if scrub.rec else "Rec off: the ring keeps what it has")


func _after_scrub() -> void:
	## The frame shown changed: what the card says about the locked node is read again from the nodes as they now are.
	if not locked.is_empty() and locked.get("subject") != null and is_instance_valid(locked.subject):
		locked.box = _box_of(locked)
	hover = {}
	if matte_on:
		_refresh_matte()


func scrub_slot() -> int:
	## The watch slot of the locked (else the hovered) node, or of its sprite; -1 when it is not watched.
	var t := locked if not locked.is_empty() else hover
	if t.is_empty():
		return -1
	var slot := scrub.slot_of(t.get("node"))
	return slot if slot >= 0 else scrub.slot_of(t.get("subject"))


## @handwave:action freeze-at — Ctrl+Shift+Click
func freeze_at(screen: Vector2) -> void:
	## Ctrl+Shift+Click: freeze on this frame, lock what is under the cursor, open the loupe on it.
	if not scrub.frozen:
		_scrub_enter()
	_mouse = screen
	var hits := _hits_at(screen) if view.get("cam") != null else []
	if not hits.is_empty():
		_lock(_target(hits[0], 0, hits.size()))
		locked.screen = screen
	matte_on = true
	_refresh_matte()


# --- [M]: the matte and sort inspector

## @handwave:sensor matte — [M] (in StageCam or F3; the Matte pill at any time): the loupe's texels, fringe and draw order (handwave_matte.gd)
func toggle_matte() -> void:
	matte_on = not matte_on
	matte = {}
	if matte_on:
		_refresh_matte()
		if matte.is_empty():
			_matte_from_screen()
		var t := locked if not locked.is_empty() else hover
		if not Matte.is_sprite(matte.get("node")) and not Matte.is_sprite(t.get("node")):
			ui.toast(Matte.HINT)


func _refresh_matte() -> void:
	## The loupe's reading: the locked sprite at the texel it was locked on; else the canvas item under the cursor (a
	## HUD texture is over the world); else the hovered sprite. Nothing with a texture there: what it had stays.
	var screen := _mouse
	if not locked.is_empty():
		var hit: Dictionary = locked.hit
		screen = locked.get("screen", Pick.to_screen(view, hit.pos) if view.get("cam") != null else _mouse)
		var got := Matte.sample_3d(view, locked, _hits_at(screen)) if hit.has("uv") else {}
		if not got.is_empty():
			matte = got
			return
	var items := Matte.stack_2d(get_tree().root, screen, self)
	if not items.is_empty():
		var flat := Matte.sample_2d(items[0], screen)
		if not flat.is_empty():
			matte = flat
			return
	if locked.is_empty() and not hover.is_empty() and (hover.hit as Dictionary).has("uv"):
		var got := Matte.sample_3d(view, hover, _hits_at(_mouse))
		if not got.is_empty():
			matte = got


func _matte_from_screen() -> void:
	## No texture under the cursor (a plain Control, a mesh): the loupe reads the window's own pixels, once.
	if _matte_shot:
		return
	_matte_shot = true
	var at := _mouse
	visible = false
	await RenderingServer.frame_post_draw
	var tex := get_tree().root.get_texture()
	var frame: Image = tex.get_image() if tex != null else null
	visible = true
	_matte_shot = false
	if matte_on and matte.is_empty():
		matte = Matte.sample_screen(frame, at)


## @handwave:action pin-frame — [P]: a pin that carries the frame, the texel and the overlaps
func pin_frame() -> void:
	## [P]: a pin on the locked (else the hovered) target that carries this frame: its number and time, the actor's
	## state and record, the texel and its RGBA, the sort rank and the texture; and Layer V's overlaps when it is on.
	var t := locked if not locked.is_empty() else hover
	if t.is_empty() and not matte.is_empty() and view.get("cam") != null:  # a HUD texture: the pin sits on the floor under it
		var r := Pick.ray(view, _mouse)
		var ground := Pick.floor_hit(view, r[0], r[1])
		if not ground.is_empty():
			t = {"hit": ground, "node": null, "subject": null, "src": {}, "key": "", "reading": {}, "layer": 0, "of": 1}
	if t.is_empty():
		ui.toast("Lock or hover something to pin its frame", true)
		return
	if matte.is_empty() and (t.hit as Dictionary).has("uv"):
		matte = Matte.sample_3d(view, t, _hits_at(Pick.to_screen(view, (t.hit as Dictionary).pos)))
	var extra := {}
	var words: PackedStringArray = []
	var slot := scrub.slot_of(t.get("node"))
	if slot < 0:
		slot = scrub.slot_of(t.get("subject"))
	if scrub.count > 0:
		var index := scrub.at if scrub.frozen else scrub.count - 1
		extra.frame = _frame_block(index, slot)
		words.append("frame #%d (%+.2f s)" % [Scrub.FRAMES - scrub.count + index, scrub.offset_s(index)])
		if slot >= 0 and scrub.state(index, slot) != "":
			words.append("%s: %s" % [adapter.actor_label(t.node) if t.get("node") != null else "actor", scrub.state(index, slot)])
	var psum := scrub.perf_summary(scrub.frozen)
	if not psum.is_empty():
		extra.perf = psum
		if int(psum.get("spikes", 0)) > 0:
			words.append("peak %.1fms (%d spike%s)" % [float(psum.max_ms), int(psum.spikes), "" if int(psum.spikes) == 1 else "s"])
	if not matte.is_empty() and bool(matte.get("ok", false)):
		extra.alpha = Matte.for_pin(matte)
		words.append("texel (%d, %d) %s" % [matte.texel.x, matte.texel.y, matte.hex])
		if int(matte.fringe) > 0:
			words.append("%d fringe" % matte.fringe)
	if overlap_on and t.get("subject") != null:
		var mine := Overlap.of_node(faults, t.subject)
		if not mine.is_empty():
			extra.spatial = {"layer": ["visual"], "overlaps": Overlap.for_pin(mine)}
			words.append(Overlap.words(mine[0]).to_lower())
	var screen: Vector2 = t.get("screen", Pick.to_screen(view, (t.hit as Dictionary).pos) if view.get("cam") != null else _mouse)
	_pin_draft = {"id": pins.next_id(), "edit": false, "screen": screen, "tags": ["Bug"], "target": t, "extra": extra,
			"label": _name_of(t) if t.get("subject") != null else String(matte.get("name", "floor"))}
	ui.open_pin(_pin_draft, " · ".join(words))


func _frame_block(index: int, slot: int) -> Dictionary:
	## A pin's "frame": where in the ring, the game's phase, and the pinned actor's record with what changed near it.
	var out := {"index": Scrub.FRAMES - scrub.count + index, "of": Scrub.FRAMES, "offset_s": snappedf(scrub.offset_s(index), 0.001),
			"engine_frame": scrub.engine_frame(index), "time_scale": snappedf(scrub.time_scale(index), 0.001), "phase": scrub.phase(index),
			"round": scrub.round_no(index), "frozen": scrub.frozen, "events": []}
	var fp := scrub.perf_at(index)
	if not fp.is_empty():
		out["perf"] = fp
	for near in range(maxi(index - 10, 0), mini(index + 11, scrub.count)):
		if scrub.mark(near) != 0:
			var who := scrub.slot_node(scrub.mark_slot[scrub.ring(near)])
			(out.events as Array).append({"at": near - index, "kind": Scrub.mark_words(scrub.mark(near)), "node": adapter.actor_label(who) if who != null else ""})
	if slot < 0 or not scrub.has_actor(index, slot):
		return out
	var rec := scrub.read(index, slot)
	var node := scrub.slot_node(slot)
	var region: Variant = rec.region
	out.actor = {"name": adapter.actor_label(node) if node != null else "", "path": String(node.get_path()) if node != null and node.is_inside_tree() else "",
			"state": rec.state, "position": Pins.v3(rec.position), "scale": Pins.v3(rec.scale), "rotation": Pins.v3(rec.rotation),
			"visible": rec.visible, "modulate": "#" + (rec.modulate as Color).to_html(true), "self_modulate": "#" + (rec.self_modulate as Color).to_html(true),
			"alpha": snappedf(rec.alpha, 0.001), "z": rec.z, "render_priority": rec.priority, "frame": rec.frame, "hframes": rec.hframes, "vframes": rec.vframes,
			"region_rect": [region.position.x, region.position.y, region.size.x, region.size.y] if region is Rect2 else null,
			"flip_h": rec.flip_h, "flip_v": rec.flip_v, "texture": rec.texture, "uniforms": rec.uniforms}
	return out


# --- [O]: Layer V, and [C]

## @handwave:sensor overlap — [O]: Layer V (handwave_overlap.gd; HandwaveAdapter.gather_spatial_volumes, describe_volume)
func toggle_overlap() -> void:
	overlap_on = not overlap_on
	if overlap_on:
		_refresh_overlap()
		ui.toast("Overlap: %d overlap%s%s among %d footprints (visual boxes)" % [faults.size(), "" if faults.size() == 1 else "s",
				", %d floating or sunk" % lints.size() if not lints.is_empty() else "", volumes.size()], not faults.is_empty() or not lints.is_empty())
	else:
		volumes = []
		faults = []
		lints = []


func _refresh_overlap() -> void:
	_overlap_due_ms = Time.get_ticks_msec() + OVERLAP_MS
	draw_rev += 1
	if view.get("cam") == null:
		return
	var focus := Vector3.ZERO
	if not locked.is_empty():
		focus = (locked.hit as Dictionary).pos
	else:
		var hits := _hits_at(Vector2(get_viewport().get_visible_rect().size) * Vector2(0.5, 0.6))
		if not hits.is_empty():
			focus = hits[0].pos
	volumes = Overlap.gather(view, nodes, focus)
	faults = Overlap.find(volumes)
	lints = Overlap.lint(volumes, view)


## @handwave:action clear-overlap — [C]: Overlap.clear_move as one patch edit
func clear_overlap() -> void:
	## [C]: moves the locked prop by the least XZ push that clears what it overlaps, with 3 cm of air. It is a patch
	## edit like a nudge: Ctrl+Z puts it back.
	if not _can_edit() or _only_3d("Clear"):
		if locked.is_empty():
			ui.toast("Lock a prop first: [C] clears its overlap", true)
		return
	if not overlap_on:
		overlap_on = true
	_refresh_overlap()
	if Overlap.of_node(faults, locked.subject).is_empty():
		ui.toast("No overlap to clear on this one")
		return
	var got := Overlap.clear_move(volumes, locked.subject)
	var move: Vector2 = got.get("move", Vector2.ZERO)
	if move.length() < 0.0005:
		if float(got.get("left", 0.0)) > Overlap.DEPTH:  # every way out within reach lands deeper in a neighbour
			ui.toast("Wedged: %d cm in %s · no clear spot within %d cm" % [roundi(float(got.left) * 100.0), ", ".join((got.from as Array).slice(0, 2)),
					roundi(Overlap.REACH * 100.0)], true)
		else:
			ui.toast("No overlap to clear on this one")
		return
	edit({"pos": Pins.v3((_values(locked).pos as Vector3) + _local(Vector3(move.x, 0.0, move.y)))})
	_refresh_overlap()
	var from := ", ".join((got.from as Array).slice(0, 2))
	if float(got.left) > Overlap.DEPTH:
		ui.toast("Moved %d cm from %s · still %d cm in: no clear spot near" % [roundi(move.length() * 100.0), from, roundi(float(got.left) * 100.0)], true)
	else:
		ui.toast("Cleared: moved %d cm from %s · Ctrl+Z puts it back" % [roundi(move.length() * 100.0), from])


## @handwave:action part-neighbours — [Shift+C], the card's Part N Neighbours pill: the locked node stays, each movable neighbour it cuts into is pushed clear (Overlap.part_neighbours), all as one undo step
func part_neighbours() -> int:
	## Writes one `set` (or the add's own pos) for each neighbour moved; returns how many.
	if not _can_edit() or _only_3d("Part Neighbours"):
		if locked.is_empty():
			ui.toast("Lock a prop first: [Shift+C] parts its neighbours", true)
		return 0
	overlap_on = true
	_refresh_overlap()
	var moves := Overlap.part_neighbours(volumes, locked.subject)
	if moves.is_empty():
		ui.toast("No movable neighbour overlaps this one · [C] moves it instead")
		return 0
	_sync_patch()
	_push_undo({"kind": "patch", "scenes": patch.doc.scenes.duplicate(true)})
	var names: PackedStringArray = []
	for m: Dictionary in moves:
		var n: Node3D = m.node
		var key := String(n.get_meta(&"swap_of", Src.describe(n, view).key))
		var by := Vector3((m.move as Vector2).x, 0.0, (m.move as Vector2).y)
		if key.begins_with("add:"):  # an add keeps its own height rule (ground): only x and z change
			var add := patch.find_add(scene.key, key.trim_prefix("add:"))
			if add.get("pos") is Array:
				add.pos = [snappedf(float(add.pos[0]) + by.x, 0.001), add.pos[1], snappedf(float(add.pos[2]) + by.z, 0.001)]
		else:
			patch.set_fields(scene.key, key, {"pos": Pins.v3(n.global_position + by)})
		names.append(Overlap.short_name(String(m.name)))
	_after_edit()
	_refresh_overlap()
	ui.toast("Parted %d neighbour%s: %s · Ctrl+Z puts %s back" % [moves.size(), "" if moves.size() == 1 else "s", ", ".join(names.slice(0, 3)),
			"it" if moves.size() == 1 else "them"])
	return moves.size()


# --- [B]: the issue bundle, and --handwave-repro

## @handwave:action issue — [B], the Issue pill, a drawer row's Bug: tickets/ticket-NNN/ (full.png, crop.png, repro.json, ticket.md) + clipboard
func file_issue(pin_id := -1) -> void:
	## Bundles the pin a drawer row chose (or `pin_id`), else the locked target, else the hovered one, else the view,
	## as a ticket (handwave_ticket.gd), and copies its Markdown.
	if ui == null or pins == null or _ticket_busy:
		return
	_quiet_hitch()
	if pin_id < 0 and _pin_focus >= 0 and not pins.find(_pin_focus).is_empty():
		pin_id = _pin_focus
	if view.is_empty() or _dirty:
		_refresh_view()
	_ticket_busy = true
	var got: Dictionary = await Ticket.save_bundle(self, {"pin": pin_id})
	_ticket_busy = false
	if got.is_empty():
		ui.toast("The ticket's folder could not be made under %s" % pins.tickets_dir(), true)
		return
	if bool(got.copied):
		ui.toast("Saved ticket-%03d & copied Markdown ([B])" % int(got.n))
	else:
		ui.toast("Saved ticket-%03d ([B]) · no clipboard here: see ticket.md" % int(got.n))
	print("HANDWAVE_TICKET id=%s dir=%s key=%s full=%s crop=%s" % [got.id, got.dir, ((got.doc as Dictionary).target as Dictionary).key, got.full != "", got.crop != ""])


## @handwave:action repro — --handwave-repro=<id> (or --stagehand-repro=): a ticket's scene, camera and target lock, read back
func _run_repro() -> void:
	set_tools(true, false)  # a ticket's repro is a developer's: the workspace, for this run
	var got: Dictionary = await Repro.run(self, _repro)
	print("HANDWAVE_REPRO id=%s ok=%s key=%s locked=%s camera=%s scene_changed=%s%s" % [got.id, got.ok, got.key, got.locked, got.camera, got.scene,
			" why=%s" % got.why if String(got.why) != "" else ""])
	if _shot == "":
		return
	for i in 12:  # with --handwave-shot=<png>: one picture of the restored view, and out
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var err := get_tree().root.get_texture().get_image().save_png(_shot)
	print("HANDWAVE_SHOT mode=repro path=%s err=%d locked=%s" % [_shot, err, locked.get("key", "")])
	get_tree().quit(0 if bool(got.ok) else 1)


func _demo_click(world: Vector3) -> void:
	_mouse = Pick.to_screen(view, world)
	var hits := _hits_at(_mouse)
	if not hits.is_empty():
		_lock(_target(hits[0], 0, hits.size()))
		hover = locked


func _demo_pin(world: Vector3, note: String, tags: Array) -> void:
	_begin_pin(Pick.to_screen(view, world))
	_pin_draft.tags = tags
	commit_pin(note)


func _demo_wire() -> void:
	## v0.5 in one picture: [4] Wire with a door zone wired to a prop of the room, a prop wired to that door by its
	## id, a trigger whose target no node has (broken, red), a patrol path, the door zone locked with its size handles
	## (the pointer on one), and the Behavior drawer.
	set_mode(Mode.WIRE)
	var door := place_at(Ui.hand_merge(zone_entry("box"), {"zone_size": [2.0, 2.0, 1.5], "behaviors": {"role": "door", "id": "hearth_door", "event": "open", "target": "Table", "once": true,
			"params": {"cost": 12}}}), Vector3(-2.3, 0.0, -1.0))
	place_at(Ui.hand_merge(zone_entry("sphere"), {"radius": 1.0, "behaviors": {"role": "trigger", "event": "enter", "target": "cellar_key"}}), Vector3(-4.2, 0.9, 1.8))
	place_at(Ui.hand_merge(zone_entry("point"), {"behaviors": {"role": "patrol", "id": "guard_route"}, "waypoints": [[5.2, 0.0, 2.2], [5.3, 0.0, 3.3], [3.9, 0.0, 3.5]]}), Vector3(3.9, 0.0, 2.3))
	var index := Src.index(view, nodes)
	for key: String in index:
		if (index[key] as Node).name == &"ClippingCrate":
			patch.set_fields(scene.key, key, {"behaviors": {"role": "interact", "event": "pull", "target": "hearth_door"}})
	_after_edit()
	_refresh_view()
	var node := node_of("add:" + door)
	if node is Node3D:
		_lock_node(node)
	_regather_zones()
	for i in 4:
		await get_tree().process_frame
	if not gizmo.handles.is_empty():
		_mouse = Pick.to_screen(view, gizmo.handles[0].at)  # on the +x face's handle
	ui.toast_left = 0.0
	for i in 8:
		await get_tree().process_frame
	print("HANDWAVE_DEMO wire zones=%d locked=%s handles=%d part=%s drawer=%s target_ok=%s broken=%s" % [zones.size(), locked.get("key", "-"), gizmo.handles.size(), gizmo.part, ui._wire.visible,
			resolve_target("Table", locked.get("subject")) != null, resolve_target("cellar_key") == null])


func _demo_proposal() -> void:
	## v0.5 in one picture: an agent's proposal, read from proposals.json, drawn as ghosts (a moved barrel, a new
	## light, a new trigger zone wired to the hearth, a deleted crate), with its card.
	var index := Src.index(view, nodes)
	var barrel := ""
	var crate := ""
	for key: String in index:
		if (index[key] as Node).name == &"Barrel":
			barrel = key
		elif (index[key] as Node).name == &"Crate":
			crate = key
	var section := {"set": {barrel: {"pos": [3.4, 0.0, -1.4], "rot_deg": [0.0, 30.0, 0.0]}, crate: {"delete": true}},
			"add": [{"cat": "light", "pos": [-4.6, 2.2, -2.6], "energy": 2.4, "range": 4.5, "color": "#ff9a3c"},
					{"cat": "zone", "zone": "box", "pos": [-4.6, 0.0, -2.6], "rot_deg": [0.0, 0.0, 0.0], "zone_size": [2.0, 2.0, 2.0],
							"behaviors": {"role": "trigger", "event": "enter", "target": "Table"}}]}
	Pins.write_atomic(mirror.proposals_path(), JSON.stringify({"version": 1, "rev": mirror.prop_rev + 1, "proposals": [{"id": "p1", "by": "agent", "status": "pending",
			"note": "Light the west nook, make it a trigger for the table, move the barrel off the walk lane and drop the spare crate", "scene": scene.key, "patch": section}]}, "  ", false))
	_sync_proposals()
	mirror.write_state(_live_state(), true)
	if index.get(barrel) is Node3D:
		_mouse = Pick.to_screen(view, Pick.bounds(index[barrel]).get_center())  # on the barrel the proposal moves
	ui.toast_left = 0.0
	for i in 8:
		await get_tree().process_frame
	print("HANDWAVE_DEMO proposal id=%s items=%d ghosts=%d words=%s card=%s state_rev=%d" % [proposal.get("id", "-"), (proposal.get("items", []) as Array).size(), _prop_nodes.size(),
			proposal.get("words", "-"), ui._prop.visible, mirror.rev])

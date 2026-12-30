extends Control
## Handwave's HUD: two slim clusters (the top-left mode and sensor strip, the bottom creation and session bar),
## the right inspector card with the locked node's own verbs, the asset shelf docked left, the pins drawer, the light
## drawer, the note popover and the toast. This
## Control is also the canvas for the world-anchored line work (wire boxes, light lines, rings, pin discs, the gizmo).
## v2: the Replay strip at the bottom (the 120-frame timeline), the matte loupe in the card, Layer V's footprints.
## Everything that is not a button ignores the mouse and takes no focus, so play goes on under it.
## v0.3.2: a frame in which nothing changed lays nothing out, makes no StyleBox and draws nothing again: the looks are
## kept (_boxes), the layout and the line work each have a signature of what they depend on. The help card (F1).

const Pick := preload("res://addons/handwave_gd/handwave_pick.gd")
const Meter := preload("res://addons/handwave_gd/handwave_light.gd")
const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Gizmo := preload("res://addons/handwave_gd/handwave_gizmo.gd")
const Patch := preload("res://addons/handwave_gd/handwave_patch.gd")
const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")
const T := preload("res://addons/handwave_gd/handwave_theme.gd")
const Scrub := preload("res://addons/handwave_gd/handwave_scrubber.gd")
const Matte := preload("res://addons/handwave_gd/handwave_matte.gd")
const Overlap := preload("res://addons/handwave_gd/handwave_overlap.gd")
const Thumbs := preload("res://addons/handwave_gd/handwave_thumbs.gd")
const Tags := preload("res://addons/handwave_gd/handwave_tags.gd")
const Catalog := preload("res://addons/handwave_gd/handwave_catalog.gd")
const Zones := preload("res://addons/handwave_gd/handwave_zones.gd")
const Beacon := preload("res://addons/handwave_gd/handwave_beacon.gd")
const Bookmarks := preload("res://addons/handwave_gd/handwave_bookmarks.gd")

const PIN_R := 13.0
const CARD_W := 340.0
const BAR_H := 32.0
const ROWS := 5  # light rows shown
const TOAST := 2.0
const TOAST_GOOD := 2.2  # a resolved pin's toast
const MAX_ROWS := 200  # shelf rows built at once; a longer list asks for a filter
const TAG_PILLS := 8  # the shelf's tag filter pills
const ROW_TAGS := 2  # tags shown on a shelf row
const SIZE_MIN := 0.2  # the card's Size slider
const SIZE_MAX := 4.0
const IDLE := "Hover or click a prop, a sprite, a light, a 2D node or a widget  ·  a click locks it and shows its handles  ·  Alt+Click: pick through"
const HELP := "Live: the game keeps its keys  ·  Space: StageCam (pause and fly), where L H O M C G R U P B work  ·  Ctrl+Click: pin a note  ·  Shift: meter as a sprite  ·  F3: freeze and scrub  ·  pad: none (pointer only)"
const ISSUE_HINT := "[B] Issue: this target as a ticket (crop, frame, repro.json, Markdown)"
const ISSUE_TIP := "[B] Issue: bundle the chosen pin, the locked or hovered target, or the view as tickets/ticket-NNN (full.png, crop.png, repro.json, ticket.md) and copy its Markdown"
const CELL := 4.0  # one frame on the timeline, px
const LOUPE := 20.0  # one texel in the loupe, px
const SHELF_W := 248.0  # the docked left shelf of + Prop, + Actor and Swap
const THUMB := 48  # a shelf row's preview, px
const ALL := "All"  # the shelf's first category pill
const BUG_W := 40.0  # a drawer row's Bug pill
const ICON_W := 24.0  # a drawer row's tick, target, pencil and cross pills
const HELP_PLAYTEST := "Playtest: F4 marks this moment (no pause, no typing) · Pin object, or Ctrl+Click, pins a thing · Review pins lists and exports them · every other key and click is the game's"
const PIN_FILTERS := ["All", "Mine", "QA Agent"]  # the drawer's second line: whose pins it lists (pin_filter is the index)
const REVERT_WAIT_MS := 3000  # how long Revert Scene stays armed for its second press
const CARD_NEAR := 40.0  # px round the card where the pointer fades it
const CARD_FADE := 0.35
const HOST_MS := 1000  # the host's own HUD is looked at again this often (and when the window, the scene or F2 changes)
const FILL_EVERY := 6  # frames between fills of the card when nothing it shows was read again (a node the game moves)
const SETTLE := 3  # frames the layout runs after a change: a container sorts its children a frame late
## @handwave:ui-slot help-rows — the help card's lines: [keys, what they do], in short active sentences; a project's own key is one more row
const HELP_ROWS := [
	["F2", "Open or close Handwave. The game runs. It opens the Playtest bar; Tools opens everything below, and is remembered."],
	["F4", "Mark moment, open or closed: this frame and your place are saved at once. Rebind: the handwave_mark_moment input action."],
	["Click", "Lock a node. Hover shows it first. Alt+Click locks the node behind. Esc releases it."],
	["Space", "StageCam: pause the game and fly. Hold the right button and use W A S D Q E. Home goes back."],
	["Drag", "Drag a handle to move, turn or size the locked node. The red ring tips it up. Alt drags a copy."],
	["X", "Flip the locked node up a quarter turn. Shift+X: back. , and . turn it. V: half round."],
	["T", "Angle Snap: Off, 5, 15, 45 or 90 degrees for every turn. Off: Shift on a ring turns in 15s."],
	["G", "Drop the locked node onto the surface below it. Shift+G: onto the ground."],
	["R", "Carry the locked node: it rides the pointer. Click drops it, the wheel turns it, PgUp PgDn lift it, Esc or a right click puts it back. The card's Carry pill works in Live too."],
	["U", "Measure: click two points for the distance, the XZ span and the height, graded against the player's width or height. F4, Ctrl+Click or Pin span saves the span on a pin."],
	["+ Prop", "Pick an asset, then click the world. In Scene shows what the room has. N puts it on a wall."],
	["Del", "Delete the locked node, or one piece of a batch. Hide hides it. Revert removes its edits."],
	["Solid", "Collider on the card: whether the player walks into the prop or through it. New props start solid."],
	["Ctrl+M", "Mute the game's sound. Again gives it back."],
	["Ctrl+Z", "Undo. Ctrl+Y: redo. Hold ` to see the scene without your edits. Edits lists them."],
	["+ Light", "Click to place a light. Lock a light to set energy, range, color and flicker."],
	["Ctrl+Click", "Pin a note on a thing, for yourself or your team. Pins lists the notes. Show Done and Archive Done are for resolved pins."],
	["O", "Overlap: show props that cut into each other, float or are sunk. C moves the locked prop clear."],
	["M", "Matte: show the edge pixels of a sprite."],
	["F3", "Scrub: freeze the game and step through the last 120 frames."],
	["4 Wire", "Show trigger zones, points, paths and wires. + Zone adds one. Lock a node to set its behavior."],
	["K", "In the Behavior drawer: pick the target. Click the node it acts on. Esc cancels."],
	["L", "In the Behavior drawer of a trigger zone: put a new light under the pointer, wired to the zone. Ctrl+Z removes both."],
	["Try action", "In the Behavior drawer: run the action on a target that can take it, and read what happened. A target that cannot shows its wire instead."],
	["Proposal", "Only with an agent connected: its idea shows as gold ghosts. Accept applies it. Tweak applies it and locks it. Dismiss drops it."],
	["B", "Issue: save the target as a ticket."],
	["Todo", "Playtest checklist from a teammate or an agent (checklist.json): check off Pass / Fail (Fail pins a frame) / Skip, or toggle Pin HUD to keep a click-through corner card while F2 is closed."],
	["F6", "Optional: Ask an agent or toggle Live Track for player coordinates with F2 closed. Guide on pins, tasks and replies points the way. F2 → Stop beacon clears it."],
	["Alt+B / 1–9", "Views: save current camera angle (Alt+B) or jump StageCam to saved views 1–9. Open Views for Auto-frame, Capture All Angles (↻: edits since the last capture) and the Auto shots."],
	["F1", "Show or hide this card."]]
const HELP_PLAYTEST_KEYS := ["F2", "F4", "F6", "Ctrl+Click", "Ctrl+Z", "F3", "Todo", "F1"]  # the help card's Playtest part: the keys Compact Playtest takes; every other row is under Tools
const HELP_W := 600.0  # the help card's text, px
const HELP_NOTE := HELP_PLAYTEST + "\nTools: L H O M C G R U B and the arrows work in StageCam and in Scrub. In Peek the game keeps those keys. With a trigger zone locked in 4 Wire, L places a wired light."

var hand: Node  # the overlay
var toast_left := 0.0
var drawer_open := false
var todo_open := false
var todo_pinned := false  # Pin HUD: keeps a slim click-through corner card (agent presence, reply, proposals, todo) visible while F2 is closed
var ask_open := false
var bm_open := false
var _font: Font
var _mono: Font
var _bar: PanelContainer
var _mode_pills: Array[Button] = []
var _heat_pill: Button
var _peek_pill: Button
var _stage_pill: Button
var _light_pill: Button
var _verbs: HFlowContainer  # the locked node's verbs, on the card
var _card_buttons := {}
var _drawer_title: Label
var _list_title: Label
var _recent_box: VBoxContainer
var _recent: HBoxContainer  # the shelf's Recent strip
var _thumbs := {}  # a shelf row's preview, by actor tag or by category
var _revert_armed_ms := -1  # when Revert Scene was pressed once (-1: not armed)
var _orphan_chip: Button
var _orphan_pop: PanelContainer
var _card: PanelContainer
var _idle: Label
var _body: VBoxContainer
var _badge: Label
var _layer: Label
var _title: Label
var _chip: Label
var _prov: RichTextLabel
var _xform: RichTextLabel
var _meter_head: Label
var _meter_pill: Button  # the light meter folded to one line: Light: 0.82 GOOD ▸; a click opens the whole reading
var _meter_more: VBoxContainer  # the whole reading: shown while meter_open, or while L Light is on
var meter_open := false
var _card_scroll: ScrollContainer  # the card's body: as tall as the window lets it be, then it scrolls
var _card_col: VBoxContainer
var _meter_bar: Control
var _total: Label
var _verdict: Label
var _rows: RichTextLabel
var _sum: Label
var _hint: Label  # the card's last line: [B] Issue
var _drawer: PanelContainer
var _drawer_head: Button
var _drawer_scroll: ScrollContainer
var _drawer_rows: VBoxContainer
var _drawer_sig := ""
var _test: PanelContainer
var _test_buttons := {}
var _light: PanelContainer
var _sliders := {}
var _shadow: Button
var _custom: ColorPickerButton
var _list: PanelContainer
var _filter: LineEdit
var thumbs: Thumbs  # the prop previews: found on disk or rendered (handwave_thumbs.gd)
var show_done := false  # the drawer lists resolved pins too, and their discs show
var pin_filter := 1  # whose pins the drawer lists: 0 All, 1 Mine (the person's; where Compact Playtest starts), 2 QA Agent (Pins.is_agent). Tools starts on All (the overlay's set_tools)
var qa_shown := {}  # the ids of the agent's pins whose row was chosen: each has its disc on the world from then on (pin_marked)
var _compact: HBoxContainer  # the compact bar's four pills
var _tools_row: HFlowContainer  # the workspace's strip: it wraps to a second line on a narrow window
var _mark_pill: Button
var _pin_object_pill: Button
var _review_pill: Button
var _todo_pill_compact: Button
var _todo_pill_tools: Button
var _todo: PanelContainer
var _todo_title: Label
var _todo_count: Label
var _todo_pin_pill: Button
var _todo_scroll: ScrollContainer
var _todo_rows: VBoxContainer
var _todo_sig := ""
var _todo_peek: PanelContainer
var _todo_peek_col: VBoxContainer
var _todo_peek_sig := ""
var _ask_pill_compact: Button
var _ask_pill_tools: Button
var _prop_pill_compact: Button
var _ask: PanelContainer
var _ask_status: Label
var _track_pill: Button
var _stop_beacon: Array[Button] = []
var _ask_pin_pill: Button
var _ask_scroll: ScrollContainer
var _ask_rows: VBoxContainer
var _ask_chips: HFlowContainer
var _ask_input: LineEdit
var _ask_sig := ""
var _ask_ctx := {}
var _views_pill: Button
var _bm: PanelContainer
var _bm_title: Label
var _bm_prev: Button
var _bm_next: Button
var _bm_capture_pill: Button
var _bm_frame_pill: Button
var _bm_auto_pills := {}  # Auto strip: "enter", "hitch", "dark", "unattended" -> its toggle pill
var _bm_auto_words: Label
var _bm_name: LineEdit
var _bm_scroll: ScrollContainer
var _bm_rows: VBoxContainer
var _bm_sig := ""
var _toast_button: Button  # a toast's one action (Add note)
var _toast_run := Callable()
var _export_words: Label
var _export_pill: Button
var _filter_pills: Array[Button] = []
var _rows_scroll: ScrollContainer
var _rows_box: VBoxContainer  # the shelf's rows
var _shown: Array[Dictionary] = []  # the rows built: _list_rows() entries, each with its "icon" (TextureRect)
var _tag_bar: HFlowContainer  # the shelf's tag filter pills
var _tag_on := {}  # the tags the shelf is filtered by
var _tag_edit := ""  # the row key whose tag editor is open
var _done_pill: Button
var _clear_pill: Button
var _size_row: HBoxContainer
var _size_slider: HSlider
var _size_value: Label
var _size_held := false  # the Size slider is being dragged: it is not synced under the hand
var _tint_row: HBoxContainer
var _tint: ColorPickerButton
var _tint_hex: Label
var _color_hex: Label
var _style_pills := {}  # flicker style -> its pill
var _list_mode := "add"
var _cats: HFlowContainer  # the picker's category pills
var _list_cat := {"add": ALL, "actor": ALL, "swap": ALL}  # the category each list mode was left on
var _env: PanelContainer
var _env_sliders := {}
var _pin: PanelContainer
var _pin_head: Label
var _note: LineEdit
var _tag_pills: Array[Button] = []
var _toast: PanelContainer
var _toast_label: Label
var _mini: PanelContainer
var _mini_label: Label
var _mini_left := 0.0
var _syncing := false
var _reading := {}  # what the meter bar draws
var _scrub_pill: Button
var _matte_pill: Button
var _overlap_pill: Button
var _measure_pill: Button
var _span_pill: Button
var _over: RichTextLabel  # Layer V's lines on the card
var _meter_col: VBoxContainer  # the light meter's part of the card: it gives its room to the loupe
var _matte_col: VBoxContainer
var _loupe: Control
var _matte_text: RichTextLabel
var _strip: PanelContainer
var _strip_read: Label
var _strip_badge: Label
var _play: Button
var _rec: Button
var _spike_prev: Button
var _spike_next: Button
var _line: Control  # the timeline
var _help: PanelContainer  # the help card
var _help_scroll: ScrollContainer
var _help_col: VBoxContainer
var _fault_prev: Button  # ◀ ▶ beside O Overlap
var _fault_next: Button
var _edits_chip: Button
var _edits_pop: PanelContainer  # the Edits (N) list
var _edits_sig := ""
var _copy_pill: Button
var _wire_pill: Button  # 4 Wire, on the strip
var _zone_pop: PanelContainer  # + Zone: Box, Sphere, Point
var _wire: PanelContainer  # the Behavior drawer
var _wire_sig := ""
var _wire_rows := {}  # field key -> its control
var _wire_path: Label
var _wire_place: Button
var _wire_holders := {}  # field key -> the row that holds its control (shown for the roles the field names)
var _wire_marks := {}  # a target field's key -> [its Pick pill, its found / missing label]
var _wire_recipes: HBoxContainer  # the role recipes, for a node with no role
var _wire_light: HBoxContainer  # Place wired light, for a trigger zone
var _wire_details: VBoxContainer  # the fields under the Details toggle
var _wire_details_pill: Button
var _wire_details_open := false
var _wire_sentence: Label  # the behaviour as one line: When -> Do -> Target
var _wire_path_row: HBoxContainer
var _wire_test: Button  # Try action, Show wire or Choose replacement: by the wire's status
var _wire_change: Button  # Change target
var _wire_undo: Button  # Undo target
var _wire_links: VBoxContainer  # Fired by, Affects, Signals
var _wire_links_sig := ""
var _param_name: LineEdit
var _param_value: LineEdit
var _prop: PanelContainer  # the proposal card
var _prop_title: Label
var _prop_prev: Button
var _prop_next: Button
var _prop_variants: HFlowContainer
var _prop_angles: HFlowContainer  # Angles: [1] [2] [3]: the scene's saved views, a click away while the proposal shows
var _prop_note: Label
var _prop_words: Label
var _prop_reason: LineEdit
var _prop_buttons := {}
var _prop_sig := ""
var _prop_id := ""
var _paste_pill: Button
var _help_pill: Button
var _mute_pill: Button
var _snap_pill: Button
var _turn_row: HBoxContainer
var _deleted_chip: Button
var _boxes := {}  # StyleBoxes made once and shared: name -> StyleBox
var _look_gen := 0  # goes up when the theme changed: a look applied under an older one is applied again
var _sig_last := 0  # what the line work and the card were last drawn from (_sig)
var _force := true  # draw and fill again whatever the signature says
var _frame := 0
var _layout_last := 0  # what the panels were last laid out from (_layout_sig)
var _layout_left := SETTLE
var _host_cache: Array[Rect2] = []  # the host's own HUD, as last looked at
var _host_key: Array = []
var _host_ms := -HOST_MS
var _badge_look := -1
var _verdict_look := ""


func _init(overlay: Node) -> void:
	hand = overlay


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_font = T.font()
	_mono = T.mono()
	pin_filter = 0 if hand.tools else 1
	thumbs = Thumbs.new(hand.patch.dir)
	add_child(thumbs)
	thumbs.rendered.connect(_on_thumb)
	_build_bar()
	_build_card()
	_build_drawer()
	_build_todo()
	_build_test_bar()
	_build_strip()
	_build_pin()
	_build_help()
	_build_toast()


# --- Styles

static func box(bg: Color, border: Color, margin := 8, radius := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func panel_box(border: Color = T.BORDER) -> StyleBoxFlat:
	return box(Color(T.INK, 0.88), border)


static func verdict_color(v: String) -> Color:
	match v:
		"GOOD", "BACKLIT":
			return T.GREEN
		"WEAK":
			return T.AMBER
		"DEAD":
			return T.MAGENTA
		"SHADOWED":
			return T.RED
	return T.MUTED


static func verdict_box(v: String) -> StyleBoxFlat:
	var c := verdict_color(v)
	var bg := Color(T.SLATE, 0.8)
	match v:
		"GOOD":
			bg = Color(T.GREEN_DARK, 0.35)
		"WEAK":
			bg = Color(T.AMBER, 0.25)
		"DEAD":
			bg = T.MAGENTA_DARK
		"SHADOWED":
			bg = Color(T.RED, 0.28)
	var s := box(bg, c, 2, 8)
	s.content_margin_left = 8
	s.content_margin_right = 8
	return s


func _panel(border: Color = T.BORDER) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(&"panel", panel_box(border))
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # a click on a panel never falls through to the world
	p.focus_mode = Control.FOCUS_NONE
	add_child(p)
	return p


func _text(words: String, color: Color = T.IVORY, mono := false, px := 13) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_override(&"font", _mono if mono else _font)
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.focus_mode = Control.FOCUS_NONE
	return l


func _rich() -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.custom_minimum_size.x = CARD_W - 18
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.focus_mode = Control.FOCUS_NONE
	for slot: StringName in [&"normal_font", &"bold_font", &"mono_font"]:
		r.add_theme_font_override(slot, _mono)
	r.add_theme_font_size_override(&"normal_font_size", 11)
	r.add_theme_color_override(&"default_color", T.IVORY)
	return r


func _pill(words: String, pressed: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = words
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE  # a pill never takes the keys (a note's LineEdit keeps them)
	b.add_theme_font_override(&"font", _font)
	b.add_theme_font_size_override(&"font_size", 11)
	b.pressed.connect(pressed)
	_pill_look(b, false)
	return b


func _pill_box(kind: String) -> StyleBox:
	## A pill's StyleBox, made once and shared by every pill: "idle", "lit", "over", "amber" (the guarded pill at
	## rest), "danger" (a destructive pill at rest), "hot" (it is armed, or under the pointer), "none".
	if not _boxes.has(kind):
		var s: StyleBox = StyleBoxEmpty.new()
		match kind:
			"idle": s = box(Color(T.SLATE, 0.75), T.MUTED, 3, 8)
			"lit": s = box(T.CYAN_DARK, T.CYAN, 3, 8)
			"over": s = box(Color(T.SLATE, 0.75), T.IVORY, 3, 8)
			"amber": s = box(Color(T.SLATE, 0.75), T.AMBER, 3, 8)
			"danger": s = box(Color(T.SLATE, 0.75), T.RED, 3, 8)
			"hot": s = box(Color(T.RED, 0.55), T.RED, 3, 8)
		if s is StyleBoxFlat:
			s.content_margin_left = 6
			s.content_margin_right = 6
		_boxes[kind] = s
	return _boxes[kind]


func restyle() -> void:
	## The theme's tokens changed (another adapter): the kept looks are made again from them.
	_boxes.clear()
	_look_gen += 1
	_badge_look = -1
	_verdict_look = ""
	_force = true
	if _card_buttons.has("Delete"):
		_delete_look(_card_buttons["Delete"])


func _pill_look(b: Button, active: bool) -> void:
	## Called each frame for the pills that show a state: it writes the theme only when the state is another one.
	var want := _look_gen * 2 + int(active)
	if int(b.get_meta(&"handwave_look", -1)) == want:
		return
	b.set_meta(&"handwave_look", want)
	var idle := _pill_box("idle")
	var lit := _pill_box("lit")
	b.add_theme_stylebox_override(&"normal", lit if active else idle)
	b.add_theme_stylebox_override(&"hover", lit if active else _pill_box("over"))
	b.add_theme_stylebox_override(&"pressed", lit)
	b.add_theme_stylebox_override(&"disabled", idle)
	b.add_theme_stylebox_override(&"focus", _pill_box("none"))
	for slot: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		b.add_theme_color_override(slot, T.IVORY)
	b.add_theme_color_override(&"font_disabled_color", T.MUTED)


func _divider() -> ColorRect:
	var d := ColorRect.new()
	d.color = T.SLATE
	d.custom_minimum_size = Vector2(0, 1)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


static func _hex(c: Color) -> String:
	return c.to_html(false)


# --- Build

## @handwave:ui-slot hud_clusters — the workspace's two clusters (Tools). This one is the top-left strip (it wraps to two lines on a narrow window): Playtest, Live | Space StageCam, 1 Select | 2 Pin | F3 Scrub, the sensors Light Heat Overlap Matte Measure (their keys L H O M U shown in StageCam; Pin span while a span is kept), Pins (N), the orphan chip, Snap, Mute and ? Help. The other is the bottom bar (_build_test_bar): + Prop, + Actor, + Light, Env, B Issue and the guarded Revert Scene. A node's own verbs are on its card (_build_card).
func _build_bar() -> void:
	_bar = _panel()
	var style := panel_box()
	style.set_content_margin_all(4)
	style.content_margin_left = 6
	style.content_margin_right = 6
	_bar.add_theme_stylebox_override(&"panel", style)
	_bar.custom_minimum_size.y = BAR_H
	var both := HBoxContainer.new()
	both.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(both)
	_compact = HBoxContainer.new()  ## @handwave:ui-slot playtest-bar — what F2 opens first, Compact Playtest: Mark moment, Pin object, Review pins (N) and Tools, top-left, and nothing else of the HUD (no card, no bottom bar, no sensors; the keys and the clicks stay the game's). Tools opens the workspace's strip in its place, whose first pill, Playtest, comes back here
	_compact.add_theme_constant_override(&"separation", 4)
	_compact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	both.add_child(_compact)
	_mark_pill = _pill("Mark moment", hand.mark_moment, "F4, or the pad button bound to handwave_mark_moment, with this bar closed too: this frame and where you stand are saved at once. Nothing pauses; add a note after, or never")
	_compact.add_child(_mark_pill)
	_pin_object_pill = _pill("Pin object", hand.pin_object, "Then click a thing in the world: a note pinned on it. Ctrl+Click does the same at any time")
	_compact.add_child(_pin_object_pill)
	_review_pill = _pill("Review pins (0)", _toggle_drawer, "Your pins, the newest first: add a note, delete one, and Export playtest… packs them for the developer")
	_compact.add_child(_review_pill)
	_todo_pill_compact = _pill("Todo (0/0)", _toggle_todo, "Playtest todo checklist written for this run: mark Pass, Fail (pins a frame) or Skip, or Pin HUD to keep it on screen while playing")
	_todo_pill_compact.visible = false
	_compact.add_child(_todo_pill_compact)
	_prop_pill_compact = _pill("Proposal (0)", hand.toggle_playtest_proposal, "Preview the agent's pending proposal right inside Playtest (gold ghost + Accept / Tweak / Dismiss) without giving up game keys")
	_prop_pill_compact.visible = false
	_prop_pill_compact.add_theme_color_override(&"font_color", T.GOLD)
	_compact.add_child(_prop_pill_compact)
	_ask_pill_compact = _pill("Ask", hand.toggle_ask, "F6: talk to a listening agent from inside the game with Target/Scene context chips")
	_ask_pill_compact.visible = false
	_compact.add_child(_ask_pill_compact)
	_add_stop_beacon(_compact)
	_compact.add_child(_pill("Tools", hand.set_tools.bind(true), "The developer's workspace: lights, StageCam, gizmos, scene edits, sensors. It takes Space and the single keys. Remembered for the next run"))
	_compact.add_child(_pill("?", hand.toggle_help, "F1: the keys of Playtest and of Tools"))
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 4)
	row.add_theme_constant_override(&"v_separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	both.add_child(row)
	_tools_row = row
	row.add_child(_pill("Playtest", hand.set_tools.bind(false), "Back to the compact Playtest bar: Mark moment, Pin object, Review pins. The game gets its keys and clicks back. Remembered for the next run"))
	row.add_child(_text("|", T.MUTED))
	_peek_pill = _pill("Live", _to_peek, "Live: the game stays live and keeps its keys; hover and click inspect, and a locked node has its handles. Space pauses into StageCam, where the single keys (L H O M C G) work. F2 closes the overlay")
	row.add_child(_peek_pill)
	_stage_pill = _pill("‖ Space StageCam", hand.toggle_stage, "Director Pause: the game is held and a free camera flies (hold the right button + WASD QE, Shift fast, Home back). The single keys work here")
	row.add_child(_stage_pill)
	row.add_child(_text("|", T.MUTED))
	for m: Array in [[1, "1 Select", "A click locks a node: its card, and its handles to drag"], [2, "2 Pin", "A click on the world drops a note pin (Ctrl+Click does it in any mode)"]]:
		var pill := _pill(m[1], hand.set_mode.bind(m[0]), m[2])
		_mode_pills.append(pill)
		row.add_child(pill)
	_wire_pill = _pill("4 Wire", func() -> void: hand.set_mode(1 if hand.mode == 4 else 4),
			"Wire: show trigger volumes, points, patrol paths and behaviour; a click locks a node or a zone and opens its Behavior drawer")  ## @handwave:ui-slot wire-pill — the strip's 4 Wire pill (hidden on a screen of Controls only)
	row.add_child(_wire_pill)
	_scrub_pill = _pill("F3 Scrub", hand.toggle_scrub, "Freeze the game and scrub its last 120 frames")
	row.add_child(_scrub_pill)
	row.add_child(_text("|", T.MUTED))
	_light_pill = _pill("Light", hand.toggle_light, "Every light's bulb and floor rings (off: only the locked or hovered light shows)")
	row.add_child(_light_pill)
	_heat_pill = _pill("Heat", hand.toggle_heat, "Light on the walkable floor, as a sprite standing there")
	row.add_child(_heat_pill)
	_overlap_pill = _pill("Overlap", hand.toggle_overlap, "Overlap: props that cut into each other, a door or a walk lane, and props that float or sink (a bounds check on the visual boxes)")
	row.add_child(_overlap_pill)
	_fault_prev = _pill("◀", hand.frame_fault.bind(-1), "Look at the finding before this one")  ## @handwave:ui-slot fault-steps — ◀ ▶ beside O Overlap, shown while Layer V has findings: the StageCam goes to each overlap, then each floating or sunk prop
	row.add_child(_fault_prev)
	_fault_next = _pill("▶", hand.frame_fault.bind(1), "Look at the next finding: an overlap, a floating prop, a sunk prop")
	row.add_child(_fault_next)
	_matte_pill = _pill("Matte", hand.toggle_matte, "The 9 x 9 texels under the cursor: RGBA, fringe, cut and draw order")
	row.add_child(_matte_pill)
	_measure_pill = _pill("Measure", hand.toggle_measure, "[U] in StageCam: click two points for the distance, the XZ span and the height, graded against the player (PASS, TIGHT, BLOCKED for a gap; CLEAR, LOW for headroom). Esc clears")  ## @handwave:ui-slot measure-pill — the strip's Measure pill (3D views only): lit while the tape is on; Pin span beside it shows while a span is kept
	row.add_child(_measure_pill)
	_span_pill = _pill("Pin span", func() -> void: hand.mark_moment(), "Save this frame as a moment with the measured span on it (F4 and Ctrl+Click carry it too)")
	_span_pill.visible = false
	row.add_child(_span_pill)
	row.add_child(_text("|", T.MUTED))
	_drawer_head = _pill("Pins (0)", _toggle_drawer, "The pins drawer: every pin, the newest first")
	row.add_child(_drawer_head)
	_views_pill = _pill("Views", _toggle_bookmarks, "Camera bookmarks for this scene: Alt+B saves current angle, Alt+1–9 jumps, Capture All shoots every view HUD-less")
	row.add_child(_views_pill)
	_todo_pill_tools = _pill("Todo (0/0)", _toggle_todo, "Playtest todo checklist for this run (checklist.json): mark Pass, Fail (pins a frame) or Skip, or Pin HUD")
	_todo_pill_tools.visible = false
	row.add_child(_todo_pill_tools)
	_ask_pill_tools = _pill("F6 Ask", hand.toggle_ask, "F6: open the compact agent chat box with live presence and removable Target/Scene chips")
	_ask_pill_tools.visible = false
	row.add_child(_ask_pill_tools)
	_add_stop_beacon(row)
	_orphan_chip = _pill("[!0]", _toggle_orphans, "Patch entries whose node a builder moved")
	_orphan_chip.add_theme_color_override(&"font_color", T.AMBER)
	row.add_child(_orphan_chip)
	_deleted_chip = _pill("Deleted (0)", hand.restore_deleted, "Nodes of this scene that the patch deletes. Click: put them all back · Ctrl+Z deletes them again")  ## @handwave:ui-slot deleted-chip — the strip's Deleted (N) chip: how many nodes of this scene the patch deletes; a click restores them all
	_deleted_chip.add_theme_color_override(&"font_color", T.AMBER)
	_deleted_chip.visible = false
	row.add_child(_deleted_chip)
	_snap_pill = _pill("Snap Off", hand.cycle_snap, "[T] in StageCam: the step every turn lands on: Off, 5, 15, 45, 90 degrees (the rings, , and ., the ghost's Q E). Off: Shift on a ring turns in 15s")  ## @handwave:ui-slot snap-pill — the strip's Angle Snap pill ([T]): reads Snap Off or Snap 15° and is lit while a step is chosen; a click goes to the next of Off, 5, 15, 45, 90
	row.add_child(_snap_pill)
	_mute_pill = _pill("Mute", hand.toggle_mute, "Ctrl+M: mute the game's sound (the Master bus); again gives it back as it was")  ## @handwave:ui-slot mute-pill — the strip's Mute pill (Ctrl+M): lit and reading Muted while the overlay holds the game's Master bus muted
	row.add_child(_mute_pill)
	_help_pill = _pill("? Help", hand.toggle_help, "F1: every tool and its key")
	row.add_child(_help_pill)
	_orphan_pop = _panel(T.BLUE)
	_orphan_pop.visible = false


func _to_peek() -> void:
	if hand.stage:
		hand.toggle_stage()


func _add_stop_beacon(parent: Container) -> void:
	var b := _pill("Stop beacon", hand.stop_beacon, "Remove the walking guide. The pin or checklist item stays open.")
	b.visible = false
	_stop_beacon.append(b)
	parent.add_child(b)


func _guide_pill(ref: Dictionary) -> Button:
	return _pill("Guide", hand.guide_to.bind(ref), "World beacon: walk there with a distance and direction, even with F2 closed. F2 → Stop beacon clears it.")


func _toggle_drawer() -> void:
	drawer_open = not drawer_open


func _toggle_todo() -> void:
	todo_open = not todo_open


func _toggle_bookmarks() -> void:
	bm_open = not bm_open
	_bm_sig = ""
	hand.draw_rev += 1


func _toggle_todo_pin() -> void:
	todo_pinned = not todo_pinned
	_todo_sig = ""
	_todo_peek_sig = ""
	hand.draw_rev += 1


func todo_peek_active() -> bool:
	if not todo_pinned or hand == null:
		return false
	var has_todo: bool = hand.checklist != null and not hand.checklist.items.is_empty()
	var has_inbox: bool = hand.inbox != null and hand.inbox.has_activity()
	var has_props: bool = hand.pending_proposal_count() > 0
	return has_todo or has_inbox or has_props


## @handwave:ui-slot card — the inspector: badge, title, provenance, transform, Layer V lines, the locked node's verbs, the light meter or the loupe, the [B] hint
func _build_card() -> void:
	_card = _panel()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE  # a hover card only shows: clicks pass through it to the world. Locked, it takes them (refresh)
	_card.custom_minimum_size.x = CARD_W
	_card_scroll = ScrollContainer.new()
	_card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_card_scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_scroll.add_child(col)
	_card_col = col
	_idle = _text(IDLE + "\n" + HELP, T.MUTED, false, 12)
	_idle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_idle.custom_minimum_size.x = CARD_W - 18
	col.add_child(_idle)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override(&"separation", 5)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_body)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(head)
	_badge = _text("HOVER", T.IVORY, false, 11)
	head.add_child(_badge)
	_layer = _text("", T.IVORY, false, 11)
	_layer.add_theme_stylebox_override(&"normal", box(T.CYAN_DARK, T.CYAN, 2, 8))
	head.add_child(_layer)
	_chip = _text("", T.CYAN_DIM, false, 12)
	_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_chip)
	_title = _text("", T.IVORY, false, 15)
	_title.clip_text = true
	_title.custom_minimum_size.x = CARD_W - 18
	_body.add_child(_title)
	_body.add_child(_divider())
	_prov = _rich()
	_body.add_child(_prov)
	_body.add_child(_divider())
	_xform = _rich()
	_body.add_child(_xform)
	_over = _rich()
	_over.visible = false
	_body.add_child(_over)
	_verbs = HFlowContainer.new()
	_verbs.add_theme_constant_override(&"h_separation", 4)
	_verbs.add_theme_constant_override(&"v_separation", 4)
	_verbs.mouse_filter = Control.MOUSE_FILTER_IGNORE  # between the pills a click still falls through to the world
	_verbs.custom_minimum_size.x = CARD_W - 18
	_verbs.visible = false
	_body.add_child(_verbs)
	for b: Array in [["Swap", _open_list.bind("swap"), "Another asset in this prop's place"], ["Hide", hand.hide_locked, "Hide or show this node"],
			["Dup", hand.duplicate_locked, "Ctrl+D: a copy of this node"], ["Revert", hand.revert_locked, "Drop this node's patch entry"],
			["Delete", hand.delete_locked, "Del or Backspace: delete this node. promote takes it out of its scene · Ctrl+Z puts it back"],
			["Solid", hand.toggle_solid, "Collider: whether the player walks into this prop or through it (adds or toggles collision) · Ctrl+Z puts it back"],
			["Wire", hand.toggle_wire, "The Behavior drawer for this node: its role, id, action, target and path"],
			["G Drop", hand.snap_to_ground.bind(false), "[G] in StageCam: its foot onto the surface under it (a table, a bar), else the ground · [Shift+G]: straight to the ground"],
			["Carry", func() -> void: hand.begin_carry(), "[R] in StageCam: pick it up and carry it on the pointer, in Live too (walk with it). Click drops it, the wheel turns it, PgUp PgDn lift it, RightClick or Esc puts it back"],
			["C Clear", hand.clear_overlap, "[C] in StageCam: move this one out of what it overlaps"],
			["Part", hand.part_neighbours, "[Shift+C] in StageCam: this one stays, each movable neighbour it cuts into is pushed clear"]]:
		var pill := _pill(b[0], b[1], b[2])
		_card_buttons[b[0]] = pill
		_verbs.add_child(pill)
	_delete_look(_card_buttons["Delete"])
	_build_size_row()
	_build_turn_row()
	_build_tint_row()
	_body.add_child(_divider())
	_meter_col = VBoxContainer.new()
	_meter_col.add_theme_constant_override(&"separation", 5)
	_meter_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_meter_col)
	_matte_col = VBoxContainer.new()
	_matte_col.add_theme_constant_override(&"separation", 4)
	_matte_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_matte_col.visible = false
	_body.add_child(_matte_col)
	_loupe = Control.new()
	_loupe.custom_minimum_size = Vector2(CARD_W - 18, LOUPE * Matte.N + 2.0)
	_loupe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loupe.draw.connect(_draw_loupe)
	_matte_col.add_child(_loupe)
	_matte_text = _rich()
	_matte_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_matte_col.add_child(_matte_text)
	_meter_pill = _pill("Light ▸", func() -> void:
		meter_open = not meter_open
		_force = true, "The light meter: every light's share at this spot. L Light opens it too")  ## @handwave:ui-slot light-summary — the card's light meter folded to one line (Light: 0.82 GOOD ▸); a click, or L Light, opens the whole reading under it
	_meter_pill.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_meter_col.add_child(_meter_pill)
	_meter_more = VBoxContainer.new()
	_meter_more.add_theme_constant_override(&"separation", 5)
	_meter_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_more.visible = false
	_meter_col.add_child(_meter_more)
	_meter_head = _text("", T.CYAN_DIM, true, 11)
	_meter_head.clip_text = true
	_meter_head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_meter_head.custom_minimum_size.x = CARD_W - 18
	_meter_more.add_child(_meter_head)
	var meter := HBoxContainer.new()
	meter.add_theme_constant_override(&"separation", 8)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_more.add_child(meter)
	_meter_bar = Control.new()
	_meter_bar.custom_minimum_size = Vector2(150, 10)
	_meter_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meter_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_bar.draw.connect(_draw_meter)
	meter.add_child(_meter_bar)
	_total = _text("0.00", T.IVORY, true, 13)
	meter.add_child(_total)
	_verdict = _text("", T.IVORY, false, 11)
	meter.add_child(_verdict)
	_rows = _rich()
	_meter_more.add_child(_rows)
	_sum = _text("", T.IVORY, false, 12)
	_sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sum.custom_minimum_size.x = CARD_W - 18
	_meter_more.add_child(_sum)
	_hint = _text(ISSUE_HINT, T.MUTED, false, 10)  ## @handwave:ui-slot card-hint — the card's last line: what one key does with this target
	_hint.clip_text = true
	_hint.custom_minimum_size.x = CARD_W - 18
	_body.add_child(_hint)


## @handwave:ui-slot turn-row — the card's Turn row for a locked 3D node: Flip +90 and Flip −90 (a quarter turn about x, as X and Shift+X), Flip 180 (half a turn about y, as V) and Snap Angles (its x, y and z onto the Angle Snap step)
func _build_turn_row() -> void:
	_turn_row = HBoxContainer.new()
	_turn_row.add_theme_constant_override(&"separation", 4)
	_turn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_row.visible = false
	_body.add_child(_turn_row)
	var name_label := _text("Turn", T.MUTED, false, 12)
	name_label.custom_minimum_size.x = 30
	_turn_row.add_child(name_label)
	_turn_row.add_child(_pill("Flip +90", hand.flip_up.bind(1.0), "[X] in StageCam: stand it up, a quarter turn about x (the gizmo's red ring drags the same turn)"))
	_turn_row.add_child(_pill("Flip −90", hand.flip_up.bind(-1.0), "[Shift+X] in StageCam: a quarter turn back"))
	_turn_row.add_child(_pill("Flip 180", hand.flip_yaw, "[V] in StageCam: half a turn about y, so it faces the other way (one piece of a batch too)"))
	_turn_row.add_child(_pill("Snap Angles", hand.snap_angles, "Round its x, y and z turn to the Angle Snap step (15 degrees with Snap Off)"))


## @handwave:ui-slot scale_slider — the card's Size row for a locked 3D, 2D or UI node: [−] and [+] (one step, as - and =), a slider from 0.20x to 4.00x that writes the patch's `scale` as it moves (the shape is kept), the readout, and [1x]
func _build_size_row() -> void:
	_size_row = HBoxContainer.new()
	_size_row.add_theme_constant_override(&"separation", 4)
	_size_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_size_row.visible = false
	_body.add_child(_size_row)
	var name_label := _text("Size", T.MUTED, false, 12)
	name_label.custom_minimum_size.x = 30
	_size_row.add_child(name_label)
	_size_row.add_child(_pill("−", hand._scale_by.bind(1.0 / Gizmo.SCALE_STEP), "[-] in StageCam: a step smaller"))
	_size_slider = HSlider.new()
	_size_slider.min_value = SIZE_MIN
	_size_slider.max_value = SIZE_MAX
	_size_slider.step = 0.01
	_size_slider.custom_minimum_size = Vector2(132, 16)
	_size_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_size_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_size_slider.focus_mode = Control.FOCUS_NONE
	_size_slider.tooltip_text = "Scale: %.2fx to %.2fx, written to the patch as it moves" % [SIZE_MIN, SIZE_MAX]
	_slider_look(_size_slider)
	var first := [true]  # one undo step a drag
	_size_slider.drag_started.connect(func() -> void:
		first[0] = true
		_size_held = true)
	_size_slider.value_changed.connect(func(v: float) -> void:
		hand.scale_to(snappedf(v, 0.01), first[0] or not _size_held)
		first[0] = false)
	_size_slider.drag_ended.connect(func(_changed: bool) -> void:
		first[0] = true
		_size_held = false)
	_size_row.add_child(_size_slider)
	_size_row.add_child(_pill("+", hand._scale_by.bind(Gizmo.SCALE_STEP), "[=] in StageCam: a step larger"))
	_size_value = _text("1.00x", T.GOLD, true, 12)
	_size_value.custom_minimum_size.x = 44
	_size_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_size_row.add_child(_size_value)
	_size_row.add_child(_pill("1x", hand.reset_scale, "Back to scale 1"))


## @handwave:ui-slot tint — the card's Tint row for a locked sprite, Node2D or Control: a colour picker with alpha that writes `modulate` ("#rrggbbaa"), its hex, and Reset
func _build_tint_row() -> void:
	_tint_row = HBoxContainer.new()
	_tint_row.add_theme_constant_override(&"separation", 6)
	_tint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint_row.visible = false
	_body.add_child(_tint_row)
	var name_label := _text("Tint", T.MUTED, false, 12)
	name_label.custom_minimum_size.x = 30
	_tint_row.add_child(name_label)
	_tint = ColorPickerButton.new()
	_tint.custom_minimum_size = Vector2(44, 22)
	_tint.focus_mode = Control.FOCUS_NONE
	_tint.edit_alpha = true
	_tint.tooltip_text = "This node's modulate: pick a colour"
	var first := [true]
	_tint.pressed.connect(func() -> void: first[0] = true)
	_tint.color_changed.connect(func(c: Color) -> void:
		if not _syncing:
			hand.edit({"modulate": "#" + c.to_html(true)}, first[0])
			first[0] = false)
	_tint_row.add_child(_tint)
	_tint_hex = _text("#ffffffff", T.IVORY, true, 11)
	_tint_hex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tint_row.add_child(_tint_hex)
	_tint_row.add_child(_pill("Reset", hand.reset_tint, "The colour it was built with"))


## @handwave:ui-slot drawer — the pins drawer, bottom-left (the strip's Pins pill opens it): one row an open pin, newest first, each with its target, pencil, cross and Bug pills; its head filters and clears the resolved ones
func _build_drawer() -> void:
	_drawer = _panel()
	var style := panel_box()
	style.set_content_margin_all(4)
	_drawer.add_theme_stylebox_override(&"panel", style)
	_drawer.custom_minimum_size.x = 320
	_drawer.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2)
	_drawer.add_child(col)
	var head := HBoxContainer.new()  ## @handwave:ui-slot done_pin_filter — the drawer's head: Open (N), the Show Done (M) pill (resolved pins and their replies join the list, and their discs show again) and Archive Done (M), there while a pin is resolved (one click: they go to annotations_archive.json)
	head.add_theme_constant_override(&"separation", 4)
	col.add_child(head)
	_drawer_title = _text("Open (0)", T.MUTED, false, 11)
	_drawer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_drawer_title)
	_done_pill = _pill("Show Done (0)", _toggle_done, "List the resolved pins too, each with its reply")
	head.add_child(_done_pill)
	_clear_pill = _pill("Archive Done", hand.clear_done_pins, "Move every resolved pin out of annotations.json into annotations_archive.json")
	head.add_child(_clear_pill)
	var whose := HBoxContainer.new()  ## @handwave:ui-slot pin-source-filter — the drawer's second line: All, Mine, QA Agent (N). Mine lists the pins the person made in the game (where Compact Playtest starts), QA Agent the ones an agent added (`handwave.py add-pin`: source "agent", or the tag qa-agent); that pill is there only while an agent's pin is open. pin_filter holds the choice, pin_listed(pin) is the list's test. On the world (pin_marked) an agent's pin has a disc under All, or once its row was clicked: QA Agent lists the findings and floods nothing
	whose.add_theme_constant_override(&"separation", 4)
	col.add_child(whose)
	for i in PIN_FILTERS.size():
		var pill := _pill(PIN_FILTERS[i], func() -> void: pin_filter = i, ["Every pin, and every disc on the world", "Only the pins you made in the game",
				"The pins an agent added: a QA pass. Click one to show its disc on the world; All shows every disc"][i])
		_filter_pills.append(pill)
		whose.add_child(pill)
	_drawer_scroll = ScrollContainer.new()
	_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_drawer_scroll)
	_drawer_rows = VBoxContainer.new()
	_drawer_rows.add_theme_constant_override(&"separation", 0)
	_drawer_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_scroll.add_child(_drawer_rows)
	var foot := HBoxContainer.new()  ## @handwave:ui-slot export-playtest — the drawer's foot: what a .zip of this session would hold (N pins · M screenshots · K scene edits) and Export playtest…, one click: the .zip is written (the overlay's export_playtest) and the toast says where
	foot.add_theme_constant_override(&"separation", 4)
	col.add_child(foot)
	_export_words = _text("", T.MUTED, false, 11)
	_export_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_export_words)
	_export_pill = _pill("Export playtest…", hand.export_playtest, "Pack the pins, their screenshots and the scene edits into one .zip for the developer (on the Desktop unless the project says otherwise). The editor's Pins tab takes it: Import playtest…")
	foot.add_child(_export_pill)


## @handwave:ui-slot todo-drawer — the playtest todo drawer (checklist.json): ordered steps written by an agent for this run, each with Pass (✓), Fail + pin (✗), Skip (–) and optional Locate (⌖), plus a Pin HUD toggle to keep a click-through corner card while F2 is closed
func _build_todo() -> void:
	_todo = _panel(T.CYAN)
	var style := panel_box(T.CYAN)
	style.set_content_margin_all(6)
	_todo.add_theme_stylebox_override(&"panel", style)
	_todo.custom_minimum_size.x = 380
	_todo.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 4)
	_todo.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 6)
	col.add_child(head)
	_todo_title = _text("Playtest Todo", T.CYAN, false, 12)
	_todo_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_todo_title.clip_text = true
	_todo_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_todo_title)
	_todo_count = _text("0/0", T.MUTED, true, 11)
	head.add_child(_todo_count)
	_todo_pin_pill = _pill("Pin HUD", _toggle_todo_pin, "Keep a compact click-through checklist card visible in the corner after closing F2")
	head.add_child(_todo_pin_pill)
	head.add_child(_pill("×", func() -> void: todo_open = false, "Close Todo drawer (Esc)"))
	col.add_child(_divider())
	_todo_scroll = ScrollContainer.new()
	_todo_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_todo_scroll)
	_todo_rows = VBoxContainer.new()
	_todo_rows.add_theme_constant_override(&"separation", 3)
	_todo_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_todo_scroll.add_child(_todo_rows)

	_todo_peek = _panel(T.CYAN_DIM)  ## @handwave:ui-slot todo-peek — click-through corner card shown while F2 is closed when Pin HUD is enabled in the Todo drawer; takes no clicks and no keys
	_todo_peek.add_theme_stylebox_override(&"panel", box(Color(T.INK, 0.78), T.CYAN_DIM, 6, 6))
	_todo_peek.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_todo_peek.custom_minimum_size.x = 290
	_todo_peek.visible = false
	_todo_peek_col = VBoxContainer.new()
	_todo_peek_col.add_theme_constant_override(&"separation", 2)
	_todo_peek_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_todo_peek.add_child(_todo_peek_col)
	_build_ask()
	_build_bookmarks()


## @handwave:ui-slot ask-panel — compact agent chat card (F6 / Ask pill): live agent presence, Pin HUD toggle, recent messages with clickable Pin/Target links, removable Scene/Target/+Pin-frame context chips, and a single-line Enter-to-send prompt
func _build_ask() -> void:
	_ask = _panel(T.CYAN)
	var style := panel_box(T.CYAN)
	style.set_content_margin_all(7)
	_ask.add_theme_stylebox_override(&"panel", style)
	_ask.custom_minimum_size.x = 400
	_ask.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	_ask.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 6)
	col.add_child(head)
	_ask_status = _text("○ No agent", T.MUTED, false, 12)
	_ask_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ask_status.clip_text = true
	_ask_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_ask_status)
	_ask_pin_pill = _pill("Pin HUD", _toggle_todo_pin, "Keep a compact click-through corner card (agent status, latest reply, proposals, todo) visible while F2 is closed")
	_track_pill = _pill("Live Track", hand.toggle_tracking, "Show player coordinates and share position, facing, velocity and room in live_state.json. Updates at 1 Hz with F2 closed. This run only.")
	head.add_child(_track_pill)
	head.add_child(_ask_pin_pill)
	head.add_child(_pill("×", func() -> void: hand.close_ask(), "Close Ask (Esc)"))
	col.add_child(_divider())
	_ask_scroll = ScrollContainer.new()
	_ask_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_ask_scroll)
	_ask_rows = VBoxContainer.new()
	_ask_rows.add_theme_constant_override(&"separation", 3)
	_ask_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ask_scroll.add_child(_ask_rows)
	_ask_chips = HFlowContainer.new()
	_ask_chips.add_theme_constant_override(&"h_separation", 4)
	_ask_chips.add_theme_constant_override(&"v_separation", 3)
	col.add_child(_ask_chips)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 5)
	col.add_child(row)
	_ask_input = LineEdit.new()
	_ask_input.placeholder_text = "Ask the agent… (Enter sends, Esc closes)"
	_ask_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ask_input.add_theme_font_override(&"font", _font)
	_ask_input.add_theme_font_size_override(&"font_size", 12)
	_ask_input.text_submitted.connect(func(_t: String) -> void: _submit_ask())
	row.add_child(_ask_input)
	var send_btn := _pill("Send", _submit_ask, "Send message to requests.json (Enter)")
	_pill_look(send_btn, true)
	row.add_child(send_btn)


func open_ask(ctx: Dictionary, prefill := "") -> void:
	ask_open = true
	_ask_ctx = {
		"scene": String(ctx.get("scene", "")),
		"target": String(ctx.get("target", "")),
		"target_name": String(ctx.get("target_name", "")),
		"pos": ctx.get("pos", []),
		"camera": ctx.get("camera", {}),
		"proposal": String(ctx.get("proposal", "")),
		"use_scene": String(ctx.get("scene", "")) != "",
		"use_target": String(ctx.get("target", "")) != "",
		"pin_frame": false,
		"views": bool(ctx.get("views", false)),
	}
	_ask_sig = ""
	_rebuild_ask_chips()
	if _ask_input != null:
		if prefill != "":
			_ask_input.text = prefill
			_ask_input.caret_column = prefill.length()
		_ask_input.grab_focus.call_deferred()


## @handwave:ui-slot bookmarks-panel — saved camera views for the current scene: quick save (name + Enter), numbered jump pills (Alt+1–9), prev/next cycle, Capture All Angles (HUD-less PNGs + center light readings), pose update, and one-click Ask
func _build_bookmarks() -> void:
	_bm = _panel(T.CYAN)
	var style := panel_box(T.CYAN)
	style.set_content_margin_all(7)
	_bm.add_theme_stylebox_override(&"panel", style)
	_bm.custom_minimum_size.x = 400
	_bm.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	_bm.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 4)
	col.add_child(head)
	_bm_title = _text("Camera Views", T.CYAN, false, 12)
	_bm_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bm_title.clip_text = true
	_bm_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_bm_title)
	_bm_prev = _pill("◀", hand.step_bookmark.bind(-1), "Previous saved view in this scene")
	head.add_child(_bm_prev)
	_bm_next = _pill("▶", hand.step_bookmark.bind(1), "Next saved view in this scene")
	head.add_child(_bm_next)
	_bm_frame_pill = _pill("Auto-frame", func() -> void: hand.auto_frame_bookmarks(), "Frame starter views from the room itself: Entry, Wide, Hero Light (the locked node or the strongest light) and Darkest Spot")
	head.add_child(_bm_frame_pill)
	_bm_capture_pill = _pill("Capture All", func() -> void: hand.capture_bookmarks(), "Hide HUD, shoot clean PNGs (captures/bm-*.png) and measure center light for every view in this scene (none yet: Auto-frame first)")
	head.add_child(_bm_capture_pill)
	head.add_child(_pill("×", func() -> void: bm_open = false, "Close Views (Esc)"))
	col.add_child(_divider())
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override(&"separation", 5)
	col.add_child(add_row)
	_bm_name = LineEdit.new()
	_bm_name.placeholder_text = "View name… (Enter saves current angle)"
	_bm_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bm_name.add_theme_font_override(&"font", _font)
	_bm_name.add_theme_font_size_override(&"font_size", 12)
	_bm_name.text_submitted.connect(func(_t: String) -> void: _submit_bookmark())
	add_row.add_child(_bm_name)
	var save_btn := _pill("+ Save View", _submit_bookmark, "Save current 3D camera pose as a bookmark (Alt+B)")
	_pill_look(save_btn, true)
	add_row.add_child(save_btn)
	_bm_scroll = ScrollContainer.new()
	_bm_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_bm_scroll)
	_bm_rows = VBoxContainer.new()
	_bm_rows.add_theme_constant_override(&"separation", 4)
	_bm_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bm_scroll.add_child(_bm_rows)
	col.add_child(_divider())
	var auto_row := HBoxContainer.new()  ## @handwave:ui-slot views-auto-strip — the Views panel's Auto strip: passive shots on Arrive, Hitch and Dark (off until pressed, ring-capped captures/auto-*.png, in `handwave.py events`), and Unattended (an agent's capture runs even while the person plays; shown only while an agent is active or the setting is already on)
	auto_row.add_theme_constant_override(&"separation", 4)
	col.add_child(auto_row)
	auto_row.add_child(_text("Auto:", T.MUTED, false, 11))
	for it: Array in [["enter", "Arrive", "A quiet shot about 1 s after the first arrival in each scene"],
			["hitch", "Hitch", "A quiet shot (with draw calls and nodes added) when a frame takes longer than the hitch line, 33 ms unless set"],
			["dark", "Dark", "A quiet shot when the player stands unlit for 1.5 s (not twice in one corner)"],
			["unattended", "Unattended", "An agent's capture request runs at once even while you play (else it asks: Run now)"]]:
		var key: String = it[0]
		var pill := _pill(it[1], func() -> void: _toggle_auto(key), it[2])
		_bm_auto_pills[key] = pill
		auto_row.add_child(pill)
	_bm_auto_words = _text("", T.MUTED, false, 10)
	_bm_auto_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bm_auto_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	auto_row.add_child(_bm_auto_words)


func _toggle_auto(key: String) -> void:
	if hand.bookmarks == null:
		return
	var cfg: Dictionary = hand.bookmarks.config()
	var field := key if key == "unattended" else "on_" + key
	hand.bookmarks.set_auto({field: not bool(cfg.get(field, false))})
	_bm_sig = ""
	hand.draw_rev += 1


func _submit_bookmark() -> void:
	var label := _bm_name.text.strip_edges() if _bm_name != null else ""
	var saved: Dictionary = hand.save_bookmark(label)
	if not saved.is_empty() and _bm_name != null:
		_bm_name.text = ""
		if _bm_name.has_focus():
			_bm_name.release_focus()
		_bm_sig = ""


func close_ask() -> bool:
	var was := ask_open
	ask_open = false
	if _ask_input != null and _ask_input.has_focus():
		_ask_input.release_focus()
	return was


func _submit_ask() -> void:
	if _ask_input == null:
		return
	var text := _ask_input.text.strip_edges()
	if text == "":
		return
	var sent: Dictionary = hand.send_ask(text, _ask_ctx)
	if not sent.is_empty():
		_ask_input.text = ""
		_ask_ctx["pin_frame"] = false
		_ask_ctx["views"] = false
		_rebuild_ask_chips()
		_ask_sig = ""


func _rebuild_ask_chips() -> void:
	if _ask_chips == null:
		return
	for c: Node in _ask_chips.get_children():
		_ask_chips.remove_child(c)
		c.queue_free()
	var sc := String(_ask_ctx.get("scene", ""))
	if sc != "":
		var on := bool(_ask_ctx.get("use_scene", true))
		var b := _pill(("× Scene: " if on else "+ Scene: ") + _clip(sc, 18), func() -> void:
			_ask_ctx["use_scene"] = not bool(_ask_ctx.get("use_scene", true))
			_rebuild_ask_chips(), "Toggle attaching the current scene key")
		_pill_look(b, on)
		_ask_chips.add_child(b)
	var tgt := String(_ask_ctx.get("target", ""))
	if tgt != "":
		var on := bool(_ask_ctx.get("use_target", true))
		var lbl := String(_ask_ctx.get("target_name", ""))
		if lbl == "":
			lbl = _clip(tgt, 18)
		var b := _pill(("× Target: " if on else "+ Target: ") + _clip(lbl, 18), func() -> void:
			_ask_ctx["use_target"] = not bool(_ask_ctx.get("use_target", true))
			_rebuild_ask_chips(), "Toggle attaching the aimed/locked node key and world position")
		_pill_look(b, on)
		_ask_chips.add_child(b)
	var prop_id := String(_ask_ctx.get("proposal", ""))
	if prop_id != "":
		var b := _pill("Proposal: " + prop_id, func() -> void:
			_ask_ctx["proposal"] = ""
			_rebuild_ask_chips(), "Click to detach the linked proposal id")
		_pill_look(b, true)
		_ask_chips.add_child(b)
	var pf := bool(_ask_ctx.get("pin_frame", false))
	var pin_btn := _pill("✓ Pin frame" if pf else "+ Pin frame", func() -> void:
		_ask_ctx["pin_frame"] = not bool(_ask_ctx.get("pin_frame", false))
		_rebuild_ask_chips(), "Also capture a moment pin with a full screenshot and attach its pin id when you send")
	_pill_look(pin_btn, pf)
	_ask_chips.add_child(pin_btn)
	var views_btn := _views_chip()
	if views_btn != null:
		_ask_chips.add_child(views_btn)


func views_chip_words() -> String:
	## Ask's views chip: "+ Views (N)" (N saved in this scene), "+ Auto-frame & attach views" (none yet, in 3D), or ""
	## (no 3D camera: no chip).
	if hand.bookmarks == null or hand.view.get("cam") == null:
		return ""
	var n: int = hand.bookmarks.for_scene(hand.scene).size()
	var on := bool(_ask_ctx.get("views", false))
	if n == 0:
		return "✓ Auto-frame & attach views" if on else "+ Auto-frame & attach views"
	var stale: int = hand.stale_views().size()
	return "%s Views (%d)%s" % ["✓" if on else "+", n, " ↻" if stale > 0 else ""]


func _views_chip() -> Button:  ## @handwave:ui-slot ask-views-chip — Ask's + Views (N) chip beside + Pin frame: at Send, the scene's stale views are captured first (none saved: Auto-frame) and each view's picture and light reading go with the message
	var words := views_chip_words()
	if words == "":
		return null
	var on := bool(_ask_ctx.get("views", false))
	var b := _pill(words, func() -> void:
		_ask_ctx["views"] = not bool(_ask_ctx.get("views", false))
		_rebuild_ask_chips(), "Attach this scene's camera views: stale ones are captured (HUD-less) just before the send, with their light readings")
	_pill_look(b, on)
	return b


## @handwave:ui-slot bottom-bar — the creation and session bar: + Prop, + Actor, + Light, Env, B Issue, the guarded Revert Scene; and its light drawer, shelf and env popovers
func _build_test_bar() -> void:
	_test = _panel()
	var style := panel_box()
	style.set_content_margin_all(4)
	_test.add_theme_stylebox_override(&"panel", style)
	_test.custom_minimum_size.y = 36
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	_test.add_child(row)
	for b: Array in [["+ Prop", _open_list.bind("add"), "A prop from the asset folders: pick one, then click where it goes"],
			["+ Actor", _open_list.bind("actor"), "A figure from the adapter's actor catalog: pick one, then click where it stands"],
			["+ Light", hand.add_light, "A light on the cursor: click where it hangs (R F: its height)"],
			["+ Zone", _toggle_zone_pop, "A trigger volume or a point: pick a shape, then click where it goes"],
			["Env", _toggle_env, "Ambient and sun"],
			["B Issue", hand.file_issue, ISSUE_TIP]]:
		var pill := _pill(b[0], b[1], b[2])
		_test_buttons[b[0]] = pill
		row.add_child(pill)
	row.add_child(_text("|", T.MUTED))
	var wipe := _pill("Revert Scene", press_revert_scene, "Drop every patch entry of this scene: moved nodes go back, added ones go. It asks once more (3 s) · Ctrl+Z puts them back")
	_test_buttons["Revert Scene"] = wipe
	row.add_child(wipe)
	_edits_chip = _pill("Edits (0)", _toggle_edits, "Every patch entry of this scene: look at its node, or revert that one · hold ` to see the scene as built")  ## @handwave:ui-slot edits-list — the bar's Edits (N) chip and its popover: one row a patch entry of this scene, with ⌖ (lock its node and look at it) and × (revert that entry)
	row.add_child(_edits_chip)
	_edits_pop = _panel(T.BLUE)
	_edits_pop.visible = false
	_zone_pop = _panel(T.BLUE)  ## @handwave:ui-slot zone-shapes — the + Zone popover: Box and Sphere (an Area3D with that shape) and Point (a Marker3D)
	_zone_pop.visible = false
	var shapes := HBoxContainer.new()
	shapes.add_theme_constant_override(&"separation", 4)
	_zone_pop.add_child(shapes)
	for shape: Array in [["box", "Box", "A box trigger volume (Area3D + BoxShape3D)"], ["sphere", "Sphere", "A sphere trigger volume (Area3D + SphereShape3D)"],
			["point", "Point", "A point: a spawn, an anchor, a camera mark (Marker3D)"]]:
		shapes.add_child(_pill(shape[1], func() -> void:
			_zone_pop.visible = false
			hand.add_zone(shape[0]), shape[2]))
	_wire = _panel(T.GOLD)  ## @handwave:ui-slot behavior-drawer — the Behavior drawer over the bar, for the locked node in [4] Wire (or after the card's Wire pill): the behaviour as one sentence with the Try action, Change target and Undo target pills, what the node is wired to (Fired by, Affects, Signals), the role's pills (and the recipes while there is none), one row for each field of HandwaveAdapter.behavior_schema() that the role uses (a target has the Pick pill), the Details toggle, a zone's size, its path's pills (+ Waypoints, − Last, Clear) and the params editor (+ Param)
	_wire.visible = false
	_build_proposal()

	_light = _panel(T.BLUE)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 4)
	_light.add_child(col)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override(&"separation", 6)
	col.add_child(r1)
	_slider(r1, "Energy", "energy", 0.0, 8.0)
	_slider(r1, "Range", "range", 0.5, 16.0)
	_slider(r1, "Atten", "attenuation", 0.5, 3.0)
	_shadow = _pill("Shadow", func() -> void:
		if not _syncing:
			hand.edit({"shadow": not (hand.locked.subject as Light3D).shadow_enabled})
			sync_light())
	r1.add_child(_shadow)
	_copy_pill = _pill("Copy", hand.copy_light, "Keep this light's look: energy, range, attenuation, color, shadow and flicker")
	r1.add_child(_copy_pill)
	_paste_pill = _pill("Paste", hand.paste_light, "Put the copied look on this light (one undo step)")
	r1.add_child(_paste_pill)
	var r2 := HBoxContainer.new()  ## @handwave:ui-slot light-color — the light drawer's Color row: the theme's swatches (T.swatches), the custom picker and the colour's hex
	r2.add_theme_constant_override(&"separation", 6)
	col.add_child(r2)
	var color_label := _text("Color", T.IVORY, false, 12)
	color_label.custom_minimum_size.x = 44
	r2.add_child(color_label)
	for swatch: String in T.swatches:
		var c: Color = T.swatches[swatch]
		var chip := Button.new()
		chip.custom_minimum_size = Vector2(28, 22)
		chip.focus_mode = Control.FOCUS_NONE
		chip.tooltip_text = T.swatch_prefix + swatch
		chip.add_theme_stylebox_override(&"normal", box(c, T.MUTED, 0, 4))
		chip.add_theme_stylebox_override(&"hover", box(c, T.IVORY, 0, 4))
		chip.add_theme_stylebox_override(&"pressed", box(c, T.IVORY, 0, 4))
		chip.pressed.connect(func() -> void:
			hand.edit({"color": "#" + _hex(c)})
			sync_light())
		r2.add_child(chip)
	r2.add_child(_text("|", T.MUTED))
	_custom = ColorPickerButton.new()
	_custom.custom_minimum_size = Vector2(56, 22)
	_custom.focus_mode = Control.FOCUS_NONE
	_custom.edit_alpha = false
	_custom.tooltip_text = T.custom_color_tip
	_custom.color_changed.connect(func(c: Color) -> void:
		if not _syncing:
			_color_hex.text = "#" + _hex(c)
			hand.edit({"color": "#" + _hex(c)}, false))
	r2.add_child(_custom)
	_color_hex = _text("#ffffff", T.IVORY, true, 11)
	r2.add_child(_color_hex)
	var r3 := HBoxContainer.new()  ## @handwave:ui-slot light_flicker — the light drawer's flicker row: Flicker (0: steady, to 1), Speed (0.5 to 16 Hz) and the Candle, Torch and Lightning style pills; they write `flicker`, `flicker_hz` and `flicker_style`
	r3.add_theme_constant_override(&"separation", 6)
	col.add_child(r3)
	_slider(r3, "Flicker", "flicker", 0.0, 1.0)
	_slider(r3, "Speed Hz", "flicker_hz", 0.5, 16.0)
	for kind: Array in [["candle", "Candle", "A slow, warm breath"], ["torch", "Torch", "A quick two-octave crackle"], ["lightning", "Lightning", "Sharp random flashes and short dropouts"]]:
		var pill := _pill(kind[1], _set_flicker_style.bind(kind[0]), kind[2])
		_style_pills[kind[0]] = pill
		r3.add_child(pill)

	_list = _panel(T.BLUE)  ## @handwave:ui-slot asset_shelf — the docked left shelf of + Prop, + Actor and Swap: a filter, category chips, the Recent strip, tag pills, the Recent strip, rows with a 48 x 48 preview and their tags; its rows are _list_rows(), a row's preview is _thumb()
	_list.custom_minimum_size.x = SHELF_W
	_list.visible = false
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override(&"separation", 6)
	_list.add_child(lc)
	var head := HBoxContainer.new()
	lc.add_child(head)
	_list_title = _text("", T.CYAN_DIM, false, 12)
	_list_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_list_title)
	head.add_child(_pill("×", close_popups, "Close the shelf (Esc)"))
	_filter = LineEdit.new()
	_filter.placeholder_text = "name or #tag…"
	_filter.add_theme_font_size_override(&"font_size", 12)
	_filter.text_changed.connect(func(_t: String) -> void: _fill_list())
	_filter.text_submitted.connect(func(_t: String) -> void:
		if not _shown.is_empty():
			_pick(_shown[0].pick))
	lc.add_child(_filter)
	_cats = HFlowContainer.new()  # wraps: a long set of categories takes a second row
	_cats.add_theme_constant_override(&"h_separation", 4)
	_cats.add_theme_constant_override(&"v_separation", 4)
	lc.add_child(_cats)
	_tag_bar = HFlowContainer.new()  ## @handwave:ui-slot asset_tags — the shelf's tag filter pills (the TAG_PILLS most used tags of this shelf, the person's own first; a click toggles one) and, on each row, its first ROW_TAGS tags and the [+#] pill that opens the row's tag editor
	_tag_bar.add_theme_constant_override(&"h_separation", 3)
	_tag_bar.add_theme_constant_override(&"v_separation", 3)
	lc.add_child(_tag_bar)
	_recent_box = VBoxContainer.new()
	_recent_box.add_theme_constant_override(&"separation", 2)
	lc.add_child(_recent_box)
	_recent_box.add_child(_text("Recent", T.MUTED, false, 10))
	_recent = HBoxContainer.new()
	_recent.add_theme_constant_override(&"separation", 3)
	_recent_box.add_child(_recent)
	_rows_scroll = ScrollContainer.new()
	_rows_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _front_thumbs())
	lc.add_child(_rows_scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override(&"separation", 2)
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_scroll.add_child(_rows_box)

	_env = _panel(T.BLUE)
	_env.visible = false
	var ec := VBoxContainer.new()
	_env.add_child(ec)
	for e: Array in [["Ambient", "ambient_energy", 2.0], ["Sun", "sun_energy", 3.0]]:
		var er := HBoxContainer.new()
		ec.add_child(er)
		var name_label := _text(e[0], T.MUTED, false, 12)
		name_label.custom_minimum_size.x = 56
		er.add_child(name_label)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = e[2]
		s.step = 0.01
		s.custom_minimum_size = Vector2(150, 16)
		s.focus_mode = Control.FOCUS_NONE
		_slider_look(s)
		s.value_changed.connect(func(v: float) -> void:
			if not _syncing:
				hand.set_env(e[1], v))
		er.add_child(s)
		_env_sliders[e[1]] = s


## @handwave:ui-slot proposal-card — the card of the agent's pending proposal, by its first ghost: who proposed it (with ◀ ▶ step pills when several wait), optional variant pills (A | B | C, or [ / ] in Tools), its note, what it holds in numbers (1 move · 1 add · 1 delete), an optional dismiss reason field, and the pills Accept, Tweak and Dismiss
func _build_proposal() -> void:
	_prop = _panel(T.GOLD)
	_prop.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	_prop.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 4)
	col.add_child(head)
	_prop_title = _text("Proposal", T.GOLD, false, 12)
	_prop_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_prop_title)
	_prop_prev = _pill("◀", hand.step_proposal.bind(-1), "Previous pending proposal")
	_prop_prev.visible = false
	head.add_child(_prop_prev)
	_prop_next = _pill("▶", hand.step_proposal.bind(1), "Next pending proposal")
	_prop_next.visible = false
	head.add_child(_prop_next)
	_prop_variants = HFlowContainer.new()
	_prop_variants.add_theme_constant_override(&"h_separation", 4)
	_prop_variants.add_theme_constant_override(&"v_separation", 3)
	_prop_variants.visible = false
	col.add_child(_prop_variants)
	_prop_angles = HFlowContainer.new()  ## @handwave:ui-slot proposal-angles — the proposal card's Angles row: one pill a saved view of the scene; a click flies StageCam there, so every variant is judged from every hero angle without opening Views
	_prop_angles.add_theme_constant_override(&"h_separation", 4)
	_prop_angles.add_theme_constant_override(&"v_separation", 3)
	_prop_angles.visible = false
	col.add_child(_prop_angles)
	_prop_note = _text("", T.IVORY, false, 13)
	_prop_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prop_note.custom_minimum_size.x = 300
	col.add_child(_prop_note)
	_prop_words = _text("", T.MUTED, true, 11)
	col.add_child(_prop_words)
	_prop_reason = LineEdit.new()
	_prop_reason.placeholder_text = "Reason (optional, Enter dismisses)"
	_prop_reason.tooltip_text = "Optional feedback sent back to the agent when dismissing this proposal"
	_prop_reason.add_theme_font_override(&"font", _font)
	_prop_reason.add_theme_font_size_override(&"font_size", 11)
	_prop_reason.text_submitted.connect(func(text: String) -> void:
		_prop_reason.release_focus()
		hand.dismiss_proposal(text))
	col.add_child(_prop_reason)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	col.add_child(row)
	for b: Array in [["Accept", hand.accept_proposal.bind(false), "Apply this proposal to the live patch (one undo step) and tell the agent it was accepted"],
			["Tweak", hand.accept_proposal.bind(true), "Apply it and lock its first node, to finish the move by hand; later edits record tweaked_patch for the agent"],
			["Dismiss", func() -> void: hand.dismiss_proposal(_prop_reason.text), "Change nothing; the ghosts go and the agent reads \"dismissed\" (with your optional reason)"]]:
		var pill := _pill(b[0], b[1], b[2])
		pill.custom_minimum_size.x = 76
		_prop_buttons[b[0]] = pill
		row.add_child(pill)
	_pill_look(_prop_buttons["Accept"], true)
	_delete_look(_prop_buttons["Dismiss"])


## @handwave:action revert-scene-guard — the Revert Scene pill asks twice: the first press arms it ("Confirm Wipe?") for REVERT_WAIT_MS, a second press inside that time reverts the scene
func press_revert_scene() -> void:
	var now := Time.get_ticks_msec()
	if _revert_armed_ms >= 0 and now - _revert_armed_ms <= REVERT_WAIT_MS:
		_revert_armed_ms = -1
		hand.revert_scene()
	else:
		_revert_armed_ms = now


func revert_armed() -> bool:
	if _revert_armed_ms >= 0 and Time.get_ticks_msec() - _revert_armed_ms > REVERT_WAIT_MS:
		_revert_armed_ms = -1  # not confirmed in time: one misclick wipes nothing
	return _revert_armed_ms >= 0


func _set_flicker_style(style: String) -> void:
	## A style pill: the style, and a first amount when the light is steady, so the pill shows something at once.
	var l := hand.locked.get("subject") as Light3D if not hand.locked.is_empty() else null
	if l == null:
		return
	var fields := {"flicker_style": style}
	if float(l.get_meta(&"handwave_flicker", 0.0)) <= 0.0:
		fields["flicker"] = 0.35
	hand.edit(fields)
	sync_light()


func _slider_look(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(T.MUTED, 0.55)
	track.set_corner_radius_all(2)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = T.CYAN
	s.add_theme_stylebox_override(&"slider", track)
	s.add_theme_stylebox_override(&"grabber_area", fill)
	s.add_theme_stylebox_override(&"grabber_area_highlight", fill)


func _slider(row: HBoxContainer, words: String, field: String, lo: float, hi: float) -> void:
	var name_label := _text(words, T.MUTED, false, 12)
	row.add_child(name_label)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.custom_minimum_size = Vector2(92, 16)
	_slider_look(s)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var value := _text("0.0", T.IVORY, true, 12)
	value.custom_minimum_size.x = 34
	var first := [true]  # one undo step a drag
	s.drag_started.connect(func() -> void: first[0] = true)
	s.value_changed.connect(func(v: float) -> void:
		value.text = "%.2f" % v
		if not _syncing:
			hand.edit({field: snappedf(v, 0.01)}, first[0])
			first[0] = false)
	s.drag_ended.connect(func(_changed: bool) -> void: first[0] = true)
	row.add_child(s)
	row.add_child(value)
	_sliders[field] = s


## @handwave:ui-slot replay-strip — the transport pills, the frame's readout and the 120-frame timeline (shown while frozen)
func _build_strip() -> void:
	## The Replay strip: transport pills, the frame's readout, and the 120-frame timeline.
	_strip = _panel(T.CYAN)
	var style := panel_box(T.CYAN)
	style.set_content_margin_all(6)
	_strip.add_theme_stylebox_override(&"panel", style)
	_strip.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	_strip.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	col.add_child(row)
	row.add_child(_pill("◀ Mark", hand.scrub_mark.bind(-1), "[,] the frame before where something changed"))
	row.add_child(_pill("[ Back", hand.scrub_step.bind(-1), "[ or Left: one frame back · Shift: ten"))
	_play = _pill("Space Play", hand.scrub_play, "Space: play the ring at its recorded pace")
	_play.custom_minimum_size.x = 84
	row.add_child(_play)
	row.add_child(_pill("] Fwd", hand.scrub_step.bind(1), "] or Right: one frame on · Shift: ten"))
	row.add_child(_pill("Mark ▶", hand.scrub_mark.bind(1), "[.] the next frame where something changed"))
	_spike_prev = _pill("◀ Spike", hand.scrub_spike.bind(-1), "Jump to the previous hitch frame (>= 33 ms)")
	_spike_prev.add_theme_color_override(&"font_color", T.RED)
	_spike_prev.visible = false
	row.add_child(_spike_prev)
	_spike_next = _pill("Spike ▶", hand.scrub_spike.bind(1), "Jump to the next hitch frame (>= 33 ms)")
	_spike_next.add_theme_color_override(&"font_color", T.RED)
	_spike_next.visible = false
	row.add_child(_spike_next)
	_rec = _pill("● Rec", hand.toggle_rec, "Record the last 120 frames: on in a fight, or once F3 has armed it")
	row.add_child(_rec)
	row.add_child(_pill("[P] Pin frame", hand.pin_frame, "Pin this frame: its number, the actor's state, the texel and its RGBA go in the pin"))
	row.add_child(_pill("[B] Issue", hand.file_issue, ISSUE_TIP + " · the frame's offset goes in it"))
	row.add_child(_pill("F3 Live", hand.toggle_scrub, "F3 or Esc: back to the live frame, and the game runs on"))
	_strip_read = _text("", T.IVORY, true, 12)
	col.add_child(_strip_read)
	_strip_badge = _text("", T.AMBER, true, 12)
	_strip_badge.clip_text = true
	_strip_badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_strip_badge)
	_line = Control.new()
	_line.custom_minimum_size = Vector2(Scrub.FRAMES * CELL + 2.0, 34.0)
	_line.mouse_filter = Control.MOUSE_FILTER_STOP
	_line.focus_mode = Control.FOCUS_NONE
	_line.draw.connect(_draw_line)
	_line.gui_input.connect(_line_input)
	col.add_child(_line)


func _line_input(e: InputEvent) -> void:
	## A click or a drag on the timeline goes to that frame.
	var pressed := e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	var dragged := e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT != 0
	if not pressed and not dragged:
		return
	var scrub: Scrub = hand.scrub
	var x: float = (e as InputEventMouse).position.x
	hand.scrub_to(int(floor((x - 1.0) / CELL)) - (Scrub.FRAMES - scrub.count))
	_line.accept_event()


static func mark_color(bits: int) -> Color:
	## A timeline mark's colour, by the loudest change on that frame.
	if bits & Scrub.MARK_SPIKE != 0:
		return T.RED
	if bits & Scrub.MARK_VISIBLE != 0:
		return T.RED
	if bits & Scrub.MARK_ALPHA != 0:
		return T.MAGENTA
	if bits & Scrub.MARK_FLASH != 0:
		return T.IVORY
	if bits & Scrub.MARK_STATE != 0:
		return T.AMBER
	if bits & Scrub.MARK_TEX != 0:
		return T.CYAN
	return T.GREEN


func _draw_line() -> void:
	var scrub: Scrub = hand.scrub
	var h := _line.size.y
	var top := 12.0  # the frame number's row
	_line.draw_rect(Rect2(0, top, Scrub.FRAMES * CELL + 2.0, h - top), Color(T.SLATE, 0.6))
	var first := Scrub.FRAMES - scrub.count
	var slot: int = hand.scrub_slot()
	for index in scrub.count:
		var x := 1.0 + (first + index) * CELL
		_line.draw_rect(Rect2(x, top + 1.0, CELL - 1.0, h - top - 7.0), Color(T.MUTED, 0.28))
		var bits := scrub.mark(index)
		if bits != 0:
			_line.draw_rect(Rect2(x, top + 1.0, CELL - 1.0, h - top - 7.0), mark_color(bits))
		var fms := scrub.frame_ms(index)
		if fms >= Scrub.SPIKE_MS:
			_line.draw_rect(Rect2(x, top - 2.0, CELL - 1.0, 3.0), T.RED)
		elif fms >= Scrub.WARN_MS:
			_line.draw_rect(Rect2(x, top + 1.0, CELL - 1.0, 4.0), T.AMBER)
		if slot >= 0:  # the locked actor's own row: how solid it was drawn, red where it was hidden
			if not scrub.has_actor(index, slot):
				continue
			var rec := scrub.read(index, slot)
			_line.draw_rect(Rect2(x, h - 5.0, CELL - 1.0, 4.0), Color(T.CYAN, clampf(float(rec.alpha), 0.15, 1.0)) if rec.visible else T.RED)
	for tick in range(0, Scrub.FRAMES + 1, 30):  # a tick each half second at 60 frames a second
		_line.draw_line(Vector2(1.0 + tick * CELL, top - 2.0), Vector2(1.0 + tick * CELL, top + 1.0), T.MUTED, 1.0)
	if scrub.count == 0:
		return
	var cx := 1.0 + (first + scrub.at) * CELL
	_line.draw_rect(Rect2(cx - 1.0, top - 1.0, CELL + 1.0, h - top + 1.0), T.IVORY, false, 2.0)
	var words := "#%d" % (first + scrub.at)
	var wide := _mono.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_line.draw_string(_mono, Vector2(clampf(cx + CELL * 0.5 - wide * 0.5, 0.0, _line.size.x - wide), 9.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, T.IVORY)


func _draw_loupe() -> void:
	## The 9 x 9 texels, each on a checker, the centre one ringed, fringe texels ringed in magenta; its numbers beside it.
	var m: Dictionary = hand.matte
	var side := LOUPE * Matte.N
	_loupe.draw_rect(Rect2(0, 0, side + 2.0, side + 2.0), T.INK)
	if m.is_empty() or not bool(m.get("ok", false)):
		_loupe.draw_string(_mono, Vector2(8, 22), "no texels here", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.MUTED)
		return
	var grid: PackedColorArray = m.grid
	var mask: PackedByteArray = m.mask
	for gy in Matte.N:
		for gx in Matte.N:
			var k := gy * Matte.N + gx
			var cell := Rect2(1.0 + gx * LOUPE, 1.0 + gy * LOUPE, LOUPE, LOUPE)
			if mask[k] == Matte.OUT:
				_loupe.draw_rect(cell, Color(T.SLATE, 0.35))
				_loupe.draw_line(cell.position, cell.end, Color(T.MUTED, 0.35), 1.0)
				continue
			var c := grid[k]
			if c.a < 0.999:  # a checker shows through what is not solid
				var half := LOUPE * 0.5
				for q in 4:
					var light := (q % 2 + q / 2) % 2 == 0
					_loupe.draw_rect(Rect2(cell.position + Vector2(q % 2, q / 2) * half, Vector2(half, half)), Color(0.62, 0.62, 0.62) if light else Color(0.34, 0.34, 0.34))
			_loupe.draw_rect(cell, c)
	for gy in Matte.N:
		for gx in Matte.N:
			var k := gy * Matte.N + gx
			var cell := Rect2(1.0 + gx * LOUPE, 1.0 + gy * LOUPE, LOUPE, LOUPE)
			if mask[k] == Matte.FRINGE:
				_loupe.draw_rect(cell.grow(-1.0), T.MAGENTA, false, 2.0)
			elif mask[k] == Matte.LEAK:
				_loupe.draw_rect(cell.grow(-1.0), T.AMBER, false, 1.0)
	var mid := Rect2(1.0 + Matte.HALF * LOUPE, 1.0 + Matte.HALF * LOUPE, LOUPE, LOUPE)
	_loupe.draw_rect(mid.grow(1.0), T.INK, false, 1.0)
	_loupe.draw_rect(mid, T.IVORY, false, 2.0)
	var c: Color = m.center
	var x := side + 12.0
	var lines := [[String(m.hex), T.IVORY], ["R %3d  G %3d" % [m.rgba8[0], m.rgba8[1]], T.IVORY], ["B %3d  A %3d" % [m.rgba8[2], m.rgba8[3]], T.IVORY],
			["alpha %.3f" % c.a, T.CYAN], ["texel %d, %d" % [m.texel.x, m.texel.y], T.IVORY], ["in cell %d, %d" % [m.frame_texel.x, m.frame_texel.y], T.MUTED],
			["uv %.3f %.3f" % [m.uv.x, m.uv.y], T.MUTED], ["fringe %d" % m.fringe, T.MAGENTA if int(m.fringe) > 0 else T.MUTED],
			["leak %d  semi %d" % [m.leak, m.semi], T.AMBER if int(m.leak) > 0 else T.MUTED]]
	_loupe.draw_rect(Rect2(x, 4.0, 30.0, 16.0), Color(0.62, 0.62, 0.62))
	_loupe.draw_rect(Rect2(x, 4.0, 30.0, 16.0), c)
	_loupe.draw_rect(Rect2(x, 4.0, 30.0, 16.0), T.MUTED, false, 1.0)
	for i in lines.size():
		_loupe.draw_string(_mono, Vector2(x + (38.0 if i == 0 else 0.0), 17.0 + i * 18.0), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lines[i][1])


## @handwave:ui-slot note — the pin's note popover and its tag pills (Pins.TAGS)
func _build_pin() -> void:
	_pin = _panel(T.BLUE)
	_pin.custom_minimum_size.x = 280
	_pin.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 6)
	_pin.add_child(col)
	_pin_head = _text("", T.CYAN_DIM, false, 12)
	_pin_head.clip_text = true
	col.add_child(_pin_head)
	_note = LineEdit.new()
	_note.placeholder_text = "note…  Enter saves, Esc cancels"
	_note.add_theme_font_override(&"font", _font)
	_note.add_theme_font_size_override(&"font_size", 13)
	_note.text_submitted.connect(func(words: String) -> void:
		_note.release_focus()
		hand.commit_pin(words))
	col.add_child(_note)
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override(&"separation", 4)
	col.add_child(tags)
	for tag: String in Pins.TAGS:
		var pill := _pill(tag, func() -> void: _toggle_tag(tag))
		_tag_pills.append(pill)
		tags.add_child(pill)


func _delete_look(b: Button) -> void:
	## A destructive pill: a red edge at rest, red under the pointer.
	b.add_theme_stylebox_override(&"normal", _pill_box("danger"))
	b.add_theme_stylebox_override(&"disabled", _pill_box("danger"))
	b.add_theme_stylebox_override(&"hover", _pill_box("hot"))
	b.add_theme_stylebox_override(&"pressed", _pill_box("hot"))


## @handwave:ui-slot help — the help card (F1, the strip's and the Playtest bar's ? pill): HELP_ROWS as two columns, keys and what they do, in two parts (Playtest: HELP_PLAYTEST_KEYS; Tools: the rest), in the middle of the window; it scrolls when the window is short
func _build_help() -> void:
	_help = _panel(T.CYAN)
	_help.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override(&"separation", 6)
	_help.add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var title := _text("Handwave: the tools and their keys", T.CYAN_DIM, false, 13)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_pill("×", hand.toggle_help, "Close (F1 or Esc)"))
	outer.add_child(_divider())
	_help_scroll = ScrollContainer.new()  # as tall as the window lets it be, then it scrolls
	_help_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_help_scroll)
	_help_col = VBoxContainer.new()
	_help_col.add_theme_constant_override(&"separation", 6)
	_help_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_scroll.add_child(_help_col)
	for part: Array in [["Playtest: the bar F2 opens first", true], ["Tools: the developer's workspace", false]]:
		_help_col.add_child(_text(part[0], T.AMBER if part[1] else T.CYAN_DIM, false, 13))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override(&"h_separation", 14)
		grid.add_theme_constant_override(&"v_separation", 3)
		_help_col.add_child(grid)
		for row: Array in HELP_ROWS:
			if (String(row[0]) in HELP_PLAYTEST_KEYS) == part[1]:
				grid.add_child(_text(row[0], T.CYAN, true, 12))
				var says := _text(row[1], T.IVORY, false, 12)
				says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				says.custom_minimum_size.x = HELP_W - 110.0
				grid.add_child(says)
		_help_col.add_child(_divider())
	var note := _text(HELP_NOTE, T.MUTED, false, 11)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = HELP_W - 20.0
	_help_col.add_child(note)


## @handwave:ui-slot toast — the toast under the top bar, and the mini label by the cursor
func _build_toast() -> void:
	_toast = _panel(T.CYAN)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	var words := HBoxContainer.new()
	words.add_theme_constant_override(&"separation", 6)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_child(words)
	_toast_label = _text("", T.IVORY, false, 13)
	words.add_child(_toast_label)
	_toast_button = _pill("", func() -> void:  ## @handwave:ui-slot toast-action — a toast's one pill (toast_action): Moment saved · Add note. The toast itself takes no click and holds nothing up; the pill runs its action and the toast goes
		toast_left = 0.0
		if _toast_run.is_valid():
			_toast_run.call())
	_toast_button.visible = false
	words.add_child(_toast_button)
	_mini = _panel(T.CYAN)
	_mini.add_theme_stylebox_override(&"panel", box(T.CYAN_DARK, T.CYAN, 4, 8))
	_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini.visible = false
	_mini_label = _text("", T.IVORY, false, 11)
	_mini.add_child(_mini_label)


# --- Popups

func toast(words: String, warn := false, good := false) -> void:
	## `good`: a quiet green toast (a pin was resolved), TOAST_GOOD seconds.
	_toast_label.text = words
	_toast.add_theme_stylebox_override(&"panel", panel_box(T.AMBER if warn else (T.GREEN if good else T.CYAN)))
	_toast_label.add_theme_color_override(&"font_color", T.GREEN if good else T.IVORY)
	toast_left = TOAST_GOOD if good else TOAST
	_toast_button.visible = false
	_toast.reset_size()


func toast_action(words: String, action: String, run: Callable, seconds: float) -> void:
	## A toast with one pill to click while it shows. Left alone, it goes like any other.
	toast(words)
	_toast_button.text = action
	_toast_button.visible = true
	_toast_run = run
	toast_left = seconds
	_toast.reset_size()


func mini(words: String, at: Vector2) -> void:
	_mini_label.text = words
	_mini.reset_size()
	_mini.position = (at + Vector2(16, 12)).clamp(Vector2(12, 12), size - _mini.size - Vector2(12, 12))
	_mini_left = 0.9


func close_drawer() -> bool:
	## Esc on the pins drawer: it closes. True when it was open.
	var was := drawer_open and _drawer.visible
	drawer_open = false
	return was


func close_todo() -> bool:
	## Esc on the playtest todo drawer: it closes. True when it was open.
	var was := todo_open and _todo.visible
	todo_open = false
	return was


func close_bookmarks() -> bool:
	## Esc on the Camera Views drawer: it closes. True when it was open.
	var was := bm_open and _bm != null and _bm.visible
	bm_open = false
	if _bm_name != null and _bm_name.has_focus():
		_bm_name.release_focus()
	return was


func close_popups() -> bool:
	## Closes the help card, the shelf, the env and the orphan popovers. True when one was open.
	var was: bool = _list.visible or _env.visible or _orphan_pop.visible or hand.help_on or _edits_pop.visible or _zone_pop.visible
	release_wire_focus()
	hand.help_on = false
	_edits_pop.visible = false
	_zone_pop.visible = false
	_list.visible = false
	_env.visible = false
	_orphan_pop.visible = false
	if _prop_reason != null and _prop_reason.has_focus():
		_prop_reason.release_focus()
	if _bm_name != null and _bm_name.has_focus():
		_bm_name.release_focus()
	release_filter()
	return was


func release_wire_focus() -> void:
	## A text box of the Behavior drawer gives the keys back (what was typed in it is written first).
	var at := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if at != null and _wire.is_ancestor_of(at):
		at.release_focus()


func release_filter() -> void:
	## The shelf's filter gives the keys back (a ghost is on the cursor: Q and E are its own).
	if _filter.has_focus():
		_filter.release_focus()


func open_pin(draft: Dictionary, words: String) -> void:
	_pin_head.text = "#%d · %s" % [draft.id, draft.label]
	_note.text = words
	_pin.visible = true
	_pin.reset_size()
	_pin.position = ((draft.screen as Vector2) + Vector2(18, 14)).clamp(Vector2(12, 12), size - _pin.size - Vector2(12, 12))
	for i in _tag_pills.size():
		_pill_look(_tag_pills[i], Pins.TAGS[i] in (draft.tags as Array))
	_note.grab_focus()
	_note.caret_column = _note.text.length()


func close_pin() -> void:
	_pin.visible = false
	if _note.has_focus():
		_note.release_focus()


func _toggle_tag(tag: String) -> void:
	var tags: Array = hand._pin_draft.get("tags", [])
	if tag in tags:
		tags.erase(tag)
	else:
		tags.append(tag)
	for i in _tag_pills.size():
		_pill_look(_tag_pills[i], Pins.TAGS[i] in tags)
	_note.grab_focus()  # the pills take no focus; this is for a click that landed between them
	_note.caret_column = _note.text.length()


## @handwave:ui-slot picker — the shelf's content for + Prop, + Actor and Swap: category pills, a filter, the Recent strip, the rows (_list_rows)
func _open_list(list_mode: String) -> void:
	var same := _list.visible and _list_mode == list_mode
	close_popups()
	if same:
		return
	_list_mode = list_mode
	_list_title.text = {"add": "+ Prop", "actor": "+ Actor", "swap": "Swap"}[list_mode] + "  ·  pick, then click the world" if list_mode != "swap" else "Swap  ·  another asset in its place"
	_filter.text = ""
	_filter.placeholder_text = "actor name or #tag…" if list_mode == "actor" else "prop name or #tag…"
	_tag_on.clear()
	_tag_edit = ""
	_fill_cats()
	_fill_tags()
	_fill_list()
	_fill_recent()
	_list.visible = true
	_filter.grab_focus()


func _list_rows() -> Array[Dictionary]:
	## What the open shelf can show: {name, category, tip, pick (an asset path, or an actor's catalog entry), tag (its
	## name in the Recent strip: "prop:<path>" or "actor:<id>"), key (its name in asset_tags.json: the path, or
	## "actor:<id>")}.
	var rows: Array[Dictionary] = []
	if _list_mode == "actor":
		for entry: Dictionary in hand.actors():
			rows.append({"name": String(entry.get("label", entry.get("id", ""))), "category": String(entry.get("category", "Other")),
					"tip": String(entry.get("asset", "")), "pick": entry, "tag": "actor:" + String(entry.get("id", "")), "key": "actor:" + String(entry.get("id", ""))})
	else:
		if _list_mode == "add":  # what the room already holds comes first, under its own pill, at the room's scale
			for here: Dictionary in hand.in_scene():
				if here.has("light"):
					rows.append({"name": "Light: %s" % here.name, "category": hand.IN_SCENE, "tip": "A light like %s: %s, energy %.2f, range %.1f" % [here.name,
							here.light.color, float(here.light.energy), float(here.light.range)], "pick": {"light": here.light}, "tag": "light:" + String(here.name), "key": "light:" + String(here.name)})
				else:
					var asset := String(here.asset)
					rows.append({"name": _asset_name(asset), "category": hand.IN_SCENE, "tip": "%s · %d in this scene, at %.2fx" % [asset, int(here.count), float(here.scale)],
							"pick": asset, "tag": "prop:" + asset, "key": asset})
		for path: String in hand.assets():
			rows.append({"name": _asset_name(path), "category": hand.asset_category(path), "tip": path, "pick": path, "tag": "prop:" + path, "key": path})
	return rows


static func _asset_name(path: String) -> String:
	## A prop's name on the shelf: its file's, or a MeshLibrary item's own.
	var item := Catalog.item_name(path) if "#" in path else ""
	return item if item != "" else path.get_slice("#", 0).get_file().get_basename()


## @handwave:ui-slot shelf-thumb — a shelf row's 48 x 48 preview: an actor's first frame (its Sprite's texture and frame grid, read off one instance); a prop's picture (HandwaveThumbs: a sidecar PNG, the cache, or a render that arrives a moment later through _on_thumb); else the category's tile
func _thumb(row: Dictionary) -> Texture2D:
	if row.pick is String:
		var shot := thumbs.thumb(String(row.pick))
		if shot != null:
			return shot
	var key := String(row.tag) if row.pick is Dictionary else "cat:" + String(row.category)
	if not _thumbs.has(key):
		var tex: Texture2D = null
		if row.pick is Dictionary and not (row.pick as Dictionary).has("light"):
			var made: Node = Adapter.active().instantiate_actor(row.pick)
			if made == null:
				made = Adapter.default_instantiate_actor(row.pick)
			if made != null:
				tex = first_frame(made)
				made.free()
		_thumbs[key] = tex if tex != null else category_icon(String(row.category))
	return _thumbs[key]


func _on_thumb(asset: String, tex: Texture2D) -> void:
	## A prop's preview was rendered: its row and its Recent chip show it at once.
	for row: Dictionary in _shown:
		if row.pick is String and String(row.pick) == asset and is_instance_valid(row.get("icon")):
			(row.icon as TextureRect).texture = tex
			(row.icon as TextureRect).texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if _list.visible and ("prop:" + asset) in hand.recent:
		_fill_recent()


static func first_frame(n: Node) -> Texture2D:
	## The first frame of the first sprite at or under a node, as an AtlasTexture; null when it has none.
	var tex: Texture2D = null
	var grid := Vector2i.ONE
	var region := Rect2()
	if n is Sprite3D or n is Sprite2D:
		tex = n.get("texture")
		grid = Vector2i(maxi(int(n.get("hframes")), 1), maxi(int(n.get("vframes")), 1))
		if bool(n.get("region_enabled")):
			region = n.get("region_rect")
	elif n is AnimatedSprite3D or n is AnimatedSprite2D:
		var frames := n.get("sprite_frames") as SpriteFrames
		if frames != null and frames.has_animation(n.get("animation")) and frames.get_frame_count(n.get("animation")) > 0:
			tex = frames.get_frame_texture(n.get("animation"), 0)
	if tex != null:
		if not region.has_area():
			region = Rect2(Vector2.ZERO, tex.get_size())
		var cut := AtlasTexture.new()
		cut.atlas = tex
		cut.region = Rect2(region.position, region.size / Vector2(grid))
		return cut
	for c: Node in n.get_children():
		var got := first_frame(c)
		if got != null:
			return got
	return null


static func category_icon(cat: String) -> Texture2D:
	## A category's tile: a small crate in a colour of its own (the category's name picks the hue).
	var img := Image.create(THUMB, THUMB, false, Image.FORMAT_RGBA8)
	var tint := Color.from_hsv(float(cat.hash() % 360) / 360.0, 0.45, 0.85)
	img.fill(Color(T.SLATE, 0.9))
	img.fill_rect(Rect2i(10, 19, 28, 20), tint.darkened(0.3))
	img.fill_rect(Rect2i(10, 11, 28, 8), tint)
	img.fill_rect(Rect2i(10, 19, 28, 1), tint.lightened(0.45))
	img.fill_rect(Rect2i(23, 19, 2, 20), tint.darkened(0.5))
	return ImageTexture.create_from_image(img)


func _fill_cats() -> void:
	## The category pills of the open list: All, then this mode's categories by name. The one it was left on is lit.
	var names := {}
	for row: Dictionary in _list_rows():
		names[row.category] = true
	var sorted := names.keys()
	sorted.sort()
	if hand.IN_SCENE in sorted:  # right after All
		sorted.erase(hand.IN_SCENE)
		sorted.push_front(hand.IN_SCENE)
	if not names.has(_list_cat[_list_mode]):
		_list_cat[_list_mode] = ALL
	for c: Node in _cats.get_children():
		_cats.remove_child(c)
		c.queue_free()
	for cat: String in [ALL] + sorted:
		var pill := _pill(cat, _set_cat.bind(cat))
		_pill_look(pill, cat == _list_cat[_list_mode])
		_cats.add_child(pill)


func _set_cat(cat: String) -> void:
	_list_cat[_list_mode] = cat
	for c: Node in _cats.get_children():
		_pill_look(c as Button, (c as Button).text == cat)
	_fill_list()
	_filter.grab_focus()


func _row_tags(row: Dictionary) -> PackedStringArray:
	return hand.tags.of(String(row.key), String(row.tip))


func _fill_tags() -> void:
	## The tag filter pills of the open shelf.
	for c: Node in _tag_bar.get_children():
		_tag_bar.remove_child(c)
		c.queue_free()
	var rows := _list_rows()
	for tag: String in hand.tags.top(rows.map(func(r: Dictionary) -> String: return String(r.key)), rows.map(func(r: Dictionary) -> String: return String(r.tip)), TAG_PILLS):
		var pill := _tag_pill("#" + tag, _toggle_tag_filter.bind(tag), "Only the assets tagged %s" % tag)
		_pill_look(pill, _tag_on.has(tag))
		_tag_bar.add_child(pill)
	_tag_bar.visible = _tag_bar.get_child_count() > 0


func _tag_pill(words: String, pressed: Callable, tip: String) -> Button:
	var pill := _pill(words, pressed, tip)
	pill.add_theme_font_size_override(&"font_size", 10)
	return pill


func _toggle_tag_filter(tag: String) -> void:
	if _tag_on.has(tag):
		_tag_on.erase(tag)
	else:
		_tag_on[tag] = true
	_fill_tags()
	_fill_list()


func _fill_list() -> void:
	## The shelf's rows: those of the lit category that the filter's words and the lit tag pills all find.
	for c: Node in _rows_box.get_children():
		_rows_box.remove_child(c)
		c.queue_free()
	_shown.clear()
	var cat: String = _list_cat[_list_mode]
	var more := 0
	for row: Dictionary in _list_rows():
		var tags := _row_tags(row)
		if cat == ALL and row.category == hand.IN_SCENE:
			continue  # All is the project's list; what the room holds is under its own pill
		if (cat == ALL or cat == row.category) and Tags.matches(String(row.name), tags, _filter.text) and _tag_on.keys().all(func(t: String) -> bool: return t in tags):
			if _shown.size() < MAX_ROWS:
				_add_row(row, tags)
			else:
				more += 1
	if more > 0:
		_rows_box.add_child(_text("… %d more: type to narrow" % more, T.MUTED, false, 11))
	_front_thumbs.call_deferred()


func _front_thumbs() -> void:
	## The rows in view get their previews first: the ones the scroll shows now, top to bottom.
	if not is_instance_valid(_rows_scroll) or _shown.is_empty():
		return
	var top := float(_rows_scroll.scroll_vertical)
	var foot := top + maxf(_rows_scroll.size.y, float(THUMB + 8) * 6.0)
	var first: PackedStringArray = []
	for row: Dictionary in _shown:
		var icon: Variant = row.get("icon")
		if row.pick is String and is_instance_valid(icon):
			var y := float(((icon as Control).get_parent().get_parent() as Control).position.y)
			if y + THUMB >= top and y <= foot:
				first.append(String(row.pick))
	thumbs.front(first)


func _add_row(row: Dictionary, tags: PackedStringArray) -> void:
	var b := Button.new()  ## @handwave:ui-slot shelf-row — one asset of the shelf: its preview, its name, its first ROW_TAGS tags (a click on one of the person's own removes it, on any other filters by it) and [+#]; a click on the row picks the asset
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = String(row.tip)
	b.custom_minimum_size = Vector2(0, THUMB + 6)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override(&"hover", box(Color(T.SLATE, 0.75), T.MUTED, 0, 4))
	b.add_theme_stylebox_override(&"pressed", box(T.CYAN_DARK, T.CYAN, 0, 4))
	b.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	b.pressed.connect(_pick.bind(row.pick))
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	line.add_theme_constant_override(&"separation", 6)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(line)
	var icon := TextureRect.new()
	icon.texture = _thumb(row)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(THUMB, THUMB)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if icon.texture is AtlasTexture else CanvasItem.TEXTURE_FILTER_LINEAR  # a sprite's first frame, sharp
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(icon)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(col)
	var name_label := _text(String(row.name), T.IVORY, false, 12)
	name_label.clip_text = true
	col.add_child(name_label)
	var key := String(row.key)
	if _tag_edit == key:
		var entry := LineEdit.new()
		entry.placeholder_text = "tag…  Enter adds"
		entry.add_theme_font_size_override(&"font_size", 11)
		entry.text_submitted.connect(func(words: String) -> void:
			_tag_edit = ""
			if hand.tags.add(key, words):
				toast("Tagged %s #%s" % [row.name, Tags.clean(words)])
			_fill_tags()
			_fill_list())
		entry.focus_exited.connect(func() -> void:
			if _tag_edit == key:
				_tag_edit = ""
				_fill_list.call_deferred())
		col.add_child(entry)
		entry.grab_focus.call_deferred()
	else:
		var chips := HBoxContainer.new()
		chips.add_theme_constant_override(&"separation", 3)
		chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(chips)
		for tag: String in Array(tags).slice(0, ROW_TAGS):
			var mine: bool = hand.tags.is_custom(key, tag)
			var chip := _tag_pill("#" + tag, _remove_tag.bind(key, tag) if mine else _toggle_tag_filter.bind(tag), "Your tag: click to remove it" if mine else "Filter by %s" % tag)
			if mine:
				chip.add_theme_color_override(&"font_color", T.GOLD)
			chips.add_child(chip)
		chips.add_child(_tag_pill("+#", _edit_tags.bind(key), "Add a tag of your own to this asset (kept in asset_tags.json)"))
	_rows_box.add_child(b)
	var shown := row.duplicate()
	shown["icon"] = icon
	_shown.append(shown)


func _remove_tag(key: String, tag: String) -> void:
	hand.tags.remove(key, tag)
	_fill_tags()
	_fill_list()


func _edit_tags(key: String) -> void:
	## [+#] on a row: its tags give way to a box for a new one.
	_tag_edit = key
	_fill_list()


func _toggle_done() -> void:
	show_done = not show_done


func pin_listed(pin: Dictionary) -> bool:
	## The pin is in the drawer's list and has a disc: it is open (or Show Done is lit), and the filter takes it.
	return (show_done or not Pins.is_done(pin)) and (pin_filter == 0 or Pins.is_agent(pin) == (pin_filter == 2))


static func severity_color(pin: Dictionary) -> Color:
	## An agent's pin by how bad it says it is: info is cyan, warn amber, blocker red.
	return [T.CYAN, T.AMBER, T.RED][Pins.SEVERITIES.find(Pins.severity(pin))]


func pin_marked(pin: Dictionary) -> bool:
	## The pin has a disc on the world: a person's pin while the drawer would list it; an agent's under All, or once
	## its row was chosen (qa_shown).
	if not (show_done or not Pins.is_done(pin)):
		return false
	return pin_filter == 0 or qa_shown.has(int(pin.get("id", -1))) if Pins.is_agent(pin) else pin_filter != 2


func row_names() -> Array:
	## The names of the rows the shelf shows now, in order.
	return _shown.map(func(r: Dictionary) -> String: return String(r.name))


func row_icon(i: int) -> Texture2D:
	return (_shown[i].icon as TextureRect).texture if i >= 0 and i < _shown.size() else null


func _fill_recent() -> void:
	## The Recent strip: the last picks of this shelf (HandwaveOverlay.recent), each a small preview to click.
	for c: Node in _recent.get_children():
		_recent.remove_child(c)
		c.queue_free()
	var rows := _list_rows()
	for tag: String in hand.recent:
		for row: Dictionary in rows:
			if row.tag != tag:
				continue
			var b := Button.new()
			b.icon = _thumb(row)
			b.expand_icon = true
			b.custom_minimum_size = Vector2(36, 36)
			b.focus_mode = Control.FOCUS_NONE
			b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			b.tooltip_text = String(row.name)
			b.add_theme_stylebox_override(&"normal", box(Color(T.SLATE, 0.75), T.MUTED, 1, 4))
			b.add_theme_stylebox_override(&"hover", box(Color(T.SLATE, 0.75), T.IVORY, 1, 4))
			b.add_theme_stylebox_override(&"pressed", box(T.CYAN_DARK, T.CYAN, 1, 4))
			b.pressed.connect(_pick.bind(row.pick))
			_recent.add_child(b)
			break
	_recent_box.visible = _recent.get_child_count() > 0


func _pick(pick: Variant) -> void:
	## A row or a Recent chip was chosen. A prop or an actor goes to the cursor as a ghost and the shelf stays for the
	## next one; a swap is done and the shelf closes.
	if pick is Dictionary and (pick as Dictionary).has("light"):  # a light like one of the room's
		hand.begin_ghost(((pick as Dictionary).light as Dictionary).duplicate(true))
	elif _list_mode == "actor":
		hand.add_actor(pick)
	elif _list_mode == "swap":
		close_popups()
		hand.swap_locked(String(pick))
		return
	else:
		hand.add_prop(String(pick))
	release_filter()
	_fill_recent()


## @handwave:ui-slot env — the Env popover: ambient and sun
func _toggle_env() -> void:
	var was := _env.visible
	close_popups()
	_env.visible = not was
	if _env.visible and hand.view.get("cam") != null:
		_syncing = true
		var now: Dictionary = Patch.env_values(hand.view)
		for field: String in _env_sliders:
			(_env_sliders[field] as HSlider).value = float(now[field])
		_syncing = false


func _toggle_zone_pop() -> void:
	var was := _zone_pop.visible
	close_popups()
	_zone_pop.visible = not was


func _wire_text(row: Container, key: String, hint: String, wide: float) -> LineEdit:
	## A behaviour field's text box: Enter, or leaving the box, writes it, to the node the box was made for (a lock
	## that moved to another node while it was typed in writes nothing there).
	var box := LineEdit.new()
	var made_for := String(hand.locked.get("key", ""))
	box.custom_minimum_size.x = wide
	box.add_theme_font_size_override(&"font_size", 12)
	box.placeholder_text = hint
	box.text_submitted.connect(func(words: String) -> void:
		box.release_focus()
		hand.set_behavior(key, words))
	box.focus_exited.connect(func() -> void:
		if String(hand.locked.get("key", "")) == made_for:
			hand.set_behavior(key, box.text))
	row.add_child(box)
	return box


func _fill_wire() -> void:
	## The Behavior drawer for the locked node. Its rows are built again when the node, its fields or its params are
	## others; the values are written into them each time, but not under a box that is being typed in. A row shows
	## only for the roles its field names (Zones.shows); the fields marked "detail" sit under the Details toggle.
	var sub: Node = hand.locked.get("subject")
	var schema: Array[Dictionary] = hand.behavior_schema()
	var entry: Dictionary = hand._wire_entry(hand.locked)
	var shape := String(entry.get("zone", "")) if String(entry.get("cat", "")) == "zone" else ""
	var now: Dictionary = hand.behaviors()
	var params: Dictionary = now.params if now.get("params") is Dictionary else {}
	var quick: Array[Dictionary] = hand.wire_recipes()
	var sig := "%s|%s|%s|%s|%s" % [hand.locked.get("key", ""), shape, schema.map(func(d: Dictionary) -> String: return "%s:%s:%s:%s:%s" % [d.key, d.get("type", "string"),
			d.get("options", []), d.get("suggestions", []), d.get("detail", false)]), params.keys(), quick.map(func(r: Dictionary) -> String: return "%s:%s" % [r.id, r.ok])]
	if sig != _wire_sig:
		_wire_sig = sig
		_wire_rows.clear()
		_wire_holders.clear()
		_wire_marks.clear()
		for c: Node in _wire.get_children():
			_wire.remove_child(c)
			c.queue_free()
		var col := VBoxContainer.new()
		col.add_theme_constant_override(&"separation", 4)
		_wire.add_child(col)
		var head := HBoxContainer.new()
		head.add_theme_constant_override(&"separation", 6)
		col.add_child(head)
		head.add_child(_text("Behavior · %s" % hand._name_of(hand.locked), T.GOLD, false, 12))
		_wire_sentence = _text("", T.IVORY, false, 11)
		_wire_sentence.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wire_sentence.clip_text = true
		_wire_sentence.custom_minimum_size.x = 300
		head.add_child(_wire_sentence)
		_wire_test = _pill("▶ Try action", hand.wire_primary)  ## @handwave:ui-slot wire-test — the Behavior drawer's first pill, by the wire's status (HandwaveOverlay.wire_status): ▶ Try action (the target can take the action: the game's adapter runs it and says what happened), Show wire (metadata only: a pulse and the reason, nothing runs) or Choose replacement (the target is missing: the eyedropper)
		head.add_child(_wire_test)
		_wire_change = _pill("Change target", hand.toggle_pick_target.bind("target"), "[K] Point at another node to preview the new wire; the old one stays on screen · a click applies it as one undo step · Esc cancels")  ## @handwave:ui-slot wire-change — the Behavior drawer's Change target pill (the node stays locked, the old wire stays on screen, a click on another node moves the wire) and Undo target, which shows while the last edit is that pick
		head.add_child(_wire_change)
		_wire_undo = _pill("Undo target", hand.undo_target, "Put the wire back on the target it had · Ctrl+Z")
		head.add_child(_wire_undo)
		_wire_links = VBoxContainer.new()  ## @handwave:ui-slot wire-connections — the Behavior drawer's three rows under its head (HandwaveOverlay.connections): Fired by (a chip for each node wired to this one; a click locks it), Affects (this node's own target: found and compatible, metadata only, or missing with Choose replacement) and Signals (its real Godot signal connections, read-only)
		_wire_links.add_theme_constant_override(&"separation", 2)
		_wire_links_sig = ""
		col.add_child(_wire_links)
		if not quick.is_empty():  ## @handwave:ui-slot wire-recipe-pills — the Behavior drawer's Recipe row, for a node with no action and no target (HandwaveOverlay.wire_recipes): one pill for each one-click wire ("Switch a light when I enter"); a click arms the eyedropper for it, and the next click on a node that can take it writes role, action and target at once. A recipe no node of the scene can take is dim, with what is missing in its tooltip
			var line := HBoxContainer.new()
			line.add_theme_constant_override(&"separation", 4)
			col.add_child(line)
			var quick_label := _text("Recipe", T.MUTED, false, 12)
			quick_label.custom_minimum_size.x = 56
			line.add_child(quick_label)
			for r: Dictionary in quick:
				var pill := _pill(String(r.get("label", r.id)), hand.toggle_pick_target.bind("target", r),
						"Click, then click %s: role, action and target are set at once, as one undo step · Esc cancels" % r.get("pick", "a target") if bool(r.ok) else String(r.reason))
				pill.modulate.a = 1.0 if bool(r.ok) else 0.55
				line.add_child(pill)
				_wire_rows["recipe:%s" % r.id] = pill
		_wire_light = HBoxContainer.new()  ## @handwave:ui-slot wire-light — the Behavior drawer's Light row, on a trigger zone (HandwaveOverlay.can_wire_light): the Place wired light at cursor [L] pill. L puts a new light under the pointer and wires the zone to toggle it, as one undo step; the pill puts the light on the cursor as a ghost, and the next click does the same
		_wire_light.add_theme_constant_override(&"separation", 4)
		col.add_child(_wire_light)
		var light_label := _text("Light", T.MUTED, false, 12)
		light_label.custom_minimum_size.x = 56
		_wire_light.add_child(light_label)
		_wire_rows["light"] = _pill("Place wired light at cursor [L]", hand.wire_light_ghost,
				"[L] A new light under the pointer, with this zone wired to toggle it: both are one undo step (Ctrl+Z) · this pill puts the light on the cursor, and the next click places it")
		_wire_light.add_child(_wire_rows["light"])
		_wire_recipes = HBoxContainer.new()
		_wire_recipes.add_theme_constant_override(&"separation", 4)
		col.add_child(_wire_recipes)
		var start := _text("Start as", T.MUTED, false, 12)
		start.custom_minimum_size.x = 56
		_wire_recipes.add_child(start)
		for recipe: Array in Zones.RECIPES:
			_wire_recipes.add_child(_pill(String(recipe[0]), hand.apply_recipe.bind(String(recipe[1])), "Make this a %s: sets its role, and shows the fields that role uses" % String(recipe[0]).to_lower()))
		_wire_details = VBoxContainer.new()
		_wire_details.add_theme_constant_override(&"separation", 4)
		for def: Dictionary in schema:
			var row := HBoxContainer.new()
			row.add_theme_constant_override(&"separation", 4)
			(_wire_details if bool(def.get("detail", false)) else col).add_child(row)
			var name_label := _text(String(def.get("label", def.key)), T.MUTED, false, 12)
			name_label.custom_minimum_size.x = 56
			row.add_child(name_label)
			var key := String(def.key)
			_wire_holders[key] = row
			match String(def.get("type", "string")):
				"enum":
					var pills := {}
					for option: Variant in def.get("options", []):
						var pill := _pill(String(option), hand.set_behavior.bind(key, option))
						pills[option] = pill
						row.add_child(pill)
					_wire_rows[key] = pills
				"bool":
					var toggle := _pill("off", func() -> void: hand.set_behavior(key, not bool(hand.behaviors().get(key, def.get("default", false)))))
					row.add_child(toggle)
					_wire_rows[key] = toggle
				"float":
					var slide := HSlider.new()
					slide.min_value = float(def.get("min", 0.0))
					slide.max_value = float(def.get("max", 10.0))
					slide.step = 0.01
					slide.custom_minimum_size = Vector2(160, 16)
					slide.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					slide.focus_mode = Control.FOCUS_NONE
					_slider_look(slide)
					slide.value_changed.connect(func(v: float) -> void:
						if not _syncing:
							hand.set_behavior(key, snappedf(v, 0.01)))
					row.add_child(slide)
					_wire_rows[key] = slide
				"target":  ## @handwave:ui-slot wire-pick — a target field's row: its text box, the Pick ⌖ pill ([K]: the next click on a node in the world names it) and whether a node has that name
					_wire_rows[key] = _wire_text(row, key, String(def.get("hint", "an id, a node's name or a key")), 170.0)
					var pick := _pill("Pick ⌖", hand.toggle_pick_target.bind(key), "[K] Click the node the action is done to, in the world: its id, its name or its key is written here · Esc cancels")
					row.add_child(pick)
					var found := _text("", T.MUTED, false, 11)
					row.add_child(found)
					_wire_marks[key] = [pick, found]
				_:
					_wire_rows[key] = _wire_text(row, key, String(def.get("hint", "Enter saves")), 170.0 if def.get("suggestions") is Array else 240.0)
			for word: Variant in (def.get("suggestions", []) as Array).slice(0, 6) if def.get("suggestions") is Array else []:
				row.add_child(_pill(String(word), hand.set_behavior.bind(key, word), "Set %s to %s" % [String(def.get("label", key)).to_lower(), word]))
		if _wire_details.get_child_count() > 0:
			var more := HBoxContainer.new()
			more.add_theme_constant_override(&"separation", 4)
			col.add_child(more)
			_wire_details_pill = _pill("Details ▸", func() -> void: _wire_details_open = not _wire_details_open, "The fields used less often: its id, once, note")  ## @handwave:ui-slot wire-details — the Behavior drawer's Details toggle: the schema fields marked "detail" (id, once, note) sit under it; closed, it lists the ones that are set
			more.add_child(_wire_details_pill)
			var said := _text("", T.MUTED, false, 11)
			said.name = "DetailWords"
			more.add_child(said)
		col.add_child(_wire_details)
		if shape == "box":
			var size_row := HBoxContainer.new()
			size_row.add_theme_constant_override(&"separation", 4)
			col.add_child(size_row)
			var size_label := _text("Size", T.MUTED, false, 12)
			size_label.custom_minimum_size.x = 56
			size_label.tooltip_text = "Drag the gold handles on the zone's faces, or these"
			size_row.add_child(size_label)
			for axis in 3:
				var slide := HSlider.new()
				slide.min_value = 0.2
				slide.max_value = 12.0
				slide.step = 0.05
				slide.custom_minimum_size = Vector2(84, 16)
				slide.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				slide.focus_mode = Control.FOCUS_NONE
				slide.tooltip_text = "The box's %s extent, m (or drag its gold handle in the world)" % "xyz"[axis]
				_slider_look(slide)
				slide.value_changed.connect(func(v: float) -> void:
					if not _syncing:
						var held: Array = hand._wire_entry(hand.locked).get("zone_size", [2.0, 2.0, 2.0])
						var size := Vector3(float(held[0]), float(held[1]), float(held[2]))
						size[axis] = v
						hand.set_zone_size(size))
				size_row.add_child(slide)
				_wire_rows["size%d" % axis] = slide
		elif shape == "sphere":
			var radius_row := HBoxContainer.new()
			radius_row.add_theme_constant_override(&"separation", 4)
			col.add_child(radius_row)
			var radius_label := _text("Radius", T.MUTED, false, 12)
			radius_label.custom_minimum_size.x = 56
			radius_row.add_child(radius_label)
			var slide := HSlider.new()
			slide.min_value = 0.1
			slide.max_value = 10.0
			slide.step = 0.05
			slide.custom_minimum_size = Vector2(200, 16)
			slide.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slide.focus_mode = Control.FOCUS_NONE
			slide.tooltip_text = "The sphere's radius, m (or drag its gold handle in the world)"
			_slider_look(slide)
			slide.value_changed.connect(func(v: float) -> void:
				if not _syncing:
					hand.set_zone_size(v))
			radius_row.add_child(slide)
			_wire_rows["radius"] = slide
		_wire_path_row = HBoxContainer.new()
		_wire_path_row.add_theme_constant_override(&"separation", 4)
		col.add_child(_wire_path_row)
		_wire_path = _text("Path (0)", T.MUTED, false, 12)
		_wire_path.custom_minimum_size.x = 56
		_wire_path_row.add_child(_wire_path)
		_wire_place = _pill("+ Waypoints", func() -> void:
			hand.picking_target = ""
			hand.placing_waypoints = not hand.placing_waypoints,
				"Each click on the world adds a waypoint to this node's path · drag a puck to move it · Esc or right-click ends")
		_wire_path_row.add_child(_wire_place)
		_wire_path_row.add_child(_pill("− Last", hand.pop_waypoint, "Take the last waypoint off"))
		_wire_path_row.add_child(_pill("Clear", hand.clear_waypoints, "Take the whole path off"))
		for param: String in params:  ## @handwave:ui-slot wire-params — the Behavior drawer's params editor: one row for each of the behaviour's free `params` (its name, its value to edit, × to remove) and the row that adds one (a name, a value, + Param); a value reads as true, false, a number, else text
			var line := HBoxContainer.new()
			line.add_theme_constant_override(&"separation", 4)
			col.add_child(line)
			var param_label := _text(_clip(param, 9), T.CYAN_DIM, true, 11)
			param_label.custom_minimum_size.x = 56
			param_label.tooltip_text = "params.%s" % param
			line.add_child(param_label)
			var value := LineEdit.new()
			var made_for := String(hand.locked.get("key", ""))
			value.custom_minimum_size.x = 170
			value.add_theme_font_size_override(&"font_size", 12)
			value.text_submitted.connect(func(words: String) -> void:
				value.release_focus()
				hand.set_param(param, hand.param_value(words)))
			value.focus_exited.connect(func() -> void:
				if value.text.strip_edges() != "" and String(hand.locked.get("key", "")) == made_for:  # an emptied box is not a removal: × is
					hand.set_param(param, hand.param_value(value.text)))
			line.add_child(value)
			line.add_child(_pill("×", hand.set_param.bind(param, null), "Remove params.%s · Ctrl+Z puts it back" % param))
			_wire_rows["param:" + param] = value
		var adder := HBoxContainer.new()
		adder.add_theme_constant_override(&"separation", 4)
		col.add_child(adder)
		var params_label := _text("Params", T.MUTED, false, 12)
		params_label.custom_minimum_size.x = 56
		adder.add_child(params_label)
		_param_name = LineEdit.new()
		_param_name.custom_minimum_size.x = 96
		_param_name.add_theme_font_size_override(&"font_size", 12)
		_param_name.placeholder_text = "name"
		adder.add_child(_param_name)
		_param_value = LineEdit.new()
		_param_value.custom_minimum_size.x = 120
		_param_value.add_theme_font_size_override(&"font_size", 12)
		_param_value.placeholder_text = "value"
		_param_value.text_submitted.connect(func(_words: String) -> void: add_param())
		adder.add_child(_param_value)
		adder.add_child(_pill("+ Param", add_param, "Add a free parameter to this behaviour (params.<name>): a number, true, false or text"))
	var role := String(now.get("role", "none"))
	if role == "":
		role = "none"
	_syncing = true
	var tucked: PackedStringArray = []
	for def: Dictionary in schema:
		var control: Variant = _wire_rows.get(def.key)
		var value: Variant = now.get(def.key, def.get("default"))
		(_wire_holders[def.key] as Control).visible = Zones.shows(def, role)
		if bool(def.get("detail", false)) and now.has(def.key):
			tucked.append("%s %s" % [String(def.get("label", def.key)).to_lower(), value])
		if control is Dictionary:
			for option: Variant in control:
				_pill_look(control[option], option == value)
		elif control is Button:
			(control as Button).text = "on" if bool(value) else "off"
			_pill_look(control, bool(value))
		elif control is HSlider:
			(control as HSlider).value = float(value) if value != null else 0.0
		elif control is LineEdit and not (control as LineEdit).has_focus():
			(control as LineEdit).text = String(value) if value != null else ""
		if _wire_marks.has(def.key):
			var mark: Array = _wire_marks[def.key]
			var word := String(value) if value != null else ""
			var to: Node = hand.resolve_target(word, sub) if word != "" else null
			var fit: Dictionary = hand.adapter.action_compatible(Zones.action(now), to) if to != null else {"status": "missing"}
			_pill_look(mark[0], hand.picking_target == String(def.key))
			var held := String(fit.get("status", "")) == "metadata_only"  # the node is there and cannot take the action: no green tick
			(mark[1] as Label).text = "" if word == "" else ("⚠ missing target" if to == null else (_clip("Metadata only — %s" % fit.get("reason", ""), 46) if held else "✓ %s" % _clip(String(to.name), 18)))
			(mark[1] as Label).add_theme_color_override(&"font_color", T.RED if to == null else (T.AMBER if held else T.GREEN))
			(mark[1] as Label).tooltip_text = String(fit.get("reason", "")) if held else ""  # the whole reason, when the line is cut short
			(mark[1] as Label).mouse_filter = Control.MOUSE_FILTER_STOP if held else Control.MOUSE_FILTER_IGNORE
	for param: String in params:
		var box := _wire_rows.get("param:" + param) as LineEdit
		if box != null and not box.has_focus():
			box.text = str(params[param])
	if _wire_rows.has("size0"):
		var size: Array = entry.get("zone_size", [2.0, 2.0, 2.0])
		for axis in 3:
			(_wire_rows["size%d" % axis] as HSlider).value = float(size[axis])
	if _wire_rows.has("radius"):
		(_wire_rows["radius"] as HSlider).value = float(entry.get("radius", Zones.RADIUS))
	_syncing = false
	_wire_recipes.visible = role == "none"
	_wire_light.visible = hand.can_wire_light()
	_pill_look(_wire_rows["light"], hand.ghost.get("wire") == true)
	for r: Dictionary in quick:
		_pill_look(_wire_rows["recipe:%s" % r.id], hand.wire_recipe().get("id") == r.id)
	_wire_details.visible = _wire_details_open
	if _wire_details_pill != null and is_instance_valid(_wire_details_pill):
		_wire_details_pill.text = "Details ▾" if _wire_details_open else "Details ▸"
		_pill_look(_wire_details_pill, _wire_details_open)
		var said := _wire.find_child("DetailWords", true, false) as Label
		if said != null:
			said.text = "" if _wire_details_open else " · ".join(tucked)
	var steps: int = hand.waypoints().size()
	_wire_path.text = "Path (%d)" % steps
	_wire_path_row.visible = role in ["patrol", "custom"] or steps > 0 or hand.placing_waypoints
	_pill_look(_wire_place, hand.placing_waypoints)
	_wire_sentence.text = Zones.sentence(now)
	_wire_sentence.tooltip_text = _wire_sentence.text
	var status := String(hand.wire_status().status)
	_wire_test.text = {"missing": "Choose replacement", "metadata_only": "Show wire"}.get(status, "▶ Try action")
	_wire_test.tooltip_text = {"missing": "No node has this target's name: click the node the action is done to · Esc cancels",
			"metadata_only": "The target cannot take this action in the game: see the wire and the reason · nothing runs"}.get(status,
			"Run this action in the game and read what happened · a pulse runs the wire or the path")
	_pill_look(_wire_test, status == "missing" and hand.picking_target != "")
	_wire_change.visible = String(now.get("target", "")) != "" and status != "missing"
	_pill_look(_wire_change, _wire_change.visible and hand.picking_target == "target")
	_wire_undo.visible = hand.can_undo_target()
	_fill_links()


func _fill_links() -> void:
	## Fired by, Affects, Signals: built again only when what the node is wired to is another thing.
	var links: Dictionary = hand.connections()
	var sig := str([(links.incoming as Array).map(func(l: Dictionary) -> String: return l.name), (links.outgoing as Array).map(func(l: Dictionary) -> Array: return [l.target, l.status, l.reason]),
			(links.signals as Array).map(func(l: Dictionary) -> String: return l.words)])
	if sig == _wire_links_sig:
		return
	_wire_links_sig = sig
	for c: Node in _wire_links.get_children():
		_wire_links.remove_child(c)
		c.queue_free()
	var row := func(words: String, tip: String) -> HBoxContainer:
		var line := HBoxContainer.new()
		line.add_theme_constant_override(&"separation", 4)
		_wire_links.add_child(line)
		var name_label := _text(words, T.MUTED, false, 12)
		name_label.custom_minimum_size.x = 56
		name_label.tooltip_text = tip
		name_label.mouse_filter = Control.MOUSE_FILTER_STOP
		line.add_child(name_label)
		return line
	var fired: HBoxContainer = row.call("Fired by", "What activates this: each node whose wire ends here")
	for l: Dictionary in links.incoming:
		fired.add_child(_pill(_clip(String(l.name), 18), hand.locate_node.bind(l.node), "%s · click to lock it" % l.words))
	if (links.incoming as Array).is_empty():
		fired.add_child(_text("no wire ends here", T.MUTED, false, 11))
	var affects: HBoxContainer = row.call("Affects", "What this changes: the node its wire ends on")
	for l: Dictionary in links.outgoing:
		match String(l.status):
			"missing":
				affects.add_child(_text("⚠ %s is missing" % _clip(String(l.target), 18), T.RED, false, 11))
				affects.add_child(_pill("Choose replacement", hand.toggle_pick_target.bind("target"), "Click the node the action is done to · Esc cancels"))
			"metadata_only":
				affects.add_child(_pill(_clip(String((l.node as Node).name), 18), hand.locate_node.bind(l.node), "%s · click to lock it" % l.words))
				affects.add_child(_text("metadata only", T.AMBER, false, 11))
			_:
				affects.add_child(_pill(_clip(String((l.node as Node).name), 18), hand.locate_node.bind(l.node), "%s · click to lock it" % l.words))
				affects.add_child(_text("✓", T.GREEN, false, 11))
	if (links.outgoing as Array).is_empty():
		affects.add_child(_text("itself (no target)", T.MUTED, false, 11))
	var wired: HBoxContainer = row.call("Signals", "Read-only: this node's real Godot signal connections. Change them in the scene or its script")
	var words: Array = (links.signals as Array).map(func(l: Dictionary) -> String: return ("← " if l.dir == "in" else "") + String(l.words))
	var said := _text("read-only · " + (" · ".join(PackedStringArray(words.slice(0, 2))) + (" · +%d" % (words.size() - 2) if words.size() > 2 else "") if not words.is_empty() else "no Godot signal is connected"),
			T.CYAN_DIM if not words.is_empty() else T.MUTED, false, 11)
	said.tooltip_text = "\n".join(PackedStringArray(words))
	said.mouse_filter = Control.MOUSE_FILTER_STOP
	said.name = "SignalWords"
	wired.add_child(said)


func add_param() -> void:
	## The params editor's + Param: the name and the value typed beside it go into the behaviour's params.
	if _param_name == null or not is_instance_valid(_param_name) or _param_name.text.strip_edges() == "":
		toast("A param needs a name: type one, then its value", true)
		return
	hand.set_param(_param_name.text, hand.param_value(_param_value.text) if _param_value.text.strip_edges() != "" else true)
	_param_name.text = ""
	_param_value.text = ""


func _fill_proposal() -> void:
	## The proposal card: its words when the proposal is another one, and its place by the first ghost each frame.
	var p: Dictionary = hand.proposal
	var pid := String(p.get("id", ""))
	if pid != _prop_id:
		_prop_id = pid
		if _prop_reason != null:
			_prop_reason.text = ""
	var vars: Array = p.get("variants", [])
	var vi := int(p.get("variant", 0))
	var idx := int(p.get("index", 0))
	var total := int(p.get("total", 1))
	var angles: Array = hand.bookmarks.for_scene(hand.scene) if hand.bookmarks != null and hand.view.get("cam") != null and hand.tools else []  # Compact Playtest stays as it was
	var sig := "%s|%s|%s|%d|%d|%d|%d|%s|%d|%s|%d" % [pid, p.get("note", ""), p.get("words", ""), int(p.get("waiting", 0)), idx, total, vi, ",".join(vars),
			hand.bookmarks.changes if hand.bookmarks != null else 0, hand.active_bookmark, angles.size()]
	if sig != _prop_sig:
		_prop_sig = sig
		_prop_title.text = "Proposal %s · by %s%s" % [pid, p.get("by", "agent"), "  (+%d waiting)" % int(p.waiting) if int(p.get("waiting", 0)) > 0 else ""]
		_prop_prev.visible = total > 1
		_prop_next.visible = total > 1
		_prop_prev.tooltip_text = "Previous pending proposal (%d/%d)" % [idx + 1, total]
		_prop_next.tooltip_text = "Next pending proposal (%d/%d)" % [idx + 1, total]
		for c: Node in _prop_variants.get_children():
			_prop_variants.remove_child(c)
			c.queue_free()
		_prop_variants.visible = vars.size() > 1
		if vars.size() > 1:
			for i: int in vars.size():
				var vpill := _pill(String(vars[i]), hand.select_proposal_variant.bind(i), "Preview option %s (or press [ / ] in Tools)" % String(vars[i]))
				_pill_look(vpill, i == vi)
				_prop_variants.add_child(vpill)
		_fill_prop_angles(angles)
		_prop_note.text = String(p.get("note", ""))
		_prop_words.text = String(p.get("words", ""))
		_prop.reset_size()
	var view: Dictionary = hand.view
	var at := Vector2((size.x - _prop.size.x) * 0.5, _bar.position.y + _bar.size.y + 44.0)
	var world: Variant = p.get("at")
	if world is Vector3 and view.get("cam") != null and is_instance_valid(view.cam) and not Gizmo.behind(view, world):
		at = Pick.to_screen(view, world) + Vector2(28.0, -_prop.size.y - 28.0)
	var top := _bar.position.y + _bar.size.y + 6.0
	var foot := (_wire.position.y if _wire.visible else (_light.position.y if _light.visible else (_test.position.y if _test.visible else size.y - 12.0))) - 6.0 - _prop.size.y
	var right := (_card.position.x - 8.0 if _card.visible else size.x - 12.0) - _prop.size.x
	_prop.position = Vector2(clampf(at.x, _list.position.x + _list.size.x + 8.0 if _list.visible else 12.0, maxf(right, 12.0)), clampf(at.y, top, maxf(foot, top)))


func _toggle_edits() -> void:
	var was := _edits_pop.visible
	close_popups()
	_edits_pop.visible = not was
	_edits_sig = ""


func _fill_edits() -> void:
	## The Edits list: one row a patch entry of this scene. Built again only when the entries are others.
	var rows: Array[Dictionary] = hand.edits()
	var sig := str(rows)
	if sig == _edits_sig:
		return
	_edits_sig = sig
	for c: Node in _edits_pop.get_children():
		_edits_pop.remove_child(c)
		c.queue_free()
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2)
	_edits_pop.add_child(col)
	col.add_child(_text("Edits in this scene (%d)  ·  hold ` to see it as built  ·  hover a row for its permanent scope" % rows.size(), T.CYAN_DIM, false, 12))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(430, minf(rows.size(), 10) * 26.0)
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override(&"separation", 2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for row: Dictionary in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override(&"separation", 4)
		var kind := _text(String(row.kind), T.RED if row.kind == "delete" else T.AMBER, true, 11)
		kind.custom_minimum_size.x = 44
		line.add_child(kind)
		var words := _text("%s  %s" % [_fit(String(row.key), 30), String(row.words)], T.IVORY, true, 11)
		words.clip_text = true
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.tooltip_text = "%s: %s\nPermanent scope: %s" % [row.key, row.words, row.get("scope", "")]
		line.add_child(words)
		line.add_child(_pill("⌖", hand.locate_node.bind(String(row.key)), "Lock this entry's node and look at it"))
		line.add_child(_pill("×", hand.revert_key.bind(String(row.key)), "Revert this entry · Ctrl+Z puts it back"))
		list.add_child(line)
	_edits_pop.reset_size()


## @handwave:ui-slot orphans — the [!N] popover: patch entries whose node a builder moved
func _toggle_orphans() -> void:
	var was := _orphan_pop.visible
	close_popups()
	if was:
		return
	for c: Node in _orphan_pop.get_children():
		_orphan_pop.remove_child(c)  # out of the layout now: a freed row would still hold its height for a frame
		c.queue_free()
	var col := VBoxContainer.new()
	_orphan_pop.add_child(col)
	col.add_child(_text("Orphans: a builder moved these keys", T.AMBER, false, 12))
	for o: Dictionary in hand.patch.orphans:
		col.add_child(_text(String(o.key), T.CYAN, true, 11))
		if String(o.near) != "":
			col.add_child(_pill("re-attach → " + String(o.near), func() -> void:
				hand.reattach(o)
				_orphan_pop.visible = false))
		else:
			col.add_child(_text("no node of that kind is left: Discard it in the editor's Scene Edits tab, or run handwave.py revert <scene> <key>", T.MUTED, false, 11))
	_orphan_pop.visible = true
	_orphan_pop.reset_size()


## @handwave:ui-slot light-drawer — the locked light's sliders, shadow pill and swatches (T.swatches)
func sync_light() -> void:
	## The light drawer's sliders, from the locked light.
	var l := hand.locked.get("subject") as Light3D if not hand.locked.is_empty() else null
	if l == null or l is DirectionalLight3D:
		return
	_syncing = true
	(_sliders.energy as HSlider).value = Meter.base_energy(l)
	(_sliders.range as HSlider).value = (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
	(_sliders.attenuation as HSlider).value = (l as OmniLight3D).omni_attenuation if l is OmniLight3D else (l as SpotLight3D).spot_attenuation
	(_sliders.flicker as HSlider).value = float(l.get_meta(&"handwave_flicker", 0.0))
	(_sliders.flicker_hz as HSlider).value = float(l.get_meta(&"handwave_flicker_hz", Meter.FLICKER_HZ))
	var flickers := float(l.get_meta(&"handwave_flicker", 0.0)) > 0.0
	for style: String in _style_pills:
		_pill_look(_style_pills[style], flickers and String(l.get_meta(&"handwave_flicker_style", "candle")) == style)
	_custom.color = l.light_color
	_color_hex.text = "#" + _hex(l.light_color)
	_pill_look(_shadow, l.shadow_enabled)
	_syncing = false


# --- Each frame

func refresh(delta: float) -> void:
	var is_open: bool = hand.open
	toast_left = maxf(toast_left - delta, 0.0)
	_mini_left = maxf(_mini_left - delta, 0.0)
	var work: bool = hand.tools  # the workspace's panels; Compact Playtest has the bar and the drawer
	_bar.visible = is_open
	for b in _stop_beacon:
		b.visible = hand.beacon != null
	_compact.visible = not work
	_tools_row.visible = work
	_card.visible = is_open and work
	_card.mouse_filter = Control.MOUSE_FILTER_STOP if not hand.locked.is_empty() else Control.MOUSE_FILTER_IGNORE  # locked: a click on the card, between its pills too, is the card's and never deselects the node behind it
	_card_scroll.mouse_filter = Control.MOUSE_FILTER_PASS if _card.mouse_filter == Control.MOUSE_FILTER_STOP else Control.MOUSE_FILTER_IGNORE  # the wheel scrolls a long card
	_meter_pill.mouse_filter = _card.mouse_filter  # a hover card's one-line meter takes no click
	_drawer.visible = is_open and drawer_open
	var has_todo: bool = hand.checklist != null and not hand.checklist.items.is_empty()
	_todo.visible = is_open and todo_open and has_todo
	_bm.visible = is_open and work and bm_open and hand.view.get("cam") != null
	_ask.visible = ask_open
	_todo_peek.visible = not is_open and not ask_open and todo_peek_active()
	var t: Dictionary = hand.locked if not hand.locked.is_empty() else hand.hover
	var is_locked: bool = not hand.locked.is_empty()
	var light := hand.locked.get("subject") as Light3D if is_locked else null
	var frozen: bool = hand.scrub.frozen
	_strip.visible = frozen
	_test.visible = is_open and not frozen and work  # with or without a lock: what it holds needs none
	_light.visible = _test.visible and (light is OmniLight3D or light is SpotLight3D)
	if not _test.visible:
		_list.visible = false
		_env.visible = false
	_toast.visible = toast_left > 0.0
	_mini.visible = _mini_left > 0.0
	_help.visible = is_open and hand.help_on
	if not _test.visible:
		_edits_pop.visible = false
		_zone_pop.visible = false
	var wired: Variant = hand.locked.get("subject") if is_locked else null
	_wire.visible = _test.visible and hand.wiring() and wired != null and is_instance_valid(wired) and not ("#" in String(hand.locked.get("key", "")))
	if _wire.visible:
		_fill_wire()
	_prop.visible = is_open and (work or hand.playtest_proposal) and not frozen and not hand.proposal.is_empty()
	_frame += 1
	if delta <= 0.0:  # a refresh asked for by hand: nothing kept is trusted
		_host_key = []
	var sig := _sig()
	var changed := _force or sig != _sig_last  # something the card or the line work shows is another value than last frame
	_sig_last = sig
	_force = false
	if is_open and not work:
		_pill_look(_pin_object_pill, hand.mode == 2)
		_pill_look(_review_pill, drawer_open)
		_review_pill.text = "Review pins (%d)" % hand.pins.pins.filter(func(pin: Dictionary) -> bool: return not Pins.is_done(pin) and not Pins.is_agent(pin)).size()
		_todo_pill_compact.visible = has_todo
		if has_todo:
			var tc: Dictionary = hand.checklist.counts()
			_todo_pill_compact.text = "Todo (%d/%d)" % [int(tc.done), int(tc.total)]
			_pill_look(_todo_pill_compact, todo_open)
		var pcount: int = hand.pending_proposal_count()
		_prop_pill_compact.visible = pcount > 0
		if pcount > 0:
			_prop_pill_compact.text = "Proposal (%d)" % pcount
			_pill_look(_prop_pill_compact, hand.playtest_proposal)
		var ib_active: bool = hand.inbox != null and (hand.inbox.has_activity() or ask_open)
		_ask_pill_compact.visible = ib_active
		if ib_active:
			_sync_ask_pill(_ask_pill_compact, false)
		_fill_drawer()
		if _todo.visible:
			_fill_todo()
		if _bm.visible:
			_fill_bookmarks()
	elif is_open:
		_pill_look(_peek_pill, not hand.stage and not frozen)
		_pill_look(_stage_pill, hand.stage)
		for i in _mode_pills.size():
			_pill_look(_mode_pills[i], hand.mode == i + 1)
		_pill_look(_wire_pill, hand.mode == 4)
		_wire_pill.visible = Pick.mode_of(hand.view) != "ui"
		var keys: bool = hand.director()  # the single-letter keys work in StageCam and F3 only: in Live they are not advertised
		_light_pill.text = "L Light" if keys else "Light"
		_heat_pill.text = "H Heat" if keys else "Heat"
		_matte_pill.text = "M Matte" if keys else "Matte"
		_measure_pill.text = "U Measure" if keys else "Measure"
		_pill_look(_measure_pill, hand.measuring)
		_pill_look(_light_pill, hand.light_on)
		_pill_look(_heat_pill, hand.heat)
		_pill_look(_scrub_pill, frozen)
		_scrub_pill.text = "F3 Scrub" if not hand.recording else "● F3 Scrub"
		_pill_look(_matte_pill, hand.matte_on)
		_pill_look(_overlap_pill, hand.overlap_on)
		var found: int = hand.faults.size() + hand.lints.size()
		_overlap_pill.text = ("O Overlap" if keys else "Overlap") + ("" if not hand.overlap_on or found == 0 else " %d%s" % [hand.faults.size(), " · Float %d" % hand.lints.size() if not hand.lints.is_empty() else ""])
		var flat: bool = hand.view.get("cam") == null  # a 2D or UI scene: what needs a 3D world is not offered
		_fault_prev.visible = hand.overlap_on and found > 0 and not flat
		_fault_next.visible = _fault_prev.visible
		for pill: Button in [_stage_pill, _light_pill, _heat_pill, _overlap_pill, _measure_pill]:
			pill.visible = not flat
		_span_pill.visible = not flat and hand.measuring and not hand.measure_record().is_empty()
		for words: String in ["+ Prop", "+ Actor", "+ Light", "+ Zone", "Env"]:
			(_test_buttons[words] as Button).visible = not flat
		var aim: Variant = t.get("node")
		_matte_pill.modulate.a = 0.45 if not flat and not hand.matte_on and aim is Node3D and not Matte.is_sprite(aim) else 1.0  # a mesh has no sprite edge to read
		var edits: int = hand.scene_edits()
		_edits_chip.text = "Edits (%d)" % edits
		_enable(_edits_chip, edits > 0)
		if edits == 0:
			_edits_pop.visible = false
		if _edits_pop.visible:
			_fill_edits()
		_enable(_paste_pill, hand.can_paste_light())
		_drawer_head.text = "Pins (%d)" % hand.pins.counts().x
		_pill_look(_drawer_head, drawer_open)
		_views_pill.visible = not flat
		if not flat and hand.bookmarks != null:
			var bm_here: int = hand.bookmarks.for_scene(hand.scene).size()
			var bm_stale: int = hand.stale_views().size() if bm_here > 0 else 0
			_views_pill.text = ("Views (%d)" % bm_here if bm_here > 0 else "Views") + (" ↻" if bm_stale > 0 else "")
			_views_pill.tooltip_text = "Camera bookmarks for this scene: Alt+B saves current angle, Alt+1–9 jumps, Capture All shoots every view HUD-less" + (
					"\n↻ %d view%s not captured since the last edit" % [bm_stale, "" if bm_stale == 1 else "s"] if bm_stale > 0 else "")
			_pill_look(_views_pill, bm_open or String(hand.active_bookmark) != "")
			if bm_stale > 0 and not bm_open:
				_views_pill.add_theme_color_override(&"font_color", T.AMBER)
			else:
				_views_pill.remove_theme_color_override(&"font_color")
		_todo_pill_tools.visible = has_todo
		if has_todo:
			var tc: Dictionary = hand.checklist.counts()
			_todo_pill_tools.text = "Todo (%d/%d)" % [int(tc.done), int(tc.total)]
			_pill_look(_todo_pill_tools, todo_open)
		var ib_tools: bool = hand.inbox != null and (hand.inbox.has_activity() or ask_open)
		_ask_pill_tools.visible = ib_tools
		if ib_tools:
			_sync_ask_pill(_ask_pill_tools, true)
		var orphans: int = hand.patch.orphans.size()
		_orphan_chip.visible = orphans > 0
		_orphan_chip.text = "[!%d]" % orphans
		if orphans == 0:
			_orphan_pop.visible = false
		var gone: int = hand.deleted_here()
		_deleted_chip.visible = gone > 0
		_deleted_chip.text = "Deleted (%d)" % gone
		_pill_look(_help_pill, hand.help_on)
		_pill_look(_snap_pill, hand.snap_deg > 0.0)
		_snap_pill.text = hand.snap_label()
		_pill_look(_mute_pill, hand.muted)
		_mute_pill.text = "Muted" if hand.muted else "Mute"
		_enable(_test_buttons["B Issue"], hand.view.get("cam") != null)  # the view is enough: a target or a chosen pin sharpens it
		var wipe: Button = _test_buttons["Revert Scene"]
		var armed := revert_armed()
		_enable(wipe, hand.scene_edits() > 0)
		wipe.text = "Confirm Wipe?" if armed else "Revert Scene"
		_danger_look(wipe, armed)
		if changed or delta <= 0.0 or _frame % FILL_EVERY == 0:
			_fill_card(t, is_locked)
			_fill_verbs(is_locked)
		_fill_drawer()
		if _todo.visible:
			_fill_todo()
		if _bm.visible:
			_fill_bookmarks()
	if _ask.visible:
		_fill_ask()
	if _todo_peek.visible:
		_fill_todo_peek()
	if frozen:
		_fill_strip()
	var plan := _layout_sig()
	if plan != _layout_last or delta <= 0.0:  # a panel showed, hid or grew, the window is another size, the host's HUD moved
		_layout_last = plan
		_layout_left = SETTLE
	if _layout_left > 0:
		_layout_left -= 1
		_layout()
	if _prop.visible:
		_fill_proposal()
	if is_open and work:
		_card.modulate.a = move_toward(_card.modulate.a, card_alpha(), delta * 6.0) if delta > 0.0 else card_alpha()
	if changed:
		queue_redraw()


func _sig() -> int:
	## Everything the world's line work and the card are drawn from, as one number: the view's camera, the mouse, the
	## two targets and their boxes, the gizmo, the ghost, the sensors' switches, and the overlay's draw_rev (a reading,
	## a pick, an edit or a file was read again).
	var cam := hand.view.get("cam") as Camera3D
	var lock: Dictionary = hand.locked
	var over: Dictionary = hand.hover
	var parts: Array = [size, hand.open, hand.stage, hand.scrub.frozen, hand.scrub.at, hand.draw_rev, hand._mouse, hand.mode, hand.light_on, hand.overlap_on,
			hand.matte_on, hand.heat, hand.help_on, hand.muted, hand.snap_deg, show_done, drawer_open, todo_open, todo_pinned, ask_open, bm_open, hand.active_bookmark, hand.playtest_proposal, hand.tools, pin_filter, qa_shown.size(), hand._pin_focus, hand._pin_draft.get("id", -1), hand.pins.changes, hand.checklist.changes if hand.checklist != null else 0, hand.inbox.changes if hand.inbox != null else 0, hand.bookmarks.changes if hand.bookmarks != null else 0,
			lock.is_empty(), lock.get("key", ""), lock.get("box"), (lock.get("hit", {}) as Dictionary).get("rect"), lock.get("layer", 0),
			over.is_empty(), over.get("key", ""), over.get("box"), (over.get("hit", {}) as Dictionary).get("rect"),
			hand.gizmo.origin, hand.gizmo.origin2, hand.gizmo.part, hand.gizmo.dragging, hand.gizmo.arm,
			hand.ghost.get("at"), hand.ghost.get("yaw"), hand.ghost.get("lift"), hand.ghost.get("overlap"),
			hand.volumes.size(), hand.faults.size(), hand.lints.size(), hand.comparing, lock.get("pair"), hand.ghost.get("mount"),
			hand.scene.get("key", ""), hand.weak, hand.wiring(), hand.zones.size(), hand.placing_waypoints, hand.picking_target, hand.gizmo.handles.size(),
			hand.proposal.get("id", ""), Time.get_ticks_msec() / 16 if not hand._pulse.is_empty() else 0, hand.measuring, hand.measure.get("b"), hand.measure.get("done")]
	if hand.beacon != null:
		parts.append(hand.beacon.at)
		parts.append(hand.beacon.metres)
	if hand.tracking:
		parts.append(hand.track_sample)
	if cam != null and is_instance_valid(cam):
		parts.append(cam.global_transform)
		parts.append(Vector2(cam.fov, cam.size))
	if hand.light_on:  # every light's rings show: one that moves is drawn again
		for l in hand.lights:
			if is_instance_valid(l):
				parts.append((l as Light3D).global_position)
	return parts.hash()


func _layout_sig() -> int:
	## What _layout() places the panels from: the window, each panel's visibility and the size its content asks for, and
	## the host's own HUD.
	var parts: Array = [size, hand.open, ask_open, bm_open, _host_obstacles().hash(), _orphan_chip.visible, _card_col.get_combined_minimum_size(), _help_col.get_combined_minimum_size(), _todo_rows.get_combined_minimum_size(), _ask_rows.get_combined_minimum_size(), _bm_rows.get_combined_minimum_size(), _tools_row.get_children().map(func(c: Node) -> bool: return (c as Control).visible)]
	for p: Control in [_bar, _test, _strip, _light, _env, _drawer, _todo, _bm, _ask, _todo_peek, _list, _card, _toast, _orphan_pop, _help, _edits_pop, _wire, _zone_pop, _prop]:
		parts.append(p.visible)
		parts.append(p.get_combined_minimum_size())
	return parts.hash()


func card_alpha() -> float:
	## The card fades to CARD_FADE only while a gizmo handle is dragged within CARD_NEAR px of it, so what is behind it
	## shows while it moves; otherwise it is solid, and moving between its pills never flickers it.
	if not hand.gizmo.dragging:
		return 1.0
	return CARD_FADE if _card.get_global_rect().grow(CARD_NEAR).has_point(hand._mouse) else 1.0


func _danger_look(b: Button, armed: bool) -> void:
	## The guarded pill: amber at rest, red while it is armed. Written only when that changes.
	var want := _look_gen * 2 + int(armed)
	if int(b.get_meta(&"handwave_danger", -1)) == want:
		return
	b.set_meta(&"handwave_danger", want)
	for slot: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		b.add_theme_stylebox_override(slot, _pill_box("hot" if armed else "amber"))


## @handwave:ui-slot card-verbs — the locked node's own verbs, on its card: Swap, Hide, Dup, Revert, Delete, Solid: On / Off, Wire, G Drop, Carry, C Clear, Shift+C Part N Neighbours; a project's per-node action is one more pill here
func _fill_verbs(is_locked: bool) -> void:
	var subject: Variant = hand.locked.get("subject") if is_locked else null
	_verbs.visible = subject != null and is_instance_valid(subject) and not hand.carrying()  # carried: Click drops it, and no verb acts on a node held in the air
	_size_row.visible = _verbs.visible and hand._movable(hand.locked)
	_turn_row.visible = _size_row.visible and hand.locked.subject is Node3D
	_tint_row.visible = _verbs.visible and hand.can_tint()
	if not _verbs.visible:
		return
	if _size_row.visible:
		var sc: Vector3 = hand._values(hand.locked).scale
		var even := is_equal_approx(sc.x, sc.y) and (subject is CanvasItem or is_equal_approx(sc.x, sc.z))
		_size_value.text = "%.2fx%s" % [sc.x, "" if even else "*"]
		_size_value.tooltip_text = "" if even else "Not uniform: the slider scales every axis by the same share"
		if not _size_held:
			_size_slider.set_value_no_signal(clampf(sc.x, SIZE_MIN, SIZE_MAX))
	if _tint_row.visible and not _tint.get_popup().visible:
		var now: Color = subject.get("modulate")
		_syncing = true
		_tint.color = now
		_syncing = false
		_tint_hex.text = "#" + now.to_html(true)
	var solid: bool = subject is Node3D
	var piece := "#" in String(hand.locked.get("key", ""))
	var thing: bool = solid and not (subject is Light3D or subject is Area3D or subject is Marker3D)  # a mesh or a scene: it stands on something and has a size
	var prop: bool = thing and not piece
	(_card_buttons["Dup"] as Button).visible = solid  # what does not apply is not shown: a light, a 2D node or a widget has fewer verbs
	for words: String in ["Swap", "G Drop", "C Clear"]:
		(_card_buttons[words] as Button).visible = thing
	(_card_buttons["Carry"] as Button).visible = solid and not piece  # one piece of a batch: its node is the whole batch
	var blocks: bool = prop and hand.adapter.is_solid(subject)
	var solid_pill: Button = _card_buttons["Solid"]
	solid_pill.visible = prop
	solid_pill.text = "Solid: On" if blocks else "Solid: Off"
	_pill_look(solid_pill, blocks)
	var mine: int = Overlap.of_node(hand.faults, subject).size() if solid and hand.overlap_on else 0
	var parts: int = Overlap.part_neighbours(hand.volumes, subject).size() if mine > 0 else 0
	(_card_buttons["C Clear"] as Button).text = "C Clear This" if mine > 0 else "C Clear"
	var part: Button = _card_buttons["Part"]
	part.visible = parts > 0
	part.text = "Shift+C Part %d Neighbour%s" % [parts, "" if parts == 1 else "s"]


static func _enable(b: Button, on: bool) -> void:
	b.disabled = not on
	b.modulate.a = 1.0 if on else 0.4


## @handwave:ui-slot layout — where each panel sits: the strip top-left, the bar bottom-centre, the shelf docked left, the card top-right; all clear of the host's HUD (_host_obstacles), the card clear of every panel (_obstacles)
func _layout() -> void:
	var w := size.x
	var h := size.y
	var host := _host_obstacles()
	host.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y)
	var natural := 0.0  # the strip on one line; a window narrower than that wraps it to two
	var shown := _tools_row.get_children().filter(func(c: Node) -> bool: return (c as Control).visible)
	for c: Control in shown:
		natural += c.get_combined_minimum_size().x
	natural += 4.0 * maxf(shown.size() - 1, 0)
	_tools_row.custom_minimum_size.x = minf(natural, maxf(w - 24.0 - _bar.get_theme_stylebox(&"panel").get_minimum_size().x, 200.0))
	_bar.reset_size()
	var at := Vector2(12.0, 8.0)
	for r: Rect2 in host:  # the host's top HUD: the strip goes under what it would cover
		if r.get_center().y < h * 0.5 and Rect2(at, _bar.size).grow(6.0).intersects(r):
			at.y = r.end.y + 6.0
	_bar.position = at
	var under := at.y + _bar.size.y
	_orphan_pop.position = Vector2(clampf(_orphan_chip.global_position.x, 12.0, w - _orphan_pop.size.x - 12.0), under + 6.0)
	_test.reset_size()
	_strip.reset_size()
	var low: Control = _strip if _strip.visible else _test
	var foot := Vector2(clampf((w - low.size.x) * 0.5, 12.0, maxf(w - low.size.x - 12.0, 12.0)), h - 12.0 - low.size.y)
	for i in range(host.size() - 1, -1, -1):  # the host's bottom HUD: the bar goes over it
		var r := host[i]
		if r.get_center().y >= h * 0.5 and Rect2(foot, low.size).grow(6.0).intersects(r):
			foot.y = r.position.y - 6.0 - low.size.y
	_test.position = Vector2((w - _test.size.x) * 0.5, foot.y if low == _test else h - 12.0 - _test.size.y)
	_strip.position = foot if low == _strip else Vector2(clampf((w - _strip.size.x) * 0.5, 12.0, maxf(w - _strip.size.x - 12.0, 12.0)), h - 12.0 - _strip.size.y)
	_light.reset_size()
	_light.position = Vector2((w - _light.size.x) * 0.5, _test.position.y - 6.0 - _light.size.y)
	var over_bar := (_light.position.y if _light.visible else _test.position.y) - 6.0
	_wire.reset_size()
	_wire.position = Vector2(clampf((w - _wire.size.x) * 0.5, 12.0, maxf(w - _wire.size.x - 12.0, 12.0)), over_bar - _wire.size.y)
	if _wire.visible:
		over_bar = _wire.position.y - 6.0
	_zone_pop.reset_size()
	_zone_pop.position = Vector2(clampf((_test_buttons["+ Zone"] as Button).global_position.x, 12.0, w - _zone_pop.size.x - 12.0), over_bar - _zone_pop.size.y)
	_env.reset_size()
	_env.position = Vector2(clampf((_test_buttons["Env"] as Button).global_position.x, 12.0, w - _env.size.x - 12.0), over_bar - _env.size.y)
	var left_foot := h - 12.0  # the left column: the drawer at its foot, the shelf from the strip down to it, over the bars and drawers that reach into it
	for p: Control in [low, _light, _wire]:
		if p.visible and p.position.x < 12.0 + maxf(SHELF_W, _drawer.size.x) + 8.0:
			left_foot = minf(left_foot, p.position.y - 6.0)
	_drawer.reset_size()
	_drawer.position = Vector2(12.0, left_foot - _drawer.size.y)
	var shelf_foot := _drawer.position.y - 6.0 if _drawer.visible else left_foot
	_list.position = Vector2(12.0, under + 6.0)
	_list.size = Vector2(SHELF_W, maxf(shelf_foot - _list.position.y, 160.0))
	var todo_x := _list.position.x + _list.size.x + 8.0 if _list.visible else 12.0
	var todo_max_h := maxf((_drawer.position.y - 6.0 if _drawer.visible and not _list.visible else left_foot) - (under + 6.0) - 44.0, 90.0)
	var todo_want_h := _todo_rows.get_combined_minimum_size().y
	_todo_scroll.custom_minimum_size.y = minf(todo_want_h, minf(todo_max_h, 240.0))
	_todo.reset_size()
	_todo.position = Vector2(clampf(todo_x, 12.0, maxf(w - _todo.size.x - 12.0, 12.0)), under + 6.0)
	var bm_x := _todo.position.x + _todo.size.x + 8.0 if _todo.visible else todo_x
	var bm_want_h := _bm_rows.get_combined_minimum_size().y
	_bm_scroll.custom_minimum_size.y = minf(bm_want_h, 220.0) if bm_want_h > 0.0 else 0.0
	_bm.reset_size()
	_bm.position = Vector2(clampf(bm_x, 12.0, maxf(w - _bm.size.x - 12.0, 12.0)), under + 6.0)
	var ask_top := under + 6.0 if hand.open else 12.0
	var ask_x := _bm.position.x + _bm.size.x + 8.0 if _bm.visible else bm_x
	if not hand.open:
		ask_x = 12.0
	var ask_want_h := _ask_rows.get_combined_minimum_size().y
	_ask_scroll.custom_minimum_size.y = minf(ask_want_h, 190.0) if ask_want_h > 0.0 else 0.0
	_ask.reset_size()
	var ask_at := Vector2(clampf(ask_x, 12.0, maxf(w - _ask.size.x - 12.0, 12.0)), ask_top)
	if not hand.open:
		for r: Rect2 in host:
			if r.get_center().y < h * 0.5 and Rect2(ask_at, _ask.size).grow(6.0).intersects(r):
				ask_at.y = r.end.y + 6.0
	_ask.position = ask_at
	_todo_peek.reset_size()
	var peek_at := Vector2(12.0, 10.0)
	for r: Rect2 in host:
		if r.get_center().y < h * 0.5 and Rect2(peek_at, _todo_peek.size).grow(6.0).intersects(r):
			peek_at.y = r.end.y + 6.0
	_todo_peek.position = peek_at
	var room := maxf(h - 16.0 - _card.get_theme_stylebox(&"panel").get_minimum_size().y, 120.0)  # the card's body never runs off the window: it scrolls
	_card_scroll.custom_minimum_size = Vector2(0.0, minf(_card_col.get_combined_minimum_size().y, room))
	_card.reset_size()
	var card := Rect2(Vector2(w - _card.size.x - 12.0, 8.0), _card.size)
	var blocks := _obstacles()
	blocks.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y)
	for r: Rect2 in blocks:
		if r.get_center().y < h * 0.5 and card.grow(6.0).intersects(r):
			card.position.y = r.end.y + 6.0
	for i in range(blocks.size() - 1, -1, -1):
		if blocks[i].get_center().y >= h * 0.5 and card.grow(6.0).intersects(blocks[i]):
			card.position.y = minf(card.position.y, blocks[i].position.y - 6.0 - card.size.y)
	_card.position = Vector2(card.position.x, clampf(card.position.y, 8.0, maxf(h - card.size.y - 8.0, 8.0)))
	if _wire.visible and _card.visible and _wire.position.y < _card.position.y + _card.size.y and _card.position.y < _wire.position.y + _wire.size.y:
		# a long card reaches down beside the Behavior drawer: the drawer goes left of it, into the open canvas, and not under the shelf
		_wire.position.x = maxf(minf(_wire.position.x, _card.position.x - 8.0 - _wire.size.x), _list.position.x + _list.size.x + 8.0 if _list.visible else 12.0)
	_help_scroll.custom_minimum_size = Vector2(0.0, minf(_help_col.get_combined_minimum_size().y, maxf(h - 120.0, 120.0)))
	_help.reset_size()
	_help.position = ((size - _help.size) * 0.5).max(Vector2(12.0, 12.0))
	_edits_pop.reset_size()
	_edits_pop.position = Vector2(clampf(_edits_chip.global_position.x + _edits_chip.size.x - _edits_pop.size.x, 12.0, maxf(w - _edits_pop.size.x - 12.0, 12.0)), over_bar - _edits_pop.size.y)
	_toast.reset_size()
	var lane := Vector2(_list.position.x + _list.size.x + 8.0 if _list.visible else 12.0, _card.position.x - 8.0 if _card.visible else w - 12.0)  # between the shelf and the card (or the window's edge)
	_toast.position = Vector2(clampf((lane.x + lane.y - _toast.size.x) * 0.5, lane.x, maxf(lane.y - _toast.size.x, lane.x)), under + 6.0) if hand.open \
			else Vector2(w - _toast.size.x - 12.0, 12.0)


func _obstacles() -> Array[Rect2]:
	## What the floating card keeps clear of: the host's own HUD, top and bottom, and Handwave's fixed panels (the top
	## strip, the bottom bar or the replay strip, the light drawer, the open shelf, the open drawer).
	var out := _host_obstacles()
	for p: Control in [_bar, _test, _strip, _light, _list, _drawer, _todo, _bm, _ask, _wire]:
		if p.visible:
			out.append(Rect2(p.position, p.size))
	return out


func _host_obstacles() -> Array[Rect2]:
	## The host game's own HUD: each visible Control of a CanvasLayer of the running scene (a window-wide layout node is
	## opened and its children taken instead), and what the adapter names (HandwaveAdapter.hud_obstacles). The host's
	## layers are walked when F2 opens or closes, when the window or the scene is another one, and each HOST_MS;
	## between those the answer is the kept one.
	var running := get_tree().current_scene
	var key := [hand.open, size, running.get_instance_id() if running != null else 0]
	var now := Time.get_ticks_msec()
	if key != _host_key or now - _host_ms >= HOST_MS:
		_host_key = key
		_host_ms = now
		_host_cache = _walk_host()
	return _host_cache.duplicate()


func _walk_host() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var scene := get_tree().current_scene
	var hosts: Array[Node] = get_tree().root.get_children()  # an autoloaded HUD is a CanvasLayer under the root
	if scene != null:
		hosts.append_array(scene.get_children())
	for c: Node in hosts:
		if c is CanvasLayer and (c as CanvasLayer).visible and (c as CanvasLayer).layer < int(hand.get("layer")) and not Pick.is_own(c):
			_host_rects(c, out, 3)
	for r: Rect2 in Adapter.active().hud_obstacles(hand.view, get_tree()):
		if not (r in out):
			out.append(r)
	return out


func _host_rects(n: Node, out: Array[Rect2], deep: int) -> void:
	for c: Node in n.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible:
			continue
		var r := ctl.get_global_rect()
		if r.size.x <= 1.0 or r.size.y <= 1.0:
			continue
		if r.get_area() > size.x * size.y * 0.35:  # a layout node over the window: the HUD is its children
			if deep > 0:
				_host_rects(ctl, out, deep - 1)
		else:
			out.append(r)


## @handwave:sensor replay-readout — the strip's frame readout and what changed on this frame
func _fill_strip() -> void:
	var scrub: Scrub = hand.scrub
	_pill_look(_play, scrub.playing)
	_play.text = "Space Pause" if scrub.playing else "Space Play"
	_pill_look(_rec, scrub.rec)
	if scrub.count == 0:
		_strip_read.text = "no frames"
		_strip_badge.text = " "
		return
	var first := Scrub.FRAMES - scrub.count
	var phase := scrub.phase(scrub.at)
	var spikes := scrub.spike_count()
	_spike_prev.visible = spikes > 0
	_spike_next.visible = spikes > 0
	var read_text := "#%03d/%d  %+.2fs  x%.2f%s" % [first + scrub.at, Scrub.FRAMES - 1, scrub.offset_s(scrub.at), scrub.time_scale(scrub.at),
			"  %s" % phase if phase != "" else ""]
	var fp := scrub.perf_at(scrub.at)
	if not fp.is_empty():
		read_text += "  ·  %.1f ms" % float(fp.frame_ms)
		if int(fp.get("draws", 0)) > 0:
			read_text += "  %d draws" % int(fp.draws)
		if int(fp.get("nodes_added", 0)) > 0:
			read_text += "  +%d nodes" % int(fp.nodes_added)
		if spikes > 0:
			read_text += "  (%d spike%s)" % [spikes, "" if spikes == 1 else "s"]
	else:
		var ps := scrub.perf_summary(false)
		if not ps.is_empty():
			read_text += "  ·  p95 %.1f ms  peak %.1f ms%s" % [float(ps.p95_ms), float(ps.max_ms),
					" (%d spike%s)" % [int(ps.spikes), "" if int(ps.spikes) == 1 else "s"] if int(ps.spikes) > 0 else ""]
	_strip_read.text = read_text
	var badge := ""
	var slot: int = hand.scrub_slot()
	if slot >= 0 and scrub.has_actor(scrub.at, slot):
		var node := scrub.slot_node(slot)
		var state := scrub.state(scrub.at, slot)
		badge = "%s%s" % [Adapter.active().actor_label(node) if node != null else "actor", ": " + state if state != "" else ""]
	var bits := scrub.mark(scrub.at)
	if bits != 0:
		var who := scrub.slot_node(scrub.mark_slot[scrub.ring(scrub.at)])
		badge += "%schanged here: %s%s" % ["  ·  " if badge != "" else "", Scrub.mark_words(bits), " (%s)" % Adapter.active().actor_label(who) if who != null and slot < 0 else ""]
	if not fp.is_empty() and String(fp.get("site", "")) != "" and (float(fp.frame_ms) >= Scrub.WARN_MS or int(fp.get("nodes_added", 0)) > 0):
		badge += "%sspawned: %s" % ["  ·  " if badge != "" else "", String(fp.site)]
	_strip_badge.text = badge if badge != "" else "lock an actor to follow its state"
	_strip_badge.add_theme_color_override(&"font_color", mark_color(bits) if bits != 0 else (T.AMBER if not fp.is_empty() and float(fp.frame_ms) >= Scrub.WARN_MS else T.CYAN_DIM))
	_line.queue_redraw()


## @handwave:sensor matte-card — the loupe's words on the card
func _fill_matte(_t: Dictionary) -> void:
	## The loupe's words under the grid: texture, frame and state, sort, cut, draw order, and the verdict.
	var m: Dictionary = hand.matte
	_loupe.queue_redraw()
	var dim := _hex(T.MUTED)
	var cy := _hex(T.CYAN)
	var no_sprite: bool = not Matte.is_sprite(m.get("node")) and not Matte.is_sprite(_t.get("node"))  # a mesh, a light, a bare Control: no cutout to read
	if m.is_empty():
		_matte_text.text = "[color=#%s]%s[/color]" % [_hex(T.AMBER) if no_sprite else dim, Matte.HINT]
		return
	var lines: PackedStringArray = []
	if no_sprite:
		lines.append("[color=#%s]%s[/color]" % [_hex(T.AMBER), Matte.HINT])
	var size: Vector2i = m.get("size", Vector2i.ZERO)
	lines.append("[color=#%s]tex  [/color] %s%s" % [dim, _fit(String(m.get("path", "")).get_file() if String(m.get("path", "")).begins_with("res://") else String(m.get("path", "")), 30),
			" [color=#%s]%dx%d[/color]" % [dim, size.x, size.y] if size != Vector2i.ZERO else ""])
	var scrub: Scrub = hand.scrub
	var state := ""
	var slot: int = scrub.slot_of(m.get("node"))
	if slot >= 0 and scrub.count > 0:
		state = scrub.state(scrub.at if scrub.frozen else scrub.count - 1, slot)
	lines.append("[color=#%s]frame[/color] %d/%d%s%s" % [dim, int(m.frame) + 1, m.frames, "  [color=#%s]%s[/color]" % [cy, state] if state != "" else "",
			"  [color=#%s]#%d %+.2fs[/color]" % [_hex(T.AMBER), Scrub.FRAMES - scrub.count + scrub.at, scrub.offset_s(scrub.at)] if scrub.frozen else ""])
	var sort: Dictionary = m.sort
	if m.dim == "2d":
		lines.append("[color=#%s]sort [/color] layer %s · z_index %s" % [dim, sort.get("layer", 0), sort.z_index])
	elif m.dim == "3d":
		lines.append("[color=#%s]sort [/color] offset %.2f · priority %d · z_index -" % [dim, float(sort.sorting_offset), int(sort.render_priority)])
	lines.append("[color=#%s]cut  [/color] %s%s · %s · %s" % [dim, m.alpha_cut, " %.2f" % float(m.threshold) if float(m.threshold) >= 0.0 else "", m.billboard, m.filter])
	lines.append("[color=#%s]mat  [/color] %s" % [dim, _fit(String(m.material), 34)])
	var order: Array = m.get("order", [])
	lines.append("[color=#%s]draw [/color] [color=#%s]%d/%d[/color]%s" % [dim, cy, m.rank, m.of, "  " + _fit(" > ".join(order.slice(0, 4)), 30) if order.size() > 1 else "  (alone at this pixel)"])
	lines.append("[color=#%s]%s[/color]" % [_hex(T.MAGENTA) if int(m.get("fringe", 0)) > 0 or String(m.get("inverted", "")) != "" else _hex(T.IVORY), m.verdict])
	_matte_text.text = "\n".join(lines)


## @handwave:sensor light-card — the card's body for a target: provenance, transform, then the light meter's rows
func _fill_card(t: Dictionary, is_locked: bool) -> void:
	_idle.visible = t.is_empty()
	_body.visible = not t.is_empty()
	if t.is_empty():
		return
	var hit: Dictionary = t.hit
	var raw_node: Variant = t.get("node")
	var node: Node = raw_node if raw_node is Node else null
	var raw_sub: Variant = t.get("subject")
	var subject: Node = raw_sub if raw_sub is Node else null
	var src: Dictionary = t.src
	_badge.text = "LOCKED" if is_locked else "HOVER"
	if _badge_look != int(is_locked):
		_badge_look = int(is_locked)
		_badge.add_theme_stylebox_override(&"normal", box(T.CYAN_DARK, T.CYAN, 2, 8) if is_locked else box(Color(T.SLATE, 0.75), T.MUTED, 2, 8))
	_layer.visible = int(t.layer) > 0
	_layer.text = "Layer %d/%d" % [int(t.layer) + 1, t.of]
	if subject == null:
		_title.text = "Floor"
		_chip.text = String(hand.scene.get("place", ""))
		_prov.text = "[color=#%s]no node under the cursor: the walkable ground[/color]" % _hex(T.MUTED)
		_xform.text = "pos (%.2f, %.2f, %.2f)" % [hit.pos.x, hit.pos.y, hit.pos.z]
	else:
		var label := String(src.get("id", ""))
		if label == "":
			label = String(subject.name) if not String(subject.name).begins_with("@") else "(unnamed)"
		elif not String(subject.name).begins_with("@") and String(subject.name) != label and not String(subject.name).begins_with("Handwave_"):
			label = "%s (%s)" % [subject.name, label]
		if String(src.get("label", "")) != "":
			label = String(src.label)
		_title.text = "%s · %s" % [node.get_class(), label]
		_chip.text = String(src.get("cat", "?")) + (" · %s" % src.place if String(src.get("place", "")) != "" else "")
		_card.tooltip_text = String(src.get("asset", ""))
		var cy := _hex(T.CYAN)
		var dim := _hex(T.MUTED)
		var lines: PackedStringArray = []
		lines.append("[color=#%s]asset[/color] %s" % [dim, _fit(String(src.get("asset", "")).get_file(), 38)])
		if src.has("at"):
			lines.append("[color=#%s]at   [/color] [color=#%s]%s[/color]" % [dim, cy, _fit(String(src.at), 38)])
			lines.append("[color=#%s]fn   [/color] [color=#%s]%s[/color]" % [dim, cy, src.get("fn", "")])
		elif subject.scene_file_path != "" or subject.owner != null:  # a node of a .tscn: its scene is where it was made
			lines.append("[color=#%s]at    from scene (.tscn)[/color]" % dim)
		else:
			lines.append("[color=#%s]at   [/color] [color=#%s]untagged[/color] (built before the capture, or by no script line)" % [dim, _hex(T.AMBER)])
		lines.append("[color=#%s]key  [/color] [color=#%s]%s[/color]" % [dim, cy, _fit(String(t.key), 38)])
		if hit.has("index"):
			lines.append("[color=#%s]batch[/color] %d/%d%s" % [dim, hit.index, hit.of, "  (%s)" % hit.note if hit.has("note") else ""])
		if hand.patch.is_patched(hand.scene.key, t.key) or String(t.key).begins_with("add:"):
			lines.append("[color=#%s]patched[/color] in handwave_patch.json" % _hex(T.AMBER))
			lines.append("[color=#%s]Permanent scope:[/color]\n  %s" % [dim, "\n  ".join(_wrap(hand.promote_scope(t), 42))])  ## @handwave:ui-slot card-scope — the card's "Permanent scope" line under "patched": what a promotion of this node's edits changes for good (HandwaveOverlay.promote_scope)
		_prov.text = "\n".join(lines)
		var v: Dictionary = hand._values(t)
		var pos: Vector3 = v.pos
		var rot: Vector3 = v.rot
		var sc: Vector3 = v.scale
		if subject is CanvasItem:
			_xform.text = "pos (%.1f, %.1f) px  rot %.0f°\nscl (%.2f, %.2f)" % [pos.x, pos.y, rot.y, sc.x, sc.y]
		else:
			_xform.text = "pos (%.2f, %.2f, %.2f)  rot %.0f°\nscl (%.2f, %.2f, %.2f)" % [pos.x, pos.y, pos.z, rot.y, sc.x, sc.y, sc.z]
		if hand.adapter.is_blocker(subject, hand.view.get("host")) and hand.patch.is_patched(hand.scene.key, t.key):  # the game's own walk blockers are built once
			_xform.text += "\n[color=#%s]walk blocker unchanged[/color]" % _hex(T.AMBER)
	_fill_overlap(subject)
	_matte_col.visible = hand.matte_on
	_meter_col.visible = not hand.matte_on
	if hand.matte_on:
		_fill_matte(t)
		return
	_reading = t.get("reading", {})
	if _reading.is_empty():
		_meter_col.visible = false
		return
	var raw_at: Variant = _reading.at
	if raw_at is Vector2:
		var at2 := raw_at as Vector2
		_meter_head.text = "LIGHT2D @ (%.0f, %.0f) canvas" % [at2.x, at2.y]
	else:
		var at := raw_at as Vector3
		_meter_head.text = "LIGHT @ (%.2f, %.2f, %.2f) %s%s" % [at.x, at.y, at.z, String(_reading.get("tag", "")),
				"" if bool(_reading.get("shadows", true)) else " · no shadow test: click"]
	_total.text = "%.2f" % _reading.total
	_verdict.text = _reading.verdict
	_meter_more.visible = meter_open or hand.light_on
	_meter_pill.text = "Light: %.2f %s %s" % [_reading.total, _reading.verdict, "▾" if _meter_more.visible else "▸"]
	_meter_pill.add_theme_color_override(&"font_color", verdict_color(_reading.verdict))
	if _verdict_look != String(_reading.verdict):
		_verdict_look = String(_reading.verdict)
		_verdict.add_theme_stylebox_override(&"normal", verdict_box(_reading.verdict))
		_verdict.add_theme_color_override(&"font_color", verdict_color(_reading.verdict))
	_meter_bar.queue_redraw()
	var rows: PackedStringArray = []
	var lights: Array = _reading.lights
	for i in mini(lights.size(), ROWS):
		var row: Dictionary = lights[i]
		if row.has("ndl"):
			var far := "   sun" if row.type == "directional" else "%5.2fm" % minf(row.distance, 99.0)
			rows.append("%s %s att %s N·L %s [color=#%s]%s[/color] %.2f" % [_clip(String(row.name), 11).rpad(11), far,
					_frac(row.attenuation, false), _frac(row.ndl, true), _hex(verdict_color(row.state)), _short(row.state).rpad(6), row.contribution])
		else:
			var far2 := "  dir2d" if row.type == "directional" else "%4.0fpx" % minf(row.distance, 9999.0)
			rows.append("%s %s att %s %-3s [color=#%s]%s[/color] %.2f" % [_clip(String(row.name), 11).rpad(11), far2,
					_frac(row.attenuation, false), String(row.get("blend", "add")), _hex(verdict_color(row.state)), _short(row.state).rpad(6), row.contribution])
	if lights.size() > ROWS:
		rows.append("[color=#%s]… %d more[/color]" % [_hex(T.MUTED), lights.size() - ROWS])
	rows.append("[color=#%s]ambient %.2f[/color]" % [_hex(T.MUTED), _reading.ambient])
	_rows.text = "\n".join(rows)
	_sum.text = String(_reading.summary) + ("\n" + String(_reading.warning) if String(_reading.warning) != "" else "")


static func _frac(v: float, signed: bool) -> String:
	## .44, +.83, -.13, 1.0: a share in 3 or 4 characters.
	var mark := ("+" if v >= 0.0 else "-") if signed else ""
	var mag := absf(v)
	return mark + (("%.2f" % mag).trim_prefix("0") if mag < 0.995 else "%.1f" % mag)


static func _short(state: String) -> String:
	return {"OUT OF RANGE": "RANGE", "OUT OF CONE": "CONE", "SHADOWED": "SHADOW", "BACKLIT": "BACK"}.get(state, state)


static func _fit(words: String, most: int) -> String:
	return words if words.length() <= most else "…" + words.right(most - 1)


static func _wrap(words: String, most: int) -> PackedStringArray:
	## Words as lines of `most` characters at most (a longer word has a line of its own).
	var lines: PackedStringArray = []
	var line := ""
	for word: String in words.split(" ", false):
		if line != "" and line.length() + 1 + word.length() > most:
			lines.append(line)
			line = ""
		line += ("" if line == "" else " ") + word
	if line != "":
		lines.append(line)
	return lines


static func hand_merge(base: Dictionary, more: Dictionary) -> Dictionary:
	## `base` with `more` on top (a check's and a demo's entries).
	base.merge(more, true)
	return base


static func _clip(words: String, most: int) -> String:
	## A name cut on the right: FrontTable…
	return words if words.length() <= most else words.left(most - 1) + "…"


## @handwave:sensor overlap-card — Layer V's lines on the card
func _fill_overlap(subject: Node) -> void:
	## Layer V's reading for the card's node: each overlap with its partner and depth, else the nearest squeeze.
	_over.visible = false
	if not hand.overlap_on or not (subject is Node3D):
		return
	var lines: PackedStringArray = []
	var mine: Array[Dictionary] = Overlap.of_node(hand.faults, subject)
	for f: Dictionary in mine.slice(0, 3):
		lines.append("[color=#%s]%s[/color]" % [_hex(T.RED if f.kind == Overlap.SOLID_ON_SOLID else T.AMBER), _clip(Overlap.words(f), 46)])
	if mine.size() > 3:
		lines.append("[color=#%s]… %d more[/color]" % [_hex(T.MUTED), mine.size() - 3])
	if not mine.is_empty():
		var push: Vector2 = (mine[0] as Dictionary).mtv
		lines.append("[color=#%s]clear by (%+.2f, %+.2f) m in x, z[/color]" % [_hex(T.MUTED), push.x, push.y])
	elif hand.lints.any(func(f: Dictionary) -> bool: return (f.a as Dictionary).get("node") == subject):
		for f: Dictionary in hand.lints:
			if (f.a as Dictionary).get("node") == subject:
				lines.append("[color=#%s]%s · G drops it[/color]" % [_hex(T.MAGENTA), _clip(Overlap.words(f), 40)])
	else:
		var gap: Dictionary = Overlap.nearest_gap(hand.volumes, subject)
		if not gap.is_empty() and float(gap.gap) < Overlap.LANE:
			lines.append("[color=#%s]GAP: %d cm to %s (a lane needs %d)[/color]" % [_hex(T.AMBER), roundi(float(gap.gap) * 100.0), _fit(String(gap.name), 18), roundi(Overlap.LANE * 100.0)])
		else:
			lines.append("[color=#%s]no overlap (bounds check: visual boxes)[/color]" % _hex(T.GREEN))
	_over.text = "\n".join(lines)
	_over.visible = true


func _draw_meter() -> void:
	var w := _meter_bar.size.x
	var h := _meter_bar.size.y
	_meter_bar.draw_rect(Rect2(0, 0, w, h), Color(T.SLATE, 0.9))
	if _reading.is_empty():
		return
	var share := clampf(float(_reading.total) / Meter.BAR_MAX, 0.0, 1.0)
	_meter_bar.draw_rect(Rect2(0, 0, w * share, h), verdict_color(_reading.verdict))
	var tick: float = w * hand.weak / Meter.BAR_MAX
	_meter_bar.draw_line(Vector2(tick, -2), Vector2(tick, h + 2), T.IVORY, 1.0)


func _fill_drawer() -> void:
	if not drawer_open:
		return
	var counts: Vector2i = hand.pins.counts()
	_drawer_title.text = "Open (%d)" % (counts.x if pin_filter == 0 else hand.pins.pins.filter(func(pin: Dictionary) -> bool:
			return not Pins.is_done(pin) and Pins.is_agent(pin) == (pin_filter == 2)).size())
	_done_pill.text = "%s Done (%d)" % ["Hide" if show_done else "Show", counts.y]
	_pill_look(_done_pill, show_done)
	_clear_pill.text = "Archive Done (%d)" % counts.y
	_clear_pill.visible = counts.y > 0
	for i in _filter_pills.size():
		_pill_look(_filter_pills[i], pin_filter == i)
	var here: Array = hand.pins.here(hand.scene) if not hand.scene.is_empty() else []
	var sig := str([hand.pins.changes, hand.pins.pins.size(), hand._pin_focus, hand.scene.get("key"), hand.scene.get("room"), hand.view.get("cam") != null, show_done, pin_filter])
	if sig == _drawer_sig:
		return
	_drawer_sig = sig
	var qa_open: int = hand.pins.pins.filter(func(pin: Dictionary) -> bool: return Pins.is_agent(pin) and not Pins.is_done(pin)).size()
	_filter_pills[2].text = "%s (%d)" % [PIN_FILTERS[2], qa_open]
	_filter_pills[2].visible = qa_open > 0 or pin_filter == 2  # quiet: no agent's finding, no pill
	var packs: Dictionary = Pins.export_summary(hand.pins.dir)
	_export_words.text = Pins.summary_words(packs)
	_enable(_export_pill, int(packs.pins) > 0 or int(packs.edits) > 0 or int(packs.get("todos", 0)) > 0)
	for c: Node in _drawer_rows.get_children():
		_drawer_rows.remove_child(c)  # out of the layout now: a freed row would still hold its height for a frame
		c.queue_free()
	var newest: Array = hand.pins.pins.filter(pin_listed)
	newest.reverse()
	for pin: Dictionary in newest:
		var done: bool = Pins.is_done(pin)
		var qa: bool = Pins.is_agent(pin)
		var words := "#%d " % pin.id
		for tag: String in pin.get("tags", []):
			if not (qa and tag == Pins.QA_TAG):  # the row's [QA] badge says it
				words += "[%s] " % tag
		words += String(pin.get("note", ""))
		if String(pin.get("note", "")) == "" and str(pin.get("kind", "")) == "moment":  # a moment nobody wrote on yet: when it was
			words += "Moment · " + String(pin.get("time", "")).get_slice("T", 1)
		if done and String(pin.get("reply", "")) != "":
			words += "  ↳ " + String(pin.reply)
		if String(pin.get("ticket", "")) != "":
			words += "  ⚑ " + String(pin.ticket)
		var row := _pill(words, hand.select_pin.bind(int(pin.id)), "%s · %s · click, then [B] files it" % [(pin.get("scene", {}) as Dictionary).get("place", ""), pin.get("note", "")])
		var badge: Label = null
		if qa:  ## @handwave:ui-slot qa-badge — on an agent's pin's row: [QA] in its severity's colour (info cyan, warn amber, blocker red), with the severity's word when it is not info; the tip says who pinned it
			row.tooltip_text = "QA pin by %s · %s · %s%s" % [str(pin.get("by", "an agent")), Pins.severity(pin), pin.get("note", ""), "" if pin_marked(pin) else " · click: show its disc on the world"]
			badge = _text("[QA]" if Pins.severity(pin) == "info" else "[QA] " + Pins.severity(pin), severity_color(pin), true, 10)
			badge.tooltip_text = row.tooltip_text
			badge.mouse_filter = Control.MOUSE_FILTER_STOP
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.clip_text = true
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.custom_minimum_size = Vector2(304 - BUG_W - 4 * ICON_W - (badge.get_minimum_size().x + 2.0 if badge != null else 0.0), 28)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var flat := StyleBoxEmpty.new()
		flat.content_margin_left = 6
		flat.content_margin_right = 12  # a long reply ends in an ellipsis, clear of the drawer's border
		row.add_theme_stylebox_override(&"hover", flat)
		row.add_theme_stylebox_override(&"pressed", flat)
		row.add_theme_stylebox_override(&"normal", box(T.CYAN_DARK, T.CYAN, 3, 4) if int(pin.id) == hand._pin_focus else flat)
		row.add_theme_color_override(&"font_color", T.MUTED if done else T.IVORY)
		row.modulate.a = 0.5 if done else (1.0 if pin in here else 0.75)
		var line := HBoxContainer.new()  ## @handwave:ui-slot drawer-row — a pin's row: its note (click chooses it), then its pills: the tick (resolve), the target (the StageCam looks at it), the star (Save as View, on a pin with a 3D camera), the pencil (edit the note), the cross (delete), Bug (file it)
		line.add_theme_constant_override(&"separation", 2)
		if badge != null:
			badge.modulate.a = row.modulate.a
			line.add_child(badge)
		line.add_child(row)
		if hand.view.get("cam") != null and pin in here and Beacon.can_guide(pin):
			var guide := _guide_pill({"pin": int(pin.id)})
			row.custom_minimum_size.x -= guide.get_combined_minimum_size().x + 2.0
			line.add_child(guide)
		var acts: Array = [["✓", hand.resolve_pin, "Resolve this pin: it leaves the world and this list · Ctrl+Z opens it again"],
				["⌖", hand.frame_pin, "Look at this pin: the StageCam flies to it"]]
		if pin_has_camera(pin):  ## @handwave:ui-slot pin-save-view — a pin row's star (a pin with a 3D camera): Save as View, so a good playtest angle becomes a saved view of its scene
			acts.append(["☆", hand.save_pin_as_view, "Save as View: this pin's camera becomes a saved view of its scene (Alt+1–9, Capture All)"])
		acts.append_array([["✎", hand.edit_pin, "Edit this pin's note"], ["×", hand.delete_pin, "Delete this pin · Ctrl+Z puts it back"]])
		row.custom_minimum_size.x -= ICON_W if pin_has_camera(pin) else 0.0
		for act: Array in acts:
			var icon := _pill(act[0], (act[1] as Callable).bind(int(pin.id)), act[2])
			icon.custom_minimum_size = Vector2(ICON_W - 2, 22)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon.modulate.a = row.modulate.a
			if act[0] == "✓" and done:
				_enable(icon, false)
			line.add_child(icon)
		var bug := _pill("Bug", hand.file_issue.bind(int(pin.id)), "File this pin as an issue: " + ISSUE_TIP)
		bug.custom_minimum_size = Vector2(BUG_W - 2, 22)
		bug.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bug.modulate.a = row.modulate.a
		line.add_child(bug)
		_drawer_rows.add_child(line)
	_drawer_scroll.custom_minimum_size.y = minf(newest.size(), 5) * 28.0


static func pin_has_camera(pin: Dictionary) -> bool:
	## A pin that can be a saved view: it has a 3D camera's place.
	var cam: Variant = pin.get("camera")
	return cam is Dictionary and (cam as Dictionary).get("position") is Array


func _fill_prop_angles(angles: Array) -> void:
	for c: Node in _prop_angles.get_children():
		_prop_angles.remove_child(c)
		c.queue_free()
	_prop_angles.visible = not angles.is_empty()
	if angles.is_empty():
		return
	_prop_angles.add_child(_text("Angles:", T.MUTED, false, 11))
	for i: int in angles.size():
		var b: Dictionary = angles[i]
		var bid := String(b.get("id", ""))
		var pill := _pill("[%d]" % (i + 1), hand.view_bookmark.bind(bid), "%s: fly StageCam there%s (variants stay: A | B | C, [ ])" % [String(b.get("name", bid)), " · Alt+%d" % (i + 1) if i < 9 else ""])
		_pill_look(pill, bid == String(hand.active_bookmark))
		_prop_angles.add_child(pill)


func _fill_todo() -> void:
	if hand.checklist == null:
		return
	var c: Dictionary = hand.checklist.counts()
	var heading := String(hand.checklist.title) if String(hand.checklist.title) != "" else "Playtest Todo"
	_todo_title.text = heading
	_todo_title.tooltip_text = heading + (" · by %s" % hand.checklist.by if String(hand.checklist.by) != "" else "")
	_todo_count.text = "%d/%d%s" % [int(c.done), int(c.total), " · %d fail" % int(c.failed) if int(c.failed) > 0 else ""]
	_todo_count.add_theme_color_override(&"font_color", T.RED if int(c.failed) > 0 else (T.GREEN if int(c.pending) == 0 and int(c.total) > 0 else T.MUTED))
	_pill_look(_todo_pin_pill, todo_pinned)
	var cur_scene := String(hand.scene.get("key", ""))
	var sig := str([hand.checklist.changes, cur_scene, todo_pinned, hand.view.get("cam") != null])
	if sig == _todo_sig:
		return
	_todo_sig = sig
	for child: Node in _todo_rows.get_children():
		_todo_rows.remove_child(child)
		child.queue_free()
	for it: Dictionary in hand.checklist.items:
		var id := String(it.get("id", ""))
		var st := String(it.get("status", "pending"))
		var text := String(it.get("text", ""))
		var item_scene := String(it.get("scene", ""))
		var fail_pin := int(it.get("fail_pin", 0)) if it.get("fail_pin") != null else 0
		var ref_pin := int(it.get("pin", 0)) if it.get("pin") != null else 0
		var target := String(it.get("target", ""))
		var note := String(it.get("note", ""))
		var line := HBoxContainer.new()
		line.add_theme_constant_override(&"separation", 3)
		var mark_str := {"passed": "✓", "failed": "✗", "skipped": "–"}.get(st, "○")
		var mark_col: Color = {"passed": T.GREEN, "failed": T.RED, "skipped": T.MUTED}.get(st, T.CYAN)
		var mark := _text(mark_str, mark_col, true, 12)
		mark.custom_minimum_size.x = 14
		line.add_child(mark)
		var words := text
		if item_scene != "" and item_scene != cur_scene:
			words = "[%s] %s" % [item_scene, words]
		var tip := "%s · %s\n%s" % [id, st, text]
		if item_scene != "":
			tip += "\nscene: " + item_scene
		if target != "":
			tip += "\ntarget: " + target
		if note != "":
			tip += "\nnote: " + note
		if fail_pin > 0:
			tip += "\nfailed pin: #%d" % fail_pin
		var label := _text(words, T.GREEN if st == "passed" else (T.RED if st == "failed" else (T.MUTED if st == "skipped" else T.IVORY)), false, 12)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.tooltip_text = tip
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		if st == "passed" or st == "skipped":
			label.modulate.a = 0.72
		line.add_child(label)
		if fail_pin > 0:
			var fp := _pill("#%d" % fail_pin, hand.frame_pin.bind(fail_pin), "Jump to failed pin #%d" % fail_pin)
			fp.custom_minimum_size = Vector2(30, 22)
			fp.add_theme_color_override(&"font_color", T.RED)
			line.add_child(fp)
		if ref_pin > 0 or target != "":
			var loc := _pill("⌖", hand.locate_todo.bind(id), "Look at %s" % ("pin #%d" % ref_pin if ref_pin > 0 else target))
			loc.custom_minimum_size = Vector2(ICON_W - 2, 22)
			line.add_child(loc)
			if st == "pending" and item_scene in ["", cur_scene] and hand.view.get("cam") != null:
				line.add_child(_guide_pill({"checklist": id}))
		var ok_btn := _pill("✓", hand.check_todo.bind(id, "passed"), "Pass (click again to reset to pending)")
		ok_btn.custom_minimum_size = Vector2(ICON_W - 2, 22)
		_pill_look(ok_btn, st == "passed")
		line.add_child(ok_btn)
		var fail_btn := _pill("✗", hand.fail_todo.bind(id), "Fail and pin a frame/note (click again on a failed item to reset)")
		fail_btn.custom_minimum_size = Vector2(ICON_W - 2, 22)
		if st == "failed":
			_danger_look(fail_btn, true)
		else:
			_delete_look(fail_btn)
		line.add_child(fail_btn)
		var skip_btn := _pill("–", hand.check_todo.bind(id, "skipped"), "Skip (click again to reset to pending)")
		skip_btn.custom_minimum_size = Vector2(ICON_W - 2, 22)
		_pill_look(skip_btn, st == "skipped")
		line.add_child(skip_btn)
		_todo_rows.add_child(line)


func _sync_ask_pill(b: Button, with_key: bool) -> void:
	var live: bool = hand.inbox != null and hand.inbox.agent_live
	var working: bool = live and String(hand.inbox.agent_status) == "working"
	var unread: int = int(hand.inbox.unread) if hand.inbox != null else 0
	var dot := "● " if live else "○ "
	var base := "F6 Ask" if with_key else "Ask"
	b.text = "%s%s%s" % [dot, base, " (%d)" % unread if unread > 0 else ""]
	_pill_look(b, ask_open or unread > 0)
	b.add_theme_color_override(&"font_color", T.GOLD if working else (T.GREEN if live else T.IVORY))
	b.tooltip_text = "%s · F6 opens Ask" % (hand.inbox.presence_label() if hand.inbox != null else "No agent")


func _fill_ask() -> void:
	if hand.inbox == null:
		return
	var sig := str([hand.inbox.changes, todo_pinned, hand.inbox.presence_label(), hand.inbox.agent_status, hand.tracking,
			hand.scene.get("key"), hand.view.get("cam") != null])
	if sig == _ask_sig:
		return
	_ask_sig = sig
	var live: bool = hand.inbox.agent_live
	var working: bool = live and String(hand.inbox.agent_status) == "working"
	_ask_status.text = ("%s %s" % ["●" if live else "○", hand.inbox.presence_label()])
	_ask_status.add_theme_color_override(&"font_color", T.GOLD if working else (T.GREEN if live else T.MUTED))
	_ask_status.tooltip_text = "Run `handwave.py listen` in your terminal to connect an agent" if not live else hand.inbox.presence_label()
	_pill_look(_ask_pin_pill, todo_pinned)
	_track_pill.text = "Stop tracking" if hand.tracking else "Live Track"
	_pill_look(_track_pill, hand.tracking)
	for child: Node in _ask_rows.get_children():
		_ask_rows.remove_child(child)
		child.queue_free()
	var msgs: Array = hand.inbox.messages
	if msgs.is_empty():
		var hint := _text("Point at anything and press F6 to ask an agent. Context chips below attach automatically.", T.MUTED, false, 11)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_ask_rows.add_child(hint)
		return
	var start := maxi(0, msgs.size() - 12)
	for i: int in range(start, msgs.size()):
		var m: Dictionary = msgs[i]
		var is_agent := String(m.get("from", "")) == "agent"
		var row := VBoxContainer.new()
		row.add_theme_constant_override(&"separation", 1)
		var who := String(m.get("by", "agent")) if is_agent else "You"
		var line := _text("%s: %s" % [who, String(m.get("text", ""))], T.CYAN if is_agent else T.IVORY, false, 11)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(line)
		var refs := HFlowContainer.new()
		refs.add_theme_constant_override(&"h_separation", 4)
		var has_refs := false
		if m.has("pin") and m.pin != null and int(m.pin) > 0:
			var pid := int(m.pin)
			var pbtn := _pill("Pin #%d" % pid, func() -> void: hand.select_pin(pid), "Jump to pin #%d" % pid)
			refs.add_child(pbtn)
			has_refs = true
		if String(m.get("target", "")) != "":
			var tk := String(m.target)
			var tbtn := _pill("⌖ " + _clip(hand._short_patch_label(tk), 16), func() -> void: hand.locate(tk), "Locate %s" % tk)
			refs.add_child(tbtn)
			has_refs = true
		if String(m.get("proposal", "")) != "":
			var prid := String(m.proposal)
			var prbtn := _pill("Proposal " + prid, func() -> void:
				if not hand.tools and not hand.playtest_proposal:
					hand.toggle_playtest_proposal(), "View proposal " + prid)
			refs.add_child(prbtn)
			has_refs = true
		if is_agent and hand.view.get("cam") != null and m.get("scene", "") in ["", hand.scene.get("key")]:
			if m.get("pin") or m.get("target") or m.get("checklist"):
				refs.add_child(_guide_pill(m))
				has_refs = true
		if has_refs:
			row.add_child(refs)
		_ask_rows.add_child(row)


## @handwave:sensor agent-active — true while an agent is listening (agent_state.json is live) or the chat holds messages: controls that only an agent answers (a view's Ask, Unattended) show then and are hidden otherwise. F6 still opens Ask at any time
func agent_active() -> bool:
	return hand.inbox != null and hand.inbox.has_activity()


func _fill_bookmarks() -> void:
	if hand.bookmarks == null:
		return
	var scene_key := String(hand.scene.get("key", ""))
	var here: Array = hand.bookmarks.for_scene(hand.scene)
	var stale: Array = hand.stale_views()
	var cfg: Dictionary = hand.bookmarks.config()
	var agent := agent_active()
	var sig := "%d|%s|%s|%d|%d|%s|%d|%d|%s|%s" % [hand.bookmarks.changes, scene_key, hand.active_bookmark, here.size(), stale.size(), str(cfg),
			hand.bookmarks.shots.size(), int(hand._pending_capture.get("rev", 0)), agent, hand.bookmarks.request.is_empty()]
	if sig == _bm_sig:
		return
	_bm_sig = sig
	(_bm_auto_pills["unattended"] as Button).visible = agent or bool(cfg.get("unattended", false)) or not hand.bookmarks.request.is_empty()
	_bm_title.text = "Camera Views · %s" % (_clip(scene_key, 20) if scene_key != "" else "Scene")
	_bm_prev.visible = here.size() >= 2
	_bm_next.visible = here.size() >= 2
	_enable(_bm_capture_pill, not hand._capturing_bookmarks)
	_bm_capture_pill.text = "Capture All ↻ %d" % stale.size() if not stale.is_empty() and not here.is_empty() else "Capture All"
	if not stale.is_empty() and not here.is_empty():
		_bm_capture_pill.add_theme_color_override(&"font_color", T.AMBER)
	else:
		_bm_capture_pill.remove_theme_color_override(&"font_color")
	_pill_look(_bm_frame_pill, here.is_empty())
	for key: String in _bm_auto_pills:
		_pill_look(_bm_auto_pills[key], bool(cfg.get(key if key == "unattended" else "on_" + key, false)))
	var n_shots: int = hand.bookmarks.shots.size()
	_bm_auto_words.text = ("%d shot%s · events" % [n_shots, "" if n_shots == 1 else "s"]) if n_shots > 0 else ""
	for child: Node in _bm_rows.get_children():
		_bm_rows.remove_child(child)
		child.queue_free()
	if here.is_empty():
		var empty := _text("No views saved in this scene yet. Auto-frame makes four from the room (Entry, Wide, Hero Light, Darkest Spot), or fly to a hero angle and click + Save View (Alt+B).", T.MUTED, false, 11)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bm_rows.add_child(empty)
		return
	for i in here.size():
		var bm: Dictionary = here[i]
		var bid := String(bm.get("id", ""))
		var bname := String(bm.get("name", bid))
		var is_active: bool = bid == String(hand.active_bookmark)
		var outer := VBoxContainer.new()
		outer.add_theme_constant_override(&"separation", 1)
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 3)
		var tag := "[%d] " % (i + 1) if i < 9 else "• "
		var jump := _pill(tag + _clip(bname, 22), hand.view_bookmark.bind(bid),
				"Jump StageCam to %s%s" % [bname, " (Alt+%d)" % (i + 1) if i < 9 else ""])
		jump.alignment = HORIZONTAL_ALIGNMENT_LEFT
		jump.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pill_look(jump, is_active)
		row.add_child(jump)
		row.add_child(_pill("↻", hand.update_bookmark.bind(bid), "Overwrite this view's camera pose with your current camera"))
		row.add_child(_pill("Snap", func() -> void: hand.capture_bookmarks(scene_key, bid), "Capture HUD-less PNG and center light reading for this view"))
		if agent:  # with no agent listening a question about the view has no one to answer it
			row.add_child(_pill("Ask", hand.ask_about_bookmark.bind(bid), "Open F6 Ask attached to this camera angle"))
		row.add_child(_pill("×", hand.delete_bookmark.bind(bid), "Delete saved view %s" % bname))
		outer.add_child(row)
		var sub_parts: PackedStringArray = []
		var cap: Variant = bm.get("capture")
		var sub_color := T.MUTED
		if Bookmarks.is_stale(bm, int(hand.patch.doc.get("rev", 0))):
			sub_parts.append("↻ " + ("edited since capture" if cap is Dictionary else "not captured"))
		if cap is Dictionary:
			var ts := String((cap as Dictionary).get("captured_at", ""))
			var clock := ts.get_slice("T", 1).trim_suffix("Z").substr(0, 5) if "T" in ts else ts
			sub_parts.append("✓ " + (clock if clock != "" else "captured"))
			var l: Variant = (cap as Dictionary).get("light")
			if l is Dictionary and (l as Dictionary).has("total"):
				var verd := String((l as Dictionary).get("verdict", ""))
				sub_parts.append("light %.2f %s" % [float((l as Dictionary).total), verd])
				sub_color = verdict_color(verd.to_upper())
		var note := String(bm.get("note", "")).strip_edges()
		if note != "":
			sub_parts.append(_clip(note, 34))
		if not sub_parts.is_empty():
			var sub := _text("   " + " · ".join(sub_parts), sub_color, false, 10)
			sub.clip_text = true
			sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			outer.add_child(sub)
		_bm_rows.add_child(outer)


func _fill_todo_peek() -> void:
	var cl_ch := int(hand.checklist.changes) if hand.checklist != null else 0
	var ib_ch := int(hand.inbox.changes) if hand.inbox != null else 0
	var pcount: int = hand.pending_proposal_count()
	var sig := "%d|%d|%d" % [cl_ch, ib_ch, pcount]
	if sig == _todo_peek_sig:
		return
	_todo_peek_sig = sig
	for child: Node in _todo_peek_col.get_children():
		_todo_peek_col.remove_child(child)
		child.queue_free()
	if hand.inbox != null and hand.inbox.has_activity():
		var live: bool = hand.inbox.agent_live
		var working: bool = live and String(hand.inbox.agent_status) == "working"
		var dot := "● " if live else "○ "
		_todo_peek_col.add_child(_text("%s%s  (F6)" % [dot, _clip(hand.inbox.presence_label(), 28)], T.GOLD if working else (T.GREEN if live else T.MUTED), false, 11))
		var rep: Dictionary = hand.inbox.latest_reply()
		if not rep.is_empty():
			_todo_peek_col.add_child(_text("↳ " + _clip(String(rep.get("text", "")), 42), T.CYAN, false, 11))
	if pcount > 0:
		_todo_peek_col.add_child(_text("✦ %d proposal%s ready  (F2)" % [pcount, "" if pcount == 1 else "s"], T.GOLD, false, 11))
	if hand.checklist == null or hand.checklist.items.is_empty():
		return
	var c: Dictionary = hand.checklist.counts()
	var title_words := String(hand.checklist.title) if String(hand.checklist.title) != "" else "Playtest Todo"
	var head := _text("%s  ·  %d/%d  (F2)" % [_clip(title_words, 24), int(c.done), int(c.total)], T.CYAN, false, 11)
	_todo_peek_col.add_child(head)
	var shown := 0
	var ordered: Array = []
	for it: Dictionary in hand.checklist.items:
		if String(it.get("status", "pending")) == "pending":
			ordered.append(it)
	for it: Dictionary in hand.checklist.items:
		if String(it.get("status", "pending")) == "failed":
			ordered.append(it)
	if ordered.is_empty():
		_todo_peek_col.add_child(_text("✓ All %d checks done" % int(c.total), T.GREEN, false, 11))
		return
	for it: Dictionary in ordered.slice(0, 5):
		var st := String(it.get("status", "pending"))
		var prefix := "✗ " if st == "failed" else "○ "
		var line := _text(prefix + _clip(String(it.get("text", "")), 42), T.RED if st == "failed" else T.IVORY, false, 11)
		_todo_peek_col.add_child(line)
		shown += 1
	if ordered.size() > shown:
		_todo_peek_col.add_child(_text("… +%d more" % (ordered.size() - shown), T.MUTED, false, 10))


# --- The world-anchored line work

## @handwave:ui-slot world-lines — what is drawn over the world: footprints, light lines and rings, wire boxes, the locked node's handles, the ghost's badge, pin discs
func _draw() -> void:
	var view: Dictionary = hand.view
	if hand.tracking and not hand.scrub.frozen:
		_draw_tracking()
	if view.get("viewport") == null:
		return
	var handles: bool = hand.open and hand._movable(hand.locked) and not hand.scrub.frozen and not hand.carrying()  # carried: the stand-in is the node
	var work: bool = hand.open and (hand.hands_on() or hand.mode == 2)  # Compact Playtest draws the pins, and Pin object's hover box
	if view.get("cam") == null:
		if work:
			if hand.wiring():
				_draw_wire_2d()
			if not hand.hover.is_empty() and (hand.hover.hit as Dictionary).has("rect") and (hand.locked.is_empty() or hand.hover.get("subject") != hand.locked.get("subject")):
				draw_rect(hand.hover.hit.rect, Color(T.CYAN, 0.7), false, 1.5)
			if not hand.locked.is_empty() and (hand.locked.hit as Dictionary).has("rect"):
				draw_rect(hand.locked.hit.rect, Color(T.AMBER, 0.95), false, 2.0)
			if handles and hand.gizmo.flat:
				hand.gizmo.draw2(self, _font)
		return
	if work:
		if hand.overlap_on:
			_draw_overlaps(view)
		_draw_lights(view)
		if not hand.hover.is_empty() and hand.hover.has("box") and (hand.hover.box as AABB).get_longest_axis_size() < 6.0 \
				and (hand.locked.is_empty() or hand.hover.get("subject") != hand.locked.get("subject")):  # no box round a whole floor or wall
			Gizmo.draw_box(self, view, hand.hover.box, Color(T.CYAN, 0.55), 1.5)
		if not hand.locked.is_empty() and hand.locked.has("box") and not hand.carrying():
			Gizmo.draw_box(self, view, hand.locked.box, Color(T.AMBER, 0.95), 2.0)
		var t: Dictionary = hand.locked if not hand.locked.is_empty() else hand.hover
		if not t.is_empty() and t.has("reading") and not hand.wiring():  # in [4] Wire the lines over the world are wires, not light
			_draw_reading(view, t.reading)
		var lamp := hand.locked.get("pair") as Light3D if not hand.locked.is_empty() else null
		if lamp != null and is_instance_valid(lamp) and hand.locked.has("box"):  # the light that moves with this lamp
			var from: Vector3 = (hand.locked.box as AABB).get_center()
			Gizmo.draw_segment(self, view, from, lamp.global_position, Color(T.CYAN, 0.75), 1.5, 5.0)
			if not Gizmo.behind(view, lamp.global_position):
				draw_string(_font, Pick.to_screen(view, lamp.global_position) + Vector2(10.0, -8.0), "Paired: %s · Alt: prop only" % Meter.light_name(lamp), HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
						Color(T.CYAN, 0.9))
		if hand.wiring():
			_draw_wire(view)
		elif not hand.locked.is_empty() and is_instance_valid(hand.locked.get("subject")) and hand.locked.subject is Node3D:
			_draw_wire_of(view, Zones.describe(hand.locked.subject), hand.behaviors(), 1.0)  # a wired node locked in Select: its own wire
		if handles and not hand.gizmo.flat:
			hand.gizmo.draw(self, view, _font)
		if hand.picking_target != "":
			_draw_pick(view)
		if not hand._pulse.is_empty():
			_draw_pulse(view)
		if not hand.ghost.is_empty():
			_draw_ghost()
		if hand.measuring and not hand.measure.is_empty():
			_draw_measure(view)
	if hand.open and not hand.proposal.is_empty():
		_draw_proposal(view)
	if hand.open or not hand._pin_draft.is_empty():
		_draw_pins(view)
	if hand.beacon != null and not hand.scrub.frozen:
		_draw_beacon(view)


## @handwave:ui-slot tracking-status — the player sees which coordinates Live Track shares and how to stop it with F2 closed
func _draw_tracking() -> void:
	var p: Array = hand.track_sample.get("pos", [])
	var coords := "%.1f, %.1f, %.1f" % p if p.size() == 3 else "no player"
	var text := "● Live Track   %s   ·   F6 → Stop tracking" % coords
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var y := size.y - 24.0
	if hand.open and hand.tools:
		y = minf(y, _test.position.y - 16.0)
	var x := (size.x - w) * 0.5
	draw_rect(Rect2(x - 9, y - 15, w + 18, 22), Color(T.INK, 0.92))
	draw_string(_font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, T.CYAN)


## @handwave:ui-slot world-beacon — a diamond at the destination or an inward-bounded screen-edge arrow, with distance from the player
func _draw_beacon(view: Dictionary) -> void:
	var b: Beacon = hand.beacon
	var words := "%s  ·  %.1f m" % [b.label, b.metres]
	var w := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var spot := b.project(view, size, Vector2(w * 0.5 + 34.0, 68.0 if hand.open else 46.0))
	if spot.is_empty():
		return
	var at: Vector2 = spot.point
	var dir: Vector2 = spot.arrow
	var center := at
	var line := PackedVector2Array()
	if dir == Vector2.ZERO:
		center.y -= 42.0
		line = PackedVector2Array([at + Vector2(0, -25), at + Vector2(7, -17), at + Vector2(0, -9), at + Vector2(-7, -17), at + Vector2(0, -25)])
	else:
		var tip := at + dir * (minf((w * 0.5 + 21.0) / maxf(absf(dir.x), 0.001), 26.0 / maxf(absf(dir.y), 0.001)))
		var wing := dir.orthogonal() * 8.0
		line = PackedVector2Array([tip - dir * 9.0 + wing, tip, tip - dir * 9.0 - wing])
	draw_polyline(line, Color(T.INK, 0.9), 6.0, true)
	draw_polyline(line, T.GOLD, 3.0, true)
	var plate := Rect2(center - Vector2(w * 0.5 + 9, 12), Vector2(w + 18, 24))
	draw_rect(plate, Color(T.INK, 0.94))
	draw_rect(plate, T.GOLD, false, 1.0)
	draw_string(_font, center + Vector2(-w * 0.5, 5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, T.GOLD)


## @handwave:ui-slot wire-layer — what [4] Wire draws over the world: each zone's bounds in its role's colour with its label (a box, a sphere's three rings, a point's cross), a tag on each node that carries behaviour, each path as numbered pucks joined by dashes, and each behaviour's wire to its target (_draw_link: an arc with an arrowhead and a role:event tag; red dashes and a "missing target" badge when no node has that name); the ghost of a new zone too
func _draw_wire(view: Dictionary) -> void:
	var all: Array[Dictionary] = hand.zones.duplicate()
	var stamp: Variant = hand.ghost.get("node") if not hand.ghost.is_empty() else null
	if is_instance_valid(stamp) and stamp is Node and (stamp as Node).has_meta(Zones.ZONE):
		all.append(Zones.describe(stamp))
	var chosen: Variant = hand.locked.get("subject") if not hand.locked.is_empty() else null
	var feeders: Array = (hand.connections().incoming as Array).map(func(l: Dictionary) -> Variant: return l.node)  # the wires that end on the locked node are drawn as bright as its own
	for z: Dictionary in all:
		if not is_instance_valid(z.get("node")) or not z.has("xf"):
			continue
		var tint := Zones.color(z)
		var strong := 1.0 if z.node == chosen or z.node == stamp or z.node in feeders else 0.75
		var top := _draw_zone(view, z, tint, strong)
		if not Gizmo.behind(view, top):
			_draw_tag(Pick.to_screen(view, top) + Vector2(0.0, -6.0), Zones.label(z), Color(tint.lightened(0.25), strong))
		var path: Array = hand.waypoints() if z.node == chosen else Zones.points(z.get("waypoints", []))
		_draw_path(view, (z.xf as Transform3D).origin, path, Color(T.GOLD, strong))
		var b: Variant = hand.behaviors() if z.node == chosen else (z.node as Node).get_meta(Zones.BEHAVIOR, {})
		if b is Dictionary and z.node != stamp:
			_draw_wire_of(view, z, b, strong)
	if is_instance_valid(chosen) and chosen is Node3D and not all.any(func(z: Dictionary) -> bool: return z.get("node") == chosen):
		_draw_path(view, (chosen as Node3D).global_position, hand.waypoints(), T.GOLD)  # a path being laid on a node that had none
		_draw_wire_of(view, {"node": chosen, "kind": "carrier", "behaviors": hand.behaviors()}, hand.behaviors(), 1.0)


func _draw_zone(view: Dictionary, z: Dictionary, tint: Color, strong: float, dash := false) -> Vector3:
	## A zone's shape in the world (`dash`: every other piece, for one that is only proposed). Returns where its label goes.
	var xf: Transform3D = z.xf
	var top := xf.origin
	match String(z.kind):
		"box", "area":
			var half: Vector3 = (z.size as Vector3) * 0.5
			var corner := func(i: int) -> Vector3: return xf * Vector3(half.x if i & 1 else -half.x, half.y if i & 2 else -half.y, half.z if i & 4 else -half.z)
			var floor_poly := PackedVector2Array()
			var whole := true
			for i: int in [0, 1, 5, 4]:
				whole = whole and not Gizmo.behind(view, corner.call(i))
				floor_poly.append(Pick.to_screen(view, corner.call(i)) if whole else Vector2.ZERO)
			if whole and Gizmo.fillable(floor_poly):  # seen edge-on the floor of a box is a line: its outline alone
				Gizmo.fill(self, floor_poly, Color(tint, 0.14 * strong))
			for edge: Array in [[0, 1], [1, 5], [5, 4], [4, 0], [2, 3], [3, 7], [7, 6], [6, 2], [0, 2], [1, 3], [5, 7], [4, 6]]:
				Gizmo.draw_segment(self, view, corner.call(edge[0]), corner.call(edge[1]), Color(tint, 0.9 * strong), 1.5, 6.0 if dash else 0.0)
			top = xf * Vector3(0.0, half.y, 0.0)
		"sphere":
			var r := float(z.radius) * xf.basis.get_scale().x
			for ring: Array in [[Vector3.RIGHT, Vector3.BACK], [Vector3.RIGHT, Vector3.UP], [Vector3.UP, Vector3.BACK]]:
				for i in range(0, 32, 2 if dash else 1):
					var a := TAU * i / 32.0
					var b := TAU * (i + 1) / 32.0
					Gizmo.draw_segment(self, view, xf.origin + ((ring[0] as Vector3) * cos(a) + (ring[1] as Vector3) * sin(a)) * r,
							xf.origin + ((ring[0] as Vector3) * cos(b) + (ring[1] as Vector3) * sin(b)) * r, Color(tint, 0.85 * strong), 1.5)
			top = xf.origin + Vector3.UP * r
		"point":
			for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
				Gizmo.draw_segment(self, view, xf.origin - axis * 0.25, xf.origin + axis * 0.25, Color(tint, strong), 2.0)
			if not Gizmo.behind(view, xf.origin):
				draw_arc(Pick.to_screen(view, xf.origin), 7.0, 0.0, TAU, 16, Color(tint, strong), 1.5, true)
			top = xf.origin + Vector3.UP * 0.3
		_:
			top = Pick.bounds(z.node).get_center() + Vector3.UP * (Pick.bounds(z.node).size.y * 0.5 + 0.1) if z.node is Node3D else xf.origin
	return top


func _draw_tag(at: Vector2, words: String, tint: Color, edge := Color(0, 0, 0, 0)) -> void:
	## A label on a dark plate, centred on a window point.
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var plate := Rect2(at.x - wide * 0.5 - 4.0, at.y - 12.0, wide + 8.0, 16.0)
	draw_rect(plate, Color(T.INK, 0.85))
	if edge.a > 0.0:
		draw_rect(plate, edge, false, 1.0)
	draw_string(_font, at + Vector2(-wide * 0.5, 0.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)


func _draw_wire_of(view: Dictionary, z: Dictionary, b: Dictionary, strong: float) -> void:
	## The wire of one node's behaviour: from the node to what its `target` names, in its role's colour; broken when
	## no node has that name.
	var target := String(b.get("target", ""))
	var n: Variant = z.get("node")
	if target == "" or not is_instance_valid(n) or not (n is Node3D):
		return
	var to: Node = hand.resolve_target(target, n)
	var tint: Color = Zones.color({"kind": z.get("kind", "carrier"), "behaviors": b})
	var old: bool = hand.picking_target == "target" and n == hand.locked.get("subject")  # a target is being changed: the wire it has stays, dim and dashed
	_draw_link(view, Zones.anchor(n), Zones.anchor(to) if to is Node3D else null, Color(tint, strong * (0.75 if old else 1.0)),
			("now: %s" % target if old else Zones.tag(b)) if to != null else target, old)


## @handwave:ui-slot wire-link — one wire, drawn by _draw_link(view, from, to, tint, words): an arc that rises between the two points (Zones.arc), an arrowhead at the target, and `words` on a plate at its top (a behaviour's role:event). With no `to` (the target names no node) it is a short red dashed stub that ends in "⚠ missing target: <words>"; `dash` draws a proposed wire in dashes
func _draw_link(view: Dictionary, from: Vector3, to: Variant, tint: Color, words: String, dash := false) -> void:
	var missing := not (to is Vector3)
	var end: Vector3 = to if not missing else from + Vector3(0.9, 0.5, 0.0)
	var pts := Zones.arc(from, end, 8 if missing else 20)
	var ink := Color(T.RED, 0.95) if missing else tint
	for i in pts.size() - 1:
		if (dash or missing) and i % 2 == 1:
			continue
		Gizmo.draw_segment(self, view, pts[i], pts[i + 1], ink, 2.0)
	var last := pts[pts.size() - 2]
	if not missing and not Gizmo.behind(view, end) and not Gizmo.behind(view, last):
		var tip := Pick.to_screen(view, end)
		var back := Pick.to_screen(view, last)
		if tip.distance_to(back) >= 3.0:  # an arc seen end-on has no direction on screen: no head
			var along := (tip - back).normalized()
			var side := Vector2(-along.y, along.x)
			Gizmo.fill(self, PackedVector2Array([tip, tip - along * 12.0 + side * 5.5, tip - along * 12.0 - side * 5.5]), Color(ink, 1.0))
	var mark: Vector3 = end if missing else pts[pts.size() / 2]
	if not Gizmo.behind(view, mark):
		if missing:
			_draw_tag(Pick.to_screen(view, mark) + Vector2(0.0, -4.0), "⚠ missing target: %s" % words, T.RED, Color(T.RED, 0.9))
		else:
			_draw_tag(Pick.to_screen(view, mark) + Vector2(0.0, -4.0), "[%s]" % words, Color(ink.lightened(0.3), 1.0), Color(ink, 0.7))


## @handwave:ui-slot pick-beam — while the Pick eyedropper is on (Pick, Change target, Choose replacement, a wire recipe): the wire as a click would make it, a bright arc from the locked node to the node under the pointer (cyan; amber when that node cannot take the action), that node's box, and the word a click would write with "Click to apply · Esc cancels"; the wire the node has now stays, dim and dashed. A recipe says its own line there ("When you enter this zone, it toggles HearthFire."), and over a node that cannot take it the reason, an amber box and no arc. With nothing under the pointer, a thin line to it and the prompt
func _draw_pick(view: Dictionary) -> void:
	var from_node: Variant = hand.locked.get("subject")
	if not is_instance_valid(from_node) or not (from_node is Node3D):
		return
	var from := Zones.anchor(from_node)
	var over: Variant = hand.hover.get("subject") if not hand.hover.is_empty() else null
	if is_instance_valid(over) and over is Node3D and over != from_node:
		var to := Zones.anchor(over)
		var fit: Dictionary = hand.pick_preview(over)
		var refused: bool = not bool(fit.ok) and not hand.wire_recipe().is_empty()  # a recipe makes no wire to a node that cannot take it: no beam, and the reason
		var ink: Color = T.CYAN if bool(fit.ok) else T.AMBER  # amber: the node cannot take the action, and a click would wire metadata only
		var pts := Zones.arc(from, to) if not refused else PackedVector3Array()
		for i in pts.size() - 1:
			Gizmo.draw_segment(self, view, pts[i], pts[i + 1], Color(T.IVORY, 0.95), 3.0)
			Gizmo.draw_segment(self, view, pts[i], pts[i + 1], ink, 1.5)
		if hand.hover.has("box"):
			Gizmo.draw_box(self, view, hand.hover.box, ink, 2.5)
		if not Gizmo.behind(view, to):
			var tip := Pick.to_screen(view, to)
			draw_circle(tip, 6.0, ink)
			draw_arc(tip, 10.0, 0.0, TAU, 20, T.IVORY, 1.5, true)
			_draw_tag(tip + Vector2(0.0, -18.0), "%s%s" % [fit.words, "" if refused else (" · Click to apply · Esc cancels" if hand.wire_recipe().is_empty() else " · Click to apply")], T.IVORY, ink)
	elif not Gizmo.behind(view, from):
		draw_dashed_line(Pick.to_screen(view, from), hand._mouse, Color(T.CYAN, 0.7), 1.5, 6.0)
		_draw_tag(hand._mouse + Vector2(0.0, -18.0), hand.pick_prompt(), T.CYAN_DIM)


func _draw_pulse(view: Dictionary) -> void:
	## Try action's pulse: a bright dot that runs the wire, or the path, once.
	var path: PackedVector3Array = hand._pulse.path
	var share := clampf(float(Time.get_ticks_msec() - int(hand._pulse.t0)) / float(hand.PULSE_MS), 0.0, 1.0)
	var whole := 0.0
	for i in path.size() - 1:
		whole += path[i].distance_to(path[i + 1])
	var left := whole * share
	var at := path[0]
	for i in path.size() - 1:
		var piece := path[i].distance_to(path[i + 1])
		if left <= piece or i == path.size() - 2:
			at = path[i].lerp(path[i + 1], clampf(left / maxf(piece, 0.0001), 0.0, 1.0))
			break
		Gizmo.draw_segment(self, view, path[i], path[i + 1], Color(T.IVORY, 0.9), 3.0)
		left -= piece
	if not Gizmo.behind(view, at):
		var p := Pick.to_screen(view, at)
		draw_circle(p, 13.0, Color(hand._pulse.tint, 0.35))
		draw_circle(p, 7.0, T.IVORY)


## @handwave:ui-slot proposal-ghosts — the line work of a pending proposal (the ghost nodes are in the world, in gold): a moved node's ghost box with dashes and an arrow from where it stands, a deleted node's red box and cross, a hidden one's amber box, a changed light's range now (blue) and as proposed (gold dashes), a new light's bulb and ring, a new zone's shape in dashes, a swap's label, and each proposed wire in dashes
func _draw_proposal(view: Dictionary) -> void:
	var gold := T.GOLD
	for item: Dictionary in hand.proposal.get("items", []):
		var ghost: Variant = item.get("ghost")
		var node: Variant = item.get("node")
		if (item.has("ghost") and not is_instance_valid(ghost)) or (item.has("node") and not is_instance_valid(node)):
			continue
		match String(item.kind):
			"delete", "hide":
				var ink: Color = T.RED if item.kind == "delete" else T.AMBER
				var box: AABB = item.box
				Gizmo.draw_box(self, view, box, ink, 3.0)
				if item.kind == "delete":
					Gizmo.draw_segment(self, view, box.position, box.end, Color(ink, 0.8), 2.0)
					Gizmo.draw_segment(self, view, Vector3(box.position.x, box.end.y, box.position.z), Vector3(box.end.x, box.position.y, box.end.z), Color(ink, 0.8), 2.0)
				var over := box.get_center() + Vector3.UP * (box.size.y * 0.5 + 0.15)
				if not Gizmo.behind(view, over):
					_draw_tag(Pick.to_screen(view, over), "− delete" if item.kind == "delete" else "hide", ink, ink)
			"move":
				var to: Vector3 = item.to
				Gizmo.draw_box(self, view, Pick.bounds(ghost), Color(gold, 0.9), 1.5)
				Gizmo.draw_segment(self, view, item.from, to, Color(gold, 0.95), 2.0, 7.0)
				if not Gizmo.behind(view, to) and not Gizmo.behind(view, item.from):
					var tip := Pick.to_screen(view, to)
					var back := Pick.to_screen(view, item.from)
					if tip.distance_to(back) >= 14.0:
						var along := (tip - back).normalized()
						var side := Vector2(-along.y, along.x)
						Gizmo.fill(self, PackedVector2Array([tip, tip - along * 12.0 + side * 5.5, tip - along * 12.0 - side * 5.5]), gold)
					_draw_tag(tip + Vector2(0.0, -16.0), "move", gold, Color(gold, 0.7))
			"light":
				var l := node as Node3D
				var ground := Pick.floor_y(view, l.global_position.x, l.global_position.z, 0.0)
				var up := l.global_position.y - ground
				var mid := Vector3(l.global_position.x, ground + 0.02, l.global_position.z)
				if float(item.was) > absf(up):
					Gizmo.draw_ring(self, view, mid, sqrt(float(item.was) * float(item.was) - up * up), Color(T.BLUE.lightened(0.45), 0.9), 2.0)
				if float(item.range) > absf(up):
					Gizmo.draw_ring(self, view, mid, sqrt(float(item.range) * float(item.range) - up * up), Color(gold, 0.95), 2.5, true)
				if not Gizmo.behind(view, l.global_position):
					var p := Pick.to_screen(view, l.global_position)
					draw_arc(p, 10.0, 0.0, TAU, 20, gold, 2.0, true)
					_draw_tag(p + Vector2(0.0, -18.0), String(item.words), gold, Color(gold, 0.7))
			"add_light":
				var at: Vector3 = item.at
				var ground := Pick.floor_y(view, at.x, at.z, 0.0)
				var up := at.y - ground
				var mid := Vector3(at.x, ground + 0.02, at.z)
				if float(item.range) > absf(up):
					Gizmo.draw_ring(self, view, mid, sqrt(float(item.range) * float(item.range) - up * up), Color(gold, 0.95), 2.5, true)
				Gizmo.draw_segment(self, view, at, mid, Color(gold, 0.7), 1.0, 4.0)
				if not Gizmo.behind(view, at):
					var p := Pick.to_screen(view, at)
					draw_circle(p, 7.0, Color(item.color, 0.9))
					draw_arc(p, 10.0, 0.0, TAU, 20, gold, 2.0, true)
					_draw_tag(p + Vector2(0.0, 28.0), "+ light", gold, Color(gold, 0.7))  # under the bulb: a zone's own label is over it
			"add":
				var made := ghost as Node3D
				var as_zone := Zones.describe(made)
				var over := made.global_position
				if not as_zone.is_empty() and as_zone.has("xf") and String(as_zone.kind) != "carrier":
					over = _draw_zone(view, as_zone, gold, 1.0, true)
				else:
					var box := Pick.bounds(made)
					Gizmo.draw_box(self, view, box, Color(gold, 0.9), 1.5)
					over = box.get_center() + Vector3.UP * (box.size.y * 0.5 + 0.15)
				if not Gizmo.behind(view, over):
					_draw_tag(Pick.to_screen(view, over) + Vector2(0.0, -6.0), "+ %s" % item.cat, gold, Color(gold, 0.7))
			"swap":
				var box: AABB = item.box
				Gizmo.draw_box(self, view, box, Color(gold, 0.9), 2.0)
				var over := box.get_center() + Vector3.UP * (box.size.y * 0.5 + 0.15)
				if not Gizmo.behind(view, over):
					_draw_tag(Pick.to_screen(view, over), "swap → %s" % item.asset, gold, Color(gold, 0.7))
			"wire":
				if String(item.get("target", "")) != "":
					_draw_link(view, item.from, item.get("to"), gold, Zones.tag(item.behaviors) if item.has("to") else String(item.target), true)


func _draw_path(view: Dictionary, from: Vector3, path: Array, tint: Color) -> void:
	## A patrol path: dashes from the node through each waypoint, and a numbered puck on the ground at each.
	var last := from
	for i in path.size():
		var at: Vector3 = path[i]
		Gizmo.draw_segment(self, view, last, at, Color(tint, 0.8), 1.5, 6.0)
		Gizmo.draw_ring(self, view, at + Vector3(0.0, 0.02, 0.0), 0.18, tint, 2.0)
		if not Gizmo.behind(view, at):
			var p := Pick.to_screen(view, at)
			draw_circle(p, 9.0, Color(T.INK, 0.85))
			draw_arc(p, 9.0, 0.0, TAU, 20, tint, 1.5, true)
			var words := str(i + 1)
			draw_string(_font, p + Vector2(-_font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x * 0.5, 4.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.IVORY)
		last = at


func _draw_wire_2d() -> void:
	## [4] Wire on a canvas: each Area2D's shape and each Marker2D, in its role's colour, with its label.
	for z: Dictionary in hand.zones:
		var n := z.get("node") as Node2D if is_instance_valid(z.get("node")) else null
		if n == null or not n.is_visible_in_tree():
			continue
		var tint := Zones.color(z)
		var xf := n.get_global_transform_with_canvas()
		var at := Pick.from_view(hand.view, xf.origin)
		match String(z.kind):
			"rect2d":
				var r: Rect2 = z.rect
				var pts := PackedVector2Array()
				for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]:
					pts.append(Pick.from_view(hand.view, xf * corner))
				Gizmo.fill(self, pts.slice(0, 4), Color(tint, 0.14))
				if Gizmo.finite(pts):
					draw_polyline(pts, Color(tint, 0.9), 1.5, true)
			"circle2d":
				var mid := Pick.from_view(hand.view, xf * (z.get("at", Vector2.ZERO) as Vector2))
				var radius := (Pick.from_view(hand.view, xf * ((z.get("at", Vector2.ZERO) as Vector2) + Vector2(float(z.radius), 0.0))) - mid).length()
				draw_circle(mid, radius, Color(tint, 0.14))
				draw_arc(mid, radius, 0.0, TAU, 32, Color(tint, 0.9), 1.5, true)
			"point2d":
				draw_line(at - Vector2(8, 0), at + Vector2(8, 0), tint, 2.0)
				draw_line(at - Vector2(0, 8), at + Vector2(0, 8), tint, 2.0)
				draw_arc(at, 7.0, 0.0, TAU, 16, tint, 1.5, true)
			_:
				continue
		draw_string(_font, at + Vector2(10.0, -10.0), Zones.label(z), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint.lightened(0.25))


func ghost_badge() -> PackedStringArray:
	## The ghost's two lines by the cursor: where it would stand and its yaw; then CLEAR or OVERLAP, and the light there.
	var g: Dictionary = hand.ghost
	if g.is_empty():
		return PackedStringArray()
	var at: Vector3 = (g.at as Vector3) + Vector3(0.0, float(g.lift), 0.0)
	var reading: Dictionary = g.get("reading", {})
	return PackedStringArray(["%s(%.2f, %.2f, %.2f)  yaw %d°%s" % ["CARRY  " if g.has("carry") else "", at.x, at.y, at.z, roundi(float(g.yaw)), "  %+.1f m" % float(g.lift) if not is_zero_approx(float(g.lift)) else ""],
			"%s%s%s" % ["ON WALL  ·  " if bool(g.get("mount", false)) else "", "CLEAR" if int(g.overlap) == 0 else "OVERLAP %d · %d cm" % [g.overlap, roundi(float(g.depth) * 100.0)],
			"  ·  light %.2f %s" % [reading.total, reading.verdict] if not reading.is_empty() else ""]])


## @handwave:ui-slot measure-line — the tape over the world while Measure is on: A to B in its grade's colour (green PASS or CLEAR, amber TIGHT, red BLOCKED or LOW, cyan with no grade), dashed level and upright legs when the span climbs, a dot at each end, and its words on a plate at the middle
func _draw_measure(view: Dictionary) -> void:
	var a: Vector3 = hand.measure.a
	var b: Vector3 = hand.measure.b
	var m: Dictionary = hand.measure.get("span", {})
	var tint := measure_color(String(m.get("grade", "")))
	if absf(float(m.get("vert", 0.0))) >= 0.1 and float(m.get("horiz", 0.0)) >= 0.05:
		var corner := Vector3(b.x, a.y, b.z)
		Gizmo.draw_segment(self, view, a, corner, Color(T.MUTED, 0.8), 1.0, 5.0)
		Gizmo.draw_segment(self, view, corner, b, Color(T.MUTED, 0.8), 1.0, 5.0)
	Gizmo.draw_segment(self, view, a, b, Color(tint, 0.95), 2.0)
	for p: Vector3 in [a, b]:
		if not Gizmo.behind(view, p):
			draw_circle(Pick.to_screen(view, p), 4.0, tint)
	var mid := (a + b) * 0.5
	if not m.is_empty() and a != b and not Gizmo.behind(view, mid):
		_draw_tag(Pick.to_screen(view, mid) + Vector2(0.0, -10.0), hand.span_words(m), tint, Color(tint, 0.8))


static func measure_color(grade: String) -> Color:
	match grade:
		"PASS", "CLEAR": return T.GREEN
		"TIGHT": return T.AMBER
		"BLOCKED", "LOW": return T.RED
	return T.CYAN


func _draw_ghost() -> void:
	var lines := ghost_badge()
	var wide := 0.0
	for words: String in lines:
		wide = maxf(wide, _mono.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	var at: Vector2 = (hand._mouse + Vector2(18.0, 16.0)).clamp(Vector2(8.0, 8.0), size - Vector2(wide + 20.0, 46.0))
	var clear: bool = int(hand.ghost.overlap) == 0
	draw_rect(Rect2(at, Vector2(wide + 12.0, 36.0)), Color(T.INK, 0.88))
	draw_rect(Rect2(at, Vector2(wide + 12.0, 36.0)), T.GREEN if clear else T.RED, false, 1.0)
	draw_string(_mono, at + Vector2(6.0, 14.0), lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.IVORY)
	draw_string(_mono, at + Vector2(6.0, 29.0), lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.GREEN if clear else T.RED)


func _draw_lights(view: Dictionary) -> void:
	## A bulb to aim at and two floor rings, for every omni and spot while [L] is on; with it off, only for the light
	## that is locked, hovered or on the ghost, so a room of lights stays quiet while something else is looked at.
	var chosen := hand.locked.get("subject") as Light3D if not hand.locked.is_empty() else null
	var hovered := hand.hover.get("subject") as Light3D if not hand.hover.is_empty() else null
	var stamp: Variant = hand.ghost.get("node") if not hand.ghost.is_empty() else null
	var lights: Array = hand.lights.duplicate()
	if is_instance_valid(stamp) and stamp is Light3D:
		lights.append(stamp)
	for n: Variant in lights:
		if not is_instance_valid(n):  # before the cast: `as` is an error on a freed light
			continue
		var l := n as Light3D
		if l == null or l is DirectionalLight3D or not l.is_visible_in_tree():
			continue
		var own: bool = l == chosen or l == stamp
		if not (hand.light_on or own or l == hovered):
			continue
		var at := l.global_position
		if hand.light_on or own:
			var strong := 1.0 if own or chosen == null else 0.22
			var ground := Pick.floor_y(view, at.x, at.z, 0.0)
			var up := at.y - ground
			var reach := (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
			var useful := Meter.useful_radius(l, hand.weak)
			var mid := Vector3(at.x, ground + 0.02, at.z)
			if reach > absf(up):
				Gizmo.draw_ring(self, view, mid, sqrt(reach * reach - up * up), Color(T.BLUE.lightened(0.45), 0.8 * strong), 2.0, true)  # lifted: T.BLUE itself is lost on a dark floor
			if useful > absf(up):
				Gizmo.draw_ring(self, view, mid, sqrt(useful * useful - up * up), Color(T.AMBER, 0.85 * strong), 2.5)
			if own:
				Gizmo.draw_segment(self, view, at, mid, Color(T.MUTED, 0.7), 1.0, 4.0)
		if Gizmo.behind(view, at):
			continue
		var p := Pick.to_screen(view, at)
		draw_circle(p, 6.0, Color(l.light_color, 0.9))
		draw_arc(p, 8.0, 0.0, TAU, 20, T.AMBER if own else Color(T.IVORY, 0.8), 1.5, true)


func _draw_reading(view: Dictionary, reading: Dictionary) -> void:
	## A line from the metered point to each light in range: amber when it lights the point, grey dashes when the point's
	## normal faces away, red with a cross at what shadows it.
	var p: Vector3 = reading.at
	for row: Dictionary in reading.lights:
		if row.state in ["OUT OF RANGE", "OUT OF CONE"] or row.type == "directional":
			continue
		var to: Vector3 = row.at
		match String(row.state):
			"BEHIND":
				Gizmo.draw_segment(self, view, p, to, Color(T.MUTED, 0.55), 1.5, 6.0)
			"SHADOWED":
				Gizmo.draw_segment(self, view, p, to, Color(T.RED, 0.9), 2.0)
				var block: Vector3 = row.block
				if not Gizmo.behind(view, block):
					var x := Pick.to_screen(view, block)
					draw_line(x + Vector2(-6, -6), x + Vector2(6, 6), T.RED, 2.5, true)
					draw_line(x + Vector2(-6, 6), x + Vector2(6, -6), T.RED, 2.5, true)
			"BACKLIT":
				Gizmo.draw_segment(self, view, p, to, Color(T.AMBER, 0.6), 1.5, 6.0)
			_:
				Gizmo.draw_segment(self, view, p, to, Color(T.AMBER, 0.9), 2.0)
	if not Gizmo.behind(view, p):
		var at := Pick.to_screen(view, p)
		draw_circle(at, 4.0, verdict_color(reading.verdict))
		draw_arc(at, 6.0, 0.0, TAU, 16, T.IVORY, 1.0, true)


func _draw_pins(view: Dictionary) -> void:
	if hand.scene.is_empty():
		return
	var list: Array = hand.pins.here(hand.scene).duplicate()
	if not hand._pin_draft.is_empty() and not hand._pin_draft.edit and hand._pin_draft.has("target"):  # the pin being written shows at once
		var t: Dictionary = hand._pin_draft.target
		list.append({"id": hand._pin_draft.id, "status": "open", "hit": {"position": Pins.v3(t.hit.pos)}})
	for pin: Dictionary in list:
		var done: bool = Pins.is_done(pin)
		var spot: Variant = hand.pin_screen(pin)
		if not pin_marked(pin) or not (spot is Vector2):  # resolved: off the world (the drawer's Show Done brings it back, greyed); so is one the filter leaves out, and an agent's that nobody chose
			continue
		var at: Vector2 = spot
		var hot: bool = int(pin.id) == hand._pin_focus or at.distance_to(hand._mouse) <= PIN_R
		var qa: bool = Pins.is_agent(pin)  # an agent's pin: a cyan disc, ringed in its severity's colour, with QA over it
		draw_circle(at, PIN_R, Color(T.SLATE, 0.7) if done else (T.CYAN_DARK if qa else T.MAGENTA_DARK))
		draw_arc(at, PIN_R, 0.0, TAU, 28, T.IVORY if hot and qa else (T.CYAN if hot else (Color(T.MUTED, 0.85) if done else (severity_color(pin) if qa else T.MAGENTA))), 2.0, true)
		if qa and not done:
			draw_string_outline(_font, at + Vector2(-8.0, -PIN_R - 3.0), "QA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 4, Color(T.INK, 0.9))
			draw_string(_font, at + Vector2(-8.0, -PIN_R - 3.0), "QA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, severity_color(pin))
		var words := "#%d" % pin.id
		var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		if done:  # a resolved pin stays findable on dark wood: ivory figures with a dark outline
			draw_string_outline(_font, at + Vector2(-wide * 0.5, 4.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(T.INK, 0.9))
		draw_string(_font, at + Vector2(-wide * 0.5, 4.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(T.IVORY, 0.72) if done else T.IVORY)


func _draw_overlaps(view: Dictionary) -> void:
	## Layer V on the floor: each fault's two footprints (red: solid on solid; amber: a door or a lane), their shared
	## part filled brighter, and the push that clears the locked one as an arrow.
	var chosen: Node = hand.locked.get("subject") if not hand.locked.is_empty() else null
	for v: Dictionary in hand.volumes:
		if v.kind in [Overlap.DOOR, Overlap.LANE_KIND]:
			_draw_foot(view, v, float(v.y0) + 0.03, Color(T.AMBER, 0.10), Color(T.AMBER, 0.55), 1.0)
		elif v.kind == "blocker":
			_draw_foot(view, v, float(v.y0) + 0.03, Color(T.MUTED, 0.0), Color(T.MUTED, 0.5), 1.0)
	for f: Dictionary in hand.lints:  # a floating or a sunk prop: its footprint where it stands, and how far off it is
		var v: Dictionary = f.a
		_draw_foot(view, v, float(v.y0), Color(T.MAGENTA, 0.12), Color(T.MAGENTA, 0.9), 1.5)
		var mark := Vector3(v.at.x, float(v.y0), v.at.y)
		if not Gizmo.behind(view, mark):
			var words := "%s %d cm" % ["FLOAT" if f.kind == Overlap.FLOATING else "SUNK", roundi(float(f.depth) * 100.0)]
			var p := Pick.to_screen(view, mark)
			var wide := _mono.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_rect(Rect2(p.x - wide * 0.5 - 4.0, p.y - 12.0, wide + 8.0, 16.0), Color(T.INK, 0.85))
			draw_string(_mono, p + Vector2(-wide * 0.5, 0.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, T.MAGENTA)
	for f: Dictionary in hand.faults:
		var a: Dictionary = f.a
		var b: Dictionary = f.b
		var tint: Color = T.RED if f.kind == Overlap.SOLID_ON_SOLID else T.AMBER
		var y := minf(float(a.y0), float(b.y0)) + 0.03  # on the floor the lower one stands on
		_draw_foot(view, a, y, Color(tint, 0.16), Color(tint, 0.95), 2.0)
		_draw_foot(view, b, y, Color(tint, 0.10), Color(tint, 0.7), 1.5)
		var shared := Geometry2D.intersect_polygons(Overlap.corners(a), Overlap.corners(b))
		for poly: PackedVector2Array in shared:
			_draw_poly(view, poly, y + 0.01, Color(tint, 0.6), Color(T.IVORY, 0.9), 1.0)
		if chosen != null and (a.get("node") == chosen or b.get("node") == chosen):
			var mine: Dictionary = a if a.get("node") == chosen else b
			var push: Vector2 = f.mtv if a.get("node") == chosen else -(f.mtv as Vector2)
			var from := Vector3(mine.at.x, y + 0.02, mine.at.y)
			var to := from + Vector3(push.x, 0.0, push.y).normalized() * (push.length() + 0.25)
			Gizmo.draw_segment(self, view, from, to, T.IVORY, 2.5)
			if not Gizmo.behind(view, to) and not Gizmo.behind(view, from):
				var tip := Pick.to_screen(view, to)
				var along := (tip - Pick.to_screen(view, from)).normalized()
				var side := Vector2(-along.y, along.x)
				Gizmo.fill(self, PackedVector2Array([tip + along * 9.0, tip + side * 5.0, tip - side * 5.0]), T.IVORY)
		var label_at := Vector3(a.at.x, y, a.at.y).lerp(Vector3(b.at.x, y, b.at.y), 0.5)
		if not shared.is_empty():  # on the shared part itself
			var mid := Vector2.ZERO
			for corner: Vector2 in shared[0]:
				mid += corner / float(shared[0].size())
			label_at = Vector3(mid.x, y, mid.y)
		if not Gizmo.behind(view, label_at):
			var words := "%d cm" % roundi(float(f.depth) * 100.0)
			var p := Pick.to_screen(view, label_at)
			var wide := _mono.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_rect(Rect2(p.x - wide * 0.5 - 4.0, p.y - 12.0, wide + 8.0, 16.0), Color(T.INK, 0.85))
			draw_string(_mono, p + Vector2(-wide * 0.5, 0.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)


func _draw_foot(view: Dictionary, v: Dictionary, y: float, fill: Color, edge: Color, width: float) -> void:
	_draw_poly(view, Overlap.corners(v), y, fill, edge, width)


func _draw_poly(view: Dictionary, ground: PackedVector2Array, y: float, fill: Color, edge: Color, width: float) -> void:
	## A flat polygon on the ground (x, z) at height y, as window points: filled when all of it is in front of the camera.
	var pts := PackedVector2Array()
	var whole := true
	for g: Vector2 in ground:
		var world := Vector3(g.x, y, g.y)
		if Gizmo.behind(view, world):
			whole = false
			break
		pts.append(Pick.to_screen(view, world))
	if whole and fill.a > 0.0:
		Gizmo.fill(self, pts, fill)
	for i in ground.size():
		var a := ground[i]
		var b := ground[(i + 1) % ground.size()]
		Gizmo.draw_segment(self, view, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), edge, width)

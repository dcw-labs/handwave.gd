class_name HandwaveTheme
extends RefCounted
## Handwave's own look (v2): a studio palette of slate, ivory, cyan, amber, magenta, green and red, and the HUD's
## fonts. The core reads only these tokens, so it needs no game script. A project's HandwaveAdapter may replace any of
## them at run time (theme_overrides): a token's name with a Color, "swatches" with {name: Color}, "font" and
## "font_bold" with a Font, "custom_color_tip" and "swatch_prefix" with a String.

## @handwave:theme-token INK — panel fill; override key "INK" (Color).
static var INK := Color("0d1014")  # panel fill
## @handwave:theme-token SLATE — idle pill, divider, track; override key "SLATE" (Color).
static var SLATE := Color("2a313b")  # idle pill, divider, track
## @handwave:theme-token MUTED — secondary text, idle border; override key "MUTED" (Color).
static var MUTED := Color("8b95a3")  # secondary text, idle border
## @handwave:theme-token IVORY — text; override key "IVORY" (Color).
static var IVORY := Color("f2ecdc")  # text
## @handwave:theme-token BORDER — panel border; override key "BORDER" (Color).
static var BORDER := Color("5a6675")  # panel border
## @handwave:theme-token CYAN — focus, key hints, the hover box; override key "CYAN" (Color).
static var CYAN := Color("3fd0e6")  # focus, keys, the hover box
## @handwave:theme-token CYAN_DIM — dimmed focus text; override key "CYAN_DIM" (Color).
static var CYAN_DIM := Color("7fb6c2")
## @handwave:theme-token CYAN_DARK — focus fill behind text; override key "CYAN_DARK" (Color).
static var CYAN_DARK := Color("0f3a44")
## @handwave:theme-token AMBER — locked, weak light, a warning; override key "AMBER" (Color).
static var AMBER := Color("f2b23a")  # locked, weak, a warning
## @handwave:theme-token MAGENTA — a pin, dead light, a fringe texel; override key "MAGENTA" (Color).
static var MAGENTA := Color("e0489a")  # a pin, dead light, a fringe texel
## @handwave:theme-token MAGENTA_DARK — pin fill behind text; override key "MAGENTA_DARK" (Color).
static var MAGENTA_DARK := Color("4a1634")
## @handwave:theme-token GREEN — good; override key "GREEN" (Color).
static var GREEN := Color("6fd07a")  # good
## @handwave:theme-token GREEN_DARK — good, as a fill; override key "GREEN_DARK" (Color).
static var GREEN_DARK := Color("1f4a2a")
## @handwave:theme-token RED — shadowed, an overlap, an error; override key "RED" (Color).
static var RED := Color("e8503f")  # shadowed, an overlap
## @handwave:theme-token BLUE — popovers, a light's range; override key "BLUE" (Color).
static var BLUE := Color("4f7fd6")  # popovers, a light's range
## @handwave:theme-token ROSE — the gizmo's yaw ring; override key "ROSE" (Color).
static var ROSE := Color("c98a96")  # the yaw ring
## @handwave:theme-token GOLD — the gizmo's scale knob and the Size readout; override key "GOLD" (Color).
static var GOLD := Color("ffd24a")  # the scale knob
## @handwave:theme-token LIGHT_WARM — the colour a newly added light starts with; override key "LIGHT_WARM" (Color).
static var LIGHT_WARM := Color("ffc477")  # a new light's colour

## @handwave:theme-token swatches — the named light colours the picker offers; override key "swatches" ({name: Color}, replaces the whole set).
static var swatches := {"WARM": Color("ffc477"), "AMBER": Color("ff9a3c"), "CYAN": Color("3fd0e6"), "VIOLET": Color("a58bff"), "MOON": Color("9db4d8")}
## @handwave:theme-token swatch_prefix — the label put before a swatch's name in a tip; override key "swatch_prefix" (String).
static var swatch_prefix := "theme: "
## @handwave:theme-token custom_color_tip — the tip for a colour that is none of the swatches; override key "custom_color_tip" (String).
static var custom_color_tip := "a custom colour: not one of the theme's swatches"
## @handwave:theme-token font — the HUD's font; override key "font" (Font).
static var _font: Font
## @handwave:theme-token font_bold — the HUD's bold font; override key "font_bold" (Font).
static var _font_bold: Font
static var _mono: Font


static func apply(overrides: Dictionary) -> void:
	## Replaces tokens by name. Unknown names are left alone.
	for key: String in overrides:
		var value: Variant = overrides[key]
		match key:
			"swatches":
				if value is Dictionary:
					swatches = value
			"font":
				_font = value as Font
			"font_bold":
				_font_bold = value as Font
			"swatch_prefix":
				swatch_prefix = String(value)
			"custom_color_tip":
				custom_color_tip = String(value)
			_:
				if value is Color and key in ["INK", "SLATE", "MUTED", "IVORY", "BORDER", "CYAN", "CYAN_DIM", "CYAN_DARK", "AMBER", "MAGENTA",
						"MAGENTA_DARK", "GREEN", "GREEN_DARK", "RED", "BLUE", "ROSE", "GOLD", "LIGHT_WARM"]:
					(load("res://addons/handwave_gd/handwave_theme.gd") as GDScript).set(key, value)  # a static var, by name


static func font(bold := false) -> Font:
	if bold and _font_bold != null:
		return _font_bold
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Inter", "Noto Sans", "DejaVu Sans", "Liberation Sans", "Arial", "sans-serif"])
		_font = f
	if bold and _font_bold == null:
		var b := SystemFont.new()
		b.font_names = PackedStringArray(["Inter", "Noto Sans", "DejaVu Sans", "Liberation Sans", "Arial", "sans-serif"])
		b.font_weight = 600
		_font_bold = b
		return b
	return _font


## @handwave:theme-token mono — the monospace font of keys and numbers; no override key: it is built from the system's fonts in mono().
static func mono() -> Font:
	if _mono == null:
		var m := SystemFont.new()
		m.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "Consolas", "monospace"])
		_mono = m
	return _mono

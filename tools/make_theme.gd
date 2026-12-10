extends SceneTree
## Generates the OpenUI themes (dark and light) as .tres files.
##   godot --headless -s tools/make_theme.gd
## Every OpenUI component styles itself through theme type variations named
## OpenUI*, so a swapped or edited theme restyles everything.

const OUT := "res://addons/openui/theme/"

const DARK := {
	"bg": Color("#14161b"), "surface": Color("#1d2027"), "surface2": Color("#252932"), "sunk": Color("#111318"),
	"border": Color("#323743"), "text": Color("#e8eaf0"), "muted": Color("#9aa1b2"), "accent": Color("#7c8cff"),
	"accent_hover": Color("#93a0ff"), "accent_text": Color("#0e1020"), "danger": Color("#f2647a"),
	"success": Color("#4fd18b"), "warning": Color("#f5b74f"), "info": Color("#5cb6f5"), "code": Color("#0f1116"),
	"series": ["#7c8cff", "#4fd18b", "#f5b74f", "#f2647a", "#5cb6f5", "#c38bff", "#ff9f6b", "#56d4c8"],
}

const LIGHT := {
	"bg": Color("#f6f7f9"), "surface": Color("#ffffff"), "surface2": Color("#f0f2f5"), "sunk": Color("#eceef2"),
	"border": Color("#dde1e7"), "text": Color("#1b1e24"), "muted": Color("#636b7a"), "accent": Color("#4b5bdc"),
	"accent_hover": Color("#5c6cf0"), "accent_text": Color("#ffffff"), "danger": Color("#d6354f"),
	"success": Color("#1f9d5c"), "warning": Color("#c27c0e"), "info": Color("#1f7fc4"), "code": Color("#f3f4f7"),
	"series": ["#4b5bdc", "#1f9d5c", "#d99a1f", "#d6354f", "#1f7fc4", "#8a4fd6", "#e0743a", "#1aa39a"],
}


## A warm parchment palette with serif type, used by the shopkeeper demo to
## show that swapping one .tres restyles every component.
const PARCHMENT := {
	"bg": Color("#ecdcb6"), "surface": Color("#f6ebd1"), "surface2": Color("#eedcb4"), "sunk": Color("#e4cf9f"),
	"border": Color("#b8955f"), "text": Color("#3b2a1a"), "muted": Color("#7a6146"), "accent": Color("#8c3b1f"),
	"accent_hover": Color("#a5482a"), "accent_text": Color("#fbf3e0"), "danger": Color("#a8322d"),
	"success": Color("#4d7a2e"), "warning": Color("#b0701a"), "info": Color("#2f6a8a"), "code": Color("#e9d9b4"),
	"series": ["#8c3b1f", "#4d7a2e", "#b0701a", "#2f6a8a", "#6e4a8c", "#a8322d", "#5f7f73", "#c29a3b"],
	"fonts": ["Georgia", "Palatino Linotype", "Book Antiqua", "Cambria", "Noto Serif", "DejaVu Serif", "serif"],
}


func _initialize() -> void:
	for pair in [["openui_theme_dark.tres", DARK], ["openui_theme_light.tres", LIGHT], ["openui_theme_parchment.tres", PARCHMENT]]:
		var theme := build(pair[1])
		var err := ResourceSaver.save(theme, OUT + pair[0])
		print("saved ", pair[0], " ", error_string(err))
	quit()


func _box(bg: Color, radius: int = 10, border: Color = Color.TRANSPARENT, pad: int = 12, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(border_w)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.75
	s.content_margin_bottom = pad * 0.75
	s.anti_aliasing = true
	return s


func _font(names: PackedStringArray, weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = names
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f


func build(p: Dictionary) -> Theme:
	var t := Theme.new()
	var sans := PackedStringArray(["Inter", "Segoe UI", "SF Pro Text", "Helvetica Neue", "Roboto", "Noto Sans", "Arial", "sans-serif"])
	if p.has("fonts"):
		sans = PackedStringArray(p["fonts"])
	var regular := _font(sans, 400)
	var bold := _font(sans, 700)
	var mono := _font(PackedStringArray(["JetBrains Mono", "Cascadia Code", "Consolas", "Menlo", "DejaVu Sans Mono", "monospace"]), 400)
	# Lucide icon glyphs render inside any text through the font fallbacks.
	var icons: FontFile = load("res://addons/openui/icons/lucide/lucide.woff2")
	for f in [regular, bold, mono]:
		f.fallbacks = [icons]
	var icon_font := FontVariation.new()
	icon_font.base_font = icons
	icon_font.fallbacks = [regular]
	t.default_font = regular
	t.default_font_size = 15

	# Base controls
	t.set_color("font_color", "Label", p.text)
	t.set_color("default_color", "RichTextLabel", p.text)
	t.set_font("bold_font", "RichTextLabel", bold)
	t.set_font("mono_font", "RichTextLabel", mono)
	t.set_font("normal_font", "RichTextLabel", regular)
	t.set_color("font_color", "Button", p.text)
	t.set_color("font_hover_color", "Button", p.text)
	t.set_color("font_pressed_color", "Button", p.text)
	t.set_color("font_focus_color", "Button", p.text)
	t.set_color("font_disabled_color", "Button", p.muted)
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, _box(p.surface2, 8, p.border, 14))
		t.set_stylebox("hover", type, _box(p.surface2.lightened(0.06), 8, p.accent.darkened(0.2), 14))
		t.set_stylebox("pressed", type, _box(p.surface2.darkened(0.08), 8, p.accent, 14))
		t.set_stylebox("disabled", type, _box(p.surface2.darkened(0.1), 8, p.border, 14))
		t.set_stylebox("focus", type, _box(Color.TRANSPARENT, 8, p.accent, 14, 2))
	t.set_color("font_color", "OptionButton", p.text)
	t.set_color("font_hover_color", "OptionButton", p.text)
	for type in ["LineEdit", "TextEdit", "CodeEdit", "SpinBox"]:
		t.set_stylebox("normal", type, _box(p.sunk, 8, p.border, 10))
		t.set_stylebox("focus", type, _box(Color.TRANSPARENT, 8, p.accent, 10, 2))
		t.set_stylebox("read_only", type, _box(p.code, 8, p.border, 10))
		t.set_color("font_color", type, p.text)
		t.set_color("font_placeholder_color", type, p.muted.darkened(0.15))
		t.set_color("caret_color", type, p.accent)
		t.set_color("selection_color", type, Color(p.accent, 0.35))
	t.set_font("font", "CodeEdit", mono)
	for type in ["LineEdit", "TextEdit"]:
		t.set_color("font_readonly_color", type, p.text)
		t.set_color("font_uneditable_color", type, p.text)
	t.set_color("font_readonly_color", "CodeEdit", p.text)
	t.set_color("font_color", "CheckBox", p.text)
	t.set_color("font_hover_color", "CheckBox", p.text)
	t.set_color("font_pressed_color", "CheckBox", p.text)
	t.set_color("font_color", "CheckButton", p.text)
	t.set_color("font_hover_color", "CheckButton", p.text)
	t.set_color("font_pressed_color", "CheckButton", p.text)
	var empty := StyleBoxEmpty.new()
	for type in ["CheckBox", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			t.set_stylebox(state, type, empty)
	t.set_stylebox("panel", "TabContainer", _box(p.surface, 10, p.border, 14))
	t.set_stylebox("tab_selected", "TabContainer", _box(p.surface, 8, p.accent, 12))
	t.set_stylebox("tab_unselected", "TabContainer", _box(p.surface2, 8, Color.TRANSPARENT, 12))
	t.set_stylebox("tab_hovered", "TabContainer", _box(p.surface2.lightened(0.05), 8, Color.TRANSPARENT, 12))
	t.set_color("font_selected_color", "TabContainer", p.text)
	t.set_color("font_unselected_color", "TabContainer", p.muted)
	t.set_color("font_hovered_color", "TabContainer", p.text)
	t.set_stylebox("panel", "PanelContainer", _box(p.surface, 10, p.border, 14))
	t.set_stylebox("panel", "PopupPanel", _box(p.surface, 12, p.border, 18))
	t.set_stylebox("panel", "PopupMenu", _box(p.surface, 8, p.border, 6))
	t.set_color("font_color", "PopupMenu", p.text)
	t.set_color("font_hover_color", "PopupMenu", p.text)
	t.set_stylebox("hover", "PopupMenu", _box(Color(p.accent, 0.25), 6, Color.TRANSPARENT, 6))
	for pair in [["slider", p.border], ["grabber_area", p.accent], ["grabber_area_highlight", p.accent_hover]]:
		var track := _box(pair[1], 3, Color.TRANSPARENT, 0)
		track.content_margin_top = 2
		track.content_margin_bottom = 2
		t.set_stylebox(pair[0], "HSlider", track)
	var knob := "<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18'><circle cx='9' cy='9' r='7' fill='%s' stroke='%s' stroke-width='2'/></svg>"
	t.set_icon("grabber", "HSlider", _svg(knob % [_hex(p.surface), _hex(p.accent)]))
	t.set_icon("grabber_highlight", "HSlider", _svg(knob % [_hex(p.surface), _hex(p.accent_hover)]))
	_toggle_icons(t, p)
	var sep := StyleBoxLine.new()
	sep.color = p.border
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = p.border
	vsep.vertical = true
	t.set_stylebox("separator", "VSeparator", vsep)
	t.set_stylebox("panel", "ScrollContainer", empty)

	# Panels
	_panel(t, "OpenUICard", _box(p.surface, 12, p.border, 16))
	_panel(t, "OpenUICardSunk", _box(p.sunk, 12, Color.TRANSPARENT, 16))
	_panel(t, "OpenUICardClear", _box(Color.TRANSPARENT, 0, Color.TRANSPARENT, 0))
	_panel(t, "OpenUICodeBlock", _box(p.code, 10, p.border, 12))
	_panel(t, "OpenUITableHeader", _box(p.surface2, 6, Color.TRANSPARENT, 10))
	_panel(t, "OpenUITableCell", _box(Color.TRANSPARENT, 0, Color.TRANSPARENT, 10))
	_panel(t, "OpenUIBubbleUser", _box(Color(p.accent, 0.18), 14, Color(p.accent, 0.45), 14))
	_panel(t, "OpenUIBubbleAssistant", _box(Color.TRANSPARENT, 14, Color.TRANSPARENT, 0))
	_panel(t, "OpenUIModal", _box(p.surface, 14, p.border, 20))
	for v in [["Info", p.info], ["Warning", p.warning], ["Error", p.danger], ["Danger", p.danger], ["Success", p.success], ["Neutral", p.muted]]:
		var c: Color = v[1]
		var callout := _box(Color(c, 0.12), 10, Color(c, 0.5), 14)
		callout.border_width_left = 4
		_panel(t, "OpenUICallout" + v[0], callout)
		_panel(t, "OpenUITag" + v[0], _box(Color(c, 0.16), 12, Color(c, 0.45), 8))
		t.set_type_variation("OpenUITagText" + v[0], "Label")
		t.set_color("font_color", "OpenUITagText" + v[0], c.lerp(p.text, 0.35))
		t.set_font_size("font_size", "OpenUITagText" + v[0], 13)

	# Text
	_label(t, "OpenUIHeading", p.text, 22, bold)
	_label(t, "OpenUITitle", p.text, 17, bold)
	_label(t, "OpenUIBold", p.text, 15, bold)
	_label(t, "OpenUIMuted", p.muted, 14, regular)
	_label(t, "OpenUISmall", p.muted, 12, regular)
	_label(t, "OpenUILarge", p.text, 19, regular)
	_label(t, "OpenUIMetric", p.text, 26, bold)
	_label(t, "OpenUIPositive", p.success, 14, bold)
	_label(t, "OpenUINegative", p.danger, 14, bold)
	_label(t, "OpenUIError", p.danger, 13, regular)
	_label(t, "OpenUIIcon", p.accent, 18, icon_font)
	_rich(t, "OpenUIText", 15, regular, bold)
	_rich(t, "OpenUITextSmall", 13, regular, bold)
	_rich(t, "OpenUITextLarge", 19, regular, bold)
	_rich(t, "OpenUITextSmallHeavy", 13, bold, bold)
	_rich(t, "OpenUITextLargeHeavy", 22, bold, bold)

	# Buttons
	_button(t, "OpenUIButtonPrimary", p.accent, p.accent_hover, p.accent_text, Color.TRANSPARENT)
	_button(t, "OpenUIButtonSecondary", p.surface2, p.surface2.lightened(0.07), p.text, p.border)
	_button(t, "OpenUIButtonTertiary", Color.TRANSPARENT, Color(p.accent, 0.12), p.accent, Color.TRANSPARENT)
	_button(t, "OpenUIButtonDestructive", p.danger, p.danger.lightened(0.1), Color.WHITE, Color.TRANSPARENT)
	_button(t, "OpenUIChip", p.surface2, p.surface2.lightened(0.07), p.text, p.border, 18)
	t.set_stylebox("pressed", "OpenUIChip", _box(Color(p.accent, 0.25), 18, p.accent, 14))
	t.set_stylebox("hover_pressed", "OpenUIChip", _box(Color(p.accent, 0.3), 18, p.accent, 14))
	_button(t, "OpenUIOptionCard", p.surface, p.surface2, p.text, p.border, 12)
	t.set_stylebox("pressed", "OpenUIOptionCard", _box(Color(p.accent, 0.14), 12, p.accent, 14, 2))
	t.set_stylebox("hover_pressed", "OpenUIOptionCard", _box(Color(p.accent, 0.18), 12, p.accent, 14, 2))
	_button(t, "OpenUIListItem", Color.TRANSPARENT, p.surface2, p.text, Color.TRANSPARENT, 8)
	t.set_constant("h_separation", "OpenUIListItem", 10)

	# Layout constants (gap sizes) and chart colors
	var gaps := {"none": 0, "xs": 4, "s": 8, "m": 12, "l": 18, "xl": 24, "2xl": 32}
	for g in gaps:
		t.set_constant("gap_" + g, "OpenUI", gaps[g])
	t.set_color("accent", "OpenUI", p.accent)
	t.set_color("text", "OpenUI", p.text)
	t.set_color("muted", "OpenUI", p.muted)
	t.set_color("border", "OpenUI", p.border)
	t.set_color("surface", "OpenUI", p.surface)
	t.set_color("success", "OpenUI", p.success)
	t.set_color("danger", "OpenUI", p.danger)
	t.set_color("warning", "OpenUI", p.warning)
	t.set_color("info", "OpenUI", p.info)
	t.set_color("background", "OpenUI", p.bg)
	for i in p.series.size():
		t.set_color("series_%d" % i, "OpenUIChart", Color(p.series[i]))
	t.set_color("grid", "OpenUIChart", Color(p.border, 0.7))
	t.set_color("axis", "OpenUIChart", p.muted)
	t.set_color("label", "OpenUIChart", p.muted)
	t.set_font_size("font_size", "OpenUIChart", 12)
	return t


## Checkbox, radio and switch icons drawn from SVG in the palette's colors.
func _toggle_icons(t: Theme, p: Dictionary) -> void:
	var box_off := "<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18'><rect x='1' y='1' width='16' height='16' rx='4' fill='%s' stroke='%s' stroke-width='1.5'/></svg>"
	var box_on := "<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18'><rect x='1' y='1' width='16' height='16' rx='4' fill='%s'/><path d='M5 9.5l2.8 2.8L13.2 6' fill='none' stroke='%s' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/></svg>"
	var radio_off := "<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18'><circle cx='9' cy='9' r='7.5' fill='%s' stroke='%s' stroke-width='1.5'/></svg>"
	var radio_on := "<svg xmlns='http://www.w3.org/2000/svg' width='18' height='18'><circle cx='9' cy='9' r='7.5' fill='%s' stroke='%s' stroke-width='1.5'/><circle cx='9' cy='9' r='3.5' fill='%s'/></svg>"
	var switch_off := "<svg xmlns='http://www.w3.org/2000/svg' width='36' height='20'><rect x='1' y='1' width='34' height='18' rx='9' fill='%s' stroke='%s' stroke-width='1.5'/><circle cx='10' cy='10' r='6' fill='%s'/></svg>"
	var switch_on := "<svg xmlns='http://www.w3.org/2000/svg' width='36' height='20'><rect x='1' y='1' width='34' height='18' rx='9' fill='%s'/><circle cx='26' cy='10' r='6' fill='%s'/></svg>"
	var edge: Color = p.muted.lerp(p.border, 0.4)
	for dim in [false, true]:
		var suffix := "_disabled" if dim else ""
		var a := 0.45 if dim else 1.0
		t.set_icon("unchecked" + suffix, "CheckBox", _svg(box_off % [_hex(p.sunk), _hex(Color(edge, a))]))
		t.set_icon("checked" + suffix, "CheckBox", _svg(box_on % [_hex(Color(p.accent, a)), _hex(p.accent_text)]))
		t.set_icon("radio_unchecked" + suffix, "CheckBox", _svg(radio_off % [_hex(p.sunk), _hex(Color(edge, a))]))
		t.set_icon("radio_checked" + suffix, "CheckBox", _svg(radio_on % [_hex(p.sunk), _hex(Color(p.accent, a)), _hex(Color(p.accent, a))]))
		for mirror in ["", "_mirrored"]:
			t.set_icon("unchecked" + mirror + suffix, "CheckButton", _svg(switch_off % [_hex(p.surface2), _hex(Color(edge, a)), _hex(Color(p.muted, a))]))
			t.set_icon("checked" + mirror + suffix, "CheckButton", _svg(switch_on % [_hex(Color(p.accent, a)), _hex(p.accent_text)]))


var _textures := {}


func _svg(svg: String) -> ImageTexture:
	if _textures.has(svg):
		return _textures[svg]
	var img := Image.new()
	img.load_svg_from_string(svg, 1.0)
	_textures[svg] = ImageTexture.create_from_image(img)
	return _textures[svg]


func _hex(c: Color) -> String:
	return "#" + c.to_html(c.a < 1.0)


func _panel(t: Theme, name: String, box: StyleBox) -> void:
	t.set_type_variation(name, "PanelContainer")
	t.set_stylebox("panel", name, box)


func _label(t: Theme, name: String, color: Color, size: int, font: Font) -> void:
	t.set_type_variation(name, "Label")
	t.set_color("font_color", name, color)
	t.set_font_size("font_size", name, size)
	t.set_font("font", name, font)


func _rich(t: Theme, name: String, size: int, normal: Font, bold: Font) -> void:
	t.set_type_variation(name, "RichTextLabel")
	t.set_font_size("normal_font_size", name, size)
	t.set_font_size("bold_font_size", name, size)
	t.set_font_size("italics_font_size", name, size)
	t.set_font_size("mono_font_size", name, size - 1)
	t.set_font("normal_font", name, normal)
	t.set_font("bold_font", name, bold)


func _button(t: Theme, name: String, bg: Color, hover: Color, fg: Color, border: Color, radius: int = 8) -> void:
	t.set_type_variation(name, "Button")
	t.set_stylebox("normal", name, _box(bg, radius, border, 14))
	t.set_stylebox("hover", name, _box(hover, radius, border, 14))
	t.set_stylebox("pressed", name, _box(bg.darkened(0.12), radius, border, 14))
	t.set_stylebox("disabled", name, _box(Color(bg, bg.a * 0.5), radius, border, 14))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, name, fg)

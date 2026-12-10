class_name OpenUIIcons
extends RefCounted
## Icons for Icon("name") and every component with an icon slot. The model
## writes Lucide names, so the addon bundles the Lucide icon font (ISC
## license, icons/lucide/) and maps names to its glyphs. The default themes
## list the font as a fallback, so a glyph renders inside any Label or Button.
##
## Add your own names with OpenUIIcons.aliases["coin"] = "coins", or any
## character with OpenUIIcons.custom["mana"] = "✦".

const FONT_PATH := "res://addons/openui/icons/lucide/lucide.woff2"
const CODEPOINTS_PATH := "res://addons/openui/icons/lucide/lucide_codepoints.json"

## Extra names that point at a Lucide icon (older Lucide names, common words).
static var aliases: Dictionary = {
	"home": "house", "edit": "pencil", "close": "x", "trash": "trash-2", "dollar": "dollar-sign",
	"check-circle": "circle-check", "x-circle": "circle-x", "alert-triangle": "triangle-alert",
	"alert-circle": "circle-alert", "help-circle": "circle-help", "question": "circle-help",
	"info-circle": "info", "circle-info": "info", "bar-chart": "chart-bar", "bar-chart-2": "chart-column",
	"line-chart": "chart-line", "pie-chart": "chart-pie", "more-horizontal": "ellipsis",
	"more-vertical": "ellipsis-vertical", "grid": "grid-3x3", "user-circle": "circle-user",
	"play-circle": "circle-play", "plus-circle": "circle-plus", "minus-circle": "circle-minus",
	"unlock": "lock-open", "money": "banknote", "cart": "shopping-cart", "potion": "flask-conical",
	"dice": "dices", "tree": "tree-pine", "tram": "tram-front", "wand": "wand-sparkles", "magic": "wand-sparkles",
	"warning": "triangle-alert", "error": "circle-x", "success": "circle-check",
}

## Names mapped straight to a character, for icons Lucide does not have.
static var custom: Dictionary = {}

## Icon used for a category when the name is unknown.
static var category_icons: Dictionary = {
	"status": "circle", "arrows": "arrow-right", "navigation": "compass", "commerce": "shopping-cart",
	"finance": "dollar-sign", "weather": "cloud", "communication": "mail", "people": "user",
	"time": "clock", "media": "play", "files": "file", "travel": "plane", "food": "utensils",
	"health": "heart-pulse", "development": "code", "gaming": "gamepad-2", "security": "lock",
	"charts": "chart-bar", "general": "circle",
}

static var _codepoints: Dictionary
static var _font: FontFile


## The bundled Lucide font.
static func font() -> FontFile:
	if _font == null:
		_font = load(FONT_PATH)
		if _font.fallbacks.is_empty():
			_font.fallbacks = [SystemFont.new()]
	return _font


## Makes [param label] draw with the icon font first, so a Lucide glyph never
## picks up a private-use character from the system font.
static func use_icon_font(label: Control) -> void:
	label.add_theme_font_override(&"font", font())


## True when [param icon_name] resolves to a Lucide glyph.
static func has_icon(icon_name: String) -> bool:
	return _codepoint(_normalize(icon_name)) > 0


## Glyph for an Icon element or an icon name, or [param fallback].
static func glyph(icon: Variant, fallback: String = "") -> String:
	var icon_name := ""
	var category := ""
	if OpenUIValues.is_element(icon):
		var props: Dictionary = icon["props"]
		icon_name = str(props["name"]) if props.get("name") != null else ""
		category = str(props["category"]) if props.get("category") != null else ""
	elif icon is String:
		icon_name = icon
	icon_name = _normalize(icon_name)
	if custom.has(icon_name):
		return custom[icon_name]
	var cp := _codepoint(icon_name)
	if cp == 0 and category_icons.has(category.to_lower()):
		cp = _codepoint(category_icons[category.to_lower()])
	if cp == 0:
		return fallback if fallback != "" else ("•" if icon_name != "" else "")
	return String.chr(cp)


static func _normalize(icon_name: String) -> String:
	icon_name = icon_name.strip_edges().to_snake_case().replace("_", "-").replace(" ", "-")
	return icon_name.trim_prefix("lucide-").trim_suffix("-icon")


static func _codepoint(icon_name: String) -> int:
	if icon_name == "":
		return 0
	if _codepoints.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CODEPOINTS_PATH))
		_codepoints = data if data is Dictionary else {"": 0}
	if aliases.has(icon_name):
		icon_name = aliases[icon_name]
	if _codepoints.has(icon_name):
		return int(_codepoints[icon_name])
	for suffix in ["-2", "-3", "-circle", "-square", "-round", "s"]:
		var base := icon_name.trim_suffix(suffix)
		if base != icon_name and _codepoints.has(base):
			return int(_codepoints[base])
	return 0

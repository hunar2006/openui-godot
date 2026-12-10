class_name OpenUIIcons
extends RefCounted
## Maps lucide icon names (what the model writes in Icon("...")) to Unicode
## glyphs that render with any font, so icons work with no icon font bundled.
## Add your own with OpenUIIcons.glyphs["my-icon"] = "★".

static var glyphs: Dictionary = {
	"check": "✓", "circle-check": "✓", "check-circle": "✓", "badge-check": "✓", "square-check": "☑",
	"x": "✕", "circle-x": "✕", "x-circle": "✕", "close": "✕",
	"plus": "+", "circle-plus": "+", "minus": "−", "circle-minus": "−",
	"info": "ℹ", "circle-info": "ℹ", "help-circle": "?", "circle-help": "?", "circle-question-mark": "?",
	"alert-triangle": "⚠", "triangle-alert": "⚠", "alert-circle": "!", "circle-alert": "!", "octagon-alert": "!",
	"star": "★", "heart": "♥", "thumbs-up": "👍", "thumbs-down": "👎", "smile": "☺",
	"arrow-right": "→", "arrow-left": "←", "arrow-up": "↑", "arrow-down": "↓",
	"arrow-up-right": "↗", "arrow-down-right": "↘", "external-link": "↗", "link": "🔗",
	"chevron-right": "›", "chevron-left": "‹", "chevron-up": "˄", "chevron-down": "˅",
	"trending-up": "↗", "trending-down": "↘", "activity": "∿", "bar-chart": "▥", "chart-bar": "▥",
	"chart-line": "📈", "chart-pie": "◔", "pie-chart": "◔", "line-chart": "📈",
	"home": "⌂", "house": "⌂", "search": "⌕", "settings": "⚙", "cog": "⚙", "menu": "☰", "filter": "⏷",
	"mail": "✉", "inbox": "✉", "send": "➤", "phone": "☎", "message-circle": "💬", "message-square": "💬",
	"user": "👤", "users": "👥", "user-plus": "👤", "user-round": "👤",
	"calendar": "📅", "calendar-days": "📅", "clock": "🕒", "timer": "⏱", "hourglass": "⌛", "alarm-clock": "⏰",
	"map-pin": "📍", "map": "🗺", "globe": "🌐", "compass": "🧭", "navigation": "➤", "plane": "✈", "car": "🚗",
	"train": "🚆", "bus": "🚌", "ship": "🚢", "bike": "🚲", "rocket": "🚀",
	"sun": "☀", "moon": "☾", "cloud": "☁", "cloud-rain": "☂", "umbrella": "☂", "snowflake": "❄", "zap": "⚡",
	"flame": "🔥", "droplet": "💧", "wind": "≋", "thermometer": "🌡", "leaf": "🍃", "tree": "🌳", "flower": "✿",
	"dollar-sign": "$", "euro": "€", "pound-sterling": "£", "credit-card": "💳", "wallet": "👛",
	"shopping-cart": "🛒", "shopping-bag": "🛍", "tag": "🏷", "gift": "🎁", "package": "📦", "store": "🏪", "coins": "🪙",
	"file": "📄", "file-text": "📄", "folder": "📁", "book": "📖", "book-open": "📖", "bookmark": "🔖", "clipboard": "📋",
	"pencil": "✎", "edit": "✎", "pen": "✎", "trash": "🗑", "trash-2": "🗑", "copy": "⧉", "download": "⤓", "upload": "⤒",
	"save": "💾", "printer": "🖶", "share": "⇪", "share-2": "⇪", "refresh-cw": "⟳", "rotate-cw": "⟳", "repeat": "⟲",
	"lock": "🔒", "unlock": "🔓", "key": "🔑", "shield": "🛡", "shield-check": "🛡", "eye": "👁", "eye-off": "⊘",
	"bell": "🔔", "flag": "⚑", "award": "🏅", "trophy": "🏆", "crown": "♛", "target": "◎", "sparkles": "✨",
	"music": "♪", "play": "▶", "pause": "⏸", "square": "■", "circle": "●", "image": "🖼", "camera": "📷", "video": "🎥",
	"mic": "🎤", "volume-2": "🔊", "headphones": "🎧", "gamepad": "🎮", "gamepad-2": "🎮", "dice": "🎲",
	"code": "</>", "terminal": ">_", "cpu": "▣", "database": "🛢", "server": "▤", "wifi": "📶", "battery": "🔋",
	"laptop": "💻", "monitor": "🖥", "smartphone": "📱", "bug": "🐞", "git-branch": "⑂", "layers": "◫",
	"briefcase": "💼", "building": "🏢", "graduation-cap": "🎓", "lightbulb": "💡", "puzzle": "🧩", "wrench": "🔧",
	"hammer": "🔨", "sword": "⚔", "swords": "⚔", "axe": "🪓", "shield-half": "🛡", "gem": "💎", "scroll": "📜",
	"potion": "⚗", "flask-conical": "⚗", "beaker": "⚗", "skull": "☠", "ghost": "👻", "coffee": "☕", "utensils": "🍴",
	"pizza": "🍕", "apple": "🍎", "beer": "🍺", "wine": "🍷", "heart-pulse": "♥", "stethoscope": "⚕", "pill": "💊",
	"dumbbell": "🏋", "ticket": "🎟", "percent": "%", "hash": "#", "at-sign": "@", "list": "☰", "grid": "▦",
	"layout-grid": "▦", "more-horizontal": "⋯", "ellipsis": "⋯", "more-vertical": "⋮", "log-out": "⇥", "log-in": "⇤",
}

## Fallback glyphs by topical category, used when the name is unknown.
static var category_glyphs: Dictionary = {
	"status": "●", "arrows": "→", "navigation": "→", "commerce": "🛒", "finance": "$", "weather": "☁",
	"communication": "✉", "people": "👤", "time": "🕒", "media": "▶", "files": "📄", "travel": "✈",
	"food": "🍴", "health": "♥", "development": "</>", "gaming": "🎮", "security": "🔒", "charts": "▥",
}


## Glyph for an Icon element, an icon name, or null.
static func glyph(icon: Variant, fallback: String = "•") -> String:
	var icon_name := ""
	var category := ""
	if OpenUIValues.is_element(icon):
		icon_name = str(icon["props"].get("name", "")) if icon["props"].get("name") != null else ""
		category = str(icon["props"].get("category", "")) if icon["props"].get("category") != null else ""
	elif icon is String:
		icon_name = icon
	icon_name = icon_name.strip_edges().to_lower().replace("_", "-").replace(" ", "-")
	if icon_name.begins_with("lucide-"):
		icon_name = icon_name.substr(7)
	if glyphs.has(icon_name):
		return glyphs[icon_name]
	for suffix in ["-2", "-3", "-circle", "-square", "-round"]:
		if icon_name.ends_with(suffix) and glyphs.has(icon_name.trim_suffix(suffix)):
			return glyphs[icon_name.trim_suffix(suffix)]
	if category_glyphs.has(category.to_lower()):
		return category_glyphs[category.to_lower()]
	return fallback if icon_name == "" else fallback

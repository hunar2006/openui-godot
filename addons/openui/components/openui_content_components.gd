class_name OpenUIContentComponents
extends RefCounted
## Builders for content components: text, markdown, callouts, images, code,
## tags, icons and lists.

const TEXT_SIZES := {"small": &"OpenUITextSmall", "default": &"OpenUIText", "large": &"OpenUITextLarge",
	"small-heavy": &"OpenUITextSmallHeavy", "large-heavy": &"OpenUITextLargeHeavy"}
const TONES := {"info": "Info", "warning": "Warning", "error": "Error", "success": "Success",
	"neutral": "Neutral", "danger": "Danger"}

static var _mono: SystemFont


## A RichTextLabel set up for markdown. Links fire @OpenUrl-style actions.
static func make_rich_text(variation: StringName = &"OpenUIText", ctx: OpenUIRenderContext = null) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.theme_type_variation = variation
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.selection_enabled = true
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if ctx != null:
		rt.meta_clicked.connect(func(meta: Variant) -> void:
			ctx.trigger("", {"steps": [{"type": "open_url", "url": str(meta)}]}, "", false))
	return rt


## Sets markdown text, skipping the work when it did not change.
static func set_markdown(rt: RichTextLabel, markdown: String) -> void:
	if OpenUIComponentBuilder.meta(rt, &"openui_md") == markdown:
		return
	rt.set_meta(&"openui_md", markdown)
	rt.text = OpenUIMarkdown.to_bbcode(markdown)


static func make_label(variation: StringName = &"", wrap := true) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A round badge drawn in a tone's color, with a centered "Glyph" label.
## Used by Steps and IconText. Set the tone with set_badge_tone().
static func make_badge(diameter: float) -> Control:
	var badge := Control.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(diameter, diameter)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.draw.connect(func() -> void:
		var tone_name: String = OpenUIComponentBuilder.meta(badge, &"openui_tone") if badge.has_meta(&"openui_tone") else "Info"
		var c := badge.get_theme_color(StringName(TONE_COLORS.get(tone_name, "info")), &"OpenUI")
		var r := minf(badge.size.x, badge.size.y) / 2.0 - 1.0
		badge.draw_circle(badge.size / 2.0, r, Color(c, 0.16))
		badge.draw_arc(badge.size / 2.0, r, 0.0, TAU, 64, Color(c, 0.5), 1.0, true))
	var glyph := Label.new()
	glyph.name = "Glyph"
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	OpenUIIcons.use_icon_font(glyph)
	badge.add_child(glyph)
	return badge


static func set_badge_tone(badge: Control, tone_name: String) -> void:
	badge.set_meta(&"openui_tone", tone_name)
	(badge.get_child(0) as Label).theme_type_variation = StringName("OpenUITagText" + tone_name)
	badge.queue_redraw()


const TONE_COLORS := {"Info": "info", "Success": "success", "Warning": "warning", "Danger": "danger", "Error": "danger", "Neutral": "muted"}


static func tone(variant: String, fallback := "Neutral") -> String:
	return TONES.get(variant, fallback)


static func mono_font() -> Font:
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["monospace", "DejaVu Sans Mono", "Consolas", "Menlo", "Courier New"])
	return _mono


static func set_compact(node: Control) -> void:
	node.set_meta(OpenUILayoutComponents.COMPACT_META, true)


class TextContentBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		return OpenUIContentComponents.make_rich_text(&"OpenUIText", ctx)

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		node.theme_type_variation = OpenUIContentComponents.TEXT_SIZES.get(str_prop(props, "size", "default"), &"OpenUIText")
		OpenUIContentComponents.set_markdown(node as RichTextLabel, str_prop(props, "text"))


class MarkDownRendererBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		var rt := OpenUIContentComponents.make_rich_text(&"OpenUIText", ctx)
		rt.name = "Text"
		panel.add_child(rt)
		return panel

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		node.theme_type_variation = OpenUILayoutComponents.CardBuilder.VARIANTS.get(str_prop(props, "variant", "clear"), &"OpenUICardClear")
		OpenUIContentComponents.set_markdown(node.get_node("Text") as RichTextLabel, str_prop(props, "textMarkdown"))


class CardHeaderBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var title := OpenUIContentComponents.make_label(&"OpenUITitle")
		title.name = "Title"
		box.add_child(title)
		var sub := OpenUIContentComponents.make_label(&"OpenUIMuted")
		sub.name = "Subtitle"
		box.add_child(sub)
		return box

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var title := node.get_node("Title") as Label
		title.text = str_prop(props, "title")
		title.visible = title.text != ""
		var sub := node.get_node("Subtitle") as Label
		sub.text = str_prop(props, "subtitle")
		sub.visible = sub.text != ""


class InlineHeaderBuilder extends CardHeaderBuilder:
	func create(props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := super.create(props, ctx)
		(box.get_node("Title") as Label).theme_type_variation = &"OpenUIBold"
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		super.update(node, {"title": props.get("heading"), "subtitle": props.get("description")}, ctx)


class CalloutBuilder extends OpenUIComponentBuilder:
	var text_callout := false

	func _init(p_text_callout := false) -> void:
		text_callout = p_text_callout

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		var row := HBoxContainer.new()
		row.name = "Row"
		row.add_theme_constant_override("separation", ctx.gap("s"))
		panel.add_child(row)
		var icon := OpenUIContentComponents.make_label(&"OpenUIIcon", false)
		icon.name = "Icon"
		OpenUIIcons.use_icon_font(icon)
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.name = "Col"
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var title := OpenUIContentComponents.make_label(&"OpenUIBold")
		title.name = "Title"
		col.add_child(title)
		var desc := OpenUIContentComponents.make_rich_text(&"OpenUIText", ctx)
		desc.name = "Description"
		col.add_child(desc)
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var variant := str_prop(props, "variant", "neutral" if text_callout else "info")
		var t := OpenUIContentComponents.tone(variant, "Info")
		node.theme_type_variation = StringName("OpenUICallout" + t)
		var icon := node.get_node("Row/Icon") as Label
		icon.text = OpenUIIcons.glyph({"Info": "info", "Warning": "triangle-alert", "Error": "circle-x", "Danger": "octagon-alert", "Success": "circle-check", "Neutral": "message-circle"}.get(t, "info"))
		icon.theme_type_variation = StringName("OpenUITagText" + t)
		var title := node.get_node("Row/Col/Title") as Label
		title.text = str_prop(props, "title")
		title.visible = title.text != ""
		OpenUIContentComponents.set_markdown(node.get_node("Row/Col/Description") as RichTextLabel, str_prop(props, "description"))
		_visibility(node, props, ctx)

	# Callout's optional $visible binding: hidden when false, auto dismissed
	# 3 seconds after it becomes visible (same as the React library).
	func _visibility(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var binding: Variant = props.get("visible")
		var timer := node.get_node_or_null("Dismiss") as Timer
		if text_callout or not ctx.is_binding(binding):
			if timer != null:
				timer.stop()
			node.visible = true
			return
		var v: Variant = ctx.read(binding, false)
		var shown: bool = (v is bool and v) or (v is String and v == "true")
		node.visible = shown
		if timer == null:
			timer = Timer.new()
			timer.name = "Dismiss"
			timer.one_shot = true
			node.add_child(timer)
			timer.timeout.connect(func() -> void: ctx.write(node.get_meta(&"openui_visible"), false))
		node.set_meta(&"openui_visible", binding)
		if not shown:
			timer.stop()
		elif timer.is_stopped() and node.is_inside_tree():
			timer.start(3.0)


class ImageBuilder extends OpenUIComponentBuilder:
	var height := 200.0

	func _init(p_height := 200.0) -> void:
		height = p_height

	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var img := OpenUIRemoteImage.new()
		img.custom_minimum_size = Vector2(0, height)
		img.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return img

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var img := node as OpenUIRemoteImage
		img.alt = str_prop(props, "alt")
		img.url = str_prop(props, "src")
		img.tooltip_text = img.alt


class ImageGalleryBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", ctx.gap("s"))
		flow.add_theme_constant_override("v_separation", ctx.gap("s"))
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return flow

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var images := array_prop(props, "images").filter(func(i: Variant) -> bool: return i is Dictionary)
		while node.get_child_count() > images.size():
			var last := node.get_child(node.get_child_count() - 1)
			node.remove_child(last)
			last.queue_free()
		for i in images.size():
			var img: OpenUIRemoteImage
			if i < node.get_child_count():
				img = node.get_child(i) as OpenUIRemoteImage
			else:
				img = OpenUIRemoteImage.new()
				img.custom_minimum_size = Vector2(160, 120)
				img.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				img.gui_input.connect(_on_thumb_input.bind(img))
				node.add_child(img)
			var data: Dictionary = images[i]
			img.alt = str(data.get("alt", "")) if data.get("alt") != null else ""
			img.url = str(data.get("src", "")) if data.get("src") != null else ""
			var details: Variant = data.get("details")
			img.tooltip_text = img.alt + ("\n" + str(details) if details != null else "")

	func _on_thumb_input(event: InputEvent, img: OpenUIRemoteImage) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var popup := PopupPanel.new()
			var box := VBoxContainer.new()
			var big := OpenUIRemoteImage.new()
			big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			big.custom_minimum_size = Vector2(640, 420)
			big.alt = img.alt
			big.url = img.url
			box.add_child(big)
			var caption := OpenUIContentComponents.make_label(&"OpenUIMuted")
			caption.text = img.tooltip_text
			box.add_child(caption)
			popup.add_child(box)
			popup.popup_hide.connect(popup.queue_free)
			img.add_child(popup)
			popup.popup_centered()


class CodeBlockBuilder extends OpenUIComponentBuilder:
	const KEYWORDS := ["func", "function", "def", "class", "return", "if", "else", "elif", "for", "while", "var",
		"let", "const", "import", "from", "export", "new", "true", "false", "null", "None", "True", "False",
		"self", "this", "extends", "static", "async", "await", "in", "match", "and", "or", "not", "public",
		"private", "int", "float", "bool", "string", "void", "struct", "fn", "pub", "use", "SELECT", "FROM", "WHERE"]

	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		panel.theme_type_variation = &"OpenUICodeBlock"
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := VBoxContainer.new()
		box.name = "Box"
		panel.add_child(box)
		var header := HBoxContainer.new()
		header.name = "Header"
		box.add_child(header)
		var lang := OpenUIContentComponents.make_label(&"OpenUISmall", false)
		lang.name = "Language"
		lang.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(lang)
		var code := TextEdit.new()
		var copy := Button.new()
		copy.theme_type_variation = &"OpenUIButtonTertiary"
		copy.text = "Copy code"
		copy.pressed.connect(func() -> void: DisplayServer.clipboard_set(code.text))
		header.add_child(copy)
		code.name = "Code"
		code.editable = false
		code.scroll_fit_content_height = true
		code.wrap_mode = TextEdit.LINE_WRAPPING_NONE
		code.add_theme_font_override("font", OpenUIContentComponents.mono_font())
		code.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		code.add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
		code.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var hl := CodeHighlighter.new()
		hl.number_color = Color("#f2a65a")
		hl.symbol_color = Color("#a9b1d6")
		hl.function_color = Color("#7aa2f7")
		hl.member_variable_color = Color("#c0caf5")
		for k in KEYWORDS:
			hl.add_keyword_color(k, Color("#bb9af7"))
		hl.add_color_region("\"", "\"", Color("#9ece6a"))
		hl.add_color_region("'", "'", Color("#9ece6a"))
		hl.add_color_region("#", "", Color("#6b7089"), true)
		hl.add_color_region("//", "", Color("#6b7089"), true)
		code.syntax_highlighter = hl
		box.add_child(code)
		return panel

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		(node.get_node("Box/Header/Language") as Label).text = str_prop(props, "language").to_upper()
		var code := node.get_node("Box/Code") as TextEdit
		var text := str_prop(props, "codeString")
		if code.text != text:
			code.text = text


class TagBuilder extends OpenUIComponentBuilder:
	const FONT_SIZES := {"sm": 11, "md": 13, "lg": 15}

	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		OpenUIContentComponents.set_compact(panel)
		var row := HBoxContainer.new()
		row.name = "Row"
		row.add_theme_constant_override("separation", 4)
		panel.add_child(row)
		var icon := OpenUIContentComponents.make_label(&"", false)
		icon.name = "Icon"
		OpenUIIcons.use_icon_font(icon)
		row.add_child(icon)
		var text := OpenUIContentComponents.make_label(&"", false)
		text.name = "Text"
		row.add_child(text)
		return panel

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var t := OpenUIContentComponents.tone(str_prop(props, "variant", "neutral"))
		node.theme_type_variation = StringName("OpenUITag" + t)
		var fs: int = FONT_SIZES.get(str_prop(props, "size", "md"), 13)
		var icon := node.get_node("Row/Icon") as Label
		icon.visible = props.get("icon") != null
		icon.text = OpenUIIcons.glyph(props.get("icon"))
		var text := node.get_node("Row/Text") as Label
		text.text = str_prop(props, "text")
		for l: Label in [icon, text]:
			l.theme_type_variation = StringName("OpenUITagText" + t)
			l.add_theme_font_size_override("font_size", fs)


class TagBlockBuilder extends OpenUIComponentBuilder:
	var _tag := TagBuilder.new()

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", ctx.gap("xs"))
		flow.add_theme_constant_override("v_separation", ctx.gap("xs"))
		return flow

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var tags := array_prop(props, "tags")
		while node.get_child_count() > tags.size():
			var last := node.get_child(node.get_child_count() - 1)
			node.remove_child(last)
			last.queue_free()
		for i in tags.size():
			if i >= node.get_child_count():
				node.add_child(_tag.create({}, ctx))
			var tag_props := {"text": OpenUIValues.display(tags[i]), "size": props.get("size", "md")}
			if OpenUIValues.is_element(tags[i]):
				tag_props = tags[i]["props"]
			_tag.update(node.get_child(i) as Control, tag_props, ctx)


class IconBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var l := OpenUIContentComponents.make_label(&"OpenUIIcon", false)
		OpenUIContentComponents.set_compact(l)
		return l

	func update(node: Control, _props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var l := node as Label
		l.text = OpenUIIcons.glyph(ctx.current)
		l.tooltip_text = str_prop(ctx.current.get("props", {}), "name")


class LabelBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		return OpenUIContentComponents.make_label(&"OpenUIBold")

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		(node as Label).text = str_prop(props, "text")


class EntityListBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("xs"))
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var small := str_prop(props, "size", "default") == "small"
		var rows: Array = []
		if not small and props.get("header") is Dictionary:
			rows.append([props["header"], "header"])
		for r in array_prop(props, "rows"):
			if r is Dictionary:
				rows.append([r, "row"])
		if not small and props.get("footer") is Dictionary:
			rows.append([props["footer"], "footer"])
		while node.get_child_count() > rows.size():
			var last := node.get_child(node.get_child_count() - 1)
			node.remove_child(last)
			last.queue_free()
		for i in rows.size():
			var row: HBoxContainer
			if i < node.get_child_count():
				row = node.get_child(i) as HBoxContainer
			else:
				row = HBoxContainer.new()
				var left := OpenUIContentComponents.make_label()
				left.name = "Left"
				left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(left)
				var right := OpenUIContentComponents.make_label(&"", false)
				right.name = "Right"
				right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				row.add_child(right)
				node.add_child(row)
			var data: Dictionary = rows[i][0]
			var kind: String = rows[i][1]
			var left_l := row.get_node("Left") as Label
			var right_l := row.get_node("Right") as Label
			left_l.text = OpenUIValues.display(data.get("left"))
			right_l.text = OpenUIValues.display(data.get("right"))
			var strong := kind != "row"
			left_l.theme_type_variation = &"OpenUIBold" if strong else (&"OpenUISmall" if small else &"OpenUIMuted")
			right_l.theme_type_variation = &"OpenUIBold" if strong or data.get("rightVariant") == "number" else &""
			if data.get("rightVariant") == "number":
				right_l.add_theme_font_override("font", OpenUIContentComponents.mono_font())
			else:
				right_l.remove_theme_font_override("font")
		ctx.sync_children(node, [])


class ListBlockBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("xs"))
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		ctx.sync_children(node, props.get("items"))
		var image_mode := str_prop(props, "variant", "number") == "image"
		var small := str_prop(props, "size", "default") == "small"
		var n := 0
		for c in node.get_children():
			if c.has_node("Row/Number"):
				n += 1
				var number := c.get_node("Row/Number") as Label
				number.text = str(n)
				var has_image: bool = (c.get_node("Row/Image") as Control).get_meta(&"openui_has_image", false)
				number.visible = not (image_mode and has_image)
				(c.get_node("Row/Image") as Control).visible = image_mode and has_image
				(c.get_node("Row/Text/Subtitle") as Control).visible = not small and (c.get_node("Row/Text/Subtitle") as Label).text != ""


class ListItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var button := Button.new()
		button.theme_type_variation = &"OpenUIListItem"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.name = "Row"
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.add_theme_constant_override("separation", ctx.gap("s"))
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(row)
		var number := OpenUIContentComponents.make_label(&"OpenUIMuted", false)
		number.name = "Number"
		number.custom_minimum_size.x = 22
		row.add_child(number)
		var image := OpenUIRemoteImage.new()
		image.name = "Image"
		image.custom_minimum_size = Vector2(40, 40)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.visible = false
		row.add_child(image)
		var col := VBoxContainer.new()
		col.name = "Text"
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		var title := OpenUIContentComponents.make_label(&"OpenUIBold", false)
		title.name = "Title"
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(title)
		var sub := OpenUIContentComponents.make_label(&"OpenUISmall", false)
		sub.name = "Subtitle"
		sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(sub)
		var action_label := OpenUIContentComponents.make_label(&"OpenUIMuted", false)
		action_label.name = "ActionLabel"
		row.add_child(action_label)
		for c in [number, col, title, sub, action_label]:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.pressed.connect(func() -> void:
			var action: Variant = OpenUIComponentBuilder.meta(button, &"openui_action")
			if action != null:
				ctx.trigger(str(button.get_meta(&"openui_label", "")), action, "", false))
		return button

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var button := node as Button
		var title := str_prop(props, "title")
		(node.get_node("Row/Text/Title") as Label).text = title
		var sub := node.get_node("Row/Text/Subtitle") as Label
		sub.text = str_prop(props, "subtitle")
		var img_data: Variant = props.get("image")
		var image := node.get_node("Row/Image") as OpenUIRemoteImage
		image.set_meta(&"openui_has_image", img_data is Dictionary)
		if img_data is Dictionary:
			image.url = OpenUIValues.display(img_data.get("src"))
			image.alt = OpenUIValues.display(img_data.get("alt"))
		var action: Variant = props.get("action")
		var action_text := str_prop(props, "actionLabel") if action != null else ""
		(node.get_node("Row/ActionLabel") as Label).text = (action_text + "  ›") if action_text != "" else ("›" if action != null else "")
		if action != null:
			button.set_meta(&"openui_action", action)
		elif button.has_meta(&"openui_action"):
			button.remove_meta(&"openui_action")
		button.set_meta(&"openui_label", title)
		button.mouse_filter = Control.MOUSE_FILTER_STOP if action != null else Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_ALL if action != null else Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if action != null else Control.CURSOR_ARROW
		button.custom_minimum_size.y = 56 if sub.text != "" else 40

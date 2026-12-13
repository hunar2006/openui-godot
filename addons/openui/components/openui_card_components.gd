class_name OpenUICardComponents
extends RefCounted
## Builders for the rich card blocks (Snippet, Overview, Context, Composite,
## Visual) and their building blocks (Text, BoldText, IconText, ImageText,
## ImageTextLarge and the metric indicators).

const TEXT_SIZES := {"xs": 12, "sm": 14, "md": 16, "lg": 20}
const ICON_SIZES := {"xs": 22, "s": 28, "sm": 28, "m": 36, "md": 36, "l": 44, "lg": 44, "xl": 56}


static func trend_text(trend: Variant) -> String:
	if not trend is Dictionary or not OpenUIValues.is_number(trend.get("value")):
		return ""
	var up: bool = trend.get("direction", "up") == "up"
	var icon := OpenUIIcons.glyph("trending-up" if up else "trending-down")
	return icon + (" +" if up else " -") + OpenUIValues.format_number(absf(float(trend["value"]))) + "%"


static func trend_variation(trend: Variant) -> StringName:
	return &"OpenUINegative" if trend is Dictionary and trend.get("direction") == "down" else &"OpenUIPositive"


## Text and BoldText.
class TextBuilder extends OpenUIComponentBuilder:
	var bold := false

	func _init(p_bold := false) -> void:
		bold = p_bold

	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		var value := OpenUIContentComponents.make_label(&"OpenUIBold" if bold else &"")
		value.name = "Value"
		box.add_child(value)
		var sub := OpenUIContentComponents.make_label(&"OpenUIMuted")
		sub.name = "Subtext"
		box.add_child(sub)
		return box

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var value := node.get_node("Value") as Label
		value.text = str_prop(props, "value")
		value.add_theme_font_size_override("font_size", OpenUICardComponents.TEXT_SIZES.get(str_prop(props, "size", "md"), 16))
		if str_prop(props, "variant") == "number":
			value.add_theme_font_override("font", OpenUIContentComponents.mono_font())
		var sub := node.get_node("Subtext") as Label
		sub.text = str_prop(props, "subtext")
		sub.visible = sub.text != ""
		var sv := str_prop(props, "subtextVariant", "text")
		sub.theme_type_variation = &"OpenUIMuted"
		if sv == "metric":
			if sub.text.strip_edges().begins_with("-"):
				sub.theme_type_variation = &"OpenUINegative"
			elif sub.text.strip_edges().begins_with("+"):
				sub.theme_type_variation = &"OpenUIPositive"


class IconTextBuilder extends OpenUIComponentBuilder:
	func variant_key(props: Dictionary) -> String:
		return str_prop(props, "layout", "horizontal")

	func create(props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box: BoxContainer = VBoxContainer.new() if str_prop(props, "layout") == "vertical" else HBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("s"))
		box.add_child(OpenUIContentComponents.make_badge(36))
		box.add_child(OpenUICardComponents._title_block())
		return box

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var variant := str_prop(props, "iconVariant", "neutral")
		var t: String = {"inverted": "Info", "filled": "Info", "soft": "Neutral"}.get(variant, OpenUIContentComponents.tone(variant))
		var badge := node.get_node("Badge") as Control
		OpenUIContentComponents.set_badge_tone(badge, t)
		var size: int = OpenUICardComponents.ICON_SIZES.get(str_prop(props, "iconSize", "m"), 36)
		badge.custom_minimum_size = Vector2(size, size)
		var glyph := badge.get_node("Glyph") as Label
		glyph.text = OpenUIIcons.glyph(props.get("icon"))
		glyph.add_theme_font_size_override("font_size", int(size * 0.5))
		OpenUICardComponents._set_title_block(node.get_node("TitleBlock"), props)


class ImageTextBuilder extends OpenUIComponentBuilder:
	func variant_key(props: Dictionary) -> String:
		return str_prop(props, "layout", "horizontal")

	func create(props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box: BoxContainer = VBoxContainer.new() if str_prop(props, "layout") == "vertical" else HBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("s"))
		var img := OpenUIRemoteImage.new()
		img.name = "Image"
		img.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		img.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(img)
		box.add_child(OpenUICardComponents._title_block())
		return box

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var img := node.get_node("Image") as OpenUIRemoteImage
		var s := clampf(num_prop(props, "imageSize", 40.0), 16.0, 160.0)
		img.custom_minimum_size = Vector2(s, s)
		img.url = str_prop(props, "src")
		img.alt = str_prop(props, "alt")
		OpenUICardComponents._set_title_block(node.get_node("TitleBlock"), props)


class ImageTextLargeBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("s"))
		var img := OpenUIRemoteImage.new()
		img.name = "Image"
		img.custom_minimum_size = Vector2(0, 160)
		box.add_child(img)
		box.add_child(OpenUICardComponents._title_block())
		return box

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var img := node.get_node("Image") as OpenUIRemoteImage
		img.url = str_prop(props, "src")
		img.alt = str_prop(props, "alt")
		var p := props.duplicate()
		p["bold"] = true
		OpenUICardComponents._set_title_block(node.get_node("TitleBlock"), p)


static func _title_block() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = "TitleBlock"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	var title := OpenUIContentComponents.make_label()
	title.name = "Title"
	col.add_child(title)
	var sub := OpenUIContentComponents.make_label(&"OpenUIMuted")
	sub.name = "Subtitle"
	col.add_child(sub)
	return col


static func _set_title_block(col: Node, props: Dictionary) -> void:
	var title := col.get_node("Title") as Label
	title.text = OpenUIComponentBuilder.str_prop(props, "title")
	title.theme_type_variation = &"OpenUIBold" if OpenUIComponentBuilder.bool_prop(props, "bold") else &""
	var sub := col.get_node("Subtitle") as Label
	sub.text = OpenUIComponentBuilder.str_prop(props, "subtitle")
	sub.visible = sub.text != ""


class MetricBuilder extends OpenUIComponentBuilder:
	var strikethrough := false

	func _init(p_strike := false) -> void:
		strikethrough = p_strike

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		var row := HFlowContainer.new()
		row.name = "Row"
		row.add_theme_constant_override("h_separation", ctx.gap("s"))
		box.add_child(row)
		var value := OpenUIContentComponents.make_label(&"OpenUIMetric", false)
		value.name = "Value"
		row.add_child(value)
		var prev := RichTextLabel.new()
		prev.name = "Previous"
		prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prev.bbcode_enabled = true
		prev.fit_content = true
		prev.autowrap_mode = TextServer.AUTOWRAP_OFF
		prev.scroll_active = false
		prev.theme_type_variation = &"OpenUITextSmall"
		prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(prev)
		var trend := OpenUIContentComponents.make_label(&"OpenUIPositive", false)
		trend.name = "Trend"
		trend.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(trend)
		var sub := OpenUIContentComponents.make_label(&"OpenUIMuted")
		sub.name = "Subtext"
		if strikethrough:
			box.add_child(sub)
		else:
			sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sub.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(sub)
		return box

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		(node.find_child("Value", true, false) as Label).text = str_prop(props, "value")
		var prev := node.find_child("Previous", true, false) as RichTextLabel
		var pv := str_prop(props, "previousValue")
		prev.visible = strikethrough and pv != ""
		prev.text = "[s]" + OpenUIMarkdown.escape(pv) + "[/s]"
		var trend := node.find_child("Trend", true, false) as Label
		trend.text = OpenUICardComponents.trend_text(props.get("trend"))
		trend.visible = trend.text != ""
		trend.theme_type_variation = OpenUICardComponents.trend_variation(props.get("trend"))
		var sub := node.find_child("Subtext", true, false) as Label
		sub.text = str_prop(props, "subtext")
		sub.visible = sub.text != ""


# ---------------------------------------------------------------------------
# Card blocks

## Adds the clicked item to a block action, like the React library's
## withItemContext: ToAssistant steps get "Selected item: {...}" appended.
static func with_item_context(action: Variant, item: Dictionary) -> Variant:
	var context := {}
	for k in item:
		if item[k] != null:
			context[k] = item[k]
	if action is Dictionary and action.get("steps") is Array:
		if context.is_empty():
			return action
		var suffix := "Selected item: " + JSON.stringify(context, "", false)
		var plan: Dictionary = action.duplicate(true)
		for step in plan["steps"]:
			if step is Dictionary and step.get("type") == "continue_conversation":
				var existing: Variant = step.get("context")
				step["context"] = suffix if existing == null else (existing if existing is String else JSON.stringify(existing)) + "\n" + suffix
		return plan
	return {"steps": [{"type": "continue_conversation", "message": str(context.get("itemTitle", "")), "context": "Selected item: " + JSON.stringify(context, "", false)}]}


class CardBlockBuilder extends OpenUIComponentBuilder:
	var default_layout := "grid"
	var columns := 2

	func _init(p_columns := 2) -> void:
		columns = p_columns

	func variant_key(props: Dictionary) -> String:
		return str_prop(props, "layout", default_layout)

	func create(props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		if str_prop(props, "layout", default_layout) == "carousel":
			var scroll := ScrollContainer.new()
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var row := HBoxContainer.new()
			row.name = "Items"
			scroll.add_child(row)
			return scroll
		var grid := GridContainer.new()
		grid.name = "Items"
		grid.columns = columns
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var holder := MarginContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(grid)
		holder.resized.connect(_resize_grid.bind(holder, grid))
		return holder

	func _resize_grid(holder: Control, grid: GridContainer) -> void:
		var available := maxi(1, int(holder.size.x / 220.0)) if holder.get_meta(&"responsive", true) else columns
		grid.columns = mini(columns, available)

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var items := node.get_node("Items") as Container
		var gap_value: Variant = props.get("gap")
		if gap_value is String and gap_value.ends_with("px") and gap_value.trim_suffix("px").is_valid_float():
			gap_value = clampf(gap_value.to_float(), 0.0, 512.0)
		var gap := int(gap_value) if OpenUIValues.is_number(gap_value) else ctx.gap(gap_value if gap_value is String else "s")
		if items is GridContainer:
			items.add_theme_constant_override("h_separation", gap)
			items.add_theme_constant_override("v_separation", gap)
			node.set_meta(&"responsive", props.get("responsive") != false)
			_resize_grid(node, items)
		else:
			items.add_theme_constant_override("separation", gap)
		ctx.sync_children(items, props.get("items"))
		var action: Variant = null if ctx.streaming else props.get("action")
		var i := 0
		for c in items.get_children():
			var item := c as Control
			item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if items is HBoxContainer:
				item.custom_minimum_size.x = 240
			item.set_meta(&"openui_block_action", action)
			item.set_meta(&"openui_index", i)
			item.set_meta(&"openui_form", ctx.current_form())
			item.focus_mode = Control.FOCUS_ALL if action != null else Control.FOCUS_NONE
			item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if action != null else Control.CURSOR_ARROW
			if not item.has_meta(&"openui_click"):
				item.set_meta(&"openui_click", true)
				item.gui_input.connect(_on_item_input.bind(item, ctx))
			i += 1

	func _on_item_input(event: InputEvent, item: Control, ctx: OpenUIRenderContext) -> void:
		var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if not clicked and not (item.has_focus() and event.is_action_pressed("ui_accept")):
			return
		var action: Variant = OpenUIComponentBuilder.meta(item, &"openui_block_action")
		if action == null:
			return
		var context := OpenUICardComponents._item_context(item.get_meta(&"openui_item", {}), item.get_meta(&"openui_index", 0))
		var title := OpenUIValues.display(context.get("itemTitle", context.get("itemHeaderTitle", context.get("itemBody"))))
		item.accept_event()
		ctx.trigger(title, OpenUICardComponents.with_item_context(action, context), item.get_meta(&"openui_form", ""), false)


static func _item_panel(variation: StringName = &"OpenUICardSunk") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = variation
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return panel


static func _slot(parent: Node, slot_name: String, expand := false) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = slot_name
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	if expand:
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box


static func _props(element: Variant) -> Dictionary:
	return element["props"] if OpenUIValues.is_element(element) else {}


# Build the reference context only on activation, from the latest item props.
static func _item_context(item: Dictionary, index: int) -> Dictionary:
	var props := _props(item)
	var context := {"itemIndex": index, "itemId": props.get("id")}
	match item.get("typeName"):
		"SnippetCardItem":
			var lhs := _props(props.get("lhs"))
			context["itemTitle"] = lhs.get("title")
			context["itemSubtitle"] = lhs.get("subtitle")
			context["itemValue"] = _props(props.get("rhs")).get("value")
		"OverviewCardItem":
			var top := _props(props.get("top"))
			context["itemTitle"] = top.get("title", top.get("value"))
			context["itemSubtitle"] = top.get("subtitle", top.get("subtext"))
			context["itemMetricValue"] = _props(props.get("bottom")).get("value")
		"ContextCardItem":
			var title: Variant = props.get("title")
			context["itemTitle"] = title if title is String else _props(title).get("text")
			context["itemBody"] = props.get("body")
			context["itemBgColor"] = props.get("bgColor")
			context["itemBgImageSrc"] = props.get("bgImageSrc")
			context["itemBgImageAlt"] = props.get("bgImageAlt")
		"CompositeCardItem":
			var header := _props(props.get("header"))
			var footer: Dictionary = props["footer"] if props.get("footer") is Dictionary else {}
			context["itemHeaderTitle"] = header.get("title", header.get("value"))
			context["itemHeaderSubtitle"] = header.get("subtitle", header.get("subtext"))
			context["itemHeaderAlt"] = header.get("alt")
			context["itemBodyCount"] = OpenUIComponentBuilder.array_prop(props, "body").size()
			context["itemFooterPrice"] = _props(footer.get("price")).get("value")
			context["itemFooterButtonLabel"] = _props(footer.get("button")).get("label")
		"VisualCardItem":
			var body := _props(props.get("body"))
			context["itemTag"] = _props(props.get("tag")).get("text")
			context["itemBody"] = body.get("value")
			context["itemBodySubtext"] = body.get("subtext")
			context["itemBgImageSrc"] = props.get("bgImageSrc")
			context["itemBgImageAlt"] = props.get("bgImageAlt")
	return context


class SnippetCardItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := OpenUICardComponents._item_panel()
		var row := HFlowContainer.new()
		row.name = "Row"
		row.add_theme_constant_override("h_separation", ctx.gap("s"))
		panel.add_child(row)
		OpenUICardComponents._slot(row, "Left", true)
		OpenUICardComponents._slot(row, "Right").alignment = BoxContainer.ALIGNMENT_CENTER
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		ctx.sync_child(node.get_node("Row/Left"), props.get("lhs"))
		ctx.sync_child(node.get_node("Row/Right"), props.get("rhs"))


class OverviewCardItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := OpenUICardComponents._item_panel()
		var col := VBoxContainer.new()
		col.name = "Col"
		col.add_theme_constant_override("separation", ctx.gap("s"))
		panel.add_child(col)
		OpenUICardComponents._slot(col, "Top")
		OpenUICardComponents._slot(col, "Bottom")
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		ctx.sync_child(node.get_node("Col/Top"), props.get("top"))
		ctx.sync_child(node.get_node("Col/Bottom"), props.get("bottom"))


## Shared by ContextCardItem and VisualCardItem: a panel with an optional
## background image and content on top.
static func _image_panel(min_height: float) -> PanelContainer:
	var panel := _item_panel()
	panel.clip_contents = true
	panel.custom_minimum_size.y = min_height
	var bg := OpenUIRemoteImage.new()
	bg.name = "Background"
	bg.visible = false
	bg.modulate = Color(1, 1, 1, 0.55)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panel.add_child(bg)
	return panel


static func _set_background(panel: Node, src: Variant, alt: Variant) -> void:
	var bg := panel.get_node("Background") as OpenUIRemoteImage
	bg.visible = src is String and src != ""
	bg.url = src if src is String else ""
	bg.alt = alt if alt is String else ""


class ContextCardItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := OpenUICardComponents._image_panel(0)
		var col := VBoxContainer.new()
		col.name = "Col"
		col.add_theme_constant_override("separation", ctx.gap("xs"))
		panel.add_child(col)
		var title := OpenUIContentComponents.make_label(&"OpenUIMuted")
		title.name = "Title"
		col.add_child(title)
		OpenUICardComponents._slot(col, "TitleTag")
		var body := OpenUIContentComponents.make_rich_text(&"OpenUITextLargeHeavy", ctx)
		body.name = "Body"
		col.add_child(body)
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var t: Variant = props.get("title")
		node.theme_type_variation = &"OpenUICardSunk" if str_prop(props, "bgColor") == "gray" else &"OpenUICard"
		node.set_meta(&"openui_item", ctx.current)
		var title := node.get_node("Col/Title") as Label
		title.visible = t is String
		title.text = t if t is String else ""
		ctx.sync_child(node.get_node("Col/TitleTag"), t if OpenUIValues.is_element(t) else null)
		var body := node.get_node("Col/Body") as RichTextLabel
		OpenUIContentComponents.set_markdown(body, str_prop(props, "body"))
		# A link owns its click. Ordinary text passes clicks to the card.
		body.mouse_filter = Control.MOUSE_FILTER_STOP if body.text.contains("[url") else Control.MOUSE_FILTER_PASS
		OpenUICardComponents._set_background(node, props.get("bgImageSrc"), props.get("bgImageAlt"))


class CompositeCardItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := OpenUICardComponents._item_panel(&"OpenUICard")
		var col := VBoxContainer.new()
		col.name = "Col"
		col.add_theme_constant_override("separation", ctx.gap("s"))
		panel.add_child(col)
		OpenUICardComponents._slot(col, "Header")
		var body := OpenUICardComponents._slot(col, "Body")
		body.add_theme_constant_override("separation", ctx.gap("s"))
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var footer := HBoxContainer.new()
		footer.name = "Footer"
		col.add_child(footer)
		OpenUICardComponents._slot(footer, "Price", true)
		OpenUICardComponents._slot(footer, "Button").alignment = BoxContainer.ALIGNMENT_CENTER
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		ctx.sync_child(node.get_node("Col/Header"), props.get("header"))
		ctx.sync_children(node.get_node("Col/Body"), props.get("body"))
		var footer: Variant = props.get("footer")
		var f: Dictionary = footer if footer is Dictionary else {}
		ctx.sync_child(node.get_node("Col/Footer/Price"), f.get("price"))
		ctx.sync_child(node.get_node("Col/Footer/Button"), f.get("button"))
		(node.get_node("Col/Footer") as Control).visible = not f.is_empty()


class VisualCardItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := OpenUICardComponents._image_panel(200)
		var col := VBoxContainer.new()
		col.name = "Col"
		panel.add_child(col)
		OpenUICardComponents._slot(col, "Tag")
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(spacer)
		var body_panel := PanelContainer.new()
		body_panel.name = "BodyPanel"
		body_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		body_panel.theme_type_variation = &"OpenUICard"
		col.add_child(body_panel)
		OpenUICardComponents._slot(body_panel, "Body")
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		ctx.sync_child(node.get_node("Col/Tag"), props.get("tag"))
		ctx.sync_child(node.get_node("Col/BodyPanel/Body"), props.get("body"))
		OpenUICardComponents._set_background(node, props.get("bgImageSrc"), props.get("bgImageAlt"))

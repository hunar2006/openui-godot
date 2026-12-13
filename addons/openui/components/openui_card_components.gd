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
static func with_item_context(action: Variant, item: Dictionary, label := "") -> Variant:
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
	return {"steps": [{"type": "continue_conversation", "message": label, "context": "Selected item: " + JSON.stringify(context, "", false)}]}


## Set while the left button is down on a card that can be activated.
const PRESSED_META := &"openui_pressed"
## Container widths where the React card blocks drop to two and one columns.
const TWO_COLUMN_WIDTH := 768.0
const ONE_COLUMN_WIDTH := 480.0


## Card grid with the React row rules: a row always fills the width, and a
## lone last card is avoided when three columns fit.
class CardGrid extends Container:
	var max_columns := 3
	var responsive := true
	var gap := 0

	## Cards per row for [param count] cards, at most [param columns] each.
	static func row_sizes(count: int, columns: int) -> Array[int]:
		var out: Array[int] = []
		var left := count
		if columns == 3 and count > 1 and count % 3 == 1:
			left -= 4
		while left >= columns:
			out.append(columns)
			left -= columns
		if columns == 3 and count > 1 and count % 3 == 1:
			out.append_array([2, 2])
		elif left > 0:
			out.insert(ceili(out.size() / 2.0) if columns == 3 else out.size(), left)
		return out

	func _cards() -> Array[Control]:
		var out: Array[Control] = []
		for c in get_children():
			if c is Control and c.visible and not c.is_set_as_top_level():
				out.append(c)
		return out

	func _widest(cards: Array[Control]) -> float:
		var out := 0.0
		for c in cards:
			out = maxf(out, c.get_combined_minimum_size().x)
		return out

	func _columns(widest: float) -> int:
		# A width of zero means no layout has happened yet.
		if not responsive or size.x <= 0.0:
			return max_columns
		var columns := max_columns
		if size.x <= OpenUICardComponents.TWO_COLUMN_WIDTH:
			columns = 1 if size.x <= OpenUICardComponents.ONE_COLUMN_WIDTH else mini(columns, 2)
		while columns > 1 and (size.x - gap * (columns - 1)) / columns < widest:
			columns -= 1
		return columns

	## Places the cards when asked to and returns the height of all rows.
	func _layout(place: bool) -> float:
		var cards := _cards()
		var index := 0
		var y := 0.0
		for count in row_sizes(cards.size(), _columns(_widest(cards))):
			var row := cards.slice(index, index + count)
			index += count
			var height := 0.0
			for c in row:
				height = maxf(height, c.get_combined_minimum_size().y)
			if place:
				var width := maxf(0.0, (size.x - gap * (count - 1)) / count)
				for i in count:
					fit_child_in_rect(row[i], Rect2(i * (width + gap), y, width, height))
			y += height + gap
		return maxf(0.0, y - gap)

	func _get_minimum_size() -> Vector2:
		var cards := _cards()
		var widest := _widest(cards)
		var columns := 1 if responsive else mini(max_columns, cards.size())
		return Vector2(widest * columns + gap * maxi(0, columns - 1), _layout(false))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			_layout(true)
		elif what == NOTIFICATION_RESIZED:
			# Fewer columns need more height.
			update_minimum_size()


class CardBlockBuilder extends OpenUIComponentBuilder:
	## Carousel card widths, wide then narrow, from the React styles.
	const CAROUSEL_WIDTHS := {"OverviewCardBlock": [240, 200], "CompositeCardBlock": [320, 280], "VisualCardBlock": [320, 280]}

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
			scroll.follow_focus = true
			scroll.set_meta(&"openui_widths", CAROUSEL_WIDTHS.get(ctx.current.get("typeName"), [280, 240]))
			var row := HBoxContainer.new()
			row.name = "Items"
			scroll.add_child(row)
			scroll.resized.connect(_resize_carousel.bind(scroll))
			return scroll
		var grid := CardGrid.new()
		grid.name = "Items"
		grid.max_columns = columns
		var holder := MarginContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(grid)
		return holder

	func _resize_carousel(scroll: Control) -> void:
		var widths: Array = scroll.get_meta(&"openui_widths")
		var narrow: bool = scroll.get_meta(&"responsive", true) and scroll.size.x > 0.0 and scroll.size.x <= OpenUICardComponents.ONE_COLUMN_WIDTH
		for c in scroll.get_node("Items").get_children():
			(c as Control).custom_minimum_size.x = widths[1 if narrow else 0]

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var items := node.get_node("Items") as Container
		var gap_value: Variant = props.get("gap")
		if gap_value is String and gap_value.ends_with("px") and gap_value.trim_suffix("px").is_valid_float():
			gap_value = clampf(gap_value.to_float(), 0.0, 512.0)
		var gap := int(gap_value) if OpenUIValues.is_number(gap_value) else ctx.gap(gap_value if gap_value is String else "m")
		var responsive: bool = props.get("responsive") != false
		ctx.sync_children(items, props.get("items"))
		if items is CardGrid:
			var grid := items as CardGrid
			if grid.gap != gap or grid.responsive != responsive:
				grid.gap = gap
				grid.responsive = responsive
				grid.update_minimum_size()
				grid.queue_sort()
		else:
			items.add_theme_constant_override("separation", gap)
			node.set_meta(&"responsive", responsive)
			_resize_carousel(node)
		var action: Variant = props.get("action")
		if ctx.streaming or not OpenUIValues.truthy(action):
			action = null
		var i := 0
		for c in items.get_children():
			var item := c as Control
			item.size_flags_horizontal = Control.SIZE_FILL
			item.set_meta(&"openui_block_action", action)
			item.set_meta(&"openui_index", i)
			item.set_meta(&"openui_form", ctx.current_form())
			item.focus_mode = Control.FOCUS_ALL if action != null else Control.FOCUS_NONE
			item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if action != null else Control.CURSOR_ARROW
			if item.has_meta(&"openui_chevron"):
				# A snippet shows its value in place of the chevron.
				var item_props := OpenUICardComponents._props(item.get_meta(&"openui_item", {}))
				(item.get_meta(&"openui_chevron") as Control).visible = action != null and item_props.get("rhs") == null
			if not item.has_meta(&"openui_click"):
				item.set_meta(&"openui_click", true)
				item.gui_input.connect(_on_item_input.bind(item, ctx))
				item.focus_entered.connect(item.queue_redraw)
				item.focus_exited.connect(item.queue_redraw)
				item.draw.connect(_draw_focus.bind(item))
			i += 1

	func _draw_focus(item: Control) -> void:
		if item.has_focus():
			item.draw_style_box(item.get_theme_stylebox(&"focus", &"Button"), Rect2(Vector2.ZERO, item.size))

	## A click is a press and a release on the same card, as in a browser.
	## Godot sends the release to the control that took the press, so only the
	## release position has to be checked.
	func _on_item_input(event: InputEvent, item: Control, ctx: OpenUIRenderContext) -> void:
		var action: Variant = OpenUIComponentBuilder.meta(item, &"openui_block_action")
		var activated := false
		if event is InputEventMouseButton:
			var mouse := event as InputEventMouseButton
			if mouse.button_index != MOUSE_BUTTON_LEFT:
				return
			if mouse.pressed:
				item.set_meta(OpenUICardComponents.PRESSED_META, action != null)
				return
			activated = item.get_meta(OpenUICardComponents.PRESSED_META, false) and not mouse.canceled and Rect2(Vector2.ZERO, item.size).has_point(mouse.position)
			item.set_meta(OpenUICardComponents.PRESSED_META, false)
		else:
			activated = item.has_focus() and event.is_action_pressed("ui_accept")
		if not activated or action == null:
			return
		var element: Dictionary = item.get_meta(&"openui_item", {})
		var context := OpenUICardComponents._item_context(element, item.get_meta(&"openui_index", 0))
		var label := ""
		for key in ["itemTitle", "itemHeaderTitle", "itemHeaderAlt", "itemBody" if element.get("typeName") == "VisualCardItem" else "", "itemTag", "itemId"]:
			if label == "":
				label = OpenUIValues.display(context.get(key))
		if label == "":
			label = "%s card %d" % [str(element.get("typeName", "")).trim_suffix("CardItem"), int(context["itemIndex"]) + 1]
		item.accept_event()
		ctx.trigger(label, OpenUICardComponents.with_item_context(action, context, label), item.get_meta(&"openui_form", ""), false)


## A copy of an element with some props replaced. Elements are cached between
## renders, so they are never changed in place.
static func with_props(element: Variant, overrides: Dictionary) -> Variant:
	if not OpenUIValues.is_element(element):
		return element
	var copy: Dictionary = element.duplicate()
	copy["props"] = element["props"].duplicate()
	copy["props"].merge(overrides, true)
	return copy


## The chevron of a clickable card. The card block decides when it shows.
static func _add_chevron(panel: Control, parent: Node) -> void:
	var chevron := OpenUIContentComponents.make_label(&"OpenUIMuted", false)
	chevron.name = "Chevron"
	OpenUIIcons.use_icon_font(chevron)
	chevron.text = OpenUIIcons.glyph("chevron-right")
	chevron.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	chevron.visible = false
	parent.add_child(chevron)
	panel.set_meta(&"openui_chevron", chevron)


## Top row of a card. It takes the spare height, which keeps the rest of the
## card at the bottom when cards in a row differ in height.
static func _top_row(panel: Control, col: Node, ctx: OpenUIRenderContext) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "TopRow"
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", ctx.gap("s"))
	col.add_child(row)
	_slot(row, "Top", true)
	_add_chevron(panel, row)
	return row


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
		(row.get_node("Left") as Control).size_flags_stretch_ratio = 2.0
		OpenUICardComponents._slot(row, "Right", true).alignment = BoxContainer.ALIGNMENT_CENTER
		OpenUICardComponents._add_chevron(panel, row)
		(row.get_node("Chevron") as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		ctx.sync_child(node.get_node("Row/Left"), props.get("lhs"))
		var right := node.get_node("Row/Right") as Control
		right.visible = props.get("rhs") != null
		ctx.sync_child(right, OpenUICardComponents.with_props(props.get("rhs"), {"size": "xs"}))
		for l in right.find_children("*", "Label", true, false):
			(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


class OverviewCardItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := OpenUICardComponents._item_panel()
		var col := VBoxContainer.new()
		col.name = "Col"
		col.add_theme_constant_override("separation", ctx.gap("s"))
		panel.add_child(col)
		OpenUICardComponents._top_row(panel, col, ctx)
		OpenUICardComponents._slot(col, "Bottom")
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		ctx.sync_child(node.get_node("Col/TopRow/Top"), props.get("top"))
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
		var top := OpenUICardComponents._top_row(panel, col, ctx).get_node("Top")
		var title := OpenUIContentComponents.make_label(&"OpenUIMuted")
		title.name = "Title"
		top.add_child(title)
		OpenUICardComponents._slot(top, "TitleTag")
		var body := OpenUIContentComponents.make_rich_text(&"OpenUITextLargeHeavy", ctx)
		body.name = "Body"
		# Text can be clicked to select it, but Tab goes from card to card.
		body.focus_mode = Control.FOCUS_CLICK
		# Clicks pass through to the card. A link gets the release first and
		# cancels the card's click.
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		body.meta_clicked.connect(func(_meta: Variant) -> void: panel.set_meta(OpenUICardComponents.PRESSED_META, false))
		col.add_child(body)
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var t: Variant = props.get("title")
		node.theme_type_variation = &"OpenUICardSunk" if str_prop(props, "bgColor") == "gray" else &"OpenUICard"
		node.set_meta(&"openui_item", ctx.current)
		var title := node.get_node("Col/TopRow/Top/Title") as Label
		title.visible = t is String
		title.text = t if t is String else ""
		ctx.sync_child(node.get_node("Col/TopRow/Top/TitleTag"), OpenUICardComponents.with_props(t, {"size": "sm"}) if OpenUIValues.is_element(t) else null)
		var body := node.get_node("Col/Body") as RichTextLabel
		OpenUIContentComponents.set_markdown(body, str_prop(props, "body"))
		body.visible = body.text != ""
		OpenUICardComponents._set_background(node, props.get("bgImageSrc"), props.get("bgImageAlt"))


class CompositeCardItemBuilder extends OpenUIComponentBuilder:
	## Props the React library forces on body content to keep cards compact.
	const COMPACT := {
		"Text": {"size": "xs"}, "BoldText": {"size": "xs"},
		"AreaChart": {"height": 180}, "BarChart": {"height": 180}, "LineChart": {"height": 180},
		"ListBlock": {"size": "small"}, "TagBlock": {"size": "sm"}, "Button": {"size": "small"},
		"EntityList": {"size": "small", "header": null, "footer": null},
	}

	static func _compact(element: Variant) -> Variant:
		if not OpenUIValues.is_element(element) or not COMPACT.has(element["typeName"]):
			return element
		return OpenUICardComponents.with_props(element, COMPACT[element["typeName"]])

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
		var footer := VBoxContainer.new()
		footer.name = "Footer"
		footer.add_theme_constant_override("separation", ctx.gap("s"))
		col.add_child(footer)
		OpenUICardComponents._slot(footer, "Price")
		OpenUICardComponents._slot(footer, "Button")
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		var header := node.get_node("Col/Header") as Control
		header.visible = props.get("header") != null
		ctx.sync_child(header, props.get("header"))
		var body := node.get_node("Col/Body")
		ctx.sync_children(body, array_prop(props, "body").map(_compact))
		var f: Dictionary = props["footer"] if props.get("footer") is Dictionary else {}
		for part: String in ["Price", "Button"]:
			var slot := node.get_node("Col/Footer/" + part) as Control
			var element: Variant = f.get(part.to_lower())
			slot.visible = element != null
			ctx.sync_child(slot, element if part == "Price" else _compact(element))
		(node.get_node("Col/Footer") as Control).visible = f.get("price") != null or f.get("button") != null


class VisualCardItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := OpenUICardComponents._image_panel(280.0)
		var col := VBoxContainer.new()
		col.name = "Col"
		panel.add_child(col)
		OpenUICardComponents._top_row(panel, col, ctx)
		var body_panel := PanelContainer.new()
		body_panel.name = "BodyPanel"
		body_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		body_panel.theme_type_variation = &"OpenUICard"
		col.add_child(body_panel)
		OpenUICardComponents._slot(body_panel, "Body")
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_item", ctx.current)
		ctx.sync_child(node.get_node("Col/TopRow/Top"), OpenUICardComponents.with_props(props.get("tag"), {"size": "sm"}))
		ctx.sync_child(node.get_node("Col/BodyPanel/Body"), props.get("body"))
		OpenUICardComponents._set_background(node, props.get("bgImageSrc"), props.get("bgImageAlt"))

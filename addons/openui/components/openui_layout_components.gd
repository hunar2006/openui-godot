class_name OpenUILayoutComponents
extends RefCounted
## Builders for layout components: Stack, Card, Tabs, Accordion, Steps,
## Carousel, Separator and Modal.

const COMPACT_META := &"openui_compact"


## Applies Stack/Card flex props (gap, justify, align) to a container and
## the size flags of its OpenUI children.
static func apply_flex(box: Container, props: Dictionary, ctx: OpenUIRenderContext, default_gap := "m") -> void:
	var gap := ctx.gap(props.get("gap"), default_gap)
	var row := OpenUIComponentBuilder.str_prop(props, "direction", "column") == "row"
	var justify := OpenUIComponentBuilder.str_prop(props, "justify", "start")
	var align := OpenUIComponentBuilder.str_prop(props, "align", "")
	var alignment: int = {"center": 1, "end": 2}.get(justify, 0)
	if box is FlowContainer:
		box.add_theme_constant_override("h_separation", gap)
		box.add_theme_constant_override("v_separation", gap)
		(box as FlowContainer).alignment = alignment as FlowContainer.AlignmentMode
	elif box is BoxContainer:
		box.add_theme_constant_override("separation", gap)
		(box as BoxContainer).alignment = alignment as BoxContainer.AlignmentMode
	var kids: Array[Control] = []
	for c in box.get_children():
		if c is Control and c.has_meta(OpenUIRenderContext.KEY_META):
			kids.append(c)
	var cross: int = {"start": Control.SIZE_SHRINK_BEGIN, "center": Control.SIZE_SHRINK_CENTER,
		"end": Control.SIZE_SHRINK_END, "baseline": Control.SIZE_SHRINK_CENTER, "stretch": Control.SIZE_FILL}.get(align, -1)
	for i in kids.size():
		var c := kids[i]
		var compact: bool = c.get_meta(COMPACT_META, false)
		var main := Control.SIZE_FILL
		if justify in ["between", "around", "evenly"]:
			var pos := Control.SIZE_SHRINK_CENTER
			if justify == "between" and kids.size() > 1:
				pos = Control.SIZE_SHRINK_BEGIN if i == 0 else (Control.SIZE_SHRINK_END if i == kids.size() - 1 else Control.SIZE_SHRINK_CENTER)
			main = Control.SIZE_EXPAND | pos
		elif row and not compact:
			main = Control.SIZE_EXPAND_FILL
		var cross_flag := cross
		if cross_flag < 0:
			cross_flag = Control.SIZE_SHRINK_BEGIN if (compact and not row) else Control.SIZE_FILL
		if row:
			c.size_flags_horizontal = main
			c.size_flags_vertical = cross_flag
		else:
			c.size_flags_vertical = main
			c.size_flags_horizontal = cross_flag


static func make_flex(props: Dictionary) -> Container:
	var row := OpenUIComponentBuilder.str_prop(props, "direction", "column") == "row"
	var box: Container
	if row and OpenUIComponentBuilder.bool_prop(props, "wrap"):
		box = HFlowContainer.new()
	elif row:
		box = HBoxContainer.new()
	else:
		box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


static func flex_key(props: Dictionary) -> String:
	return OpenUIComponentBuilder.str_prop(props, "direction", "column") + ("w" if OpenUIComponentBuilder.bool_prop(props, "wrap") else "")


class StackBuilder extends OpenUIComponentBuilder:
	func variant_key(props: Dictionary) -> String:
		return OpenUILayoutComponents.flex_key(props)

	func create(props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		return OpenUILayoutComponents.make_flex(props)

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		ctx.sync_children(node, props.get("children"))
		OpenUILayoutComponents.apply_flex(node as Container, props, ctx)


class CardBuilder extends OpenUIComponentBuilder:
	const VARIANTS := {"card": &"OpenUICard", "sunk": &"OpenUICardSunk", "clear": &"OpenUICardClear"}

	func variant_key(props: Dictionary) -> String:
		return OpenUILayoutComponents.flex_key(props)

	func create(props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var body := OpenUILayoutComponents.make_flex(props)
		body.name = "Body"
		panel.add_child(body)
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.theme_type_variation = VARIANTS.get(str_prop(props, "variant", "card"), &"OpenUICard")
		var body := node.get_node("Body") as Container
		ctx.sync_children(body, props.get("children"))
		OpenUILayoutComponents.apply_flex(body, props, ctx)


class TabsBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var tabs := TabContainer.new()
		tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.use_hidden_tabs_for_min_size = true
		return tabs

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var tabs := node as TabContainer
		ctx.sync_children(tabs, props.get("items"))
		for i in tabs.get_tab_count():
			var title: String = tabs.get_tab_control(i).get_meta(&"openui_title", "")
			tabs.set_tab_title(i, title if title != "" else "Tab %d" % (i + 1))


class TabItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var margin := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 8)
		var box := VBoxContainer.new()
		box.name = "Content"
		margin.add_child(box)
		return margin

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_title", str_prop(props, "trigger", str_prop(props, "value")))
		var box := node.get_node("Content") as VBoxContainer
		box.add_theme_constant_override("separation", ctx.gap("m"))
		ctx.sync_children(box, props.get("content"))


class AccordionBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("xs"))
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		ctx.sync_children(node, props.get("items"))
		# Until the user toggles something, keep the first section open.
		var i := 0
		for c in node.get_children():
			if not c.has_node("Box/Header"):
				continue
			var header := c.get_node("Box/Header") as Button
			if not header.has_meta(&"openui_user"):
				header.set_pressed_no_signal(i == 0)
				AccordionItemBuilder.apply(header, i == 0)
			i += 1


class AccordionItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		panel.theme_type_variation = &"OpenUICardSunk"
		var box := VBoxContainer.new()
		box.name = "Box"
		panel.add_child(box)
		var header := Button.new()
		header.name = "Header"
		header.flat = true
		header.toggle_mode = true
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		box.add_child(header)
		var content := VBoxContainer.new()
		content.name = "Content"
		content.add_theme_constant_override("separation", ctx.gap("s"))
		content.visible = false
		box.add_child(content)
		header.toggled.connect(func(on: bool) -> void:
			header.set_meta(&"openui_user", true)
			apply(header, on))
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var header := node.get_node("Box/Header") as Button
		header.set_meta(&"openui_trigger", str_prop(props, "trigger", str_prop(props, "value")))
		apply(header, header.button_pressed)
		ctx.sync_children(node.get_node("Box/Content"), props.get("content"))

	static func apply(header: Button, on: bool) -> void:
		header.text = ("▾  " if on else "▸  ") + str(header.get_meta(&"openui_trigger", ""))
		(header.get_parent().get_node("Content") as Control).visible = on


class StepsBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("m"))
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		ctx.sync_children(node, props.get("items"))
		var n := 0
		for c in node.get_children():
			if c.has_node("Badge/Number"):
				n += 1
				(c.get_node("Badge/Number") as Label).text = str(n)


class StepsItemBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", ctx.gap("m"))
		var badge := PanelContainer.new()
		badge.name = "Badge"
		badge.theme_type_variation = &"OpenUITagInfo"
		badge.custom_minimum_size = Vector2(28, 28)
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var number := Label.new()
		number.name = "Number"
		number.theme_type_variation = &"OpenUITagTextInfo"
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_child(number)
		row.add_child(badge)
		var col := VBoxContainer.new()
		col.name = "Text"
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := Label.new()
		title.name = "Title"
		title.theme_type_variation = &"OpenUIBold"
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(title)
		var details := OpenUIContentComponents.make_rich_text(&"OpenUIText")
		details.name = "Details"
		col.add_child(details)
		row.add_child(col)
		return row

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		(node.get_node("Text/Title") as Label).text = str_prop(props, "title")
		OpenUIContentComponents.set_markdown(node.get_node("Text/Details") as RichTextLabel, str_prop(props, "details"))


class CarouselBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var scroll := ScrollContainer.new()
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.name = "Slides"
		row.add_theme_constant_override("separation", ctx.gap("m"))
		scroll.add_child(row)
		return scroll

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var slides := array_prop(props, "children")
		var row := node.get_node("Slides") as HBoxContainer
		var variation: StringName = &"OpenUICardSunk" if str_prop(props, "variant", "card") == "sunk" else &"OpenUICard"
		while row.get_child_count() > slides.size():
			var last := row.get_child(row.get_child_count() - 1)
			row.remove_child(last)
			last.queue_free()
		for i in slides.size():
			var panel: PanelContainer
			if i < row.get_child_count():
				panel = row.get_child(i) as PanelContainer
			else:
				panel = PanelContainer.new()
				panel.custom_minimum_size = Vector2(280, 0)
				var box := VBoxContainer.new()
				box.name = "Body"
				box.add_theme_constant_override("separation", ctx.gap("s"))
				panel.add_child(box)
				row.add_child(panel)
			panel.theme_type_variation = variation
			ctx.sync_children(panel.get_node("Body"), slides[i])


class SeparatorBuilder extends OpenUIComponentBuilder:
	func variant_key(props: Dictionary) -> String:
		return str_prop(props, "orientation", "horizontal")

	func create(props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		return VSeparator.new() if str_prop(props, "orientation") == "vertical" else HSeparator.new()


class ModalBuilder extends OpenUIComponentBuilder:
	const WIDTHS := {"sm": 380, "md": 540, "lg": 760}

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var anchor := Control.new()
		anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var popup := PopupPanel.new()
		popup.name = "Popup"
		var box := VBoxContainer.new()
		box.name = "Box"
		box.add_theme_constant_override("separation", ctx.gap("m"))
		popup.add_child(box)
		var header := HBoxContainer.new()
		header.name = "Header"
		var title := Label.new()
		title.name = "Title"
		title.theme_type_variation = &"OpenUITitle"
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(title)
		var close := Button.new()
		close.name = "Close"
		close.text = "✕"
		close.flat = true
		header.add_child(close)
		box.add_child(header)
		var content := VBoxContainer.new()
		content.name = "Content"
		content.add_theme_constant_override("separation", ctx.gap("m"))
		box.add_child(content)
		anchor.add_child(popup)
		var on_close := func() -> void:
			popup.hide()
			ctx.write(anchor.get_meta(&"openui_open"), false)
		close.pressed.connect(on_close)
		popup.popup_hide.connect(func() -> void: ctx.write(anchor.get_meta(&"openui_open"), false))
		return anchor

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.set_meta(&"openui_open", props.get("open"))
		var popup := node.get_node("Popup") as PopupPanel
		(popup.get_node("Box/Header/Title") as Label).text = str_prop(props, "title")
		var content := popup.get_node("Box/Content") as VBoxContainer
		content.custom_minimum_size.x = WIDTHS.get(str_prop(props, "size", "md"), 540)
		ctx.sync_children(content, props.get("children"))
		var want_open := OpenUIValues.truthy(ctx.read(props.get("open"), false))
		if want_open and not popup.visible and node.is_inside_tree():
			popup.popup_centered.call_deferred()
		elif not want_open and popup.visible:
			popup.hide()

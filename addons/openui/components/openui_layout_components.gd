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
	if box is FlowContainer and justify == "between" and ctx.current.get("typeName") == "Stack":
		justify = "start"
	var distributed := justify in ["between", "around", "evenly"]
	if distributed or box.has_meta(&"openui_distribution"):
		var mode := justify if distributed else ""
		if not box.has_meta(&"openui_distribution"):
			box.sort_children.connect(_distribute.bind(box))
		if box.get_meta(&"openui_distribution", "") != mode:
			box.set_meta(&"openui_distribution", mode)
			box.queue_sort()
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
		if row and not compact and (not distributed or c is RichTextLabel or c.theme_type_variation in CardBuilder.VARIANTS.values()):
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


## Godot can expand equal slots but CSS distributes the remaining space
## between edges. Let the native container size its children before moving them.
static func _distribute(box: Container) -> void:
	var mode: String = box.get_meta(&"openui_distribution", "")
	if mode == "":
		return
	var axis := 1 if box is VBoxContainer else 0
	var rtl := axis == 0 and box.is_layout_rtl()
	var gap := box.get_theme_constant("h_separation" if box is FlowContainer else "separation")
	var line: Array[Control] = []
	var used := 0.0
	for c in box.get_children():
		if not (c is Control and c.visible and c.has_meta(OpenUIRenderContext.KEY_META)):
			continue
		if box is FlowContainer and not line.is_empty() and used + gap + c.size.x > box.size.x:
			_place_line(line, mode, axis, gap, box.size.x, used, rtl)
			line.clear()
			used = 0.0
		used += c.size[axis] + (gap if not line.is_empty() else 0)
		line.append(c)
	if not line.is_empty():
		_place_line(line, mode, axis, gap, box.size[axis], used, rtl)


static func _place_line(line: Array[Control], mode: String, axis: int, gap: int, span: float, used: float, rtl: bool) -> void:
	var edge := 0.0 if mode == "between" else (0.5 if mode == "around" else 1.0)
	var extra := maxf(0.0, span - used) / maxf(1.0, line.size() - 1 + 2 * edge)
	var offset := extra * edge
	for child in line:
		var length := child.size[axis]
		child.position[axis] = roundf(span - offset - length if rtl else offset)
		offset += length + gap + extra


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


static func has_renderable_content(content: Variant) -> bool:
	if content is Array:
		for item in content:
			if has_renderable_content(item):
				return true
		return false
	return content != null and not (content is Dictionary and not OpenUIValues.is_element(content))


static func mark_stream_item(node: Control, content: Variant) -> void:
	var sig: int = hash(content)
	var has_content: bool = has_renderable_content(content)
	var is_new: bool = not node.has_meta(&"openui_sig")
	var changed: bool = (not is_new and int(node.get_meta(&"openui_sig")) != sig) or (is_new and has_content)
	node.set_meta(&"openui_sig", sig)
	node.set_meta(&"openui_new", is_new)
	node.set_meta(&"openui_changed", changed)


static func stream_target_index(items: Array[Control]) -> int:
	var changed_idx := -1
	var new_idx := -1
	for i in items.size():
		var item := items[i]
		if bool(item.get_meta(&"openui_changed", false)):
			changed_idx = i
		if bool(item.get_meta(&"openui_new", false)):
			new_idx = i
	return changed_idx if changed_idx >= 0 else new_idx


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
		var on_user := func(_tab: int) -> void:
			if not bool(tabs.get_meta(&"openui_syncing", false)):
				tabs.set_meta(&"openui_user", true)
		tabs.tab_clicked.connect(on_user)
		tabs.tab_selected.connect(on_user)
		tabs.tab_changed.connect(on_user)
		return tabs

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var tabs := node as TabContainer
		tabs.set_meta(&"openui_syncing", true)
		var selected := tabs.get_current_tab_control() if tabs.get_tab_count() > 0 else null
		ctx.sync_children(tabs, props.get("items"), "value")
		var tab_items: Array[Control] = []
		for i in tabs.get_tab_count():
			var tab := tabs.get_tab_control(i)
			tab_items.append(tab)
			var title: String = str(tab.get_meta(&"openui_title", ""))
			tabs.set_tab_title(i, title if title != "" else "Tab %d" % (i + 1))
		if selected != null and selected.get_parent() == tabs and tabs.get_current_tab_control() != selected:
			tabs.current_tab = tabs.get_tab_idx_from_control(selected)
		if ctx.streaming and not bool(tabs.get_meta(&"openui_user", false)):
			var target := OpenUILayoutComponents.stream_target_index(tab_items)
			if target >= 0 and target < tabs.get_tab_count() and tabs.current_tab != target:
				tabs.current_tab = target
		tabs.set_meta(&"openui_syncing", false)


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
		var trigger := str_prop(props, "trigger")
		if trigger == "":
			trigger = str_prop(props, "value")
		node.set_meta(&"openui_title", trigger)
		var content: Variant = props.get("content")
		OpenUILayoutComponents.mark_stream_item(node, content)
		var box := node.get_node("Content") as VBoxContainer
		box.add_theme_constant_override("separation", ctx.gap("m"))
		ctx.sync_children(box, content)


class AccordionBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.set_meta(&"openui_accordion", true)
		box.add_theme_constant_override("separation", ctx.gap("xs"))
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		ctx.sync_children(node, props.get("items"))
		var items: Array[Control] = []
		for c in node.get_children():
			if c is Control and c.has_node("Box/Header"):
				items.append(c as Control)
		if items.is_empty():
			return
		var user_picked: bool = bool(node.get_meta(&"openui_user", false))
		if not user_picked:
			if ctx.streaming:
				var target := OpenUILayoutComponents.stream_target_index(items)
				if target >= 0:
					node.set_meta(&"openui_open_key", str(items[target].get_meta(OpenUIRenderContext.KEY_META, "")))
				elif not node.has_meta(&"openui_open_key"):
					node.set_meta(&"openui_open_key", str(items[0].get_meta(OpenUIRenderContext.KEY_META, "")))
			elif not node.has_meta(&"openui_open_key"):
				node.set_meta(&"openui_open_key", str(items[0].get_meta(OpenUIRenderContext.KEY_META, "")))
		var open_key: String = str(node.get_meta(&"openui_open_key", ""))
		if not user_picked and open_key != "":
			var found := false
			for item in items:
				if str(item.get_meta(OpenUIRenderContext.KEY_META, "")) == open_key:
					found = true
					break
			if not found:
				open_key = str(items[0].get_meta(OpenUIRenderContext.KEY_META, ""))
				node.set_meta(&"openui_open_key", open_key)
		for item in items:
			var header := item.get_node("Box/Header") as Button
			var is_open := open_key != "" and str(item.get_meta(OpenUIRenderContext.KEY_META, "")) == open_key
			header.set_pressed_no_signal(is_open)
			AccordionItemBuilder.apply(header, is_open)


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
			var acc := panel.get_parent()
			if acc != null and acc.has_meta(&"openui_accordion"):
				acc.set_meta(&"openui_user", true)
				acc.set_meta(&"openui_open_key", str(panel.get_meta(OpenUIRenderContext.KEY_META, "")) if on else "")
				for c in acc.get_children():
					if c.has_node("Box/Header"):
						var h := c.get_node("Box/Header") as Button
						var open_now := on and c == panel
						h.set_pressed_no_signal(open_now)
						AccordionItemBuilder.apply(h, open_now)
			else:
				AccordionItemBuilder.apply(header, on))
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var header := node.get_node("Box/Header") as Button
		var trigger := str_prop(props, "trigger")
		if trigger == "":
			trigger = str_prop(props, "value")
		header.set_meta(&"openui_trigger", trigger)
		apply(header, header.button_pressed)
		var content: Variant = props.get("content")
		OpenUILayoutComponents.mark_stream_item(node, content)
		ctx.sync_children(node.get_node("Box/Content"), content)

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
		var badge := OpenUIContentComponents.make_badge(28)
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		OpenUIContentComponents.set_badge_tone(badge, "Info")
		var number := badge.get_node("Glyph") as Label
		number.name = "Number"
		number.remove_theme_font_override(&"font")
		row.add_child(badge)
		var col := VBoxContainer.new()
		col.name = "Text"
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := Label.new()
		title.name = "Title"
		title.theme_type_variation = &"OpenUIBold"
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(title)
		var details := OpenUIContentComponents.make_rich_text(&"OpenUIText", ctx)
		details.name = "Details"
		col.add_child(details)
		row.add_child(col)
		return row

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		(node.get_node("Text/Title") as Label).text = str_prop(props, "title")
		OpenUIContentComponents.set_markdown(node.get_node("Text/Details") as RichTextLabel, str_prop(props, "details"))


class CarouselBuilder extends OpenUIComponentBuilder:
	const SLIDE_WIDTH := 280.0

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var outer := HBoxContainer.new()
		outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer.add_theme_constant_override("separation", ctx.gap("xs"))
		var prev := Button.new()
		prev.name = "Prev"
		prev.text = OpenUIIcons.glyph("chevron-left", "‹")
		prev.tooltip_text = "Previous"
		prev.theme_type_variation = &"OpenUIButtonSecondary"
		prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prev.visible = false
		outer.add_child(prev)
		var scroll := ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.name = "Slides"
		row.add_theme_constant_override("separation", ctx.gap("m"))
		scroll.add_child(row)
		outer.add_child(scroll)
		var next := Button.new()
		next.name = "Next"
		next.text = OpenUIIcons.glyph("chevron-right", "›")
		next.tooltip_text = "Next"
		next.theme_type_variation = &"OpenUIButtonSecondary"
		next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		next.visible = false
		outer.add_child(next)
		prev.pressed.connect(func() -> void: CarouselBuilder._step_scroll(outer, -1))
		next.pressed.connect(func() -> void: CarouselBuilder._step_scroll(outer, 1))
		var hbar := scroll.get_h_scroll_bar()
		if hbar != null:
			hbar.changed.connect(func() -> void: CarouselBuilder._sync_nav(outer))
			hbar.value_changed.connect(func(_v: float) -> void: CarouselBuilder._sync_nav(outer))
		scroll.resized.connect(func() -> void: CarouselBuilder._sync_nav(outer))
		return outer

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var slides := array_prop(props, "children")
		var row := node.get_node("Scroll/Slides") as HBoxContainer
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
				panel.custom_minimum_size = Vector2(SLIDE_WIDTH, 0)
				var box := VBoxContainer.new()
				box.name = "Body"
				box.add_theme_constant_override("separation", ctx.gap("s"))
				panel.add_child(box)
				row.add_child(panel)
			panel.theme_type_variation = variation
			ctx.sync_children(panel.get_node("Body"), slides[i])
		CarouselBuilder._sync_nav(node)

	static func _step_scroll(outer: Control, dir: int) -> void:
		if not is_instance_valid(outer):
			return
		var scroll := outer.get_node("Scroll") as ScrollContainer
		var row := scroll.get_node("Slides") as HBoxContainer
		var slide_w := SLIDE_WIDTH
		if row.get_child_count() > 0:
			var first := row.get_child(0) as Control
			if first != null and first.size.x > 0.0:
				slide_w = first.size.x
		var step := int(roundf(slide_w)) + row.get_theme_constant("separation")
		var hbar := scroll.get_h_scroll_bar()
		var target := maxi(0, scroll.scroll_horizontal + dir * step)
		if hbar != null and hbar.page > 0.0:
			target = clampi(target, 0, maxi(0, int(ceilf(hbar.max_value - hbar.page))))
		scroll.scroll_horizontal = target
		CarouselBuilder._sync_nav(outer)

	static func _sync_nav(outer: Control) -> void:
		if not is_instance_valid(outer):
			return
		var scroll := outer.get_node("Scroll") as ScrollContainer
		var row := scroll.get_node("Slides") as HBoxContainer
		var prev := outer.get_node("Prev") as Button
		var next := outer.get_node("Next") as Button
		var count := row.get_child_count()
		var hbar := scroll.get_h_scroll_bar()
		var laid_out := hbar != null and hbar.page > 0.0
		var max_scroll := maxf(0.0, hbar.max_value - hbar.page) if laid_out else 0.0
		var show_nav := count > 1 and (not laid_out or max_scroll > 1.0)
		prev.visible = show_nav
		next.visible = show_nav
		var pos := float(scroll.scroll_horizontal)
		prev.disabled = pos <= 0.5
		next.disabled = laid_out and pos >= max_scroll - 0.5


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
		close.text = OpenUIIcons.glyph("x", "✕")
		close.flat = true
		header.add_child(close)
		box.add_child(header)
		var scroll := ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var content := VBoxContainer.new()
		content.name = "Content"
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_theme_constant_override("separation", ctx.gap("m"))
		scroll.add_child(content)
		box.add_child(scroll)
		anchor.add_child(popup)
		var on_dismiss := func() -> void:
			if bool(anchor.get_meta(&"openui_syncing", false)):
				return
			anchor.set_meta(&"openui_should_open", false)
			var open_prop: Variant = OpenUIComponentBuilder.meta(anchor, &"openui_open")
			if ctx.is_binding(open_prop):
				ctx.write(open_prop, false)
			else:
				anchor.set_meta(&"openui_dismissed", true)
		close.pressed.connect(func() -> void:
			on_dismiss.call()
			if popup.visible:
				anchor.set_meta(&"openui_syncing", true)
				popup.hide()
				anchor.set_meta(&"openui_syncing", false))
		popup.popup_hide.connect(on_dismiss)
		content.minimum_size_changed.connect(func() -> void: ModalBuilder._fit_scroll(anchor))
		return anchor

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var open_prop: Variant = props.get("open")
		var is_bound := ctx.is_binding(open_prop)
		node.set_meta(&"openui_open", open_prop)
		var popup := node.get_node("Popup") as PopupPanel
		(popup.get_node("Box/Header/Title") as Label).text = str_prop(props, "title")
		var scroll := popup.get_node("Box/Scroll") as ScrollContainer
		var content := scroll.get_node("Content") as VBoxContainer
		scroll.custom_minimum_size.x = float(WIDTHS.get(str_prop(props, "size", "md"), 540))
		ctx.sync_children(content, props.get("children"))
		ModalBuilder._fit_scroll(node)
		var want_open := OpenUIValues.truthy(ctx.read(open_prop, false))
		if not want_open or is_bound:
			node.set_meta(&"openui_dismissed", false)
		var should_open := want_open and not (not is_bound and bool(node.get_meta(&"openui_dismissed", false)))
		node.set_meta(&"openui_should_open", should_open)
		if should_open and not popup.visible and node.is_inside_tree():
			(func() -> void: ModalBuilder._open_deferred(node, popup)).call_deferred()
		elif not should_open and popup.visible:
			node.set_meta(&"openui_syncing", true)
			popup.hide()
			node.set_meta(&"openui_syncing", false)

	static func _fit_scroll(anchor: Control) -> void:
		if not is_instance_valid(anchor):
			return
		var popup := anchor.get_node("Popup") as PopupPanel
		var scroll := popup.get_node("Box/Scroll") as ScrollContainer
		var content := scroll.get_node("Content") as VBoxContainer
		var max_h := 520.0
		var vp := anchor.get_viewport()
		if vp != null:
			var vh := vp.get_visible_rect().size.y
			if vh > 0.0:
				max_h = clampf(vh * 0.72, 200.0, 680.0)
		var wanted_h := minf(content.get_combined_minimum_size().y, max_h)
		if not is_equal_approx(scroll.custom_minimum_size.y, wanted_h):
			scroll.custom_minimum_size.y = wanted_h
			if popup.visible:
				popup.reset_size()

	static func _open_deferred(anchor: Control, popup: PopupPanel) -> void:
		if is_instance_valid(anchor) and is_instance_valid(popup) and anchor.is_inside_tree() and bool(anchor.get_meta(&"openui_should_open", false)) and not popup.visible:
			ModalBuilder._fit_scroll(anchor)
			popup.popup_centered()

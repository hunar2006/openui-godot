extends RefCounted


func run(t: Object) -> void:
	var ui := OpenUIRenderer.new()
	(t as SceneTree).root.add_child(ui)
	ui.set_text('root = MarkDownRenderer("| Plan | Cost |\\n| :--- | ---: |\\n| **Starter** | 12 |\\n| Pro | 30 |")', true)
	ui.render_now()
	var text := ui.find_children("*", "RichTextLabel", true, false)[0] as RichTextLabel
	var parsed := text.get_parsed_text()
	t.check(parsed.contains("Starter") and parsed.contains("30") and not parsed.contains("|"),
			"Markdown table renders native cells without separators", parsed)
	ui.set_text('root = MarkDownRenderer("```\\n| A | B |\\n| --- | --- |\\n```")', true)
	ui.render_now()
	t.check(text.get_parsed_text().contains("| A | B |"), "table syntax inside code stays literal")
	_test_list(ui, t)
	_test_tab_reorder(ui, t)
	await _test_images(ui, t)
	await _test_gallery(ui, t)
	ui.free()


func _test_list(ui: OpenUIRenderer, t: Object) -> void:
	var messages := []
	ui.assistant_message.connect(func(message: String, _context: Variant, _form: Variant) -> void:
		messages.append(message))
	var items := '[ListItem("Dusk", "Light the lanterns", null, "Join", @ToAssistant("Join the walk")), ListItem("Midnight", "Return", null, "Ignored")]'
	ui.set_text('root = ListBlock(%s, "image", "small")' % items, false)
	ui.render_now()
	var rows := ui.find_children("*", "Button", true, false)
	var first := rows[0] as Button
	var subtitle := first.find_child("Subtitle", true, false) as Label
	t.check(subtitle.visible and subtitle.text == "Light the lanterns", "compact lists keep their subtitles")
	t.check(not (first.find_child("Number", true, false) as Label).visible, "image lists never invent numbers")
	t.check(first.disabled and (rows[1].find_child("ActionLabel", true, false) as Label).text == "",
			"actions wait for completion and a label alone is not an action")
	var compact_height := first.custom_minimum_size.y
	ui.set_text('root = ListBlock(%s, "number")' % items, true)
	ui.render_now()
	var number := first.find_child("Number", true, false) as Label
	t.check(first.is_inside_tree() and number.visible and number.text == "1" and not first.disabled
			and first.custom_minimum_size.y > compact_height, "list rows survive a variant and size change")
	first.pressed.emit()
	t.check(messages == ["Join the walk"], "a list action sends the model's message", str(messages))


func _test_tab_reorder(ui: OpenUIRenderer, t: Object) -> void:
	var a := 'TabItem("day", "Day", [TextContent("Market")])'
	var b := 'TabItem("night", "Night", [ListBlock([ListItem("Lanterns")])])'
	ui.set_text("root = Tabs([%s, %s])" % [a, b], true)
	ui.render_now()
	var tabs := ui.find_children("*", "TabContainer", true, false)[0] as TabContainer
	tabs.current_tab = 1
	var selected := tabs.get_current_tab_control()
	var row := selected.find_child("Title", true, false)
	ui.set_text("root = Tabs([%s, %s])" % [b, a], false)
	ui.render_now()
	t.check(tabs.current_tab == 0 and tabs.get_current_tab_control() == selected,
			"reordering inline tabs keeps the user's selection by TabItem value",
			"selected %d, original page now at %d" % [tabs.current_tab, selected.get_index()])
	t.check(row.is_inside_tree() and row == selected.find_child("Title", true, false),
			"the selected list controls survive a tab reorder")


func _test_images(ui: OpenUIRenderer, t: Object) -> void:
	OpenUIRemoteImage.allow_network = false
	ui.size.x = 450
	ui.set_text('root = Stack([Image("Harbor"), ImageBlock("", "Map")])', false)
	ui.render_now()
	await ui.get_tree().process_frame
	await ui.get_tree().process_frame
	var images := ui.find_children("*", "OpenUIRemoteImage", true, false)
	var photo := images[0] as OpenUIRemoteImage
	var block := images[1] as OpenUIRemoteImage
	t.check(photo.size == Vector2(450, 300) and photo.alt == "Harbor", "Image reserves 3:2 space before the URL arrives", str(photo.size))
	t.check(not block.visible, "ImageBlock without a source takes no space")
	ui.size.x = 300
	ui.set_text('root = Stack([Image("Harbor", "https://example.org/photo.jpg"), ImageBlock("https://example.org/map.png", "Map")])', true)
	ui.render_now()
	await ui.get_tree().process_frame
	await ui.get_tree().process_frame
	t.check(photo.size == Vector2(300, 200) and photo.url.ends_with("photo.jpg"), "Image responds to a narrower parent", str(photo.size))
	t.check(block.visible and block.size.y == 240 and block.tooltip_text == "Map", "ImageBlock uses the reference height and alt text")


func _test_gallery(ui: OpenUIRenderer, t: Object) -> void:
	var images := []
	for i in range(1, 7):
		images.append({"src": "https://example.org/%d.jpg" % i, "alt": "Stop %d" % i, "details": "Day %d" % i})
	ui.set_text("root = ImageGallery(%s)" % JSON.stringify(images), true)
	ui.render_now()
	await ui.get_tree().process_frame
	var show_all: Button
	for btn in ui.find_children("*", "Button", true, false):
		if btn.text == "Show All":
			show_all = btn
	t.check(show_all != null and ui.find_children("*", "OpenUIRemoteImage", true, false).size() == 5,
			"the gallery loads only five previews until Show All")
	if show_all == null:
		return
	show_all.pressed.emit()
	await ui.get_tree().process_frame
	var popup := ui.find_children("*", "PopupPanel", true, false)[0] as PopupPanel
	var photo := popup.find_child("Photo", true, false) as OpenUIRemoteImage
	var next := popup.find_child("Next", true, false) as Button
	var previous := popup.find_child("Previous", true, false) as Button
	t.check(popup.visible and photo.alt == "Stop 1" and previous.disabled, "Show All opens at the first image")
	for i in 5:
		next.pressed.emit()
	t.check(next.disabled and photo.url.ends_with("/6.jpg") and photo.tooltip_text.contains("Day 6"),
			"the gallery reaches images beyond its preview, including details")
	previous.pressed.emit()
	t.check(photo.alt == "Stop 5", "previous updates the open photo")
	images.resize(2)
	ui.set_text("root = ImageGallery(%s)" % JSON.stringify(images), true)
	ui.render_now()
	t.check(photo.alt == "Stop 2" and not show_all.visible, "shrinking a gallery clamps the selected photo")
	popup.hide()

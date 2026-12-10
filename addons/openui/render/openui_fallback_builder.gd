class_name OpenUIFallbackBuilder
extends OpenUIComponentBuilder
## Renders a component that has a schema but no builder: its name, its text
## props and any child elements, so nothing the model wrote is lost.


func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"OpenUICardSunk"
	var box := VBoxContainer.new()
	box.name = "Body"
	panel.add_child(box)
	var title := Label.new()
	title.name = "Title"
	title.theme_type_variation = &"OpenUISmall"
	box.add_child(title)
	var children := VBoxContainer.new()
	children.name = "Children"
	box.add_child(children)
	return panel


func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
	var texts := PackedStringArray()
	var kids: Array = []
	for k in props:
		var v: Variant = props[k]
		if v is String or OpenUIValues.is_number(v):
			texts.append(OpenUIValues.display(v))
		elif OpenUIValues.is_element(v) or (v is Array and v.any(func(x: Variant) -> bool: return OpenUIValues.is_element(x))):
			kids.append(v)
	(node.get_node("Body/Title") as Label).text = "%s  %s" % [ctx.current.get("typeName", "?"), "  ·  ".join(texts)]
	ctx.sync_children(node.get_node("Body/Children"), kids)

class_name OpenUIComponentBuilder
extends RefCounted
## Base class for the objects that turn an OpenUI element into Control nodes.
##
## The renderer calls [method create] once when an element first appears and
## [method update] on every render after that, with fresh props, so nodes are
## reused while the program streams. Register a builder with
## [method OpenUILibrary.register_component] or [method OpenUILibrary.set_builder].
##
## [codeblock]
## class_name RatingBuilder extends OpenUIComponentBuilder
##
## func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
##     return Label.new()
##
## func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
##     node.text = "★".repeat(int(props.get("stars", 0)))
## [/codeblock]


## Returns a string that changes when the element needs a different node type
## (for example Stack switching between row and column). Default: never.
func variant_key(_props: Dictionary) -> String:
	return ""


## Creates the node for an element.
func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
	return Control.new()


## Applies props to a node created by [method create]. Called on every render.
func update(_node: Control, _props: Dictionary, _ctx: OpenUIRenderContext) -> void:
	pass


# Helpers shared by the built in builders.

static func str_prop(props: Dictionary, key: String, fallback: String = "") -> String:
	var v: Variant = props.get(key)
	if v == null:
		return fallback
	return v if v is String else OpenUIValues.display(v)


static func num_prop(props: Dictionary, key: String, fallback: float = 0.0) -> float:
	var v: Variant = props.get(key)
	if OpenUIValues.is_number(v):
		return float(v)
	if v is String and v.is_valid_float():
		return v.to_float()
	return fallback


static func bool_prop(props: Dictionary, key: String, fallback: bool = false) -> bool:
	var v: Variant = props.get(key)
	return v if v is bool else fallback


static func array_prop(props: Dictionary, key: String) -> Array:
	var v: Variant = props.get(key)
	return v if v is Array else []


## Reads node metadata, or null when it is not set.
static func meta(node: Object, key: StringName) -> Variant:
	return node.get_meta(key) if node.has_meta(key) else null

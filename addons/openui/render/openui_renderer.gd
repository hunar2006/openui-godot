@icon("res://addons/openui/icons/openui_renderer.svg")
class_name OpenUIRenderer
extends VBoxContainer
## Renders OpenUI Lang as native Godot Control nodes, live while it streams.
##
## Feed it the text produced so far with [method set_text]; it re-parses,
## diffs by component id and only creates nodes for components that are new,
## so it is cheap to call on every streamed chunk.
## [codeblock]
## var ui := OpenUIRenderer.new()
## add_child(ui)
## ui.assistant_message.connect(func(msg, _ctx, _form): print("user clicked: ", msg))
## ui.set_text('root = Stack([TextContent("Hello"), Button("Hi")])', true)
## [/codeblock]

## Any action fired by the UI, with lang-core's ActionEvent shape:
## {type, params, humanFriendlyMessage, formState, formName}.
signal action(event: Dictionary)
## A @ToAssistant step, or a button without an action. Send [param message]
## to your model as the user's next turn; [param context] and
## [param form_state] carry the hidden data and form values.
signal assistant_message(message: String, context: Variant, form_state: Variant)
## A @OpenUrl step. When [member open_urls] is true, http and https links are
## also opened with OS.shell_open.
signal url_requested(url: String)
## A $variable changed (user input, @Set or @Reset).
signal state_changed(name: String, value: Variant)
## Emitted after each render with the parse result.
signal rendered(result: Dictionary)

const DEFAULT_THEME := "res://addons/openui/theme/openui_theme_dark.tres"

## OpenUI Lang source. Setting it renders it as a complete program, which
## makes the renderer usable straight from the inspector.
@export_multiline var source: String = "":
	set(value):
		source = value
		if is_node_ready():
			set_text(value, true)
## Fade new components in as they arrive.
@export var animate_appear := true
## Open http/https links from @OpenUrl with the system browser.
@export var open_urls := true
## Show parser validation errors under the UI (useful while developing).
@export var show_errors := false
## Apply the bundled OpenUI theme when no theme is set on this node or above.
@export var use_default_theme := true

## The component library (default: the OpenUI default library).
var library: OpenUILibrary:
	get:
		if library == null:
			library = OpenUILibrary.default_library()
		return library
	set(value):
		library = value
		_stream = null
		_context = null
		_rendered_text = ""
## Handles Query()/Mutation() tool calls: func(tool, args) -> result or Signal.
var tool_handler: Callable:
	set(value):
		tool_handler = value
		_queries.handler = value
## Optional separate handler for actions. Keep automatic queries read only.
var mutation_handler: Callable:
	set(value):
		mutation_handler = value
		_queries.mutation_handler = value

var store := OpenUIStore.new()
var _queries := OpenUIQueryManager.new()
var _stream: OpenUIStreamParser
var _context: OpenUIRenderContext
var _evaluator := OpenUIEvaluator.new()
var _result: Dictionary = {}
var _text := ""
var _rendered_text := ""
var _complete := false
var _render_queued := false
var _root_box: VBoxContainer
var _error_label: Label
var _refresh_elapsed: Dictionary = {}


func _init() -> void:
	_root_box = VBoxContainer.new()
	_root_box.name = "Root"
	_root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_root_box)
	_error_label = Label.new()
	_error_label.name = "Errors"
	_error_label.theme_type_variation = &"OpenUIError"
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.visible = false
	add_child(_error_label)
	store.changed.connect(_on_state_changed)
	_queries.updated.connect(queue_render)
	_evaluator.get_state = func(n: String) -> Variant: return store.get_value(n)
	_evaluator.resolve_ref = _resolve_ref


func _ready() -> void:
	if use_default_theme and theme == null and not _has_inherited_theme():
		theme = load(DEFAULT_THEME)
	if source != "" and _text == "":
		set_text(source, true)


func _has_inherited_theme() -> bool:
	var p := get_parent()
	while p != null:
		if p is Control and (p as Control).theme != null:
			return true
		if p is Window and (p as Window).theme != null:
			return true
		p = p.get_parent()
	return false


## Sets the program text received so far. Pass [param complete] = true when
## the stream has ended. Rendering happens once per frame, so calling this on
## every chunk is fine.
func set_text(full_text: String, complete: bool = false) -> void:
	if _stream == null:
		_stream = library.create_stream_parser()
	elif full_text == _text and complete == _complete and not _result.is_empty():
		return
	_text = full_text
	_complete = complete
	_result = _stream.set_text(full_text, complete)
	var decls: Variant = _result.get("stateDeclarations")
	if decls is Dictionary:
		store.declare(decls)
	queue_render()


## Appends a streamed chunk.
func append_text(chunk: String, complete: bool = false) -> void:
	set_text(_text + chunk, complete)


## Marks the stream as finished without new text.
func finish() -> void:
	set_text(_text, true)


func get_text() -> String:
	return _text


func is_streaming() -> bool:
	return not _complete


## The latest parse result (lang-core's ParseResult shape).
func get_result() -> Dictionary:
	return _result


## Removes the rendered UI, state and form values.
func clear() -> void:
	_text = ""
	_rendered_text = ""
	_result = {}
	_complete = false
	_render_queued = false
	_refresh_elapsed.clear()
	if _stream != null:
		_stream.reset()
	store.clear()
	_queries.clear()
	_context = null
	for child in _root_box.get_children():
		_root_box.remove_child(child)
		child.queue_free()
	_error_label.visible = false


func get_state() -> Dictionary:
	return store.snapshot()


## Current tool status for the given query statement, with any error message.
func get_query_status(id: String) -> Dictionary:
	return _queries.query_status(id)


func set_state(var_name: String, value: Variant) -> void:
	store.set_value(var_name if var_name.begins_with("$") else "$" + var_name, value)


## Current values of a Form's fields, {field_name: value}.
func get_form_values(form_name: String = "") -> Dictionary:
	return _ctx().form_values(form_name)


func queue_render() -> void:
	if _render_queued:
		return
	_render_queued = true
	if is_inside_tree():
		_render_deferred.call_deferred()
	else:
		render_now()


func _render_deferred() -> void:
	if _render_queued:
		render_now()


## Renders immediately instead of waiting for the end of the frame.
func render_now() -> void:
	_render_queued = false
	var ctx := _ctx()
	ctx.streaming = not _complete
	ctx.animate = animate_appear
	for form in ctx.forms.values():
		form["fields"] = {}
	var meta: Dictionary = _result.get("meta", {})
	_queries.sync(_result.get("queryStatements", []), _evaluator, _complete and not meta.get("incomplete", false))
	var runtime_errors: Array = []
	var root: Variant = _evaluator.evaluate_root(_result, runtime_errors)
	if ctx.is_valid_element(root):
		ctx.sync_child(_root_box, root)
		_rendered_text = _text
	else:
		var hold_transient := (not _complete) \
			and bool(meta.get("incomplete", false)) \
			and not _result.has("rootExpression") \
			and _rendered_text != "" \
			and _text.begins_with(_rendered_text) \
			and _root_box.get_child_count() > 0
		if not hold_transient:
			ctx.sync_children(_root_box, [])
			_rendered_text = ""
	var errors: Array = meta.get("errors", []) + runtime_errors
	_error_label.visible = show_errors and not errors.is_empty()
	if _error_label.visible:
		var lines := PackedStringArray()
		for e in errors:
			if e is Dictionary:
				lines.append("⚠ " + OpenUIValues.display(e.get("message", "")))
			else:
				lines.append("⚠ " + OpenUIValues.display(e))
		_error_label.text = "\n".join(lines)
	rendered.emit(_result)


func _process(delta: float) -> void:
	if not _complete:
		return
	var queries: Variant = _result.get("queryStatements")
	if not queries is Array:
		return
	for q in queries:
		if not q is Dictionary or not (q.get("statementId") is String):
			continue
		var id: String = q["statementId"]
		var interval := _queries.refresh_interval(id)
		if interval <= 0.0:
			continue
		_refresh_elapsed[id] = float(_refresh_elapsed.get(id, 0.0)) + delta
		if float(_refresh_elapsed[id]) >= interval:
			_refresh_elapsed[id] = 0.0
			_queries.invalidate([id])


func _ctx() -> OpenUIRenderContext:
	if _context == null:
		_context = OpenUIRenderContext.new()
		_context.renderer = self
		_context.library = library
		_context.store = store
		_context.evaluator = _evaluator
		_evaluator.bind_library(library)
	return _context


func _resolve_ref(ref_name: String) -> Variant:
	for m in _result.get("mutationStatements", []):
		if m["statementId"] == ref_name:
			return _queries.mutation_result(ref_name)
	for q in _result.get("queryStatements", []):
		if q["statementId"] == ref_name:
			var defaults: Variant = _evaluator.evaluate(q["defaultsAST"]) if q.get("defaultsAST") is Dictionary else null
			return _queries.query_result(ref_name, defaults)
	return null


func _on_state_changed(var_name: String, value: Variant) -> void:
	state_changed.emit(var_name, value)
	queue_render()


# ---------------------------------------------------------------------------
# Actions (port of lang-core runtime/renderer/actions.ts)

## Runs an action plan. Used by buttons and other interactive components.
func trigger_action(label: String, plan: Variant, form_name: String = "", validate: bool = true) -> void:
	var ctx := _ctx()
	if validate and form_name != "" and not ctx.validate_form(form_name):
		return
	if not (plan is Dictionary and plan.get("steps") is Array):
		_emit_event("continue_conversation", {}, label, form_name)
		return
	for step in plan["steps"]:
		if not step is Dictionary:
			continue
		match step.get("type"):
			"continue_conversation":
				var params := {}
				if step.has("context"):
					params["context"] = step["context"]
				_emit_event("continue_conversation", params, OpenUIValues.display(step.get("message", "")), form_name)
			"open_url":
				_emit_event("open_url", {"url": OpenUIValues.display(step.get("url", ""))}, "", form_name)
			"set":
				var target: String = str(step.get("target", ""))
				if target == "":
					continue
				if step.get("valueAST") is Dictionary:
					store.set_value(target, _evaluator.evaluate(step["valueAST"]))
				else:
					store.set_value(target, step.get("valueAST"))
			"reset":
				var targets: Variant = step.get("targets")
				if targets is Array:
					store.reset(targets)
			"run":
				var stmt_id: String = str(step.get("statementId", ""))
				if stmt_id == "":
					continue
				if OpenUIValues.str_is(step.get("refType"), "mutation"):
					var ok: bool = await _run_mutation(stmt_id)
					if not ok:
						return
				else:
					_queries.invalidate([stmt_id])
			"custom_action":
				var cparams: Variant = step.get("params")
				_emit_event(OpenUIValues.display(step.get("name", "custom")), cparams if cparams is Dictionary else {}, "", form_name)


func _run_mutation(id: String) -> bool:
	if not _complete or _result.get("meta", {}).get("incomplete", false):
		return false
	for m in _result.get("mutationStatements", []):
		if m["statementId"] == id:
			var tool: Variant = _evaluator.evaluate(m["toolAST"]) if m.get("toolAST") is Dictionary else null
			var args: Variant = _evaluator.evaluate(m["argsAST"]) if m.get("argsAST") is Dictionary else {}
			if not tool is String:
				return false
			return await _queries.fire_mutation(id, tool, args if args is Dictionary else {})
	return false


func _emit_event(type: String, params: Dictionary, message: String, form_name: String) -> void:
	var form_state: Variant = _ctx().form_values(form_name) if form_name != "" else null
	var event := {"type": type, "params": params, "humanFriendlyMessage": message, "formState": form_state, "formName": form_name if form_name != "" else null}
	action.emit(event)
	match type:
		"continue_conversation":
			assistant_message.emit(message, params.get("context"), form_state)
		"open_url":
			var url: String = str(params.get("url", ""))
			url_requested.emit(url)
			if open_urls and is_safe_url(url):
				OS.shell_open(url)


static var _http_url := RegEx.create_from_string("(?i)\\Ahttps?://(?:\\[[0-9a-f:]+\\]|[^\\s/?#@:\\\\]+)(?::[0-9]{1,5})?(?:[/?#][^\\s\\\\]*)?\\z")


## Only plain http and https links with a host are opened.
static func is_safe_url(url: String) -> bool:
	return _http_url.search(url) != null

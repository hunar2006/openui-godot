class_name OpenUIMessage
extends RefCounted
## The OpenUI message protocol from lang-core's message.ts: a stored chat
## message holds its content, optional JSON context and attributes between
## marker lines such as `]]>openui:content` and `]]>openui:context`.
##
## [codeblock]
## var parsed := OpenUIMessage.parse(raw_reply, true)   # while streaming
## renderer.set_text(parsed.content)
## var next := OpenUIMessage.action_user_message("Book it", form_state)
## [/codeblock]

const PREFIX := "]]>openui:"

static var _marker: RegEx
static var _retry: RegEx
static var _retry_cut: RegEx
static var _lang_syntax: RegEx


static func _regexes() -> void:
	if _marker != null:
		return
	_marker = RegEx.create_from_string("^\\]\\]>openui:([a-z]+)(?:\\?(.*))?$")
	_retry = RegEx.create_from_string("([^\\n])(?=\\]\\]>openui:content(?:\\?|\\r?\\n|$))")
	_retry_cut = RegEx.create_from_string("[^\\n](\\]\\]>[a-z:]*)$")
	_lang_syntax = RegEx.create_from_string("(^|\\n)\\s*root\\s*=")


## Splits a stored message into [code]{content, context, attributes, end}[/code].
## With [param streaming], a marker line that is still being typed is held back.
static func parse(raw: String, streaming: bool = false) -> Dictionary:
	_regexes()
	if not raw.contains("]]>"):
		var nl := raw.rfind("\n")
		var last := raw.substr(nl + 1)
		var content := raw
		if streaming and last != "" and PREFIX.begins_with(last):
			content = _strip_cr(raw.substr(0, maxi(nl, 0)))
		return {"content": content, "context": null, "attributes": {}, "end": false}

	var text := _retry.sub(raw, "$1\n", true)
	if streaming:
		var cut := _retry_cut.search(text)
		if cut != null and (PREFIX + "content").begins_with(cut.get_string(1)):
			text = text.substr(0, cut.get_start() + 1)
	var lines := text.split("\n")
	var last := lines[lines.size() - 1]
	var held := streaming and last != "" and (last.begins_with(PREFIX) or PREFIX.begins_with(last))
	if held:
		lines.remove_at(lines.size() - 1)

	var sections: Array[Dictionary] = [{"kind": null, "attributes": {}, "lines": []}]
	var end_at := -1
	for i in lines.size():
		var line := lines[i]
		var m := _marker.search(_strip_cr(line))
		if m == null:
			sections[-1]["lines"].append(line)
			continue
		_close(sections)
		if m.get_string(1) == "end":
			end_at = sections.size() - 1
			if i == lines.size() - 2 and lines[i + 1] == "":
				break
			continue
		sections.append({"kind": m.get_string(1), "attributes": _read_attributes(m.get_string(2)), "lines": []})
	if held:
		_close(sections)

	var win := 0
	var ctx := -1
	for i in sections.size():
		if sections[i]["kind"] == "content":
			win = i
		elif sections[i]["kind"] == "context":
			ctx = i
	var context: Variant = null
	if ctx > win:
		var raw_ctx := "\n".join(PackedStringArray(sections[ctx]["lines"]))
		var json := JSON.new()
		context = json.data if json.parse(raw_ctx) == OK else raw_ctx
	return {
		"content": "\n".join(PackedStringArray(sections[win]["lines"])),
		"context": context,
		"attributes": sections[win]["attributes"],
		"end": end_at >= win,
	}


## Writes a stored message with its marker lines (lang-core buildMessage).
static func build(content: String, context: Variant = null, attributes: Dictionary = {}, end: bool = false) -> String:
	var query := PackedStringArray()
	for key in attributes:
		query.append(_encode(str(key)) + "=" + _encode(str(attributes[key])))
	var out := PREFIX + "content" + ("?" + "&".join(query) if not query.is_empty() else "") + "\n" + content
	if context != null:
		out += "\n" + PREFIX + "context\n" + (context if context is String else to_json(context))
	return out + "\n" + PREFIX + "end" if end else out


## The user turn sent for a continue_conversation action, as react-ui's
## OpenUIChat stores it: context is ["User clicked: msg", formState, context?].
static func action_user_message(message: String, form_state: Variant = null, context: Variant = null) -> String:
	var ctx: Array = ["User clicked: " + message]
	if form_state != null or context != null:
		ctx.append(form_state if form_state != null else {})
	if context != null:
		ctx.append(context)
	var built := build(message, ctx)
	return built if message != "" else built.substr(built.find("\n") + 1)


## True when [param content] holds OpenUI Lang: a fenced block or a `root =` line.
static func has_lang_syntax(content: String) -> bool:
	_regexes()
	return content != "" and (content.contains("```openui-lang") or _lang_syntax.search(content) != null)


## JSON text like JavaScript's JSON.stringify: whole floats print without ".0".
static func to_json(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			return OpenUIValues.format_number(v) if is_finite(v) else "null"
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(String(v))
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY:
			var parts := PackedStringArray()
			for item in v:
				parts.append(to_json(item))
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var parts := PackedStringArray()
			for k in v:
				parts.append(JSON.stringify(str(k)) + ":" + to_json(v[k]))
			return "{" + ",".join(parts) + "}"
	return "null"


static func _close(sections: Array[Dictionary]) -> void:
	var body: Array = sections[-1]["lines"]
	if not body.is_empty():
		body[-1] = _strip_cr(body[-1])


static func _strip_cr(s: String) -> String:
	return s.substr(0, s.length() - 1) if s.ends_with("\r") else s


static func _read_attributes(query: String) -> Dictionary:
	var out := {}
	for pair in query.split("&"):
		var eq := pair.find("=")
		var key := _decode(pair if eq == -1 else pair.substr(0, eq))
		if key != "":
			out[key] = "" if eq == -1 else _decode(pair.substr(eq + 1))
	return out


static func _encode(s: String) -> String:
	return s.uri_encode().replace("~", "%7E").replace("%2A", "*").replace("%20", "+")


static func _decode(s: String) -> String:
	return s.replace("+", " ").uri_decode()

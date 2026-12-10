@icon("res://addons/openui/icons/openui_chat_client.svg")
class_name OpenUIChatClient
extends Node
## Streams chat completions from any OpenAI compatible endpoint (Server-Sent
## Events over HTTPClient) and feeds the text to an [OpenUIRenderer] as it
## arrives. Defaults to Nebius Token Factory with Llama 3.3 70B.
##
## The API key is never saved in a scene: set [member api_key] at runtime or
## export NEBIUS_API_KEY (or OPENUI_API_KEY) in the environment.
## With no key, or with [member replay_mode] on, [method replay] streams
## canned answers character by character so everything works offline.
## [codeblock]
## var client := OpenUIChatClient.new()
## client.renderer = $OpenUIRenderer
## add_child(client)
## client.send("Show me a sales dashboard")
## [/codeblock]

## Emitted when a response starts streaming.
signal response_started
## Emitted for every streamed piece of text, with the full text so far.
signal text_received(delta: String, full_text: String)
## Emitted when the response is complete.
signal response_finished(full_text: String)
## Emitted when the request fails (network, HTTP status or API error).
signal request_failed(message: String)

const ENV_KEYS := ["OPENUI_API_KEY", "NEBIUS_API_KEY", "OPENAI_API_KEY"]

## Base URL of the OpenAI compatible API (without /chat/completions).
@export var base_url := "https://api.tokenfactory.nebius.com/v1"
## Model name.
@export var model := "meta-llama/Llama-3.3-70B-Instruct"
@export_range(0.0, 2.0, 0.05) var temperature := 0.3
@export var max_tokens := 4096
## Renderer that receives the streamed text (optional).
@export var renderer: OpenUIRenderer
## Use [method replay] instead of the network.
@export var replay_mode := false
## Replay speed.
@export var replay_chars_per_second := 240.0
## Extra rules appended to the generated system prompt.
@export_multiline var extra_rules := ""
## Replaces the generated system prompt entirely when not empty.
@export_multiline var system_prompt_override := ""
## Send the conversation history with each request.
@export var keep_history := true

## Bearer token. Not exported on purpose, so it never lands in a .tscn.
var api_key := ""
## Component library used to build the system prompt (default library).
var library: OpenUILibrary
## Options for [method OpenUILibrary.prompt], e.g. {"toolCalls": true, "tools": [...]}.
var prompt_options: Dictionary = {}
## Conversation so far: [{"role": "user"|"assistant", "content": String}].
var history: Array[Dictionary] = []

var _http: HTTPClient
var _state := 0 # 0 idle, 1 connecting, 2 requesting, 3 reading
var _body := ""
var _line_buffer := ""
var _raw := PackedByteArray()
var _text := ""
var _status := 0
var _path := ""
var _replay_text := ""
var _replay_pos := 0.0


func _ready() -> void:
	if api_key == "":
		for k in ENV_KEYS:
			if OS.has_environment(k):
				api_key = OS.get_environment(k)
				break


## The system prompt sent to the model, generated from the library the same
## way lang-core's library.prompt() does it.
func get_system_prompt() -> String:
	if system_prompt_override != "":
		return system_prompt_override
	var lib := library if library != null else (renderer.library if renderer != null else OpenUILibrary.default_library())
	var opts := prompt_options.duplicate()
	if extra_rules != "":
		var rules: Array = lib.prompt_options.get("additionalRules", []).duplicate()
		rules.append(extra_rules)
		opts["additionalRules"] = rules
	return lib.prompt(opts)


## True while a response is streaming.
func is_busy() -> bool:
	return _state != 0 or _replay_text != ""


## True when requests would go to the network.
func has_api_key() -> bool:
	return api_key.strip_edges() != ""


## Sends a user message and streams the answer. Falls back to [method replay]
## when there is no key or [member replay_mode] is on, using
## [param replay_text] if given.
func send(message: String, replay_text: String = "") -> void:
	cancel()
	if keep_history:
		history.append({"role": "user", "content": message})
	if replay_mode or not has_api_key():
		replay(replay_text)
		return
	var messages: Array = [{"role": "system", "content": get_system_prompt()}]
	if keep_history:
		messages.append_array(history)
	else:
		messages.append({"role": "user", "content": message})
	_start_request(messages)


## Sends the user turn for a [signal OpenUIRenderer.assistant_message] action
## (a button with @ToAssistant). The form values and context travel with the
## message in the OpenUI message protocol, as react-ui's chat does.
func send_action(message: String, context: Variant = null, form_state: Variant = null, replay_text: String = "") -> void:
	send(OpenUIMessage.action_user_message(message, form_state, context), replay_text)


## Streams [param text] as if a model wrote it.
func replay(text: String) -> void:
	cancel()
	_text = ""
	_replay_text = text
	_replay_pos = 0.0
	if renderer != null:
		renderer.clear()
	response_started.emit()
	if text == "":
		_finish()


## Stops the current response.
func cancel() -> void:
	if _http != null:
		_http.close()
	_http = null
	_state = 0
	_replay_text = ""


func _start_request(messages: Array) -> void:
	var url := base_url.strip_edges().trim_suffix("/")
	var tls := url.begins_with("https://")
	if not tls and not url.begins_with("http://"):
		request_failed.emit("base_url must start with http:// or https://")
		return
	var rest := url.substr(8 if tls else 7)
	var slash := rest.find("/")
	var host_port := rest if slash < 0 else rest.substr(0, slash)
	_path = ("" if slash < 0 else rest.substr(slash)) + "/chat/completions"
	var host := host_port
	var port := 443 if tls else 80
	if host_port.contains(":"):
		host = host_port.get_slice(":", 0)
		port = host_port.get_slice(":", 1).to_int()
	_body = JSON.stringify({"model": model, "messages": messages, "stream": true,
		"temperature": temperature, "max_tokens": max_tokens})
	_http = HTTPClient.new()
	var err := _http.connect_to_host(host, port, TLSOptions.client() if tls else null)
	if err != OK:
		_fail("Could not connect to %s (%s)" % [host, error_string(err)])
		return
	_text = ""
	_line_buffer = ""
	_raw = PackedByteArray()
	_state = 1
	if renderer != null:
		renderer.clear()
	response_started.emit()


func _process(delta: float) -> void:
	if _replay_text != "":
		_replay_pos += delta * replay_chars_per_second
		var n := mini(int(_replay_pos), _replay_text.length())
		if n > _text.length():
			_append(_replay_text.substr(_text.length(), n - _text.length()))
		if n >= _replay_text.length():
			_replay_text = ""
			_finish()
		return
	if _http == null:
		return
	_http.poll()
	var status := _http.get_status()
	match _state:
		1:
			if status == HTTPClient.STATUS_CONNECTED:
				var headers := PackedStringArray(["Content-Type: application/json", "Accept: text/event-stream"])
				if has_api_key():
					headers.append("Authorization: Bearer " + api_key.strip_edges())
				var err := _http.request(HTTPClient.METHOD_POST, _path, headers, _body)
				if err != OK:
					_fail("Request failed: " + error_string(err))
				else:
					_state = 2
			elif status in [HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR]:
				_fail("Could not connect (status %d)" % status)
		2:
			if status == HTTPClient.STATUS_BODY or (status == HTTPClient.STATUS_CONNECTED and _http.has_response()):
				_status = _http.get_response_code()
				_state = 3
			elif status in [HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_DISCONNECTED]:
				_fail("Connection lost")
		3:
			if status == HTTPClient.STATUS_BODY:
				var chunk := _http.read_response_body_chunk()
				if chunk.size() > 0:
					_on_bytes(chunk)
			elif status in [HTTPClient.STATUS_CONNECTED, HTTPClient.STATUS_DISCONNECTED]:
				_end_of_body()


func _on_bytes(chunk: PackedByteArray) -> void:
	if _status != 200:
		_raw.append_array(chunk)
		return
	_raw.append_array(chunk)
	# Only decode up to the last newline so multi-byte characters never split.
	var last_nl := -1
	for i in range(_raw.size() - 1, -1, -1):
		if _raw[i] == 10:
			last_nl = i
			break
	if last_nl < 0:
		return
	_line_buffer += _raw.slice(0, last_nl + 1).get_string_from_utf8()
	_raw = _raw.slice(last_nl + 1)
	var lines := _line_buffer.split("\n")
	_line_buffer = lines[-1]
	for i in lines.size() - 1:
		_on_sse_line(lines[i].strip_edges(false, true))


## Handles one Server-Sent Events line. Public so it can be tested.
func _on_sse_line(line: String) -> void:
	if not line.begins_with("data:"):
		return
	var payload := line.substr(5).strip_edges()
	if payload == "[DONE]":
		return
	var data: Variant = _parse_json(payload)
	if not data is Dictionary:
		return
	if data.get("error") != null:
		var e: Variant = data["error"]
		_fail(str(e.get("message", e)) if e is Dictionary else str(e))
		return
	var choices: Variant = data.get("choices")
	if choices is Array and not choices.is_empty() and choices[0] is Dictionary:
		var d: Variant = choices[0].get("delta", choices[0].get("message"))
		if d is Dictionary and d.get("content") is String:
			_append(d["content"])


func _end_of_body() -> void:
	if _status != 200:
		var body := _raw.get_string_from_utf8()
		var parsed: Variant = _parse_json(body)
		var msg := body.substr(0, 300)
		if parsed is Dictionary and parsed.get("error") != null:
			var e: Variant = parsed["error"]
			msg = str(e.get("message", e)) if e is Dictionary else str(e)
		elif parsed is Dictionary and parsed.get("detail") != null:
			msg = str(parsed["detail"])
		_fail("HTTP %d: %s" % [_status, msg])
		return
	if _line_buffer != "" or _raw.size() > 0:
		_line_buffer += _raw.get_string_from_utf8()
		_raw = PackedByteArray()
		for l in _line_buffer.split("\n"):
			_on_sse_line(l.strip_edges(false, true))
		_line_buffer = ""
	cancel()
	_finish()


func _append(delta: String) -> void:
	_text += delta
	if renderer != null:
		renderer.set_text(_text, false)
	text_received.emit(delta, _text)


func _finish() -> void:
	if keep_history and _text != "":
		history.append({"role": "assistant", "content": _text})
	if renderer != null:
		renderer.set_text(_text, true)
	response_finished.emit(_text)


func _fail(message: String) -> void:
	cancel()
	request_failed.emit(message)


static func _parse_json(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


## Clears the conversation history.
func reset_history() -> void:
	history.clear()

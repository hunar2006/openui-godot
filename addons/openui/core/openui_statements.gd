class_name OpenUIStatements
extends RefCounted
## Text level helpers that run before and around the expression parser:
## preprocessing (fences and comments), auto closing of half typed input, and
## splitting a token stream into `id = expression` statements. Ports of
## lang-core's statements.ts and the preprocessing in parser.ts.

const T = preload("openui_lexer.gd").T


## Closes any open string and brackets so a half streamed statement still
## parses. Returns {"text": String, "was_incomplete": bool}.
static func auto_close(input: String) -> Dictionary:
	var stack: Array[String] = []
	var in_str := ""
	var esc := false
	for i in input.length():
		var c := input[i]
		if esc:
			esc = false
			continue
		if c == "\\" and in_str != "":
			esc = true
			continue
		if in_str != "":
			if c == in_str:
				in_str = ""
			continue
		if c == "\"" or c == "'":
			in_str = c
			continue
		if c == "(" or c == "[" or c == "{":
			stack.append(c)
		elif c == ")" and not stack.is_empty() and stack[-1] == "(":
			stack.pop_back()
		elif c == "]" and not stack.is_empty() and stack[-1] == "[":
			stack.pop_back()
		elif c == "}" and not stack.is_empty() and stack[-1] == "{":
			stack.pop_back()
	var incomplete := in_str != "" or not stack.is_empty()
	if not incomplete:
		return {"text": input, "was_incomplete": false}
	var out := input
	if in_str != "":
		if esc:
			out += "\\"
		out += in_str
	for j in range(stack.size() - 1, -1, -1):
		out += ")" if stack[j] == "(" else ("]" if stack[j] == "[" else "}")
	return {"text": out, "was_incomplete": true}


## Splits tokens into raw statements: {"id", "id_type", "tokens", "start", "end"}.
## A newline at bracket depth 0 ends a statement unless the next line continues
## a ternary with "?".
static func split(tokens: Array[Dictionary]) -> Array[Dictionary]:
	var stmts: Array[Dictionary] = []
	var pos := 0
	var count := tokens.size()
	while pos < count:
		while pos < count and tokens[pos]["t"] == T.NEWLINE:
			pos += 1
		if pos >= count or tokens[pos]["t"] == T.EOF:
			break
		var tok: Dictionary = tokens[pos]
		var tt: int = tok["t"]
		if tt != T.IDENT and tt != T.TYPE and tt != T.STATE_VAR:
			pos = _skip_line(tokens, pos)
			continue
		pos += 1
		if pos >= count or tokens[pos]["t"] != T.EQUALS:
			pos = _skip_line(tokens, pos)
			continue
		pos += 1
		var expr: Array[Dictionary] = []
		var depth := 0
		var ternary_depth := 0
		while pos < count and tokens[pos]["t"] != T.EOF:
			var t: int = tokens[pos]["t"]
			if t == T.NEWLINE and depth <= 0 and ternary_depth <= 0:
				var peek := pos + 1
				while peek < count and tokens[peek]["t"] == T.NEWLINE:
					peek += 1
				var next_t: int = tokens[peek]["t"] if peek < count else T.EOF
				if next_t == T.QUESTION or (next_t == T.COLON and ternary_depth > 0):
					pos += 1
					continue
				break
			if t == T.NEWLINE:
				pos += 1
				continue
			if t == T.LPAREN or t == T.LBRACK or t == T.LBRACE:
				depth += 1
			elif (t == T.RPAREN or t == T.RBRACK or t == T.RBRACE) and depth > 0:
				depth -= 1
			elif t == T.QUESTION and depth == 0:
				ternary_depth += 1
			elif t == T.COLON and depth == 0 and ternary_depth > 0:
				ternary_depth -= 1
			expr.append(tokens[pos])
			pos += 1
		if not expr.is_empty():
			stmts.append({
				"id": tok["v"],
				"id_type": tt,
				"tokens": expr,
				"start": tok["start"],
				"end": tokens[pos]["start"] if pos < count else -1,
			})
	return stmts


static func _skip_line(tokens: Array[Dictionary], pos: int) -> int:
	while pos < tokens.size() and tokens[pos]["t"] != T.NEWLINE and tokens[pos]["t"] != T.EOF:
		pos += 1
	return pos


# ---------------------------------------------------------------------------
# Preprocessing: markdown fences and comments
# ---------------------------------------------------------------------------

static var _statement_start: RegEx
static var _fence_line: RegEx
static var _eq_not_eqeq: RegEx
static var _leading_comment_lines: RegEx


static func _regexes() -> void:
	if _statement_start != null:
		return
	_statement_start = RegEx.create_from_string("^\\s*\\$?[A-Za-z_]\\w*\\s*=(?!=)")
	_fence_line = RegEx.create_from_string("^[ \\t]*```[ \\t]*([\\w.+-]*)[ \\t]*(.*?)[ \\t]*\\r?$")
	_eq_not_eqeq = RegEx.create_from_string("^=(?!=)")
	_leading_comment_lines = RegEx.create_from_string("^(\\s*(//|#)[^\\n]*\\n)+")


static func _starts_statement(line: String) -> bool:
	_regexes()
	return _statement_start.search(line) != null


## Trims the input, extracts OpenUI code from markdown fences, and removes
## comments. Matches lang-core's preprocess(). Passing the same `resume`
## Dictionary for text that only grows skips the lines that are already done.
static func preprocess(input: String, resume: Dictionary = {}) -> String:
	if resume.is_empty():
		resume["fences"] = {}
		resume["comments"] = {}
	var code := strip_fences(input.strip_edges(), resume["fences"])
	return strip_comments(code, resume["comments"]).strip_edges()


## Pulls code out of ``` fences when the model wrapped its answer in markdown.
## `resume` keeps the state after the last finished line; pass it again only
## when `input` extends the previous input.
static func strip_fences(input: String, resume: Dictionary = {}) -> String:
	if not input.contains("```"):
		return input
	_regexes()
	if resume.is_empty():
		# "body" is the list of lines inside the open fence, or null outside.
		resume.merge({"at": 0, "open": false, "depth": 0, "script": false, "body": null, "blocks": [], "outside": []})
	var at: int = resume["at"]
	var lines := input.substr(at).split("\n")
	var last := lines[lines.size() - 1]
	for i in lines.size() - 1:
		_read_fenced_line(lines[i], resume)
	resume["at"] = input.length() - last.length()
	# The last line may still grow, so it is read into a copy.
	var state := resume.duplicate(true)
	_read_fenced_line(last, state)
	var blocks: Array = state["blocks"]
	var outside: Array = state["outside"]
	if state["body"] != null and not state["script"]:
		blocks.append("\n".join(state["body"]))
	for b in blocks:
		if _starts_program(b):
			return "\n".join(blocks)
	var unfenced := false
	for l in outside:
		if _starts_statement(l):
			unfenced = true
			break
	var all_empty := true
	for b in blocks:
		if b.strip_edges() != "":
			all_empty = false
			break
	return "\n".join(outside) if unfenced or all_empty else "\n".join(blocks)


static func _read_fenced_line(line: String, state: Dictionary) -> void:
	var fence: RegExMatch = null if state["open"] else _fence_line.search(line)
	if fence == null:
		if state["script"]:
			return
		if state["body"] != null:
			state["body"].append(line)
		else:
			state["outside"].append(line)
		if state["open"] or state["depth"] > 0 or state["body"] != null or _starts_statement(line):
			_scan_code(line, state)
		return
	state["depth"] = 0
	var tag := fence.get_string(1)
	var rest := fence.get_string(2)
	if state["body"] != null:
		if not state["script"]:
			state["blocks"].append("\n".join(state["body"]))
		state["body"] = null
		state["script"] = false
		return
	if rest.contains("```"):
		return
	var code: Variant = _opener_code(tag, rest)
	state["script"] = tag.to_lower() == "openui-js"
	state["body"] = [] if code == null else [code]


static func _opener_code(tag: String, rest: String) -> Variant:
	if _starts_statement(rest):
		return rest
	if tag != "" and _eq_not_eqeq.search(rest) != null:
		return tag + " " + rest
	return null


static func _scan_code(line: String, state: Dictionary) -> void:
	var i := 0
	while i < line.length():
		var c := line[i]
		if state["open"]:
			if c == "\\":
				i += 1
			elif c == "\"":
				state["open"] = false
		elif c == "\"":
			state["open"] = true
		elif c == "(" or c == "[" or c == "{":
			state["depth"] += 1
		elif (c == ")" or c == "]" or c == "}") and state["depth"] > 0:
			state["depth"] -= 1
		i += 1


static func _starts_program(block: String) -> bool:
	_regexes()
	return _starts_statement(_leading_comment_lines.sub(block, "", false))


## Removes `//` and `#` comments outside of strings. String state carries over
## lines, exactly like the reference. `resume` keeps the result for finished
## lines and is ignored when `input` no longer starts with them.
static func strip_comments(input: String, resume: Dictionary = {}) -> String:
	var done: String = resume.get("input", "")
	var cleaned: String = resume.get("cleaned", "")
	var in_str: String = resume.get("in_str", "")
	if not input.begins_with(done):
		done = ""
		cleaned = ""
		in_str = ""
	var lines := input.substr(done.length()).split("\n")
	var last := lines.size() - 1
	for li in lines.size():
		var line := lines[li]
		if li == last:
			# This line may still grow, so remember everything before it.
			resume["input"] = input.substr(0, input.length() - line.length())
			resume["in_str"] = in_str
			if last > 0:
				cleaned += "\n".join(lines.slice(0, last)) + "\n"
			resume["cleaned"] = cleaned
		var i := 0
		while i < line.length():
			var c := line[i]
			if in_str != "":
				if c == "\\" and i + 1 < line.length():
					i += 2
					continue
				if c == in_str:
					in_str = ""
				i += 1
				continue
			if c == "\"" or c == "'":
				in_str = c
				i += 1
				continue
			if (c == "/" and i + 1 < line.length() and line[i + 1] == "/") or c == "#":
				lines[li] = _trim_end(line.substr(0, i))
				break
			i += 1
	return cleaned + lines[last]


static func _trim_end(s: String) -> String:
	return s.rstrip(" \t\r\n")

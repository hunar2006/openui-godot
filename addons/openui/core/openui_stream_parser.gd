class_name OpenUIStreamParser
extends RefCounted
## Incremental parser for streamed OpenUI Lang (lang-core's createStreamParser).
##
## Every call re-parses the text so far, but statements that are already
## finished (ended by a newline at bracket depth 0) are parsed once and cached.
## Only the pending tail is auto closed and parsed again, so half typed tokens
## never break the tree: unresolved references are dropped until they arrive
## and nodes built from auto closed text are marked "partial".
##
## Elements of finished statements are reused too, so results of one stream
## share them. Treat results as read only.
##
##   var sp := OpenUIStreamParser.new(parser)
##   var result := sp.set_text(text_so_far)      # on every chunk
##   var final := sp.set_text(full_text, true)   # when the stream ends

var parser: OpenUIParser

var _buf := ""
var _cleaned := ""
var _completed_end := 0
var _completed: Dictionary = {}
var _completed_count := 0
## Where preprocessing left off, see OpenUIStatements.preprocess().
var _preprocess_state: Dictionary = {}
## Reusable materialized values, see OpenUIParser.build_result(). Values depend
## on the "incomplete" flag: [0] is for complete text, [1] for incomplete text.
var _reusable: Array[Dictionary] = [{}, {}]
var _tail_re := RegEx.create_from_string("\\$\\w+$")


func _init(p: OpenUIParser) -> void:
	parser = p


## Appends a chunk and returns the parse result for all text so far.
func push(chunk: String, complete: bool = false) -> Dictionary:
	_buf += chunk
	return result(complete)


## Sets the full text so far. Appends when it extends the previous text,
## otherwise starts over.
func set_text(full_text: String, complete: bool = false) -> Dictionary:
	if full_text.length() < _buf.length() or not full_text.begins_with(_buf):
		reset()
	var delta := full_text.substr(_buf.length())
	if delta != "":
		_buf += delta
	return result(complete)


func reset() -> void:
	_buf = ""
	_cleaned = ""
	_preprocess_state.clear()
	_forget_completed()


func _forget_completed() -> void:
	_completed_end = 0
	_completed.clear()
	_completed_count = 0
	_forget_reusable()


func _forget_reusable() -> void:
	_reusable[0].clear()
	_reusable[1].clear()


func _add_statement(text: String) -> void:
	var t := text.strip_edges()
	if t == "":
		return
	for s in OpenUIStatements.split(OpenUILexer.tokenize(t)):
		if _completed.has(s["id"]):
			_forget_reusable() # Rewritten: anything may depend on the old one.
		_completed[s["id"]] = OpenUIParser.classify(s, OpenUIExpressionParser.parse(s["tokens"]))
		_completed_count += 1


func _refresh_cleaned() -> void:
	var next := OpenUIStatements.preprocess(_buf, _preprocess_state)
	if not next.begins_with(_cleaned.substr(0, _completed_end)):
		_forget_completed()
	_cleaned = next


## Moves finished statements into the cache. Returns where the pending
## statement starts.
func _scan_new_completed() -> int:
	var depth := 0
	var ternary := 0
	var in_str := ""
	var esc := false
	var stmt_start := _completed_end
	var n := _cleaned.length()
	var i := _completed_end
	while i < n:
		var c := _cleaned[i]
		if esc:
			esc = false
		elif c == "\\" and in_str != "":
			esc = true
		elif in_str != "":
			if c == in_str:
				in_str = ""
		elif c == "\"" or c == "'":
			in_str = c
		elif c == "(" or c == "[" or c == "{":
			depth += 1
		elif c == ")" or c == "]" or c == "}":
			depth = maxi(0, depth - 1)
		elif c == "?" and depth == 0:
			ternary += 1
		elif c == ":" and depth == 0 and ternary > 0:
			ternary -= 1
		elif c == "\n" and depth <= 0 and ternary <= 0:
			var peek := i + 1
			while peek < n and _cleaned[peek] in [" ", "\t", "\r", "\n"]:
				peek += 1
			if not (peek < n and (_cleaned[peek] == "?" or (_cleaned[peek] == ":" and ternary > 0))):
				var t := _cleaned.substr(stmt_start, i - stmt_start).strip_edges()
				if t != "":
					_add_statement(t)
				stmt_start = i + 1
				_completed_end = i + 1
		i += 1
	return stmt_start


## The parse result for everything received so far.
func result(complete: bool = false) -> Dictionary:
	_refresh_cleaned()
	var pending_start := _scan_new_completed()
	var pending := _cleaned.substr(pending_start).strip_edges()
	if pending == "":
		if _completed_count == 0:
			return OpenUIParser.empty_result()
		return parser.build_result(_completed, false, _completed_count, {}, _completed, _reusable[0])
	var closed := OpenUIStatements.auto_close(pending)
	var incomplete: bool = closed["was_incomplete"]
	var reusable := _reusable[1 if incomplete else 0]
	var stmts := OpenUIStatements.split(OpenUILexer.tokenize(closed["text"]))
	if stmts.is_empty():
		if _completed_count == 0:
			return OpenUIParser.empty_result(incomplete)
		return parser.build_result(_completed, incomplete, _completed_count, {}, _completed, reusable)
	var all := _completed.duplicate()
	var pending_ids := {}
	for s in stmts:
		if _completed.has(s["id"]):
			if incomplete:
				continue
			reusable = {} # Overrides a finished statement for this result only.
		all[s["id"]] = OpenUIParser.classify(s, OpenUIExpressionParser.parse(s["tokens"]))
		pending_ids[s["id"]] = true
	var partial_ref := {}
	if not complete:
		var m := _tail_re.search(_buf)
		if m != null:
			var tail := m.get_string()
			var before := pending.substr(0, pending.length() - tail.length())
			var again := RegEx.create_from_string("\\" + tail + "(?!\\w)")
			if pending.ends_with(tail) and again.search(before) == null:
				partial_ref = {"name": tail, "ids": pending_ids}
	return parser.build_result(all, incomplete, _completed_count + stmts.size(), partial_ref, _completed, reusable)

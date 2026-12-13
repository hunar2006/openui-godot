class_name OpenUIExpressionParser
extends RefCounted
## Pratt parser for one statement's expression tokens. Port of lang-core's
## expressions.ts: it never throws, and a missing closing bracket or a stray
## token degrades to Null instead of failing the whole parse.

const T = preload("openui_lexer.gd").T

const PREC_TERNARY := 1
const PREC_OR := 2
const PREC_AND := 3
const PREC_EQ := 4
const PREC_CMP := 5
const PREC_ADD := 6
const PREC_MUL := 7
const PREC_UNARY := 8
const PREC_MEMBER := 9

const _BINARY := {
	T.PLUS: ["+", PREC_ADD], T.MINUS: ["-", PREC_ADD],
	T.STAR: ["*", PREC_MUL], T.SLASH: ["/", PREC_MUL], T.PERCENT: ["%", PREC_MUL],
	T.EQEQ: ["==", PREC_EQ], T.NOTEQ: ["!=", PREC_EQ],
	T.GREATER: [">", PREC_CMP], T.LESS: ["<", PREC_CMP],
	T.GREATEREQ: [">=", PREC_CMP], T.LESSEQ: ["<=", PREC_CMP],
	T.AND: ["&&", PREC_AND], T.OR: ["||", PREC_OR],
}

## Deepest nesting (and longest operator chain) that is parsed. Far beyond any
## real program, but low enough that a model stuck repeating "[" or "a + "
## cannot overflow GDScript's call stack here or in later tree walks.
const MAX_DEPTH := 200

var _tokens: Array[Dictionary]
var _pos := 0
var _depth := 0
static var _eof := {"t": T.EOF, "v": null, "start": -1}


static func parse(tokens: Array[Dictionary]) -> Dictionary:
	var p := OpenUIExpressionParser.new()
	p._tokens = tokens
	return p._expr(0)


func _cur() -> Dictionary:
	return _tokens[_pos] if _pos < _tokens.size() else _eof


func _peek_t(offset: int) -> int:
	var i := _pos + offset
	return _tokens[i]["t"] if i < _tokens.size() else -1


func _adv() -> Dictionary:
	var tok := _cur()
	_pos += 1
	return tok


func _eat(kind: int) -> void:
	if _cur()["t"] == kind:
		_pos += 1


func _infix_prec(t: int) -> int:
	if t == T.QUESTION:
		return PREC_TERNARY
	if t == T.DOT or t == T.LBRACK:
		return PREC_MEMBER
	if _BINARY.has(t):
		return _BINARY[t][1]
	return 0


func _expr(min_prec: int) -> Dictionary:
	if _depth >= MAX_DEPTH:
		_adv() # Always consume something, so callers' loops end.
		return {"k": "Null"}
	_depth += 1
	var left := _prefix()
	var chain := 0
	while _infix_prec(_cur()["t"]) > min_prec:
		left = _infix(left)
		chain += 1
		if chain >= MAX_DEPTH:
			left = {"k": "Null"}
			chain = 0
	_depth -= 1
	return left


func _prefix() -> Dictionary:
	var tok := _cur()
	match tok["t"]:
		T.STR:
			_adv()
			return {"k": "Str", "v": tok["v"]}
		T.NUM:
			_adv()
			return {"k": "Num", "v": tok["v"]}
		T.TRUE:
			_adv()
			return {"k": "Bool", "v": true}
		T.FALSE:
			_adv()
			return {"k": "Bool", "v": false}
		T.NULL:
			_adv()
			return {"k": "Null"}
		T.LBRACK:
			return _array()
		T.LBRACE:
			return _object()
		T.STATE_VAR:
			_adv()
			if _cur()["t"] == T.EQUALS:
				_adv()
				return {"k": "Assign", "target": tok["v"], "value": _expr(0)}
			return {"k": "StateRef", "n": tok["v"]}
		T.TYPE:
			var name: String = tok["v"]
			if _peek_t(1) == T.LPAREN and (not OpenUIBuiltins.is_builtin(name) or name == "Action"):
				return _call()
			_adv()
			return {"k": "Ref", "n": name}
		T.BUILTIN_CALL:
			if _peek_t(1) == T.LPAREN:
				var call := _call()
				if not OpenUIBuiltins.is_builtin(call["name"]):
					call["fn"] = true
				return call
			_adv()
			return {"k": "Ref", "n": tok["v"]}
		T.IDENT:
			_adv()
			return {"k": "Ref", "n": tok["v"]}
		T.NOT:
			_adv()
			return {"k": "UnaryOp", "op": "!", "operand": _expr(PREC_UNARY)}
		T.MINUS:
			_adv()
			return {"k": "UnaryOp", "op": "-", "operand": _expr(PREC_UNARY)}
		T.LPAREN:
			_adv()
			var inner := _expr(0)
			_eat(T.RPAREN)
			return inner
	_adv()
	return {"k": "Null"}


func _infix(left: Dictionary) -> Dictionary:
	var tok := _cur()
	var t: int = tok["t"]
	if _BINARY.has(t):
		_adv()
		var info: Array = _BINARY[t]
		return {"k": "BinOp", "op": info[0], "left": left, "right": _expr(info[1])}
	if t == T.QUESTION:
		_adv()
		var then := _expr(0)
		_eat(T.COLON)
		var otherwise := _expr(0)
		return {"k": "Ternary", "cond": left, "then": then, "else": otherwise}
	if t == T.DOT:
		_adv()
		var ft := _cur()
		var field := "?"
		match ft["t"]:
			T.IDENT, T.TYPE, T.STR:
				field = String(ft["v"])
			T.NUM:
				field = OpenUIValues.format_number(ft["v"])
			T.STATE_VAR:
				field = String(ft["v"]).trim_prefix("$")
		_adv()
		return {"k": "Member", "obj": left, "field": field}
	if t == T.LBRACK:
		_adv()
		var index := _expr(0)
		_eat(T.RBRACK)
		return {"k": "Index", "obj": left, "index": index}
	return left


func _call() -> Dictionary:
	var name: String = _cur()["v"]
	_adv()
	_eat(T.LPAREN)
	var args: Array = []
	while _cur()["t"] != T.RPAREN and _cur()["t"] != T.EOF:
		args.append(_expr(0))
		if _cur()["t"] == T.COMMA:
			_adv()
	_eat(T.RPAREN)
	return {"k": "Comp", "name": name, "args": args}


func _array() -> Dictionary:
	_adv()
	var els: Array = []
	while _cur()["t"] != T.RBRACK and _cur()["t"] != T.EOF:
		els.append(_expr(0))
		if _cur()["t"] == T.COMMA:
			_adv()
	_eat(T.RBRACK)
	return {"k": "Arr", "els": els}


func _object() -> Dictionary:
	_adv()
	var entries: Array = []
	while _cur()["t"] != T.RBRACE and _cur()["t"] != T.EOF:
		var kt := _cur()
		var key := "?"
		match kt["t"]:
			T.IDENT, T.STR, T.TYPE:
				key = String(kt["v"])
			T.NUM:
				key = OpenUIValues.format_number(kt["v"])
			T.STATE_VAR:
				key = String(kt["v"]).trim_prefix("$")
		_adv()
		_eat(T.COLON)
		entries.append([key, _expr(0)])
		if _cur()["t"] == T.COMMA:
			_adv()
	_eat(T.RBRACE)
	return {"k": "Obj", "entries": entries}

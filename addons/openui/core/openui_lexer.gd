class_name OpenUILexer
extends RefCounted
## Tokenizer for OpenUI Lang. A line for line port of the reference lexer in
## @openuidev/lang-core (src/parser/lexer.ts), including its forgiving handling
## of half typed input: unterminated strings still produce a token, unknown
## characters are skipped, and newlines are significant (they end statements).

enum T {
	NEWLINE, LPAREN, RPAREN, LBRACK, RBRACK, LBRACE, RBRACE, COMMA, COLON,
	EQUALS, EQEQ, NOT, NOTEQ, GREATER, GREATEREQ, LESS, LESSEQ, AND, OR,
	DOT, QUESTION, PLUS, MINUS, STAR, SLASH, PERCENT,
	STR, NUM, TRUE, FALSE, NULL, IDENT, TYPE, STATE_VAR, BUILTIN_CALL, EOF,
}

## Token types after which a "-" is a binary minus rather than a sign.
const _VALUE_TOKENS: Array[int] = [
	T.NUM, T.STR, T.IDENT, T.TYPE, T.RPAREN, T.RBRACK, T.TRUE, T.FALSE,
	T.NULL, T.STATE_VAR, T.BUILTIN_CALL,
]

const _SIMPLE: Dictionary = {
	"(": T.LPAREN, ")": T.RPAREN, "[": T.LBRACK, "]": T.RBRACK,
	"{": T.LBRACE, "}": T.RBRACE, ",": T.COMMA, ":": T.COLON,
	".": T.DOT, "?": T.QUESTION, "+": T.PLUS, "*": T.STAR, "%": T.PERCENT,
}


static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


static func _is_ident_start(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_"


static func _is_ident_char(c: String) -> bool:
	return _is_ident_start(c) or _is_digit(c)


static func _tok(t: int, v: Variant = null, start: int = -1) -> Dictionary:
	return {"t": t, "v": v, "start": start}


static var _json_special := RegEx.create_from_string("[\\x00-\\x1f\"\\\\]")


## Splits source text into tokens. Always ends with an EOF token.
static func tokenize(src: String) -> Array[Dictionary]:
	var tokens: Array[Dictionary] = []
	var i := 0
	var n := src.length()
	while i < n:
		while i < n and (src[i] == " " or src[i] == "\t" or src[i] == "\r"):
			i += 1
		if i >= n:
			break
		var c := src[i]
		var next := src[i + 1] if i + 1 < n else ""

		if c == "\n":
			tokens.append(_tok(T.NEWLINE, null, i))
			i += 1
			continue
		if _SIMPLE.has(c):
			tokens.append(_tok(_SIMPLE[c]))
			i += 1
			continue
		if c == "=" or c == "!" or c == ">" or c == "<":
			var two := next == "="
			match c:
				"=": tokens.append(_tok(T.EQEQ if two else T.EQUALS))
				"!": tokens.append(_tok(T.NOTEQ if two else T.NOT))
				">": tokens.append(_tok(T.GREATEREQ if two else T.GREATER))
				"<": tokens.append(_tok(T.LESSEQ if two else T.LESS))
			i += 2 if two else 1
			continue
		if c == "&" or c == "|":
			# Single and double forms are both accepted, like the reference lexer.
			tokens.append(_tok(T.AND if c == "&" else T.OR))
			i += 2 if next == c else 1
			continue
		if c == "#" or (c == "/" and next == "/"):
			while i < n and src[i] != "\n":
				i += 1
			continue
		if c == "/":
			tokens.append(_tok(T.SLASH))
			i += 1
			continue

		if c == "\"":
			var start := i
			i += 1
			var closed := false
			while i < n:
				if src[i] == "\\":
					i += 2
				elif src[i] == "\"":
					i += 1
					closed = true
					break
				else:
					i += 1
			var raw := src.substr(start, mini(i, n) - start)
			var parsed: Variant = json_string_value(raw if closed else raw + "\"")
			if parsed == null:
				# Same fallback as the reference: strip the quotes, keep the rest raw.
				var stripped := raw
				if stripped.begins_with("\""):
					stripped = stripped.substr(1)
				if stripped.ends_with("\""):
					stripped = stripped.substr(0, stripped.length() - 1)
				parsed = stripped
			tokens.append(_tok(T.STR, parsed))
			continue

		if c == "'":
			i += 1
			var result := ""
			while i < n:
				if src[i] == "\\":
					i += 1
					if i < n:
						var esc := src[i]
						match esc:
							"n": result += "\n"
							"t": result += "\t"
							_: result += esc
						i += 1
				elif src[i] == "'":
					i += 1
					break
				else:
					result += src[i]
					i += 1
			tokens.append(_tok(T.STR, result))
			continue

		if c == "-":
			var after_value := not tokens.is_empty() and _VALUE_TOKENS.has(tokens[-1]["t"])
			if after_value or not _is_digit(next):
				tokens.append(_tok(T.MINUS))
				i += 1
				continue

		if _is_digit(c) or (c == "-" and _is_digit(next)):
			var start := i
			if src[i] == "-":
				i += 1
			while i < n and _is_digit(src[i]):
				i += 1
			if i + 1 < n and src[i] == "." and _is_digit(src[i + 1]):
				i += 1
				while i < n and _is_digit(src[i]):
					i += 1
			var valid := true
			if i < n and (src[i] == "e" or src[i] == "E"):
				i += 1
				if i < n and (src[i] == "+" or src[i] == "-"):
					i += 1
				valid = i < n and _is_digit(src[i])
				while i < n and _is_digit(src[i]):
					i += 1
			# JavaScript's Number("1e") is NaN; keep that so streaming parses agree.
			tokens.append(_tok(T.NUM, src.substr(start, i - start).to_float() if valid else NAN))
			continue

		if c == "$" and _is_ident_start(next):
			var start := i
			i += 1
			while i < n and _is_ident_char(src[i]):
				i += 1
			tokens.append(_tok(T.STATE_VAR, src.substr(start, i - start), start))
			continue

		if _is_ident_start(c):
			var start := i
			while i < n and _is_ident_char(src[i]):
				i += 1
			var word := src.substr(start, i - start)
			match word:
				"true": tokens.append(_tok(T.TRUE))
				"false": tokens.append(_tok(T.FALSE))
				"null": tokens.append(_tok(T.NULL))
				_: tokens.append(_tok(T.TYPE if (c >= "A" and c <= "Z") else T.IDENT, word, start))
			continue

		if c == "@" and _is_ident_start(next):
			i += 1
			var start := i
			while i < n and _is_ident_char(src[i]):
				i += 1
			tokens.append(_tok(T.BUILTIN_CALL, src.substr(start, i - start)))
			continue

		i += 1 # Skip anything else (emoji, stray punctuation).

	tokens.append(_tok(T.EOF, null, n))
	return tokens


## Decodes a double quoted literal the way JSON.parse does. Returns null when
## the literal is not valid JSON (bad escape, raw control character, ...).
static func json_string_value(raw: String) -> Variant:
	var n := raw.length()
	if n < 2 or raw[0] != "\"" or raw[n - 1] != "\"":
		return null
	var inner := raw.substr(1, n - 2)
	if _json_special.search(inner) == null:
		return inner # No escapes and nothing invalid: the common case.
	var out := ""
	var i := 1
	while i < n - 1:
		var c := raw[i]
		var code := raw.unicode_at(i)
		if code < 0x20:
			return null
		if c == "\"":
			return null
		if c != "\\":
			out += c
			i += 1
			continue
		if i + 1 >= n - 1:
			return null
		var e := raw[i + 1]
		match e:
			"\"": out += "\""
			"\\": out += "\\"
			"/": out += "/"
			"b": out += char(8)
			"f": out += char(12)
			"n": out += "\n"
			"r": out += "\r"
			"t": out += "\t"
			"u":
				var cp := _hex4(raw, i + 2, n - 1)
				if cp < 0:
					return null
				i += 4
				# Combine UTF-16 surrogate pairs into one code point.
				if cp >= 0xD800 and cp <= 0xDBFF and i + 7 < n and raw[i + 2] == "\\" and raw[i + 3] == "u":
					var lo := _hex4(raw, i + 4, n - 1)
					if lo >= 0xDC00 and lo <= 0xDFFF:
						cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00)
						i += 6
				out += char(cp)
			_:
				return null
		i += 2
	return out


static func _hex4(s: String, at: int, limit: int) -> int:
	if at + 4 > limit:
		return -1
	var part := s.substr(at, 4)
	for ch in part:
		if not "0123456789abcdefABCDEF".contains(ch):
			return -1
	return part.hex_to_int()

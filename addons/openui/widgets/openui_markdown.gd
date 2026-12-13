class_name OpenUIMarkdown
extends RefCounted
## Converts the Markdown subset LLMs write (headings, bold, italics, code,
## links, lists, tables, quotes, fenced code, rules) to RichTextLabel BBCode.

static var _inline_rules: Array = []
static var _numbered := RegEx.create_from_string("^(\\d+)[.)] (.*)$")
static var _divider := RegEx.create_from_string("^:?-{3,}:?$")


static func to_bbcode(md: String, heading_sizes: Array = [26, 22, 19, 17, 16, 15]) -> String:
	var out := PackedStringArray()
	var in_code := false
	var code_lines := PackedStringArray()
	var lines := md.split("\n")
	var at := 0
	while at < lines.size():
		var line := lines[at]
		at += 1
		if line.strip_edges().begins_with("```"):
			if in_code:
				out.append("[code]" + escape("\n".join(code_lines)) + "[/code]")
				code_lines.clear()
			in_code = not in_code
			continue
		if in_code:
			code_lines.append(line)
			continue
		var stripped := line.strip_edges()
		if stripped == "":
			out.append("")
			continue
		if stripped.contains("|") and at < lines.size() and lines[at].contains("|"):
			var header := _cells(stripped)
			if _is_divider(lines[at], header.size()):
				at += 1
				var table := PackedStringArray(["[table=%d]" % header.size()])
				_add_row(table, header, header.size(), true)
				while at < lines.size() and lines[at].contains("|"):
					_add_row(table, _cells(lines[at]), header.size(), false)
					at += 1
				table.append("[/table]")
				out.append("".join(table))
				continue
		if stripped in ["---", "***", "___"]:
			out.append("[color=#8888]────────────────[/color]")
			continue
		var level := 0
		while level < stripped.length() and stripped[level] == "#":
			level += 1
		if level > 0 and level <= 6 and stripped.length() > level and stripped[level] == " ":
			out.append("[font_size=%d][b]%s[/b][/font_size]" % [heading_sizes[level - 1], inline(stripped.substr(level + 1))])
			continue
		var indent := line.length() - line.lstrip(" \t").length()
		var pad := "    ".repeat(indent / 2)
		if stripped.begins_with("- [ ] ") or stripped.to_lower().begins_with("- [x] "):
			out.append(pad + "  " + escape(stripped.substr(2, 3)) + " " + inline(stripped.substr(6)))
			continue
		if stripped.begins_with("- ") or stripped.begins_with("* ") or stripped.begins_with("+ "):
			out.append(pad + "  •  " + inline(stripped.substr(2)))
			continue
		var num := _numbered.search(stripped)
		if num != null:
			out.append(pad + "  %s.  %s" % [num.get_string(1), inline(num.get_string(2))])
			continue
		if stripped.begins_with(">"):
			out.append("[i][color=#aaaaaa]┃ " + inline(stripped.substr(1).strip_edges()) + "[/color][/i]")
			continue
		out.append(inline(stripped))
	if in_code and not code_lines.is_empty():
		out.append("[code]" + escape("\n".join(code_lines)) + "[/code]")
	return "\n".join(out)


static func _cells(line: String) -> PackedStringArray:
	return line.strip_edges().trim_prefix("|").trim_suffix("|").split("|")


static func _is_divider(line: String, columns: int) -> bool:
	var cells := _cells(line)
	if columns < 1 or columns > 64 or cells.size() != columns:
		return false
	for cell in cells:
		if _divider.search(cell.strip_edges()) == null:
			return false
	return true


static func _add_row(table: PackedStringArray, cells: PackedStringArray, columns: int, bold: bool) -> void:
	for i in columns:
		var text := inline(cells[i].strip_edges()) if i < cells.size() else ""
		table.append("[cell][b]%s[/b][/cell]" % text if bold else "[cell]%s[/cell]" % text)


## Inline Markdown: `code`, **bold**, *italic*, ~~strike~~, [text](url).
static func inline(text: String) -> String:
	var parts := text.split("`")
	var result := ""
	for i in parts.size():
		if i % 2 == 1 and i < parts.size() - 1:
			result += "[code]" + escape(parts[i]) + "[/code]"
		else:
			var seg := escape(parts[i])
			if i % 2 == 1:
				seg = "`" + seg
			result += _emphasis(seg)
	return result


static func _emphasis(s: String) -> String:
	if _inline_rules.is_empty():
		_inline_rules = [
			[RegEx.create_from_string("\\[lb\\](.+?)\\[rb\\]\\((https?://[^)\\s\\[]+)\\)"), "[url=$2][color=#7c8cff]$1[/color][/url]"],
			[RegEx.create_from_string("\\*\\*(.+?)\\*\\*"), "[b]$1[/b]"],
			[RegEx.create_from_string("__(.+?)__"), "[b]$1[/b]"],
			[RegEx.create_from_string("(?<![\\w*])\\*(?!\\s)(.+?)(?<!\\s)\\*(?![\\w*])"), "[i]$1[/i]"],
			[RegEx.create_from_string("(?<![\\w_])_(?!\\s)(.+?)(?<!\\s)_(?![\\w_])"), "[i]$1[/i]"],
			[RegEx.create_from_string("~~(.+?)~~"), "[s]$1[/s]"],
		]
	for rule in _inline_rules:
		s = (rule[0] as RegEx).sub(s, rule[1], true)
	return s


## Escapes BBCode brackets so model text can never inject tags.
static func escape(s: String) -> String:
	return s.replace("[", "[lb]").replace("]", "[rb]").replace("[lb[rb]", "[lb]")

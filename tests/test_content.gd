extends RefCounted


func run(t: Object) -> void:
	var ui := OpenUIRenderer.new()
	(t as SceneTree).root.add_child(ui)
	ui.set_text('root = MarkDownRenderer("| Plan | Cost |\\n| :--- | ---: |\\n| **Starter** | 12 |\\n| Pro | 30 |")', true)
	ui.render_now()
	var text := ui.find_children("*", "RichTextLabel", true, false)[0] as RichTextLabel
	var parsed := text.get_parsed_text()
	t.check(parsed.contains("Starter") and parsed.contains("30") and not parsed.contains("|"),
			"Markdown table renders native cells without separators", parsed)
	ui.set_text('root = MarkDownRenderer("```\\n| A | B |\\n| --- | --- |\\n```")', true)
	ui.render_now()
	t.check(text.get_parsed_text().contains("| A | B |"), "table syntax inside code stays literal")
	ui.free()

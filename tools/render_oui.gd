## Renders an OpenUI Lang file to a PNG, for checking components by eye.
## Needs a display (use xvfb-run on a server):
##   godot --rendering-driver opengl3 -s tools/render_oui.gd -- in.oui out.png [width] [dark|light|parchment]
extends SceneTree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var width := int(args[2]) if args.size() > 2 else 900
	var theme_name: String = args[3] if args.size() > 3 else "dark"
	var bg := ColorRect.new()
	var theme: Theme = load("res://addons/openui/theme/openui_theme_%s.tres" % theme_name)
	bg.color = theme.get_color(&"background", &"OpenUI")
	var margin := MarginContainer.new()
	margin.theme = theme
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	var r := OpenUIRenderer.new()
	r.animate_appear = false
	r.open_urls = false
	OpenUIRemoteImage.allow_network = false
	margin.add_child(r)
	root.add_child(bg)
	root.add_child(margin)
	root.size = Vector2i(width, 2000)
	margin.size = Vector2(width, 0)
	r.set_text(FileAccess.get_file_as_string(args[0]), true)
	for i in 10:
		await process_frame
	var h := int(margin.get_combined_minimum_size().y)
	root.size = Vector2i(width, h)
	bg.size = Vector2(width, h)
	margin.size = Vector2(width, h)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[1])
	quit()

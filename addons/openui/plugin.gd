@tool
extends EditorPlugin
## Registers the OpenUI nodes in the "Create New Node" dialog.


func _enter_tree() -> void:
	add_custom_type("OpenUIRenderer", "Control", preload("render/openui_renderer.gd"), preload("icons/openui_renderer.svg"))
	add_custom_type("OpenUIChatClient", "Node", preload("net/openui_chat_client.gd"), preload("icons/openui_chat_client.svg"))


func _exit_tree() -> void:
	remove_custom_type("OpenUIRenderer")
	remove_custom_type("OpenUIChatClient")

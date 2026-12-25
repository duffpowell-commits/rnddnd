@tool
extends EditorPlugin
var _squeeze: EditorExportPlugin


func _enter_tree() -> void:
	_squeeze = preload("squeeze.gd").new()
	add_export_plugin(_squeeze)


func _exit_tree() -> void:
	remove_export_plugin(_squeeze)

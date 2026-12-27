extends Node

func _ready() -> void:
	print("Main ready (font probe done)")
	get_tree().quit()

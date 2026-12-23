extends Control
## Boot: a short splash, then the intro (first launch only) or the title.

const Quality = preload("res://scripts/quality.gd")
const Title = preload("res://scripts/title.gd")


func _ready() -> void:
	if int(get_node("/root/Settings").get_value("tier")) < 0:
		await Quality.pick(self)               # first launch: time the GPU, pick LOW / MEDIUM / HIGH
	else:
		Quality.restore(get_tree())
	if not $StudioSplash.finished:
		await $StudioSplash.dismissed
	await get_node("/root/Save").settle()      # the browser's newest save, before the title offers CONTINUE
	# A guest who scanned the table's code goes straight to the title (it opens the join sheet).
	var seen: bool = get_node("/root/Settings").get_value("intro_seen") or not Title.web_table().is_empty()
	get_node("/root/Loader").go("res://scenes/title.tscn" if seen else "res://scenes/intro.tscn")

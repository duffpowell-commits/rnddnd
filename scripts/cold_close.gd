extends Node
## The cold-close check's half inside the game (tools/web_cold_close.py starts the web build with one of
## these flags, reads what is printed here, and kills the browser). Never runs in a normal game.
##   --cold-win    a real solo fight at 4 frames a second until a skeleton falls, then it stands still
##   --cold-clear  the save is cleared, then it stands still
##   --cold-read   what CONTINUE would open, printed once the title is up

const Bot = preload("res://scripts/rnd_bot.gd")
const SLOW_MS := 250                      # a struggling phone: the browser gets its turns only between frames
var _slow := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _process(_dt: float) -> void:
	if _slow:
		OS.delay_msec(SLOW_MS)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	while get_tree().current_scene == null or not str(get_tree().current_scene.name) in ["Intro", "Title"]:
		await get_tree().process_frame
	var save: Node = get_node("/root/Save")
	if "--cold-read" in args:
		print("COLD READ ", sum(save.read()))
		return
	_slow = true
	if "--cold-clear" in args:
		save.clear()
		print("COLD CLOSE ", sum(save.read()))
		return
	var net: Node = get_node("/root/Net")
	net.next_seed = 42
	net.start_solo("torch")
	get_node("/root/Loader").go("res://scenes/game.tscn")
	while get_tree().current_scene == null or str(get_tree().current_scene.name) != "Game":
		await get_tree().process_frame
	net.client.act({"t": "start"})
	for i in 600:
		await get_tree().process_frame
		if down(net.table.state) > 0:
			print("COLD CLOSE ", sum(save.read()))
			return
		var a: Dictionary = Bot.next_action(net.client.view)
		if not a.is_empty():
			net.client.act(a)
	print("COLD CLOSE FAILED: no skeleton fell")


static func down(state: Dictionary) -> int:
	var n := 0
	for id in state.actors:
		if str(state.actors[id].kind) == "mob" and not bool(state.actors[id].alive):
			n += 1
	return n


static func sum(d: Dictionary) -> String:
	if d.is_empty():
		return "no save"
	var t: Dictionary = JSON.to_native(d.table)
	return "skeletons down %d, round %d, rev %d" % [down(t.state), int(t.state.round), int(t.state.rev)]

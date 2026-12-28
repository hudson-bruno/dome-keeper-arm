extends Node
## The last autoload. While the opening logos play, the title scene is read on another core; the game's own load() then finds it ready.
## The scripts that only the title needs are prepared before, on the main core (the constants that tools/fast_start.py adds below), so that no
## script is ever prepared on two cores. DK_TITLE=0 turns the reading off.
const TITLE := "res://stages/title/TitleStage.tscn"
var _title: Resource
var _asked := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	preload("res://port_stubs/PortEarly.gd").finish()
	print("[start] autoloads ready at %d ms" % Time.get_ticks_msec())

func _process(_delta: float) -> void:
	var stage = StageManager.currentStage
	if not is_instance_valid(stage): return
	if _asked == 0:
		_asked = Time.get_ticks_msec()
		print("[start] first stage at %d ms" % _asked)
		if stage is TitleStage or OS.get_environment("DK_TITLE") == "0" or ResourceLoader.load_threaded_request(TITLE) != OK: _done()
	elif _title == null:
		if ResourceLoader.load_threaded_get_status(TITLE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
		_title = ResourceLoader.load_threaded_get(TITLE)
		print("[start] title read behind the logos in %d ms" % (Time.get_ticks_msec() - _asked))
		if _title == null: _done() # the game then loads it itself
	elif stage is TitleStage: # StageManager keeps the scene from here on
		print("[start] title at %d ms" % Time.get_ticks_msec())
		_done()

func _done() -> void:
	set_process(false)
	queue_free()

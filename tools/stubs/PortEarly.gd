extends Resource
## The start of the game: while the main core prepares the scripts, another one reads the pictures and fonts that the start is going to need
## (start.json, written by tools/fast_start.py). None of them contains a script, so the two never wait for each other's scripts.
## This is a resource because it has to begin before the game's first autoload is there. DK_EARLY=0 turns it off.
const LIST := "res://port_stubs/start.json"
static var _thread := Thread.new()
static var _kept: Array[Resource] = []
static var _stop := false

func _init() -> void:
	if OS.get_environment("DK_EARLY") != "0" and not _thread.is_started(): _thread.start(_read, Thread.PRIORITY_LOW)

static func _read() -> void:
	var start := Time.get_ticks_msec()
	for path: String in JSON.parse_string(FileAccess.get_file_as_string(LIST)):
		if _stop: break
		var r := ResourceLoader.load(path)
		if r: _kept.append(r)
	print("[start] %d files read on another core, from %d to %d ms" % [_kept.size(), start, Time.get_ticks_msec()])

## Called when everything is loaded: what the game does not hold itself is let go.
static func finish() -> void:
	_stop = true
	if _thread.is_started(): _thread.wait_to_finish()
	_kept.clear()

extends Node
## Diagnostic build only: writes what the engine itself counts into the log, next to the memory lines of the launch script, and every
## long frame. Nothing leaves the device.
const EVERY := 5000 # ms between two lines
const LONG := 250.0 # ms, a frame that is felt as a freeze
var _next := 0
var _last := 0
var _frames := 0
var _worst := 0.0
var _slow := 0 # frames over 66 ms, less than 15 a second
var _added := {} # scenes that came in since the last frame
var _sum := {"process": 0.0, "physics": 0.0}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000
	get_tree().node_added.connect(func(n: Node): if n.scene_file_path != "": _added[n.scene_file_path] = true)
	print("[diag] gpu=", RenderingServer.get_video_adapter_vendor(), " / ", RenderingServer.get_video_adapter_name(),
		" api=", RenderingServer.get_video_adapter_api_version(), " window=", DisplayServer.window_get_size(),
		" joypads=", Input.get_connected_joypads().map(func(i): return Input.get_joy_name(i)))

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	var stage = StageManager.currentStage
	var stage_name: String = str(stage.name) if is_instance_valid(stage) else "-"
	if _last > 0:
		_frames += 1
		_worst = maxf(_worst, ms)
		_slow += int(ms > 66.0)
		_sum.process += Performance.get_monitor(Performance.TIME_PROCESS)
		_sum.physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		if ms > LONG: print("[long] t=", now / 1000000, " ", roundi(ms), " ms in ", stage_name, " paused=", get_tree().paused, " new: ", _added.keys().slice(0, 6).map(func(p): return p.get_file().get_basename()))
	_last = now
	if not _added.is_empty(): _added.clear()
	if now / 1000 < _next: return
	_next = now / 1000 + EVERY
	var n := maxi(_frames, 1)
	print("[diag] t=", now / 1000000, " fps=", Engine.get_frames_per_second(), " worst=", roundi(_worst), "ms over66=", _slow, "/", _frames,
		" process=", snappedf(_sum.process * 1000.0 / n, 0.1), " physics=", snappedf(_sum.physics * 1000.0 / n, 0.1),
		" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " items=", Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		" nodes=", get_tree().get_node_count(), " bodies=", Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS), " pairs=", Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS),
		" monsters=", get_tree().get_node_count_in_group("team1-monster"),
		" texture_mb=", int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) >> 20, " buffer_mb=", int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) >> 20,
		" joypads=", Input.get_connected_joypads().size(), " stage=", stage_name)
	_frames = 0
	_worst = 0.0
	_slow = 0
	_sum = {"process": 0.0, "physics": 0.0}

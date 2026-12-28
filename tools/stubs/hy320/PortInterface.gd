extends Node
## Picture settings for small and slow devices, set by the start script. Nothing here changes how the game plays.
## PORT_UI_SCALE, for example 1.35: bigger menus and HUD. The game draws the world and the HUD in separate viewports, so the view
## of the dome and the mine stays as wide as before. Only the screen for a new game shows its world larger, because its panels
## stand in the world; the camera follows the player.
## PORT_RENDER_SIZE, for example 640x360: draw the finished picture and the HUD at this size and let the GPU enlarge it once.
## A window that would no longer fit is made smaller again, just enough.
## PORT_VSYNC=0: never wait for the display, whatever the game's option says; the game's limit of 60 pictures a second stays. For a compositor that only
## shows whole pictures: under Wayland with the drawing thread, Godot cannot switch the graphics driver's waiting on, waits in its main loop instead,
## and misses its turn so often that 60 become 48.
## Always: the two full-screen layers for fading and brightness are skipped while they would not change a single pixel.
var factor := clampf(OS.get_environment("PORT_UI_SCALE").to_float(), 1.0, 2.0)
var render := OS.get_environment("PORT_RENDER_SIZE").get_slice("x", 0).to_int()
var shrink := 1.0 # drawn size / window size
var no_wait := OS.get_environment("PORT_VSYNC") == "0"
var fade: ColorRect
var brightness: ColorRect

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000 # after the scripts that start a fade
	print("PortInterface: scale ", factor, ", picture width ", render)
	get_node("/root/PortNodes").tell(_on_node_added, ["CenterContainer", "SubViewport"])
	if factor > 1.0: get_window().content_scale_factor = factor # title, menus, pause, end of a run
	if render > 0:
		get_window().size_changed.connect(_fit_picture, CONNECT_DEFERRED)
		var timer := Timer.new() # the engine sets the full size again when a window option changes
		timer.wait_time = 1.0
		timer.autostart = true
		timer.timeout.connect(_fit_picture)
		add_child(timer)
		_fit_picture()
	_find_layers.call_deferred()

func _find_layers() -> void:
	fade = StageManager.get_node_or_null("Canvas/ScreenOverlay")
	brightness = StageManager.get_node_or_null("Canvas/GammaAdjust")

func _process(_delta: float) -> void:
	if no_wait and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if fade: fade.visible = fade.color.a > 0.0
	if brightness:
		var value = brightness.material.get_shader_parameter("gamma")
		brightness.visible = value != null and not is_equal_approx(value, 1.0)

func _fit_picture() -> void:
	var window := get_window()
	var full := Vector2(window.size)
	if full.x <= render: return
	shrink = render / full.x
	var view := window.get_viewport_rid()
	RenderingServer.viewport_set_size(view, render, roundi(full.y * shrink))
	RenderingServer.viewport_attach_to_screen(view, Rect2(Vector2.ZERO, full))
	RenderingServer.viewport_set_global_canvas_transform(view, Transform2D().scaled(Vector2(shrink, shrink)) * window.get_final_transform())

## A window of the game that is taller than the enlarged view, such as the options: as large as fits.
func _fit_height(box: Control) -> void:
	if not box.is_inside_tree(): return
	var need := box.get_combined_minimum_size().y
	var fit := minf(1.0, box.get_viewport_rect().size.y / maxf(need, 1.0))
	if fit >= 1.0 and not box.has_meta("port_fit"): return
	box.set_meta("port_fit", fit)
	box.pivot_offset = Vector2(box.size.x / 2.0, 0.0)
	box.scale = Vector2(fit, fit)

func _on_node_added(node: Node) -> void:
	if factor > 1.0 and node is CenterContainer and not node.get_parent() is Container:
		if not node.has_meta("port_fits"):
			node.set_meta("port_fits", true)
			node.resized.connect(_fit_height.bind(node), CONNECT_DEFERRED)
	if not node is SubViewport or node.has_meta("port_ui"): return
	var hud: bool = node.get_parent().name == &"UISubviewportRect"
	if hud or (node.get_parent().name == &"SubViewportContainer" and node.get_parent().get_parent() is ViewportContainer):
		node.set_meta("port_ui", Vector2i.ZERO)
		node.set_meta("port_size", Vector2i.ZERO)
		node.size_changed.connect(_scale_view.bind(node, hud))

## The game sets both sizes again on every window or options change.
func _scale_view(view: SubViewport, hud: bool) -> void:
	if hud and shrink < 1.0 and view.size.x > 2 and view.size != view.get_meta("port_size"):
		var drawn := Vector2i((Vector2(view.size) * shrink).round())
		view.set_meta("port_size", drawn) # before the next line, which sends the signal again
		view.size = drawn
	var full: Vector2i = view.size_2d_override
	if factor <= 1.0 or full.x < 1600 or full == view.get_meta("port_ui"): return # not set yet, or already done
	if not hud and not StageManager.isInLoadout(): return
	var small := Vector2i(Vector2(full) / factor)
	view.set_meta("port_ui", small)
	view.size_2d_override = small

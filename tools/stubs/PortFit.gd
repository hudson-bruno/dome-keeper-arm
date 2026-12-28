extends Node
## With bigger menus on a 4:3 screen, the choice of a gadget or supplement is wider than the picture. Its panels then stand in fewer columns, and get
## narrower with their titles on two lines if even that is too wide. Nothing changes where they fit.
## It also keeps the sky's upper end out of the picture at the start of a run. DK_FIT=0 turns all of it off.
const NARROWEST := 460.0 # one panel, with its picture and a readable text
var on := OS.get_environment("DK_FIT") != "0"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(func(n: Node): if on and n is LandingStage: n.ready.connect(_fill.bind(n), CONNECT_ONE_SHOT))
	get_tree().node_added.connect(func(n: Node): if on and n is ParallaxBG and String(n.name).begins_with("ParallaxBackgroundteam"): _stay_below.call_deferred(n))
	get_tree().node_added.connect(func(n: Node): if on and n.has_method("onOffersGenerated"): n.ready.connect(_watch.bind(n), CONNECT_ONE_SHOT))

## The dome's fall at the start of a run is painted for 16:9. On a higher picture the game shows more of it, above the end of the painted sky, as a black
## band; and bigger menus enlarge and move the whole scene. Here it gets its place back, and is shown as high as painted, with less at the sides.
func _fill(stage: Node) -> void:
	var view: Control = stage.get_node("CanvasLayer/SubViewportContainer")
	view.scale /= get_window().content_scale_factor
	var size := Vector2(get_viewport().size)
	stage.viewport_scale_factor = minf(stage.viewport_scale_factor, CONST.BASE_RESOLUTION.y / size.y) # the game's camera follows this value

## A level begins with a wide view of the dome. On a 4:3 screen it reaches higher than the painted sky, which left a black band there too. The camera now stops
## at the sky's upper end and shows more of the ground instead. A 16:9 picture never reaches that high, so nothing is hidden that it would show.
func _stay_below(sky: Node) -> void:
	for i in 120: # until the level has its camera
		if not is_instance_valid(sky) or not sky.is_inside_tree(): return
		var camera := sky.get_viewport().get_camera_2d()
		if camera is KeeperCamera:
			var top := INF
			for s: Sprite2D in sky.find_children("*", "Sprite2D", true, false):
				var r: Rect2 = s.global_transform * s.get_rect()
				if r.size.x > 900.0: top = minf(top, r.position.y)
			if top < INF: camera.limit_top = ceili(top)
			return
		await get_tree().process_frame
	if StageManager.isInLevel(): print("PortFit: no level camera found, the sky's upper end may be seen") # the new-game screen has a sky too, but no such camera

func _watch(popup: Control) -> void: # the popup listens to the same signal and fills itself first
	if is_instance_valid(Level.stage): Level.stage.offersGenerated.connect(func(_a, _b, _c, _d, _e): _fit(popup))

func _fit(popup: Control) -> void:
	if not is_instance_valid(popup) or popup.is_queued_for_deletion(): return
	var grid := popup.find_child("Gadgets") as GridContainer
	if grid == null or grid.get_child_count() == 0: return
	var room: float = popup.get_parent_area_size().x - (popup.get_combined_minimum_size().x - grid.get_combined_minimum_size().x) - 24.0 # beside the frame
	var gap: int = grid.get_theme_constant("h_separation")
	var widest := 0.0
	var columns := grid.columns
	for c in grid.get_children(): widest = maxf(widest, c.get_combined_minimum_size().x)
	while grid.columns > 1 and grid.columns * (widest + gap) - gap > room:
		if grid.columns == 2 and (room - gap) / 2.0 >= NARROWEST: break # two narrower ones instead
		grid.columns -= 1
	var most := (room - (grid.columns - 1) * gap) / grid.columns
	if grid.columns < columns: _bigger_text(popup, grid)
	if widest <= most: return
	for c in grid.get_children():
		c.custom_minimum_size.x = minf(c.custom_minimum_size.x, most)
		var title := c.find_child("TitleLabel") as Label
		if title: title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

## Fewer columns leave room above and below: the small letters of the descriptions grow by a third, to the size of the upgrades menu,, as long as all still fits.
func _bigger_text(popup: Control, grid: Control) -> void:
	var labels := grid.find_children("DescriptionLabel", "Label", true, false) + grid.find_children("SlotLabel", "Label", true, false)
	for l: Label in labels:
		if l.label_settings == null: continue
		l.set_meta("small", l.label_settings)
		l.label_settings = l.label_settings.duplicate()
		l.label_settings.font_size = roundi(l.label_settings.font_size * 1.33)
	for i in 3: await get_tree().process_frame # wrapped texts need this long to settle
	if not is_instance_valid(popup): return
	var frame := grid.get_parent() as Control
	while frame.get_parent() != popup and frame.get_parent() is Control: frame = frame.get_parent()
	if frame.get_combined_minimum_size().y > popup.get_parent_area_size().y - 40.0:
		for l in labels: if is_instance_valid(l) and l.has_meta("small"): l.label_settings = l.get_meta("small")

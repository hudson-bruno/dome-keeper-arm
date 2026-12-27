extends Node
## Even with every shader prepared on disk (PortEffects.gd), the graphics driver sets one up when it is first drawn after a start. On the HY320
## the first fog, rain and snow of a session each stopped the game for 0.07 to 0.17 seconds. Here all that the weathers draw with is drawn once,
## very small, in the moment the level's world is made: the game stands still then anyway. Kept from then on. DK_WARM=0 turns it off.
const SCENES := ["res://content/weather/fog/Fog.tscn", "res://content/weather/fog/FogLayer.tscn", "res://content/weather/rain/Rain.tscn", "res://content/weather/lightning/LightningStorm.tscn",
	"res://content/weather/snow/Snow.tscn", "res://content/weather/meteor/meteorshower.tscn", "res://content/weather/meteor/meteor.tscn", "res://content/weather/spores/spores.tscn", "res://content/weather/spores/sporelayer.tscn"]
const MORE := ["res://content/weather/lightning/lightning_mat.tres"]
const FRAMES := 8 # particles are first moved and drawn some frames later
var _kept := [] # scenes and materials: what is not in use anywhere would be thrown away again

func _ready() -> void:
	if OS.get_environment("DK_WARM") == "0": return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_node("/root/PortNodes").tell(_on_world, [], ["WeatherSystem"])

func _on_world(_system: Node) -> void:
	if not _kept.is_empty(): return
	var start := Time.get_ticks_usec()
	var materials := {}
	for path in SCENES:
		if not ResourceLoader.exists(path): continue
		var scene: PackedScene = load(path)
		_kept.append(scene)
		var state := scene.get_state()
		for i in state.get_node_count(): for j in state.get_node_property_count(i):
			var v = state.get_node_property_value(i, j)
			if v is Material: materials[v] = true
	for path in MORE: if ResourceLoader.exists(path): materials[load(path)] = true
	_kept.append_array(materials.keys())
	var view := SubViewport.new(); view.size = Vector2i(16, 16); view.disable_3d = true; view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for m: Material in materials: view.add_child(_show(m))
	for part in get_tree().root.get_children():
		if part.has_method("port_warm"): for w: Array in part.port_warm(): # [shader, a mesh or null]
			var m := ShaderMaterial.new(); m.shader = w[0]
			var n := _show(m)
			if w[1]: n = MeshInstance2D.new(); n.mesh = w[1]; n.material = m
			view.add_child(n); _kept.append(m)
	add_child.call_deferred(view)
	print("[warm] %d looks, %.1f ms" % [view.get_child_count(), (Time.get_ticks_usec() - start) / 1000.0])
	for i in FRAMES: await RenderingServer.frame_post_draw
	view.queue_free()

func _show(m: Material) -> Node2D:
	if m is ParticleProcessMaterial or m is ShaderMaterial and m.shader and m.shader.get_mode() == Shader.MODE_PARTICLES:
		var p := GPUParticles2D.new(); p.amount = 1; p.fixed_fps = 0; p.position = Vector2(8, 8); p.visibility_rect = Rect2(-8, -8, 16, 16)
		p.texture = PlaceholderTexture2D.new(); p.process_material = m; p.emitting = true
		return p
	var s := Sprite2D.new(); s.texture = PlaceholderTexture2D.new(); s.texture.size = Vector2(16, 16); s.position = Vector2(8, 8); s.material = m
	return s

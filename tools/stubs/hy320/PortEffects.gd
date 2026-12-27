extends Node
## The graphics driver prepares a shader when its effect is first seen, and on the R36S the game stands still for 0.3 to 1.7 seconds each time. Here
## every effect of the game is drawn once, very small, before the first game begins. The engine keeps the results in shader_cache, so this happens once
## for each console. effects.json, made by the converter from the player's own copy (tools/effects.py), says what there is. What is done is written down
## after every effect: when the console is switched off in between, the next start goes on from there; after an update only new effects are made.
## Preparing leaves up to 300 MB in use that the game needs later. When run.sh sets PORT_EFFECTS_AGAIN=120, the game ends with the code AGAIN afterwards, or
## as soon as less than 120 MB are free, and run.sh starts it anew.
## DK_EFFECTS=0 turns it off.
const LIST := "res://port_stubs/effects.json"
const AGAIN := 75
const DONE := "user://shader_cache/port.effects"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("DK_EFFECTS") == "0" or DisplayServer.get_name() == "headless" or not FileAccess.file_exists(LIST): return
	var driver := "driver " + RenderingServer.get_video_adapter_name() + " " + RenderingServer.get_video_adapter_api_version() # another one needs all of them anew
	var done := {}
	if FileAccess.file_exists(DONE):
		var lines := FileAccess.get_file_as_string(DONE).split("\n", false)
		if lines and lines[0] == driver: for l in lines: done[l] = true
	var missing := []
	for e in JSON.parse_string(FileAccess.get_file_as_string(LIST)) + _own(): if not done.has(e.id): missing.append(e)
	if missing.is_empty(): return
	_prepare.call_deferred(missing, driver, done.is_empty())

## Shaders that our own parts put together while the game runs.
func _own() -> Array:
	var out := []
	for part in get_tree().root.get_children():
		if part.has_method("port_shaders"): for code: String in part.port_shaders(): out.append({"id": code.md5_text(), "code": code})
	return out

func _prepare(missing: Array, driver: String, anew: bool) -> void:
	var tree := get_tree()
	var start := Time.get_ticks_msec()
	var layer := CanvasLayer.new(); layer.layer = 128
	var black := ColorRect.new(); black.color = Color.BLACK; black.set_anchors_preset(Control.PRESET_FULL_RECT); layer.add_child(black)
	var text := Label.new(); text.set_anchors_preset(Control.PRESET_FULL_RECT); text.add_theme_font_size_override("font_size", 40)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; layer.add_child(text)
	var view := SubViewport.new(); view.size = Vector2i(16, 16); view.disable_3d = true; view.render_target_update_mode = SubViewport.UPDATE_ALWAYS; layer.add_child(view)
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	await tree.process_frame
	var paused := tree.paused
	tree.paused = true # the game's opening waits, and no button reaches the title behind this
	tree.root.set_disable_input(true)
	if anew: DirAccess.make_dir_recursive_absolute(DONE.get_base_dir())
	var file := FileAccess.open(DONE, FileAccess.WRITE if anew else FileAccess.READ_WRITE)
	if file and anew: file.store_line(driver)
	elif file: file.seek_end()
	var slowest := 0
	var alive := []
	var least := OS.get_environment("PORT_EFFECTS_AGAIN").to_int()
	var count := 0
	for i in missing.size():
		text.text = "Preparing effects: %d of %d\nThis happens only once.%s" % [i + 1, missing.size(), " The game restarts by itself." if least else ""]
		await RenderingServer.frame_post_draw
		var before := Time.get_ticks_msec()
		var node := _make(missing[i])
		if node: view.add_child(node)
		alive.append(node)
		await RenderingServer.frame_post_draw
		if alive.size() > 8: # particles are first moved and only drawn some frames later, so each effect stays for eight more
			var old = alive.pop_front()
			if old: old.queue_free()
		slowest = maxi(slowest, Time.get_ticks_msec() - before)
		if file and i >= 8: file.store_line(missing[i - 8].id); file.flush()
		count = i + 1
		if least and file and count >= 16 and _free() < least: break
	for k in 8: await RenderingServer.frame_post_draw
	if file: for e in missing.slice(maxi(count - 8, 0), count): file.store_line(e.id)
	if least and file:
		file.close()
		print("[effects] %d of %d prepared in %.1f s, slowest %d ms, %d MB free: starting again" % [count, missing.size(), (Time.get_ticks_msec() - start) / 1000.0, slowest, _free()])
		tree.quit(AGAIN)
		return
	tree.root.set_disable_input(false)
	tree.paused = paused
	layer.queue_free()
	print("[effects] %d prepared in %.1f s, slowest %d ms" % [missing.size(), (Time.get_ticks_msec() - start) / 1000.0, slowest])

func _free() -> int: # in MB; OS.get_memory_info() counts the swap space as well
	var f := FileAccess.open("/proc/meminfo", FileAccess.READ)
	for i in 5 if f else 0:
		var l := f.get_line()
		if l.begins_with("MemAvailable:"): return l.get_slice(":", 1).to_int() / 1024
	return 1 << 30

func _make(e: Dictionary) -> Node2D:
	var material: Material
	if e.has("particles") or e.has("blend"):
		material = ParticleProcessMaterial.new() if e.has("particles") else CanvasItemMaterial.new()
		if e.has("particles"): material.gravity = Vector3.ZERO # with the usual one, GPUParticles2D takes it for a new material and turns disable_z on
		var settings: Dictionary = e.particles if e.has("particles") else e.blend
		for k in settings: material.set(k, _picture(k) if settings[k] is bool and material.get(k) == null else settings[k])
	else:
		material = ShaderMaterial.new()
		if e.has("path"): material.shader = load(e.path)
		else: material.shader = Shader.new(); material.shader.code = e.code
		if material.shader == null: return null
	if material is ParticleProcessMaterial or material is ShaderMaterial and material.shader.get_mode() == Shader.MODE_PARTICLES:
		var p := GPUParticles2D.new(); p.amount = 1; p.fixed_fps = 0; p.position = Vector2(8, 8); p.visibility_rect = Rect2(-8, -8, 16, 16)
		p.texture = PlaceholderTexture2D.new(); p.process_material = material; p.emitting = true
		return p
	var s := Sprite2D.new(); s.texture = GradientTexture1D.new(); s.texture.width = 16; s.texture.gradient = Gradient.new(); s.position = Vector2(8, 8); s.scale.y = 16.0; s.material = material
	return s

func _picture(setting: String) -> Texture2D: # any will do: the shader's text only depends on whether there is one
	return GradientTexture1D.new() if setting.contains("ramp") else CurveTexture.new() if setting.ends_with("curve") else PlaceholderTexture2D.new()

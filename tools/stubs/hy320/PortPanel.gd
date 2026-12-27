extends StyleBox
## The game's panel frames, drawn as nine plain rectangles. Godot draws a stretched frame as one rectangle and works out for every pixel which
## part of the frame it shows; over a full screen that takes a small GPU 15 ms and more. The result is the same picture.
## Used by PortPanels for frames whose middle has only one colour.
var old: StyleBoxTexture
static var hollow := {} # canvas items whose middle PortPanels draws in one plain colour
var colour := Color(0, 0, 0, 0) # of the middle, in the frame's picture
var plain := false # tests: draw as the game does,
var shift := 0.0 # this far aside

func setup(from: StyleBoxTexture) -> void:
	old = from
	for side in 4: set_content_margin(side, from.get_margin(side))

func middle(rect: Rect2) -> Rect2: return _get_draw_rect(rect).grow_individual(-old.texture_margin_left, -old.texture_margin_top, -old.texture_margin_right, -old.texture_margin_bottom)

func _get_minimum_size() -> Vector2: return old.get_minimum_size()
func _get_draw_rect(rect: Rect2) -> Rect2: return rect.grow_individual(old.expand_margin_left, old.expand_margin_top, old.expand_margin_right, old.expand_margin_bottom)

func _draw(item: RID, rect: Rect2) -> void:
	if plain: old.draw(item, Rect2(rect.position + Vector2(shift, shift), rect.size)); return
	var to := _get_draw_rect(rect)
	var from := old.region_rect if old.region_rect.has_area() else Rect2(Vector2.ZERO, old.texture.get_size())
	var a := Vector2(old.texture_margin_left, old.texture_margin_top); var b := Vector2(old.texture_margin_right, old.texture_margin_bottom)
	if to.size.x < a.x + b.x or to.size.y < a.y + b.y: old.draw(item, rect); return
	var x := [to.position.x, to.position.x + a.x, to.end.x - b.x, to.end.x]; var y := [to.position.y, to.position.y + a.y, to.end.y - b.y, to.end.y]
	var u := [from.position.x, from.position.x + a.x, from.end.x - b.x, from.end.x]; var v := [from.position.y, from.position.y + a.y, from.end.y - b.y, from.end.y]
	var picture := old.texture.get_rid(); var open := colour.a == 0.0 or hollow.has(item)
	for j in 3:
		for i in 3:
			if open and i == 1 and j == 1: continue
			var r := Rect2(x[i], y[j], x[i + 1] - x[i], y[j + 1] - y[j])
			if r.has_area(): RenderingServer.canvas_item_add_texture_rect_region(item, r, picture, Rect2(u[i], v[j], u[i + 1] - u[i], v[j + 1] - v[j]), old.modulate_color)

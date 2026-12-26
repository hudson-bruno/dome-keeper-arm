"""Shaders for PortBake.gd, made from the player's own files: the two mine shaders write their result once into a texture,
without the light. The light, which changes every frame, is mixed in by PortBake's own small shaders. How the alpha
channel of the texture is used:  0 = nothing;  0.1 to 0.4 = background, 0.1 per combination of S (in shadow unless lit)
and W (takes on the light colour);  0.5 to 1 = rock, share of the light colour."""
import re

ROCK = "res://content/map/shaders/map_main_stones_new.gdshader"
BACK = "res://content/map/shaders/map_background_edges.gdshader"

def swap(t, old, new):
    if t.count(old) != 1: raise SystemExit(f"unknown map shader: {t.count(old)} places match {old!r}")
    return t.replace(old, new)

def edit(t, pattern, new):
    """The same for a place that is described by the names in it; \\1 in new is what the brackets match."""
    if len(re.findall(pattern, t, re.M)) != 1: raise SystemExit(f"unknown map shader: {len(re.findall(pattern, t, re.M))} places match {pattern!r}")
    return re.sub(pattern, new, t, flags=re.M)

NO_LIGHT = (r"(\bvec4 light_px = )[^;]*;", r"\1vec4(0.0);")

def end(t, extra):
    i = t.rindex("}"); return t[:i] + extra + t[i:]

def rock(t):
    t = swap(t, "render_mode blend_mix;", "render_mode blend_disabled;")
    t = edit(t, *NO_LIGHT)
    return edit(t, r"\bCOLOR\.a = tunnel_cutout;",
        "if (tunnel_cutout < 0.5) discard; // the background is already there\n\tCOLOR.a = 0.5 + 0.5 * step(0.5, outline) * (1.0 - damage_value) * visible_area;")

def back(t):
    t = swap(t, "render_mode blend_mix;", "render_mode blend_disabled;")
    t = edit(t, *NO_LIGHT)
    t = edit(t, r"(\bfloat lit_shadow = )[^;]*;", r"\g<1>0.0;")
    t = edit(t, r"^(\t)COLOR\.rgb \+= grad_color[^;]*;", r"\1")
    return end(t, """
	bool bake_edge = cave_just_outline > 0.5;
	bool bake_open = cave_mask < 0.5 && !bake_edge && cave_mask_inner < 0.5;
	bool bake_stone = bake_open && small_stone_highlights > 0.5;
	bool bake_shade = bake_open && top_shadow > 0.5 && (bake_stone || outline > 0.5);
	COLOR.a = COLOR.a < 0.5 ? 0.0 : 0.1 + (bake_shade ? 0.1 : 0.0) + (bake_stone || bake_edge ? 0.2 : 0.0);
""")

# Shows the baked background with the light of this frame. The glow of the sky near the surface is not baked: its settings and its lines are cut out of the
# player's own shader. The look-up of the sky's colour, the same for every pixel, goes to the vertex function.
SHOW = """shader_type canvas_item;
uniform sampler2D light_map : source_color;
uniform vec2 pixel_size;
%(settings)svarying flat vec4 sky;
void vertex() {
%(colour)s	sky = %(name)s;
}
void fragment() {
	lowp vec4 baked = texture(TEXTURE, UV);
	if (baked.a < 0.05 || baked.a > 0.45) discard;
	lowp vec4 light = texture(light_map, floor(UV * pixel_size) / pixel_size);
	lowp float code = floor(baked.a * 10.0 + 0.5) - 1.0; // 0 to 3
	lowp float tint = step(1.5, code);
	lowp float shade = code - 2.0 * tint;
	lowp vec3 c = mix(baked.rgb, light.rgb, max(light.a - 0.9, 0.0) * tint);
	c = mix(c, mix(baked.rgb * 0.85, c, light.a), shade);
	COLOR = vec4(c, 1.0);
	vec4 %(name)s = sky;
%(glow)s}
"""

def show(t):
    def line(pattern):
        m = re.findall(pattern, t, re.M)
        if len(m) != 1: raise SystemExit(f"unknown map shader: {len(m)} places match {pattern!r}")
        return m[0].strip() + "\n"
    name = "bg_color"; wanted = ["start_r", "start_b", "ground_color", "palette", "grad_length", "u_grad_offset"]
    settings = "".join(line(rf"^(?:uniform|const)\b[^;\n]*\b{n}\b[^;\n]*;") for n in wanted)
    glow = "".join("\t" + line(p) for p in (r"^\tfloat g_offset\b[^;\n]*;", r"^\tfloat g_length\b[^;\n]*;", r"^\tvec3 grad_color\b[^;\n]*;", r"^\tCOLOR\.rgb \+= grad_color[^;\n]*;"))
    return SHOW % {"settings": settings, "colour": "\t" + line(rf"^\tvec4 {name}\b[^;\n]*;"), "name": name, "glow": glow}

# These two read the finished picture at its own size, so they never use the smaller copies that Godot makes for this filter.
SCREEN = ["res://systems/camera/vignette/vignette.gdshader", "res://content/keeper/edge_light.gdshader"]

def make(read):
    f = lambda p: read(p).decode().replace("\r\n", "\n")
    screen = {p: edit(f(p), r"(\bhint_screen_texture\b.*)_mipmap;", r"\1;").encode() for p in SCREEN}
    return screen | {"res://port_stubs/rock_bake.gdshader": rock(f(ROCK)).encode(), "res://port_stubs/back_bake.gdshader": back(f(BACK)).encode(),
                     "res://port_stubs/back_show.gdshader": show(f(BACK)).encode()}

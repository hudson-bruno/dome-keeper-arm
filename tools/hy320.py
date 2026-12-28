"""What the converter does differently for the HY320 (patch_pck.py --hy320). Without that option nothing here is used.
- stubs/hy320/ holds our scripts that only this target has, and its own versions of some others.
- Our other scripts are the common ones. There, only the way they hear of new nodes is changed: through PortNodes.gd, by class or name.
- The texts of some of our shaders are completed with settings, lines and numbers cut out of the player's own shaders."""
import os, re

STUBS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stubs")
AUTOLOADS = ["PortPanels", "PortBake", "PortCombine", "PortSky", "PortLights", "PortGlow", "PortSounds", "PortStart", "PortSpecks", "PortBits", "PortSnow", "PortFog",
             "PortAmbience", "PortFit", "PortTree", "PortLoadout", "PortWarm", "PortUndrawn", "PortHints"]
# Common script -> classes and names of the nodes that it wants to hear of.
LISTEN = {"PortMemory": '["SubViewport"]', "PortSounds": '["AudioStreamPlayer"]', "PortSpecks": '["CPUParticles2D", "GPUParticles2D"]', "PortStart": '["ScrollContainer"]',
          "PortFit": '["Container"]', "PortAmbience": '[], ["BattleAmbience"]', "PortLights": '[], [&"ViewportLights"]'}
# PortPanels.gd looks at a node's own colour, so the menu must not be made see-through behind its back.
SHOWN = [("RenderingServer.canvas_item_set_modulate(get_canvas_item(), Color(1, 1, 1, 0.01))", "modulate = Color(1, 1, 1, 0.01)"),
         ("RenderingServer.canvas_item_set_modulate(get_canvas_item(), modulate)", "modulate = Color.WHITE")]

def swap(text, old, new, where):
    if text.count(old) != 1: raise SystemExit(f"{where}: {text.count(old)} places match {old!r}")
    return text.replace(old, new)

def stub(name):
    """The text of one of our scripts for this target."""
    own = os.path.join(STUBS, "hy320", name + ".gd")
    if os.path.exists(own): return open(own, "rb").read()
    text = open(os.path.join(STUBS, name + ".gd"), encoding="utf-8", newline="").read()
    if name == "PortFit": # its picture is 16:9, which never reaches above the painted sky
        lines = [l for l in text.split("\n") if "is ParallaxBG" in l]
        if len(lines) != 1: raise SystemExit(f"{name}: not one line about the sky")
        text = swap(text, lines[0] + "\n", "", name)
    if name in LISTEN:
        lines = [l for l in text.split("\n") if "get_tree().node_added.connect(" in l and "LandingStage" not in l] # that one is a class of the game
        if len(lines) != 1 or not lines[0].endswith(")"): raise SystemExit(f"{name}: not one line that listens to new nodes")
        line = lines[0]
        new = line.replace("get_tree().node_added.connect(", 'get_node("/root/PortNodes").tell(')
        text = swap(text, line, new[:-1] + ", " + LISTEN[name] + ")", name)
    if name == "PortTreeMenu":
        for old, new in SHOWN: text = swap(text, old, new, name)
    return text.encode()

# ---- texts of shaders. %(name)s is filled from the player's own files; the words in capitals are filled by the script that uses the text.
NUMBER = r"(-?\d+(?:\.\d*)?)f?"

class Shader:
    def __init__(self, read, path): self.path = path; self.text = re.sub(r"//[^\n]*", "", read(path).decode().replace("\r\n", "\n"))
    def one(self, pattern):
        """What the only match gives: the text, or the numbers in the brackets."""
        found = re.findall(pattern, self.text, re.M)
        if len(found) != 1: raise SystemExit(f"unknown shader {self.path}: {len(found)} places match {pattern!r}")
        return found[0]
    def numbers(self, pattern): f = self.one(pattern); return [float(x) for x in ((f,) if isinstance(f, str) else f)]
    def settings(self, names): return "".join(self.one(rf"^(?:uniform|const)\b[^;\n]*\b{n}\b[^;\n]*;") + "\n" for n in names)

BACK_SHOW = """shader_type canvas_item;
render_mode MODE;
uniform sampler2D light_map : source_color;
%(settings)svarying flat vec4 sky;
void vertex() {
	%(colour)s
	sky = %(name)s;
}
void fragment() {
	lowp vec4 baked = texture(TEXTURE, UV);
	HOLES
	lowp vec4 light = texture(light_map, UV);
	lowp float code = floor(baked.a * 10.0 + 0.5) - 1.0; // 0 to 3
	lowp float tint = step(1.5, code);
	lowp float shade = code - 2.0 * tint;
	lowp vec3 c = mix(baked.rgb, light.rgb, max(light.a - 0.9, 0.0) * tint);
	c = mix(c, mix(baked.rgb * 0.85, c, light.a), shade);
	COLOR = vec4(c, 1.0);
	// SKY
	vec4 %(name)s = sky;
%(glow)s	// END
}
"""
def back_show(read):
    """As show() in bake_shaders.py: the finished background with the light of this frame and the glow of the sky, which PortBake.gd leaves out further down."""
    s = Shader(read, "res://content/map/shaders/map_background_edges.gdshader"); name = "bg_color"
    glow = [r"^\tfloat g_offset\b[^;\n]*;", r"^\tfloat g_length\b[^;\n]*;", r"^\tvec3 grad_color\b[^;\n]*;", r"^\tCOLOR\.rgb \+= grad_color[^;\n]*;"]
    return BACK_SHOW % {"settings": s.settings(["start_r", "start_b", "ground_color", "palette", "grad_length", "u_grad_offset"]), "name": name,
                        "colour": s.one(rf"^\tvec4 {name}\b[^;\n]*;").strip(), "glow": "".join(s.one(p) + "\n" for p in glow)}

FLAT = """shader_type canvas_item;
render_mode unshaded, blend_disabled;
%(settings)suniform vec4 at;
varying flat vec3 c;
void vertex() {
	vec4 input = at;
	%(colour)s
	c = output.rgb;
}
void fragment() { COLOR = vec4(c, 1.0); }
"""
def flat(read):
    s = Shader(read, "res://systems/style/materials/palette_swap_shader_label.gdshader")
    return FLAT % {"settings": s.settings(["palette", "start"]), "colour": s.one(r"^\tvec4 output\b[^;\n]*;").strip()}

# For one centre. What is the same for the whole picture is worked out once: the radii of the rings.
DARK = """shader_type canvas_item;
render_mode blend_disabled;
%(settings)suniform vec4 center;
uniform vec3 base;
varying flat vec4 rings;
varying flat vec2 cell;
void vertex() {
	float t = TIME * %(speed)f;
	rings = vec4(center.z * %(size)f) + vec4(sin(t), sin(t), sin(t + %(turn)f), sin(t + 2.0 * %(turn)f)) * %(sway)f + vec4(0.0, 0.0, %(second)f, %(third)f);
	cell = TEXTURE_PIXEL_SIZE / zoom;
}
void fragment() {
	vec3 c = COLOR.rgb;
	vec2 at = floor(UV / cell) * cell;
	float far = distance(at * vec2(aspect_ratio, 1.0), (vec2(0.5) + center.xy) * vec2(aspect_ratio, 1.0)) * zoom.x * %(zoom)f;
	float light = (dot(step(vec4(far), rings), vec4(1.0, vec3(%(share)f))) + %(share)f * brightness_bias) / (1.0 + float(%(bands)d + brightness_bands) * %(share)f);
	vec3 dark = c * light;
	dark = base + mix(dark, dark.ggg * color_conversion, clamp(%(grey)f * (1.0 - light), 0.0, 1.0));
	float open = step(%(edge)f, texture(light_cutouts, UV * light_cutout_scale + light_cutout_offset).a);
	c = mix(c, clamp(dark, 0.0, 1.0), clamp(vignette_alpha - open, 0.0, 1.0));
	GRADE
	COLOR = vec4(c, 1.0);
}
"""
def dark(read):
    """The game's darkening of the deep mine, for the step in which PortCombine.gd adjusts the colours anyway."""
    s = Shader(read, "res://systems/camera/vignette/vignette.gdshader"); one = lambda p: s.numbers(p)[0]
    bands = int(one(rf"\bint bands = {NUMBER};"))
    if bands != 3: raise SystemExit("unknown shader " + s.path)
    part, power = s.numbers(rf"pow\(float\(i\) */ *{NUMBER}, *{NUMBER}\)")
    return DARK % {"settings": s.settings(["light_cutouts", "zoom", "color_conversion", "vignette_alpha", "light_cutout_offset", "light_cutout_scale", "aspect_ratio", "brightness_bias", "brightness_bands"]),
                   "speed": one(rf"\bfloat t = TIME \* {NUMBER};"), "size": one(rf"\bfloat size = strength \* {NUMBER};"), "turn": one(rf"sin\(t \+ {NUMBER} \* float\(i\)\)"),
                   "sway": one(rf"\bfloat magnitude = {NUMBER};"), "share": one(rf"\bfloat alpha = {NUMBER};"), "second": (1 / part) ** power, "third": (2 / part) ** power, "bands": bands,
                   "zoom": one(rf"\bfloat zoom_factor = zoom\.x \* {NUMBER};"), "grey": one(rf"\bfloat w = clamp\({NUMBER} \*"), "edge": one(rf"\bstep\({NUMBER}, *texture\(light_cutouts")}

# A flake as a single point whose place follows from its age alone. In the game each is moved step by step; its slow swirl of the air, read from a picture
# at every step, is an average with a sway per flake here.
SNOW = """shader_type canvas_item;
uniform highp float clock;
uniform float number; // flakes in the whole width, and how wide the part is that is drawn
uniform float width;
uniform float shown;
uniform float middle; // of the view
uniform float life;
uniform float size_all;
uniform float fall;
uniform float top;
uniform float strength; // of the wind now, without its direction
uniform vec2 origin; // of the node
uniform float since; // the last whole second, and the way of the wind up to now, then, and 1, 2 ... seconds before
uniform highp float way[17];
uniform float pixels;
uniform sampler2D veil : filter_linear, repeat_disable; // what the game lays over these flakes, when PortSky.gd has it in its picture
uniform vec4 veil_tint = vec4(0.0);
uniform vec4 veil_box = vec4(0.0, 0.0, 1.0, 1.0);
varying flat lowp vec4 tint;
highp float rnd(highp float i, highp float k) { return fract(sin(mod(i * 12.9898 + k * 78.233, 6.2831853) + i * 0.37) * 4375.5453); }
highp float gone(float ago) {
	if (ago < since) return mix(way[0], way[1], ago / max(since, 0.001));
	float p = min(ago - since + 1.0, 15.999);
	int j = int(p);
	return mix(way[j], way[j + 1], fract(p));
}
void vertex() {
	highp float i = floor(VERTEX.x + 0.5);
	highp float turn = clock / life - i / (number * shown / width);
	float round = floor(turn);
	float age = (turn - round) * life;
	i += mod(round, 7.0) * 577.0; // another flake in the next round
	float r = rnd(i, 1.0);
	float s = %(sizes)s;
	s = max(s * size_all, %(least)f);
	float v = (rnd(i, 2.0) * %(spread)f + fall) * size_all;
	float a = 0.9 + 1.2 * rnd(i, 3.0); // the air makes a flake a little faster
	float land = %(ground)f + 2.0 + s * %(depth)f - top;
	float falls = (sqrt(v * v + 2.0 * a * land) - v) / a;
	float t = min(age, falls);
	float air = 0.15 + 0.45 * rnd(i, 4.0);
	float stir = abs(1.0 - s) * strength * %(wind)f;
	float k = stir + 1.0 + air * (0.5 + 0.5 * stir);
	highp float x = rnd(i, 5.0) * shown - 10.0 * t + (gone(age - t) - gone(age)) * k * k * k + 7.0 * sin(t * 0.7 + r * 40.0);
	x = middle + mod(x - middle, shown) - 0.5 * shown;
	float alive = turn < 0.0 ? 0.0 : 1.0 - smoothstep(0.9, 0.93, age / life);
	VERTEX = vec2(x, top + v * t + 0.5 * a * t * t) - origin;
	POINT_SIZE = 2.0 * s * alive * pixels;
	if (alive < 0.05) VERTEX = vec2(1.0e6);
	lowp vec3 colour = vec3(1.0);
	if (veil_tint.a > 0.0) {
		vec2 at = (vec2(x, top + v * t + 0.5 * a * t * t) - veil_box.xy) / veil_box.zw;
		if (at.y < 1.0) {
			vec4 over = textureLod(veil, at, 0.0) * veil_tint;
			colour = mix(colour, over.rgb, over.a);
		}
	}
	tint = vec4(colour, pow(r, %(alpha)f));
}
void fragment() { COLOR = tint * COLOR; }
"""
def snow(read):
    s = Shader(read, "res://content/weather/snow/snow_new.gdshader"); one = lambda p: s.numbers(p)[0]
    limits = [float(x) for x in re.findall(rf"\bif \(rand > {NUMBER}\)", s.text)]
    sizes = [(float(a), float(b)) for a, b in re.findall(rf"TRANSFORM\[0\]\.x = {NUMBER} \+ rand *\* *{NUMBER};", s.text)]
    if len(limits) != 3 or len(sizes) != 4: raise SystemExit("unknown shader " + s.path)
    pick = "%f + r * %f" % sizes[3]
    for l, (a, b) in reversed(list(zip(limits, sizes))): pick = f"(r > {l:f}) ? ({a:f} + r * {b:f}) : ({pick})"
    ground, depth = s.numbers(rf"TRANSFORM\[3\]\.y > {NUMBER} \+ TRANSFORM\[0\]\.x *\* *{NUMBER}")
    return SNOW % {"sizes": pick, "least": one(rf"TRANSFORM\[0\]\.x = clamp\(TRANSFORM\[0\]\.x, {NUMBER}, [\d.]+\);"), "ground": ground, "depth": depth,
                   "spread": one(rf"VELOCITY\.y = .*\) \* {NUMBER} \+ gravity;"), "wind": one(rf"length\(wind *\* *{NUMBER}\)"), "alpha": one(rf"COLOR\.a = pow\(rand, {NUMBER}\);")}

def make(read):
    """Files that this target adds to the pack or replaces, besides the scripts."""
    import hint_edits
    new = {f"res://port_stubs/{name}.txt": f(read).encode() for name, f in (("back_show", back_show), ("flat", flat), ("dark", dark), ("snow", snow))}
    path = "res://content/map/tile/RigidBodyWakeupCall.tscn.remap" # the area that wakes resources next to a broken tile, see stubs/hy320/PortWake.gd
    new |= {"res://port_stubs/GameWake.tscn.remap": read(path), path: b'[remap]\n\npath="res://port_stubs/Wake.tscn"\n', "res://port_stubs/PortWake.gd": stub("PortWake"),
            "res://port_stubs/Wake.tscn": b'[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://port_stubs/PortWake.gd" id="1"]\n\n[node name="WakeupCall" type="Node2D"]\nscript = ExtResource("1")\n'}
    return new | hint_edits.make(read)

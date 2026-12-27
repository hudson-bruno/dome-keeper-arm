"""Speed up the two shaders that draw the mine, by editing the player's own files. The picture stays the same: pixels skip
work whose result cannot be seen (rock inside a tunnel, background behind rock, edges in rock that is still hidden)."""
import re

ROCK = "res://content/map/shaders/map_main_stones_new.gdshader"
BACK = "res://content/map/shaders/map_background_edges.gdshader"

def one(pattern, text):
    m = re.findall(pattern, text, re.M)
    if len(m) != 1: raise SystemExit(f"unknown map shader: {len(m)} places match {pattern!r}")
    return m[0]

def take(names, text):
    """Cut the lines that declare these variables; returns the lines and the rest."""
    out = []
    for n in names:
        l = one(rf"^\t[\w ]*\b(?:float|vec2) {n} = .*;\n", text); out.append(l); text = text.replace(l, "", 1)
    return "".join(out), text

def rock(t):
    head, body = t.split("void fragment()")
    edges, body = take(["line_size", "outline", "hardness_edge_size", "edge_size", "edge_line"], body)
    cut, body = take(["mask", "tunnel_cutout"], body)
    noise = one(r"^.*\bvec2 displaced_uv = .*;\n", body)
    body = body.replace(noise, noise + cut + "\tif (tunnel_cutout < 0.5) discard; // inside a tunnel: nothing to draw\n", 1)
    start = one(r"^\tmixed_falloff = max\(.*;\n", body); end = one(r"^\tlowp float visible_area = .*;\n", body)
    a = body.index(start) + len(start); b = body.index(end) + len(end); inner = body[a:b]; decl = ""
    for kind, n in (("vec3", "final_color"), ("vec3", "stone_color_inv"), ("float", "damage_value"), ("float", "visible_area")):
        one(rf"lowp {kind} {n} = ", inner); inner = inner.replace(f"lowp {kind} {n} = ", f"{n} = ", 1); decl += f"\tlowp {kind} {n} = {kind}(0.0);\n"
    body = body[:a] + decl + "\tif (mixed_falloff >= shadow_pos) { // the rest is hidden rock: only the background colour\n" + edges + inner + "\t}\n" + body[b:]
    return head + "void fragment()" + body

def back(t):
    a = one(r"^\tfloat alpha_px = .*;\n", t); c = one(r"^\tCOLOR\.a = .*;\n", t); start = one(r"^void fragment\(\) \{\n", t)
    t = t.replace(a, "", 1).replace(c, "", 1)
    return t.replace(start, start + a + c.replace("COLOR.a =", "float seen =") + "\tif (seen <= 0.0) discard; // behind rock\n\tCOLOR.a = seen;\n", 1)

def edit(read): return {p: f(read(p).decode().replace("\r\n", "\n")).encode() for p, f in ((ROCK, rock), (BACK, back))}

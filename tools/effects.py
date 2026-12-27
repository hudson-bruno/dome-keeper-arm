"""Finds everything in a converted pack that the graphics driver has to prepare a shader for: shader files, shaders inside scenes, and the kinds of particle and
blend materials. PortEffects.gd draws each of them once at the first start, so that none has to be made in the middle of a game.
As a program: effects.py PACK lists them."""
import json, re, struct, sys

class Scene:
    """The parts of a binary Godot 4 resource (RSRC) that are needed here: all inner resources with their properties."""
    SIZES = {1: 0, 2: 4, 3: 4, 4: 4, 10: 8, 11: 16, 12: 12, 13: 16, 14: 16, 15: 24, 16: 36, 17: 48, 18: 24, 20: 16, 23: 4, 40: 8, 41: 8, 42: 0, 43: 0, 45: 8, 46: 16, 47: 12, 50: 16, 51: 16, 52: 64}
    ITEMS = {32: 4, 33: 4, 35: 12, 36: 16, 37: 8, 48: 8, 49: 8, 53: 16}
    def __init__(self, d):
        self.d = d; self.o = 4
        big, wide = self.u(), self.u(); assert not big and not wide
        self.u(); self.u(); self.u(); self.text(); self.o += 8; flags = self.u(); self.o += 8
        if flags & 8: self.text()
        self.o += 44; self.names = [self.text() for _ in range(self.u())]; self.outer = []
        for _ in range(self.u()): self.outer.append((self.text(), self.text())); self.o += 8 if flags & 2 else 0
        places = []
        for _ in range(self.u()): places.append((self.text(), struct.unpack_from("<Q", d, self.o)[0])); self.o += 8
        self.inner = []
        for path, at in places:
            self.o = at; kind = self.text(); self.inner.append((path, kind, dict((self.name(), self.value()) for _ in range(self.u()))))
    def u(self): v, = struct.unpack_from("<I", self.d, self.o); self.o += 4; return v
    def text(self): n = self.u(); s = self.d[self.o:self.o + n]; self.o += n; return s.rstrip(b"\0").decode("utf-8", "replace")
    def name(self):
        i = self.u()
        if i >> 31: n = i & 0x7fffffff; s = self.d[self.o:self.o + n]; self.o += n; return s.rstrip(b"\0").decode("utf-8", "replace")
        return self.names[i]
    def value(self):
        t = self.u(); d = self.d
        if t in self.SIZES:
            at = self.o; self.o += self.SIZES[t]
            if t == 2: return struct.unpack_from("<I", d, at)[0] != 0
            if t in (3, 4, 40, 41): return struct.unpack_from({3: "<i", 4: "<f", 40: "<q", 41: "<d"}[t], d, at)[0]
            return None if t == 1 else ("raw", t)
        if t in (5, 44): return self.text()
        if t == 22:
            a, b = struct.unpack_from("<HH", d, self.o); self.o += 4
            return ("path", [self.name() for _ in range(a + (b & 0x7fff))])
        if t == 24:
            k = self.u()
            return None if k == 0 else ("outer", self.text(), self.text()) if k == 1 else ("inner", self.u()) if k == 2 else ("outer", *self.outer[self.u()])
        if t == 26: return {json.dumps(self.value(), default=str): self.value() for _ in range(self.u() & 0x7fffffff)}
        if t == 30: return [self.value() for _ in range(self.u() & 0x7fffffff)]
        if t == 31: n = self.u(); self.o += n + -n % 4; return ("raw", t)
        if t == 34: return [self.text() for _ in range(self.u())]
        if t in self.ITEMS: n = self.u(); self.o += n * self.ITEMS[t]; return ("raw", t)
        raise ValueError(f"unknown kind of value {t}")

KIND = re.compile(r"^\s*shader_type\s+(\w+)", re.M)
# What the engine builds the text of a particle shader from: which curves and pictures are there, and these settings.
PICTURES = re.compile(r"_(curve|texture|ramp)$|^emission_(point|normal|color)_texture$")
SETTINGS = {"emission_shape", "sub_emitter_mode", "attractor_interaction_enabled", "collision_mode", "collision_use_scale", "turbulence_enabled", "particle_flag_align_y", "particle_flag_rotate_y", "particle_flag_disable_z",
            "particle_flag_damping_as_friction"}
BLEND = {"blend_mode", "light_mode", "particles_animation"}

def find(names, read):
    """names of a pack and how to read one -> {"files": [...], "texts": [...], "particles": [...], "blends": [...]}, each effect once."""
    files, texts, particles, blends = [], {}, {}, {}
    for n in sorted(names):
        if n.endswith(".gdshader"):
            m = KIND.search(re.sub(r"/\*.*?\*/|//[^\n]*", "", read(n).decode("utf-8", "replace"), flags=re.S))
            if m and m[1] in ("canvas_item", "particles"): files.append(n)
        elif n.endswith((".scn", ".res")):
            d = read(n)
            if d[:4] != b"RSRC" or not (b"ParticleProcessMaterial\0" in d or b"\x07\0\0\0Shader\0" in d or b"CanvasItemMaterial\0" in d): continue
            for path, kind, p in Scene(d).inner:
                if kind == "Shader" and p.get("code"):
                    m = KIND.search(re.sub(r"/\*.*?\*/|//[^\n]*", "", p["code"], flags=re.S))
                    if m and m[1] in ("canvas_item", "particles"): texts[p["code"]] = n
                elif kind == "ParticleProcessMaterial":
                    s = {k: v for k, v in p.items() if k in SETTINGS and (v or k == "attractor_interaction_enabled")} # that one is on when nothing is said
                    s.update((k, True) for k, v in p.items() if PICTURES.search(k) and v is not None)
                    particles[json.dumps(s, sort_keys=True)] = n
                elif kind == "CanvasItemMaterial":
                    s = {k: v for k, v in p.items() if k in BLEND and v}
                    if s: blends[json.dumps(s, sort_keys=True)] = n
    return {"files": files, "texts": sorted(texts), "particles": [json.loads(k) for k in sorted(particles)], "blends": [json.loads(k) for k in sorted(blends)]}

def listing(names, read):
    """The same as the bytes of effects.json for PortEffects.gd. An id changes with the text of the shader, so an update makes again only what is new."""
    import hashlib
    e = find(names, read); h = lambda b: hashlib.md5(b).hexdigest(); out = [{"id": h(read(n)), "path": n} for n in e["files"]] + [{"id": h(c.encode()), "code": c} for c in e["texts"]]
    out += [{"id": h(json.dumps([k, s], sort_keys=True).encode()), k: s} for k, l in (("particles", e["particles"]), ("blend", e["blends"])) for s in l]
    return json.dumps(out).encode()

if __name__ == "__main__":
    from pck import Pck
    p = Pck(sys.argv[1]); e = find(p.files, p.read)
    print({k: len(v) for k, v in e.items()}, len(json.dumps(e)), "bytes")
    for k in ("files", "particles", "blends"): print(k, *e[k], sep="\n  ")

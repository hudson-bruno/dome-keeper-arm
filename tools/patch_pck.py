"""Build a patched Dome Keeper pack that runs on stock Godot 4.3 (personal use, own copy only).

Usage: patch_pck.py <original.pck> <patched.pck> [--audio DIR] [--half-textures] [--free-maps] [--diagnostic] [--force]
  --audio   use re-encoded audio produced by audio.py
  --lean-monsters   the monsters' step with less work    --near-borders   make large maps faster (both: same game, see patches/)
  --lighter-fog   draw fog with less work (see stubs/PortFog.gd)
  --prepare-effects   make the graphics driver's shaders for all effects at the first start (see stubs/PortEffects.gd)
  --fast-start   the same way to the title in less time (see fast_start.py)
  --screen-4x3  show the whole boot picture on a 4:3 screen
  --hy320   for the HY320 projector: its own way to draw, see hy320.py (has its own fog, so without --lighter-fog)
  --diagnostic   print engine memory and frame rate every 5 seconds, and flush the output at once
  --half-textures   store the textures in half_textures.json at half size
  --free-maps   free off-screen loadout maps and draw the maps' soft masks at half size
  --latin-only   leave out the Chinese, Japanese and Korean fonts (those languages then show boxes)
  --force   accept an unknown game version
Bring your own game: this repository holds only our own code, resource paths and identifiers. Every game
file in the output comes from the player's own pack, which is only read.
"""
import hashlib, json, os, re, struct, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "../patches")]
from pck import Pck
TARGET = None
if "--hy320" in sys.argv: import hy320 as TARGET

KNOWN = {"43a1a940f5ef6c736ca98723e729ce7a491d291c7e07c584f5d8cd30b214824d": "Dome Keeper v5.0.8.25 (Steam, Windows)"}

def check_setup(path):
    """Stop with a clear message before the long work when something that the conversion needs is missing."""
    if not os.path.isfile(path): sys.exit(f"File not found: {path}")
    if sys.version_info < (3, 14): sys.exit(f"Python 3.14 or newer is needed, this is {sys.version.split()[0]}. See docs/development.md.")
    try: import numpy
    except ImportError: sys.exit("The Python package numpy is needed. See docs/development.md.")
    ffmpeg = os.environ.get("FFMPEG", "ffmpeg")
    try: found = subprocess.run([ffmpeg, "-hide_banner", "-encoders"], capture_output=True, text=True).stdout.split()
    except OSError: sys.exit(f"Cannot run {ffmpeg}. Install ffmpeg, or set FFMPEG to its path.")
    for name in ("libvorbis", "libwebp"):
        if name not in found: sys.exit(f"{ffmpeg} was built without {name}. Set FFMPEG to one that has it.")

def check_version(path, force):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while b := f.read(1 << 24): h.update(b)
    if h.hexdigest() in KNOWN: print("input:", KNOWN[h.hexdigest()]); return
    msg = f"Unknown domekeeper.pck (sha256 {h.hexdigest()}).\nSupported: " + ", ".join(KNOWN.values())
    if not force: sys.exit(msg + "\nNothing was written. Use --force to try anyway.")
    print("WARNING:", msg)

def stub(n):
    if TARGET: return TARGET.stub(n)
    return open(os.path.join(HERE, "stubs", n + ".gd"), "rb").read()
def gstr(s):
    b = s.encode(); return struct.pack("<II", 4, len(b)) + b + b"\0" * (-len(b) % 4)

def rename_identifier(data, old, new):
    """Rename an identifier inside a .gdc token file (version 100); stored uncompressed afterwards."""
    from compression import zstd
    assert data[:4] == b"GDSC" and struct.unpack_from("<I", data, 4)[0] == 100
    b = zstd.decompress(data[12:]) if struct.unpack_from("<I", data, 8)[0] else data[12:]
    n, = struct.unpack_from("<I", b, 0); o = 20; r = b[:20]; hits = 0
    for _ in range(n):
        l, = struct.unpack_from("<I", b, o); raw = b[o+4:o+4+4*l]; o += 4 + 4*l
        if bytes(x ^ 0xb6 for x in raw).decode("utf-32-le") == old:
            raw = bytes(x ^ 0xb6 for x in new.encode("utf-32-le")); hits += 1
        r += struct.pack("<I", len(raw) // 4) + raw
    assert hits == 1
    return data[:8] + struct.pack("<I", 0) + r + b[o:]

# Identifier edits applied to the player's own compiled scripts:
# a property that exists only in the developer's engine, and the platform class to create.
RENAMES = [("res://systems/platform/Platform.gdc", "PlatformFacadeDummy", "PortPlatformFacade"),
           ("res://stages/level/Viewports.gdc", "multi_viewport_focus", "metadata/multi_viewport_focus")]
# With --free-maps, PortMemory.gd draws these two render targets smaller; the scripts keep working in full-size units.
RENAMES_MAPS = [("res://content/map/MapLights.gdc", "size", "size_2d_override"),
                ("res://content/keeper/keeper2/BundleResourceTracker.gdc", "size", "size_2d_override")]
# The map scene starts with placeholder render targets of 2048x2048 and 2000x2000 until the game sets the real size.
PLACEHOLDERS = "res://content/map/Map.tscn"
# --latin-only: these fonts (37 MB, always loaded) are replaced by the small Noto Sans of the same pack.
CJK_FONTS = re.compile(r"/(Noto Sans Mono CJK JP Regular|NotoSansSC-Regular|NotoSansTC-Regular|NotoSansKR-Regular)\.otf-[0-9a-f]+\.fontdata$")
LATIN_FONT = re.compile(r"/NotoSans-Regular\.ttf-[0-9a-f]+\.fontdata$")

def shrink_placeholders(p):
    """Make the placeholder sizes (Vector2i values of the packed scene) 64x64, in the player's own copy of the scene."""
    path = re.search(rb'path="([^"]+)"', p.read(PLACEHOLDERS + ".remap"))[1].decode(); d = p.read(path); hits = 0
    assert d[:4] == b"RSRC"
    for n in (2048, 2000):
        old = struct.pack("<Iii", 45, n, n); hits += d.count(old); d = d.replace(old, struct.pack("<Iii", 45, 64, 64))
    assert hits, "no placeholder sizes found"
    return {path: d}

def spread_map(p, scene):
    """Let the map scene use stubs/MapX.gd, which extends the game's own map script. Both paths have the same length."""
    old, new = b"res://content/map/Map.gd\0", b"res://port_stubs/MapX.gd\0"
    path = re.search(rb'path="([^"]+)"', p.read(PLACEHOLDERS + ".remap"))[1].decode(); d = scene or p.read(path)
    assert len(old) == len(new) and d.count(old) == 1, "unknown map scene"
    return {path: d.replace(old, new), "res://port_stubs/MapX.gd": stub("MapX")}

def lazy_music(p):
    """Put a small stream of ours in the place of every long music track; it loads the real one when it is played (stubs/PortMusic.gd)."""
    new = {"res://port_stubs/PortMusic.gd": stub("PortMusic")}
    for k in p.files:
        if not (k.startswith("res://content/music/") and k.endswith(".ogg.import")): continue
        text = p.read(k).decode(); track, = re.findall(r'^path="(.*\.oggvorbisstr)"$', text, re.M)
        if p.files[track][1] < 200000: continue
        name = "res://port_stubs/music/" + hashlib.sha1(track.encode()).hexdigest()[:16] + ".tres"
        new[k] = text.replace('type="AudioStreamOggVorbis"', 'type="AudioStream"').replace(track, name).encode()
        new[name] = ('[gd_resource type="AudioStream" load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://port_stubs/PortMusic.gd" id="1"]\n\n'
                     '[resource]\nscript = ExtResource("1")\ntrack = "%s"\n' % track).encode()
    return new
def light_bits(p):
    """Put a small scene of ours in the place of the sparks and pieces of dirt; the game's own stay reachable for their values (stubs/PortBits.gd)."""
    new = {"res://port_stubs/PortBit.gd": stub("PortBit")}
    for path, name, kind in (("res://content/keeper/Spark.tscn", "Spark", "spark"), ("res://content/map/tile/DirtParticle.tscn", "Dirt", "dirt")):
        new["res://port_stubs/Game%s.tscn.remap" % name] = p.read(path + ".remap")
        new[path + ".remap"] = ('[remap]\n\npath="res://port_stubs/Bit%s.tscn"\n' % name).encode()
        new["res://port_stubs/Bit%s.tscn" % name] = ('[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://port_stubs/PortBit.gd" id="1"]\n\n'
                                                     '[node name="%s" type="Node2D"]\nscript = ExtResource("1")\nkind = &"%s"\n' % (name, kind)).encode()
    return new

def tree_door(p):
    """The level's upgrades menu becomes PortTreeDoor.gd; the game's own one stays reachable for PortTree.gd under another name."""
    path = "res://content/techtree/TechTreePopup.tscn.remap"
    scene = '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://port_stubs/PortTreeDoor.gd" id="1"]\n\n[node name="TechtreePopup" type="Node"]\nscript = ExtResource("1")\n'
    return {"res://port_stubs/TreeMenu.tscn.remap": p.read(path), path: b'[remap]\n\npath="res://port_stubs/TreeDoor.tscn"\n',
            "res://port_stubs/TreeDoor.tscn": scene.encode(), "res://port_stubs/PortTreeDoor.gd": stub("PortTreeDoor"), "res://port_stubs/PortTreeMenu.gd": stub("PortTreeMenu")}

def patch_project(data, autoloads, flush=False):
    """Insert autoloads after the mod loader (order matters) and drop the "steam" custom feature."""
    assert data[:4] == b"ECFG"
    n, = struct.unpack_from("<I", data, 4); o = 8; items = []
    for _ in range(n):
        l, = struct.unpack_from("<I", data, o); k = data[o+4:o+4+l].decode(); o += 4 + l
        l, = struct.unpack_from("<I", data, o); v = data[o+4:o+4+l]; o += 4 + l
        items.append((k, v))
    if flush:
        key = "application/run/flush_stdout_on_print"
        items = [i for i in items if i[0] != key] + [(key, struct.pack("<II", 1, 1))]  # Variant: bool true
    out = []; done = False
    for k, v in items:
        if k == "_custom_features":
            l, = struct.unpack_from("<I", v, 4)
            v = gstr(",".join(f for f in v[8:8+l].decode().split(",") if f != "steam"))
        if k == "autoload/SaveGame": v = gstr("*res://port_stubs/PortSave.gd")  # extends the game's own script
        out.append((k, v))
        if k == "autoload/ModLoader":  # the mod loader asserts that it holds the first two slots
            out += [("autoload/" + a, gstr("*" + p)) for a, p in autoloads]; done = True
    assert done
    r = b"ECFG" + struct.pack("<I", len(out))
    for k, v in out: r += struct.pack("<I", len(k.encode())) + k.encode() + struct.pack("<I", len(v)) + v
    return r + data[o:]

def half_textures(p):
    import ctex
    todo = json.load(open(os.path.join(HERE, "half_textures.json")))
    def one(k):
        c = re.search(rb'path="(res://[^"]+\.ctex)"', p.read(k + ".import"))[1].decode()
        return c, ctex.halve(p.read(c), *todo[k])
    with ThreadPoolExecutor(8) as ex: return dict(ex.map(one, todo))

def main():
    if sys.argv[1] == "--check": check_setup(sys.argv[2]); check_version(sys.argv[2], False); return
    src, dst = sys.argv[1:3]
    audio = sys.argv[sys.argv.index("--audio") + 1] if "--audio" in sys.argv else None
    assert os.path.realpath(src) != os.path.realpath(dst)
    check_version(src, "--force" in sys.argv)
    p = Pck(src); new = {}
    classes = [("PlayFabLobby", "RefCounted"), ("PlayFabPartyMultiplayerPeer", "MultiplayerPeerExtension"), ("Steam", "RefCounted"),
               ("PortPlatformFacade", "PlatformFacadeDummy")]
    cache = p.read("res://.godot/global_script_class_cache.cfg").decode()
    i = cache.rindex("])"); add = ""
    for c, b in classes:
        new[f"res://port_stubs/{c}.gd"] = stub(c)
        add += f', {{\n"base": &"{b}",\n"class": &"{c}",\n"icon": "",\n"language": &"GDScript",\n"path": "res://port_stubs/{c}.gd"\n}}'
    new["res://.godot/global_script_class_cache.cfg"] = (cache[:i] + add + cache[i:]).encode()
    new["res://port_stubs/PlayFabServices.gd"] = stub("PlayFabServices")
    autoloads = [("PlayFabServices", "res://port_stubs/PlayFabServices.gd"), ("PortInterface", "res://port_stubs/PortInterface.gd")]
    if TARGET: new["res://port_stubs/PortNodes.gd"] = stub("PortNodes"); autoloads.insert(1, ("PortNodes", "res://port_stubs/PortNodes.gd")) # before all that ask it
    new["res://port_stubs/PortInterface.gd"] = stub("PortInterface")
    if "--free-maps" in sys.argv:
        new["res://port_stubs/PortMemory.gd"] = stub("PortMemory"); autoloads.append(("PortMemory", "res://port_stubs/PortMemory.gd"))
    import bake_shaders, save_edits
    new |= bake_shaders.make(p.read) | save_edits.make(p.read)
    new["res://port_stubs/PortPanel.gd"] = stub("PortPanel")
    new["res://port_stubs/PortSave.gd"] = stub("PortSave")
    new |= tree_door(p)
    if TARGET: del new["res://port_stubs/back_show.gdshader"]; new |= TARGET.make(p.read) # it has its own
    for name in TARGET.AUTOLOADS if TARGET else ("PortPanels", "PortBake", "PortCombine", "PortSky", "PortLights", "PortSounds", "PortStart", "PortSpecks", "PortBits", "PortAmbience", "PortFit", "PortTree"):
        new[f"res://port_stubs/{name}.gd"] = stub(name); autoloads.append((name, f"res://port_stubs/{name}.gd"))
    new |= light_bits(p)
    if "--all-music" not in sys.argv: new |= lazy_music(p)
    diag = "--diagnostic" in sys.argv
    if diag:
        new["res://port_stubs/PortDiag.gd"] = stub("PortDiag"); autoloads.append(("PortDiag", "res://port_stubs/PortDiag.gd"))
    if "--lighter-fog" in sys.argv and not TARGET: new["res://port_stubs/PortFog.gd"] = stub("PortFog"); autoloads.append(("PortFog", "res://port_stubs/PortFog.gd"))
    if "--near-borders" in sys.argv:
        import map_edits
        new |= map_edits.make(p.read)
    if "--lean-monsters" in sys.argv:
        import monster_edits
        new |= monster_edits.make(p.read); new["res://port_stubs/PortHost.gd"] = stub("PortHost"); autoloads.append(("PortHost", "res://port_stubs/PortHost.gd"))
    if "--prepare-effects" in sys.argv: new["res://port_stubs/PortEffects.gd"] = stub("PortEffects"); autoloads.append(("PortEffects", "res://port_stubs/PortEffects.gd"))
    new["res://project.binary"] = patch_project(p.read("res://project.binary"), autoloads, diag)
    new["res://.godot/extension_list.cfg"] = b"\n"
    for path, old, repl in RENAMES + (RENAMES_MAPS if "--free-maps" in sys.argv else []): new[path] = rename_identifier(p.read(path), old, repl)
    if audio:
        for k in p.files:
            if k.endswith((".sample", ".oggvorbisstr", ".mp3str")):
                f = os.path.join(audio, hashlib.sha1(k.encode()).hexdigest())
                if not os.path.exists(f): sys.exit(f"missing re-encoded audio for {k}; run audio.py first")
                new[k] = open(f, "rb").read()
    if "--half-textures" in sys.argv: new |= half_textures(p)
    small_map = shrink_placeholders(p) if "--free-maps" in sys.argv else {}
    new |= small_map
    new |= spread_map(p, next(iter(small_map.values()), None))
    import fast_shaders
    new |= fast_shaders.edit(p.read)
    if "--screen-4x3" in sys.argv:
        import ctex  # Godot fills the height with the boot picture and cuts the sides: fit it to the width instead
        new["res://Load.png"] = ctex.ff(["-f", "png_pipe", "-i", "pipe:0", "-vf", "scale=640:360:flags=lanczos,pad=640:480:0:60:black",
            "-frames:v", "1", "-f", "image2pipe", "-c:v", "png", "-pix_fmt", "rgb24", "pipe:1"], p.read("res://Load.png"))
    if "--latin-only" in sys.argv:
        small, = [k for k in p.files if LATIN_FONT.search(k)]; big = [k for k in p.files if CJK_FONTS.search(k)]
        assert len(big) == 5
        for k in big: new[k] = p.read(small)
    if "--prepare-effects" in sys.argv: # last, because it lists the shaders as they are now
        import effects
        new["res://port_stubs/effects.json"] = effects.listing(set(p.files) | set(new), lambda n: new[n] if n in new else p.read(n))
    if "--fast-start" in sys.argv: # after all other changes, for the same reason
        import fast_start
        new |= fast_start.make(set(p.files) | set(new), lambda n: new[n] if n in new else p.read(n))
    entries = [(k, None) for k in p.files if k not in new] + [(k, v) for k, v in new.items()]
    dirsize = sum(4 + (len(k.encode()) + 3 & ~3) + 36 for k, _ in entries)
    filebase = 20 + 12 + 64 + 4 + dirsize; filebase += -filebase % 32
    d = b""; off = 0; plan = []
    for k, v in entries:
        size = len(v) if v is not None else p.files[k][1]
        md5 = hashlib.md5(v).digest() if v is not None else p.files[k][2]
        kb = k.encode(); kb += b"\0" * (-len(kb) % 4)
        d += struct.pack("<I", len(kb)) + kb + struct.pack("<QQ", off, size) + md5 + struct.pack("<I", 0 if v is not None else p.files[k][3])
        plan.append((k, v, off)); off += size; off += -off % 32
    with open(dst, "wb") as f:
        f.write(b"GDPC" + struct.pack("<4I", *p.version) + struct.pack("<IQ", p.flags, filebase) + b"\0" * 64 + struct.pack("<I", len(entries)) + d)
        for k, v, o in plan:
            f.seek(filebase + o); f.write(v if v is not None else p.read(k))
    print(f"wrote {dst}: {len(entries)} files; {len(new)} replaced or added, {os.path.getsize(dst) >> 20} MB")
if __name__ == "__main__": main()

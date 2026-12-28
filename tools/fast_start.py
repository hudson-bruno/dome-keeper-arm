"""--fast-start: the way to the title in less time, with the same scripts, scenes and pictures.
Godot 4.3 forgets what it learned about a script as soon as nothing refers to it, and works it out again for the next script that mentions it: more than
three times per file during this game's start. A small script of ours in front of three of the game's autoloads names all scripts of that stage, so each
is worked out once. It has to be stage by stage: a script can only be prepared when the autoloads that it relies on are there.
Most scripts of keeper4 are left out: named there, they refer to each other in a circle and 7 MB of what was learned about them would never be freed.
start_files.json holds paths only: the scripts of each stage, and the pictures and fonts that are read before the title. The sounds are not among them: what is
read first is also the first to be swapped out, and compressed swap (zram) gains nothing from sounds, which hardly get smaller."""
import json, os, re, struct
HERE = os.path.dirname(os.path.abspath(__file__))
STUBS = "res://port_stubs/"
STORE = "res://addons/mod_loader/mod_loader_store.gd"
SCRIPT = re.compile(rb"\.(gd|tscn|scn|gdextension)\b|GDScript|PackedScene")

def gstr(s):
    b = s.encode(); return struct.pack("<II", 4, len(b)) + b + b"\0" * (-len(b) % 4)

def target(path, names, read):
    """The file behind a resource path, or None."""
    for note in (path + ".remap", path + ".import"):
        if note in names:
            m = re.search(rb'^path(?:\.\w+)?="(res://[^"]+)"', read(note), re.M)
            return m[1].decode() if m and m[1].decode() in names else None
    return path if path in names else None

def constants(paths): return "".join(f'const PORT_{i} = preload("{s}")\n' for i, s in enumerate(paths))

def make(names, read):
    """names: all files of the new pack; read: their content as it will be. Returns the files to add or replace."""
    lists = json.load(open(os.path.join(HERE, "start_files.json"), encoding="utf-8")); new = {}
    stages = {k: [s for s in v if target(s, names, read)] for k, v in lists["scripts"].items()}
    early = []
    for path in lists["read"]:
        f = target(path, names, read)
        if f and not (f.endswith(".res") and (read(f)[:4] != b"RSRC" or SCRIPT.search(read(f)))): early.append(path)
    stub = lambda n: open(os.path.join(HERE, "stubs", n + ".gd"), "rb").read()
    new[STUBS + "start.json"] = json.dumps(early).encode()
    new[STUBS + "PortEarly.gd"] = stub("PortEarly")
    new[STUBS + "early.tres"] = (f'[gd_resource type="Resource" load_steps=2 format=3]\n\n[ext_resource type="Script" path="{STUBS}PortEarly.gd" id="1"]\n\n'
                                 '[resource]\nscript = ExtResource("1")\n').encode()
    new[STUBS + "PortStore.gd"] = (f'extends "{STORE}"\n## The game\'s own first autoload, unchanged. Written by tools/fast_start.py.\n'
                                   f'const PORT_EARLY = preload("{STUBS}early.tres")\n' + constants(stages["ModLoaderStore"])).encode()
    new[STUBS + "PortTitle.gd"] = stub("PortTitle") + ("\n" + constants(stages["title"])).encode()
    d = read("res://project.binary"); n, = struct.unpack_from("<I", d, 4); o = 8; items = []
    for _ in range(n):
        l, = struct.unpack_from("<I", d, o); k = d[o+4:o+4+l].decode(); o += 4 + l
        l, = struct.unpack_from("<I", d, o); v = d[o+4:o+4+l]; o += 4 + l
        name = k.removeprefix("autoload/")
        if k == "autoload/ModLoaderStore":
            assert STORE.encode() in v; v = gstr("*" + STUBS + "PortStore.gd")
        elif k != name and name in stages:
            hold = "PortHold" + name
            new[STUBS + hold + ".gd"] = ("extends Node\n" + constants(stages[name]) + "func _ready() -> void: queue_free()\n").encode()
            items.append(("autoload/" + hold, gstr("*" + STUBS + hold + ".gd")))
        items.append((k, v))
    last = max(i for i, (k, _) in enumerate(items) if k.startswith("autoload/"))
    items.insert(last + 1, ("autoload/PortTitle", gstr("*" + STUBS + "PortTitle.gd")))
    out = b"ECFG" + struct.pack("<I", len(items))
    for k, v in items: out += struct.pack("<I", len(k.encode())) + k.encode() + struct.pack("<I", len(v)) + v
    new["res://project.binary"] = out + d[o:]
    print(f"fast start: {sum(map(len, stages.values()))} scripts in {len(stages)} stages, {len(early)} files read early")
    return new

"""Runs the converter of tools/ inside the browser. The converter's own files are used as they are; only what a browser does not have is replaced here:
other programs (ffmpeg becomes a function call), several processes (worker.js is started several times) and threads.
Paths: /game/domekeeper.pck is the player's file, read in place; /audio and /textures hold what the workers made; /out/domekeeper.pck is the converted game and
/out/port.zip the finished download."""
import functools, hashlib, json, math, re, shutil, sys, time, zipfile
import numpy as np
from pyodide.ffi import to_js
import port_js  # from worker.js: ffmpeg(args, data) -> bytes, adpcm(...) -> bytes, see there

GAME = "/game/domekeeper.pck"
sys.path[:0] = ["/converter/tools", "/converter/patches"]
sys.argv = ["patch_pck.py"]
import audio, ctex, ima, patch_pck

try: pack = patch_pck.Pck(GAME)
except Exception: sys.exit("This is not the domekeeper.pck of Dome Keeper.")
audio.Pck = lambda path: pack  # one list of files for all sounds

def ffmpeg(args, data, n=None):
    out = port_js.ffmpeg(to_js([{"pipe:0": "/in", "pipe:1": "/out"}.get(a, a) for a in args]), to_js(memoryview(data))).to_bytes()
    if not out or (n and len(out) != n): raise RuntimeError(f"ffmpeg: {len(out)} bytes")
    return out

@functools.cache
def weights(rate, new_rate):
    """The windowed sinc filter of ima.resample. The place of a new sample between two old ones repeats: one row of weights for each of these places."""
    up = new_rate // math.gcd(rate, new_rate); step = rate / new_rate; cut = 1 / step * 0.95 if step > 1 else 1.0; half = math.ceil(16 * max(step, 1))
    d = np.arange(up)[:, None] / up - np.arange(1 - half, half + 1); r = np.pi * d * cut; r[np.abs(r) < 1e-9] = 1e-9
    w = np.sin(r) / r * (0.5 + 0.5 * np.cos(np.pi * d / half))
    return up, to_js((w / w.sum(1, keepdims=True)).ravel())

def convert(data, wide, channels, rate, new_rate, count):
    """ima.convert in JavaScript: loops over every sample are slow in Python."""
    return port_js.adpcm(to_js(memoryview(data)), wide, channels, rate, new_rate, count, *weights(rate, new_rate)).to_bytes()

ctex.ff = ffmpeg
audio.run = lambda command, data: ffmpeg(command[1:], data)
ima.convert = convert

TEXTURES = json.load(open("/converter/tools/half_textures.json"))
name = lambda k: hashlib.sha1(k.encode()).hexdigest()

def jobs():
    """Everything that can be done apart, the largest first: [kind, path, size]."""
    sounds = [["sound", k, v[1]] for k, v in pack.files.items() if k.endswith((".sample", ".oggvorbisstr", ".mp3str"))]
    return json.dumps(sorted(sounds + [["texture", k, pack.files[picture(k)][1]] for k in TEXTURES], key=lambda j: -j[2]))

def picture(k): return re.search(rb'path="(res://[^"]+\.ctex)"', pack.read(k + ".import"))[1].decode()

def check():
    try: patch_pck.check_version(GAME, False)
    except SystemExit as e: sys.exit(str(e).split("\nNothing was written")[0])  # what follows is about the command line

def sound(k):
    _, _, _, error = audio.one((GAME, k, "/tmp", "low", 22050, None, None))
    if error: raise RuntimeError(f"{k}: {error}")
    return "/tmp/" + name(k)

def texture(k):
    path = "/tmp/" + name(k)
    with open(path, "wb") as f: f.write(ctex.halve(pack.read(picture(k)), *TEXTURES[k]))
    return path

def finish():
    def ready(p):
        out = {}
        for k in TEXTURES:
            with open("/textures/" + name(k), "rb") as f: out[picture(k)] = f.read()
        return out
    patch_pck.half_textures = ready
    # The same as convert.py without settings.
    sys.argv = ["patch_pck.py", GAME, "/out/domekeeper.pck", "--audio", "/audio", "--lean-monsters", "--near-borders", "--lighter-fog", "--prepare-effects", "--fast-start",
                "--half-textures", "--free-maps", "--latin-only", "--screen-4x3"]
    patch_pck.main()
    with zipfile.ZipFile("/converter/port.zip") as port, zipfile.ZipFile("/out/port.zip", "w", zipfile.ZIP_DEFLATED) as out:
        for item in port.infolist(): out.writestr(item, port.read(item))
        game = zipfile.ZipInfo("domekeeper/gamedata/domekeeper.pck", time.localtime()[:6]); game.external_attr = 0o100644 << 16  # not compressed: it hardly gets smaller
        with open("/out/domekeeper.pck", "rb") as f, out.open(game, "w") as t: shutil.copyfileobj(f, t, 1 << 20)

# /// script
# requires-python = ">=3.14"
# dependencies = ["numpy==2.5.5", "imageio-ffmpeg==0.8.2"]
# ///
"""Bring your own game: convert your own Steam domekeeper.pck, on Windows or Linux.

Usage: convert.py [domekeeper.pck] [output.pck]
Without the first name it looks for the game in your Steam libraries; without the second it writes to build/,
or, in the release zip, straight into the port folder that you copy to the device.
On Windows, convert.bat in the folder above starts this with everything it needs. Elsewhere it needs Python 3.14 (zstd in the
standard library), numpy, and ffmpeg with libvorbis and libwebp: set FFMPEG to its path, or have the imageio-ffmpeg package or ffmpeg itself.

Settings, as environment variables:
TARGET=hy320 makes the file for the HY320 projector (see port-hy320/README.md); without it, for the R36S and other PortMaster devices.
HALF_TEXTURES=0 keeps full-size textures, FREE_MAPS=0 keeps the maps as they are,
EFFECTS=0 leaves out the preparation of all effects at the first start (about 3 minutes, then the game no longer stops for them),
FAST_START=0 leaves the game's start as it is, which takes longer (already so with TARGET=hy320, where it is not tested yet),
LIGHT_FOG=0 keeps the game's own way to draw fog, LEAN=0 leaves the monsters' and the map maker's scripts as they are,
SCREEN_4X3=0 keeps the boot picture for wide screens (already so with TARGET=hy320),
LATIN_ONLY=0 keeps the Chinese, Japanese and Korean fonts (37 MB more memory), DIAGNOSTIC=1 prints memory use.
CACHE is the folder for the converted sound, which a second conversion uses again.
"""
import os, re, shutil, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); BUILD = os.path.join(ROOT, "build")

def steam_folders():
    """Where Steam may be installed on this computer."""
    if sys.platform == "win32":
        import winreg
        for root, key, name in ((winreg.HKEY_CURRENT_USER, r"Software\Valve\Steam", "SteamPath"), (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\WOW6432Node\Valve\Steam", "InstallPath")):
            try:
                with winreg.OpenKey(root, key) as k: yield winreg.QueryValueEx(k, name)[0]
            except OSError: pass
    else: yield from (os.path.expanduser(p) for p in ("~/.local/share/Steam", "~/.steam/steam"))

def find_game():
    for steam in steam_folders():
        libraries = [steam]
        try:
            with open(os.path.join(steam, "steamapps", "libraryfolders.vdf"), encoding="utf-8", errors="replace") as f:
                libraries += [p.replace("\\\\", "\\") for p in re.findall(r'"path"\s+"([^"]+)"', f.read())]
        except OSError: pass
        for library in libraries:
            path = os.path.join(library, "steamapps", "common", "Dome Keeper", "domekeeper.pck")
            if os.path.isfile(path): return os.path.normpath(path)
    sys.exit("Dome Keeper was not found in your Steam libraries. Give the path of its domekeeper.pck.")

def find_ffmpeg():
    if "FFMPEG" in os.environ: return
    try: import imageio_ffmpeg
    except ImportError: return  # then the ffmpeg of the system, which patch_pck.py checks
    os.environ["FFMPEG"] = imageio_ffmpeg.get_ffmpeg_exe()

def main():
    if any(a in ("-h", "--help") for a in sys.argv[1:]): print(__doc__); return
    if len(sys.argv) > 3: sys.exit("Usage: convert.py [domekeeper.pck] [output.pck]")
    on = lambda name, default="1": (os.environ.get(name) or default) == "1"
    target = os.environ.get("TARGET") or "r36s"
    if target not in ("r36s", "hy320"): sys.exit(f"unknown TARGET: {target} (r36s or hy320)")
    hy320 = target == "hy320"
    source = sys.argv[1] if len(sys.argv) > 1 else find_game()
    port = os.path.join(ROOT, "port-hy320" if hy320 else "port"); ready = os.path.isfile(os.path.join(port, "domekeeper", "memtrim.so"))  # as in the release zip
    if len(sys.argv) > 2: out = sys.argv[2]; cache = out + ".audio"; ready = False
    else:
        out = os.path.join(port, "domekeeper", "gamedata", "domekeeper.pck") if ready else os.path.join(BUILD, "domekeeper-hy320.pck" if hy320 else "domekeeper.pck")
        cache = os.path.join(BUILD, "sound")
    cache = os.environ.get("CACHE") or cache
    options = ["--hy320"] if hy320 else []
    if on("LEAN"): options += ["--lean-monsters", "--near-borders"]
    if on("LIGHT_FOG") and not hy320: options.append("--lighter-fog")
    if on("EFFECTS"): options.append("--prepare-effects")
    if on("FAST_START", "0" if hy320 else "1"): options.append("--fast-start")
    if on("HALF_TEXTURES"): options.append("--half-textures")
    if on("FREE_MAPS"): options.append("--free-maps")
    if on("LATIN_ONLY"): options.append("--latin-only")
    if on("SCREEN_4X3", "0" if hy320 else "1"): options.append("--screen-4x3")
    if on("DIAGNOSTIC", "0"): options.append("--diagnostic")
    find_ffmpeg(); start = time.monotonic()
    def step(script, *args):
        code = subprocess.run([sys.executable, os.path.join(HERE, script), *args]).returncode
        if code: sys.exit(code)
    print("game:", source, flush=True)
    step("patch_pck.py", "--check", source)
    folder = os.path.dirname(os.path.abspath(out)); os.makedirs(folder, exist_ok=True)
    if shutil.disk_usage(folder).free < 2 << 30: sys.exit(f"Less than 2 GB free in {folder}.")
    print("converting the sound, which takes the longest", flush=True)
    step("audio.py", source, cache, "low")
    step("patch_pck.py", source, out, "--audio", cache, *options)
    print(f"done in {time.monotonic() - start:.0f} seconds")
    if ready and not hy320: print(f"\nNow copy everything inside this folder to the ports folder of your device:\n{port}")

if __name__ == "__main__": main()

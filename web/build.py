"""Puts the web page together in build/site: our page, the converter from tools/ and patches/, Python for the browser and ffmpeg.
Run "npm ci" in this folder first. Usage: build.py [--sources] [--serve [port]]
  --sources   add the source code of ffmpeg.wasm, which has to be on the same site when the page is published (see licenses.html)"""
from concurrent.futures import ThreadPoolExecutor
import hashlib, http.server, json, os, re, shutil, stat, subprocess, sys, tarfile, tempfile, urllib.request, zipfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); SITE = os.path.join(ROOT, "build", "site"); PARTS = os.path.join(HERE, "node_modules")
FONT = "pixelify-sans-latin-600-normal.woff2"  # the headings; index.html and licenses.html name it
PYODIDE = ["pyodide.mjs", "pyodide.asm.mjs", "pyodide.asm.wasm", "python_stdlib.zip", "pyodide-lock.json"]

def numpy():
    """The numpy that belongs to this Pyodide. It is not in the npm package; its checksum is."""
    with open(os.path.join(PARTS, "pyodide", "package.json")) as f: version = json.load(f)["version"]
    with open(os.path.join(PARTS, "pyodide", "pyodide-lock.json")) as f: package = json.load(f)["packages"]["numpy"]
    path = os.path.join(SITE, "pyodide", package["file_name"])
    if not os.path.exists(path):
        with urllib.request.urlopen(f"https://cdn.jsdelivr.net/pyodide/v{version}/full/{package['file_name']}") as r: data = r.read()
        if hashlib.sha256(data).hexdigest() != package["sha256"]: sys.exit("The downloaded numpy is not the expected one.")
        with open(path, "wb") as f: f.write(data)

def port():
    """The port folder for the player, without the game: our committed files and the memory library, which is built on Linux."""
    library = os.path.join(ROOT, "build", "memtrim.so")
    if not os.path.exists(library): sys.exit("First build the memory library, on Linux or in WSL: tools/memtrim/build.sh build/memtrim.so")
    files = subprocess.run(["git", "ls-files", "-z", "port"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.split("\0")
    names = [(os.path.join(ROOT, n), os.path.relpath(n, "port")) for n in sorted(files) if n and not n.endswith("PUT_CONVERTED_PCK_HERE.txt")]
    with zipfile.ZipFile(os.path.join(SITE, "port.zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for path, name in names + [(library, "domekeeper/memtrim.so")]:
            item = zipfile.ZipInfo.from_file(path, name); item.external_attr = (0o100755 if name.endswith(".sh") else 0o100644) << 16
            with open(path, "rb") as f: z.writestr(item, f.read(), zipfile.ZIP_DEFLATED)

# The tag of the ffmpeg.wasm release in package.json. Its Dockerfile names the exact version of everything that is in it.
FFMPEG_WASM = "https://github.com/ffmpegwasm/ffmpeg.wasm.git", "446408e72652486ca7f759ee777440e93cc81d40"  # v0.13.0

def fetch(url, commit, folder):
    """One version of a git repository with its submodules, without the history."""
    git = lambda *args: subprocess.run(["git", "-c", "core.longpaths=true", "-c", "core.autocrlf=false", *args], cwd=folder, check=True, stdout=subprocess.DEVNULL)
    os.makedirs(folder); git("init", "-q"); git("fetch", "-q", "--depth", "1", url, commit); git("checkout", "-q", "FETCH_HEAD")
    git("remote", "add", "origin", url); git("submodule", "-q", "update", "--init", "--recursive", "--depth", "1")

def sources():
    """The source of ffmpeg.wasm as published on npm: its own repository with the build scripts, and every library in the one-thread version."""
    out = os.path.join(SITE, "source"); os.makedirs(out, exist_ok=True)
    with open(os.path.join(PARTS, "@ffmpeg", "core", "package.json")) as f: version = json.load(f)["version"]
    def writable(remove, path, _): os.chmod(path, stat.S_IWRITE); remove(path)  # git's files are read-only on Windows
    work = tempfile.mkdtemp()
    try:
        main = os.path.join(work, "ffmpeg.wasm"); fetch(*FFMPEG_WASM, main)
        with open(os.path.join(main, "packages", "core", "package.json")) as f:
            if json.load(f)["version"] != version: sys.exit("FFMPEG_WASM in build.py is not the version in package.json.")
        with open(os.path.join(main, "Dockerfile")) as f: text = f.read().replace("\\\n", " ")
        parts = {url.split("/")[-1][:-4]: (url, commit) for url, commit in re.findall(r"^ADD (https://\S+\.git)#([0-9a-f]{40})", text, re.M)}
        files = re.findall(r"^ADD --checksum=sha256:([0-9a-f]{64})\s+(https://\S+)", text, re.M)
        if len(re.findall(r"^ADD ", text, re.M)) != len(parts) + len(files): sys.exit("The Dockerfile of ffmpeg.wasm names a source in a way that build.py does not know.")
        del parts["x265_git"]  # only in the version for several threads
        for checksum, url in files:
            with urllib.request.urlopen(url) as r: data = r.read()
            if hashlib.sha256(data).hexdigest() != checksum: sys.exit(f"{url} is not the expected file.")
            with open(os.path.join(out, url.split("/")[-1]), "wb") as f: f.write(data)
        def pack(name):
            folder = os.path.join(work, name)
            if name in parts: fetch(*parts[name], folder)
            with tarfile.open(os.path.join(out, name + ".tar.gz"), "w:gz", compresslevel=6) as t: t.add(folder, name, filter=lambda i: None if os.path.basename(i.name) == ".git" else i)
            print("source of", name, flush=True)
        with ThreadPoolExecutor(4) as pool: list(pool.map(pack, ["ffmpeg.wasm", *parts]))
        shutil.copy(os.path.join(work, "FFmpeg", "COPYING.GPLv2"), os.path.join(out, "COPYING.GPLv2.txt"))
    finally: shutil.rmtree(work, onexc=writable)
    items = "".join(f'<li><a href="{n}">{n}</a>, {os.path.getsize(os.path.join(out, n)) / 2 ** 20:.1f} MB</li>\n' for n in sorted(os.listdir(out)) if n != "index.html")
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
        f.write(f"""<!DOCTYPE html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Source code of ffmpeg.wasm {version}</title>
<h1>Source code of ffmpeg.wasm {version}</h1>
<p>Everything that <code>ffmpeg/ffmpeg-core.wasm</code> on this site is made from. The Dockerfile in ffmpeg.wasm.tar.gz builds it, with Emscripten.</p>
<ul>
{items}</ul>
</html>
""")

def main():
    for folder in ("pyodide", "ffmpeg", "fonts"): os.makedirs(os.path.join(SITE, folder), exist_ok=True)
    for name in ("index.html", "licenses.html", "main.js", "worker.js", "bridge.py"): shutil.copy(os.path.join(HERE, name), SITE)
    for name in PYODIDE: shutil.copy(os.path.join(PARTS, "pyodide", name), os.path.join(SITE, "pyodide"))
    for name in ("ffmpeg-core.js", "ffmpeg-core.wasm"): shutil.copy(os.path.join(PARTS, "@ffmpeg", "core", "dist", "esm", name), os.path.join(SITE, "ffmpeg"))
    font = os.path.join(PARTS, "@fontsource", "pixelify-sans")
    shutil.copy(os.path.join(font, "files", FONT), os.path.join(SITE, "fonts")); shutil.copy(os.path.join(font, "LICENSE"), os.path.join(SITE, "fonts", "LICENSE.txt"))
    numpy(); port()
    if "--sources" in sys.argv: sources()
    with zipfile.ZipFile(os.path.join(SITE, "converter.zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for top in ("tools", "patches"):
            for folder, _, files in os.walk(os.path.join(ROOT, top)):
                for name in files:
                    if name.endswith((".py", ".gd", ".json")): z.write(os.path.join(folder, name), os.path.relpath(os.path.join(folder, name), ROOT))
    print("wrote", SITE)

def serve(port):
    class Handler(http.server.SimpleHTTPRequestHandler):
        extensions_map = {".html": "text/html", ".js": "text/javascript", ".mjs": "text/javascript", ".wasm": "application/wasm", ".woff2": "font/woff2", ".txt": "text/plain", ".json": "application/json", "": "application/octet-stream"}
        def __init__(self, *args): super().__init__(*args, directory=SITE)
        def log_message(self, *args): pass
    print(f"http://localhost:{port}", flush=True)
    http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()

if __name__ == "__main__":
    main()
    if "--serve" in sys.argv: serve(int(sys.argv[-1]) if sys.argv[-1].isdigit() else 8000)

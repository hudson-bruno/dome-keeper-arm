"""Puts the web page together in build/site: our page, the converter from tools/ and patches/, Python for the browser and ffmpeg.
Run "npm ci" in this folder first. Usage: build.py [--serve [port]]"""
import hashlib, http.server, json, os, shutil, sys, urllib.request, zipfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); SITE = os.path.join(ROOT, "build", "site"); PARTS = os.path.join(HERE, "node_modules")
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

def main():
    for folder in ("pyodide", "ffmpeg"): os.makedirs(os.path.join(SITE, folder), exist_ok=True)
    for name in ("index.html", "main.js", "worker.js", "bridge.py"): shutil.copy(os.path.join(HERE, name), SITE)
    for name in PYODIDE: shutil.copy(os.path.join(PARTS, "pyodide", name), os.path.join(SITE, "pyodide"))
    for name in ("ffmpeg-core.js", "ffmpeg-core.wasm"): shutil.copy(os.path.join(PARTS, "@ffmpeg", "core", "dist", "esm", name), os.path.join(SITE, "ffmpeg"))
    numpy()
    with zipfile.ZipFile(os.path.join(SITE, "converter.zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for top in ("tools", "patches"):
            for folder, _, files in os.walk(os.path.join(ROOT, top)):
                for name in files:
                    if name.endswith((".py", ".gd", ".json")): z.write(os.path.join(folder, name), os.path.relpath(os.path.join(folder, name), ROOT))
    print("wrote", SITE)

def serve(port):
    class Handler(http.server.SimpleHTTPRequestHandler):
        extensions_map = {".html": "text/html", ".js": "text/javascript", ".mjs": "text/javascript", ".wasm": "application/wasm", ".json": "application/json", "": "application/octet-stream"}
        def __init__(self, *args): super().__init__(*args, directory=SITE)
        def log_message(self, *args): pass
    print(f"http://localhost:{port}", flush=True)
    http.server.ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()

if __name__ == "__main__":
    main()
    if "--serve" in sys.argv: serve(int(sys.argv[-1]) if sys.argv[-1].isdigit() else 8000)

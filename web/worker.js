// One worker: Python (Pyodide) with the converter, and ffmpeg. main.js starts several of them and gives out the work.
import { loadPyodide } from "./pyodide/pyodide.mjs";
import createFFmpegCore from "./ffmpeg/ffmpeg-core.js";

let py, bridge, core, log = [];

function ffmpeg(args, data) {
  log = [];
  core.FS.writeFile("/in", data);
  const code = core.exec("-v", "error", ...args.filter((a, i) => a !== "-v" && args[i - 1] !== "-v"));
  core.reset();
  core.FS.unlink("/in");
  if (code) throw new Error(`ffmpeg: ${code} ${log.join(" ").slice(0, 300)}`);
  const out = core.FS.readFile("/out");
  core.FS.unlink("/out");
  return out;
}

const STEPS = Int32Array.of(7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190,
  209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660,
  4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767);
const NEXT = [-1, -1, -1, -1, 2, 4, 6, 8];

// The same as resample in tools/ima.py. The filter has one row of weights for each place between two samples that occurs; bridge.py makes it, because
// Math.sin gives slightly different values in each browser.
function resample(x, rate, newRate, count, up, weights) {
  const out = new Float64Array(count), down = (rate * up) / newRate, taps = weights.length / up, half = taps / 2;
  if (rate === newRate) { out.set(x.subarray(0, count)); return out; }
  for (let n = 0; n < count; n++) {
    const at = n * down, first = Math.floor(at / up) + 1 - half, w = (at % up) * taps;
    let y = 0;
    for (let i = Math.max(0, -first), end = Math.min(taps, x.length - first); i < end; i++) y += x[first + i] * weights[w + i];
    out[n] = y;
  }
  return out;
}

// The same as convert in tools/ima.py: the sound of a Godot AudioStreamWAV -> mono at the new rate, 4 bits a sample, after an empty header.
function adpcm(data, wide, channels, rate, newRate, count, up, weights) {
  const bytes = data.slice(), all = wide ? new Int16Array(bytes.buffer, 0, bytes.length >> 1) : new Int8Array(bytes.buffer);
  const x = new Float64Array(Math.floor(all.length / channels));
  for (let i = 0, o = 0; i < x.length; i++) { let sum = 0; for (let c = 0; c < channels; c++) sum += all[o++]; x[i] = (sum * (wide ? 1 : 256)) / channels; }
  const pcm = resample(x, rate, newRate, count, up, weights), out = new Uint8Array(4 + ((count + 1) >> 1));
  let index = 0, last = 0;
  for (let i = 0; i < count + (count & 1); i++) {
    const step = STEPS[index];
    let d = (i < count ? Math.max(-32768, Math.min(32767, even(pcm[i]))) : 0) - last, change = step >> 3, code = 0, sign = 0;
    if (d < 0) { d = -d; sign = 8; }
    if (d >= step) { code = 4; d -= step; change += step; }
    if (d >= step >> 1) { code |= 2; d -= step >> 1; change += step >> 1; }
    if (d >= step >> 2) { code |= 1; change += step >> 2; }
    index = Math.max(0, Math.min(88, index + NEXT[code]));
    last = sign ? Math.max(-32768, last - change) : Math.min(32767, last + change);
    out[4 + (i >> 1)] |= (code | sign) << (i & 1 ? 4 : 0);
  }
  return out;
}

// Rounds a half to the even number, as numpy does.
function even(v) { const r = Math.round(v); return r - v === 0.5 && r & 1 ? r - 1 : r; }

// Files that stay outside the memory of Python: Python reads them piece by piece.
function mount(folder, blobs) {
  py.FS.mkdirTree(folder);
  py.FS.mount(py.FS.filesystems.WORKERFS, { blobs }, folder);
}

// A file of Python's whose bytes are not in memory but in the browser's storage on disk.
async function openStored(path, name) {
  const root = await navigator.storage.getDirectory();
  const handle = await (await root.getFileHandle(name, { create: true })).createSyncAccessHandle();
  handle.truncate(0);
  py.FS.mkdirTree(path.slice(0, path.lastIndexOf("/")));
  py.FS.writeFile(path, "");
  const { node } = py.FS.lookupPath(path);
  node.stream_ops = {
    ...node.stream_ops,
    write(stream, buffer, offset, length, position) {
      const done = handle.write(buffer.subarray(offset, offset + length), { at: position });
      if (done !== length) throw new Error("The browser's storage is full.");
      node.usedBytes = Math.max(node.usedBytes, position + length);
      return length;
    },
    read: (stream, buffer, offset, length, position) => handle.read(buffer.subarray(offset, offset + length), { at: position }),
  };
  return { close() { handle.flush(); handle.close(); }, remove: () => root.removeEntry(name) };
}

const COMMANDS = {
  async start({ game }) {
    [py, core] = await Promise.all([
      loadPyodide({ indexURL: new URL("./pyodide/", import.meta.url).href, packageBaseUrl: new URL("./pyodide/", import.meta.url).href, packages: ["numpy"] }),
      createFFmpegCore(),
    ]);
    core.setLogger(({ message }) => log.push(message));
    py.setStdout({ batched: (text) => postMessage({ log: text }) });
    py.registerJsModule("port_js", { ffmpeg, adpcm });
    py.unpackArchive(await (await fetch(new URL("./converter.zip", import.meta.url))).arrayBuffer(), "zip", { extractDir: "/converter" });
    py.FS.writeFile("/converter/port.zip", new Uint8Array(await (await fetch(new URL("./port.zip", import.meta.url))).arrayBuffer()));
    mount("/game", [{ name: "domekeeper.pck", data: game }]);
    py.FS.writeFile("/converter/bridge.py", await (await fetch(new URL("./bridge.py", import.meta.url))).text());
    py.runPython("import sys; sys.path.insert(0, '/converter')");
    bridge = py.pyimport("bridge");
  },
  jobs: () => JSON.parse(bridge.jobs()),
  check: () => bridge.check(),
  convert({ kind, path }) {
    const file = bridge[kind](path), data = new Blob([py.FS.readFile(file)]);
    py.FS.unlink(file);
    return { name: file.slice(file.lastIndexOf("/") + 1), data };
  },
  async finish({ sounds, textures, name }) {
    mount("/audio", sounds);
    mount("/textures", textures);
    const pack = await openStored("/out/domekeeper.pck", name + ".part"), zip = await openStored("/out/port.zip", name);
    try { bridge.finish(); } finally { pack.close(); zip.close(); }
    await pack.remove();
  },
  memory: () => Math.round(py._module.HEAP8.length / 2 ** 20),
};

onmessage = async ({ data }) => {
  try {
    postMessage({ done: await COMMANDS[data.command](data) });
  } catch (e) {
    // sys.exit("...") in the converter carries a message for the player; anything else is a fault, shown whole.
    const text = String(e.message || e), exit = text.lastIndexOf("\nSystemExit: ");
    postMessage({ error: exit < 0 ? text : text.slice(exit + 13).trim() });
  }
};

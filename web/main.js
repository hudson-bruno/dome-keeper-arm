// The page: starts the workers, gives out the work and offers the finished file. Nothing leaves the computer.
const NAME = "dome-keeper-r36s.zip";
const $ = (id) => document.getElementById(id);
const settings = new URLSearchParams(location.search);
// Two need about 2 GB of memory, four up to 3.4 GB. Firefox and Safari do not tell how much memory there is, so the number of processor cores has to do.
const WORKERS = Number(settings.get("workers")) || (navigator.hardwareConcurrency >= 8 && (navigator.deviceMemory ?? 8) >= 8 ? 4 : 2);

class Helper {
  constructor(game, onlog) {
    this.worker = new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
    this.onlog = onlog;
    this.worker.onmessage = ({ data }) => {
      if ("log" in data) return this.onlog(data.log);
      const { resolve, reject } = this.waiting;
      "error" in data ? reject(new Error(data.error)) : resolve(data.done);
    };
    this.worker.onerror = (e) => this.waiting?.reject(new Error(e.message || "A part of the page could not be loaded."));
    this.ready = this.ask("start", { game });
  }
  ask(command, values) {
    return new Promise((resolve, reject) => { this.waiting = { resolve, reject }; this.worker.postMessage({ command, ...values }); });
  }
  stop() { this.worker.terminate(); }
}

export async function convert(game, { onprogress = () => {}, onlog = () => {} } = {}) {
  const start = performance.now(), seconds = () => (performance.now() - start) / 1000, times = {}, helpers = [];
  const root = await navigator.storage.getDirectory();
  for (const name of [NAME, NAME + ".part"]) await root.removeEntry(name).catch(() => {}); // an earlier result
  const { quota, usage } = await navigator.storage.estimate();
  if (quota - usage < 500 * 2 ** 20) throw new Error(`The browser may only use ${Math.floor((quota - usage) / 2 ** 20)} MB of the disk. Free some space and try again.`);
  try {
    onprogress("Starting", 0);
    const first = new Helper(game, onlog); helpers.push(first);
    await first.ready;
    const jobs = await first.ask("jobs").catch(async (e) => { await first.ask("check"); throw e; }); // an unknown game: say so
    times.started = seconds();
    const total = jobs.reduce((sum, j) => sum + j[2], 0), results = { sound: [], texture: [] }, spent = {};
    let next = 0, done = 0;
    const work = async (helper) => {
      await helper.ready;
      while (next < jobs.length) {
        const [kind, path, size] = jobs[next++], t = performance.now();
        results[kind].push(await helper.ask("convert", { kind, path }));
        const type = path.slice(path.lastIndexOf(".") + 1);
        spent[type] = (spent[type] ?? 0) + (performance.now() - t) / 1000;
        onprogress("Converting sound and pictures", (done += size) / total);
      }
    };
    // The first worker checks the version of the game meanwhile; an unknown one stops everything.
    const checked = first.ask("check").then(() => { times.checked = seconds(); return work(first); });
    for (let i = 1; i < WORKERS; i++) helpers.push(new Helper(game, onlog));
    await Promise.all([checked, ...helpers.slice(1).map(work)]);
    times.converted = seconds();
    const memory = await Promise.all(helpers.map((h) => h.ask("memory")));
    for (const h of helpers.splice(1)) h.stop(); // gives their memory back
    onprogress("Writing the port folder", 1);
    await first.ask("finish", { sounds: results.sound, textures: results.texture, name: NAME });
    times.finished = seconds();
    memory.push(await first.ask("memory"));
    return { file: await (await root.getFileHandle(NAME)).getFile(), report: { workers: WORKERS, times, spent, memory } };
  } finally {
    for (const h of helpers) h.stop();
  }
}

async function save(file) {
  if (!window.showSaveFilePicker) { // Firefox and Safari: a normal download
    const a = Object.assign(document.createElement("a"), { href: URL.createObjectURL(file), download: NAME });
    a.click();
    return;
  }
  try {
    const target = await window.showSaveFilePicker({ suggestedName: NAME });
    $("status").textContent = "Saving";
    await file.stream().pipeTo(await target.createWritable());
    $("status").textContent = "Saved.";
  } catch (e) {
    if (e.name !== "AbortError") $("status").textContent = `The zip could not be saved: ${e.message} Check that there is enough free space and try again.`; // AbortError: the player closed the window
  }
}

// The zip stays in the browser's storage, so that it can be saved again.
async function showKept() {
  const root = await navigator.storage.getDirectory();
  $("kept").hidden = !(await root.getFileHandle(NAME).catch(() => null));
}

async function removeKept() {
  await (await navigator.storage.getDirectory()).removeEntry(NAME).catch(() => {});
  if (document.body.dataset.state === "done") { pick.value = ""; show("start"); }
  await showKept();
}

function show(state) { document.body.dataset.state = state; }

async function run(game) {
  show("working");
  $("kept").hidden = true;
  const wake = await navigator.wakeLock?.request("screen").catch(() => null);
  try {
    const { file, report } = await convert(game, {
      onprogress(text, part) { $("status").textContent = text; $("bar").value = part; $("percent").textContent = `${Math.round(part * 100)}%`; },
      onlog(text) { $("log").textContent += text + "\n"; },
    });
    $("status").textContent = `Done in ${Math.round(report.times.finished)} seconds. The download has ${Math.round(file.size / 2 ** 20)} MB.`;
    $("log").textContent += JSON.stringify(report, null, 1) + "\n";
    $("save").onclick = () => save(file);
    show("done");
    window.conversion = { report, size: file.size };
  } catch (e) {
    $("status").textContent = e.message;
    show("failed");
    window.conversion = { error: e.message };
  } finally { wake?.release(); await showKept(); }
}

const pick = $("pick"), drop = $("drop");
pick.onchange = () => pick.files[0] && run(pick.files[0]);
drop.ondragover = (e) => { e.preventDefault(); drop.classList.add("over"); };
drop.ondragleave = () => drop.classList.remove("over");
drop.ondrop = (e) => { e.preventDefault(); drop.classList.remove("over"); if (e.dataTransfer.files[0]) run(e.dataTransfer.files[0]); };
$("again").onclick = () => { pick.value = ""; show("start"); };
$("remove").onclick = removeKept;
showKept();
window.onbeforeunload = (e) => { if (document.body.dataset.state === "working") e.preventDefault(); };

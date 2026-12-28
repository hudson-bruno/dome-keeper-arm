// Converts a real domekeeper.pck in a headless Chrome, Edge or Firefox, without a window or sound, and measures time and memory (Windows only).
// Usage: node measure.mjs <domekeeper.pck> [workers] [chrome|msedge|firefox] [first processor core]. The result goes to build/site-test-<browser>-<workers>/.
import { chromium, firefox } from "playwright-core";
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createInterface } from "node:readline";

const [game, workers = "4", channel = "chrome", core = "4"] = process.argv.slice(2);
// The browser cannot store files when the path of its profile is long, so that is in the system's temporary folder.
const id = `${channel}-${workers}`, port = 8100 + Number(core);
const root = path.resolve(import.meta.dirname, "../build"), profile = fs.mkdtempSync(path.join(os.tmpdir(), `site-profile-${id}-`)), out = path.join(root, `site-test-${id}`);
const powershell = (text, ...rest) => ["powershell.exe", ["-NoProfile", "-Command", text], ...rest];
// Low priority, and as many processor cores as workers; the browser inherits both.
spawnSync(...powershell(`$p = Get-Process -Id ${process.pid}; $p.PriorityClass = 'BelowNormal'; $p.ProcessorAffinity = [IntPtr]${((1 << Number(workers)) - 1) << Number(core)}`));
fs.mkdirSync(out, { recursive: true });
const server = spawn("python", [path.join(import.meta.dirname, "build.py"), "--serve", String(port)], { stdio: ["ignore", "pipe", "inherit"] });
await new Promise((resolve) => server.stdout.on("data", (d) => String(d).includes("http") && resolve()));

const context = channel === "firefox" ? await firefox.launchPersistentContext(profile, { headless: true, acceptDownloads: true })
  : await chromium.launchPersistentContext(profile, { channel, headless: true, acceptDownloads: true, args: ["--mute-audio"] });
// Every half second: private memory and working set of all processes of this browser, in MB.
const sampler = spawn(...powershell(`$i = 0; while ($true) { if ($i++ % 6 -eq 0) { $all = Get-CimInstance Win32_Process -Filter "Name='chrome.exe' or Name='msedge.exe' or Name='firefox.exe'"
  $ids = @($all | Where-Object { $_.CommandLine -like '*${path.basename(profile)}*' } | ForEach-Object ProcessId); do { $n = $ids.Count; $ids = @($ids + ($all | Where-Object { $ids -contains $_.ParentProcessId } | ForEach-Object ProcessId) | Sort-Object -Unique) } while ($ids.Count -gt $n) }
  $p = @(Get-Process -Id $ids -ErrorAction SilentlyContinue); "$([int](($p | Measure-Object PrivateMemorySize64 -Sum).Sum / 1MB)) $([int](($p | Measure-Object WorkingSet64 -Sum).Sum / 1MB)) $([int](($p | Measure-Object PrivateMemorySize64 -Maximum).Maximum / 1MB))"; Start-Sleep -Milliseconds 500 }`));
const samples = []; let start = Date.now();
createInterface({ input: sampler.stdout }).on("line", (l) => samples.push([(Date.now() - start) / 1000, ...l.split(" ").map(Number)]));

const page = context.pages()[0], requests = [];
page.on("console", (m) => console.log("console:", m.text()));
page.on("pageerror", (e) => console.log("page error:", e.message));
context.on("request", (r) => { if (r.method() !== "GET" || !r.url().startsWith(`http://localhost:${port}/`)) requests.push(r.method() + " " + r.url()); });
await page.goto(`http://localhost:${port}/?workers=${workers}`);
await new Promise((r) => setTimeout(r, 3000));
start = Date.now(); samples.length = 0;
await page.setInputFiles("#pick", game);
let shown = "";
const ticker = setInterval(async () => { const s = await page.evaluate(() => document.getElementById("status").textContent + " " + Math.round(document.getElementById("bar").value * 100) + "%").catch(() => ""); if (s !== shown) console.log(`${Math.round((Date.now() - start) / 1000)} s:`, (shown = s)); }, 5000);
await page.waitForFunction(() => window.conversion, null, { timeout: 0 });
clearInterval(ticker);
const result = await page.evaluate(() => window.conversion), peak = (i) => Math.max(...samples.map((s) => s[i]));
console.log(JSON.stringify(result, null, 1));
console.log("details:", await page.textContent("#log"));
console.log(`peak of all browser processes: ${peak(1)} MB private, ${peak(2)} MB working set; largest single process ${peak(3)} MB private`);
console.log("requests other than reading the page itself:", requests.length ? requests : "none");
fs.writeFileSync(path.join(out, "memory.csv"), "seconds,private_mb,working_set_mb,largest_process_mb\n" + samples.map((s) => s.join(",")).join("\n"));
await page.screenshot({ path: path.join(out, "page.png") });
if (!result.error) {
  await page.evaluate(() => { delete window.showSaveFilePicker; Object.defineProperty(window, "showSaveFilePicker", { value: undefined }); });
  const [download] = await Promise.all([page.waitForEvent("download", { timeout: 0 }), page.click("#save")]);
  await download.saveAs(path.join(out, "dome-keeper-r36s.zip"));
}
await context.close(); sampler.kill(); server.kill();
fs.rmSync(profile, { recursive: true, force: true });

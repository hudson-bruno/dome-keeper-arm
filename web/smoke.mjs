// Opens the page made by build.py in a headless Chrome, without the game: everything must load, a wrong file must be refused, and nothing may be asked from another site.
// Usage: node smoke.mjs. With the folder build/site/source (build.py --sources) it also checks the links on licenses.html.
import { chromium } from "playwright-core";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";

const site = path.resolve(import.meta.dirname, "../build/site"), base = "/dome-keeper-port/"; // in a folder, as on GitHub Pages
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".mjs": "text/javascript", ".wasm": "application/wasm" };
const server = http.createServer((request, response) => {
  let file = path.join(site, decodeURIComponent(request.url.split("?")[0].slice(base.length)));
  if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, "index.html");
  if (!request.url.startsWith(base) || !fs.existsSync(file)) return response.writeHead(404).end();
  response.writeHead(200, { "Content-Type": TYPES[path.extname(file)] ?? "application/octet-stream" });
  fs.createReadStream(file).pipe(response);
}).listen(0, "127.0.0.1");
await new Promise((resolve) => server.once("listening", resolve));
const origin = `http://localhost:${server.address().port}`, problems = [];

const browser = await chromium.launch({ channel: "chrome", headless: true, args: ["--mute-audio"] });
try {
  const page = await browser.newPage();
  page.on("request", (r) => { if (!r.url().startsWith(origin) && /^https?:/.test(r.url())) problems.push(`asked another site: ${r.url()}`); });
  page.on("response", (r) => { if (r.status() >= 400) problems.push(`${r.status()} ${r.url()}`); });
  page.on("pageerror", (e) => problems.push(e.message));
  // A pack without files: Python, ffmpeg and the converter have to work to find out that it is not the game.
  const empty = Buffer.alloc(100); empty.write("GDPC"); empty.writeUInt32LE(2, 4); empty.writeUInt32LE(4, 8); empty.writeUInt32LE(3, 12);
  for (const [name, buffer, wanted] of [["text", Buffer.from("not a pack"), "This is not the domekeeper.pck"], ["empty pack", empty, "Unknown domekeeper.pck"]]) {
    await page.goto(origin + base);
    await page.setInputFiles("#pick", { name: "domekeeper.pck", mimeType: "application/octet-stream", buffer });
    await page.waitForFunction(() => window.conversion, null, { timeout: 120000 });
    const { error } = await page.evaluate(() => window.conversion);
    console.log(`${name}: ${error}`);
    if (!error?.startsWith(wanted)) problems.push(`${name}: unexpected answer`);
  }
  // What the player sees after a conversion, with a worker that only writes a small file.
  await page.route("**/worker.js", (route) => route.fulfill({ contentType: "text/javascript", body: `onmessage = async ({ data }) => {
    if (data.command === "finish") { const h = await (await (await navigator.storage.getDirectory()).getFileHandle(data.name, { create: true })).createSyncAccessHandle(); h.write(new Uint8Array(9)); h.close(); }
    postMessage({ done: data.command === "jobs" ? [] : null }); };` }));
  await page.goto(origin + base);
  const check = async (what, script) => { // asks again for up to 10 seconds; waitForFunction would take an unfinished answer for a yes
    for (let i = 0; i < 100; i++) { if (await page.evaluate(script)) return; await page.waitForTimeout(100); }
    problems.push(`failed: ${what}`);
  };
  const kept = (yes) => `(async () => { const f = await (await navigator.storage.getDirectory()).getFileHandle("dome-keeper-r36s.zip").catch(() => null); return !!f === ${yes} && document.getElementById("kept").hidden === ${!yes}; })()`;
  await check("no copy at first", kept(false));
  await page.setInputFiles("#pick", { name: "domekeeper.pck", mimeType: "application/octet-stream", buffer: empty });
  await check("done", () => document.body.dataset.state === "done");
  await check("the copy is offered for removal", kept(true));
  await page.evaluate(() => { window.showSaveFilePicker = async () => ({ createWritable: async () => { throw new DOMException("The disk is full.", "QuotaExceededError"); } }); });
  await page.click("#save");
  await check("a failed save is shown", () => document.getElementById("status").textContent.includes("could not be saved: The disk is full."));
  await page.evaluate(() => { window.showSaveFilePicker = async () => ({ createWritable: async () => new WritableStream({ write(c) { window.saved = (window.saved ?? 0) + c.length; } }) }); });
  await page.click("#save");
  await check("saved", () => document.getElementById("status").textContent === "Saved." && window.saved === 9);
  await page.reload();
  await check("the copy is still offered after a reload", kept(true));
  await page.click("#remove");
  await check("the copy is removed", kept(false));
  await page.unroute("**/worker.js");
  if (!(await page.textContent("footer")).includes("help \u00b7 Licences")) problems.push("a broken character in the footer");
  await check("the heading font is loaded from the site", () => [...document.fonts].some((f) => f.status === "loaded"));
  await check("the button text keeps its letters apart", () => getComputedStyle(document.querySelector("#drop .button")).fontVariantLigatures === "none");
  console.log("saving and removing tested");
  if (fs.existsSync(path.join(site, "source"))) {
    for (const start of ["licenses.html", "source/"]) {
      await page.goto(origin + base + start);
      const links = await page.$$eval("a", (all) => all.map((a) => a.href));
      for (const link of links.filter((l) => l.startsWith(origin))) { const { status } = await fetch(link, { method: "HEAD" }); if (status !== 200) problems.push(`${status} ${link}`); }
      console.log(`${start}: ${links.length} links`);
    }
  }
} finally { await browser.close(); server.close(); server.closeAllConnections(); }
if (problems.length) { console.error(problems.join("\n")); process.exit(1); }
console.log("the page works");

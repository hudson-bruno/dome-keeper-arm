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

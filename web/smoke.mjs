// Run the release build as a Pages subdirectory, with no isolation headers.
// The mock holds the final bytes until Godot has drawn the first update.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import { once } from "node:events";
import { chromium, firefox, webkit } from "playwright";

const channel = process.argv[2] ?? "chrome";
const options = {
  chrome: [chromium, { channel, args: ["--enable-unsafe-swiftshader"] }],
  msedge: [chromium, { channel, args: ["--enable-unsafe-swiftshader"] }],
  firefox: [firefox, { firefoxUserPrefs: { "webgl.force-enabled": true } }],
  webkit: [webkit, {}],
};
const [engine, settings] = options[channel];
const files = {
  "": "text/html", js: "text/javascript", wasm: "application/wasm", pck: "application/octet-stream",
  "wasm.gz": "application/gzip", "audio.worklet.js": "text/javascript",
  "audio.position.worklet.js": "text/javascript",
};
const demo = createServer((req, res) => {
  const match = /^\/openui-godot\/(?:index\.(.+))?$/.exec(req.url);
  if (!match) return res.writeHead(404).end();
  const ext = match[1] ?? "";
  if (!Object.hasOwn(files, ext)) return res.writeHead(404).end();
  res.setHeader("Content-Type", files[ext]);
  res.end(readFileSync(`build/web/index.${ext || "html"}`));
});
const nonce = randomUUID();
const event = content => `data: ${JSON.stringify({ choices: [{ delta: { content } }] })}\r\n\r\n`;
let pending, requests = 0;
const stream = createServer((req, res) => {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "POST");
  res.setHeader("Access-Control-Allow-Headers", "authorization,content-type");
  if (req.method === "OPTIONS") return res.writeHead(204).end();
  if (req.method !== "POST" || req.headers.authorization !== `Bearer ${nonce}`) {
    return res.writeHead(401).end();
  }
  requests++;
  req.resume();
  res.writeHead(200, { "Content-Type": "text/event-stream", "Cache-Control": "no-store" });
  res.write(event('root = Card([TextContent("First update")'));
  pending = res;
});
for (const server of [demo, stream]) {
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
}
const browser = await engine.launch({ ...settings, headless: false });
const page = await browser.newPage({ viewport: { width: 1280, height: 860 } });
const errors = [];
page.on("pageerror", e => errors.push(`${e.name}: ${e.message.replaceAll(nonce, "[redacted]")}`));
page.on("console", msg => {
  if (/SCRIPT ERROR|^ERROR:/.test(msg.text())) errors.push(msg.text().split("\n")[0].replaceAll(nonce, "[redacted]"));
});
// Replace only the destination of the real HTTPClient fetch. Nothing goes to a provider.
await page.addInitScript(port => {
  const fetch = window.fetch;
  window.fetch = (url, init) => {
    if (init?.method === "POST") url = `http://127.0.0.1:${port}/chat/completions`;
    return fetch(url, init);
  };
}, stream.address().port);
const status = text => page.locator("#status").filter({ hasText: text }).waitFor({ timeout: 45000 });
const shot = name => page.screenshot({ path: `build/${name}.png` });
try {
  await page.goto(`http://127.0.0.1:${demo.address().port}/openui-godot/`);
  assert.equal(await page.evaluate(() => crossOriginIsolated), false);
  // The market opens on its title screen. The header button walks up to Mira.
  await page.locator("#mira:not([disabled])").waitFor({ timeout: 45000 });
  assert.equal(await page.locator("#mira").getAttribute("aria-pressed"), "true");
  await shot("title");
  await page.locator("#mira").click();
  await status(/Replay .* Streaming/);
  await status(/Replay .* Ready/);
  const downloads = await page.evaluate(() => performance.getEntriesByType("resource")
    .filter(item => item.name.includes(".wasm")).map(item => [item.name, item.encodedBodySize]));
  assert.equal(downloads.length, 1);
  assert.ok(downloads[0][0].endsWith(".wasm.gz"));
  console.log("Engine bytes:", downloads[0][1]);
  await shot("mira");
  await page.locator("#chat").click();
  await status(/Replay .* Streaming/);
  await status(/Replay .* Ready/);
  await shot("dashboard");
  assert.equal(requests, 0);
  await page.locator("#settings").click();
  await page.locator("#key").fill(nonce);
  await page.getByRole("button", { name: "Go live" }).click();
  assert.equal(await page.locator("#key").inputValue(), "");
  assert.equal(requests, 0);
  await page.getByRole("button", { name: "Ask Nebius" }).click();
  await status(/Live .* Streaming/);
  assert.equal(requests, 1);
  assert.ok(pending && !pending.writableEnded);
  assert.equal(await page.locator("#status").getAttribute("data-control"), "PanelContainer");
  console.log("Godot rendered a partial card before the server sent the rest.");
  pending.end(event(', TextContent("Second update")])') + "data: [DONE]\n\n");
  await status(/Live .* Ready/);
  // Clearing a key in the middle of a turn must stop the old request.
  await page.locator("#chat").click();
  await status(/Live .* Streaming/);
  assert.equal(requests, 2);
  const cancelled = once(pending, "close", { signal: AbortSignal.timeout(15000) });
  await page.locator("#settings").click();
  await page.locator("#clear").click();
  await cancelled;
  await status(/Replay/);
  await page.getByRole("button", { name: "Stream again" }).click();
  await status(/Replay .* Streaming/);
  await status(/Replay .* Ready/);
  assert.equal(requests, 2);
  assert.equal(await page.evaluate(() => localStorage.length + sessionStorage.length), 0);
  await page.setViewportSize({ width: 390, height: 844 });
  await page.locator("#mira").click();
  await status(/Replay .* Streaming/);
  await status(/Replay .* Ready/);
  await shot("mobile");
  assert.deepEqual(errors, []);
} catch (error) {
  console.error("Demo state:", await page.locator("#status").textContent(), await page.locator("#progress").textContent(), errors.slice(0, 8));
  if (!await page.locator("dialog").isVisible()) await shot("failure");
  throw error;
} finally {
  await browser.close();
  for (const server of [demo, stream]) {
    server.closeAllConnections();
    server.close();
  }
}

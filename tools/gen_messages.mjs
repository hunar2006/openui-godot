// Generates tests/expected/messages.json: lang-core's parseMessage on every
// prefix of a few stored messages (streaming and final), and buildMessage cases.
process.env.OPENUI_TELEMETRY_DISABLED = "1";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseMessage, buildMessage } from "@openuidev/lang-core";

const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.resolve(here, "../tests/expected/messages.json");

const raws = [
  "root = Card([])\nx = 1",
  "]]>openui:content\nroot = TextContent(\"hi\")\n]]>openui:context\n[\"User clicked: Go\",{\"a\":1}]",
  "]]>openui:content?id=a%20b&mode=x+y&flag\nhello\r\nworld\n]]>openui:end\n",
  "first try]]>openui:content\nsecond\n]]>openui:context\nnot json",
  "]]>openui:content\na\n]]>openui:context\n{\"k\":[1,2]}\n]]>openui:content\nb\n]]>openui:end",
  "plain text\n]]>openui:",
];
const prefixes = (t) => { const c = Array.from(t); const o = []; let a = ""; for (const x of c) { o.push(a); a += x; } o.push(a); return o; };
const parse = [];
for (const raw of raws) {
  for (const p of prefixes(raw)) {
    parse.push({ raw: p, streaming: true, result: parseMessage(p, { streaming: true }) });
  }
  parse.push({ raw, streaming: false, result: parseMessage(raw) });
}
const builds = [
  { content: "root = A()", context: null, attributes: {}, end: false },
  { content: "Book it", context: ["User clicked: Book it", { name: "Ada", n: 3, ok: true, list: [1, 2.5] }], attributes: {}, end: false },
  { content: "x", context: "raw context", attributes: { id: "a b", "k~*!": "(v)'" }, end: true },
];
for (const b of builds) b.result = buildMessage(b);
fs.writeFileSync(out, JSON.stringify({ parse, builds }));
console.log(`${parse.length} parse cases, ${builds.length} build cases`);

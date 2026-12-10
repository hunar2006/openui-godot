// Generates tests/expected/<fixture>.json by running the reference parser
// (@openuidev/lang-core) on every fixture, on the full text and on every prefix.
//   node gen_fixtures.mjs            regenerate all expectations
//   node gen_fixtures.mjs NAME N     print the canonical result for one prefix length
process.env.OPENUI_TELEMETRY_DISABLED = "1";
process.env.DO_NOT_TRACK = "1";
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import { createParser, createStreamingParser } from "@openuidev/lang-core";
import { canonical } from "./canonical.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, "..");
const fixturesDir = path.join(repo, "tests/fixtures");
const expectedDir = path.join(repo, "tests/expected");
const library = JSON.parse(fs.readFileSync(path.join(repo, "addons/openui/library/openui_default_library.json"), "utf8"));
const schema = library.schema;
const root = library.root;

const hash = (s) => crypto.createHash("md5").update(s, "utf8").digest("hex").slice(0, 16);
// Prefixes are cut on code points so no half surrogate pair ever appears.
const prefixes = (text) => {
  const cps = Array.from(text);
  const out = [];
  let acc = "";
  for (const cp of cps) { out.push(acc); acc += cp; }
  out.push(acc);
  return out;
};

const [, , onlyName, onlyLen] = process.argv;
const files = fs.readdirSync(fixturesDir).filter((f) => f.endsWith(".oui")).sort();
fs.mkdirSync(expectedDir, { recursive: true });

for (const file of files) {
  const name = file.replace(/\.oui$/, "");
  if (onlyName && onlyName !== name) continue;
  const text = fs.readFileSync(path.join(fixturesDir, file), "utf8");
  const pre = prefixes(text);
  if (onlyLen !== undefined) {
    const p = pre[Number(onlyLen)];
    console.log("parse:  " + canonical(createParser(schema, root).parse(p)));
    const sp = createStreamingParser(schema, root);
    let r;
    for (let i = 0; i <= Number(onlyLen); i++) r = sp.set(pre[i], false);
    console.log("stream: " + canonical(r));
    continue;
  }
  const parser = createParser(schema, root);
  const stream = createStreamingParser(schema, root);
  const parseHashes = [];
  const streamHashes = [];
  for (let i = 0; i < pre.length; i++) {
    parseHashes.push(hash(canonical(parser.parse(pre[i]))));
    streamHashes.push(hash(canonical(stream.set(pre[i], false))));
  }
  const full = parser.parse(text);
  const streamDone = stream.set(text, true);
  const out = {
    fixture: file,
    codepoints: pre.length - 1,
    full: canonical(full),
    stream_complete: canonical(streamDone),
    parse_prefix_md5: parseHashes,
    stream_prefix_md5: streamHashes,
  };
  fs.writeFileSync(path.join(expectedDir, name + ".json"), JSON.stringify(out) + "\n");
  console.log(`${name}: ${pre.length} prefixes, ${full.meta.errors.length} errors, statements ${full.meta.statementCount}`);
}

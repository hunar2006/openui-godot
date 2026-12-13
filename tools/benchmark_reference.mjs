// Replay the exact inputs and chunk boundaries from the Godot benchmark.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { createStreamingParser } from "@openuidev/lang-core";
import { canonical } from "./canonical.mjs";

const cases = JSON.parse(readFileSync(process.argv[2], "utf8"));
const { schema, root } = JSON.parse(readFileSync(
  new URL("../addons/openui/library/openui_default_library.json", import.meta.url), "utf8"));

createStreamingParser(schema, root).set(cases[0].text, true);
console.log(`lang-core 1.3.0, Node ${process.version}, parser only, ms per chunk`);
for (const { name, text, cuts, final } of cases) {
  const stream = createStreamingParser(schema, root);
  const samples = [];
  let result;
  // Godot indexes code points rather than UTF 16 code units.
  const points = Array.from(text);
  for (const at of cuts) {
    const prefix = points.slice(0, at).join("");
    const complete = at === points.length;
    const start = performance.now();
    result = stream.set(prefix, complete);
    samples.push(performance.now() - start);
  }
  assert.equal(createHash("sha256").update(canonical(result)).digest("hex"), final, `${name} final parse`);
  samples.sort((a, b) => a - b);
  const percentiles = [50, 95, 99, 100].map(p => `p${p} ${samples[Math.ceil(p * samples.length / 100) - 1].toFixed(3)}`);
  console.log(`Reference ${name}: ${samples.length} chunks, ${percentiles.join(", ")}`);
}

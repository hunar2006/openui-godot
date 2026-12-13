// In CI the schema is freshly exported from react-ui before this check.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const { schema, components } = JSON.parse(read("addons/openui/library/openui_default_library.json"));
const coverage = read("docs/COVERAGE.md").split("## Language")[0];
const rows = new Map();
const counts = { Full: 0, Partial: 0, Missing: 0 };
for (const [, name, props, status, reason] of coverage.matchAll(/^\| `(\w+)` \| (.*?) \| (Full|Partial|Missing) \|(.*)\|/gm)) {
  assert.ok(!rows.has(name), `Duplicate coverage row: ${name}`);
  if (status !== "Full") assert.ok(reason.trim(), `${name} needs a reason`);
  // Nested object fields are described inline, not separate positional args.
  rows.set(name, props.replace(/ `\{[^`]*\}`/g, "").split(",").map(p => p.trim()));
  counts[status]++;
}
assert.deepEqual([...rows.keys()].sort(), components.map(c => c.name).sort(), "Component rows");
let total = 0;
for (const { name, reactive } of components) {
  const { properties, required = [] } = schema.$defs[name];
  const params = Object.keys(properties).map(key =>
    key + (required.includes(key) ? "" : "?") + (reactive?.includes(key) ? " `$`" : ""));
  assert.deepEqual(rows.get(name), params, `${name} props, optional flags and bindings in schema order`);
  total += params.length;
}
console.log(`${rows.size} component rows cover ${total} positional props`);
console.log("Review ratings:", counts);
const ratings = `${counts.Full} full, ${counts.Partial} partial, ${counts.Missing} missing`;
assert.ok(coverage.includes(ratings), `Update the coverage summary to: ${ratings}`);
const readme = read("README.md");
assert.ok(readme.includes(ratings), `Update README ratings to: ${ratings}`);
assert.ok(readme.includes(`${rows.size} signatures and ${total} props`), "Update README schema totals");

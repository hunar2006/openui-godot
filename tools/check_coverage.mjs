// In CI the schema is freshly exported from react-ui before this check.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const { schema, components } = JSON.parse(read("addons/openui/library/openui_default_library.json"));
const coverage = read("docs/COVERAGE.md").split("## Language")[0];
const rows = new Map();
for (const [, name, props, status, reason] of coverage.matchAll(/^\| `(\w+)` \| (.*?) \| (Full|Partial|Missing) \|(.*)\|/gm)) {
  assert.ok(!rows.has(name), `Duplicate coverage row: ${name}`);
  if (status !== "Full") assert.ok(reason.trim(), `${name} needs a reason`);
  rows.set(name, props.replace(/`[^`]*`/g, "").split(",").map(p => p.trim().split(" ")[0].replace(/\?$/, "")));
}
assert.deepEqual([...rows.keys()].sort(), components.map(c => c.name).sort(), "Component rows");
let total = 0;
for (const { name } of components) {
  const params = Object.keys(schema.$defs[name].properties);
  assert.deepEqual(rows.get(name), params, `${name} props in schema order`);
  total += params.length;
}
console.log(`${rows.size} component rows cover ${total} positional props`);

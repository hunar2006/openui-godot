// Exports the OpenUI default component library (from @openuidev/react-ui) to JSON
// so the Godot addon can load it without Node. Also writes the reference system
// prompts that the GDScript prompt generator is tested against.
//
//   cd tools && npm install && node export_library.mjs
process.env.OPENUI_TELEMETRY_DISABLED = "1";
process.env.DO_NOT_TRACK = "1";

import { createHash } from "node:crypto";
import { writeFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isReactiveSchema } from "@openuidev/lang-core";
import { openuiLibrary, openuiPromptOptions } from "@openuidev/react-ui/genui-lib";

const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, "..");

function shapeOf(schema) {
  return schema?._zod?.def?.shape ?? {};
}

const schema = openuiLibrary.toJSONSchema();
const spec = openuiLibrary.toSpec();
const components = [];
for (const [name, def] of Object.entries(openuiLibrary.components)) {
  const reactive = Object.entries(shapeOf(def.props))
    .filter(([, s]) => isReactiveSchema(s))
    .map(([k]) => k);
  components.push({
    name,
    description: def.description ?? "",
    reactive,
    reference_signature: spec.components[name].signature,
  });
}

const out = {
  source: "@openuidev/react-ui 0.20.3 openuiLibrary, exported by tools/export_library.mjs",
  root: openuiLibrary.root,
  components,
  component_groups: openuiLibrary.componentGroups ?? [],
  prompt_options: openuiPromptOptions,
  schema,
};

const libPath = join(repo, "addons/openui/library/openui_default_library.json");
mkdirSync(dirname(libPath), { recursive: true });
writeFileSync(libPath, JSON.stringify(out, null, 1) + "\n");

const expected = join(repo, "tests/expected");
mkdirSync(expected, { recursive: true });
writeFileSync(join(expected, "prompt_default.txt"), openuiLibrary.prompt(openuiPromptOptions));
writeFileSync(join(expected, "prompt_plain.txt"), openuiLibrary.prompt());
writeFileSync(
  join(expected, "prompt_bindings.txt"),
  openuiLibrary.prompt({ ...openuiPromptOptions, bindings: true }),
);
writeFileSync(
  join(expected, "prompt_tools.txt"),
  openuiLibrary.prompt({ ...openuiPromptOptions, toolCalls: true, tools: ["get_orders", "create_order"] }),
);
// These prompts differ from the default by just one section.
const modes = {};
for (const mode of ["editMode", "inlineMode"]) {
  const prompt = openuiLibrary.prompt({ ...openuiPromptOptions, [mode]: true });
  modes[mode] = createHash("sha256").update(prompt).digest("hex");
}
writeFileSync(join(expected, "prompt_modes.json"), JSON.stringify(modes, null, 2) + "\n");
console.log(`exported ${components.length} components`);

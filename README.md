# OpenUI for Godot

[![Renderer CI](https://github.com/hunar2006/openui-godot/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/hunar2006/openui-godot/actions/workflows/ci.yml)

**Give a character more than a text box.** In the Marsh Market, Mira sells you a lantern from her real shelves, Bram pins a job to your log and Tilda forges your sword, and each of them answers with playable UI instead of a speech bubble. The model writes [OpenUI Lang](https://www.openui.com/docs/openui-lang/syntax). Godot builds native controls as the answer streams. Your game owns the gold, the bag and the quests.

**[Play the Marsh Market](https://hunar2006.github.io/openui-godot/)** · **[Open the dashboard](https://hunar2006.github.io/openui-godot/#chat)** · [Three minute tour](#demos) · [Coverage](docs/COVERAGE.md) · [Benchmark](#streaming-benchmark) · [Architecture](docs/ARCHITECTURE.md)

No install or key needed. The first answer is a local replay. Take a job, buy what it needs and hand it in to watch the game update, or open the dashboard to see a chart appear while its data is still arriving.

**Install:** Copy `addons/openui` into a Godot 4.3+ project and enable **OpenUI** in Project Settings > Plugins.

![Take Bram's job, buy a lantern from Mira, hand it in: every panel is OpenUI Lang streamed into native Godot controls](docs/images/market_tour.gif)

**Why Godot?** Its free engine already draws a tree of native controls. Each OpenUI component can become a real Godot node, with the same focus, signals and themes as the rest of your game. Pure GDScript. No C# or web view.

## What you get

- **A tested parser.** The tokenizer, Pratt expression parser, materializer and validation are ported from `@openuidev/lang-core` 1.3.0. Every fixture is checked against the reference output for the full text and for every prefix.
- **Progressive rendering.** Finished statements are cached. Cards, tables and charts fill in as their data arrives. Input edits survive later chunks.
- **The default library.** All 82 signatures from `@openuidev/react-ui` 0.20.3, with 71 native builders and 11 data components. See [prop by prop differences](docs/COVERAGE.md).
- **Actions, state, forms and tools.** `@ToAssistant`, `@OpenUrl`, `@Set`, `@Reset`, `@Run`, `Action([...])`, `$state` bindings, form validation, `Query()` and `Mutation()` through a tool handler you provide.
- **A streaming client.** `OpenUIChatClient` reads OpenAI compatible event streams with `HTTPClient` and builds the system prompt from your library.
- **Swappable themes.** Every component styles itself through `OpenUI*` theme type variations. Three `.tres` presets ship: dark, light and parchment.

## Install

**Easiest:** download `openui-godot-addon.zip` from the [latest release](https://github.com/hunar2006/openui-godot/releases/latest), unzip it into your project so you get `addons/openui`, and enable **OpenUI** in Project Settings > Plugins.

**From a clone:**

```sh
mkdir -p your-project/addons && cp -r openui-godot/addons/openui your-project/addons/
```

Enable the plugin so exported games include the library and icon data. You can also import the repo zip from the AssetLib tab and keep only `addons/openui`.

## Usage

```gdscript
extends Control

func _ready() -> void:
	var ui := OpenUIRenderer.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	ui.assistant_message.connect(func(msg: String, _context: Variant, _form: Variant) -> void: print("User picked: ", msg))
	ui.set_text('root = Card([CardHeader("Hello"), Button("Say hi")])', true)
```

To stream from a model, add an `OpenUIChatClient` and point it at the renderer. It calls `set_text()` with the text so far on every chunk:

```gdscript
var client := OpenUIChatClient.new()
client.renderer = ui
add_child(client)
client.send("Show me a sales dashboard")
```

The client defaults to Nebius Token Factory (`https://api.tokenfactory.nebius.com/v1`, model `deepseek-ai/DeepSeek-V4.1-Flash-1017-fast`). On desktop, set `NEBIUS_API_KEY`, `OPENUI_API_KEY` or `OPENAI_API_KEY` in the environment. The client reads a key only for its matching provider. Without a key, `send()` plays the `replay_text` argument if supplied.

### Renderer API

| Member | What it does |
| --- | --- |
| `set_text(full_text, complete)` | Render the text received so far. Cheap to call on every chunk. |
| `append_text(chunk)`, `finish()`, `clear()` | Streaming helpers. |
| `source` (exported) | Set a complete program from the inspector. |
| `signal assistant_message(message, context, form_state)` | `@ToAssistant`, or a button with no action. Pass the arguments to `OpenUIChatClient.send_action()` for the next turn. |
| `signal url_requested(url)` | `@OpenUrl`. Only `http` and `https` are passed to `OS.shell_open` (turn off with `open_urls`). |
| `signal action(event)` | Emits the type, params, message, form name and flat form values for assistant, link and custom actions. |
| `signal state_changed(name, value)` | A `$variable` changed. |
| `get_form_values(form)`, `get_state()`, `set_state(name, value)` | Read forms and state from code. |
| `tool_handler` | `func(tool: String, args: Dictionary) -> Variant` for automatic queries. Return a result or a Signal that emits one. |
| `mutation_handler` | Handles mutations fired by `@Run`. Falls back to `tool_handler` if unset. |
| `get_query_status(id)` | Read `status` and `error` for a query. |
| `library` | The `OpenUILibrary` used for parsing and rendering. |

### Your own components

Register a component with its JSON schema and a builder. The parser validates it and the system prompt lists it alongside the default components.

```gdscript
class StarsBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		return Label.new()

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		(node as Label).text = "★".repeat(int(num_prop(props, "stars")))

func _ready() -> void:
	var lib := OpenUILibrary.default_library().duplicate_library()
	lib.register_component("Stars", {"stars": {"type": "number"}}, ["stars"], "Star rating", StarsBuilder.new())
	$OpenUIRenderer.library = lib
```

`lib.set_builder("Button", MyButtonBuilder.new())` replaces how a default component renders.

### Game state through tools

Keep automatic queries read only. Give purchases a separate handler so a generated `Query("buy", ...)` cannot spend gold. Check the item, price and stock in your game.

```gdscript
renderer.tool_handler = func(tool: String, _args: Dictionary) -> Variant:
	if tool == "get_shop":
		return {"gold": gold, "items": items}
	return {"error": "unknown query"}

renderer.mutation_handler = func(tool: String, args: Dictionary) -> Variant:
	if tool == "buy":
		return buy(args.get("item", ""))
	return {"error": "unknown tool"}
```

Pass your tools to the client with `client.prompt_options = {"toolCalls": true, "tools": [...]}`. See [Mira's tool definitions](demo/shop/shop_demo.gd).

### Themes

Assign any of `addons/openui/theme/openui_theme_dark.tres`, `openui_theme_light.tres` or `openui_theme_parchment.tres` to the renderer or any parent, or edit one. `tools/make_theme.gd` regenerates them from a palette.

## Demos

**In a browser:** [The Marsh Market](https://hunar2006.github.io/openui-godot/) opens the game. [Dashboard](https://hunar2006.github.io/openui-godot/#chat) opens the chat and streams a report. GitHub Actions publishes the web export from `main` after the renderer, reference, benchmark and browser checks pass.

**In Godot:** Open this project and press Play to enter the Marsh Market. `demo/chat` has the developer chat, and `demo/shop` is the smallest single shopkeeper example to copy from.

**To try a branch:** Download its `demo` artifact from [Renderer CI](https://github.com/hunar2006/openui-godot/actions/workflows/ci.yml), unzip it and run `python -m http.server 8000` beside `index.html`. Open [the market](http://localhost:8000/) or the [dashboard](http://localhost:8000/#chat).

**Three minutes to try it**

1. **Take a job.** Click Bram and take *Light for the ferry*. The note on his board gets a red pin and the job lands in your log.
2. **Buy what it needs.** Click Mira, pick the Lantern and buy it. Coins leave your purse and the lantern flies into your bag. Bram now has a mark over his head.
3. **Hand it in.** Back at Bram's board, hand in the lantern for 40 gold. His lantern post lights up.
4. **Forge.** Buy an Iron Sword, then ask Tilda to make it keen. That is what the troll bounty wants.
5. **Haggle.** Ask Mira for a better price. The slider updates her reply before you make the offer.
6. **Open Dashboard.** On a wide screen watch the source beside the controls. Ask for a trip, submit an empty form, then fill it in and try again.

![A dashboard builds itself as the answer streams](docs/images/chat_streaming.gif)

Replay uses the programs in `demo/replays`. **Use your key** enables live turns with Nebius. Opening either scene still plays a free replay. **Ask Nebius** and new messages may cost credits. Clear the key with **Use replay** or reload the page. The desktop chat also supports a custom endpoint. Never ship a provider key with a game.

Both scenes take `-- --autoplay --shots=DIR` to play a scripted tour and save screenshots, which is how the images here were made.

| | |
| --- | --- |
| ![Taking a job from Bram's board](docs/images/market_quest.png) | ![Forging a Keen Sword at Tilda's](docs/images/market_forge.png) |
| ![Dashboard](docs/images/chat_dashboard.png) | ![Form validation](docs/images/chat_form_validation.png) |
| ![Itinerary built from form values](docs/images/chat_itinerary.png) | ![Light theme](docs/images/chat_light_theme.png) |
| ![Buying from Mira](docs/images/shop_buy.png) | ![Haggling with a slider and a Mutation](docs/images/shop_haggle.png) |

## Spec coverage

**82 components: 74 full, 8 partial, 0 missing.** These are behavioral review ratings, not a claim of pixel parity. CI checks 82 signatures and 302 props for order, optional arguments and bindings, and checks these counts against the [component audit](docs/COVERAGE.md).

The tests exercise card actions and nested links, table edits across reorders, missing chart samples, form defaults, and selected tabs while the response changes. The [eight remaining differences](docs/COVERAGE.md#remaining-differences) concern flex layout, accessibility, rich text, code highlighting, dates and range sliders.

## Streaming benchmark

**3.29 ms per chunk at the median** for a report that grows to 1,392 controls across 1,061 chunks. The original renderer took 8.58 ms. Both produced the same parse digest across the stream.

| Answer | Characters | Original p95 | Current p50 | Current p95 | Current p99 | Slowest |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Report | 16,729 | 15.93 | 3.29 | 6.51 | 7.76 | 10.68 |
| Report with fences and corrections | 16,980 | 19.93 | 3.28 | 6.55 | 8.26 | 20.71 |
| Markdown article | 10,077 | 3.45 | 1.50 | 3.00 | 3.20 | 3.72 |

Milliseconds per chunk for parsing and updating controls, not drawing pixels or waiting for the network. [One CI run](https://github.com/hunar2006/openui-godot/actions/runs/49048701674/job/150872273437) compared `8874e39` and `ba1b591` on the same Xeon 6975P using headless Godot 4.5.1. These are not browser frame times.

On the report, parser p95 fell from 12.04 to 1.31 ms. Control updates alone rose from 3.97 to 5.29 ms. The JavaScript reference took 0.50 ms at p95 for parsing alone on the same chunks with Node 24. Its final parse matched Godot.

Run `godot --headless -s tools/benchmark.gd` after import. The [benchmark notes](docs/ARCHITECTURE.md#measuring-streaming) explain what is timed, how to compare the original renderer and how to replay the same chunks in JavaScript.

## Tests

```sh
godot --headless --import
godot --headless -s tests/run_tests.gd            # everything
godot --headless -s tests/run_tests.gd -- suites  # library, message and renderer suites only
```

The parser tests run every program in `tests/fixtures` (official examples from the docs, edge cases and the demo programs) through the GDScript parser, for the full text and for every prefix, both as a one shot parse and through the incremental stream parser, and compare the result with what lang-core produced. The renderer suite renders every prefix of every fixture and checks node reuse, actions, forms, state, queries, custom components, theme swapping and the shopkeeper's tools.

27 fixtures cover 21,077 parser prefixes, including empty and final input. The renderer suite applies 21,023 intermediate prefixes to native nodes. CI also compares 354 message parses, six prompt snapshots and the default component signatures. A Godot script error fails CI even if every assertion passed.

Expected outputs are generated from the reference packages:

```sh
cd tools && npm install && npm run export-library && node check_coverage.mjs && npm run gen-fixtures && npm run gen-messages
```

## Project layout

```
addons/openui/core/      tokenizer, parser, stream parser, evaluator, prompt, message protocol
addons/openui/render/    OpenUIRenderer, render context, store, queries, builder base class
addons/openui/components native builders for every component
addons/openui/widgets/   chart, markdown, calendar popup, remote image, icons
addons/openui/net/       OpenUIChatClient (SSE streaming)
addons/openui/theme/     dark, light and parchment themes
demo/                    Marsh Market, chat and single shopkeeper scenes, replay programs
tests/                   fixtures, expected lang-core output, test runner
tools/                   fixture generators, theme generator, render and check helpers
```

## License

MIT, see [LICENSE](LICENSE). The bundled Lucide icon font is [ISC licensed](addons/openui/icons/lucide/LICENSE). Thanks to Thesys for OpenUI and the reference implementations [lang core](https://www.npmjs.com/package/@openuidev/lang-core) and [React UI](https://www.npmjs.com/package/@openuidev/react-ui). This is an independent renderer.

# openui-godot

A native [OpenUI Lang](https://www.openui.com/docs/openui-lang/syntax) renderer for Godot 4. A language model writes OpenUI Lang, and Godot draws it as real `Control` nodes, live, while the text is still streaming in.

Pure GDScript, no C#, no web view. Godot 4.3 or newer.

![Chat demo: a dashboard builds itself as the model streams](docs/images/chat_streaming.gif)

![Mira the shopkeeper: her dialogue box is OpenUI, and its buttons buy from the game's real inventory](docs/images/shop_streaming.gif)

## What you get

- **A faithful parser.** The tokenizer, Pratt expression parser, materializer and validation are ported from the reference implementation, `@openuidev/lang-core` 1.3.0. Every fixture is checked against lang-core's own output for the full text and for every prefix.
- **Progressive rendering.** On every chunk the whole text so far is parsed again, the same way lang-core does it. Unresolved references are dropped until they arrive, and the renderer diffs by component id, so existing nodes are reused and only new ones are created (with a short appear tween).
- **The whole default library.** All 82 components of `@openuidev/react-ui`'s `openuiLibrary` are registered with the exact same signatures. The 71 visible ones have native builders, and the other 11 (`Col`, `Series`, `SelectItem` and the like) are data only.
- **Actions, state, forms and tools.** `@ToAssistant`, `@OpenUrl`, `@Set`, `@Reset`, `@Run`, `Action([...])`, `$state` bindings, form validation, `Query()` and `Mutation()` through a tool handler you provide.
- **A streaming client.** `OpenUIChatClient` streams OpenAI compatible chat completions over Server-Sent Events with `HTTPClient`, and builds its system prompt from the component library exactly like `library.prompt()`.
- **Swappable themes.** Every component styles itself through `OpenUI*` theme type variations. Three `.tres` presets ship: dark, light and parchment.

## Install

Copy `addons/openui` into your project, then turn on **OpenUI** in Project > Project Settings > Plugins.

```sh
cp -r openui-godot/addons/openui your-project/addons/
```

The repo uses the Asset Library layout: you can also import a zip of this repo from the AssetLib tab and keep only `addons/openui`.

## Usage

```gdscript
extends Control

func _ready() -> void:
	var ui := OpenUIRenderer.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	ui.assistant_message.connect(func(msg, _context, _form): print("User picked: ", msg))
	ui.set_text('root = Card([CardHeader("Hello"), Button("Say hi")])', true)
```

To stream from a model, add an `OpenUIChatClient` and point it at the renderer. It calls `set_text()` with the text so far on every chunk:

```gdscript
var client := OpenUIChatClient.new()
client.renderer = ui
add_child(client)
client.send("Show me a sales dashboard")
```

The client defaults to Nebius Token Factory (`https://api.tokenfactory.nebius.com/v1`, model `meta-llama/Llama-3.3-70B-Instruct`). `base_url`, `model`, `temperature` and `max_tokens` are exported. The API key is never stored in a scene: set `client.api_key` in code or export `NEBIUS_API_KEY`, `OPENUI_API_KEY` or `OPENAI_API_KEY`. With no key, `send()` replays the text you pass as `replay_text` character by character, so the demos work offline.

### Renderer API

| Member | What it does |
| --- | --- |
| `set_text(full_text, complete)` | Render the text received so far. Cheap to call on every chunk. |
| `append_text(chunk)`, `finish()`, `clear()` | Streaming helpers. |
| `source` (exported) | Set a complete program from the inspector. |
| `signal assistant_message(message, context, form_state)` | `@ToAssistant`, or a button with no action. Send it back as the user's next turn. `OpenUIChatClient.send_action()` builds the message exactly like react-ui. |
| `signal url_requested(url)` | `@OpenUrl`. Only `http` and `https` are passed to `OS.shell_open` (turn off with `open_urls`). |
| `signal action(event)` | Every action, in lang-core's `ActionEvent` shape. |
| `signal state_changed(name, value)` | A `$variable` changed. |
| `get_form_values(form)`, `get_state()`, `set_state(name, value)` | Read forms and state from code. |
| `tool_handler` | `func(tool: String, args: Dictionary) -> Variant` for `Query()` and `Mutation()`. Return the result, or a Signal that emits it. |
| `library` | The `OpenUILibrary` used for parsing and rendering. |

### Your own components

Register a component with its JSON schema and a builder. It is parsed, validated and listed in the generated system prompt like any built-in one.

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

`lib.set_builder("Button", MyButtonBuilder.new())` replaces how a built-in component renders.

### Game state through tools

`Query()` and `Mutation()` call your `tool_handler`, so a model can build UI that reads and changes real game state:

```gdscript
renderer.tool_handler = func(tool: String, args: Dictionary) -> Variant:
	match tool:
		"get_shop": return {"gold": gold, "items": items}
		"buy": return buy(args["item"])  # return {"error": "..."} to fail
	return {"error": "unknown tool"}
```

Pass your tools to the client with `client.prompt_options = {"toolCalls": true, "tools": [...]}` and the prompt documents them the way lang-core does.

### Themes

Assign any of `addons/openui/theme/openui_theme_dark.tres`, `openui_theme_light.tres` or `openui_theme_parchment.tres` to the renderer or any parent, or edit one. `tools/make_theme.gd` regenerates them from a palette.

## Demos

Open the project in Godot and press Play.

- **Chat** (`demo/chat/chat_demo.tscn`, the main scene). Type a request and native UI builds live. Toggle **Show OpenUI Lang** to watch the source stream next to it. **Replay** mode needs no key: it streams canned answers from `demo/replays/` character by character. **Live** mode takes a base URL, model and key (the key field is never saved).
- **Mira the shopkeeper** (`demo/shop/shop_demo.tscn`, or the button in the chat sidebar). An NPC whose dialogue box is an `OpenUIRenderer`. Her lines use `Query("get_shop")`, `Mutation("buy")` and `Mutation("haggle")`, which the game implements, so buying really moves gold, stock on the drawn shelves and your bag. With a key she is played by the model, with the tools in her system prompt.

Both scenes take `-- --autoplay --shots=DIR` to play a scripted tour and save screenshots, which is how the images here were made.

| | |
| --- | --- |
| ![Dashboard](docs/images/chat_dashboard.png) | ![Form validation](docs/images/chat_form_validation.png) |
| ![Itinerary built from form values](docs/images/chat_itinerary.png) | ![Light theme](docs/images/chat_light_theme.png) |
| ![Buying from Mira](docs/images/shop_buy.png) | ![Haggling with a slider and a Mutation](docs/images/shop_haggle.png) |

## Spec coverage

### Language

| Feature | Status |
| --- | --- |
| Statements `id = Expression`, `root` entry point, forward references | Supported |
| Positional arguments in schema order, optional trailing arguments dropped | Supported |
| Strings, numbers, booleans, null, arrays, objects, references | Supported |
| Streaming: re-parse per chunk, unresolved references dropped, partial nodes, auto closing of half typed tokens | Supported, checked on every prefix |
| Validation errors (unknown component, missing required, bad enum, unknown function) | Supported, same codes as lang-core |
| Operators `+ - * / % == != < > <= >= && \|\| !`, ternaries, member and index access, array pluck | Supported, with lang-core's JavaScript coercions |
| Actions `@ToAssistant`, `@OpenUrl`, `@Set`, `@Reset`, `@Run`, `Action([...])` | Supported |
| `$state` variables and two way bindings on inputs | Supported |
| Built-ins `@Count @Sum @Avg @Min @Max @Round @Abs @Floor @Ceil @First @Last @Sort @Filter @Each` | Supported |
| `Query()` with refresh interval, `Mutation()` with status, data and error | Supported through `tool_handler` |
| Form validation rules (required, email, url, numeric, min, max, minLength, maxLength, pattern) | Supported |
| Message protocol (`]]>openui:` markers, context, attributes, action messages) | Supported, matches lang-core on 354 cases |
| System prompt generation (`library.prompt()`), tools section, component groups | Supported, matches lang-core byte for byte |
| Fenced ` ```openui-lang ` blocks and plain markdown answers | Supported |
| Custom library `@functions` (`createLibrary({functions})`) | Not yet: the evaluator has a hook, but the parser still reports them as unknown |

### Components (default library)

| Group | Components | Status |
| --- | --- | --- |
| Layout | Stack, Card, CardHeader, InlineHeader, Separator, Tabs, TabItem, Accordion, AccordionItem, Carousel, Modal, Steps, StepsItem | Supported |
| Text | TextContent, Text, BoldText, Label, Callout, TextCallout, Tag, TagBlock, Icon, IconText | Supported. Icons use the bundled Lucide font (2,526 icons). |
| Markdown and code | MarkDownRenderer, CodeBlock | Partial: headings, emphasis, inline and fenced code, links, lists, quotes and rules. Markdown tables are not drawn. Code gets simple keyword highlighting. |
| Forms | Form, FormControl, Input, TextArea, Select, SelectItem, DatePicker, Slider, CheckBoxGroup, CheckBoxItem, RadioGroup, RadioItem, SwitchGroup, SwitchItem, Chips, ChipItem, OptionCards, OptionCard, Buttons, Button, IconButton | Supported |
| Data | Table, Col, EditableTable, EntityList, ListBlock, ListItem, MetricIndicatorInline, MetricIndicatorWithStrikethrough | Supported |
| Charts | BarChart, LineChart, AreaChart, HorizontalBarChart, SingleStackedBarChart, PieChart, RadialChart, RadarChart, ScatterChart, Series, ScatterSeries, Point, Slice | Supported, drawn with `_draw()` |
| Media | Image, ImageBlock, ImageGallery, ImageText, ImageTextLarge | Supported: PNG, JPEG, WebP, BMP and SVG over http(s). Set `OpenUIRemoteImage.allow_network = false` to stay offline. |
| Card blocks | SnippetCardBlock, OverviewCardBlock, ContextCardBlock, CompositeCardBlock, VisualCardBlock and their items | Supported |

## Tests

```sh
godot --headless --import
godot --headless -s tests/run_tests.gd            # everything
godot --headless -s tests/run_tests.gd -- suites  # library, message and renderer suites only
```

The parser tests run every program in `tests/fixtures` (official examples from the docs, edge cases and the demo programs) through the GDScript parser, for the full text and for every prefix, both as a one shot parse and through the incremental stream parser, and compare the result with what lang-core produced. The renderer suite renders every prefix of every fixture and checks node reuse, actions, forms, state, queries, custom components, theme swapping and the shopkeeper's tools.

Current result: 182 checks, 0 failures. That covers 27 fixtures and 21,077 parser prefixes compared with lang-core, plus 21,023 streamed prefixes rendered without a script error.

Expected outputs are generated from the reference packages:

```sh
cd tools && npm install && npm run gen-fixtures && npm run gen-messages
```

## Project layout

```
addons/openui/core/      tokenizer, parser, stream parser, evaluator, prompt, message protocol
addons/openui/render/    OpenUIRenderer, render context, store, queries, builder base class
addons/openui/components native builders for every component
addons/openui/widgets/   chart, markdown, calendar popup, remote image, icons
addons/openui/net/       OpenUIChatClient (SSE streaming)
addons/openui/theme/     dark, light and parchment themes
demo/                    chat and shopkeeper scenes, replay programs
tests/                   fixtures, expected lang-core output, test runner
tools/                   fixture generators, theme generator, render and check helpers
```

## License

MIT, see [LICENSE](LICENSE). The bundled Lucide icon font is ISC licensed (`addons/openui/icons/lucide/LICENSE`). OpenUI and OpenUI Lang are by Thesys; this project is an independent renderer.

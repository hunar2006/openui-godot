# From tokens to controls

`OpenUIRenderer` is a `VBoxContainer`. It accepts text, owns the state for one answer and emits Godot signals. It needs neither a model client nor a browser. To start a new answer, call `clear()` or make a new renderer.

## One streamed answer

1. **Read.** `OpenUIChatClient` buffers bytes through a newline so a split UTF 8 character survives. It joins the text events in one network read before calling `set_text`. Replay takes the same path from text to controls.
2. **Parse.** `OpenUIStreamParser` caches completed statements. It closes open brackets and strings only for the current parse. A changed prefix starts over. `OpenUIParser` assigns stable ids to component calls, resolves references and records errors without dropping valid siblings.
3. **Resolve.** `OpenUIMaterializer` maps positional arguments using the library schema. It keeps expressions that need live data for `OpenUIEvaluator`. A stream can reuse a resolved statement only if its dependencies are complete and valid. Treat parse results as read only.
4. **Render.** The renderer combines queued updates. `OpenUIRenderContext` matches children by component id and occurrence. Tabs use their `value` and nested inline calls use their position relative to their parent, so moving a tab keeps its controls. Editable cells follow row id and column key. A change of type or layout variant can require a new control.
5. **Interact.** Bindings write to `OpenUIStore`. A state change can pick a different root or update existing props without parsing the source again. Buttons run action steps in order. A failed mutation stops the sequence.

## What the host owns

The host registers components, functions and actions on a copy of `OpenUILibrary` before assigning it to the renderer. A custom function computes a value. A custom action emits an event for the host. The program is data, not GDScript.

`OpenUIQueryManager` waits for a complete stream and successful dependencies. Queries can run automatically, so allow only reads in `tool_handler`. Use `mutation_handler` for writes. Each pending request has its own identity. Replies from a cleared turn are ignored, even when the next turn uses the same arguments.

In [Mira's shop](../demo/shop/shop_demo.gd), `get_shop` reads the shelves. `buy` and `haggle` validate the sale in the game. The model cannot set stock or gold. The [replay](../demo/replays/shop_wares.oui) uses `@Run` to refresh the table after a purchase.

Set `open_urls = false` to handle links yourself. Set `OpenUIRemoteImage.allow_network = false` to disable remote image downloads. Never export a provider key with a project.

## Web build

The demo uses Godot 4.5.1 with threads off. It needs WebGL 2, not cross origin isolation. The [shell](../web/shell.html) handles loading, scene navigation and optional Nebius settings. Godot draws the UI. No key is needed for the bundled programs.

With Godot web templates installed, create `build/web`, then run:

```sh
godot --headless --import
godot --headless --export-release Web build/web/index.html
python -m http.server 8000 --directory build/web
```

CI also compresses the engine. The shell unpacks it with `DecompressionStream` where available. The [browser check](../web/smoke.mjs) serves the export from a subdirectory. A local mock withholds the second event until Godot reports a native `PanelContainer`. The browser never calls a provider during this test. WebKit on Linux is not a test on an Apple device.

Godot 4.5.1 tries to cancel a web request with `Response.abort()`. Browsers provide `AbortController` instead. The shell attaches its signal only to the next Nebius request and restores `fetch` immediately. The client's `request_closed` signal stops the browser transfer. The mock checks that clearing the key closes an unfinished stream and replay sends no more requests.

## Measuring streaming

After import, run `godot --headless -s tools/benchmark.gd -- reference`. The [harness](../tools/benchmark.gd) sends chunks of 4 to 28 characters using a fixed seed. It warms up once and measures `set_text` and `render_now` separately. Combined percentiles use paired timings, not sums of percentiles. They exclude waiting for a frame, drawing pixels, network time and the checks themselves.

Every 25 chunks and at completion, the harness compares the result with a fresh stream parser. CI runs the same harness against `8874e39` on the same runner and compares the digest of all intermediate parses. Timings vary with the runner.

For the JavaScript comparison, install the packages with `npm install --prefix tools`. Pass the path printed after `Reference input:` to `node tools/benchmark_reference.mjs "PATH"`. It checks the final canonical parse and times only the reference parser, not a React render.

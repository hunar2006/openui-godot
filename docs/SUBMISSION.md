# Burn the Chat submission

**Name:** openui-godot

**One line:** A native OpenUI Lang renderer for Godot 4 that turns streaming LLM output into real Godot Control nodes, live, with the whole default component library, actions, state, forms and game tools.

**Track:** Renderer

**Repo:** https://github.com/hunar2006/openui-godot

**Play in the browser:** [Mira's shop](https://hunar2006.github.io/openui-godot/) or [the streaming dashboard](https://hunar2006.github.io/openui-godot/#chat). No installation or API key required.

## Install

1. Copy `addons/openui` into your Godot 4.3+ project (`cp -r openui-godot/addons/openui your-project/addons/`).
2. Turn on **OpenUI** in Project > Project Settings > Plugins.
3. Add an `OpenUIRenderer` node and call `set_text(text_so_far, complete)` as text streams in, or add an `OpenUIChatClient`, point its `renderer` at it and call `send("Show me a sales dashboard")`.
4. For live answers set `NEBIUS_API_KEY` (or `OPENUI_API_KEY`). Without a key the demos replay canned answers, so everything runs offline.

To try the demos, open the repo itself in Godot and press Play: the chat demo starts, and the sidebar opens Mira the shopkeeper.

## What it covers

- Parser ported from lang-core 1.3.0 and checked against it on every prefix of 27 fixtures.
- All 82 default library components with the react-ui signatures, 71 drawn natively, 11 data only.
- @ToAssistant, @OpenUrl (http and https only), @Set, @Reset, @Run, $state bindings, form validation, Query and Mutation through a tool handler.
- OpenAI compatible SSE client (Nebius Token Factory by default) with the system prompt generated like library.prompt().
- Dark, light and parchment themes as swappable .tres files.

## Post draft (for X or LinkedIn, tag @openuidev or OpenUI)

Built openui-godot for #BurnTheChat: an LLM writes OpenUI Lang and Godot draws it as native UI while it streams. Whole default library, forms, state, and an NPC shopkeeper whose dialogue box sells you real items through Query and Mutation. github.com/hunar2006/openui-godot @openuidev

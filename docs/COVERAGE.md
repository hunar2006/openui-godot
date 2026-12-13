# OpenUI coverage

This page says what the Godot renderer does with each part of OpenUI, and where it falls short.

References: `@openuidev/react-ui` 0.20.3 and `@openuidev/lang-core` 1.3.0. Both were the latest npm releases on 12 December 2026.

**What is checked.** CI exports the reference library, [checks this table](../tools/check_coverage.mjs) against all 302 positional props and [compares signatures and prompts](../tests/test_library.gd). It compares the parser with the reference at every prefix of 27 fixtures. The status column is a code review of behavior, not a claim that every prop combination was tested.

**Where to look.** [Streaming controls](../tests/test_stream_controls.gd) checks node identity, late data, edits, paging and malformed input. [Layout](../tests/test_layout.gd), [forms](../tests/test_form_stream.gd), [language](../tests/test_language.gd), [tools](../tests/test_tools.gd) and [game actions](../tests/test_runtime.gd) exercise the renderer. The [browser check](../web/smoke.mjs) runs replay and a delayed event stream, not a paid model.

| Word | Meaning |
| --- | --- |
| Full | Every prop is read and has the expected effect. Small visual differences are fine. |
| Partial | The component renders, but a prop or behaviour listed in the row is missing or different. |
| Missing | There is no support. |

All 82 components are registered: **74 full, 8 partial, 0 missing**. There are 71 Godot builders. The other 11 components only carry data for a parent: `Col`, `Series`, `Slice`, `ScatterSeries`, `Point`, `SelectItem`, `CheckBoxItem`, `RadioItem`, `SwitchItem`, `ChipItem` and `OptionCard`.

In the prop lists `?` means optional and `$` means the prop can bind to a `$variable`. CI checks both markers against the exported library.

## Components

### Layout

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Stack` | children, direction?, gap?, align?, justify?, wrap? | Partial | `between`, `around` and `evenly` distribute free space between child edges. As in React, `between` on a wrapping Stack falls back to start. `baseline` still acts as center and row sizing uses native size flags. |
| `Card` | children, variant?, direction?, gap?, align?, justify?, wrap? | Partial | Same layout notes as `Stack`. |
| `Tabs` | items | Full | Follows incoming content until the user picks a tab. A reorder preserves that tab by value. |
| `TabItem` | value, trigger, content | Full | |
| `Accordion` | items | Full | Follows incoming content and keeps at most one section open. |
| `AccordionItem` | value, trigger, content | Full | |
| `Steps` | items | Full | |
| `StepsItem` | title, details | Full | Markdown links emit `url_requested`. |
| `Carousel` | children, variant? | Full | Scrolls with previous and next buttons. |
| `Separator` | orientation?, decorative? | Partial | `decorative` is ignored. In React it only affects screen readers. |
| `Modal` | title, open? `$`, children, size? | Full | Tall content scrolls. Dismissal survives a render and writes back to a bound value. |

### Content

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `CardHeader` | title?, subtitle? | Full | |
| `InlineHeader` | heading, description? | Full | |
| `TextContent` | text, size? | Partial | All sizes work. Markdown is a subset, see below. |
| `MarkDownRenderer` | textMarkdown, variant? | Partial | All variants work. Markdown is a subset, see below. |
| `Callout` | variant, title, description, visible? `$` | Full | As in React, only a binding controls visibility. Showing it starts a three second timer. |
| `TextCallout` | variant?, title?, description? | Full | |
| `Image` | alt, src? | Full | Reserves 3:2 space as the parent resizes. Supports PNG, JPEG, WebP, BMP and SVG over HTTP or HTTPS. |
| `ImageBlock` | src, alt? | Full | Hidden without a source. Uses the reference 240 pixel height. Alt text stands in for the loading animation and blurred background. |
| `ImageGallery` | images `{src, alt, details}` | Full | Up to five previews. Show All opens a popup with thumbnails, navigation and details. Uses a native grid instead of a mosaic. |
| `CodeBlock` | language, codeString | Partial | Has a copy button. `language` is a caption. One general highlighter serves every language. |
| `Icon` | name, category? | Full | An unknown name shows a dot. |
| `Tag` | text, icon?, size?, variant? | Full | |
| `TagBlock` | tags, size? | Full | |
| `Label` | text | Full | |
| `EntityList` | rows `{left, right, rightVariant}`, size, header?, footer? | Full | |
| `ListBlock` | items, variant?, size? | Full | Small lists keep subtitles. Image lists omit the number even if the image is missing. |
| `ListItem` | title, subtitle?, image?, actionLabel?, action? | Full | Only actionable rows show the action label. Godot waits for completion before enabling the action. |

Markdown supports headings, bold, italic, strike, inline code, explicit http and https links, lists, quotes, fenced code, rules and simple pipe tables. Task markers are text. Missing: images, math, emoji codes, bare links and highlighting inside fenced code.

### Tables and charts

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Table` | columns | Full | Pages of ten rows. Cells accept text, a component or a list of components. |
| `Col` | label, data, type? | Full | `number` aligns right, which React does not do. `action` has no effect in either. |
| `EditableTable` | name, columns `{type, key, header, width, options}`, data `{id, values}` | Full | Editors follow row ids and column keys. Text, number, select, date and URL cells support Save Changes and Reset to the last save. When embedded in a Godot form, submit the parent instead. Enter saves and moves down, Tab and Shift+Tab move across, Up and Down move between rows, and Escape restores the value the cell had when it got focus. |
| `BarChart` | labels, series, variant?, xLabel?, yLabel?, height? | Full | Grouped or stacked, including negative values. |
| `LineChart` | labels, series, variant?, xLabel?, yLabel?, height? | Full | Straight, natural or step curves. |
| `AreaChart` | labels, series, variant?, xLabel?, yLabel?, height? | Full | Missing observations break the filled area. |
| `HorizontalBarChart` | labels, series, variant?, xLabel?, yLabel? | Full | Category names and axis titles have separate space. |
| `RadarChart` | labels, series | Full | One or two spokes work while streaming. Hover shows the values on the nearest spoke. |
| `Series` | category, values | Full | Missing samples leave gaps, including across the last and first spokes of a radar chart. Zero is a sample. |
| `PieChart` | labels, values, variant?, appearance? | Full | |
| `RadialChart` | labels, values | Full | |
| `SingleStackedBarChart` | labels, values | Full | |
| `Slice` | category, value | Full | Dynamic slices can supply both labels and values. |
| `ScatterChart` | datasets, xLabel?, yLabel? | Full | Domains fit the data without forcing zero. The nearest point shows its series and both labeled coordinates. Coordinates convert like React UI's toChartNumber: padded number text, exponents, hex and booleans count, and a point waits until both x and y are present. |
| `ScatterSeries` | name, points | Full | |
| `Point` | x, y, z? | Full | Both coordinates must arrive. Like React UI 0.20.3, the chart keeps `z` but draws uniform dots by default. Set `OpenUIChart.scale_scatter_bubbles` in Godot to show positive `z` as bubble sizes. |

Shared chart notes, for the five charts that take `series`:

* Bar, line, area and radar tooltips distinguish `null` from zero. [Chart tests](../tests/test_chart_parity.gd) also exercise scatter domains and hit testing.
* Charts accept `Series("Sales", orders.sales)` or query rows such as `AreaChart(report.columns, report.results)`. For `["Day", "Sales"]` and `[["Mon", 12], ["Tue", null]]`, the first column supplies the labels and Tuesday has no observation.
* Legends include named single series. Long legends fit as many rows as the chart height allows.

### Forms

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Form` | name, buttons, fields | Full | |
| `FormControl` | label, input, hint? | Full | Marks required fields and replaces the hint with any error. |
| `Input` | name, placeholder?, type?, rules?, value? `$` | Full | Number fields filter text and withhold incomplete numbers. Password fields mask text. The type selects the mobile keyboard. |
| `TextArea` | name, placeholder?, rows?, rules?, value? `$` | Full | Applying a streamed value does not count as typing. |
| `Select` | name, items, placeholder?, rules?, value? `$`, size? | Full | Skips empty values and falls back to the value for a missing label. |
| `SelectItem` | value, label | Full | |
| `DatePicker` | name, mode?, rules?, value? `$` | Partial | Single and range modes validate typed dates, including leap days, and order reversed ranges. Values are ISO text where React uses `Date` objects. |
| `Slider` | name, variant, min, max, step?, defaultValue?, label?, rules?, value? `$` | Partial | A pair of values produces two native sliders instead of one track with two handles. See the shared field notes. |
| `CheckBoxGroup` | name, items, rules?, value? `$` | Full | Absent items use `defaultChecked` without writing back into the binding. |
| `CheckBoxItem` | label, description, name, defaultChecked? | Full | |
| `RadioGroup` | name, items, defaultValue?, rules?, value? `$` | Full | A reset displays the default again. |
| `RadioItem` | label, description, value | Full | |
| `SwitchGroup` | name, items, variant?, value? `$` | Full | As with `CheckBoxGroup`, an edit writes the complete set of toggles. |
| `SwitchItem` | label?, description?, name, defaultChecked? | Full | |
| `Chips` | name, type, items, rules?, defaultValue? | Full | Single and multiple choices preserve cleared selections. |
| `ChipItem` | value, label, icon?, disabled? | Full | |
| `OptionCards` | name, type, items, rules?, defaultValue? | Full | Single and multiple selections respect disabled items and defaults. Rows follow React UI: up to three cards per row without a lone last card, two columns under 768 px and one under 480 px, with equal widths and heights in a row. |
| `OptionCard` | value, title, subtitle?, topContent?, disabled? | Full | Icon in a small tile or a 72 px image on top, then the title and a muted subtitle as inline markdown, aligned to the start. Disabled cards are dimmed. |

Shared field notes:

* Literal values seed fields at completion. User edits take priority over later defaults.
* If a bound value is null, the form displays and submits the default without writing to the variable. A user edit writes the binding.
* Text fields validate on blur. Choice fields validate on change. A primary submit checks the form.
* Fields lock while streaming, except the date picker, matching the reference. The renderer preserves edits when more content arrives.

### Buttons

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Button` | label, action?, variant?, type?, size? | Full | Off while streaming, as in React. |
| `Buttons` | buttons, direction? | Full | |
| `IconButton` | name, icon, action?, variant?, size?, shape? | Full | Square or circular. Sends form values without validating them. |

### Cards

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Text` | variant, value, subtext?, subtextVariant, size | Full | Unsigned metrics stay neutral. |
| `BoldText` | variant, value, subtext?, subtextVariant, size | Full | |
| `IconText` | icon, iconVariant, iconSize, title, subtitle?, bold, layout | Full | `iconSize` works here, while React ignores it. |
| `ImageText` | src, alt?, title, subtitle?, bold, layout, imageSize? | Full | `imageSize` is kept between 16 and 160. |
| `ImageTextLarge` | src, alt?, title, subtitle?, bold | Full | `bold` has no effect in either. |
| `MetricIndicatorInline` | value, subtext?, trend? | Full | |
| `MetricIndicatorWithStrikethrough` | value, subtext?, previousValue?, trend? | Full | |
| `SnippetCardBlock` | items, layout, responsive, action?, gap? | Full | Grid only, as in React. A clickable snippet without a value shows a chevron. |
| `SnippetCardItem` | id?, lhs, rhs? | Full | |
| `OverviewCardBlock` | items, layout, responsive, action?, gap? | Full | See the shared card notes. |
| `OverviewCardItem` | id?, top, bottom? | Full | |
| `ContextCardBlock` | items, layout, responsive, action?, gap? | Full | Links act independently of the surrounding card. |
| `ContextCardItem` | id?, title, body?, bgColor?, bgImageSrc?, bgImageAlt? | Full | `gray` uses the theme's inset card color. |
| `CompositeCardBlock` | items, layout, responsive, action?, gap? | Full | See the shared card notes. |
| `CompositeCardItem` | id?, header?, body, footer? `{price, button}` | Full | Compact text, charts, lists, tags and buttons leave the shared source elements unchanged. |
| `VisualCardBlock` | items, layout, responsive, action?, gap? | Full | See the shared card notes. |
| `VisualCardItem` | body, id?, bgImageSrc?, tag?, bgImageAlt? | Full | |

Shared card notes:

* Responsive grids fit up to three columns for overview, context and visual cards. Gaps accept numbers, pixels or theme tokens.
* `@ToAssistant` keeps the original context and adds the selected item details. These vary by card and include labels, metrics, images or footer values.
* A card accepts keyboard activation after streaming. A pointer press must end on the same card. Releasing outside cancels it.
* Nested panels, images, tags and plain text pass clicks to the card. A Markdown link or footer button runs only its own action.

### Remaining differences

These eight partial components are usable. The remaining work has different priorities:

* **Rules on ranges:** `min` and `max` read a range the way lang-core does, with JavaScript's parseFloat, so they check its first value.
* **Keep native for now:** `DatePicker` sends calendar dates as ISO strings, which serialize without a timezone conversion. `Slider` uses two keyboard accessible controls for ranges. Neither blocks a form submission.
* **Keep explicit platform limits:** `Separator` cannot convey a decorative screen reader role on Godot 4.3. `Stack` and `Card` distribute space but cannot align arbitrary controls on a shared text baseline. Replacing the native layout system for that edge case would affect every streamed answer.
* **Prioritize if models send rich documents:** `TextContent` and `MarkDownRenderer` share a Markdown subset. `CodeBlock` has one general highlighter. These gaps matter more for tutorials and technical answers than for the shop or dashboard. Test richer formatting against actual outputs before expanding the parser.

## Language

### Syntax

| Feature | Status | Notes |
| --- | --- | --- |
| Text, number, boolean, null, array and object literals | Full | |
| Component calls with arguments by position | Full | |
| References, including ones used before they are defined | Full | |
| `$variable` declarations, and automatic ones for undeclared names | Full | |
| `Query` and `Mutation` statements | Full | Parsing only. Runtime notes are below. |
| `+ - * / %`, `== != > < >= <=`, `&& \|\| !`, ternary | Full | Dividing by zero gives 0, as in lang core. |
| Member access, index access, and plucking a field from a list | Full | |
| Comments, code fences and half finished input | Full | |
| Fallback when there is no `root` statement | Full | |
| `root` as an expression, such as `root = $x ? Card(...) : Card(...)` | Full | Recomputed on state changes. A root must resolve to a component. |
| Validation errors | Partial | The same error codes are returned. Hints are not added. |

The fixture suite compares both a fresh parse and the incremental stream with lang core. It includes forward references, unfinished strings, inconsistent input, fenced programs and root fallback. It is not exhaustive. Deep expressions have a nesting limit to protect the game loop.

### Builtin functions

| Function | Status |
| --- | --- |
| `@Count` `@First` `@Last` `@Sum` `@Avg` `@Min` `@Max` `@Filter` `@Round` `@Abs` `@Floor` `@Ceil` `@Each` | Full |
| `@Sort` | Partial. Numeric values sort numerically. Text uses Godot string comparison, not the browser locale. |
| Custom functions | Full. `register_function` adds a schema, prompt signature and handler. |

### Actions

| Step | Status | Notes |
| --- | --- | --- |
| `Action([...])` | Full | Steps run in order. |
| `@ToAssistant` | Full | Includes the optional context. |
| `@OpenUrl` | Full | |
| `@Set` | Full | |
| `@Reset` | Full | Takes several variables. |
| `@Run` with a query | Full | |
| `@Run` with a mutation | Full | A failed mutation stops the steps after it. |
| Custom actions | Full | `register_action` adds the signature. The renderer emits the action name and validated params. |
| Older action objects `{type, params, url}` | Missing | The button label is sent as a message instead. |

The event differs too. Godot sends `formState` as `{field: value}`. Lang core sends `{formName: {field: {value, componentType}}}`.

### Queries and mutations

| Feature | Status | Notes |
| --- | --- | --- |
| Tool, arguments, defaults and refresh seconds | Full | Changing the refresh interval updates the timer without changing the arguments. |
| Waiting for the stream | Full | Defaults can render early. Calls wait for completion and a closed program. |
| Queries that use another query | Full | Wait for successful dependencies, including forward references. Cycles report `query-cycle`. |
| Loading state | Full | `get_query_status(id)` exposes query status. Mutation references have `status`, `data` and `error`. |
| Errors | Full | A result with a non null `error` fails the request. Dependent queries wait. |
| Asynchronous tools | Full | Tests cover immediate results, returned signals, handlers that use `await`, failed mutations and replies from a cleared turn. |
| MCP clients | Missing | The host supplies the tool handlers. |

### Bindings and form rules

| Feature | Status | Notes |
| --- | --- | --- |
| `$variable` in a `$` prop | Full | Reads and writes. |
| Binding that changes the value, such as `$x = "Hi " + $value` | Full | The write expression sees the incoming value. |
| `required`, `email`, `minLength`, `maxLength` | Full | |
| `numeric`, `min`, `max` | Partial | The whole text must be a number. React accepts "12abc". |
| `url` | Partial | Uses a regex, not the browser URL parser. |
| `pattern` | Partial | Uses Godot's regex engine, so some JavaScript patterns may act differently. |

### Prompts and messages

| Feature | Status | Notes |
| --- | --- | --- |
| Prompt generator | Full | CI compares default, plain, tools, bindings, `editMode` and `inlineMode` prompts. Generating an edit prompt does not apply a patch. |
| Message sections: content, context, attributes and end | Full | See `OpenUIMessage`. `OpenUIRenderer.set_text` expects program text with these markers already removed. |
| OpenUI Cloud script bundles | Missing | |
| `mergeStatements`, used to apply edit mode patches | Missing | |
| Turning JSON back into OpenUI Lang | Missing | |
| Extending or checking a library | Partial | Duplicate a library and register components, functions or actions. No equivalent full library checker. |

## Live models

The bundled programs are replay examples. CI proves that the web export handles a delayed stream, not that a particular model always produces valid OpenUI. No new provider recordings are claimed here.

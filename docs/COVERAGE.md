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

All 82 components are registered. This review rates 52 full and 30 partial. There are 71 Godot builders. The other 11 components only carry data for a parent: `Col`, `Series`, `Slice`, `ScatterSeries`, `Point`, `SelectItem`, `CheckBoxItem`, `RadioItem`, `SwitchItem`, `ChipItem` and `OptionCard`.

In the prop lists `?` means optional and `$` means the prop can bind to a `$variable`. CI checks both markers against the exported library.

## Components

### Layout

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Stack` | children, direction?, gap?, align?, justify?, wrap? | Partial | All props are read. `justify` values `between`, `around` and `evenly` are approximated with size flags. `align` value `baseline` acts as center. Children of a row that are not compact share the width equally. |
| `Card` | children, variant?, direction?, gap?, align?, justify?, wrap? | Partial | Same layout notes as `Stack`. |
| `Tabs` | items | Full | Follows incoming content until the user picks a tab. |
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
| `Image` | alt, src? | Partial | Loads http and https PNG, JPEG, WebP, BMP and SVG. Uses a fixed height and not React's 3:2 ratio. |
| `ImageBlock` | src, alt? | Partial | Same formats and a fixed height. |
| `ImageGallery` | images `{src, alt, details}` | Partial | All fields are read. Shows every thumbnail at one size. React shows five with a Show All button and lets you move between photos in the popup. |
| `CodeBlock` | language, codeString | Partial | Has a copy button. `language` is a caption. One general highlighter serves every language. |
| `Icon` | name, category? | Full | An unknown name shows a dot. |
| `Tag` | text, icon?, size?, variant? | Full | |
| `TagBlock` | tags, size? | Full | |
| `Label` | text | Full | |
| `EntityList` | rows `{left, right, rightVariant}`, size, header?, footer? | Full | |
| `ListBlock` | items, variant?, size? | Full | In image mode, an item without an image shows its number. |
| `ListItem` | title, subtitle?, image?, actionLabel?, action? | Full | Only actionable rows show the action label. |

Markdown supports headings, bold, italic, strike, inline code, explicit http and https links, lists, quotes, fenced code, rules and simple pipe tables. Task markers are text. Missing: images, math, emoji codes, bare links and highlighting inside fenced code.

### Tables and charts

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Table` | columns | Full | Pages of ten rows. Cells accept text, a component or a list of components. |
| `Col` | label, data, type? | Full | `number` aligns right, which React does not do. `action` has no effect in either. |
| `EditableTable` | name, columns `{type, key, header, width, options}`, data `{id, values}` | Partial | Text, number and select edits survive appended rows. Edits follow cell positions, not reordered row ids. Dates and links use text boxes. Read edits with `get_form_values()` or submit a `Form`. There is no standalone save or reset bar. |
| `BarChart` | labels, series, variant?, xLabel?, yLabel?, height? | Full | Grouped or stacked, including negative values. |
| `LineChart` | labels, series, variant?, xLabel?, yLabel?, height? | Full | Straight, natural or step curves. |
| `AreaChart` | labels, series, variant?, xLabel?, yLabel?, height? | Full | Missing observations break the filled area. |
| `HorizontalBarChart` | labels, series, variant?, xLabel?, yLabel? | Full | Category names and axis titles have separate space. |
| `RadarChart` | labels, series | Partial | No tooltip. Draws nothing with fewer than three labels. See the shared chart notes. |
| `Series` | category, values | Partial | Missing samples leave gaps on line and area charts. Radar still treats them as zero. |
| `PieChart` | labels, values, variant?, appearance? | Full | |
| `RadialChart` | labels, values | Full | |
| `SingleStackedBarChart` | labels, values | Full | |
| `Slice` | category, value | Full | Dynamic slices can supply both labels and values. |
| `ScatterChart` | datasets, xLabel?, yLabel? | Partial | No tooltip. The axes always include zero. |
| `ScatterSeries` | name, points | Full | |
| `Point` | x, y, z? | Partial | Numeric text from state is converted. `z` sets the dot size and assumes a range of 0 to 100. |

Shared chart notes, for the five charts that take `series`:

* Bar, line and area tooltips distinguish `null` from zero.
* Charts accept `Series("Sales", orders.sales)` or query rows such as `AreaChart(report.columns, report.results)`. For `["Day", "Sales"]` and `[["Mon", 12], ["Tue", null]]`, the first column supplies the labels and Tuesday has no observation.
* Legends include named single series. Long legends fit as many rows as the chart height allows.

### Forms

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Form` | name, buttons, fields | Full | |
| `FormControl` | label, input, hint? | Full | Marks required fields and replaces the hint with any error. |
| `Input` | name, placeholder?, type?, rules?, value? `$` | Partial | `type` hides passwords and picks the mobile keyboard. It does not limit what can be typed. See the shared field notes. |
| `TextArea` | name, placeholder?, rows?, rules?, value? `$` | Partial | See the shared field notes. |
| `Select` | name, items, placeholder?, rules?, value? `$`, size? | Partial | See the shared field notes. |
| `SelectItem` | value, label | Full | |
| `DatePicker` | name, mode?, rules?, value? `$` | Partial | Single and range modes work through text boxes with a popup calendar each. Values are ISO text where React uses `Date` objects. Typed text is not checked. See the shared field notes. |
| `Slider` | name, variant, min, max, step?, defaultValue?, label?, rules?, value? `$` | Partial | A pair of values produces two native sliders instead of one track with two handles. See the shared field notes. |
| `CheckBoxGroup` | name, items, rules?, value? `$` | Partial | Bound maps use `defaultChecked` for absent items. See the shared field notes. |
| `CheckBoxItem` | label, description, name, defaultChecked? | Full | |
| `RadioGroup` | name, items, defaultValue?, rules?, value? `$` | Partial | See the shared field notes. |
| `RadioItem` | label, description, value | Full | |
| `SwitchGroup` | name, items, variant?, value? `$` | Partial | Same notes as `CheckBoxGroup`. |
| `SwitchItem` | label?, description?, name, defaultChecked? | Full | |
| `Chips` | name, type, items, rules?, defaultValue? | Partial | Single and multiple work. See the shared field notes. |
| `ChipItem` | value, label, icon?, disabled? | Full | |
| `OptionCards` | name, type, items, rules?, defaultValue? | Partial | Single and multiple work. See the shared field notes. |
| `OptionCard` | value, title, subtitle?, topContent?, disabled? | Full | |

Shared field notes:

* Literal values seed fields at completion. User edits take priority over later defaults.
* If a bound value is null, Godot writes its field default to state on completion. React only displays it.
* Text fields validate on blur. Choice fields validate on change. A primary submit checks the form.
* Fields stay editable during streaming. React disables them. This is a deliberate difference.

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
| `SnippetCardBlock` | items, layout, responsive, action?, gap? | Partial | Grid only, as in React. See the shared card notes. |
| `SnippetCardItem` | id?, lhs, rhs? | Full | |
| `OverviewCardBlock` | items, layout, responsive, action?, gap? | Partial | See the shared card notes. |
| `OverviewCardItem` | id?, top, bottom? | Full | |
| `ContextCardBlock` | items, layout, responsive, action?, gap? | Partial | See the shared card notes. |
| `ContextCardItem` | id?, title, body?, bgColor?, bgImageSrc?, bgImageAlt? | Full | `gray` uses the theme's inset card color. |
| `CompositeCardBlock` | items, layout, responsive, action?, gap? | Partial | See the shared card notes. |
| `CompositeCardItem` | id?, header?, body, footer? `{price, button}` | Partial | All props work. React also shrinks text, charts and lists inside the card. Godot does not. |
| `VisualCardBlock` | items, layout, responsive, action?, gap? | Partial | See the shared card notes. |
| `VisualCardItem` | body, id?, bgImageSrc?, tag?, bgImageAlt? | Full | |

Shared card notes:

* Responsive grids fit up to three columns for overview, context and visual cards. Gaps accept numbers, pixels or theme tokens.
* `@ToAssistant` keeps the original context and adds the selected item details. These vary by card and include labels, metrics, images or footer values.
* Cards accept keyboard activation after streaming. A mouse press activates the card immediately rather than waiting for release. A footer button runs its own action.
* Nested visual panels, images and tags pass clicks to the card. If a context card body contains a Markdown link, the entire text area keeps its clicks so the link cannot also activate the card.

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

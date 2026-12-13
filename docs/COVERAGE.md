# OpenUI coverage

This page says what the Godot renderer does with each part of OpenUI, and where it falls short.

It compares the code in `addons/openui` at commit `98886e3` with `@openuidev/react-ui` 0.20.3 and `@openuidev/lang-core` 1.3.0. Both were the latest npm releases on 12 December 2026.

**How it was checked.** By reading both codebases side by side. Nothing was run for this audit, so treat each row as a reading of the code and not as a test result. Points that need a run to settle are marked *unverified*.

| Word | Meaning |
| --- | --- |
| Full | Every prop is read and has the expected effect. Small visual differences are fine. |
| Partial | The component renders, but a prop or behaviour listed in the row is missing or different. |
| Missing | There is no support. |

All 82 components in the library are registered. 71 have a Godot builder. The other 11 only carry data for a parent and never render alone: `Col`, `Series`, `Slice`, `ScatterSeries`, `Point`, `SelectItem`, `CheckBoxItem`, `RadioItem`, `SwitchItem`, `ChipItem` and `OptionCard`.

In the prop lists `?` means optional and `$` means the prop can bind to a `$variable`.

## Components

### Layout

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Stack` | children, direction?, gap?, align?, justify?, wrap? | Partial | All props are read. `justify` values `between`, `around` and `evenly` are approximated with size flags. `align` value `baseline` acts as center. Children of a row that are not compact share the width equally. |
| `Card` | children, variant?, direction?, gap?, align?, justify?, wrap? | Partial | Same layout notes as `Stack`. |
| `Tabs` | items | Partial | Does not follow the tab that is being streamed. |
| `TabItem` | value, trigger, content | Full | |
| `Accordion` | items | Partial | Several sections can be open at once. React keeps one open and follows the newest while streaming. |
| `AccordionItem` | value, trigger, content | Full | |
| `Steps` | items | Full | |
| `StepsItem` | title, details | Partial | Links in `details` show but cannot be clicked. |
| `Carousel` | children, variant? | Partial | Scrolls, but has no previous and next buttons. |
| `Separator` | orientation?, decorative? | Partial | `decorative` is ignored. In React it only affects screen readers. |
| `Modal` | title, open? `$`, children, size? | Partial | Closes with Escape, an outside click or the X. Tall content does not scroll. A literal `true` for `open` opens it again on the next render. |

### Content

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `CardHeader` | title?, subtitle? | Full | |
| `InlineHeader` | heading, description? | Full | |
| `TextContent` | text, size? | Partial | All sizes work. Markdown is a subset, see below. |
| `MarkDownRenderer` | textMarkdown, variant? | Partial | All variants work. Markdown is a subset, see below. |
| `Callout` | variant, title, description, visible? `$` | Partial | Closes itself after three seconds through `visible`. If it is hidden and shown again within that time, the old timer keeps running. |
| `TextCallout` | variant?, title?, description? | Full | |
| `Image` | alt, src? | Partial | Loads http and https PNG, JPEG, WebP, BMP and SVG. Uses a fixed height and not React's 3:2 ratio. |
| `ImageBlock` | src, alt? | Partial | Same formats and a fixed height. |
| `ImageGallery` | images `{src, alt, details}` | Partial | All fields are read. Shows every thumbnail at one size. React shows five with a Show All button and lets you move between photos in the popup. |
| `CodeBlock` | language, codeString | Partial | `language` is only a caption. One general highlighter serves every language. No copy button. |
| `Icon` | name, category? | Full | An unknown name shows a dot. |
| `Tag` | text, icon?, size?, variant? | Full | |
| `TagBlock` | tags, size? | Full | |
| `Label` | text | Full | |
| `EntityList` | rows `{left, right, rightVariant}`, size, header?, footer? | Full | |
| `ListBlock` | items, variant?, size? | Full | In image mode, an item without an image shows its number. |
| `ListItem` | title, subtitle?, image?, actionLabel?, action? | Partial | `actionLabel` shows even without an action. A click sends `actionLabel` as the message where React sends `title`. |

Markdown that works: headings, bold, italic, strike, inline code, http and https links, lists, quotes, fenced code and rules. Missing: tables, task lists, images, math, emoji codes, bare links and highlighting inside fenced code.

### Tables and charts

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Table` | columns | Partial | Pages of ten rows work. A cell that holds an array of components shows text in their place (`TableBuilder._set_cell`). |
| `Col` | label, data, type? | Full | `number` aligns right, which React does not do. `action` has no effect in either. |
| `EditableTable` | name, columns `{type, key, header, width, options}`, data `{id, values}` | Partial | Text, number and select cells work. `date-single` and `url` are plain text boxes. There is no Save Changes or Reset bar, so outside a `Form` the UI never sends the edits. Rows are seeded again only when their count changes, so a last row can keep half streamed text. |
| `BarChart` | labels, series, variant?, xLabel?, yLabel?, height? | Partial | All props work. See the shared chart notes. |
| `LineChart` | labels, series, variant?, xLabel?, yLabel?, height? | Partial | All props work. See the shared chart notes. |
| `AreaChart` | labels, series, variant?, xLabel?, yLabel?, height? | Partial | All props work. See the shared chart notes. |
| `HorizontalBarChart` | labels, series, variant?, xLabel?, yLabel? | Partial | No tooltip. The y label can overlap the category names. See the shared chart notes. |
| `RadarChart` | labels, series | Partial | No tooltip. Draws nothing with fewer than three labels. See the shared chart notes. |
| `Series` | category, values | Partial | `null` is allowed by the schema but is drawn as zero. |
| `PieChart` | labels, values, variant?, appearance? | Full | |
| `RadialChart` | labels, values | Full | |
| `SingleStackedBarChart` | labels, values | Full | |
| `Slice` | category, value | Partial | A dynamic list of slices is read from `values`. React reads it from `labels`. |
| `ScatterChart` | datasets, xLabel?, yLabel? | Partial | No tooltip. The axes always include zero. |
| `ScatterSeries` | name, points | Full | |
| `Point` | x, y, z? | Partial | Numbers written as text are skipped. React converts them. `z` sets the dot size and assumes a range of 0 to 100. |

Shared chart notes, for the five charts that take `series`:

* A `null` value is drawn as zero. React leaves a gap and shows "No data".
* Rows straight from a query (`labels` as column names and `series` as rows) are not understood, so the chart is empty.
* The legend is hidden for a single series, except on the radar chart.

### Forms

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Form` | name, buttons, fields | Full | |
| `FormControl` | label, input, hint? | Partial | No required marker. The hint stays visible beside an error. |
| `Input` | name, placeholder?, type?, rules?, value? `$` | Partial | `type` hides passwords and picks the mobile keyboard. It does not limit what can be typed. See the shared field notes. |
| `TextArea` | name, placeholder?, rows?, rules?, value? `$` | Partial | See the shared field notes. |
| `Select` | name, items, placeholder?, rules?, value? `$`, size? | Partial | See the shared field notes. |
| `SelectItem` | value, label | Full | |
| `DatePicker` | name, mode?, rules?, value? `$` | Partial | Single and range modes work through text boxes with a popup calendar each. Values are ISO text where React uses `Date` objects. Typed text is not checked. See the shared field notes. |
| `Slider` | name, variant, min, max, step?, defaultValue?, label?, rules?, value? `$` | Partial | Range mode is picked only from `defaultValue`, not from a bound pair of numbers. Without a label, React shows the name and Godot shows none. See the shared field notes. |
| `CheckBoxGroup` | name, items, rules?, value? `$` | Partial | A bound map that lacks an item does not fall back to `defaultChecked`. See the shared field notes. |
| `CheckBoxItem` | label, description, name, defaultChecked? | Partial | `defaultChecked` can be missed for items that stream in late. |
| `RadioGroup` | name, items, defaultValue?, rules?, value? `$` | Partial | See the shared field notes. |
| `RadioItem` | label, description, value | Full | |
| `SwitchGroup` | name, items, variant?, value? `$` | Partial | Same notes as `CheckBoxGroup`. |
| `SwitchItem` | label?, description?, name, defaultChecked? | Partial | `defaultChecked` can be missed for items that stream in late. |
| `Chips` | name, type, items, rules?, defaultValue? | Partial | Single and multiple work. See the shared field notes. |
| `ChipItem` | value, label, icon?, disabled? | Full | |
| `OptionCards` | name, type, items, rules?, defaultValue? | Partial | Single and multiple work. See the shared field notes. |
| `OptionCard` | value, title, subtitle?, topContent?, disabled? | Full | |

Shared field notes:

* A literal `value` such as `"Ada"` is ignored. Only a `$variable` binding works (`OpenUIRenderContext.field_value`). React uses the literal as the starting value. This affects every field that lists `value`.
* Rules run only on submit. React also checks `Input` and `TextArea` on blur and the other fields on change.
* Fields stay editable while the response streams. React disables them.
* Defaults are stored while the response streams, so a half received default can stick. React waits for the end.

### Buttons

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Button` | label, action?, variant?, type?, size? | Full | Off while streaming, as in React. |
| `Buttons` | buttons, direction? | Full | |
| `IconButton` | name, icon, action?, variant?, size?, shape? | Partial | `shape` is ignored. A click does not send the form values. |

### Cards

| Component | Props | Status | What differs |
| --- | --- | --- | --- |
| `Text` | variant, value, subtext?, subtextVariant, size | Partial | All props are read. A metric with no plus or minus sign is coloured as positive. React keeps it neutral. |
| `BoldText` | variant, value, subtext?, subtextVariant, size | Partial | Same note as `Text`. |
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
| `ContextCardItem` | id?, title, body?, bgColor?, bgImageSrc?, bgImageAlt? | Partial | `bgColor` is ignored. |
| `CompositeCardBlock` | items, layout, responsive, action?, gap? | Partial | See the shared card notes. |
| `CompositeCardItem` | id?, header?, body, footer? `{price, button}` | Partial | All props work. React also shrinks text, charts and lists inside the card. Godot does not. |
| `VisualCardBlock` | items, layout, responsive, action?, gap? | Partial | See the shared card notes. |
| `VisualCardItem` | body, id?, bgImageSrc?, tag?, bgImageAlt? | Full | |

Shared card notes:

* A grid has at most two columns. React allows three for `OverviewCardBlock`, `ContextCardBlock` and `VisualCardBlock`.
* `gap` takes a number or a theme token. CSS text such as `"16px"` is not read.
* A click sends only the item index, id and title. React adds the rest of the item, such as its value, tag, image or footer, plus the form name.
* Cards can be clicked while the response streams, and cannot be activated from the keyboard.
* Clicks on nested panels, images or rich text may not reach the card. *Unverified.*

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
| `root` as an expression, such as `root = $x ? Card(...) : Card(...)` | Missing | The parser returns `rootExpression` but `OpenUIRenderer.render_now` never reads it, so nothing shows. The same expression inside a `Stack` works. |
| Validation errors | Partial | The same error codes are returned. Hints are not added. |

The tests compare the parse and stream output for every prefix of the fixture programs with lang core. This audit did not run them.

### Builtin functions

| Function | Status |
| --- | --- |
| `@Count` `@First` `@Last` `@Sum` `@Avg` `@Min` `@Max` `@Filter` `@Round` `@Abs` `@Floor` `@Ceil` `@Each` | Full |
| `@Sort` | Partial. Text sorts in natural order, so "item2" comes before "item10". Lang core uses `localeCompare`, which puts "item10" first. |
| Custom functions | Missing. `OpenUILibrary` has no way to register one. |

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
| Custom actions | Missing | The library cannot register them, so a call gives an empty plan. |
| Older action objects `{type, params, url}` | Missing | The button label is sent as a message instead. |

The event differs too. Godot sends `formState` as `{field: value}`. Lang core sends `{formName: {field: {value, componentType}}}`.

### Queries and mutations

| Feature | Status | Notes |
| --- | --- | --- |
| Tool, arguments, defaults and refresh seconds | Partial | A change to the refresh time alone is not picked up. |
| Waiting for the stream | Partial | A query runs while the response is still streaming, so a tool can be called with half typed arguments. Only queries that depend on another query wait. React waits for the end. |
| Queries that use another query | Partial | They wait for the stream to end, not for the other query to finish. |
| Loading state | Missing for queries | Mutations have `status`. |
| Errors | Partial | Mutations report `error`. A query that returns `{error: ...}` stores it as its data. |
| Tool handlers that use `await` | *Unverified* | `OpenUIQueryManager` waits only when the handler returns a `Signal`. A plain coroutine may not be awaited. |
| MCP clients | Missing | The host supplies one tool handler. |

### Bindings and form rules

| Feature | Status | Notes |
| --- | --- | --- |
| `$variable` in a `$` prop | Full | Reads and writes. |
| Binding that changes the value, such as `$x = expr($value)` | Missing | The raw value is stored and the expression is skipped. |
| `required`, `email`, `minLength`, `maxLength` | Full | |
| `numeric`, `min`, `max` | Partial | The whole text must be a number. React accepts "12abc". |
| `url` | Partial | Uses a regex, not the browser URL parser. |
| `pattern` | Partial | Uses Godot's regex engine, so some JavaScript patterns may act differently. |

### Prompts and messages

| Feature | Status | Notes |
| --- | --- | --- |
| Prompt generator | Partial | The default, plain, tools and bindings prompts have snapshots. `editMode` and `inlineMode` exist but have none. |
| Message sections: content, context, attributes and end | Full | See `OpenUIMessage`. `OpenUIRenderer.set_text` expects program text with these markers already removed. |
| OpenUI Cloud script bundles | Missing | |
| `mergeStatements`, used to apply edit mode patches | Missing | |
| Turning JSON back into OpenUI Lang | Missing | |
| Extending or checking a library | Missing | |

## Biggest gaps

In the order they are most likely to be noticed:

1. `root` as an expression renders nothing.
2. Queries run while streaming, and their loading and error states are not exposed.
3. A literal `value` on a form field is ignored.
4. Defaults and the last `EditableTable` row can keep half streamed values.
5. `EditableTable` has no way to save outside a `Form`.
6. Charts draw `null` as zero and do not accept query rows.
7. `Table` cells with an array of components show text.
8. Custom functions, custom actions, older action objects and bindings with `$value` are missing.
9. `shape` on `IconButton` and `bgColor` on `ContextCardItem` are ignored.
10. Card clicks carry less context than in React.
11. Markdown has no tables, images or math.

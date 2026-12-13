class_name OpenUIDefaultBuilders
extends RefCounted
## Registers the native Godot builder for every component of the OpenUI
## default library. Data-only components (Series, Col, SelectItem, ...) have
## no builder of their own: their parent reads them.

const L := preload("../components/openui_layout_components.gd")
const C := preload("../components/openui_content_components.gd")
const D := preload("../components/openui_data_components.gd")
const F := preload("../components/openui_form_components.gd")
const K := preload("../components/openui_card_components.gd")


static func register_all(lib: OpenUILibrary) -> void:
	var b := {
		# Layout
		"Stack": L.StackBuilder.new(),
		"Card": L.CardBuilder.new(),
		"Tabs": L.TabsBuilder.new(),
		"TabItem": L.TabItemBuilder.new(),
		"Accordion": L.AccordionBuilder.new(),
		"AccordionItem": L.AccordionItemBuilder.new(),
		"Steps": L.StepsBuilder.new(),
		"StepsItem": L.StepsItemBuilder.new(),
		"Carousel": L.CarouselBuilder.new(),
		"Separator": L.SeparatorBuilder.new(),
		"Modal": L.ModalBuilder.new(),
		# Content
		"CardHeader": C.CardHeaderBuilder.new(),
		"TextContent": C.TextContentBuilder.new(),
		"MarkDownRenderer": C.MarkDownRendererBuilder.new(),
		"Callout": C.CalloutBuilder.new(false),
		"TextCallout": C.CalloutBuilder.new(true),
		"Image": C.ImageBuilder.new(200.0),
		"ImageBlock": C.ImageBuilder.new(240.0),
		"ImageGallery": C.ImageGalleryBuilder.new(),
		"CodeBlock": C.CodeBlockBuilder.new(),
		"InlineHeader": C.InlineHeaderBuilder.new(),
		"TagBlock": C.TagBlockBuilder.new(),
		"Tag": C.TagBuilder.new(),
		"Icon": C.IconBuilder.new(),
		"EntityList": C.EntityListBuilder.new(),
		"ListBlock": C.ListBlockBuilder.new(),
		"ListItem": C.ListItemBuilder.new(),
		"Label": C.LabelBuilder.new(),
		# Tables and charts
		"Table": D.TableBuilder.new(),
		"EditableTable": D.EditableTableBuilder.new(),
		"BarChart": D.ChartBuilder.new(OpenUIChart.Kind.BAR),
		"LineChart": D.ChartBuilder.new(OpenUIChart.Kind.LINE),
		"AreaChart": D.ChartBuilder.new(OpenUIChart.Kind.AREA),
		"RadarChart": D.ChartBuilder.new(OpenUIChart.Kind.RADAR),
		"HorizontalBarChart": D.ChartBuilder.new(OpenUIChart.Kind.HORIZONTAL_BAR),
		"PieChart": D.ChartBuilder.new(OpenUIChart.Kind.PIE),
		"RadialChart": D.ChartBuilder.new(OpenUIChart.Kind.RADIAL),
		"SingleStackedBarChart": D.ChartBuilder.new(OpenUIChart.Kind.STACKED_BAR),
		"ScatterChart": D.ChartBuilder.new(OpenUIChart.Kind.SCATTER),
		# Forms and buttons
		"Form": F.FormBuilder.new(),
		"FormControl": F.FormControlBuilder.new(),
		"Input": F.InputBuilder.new(),
		"TextArea": F.TextAreaBuilder.new(),
		"Select": F.SelectBuilder.new(),
		"DatePicker": F.DatePickerBuilder.new(),
		"Slider": F.SliderBuilder.new(),
		"CheckBoxGroup": F.ToggleGroupBuilder.new(false),
		"SwitchGroup": F.ToggleGroupBuilder.new(true),
		"RadioGroup": F.RadioGroupBuilder.new(),
		"Chips": F.ChoiceBuilder.new(false),
		"OptionCards": F.ChoiceBuilder.new(true),
		"Button": F.ButtonBuilder.new(),
		"Buttons": F.ButtonsBuilder.new(),
		"IconButton": F.IconButtonBuilder.new(),
		# Cards
		"Text": K.TextBuilder.new(false),
		"BoldText": K.TextBuilder.new(true),
		"IconText": K.IconTextBuilder.new(),
		"ImageText": K.ImageTextBuilder.new(),
		"ImageTextLarge": K.ImageTextLargeBuilder.new(),
		"MetricIndicatorInline": K.MetricBuilder.new(false),
		"MetricIndicatorWithStrikethrough": K.MetricBuilder.new(true),
		"SnippetCardBlock": K.CardBlockBuilder.new(2),
		"SnippetCardItem": K.SnippetCardItemBuilder.new(),
		"OverviewCardBlock": K.CardBlockBuilder.new(3),
		"OverviewCardItem": K.OverviewCardItemBuilder.new(),
		"ContextCardBlock": K.CardBlockBuilder.new(3),
		"ContextCardItem": K.ContextCardItemBuilder.new(),
		"CompositeCardBlock": K.CardBlockBuilder.new(2),
		"CompositeCardItem": K.CompositeCardItemBuilder.new(),
		"VisualCardBlock": K.CardBlockBuilder.new(3),
		"VisualCardItem": K.VisualCardItemBuilder.new(),
	}
	for type_name in b:
		if lib.has_component(type_name):
			lib.set_builder(type_name, b[type_name])


## Components that only carry data for their parent.
const DATA_ONLY := ["Col", "Series", "Slice", "ScatterSeries", "Point", "SelectItem", "CheckBoxItem",
	"RadioItem", "SwitchItem", "ChipItem", "OptionCard"]

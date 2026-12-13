extends RefCounted
## Parity regression tests for RadarChart, Series, ScatterChart and Point.
## Exercises missing observations, single and two axis radar charts, radar and
## scatter tooltips, data driven scatter domains and bubble sizing, streaming
## control identity, animation triggers and finite safety.

var t: Object
var tree: SceneTree


func run(runner: Object) -> void:
	t = runner
	tree = runner as SceneTree
	OpenUIRemoteImage.allow_network = false
	await _test_series_missing_values()
	await _test_radar_axes_and_tooltips()
	await _test_scatter_domains_and_tooltips()
	await _test_scatter_bubble_sizing()
	await _test_streaming_identity_animation_and_finite_safety()


func _renderer(animate: bool = false) -> OpenUIRenderer:
	var r := OpenUIRenderer.new()
	r.size = Vector2(420, 260)
	r.animate_appear = animate
	r.open_urls = false
	tree.root.add_child(r)
	return r


func _done(r: OpenUIRenderer) -> void:
	tree.root.remove_child(r)
	r.free()


func _find_chart(node: Node) -> OpenUIChart:
	for control in node.find_children("*", "Control", true, false):
		if control is OpenUIChart:
			return control as OpenUIChart
	return null


func _test_series_missing_values() -> void:
	# Exact parity with React radarPresentRuns cases.
	t.check(OpenUIChart.radar_present_runs([true, true, true, true]) == null,
			"radar_present_runs returns null when all axes are present")
	t.check(OpenUIChart.radar_present_runs([true, false, true, true]) == [[2, 3, 0]],
			"radar_present_runs wraps a single gap cleanly across index 0",
			str(OpenUIChart.radar_present_runs([true, false, true, true])))
	t.check(OpenUIChart.radar_present_runs([true, false, true, true, false, true]) == [[2, 3], [5, 0]],
			"radar_present_runs splits two gaps around the circle",
			str(OpenUIChart.radar_present_runs([true, false, true, true, false, true])))
	t.check(OpenUIChart.radar_present_runs([false, true, false, true, true]) == [[1], [3, 4]],
			"radar_present_runs keeps a lone axis as a single item run",
			str(OpenUIChart.radar_present_runs([false, true, false, true, true])))
	t.check(OpenUIChart.radar_present_runs([false, false, false]) == [],
			"radar_present_runs returns empty when no axes are present")

	# LineChart missing observations: null, blank text, non numeric text and short arrays.
	var r := _renderer()
	r.set_text('$vals = [10, null, "n/a", 0]\nroot = LineChart(["A", "B", "C", "D", "E"], [Series("Sales", $vals)])', true)
	r.render_now()
	await tree.process_frame
	var chart := _find_chart(r)
	t.check(chart != null, "LineChart mounts with mixed missing values")
	if chart != null:
		chart.size = Vector2(420, 260)
		var slot := (420.0 - 60.0) / 5.0
		var tip_a := chart.get_tooltip(Vector2(44.0 + slot * 0.5, 120.0))
		var tip_b := chart.get_tooltip(Vector2(44.0 + slot * 1.5, 120.0))
		var tip_c := chart.get_tooltip(Vector2(44.0 + slot * 2.5, 120.0))
		var tip_d := chart.get_tooltip(Vector2(44.0 + slot * 3.5, 120.0))
		var tip_e := chart.get_tooltip(Vector2(44.0 + slot * 4.5, 120.0))
		t.check(tip_a.contains("Sales: 10"), "LineChart numeric sample displays value", tip_a)
		t.check(tip_b.contains("Sales: No data"), "LineChart null sample displays No data", tip_b)
		t.check(tip_c.contains("Sales: No data"), "LineChart non numeric sample displays No data", tip_c)
		t.check(tip_d.contains("Sales: 0"), "LineChart real zero stays 0", tip_d)
		t.check(tip_e.contains("Sales: No data"), "LineChart short series tail displays No data", tip_e)

	# BarChart and HorizontalBarChart missing samples distinguish No data from 0.
	r.set_text('root = BarChart(["Jan", "Feb", "Mar"], [Series("Rev", [null, 0, 25])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		chart.size = Vector2(420, 260)
		var bslot := (420.0 - 60.0) / 3.0
		t.check(chart.get_tooltip(Vector2(44.0 + bslot * 0.5, 120.0)).contains("Rev: No data"),
				"BarChart null displays No data")
		t.check(chart.get_tooltip(Vector2(44.0 + bslot * 1.5, 120.0)).contains("Rev: 0"),
				"BarChart zero stays 0")

	# RadarChart with query rows preserves null gaps and real zero.
	r.tool_handler = func(_tool: String, _args: Dictionary) -> Dictionary:
		return {
			"columns": ["Metric", "Hero", "Rival"],
			"results": [["Speed", 90, 70], ["Power", null, 0], ["Defense", 60, ""], ["Magic", 40, 80]],
		}
	r.set_text('stats = Query("stats", {}, {columns: ["Metric", "Hero"], results: [["Speed", 10]]})\nroot = RadarChart(stats.columns, stats.results)', true)
	r.render_now()
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	t.check(chart != null and chart.labels == PackedStringArray(["Speed", "Power", "Defense", "Magic"]),
			"RadarChart accepts query rows with missing cells")
	if chart != null:
		chart.size = Vector2(420, 260)
		var right_tip := chart.get_tooltip(Vector2(265.0, 137.0))
		var bottom_tip := chart.get_tooltip(Vector2(210.0, 194.0))
		t.check(right_tip.contains("Power") and right_tip.contains("Hero: No data") and right_tip.contains("Rival: 0"),
				"RadarChart query tooltip distinguishes null from zero", right_tip)
		t.check(bottom_tip.contains("Defense") and bottom_tip.contains("Rival: No data"),
				"RadarChart query tooltip treats blank string as No data", bottom_tip)
	_done(r)


func _test_radar_axes_and_tooltips() -> void:
	# Single axis RadarChart renders safely and resolves tooltip on spoke and center.
	var r := _renderer()
	r.set_text('root = RadarChart(["Speed"], [Series("Hero", [80])])', true)
	r.render_now()
	await tree.process_frame
	var chart := _find_chart(r)
	t.check(chart != null and chart.labels.size() == 1, "single axis RadarChart mounts")
	if chart != null:
		chart.size = Vector2(420, 260)
		var top_tip := chart.get_tooltip(Vector2(210.0, 94.0))
		var center_tip := chart.get_tooltip(Vector2(210.0, 144.0))
		var outside_tip := chart.get_tooltip(Vector2(10.0, 144.0))
		t.check(top_tip.contains("Speed") and top_tip.contains("Hero: 80"),
				"single axis RadarChart tooltip shows axis and value", top_tip)
		t.check(center_tip.contains("Speed") and center_tip.contains("Hero: 80"),
				"single axis RadarChart center tooltip resolves safely", center_tip)
		t.check(outside_tip == "", "single axis RadarChart returns empty tooltip outside chart", outside_tip)
		if chart.get_theme_default_font() != null:
			t.check(chart.get_tooltip(Vector2(210.0, 8.0)) == "",
					"single axis RadarChart returns empty tooltip in legend")

	# Two axis RadarChart renders safely and maps top and bottom spokes cleanly.
	r.set_text('root = RadarChart(["Offense", "Defense"], [Series("Hero", [75, 40]), Series("Boss", [null, 90])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	t.check(chart != null and chart.labels.size() == 2, "two axis RadarChart mounts")
	if chart != null:
		chart.size = Vector2(420, 260)
		var top_tip := chart.get_tooltip(Vector2(210.0, 94.0))
		var bottom_tip := chart.get_tooltip(Vector2(210.0, 194.0))
		t.check(top_tip.contains("Offense") and top_tip.contains("Hero: 75") and top_tip.contains("Boss: No data"),
				"two axis RadarChart top spoke resolves axis 0 with missing value", top_tip)
		t.check(bottom_tip.contains("Defense") and bottom_tip.contains("Hero: 40") and bottom_tip.contains("Boss: 90"),
				"two axis RadarChart bottom spoke resolves axis 1", bottom_tip)

	# Four axis RadarChart maps all four directions and handles small decimals and negatives safely.
	r.set_text('root = RadarChart(["North", "East", "South", "West"], [Series("A", [0.4, null, 0, 0.2]), Series("B", [0.1, 0.3, -0.2, 0.5])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		chart.size = Vector2(420, 260)
		var north := chart.get_tooltip(Vector2(210.0, 94.0))
		var east := chart.get_tooltip(Vector2(265.0, 137.0))
		var south := chart.get_tooltip(Vector2(210.0, 194.0))
		var west := chart.get_tooltip(Vector2(155.0, 137.0))
		t.check(north.contains("North") and north.contains("A: 0.4"), "four axis RadarChart top hits North", north)
		t.check(east.contains("East") and east.contains("A: No data") and east.contains("B: 0.3"),
				"four axis RadarChart right hits East", east)
		t.check(south.contains("South") and south.contains("A: 0") and south.contains("B: -0.2"),
				"four axis RadarChart bottom hits South with real zero and negative", south)
		t.check(west.contains("West") and west.contains("A: 0.2") and west.contains("B: 0.5"),
				"four axis RadarChart left hits West", west)
	_done(r)


func _test_scatter_domains_and_tooltips() -> void:
	# Positive offset data must not force zero on X or Y axes.
	var r := _renderer()
	r.set_text('root = ScatterChart([ScatterSeries("Years", [Point(2020, 100), Point(2024, 140)])], "Year", "Revenue")', true)
	r.render_now()
	await tree.process_frame
	var chart := _find_chart(r)
	t.check(chart != null, "ScatterChart mounts for offset positive range")
	if chart != null:
		var domains := chart.get_scatter_domains()
		t.check(domains.has("x") and domains.has("y"), "scatter domains are computed", str(domains))
		var rx: Vector2 = domains["x"]
		var ry: Vector2 = domains["y"]
		t.check(rx.x > 0.0 and rx.x <= 2020.0 and rx.y >= 2024.0,
				"scatter X domain stays near positive data instead of forcing zero", str(rx))
		t.check(ry.x > 0.0 and ry.x <= 100.0 and ry.y >= 140.0,
				"scatter Y domain stays near positive data instead of forcing zero", str(ry))
		chart.size = Vector2(420, 260)
		var bl_tip := chart.get_tooltip(Vector2(62.0, 212.0))
		var tr_tip := chart.get_tooltip(Vector2(402.0, 38.0))
		var mid_tip := chart.get_tooltip(Vector2(232.0, 125.0))
		t.check(bl_tip.contains("Years") and bl_tip.contains("Year: 2020") and bl_tip.contains("Revenue: 100"),
				"scatter tooltip hits bottom left point using xLabel and yLabel", bl_tip)
		t.check(tr_tip.contains("Years") and tr_tip.contains("Year: 2024") and tr_tip.contains("Revenue: 140"),
				"scatter tooltip hits top right point using xLabel and yLabel", tr_tip)
		t.check(mid_tip == "", "scatter tooltip is empty far from points", mid_tip)
		if chart.get_theme_default_font() != null:
			t.check(chart.get_tooltip(Vector2(210.0, 8.0)) == "", "scatter tooltip is empty in legend")

	# All negative data must not force zero on X or Y axes.
	r.set_text('root = ScatterChart([ScatterSeries("Loss", [Point(-200, -50), Point(-100, -20)])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		var domains := chart.get_scatter_domains()
		var rx: Vector2 = domains["x"]
		var ry: Vector2 = domains["y"]
		t.check(rx.x <= -200.0 and rx.y >= -100.0 and rx.y < 0.0,
				"scatter negative X domain does not force zero", str(rx))
		t.check(ry.x <= -50.0 and ry.y >= -20.0 and ry.y < 0.0,
				"scatter negative Y domain does not force zero", str(ry))
		chart.size = Vector2(420, 260)
		var bl_tip := chart.get_tooltip(Vector2(46.0, 228.0))
		var tr_tip := chart.get_tooltip(Vector2(402.0, 38.0))
		t.check(bl_tip.contains("Loss") and bl_tip.contains("X: -200") and bl_tip.contains("Y: -50"),
				"scatter tooltip defaults axis names to X and Y at bottom left", bl_tip)
		t.check(tr_tip.contains("Loss") and tr_tip.contains("X: -100") and tr_tip.contains("Y: -20"),
				"scatter tooltip hits negative top right point", tr_tip)

	# Single point centers in a finite domain without forcing zero.
	r.set_text('root = ScatterChart([ScatterSeries("Single", [Point(2020, 500)])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		var domains := chart.get_scatter_domains()
		var rx: Vector2 = domains["x"]
		var ry: Vector2 = domains["y"]
		t.check(rx.x > 0.0 and rx.x < 2020.0 and rx.y > 2020.0,
				"single point scatter X domain pads symmetrically without forcing zero", str(rx))
		t.check(ry.x > 0.0 and ry.x < 500.0 and ry.y > 500.0,
				"single point scatter Y domain pads symmetrically without forcing zero", str(ry))
		chart.size = Vector2(420, 260)
		var center_tip := chart.get_tooltip(Vector2(224.0, 133.0))
		t.check(center_tip.contains("Single") and center_tip.contains("X: 2020") and center_tip.contains("Y: 500"),
				"single point scatter sits at plot center for tooltip lookup", center_tip)

	# Constant X with varying Y and multiple datasets select the nearest point.
	r.set_text('root = ScatterChart([ScatterSeries("Alpha", [Point(50, 20)]), ScatterSeries("Beta", [Point(50, 100)])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		var domains := chart.get_scatter_domains()
		var rx: Vector2 = domains["x"]
		t.check(rx.x > 0.0 and rx.x < 50.0 and rx.y > 50.0,
				"constant X scatter domain pads around X without collapsing", str(rx))
		chart.size = Vector2(420, 260)
		var low_tip := chart.get_tooltip(Vector2(224.0, 228.0))
		var high_tip := chart.get_tooltip(Vector2(224.0, 38.0))
		t.check(low_tip.contains("Alpha") and low_tip.contains("Y: 20"),
				"multi dataset scatter tooltip selects Alpha near bottom", low_tip)
		t.check(high_tip.contains("Beta") and high_tip.contains("Y: 100"),
				"multi dataset scatter tooltip selects Beta near top", high_tip)
	_done(r)


func _test_scatter_bubble_sizing() -> void:
	var r := _renderer()

	# Omitted z uses base dot radius and omits Z from tooltip.
	r.set_text('root = ScatterChart([ScatterSeries("Plain", [Point(10, 20), Point(30, 40)])])', true)
	r.render_now()
	await tree.process_frame
	var chart := _find_chart(r)
	if chart != null:
		chart.size = Vector2(420, 260)
		t.check(chart.get_scatter_point_radius(0.0) == OpenUIChart.SCATTER_BASE_RADIUS,
				"omitted z uses base scatter dot radius")
		var tip := chart.get_tooltip(Vector2(46.0, 228.0))
		t.check(tip.contains("Plain") and not tip.contains("Z:"),
				"omitted z does not add a Z line to scatter tooltip", tip)

	# High magnitude z scales across actual dataset range instead of clamping at 100.
	r.set_text('root = ScatterChart([ScatterSeries("Revenue", [Point(10, 20, 1000), Point(20, 30, 5000), Point(30, 40, 10000)])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	var big_mid_r := 0.0
	if chart != null:
		chart.size = Vector2(420, 260)
		t.check(chart.datasets[0]["points"][0].z == 1000.0 and
				chart.get_scatter_point_radius(1000.0) == chart.get_scatter_point_radius(10000.0) and
				not chart.get_tooltip(Vector2(46.0, 228.0)).contains("Z:"),
				"OpenUI keeps z data but uses uniform dots and XY tooltips by default")
		chart.scale_scatter_bubbles = true
		var r_lo := chart.get_scatter_point_radius(1000.0)
		var r_mid := chart.get_scatter_point_radius(5000.0)
		var r_hi := chart.get_scatter_point_radius(10000.0)
		big_mid_r = r_mid
		t.check(r_lo < r_mid and r_mid < r_hi,
				"high magnitude z values scale monotonically above 100",
				"radii=%s" % str([r_lo, r_mid, r_hi]))
		t.check(r_lo >= OpenUIChart.SCATTER_BASE_RADIUS and r_hi <= OpenUIChart.SCATTER_MAX_BUBBLE_RADIUS + 0.001,
				"bubble radii stay within safe bounds")
		chart.size = Vector2(420, 260)
		var tip := chart.get_tooltip(Vector2(46.0, 228.0))
		t.check(tip.contains("Revenue") and tip.contains("Z: 1000"),
				"positive z is surfaced in scatter tooltip", tip)

	# Fractional z scales identically to high magnitude z (scale invariant).
	r.set_text('root = ScatterChart([ScatterSeries("Prob", [Point(10, 20, 0.1), Point(20, 30, 0.5), Point(30, 40, 1.0)])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		var r_lo := chart.get_scatter_point_radius(0.1)
		var r_mid := chart.get_scatter_point_radius(0.5)
		var r_hi := chart.get_scatter_point_radius(1.0)
		t.check(r_lo < r_mid and r_mid < r_hi,
				"small fractional z values scale monotonically",
				"radii=%s" % str([r_lo, r_mid, r_hi]))
		t.check(absf(r_mid - big_mid_r) < 0.05,
				"bubble sizing is scale invariant across magnitudes",
				"small=%s big=%s" % [str(r_mid), str(big_mid_r)])

	# Equal positive z values produce a finite mid size radius without divide by zero.
	r.set_text('root = ScatterChart([ScatterSeries("Uniform", [Point(10, 20, 500), Point(30, 40, 500)])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		var r_same := chart.get_scatter_point_radius(500.0)
		t.check(is_finite(r_same) and r_same > OpenUIChart.SCATTER_BASE_RADIUS and r_same < OpenUIChart.SCATTER_MAX_BUBBLE_RADIUS,
				"equal positive z values produce a finite mid size bubble radius", str(r_same))

	# Mixed omitted, valid and invalid z keep finite safe radii.
	r.set_text('root = ScatterChart([ScatterSeries("Mix", [Point(1, 2), Point(2, 3, "bad"), Point(3, 4, 20), Point(4, 5, 80)])])', true)
	r.render_now()
	await tree.process_frame
	chart = _find_chart(r)
	if chart != null:
		var r_none := chart.get_scatter_point_radius(0.0)
		var r_nan := chart.get_scatter_point_radius(NAN)
		var r_neg := chart.get_scatter_point_radius(-10.0)
		var r_small := chart.get_scatter_point_radius(20.0)
		var r_large := chart.get_scatter_point_radius(80.0)
		t.check(r_none == OpenUIChart.SCATTER_BASE_RADIUS and r_nan == OpenUIChart.SCATTER_BASE_RADIUS and r_neg == OpenUIChart.SCATTER_BASE_RADIUS,
				"omitted, NaN and negative z fall back to base dot radius")
		t.check(r_small < r_large, "valid positive z still scales cleanly alongside omitted points")
	_done(r)


func _test_streaming_identity_animation_and_finite_safety() -> void:
	# Streaming RadarChart from 1 axis to 4 axes preserves Control identity and completes cleanly.
	var r := _renderer(true)
	var head := 'root = RadarChart(axes, [s1, s2])\n'
	r.set_text(head + 'axes = ["Speed"]\ns1 = Series("Hero", [80])\n', false)
	r.render_now()
	await tree.process_frame
	var radar := _find_chart(r)
	t.check(radar != null and radar.labels.size() == 1, "streaming RadarChart mounts at 1 axis")
	r.set_text(head + 'axes = ["Speed", "Power"]\ns1 = Series("Hero", [80, null])\n', false)
	r.render_now()
	await tree.process_frame
	t.check(is_instance_valid(radar) and _find_chart(r) == radar and radar.labels.size() == 2,
			"streaming RadarChart preserves identity at 2 axes")
	r.set_text(head + 'axes = ["Speed", "Power", "Defense", "Magic"]\ns1 = Series("Hero", [80, null, 60, 40])\ns2 = Series("Boss", [50, 90, 70, 30])\n', true)
	r.render_now()
	await tree.process_frame
	t.check(is_instance_valid(radar) and _find_chart(r) == radar and radar.labels.size() == 4 and radar.series.size() == 2,
			"streaming RadarChart preserves identity through stream completion")
	if radar != null:
		radar.size = Vector2(420, 260)
		var east := radar.get_tooltip(Vector2(265.0, 137.0))
		t.check(east.contains("Power") and east.contains("Hero: No data") and east.contains("Boss: 90"),
				"completed streamed RadarChart serves accurate tooltip", east)
	_done(r)

	# Streaming ScatterChart preserves Control identity across incomplete and growing points.
	r = _renderer(true)
	var shead := 'root = ScatterChart([ds], "X", "Y")\n'
	r.set_text(shead + 'ds = ScatterSeries("Runs", [Point(10', false)
	r.render_now()
	await tree.process_frame
	var scatter := _find_chart(r)
	t.check(scatter != null, "streaming ScatterChart mounts before first point finishes")
	r.set_text(shead + 'ds = ScatterSeries("Runs", [Point(100, 200)])\n', false)
	r.render_now()
	await tree.process_frame
	t.check(is_instance_valid(scatter) and _find_chart(r) == scatter,
			"streaming ScatterChart preserves identity when first finite point arrives")
	r.set_text(shead + 'ds = ScatterSeries("Runs", [Point(100, 200, 300), Point(150, 260, 900)])\n', true)
	r.render_now()
	await tree.process_frame
	t.check(is_instance_valid(scatter) and _find_chart(r) == scatter and scatter.datasets.size() == 1 and scatter.datasets[0]["points"].size() == 2,
			"streaming ScatterChart preserves identity through completion")
	_done(r)

	# Direct extreme and malformed finite safety checks for Radar and Scatter.
	var direct := OpenUIChart.new()
	direct.animate_changes = false
	tree.root.add_child(direct)

	direct.kind = OpenUIChart.Kind.RADAR
	direct.size = Vector2(300, 200)
	direct.set_data(["A", "B", "C"], [
		null,
		"bad",
		{"name": "AllMissing", "values": [null, NAN, INF]},
		{"name": "Mixed", "values": [-INF, 0, " 42 ", 1e30]},
	])
	direct.queue_redraw()
	await tree.process_frame
	var rtip := direct.get_tooltip(Vector2(150.0, 100.0))
	t.check(rtip is String and rtip.contains("AllMissing: No data"),
			"direct RadarChart handles malformed series and nonfinite values safely", rtip)

	direct.kind = OpenUIChart.Kind.SCATTER
	direct.set_data([], [], [], [
		null,
		"bad",
		{"name": "Extreme", "points": [
			"bad",
			Vector3(NAN, INF, -INF),
			Vector3(-1e30, -1e30, INF),
			Vector3(1e30, 1e30, NAN),
		]},
	])
	direct.queue_redraw()
	await tree.process_frame
	var edom := direct.get_scatter_domains()
	t.check(edom.has("x") and is_finite((edom["x"] as Vector2).x) and is_finite((edom["x"] as Vector2).y),
			"extreme scatter coordinates yield finite domains", str(edom))
	t.check(is_finite(direct.get_scatter_point_radius(INF)) and is_finite(direct.get_scatter_point_radius(NAN)),
			"nonfinite z yields finite bubble radius")
	direct.size = Vector2.ZERO
	t.check(direct.get_tooltip(Vector2(10.0, 10.0)) == "", "zero size scatter returns empty tooltip")
	direct.kind = OpenUIChart.Kind.RADAR
	t.check(direct.get_tooltip(Vector2(10.0, 10.0)) == "", "zero size radar returns empty tooltip")
	tree.root.remove_child(direct)
	direct.free()

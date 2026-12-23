class_name TunePage
extends RefCounted

const TABS_ROW: StringName = &"tabs"
const ACTIONS: Array[StringName] = [&"drive", &"reset", &"back"]
const ACTION_NAMES: Dictionary = { &"drive": "Drive", &"reset": "Reset to stock", &"back": "Back" }

const SHOWN: Dictionary = {
	"Engine": [0, 3, 4],
	"Gearbox": [0, 3, 4],
	"Drivetrain": [3, 4, 6],
	"Suspension": [3, 5, 6],
	"Dampers": [3, 5, 6],
	"Tires": [3, 5, 6],
	"Wheels": [3, 4, 6],
	"Brakes": [2, 5, 6],
	"Body": [2, 4, 6],
}

const LEFT_SHARE: float = 0.06
const COLUMN_SHARE: float = 0.56
const RIGHT_SHARE: float = 0.74
const MARGIN_SHARE: float = 0.06

const TITLE_DOWN: float = 0.072
const TABS_DOWN: float = 0.14
const ROWS_DOWN: float = 0.185
const HINT_DOWN: float = 0.855
const ACTIONS_DOWN: float = 0.928
const FIGURES_DOWN: float = 0.555
const GRAPH_DOWN: float = 0.665
const GRAPH_END: float = 0.956

const LINE_SHARE: float = 0.04
const PAD_SHARE: float = 0.016
const TAB_GAP: float = 0.03

const TITLE_CAP: float = 0.034
const NAME_CAP: float = 0.018
const TAB_CAP: float = 0.0165
const HEAD_CAP: float = 0.015
const CAP: float = 0.0155
const HINT_CAP: float = 0.0135
const FIGURE_CAP: float = 0.027
const SMALL_CAP: float = 0.0122

const SLIDER_FROM: float = 0.24
const SLIDER_WIDE: float = 0.18
const ARROW_SHARE: float = 0.024
const BAR_SHARE: float = 0.005
const KNOB_SHARE: float = 0.0072
const TICK_SHARE: float = 0.016
const GRAB_SHARE: float = 0.012
const DOT_SHARE: float = 0.0036

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.94)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.66)
const HINT_COLOR: Color = Color(HudStyle.INK, 0.5)
const OFF_COLOR: Color = Color(HudStyle.INK, 0.28)
const TRACK_COLOR: Color = Color(HudStyle.INK, 0.16)
const RULE_COLOR: Color = Color(HudStyle.INK, 0.08)
const WORSE_COLOR: Color = Color(0.93, 0.5, 0.43)

var setup: CarSetup
var tab: int = 0

var tab_rects: Array[Rect2] = []

var _stock_figures: Array = []
var _figures: Array = []
var _graph: Dictionary = { }


func _init(car_setup: CarSetup) -> void:
	setup = car_setup
	_stock_figures = _measure(setup.stock)
	refresh()


func rows() -> Array[StringName]:
	var found: Array[StringName] = [TABS_ROW]
	found.append_array(setup.ids(tab).filter(setup.usable))
	found.append_array(ACTIONS)

	return found


func open_tab(at: int) -> void:
	tab = posmod(at, TuneCatalog.TABS.size())
	_graph = TuneGraphs.of(TuneCatalog.TABS[tab]["name"], setup.stock, setup.build())


func refresh() -> void:
	_figures = _measure(setup.build())
	open_tab(tab)


func share_at(zone: Rect2, view_tall: float, x: float) -> float:
	var grab: float = view_tall * GRAB_SHARE

	return clampf((x - zone.position.x - grab) / maxf(zone.size.x - grab * 2.0, 1.0), 0.0, 1.0)


func _measure(build: CarBuild) -> Array:
	var units: float = GameSettings.speed_per_mps()
	var imperial: bool = GameSettings.value(&"units") == 1
	var sprint: float = 60.0 / units if imperial else 100.0 / units

	var seconds: float = CarFigures.seconds_to(build, sprint)

	return [
		["Power", CarFigures.peak_power(build).x, "hp", 0, true],
		["Torque", CarFigures.peak_torque(build).x, "Nm", 0, true],
		["Weight", build.chassis.vehicle_mass, "kg", 0, false],
		["0-60 mph" if imperial else "0-100 km/h", seconds, "s", 1, false],
		["Top speed", CarFigures.top_speed(build) * units, GameSettings.speed_unit(), 0, true],
		["Braking", CarFigures.braking_m(build, sprint), "m", 1, false],
		["Cornering", CarFigures.cornering_g(build), "g", 2, true],
	]


func paint(
	canvas: Control,
	slanted: Font,
	shine: Texture2D,
	shade: Texture2D,
	spot: Texture2D,
	picked: StringName,
	shown: float,
	row_rects: Array[Rect2],
	zones: Array[Rect2],
) -> void:
	var view: Vector2 = canvas.size
	var tall: float = view.y
	var left: float = tall * LEFT_SHARE

	var fade := Color(1.0, 1.0, 1.0, shown)

	canvas.draw_texture_rect(shade, Rect2(0.0, 0.0, tall * 1.2, tall), false, fade)

	var right: float = tall * RIGHT_SHARE
	var across: float = view.x - right
	var low := Rect2(right - across * 0.5, tall * 0.3, across * 2.0, tall * 1.1)
	canvas.draw_texture_rect(spot, low, false, fade)
	canvas.draw_texture_rect(spot, low, false, fade)

	_draw_head(canvas, slanted, shine, picked, shown)
	row_rects.append(
		Rect2(left, tall * (TABS_DOWN - LINE_SHARE * 0.5), _tabs_wide(), tall * LINE_SHARE)
	)
	zones.append(row_rects[0])

	_draw_rows(canvas, slanted, shine, picked, shown, row_rects, zones)
	_draw_actions(canvas, slanted, shine, picked, shown, row_rects, zones)
	_draw_figures(canvas, slanted, shown)
	_draw_graph(canvas, slanted, shown)


func _tabs_wide() -> float:
	return tab_rects[-1].end.x - tab_rects[0].position.x if not tab_rects.is_empty() else 0.0


func _draw_head(
	canvas: Control,
	slanted: Font,
	shine: Texture2D,
	picked: StringName,
	shown: float,
) -> void:
	var tall: float = canvas.size.y
	var left: float = tall * LEFT_SHARE

	var title_cap: float = tall * TITLE_CAP
	var title := Vector2(left, tall * TITLE_DOWN)
	_write(canvas, "Tune", slanted, title_cap, _faded(TEXT_COLOR, shown), title)

	var name_at := title + Vector2(
		HudStyle.text_width("Tune", slanted, title_cap) + tall * 0.024,
		0.0,
	)
	name_at.y += (title_cap - tall * NAME_CAP) * 0.5
	var car: String = setup.title()
	if setup.is_tuned():
		car += "  ·  Tuned"

	_write(canvas, car, HudStyle.FONT, tall * NAME_CAP, _faded(HudStyle.ACCENT, shown), name_at)

	var cap: float = tall * TAB_CAP
	var gap: float = tall * TAB_GAP
	var at: float = left

	var room: float = canvas.size.x - left * 2.0
	var wanted: float = -gap
	for entry in TuneCatalog.TABS:
		wanted += HudStyle.text_width(entry["name"], slanted, cap) + gap

	var fit: float = minf(room / wanted, 1.0)
	cap *= fit
	gap *= fit

	tab_rects.clear()
	for i in TuneCatalog.TABS.size():
		var word: String = TuneCatalog.TABS[i]["name"]
		var wide: float = HudStyle.text_width(word, slanted, cap)
		var rect := Rect2(
			at - gap * 0.5,
			tall * (TABS_DOWN - LINE_SHARE * 0.5),
			wide + gap,
			tall * LINE_SHARE,
		)
		tab_rects.append(rect)

		if i == tab and picked == TABS_ROW:
			canvas.draw_texture_rect(shine, rect, false, Color(1.0, 1.0, 1.0, shown))

		var color: Color = HudStyle.ACCENT if i == tab else SOFT_COLOR
		_write(canvas, word, slanted, cap, _faded(color, shown), Vector2(at, tall * TABS_DOWN))

		if i == tab:
			var rule := Rect2(
				at,
				roundf(tall * TABS_DOWN + cap * 1.25),
				wide,
				maxf(roundf(tall * 0.0025), 2.0),
			)
			canvas.draw_rect(rule, _faded(HudStyle.ACCENT, shown))

		at += wide + gap

	var keys := Vector2(at + gap * 0.3, tall * TABS_DOWN)
	_write(canvas, "Q  E", HudStyle.FONT, tall * SMALL_CAP, _faded(HINT_COLOR, shown), keys)


func _draw_rows(
	canvas: Control,
	slanted: Font,
	shine: Texture2D,
	picked: StringName,
	shown: float,
	row_rects: Array[Rect2],
	zones: Array[Rect2],
) -> void:
	var tall: float = canvas.size.y
	var left: float = tall * LEFT_SHARE
	var wide: float = tall * COLUMN_SHARE
	var line: float = tall * LINE_SHARE
	var pad: float = tall * PAD_SHARE

	var top: float = tall * ROWS_DOWN

	for group in setup.groups(tab):
		var kept: Array = group[1].filter(
			func(entry: Array) -> bool:
				return setup.usable(entry[0]),
		)
		if kept.is_empty():
			continue

		var head := Vector2(left, top + line * 0.6)
		_write(canvas, group[0], slanted, tall * HEAD_CAP, _faded(HINT_COLOR, shown), head)

		var past: float = left + HudStyle.text_width(group[0], slanted, tall * HEAD_CAP) + pad
		var rule := Rect2(past, roundf(head.y), left + wide - past, 1.0)
		canvas.draw_rect(rule, _faded(RULE_COLOR, shown))
		top += line

		for entry in kept:
			var id: StringName = entry[0]
			var row := Rect2(left - pad, top, wide + pad * 2.0, line)
			var chosen: bool = id == picked

			row_rects.append(row)

			if chosen:
				canvas.draw_texture_rect(shine, row, false, Color(1.0, 1.0, 1.0, shown))
				canvas.draw_circle(
					Vector2(row.position.x + pad * 0.45, row.get_center().y),
					tall * DOT_SHARE,
					_faded(HudStyle.ACCENT, shown),
					true,
					-1.0,
					true,
				)

			var color: Color = TEXT_COLOR if chosen else SOFT_COLOR
			var middle: float = row.get_center().y
			var label := Vector2(left, middle)
			_write(canvas, entry[1], HudStyle.FONT, tall * CAP, _faded(color, shown), label)

			var value: Color = HudStyle.ACCENT if setup.changed(id) else color
			var end := Vector2(left + wide - tall * ARROW_SHARE, middle)
			_write(
				canvas,
				setup.text(id),
				HudStyle.FONT,
				tall * CAP,
				_faded(value, shown),
				end,
				1.0,
			)

			if setup.is_choice(id):
				zones.append(_choice(canvas, id, row, end, chosen, shown))
			else:
				zones.append(_slider(canvas, id, row, chosen, shown))

			top += line


func _choice(
	canvas: Control,
	id: StringName,
	row: Rect2,
	end: Vector2,
	chosen: bool,
	shown: float,
) -> Rect2:
	var tall: float = canvas.size.y
	var cap: float = tall * CAP
	var wide: float = HudStyle.text_width(setup.text(id), HudStyle.FONT, cap)

	var middle: float = end.x - wide * 0.5
	var half: float = row.end.x - middle
	var zone := Rect2(middle - half, row.position.y, half * 2.0, row.size.y)

	if chosen:
		var arrow: Color = _faded(SOFT_COLOR, shown)
		var before := Vector2(end.x - wide - tall * ARROW_SHARE * 0.5, end.y)
		var after := Vector2(row.end.x - tall * PAD_SHARE, end.y)

		_write(canvas, "‹", HudStyle.FONT, cap * 1.3, arrow, before, 1.0)
		_write(canvas, "›", HudStyle.FONT, cap * 1.3, arrow, after, 1.0)

	return zone


func _slider(canvas: Control, id: StringName, row: Rect2, chosen: bool, shown: float) -> Rect2:
	var tall: float = canvas.size.y
	var middle: float = row.get_center().y
	var thick: float = maxf(roundf(tall * BAR_SHARE), 2.0)

	var track := Rect2(
		tall * (LEFT_SHARE + SLIDER_FROM),
		roundf(middle - thick * 0.5),
		tall * SLIDER_WIDE,
		thick,
	)

	var grab: float = tall * GRAB_SHARE
	var zone := Rect2(
		track.position.x - grab,
		row.position.y,
		track.size.x + grab * 2.0,
		row.size.y,
	)

	if not chosen:
		return zone

	canvas.draw_rect(track, _faded(TRACK_COLOR, shown))

	var held: float = track.position.x + track.size.x * setup.share(id, setup.stock_value(id))
	var now: float = track.position.x + track.size.x * setup.share(id, setup.value(id))

	var tick: float = tall * TICK_SHARE
	canvas.draw_rect(
		Rect2(roundf(held) - 1.0, roundf(middle - tick * 0.5), 2.0, roundf(tick)),
		_faded(Color(HudStyle.INK, 0.45), shown),
	)

	var tuned: bool = setup.changed(id)
	if tuned:
		var moved := Rect2(minf(held, now), track.position.y, absf(now - held), thick)
		canvas.draw_rect(moved, _faded(HudStyle.ACCENT, shown))

	var knob: Color = HudStyle.ACCENT if tuned else TEXT_COLOR
	canvas.draw_circle(
		Vector2(now, track.get_center().y),
		tall * KNOB_SHARE,
		_faded(knob, shown),
		true,
		-1.0,
		true,
	)

	return zone


func _draw_actions(
	canvas: Control,
	slanted: Font,
	shine: Texture2D,
	picked: StringName,
	shown: float,
	row_rects: Array[Rect2],
	zones: Array[Rect2],
) -> void:
	var tall: float = canvas.size.y
	var left: float = tall * LEFT_SHARE
	var pad: float = tall * PAD_SHARE
	var line: float = tall * LINE_SHARE * 1.25

	var hinted: String = setup.hint(picked)
	if picked == TABS_ROW:
		hinted = "Left and right change the page."

	if not hinted.is_empty():
		var under := Vector2(left, tall * HINT_DOWN)
		_write(canvas, hinted, HudStyle.FONT, tall * HINT_CAP, _faded(HINT_COLOR, shown), under)

	var at: float = left

	for id in ACTIONS:
		var cap: float = tall * CAP * (1.35 if id == &"drive" else 1.05)
		var word: String = ACTION_NAMES[id]
		var font: Font = slanted if id == &"drive" else HudStyle.FONT
		var wide: float = HudStyle.text_width(word, font, cap)
		var row := Rect2(at - pad, tall * ACTIONS_DOWN - line * 0.5, wide + pad * 2.0, line)

		row_rects.append(row)
		zones.append(row)

		if id == picked:
			canvas.draw_texture_rect(shine, row, false, Color(1.0, 1.0, 1.0, shown))

		var color: Color = TEXT_COLOR if id == picked else SOFT_COLOR
		if id == &"drive":
			color = HudStyle.ACCENT

		_write(canvas, word, font, cap, _faded(color, shown), Vector2(at, tall * ACTIONS_DOWN))
		at += wide + pad * 3.0


func _draw_figures(canvas: Control, slanted: Font, shown: float) -> void:
	var tall: float = canvas.size.y
	var right: float = tall * RIGHT_SHARE
	var wide: float = canvas.size.x - right - tall * MARGIN_SHARE

	var picks: Array = SHOWN[TuneCatalog.TABS[tab]["name"]]
	var slot: float = wide / picks.size()
	var fit: float = clampf(wide / (tall * 0.8), 0.6, 1.0)
	var top: float = tall * FIGURES_DOWN

	for i in picks.size():
		var figure: Array = _figures[picks[i]]
		var stock: Array = _stock_figures[picks[i]]
		var at: float = right + slot * i

		var word := Vector2(at, top)
		_write(canvas, figure[0], HudStyle.FONT, tall * SMALL_CAP, _faded(HINT_COLOR, shown), word)

		var places: String = "%%.%df" % figure[3]
		var value: String = places % figure[1]
		if figure[0].begins_with("0-") and figure[1] >= CarFigures.MOST_S:
			value = "-"

		var big: float = tall * FIGURE_CAP * fit
		var small: float = tall * SMALL_CAP * fit
		var gap: float = tall * 0.005
		var from := Vector2(at, top + tall * 0.035)
		_write(canvas, value, slanted, big, _faded(TEXT_COLOR, shown), from)

		var unit := Vector2(
			from.x + HudStyle.text_width(value, slanted, big) + gap,
			from.y + (big - small) * 0.5,
		)
		_write(canvas, figure[2], HudStyle.FONT, small, _faded(SOFT_COLOR, shown), unit)

		var by: float = snappedf(figure[1], pow(10.0, -figure[3])) - snappedf(
			stock[1],
			pow(10.0, -figure[3]),
		)
		if is_zero_approx(by):
			continue

		var better: bool = (by > 0.0) == figure[4]
		var change: String = ("+" if by > 0.0 else "") + places % by
		var color: Color = HudStyle.ACCENT if better else WORSE_COLOR
		var below := Vector2(at, top + tall * 0.065)
		_write(canvas, change, HudStyle.FONT, tall * SMALL_CAP, _faded(color, shown), below)


func _draw_graph(canvas: Control, slanted: Font, shown: float) -> void:
	var tall: float = canvas.size.y
	var right: float = tall * RIGHT_SHARE
	var wide: float = canvas.size.x - right - tall * MARGIN_SHARE

	var high: float = tall * (GRAPH_END - GRAPH_DOWN)
	var rect := Rect2(right, tall * GRAPH_DOWN, wide, high)

	TunePlot.paint(canvas, rect, _graph, slanted, shown)


static func _faded(color: Color, alpha: float) -> Color:
	return Color(color, color.a * alpha)


static func _write(
	canvas: Control,
	text: String,
	font: Font,
	cap: float,
	color: Color,
	at: Vector2,
	align: float = 0.0,
) -> void:
	var from := Vector2(at.x - HudStyle.text_width(text, font, cap) * align, at.y + cap * 0.5)

	canvas.draw_string(
		font,
		from,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		HudStyle.font_size(cap),
		color,
	)

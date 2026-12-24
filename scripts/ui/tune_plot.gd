class_name TunePlot
extends RefCounted

const TITLE_CAP: float = 0.0155
const SMALL_CAP: float = 0.012

const HEAD: float = 0.048
const GUTTER: float = 0.038
const FOOT: float = 0.028

const TICKS_X: int = 4
const TICKS_Y: int = 3

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.94)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.5)

const GRID_COLOR: Color = Color(HudStyle.INK, 0.07)
const BASE_COLOR: Color = Color(HudStyle.INK, 0.2)
const TRACK_COLOR: Color = Color(HudStyle.INK, 0.1)

const WORSE_COLOR: Color = Color(0.93, 0.5, 0.43)

const RUBBER: Color = Color(0.135, 0.145, 0.168)
const RUBBER_EDGE: Color = Color(HudStyle.INK, 0.2)

const METAL: Color = Color(0.68, 0.71, 0.74)
const HOLLOW: Color = Color(0.085, 0.095, 0.115)


static func paint(
	canvas: Control,
	rect: Rect2,
	graph: Dictionary,
	slanted: Font,
	shown: float,
) -> void:
	var tall: float = canvas.size.y

	var head := Vector2(rect.position.x, rect.position.y + tall * HEAD * 0.34)
	_write(canvas, graph["title"], slanted, tall * TITLE_CAP, _faded(TEXT_COLOR, shown), head)
	_legend(canvas, Vector2(rect.end.x, head.y), graph.get("legend", []), shown)

	var body: Rect2 = rect.grow_side(SIDE_TOP, -tall * HEAD)

	match graph.get("kind", "plot"):
		"rows":
			_rows(canvas, body, graph, shown)

		"wheels":
			_wheels(canvas, body, graph, shown)

		"layout":
			_layout(canvas, body, graph, slanted, shown)

		_:
			_lines(canvas, body, graph, shown)


static func _legend(canvas: Control, end: Vector2, entries: Array, shown: float) -> void:
	var cap: float = canvas.size.y * SMALL_CAP
	var at: Vector2 = end

	for i in range(entries.size() - 1, -1, -1):
		var word: String = entries[i][0]

		_write(canvas, word, HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), at, 1.0)
		at.x -= HudStyle.text_width(word, HudStyle.FONT, cap) + cap * 0.8

		_dot(canvas, at, cap * 0.32, _faded(entries[i][1], shown))
		at.x -= cap * 1.8


static func _step_for(span: float, ticks: int) -> float:
	var raw: float = maxf(span / ticks, 0.0001)
	var size: float = pow(10.0, floorf(log(raw) / log(10.0)))

	for part: float in [1.0, 2.0, 2.5, 5.0]:
		if raw <= part * size:
			return part * size

	return 10.0 * size


static func _number(value: float, step: float) -> String:
	if is_equal_approx(step, roundf(step)):
		return str(roundi(value))

	return "%.1f" % value if step >= 0.1 else "%.2f" % value


static func _lines(canvas: Control, body: Rect2, graph: Dictionary, shown: float) -> void:
	var tall: float = canvas.size.y
	var cap: float = tall * SMALL_CAP
	var area: Rect2 = body.grow_individual(-tall * GUTTER, 0.0, 0.0, -tall * FOOT)

	var x: Vector2 = graph["x"]
	var reach: Vector2 = graph["y"]

	var step_y: float = _step_for(reach.y - reach.x, graph.get("ticks", TICKS_Y))
	var y: Vector2 = reach

	if graph.get("snap", true):
		y.x = floorf(reach.x / step_y + 0.001) * step_y
		y.y = ceilf(reach.y / step_y - 0.001) * step_y

	var scale := Vector2(area.size.x / maxf(x.y - x.x, 0.001), area.size.y / maxf(y.y - y.x, 0.001))
	var place: Callable = func(point: Vector2) -> Vector2:
		return Vector2(
			area.position.x + (clampf(point.x, x.x, x.y) - x.x) * scale.x,
			area.end.y - (clampf(point.y, y.x, y.y) - y.x) * scale.y,
		)

	var mark: float = ceilf(y.x / step_y - 0.001) * step_y

	while mark <= y.y + step_y * 0.001:
		var height: float = roundf(place.call(Vector2(x.x, mark)).y)
		var color: Color = BASE_COLOR if is_zero_approx(mark) else GRID_COLOR

		canvas.draw_rect(Rect2(area.position.x, height, area.size.x, 1.0), _faded(color, shown))

		var left := Vector2(body.position.x, height)
		_write(canvas, _number(mark, step_y), HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), left)
		mark += step_y

	var step_x: float = _step_for(x.y - x.x, TICKS_X)
	mark = ceilf(x.x / step_x) * step_x

	var under: float = area.end.y + cap * 1.5
	var unit_wide: float = HudStyle.text_width(graph["x_unit"], HudStyle.FONT, cap)

	while mark <= x.y:
		var across: float = roundf(place.call(Vector2(mark, y.x)).x)

		if across < area.end.x - unit_wide - cap * 2.0:
			var below := Vector2(across, under)
			_write(
				canvas,
				_number(mark, step_x),
				HudStyle.FONT,
				cap,
				_faded(SOFT_COLOR, shown),
				below,
				0.5,
			)

		mark += step_x

	var corner := Vector2(area.end.x, under)
	_write(canvas, graph["x_unit"], HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), corner, 1.0)

	_marks(canvas, area, place, graph.get("marks", []), shown)

	var drawn: Array[PackedVector2Array] = []

	for line: Dictionary in graph["series"]:
		var points := PackedVector2Array()
		for point: Vector2 in line["points"]:
			points.append(place.call(point))

		if points.size() < 2:
			continue

		if line.get("fill", false):
			_fill(canvas, points, area.end.y, _faded(line["color"], shown))

		canvas.draw_polyline(points, _faded(line["color"], shown), line["width"], true)
		drawn.append(points)

	_tags(canvas, area, place, graph.get("tags", []), drawn, shown)


static func _marks(
	canvas: Control,
	area: Rect2,
	place: Callable,
	marks: Array,
	shown: float,
) -> void:
	var cap: float = canvas.size.y * SMALL_CAP
	var drawn: float = -1.0

	for entry: Array in marks:
		var across: float = roundf(place.call(Vector2(entry[0], 0.0)).x)

		if not is_equal_approx(across, drawn):
			canvas.draw_dashed_line(
				Vector2(across, area.position.y),
				Vector2(across, area.end.y),
				_faded(BASE_COLOR, shown),
				1.0,
				4.0,
			)
			drawn = across

		var side: float = entry[2]
		var at := Vector2(across + cap * (0.6 - side * 1.2), area.position.y + cap * 0.9)
		_write(canvas, entry[1], HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), at, side)


static func _tags(
	canvas: Control,
	area: Rect2,
	place: Callable,
	tags: Array,
	lines: Array[PackedVector2Array],
	shown: float,
) -> void:
	var cap: float = canvas.size.y * SMALL_CAP
	var taken: Array[Rect2] = []

	for tag: Array in tags:
		var at: Vector2 = place.call(tag[0])
		var color: Color = tag[2]

		if tag[3]:
			_dot(canvas, at, cap * 0.38, _faded(color, shown))

		var wide: float = HudStyle.text_width(tag[1], HudStyle.FONT, cap)
		var size := Vector2(wide, cap * 1.2)

		var over: float = -cap * 2.0
		var under: float = cap * 0.8

		var box := Rect2()

		for offset: Vector2 in [
			Vector2(-wide * 0.5, over),
			Vector2(-wide * 0.5, under),
			Vector2(-wide - cap * 0.6, over),
			Vector2(cap * 0.6, under),
		]:
			var spot := Rect2(at + offset, size)
			spot.position.x = clampf(spot.position.x, area.position.x, area.end.x - wide)

			if box.size == Vector2.ZERO:
				box = spot

			var hits: bool = taken.any(
				func(other: Rect2) -> bool:
					return other.intersects(spot),
			)
			if not hits and not _crosses(spot, lines):
				box = spot
				break

		taken.append(box)

		var left := Vector2(box.position.x, box.get_center().y)
		_write(canvas, tag[1], HudStyle.FONT, cap, _faded(color, shown), left)


static func _crosses(box: Rect2, lines: Array[PackedVector2Array]) -> bool:
	var frame := PackedVector2Array(
		[
			box.position,
			Vector2(box.end.x, box.position.y),
			box.end,
			Vector2(box.position.x, box.end.y),
		],
	)

	return lines.any(
		func(line: PackedVector2Array) -> bool:
			return not Geometry2D.intersect_polyline_with_polygon(line, frame).is_empty(),
	)


static func _fill(
	canvas: Control,
	points: PackedVector2Array,
	floor_y: float,
	color: Color,
) -> void:
	var top := Color(color, color.a * 0.14)
	var low := Color(color, 0.0)

	for i in points.size() - 1:
		var left: Vector2 = points[i]
		var right: Vector2 = points[i + 1]
		if left.y >= floor_y - 0.5 or right.y >= floor_y - 0.5:
			continue

		canvas.draw_primitive(
			PackedVector2Array([left, right, Vector2(right.x, floor_y), Vector2(left.x, floor_y)]),
			PackedColorArray([top, top, low, low]),
			PackedVector2Array(),
		)


static func _rows(canvas: Control, body: Rect2, graph: Dictionary, shown: float) -> void:
	var tall: float = canvas.size.y
	var cap: float = tall * SMALL_CAP

	var names: Array = graph["names"]
	var most: float = graph["most"]

	var line: float = body.size.y / names.size()
	var thick: float = maxf(roundf(tall * 0.0055), 4.0)

	var from: float = body.position.x + tall * 0.085
	var wide: float = body.end.x - tall * 0.085 - from

	for i in names.size():
		var middle: float = roundf(body.position.y + line * (i + 0.5))
		var held: int = roundi(graph["bars"][i][0])
		var own: int = roundi(graph["bars"][i][1])

		var label := Vector2(body.position.x, middle)
		_write(canvas, names[i], HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), label)

		var track := Rect2(from, middle - thick * 0.5, wide, thick)
		_box(canvas, track, _faded(TRACK_COLOR, shown), thick * 0.5)

		var filled := Rect2(track.position, Vector2(wide * own / most, thick))
		_box(canvas, filled, _faded(HudStyle.ACCENT, shown), thick * 0.5)

		var value := Vector2(body.end.x, middle)
		var words: String = "%d%%" % own
		_write(canvas, words, HudStyle.FONT, cap, _faded(TEXT_COLOR, shown), value, 1.0)

		if own == held:
			continue

		var tick := Rect2(
			roundf(from + wide * held / most) - 1.0,
			middle - thick * 1.3,
			2.0,
			thick * 2.6,
		)
		canvas.draw_rect(tick, _faded(Color(HudStyle.INK, 0.8), shown))

		var color: Color = HudStyle.ACCENT if own > held else WORSE_COLOR
		var change := Vector2(body.end.x - tall * 0.045, middle)
		_write(canvas, "%+d" % (own - held), HudStyle.FONT, cap, _faded(color, shown), change, 1.0)


static func _wheels(canvas: Control, body: Rect2, graph: Dictionary, shown: float) -> void:
	var tall: float = canvas.size.y
	var cap: float = tall * SMALL_CAP

	var room: float = (body.size.y - cap * 5.0) * 0.5
	var per_m: float = room / 0.43
	var gap: float = tall * 0.03

	for end in 2:
		var stock: SuspensionConfig = graph["stock"][end]
		var now: SuspensionConfig = graph["now"][end]

		var outer: float = now.wheel_radius * per_m
		var held: float = stock.wheel_radius * per_m
		var thick: float = now.wheel_width * per_m

		var center: float = body.position.x + body.size.x * (0.25 + 0.5 * end)
		var middle: float = body.position.y + cap * 2.4 + room

		var wheel := Vector2(center - (gap + thick) * 0.5, middle)
		var tread := Rect2(wheel.x + outer + gap, middle - outer, thick, outer * 2.0)

		_rim(canvas, wheel, outer, now.rim_m() * per_m, shown)
		_tread(canvas, tread, shown)

		var ghost: Color = _faded(Color(HudStyle.ACCENT, 0.8), shown)

		if absf(held - outer) > 0.5:
			for k in 36:
				var turn: float = TAU * k / 36.0
				canvas.draw_arc(wheel, held, turn, turn + TAU / 72.0, 4, ghost, 1.5, true)

		var before := Vector2(stock.wheel_width * per_m, held * 2.0)
		if not before.is_equal_approx(tread.size):
			var from: Vector2 = tread.get_center() - before * 0.5
			var corners: Array[Vector2] = [
				from,
				from + Vector2(before.x, 0.0),
				from + before,
				from + Vector2(0.0, before.y),
			]

			for k in 4:
				canvas.draw_dashed_line(corners[k], corners[(k + 1) % 4], ghost, 1.5, 5.0)

		var name_at := Vector2(center, body.position.y + cap * 0.6)
		var side: String = ["Front", "Rear"][end]
		_write(canvas, side, HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), name_at, 0.5)

		var under: float = middle + room + cap * 1.4
		var across: String = "%d mm" % roundi(now.wheel_radius * 2000.0)
		var deep: String = "%d mm" % roundi(now.wheel_width * 1000.0)

		var soft: Color = _faded(TEXT_COLOR, shown)
		_write(canvas, across, HudStyle.FONT, cap, soft, Vector2(wheel.x, under), 0.5)
		_write(canvas, deep, HudStyle.FONT, cap, soft, Vector2(tread.get_center().x, under), 0.5)


static func _rim(canvas: Control, middle: Vector2, outer: float, rim: float, shown: float) -> void:
	var metal: Color = _faded(METAL, shown)
	var hollow: Color = _faded(HOLLOW, shown)

	_dot(canvas, middle, outer, _faded(RUBBER, shown))
	_ring(canvas, middle, outer, _faded(RUBBER_EDGE, shown), 1.0)
	_ring(canvas, middle, lerpf(rim, outer, 0.5), _faded(Color(HudStyle.INK, 0.07), shown), 1.0)

	_dot(canvas, middle, rim, hollow)
	_ring(canvas, middle, rim * 0.62, _faded(Color(HudStyle.INK, 0.1), shown), rim * 0.16)
	_ring(canvas, middle, rim * 0.94, metal, maxf(rim * 0.08, 2.0))

	for spoke in 5:
		var way: Vector2 = Vector2.UP.rotated(TAU * spoke / 5.0)
		var side: Vector2 = way.orthogonal()
		var points := PackedVector2Array(
			[
				middle + side * rim * 0.13,
				middle + way * rim * 0.92 + side * rim * 0.055,
				middle + way * rim * 0.92 - side * rim * 0.055,
				middle - side * rim * 0.13,
			],
		)

		canvas.draw_colored_polygon(points, metal)
		points.append(points[0])
		canvas.draw_polyline(points, metal, 1.0, true)

	_dot(canvas, middle, rim * 0.25, metal)
	_dot(canvas, middle, rim * 0.075, hollow)

	for lug in 5:
		var at: Vector2 = middle + Vector2.UP.rotated(TAU * (lug + 0.5) / 5.0) * rim * 0.16
		_dot(canvas, at, rim * 0.032, hollow)


static func _tread(canvas: Control, rect: Rect2, shown: float) -> void:
	var edge: Color = _faded(RUBBER_EDGE, shown)
	_box(canvas, rect, _faded(RUBBER, shown), rect.size.x * 0.18, edge)

	for groove in 3:
		var x: float = roundf(rect.position.x + rect.size.x * (0.28 + 0.22 * groove))
		var cut := Rect2(x - 1.0, rect.position.y + 2.0, 2.0, rect.size.y - 4.0)
		canvas.draw_rect(cut, _faded(HOLLOW, shown))


static func _layout(
	canvas: Control,
	body: Rect2,
	graph: Dictionary,
	slanted: Font,
	shown: float,
) -> void:
	var tall: float = canvas.size.y
	var cap: float = tall * SMALL_CAP

	var middle := Vector2(body.get_center().x, body.position.y + body.size.y * 0.5)
	var base: float = minf(tall * 0.13, body.size.x * 0.5 - tall * 0.165)

	var half: float = tall * 0.064
	var nose: float = tall * 0.056

	var shell := Rect2(middle.x - base - nose, middle.y - half, (base + nose) * 2.0, half * 2.0)
	_box(
		canvas,
		shell,
		_faded(Color(HudStyle.INK, 0.025), shown),
		half * 0.7,
		_faded(Color(HudStyle.INK, 0.13), shown),
	)

	var shares: Array = [graph["front"], graph["rear"]]
	var quiet: Color = Color(HudStyle.INK, 0.18)
	var both: bool = graph["driven"][0] and graph["driven"][1]

	var ends: Array[Vector2] = [middle - Vector2(base, 0.0), middle + Vector2(base, 0.0)]
	var shaft: Color = HudStyle.ACCENT if both else quiet
	canvas.draw_line(ends[0], ends[1], _faded(shaft, shown), 3.0, true)

	for end in 2:
		var driven: bool = graph["driven"][end]
		var color: Color = HudStyle.ACCENT if driven else quiet
		var at: Vector2 = ends[end]

		var reach := Vector2(0.0, half)
		var wheel := Vector2(tall * 0.058, tall * 0.025)
		var axle := Vector2(0.0, half - wheel.y * 0.5)
		canvas.draw_line(at - axle, at + axle, _faded(color, shown), 3.0, true)

		for side: float in [-1.0, 1.0]:
			var tire := Rect2(at + reach * side - wheel * 0.5, wheel)
			var fill: Color = Color(HudStyle.ACCENT, 0.4 + 0.6 * shares[end]) if driven else RUBBER
			var edge: Color = Color.TRANSPARENT if driven else RUBBER_EDGE

			_box(canvas, tire, _faded(fill, shown), wheel.y * 0.35, _faded(edge, shown))

		_diff(canvas, at, tall * 0.013, graph["types"][end], _faded(color, shown), shown)

		var out: float = -1.0 if end == 0 else 1.0
		var align: float = 1.0 if end == 0 else 0.0
		var x: float = middle.x + (base + nose + tall * 0.035) * out

		var side_name: String = ["Front", "Rear"][end]
		var above := Vector2(x, middle.y - tall * 0.036)
		_write(canvas, side_name, HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), above, align)

		var percent: String = "%d%%" % roundi(shares[end] * 100.0)
		var ink: Color = TEXT_COLOR if driven else SOFT_COLOR
		var big := Vector2(x, middle.y)
		_write(canvas, percent, slanted, tall * 0.03, _faded(ink, shown), big, align)

		var type: String = graph["diffs"][end] if driven else "Not driven"
		var below := Vector2(x, middle.y + tall * 0.037)
		_write(canvas, type, HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), below, align)

	if both:
		var accent: Color = _faded(HudStyle.ACCENT, shown)
		_diff(canvas, middle, tall * 0.011, graph["types"][2], accent, shown)


static func _diff(
	canvas: Control,
	at: Vector2,
	radius: float,
	type: DifferentialConfig.Type,
	color: Color,
	shown: float,
) -> void:
	_dot(canvas, at, radius, _faded(HOLLOW, shown))
	_ring(canvas, at, radius, color, 2.0)

	match type:
		DifferentialConfig.Type.OPEN:
			pass

		DifferentialConfig.Type.LOCKED:
			_dot(canvas, at, radius * 0.64, color)

		_:
			_dot(canvas, at, radius * 0.3, color)


static func _dot(canvas: Control, at: Vector2, radius: float, color: Color) -> void:
	canvas.draw_circle(at, radius, color, true, -1.0, true)


static func _ring(canvas: Control, at: Vector2, radius: float, color: Color, wide: float) -> void:
	canvas.draw_circle(at, radius, color, false, wide, true)


static func _box(
	canvas: Control,
	rect: Rect2,
	color: Color,
	radius: float,
	edge: Color = Color.TRANSPARENT,
) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(roundi(radius))

	if edge.a > 0.0:
		box.border_color = edge
		box.set_border_width_all(1)

	canvas.draw_style_box(box, rect)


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

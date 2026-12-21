class_name StatusHud
extends CanvasLayer

const HEIGHT_SHARE: float = 0.26
const DIAL_PAD_SHARE: float = 0.035
const DRAW_LAYER: int = 5

const SHADE_SHARE: float = 1.7
const SHADE_COLOR: Color = Color(0.02, 0.03, 0.04)

const OUTLINE_COLOR: Color = Color(0.95, 0.96, 0.97, 0.7)

const OUTLINE_MIN_PX: float = 0.8
const OUTLINE_PER_UNIT: float = 1.2
const DETAIL_SHARE: float = 0.8

const FILL_ALPHA_HEALTHY: float = 0.12
const FILL_ALPHA_DAMAGED: float = 0.92
const FILL_ALPHA_SPAN: float = 0.25

const MAX_ALPHA: float = 0.9
const FADE_IN_S: float = 0.2
const HOLD_S: float = 4.0
const FADE_OUT_S: float = 1.2

const HEALTHY: Color = Color(0.95, 0.96, 0.97)

const RAMP_LEVELS: Array[float] = [0.0, 0.06, 0.2, 0.5, 0.9]
const RAMP_COLORS: Array[Color] = [
	HEALTHY,
	Color(0.96, 0.86, 0.5),
	Color(0.95, 0.76, 0.26),
	Color(0.94, 0.52, 0.2),
	Color(0.9, 0.28, 0.25),
]

const FADE_PER_S: float = 3.0

var _canvas: Control
var _shade: GradientTexture2D

var _shapes: Array[StatusShapes.Shape] = []
var _drawn: Array[PackedVector2Array] = []
var _lines: Array[Array] = []

var _target: PackedFloat32Array = PackedFloat32Array()
var _shown: PackedFloat32Array = PackedFloat32Array()

var _line_px: float = OUTLINE_MIN_PX
var _origin: Vector2 = Vector2.ZERO
var _hold_s: float = 0.0
var _alpha: float = 0.0


func _init() -> void:
	layer = DRAW_LAYER
	visible = false

	_shapes = StatusShapes.all()

	_target.resize(CarStatus.Item.COUNT)
	_shown.resize(CarStatus.Item.COUNT)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray(
		[Color(SHADE_COLOR, 0.42), Color(SHADE_COLOR, 0.26), Color(SHADE_COLOR, 0.0)],
	)

	_shade = GradientTexture2D.new()
	_shade.gradient = gradient
	_shade.fill = GradientTexture2D.FILL_RADIAL
	_shade.fill_from = Vector2(0.5, 0.5)
	_shade.fill_to = Vector2(1.0, 0.5)
	_shade.width = 128
	_shade.height = 128

	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_paint)
	add_child(_canvas)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()


func show_levels(levels: PackedFloat32Array, snap: bool = false) -> void:
	_target = levels.duplicate()

	if snap:
		_shown = _target.duplicate()
		_canvas.queue_redraw()


func hold() -> void:
	_hold_s = HOLD_S


func clear() -> void:
	_hold_s = 0.0
	_alpha = 0.0
	visible = false


func step(delta: float) -> void:
	if _hold_s > 0.0:
		_hold_s -= delta
		_alpha = minf(_alpha + delta / FADE_IN_S, 1.0)
	else:
		_alpha = maxf(_alpha - delta / FADE_OUT_S, 0.0)

	visible = _alpha > 0.0
	if not visible:
		return

	_canvas.modulate.a = smoothstep(0.0, 1.0, _alpha) * MAX_ALPHA

	var moved: bool = false

	for i in range(CarStatus.Item.COUNT):
		if _shown[i] != _target[i]:
			_shown[i] = move_toward(_shown[i], _target[i], FADE_PER_S * delta)
			moved = true

	if moved:
		_canvas.queue_redraw()


func color_of(level: float) -> Color:
	if level <= 0.0:
		return RAMP_COLORS[0]

	for i in range(1, RAMP_LEVELS.size()):
		if level <= RAMP_LEVELS[i]:
			var span: float = RAMP_LEVELS[i] - RAMP_LEVELS[i - 1]
			return RAMP_COLORS[i - 1].lerp(RAMP_COLORS[i], (level - RAMP_LEVELS[i - 1]) / span)

	return RAMP_COLORS[RAMP_COLORS.size() - 1]


func fill_of(level: float) -> Color:
	var fill: Color = color_of(level)
	fill.a = lerpf(
		FILL_ALPHA_HEALTHY,
		FILL_ALPHA_DAMAGED,
		clampf(level / FILL_ALPHA_SPAN, 0.0, 1.0),
	)

	return fill


func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var area: Rect2 = StatusShapes.bounds()
	var unit: float = roundf(view.y * HEIGHT_SHARE) / area.size.y

	var dial: float = roundf(view.y * GaugeHud.HEIGHT_SHARE)
	var margin: Vector2 = GaugeHud.MARGIN_PX + Vector2.ONE * dial * DIAL_PAD_SHARE

	_origin = area.position
	_canvas.size = (area.size * unit).round()
	_canvas.position = Vector2(margin.x, view.y - margin.y - _canvas.size.y).round()

	_line_px = maxf(OUTLINE_MIN_PX, OUTLINE_PER_UNIT * unit)

	_drawn.clear()
	_lines.clear()

	for shape in _shapes:
		var points: PackedVector2Array = _to_pixels(shape.outline, unit)

		_drawn.append(points)

		var strokes: Array[PackedVector2Array] = []
		for detail in shape.details:
			strokes.append(_to_pixels(detail, unit))

		_lines.append(strokes)

	_canvas.queue_redraw()


func _to_pixels(points: PackedVector2Array, unit: float) -> PackedVector2Array:
	var scaled: PackedVector2Array = PackedVector2Array()

	for point in points:
		scaled.append((point - _origin) * unit)

	return scaled


func _paint() -> void:
	if _drawn.is_empty():
		return

	var reach: Vector2 = _canvas.size * SHADE_SHARE
	_canvas.draw_texture_rect(_shade, Rect2((_canvas.size - reach) * 0.5, reach), false)

	for i in range(_drawn.size()):
		if _shown[i] < 0.0:
			continue

		var points: PackedVector2Array = _drawn[i]

		_canvas.draw_colored_polygon(points, fill_of(_shown[i]))

		var loop: PackedVector2Array = points.duplicate()
		loop.append(points[0])
		_canvas.draw_polyline(loop, OUTLINE_COLOR, _line_px, true)

		var strokes: Array = _lines[i]
		for stroke in strokes:
			_canvas.draw_polyline(stroke, OUTLINE_COLOR, _line_px * DETAIL_SHARE, true)

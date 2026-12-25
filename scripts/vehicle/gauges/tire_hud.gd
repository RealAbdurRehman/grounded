class_name TireHud
extends CanvasLayer

signal toggled(open: bool)

const DRAW_LAYER: int = 4

const OPEN_KEY: Key = KEY_TAB
const TIRE_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4]
const ALL_KEY: Key = KEY_5

const LABELS: Array[String] = ["FL", "FR", "RL", "RR"]
const NAMES: Array[String] = ["Front left", "Front right", "Rear left", "Rear right"]

const SIDE_SHARE: float = 0.075
const CARD_SHARE: float = 0.225
const GAP_SHARE: float = 0.034
const SHADE_SHARE: float = 0.62

const HEAD_SHARE: float = 0.052
const LINE_SHARE: float = 0.04
const KEY_GAP_SHARE: float = 0.014
const BETWEEN_SHARE: float = 0.09

const FOOT_SHARE: float = 0.915
const FOOT_GAP_SHARE: float = 0.06

const HEAD_CAP_SHARE: float = 0.022
const CAP_SHARE: float = 0.017

const TIRE_SHARE: Vector2 = Vector2(0.044, 0.152)
const TIRE_ROUND: float = 0.3

const KEY_TALL: float = 1.9
const KEY_PAD: float = 0.9
const KEY_ROUND: float = 0.4
const KEY_CAP: float = 0.85

const ROWS: int = 4

const FADE_S: float = 0.18
const REFRESH_S: float = 0.1

const COLD_PART: float = -0.5
const HOT_PART: float = 0.5
const OVERHEATED_PART: float = 1.0

const LOW_AIR: float = 0.99

const PSI_PER_KPA: float = 0.1450377
const BAR_PER_KPA: float = 0.01

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.94)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.62)

const EDGE_COLOR: Color = Color(HudStyle.INK, 0.34)
const OUTLINE_COLOR: Color = Color(HudStyle.INK, 0.7)

const COLD_COLOR: Color = Color(0.52, 0.74, 0.96)
const BAD_COLOR: Color = Color(0.93, 0.36, 0.3)

const GOOD_FILL_ALPHA: float = 0.2
const COLD_FILL_ALPHA: float = 0.45
const FILL_ALPHA: float = 0.75

var _car: Vehicle
var _canvas: Control

var _slanted: FontVariation

var _shade_left: GradientTexture2D
var _shade_right: GradientTexture2D

var _shade_spot: GradientTexture2D
var _shine: GradientTexture2D

var _key_box: StyleBoxFlat = HudStyle.key_box()
var _edge: StyleBoxFlat = HudStyle.key_box()
var _fill: StyleBoxFlat = StyleBoxFlat.new()

var _open: bool = false
var _shown: float = 0.0
var _refresh_s: float = 0.0


func _init(car: Vehicle) -> void:
	_car = car

	layer = DRAW_LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

	_slanted = HudStyle.slanted()

	_shade_left = HudStyle.gradient(
		Color(HudStyle.SHADE, 0.68),
		Color(HudStyle.SHADE, 0.5),
		0.55,
	)
	_shade_right = _shade_left.duplicate()
	_shade_right.fill_from = Vector2(1.0, 0.0)
	_shade_right.fill_to = Vector2.ZERO

	_shade_spot = HudStyle.gradient(
		Color(HudStyle.SHADE, 0.5),
		Color(HudStyle.SHADE, 0.3),
		0.5,
		true,
	)
	_shine = HudStyle.gradient(Color(1.0, 1.0, 1.0, 0.16), Color(1.0, 1.0, 1.0, 0.06), 0.55)

	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_paint)
	add_child(_canvas)

	set_process(false)


func _ready() -> void:
	_car.visibility_changed.connect(_on_car_visibility_changed)


func _process(delta: float) -> void:
	var wanted: bool = _open and not get_tree().paused

	_shown = move_toward(_shown, 1.0 if wanted else 0.0, delta / FADE_S)
	_canvas.modulate.a = smoothstep(0.0, 1.0, _shown)

	visible = _shown > 0.0
	set_process(_open or visible)

	_refresh_s -= delta
	if _refresh_s <= 0.0:
		_refresh_s = REFRESH_S
		_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	if key.alt_pressed or key.ctrl_pressed or key.meta_pressed:
		return

	if get_tree().paused or not _car.visible or _car.has_node(^"Loading"):
		return

	var at: int = TIRE_KEYS.find(key.physical_keycode)

	if key.physical_keycode == OPEN_KEY:
		_set_open(not _open)

	elif _open and at >= 0:
		_repair(LABELS[at])

	elif _open and key.physical_keycode == ALL_KEY:
		for label in LABELS:
			_repair(label)

	else:
		return

	_refresh_s = 0.0
	get_viewport().set_input_as_handled()


func _set_open(open: bool) -> void:
	if open == _open:
		return

	_open = open
	set_process(true)
	toggled.emit(open)


func _on_car_visibility_changed() -> void:
	if _car.visible:
		return

	_set_open(false)
	_shown = 0.0
	visible = false
	set_process(false)


func _wheel(label: String) -> Wheel:
	for wheel in _car.wheels:
		if wheel.label == label:
			return wheel

	return null


func _repair(label: String) -> void:
	var wheel: Wheel = _wheel(label)
	if wheel != null:
		_car.repair_tire(wheel)


func _paint() -> void:
	var view: Vector2 = _canvas.size
	var tall: float = view.y

	var side: float = roundf(tall * SIDE_SHARE)
	var wide: float = roundf(tall * CARD_SHARE)
	var gap: float = tall * GAP_SHARE
	var tire: Vector2 = tall * TIRE_SHARE

	var head: float = tall * HEAD_SHARE
	var rows: float = tall * LINE_SHARE * ROWS

	var card: float = head + rows + tall * (KEY_GAP_SHARE + LINE_SHARE)
	var between: float = tall * BETWEEN_SHARE
	var top: float = roundf((tall - card * 2.0 - between) * 0.5)

	var shade: float = tall * SHADE_SHARE
	_canvas.draw_texture_rect(_shade_left, Rect2(0.0, 0.0, shade, tall), false)
	_canvas.draw_texture_rect(_shade_right, Rect2(view.x - shade, 0.0, shade, tall), false)

	for i in LABELS.size():
		var wheel: Wheel = _wheel(LABELS[i])
		if wheel == null:
			continue

		var on_right: bool = i % 2 == 1
		var at := Vector2(view.x - side - wide if on_right else side, top)
		if i >= 2:
			at.y += card + between

		var icon := Rect2(
			Vector2(
				at.x - gap - tire.x if on_right else at.x + wide + gap,
				at.y + head + (rows - tire.y) * 0.5,
			).round(),
			tire.round(),
		)

		_card(i, wheel, at, wide, icon)

	_footer(view)


func _card(index: int, wheel: Wheel, at: Vector2, wide: float, icon: Rect2) -> void:
	var tall: float = _canvas.size.y

	var line: float = tall * LINE_SHARE
	var head: float = tall * HEAD_SHARE

	var cap: float = tall * CAP_SHARE
	var head_cap: float = tall * HEAD_CAP_SHARE

	var right: float = at.x + wide

	var status: Array = _status(wheel)
	var color: Color = status[1]

	var middle: float = at.y + head * 0.3
	_write(NAMES[index], _slanted, head_cap, HudStyle.ACCENT, Vector2(at.x, middle))
	_write(status[0], _slanted, head_cap, color, Vector2(right, middle), 1.0)
	_rule(Vector2(at.x, at.y + head * 0.75), wide)

	middle = at.y + head + line * 0.5

	for row in _readings(wheel):
		_write(row[0], HudStyle.FONT, cap, SOFT_COLOR, Vector2(at.x, middle))
		_write(row[1], HudStyle.FONT, cap, row[2], Vector2(right, middle), 1.0)
		middle += line

	middle += tall * KEY_GAP_SHARE
	var after: float = _key(str(index + 1), Vector2(at.x, middle), cap)
	_write("Repair", HudStyle.FONT, cap, SOFT_COLOR, Vector2(after + cap * 0.6, middle))

	_tire(icon, wheel, color)


func _footer(view: Vector2) -> void:
	var cap: float = view.y * CAP_SHARE

	var space: float = cap * 0.6
	var gap: float = view.y * FOOT_GAP_SHARE

	var close: float = _key_wide("Tab", cap) + space + _width("Close", cap)
	var all: float = _key_wide("5", cap) + space + _width("Repair all", cap)
	var across: float = close + gap + all

	var middle := Vector2(view.x * 0.5, roundf(view.y * FOOT_SHARE))

	var shade := Vector2(across * 2.2, cap * 6.5)
	_canvas.draw_texture_rect(_shade_spot, Rect2(middle - shade * 0.5, shade), false)

	var at := Vector2(middle.x - across * 0.5, middle.y)

	var after: float = _key("Tab", at, cap)
	_write("Close", HudStyle.FONT, cap, TEXT_COLOR, Vector2(after + space, at.y))

	at.x += close + gap

	after = _key("5", at, cap)
	_write("Repair all", HudStyle.FONT, cap, TEXT_COLOR, Vector2(after + space, at.y))


func _status(wheel: Wheel) -> Array:
	if wheel.detached:
		return ["Missing", BAD_COLOR]

	if wheel.inflation.flat > 0.0:
		return ["Flat", BAD_COLOR]

	if wheel.inflation.air_left < LOW_AIR:
		return ["Low air", HudStyle.ACCENT]

	var tire: Tire = wheel.tire_model

	if _wears(wheel) and _tread_mm(wheel) <= tire.measured_tread_mm:
		return ["Worn", HudStyle.ACCENT]

	if _heats(wheel):
		var off: float = _off_temperature(tire, wheel.thermal.tread_c)
		if off < COLD_PART:
			return ["Cold", COLD_COLOR]

		if off > OVERHEATED_PART:
			return ["Too hot", BAD_COLOR]

		if off > HOT_PART:
			return ["Hot", HudStyle.ACCENT]

	return ["Good", TEXT_COLOR]


func _readings(wheel: Wheel) -> Array[Array]:
	var tread: String = "Off"
	if _wears(wheel):
		tread = "%d%%" % roundi((1.0 - wheel.wear.worn_fraction) * 100.0)

	var imperial: bool = GameSettings.speed_unit() == "mph"

	var kpa: float = wheel.inflation.gauge_kpa
	var pressure: String = (
		"%d psi" % roundi(kpa * PSI_PER_KPA) if imperial else "%.2f bar" % (kpa * BAR_PER_KPA)
	)

	var grip: float = (
		wheel.thermal.grip_factor * wheel.inflation.grip_factor * wheel.wear.grip_factor
	)

	var rows: Array[Array] = [
		["Tread", tread, TEXT_COLOR],
		_heat_row(wheel, imperial),
		["Pressure", pressure, TEXT_COLOR],
		["Grip", "%d%%" % roundi(grip * 100.0), TEXT_COLOR],
	]

	if wheel.detached:
		for row in rows:
			row[1] = "-"
			row[2] = SOFT_COLOR

	return rows


func _heat_row(wheel: Wheel, imperial: bool) -> Array:
	if not _heats(wheel):
		return ["Temperature", "Off", SOFT_COLOR]

	var celsius: float = wheel.thermal.tread_c
	var degrees: String = (
		"%d °F" % roundi(celsius * 1.8 + 32.0) if imperial else "%d °C" % roundi(celsius)
	)

	var off: float = _off_temperature(wheel.tire_model, celsius)
	var color: Color = TEXT_COLOR

	if off < COLD_PART:
		color = COLD_COLOR
	elif off > OVERHEATED_PART:
		color = BAD_COLOR
	elif off > HOT_PART:
		color = HudStyle.ACCENT

	return ["Temperature", degrees, color]


func _off_temperature(tire: Tire, celsius: float) -> float:
	return (celsius - tire.optimal_temp_c) / maxf(tire.grip_window_c, 1.0)


func _wears(wheel: Wheel) -> bool:
	return wheel.tire_model.wear_enabled and GameSettings.tire_wear_rate() > 0.0


func _heats(wheel: Wheel) -> bool:
	return wheel.tire_model.temperature_enabled and GameSettings.tire_heat()


func _tread_mm(wheel: Wheel) -> float:
	return (1.0 - wheel.wear.worn_fraction) * wheel.tire_model.new_tread_mm


func _tire(rect: Rect2, wheel: Wheel, color: Color) -> void:
	var radius: int = roundi(rect.size.x * TIRE_ROUND)

	if not wheel.detached:
		var share: float = 1.0 - wheel.wear.worn_fraction if _wears(wheel) else 1.0

		var inside: Rect2 = rect.grow(-2.0)
		var high: float = roundf(inside.size.y * share)
		var filled := Rect2(inside.position.x, inside.end.y - high, inside.size.x, high)

		var top_radius: int = radius if high >= inside.size.y - 1.0 else 0

		var alpha: float = FILL_ALPHA
		if color == TEXT_COLOR:
			alpha = GOOD_FILL_ALPHA
		elif color == COLD_COLOR:
			alpha = COLD_FILL_ALPHA

		_fill.bg_color = Color(color, alpha)
		_fill.set_corner_radius_all(radius)
		_fill.corner_radius_top_left = top_radius
		_fill.corner_radius_top_right = top_radius
		_canvas.draw_style_box(_fill, filled)

		for part in [1.0, 2.0]:
			var x: float = roundf(rect.position.x + rect.size.x * part / 3.0)
			_canvas.draw_line(
				Vector2(x, rect.position.y + radius),
				Vector2(x, rect.end.y - radius),
				EDGE_COLOR,
				1.0,
			)

	_edge.border_color = BAD_COLOR if wheel.detached else OUTLINE_COLOR
	_edge.set_corner_radius_all(radius)
	_canvas.draw_style_box(_edge, rect)


func _rule(at: Vector2, wide: float) -> void:
	_canvas.draw_texture_rect(_shine, Rect2(at.x, roundf(at.y), wide, 1.0), false)


func _key_wide(label: String, cap: float) -> float:
	var wide: float = _width(label, cap * KEY_CAP) + cap * KEY_PAD

	return roundf(maxf(wide, cap * KEY_TALL))


func _key(label: String, at: Vector2, cap: float) -> float:
	var tall: float = roundf(cap * KEY_TALL)

	var key := Rect2(Vector2(at.x, at.y - tall * 0.5).round(), Vector2(_key_wide(label, cap), tall))

	_key_box.border_color = EDGE_COLOR
	_key_box.set_corner_radius_all(roundi(cap * KEY_ROUND))
	_canvas.draw_style_box(_key_box, key)

	var middle := Vector2(key.get_center().x, at.y)
	_write(label, HudStyle.FONT, cap * KEY_CAP, TEXT_COLOR, middle, 0.5)

	return key.end.x


func _width(text: String, cap: float) -> float:
	return HudStyle.text_width(text, HudStyle.FONT, cap)


func _write(
	text: String,
	font: Font,
	cap: float,
	color: Color,
	at: Vector2,
	align: float = 0.0,
) -> void:
	var from := Vector2(at.x - HudStyle.text_width(text, font, cap) * align, at.y + cap * 0.5)

	_canvas.draw_string(
		font,
		from,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		HudStyle.font_size(cap),
		color,
	)

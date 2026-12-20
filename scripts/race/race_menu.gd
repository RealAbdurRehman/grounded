class_name RaceMenu
extends CanvasLayer

signal chosen(id: StringName)

const FONT: Font = preload("res://assets/fonts/roboto_condensed/RobotoCondensed-Medium.ttf")

const DRAW_LAYER: int = 10
const CAP_PER_SIZE: float = 0.711
const SLANT: float = 0.2

const LAPS: Array[int] = [1, 3, 5]

const LABELS: Dictionary = {
	&"laps": "Laps",
	&"traffic": "Traffic",
	&"start": "Start",
	&"back": "Back",
	&"resume": "Resume",
	&"restart": "Restart",
	&"quit": "Quit race",
}

const LEFT_SHARE: float = 0.085
const COLUMN_SHARE: float = 0.3
const ROW_SHARE: float = 0.054
const PAD_SHARE: float = 0.022
const GAP_SHARE: float = 0.02
const SHADE_SHARE: float = 1.05

const TITLE_CAP_SHARE: float = 0.038
const TEXT_CAP_SHARE: float = 0.017
const DOT_SHARE: float = 0.0038

const COUNT_CAP_SHARE: float = 0.085
const COUNT_DOWN_SHARE: float = 0.24

const PROMPT_DOWN_SHARE: float = 0.87

const FLASH_S: float = 1.0
const FLASH_FADE_S: float = 0.3
const FADE_IN_S: float = 0.18

const ACCENT_COLOR: Color = Color(0.95, 0.76, 0.26)
const TEXT_COLOR: Color = Color(0.95, 0.96, 0.97, 0.94)
const SOFT_COLOR: Color = Color(0.95, 0.96, 0.97, 0.66)
const OFF_COLOR: Color = Color(0.95, 0.96, 0.97, 0.3)

var _canvas: Control
var _box: StyleBoxFlat = StyleBoxFlat.new()
var _slanted: FontVariation

var _shade_side: GradientTexture2D
var _shade_spot: GradientTexture2D
var _shine: GradientTexture2D

var _title: String = ""
var _rows: Array[StringName] = []
var _row_rects: Array[Rect2] = []
var _picked: int = 0

var _laps_at: int = 1
var _traffic_wanted: bool = false
var _traffic_allowed: bool = false

var _prompt: String = ""
var _flash: String = ""
var _flash_s: float = 0.0
var _shown_s: float = 0.0

var _mouse_was: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _init() -> void:
	layer = DRAW_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS

	_slanted = FontVariation.new()
	_slanted.base_font = FONT
	_slanted.variation_transform = Transform2D(Vector2(1.0, SLANT), Vector2(0.0, 1.0), Vector2.ZERO)

	_shade_side = _gradient(Color(0.02, 0.03, 0.04, 0.6), Color(0.02, 0.03, 0.04, 0.38), 0.45)
	_shade_spot = _gradient(Color(0.02, 0.03, 0.04, 0.5), Color(0.02, 0.03, 0.04, 0.3), 0.5)
	_shade_spot.fill = GradientTexture2D.FILL_RADIAL
	_shade_spot.fill_from = Vector2(0.5, 0.5)
	_shade_spot.fill_to = Vector2(1.0, 0.5)
	_shine = _gradient(Color(1.0, 1.0, 1.0, 0.16), Color(1.0, 1.0, 1.0, 0.06), 0.55)

	_box.draw_center = false
	_box.set_border_width_all(1)

	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_on_gui_input)
	add_child(_canvas)


func _process(delta: float) -> void:
	if _shown_s < FADE_IN_S:
		_shown_s += delta
		_canvas.queue_redraw()

	if _flash_s > 0.0 and not get_tree().paused:
		_flash_s -= delta
		_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return

	if event.is_action_pressed("throttle"):
		_pick(posmod(_picked - 1, _rows.size()))
	elif event.is_action_pressed("brake"):
		_pick(posmod(_picked + 1, _rows.size()))
	elif event.is_action_pressed("steer_left"):
		_change(-1)
	elif event.is_action_pressed("steer_right"):
		_change(1)
	elif event.is_action_pressed("race_menu"):
		get_viewport().set_input_as_handled()
		_press()

		return

	elif event.is_action_pressed("ui_cancel"):
		close()
	else:
		return

	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	close()


func is_open() -> bool:
	return not _rows.is_empty()


func laps() -> int:
	return LAPS[_laps_at]


func traffic_on() -> bool:
	return _traffic_wanted and _traffic_allowed


func open_setup(traffic_allowed: bool) -> void:
	_traffic_allowed = traffic_allowed
	_open("Race", [&"laps", &"traffic", &"start", &"back"], 2)


func open_pause(title: String) -> void:
	_open(title.capitalize(), [&"resume", &"restart", &"quit"], 0)


func close() -> void:
	if not is_open():
		return

	_rows = []
	_shown_s = 0.0
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.queue_redraw()

	Input.mouse_mode = _mouse_was
	get_tree().paused = false


func prompt(text: String) -> void:
	if text == _prompt:
		return

	_prompt = text
	_shown_s = 0.0
	_canvas.queue_redraw()


func flash(text: String) -> void:
	_flash = text
	_flash_s = FLASH_S
	_canvas.queue_redraw()


func _open(title: String, rows: Array[StringName], picked: int) -> void:
	_title = title
	_rows = rows
	_picked = picked
	_row_rects.clear()
	_shown_s = 0.0

	_mouse_was = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.queue_redraw()

	get_tree().paused = true


func _pick(at: int) -> void:
	_picked = at
	_canvas.queue_redraw()


func _change(step: int) -> void:
	match _rows[_picked]:
		&"laps":
			_laps_at = posmod(_laps_at + step, LAPS.size())

		&"traffic":
			if _traffic_allowed:
				_traffic_wanted = not _traffic_wanted

	_canvas.queue_redraw()


func _press() -> void:
	var id: StringName = _rows[_picked]

	match id:
		&"laps", &"traffic":
			_change(1)

		&"back", &"resume":
			close()

		_:
			close()
			chosen.emit(id)


func _on_gui_input(event: InputEvent) -> void:
	if not is_open() or not event is InputEventMouse:
		return

	for i in _row_rects.size():
		if not _row_rects[i].has_point(event.position):
			continue

		if event is InputEventMouseMotion and i != _picked:
			_pick(i)
		elif (
			event is InputEventMouseButton and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
		):
			_canvas.accept_event()
			_pick(i)
			_press()

		return


func _draw_canvas() -> void:
	var view: Vector2 = _canvas.size
	var shown: float = smoothstep(0.0, FADE_IN_S, _shown_s)

	if is_open():
		_draw_panel(view, shown)

		return

	if not _prompt.is_empty():
		_draw_prompt(view, shown)

	if _flash_s > 0.0 and not _flash.is_empty():
		_draw_flash(view)


func _draw_panel(view: Vector2, shown: float) -> void:
	var left: float = view.y * LEFT_SHARE
	var wide: float = view.y * COLUMN_SHARE
	var row_tall: float = view.y * ROW_SHARE
	var pad: float = view.y * PAD_SHARE
	var gap: float = view.y * GAP_SHARE
	var title_cap: float = view.y * TITLE_CAP_SHARE

	_canvas.draw_texture_rect(
		_shade_side,
		Rect2(0.0, 0.0, view.y * SHADE_SHARE, view.y),
		false,
		Color(1.0, 1.0, 1.0, shown),
	)

	var tall: float = title_cap + gap * 2.0 + row_tall * _rows.size()
	if _rows.has(&"start"):
		tall += gap

	var top: float = roundf((view.y - tall) * 0.5)
	left -= (1.0 - shown) * gap

	_write(
		_title,
		_slanted,
		title_cap,
		_faded(TEXT_COLOR, shown),
		Vector2(left, top + title_cap * 0.5),
		0.0,
	)

	top += title_cap + gap
	_canvas.draw_texture_rect(
		_shine,
		Rect2(left, roundf(top), wide, 1.0),
		false,
		Color(1.0, 1.0, 1.0, shown),
	)
	top += gap

	_row_rects.clear()

	for i in _rows.size():
		if _rows[i] == &"start":
			top += gap

		var row := Rect2(left - pad, top, wide + pad * 2.0, row_tall)
		_row_rects.append(row)

		if i == _picked:
			_canvas.draw_texture_rect(_shine, row, false, Color(1.0, 1.0, 1.0, shown))
			_canvas.draw_circle(
				Vector2(row.position.x + pad * 0.45, row.get_center().y),
				view.y * DOT_SHARE,
				_faded(ACCENT_COLOR, shown),
				true,
				-1.0,
				true,
			)

		_draw_row(_rows[i], view, Vector2(left, row.get_center().y), wide, i == _picked, shown)
		top += row_tall


func _draw_row(
	id: StringName,
	view: Vector2,
	at: Vector2,
	wide: float,
	picked: bool,
	shown: float,
) -> void:
	var cap: float = view.y * TEXT_CAP_SHARE
	var color: Color = TEXT_COLOR if picked else SOFT_COLOR

	if id == &"start":
		color = ACCENT_COLOR

	_write(LABELS[id], FONT, cap, _faded(color, shown), at, 0.0)

	if id != &"laps" and id != &"traffic":
		return

	var value: String = str(laps())
	if id == &"traffic":
		value = "None" if not _traffic_allowed else ("On" if _traffic_wanted else "Off")
		if not _traffic_allowed:
			color = OFF_COLOR

	var room: float = cap * 4.2
	var middle := Vector2(at.x + wide - room * 0.5, at.y)

	_write(value, FONT, cap, _faded(color, shown), middle, 0.5)

	if not picked or color == OFF_COLOR:
		return

	_write("‹", FONT, cap * 1.25, _faded(SOFT_COLOR, shown), middle - Vector2(room * 0.5, 0.0), 0.0)
	_write("›", FONT, cap * 1.25, _faded(SOFT_COLOR, shown), middle + Vector2(room * 0.5, 0.0), 1.0)


func _draw_prompt(view: Vector2, shown: float) -> void:
	var cap: float = view.y * TEXT_CAP_SHARE
	var key_cap: float = cap * 0.78

	var key_wide: float = _width("ENTER", FONT, key_cap) + cap * 1.2
	var word_wide: float = _width(_prompt, _slanted, cap)
	var gap: float = cap * 0.85
	var across: float = key_wide + gap + word_wide

	var middle := Vector2(view.x * 0.5, view.y * PROMPT_DOWN_SHARE)
	var shade := Vector2(across * 2.6, cap * 6.5)

	_canvas.draw_texture_rect(
		_shade_spot,
		Rect2(middle - shade * 0.5, shade),
		false,
		Color(1.0, 1.0, 1.0, shown),
	)

	var key := Rect2(
		Vector2(middle.x - across * 0.5, middle.y - cap * 1.05).round(),
		Vector2(key_wide, cap * 2.1).round(),
	)
	_box.border_color = _faded(Color(SOFT_COLOR, 0.5), shown)
	_box.set_corner_radius_all(roundi(cap * 0.45))
	_canvas.draw_style_box(_box, key)

	_write("ENTER", FONT, key_cap, _faded(TEXT_COLOR, shown), key.get_center(), 0.5)
	_write(_prompt, _slanted, cap, _faded(TEXT_COLOR, shown), Vector2(key.end.x + gap, middle.y), 0.0)


func _draw_flash(view: Vector2) -> void:
	var fade_in: float = clampf((FLASH_S - _flash_s) / FADE_IN_S, 0.0, 1.0)
	var fade_out: float = clampf(_flash_s / FLASH_FADE_S, 0.0, 1.0)

	_write(
		_flash,
		_slanted,
		view.y * COUNT_CAP_SHARE,
		_faded(ACCENT_COLOR if _flash == "GO" else TEXT_COLOR, fade_in * fade_out),
		Vector2(view.x * 0.5, view.y * COUNT_DOWN_SHARE),
		0.5,
	)


func _gradient(from: Color, middle: Color, at: float) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, at, 1.0])
	gradient.colors = PackedColorArray([from, middle, Color(middle, 0.0)])

	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128

	return texture


func _faded(color: Color, alpha: float) -> Color:
	return Color(color, color.a * alpha)


func _size(cap: float) -> int:
	return roundi(cap / CAP_PER_SIZE)


func _width(text: String, font: Font, cap: float) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _size(cap)).x


func _write(text: String, font: Font, cap: float, color: Color, at: Vector2, align: float) -> void:
	var from := Vector2(at.x - _width(text, font, cap) * align, at.y + cap * 0.5)

	_canvas.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _size(cap), color)

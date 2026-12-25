class_name RaceMenu
extends CanvasLayer

signal chosen(id: StringName)

const DRAW_LAYER: int = 10

const LAPS: Array[int] = [1, 3, 5]
const MOST_OPPONENTS: int = 5

const VALUE_ROWS: Array[StringName] = [&"laps", &"opponents", &"difficulty", &"traffic", &"drivers"]

const LABELS: Dictionary = {
	&"laps": "Laps",
	&"opponents": "Opponents",
	&"difficulty": "Difficulty",
	&"traffic": "AI cars",
	&"drivers": "Drivers",
	&"start": "Start",
	&"back": "Back",
	&"resume": "Resume",
	&"restart": "Restart",
	&"quit": "Quit race",
	&"roam": "Free roam",
	&"menu": "Main menu",
	&"controls": "Controls",
	&"settings": "Settings",
	&"exit": "Quit game",
}

const LEFT_SHARE: float = 0.085
const COLUMN_SHARE: float = 0.3
const RESULT_SHARE: float = 0.5

const ENTRY_SHARE: float = 0.034
const ROW_SHARE: float = 0.054

const PAD_SHARE: float = 0.022
const GAP_SHARE: float = 0.02

const SHADE_SHARE: float = 1.05

const TITLE_CAP_SHARE: float = 0.038
const TEXT_CAP_SHARE: float = 0.017
const DOT_SHARE: float = 0.0038

const VALUE_ROOM: float = 5.8
const PLACE_ROOM: float = 2.0

const COUNT_CAP_SHARE: float = 0.085
const COUNT_DOWN_SHARE: float = 0.24

const PROMPT_DOWN_SHARE: float = 0.87

const FLASH_S: float = 1.0
const FLASH_FADE_S: float = 0.3

const FADE_IN_S: float = 0.18
const HUD_FADE_S: float = 0.25

const SHEET_SHADE: float = 0.76

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.94)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.66)
const OFF_COLOR: Color = Color(HudStyle.INK, 0.3)

var _canvas: Control
var _box: StyleBoxFlat = HudStyle.key_box()
var _slanted: FontVariation

var _title_share: float = TITLE_CAP_SHARE
var _column_share: float = COLUMN_SHARE

var _shade_side: GradientTexture2D
var _shade_spot: GradientTexture2D
var _shine: GradientTexture2D

var _title: String = ""
var _rows: Array[StringName] = []

var _row_rects: Array[Rect2] = []
var _zone_rects: Array[Rect2] = []

var _picked: int = 0

var _times: Array[PackedStringArray] = []
var _standings: Array[PackedStringArray] = []
var _own: int = 0

var _laps_at: int = 1
var _opponents: int = 3
var _level: int = RaceDifficulty.Level.MEDIUM

var _racing_allowed: bool = false

var _prompt: String = ""
var _flash: String = ""
var _flash_s: float = 0.0

var _shown_s: float = 0.0
var _leaving_s: float = 0.0
var _hud_share: float = 1.0
var _covered: bool = false

var _is_open: bool = false
var _sheet: bool = false
var _back: Callable

var _settings: bool = false
var _drag: int = -1

var _mouse_was: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _init() -> void:
	layer = DRAW_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS

	_slanted = HudStyle.slanted()

	_shade_side = HudStyle.gradient(Color(HudStyle.SHADE, 0.6), Color(HudStyle.SHADE, 0.38), 0.45)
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
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_on_gui_input)
	add_child(_canvas)


func _process(delta: float) -> void:
	if _shown_s < FADE_IN_S:
		_shown_s += delta
		_canvas.queue_redraw()

	if _leaving_s > 0.0:
		_leaving_s -= delta
		_canvas.queue_redraw()

	if _flash_s > 0.0 and not get_tree().paused:
		_flash_s -= delta
		_canvas.queue_redraw()

	_fade_hud(delta)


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
		_cancel()
	else:
		return

	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	close()


func is_open() -> bool:
	return _is_open


func laps() -> int:
	return LAPS[_laps_at]


func opponents() -> int:
	return _opponents if _racing_allowed else 0


func difficulty() -> int:
	return _level


func open_setup(racing_allowed: bool) -> void:
	_racing_allowed = racing_allowed
	_open("Race", [&"laps", &"opponents", &"difficulty", &"start", &"back"], 3)


func open_pause(racing: bool) -> void:
	var rows: Array[StringName] = [&"resume"]
	if racing:
		rows.append_array([&"restart", &"quit"])

	rows.append_array([&"settings", &"controls", &"menu"])
	_add_exit(rows)
	_open("Paused", rows, 0)


func open_results(
	title: String,
	times: Array[PackedStringArray],
	standings: Array[PackedStringArray],
	own: int,
) -> void:
	_open(title, [&"restart", &"roam"], 0)
	_times = times
	_standings = standings
	_own = own


func close() -> void:
	if not is_open():
		return

	_is_open = false
	_leaving_s = FADE_IN_S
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


func cover_hud(covered: bool) -> void:
	_covered = covered


func _open(title: String, rows: Array[StringName], picked: int) -> void:
	_title = title
	_rows = rows
	_picked = picked
	_sheet = false
	_settings = false
	_drag = -1
	_times = []
	_standings = []
	_row_rects.clear()
	_zone_rects.clear()
	_shown_s = 0.0
	_leaving_s = 0.0

	if not _is_open:
		_is_open = true
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.queue_redraw()

	get_tree().paused = true


func _add_exit(rows: Array[StringName]) -> void:
	if not OS.has_feature("web"):
		rows.append(&"exit")


func _open_controls() -> void:
	_back = _open.bind(_title, _rows, _picked)
	_open("Controls", [&"back"], 0)
	_sheet = true


func _open_settings() -> void:
	_back = _open.bind(_title, _rows, _picked)

	var rows: Array[StringName] = SettingsSheet.ids()
	rows.append(&"back")

	_open("Settings", rows, 0)
	_sheet = true
	_settings = true


func _step_setting(id: StringName, step: int) -> void:
	var to: int = GameSettings.value(id) + step
	if not GameSettings.is_volume(id):
		to = posmod(to, GameSettings.most(id) + 1)

	GameSettings.change(id, to, get_tree())
	_canvas.queue_redraw()


func _slide(x: float) -> void:
	var share: float = SettingsSheet.share_at(_zone_rects[_drag], _canvas.size.y, x)
	var to: int = roundi(share * GameSettings.VOLUME_STEPS)

	GameSettings.change(_rows[_drag], to, get_tree())
	_canvas.queue_redraw()


func _fade_hud(delta: float) -> void:
	var hidden: bool = _is_open or _covered
	var share: float = move_toward(_hud_share, 0.0 if hidden else 1.0, delta / HUD_FADE_S)
	if share == _hud_share and not _covered:
		return

	_hud_share = share
	_canvas.queue_redraw()
	get_tree().call_group(HudStyle.GROUP, &"fade", smoothstep(0.0, 1.0, share))


func _pick(at: int) -> void:
	_picked = at
	_canvas.queue_redraw()


func _change(step: int) -> void:
	var id: StringName = _rows[_picked]
	if GameSettings.has(id):
		_step_setting(id, step)
		return

	if not _can_step(id, step):
		return

	match id:
		&"laps":
			_laps_at += step

		&"opponents":
			_opponents += step

		&"difficulty":
			_level += step

	_canvas.queue_redraw()


func _usable(id: StringName) -> bool:
	return _racing_allowed or id == &"laps"


func _value(id: StringName) -> int:
	match id:
		&"laps":
			return _laps_at

		&"opponents":
			return _opponents

	return _level


func _most(id: StringName) -> int:
	match id:
		&"laps":
			return LAPS.size() - 1

		&"opponents":
			return MOST_OPPONENTS

	return RaceDifficulty.NAMES.size() - 1


func _can_step(id: StringName, step: int) -> bool:
	if not VALUE_ROWS.has(id) or not _usable(id):
		return false

	return clampi(_value(id) + step, 0, _most(id)) != _value(id)


func _text(id: StringName) -> String:
	match id:
		&"laps":
			return str(laps())

		&"opponents":
			return str(_opponents) if _racing_allowed and _opponents > 0 else "None"

	return RaceDifficulty.NAMES[_level] if _racing_allowed else "-"


func _cancel() -> void:
	if _sheet:
		_back.call()
	else:
		close()


func _label(id: StringName) -> String:
	return LABELS[id]


func _press() -> void:
	var id: StringName = _rows[_picked]
	if GameSettings.has(id):
		if not GameSettings.is_volume(id):
			_step_setting(id, 1)

		return

	match id:
		&"laps", &"opponents", &"difficulty", &"traffic", &"drivers":
			_pick(_rows.find(&"start"))

		&"resume":
			close()

		&"back":
			_cancel()

		&"controls":
			_open_controls()

		&"settings":
			_open_settings()

		&"exit":
			get_tree().quit()

		_:
			close()
			chosen.emit(id)


func _on_gui_input(event: InputEvent) -> void:
	if not is_open() or not event is InputEventMouse:
		return

	if _drag >= 0:
		var motion := event as InputEventMouseMotion
		if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_slide(motion.position.x)
			return

		_drag = -1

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
			_click(i, event.position)

		return


func _click(at: int, point: Vector2) -> void:
	_pick(at)

	var id: StringName = _rows[at]
	if GameSettings.has(id):
		if not _zone_rects[at].has_point(point):
			return

		if GameSettings.is_volume(id):
			_drag = at
			_slide(point.x)
		else:
			_step_setting(id, 1 if point.x > _zone_rects[at].get_center().x else -1)

		return

	if not VALUE_ROWS.has(id):
		_press()

		return

	var zone: Rect2 = _zone_rects[at]
	if zone.has_point(point):
		_change(1 if point.x > zone.get_center().x else -1)


func _draw_canvas() -> void:
	var view: Vector2 = _canvas.size
	var shown: float = smoothstep(0.0, FADE_IN_S, _shown_s)
	var beneath: float = smoothstep(0.0, 1.0, _hud_share)

	if not _prompt.is_empty():
		_draw_prompt(view, beneath if is_open() else shown * beneath)

	if _flash_s > 0.0 and not _flash.is_empty():
		_draw_flash(view, 1.0 if _covered and not is_open() else beneath)

	if is_open():
		_draw_panel(view, shown)
	elif _leaving_s > 0.0:
		_draw_panel(view, smoothstep(0.0, FADE_IN_S, _leaving_s))


func _draw_panel(view: Vector2, shown: float) -> void:
	var left: float = view.y * LEFT_SHARE
	var wide: float = view.y * (_column_share if _times.is_empty() else RESULT_SHARE)

	var row_tall: float = view.y * ROW_SHARE
	var pad: float = view.y * PAD_SHARE
	var gap: float = view.y * GAP_SHARE

	var title_cap: float = view.y * (TITLE_CAP_SHARE if _sheet else _title_share)

	if _sheet:
		_canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(HudStyle.SHADE, SHEET_SHADE * shown))

	_canvas.draw_texture_rect(
		_shade_side,
		Rect2(0.0, 0.0, view.y * SHADE_SHARE, view.y),
		false,
		Color(1.0, 1.0, 1.0, shown),
	)

	var listed: int = _rows.size() - (SettingsSheet.ids().size() if _settings else 0)
	var tall: float = title_cap + gap * 2.0 + row_tall * listed
	if _rows.has(&"start"):
		tall += gap

	var sheet_tall: float = 0.0
	var sheet_wide: float = 0.0
	if _sheet:
		sheet_tall = (SettingsSheet.height(view.y) if _settings else ControlsSheet.height(view.y))
		sheet_wide = SettingsSheet.width(view.y) if _settings else ControlsSheet.width(view.y)
		tall += sheet_tall + gap * 2.0

	for table in [_times, _standings]:
		if not table.is_empty():
			tall += view.y * ENTRY_SHARE * table.size() + gap * 2.0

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
	_draw_rule(Vector2(left, top), sheet_wide if _sheet else wide, shown)
	top += gap

	_row_rects.clear()
	_zone_rects.clear()

	if _sheet:
		var from := Vector2(left, top)
		if _settings:
			SettingsSheet.paint(
				_canvas,
				_slanted,
				_shine,
				from,
				_rows[_picked],
				shown,
				_row_rects,
				_zone_rects,
			)
		else:
			ControlsSheet.paint(_canvas, _slanted, _box, from, view.y, shown)

		top += sheet_tall + gap * 2.0

	if not _times.is_empty():
		top = _draw_results(view, Vector2(left, top), wide, shown)

	var room: float = view.y * TEXT_CAP_SHARE * VALUE_ROOM

	for i in range(_row_rects.size(), _rows.size()):
		if _rows[i] == &"start":
			top += gap

		var row := Rect2(left - pad, top, wide + pad * 2.0, row_tall)
		_row_rects.append(row)
		_zone_rects.append(Rect2(left + wide - room, row.position.y, room, row.size.y))

		if i == _picked:
			_canvas.draw_texture_rect(_shine, row, false, Color(1.0, 1.0, 1.0, shown))
			_canvas.draw_circle(
				Vector2(row.position.x + pad * 0.45, row.get_center().y),
				view.y * DOT_SHARE,
				_faded(HudStyle.ACCENT, shown),
				true,
				-1.0,
				true,
			)

		_draw_row(_rows[i], view, Vector2(left, row.get_center().y), wide, i == _picked, shown)
		top += row_tall


func _draw_rule(at: Vector2, wide: float, shown: float) -> void:
	_canvas.draw_texture_rect(
		_shine,
		Rect2(at.x, roundf(at.y), wide, 1.0),
		false,
		Color(1.0, 1.0, 1.0, shown),
	)


func _draw_results(view: Vector2, from: Vector2, wide: float, shown: float) -> float:
	var cap: float = view.y * TEXT_CAP_SHARE
	var entry: float = view.y * ENTRY_SHARE
	var gap: float = view.y * GAP_SHARE

	var left: float = from.x
	var right: float = from.x + wide
	var top: float = from.y

	for time in _times:
		var middle: float = top + entry * 0.5
		_write(time[0], HudStyle.FONT, cap, _faded(SOFT_COLOR, shown), Vector2(left, middle), 0.0)
		_write(time[1], HudStyle.FONT, cap, _faded(TEXT_COLOR, shown), Vector2(right, middle), 1.0)
		top += entry

	top += gap
	_draw_rule(Vector2(left, top), wide, shown)
	top += gap

	if _standings.is_empty():
		return top

	for i in _standings.size():
		var color: Color = _faded(HudStyle.ACCENT if i == _own else TEXT_COLOR, shown)
		var middle: float = top + entry * 0.5
		_write(str(i + 1), _slanted, cap, color, Vector2(left, middle), 0.0)
		_write(
			_standings[i][0],
			HudStyle.FONT,
			cap,
			color,
			Vector2(left + cap * PLACE_ROOM, middle),
			0.0,
		)
		_write(_standings[i][1], HudStyle.FONT, cap, color, Vector2(right, middle), 1.0)
		top += entry

	top += gap
	_draw_rule(Vector2(left, top), wide, shown)

	return top + gap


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
		color = HudStyle.ACCENT

	_write(_label(id), HudStyle.FONT, cap, _faded(color, shown), at, 0.0)

	if not VALUE_ROWS.has(id):
		return

	var usable: bool = _usable(id)
	if not usable:
		color = OFF_COLOR

	var room: float = cap * VALUE_ROOM
	var middle := Vector2(at.x + wide - room * 0.5, at.y)

	_write(_text(id), HudStyle.FONT, cap, _faded(color, shown), middle, 0.5)

	if not picked or not usable:
		return

	_write(
		"‹",
		HudStyle.FONT,
		cap * 1.25,
		_faded(SOFT_COLOR if _can_step(id, -1) else OFF_COLOR, shown),
		middle - Vector2(room * 0.5, 0.0),
		0.0,
	)
	_write(
		"›",
		HudStyle.FONT,
		cap * 1.25,
		_faded(SOFT_COLOR if _can_step(id, 1) else OFF_COLOR, shown),
		middle + Vector2(room * 0.5, 0.0),
		1.0,
	)


func _draw_prompt(view: Vector2, shown: float) -> void:
	var cap: float = view.y * TEXT_CAP_SHARE
	var key_cap: float = cap * 0.78

	var key_wide: float = HudStyle.text_width("ENTER", HudStyle.FONT, key_cap) + cap * 1.2
	var word_wide: float = HudStyle.text_width(_prompt, _slanted, cap)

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

	_write("ENTER", HudStyle.FONT, key_cap, _faded(TEXT_COLOR, shown), key.get_center(), 0.5)
	_write(_prompt, _slanted, cap, _faded(TEXT_COLOR, shown), Vector2(key.end.x + gap, middle.y), 0.0)


func _draw_flash(view: Vector2, shown: float) -> void:
	var fade_in: float = clampf((FLASH_S - _flash_s) / FADE_IN_S, 0.0, 1.0)
	var fade_out: float = clampf(_flash_s / FLASH_FADE_S, 0.0, 1.0)

	_write(
		_flash,
		_slanted,
		view.y * COUNT_CAP_SHARE,
		_faded(HudStyle.ACCENT if _flash == "GO" else TEXT_COLOR, fade_in * fade_out * shown),
		Vector2(view.x * 0.5, view.y * COUNT_DOWN_SHARE),
		0.5,
	)


func _faded(color: Color, alpha: float) -> Color:
	return Color(color, color.a * alpha)


func _write(text: String, font: Font, cap: float, color: Color, at: Vector2, align: float) -> void:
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

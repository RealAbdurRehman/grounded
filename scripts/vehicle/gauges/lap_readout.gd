class_name LapReadout
extends Control

const WORD_CAP: float = 0.8
const LAP_CAP: float = 1.15
const LAPS_CAP: float = 0.8
const TIME_CAP: float = 1.2
const PART_CAP: float = 0.85

const ROW_GAP: float = 0.55
const WORD_GAP: float = 0.24
const LAPS_GAP: float = 0.14
const PART_GAP: float = 0.04

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.92)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.72)

var unit: float = 18.0

var _slanted: FontVariation

var _lap: int = 1
var _laps: int = 1
var _time_ms: int = 0
var _place: int = 0
var _field: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_slanted = HudStyle.slanted()


func show_race(lap: int, laps: int, time: float, place: int, field: int) -> void:
	var time_ms: int = int(time * 1000.0)
	if (
		visible and lap == _lap and laps == _laps and time_ms == _time_ms
		and place == _place and field == _field
	):
		return

	_lap = lap
	_laps = laps
	_time_ms = time_ms
	_place = place
	_field = field

	show()
	queue_redraw()


func _draw() -> void:
	var rows: float = LAP_CAP + ROW_GAP + TIME_CAP
	if _field > 1:
		rows += LAP_CAP + ROW_GAP

	var half: float = rows * 0.5
	var top: float = -half

	if _field > 1:
		_count_row("pos", str(_place), "/%d" % _field, top)
		top += LAP_CAP + ROW_GAP

	_count_row("lap", str(_lap), "/%d" % _laps, top)

	var seconds: int = floori(_time_ms / 1000.0)
	var whole: String = str(seconds) if seconds < 60 else "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var part: String = ".%03d" % (_time_ms % 1000)

	var whole_wide: float = _width(whole, HudStyle.FONT, TIME_CAP)
	var part_wide: float = _width(part, HudStyle.FONT, PART_CAP)

	var at := Vector2(-(whole_wide + part_wide + PART_GAP * unit) * 0.5, half * unit)

	_put(whole, HudStyle.FONT, TIME_CAP, TEXT_COLOR, at)
	at.x += whole_wide + PART_GAP * unit
	_put(part, HudStyle.FONT, PART_CAP, SOFT_COLOR, at)


func _count_row(word: String, number: String, of: String, top: float) -> void:
	var word_wide: float = _width(word, _slanted, WORD_CAP)
	var number_wide: float = _width(number, _slanted, LAP_CAP)
	var of_wide: float = _width(of, _slanted, LAPS_CAP)

	var across: float = word_wide + number_wide + of_wide + (WORD_GAP + LAPS_GAP) * unit
	var at := Vector2(-across * 0.5, (top + LAP_CAP) * unit)

	_put(word, _slanted, WORD_CAP, SOFT_COLOR, at)
	at.x += word_wide + WORD_GAP * unit
	_put(number, _slanted, LAP_CAP, TEXT_COLOR, at)
	at.x += number_wide + LAPS_GAP * unit
	_put(of, _slanted, LAPS_CAP, SOFT_COLOR, at)


func _size(cap: float) -> int:
	return HudStyle.font_size(cap * unit)


func _width(text: String, font: Font, cap: float) -> float:
	return HudStyle.text_width(text, font, cap * unit)


func _put(text: String, font: Font, cap: float, color: Color, at: Vector2) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _size(cap), color)

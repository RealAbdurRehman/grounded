class_name LapReadout
extends Control

const FONT: Font = preload("res://assets/fonts/roboto_condensed/RobotoCondensed-Medium.ttf")

const CAP_PER_SIZE: float = 0.711
const SLANT: float = 0.2

const WORD_CAP: float = 0.8
const LAP_CAP: float = 1.15
const LAPS_CAP: float = 0.8
const TIME_CAP: float = 1.2
const PART_CAP: float = 0.85

const ROW_GAP: float = 0.55
const WORD_GAP: float = 0.24
const LAPS_GAP: float = 0.14
const PART_GAP: float = 0.04

const TEXT_COLOR: Color = Color(0.95, 0.96, 0.97, 0.92)
const SOFT_COLOR: Color = Color(0.95, 0.96, 0.97, 0.72)

var unit: float = 18.0

var _slanted: FontVariation

var _lap: int = 1
var _laps: int = 1
var _time_ms: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_slanted = FontVariation.new()
	_slanted.base_font = FONT
	_slanted.variation_transform = Transform2D(Vector2(1.0, SLANT), Vector2(0.0, 1.0), Vector2.ZERO)


func show_race(lap: int, laps: int, time: float) -> void:
	var time_ms: int = int(time * 1000.0)
	if visible and lap == _lap and laps == _laps and time_ms == _time_ms:
		return

	_lap = lap
	_laps = laps
	_time_ms = time_ms

	show()
	queue_redraw()


func _draw() -> void:
	var half: float = (LAP_CAP + ROW_GAP + TIME_CAP) * 0.5

	var word: String = "lap"
	var lap: String = str(_lap)
	var laps: String = "/%d" % _laps

	var word_wide: float = _width(word, _slanted, WORD_CAP)
	var lap_wide: float = _width(lap, _slanted, LAP_CAP)
	var laps_wide: float = _width(laps, _slanted, LAPS_CAP)

	var across: float = word_wide + lap_wide + laps_wide + (WORD_GAP + LAPS_GAP) * unit
	var at := Vector2(-across * 0.5, (LAP_CAP - half) * unit)

	_put(word, _slanted, WORD_CAP, SOFT_COLOR, at)
	at.x += word_wide + WORD_GAP * unit
	_put(lap, _slanted, LAP_CAP, TEXT_COLOR, at)
	at.x += lap_wide + LAPS_GAP * unit
	_put(laps, _slanted, LAPS_CAP, SOFT_COLOR, at)

	var seconds: int = floori(_time_ms / 1000.0)
	var whole: String = str(seconds) if seconds < 60 else "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var part: String = ".%03d" % (_time_ms % 1000)

	var whole_wide: float = _width(whole, FONT, TIME_CAP)
	var part_wide: float = _width(part, FONT, PART_CAP)

	at = Vector2(-(whole_wide + part_wide + PART_GAP * unit) * 0.5, half * unit)

	_put(whole, FONT, TIME_CAP, TEXT_COLOR, at)
	at.x += whole_wide + PART_GAP * unit
	_put(part, FONT, PART_CAP, SOFT_COLOR, at)


func _size(cap: float) -> int:
	return roundi(cap * unit / CAP_PER_SIZE)


func _width(text: String, font: Font, cap: float) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _size(cap)).x


func _put(text: String, font: Font, cap: float, color: Color, at: Vector2) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _size(cap), color)

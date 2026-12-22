class_name CarCard
extends RefCounted

const RIGHT_SHARE: float = 0.085
const BOTTOM_SHARE: float = 0.085

const COLUMN_SHARES: Array[float] = [0.085, 0.092, 0.102, 0.072, 0.045]
const GAP_SHARE: float = 0.035

const VALUE_UP: float = 0.033
const RULE_UP: float = 0.064
const YEAR_UP: float = 0.09
const NAME_UP: float = 0.134

const NAME_CAP: float = 0.038
const YEAR_CAP: float = 0.017

const VALUE_CAP: float = 0.027
const UNIT_CAP: float = 0.015
const WORD_CAP: float = 0.013

const UNIT_GAP: float = 0.007

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.94)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.62)
const RULE_COLOR: Color = Color(HudStyle.INK, 0.2)


static func paint(
	canvas: Control,
	slanted: Font,
	name: String,
	year: String,
	stats: Array,
	shown: float,
) -> void:
	var view: Vector2 = canvas.size
	var tall: float = view.y

	var right: float = view.x - tall * RIGHT_SHARE
	var bottom: float = view.y - tall * BOTTOM_SHARE

	var title := Vector2(right, bottom - tall * NAME_UP)
	_write(canvas, name, slanted, tall * NAME_CAP, _faded(TEXT_COLOR, shown), title)

	var under := Vector2(right, bottom - tall * YEAR_UP)
	_write(canvas, year, HudStyle.FONT, tall * YEAR_CAP, _faded(HudStyle.ACCENT, shown), under)

	if stats.is_empty():
		return

	var left: float = right - tall * GAP_SHARE * (stats.size() - 1)
	for i in stats.size():
		left -= tall * COLUMN_SHARES[i]

	var rule := Rect2(left, roundf(bottom - tall * RULE_UP), right - left, 1.0)
	canvas.draw_rect(rule, _faded(RULE_COLOR, shown))

	var edge: float = left
	for i in stats.size():
		var word: String = stats[i][0]
		var value: String = stats[i][1]
		var unit: String = stats[i][2]

		edge += tall * COLUMN_SHARES[i]
		var end := Vector2(edge, bottom - tall * VALUE_UP)

		if not unit.is_empty():
			_write(canvas, unit, HudStyle.FONT, tall * UNIT_CAP, _faded(SOFT_COLOR, shown), end)
			end.x -= HudStyle.text_width(unit, HudStyle.FONT, tall * UNIT_CAP) + tall * UNIT_GAP

		_write(canvas, value, slanted, tall * VALUE_CAP, _faded(TEXT_COLOR, shown), end)

		var at := Vector2(edge, bottom)
		_write(canvas, word, HudStyle.FONT, tall * WORD_CAP, _faded(SOFT_COLOR, shown), at)

		edge += tall * GAP_SHARE


static func _faded(color: Color, alpha: float) -> Color:
	return Color(color, color.a * alpha)


static func _write(
	canvas: Control,
	text: String,
	font: Font,
	cap: float,
	color: Color,
	end: Vector2,
) -> void:
	var from := Vector2(end.x - HudStyle.text_width(text, font, cap), end.y + cap * 0.5)

	canvas.draw_string(
		font,
		from,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		HudStyle.font_size(cap),
		color,
	)

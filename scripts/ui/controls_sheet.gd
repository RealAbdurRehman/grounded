class_name ControlsSheet
extends RefCounted

const COLUMNS: Array[Dictionary] = [
	{
		"Driving": {
			"Accelerate": ["W", "↑"],
			"Brake": ["S", "↓"],
			"Steer": ["A", "D", "←", "→"],
			"Handbrake": ["Space"],
			"Parking brake": ["P"],
		},
		"Gearbox": { "Shift up": ["E"], "Shift down": ["Q"], "Automatic or manual": ["M"] },
	},
	{
		"Assists": { "ABS": ["T"], "Traction control": ["Y"], "Stability control": ["U"] },
		"Car and camera": {
			"Repair car": ["R"],
			"Unflip car": ["F"],
			"Tire status": ["Tab"],
			"Cockpit view": ["C"],
			"Look around": ["Mouse"],
		},
		"Race and menus": { "Start a race": ["Enter"], "Pause": ["Esc"] },
	},
]

const ARROWS: Dictionary = {
	"↑": Vector2.UP,
	"↓": Vector2.DOWN,
	"←": Vector2.LEFT,
	"→": Vector2.RIGHT,
}

const COLUMN_SHARE: float = 0.34
const BETWEEN_SHARE: float = 0.08

const LINE_SHARE: float = 0.039
const BREAK_SHARE: float = 0.022

const CAP_SHARE: float = 0.016
const KEY_CAP: float = 0.8

const KEY_TALL: float = 1.9
const KEY_PAD: float = 0.9
const KEY_GAP: float = 0.45
const KEY_ROUND: float = 0.4

const STROKE: float = 0.14

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.94)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.7)
const EDGE_COLOR: Color = Color(HudStyle.INK, 0.34)


static func width(view_tall: float) -> float:
	return view_tall * (COLUMN_SHARE * COLUMNS.size() + BETWEEN_SHARE * (COLUMNS.size() - 1))


static func height(view_tall: float) -> float:
	var most: float = 0.0

	for column in COLUMNS:
		var tall: float = BREAK_SHARE * (column.size() - 1)

		for group: String in column:
			var lines: int = 1 + column[group].size()
			tall += LINE_SHARE * lines

		most = maxf(most, tall)

	return most * view_tall


static func paint(
	canvas: Control,
	heading: Font,
	box: StyleBoxFlat,
	from: Vector2,
	view_tall: float,
	shown: float,
) -> void:
	var cap: float = view_tall * CAP_SHARE
	var line: float = view_tall * LINE_SHARE
	var wide: float = view_tall * COLUMN_SHARE

	var left: float = from.x

	for column in COLUMNS:
		var middle: float = from.y + line * 0.5

		for group: String in column:
			_write(
				canvas,
				group,
				heading,
				cap,
				_faded(HudStyle.ACCENT, shown),
				Vector2(left, middle),
			)
			middle += line

			for action: String in column[group]:
				_write(
					canvas,
					action,
					HudStyle.FONT,
					cap,
					_faded(SOFT_COLOR, shown),
					Vector2(left, middle),
				)
				_keys(canvas, box, column[group][action], Vector2(left + wide, middle), cap, shown)
				middle += line

			middle += view_tall * BREAK_SHARE

		left += wide + view_tall * BETWEEN_SHARE


static func _keys(
	canvas: Control,
	box: StyleBoxFlat,
	keys: Array,
	end: Vector2,
	cap: float,
	shown: float,
) -> void:
	var small: float = cap * KEY_CAP
	var tall: float = roundf(cap * KEY_TALL)

	var right: float = end.x

	for i in range(keys.size() - 1, -1, -1):
		var label: String = keys[i]

		var wide: float = tall
		if not ARROWS.has(label):
			wide = maxf(HudStyle.text_width(label, HudStyle.FONT, small) + cap * KEY_PAD, tall)

		var key := Rect2(
			Vector2(right - wide, end.y - tall * 0.5).round(),
			Vector2(wide, tall).round(),
		)

		box.border_color = _faded(EDGE_COLOR, shown)
		box.set_corner_radius_all(roundi(cap * KEY_ROUND))
		canvas.draw_style_box(box, key)

		if ARROWS.has(label):
			_arrow(canvas, key.get_center(), ARROWS[label], small, _faded(TEXT_COLOR, shown))
		else:
			var at := Vector2(key.get_center().x, end.y)
			_write(canvas, label, HudStyle.FONT, small, _faded(TEXT_COLOR, shown), at, 0.5)

		right -= wide + cap * KEY_GAP


static func _arrow(
	canvas: Control,
	middle: Vector2,
	toward: Vector2,
	cap: float,
	color: Color,
) -> void:
	var tip: Vector2 = middle + toward * cap * 0.55
	var neck: Vector2 = tip - toward * cap * 0.45
	var side: Vector2 = toward.orthogonal() * cap * 0.42

	var stroke: float = maxf(cap * STROKE, 1.0)

	canvas.draw_line(middle - toward * cap * 0.55, tip, color, stroke, true)
	canvas.draw_polyline(PackedVector2Array([neck + side, tip, neck - side]), color, stroke, true)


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

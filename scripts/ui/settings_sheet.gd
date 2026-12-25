class_name SettingsSheet
extends RefCounted

const COLUMNS: Array[Dictionary] = [
	{
		"Driving": {
			&"gearbox": "Gearbox",
			&"abs": "ABS",
			&"tcs": "Traction control",
			&"esc": "Stability control",
			&"units": "Speed units",
		},
		"World": {
			&"tire_wear": "Tire wear",
			&"tire_heat": "Tire temperature",
			&"wind": "Wind",
			&"weather": "Weather",
			&"damage": "Damage",
		},
	},
	{
		"Audio": {
			&"master": "Master",
			&"engine": "Engines",
			&"tires": "Tires",
			&"crashes": "Crashes",
		},
		"Graphics": {
			&"resolution": "Resolution",
			&"shadows": "Shadows",
			&"fullscreen": "Fullscreen",
		},
	},
]

const HINTS: Dictionary = {
	&"gearbox": "Factory is each car's default. M changes it while driving.",
	&"abs": "Factory is each car's default. T changes it while driving.",
	&"tcs": "Factory is each car's default. Y changes it while driving.",
	&"esc": "Factory is each car's default. U changes it while driving.",
	&"engine": "Your engine and the other cars'.",
	&"resolution": "Auto lowers it only when the frame rate drops.",
}

const COLUMN_SHARE: float = 0.37
const BETWEEN_SHARE: float = 0.08

const LINE_SHARE: float = 0.048
const BREAK_SHARE: float = 0.026
const HINT_SHARE: float = 0.05

const VALUE_SHARE: float = 0.17
const PAD_SHARE: float = 0.018

const CAP_SHARE: float = 0.017
const HINT_CAP_SHARE: float = 0.014

const DOT_SHARE: float = 0.0038
const ARROW_CAP: float = 1.25

const BAR_PART: float = 0.66
const BAR_SHARE: float = 0.005

const KNOB_SHARE: float = 0.0075
const GRAB_SHARE: float = 0.012

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.94)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.66)
const HINT_COLOR: Color = Color(HudStyle.INK, 0.5)

const TRACK_COLOR: Color = Color(HudStyle.INK, 0.18)


static func ids() -> Array[StringName]:
	var found: Array[StringName] = []
	for column in COLUMNS:
		for group: String in column:
			for id: StringName in column[group]:
				found.append(id)

	return found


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

	return (most + HINT_SHARE) * view_tall


static func share_at(zone: Rect2, view_tall: float, x: float) -> float:
	var grab: float = view_tall * GRAB_SHARE

	return clampf((x - zone.position.x - grab) / maxf(zone.size.x - grab * 2.0, 1.0), 0.0, 1.0)


static func paint(
	canvas: Control,
	heading: Font,
	shine: Texture2D,
	from: Vector2,
	picked: StringName,
	shown: float,
	rows: Array[Rect2],
	zones: Array[Rect2],
) -> void:
	var view_tall: float = canvas.size.y

	var cap: float = view_tall * CAP_SHARE
	var line: float = view_tall * LINE_SHARE

	var wide: float = view_tall * COLUMN_SHARE
	var pad: float = view_tall * PAD_SHARE

	var left: float = from.x

	for column in COLUMNS:
		var top: float = from.y

		for group: String in column:
			_write(
				canvas,
				group,
				heading,
				cap,
				_faded(HudStyle.ACCENT, shown),
				Vector2(left, top + line * 0.5),
			)
			top += line

			for id: StringName in column[group]:
				var row := Rect2(left - pad, top, wide + pad * 2.0, line)
				var chosen: bool = id == picked

				rows.append(row)

				if chosen:
					canvas.draw_texture_rect(shine, row, false, Color(1.0, 1.0, 1.0, shown))
					canvas.draw_circle(
						Vector2(row.position.x + pad * 0.45, row.get_center().y),
						view_tall * DOT_SHARE,
						_faded(HudStyle.ACCENT, shown),
						true,
						-1.0,
						true,
					)

				var color: Color = TEXT_COLOR if chosen else SOFT_COLOR
				var middle: float = row.get_center().y

				_write(
					canvas,
					column[group][id],
					HudStyle.FONT,
					cap,
					_faded(color, shown),
					Vector2(left, middle),
				)

				var space := Rect2(left + wide - view_tall * VALUE_SHARE, top, 0.0, line)
				space.size.x = view_tall * VALUE_SHARE

				if GameSettings.is_volume(id):
					zones.append(_slider(canvas, id, space, chosen, shown))
				else:
					_choice(canvas, id, space, chosen, shown)
					zones.append(space)

				top += line

			top += view_tall * BREAK_SHARE

		left += wide + view_tall * BETWEEN_SHARE

	if HINTS.has(picked):
		var under: float = from.y + height(view_tall) - view_tall * HINT_SHARE * 0.4
		_write(
			canvas,
			HINTS[picked],
			HudStyle.FONT,
			view_tall * HINT_CAP_SHARE,
			_faded(HINT_COLOR, shown),
			Vector2(from.x, under),
		)


static func _choice(
	canvas: Control,
	id: StringName,
	space: Rect2,
	chosen: bool,
	shown: float,
) -> void:
	var cap: float = canvas.size.y * CAP_SHARE
	var color: Color = TEXT_COLOR if chosen else SOFT_COLOR
	var middle: Vector2 = space.get_center()

	_write(canvas, GameSettings.text(id), HudStyle.FONT, cap, _faded(color, shown), middle, 0.5)

	if not chosen:
		return

	var arrow: Color = _faded(SOFT_COLOR, shown)
	var left := Vector2(space.position.x, middle.y)
	var right := Vector2(space.end.x, middle.y)

	_write(canvas, "‹", HudStyle.FONT, cap * ARROW_CAP, arrow, left)
	_write(canvas, "›", HudStyle.FONT, cap * ARROW_CAP, arrow, right, 1.0)


static func _slider(
	canvas: Control,
	id: StringName,
	space: Rect2,
	chosen: bool,
	shown: float,
) -> Rect2:
	var view_tall: float = canvas.size.y
	var cap: float = view_tall * CAP_SHARE
	var color: Color = TEXT_COLOR if chosen else SOFT_COLOR

	var middle: float = space.get_center().y
	var thick: float = maxf(roundf(view_tall * BAR_SHARE), 2.0)

	var track := Rect2(
		space.position.x,
		roundf(middle - thick * 0.5),
		space.size.x * BAR_PART,
		thick,
	)
	var share: float = float(GameSettings.value(id)) / GameSettings.VOLUME_STEPS
	var fill := Rect2(track.position, Vector2(track.size.x * share, thick))

	canvas.draw_rect(track, _faded(TRACK_COLOR, shown))
	canvas.draw_rect(fill, _faded(HudStyle.ACCENT if chosen else SOFT_COLOR, shown))

	if chosen:
		canvas.draw_circle(
			Vector2(fill.end.x, track.get_center().y),
			view_tall * KNOB_SHARE,
			_faded(TEXT_COLOR, shown),
			true,
			-1.0,
			true,
		)

	var end := Vector2(space.end.x, middle)
	_write(canvas, GameSettings.text(id), HudStyle.FONT, cap, _faded(color, shown), end, 1.0)

	var grab: float = view_tall * GRAB_SHARE

	return Rect2(track.position.x - grab, space.position.y, track.size.x + grab * 2.0, space.size.y)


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

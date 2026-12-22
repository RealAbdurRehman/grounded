class_name HudStyle
extends RefCounted

const FONT: Font = preload("res://assets/fonts/roboto_condensed/RobotoCondensed-Medium.ttf")

const GROUP: StringName = &"hud"

const CAP_PER_SIZE: float = 0.711
const SLANT: float = 0.2

const INK: Color = Color(0.95, 0.96, 0.97)
const ACCENT: Color = Color(0.95, 0.76, 0.26)
const SHADE: Color = Color(0.02, 0.03, 0.04)


static func slanted(spacing: int = 0) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = FONT
	font.variation_transform = Transform2D(Vector2(1.0, SLANT), Vector2(0.0, 1.0), Vector2.ZERO)
	font.spacing_glyph = spacing

	return font


static func font_size(cap: float) -> int:
	return roundi(cap / CAP_PER_SIZE)


static func text_width(text: String, font: Font, cap: float) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size(cap)).x


static func clock(time_ms: int) -> String:
	var seconds: int = floori(time_ms / 1000.0)
	if seconds < 60:
		return str(seconds)

	return "%d:%02d" % [floori(seconds / 60.0), seconds % 60]


static func key_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.set_border_width_all(1)

	return box


static func gradient(
	from: Color,
	middle: Color,
	at: float,
	radial: bool = false,
) -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, at, 1.0])
	ramp.colors = PackedColorArray([from, middle, Color(middle, 0.0)])

	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 128
	texture.height = 128

	if radial:
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)

	return texture

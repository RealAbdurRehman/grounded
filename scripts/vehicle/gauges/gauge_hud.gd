class_name GaugeHud
extends CanvasLayer

const SHADER: Shader = preload("res://shaders/vehicle/gauge_hud.gdshader")
const FONT: Font = preload("res://assets/fonts/roboto_condensed/RobotoCondensed-Medium.ttf")

const HEIGHT_SHARE: float = 0.31
const MARGIN_PX: Vector2 = Vector2(18.0, 14.0)
const BRIGHTNESS: float = 1.0
const DRAW_LAYER: int = 5

const RADIUS_SHARE: float = 0.465
const CAP_PER_SIZE: float = 0.711
const SLANT: float = 0.2
const SWEEP: float = 4.712389

const SPACING_PX: int = 1

const SPEED_CAP: float = 0.34
const SPEED_AT: Vector2 = Vector2(0.0, -0.25)
const UNIT_CAP: float = 0.085
const UNIT_AT: Vector2 = Vector2(0.0, 0.03)

const GEAR_CAP: float = 0.115
const GEAR_AT: Vector2 = Vector2(0.0, 0.31)
const KEY_SIZE: Vector2 = Vector2(0.27, 0.23)
const KEY_ROUND: float = 0.07
const SHIFT_DIM: float = 0.35

const NUMBER_CAP: float = 0.095
const NUMBER_R: float = 0.83

const ACCENT_COLOR: Color = Color(0.95, 0.76, 0.26)
const TEXT_COLOR: Color = Color(0.95, 0.96, 0.97, 0.92)
const SOFT_COLOR: Color = Color(0.95, 0.96, 0.97, 0.66)

var material: ShaderMaterial

var _panel: ColorRect
var _text: Control

var _slanted: FontVariation
var _tracked: FontVariation
var _box: StyleBoxFlat = StyleBoxFlat.new()

var _radius: float = 1.0
var _rpm_max: float = 8000.0
var _redline: float = 7000.0

var _speed: int = 0
var _gear: String = "N"
var _shifting: bool = false


func _init() -> void:
	layer = DRAW_LAYER
	visible = false

	_slanted = FontVariation.new()
	_slanted.base_font = FONT
	_slanted.variation_transform = Transform2D(Vector2(1.0, SLANT), Vector2(0.0, 1.0), Vector2.ZERO)

	_tracked = FontVariation.new()
	_tracked.base_font = FONT
	_tracked.variation_transform = _slanted.variation_transform
	_tracked.spacing_glyph = SPACING_PX

	_box.draw_center = false
	_box.set_border_width_all(1)

	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"brightness", BRIGHTNESS)

	_panel = ColorRect.new()
	_panel.material = material
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)

	_text = Control.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.draw.connect(_paint)
	add_child(_text)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()


func configure(atlas: Texture2D, rpm_max: float, redline_rpm: float) -> void:
	material.set_shader_parameter(&"atlas", atlas)
	material.set_shader_parameter(&"rpm_max", rpm_max)
	material.set_shader_parameter(&"redline_rpm", redline_rpm)

	_rpm_max = rpm_max
	_redline = redline_rpm

	_text.queue_redraw()


func show_reading(speed: int, gear: String, shifting: bool) -> void:
	if speed == _speed and gear == _gear and shifting == _shifting:
		return

	_speed = speed
	_gear = gear
	_shifting = shifting

	_text.queue_redraw()


func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var side: float = roundf(view.y * HEIGHT_SHARE)
	var corner := Vector2(view.x - side - MARGIN_PX.x, view.y - side - MARGIN_PX.y)

	_panel.position = corner
	_panel.size = Vector2(side, side)

	_text.position = corner
	_text.size = Vector2(side, side)

	_radius = side * RADIUS_SHARE
	_text.queue_redraw()


func _paint() -> void:
	_write(str(_speed), _slanted, SPEED_CAP, TEXT_COLOR, SPEED_AT)
	_write("km/h", _tracked, UNIT_CAP, SOFT_COLOR, UNIT_AT)

	var per_rpm: float = SWEEP / _rpm_max

	for k in range(1, 12):
		var rpm: float = float(k) * 1000.0
		if rpm > _rpm_max - 500.0:
			break

		var turn: float = rpm * per_rpm
		var at: Vector2 = NUMBER_R * Vector2(-sin(turn), cos(turn))

		_write(str(k), FONT, NUMBER_CAP, ACCENT_COLOR if rpm >= _redline - 1.0 else SOFT_COLOR, at)

	var dim: float = SHIFT_DIM if _shifting else 1.0
	var key: Rect2 = Rect2(
		_text.size * 0.5 + (GEAR_AT - KEY_SIZE * 0.5) * _radius,
		KEY_SIZE * _radius,
	)

	_box.border_color = Color(SOFT_COLOR, 0.5 * dim)
	_box.set_corner_radius_all(roundi(KEY_ROUND * _radius))
	_text.draw_style_box(_box, key)

	_write(_gear, FONT, GEAR_CAP, Color(TEXT_COLOR, TEXT_COLOR.a * dim), GEAR_AT)


func _write(text: String, font: Font, cap: float, color: Color, at: Vector2) -> void:
	var size: int = roundi(cap * _radius / CAP_PER_SIZE)
	var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	var middle: Vector2 = _text.size * 0.5 + at * _radius

	_text.draw_string(
		font,
		Vector2(middle.x - wide * 0.5, middle.y + cap * _radius * 0.5).round(),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		size,
		color,
	)

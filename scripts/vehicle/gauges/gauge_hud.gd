class_name GaugeHud
extends CanvasLayer

const SHADER: Shader = preload("res://shaders/vehicle/gauge_hud.gdshader")

const HEIGHT_SHARE: float = 0.31
const MARGIN_PX: Vector2 = Vector2(18.0, 14.0)
const DRAW_LAYER: int = 5

const RADIUS_SHARE: float = 0.465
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

const TEXT_COLOR: Color = Color(HudStyle.INK, 0.92)
const SOFT_COLOR: Color = Color(HudStyle.INK, 0.66)

var material: ShaderMaterial

var _panel: ColorRect
var _text: Control

var _slanted: FontVariation
var _tracked: FontVariation
var _box: StyleBoxFlat = HudStyle.key_box()

var _radius: float = 1.0
var _rpm_max: float = 8000.0
var _redline: float = 7000.0

var _speed: int = 0
var _gear: String = "N"
var _shifting: bool = false


func _init() -> void:
	layer = DRAW_LAYER
	visible = false
	add_to_group(HudStyle.GROUP)

	_slanted = HudStyle.slanted()
	_tracked = HudStyle.slanted(SPACING_PX)

	material = ShaderMaterial.new()
	material.shader = SHADER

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


func fade(shown: float) -> void:
	_panel.modulate.a = shown
	_text.modulate.a = shown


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
	_write(GameSettings.speed_unit(), _tracked, UNIT_CAP, SOFT_COLOR, UNIT_AT)

	var per_rpm: float = SWEEP / _rpm_max

	for k in range(1, 12):
		var rpm: float = float(k) * 1000.0
		if rpm > _rpm_max - 500.0:
			break

		var turn: float = rpm * per_rpm
		var at: Vector2 = NUMBER_R * Vector2(-sin(turn), cos(turn))
		var color: Color = HudStyle.ACCENT if rpm >= _redline - 1.0 else SOFT_COLOR

		_write(str(k), HudStyle.FONT, NUMBER_CAP, color, at)

	var dim: float = SHIFT_DIM if _shifting else 1.0
	var key: Rect2 = Rect2(
		_text.size * 0.5 + (GEAR_AT - KEY_SIZE * 0.5) * _radius,
		KEY_SIZE * _radius,
	)

	_box.border_color = Color(SOFT_COLOR, 0.5 * dim)
	_box.set_corner_radius_all(roundi(KEY_ROUND * _radius))
	_text.draw_style_box(_box, key)

	_write(_gear, HudStyle.FONT, GEAR_CAP, Color(TEXT_COLOR, TEXT_COLOR.a * dim), GEAR_AT)


func _write(text: String, font: Font, cap: float, color: Color, at: Vector2) -> void:
	var tall: float = cap * _radius
	var wide: float = HudStyle.text_width(text, font, tall)
	var middle: Vector2 = _text.size * 0.5 + at * _radius

	_text.draw_string(
		font,
		Vector2(middle.x - wide * 0.5, middle.y + tall * 0.5).round(),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		HudStyle.font_size(tall),
		color,
	)

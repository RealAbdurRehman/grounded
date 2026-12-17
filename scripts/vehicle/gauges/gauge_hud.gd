class_name GaugeHud
extends CanvasLayer

const SHADER: Shader = preload("res://shaders/vehicle/gauge_hud.gdshader")

const HEIGHT_SHARE: float = 0.31
const MARGIN_PX: Vector2 = Vector2(18.0, 14.0)
const BRIGHTNESS: float = 1.0
const DRAW_LAYER: int = 5

var material: ShaderMaterial

var _panel: ColorRect


func _init() -> void:
	layer = DRAW_LAYER
	visible = false

	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"brightness", BRIGHTNESS)

	_panel = ColorRect.new()
	_panel.material = material
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()


func configure(atlas: Texture2D, rpm_max: float, redline_rpm: float) -> void:
	material.set_shader_parameter(&"atlas", atlas)
	material.set_shader_parameter(&"rpm_max", rpm_max)
	material.set_shader_parameter(&"redline_rpm", redline_rpm)


func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var side: float = roundf(view.y * HEIGHT_SHARE)

	_panel.position = Vector2(view.x - side - MARGIN_PX.x, view.y - side - MARGIN_PX.y)
	_panel.size = Vector2(side, side)

class_name RutStyle
extends RefCounted

const STEPS: int = 8

const DIRT_ALBEDO: Texture2D = preload("res://assets/textures/surfaces/dirt/diff.jpg")

var sinkage_exponent: float = 1.0
var cohesion_modulus: float = 0.0
var friction_modulus: float = 3000.0

var layer_m: float = 0.03

var dig_limit_m: float = 0.0
var dig_per_slip_m: float = 0.0

var wall: float = 1.2
var berm: float = 0.3
var ridge: float = 2.0
var clods: float = 0.8
var berm_max_m: float = 0.03

var tread_m: float = 0.004
var lumps_m: float = 0.004
var ragged_m: float = 0.01

var floor_tint: Color = Color(0.8, 0.8, 0.8)
var berm_tint: Color = Color.WHITE

var floor_gloss: float = 0.0
var flatten: float = 0.5
var relief: float = 1.0

var shadow_tint: Color = Color(0.5, 0.48, 0.46)
var scatter: Color = Color.BLACK

var water_depth_m: float = 0.0
var tear: float = 0.0
var slide_only: float = 0.0


func sinkage_m(load_n: float, width_m: float, radius_m: float, patch_m: float) -> float:
	if layer_m <= 0.0 or load_n <= 0.0:
		return 0.0

	var stiffness: float = cohesion_modulus / width_m + friction_modulus
	var depth: float = 0.0

	for i in range(STEPS):
		var length: float = maxf(patch_m, sqrt(2.0 * radius_m * depth))
		var pressure_kpa: float = load_n * 0.001 / (width_m * length)
		var settled: float = pow(pressure_kpa / stiffness, 1.0 / sinkage_exponent)

		depth = lerpf(depth, minf(settled, layer_m), 0.5)

	return depth


func send(material: ShaderMaterial) -> void:
	material.set_shader_parameter("tread_m", tread_m)
	material.set_shader_parameter("lumps_m", lumps_m)

	material.set_shader_parameter("floor_tint", floor_tint)
	material.set_shader_parameter("berm_tint", berm_tint)

	material.set_shader_parameter("floor_gloss", floor_gloss)
	material.set_shader_parameter("flatten", flatten)
	material.set_shader_parameter("relief", relief)

	material.set_shader_parameter("shadow_tint", shadow_tint)
	material.set_shader_parameter("scatter", scatter)

	material.set_shader_parameter("water_depth_m", water_depth_m)
	material.set_shader_parameter("tear", tear)
	material.set_shader_parameter("slide_only", slide_only)

	material.set_shader_parameter("soil_tex", DIRT_ALBEDO)


static func gravel() -> RutStyle:
	var style := RutStyle.new()

	style.friction_modulus = 6000.0
	style.layer_m = 0.035

	style.dig_limit_m = 0.09
	style.dig_per_slip_m = 0.003

	style.wall = 1.8
	style.berm = 0.7

	style.tread_m = 0.002
	style.lumps_m = 0.01
	style.ragged_m = 0.035

	style.floor_tint = Color(0.7, 0.64, 0.56)
	style.berm_tint = Color(1.08, 1.06, 1.02)

	style.flatten = 0.35

	return style


static func dirt() -> RutStyle:
	var style := RutStyle.new()

	style.sinkage_exponent = 0.73
	style.cohesion_modulus = 41.6
	style.friction_modulus = 2471.0
	style.layer_m = 0.045

	style.dig_limit_m = 0.08
	style.dig_per_slip_m = 0.0025

	style.wall = 1.4
	style.berm = 0.5

	style.tread_m = 0.006
	style.lumps_m = 0.004
	style.ragged_m = 0.015

	style.floor_tint = Color(0.64, 0.58, 0.52)
	style.berm_tint = Color(1.08, 1.05, 1.0)

	style.flatten = 0.75

	return style


static func sand() -> RutStyle:
	var style := RutStyle.new()

	style.sinkage_exponent = 1.1
	style.cohesion_modulus = 0.99
	style.friction_modulus = 1528.4
	style.layer_m = 0.11

	style.dig_limit_m = 0.17
	style.dig_per_slip_m = 0.006

	style.wall = 1.9
	style.berm = 0.35

	style.tread_m = 0.0035
	style.lumps_m = 0.0015
	style.ragged_m = 0.012

	style.floor_tint = Color(0.86, 0.81, 0.75)
	style.berm_tint = Color(1.06, 1.05, 1.02)

	style.flatten = 0.65
	style.relief = 0.55

	style.shadow_tint = Color(0.66, 0.62, 0.58)
	style.scatter = Color(0.04, 0.03, 0.02)

	return style


static func grass() -> RutStyle:
	var style := RutStyle.new()

	style.sinkage_exponent = 0.9
	style.friction_modulus = 7000.0
	style.layer_m = 0.025

	style.dig_limit_m = 0.06
	style.dig_per_slip_m = 0.002

	style.wall = 2.0
	style.berm = 0.15

	style.tread_m = 0.002
	style.lumps_m = 0.003
	style.ragged_m = 0.03

	style.floor_tint = Color(0.6, 0.72, 0.45)

	style.flatten = 0.25
	style.relief = 0.7
	style.tear = 1.0

	style.shadow_tint = Color(0.68, 0.7, 0.62)

	return style


static func snow() -> RutStyle:
	var style := RutStyle.new()

	style.sinkage_exponent = 1.6
	style.cohesion_modulus = 4.37
	style.friction_modulus = 196.72
	style.layer_m = 0.085

	style.dig_limit_m = 0.14
	style.dig_per_slip_m = 0.004

	style.wall = 0.8
	style.berm = 0.3

	style.tread_m = 0.009
	style.lumps_m = 0.006
	style.ragged_m = 0.018

	style.floor_tint = Color(0.8, 0.86, 0.94)
	style.berm_tint = Color(1.05, 1.06, 1.08)

	style.floor_gloss = 0.45
	style.flatten = 0.85
	style.relief = 0.55

	style.shadow_tint = Color(0.76, 0.83, 0.95)
	style.scatter = Color(0.05, 0.08, 0.14)

	return style


static func ice() -> RutStyle:
	var style := RutStyle.new()

	style.layer_m = 0.0

	style.wall = 1.0
	style.berm = 0.0

	style.tread_m = 0.0
	style.lumps_m = 0.0
	style.ragged_m = 0.01

	style.floor_tint = Color(1.25, 1.27, 1.3)

	style.flatten = 0.0
	style.slide_only = 1.0

	return style


static func mud() -> RutStyle:
	var style := RutStyle.new()

	style.sinkage_exponent = 0.5
	style.cohesion_modulus = 5.0
	style.friction_modulus = 250.0
	style.layer_m = 0.12

	style.dig_limit_m = 0.19
	style.dig_per_slip_m = 0.008

	style.wall = 2.0
	style.berm = 0.5
	style.ridge = 3.2
	style.clods = 0.7
	style.berm_max_m = 0.045

	style.tread_m = 0.01
	style.lumps_m = 0.005
	style.ragged_m = 0.03

	style.floor_tint = Color(0.62, 0.56, 0.5)
	style.berm_tint = Color(1.0, 0.94, 0.86)

	style.floor_gloss = 0.7
	style.flatten = 0.85
	style.relief = 1.6
	style.water_depth_m = 0.11

	return style

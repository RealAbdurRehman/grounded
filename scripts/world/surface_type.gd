class_name SurfaceType
extends Resource

const GROUP_PREFIX: String = "surface_"
const TERRAIN_CLASS: String = "Terrain3D"

const WET_GRIP: float = 0.75
const WET_COOLING: float = 3.0

static var _presets: Dictionary = { }
static var _by_body: Dictionary = { }
static var _painted: Dictionary = { }

@export var label: String = "Asphalt"

@export_group("Grip")
## Grip compared to asphalt.
@export_range(0.05, 1.5, 0.01) var grip: float = 1.0

## Rolling resistance compared to asphalt.
@export_range(0.5, 40.0, 0.1) var rolling_resistance_scale: float = 1.0

## How much grip is lost when sliding.
@export_range(0.1, 2.0, 0.05) var slide_drop_scale: float = 1.0

@export_group("Roughness")
## Biggest change in height.
@export_range(0.0, 0.3, 0.005) var height_variation_m: float = 0.0

## Length of the longest bumps.
@export_range(0.3, 10.0, 0.1) var bump_length_m: float = 2.0

@export_group("Effects")
## Tire smoke scale.
@export_range(0.0, 1.0, 0.05) var smoke_scale: float = 0.0

## Skid mark scale.
@export_range(0.0, 1.0, 0.05) var mark_scale: float = 0.0

@export_range(0.0, 1.0, 0.05) var spark_scale: float = 0.0
@export_range(0.0, 1.0, 0.05) var scuff_scale: float = 1.0

@export_range(0.0, 1.0, 0.05) var stain: float = 0.0

@export_group("Heat")
## How well heat transfers between the tire and the surface compared to asphalt.
@export_range(0.0, 3.0, 0.05) var heat_transfer_scale: float = 1.0

## How much the sun heats the surface compared to asphalt.
@export_range(0.0, 2.0, 0.05) var sun_heating_scale: float = 1.0

## How hot the surface can get.
@export_range(-30.0, 200.0, 1.0) var max_temperature_c: float = 200.0

var spray: SprayStyle
var rut: RutStyle

var is_wet: bool = false
var _wet_copy: SurfaceType


func temperature_c(air: AirConfig) -> float:
	return minf(air.air_temperature_c + air.road_above_air_c * sun_heating_scale, max_temperature_c)


func wet() -> SurfaceType:
	if is_wet:
		return self

	if _wet_copy == null:
		_wet_copy = duplicate() as SurfaceType
		_wet_copy.is_wet = true
		_wet_copy.label = "Wet " + label.to_lower()

		_wet_copy.rut = rut
		_wet_copy.grip = grip * WET_GRIP
		_wet_copy.smoke_scale = 0.0
		_wet_copy.mark_scale = 0.0
		_wet_copy.spark_scale = 0.0

		_wet_copy.heat_transfer_scale = heat_transfer_scale * WET_COOLING
		_wet_copy.sun_heating_scale = 0.0

	return _wet_copy


static func preset(key: StringName) -> SurfaceType:
	if _presets.is_empty():
		_build_presets()

	return _presets.get(key, _presets[&"asphalt"])


static func of_body(id: int) -> SurfaceType:
	if _by_body.has(id):
		return _by_body[id]

	var surface: SurfaceType = preset(&"asphalt")

	var body: Node = instance_from_id(id) as Node if id != 0 else null
	if body != null:
		for group in body.get_groups():
			var text: String = String(group)

			if text.begins_with(GROUP_PREFIX):
				surface = preset(StringName(text.substr(GROUP_PREFIX.length())))

				break

	if _by_body.size() > 512:
		_by_body.clear()
		_painted.clear()

	_by_body[id] = surface

	if body != null and body.is_class(TERRAIN_CLASS):
		_painted[id] = _paints_of(body)

	return surface


static func at(id: int, point: Vector3) -> SurfaceType:
	var surface: SurfaceType = of_body(id)

	var paints: Array = _painted.get(id, [])
	if paints.is_empty():
		return surface

	var terrain: Node = instance_from_id(id) as Node
	if terrain == null:
		return surface

	var nearest: Vector3 = point + Vector3(0.5, 0.0, 0.5) * terrain.vertex_spacing
	var found: Vector3 = terrain.data.get_texture_id(nearest)
	if is_nan(found.x):
		return surface

	var texture: int = int(found.y) if found.z > 0.5 else int(found.x)
	if texture < 0 or texture >= paints.size() or paints[texture] == null:
		return surface

	return paints[texture]


static func of_texture(terrain: Node, texture: int) -> SurfaceType:
	var id: int = terrain.get_instance_id()
	var surface: SurfaceType = of_body(id)

	var paints: Array = _painted.get(id, [])
	if texture < paints.size() and paints[texture] != null:
		return paints[texture]

	return surface


static func _paints_of(terrain: Node) -> Array:
	var paints: Array = []

	for asset: Resource in terrain.assets.texture_list:
		var key: StringName = StringName(String(asset.name).to_lower().get_slice(" ", 0)) if asset != null else &""
		paints.append(_presets.get(key))

	return paints


static func _build_presets() -> void:
	_add(&"asphalt", "Asphalt", 1.0, 1.0, 0.0, 2.0, 1.0, 1.0, 200.0)
	_add(&"concrete", "Concrete", 0.95, 0.9, 0.0, 2.0, 1.1, 0.7, 200.0)
	_add(&"gravel", "Gravel", 0.85, 2.0, 0.02, 1.2, 0.5, 0.7, 200.0)
	_add(&"dirt", "Dirt", 0.9, 2.5, 0.04, 2.0, 0.5, 0.6, 200.0)
	_add(&"grass", "Grass", 0.8, 2.5, 0.03, 1.5, 0.3, 0.2, 200.0)
	_add(&"sand", "Sand", 0.75, 5.0, 0.03, 2.5, 0.4, 0.8, 200.0)
	_add(&"snow", "Snow", 0.25, 2.0, 0.02, 3.0, 0.3, 0.0, 0.0)
	_add(&"ice", "Ice", 0.11, 1.0, 0.0, 2.0, 1.2, 0.0, 0.0)
	_add(&"mud", "Mud", 0.5, 6.0, 0.03, 1.8, 1.4, 0.1, 40.0)

	_presets[&"asphalt"].smoke_scale = 1.0
	_presets[&"concrete"].smoke_scale = 0.85

	_presets[&"asphalt"].mark_scale = 1.0
	_presets[&"concrete"].mark_scale = 0.75

	_presets[&"asphalt"].spark_scale = 1.0
	_presets[&"concrete"].spark_scale = 0.85
	_presets[&"gravel"].spark_scale = 0.4
	_presets[&"dirt"].spark_scale = 0.05

	_presets[&"gravel"].scuff_scale = 0.8
	_presets[&"dirt"].scuff_scale = 0.35
	_presets[&"grass"].scuff_scale = 0.25
	_presets[&"sand"].scuff_scale = 0.4
	_presets[&"snow"].scuff_scale = 0.04
	_presets[&"ice"].scuff_scale = 0.1
	_presets[&"mud"].scuff_scale = 0.3

	_presets[&"concrete"].stain = 0.3
	_presets[&"gravel"].stain = 0.45
	_presets[&"sand"].stain = 0.55
	_presets[&"dirt"].stain = 0.65
	_presets[&"grass"].stain = 0.8
	_presets[&"mud"].stain = 0.95

	_presets[&"gravel"].slide_drop_scale = 0.35
	_presets[&"dirt"].slide_drop_scale = 0.2
	_presets[&"grass"].slide_drop_scale = 0.35
	_presets[&"sand"].slide_drop_scale = 0.3
	_presets[&"snow"].slide_drop_scale = 1.3
	_presets[&"ice"].slide_drop_scale = 1.5
	_presets[&"mud"].slide_drop_scale = 0.4

	_presets[&"gravel"].spray = SprayStyle.gravel()
	_presets[&"dirt"].spray = SprayStyle.dirt()
	_presets[&"sand"].spray = SprayStyle.sand()
	_presets[&"grass"].spray = SprayStyle.grass()
	_presets[&"snow"].spray = SprayStyle.snow()
	_presets[&"ice"].spray = SprayStyle.ice()
	_presets[&"mud"].spray = SprayStyle.mud()

	_presets[&"gravel"].rut = RutStyle.gravel()
	_presets[&"dirt"].rut = RutStyle.dirt()
	_presets[&"sand"].rut = RutStyle.sand()
	_presets[&"grass"].rut = RutStyle.grass()
	_presets[&"snow"].rut = RutStyle.snow()
	_presets[&"ice"].rut = RutStyle.ice()
	_presets[&"mud"].rut = RutStyle.mud()


static func _add(
	key: StringName,
	label_text: String,
	grip_value: float,
	rolling: float,
	variation: float,
	bump_length: float,
	heat: float,
	sun: float,
	hottest: float,
) -> void:
	var surface := SurfaceType.new()
	surface.label = label_text

	surface.grip = grip_value
	surface.rolling_resistance_scale = rolling

	surface.height_variation_m = variation
	surface.bump_length_m = bump_length

	surface.heat_transfer_scale = heat
	surface.sun_heating_scale = sun
	surface.max_temperature_c = hottest

	_presets[key] = surface

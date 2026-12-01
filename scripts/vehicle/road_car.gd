class_name RoadCar
extends RigidBody3D

var wheels: Array[Wheel] = []
var axles: Array[Array] = []

var damage: CarDamage
var deformer: CarDeformer
var panel_damage: PanelDamage
var wheel_damage: WheelDamage
var impacts: ImpactResponse

var scraping: CarScraping
var crash_effects: CrashEffects

var tire_smoke: TireSmoke
var tire_marks: TireMarks
var terrain_spray: TerrainSpray
var tire_rut: TireRut


func front_axle() -> Array[Wheel]:
	var result: Array[Wheel] = []
	result.assign(axles[0])

	return result


func rear_axle() -> Array[Wheel]:
	var result: Array[Wheel] = []
	result.assign(axles[-1])

	return result

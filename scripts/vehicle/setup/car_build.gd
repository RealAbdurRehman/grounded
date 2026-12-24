class_name CarBuild
extends RefCounted

const VOICE_META: StringName = &"engine_voice"
const RIM_META: StringName = &"rim_scale"
const SOUND_META: StringName = &"engine_sound"

var chassis: ChassisConfig
var aero: AeroConfig

var engine: EngineConfig
var drivetrain: DrivetrainConfig

var suspension: Array[SuspensionConfig] = []
var tires: Array[Tire] = []

var driven: Array[bool] = []

var rim_scale: Array[float] = [1.0, 1.0]
var drop_m: Array[float] = [0.0, 0.0]
var spacer_m: Array[float] = [0.0, 0.0]

var weight_shift_m: float = 0.0
var sound: Dictionary = { }

var voice: CarDefinition
var mass_share: float = 1.0

var front_weight: float = 0.5

var wheelbase_m: float = 2.6
var track_m: float = 1.5

var cg_height_m: float = 0.5


func fit(car: Node) -> void:
	car.set(&"config", chassis)
	car.set(&"aero_config", aero)
	car.set(&"inertia", (car.get(&"inertia") as Vector3) * mass_share)

	car.get_node(^"Engine").set(&"config", engine)
	car.get_node(^"Drivetrain").set(&"config", drivetrain)

	for wheel: Node3D in car.get_node(^"Wheels").get_children():
		var end: int = 0 if wheel.position.z < 0.0 else 1

		wheel.set(&"suspension_config", suspension[end])
		wheel.set(&"tire_model", tires[end])
		wheel.set(&"is_driven", driven[end])
		wheel.set_meta(RIM_META, rim_scale[end])
		wheel.position.x += signf(wheel.position.x) * spacer_m[end]

	var center := car.find_child("CenterOfMass", true, false) as Node3D
	center.position.z -= weight_shift_m

	car.get_node(^"Body").set(&"drop_m", (drop_m[0] + drop_m[1]) * 0.5)
	car.set_meta(VOICE_META, voice)
	car.set_meta(SOUND_META, sound)

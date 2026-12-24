class_name CarShowroom
extends SubViewport

const SKY: Shader = preload("res://shaders/ui/showroom_sky.gdshader")
const FLOOR: Shader = preload("res://shaders/ui/showroom_floor.gdshader")

const MOST_PIXELS: float = 3.5e6

const TURN_RAD_S: float = 0.22
const DRAG_RAD_PER_UNIT: float = 0.008
const HELD_S: float = 2.0

const START_YAW: float = 2.5

const CAMERA_AT: Vector3 = Vector3(0.0, 2.15, 9.7)
const CAMERA_TARGET: Vector3 = Vector3(0.0, 0.62, 0.0)

const CAMERA_FOV: float = 28.0
const CAMERA_SHIFT: Vector2 = Vector2(-0.95, -0.24)
const FRAMED_ASPECT: float = 1.59

const TUNE_SHIFT: Vector2 = Vector2(-1.75, -0.92)
const TUNE_FOV: float = 31.0
const REFRAME_RATE: float = 8.0

const FLOOR_M: float = 16.0
const FOOTPRINT_SHARE: Vector2 = Vector2(0.43, 0.47)

const KW_TO_HP: float = 1.341
const RPM_STEP: float = 50.0

var _camera: Camera3D = Camera3D.new()
var _turntable: Node3D
var _floor: ShaderMaterial = ShaderMaterial.new()

var _cars: Dictionary = { }
var _held_s: float = 0.0

var _shift: Vector2 = CAMERA_SHIFT
var _fov: float = CAMERA_FOV


func _init() -> void:
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var stage := Node3D.new()
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(stage)

	_build_studio(stage)

	_turntable = Node3D.new()
	_turntable.rotation.y = START_YAW
	stage.add_child(_turntable)

	_floor.shader = FLOOR
	_floor.render_priority = -10

	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * FLOOR_M

	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = _floor
	_turntable.add_child(ground)


func _process(delta: float) -> void:
	_fit()
	_reframe(delta)

	_held_s -= delta
	if _held_s <= 0.0:
		_turntable.rotate_y(TURN_RAD_S * delta)


func show_car(path: String) -> Dictionary:
	if not _cars.has(path):
		_cars[path] = _build_car(path)

	for other: String in _cars:
		_cars[other]["car"].visible = other == path

	_floor.set_shader_parameter(&"footprint", _cars[path]["footprint"])
	_turntable.rotation.y = START_YAW
	_held_s = 0.0

	return _cars[path]


func refit(path: String) -> Dictionary:
	if _cars.has(path):
		_cars[path]["car"].free()

	_cars[path] = _build_car(path)
	_floor.set_shader_parameter(&"footprint", _cars[path]["footprint"])

	return _cars[path]


func frame(tuning: bool) -> void:
	_shift = TUNE_SHIFT if tuning else CAMERA_SHIFT
	_fov = TUNE_FOV if tuning else CAMERA_FOV


func spin(units: float) -> void:
	_turntable.rotate_y(units * DRAG_RAD_PER_UNIT)
	_held_s = HELD_S


func _fit() -> void:
	var window: Vector2i = get_parent().get_tree().root.size
	if size == window:
		return

	size = window
	scaling_3d_scale = minf(sqrt(MOST_PIXELS / maxf(float(window.x) * window.y, 1.0)), 1.0)


func _reframe(delta: float) -> void:
	var share: float = 1.0 - exp(-REFRAME_RATE * delta)
	var aspect: float = float(size.x) / maxi(size.y, 1)
	var fov: float = _fov * maxf(FRAMED_ASPECT / aspect, 1.0)

	_camera.h_offset = lerpf(_camera.h_offset, _shift.x, share)
	_camera.v_offset = lerpf(_camera.v_offset, _shift.y, share)
	_camera.fov = lerpf(_camera.fov, fov, share)


func _build_studio(stage: Node3D) -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var around := WorldEnvironment.new()
	around.environment = environment
	stage.add_child(around)

	_add_light(stage, Vector3(-44.0, -35.0, 0.0), Color(1.0, 0.95, 0.88), 1.1)
	_add_light(stage, Vector3(-24.0, 130.0, 0.0), Color(0.72, 0.82, 1.0), 1.4)

	_camera.fov = CAMERA_FOV
	_camera.h_offset = CAMERA_SHIFT.x
	_camera.v_offset = CAMERA_SHIFT.y
	_camera.transform = Transform3D(Basis.looking_at(CAMERA_TARGET - CAMERA_AT), CAMERA_AT)
	stage.add_child(_camera)


func _add_light(stage: Node3D, turn_deg: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = turn_deg
	light.light_color = color
	light.light_energy = energy
	stage.add_child(light)


func _build_car(path: String) -> Dictionary:
	var car := (load(path) as PackedScene).instantiate() as RigidBody3D
	var setup: CarSetup = CarSetup.of(path)
	setup.build().fit(car)

	var made: Dictionary = _figures(car)
	if setup.is_tuned():
		made["year"] += "  ·  Tuned"

	for part: Node in [car, car.get_node(^"Engine"), car.get_node(^"Drivetrain")]:
		part.set_script(null)

	car.freeze = true
	_turntable.add_child(car)

	(car.get_node(^"Body") as CarBody).park_wheels()
	car.rotation.x = _rake(car)

	var bounds: AABB = _bounds(car)
	var middle: Vector3 = bounds.get_center()
	car.position = -Vector3(middle.x, bounds.position.y, middle.z)

	made["car"] = car
	made["footprint"] = Vector2(bounds.size.x, bounds.size.z) * FOOTPRINT_SHARE

	return made


func _rake(car: Node3D) -> float:
	var bottoms: Array[float] = []
	var places: Array[float] = []

	for wheel_name: String in ["WheelFL", "WheelRL"]:
		var wheel := car.get_node("Wheels/" + wheel_name) as Wheel
		var config: SuspensionConfig = wheel.suspension_config
		var hang: float = config.suspension_rest_length - config.alignment_compression

		bottoms.append(wheel.position.y - hang - config.wheel_radius)
		places.append(wheel.position.z)

	return atan2(bottoms[1] - bottoms[0], places[1] - places[0])


func _bounds(car: Node3D) -> AABB:
	var into: Transform3D = _turntable.global_transform.affine_inverse()
	var bounds := AABB()

	for node in car.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or not part.is_visible_in_tree():
			continue

		var box: AABB = into * part.global_transform * part.get_aabb()
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)

	return bounds


static func _figures(car: Node) -> Dictionary:
	var definition: CarDefinition = car.get_node(^"Body").get("definition")

	var engine: EngineConfig = car.get_node(^"Engine").get("config")
	var drivetrain: DrivetrainConfig = car.get_node(^"Drivetrain").get("config")
	var chassis: ChassisConfig = car.get("config")

	var peak_kw: float = 0.0
	var rpm: float = engine.idle_rpm
	while rpm <= engine.rev_limiter_rpm:
		peak_kw = maxf(peak_kw, engine.torque_nm(rpm, engine.boost) * rpm / 9549.0)
		rpm += RPM_STEP

	var front: bool = car.get_node(^"Wheels/WheelFL").get("is_driven")
	var rear: bool = car.get_node(^"Wheels/WheelRL").get("is_driven")

	var drive: String = "AWD"
	if not front:
		drive = "RWD"
	elif not rear:
		drive = "FWD"

	return {
		"name": definition.car_name.get_slice(" (", 0),
		"year": definition.car_name.get_slice("(", 1).trim_suffix(")"),
		"stats": [
			["Power", str(roundi(peak_kw * KW_TO_HP)), "hp"],
			["Torque", str(roundi(engine.boost)), "Nm"],
			["Weight", str(roundi(chassis.vehicle_mass)), "kg"],
			["Drive", drive, ""],
			["Gears", str(drivetrain.gear_ratios.size() - 2), ""],
		],
	}

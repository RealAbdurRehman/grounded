class_name GaugeCluster
extends MeshInstance3D

const SHADER: Shader = preload("res://shaders/vehicle/gauge_cluster.gdshader")

const LAMP_COUNT: int = 8
const LAMP_FOR_KIND: Array[int] = [5, 6, 7, 1, 8, 9, 10, 11, 12]

const SPEED_CHOICES: Array[float] = [160.0, 180.0, 200.0, 240.0, 280.0, 320.0, 360.0]
const MPH_CHOICES: Array[float] = [100.0, 120.0, 140.0, 160.0, 180.0, 200.0, 220.0]

const SPEED_CAP_KMH: float = 300.0
const REDLINE_BELOW_RPM: float = 400.0

const SWEEP_DELAY_S: float = 0.4
const SWEEP_S: float = 1.4

const SPEED_FOLLOW: float = 16.0
const RPM_FOLLOW: float = 28.0

const SLOW_STEP_S: float = 0.1

const FLASH_HZ: float = 3.0

const SHIFT_START_BELOW_RPM: float = 900.0
const SHIFT_FULL_BELOW_RPM: float = 350.0

const SHIFT_RED_FROM_BELOW_RPM: float = 500.0
const SHIFT_RED_FULL_BELOW_RPM: float = 250.0

const SHIFT_ATTACK: float = 24.0
const SHIFT_RELEASE: float = 9.0

const SHIFT_PULSE_HZ: float = 5.0
const SHIFT_PULSE_DEPTH: float = 0.45

const PARKED_MPS: float = 2.0

const TEMP_COLD_C: float = 60.0
const TEMP_HOT_C: float = 130.0

const BRIGHTNESS: float = 0.85
const SINK_M: float = 0.004

const SPOT_DIR: String = "res://resources/gauges/"

var _vehicle: Vehicle
var _car: String = ""

var _spot: GaugeSpot
var _hud: GaugeHud

var _status: StatusHud
var _status_data: CarStatus

var _camera: GameCamera

var _material: ShaderMaterial

var _rpm_max: float = 8000.0

var _speed_max: float = 240.0
var _per_mps: float = GameSettings.KMH_PER_MPS

var _limiter_rpm: float = 7500.0

var _clock: float = 0.0
var _slow_s: float = 0.0

var _speed_shown: float = 0.0
var _rpm_shown: float = 0.0

var _shift_level: float = 0.0
var _shift_heat: float = 0.0

var _lamp_count: int = 0

var _lamp_cells: PackedFloat32Array = PackedFloat32Array()
var _lamp_base: PackedFloat32Array = PackedFloat32Array()
var _lamp_blink: PackedByteArray = PackedByteArray()
var _lamp_out: PackedFloat32Array = PackedFloat32Array()

var _temp_frac: float = 0.4
var _temp_level: float = 0.0

var _oil_frac: float = 1.0
var _oil_level: float = 0.0


static func has_spot(car: String) -> bool:
	return ResourceLoader.exists(SPOT_DIR + car + ".tres")


func setup(vehicle: Vehicle, car: String, anchor: Transform3D) -> void:
	_vehicle = vehicle
	_car = car

	var spot: GaugeSpot = load(SPOT_DIR + car + ".tres")
	_spot = spot
	var size: Vector2 = spot.size

	var quad := QuadMesh.new()
	quad.size = size
	mesh = quad

	place(anchor, spot)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"aspect", size.x / size.y)
	_material.set_shader_parameter(&"dial_left", spot.left)
	_material.set_shader_parameter(&"dial_right", spot.right)
	_material.set_shader_parameter(&"middle", spot.middle)
	_material.set_shader_parameter(&"brightness", BRIGHTNESS)
	material_override = _material

	_hud = GaugeHud.new()
	add_child(_hud)

	_status_data = CarStatus.new(vehicle)

	_lamp_cells.resize(LAMP_COUNT)
	_lamp_base.resize(LAMP_COUNT)
	_lamp_blink.resize(LAMP_COUNT)
	_lamp_out.resize(LAMP_COUNT)

	set_process(false)


func place(anchor: Transform3D, spot: GaugeSpot) -> void:
	var angles: Vector3 = spot.turn * (PI / 180.0)
	var turned := Basis.from_euler(angles, EULER_ORDER_YXZ)

	transform = anchor * Transform3D(turned, spot.at) * Transform3D(
		Basis.IDENTITY,
		Vector3(0.0, 0.0, -SINK_M),
	)


func _ready() -> void:
	await get_tree().process_frame

	var engine: VehicleEngine = _vehicle.engine_node
	if engine == null or engine.config == null or _vehicle.wheels.is_empty():
		return

	_limiter_rpm = engine.config.rev_limiter_rpm
	_rpm_max = ceilf(maxf(engine.config.max_rpm, _limiter_rpm + 100.0) / 1000.0) * 1000.0

	add_to_group(GameSettings.GROUP)
	await _build_face()

	var shape: Texture2D = await GaugeFace.bake_shape(get_tree().root, _car, _spot.shape)

	if not is_inside_tree():
		return

	_material.set_shader_parameter(&"shape", shape)
	_material.set_shader_parameter(&"rpm_max", _rpm_max)

	set_process(true)


func apply_setting(id: StringName) -> void:
	if id == &"units":
		_build_face()


func _build_face() -> void:
	var per_mps: float = GameSettings.speed_per_mps()
	var speed_max: float = _speed_scale(per_mps)
	var redline: float = _limiter_rpm - REDLINE_BELOW_RPM

	var face: Texture2D = await GaugeFace.bake(
		get_tree().root,
		_rpm_max,
		redline,
		speed_max,
		GameSettings.speed_unit(),
	)

	if not is_inside_tree():
		return

	_per_mps = per_mps
	_speed_max = speed_max

	_material.set_shader_parameter(&"atlas", face)
	_material.set_shader_parameter(&"speed_max", _speed_max)
	_hud.configure(face, _rpm_max, redline)


func _speed_scale(per_mps: float) -> float:
	var drivetrain: DrivetrainConfig = _vehicle.drivetrain_node.config

	var top_gear: float = absf(drivetrain.gear_ratios[drivetrain.gear_ratios.size() - 1])
	var ratio: float = maxf(top_gear * drivetrain.final_drive_ratio, 0.1)
	var radius: float = _vehicle.wheels[0].suspension_config.wheel_radius

	var top: float = _limiter_rpm * TAU / 60.0 * radius / ratio
	top = minf(top * per_mps, SPEED_CAP_KMH / GameSettings.KMH_PER_MPS * per_mps)

	var choices: Array[float] = (
		SPEED_CHOICES if per_mps == GameSettings.KMH_PER_MPS else MPH_CHOICES
	)

	for choice in choices:
		if choice >= top * 0.95:
			return choice

	return choices[choices.size() - 1]


func _process(delta: float) -> void:
	_clock += delta

	_slow_s -= delta
	if _slow_s <= 0.0:
		_slow_s = SLOW_STEP_S
		_read_slow()

	var engine: VehicleEngine = _vehicle.engine_node
	var drivetrain: Drivetrain = _vehicle.drivetrain_node

	var sweep: float = sin(PI * clampf((_clock - SWEEP_DELAY_S) / SWEEP_S, 0.0, 1.0))
	var speed: float = _vehicle.linear_velocity.length() * _per_mps

	_speed_shown = lerpf(
		_speed_shown,
		maxf(speed, sweep * _speed_max),
		1.0 - exp(-SPEED_FOLLOW * delta),
	)
	_rpm_shown = lerpf(
		_rpm_shown,
		maxf(engine.current_rpm, sweep * _rpm_max),
		1.0 - exp(-RPM_FOLLOW * delta),
	)

	var gear: String = drivetrain.get_gear_name()
	var second: int = -1
	if gear.length() > 1:
		second = GaugeFace.GLYPHS.find(gear[1])

	var shift_light: float = _shift_light(engine.current_rpm, drivetrain.is_shifting, delta)

	var blink: bool = fposmod(_clock * FLASH_HZ, 1.0) < 0.5
	for i in range(_lamp_count):
		_lamp_out[i] = _lamp_base[i] if blink or _lamp_blink[i] == 0 else 0.0

	var m: ShaderMaterial = _material
	m.set_shader_parameter(&"speed_needle", _speed_shown)
	m.set_shader_parameter(&"rpm_needle", _rpm_shown)
	m.set_shader_parameter(&"speed_digits", int(roundf(speed)))
	m.set_shader_parameter(&"gear_cell", GaugeFace.GLYPHS.find(gear[0]))
	m.set_shader_parameter(&"gear_second", second)
	m.set_shader_parameter(&"gear_dim", 1.0 if drivetrain.is_shifting else 0.0)
	_push_shared(m, shift_light)

	_update_hud()
	if _hud.visible:
		_push_hud(speed, gear, drivetrain.is_shifting, _shift_level)

	if _status != null:
		_status.step(delta)


func _push_hud(speed: float, gear: String, shifting: bool, shift_light: float) -> void:
	_hud.show_reading(int(roundf(speed)), gear, shifting)

	var m: ShaderMaterial = _hud.material
	m.set_shader_parameter(&"rpm_shown", _rpm_shown)
	m.set_shader_parameter(&"temp_frac", _temp_frac)
	m.set_shader_parameter(&"temp_level", _temp_level)
	m.set_shader_parameter(&"oil_frac", _oil_frac)
	m.set_shader_parameter(&"oil_level", _oil_level)
	_push_shared(m, shift_light)


func _push_shared(m: ShaderMaterial, shift_light: float) -> void:
	m.set_shader_parameter(&"shift_light", shift_light)
	m.set_shader_parameter(&"shift_heat", _shift_heat)
	m.set_shader_parameter(&"lamp_count", _lamp_count)
	m.set_shader_parameter(&"lamp_cell", _lamp_cells)
	m.set_shader_parameter(&"lamp_level", _lamp_out)


func _shift_light(rpm: float, shifting: bool, delta: float) -> float:
	var want: float = 0.0
	var heat: float = 0.0
	if not shifting:
		want = smoothstep(
			_limiter_rpm - SHIFT_START_BELOW_RPM,
			_limiter_rpm - SHIFT_FULL_BELOW_RPM,
			rpm,
		)
		heat = smoothstep(
			_limiter_rpm - SHIFT_RED_FROM_BELOW_RPM,
			_limiter_rpm - SHIFT_RED_FULL_BELOW_RPM,
			rpm,
		)

	var rate: float = SHIFT_ATTACK if want > _shift_level else SHIFT_RELEASE
	_shift_level = lerpf(_shift_level, want, 1.0 - exp(-rate * delta))
	_shift_heat = lerpf(_shift_heat, heat, 1.0 - exp(-rate * delta))

	var wave: float = 0.5 - 0.5 * cos(TAU * SHIFT_PULSE_HZ * _clock)
	return _shift_level * (1.0 - SHIFT_PULSE_DEPTH * _shift_heat * wave)


func _update_hud() -> void:
	if not is_instance_valid(_camera):
		_camera = get_tree().get_first_node_in_group("game_camera") as GameCamera

	var driven: bool = _camera != null and _camera.target_vehicle == _vehicle

	_hud.visible = (
		driven and _camera.current_mode == GameCamera.CameraMode.FOLLOW and not _camera.is_inside()
	)

	if not driven:
		_status_data.hit_pending = false

		if _status != null:
			_status.clear()

		return

	if _status_data.hit_pending:
		_status_data.hit_pending = false

		if _status == null:
			_status = StatusHud.new()
			add_child(_status)

		if not _status.visible:
			_status.show_levels(_status_data.read(), true)

		_status.hold()


func _read_slow() -> void:
	var vehicle: Vehicle = _vehicle
	var found: Array[Vector3i] = []
	var switched_off: Array[Vector3i] = []

	var moving: bool = vehicle.linear_velocity.length() > PARKED_MPS
	if vehicle.handbrake_latched or vehicle.handbrake_input > 0.05:
		found.append(Vector3i(0, 2, 1 if vehicle.handbrake_latched and moving else 0))

	if vehicle.assists != null:
		var config: AssistsConfig = vehicle.assists_config
		_assist(found, switched_off, 2, config.abs_enabled, vehicle.assists.abs_active)
		_assist(found, switched_off, 3, config.tcs_enabled, vehicle.assists.tcs_active)
		_assist(found, switched_off, 4, config.esc_enabled, vehicle.assists.esc_active)

	var mechanical: MechanicalDamage = vehicle.mechanical_damage
	if mechanical != null:
		_temp_frac = clampf(inverse_lerp(TEMP_COLD_C, TEMP_HOT_C, mechanical.coolant_c), 0.0, 1.0)
		_oil_frac = clampf(mechanical.oil_pressure, 0.0, 1.0)

	if _status != null and _status.visible:
		_status.show_levels(_status_data.read())

	for lamp in DashLamps.read(vehicle):
		if lamp.kind == DashIcons.Icon.TEMPERATURE:
			_temp_level = float(lamp.level)
		elif lamp.kind == DashIcons.Icon.OIL:
			_oil_level = float(lamp.level)

		if lamp.level != DashLamps.Level.OFF:
			found.append(Vector3i(LAMP_FOR_KIND[lamp.kind], int(lamp.level), 0))

	found.sort_custom(
		func(a: Vector3i, b: Vector3i) -> bool:
			return a.y > b.y or (a.y == b.y and a.x < b.x),
	)
	found.append_array(switched_off)

	_lamp_count = mini(found.size(), LAMP_COUNT)
	for i in range(_lamp_count):
		_lamp_cells[i] = float(found[i].x)
		_lamp_base[i] = float(found[i].y)
		_lamp_blink[i] = found[i].z


func _assist(
	found: Array[Vector3i],
	switched_off: Array[Vector3i],
	cell: int,
	enabled: bool,
	active: bool,
) -> void:
	if active:
		found.append(Vector3i(cell, 1, 1))
	elif not enabled:
		switched_off.append(Vector3i(cell, 1, 0))

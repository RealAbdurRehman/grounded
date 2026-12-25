class_name Vehicle
extends RoadCar

const GEAR_HOLD_FREE: float = 0.02
const GEAR_HOLD_FADE: float = 0.02

## Wheels this far apart are on different axles.
const AXLE_GAP_M: float = 0.3

const OBSTACLE_STEER_FILTER_S: float = 0.05

const LINE_LOCK_START_MPS: float = 1.5
const LINE_LOCK_END_MPS: float = 4.0

const HANDBRAKE_FREES_AT: float = 0.5

const SETTLE_MAX_SPEED_MPS: float = 5.0
const SETTLE_SLIP_MPS: float = 0.5
const SETTLE_FULL_SLIP_MPS: float = 3.0

const SETTLE_TORQUE_NM: float = 3000.0

const SLIDE_START_RAD: float = 0.1
const SLIDE_FULL_RAD: float = 0.2
const SLIDE_MIN_SPEED_MPS: float = 4.0

const COUNTERSTEER_RATE: float = 3.0

const HOLD_GAIN_S: float = 2.0
const HOLD_LIMIT_RAD: float = 0.0087
const HOLD_FADE_START_RAD_S: float = 0.035
const HOLD_FADE_END_RAD_S: float = 0.07

const UNFLIP_BELOW_UP_Y: float = 0.7
const UNFLIP_MAX_MPS: float = 3.0

const UNFLIP_RAY_UP_M: float = 1.0
const UNFLIP_RAY_DOWN_M: float = 20.0
const UNFLIP_MAX_STEP_M: float = 0.6

const UNFLIP_FREE_PASSES: int = 4
const UNFLIP_SAFE_MS: int = 500


class WheelPair extends RefCounted:
	var left: Wheel
	var right: Wheel

	var axle_index: int = 0


@export var config: ChassisConfig

@export_group("Wheels")

@export_group("References")
@export var engine_node: VehicleEngine
@export var drivetrain_node: Drivetrain

@export var center_of_mass_node: Marker3D

@export_group("Assists")
@export var assists_config: AssistsConfig

@export_group("Aerodynamics")
@export var aero_config: AeroConfig = AeroConfig.new()

@export_group("Damage")
@export_range(0.5, 5.0, 0.05) var mechanical_toughness: float = 1.3

var input_enabled: bool = true
var held: bool = false

var throttle_input: float = 0.0
var throttle_demand: float = 0.0

var brake_input: float = 0.0
var handbrake_input: float = 0.0
var steer_input: float = 0.0

var handbrake_latched: bool = false

var gear_hold: float = 0.0

var steer_cap_rad: float = 0.0
var steer_angle_rad: float = 0.0
var road_steer_rad: float = 0.0

var assists: Assists
var steering: Steering = Steering.new()

var aero: Aero
var water: Water

var mechanical_damage: MechanicalDamage

var obstacles: ObstacleSolver = ObstacleSolver.new()

var is_line_locked: bool = false

var countersteer: float = 0.0

var wheel_pairs: Array[WheelPair] = []
var _gear_holding: bool = false

var _com_applied: Vector3 = Vector3.INF

var _factory_assists: AssistsConfig
var _factory_gearbox: Drivetrain.TransmissionType

var _wheelbase_m: float = 2.7

var _steer_lever_m: Dictionary[Wheel, float] = { }
var _steer_reference_lever_m: float = 2.7
var _steer_reference: Wheel

var _steer_x_offset: Dictionary[Wheel, float] = { }

var _obstacle_steer_nm: float = 0.0


func _ready() -> void:
	mass = config.vehicle_mass

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_sync_center_of_mass()

	continuous_cd = true

	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE

	linear_damp = 0.0
	angular_damp = 0.0

	_find_wheels()
	if wheels.is_empty():
		set_physics_process(false)
		return

	_build_axles()
	_name_wheels()

	_cache_steering_geometry()
	steer_cap_rad = deg_to_rad(config.max_steer_angle_deg)

	_take_settings()
	assists = Assists.new(self, assists_config, _wheelbase_m)

	aero = Aero.new(self)
	water = Water.new(self)

	damage = CarDamage.new(self)
	deformer = CarDeformer.new(self, get_node_or_null(^"Body/Model") as Node3D)

	damage.part_hit.connect(deformer.dent)
	damage.repaired.connect(deformer.repair)
	damage.repaired.connect(water.repair)

	var body := get_node_or_null(^"Body") as CarBody
	var definition: CarDefinition = body.definition if body != null else null
	var panel_list: Array[CarPanel] = []
	if definition != null:
		panel_list = definition.damage_panels()

	fit_damage(definition, get_node_or_null(^"Body/Model") as Node3D, panel_list, self)

	damage.repaired.connect(wheel_damage.repair)
	damage.repaired.connect(crash_effects.repair)

	if panel_damage != null:
		damage.piece_pushed.connect(panel_damage.on_piece_pushed)
		damage.repaired.connect(panel_damage.repair)

	mechanical_damage = MechanicalDamage.new(self)

	deformer.crashed.connect(mechanical_damage.on_crash)
	wheel_damage.loaded.connect(mechanical_damage.on_wheel_load)
	damage.repaired.connect(mechanical_damage.repair)
	damage.repaired.connect(scraping.repair)

	tire_smoke = TireSmoke.new(self)
	add_child(tire_smoke)

	tire_marks = TireMarks.new(self)

	terrain_spray = TerrainSpray.new(self)
	add_child(terrain_spray)

	tire_rut = TireRut.new(self)

	add_child(CarAudio.new(self))

	var minimap := MinimapHud.new()
	add_child(minimap)

	var course := RaceCourse.new()
	course.timed.connect(minimap.show_race)
	course.ended.connect(minimap.hide_race)
	course.marked.connect(minimap.mark)
	course.fielded.connect(minimap.show_rivals)
	add_child(course)

	var tires := TireHud.new(self)
	tires.toggled.connect(course.cover_hud)
	add_child(tires)

	add_child(LoadingScreen.new(self))


func _process(_delta: float) -> void:
	if panel_damage != null:
		panel_damage.update_visuals()


func _physics_process(delta: float) -> void:
	_handle_inputs(delta)

	_update_gear_hold()
	_compute_anti_roll_bars()
	_update_drivetrain_and_wheels(delta)

	step_tires(delta, tire_smoke, tire_marks, terrain_spray, tire_rut)

	aero.apply()
	water.step(delta)

	damage.step()
	impacts.step(damage.impulse_scale)
	deformer.step()

	wheel_damage.step(delta)

	if panel_damage != null:
		panel_damage.step(delta)

	mechanical_damage.step(delta)
	scraping.step(delta)
	crash_effects.step(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("parking_brake"):
		handbrake_latched = not handbrake_latched

	if event.is_action_pressed("repair_car"):
		damage.reset()

	if event.is_action_pressed("unflip_car"):
		unflip()

	if assists_config == null:
		return

	if event.is_action_pressed("toggle_abs"):
		assists_config.abs_enabled = not assists_config.abs_enabled
		GameSettings.remember(&"abs", GameSettings.state(assists_config.abs_enabled))

	if event.is_action_pressed("toggle_tcs"):
		assists_config.tcs_enabled = not assists_config.tcs_enabled
		GameSettings.remember(&"tcs", GameSettings.state(assists_config.tcs_enabled))

	if event.is_action_pressed("toggle_esc"):
		assists_config.esc_enabled = not assists_config.esc_enabled
		GameSettings.remember(&"esc", GameSettings.state(assists_config.esc_enabled))


func unflip() -> void:
	if global_basis.y.y > UNFLIP_BELOW_UP_Y or linear_velocity.length() > UNFLIP_MAX_MPS:
		return

	var nose: Vector3 = -global_basis.z
	if Vector2(nose.x, nose.z).length() < 0.5:
		nose = global_basis.y * -signf(nose.y)

	nose.y = 0.0

	var heading := Basis.looking_at(nose.normalized())
	var middle: Vector3 = to_global(center_of_mass)

	var cars: Array[RID] = []
	for car: CollisionObject3D in get_tree().get_nodes_in_group(CarDamage.CAR_GROUP):
		cars.append(car.get_rid())

	var below: Dictionary = _ground_under(middle, cars)
	if below.is_empty():
		return

	var normal: Vector3 = below["normal"]
	if normal.y < UNFLIP_BELOW_UP_Y:
		normal = Vector3.UP

	var ground := Plane(normal, below["position"])

	var lows: Array[Vector3] = []
	var heights: Array[float] = []

	var along: Vector3 = Vector3.ZERO
	var across: Vector3 = Vector3.ZERO

	for w in wheels:
		var suspension: SuspensionConfig = w.suspension_config

		var low: Vector3 = to_local(w.global_position) - center_of_mass
		low.y += (
			suspension.alignment_compression
			- suspension.suspension_rest_length - suspension.wheel_radius
		)

		var spot: Vector3 = middle + heading * Vector3(low.x, 0.0, low.z)
		var slope_y: float = (ground.d - normal.x * spot.x - normal.z * spot.z) / normal.y

		var hit: Dictionary = _ground_under(spot, cars)
		spot.y = slope_y
		if not hit.is_empty() and absf(hit["position"].y - slope_y) < UNFLIP_MAX_STEP_M:
			spot.y = hit["position"].y

		lows.append(low)
		heights.append(spot.y)

		along += spot if w.is_front else -spot
		across += spot * signf(low.x)

	var level := Basis.looking_at(along, across.cross(along))

	var height: float = -INF
	for i in range(lows.size()):
		height = maxf(height, heights[i] - (level * lows[i]).y)

	var held_at := Vector3(middle.x, height + Garage.DROP_M, middle.z)
	_move_clear(Transform3D(level, held_at - level * center_of_mass))


func _ground_under(at: Vector3, exclude: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		at + Vector3.UP * UNFLIP_RAY_UP_M,
		at + Vector3.DOWN * UNFLIP_RAY_DOWN_M,
		wheels[0].collision_mask,
		exclude,
	)

	return get_world_3d().direct_space_state.intersect_ray(query)


func _move_clear(pose: Transform3D) -> void:
	var probe := PhysicsTestMotionParameters3D.new()
	var found := PhysicsTestMotionResult3D.new()
	probe.from = pose

	for i in UNFLIP_FREE_PASSES:
		PhysicsServer3D.body_test_motion(get_rid(), probe, found)

		var free: Transform3D = probe.from
		free.origin += found.get_travel()
		probe.from = free

	var shift: Transform3D = probe.from * global_transform.affine_inverse()

	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = probe.from
	force_update_transform()
	reset_physics_interpolation()

	for w in wheels:
		w.settle()

	if panel_damage != null:
		panel_damage.follow(shift)
		remember_motion(Vector3.ZERO)

	damage.protect(UNFLIP_SAFE_MS)


func apply_setting(id: StringName) -> void:
	if id == &"damage":
		_undo_damage()

	if assists_config != null:
		assists_config.abs_enabled = GameSettings.pick(&"abs", _factory_assists.abs_enabled)
		assists_config.tcs_enabled = GameSettings.pick(&"tcs", _factory_assists.tcs_enabled)
		assists_config.esc_enabled = GameSettings.pick(&"esc", _factory_assists.esc_enabled)

	match GameSettings.value(&"gearbox"):
		0:
			drivetrain_node.transmission_type = _factory_gearbox

		1:
			drivetrain_node.transmission_type = Drivetrain.TransmissionType.AUTOMATIC

		2:
			drivetrain_node.transmission_type = Drivetrain.TransmissionType.MANUAL_SEQUENTIAL


func repair_tire(wheel: Wheel) -> void:
	wheel_damage.repair_wheel(wheel)
	wheel.renew_tire()


func _undo_damage() -> void:
	if not GameSettings.body_damage():
		damage.reset()

	elif not GameSettings.part_damage():
		wheel_damage.repair()
		mechanical_damage.repair()


func _take_settings() -> void:
	add_to_group(GameSettings.GROUP)

	_factory_gearbox = drivetrain_node.transmission_type
	_factory_assists = assists_config
	if assists_config != null:
		assists_config = assists_config.duplicate() as AssistsConfig

	apply_setting(&"")


func corner_wheel(front: bool, right: bool) -> Wheel:
	var axle: Array = axles[0] if front else axles[-1]
	return axle[-1] if right else axle[0]


func front_wheel() -> Wheel:
	return axles[0][0]


func rear_wheel() -> Wheel:
	return axles[-1][0]


func get_gear_hold_torque_nm(wheel: Wheel) -> float:
	return gear_hold * config.gear_hold_strength * brakes_for(wheel).max_torque_nm


func brakes_for(wheel: Wheel) -> BrakeConfig:
	return config.front_brakes if wheel.is_front else config.rear_brakes


func get_handbrake_torque_nm(wheel: Wheel) -> float:
	if not wheel.has_handbrake:
		return 0.0

	return handbrake_input * brakes_for(wheel).handbrake_torque_nm


func _sync_center_of_mass() -> void:
	var local_com: Vector3 = to_local(center_of_mass_node.global_position)
	if local_com.is_equal_approx(_com_applied):
		return

	_com_applied = local_com
	center_of_mass = local_com


func _action_strength(action: StringName) -> float:
	if not input_enabled:
		return 0.0

	return Input.get_action_strength(action)


func _handle_inputs(delta: float) -> void:
	var throttle_target: float = _action_strength("throttle")
	var brake_target: float = _action_strength("brake")
	if held:
		throttle_target = 0.0
		brake_target = 1.0

	var pedal_rate: float = config.brake_pedal_rate
	if brake_target < brake_input:
		pedal_rate *= 3.0

	brake_input = move_toward(brake_input, brake_target, delta * pedal_rate)

	var handbrake_target: float = _action_strength("handbrake")
	if handbrake_latched or held:
		handbrake_target = 1.0

	var handbrake_rate: float = config.handbrake_pull_rate
	if handbrake_target < handbrake_input:
		handbrake_rate = config.handbrake_release_rate

	handbrake_input = move_toward(handbrake_input, handbrake_target, delta * handbrake_rate)

	_update_line_lock(throttle_target, brake_target)

	var override: float = 0.0
	if config.brake_overrides_throttle and not is_line_locked:
		override = clampf((brake_input - 0.1) / 0.3, 0.0, 1.0)

	var final_throttle_target: float = throttle_target * (1.0 - override)
	throttle_demand = final_throttle_target

	var throttle_rate: float = config.throttle_ramp_speed
	if final_throttle_target < throttle_input:
		throttle_rate *= 2.0

	throttle_input = move_toward(throttle_input, final_throttle_target, delta * throttle_rate)
	_update_steering(delta)


func _update_line_lock(throttle_target: float, brake_target: float) -> void:
	var limit: float = LINE_LOCK_END_MPS if is_line_locked else LINE_LOCK_START_MPS

	is_line_locked = (
		config.line_lock and throttle_target > 0.5 and brake_target > 0.3
		and drivetrain_node.is_in_gear() and linear_velocity.length() < limit
	)


func _handbrake_pulled() -> bool:
	return (
		config.handbrake_frees_driveline and not handbrake_latched
		and handbrake_input > HANDBRAKE_FREES_AT
	)


func _driveline_wheels() -> Array[Wheel]:
	var driven: Array[Wheel] = []
	for axle in axles:
		for w: Wheel in axle:
			if w.is_driven and not w.detached:
				driven.append(w)

	if not (is_line_locked or _handbrake_pulled()):
		return driven

	var kept: Array[Wheel] = []
	for w in driven:
		var wanted: bool = not w.is_front if is_line_locked else not w.has_handbrake
		if wanted:
			kept.append(w)

	if kept.is_empty() and is_line_locked:
		return driven

	return kept


func _spin_settle_torque_nm(wheel: Wheel) -> float:
	var speed: float = linear_velocity.length()
	if throttle_demand > 0.05 or not wheel.is_driven or speed > SETTLE_MAX_SPEED_MPS:
		return 0.0

	var rim_mps: float = (absf(wheel.angular_velocity_rad_s) * wheel.suspension_config.wheel_radius)
	var spare: float = rim_mps - speed - SETTLE_SLIP_MPS

	return clampf(spare / SETTLE_FULL_SLIP_MPS, 0.0, 1.0) * SETTLE_TORQUE_NM


func _find_wheels() -> void:
	wheels.clear()
	_collect_wheels(self)

	for w in wheels:
		w.mass_fraction = 1.0 / float(wheels.size())


func _collect_wheels(node: Node) -> void:
	for child in node.get_children():
		if child is Wheel:
			wheels.append(child)

		_collect_wheels(child)


func _build_axles() -> void:
	axles.clear()
	wheel_pairs.clear()

	var ordered: Array[Wheel] = wheels.duplicate()
	ordered.sort_custom(
		func(a: Wheel, b: Wheel) -> bool:
			return to_local(a.global_position).z < to_local(b.global_position).z,
	)

	var axle_z: float = INF
	for w in ordered:
		var z: float = to_local(w.global_position).z

		if axles.is_empty() or absf(z - axle_z) > AXLE_GAP_M:
			var fresh: Array[Wheel] = []
			axles.append(fresh)

			axle_z = z

		axles[-1].append(w)

	for index in range(axles.size()):
		var axle: Array = axles[index]
		axle.sort_custom(
			func(a: Wheel, b: Wheel) -> bool:
				return to_local(a.global_position).x < to_local(b.global_position).x,
		)

		for w: Wheel in axle:
			w.axle_index = index
			w.is_front = index == 0

		for i in range(int(axle.size() / 2.0)):
			var pair := WheelPair.new()
			pair.left = axle[i]
			pair.right = axle[axle.size() - 1 - i]
			pair.axle_index = index

			wheel_pairs.append(pair)


func _name_wheels() -> void:
	for index in range(axles.size()):
		var axle: Array = axles[index]

		var prefix: String = ""
		if axles.size() > 1:
			if index == 0:
				prefix = "F"
			elif index == axles.size() - 1:
				prefix = "R"
			else:
				prefix = "M" if axles.size() == 3 else "M%d" % index

		var left_seen: int = 0
		for i in range(axle.size()):
			var w: Wheel = axle[i]
			var x: float = to_local(w.global_position).x

			var side: String = "C"
			if x < -Wheel.CENTER_WHEEL_M:
				left_seen += 1
				side = "L" if left_seen == 1 else "L%d" % left_seen

			w.label = prefix + side

		var seen: int = 0
		for i in range(axle.size() - 1, -1, -1):
			var w: Wheel = axle[i]
			if to_local(w.global_position).x > Wheel.CENTER_WHEEL_M:
				seen += 1
				w.label = prefix + ("R" if seen == 1 else "R%d" % seen)


func _cache_steering_geometry() -> void:
	var steered: Array[Wheel] = []
	var fixed: Array[Wheel] = []
	for w in wheels:
		if w.can_steer:
			steered.append(w)
		else:
			fixed.append(w)

	var pivot_from: Array[Wheel] = fixed if not fixed.is_empty() else wheels

	var pivot_z: float = 0.0
	for w in pivot_from:
		pivot_z += to_local(w.global_position).z

	pivot_z /= float(pivot_from.size())

	_steer_lever_m.clear()
	_steer_x_offset.clear()

	_steer_reference = wheels[0]
	_steer_reference_lever_m = 0.0

	var wheelbase: float = 0.0
	for w in steered:
		var lever: float = pivot_z - to_local(w.global_position).z
		_steer_lever_m[w] = lever

		if absf(lever) > absf(_steer_reference_lever_m):
			_steer_reference_lever_m = lever
			_steer_reference = w

		wheelbase = maxf(wheelbase, lever)

		var mid_x: float = 0.0
		var axle: Array = axles[w.axle_index]
		for other: Wheel in axle:
			mid_x += to_local(other.global_position).x

		mid_x /= float(axle.size())

		_steer_x_offset[w] = to_local(w.global_position).x - mid_x

	if steered.is_empty():
		wheelbase = to_local(rear_wheel().global_position).z - to_local(
			front_wheel().global_position
		).z

	if _steer_reference_lever_m == 0.0:
		_steer_reference_lever_m = 1.0

	_steer_reference_lever_m = absf(_steer_reference_lever_m)

	_wheelbase_m = maxf(wheelbase, 0.5)


func _update_steering(delta: float) -> void:
	steer_input = _action_strength("steer_left") - _action_strength("steer_right")

	var lock_rad: float = deg_to_rad(config.max_steer_angle_deg) * mechanical_damage.steer_lock_scale()
	steer_cap_rad = _speed_steer_cap_rad(linear_velocity.length(), lock_rad)
	steer_cap_rad = _countersteer_cap_rad(steer_cap_rad, lock_rad)

	var target_rad: float = steer_input * steer_cap_rad
	if absf(steer_input) <= 0.02:
		target_rad = _hold_line_rad()

	var cap_fraction: float = clampf(steer_cap_rad / lock_rad, 0.15, 1.0)
	var rate_rad_s: float = deg_to_rad(config.steer_rate_deg_s) * cap_fraction
	rate_rad_s *= mechanical_damage.steer_rate_scale()
	rate_rad_s *= lerpf(1.0, COUNTERSTEER_RATE, countersteer)

	steering.strength_scale = mechanical_damage.steer_strength_scale()
	steering.extra_friction_nm = mechanical_damage.steer_friction_nm()

	steer_angle_rad = steering.step(
		config,
		delta,
		steer_angle_rad,
		steer_input,
		target_rad,
		rate_rad_s,
		lock_rad,
		_tire_steering_torque_nm(delta),
		linear_velocity.length(),
	)

	road_steer_rad = mechanical_damage.road_angle(steer_angle_rad)

	for w in wheels:
		if w.can_steer:
			w.steer_angle_rad = _ackermann_angle_rad(road_steer_rad, w)


func _hold_line_rad() -> float:
	var yaw_rate: float = angular_velocity.dot(global_basis.orthonormalized().y)
	var share: float = 1.0 - smoothstep(HOLD_FADE_START_RAD_S, HOLD_FADE_END_RAD_S, absf(yaw_rate))

	return clampf(-yaw_rate * HOLD_GAIN_S, -HOLD_LIMIT_RAD, HOLD_LIMIT_RAD) * share


func _tire_steering_torque_nm(delta: float) -> float:
	var total: float = 0.0
	var obstacles_nm: float = 0.0
	for w in wheels:
		total += w.steering_torque_nm
		obstacles_nm += w.obstacle_steer_torque_nm

	var blend: float = 1.0 - exp(-delta / OBSTACLE_STEER_FILTER_S)
	_obstacle_steer_nm = lerpf(_obstacle_steer_nm, obstacles_nm, blend)

	return total + _obstacle_steer_nm


func _speed_steer_cap_rad(speed: float, lock_rad: float) -> float:
	var sensitivity: float = config.steer_speed_sensitivity
	if sensitivity <= 0.0:
		return lock_rad

	var tire: Tire = _steer_reference.tire_model
	var ref_load: float = tire.reference_load_n
	var mu: float = tire.peak_lateral_force_n(ref_load, _steer_reference.grip_scale()) / ref_load

	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var corner_accel: float = mu * gravity * gravity_scale

	var geometric_rad: float = atan(_wheelbase_m * corner_accel / maxf(speed * speed, 0.01))
	var slip_rad: float = config.steer_slip_allowance * _steer_reference.alpha_peak()
	var grip_cap_rad: float = minf(geometric_rad + slip_rad, lock_rad)

	return lerpf(lock_rad, grip_cap_rad, sensitivity)


func _countersteer_cap_rad(cap_rad: float, lock_rad: float) -> float:
	countersteer = 0.0

	var rear: Vector3 = (axles[-1][0].global_position + axles[-1][-1].global_position) * 0.5
	var slide_rad: float = _travel_angle_rad(rear)
	if slide_rad * steer_input <= 0.0:
		return cap_rad

	var front_rad: float = _travel_angle_rad(_steer_reference.global_position)
	var needed_rad: float = minf(absf(front_rad) + cap_rad, lock_rad)
	countersteer = smoothstep(SLIDE_START_RAD, SLIDE_FULL_RAD, absf(slide_rad))

	return lerpf(cap_rad, maxf(cap_rad, needed_rad), countersteer)


func _travel_angle_rad(point: Vector3) -> float:
	var velocity: Vector3 = velocity_at(self, point)
	var moving: Vector3 = global_basis.orthonormalized().inverse() * velocity

	if -moving.z < SLIDE_MIN_SPEED_MPS:
		return 0.0

	return atan2(-moving.x, -moving.z)


func _ackermann_angle_rad(centre_rad: float, wheel: Wheel) -> float:
	return config.wheel_angle_rad(
		centre_rad,
		_steer_lever_m.get(wheel, _steer_reference_lever_m),
		_steer_reference_lever_m,
		_steer_x_offset.get(wheel, 0.0),
	)


func _compute_anti_roll_bars() -> void:
	for w in wheels:
		w.arb_force_n = 0.0

	for pair in wheel_pairs:
		var stiffness: float = config.front_arb_stiffness
		if pair.axle_index > 0:
			stiffness = config.rear_arb_stiffness

		_set_axle_arb(pair.left, pair.right, stiffness)


func _set_axle_arb(left: Wheel, right: Wheel, stiffness: float) -> void:
	if left.detached or right.detached:
		return

	var diff: float = left.spring_displacement - right.spring_displacement
	var force: float = diff * stiffness
	left.arb_force_n = force
	right.arb_force_n = -force


func _update_drivetrain_and_wheels(delta: float) -> void:
	var driven_wheels: Array[Wheel] = _driveline_wheels()

	var driver_brake_nm: Dictionary[Wheel, float] = { }
	for w in wheels:
		var brake_nm: float = brake_input * brakes_for(w).max_torque_nm
		if is_line_locked:
			brake_nm = (
				0.0
				if w in driven_wheels
				else brake_input
				* config \
						.front_brakes \
						.max_torque_nm
			)

		driver_brake_nm[w] = 0.0 if w.detached else brake_nm

	assists.suppressed = is_line_locked
	assists.update(delta, throttle_input, driver_brake_nm, handbrake_input)

	drivetrain_node.hold_gear = is_line_locked
	drivetrain_node.input_enabled = input_enabled

	drivetrain_node.setup_driveline(driven_wheels)
	drivetrain_node.set_loose_wheels(mechanical_damage.broken_axles())
	var driveline_speed: float = drivetrain_node.get_input_speed_rad_s()

	var forward_speed: float = linear_velocity.dot(-global_transform.basis.z)

	drivetrain_node.shift_time_scale = mechanical_damage.shift_time_scale()
	if drivetrain_node.is_clutch_engaged() and mechanical_damage.pops_out(delta, throttle_input):
		drivetrain_node.current_gear_index = 1

	drivetrain_node.handle_transmission(
		engine_node.current_rpm,
		forward_speed,
		driveline_speed,
		engine_node.is_rev_limiter_active,
		throttle_demand,
	)

	engine_node.power_factor = mechanical_damage.power_factor()
	engine_node.boost_factor = mechanical_damage.boost_factor()
	engine_node.drag_nm = mechanical_damage.engine_drag_nm()
	engine_node.is_seized = mechanical_damage.seized or water.engine_drowned

	var target_engine_rpm: float = drivetrain_node.calculate_target_engine_rpm(driveline_speed)
	var engine_torque: float = engine_node.update_engine(
		delta,
		assists.filter_throttle(throttle_input),
		target_engine_rpm,
		drivetrain_node.is_clutch_engaged(),
		drivetrain_node.is_shifting,
		drivetrain_node.is_launch_gear(),
	)

	var total_wheel_torque: float = (
		drivetrain_node.calculate_wheel_drive_torque(engine_torque) * engine_node.converter_gain
	)

	var engine_inertia: float = 0.0
	if drivetrain_node.is_clutch_engaged() and engine_node.config and drivetrain_node.config:
		var total_ratio: float = drivetrain_node.get_current_ratio() * drivetrain_node \
				.config \
				.final_drive_ratio
		engine_inertia = engine_node.config.flywheel_inertia * total_ratio * total_ratio

	var drive_torques: Dictionary[Wheel, float] = drivetrain_node.split_drive_torque(
		total_wheel_torque,
		engine_torque >= 0.0,
		engine_inertia,
		delta,
	)

	mechanical_damage.load_axles(drive_torques, delta)

	for w in wheels:
		var w_drive_torque: float = drive_torques.get(w, 0.0)
		var w_reflected: float = engine_inertia * drivetrain_node.get_wheel_share(w)

		var w_brake_torque: float = (
			assists.brake_torque(w) * mechanical_damage.brake_factor(w)
			+ get_handbrake_torque_nm(w) + get_gear_hold_torque_nm(w)
			+ mechanical_damage.seized_torque_nm(w) + _spin_settle_torque_nm(w)
		)

		if w.detached:
			w_brake_torque = Wheel.HUB_LOCK_NM

		w.damper_health = mechanical_damage.damper_health(w)

		w.update_wheel(self, delta, w_drive_torque, w_brake_torque, w_reflected)
		w.find_obstacles(self, delta)
		w.update_squash(self, delta)

	obstacles.solve(self, wheels, delta)


func _update_gear_hold() -> void:
	if not drivetrain_node.is_in_gear():
		_gear_holding = false
		gear_hold = 0.0

		return

	var speed: float = linear_velocity.length()
	var limit: float = config.gear_hold_speed

	if _gear_holding:
		_gear_holding = speed < limit * 2.0
	else:
		_gear_holding = speed < limit

	var release: float = 1.0 - clampf((throttle_input - GEAR_HOLD_FREE) / GEAR_HOLD_FADE, 0.0, 1.0)
	gear_hold = release if _gear_holding else 0.0

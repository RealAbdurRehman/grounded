class_name Drivetrain
extends Node

enum TransmissionType {
	MANUAL_SEQUENTIAL,
	AUTOMATIC,
}

## Prevents the gearbox rapidly shifting back and forth.
const AUTO_HYSTERESIS: float = 1.08

## Throttle below this counts as having the foot off the pedal.
const AUTO_LIFT_THROTTLE: float = 0.05

## Picks the lowest gear that keeps the engine under this share of the upshift speed.
const AUTO_KICKDOWN_LIMIT: float = 0.9

const LOOSE_SHAFT_INERTIA: float = 0.08
const LOOSE_SHAFT_DRAG_NM: float = 15.0


class DriveNode extends RefCounted:
	var wheel: Wheel

	var first: DriveNode
	var second: DriveNode

	var share_first: float = 0.5
	var diff: DifferentialConfig
	var leaves: Array[Wheel] = []


@export var config: DrivetrainConfig

@export var transmission_type: TransmissionType = TransmissionType.MANUAL_SEQUENTIAL

var input_enabled: bool = true

var is_shifting: bool = false
var hold_gear: bool = false

var current_gear_index: int = 2

var shift_time_scale: float = 1.0

var _shift_timer: float = 0.0

var _shift_cooldown: float = 0.0

var _forward_speed: float = 0.0

var _root: DriveNode
var _driveline_key: Array = []

var _wheel_share: Dictionary[Wheel, float] = { }
var _prev_wheel_speed: Dictionary[Wheel, float] = { }

var _loose: Dictionary[Wheel, float] = { }


func _process(delta: float) -> void:
	if is_shifting:
		_shift_timer -= delta

		if _shift_timer <= 0.0:
			is_shifting = false
			_shift_cooldown = 0.3
	elif _shift_cooldown > 0.0:
		_shift_cooldown -= delta


func get_current_ratio() -> float:
	if is_shifting:
		return 0.0

	return config.gear_ratios[current_gear_index]


func is_in_gear() -> bool:
	return config.gear_ratios[current_gear_index] != 0.0


func is_launch_gear() -> bool:
	return current_gear_index == 0 or current_gear_index == 2


func is_clutch_engaged() -> bool:
	return (not is_shifting) and is_in_gear() and not _wheel_share.is_empty()


func get_gear_name() -> String:
	match current_gear_index:
		0:
			return "R"
		1:
			return "N"
		_:
			return str(current_gear_index - 1)


func calculate_wheel_drive_torque(engine_torque: float) -> float:
	if is_shifting or config.gear_ratios[current_gear_index] == 0.0:
		return 0.0

	var total_ratio: float = config.gear_ratios[current_gear_index] * config.final_drive_ratio
	return engine_torque * total_ratio * config.drivetrain_efficiency


func setup_driveline(driven_wheels: Array[Wheel]) -> void:
	var key: Array = [
		driven_wheels.duplicate(),
		config.center_front_torque_share,
		config.front_differential,
		config.rear_differential,
		config.center_differential,
	]

	if key == _driveline_key:
		return

	_driveline_key = key

	var axles: Array[DriveNode] = []

	var group: Array[Wheel] = []
	var group_axle: int = -1
	for w in driven_wheels:
		if not group.is_empty() and w.axle_index != group_axle:
			axles.append(_make_axle_node(group, _axle_differential(group_axle)))
			group = []

		group.append(w)
		group_axle = w.axle_index

	if not group.is_empty():
		axles.append(_make_axle_node(group, _axle_differential(group_axle)))

	_root = null
	if not axles.is_empty():
		_root = axles[0]

	for i in range(1, axles.size()):
		var share_first: float = float(_root.leaves.size()) / float(
			_root.leaves.size() + axles[i].leaves.size()
		)

		if axles.size() == 2 and driven_wheels[0].is_front:
			share_first = config.center_front_torque_share

		_root = _make_branch(_root, axles[i], share_first)
		_root.diff = config.center_differential

	_wheel_share.clear()
	if _root != null:
		_assign_shares(_root, 1.0)


func get_wheel_share(wheel: Wheel) -> float:
	if _loose.has(wheel):
		return 0.0

	return _wheel_share.get(wheel, 0.0)


func set_loose_wheels(wheels: Array[Wheel]) -> void:
	for wheel: Wheel in _loose.keys():
		if not wheels.has(wheel):
			_loose.erase(wheel)

	for wheel in wheels:
		if not _loose.has(wheel):
			_loose[wheel] = wheel.angular_velocity_rad_s


func shaft_speed(wheel: Wheel) -> float:
	return _loose.get(wheel, wheel.angular_velocity_rad_s)


func get_input_speed_rad_s() -> float:
	var total: float = 0.0
	for w: Wheel in _wheel_share:
		total += _wheel_share[w] * absf(shaft_speed(w))

	return total


func split_drive_torque(
	total_torque_nm: float,
	is_power: bool,
	engine_inertia: float,
	delta: float,
) -> Dictionary[Wheel, float]:
	var result: Dictionary[Wheel, float] = { }
	if _root == null:
		return result

	var fix: Dictionary[Wheel, float] = _inertia_fix(total_torque_nm, engine_inertia, delta)
	_distribute(_root, total_torque_nm, is_power, engine_inertia, delta, fix, result)
	_spin_loose_shafts(engine_inertia, delta, result)

	return result


func calculate_target_engine_rpm(driven_wheel_rad_per_sec: float) -> float:
	var ratio: float = abs(config.gear_ratios[current_gear_index]) * config.final_drive_ratio
	var engine_rad_s: float = abs(driven_wheel_rad_per_sec) * ratio

	return (engine_rad_s * 60.0) / (2.0 * PI)


func handle_transmission(
	engine_rpm: float,
	forward_speed: float,
	wheel_rad_s: float,
	at_rev_limiter: bool = false,
	throttle: float = 1.0,
) -> void:
	_forward_speed = forward_speed

	if input_enabled and Input.is_action_just_pressed("toggle_transmission"):
		transmission_type = TransmissionType.MANUAL_SEQUENTIAL if transmission_type == TransmissionType.AUTOMATIC else TransmissionType.AUTOMATIC
		GameSettings.remember(
			&"gearbox",
			1 if transmission_type == TransmissionType.AUTOMATIC else 2,
		)

	if is_shifting or _shift_cooldown > 0.0:
		return

	if transmission_type == TransmissionType.MANUAL_SEQUENTIAL:
		if input_enabled and Input.is_action_just_pressed("gear_up"):
			shift_up()
		elif input_enabled and Input.is_action_just_pressed("gear_down"):
			shift_down()
	else:
		if _handle_selector(wheel_rad_s):
			return

		_handle_automatic_shifting(engine_rpm, at_rev_limiter, throttle)


func auto_upshift_rpm_at(throttle: float) -> float:
	if throttle < AUTO_LIFT_THROTTLE:
		return config.auto_upshift_rpm

	var pedal: float = clampf(throttle, 0.0, 1.0)
	return lerpf(config.auto_light_upshift_rpm, config.auto_upshift_rpm, pedal)


func auto_downshift_rpm_at(throttle: float) -> float:
	var pedal: float = clampf(throttle, 0.0, 1.0)
	return lerpf(config.auto_downshift_rpm, config.auto_kickdown_rpm, pedal)


func shift_up() -> void:
	if current_gear_index < config.gear_ratios.size() - 1 and _gear_allowed(current_gear_index + 1):
		current_gear_index += 1
		_start_shift()


func shift_down() -> void:
	if current_gear_index > 0 and _gear_allowed(current_gear_index - 1):
		current_gear_index -= 1
		_start_shift()


func _axle_differential(axle_index: int) -> DifferentialConfig:
	return config.front_differential if axle_index == 0 else config.rear_differential


func _spin_loose_shafts(
	engine_inertia: float,
	delta: float,
	result: Dictionary[Wheel, float],
) -> void:
	for wheel in _loose:
		if not result.has(wheel):
			continue

		var inertia: float = LOOSE_SHAFT_INERTIA + engine_inertia * _wheel_share[wheel]
		var speed: float = _loose[wheel] + result[wheel] * delta / inertia

		_loose[wheel] = move_toward(speed, 0.0, LOOSE_SHAFT_DRAG_NM * delta / inertia)
		result[wheel] = 0.0


func _make_axle_node(wheels: Array[Wheel], diff: DifferentialConfig) -> DriveNode:
	if wheels.is_empty():
		return null

	var node: DriveNode = _make_leaf(wheels[0])
	for i in range(1, wheels.size()):
		node = _make_branch(node, _make_leaf(wheels[i]), float(i) / float(i + 1))
		node.diff = diff

	return node


func _make_leaf(wheel: Wheel) -> DriveNode:
	var node := DriveNode.new()
	node.wheel = wheel
	node.leaves = [wheel]

	return node


func _make_branch(first: DriveNode, second: DriveNode, share_first: float) -> DriveNode:
	var node := DriveNode.new()
	node.first = first
	node.second = second

	node.share_first = share_first

	node.leaves.append_array(first.leaves)
	node.leaves.append_array(second.leaves)

	return node


func _assign_shares(node: DriveNode, share: float) -> void:
	if node.wheel != null:
		_wheel_share[node.wheel] = share
		return

	_assign_shares(node.first, share * node.share_first)
	_assign_shares(node.second, share * (1.0 - node.share_first))


func _inertia_fix(
	total_torque_nm: float,
	engine_inertia: float,
	delta: float,
) -> Dictionary[Wheel, float]:
	var accel: Dictionary[Wheel, float] = { }
	var mean_accel: float = 0.0
	for w: Wheel in _wheel_share:
		var speed: float = shaft_speed(w)
		var previous: float = _prev_wheel_speed.get(w, speed)
		accel[w] = (speed - previous) / delta
		mean_accel += _wheel_share[w] * accel[w]

		_prev_wheel_speed[w] = speed

	var fix: Dictionary[Wheel, float] = { }
	for w: Wheel in _wheel_share:
		var share: float = _wheel_share[w]
		var limit: float = maxf(absf(total_torque_nm * share), 100.0)
		fix[w] = clampf(engine_inertia * share * (accel[w] - mean_accel), -limit, limit)

	return fix


func _distribute(
	node: DriveNode,
	torque: float,
	is_power: bool,
	engine_inertia: float,
	delta: float,
	fix: Dictionary[Wheel, float],
	result: Dictionary[Wheel, float],
) -> void:
	if node.wheel != null:
		result[node.wheel] = torque + fix.get(node.wheel, 0.0)
		return

	var torque_a: float = torque * node.share_first
	var torque_b: float = torque - torque_a

	var diff: DifferentialConfig = node.diff
	var mode: DifferentialConfig.Type = DifferentialConfig.Type.OPEN
	if diff != null:
		mode = diff.type

	if mode != DifferentialConfig.Type.OPEN:
		var inertia_a: float = _subtree_inertia(node.first, engine_inertia)
		var inertia_b: float = _subtree_inertia(node.second, engine_inertia)

		var free_a: float = torque_a + _subtree_fix(node.first, fix) - _subtree_tire_torque(
			node.first
		)
		var free_b: float = torque_b + _subtree_fix(node.second, fix) - _subtree_tire_torque(
			node.second
		)

		var speed_gap: float = _subtree_speed(node.first) - _subtree_speed(node.second)
		var needed_nm: float = (speed_gap / delta + free_a / inertia_a - free_b / inertia_b) / (
			1.0 / inertia_a + 1.0 / inertia_b
		)

		var capacity_nm: float = INF
		if mode == DifferentialConfig.Type.LIMITED_SLIP:
			var lock: float = diff.power_lock if is_power else diff.coast_lock
			capacity_nm = diff.preload_nm + lock * absf(torque) * 0.5

		var transfer_nm: float = clampf(needed_nm, -capacity_nm, capacity_nm)
		torque_a -= transfer_nm
		torque_b += transfer_nm

	_distribute(node.first, torque_a, is_power, engine_inertia, delta, fix, result)
	_distribute(node.second, torque_b, is_power, engine_inertia, delta, fix, result)


func _subtree_speed(node: DriveNode) -> float:
	var weight: float = 0.0
	var total: float = 0.0
	for w in node.leaves:
		weight += _wheel_share[w]
		total += _wheel_share[w] * shaft_speed(w)

	return total / maxf(weight, 0.0001)


func _subtree_inertia(node: DriveNode, engine_inertia: float) -> float:
	var total: float = 0.0
	for w in node.leaves:
		var own: float = w.suspension_config.wheel_inertia
		if _loose.has(w):
			own = LOOSE_SHAFT_INERTIA

		total += own + engine_inertia * _wheel_share[w]

	return total


func _subtree_fix(node: DriveNode, fix: Dictionary[Wheel, float]) -> float:
	var total: float = 0.0
	for w in node.leaves:
		total += fix.get(w, 0.0)

	return total


func _subtree_tire_torque(node: DriveNode) -> float:
	var total: float = 0.0
	for w in node.leaves:
		if not _loose.has(w):
			total += w.rolling_radius_m() * w.longitudinal_force_n

	return total


func _gear_allowed(target_index: int) -> bool:
	var ratio: float = config.gear_ratios[target_index]
	if ratio < 0.0 and _forward_speed > config.selector_max_speed:
		return false

	if ratio > 0.0 and _forward_speed < -config.selector_max_speed:
		return false

	return true


func _handle_selector(wheel_rad_s: float) -> bool:
	var up: bool = input_enabled and Input.is_action_just_pressed("gear_up")
	var down: bool = input_enabled and Input.is_action_just_pressed("gear_down")
	if not (up or down):
		return false

	if down:
		if current_gear_index >= 2:
			current_gear_index = 1
			_start_shift()
		elif current_gear_index == 1 and _gear_allowed(0):
			current_gear_index = 0
			_start_shift()
	else:
		if current_gear_index == 0:
			current_gear_index = 1
			_start_shift()
		elif current_gear_index == 1 and _gear_allowed(2):
			current_gear_index = _pick_drive_gear(wheel_rad_s)
			_start_shift()

	return true


func _pick_drive_gear(wheel_rad_s: float) -> int:
	for i in range(2, config.gear_ratios.size()):
		var rpm: float = abs(wheel_rad_s) * config.gear_ratios[i] * config.final_drive_ratio * 60.0 / (
			2.0 * PI
		)

		if rpm <= config.auto_upshift_rpm:
			return i

	return config.gear_ratios.size() - 1


func _handle_automatic_shifting(engine_rpm: float, at_rev_limiter: bool, throttle: float) -> void:
	if hold_gear:
		return

	var up_rpm: float = auto_upshift_rpm_at(throttle)
	var down_rpm: float = auto_downshift_rpm_at(throttle)

	var ratio: float = config.gear_ratios[current_gear_index]

	if current_gear_index >= 2 and current_gear_index < config.gear_ratios.size() - 1:
		var after_up_rpm: float = engine_rpm * config.gear_ratios[current_gear_index + 1] / ratio

		var holds: bool = after_up_rpm > down_rpm * AUTO_HYSTERESIS
		if at_rev_limiter or (engine_rpm >= up_rpm and holds):
			shift_up()
			return

	if current_gear_index > 2 and engine_rpm <= down_rpm:
		var target: int = current_gear_index - 1

		if throttle >= config.auto_kickdown_throttle:
			for i in range(2, current_gear_index):
				var after_rpm: float = engine_rpm * config.gear_ratios[i] / ratio

				if after_rpm <= up_rpm * AUTO_KICKDOWN_LIMIT:
					target = i
					break

		var after_down_rpm: float = engine_rpm * config.gear_ratios[target] / ratio
		if after_down_rpm < up_rpm / AUTO_HYSTERESIS and _gear_allowed(target):
			current_gear_index = target
			_start_shift()


func _start_shift() -> void:
	is_shifting = true
	_shift_timer = config.shift_delay_seconds * shift_time_scale

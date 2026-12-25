class_name CarStatus
extends RefCounted

enum Item {
	BUMPER_FRONT_LEFT,
	BUMPER_FRONT_RIGHT,
	BUMPER_REAR_LEFT,
	BUMPER_REAR_RIGHT,
	DOOR_LEFT,
	DOOR_RIGHT,
	MIRROR_LEFT,
	MIRROR_RIGHT,
	RADIATOR,
	ENGINE,
	GEARBOX,
	DRIVESHAFT,
	WHEEL_FRONT_LEFT,
	WHEEL_FRONT_RIGHT,
	WHEEL_REAR_LEFT,
	WHEEL_REAR_RIGHT,
	HUB_FRONT_LEFT,
	HUB_FRONT_RIGHT,
	HUB_REAR_LEFT,
	HUB_REAR_RIGHT,
	AXLE_FRONT_LEFT,
	AXLE_FRONT_RIGHT,
	AXLE_REAR_LEFT,
	AXLE_REAR_RIGHT,
	COUNT,
}

const ZONE_COUNT: int = 6

const ABSENT: float = -1.0

const ZONE_CENTERS: Array[Vector2] = [
	Vector2(-0.6, -0.9),
	Vector2(0.6, -0.9),
	Vector2(-0.6, 0.9),
	Vector2(0.6, 0.9),
	Vector2(-1.0, 0.0),
	Vector2(1.0, 0.0),
]

const ZONE_SPREAD: float = 0.7

const DEFAULT_HALF_M: Vector3 = Vector3(0.9, 0.7, 2.2)

const OIL_PAN_SHARE: float = 0.8
const INTERCOOLER_SHARE: float = 0.8
const DROWNED_LEVEL: float = 0.6

const TILT_SHARE: float = 0.6
const HANGING_SHARE: float = 0.8

var level: PackedFloat32Array = PackedFloat32Array()
var hit_pending: bool = false

var _vehicle: Vehicle
var _body: PackedFloat32Array = PackedFloat32Array()


func _init(vehicle: Vehicle) -> void:
	_vehicle = vehicle

	level.resize(Item.COUNT)
	_body.resize(ZONE_COUNT)

	if vehicle.deformer != null:
		vehicle.deformer.crashed.connect(on_crash)

	if vehicle.damage != null:
		vehicle.damage.repaired.connect(reset)
		vehicle.damage.part_hit.connect(_on_part_hit)

	if vehicle.wheel_damage != null:
		vehicle.wheel_damage.loaded.connect(_on_wheel_loaded)


func reset() -> void:
	_body.fill(0.0)


func _on_part_hit(
	_part_name: String,
	_points: PackedVector3Array,
	_direction: Vector3,
	_delta_v: float,
	_from_car: bool,
) -> void:
	hit_pending = true


func _on_wheel_loaded(_state: WheelDamage.WheelState, _spot: Vector3, _push: Vector3) -> void:
	hit_pending = true


func on_crash(points: PackedVector3Array, _push: Vector3, delta_v: float) -> void:
	var energy: float = (
		(delta_v * delta_v - CarDamage.MIN_DELTA_V_MPS * CarDamage.MIN_DELTA_V_MPS)
		/ (CarDamage.FULL_DELTA_V_MPS * CarDamage.FULL_DELTA_V_MPS)
	)
	if points.is_empty() or energy <= 0.0 or not GameSettings.body_damage():
		return

	var middle: Vector3 = Vector3.ZERO
	var half: Vector3 = DEFAULT_HALF_M

	if _vehicle.deformer != null and _vehicle.deformer.bounds().size.length() > 1.0:
		var bounds: AABB = _vehicle.deformer.bounds()
		middle = bounds.get_center()
		half = bounds.size * 0.5

	var share: PackedFloat32Array = PackedFloat32Array()
	share.resize(ZONE_COUNT)

	for point in points:
		var spot := Vector2((point.x - middle.x) / half.x, (point.z - middle.z) / half.z)

		for zone in range(ZONE_COUNT):
			var gap: float = spot.distance_squared_to(ZONE_CENTERS[zone])
			share[zone] += exp(-gap / (ZONE_SPREAD * ZONE_SPREAD))

	var peak: float = 0.0
	for zone in range(ZONE_COUNT):
		peak = maxf(peak, share[zone])

	if peak <= 0.0:
		return

	for zone in range(ZONE_COUNT):
		_body[zone] = minf(_body[zone] + energy * share[zone] / peak, 1.0)


func read() -> PackedFloat32Array:
	level.fill(0.0)

	for zone in range(ZONE_COUNT):
		level[zone] = _body[zone]

	_read_panels()
	_read_mechanical()
	_read_wheels()

	return level


func _read_panels() -> void:
	if _vehicle.panel_damage == null:
		return

	for state in _vehicle.panel_damage.panels:
		var worn: float = _panel_level(state)
		var panel_name: String = state.def.panel_name

		var left: bool = panel_name.contains("Left")
		var right: bool = panel_name.contains("Right")

		if panel_name == "Front Bumper":
			_raise(Item.BUMPER_FRONT_LEFT, worn)
			_raise(Item.BUMPER_FRONT_RIGHT, worn)
		elif panel_name == "Rear Bumper":
			_raise(Item.BUMPER_REAR_LEFT, worn)
			_raise(Item.BUMPER_REAR_RIGHT, worn)
		elif panel_name.begins_with("Door"):
			if left:
				_raise(Item.DOOR_LEFT, worn)
			elif right:
				_raise(Item.DOOR_RIGHT, worn)
		elif panel_name.begins_with("Mirror"):
			if left:
				_raise(Item.MIRROR_LEFT, worn)
			elif right:
				_raise(Item.MIRROR_RIGHT, worn)


func _panel_level(state: PanelDamage.PanelState) -> float:
	if state.broken:
		return 1.0

	var loose: int = 0
	for mount in state.mounts:
		if mount.broken:
			loose += 1

	var hanging: float = 0.0
	if not state.mounts.is_empty():
		hanging = HANGING_SHARE * float(loose) / float(state.mounts.size())

	return maxf(state.fold, hanging)


func _read_mechanical() -> void:
	var mechanical: MechanicalDamage = _vehicle.mechanical_damage
	if mechanical == null:
		return

	var worn: Array[float] = mechanical.damage

	var engine: float = maxf(
		worn[MechanicalDamage.Part.ENGINE],
		worn[MechanicalDamage.Part.OIL_PAN] * OIL_PAN_SHARE,
	)
	if mechanical.seized:
		engine = 1.0
	elif _vehicle.water != null and _vehicle.water.engine_drowned:
		engine = maxf(engine, DROWNED_LEVEL)

	level[Item.ENGINE] = engine
	level[Item.RADIATOR] = maxf(
		worn[MechanicalDamage.Part.RADIATOR],
		worn[MechanicalDamage.Part.INTERCOOLER] * INTERCOOLER_SHARE,
	)
	level[Item.GEARBOX] = worn[MechanicalDamage.Part.GEARBOX]
	level[Item.DRIVESHAFT] = (
		worn[MechanicalDamage.Part.DRIVESHAFT] if _has_rear_drive() else ABSENT
	)


func _has_rear_drive() -> bool:
	for wheel in _vehicle.wheels:
		if wheel.is_driven and not wheel.is_front:
			return true

	return false


func _read_wheels() -> void:
	var mechanical: MechanicalDamage = _vehicle.mechanical_damage
	var wheel_damage: WheelDamage = _vehicle.wheel_damage
	if mechanical == null or wheel_damage == null:
		return

	for state in wheel_damage.states:
		var wheel: Wheel = state.wheel
		var corner: int = _corner_of(wheel)

		_raise(Item.WHEEL_FRONT_LEFT + corner, _tire_level(state))
		_raise(Item.HUB_FRONT_LEFT + corner, _hub_level(state, mechanical))
		_raise(Item.AXLE_FRONT_LEFT + corner, mechanical.damage[mechanical.axle_of(wheel)])


func _tire_level(state: WheelDamage.WheelState) -> float:
	if state.burst or state.torn:
		return 1.0

	var bent: float = _unit(absf(state.tilt_rad), WheelDamage.MAX_TILT_RAD)
	return maxf(1.0 - state.air, bent * TILT_SHARE)


func _hub_level(state: WheelDamage.WheelState, mechanical: MechanicalDamage) -> float:
	if state.torn:
		return 1.0

	var wheel: Wheel = state.wheel

	var bent: float = maxf(
		_unit(state.sag_m, WheelDamage.MAX_SAG_M),
		_unit(absf(state.sideways_m), WheelDamage.MAX_SIDEWAYS_M),
	)
	bent = maxf(bent, _unit(absf(state.swing_rad), WheelDamage.MAX_SWING_RAD))
	bent = maxf(bent, _unit(absf(state.lean_rad), WheelDamage.MAX_LEAN_RAD))

	var damper: float = 1.0 - mechanical.damper_health(wheel)
	bent = maxf(bent, _unit(damper, MechanicalDamage.DAMPER_MAX_LOSS))

	bent = maxf(bent, 1.0 - mechanical.brake_pressure(mechanical.circuit_of(wheel)))

	if wheel.is_front:
		bent = maxf(bent, mechanical.damage[MechanicalDamage.Part.STEERING_RACK])

	return bent


func _unit(value: float, limit: float) -> float:
	return clampf(value / limit, 0.0, 1.0)


func _corner_of(wheel: Wheel) -> int:
	var left: bool = _vehicle.to_local(wheel.global_position).x < 0.0
	return (0 if wheel.is_front else 2) + (0 if left else 1)


func _raise(item: int, amount: float) -> void:
	level[item] = maxf(level[item], clampf(amount, 0.0, 1.0))

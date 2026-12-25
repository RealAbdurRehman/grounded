class_name Water
extends RefCounted

signal struck(speed_mps: float, area_m2: float)

const DENSITY: float = 1000.0
const METAL_DENSITY: float = 4000.0

const SLICES: int = 7
const LANES: int = 3
const NEAR_M: float = 6.0

const FLOOR_PER_CLEARANCE: float = 1.7
const CABIN_HEIGHT_SHARE: float = 0.65

const CABIN_AIR: float = 0.38
const TRUNK_AIR: float = 0.25

const BODY_CD_ALONG: float = 0.35
const BODY_CD_SIDE: float = 1.5
const BODY_CD_UP: float = 1.2

const HEAVE_DAMPING_NS_M3: float = 350.0
const FULL_FACE_M: float = 0.1

const TIRE_FILL: float = 0.65

const TIRE_CD_ALONG: float = 0.4
const TIRE_CD_SIDE: float = 1.1

const TIRE_EASE_M: float = 0.15
const TIRE_YAW_RELIEF: float = 0.6

const WAKE_SHARE: float = 0.3
const PADDLE_SHARE: float = 0.25

const LEAK_FLOW: float = 0.6

const FLOOR_LEAK_M2: float = 0.025

const WINDOW_LEAK_M2: float = 0.08
const WINDOW_ABOVE_FLOOR_M: float = 0.7

const SEEP_M3_S: float = 0.002

const SEAL_HEAD_M: float = 0.4
const SEAL_LEAST: float = 0.25

const FILM_M: float = 0.005

const PLANING_GRIP: float = 0.15
const PLANING_FROM: float = 0.65

const INTAKE_ABOVE_FLOOR_M: float = 0.45

const BOW_WAVE_SHARE: float = 0.5

const DROWN_S: float = 0.3
const RESTART_S: float = 4.0

const HYDROLOCK_RPM: float = 3000.0

const ENTRY_MPS: float = 1.6
const ENTRY_REST_TICKS: int = 54

const SLAM_MPS: float = 1.8
const SLAM_RADIUS_SHARE: float = 0.8
const SLAM_DEPTH_PER_MPS: float = 0.05
const SLAM_MOST_M: float = 0.34

const STRIKE_ALONG_SHARE: float = 0.25

const WADE_PUSH_SHARE: float = 0.5
const MOST_PUSH_M: float = 0.2

const SUNK_FROM_M: float = 0.1
const SUNK_TO_M: float = 0.8


class Box extends RefCounted:
	var center: Vector3
	var size: Vector3

	var air_m3: float = 0.0
	var metal_m3: float = 0.0
	var side_share: float = 0.0

	var bottom_y: float = 0.0
	var height_y: float = 1.0

	var wet: float = 0.0
	var flow: Vector3 = Vector3.ZERO


var depth_m: float = 0.0
var inside_m3: float = 0.0
var air_m3: float = 0.0

var intake_under: bool = false
var engine_drowned: bool = false

var buoyancy_n: float = 0.0
var churn_w: float = 0.0

var _vehicle: Vehicle

var _boxes: Array[Box] = []
var _openings: Array[Vector4] = []
var _intake: Vector3 = Vector3.ZERO

var _engine_in_front: bool = true

var _floor_height_m: float = 0.25

var _inside_y: float = -INF
var _under_s: float = 0.0

var _dry_s: float = 0.0
var _touched: bool = false

var _lift_moment: Vector3 = Vector3.ZERO
var _drag: Vector3 = Vector3.ZERO

var _hull_middle: Vector3 = Vector3.ZERO
var _hull_half: Vector2 = Vector2.ONE

var _was_under: Dictionary[Wheel, float] = { }
var _entered: Dictionary[Wheel, int] = { }

var _slice_m: float = 0.0
var _slice_under: PackedFloat32Array = []


func _init(vehicle: Vehicle) -> void:
	_vehicle = vehicle
	_build()


func step(delta: float) -> void:
	var here: Vector3 = _vehicle.global_position
	if inside_m3 <= 0.0 and not engine_drowned and not WaterArea.is_near(here, NEAR_M):
		if _touched:
			_dry_off()

		return

	_touched = true

	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	gravity *= _vehicle.gravity_scale

	var frame: Transform3D = _vehicle.global_transform.orthonormalized()

	buoyancy_n = 0.0
	churn_w = 0.0
	_lift_moment = Vector3.ZERO
	_drag = Vector3.ZERO

	_measure_boxes(frame)
	_inside_y = _inside_level()

	_float_body(frame, delta, gravity)
	_step_wheels(delta, gravity)

	_step_flooding(frame, delta, gravity)
	_step_engine(frame, delta, gravity)

	_press_hull(frame)
	_draw_vectors()


func repair() -> void:
	inside_m3 = 0.0
	engine_drowned = false

	_under_s = 0.0
	_dry_s = 0.0


func _dry_off() -> void:
	_touched = false
	_slice_under.fill(0.0)
	_was_under.clear()

	depth_m = 0.0
	buoyancy_n = 0.0
	churn_w = 0.0
	intake_under = false

	for wheel in _vehicle.wheels:
		wheel.water_depth_m = 0.0
		wheel.water_grip = 1.0


func _build() -> void:
	var body := _vehicle.get_node_or_null(^"Body") as CarBody
	var definition: CarDefinition = body.definition if body != null else null

	var half_width: float = 0.0

	var wheel_front: float = INF
	var wheel_rear: float = -INF

	var ground_y: float = 0.0

	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var load_n: float = _vehicle.config.vehicle_mass * gravity / float(_vehicle.wheels.size())

	for wheel in _vehicle.wheels:
		var spot: Vector3 = _vehicle.to_local(wheel.global_position)
		var config: SuspensionConfig = wheel.suspension_config

		half_width = maxf(half_width, absf(spot.x) + config.width_m() * 0.5)
		wheel_front = minf(wheel_front, spot.z)
		wheel_rear = maxf(wheel_rear, spot.z)

		var hub_y: float = spot.y - config.suspension_rest_length + config.alignment_compression
		ground_y += hub_y - config.wheel_radius + load_n / config.tire_stiffness

	ground_y /= float(_vehicle.wheels.size())

	var clearance: float = definition.collision_clearance_m if definition != null else 0.15
	_floor_height_m = clearance * FLOOR_PER_CLEARANCE

	var floor_y: float = ground_y + _floor_height_m

	_engine_in_front = definition == null or definition.front_weight_share >= 0.5

	var pieces: Array[AABB] = _hull_pieces(definition)

	var front_z: float = wheel_front - 0.8
	var rear_z: float = wheel_rear + 0.8
	for piece in pieces:
		front_z = minf(front_z, piece.position.z)
		rear_z = maxf(rear_z, piece.end.z)

	_hull_middle = Vector3(0.0, floor_y, (front_z + rear_z) * 0.5)
	_hull_half = Vector2(half_width * 0.85, (rear_z - front_z) * 0.45)

	var length: float = (rear_z - front_z) / float(SLICES)
	_slice_m = length
	_slice_under.resize(SLICES)

	var heights: Array[float] = []
	var tallest: float = 0.0
	for i in range(SLICES):
		var from_z: float = front_z + length * i
		var top: float = -INF

		for piece in pieces:
			var inboard: bool = absf(piece.get_center().x) < half_width * 0.85
			if inboard and piece.position.z < from_z + length and piece.end.z > from_z:
				top = maxf(top, piece.end.y)

		var height: float = maxf(top - floor_y, 0.3) if top > -INF else 0.8
		heights.append(height)
		tallest = maxf(tallest, height)

	var metal: float = _vehicle.config.vehicle_mass / METAL_DENSITY
	var width: float = 2.0 * half_width / float(LANES)

	var cabin_front: float = INF
	var cabin_rear: float = -INF

	for i in range(SLICES):
		var z: float = front_z + length * (i + 0.5)
		var share: float = 0.0

		if heights[i] >= tallest * CABIN_HEIGHT_SHARE:
			share = CABIN_AIR
			cabin_front = minf(cabin_front, z - length * 0.5)
			cabin_rear = maxf(cabin_rear, z + length * 0.5)
		elif (z > (front_z + rear_z) * 0.5) == _engine_in_front:
			share = TRUNK_AIR

		for lane in range(LANES):
			var box := Box.new()
			box.size = Vector3(width, heights[i], length)
			box.center = Vector3(-half_width + width * (lane + 0.5), floor_y + heights[i] * 0.5, z)

			box.air_m3 = width * heights[i] * length * share
			box.metal_m3 = metal / float(SLICES * LANES)
			box.side_share = 0.5 if lane == 0 or lane == LANES - 1 else 0.0

			air_m3 += box.air_m3
			_boxes.append(box)

	for side: float in [-0.8, 0.8]:
		for z: float in [cabin_front, cabin_rear]:
			var x: float = half_width * side
			_openings.append(Vector4(x, floor_y, z, FLOOR_LEAK_M2 * 0.25))
			_openings.append(Vector4(x, floor_y + WINDOW_ABOVE_FLOOR_M, z, WINDOW_LEAK_M2 * 0.25))

	var intake_z: float = front_z + 0.4 if _engine_in_front else rear_z - 0.4
	_intake = Vector3(0.0, floor_y + INTAKE_ABOVE_FLOOR_M, intake_z)


func _hull_pieces(definition: CarDefinition) -> Array[AABB]:
	var pieces: Array[AABB] = []
	if definition == null or definition.collision == null:
		return pieces

	for shape in definition.collision.shapes:
		var hull := shape as ConvexPolygonShape3D
		if hull == null or hull.points.is_empty():
			continue

		var piece := AABB(hull.points[0], Vector3.ZERO)
		for point in hull.points:
			piece = piece.expand(point)

		pieces.append(piece)

	return pieces


func _measure_boxes(frame: Transform3D) -> void:
	var axes: Basis = frame.basis

	for box in _boxes:
		var middle: Vector3 = frame * box.center

		box.height_y = (
			absf(axes.x.y) * box.size.x + absf(axes.y.y) * box.size.y + absf(axes.z.y) * box.size.z
		)
		box.bottom_y = middle.y - box.height_y * 0.5

		var level: float = WaterArea.level_at(middle)
		box.flow = WaterArea.flow_found
		box.wet = clampf((level - box.bottom_y) / box.height_y, 0.0, 1.0)


func _filled(box: Box, level: float) -> float:
	return clampf((level - box.bottom_y) / box.height_y, 0.0, 1.0)


func _inside_level() -> float:
	if inside_m3 <= 0.0:
		return -INF

	var low: float = INF
	var high: float = -INF
	for box in _boxes:
		low = minf(low, box.bottom_y)
		high = maxf(high, box.bottom_y + box.height_y)

	for i in range(14):
		var middle: float = (low + high) * 0.5
		var held: float = 0.0
		for box in _boxes:
			held += box.air_m3 * _filled(box, middle)

		if held < inside_m3:
			low = middle
		else:
			high = middle

	return (low + high) * 0.5


func _float_body(frame: Transform3D, delta: float, gravity: float) -> void:
	var back: Basis = frame.basis.inverse()
	var down: float = -signf(frame.basis.y.y)
	var share_kg: float = _vehicle.mass / float(_boxes.size())

	for box in _boxes:
		var inside: float = _filled(box, _inside_y)
		if box.wet <= 0.0 and inside <= 0.0:
			continue

		var sunk: Vector3 = Vector3(0.0, down * box.size.y * (1.0 - box.wet) * 0.5, 0.0)
		var point: Vector3 = frame * (box.center + sunk)
		var arm: Vector3 = point - frame.origin

		var volume: float = box.metal_m3 * box.wet + box.air_m3 * (box.wet - inside)
		var lift: float = DENSITY * gravity * volume

		_vehicle.apply_force(Vector3.UP * lift, arm)
		buoyancy_n += lift
		_lift_moment += point * lift

		if box.wet <= 0.0:
			continue

		var velocity: Vector3 = RoadCar.velocity_at(_vehicle, point) - box.flow
		var local: Vector3 = back * velocity

		var under_m: float = box.size.y * box.wet

		var along_m2: float = box.size.x * under_m / float(SLICES)
		var side_m2: float = box.size.z * under_m * box.side_share
		var flat_m2: float = box.size.x * box.size.z * minf(under_m / FULL_FACE_M, 1.0)

		var half: float = 0.5 * DENSITY
		var drag := Vector3(
			-half * BODY_CD_SIDE * side_m2 * absf(local.x) * local.x,
			-half * BODY_CD_UP * flat_m2 * absf(local.y) * local.y
			- HEAVE_DAMPING_NS_M3 * flat_m2 * local.y,
			-half * BODY_CD_ALONG * along_m2 * absf(local.z) * local.z,
		)

		var force: Vector3 = _bounded(frame.basis * drag, velocity.length(), share_kg, delta)
		_vehicle.apply_force(force, arm)
		_drag += force
		churn_w += maxf(-force.dot(velocity), 0.0)


func _step_wheels(delta: float, gravity: float) -> void:
	depth_m = 0.0

	var share_kg: float = _vehicle.mass / float(_vehicle.wheels.size())

	for wheel in _vehicle.wheels:
		wheel.water_depth_m = 0.0
		wheel.water_grip = 1.0

		if wheel.detached:
			continue

		var hub: Vector3 = wheel.hub_world_position()
		var radius: float = wheel.suspension_config.wheel_radius
		var level: float = WaterArea.level_at(hub)

		var under: float = clampf(level - (hub.y - radius), 0.0, 2.0 * radius)
		if under <= 0.0:
			_was_under[wheel] = 0.0

			continue

		var flow: Vector3 = WaterArea.flow_found
		depth_m = maxf(depth_m, level - (hub.y - radius))

		var width: float = wheel.suspension_config.width_m()
		var side_m2: float = _segment_m2(radius, under)

		var lift: float = DENSITY * gravity * side_m2 * width * TIRE_FILL
		_vehicle.apply_force(Vector3.UP * lift, hub - _vehicle.global_position)
		buoyancy_n += lift
		_lift_moment += hub * lift

		var basis: Basis = wheel.hub_basis()
		var ahead := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
		var aside := Vector3(basis.x.x, 0.0, basis.x.z).normalized()

		var point: Vector3 = hub + Vector3.DOWN * (radius - under * 0.5)
		var velocity: Vector3 = RoadCar.velocity_at(_vehicle, point) - flow

		var along: float = velocity.dot(ahead)
		var across: float = velocity.dot(aside)
		var rim: float = wheel.angular_velocity_rad_s * radius

		var first_axle: int = 0 if along >= 0.0 else _vehicle.axles.size() - 1
		var shelter: float = 1.0 if wheel.axle_index == first_axle else WAKE_SHARE

		var eased: float = under / (under + TIRE_EASE_M)

		var behind_body: float = maxf(under - _floor_height_m, 0.0)
		var face_m: float = (under - behind_body * (1.0 - WAKE_SHARE)) * eased
		var face: float = 0.5 * DENSITY * TIRE_CD_ALONG * width * face_m * shelter

		var slip: float = along - PADDLE_SHARE * (rim - along)

		var force: Vector3 = ahead * (-face * absf(slip) * slip)
		force += aside * (-0.5 * DENSITY * TIRE_CD_SIDE * side_m2 * eased * absf(across) * across)
		force = _bounded(force, velocity.length(), share_kg, delta)

		var arm: Vector3 = point - _vehicle.global_position
		var right: Vector3 = _vehicle.global_basis.x
		arm -= right * (arm.dot(right) * TIRE_YAW_RELIEF)

		_vehicle.apply_force(force, arm)
		_drag += force
		churn_w += maxf(-force.dot(velocity), 0.0)
		churn_w += face * PADDLE_SHARE * pow(absf(rim - along), 3.0)

		var rolling: Vector3 = wheel.hub_basis().z
		var reached: float = 1.0 - smoothstep(SUNK_FROM_M, SUNK_TO_M, level - (hub.y + radius))
		WaterFx.press(
			wheel.get_instance_id(),
			Vector2(hub.x, hub.z),
			Vector2(velocity.x + flow.x, velocity.z + flow.z),
			atan2(rolling.x, rolling.z),
			Vector2(width * 0.75, radius * 0.8),
			minf(under, MOST_PUSH_M) * reached,
		)
		_enter(wheel, Vector3(hub.x, level, hub.z), velocity, under)

		var paddle_n: float = face * (absf(along) * along - absf(slip) * slip)
		var spin_change: float = -paddle_n * radius * delta / maxf(wheel.spin_inertia, 0.5)
		wheel.kick_spin(
			clampf(spin_change, -absf(rim - along) / radius, absf(rim - along) / radius)
		)

		_wet_tire(wheel, level - (wheel.contact_point.y if wheel.is_grounded else hub.y - radius))


func _press_hull(frame: Transform3D) -> void:
	var top: float = -INF
	var deepest: float = 0.0

	var wet_slices: int = 0
	var wet_sum: float = 0.0
	var wet_z: float = 0.0

	for i in range(SLICES):
		var dip: float = 0.0
		for lane in range(LANES):
			var box: Box = _boxes[i * LANES + lane]
			dip = maxf(dip, box.wet * box.height_y)
			top = maxf(top, box.bottom_y + box.height_y)

		var z: float = _hull_middle.z + (i - (SLICES - 1) * 0.5) * _slice_m
		_slam(frame, i, z, dip)

		if dip < 0.01:
			continue

		deepest = maxf(deepest, dip)
		wet_slices += 1
		wet_sum += dip
		wet_z += z * dip

	var spot: Vector3 = _hull_middle
	var half: Vector2 = _hull_half
	if wet_slices > 0:
		spot.z = wet_z / wet_sum
		half.y = clampf(_hull_half.y * wet_slices / float(SLICES), _slice_m, _hull_half.y)

	var middle: Vector3 = frame * spot
	var level: float = WaterArea.level_at(middle)
	if level == -INF:
		return

	var depth: float = minf(maxf(deepest, depth_m * WADE_PUSH_SHARE), MOST_PUSH_M)
	depth *= 1.0 - smoothstep(SUNK_FROM_M, SUNK_TO_M, level - top)
	if depth < 0.01:
		return

	var moving: Vector3 = RoadCar.velocity_at(_vehicle, middle)
	WaterFx.press(
		_vehicle.get_instance_id(),
		Vector2(middle.x, middle.z),
		Vector2(moving.x, moving.z),
		atan2(frame.basis.z.x, frame.basis.z.z),
		half,
		depth,
	)


func _slam(frame: Transform3D, slice: int, z: float, dip: float) -> void:
	var before: float = _slice_under[slice]
	_slice_under[slice] = dip
	if before >= 0.01 or dip < 0.01:
		return

	var point: Vector3 = frame * Vector3(0.0, _hull_middle.y, z)
	var velocity: Vector3 = RoadCar.velocity_at(_vehicle, point)
	var falling: float = -velocity.y
	_strike(velocity, 2.0 * _hull_half.x * _slice_m)
	if falling <= SLAM_MPS:
		return

	WaterFx.hit(
		Vector2(point.x, point.z),
		_hull_half.x * SLAM_RADIUS_SHARE,
		minf(0.06 + falling * SLAM_DEPTH_PER_MPS, SLAM_MOST_M),
	)


func _enter(wheel: Wheel, at: Vector3, velocity: Vector3, under: float) -> void:
	var before: float = _was_under.get(wheel, 0.0)
	_was_under[wheel] = under

	if before <= 0.01 and under > 0.01:
		_strike(velocity, wheel.suspension_config.width_m() * wheel.suspension_config.wheel_radius * 2.0)

	var falling: float = -velocity.y
	var strength: float = falling + Vector2(velocity.x, velocity.z).length() * 0.22

	var dived: bool = before <= 0.01 and under > 0.01 and strength > ENTRY_MPS
	var slapped: bool = falling > ENTRY_MPS * 1.4 and under < wheel.suspension_config.wheel_radius

	var tick: int = Engine.get_physics_frames()
	if tick - _entered.get(wheel, -ENTRY_REST_TICKS) < ENTRY_REST_TICKS or not (dived or slapped):
		return

	_entered[wheel] = tick

	var radius: float = wheel.suspension_config.wheel_radius
	WaterFx.hit(Vector2(at.x, at.z), radius * 0.9, minf(0.04 + 0.03 * strength, 0.24))


func _strike(velocity: Vector3, area_m2: float) -> void:
	var along: float = Vector2(velocity.x, velocity.z).length()
	struck.emit(maxf(-velocity.y, 0.0) + along * STRIKE_ALONG_SHARE, area_m2)


func _wet_tire(wheel: Wheel, film_m: float) -> void:
	if film_m < FILM_M:
		return

	wheel.water_depth_m = film_m

	var psi: float = wheel.inflation.gauge_kpa * 0.145
	var planing_mps: float = 10.35 * sqrt(maxf(psi, 1.0)) * 0.44704
	var planing: float = smoothstep(planing_mps * PLANING_FROM, planing_mps, wheel.ground_speed_mps)

	wheel.water_grip = lerpf(1.0, PLANING_GRIP, planing)


func _step_flooding(frame: Transform3D, delta: float, gravity: float) -> void:
	var flow_m3_s: float = 0.0

	for opening in _openings:
		var point: Vector3 = frame * Vector3(opening.x, opening.y, opening.z)

		var outside: float = maxf(WaterArea.level_at(point) - point.y, 0.0)
		var inside: float = maxf(_inside_y - point.y, 0.0)
		var head: float = outside - inside

		var sealed: float = clampf(head / SEAL_HEAD_M, SEAL_LEAST, 1.0) if head > 0.0 else 1.0
		var area: float = opening.w * sealed
		flow_m3_s += signf(head) * LEAK_FLOW * area * sqrt(2.0 * gravity * absf(head))

	if depth_m <= 0.0:
		flow_m3_s -= SEEP_M3_S

	inside_m3 = clampf(inside_m3 + flow_m3_s * delta, 0.0, air_m3)
	if inside_m3 < 0.002 and flow_m3_s <= 0.0:
		inside_m3 = 0.0


func _step_engine(frame: Transform3D, delta: float, gravity: float) -> void:
	var intake: Vector3 = frame * _intake

	var forward: float = _vehicle.linear_velocity.dot(-frame.basis.z)
	var into: float = maxf(forward if _engine_in_front else -forward, 0.0)
	var bow_m: float = minf(into * into / (2.0 * gravity) * BOW_WAVE_SHARE, depth_m * 0.5)

	intake_under = WaterArea.level_at(intake) + bow_m > intake.y

	if intake_under:
		_dry_s = 0.0
		_under_s += delta

		if not engine_drowned and _under_s >= DROWN_S:
			engine_drowned = true

			if _vehicle.engine_node.current_rpm > HYDROLOCK_RPM and GameSettings.part_damage():
				var mechanical: MechanicalDamage = _vehicle.mechanical_damage
				mechanical.break_part(MechanicalDamage.Part.ENGINE)
				mechanical.break_part(MechanicalDamage.Part.ENGINE)

		return

	_under_s = 0.0

	if engine_drowned:
		_dry_s += delta
		engine_drowned = _dry_s < RESTART_S


func _segment_m2(radius: float, depth: float) -> float:
	var left: float = radius - depth
	var half_chord: float = sqrt(maxf(radius * radius - left * left, 0.0))

	return radius * radius * acos(clampf(left / radius, -1.0, 1.0)) - left * half_chord


func _bounded(force: Vector3, speed: float, mass: float, delta: float) -> Vector3:
	return force / (1.0 + force.length() * delta / maxf(mass * speed, 0.001))


func _draw_vectors() -> void:
	var debug_scale: float = 1.0 / 7000.0

	if buoyancy_n > 500.0:
		DebugDraw3D.draw_vector(
			_lift_moment / buoyancy_n,
			Vector3.UP * (buoyancy_n * debug_scale),
			Color.CYAN,
			_vehicle,
		)

	if _drag.length() > 1.0:
		DebugDraw3D.draw_vector(
			_vehicle.to_global(_vehicle.center_of_mass),
			_drag * debug_scale,
			Color.YELLOW,
			_vehicle,
		)

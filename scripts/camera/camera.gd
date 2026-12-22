class_name GameCamera
extends Camera3D

enum CameraMode {
	FLY,
	FOLLOW,
}

@export_group("Fly Mode")
@export var base_speed: float = 15.0
@export var fast_multiplier: float = 4.0
@export var mouse_sensitivity: float = 0.004

@export_group("Follow Mode")
@export var target_vehicle: Node3D

@export var follow_smoothing: float = 42.0
@export var max_follow_distance: float = 4.5
@export var follow_offset: Vector3 = Vector3(0.0, 1.25, 4.0)

@export var swing_smoothing: float = 4.0
@export var max_swing_deg: float = 8.0

@export_group("Bumps")
@export var sway_speed: float = 2.0
@export var sway_amount: float = 0.7

@export var bump_speed: float = 3.0
@export var bump_amount: float = 0.5

@export var ease_speed: float = 14.0
@export var follow_bump_strength: float = 0.5

@export_group("Cockpit")
@export var cockpit_near: float = 0.03
@export var cockpit_yaw_limit_deg: float = 140.0
@export var cockpit_pitch_limit_deg: float = 60.0

@export var cockpit_recenter_delay: float = 1.5
@export var cockpit_recenter_speed: float = 2.5

@export var cockpit_speed_back_m: float = 0.06

@export_group("Follow Collision")
@export var clip_radius: float = 0.1
@export_flags_3d_physics var clip_mask: int = 1

@export var clip_min_distance: float = 1.2
@export var clip_release_speed: float = 4.0

@export var ground_clearance: float = 0.1

const MAX_SWAY_RAD: float = 0.1

const MAX_BUMP_M: float = 0.04

const COCKPIT_RECENTER_MIN_MPS: float = 2.0
const SPEED_BACK_FULL_MPS: float = 35.0

const SPEED_BACK_SMOOTHING: float = 2.5
const FOLLOW_BUMP_REACH: float = 2.5

var current_mode: CameraMode = CameraMode.FOLLOW

var _cockpit: bool = false
var _follow_near: float = 0.05

var _yaw: float = 0.0
var _pitch: float = 0.0

var _follow_yaw: float = 0.0
var _follow_pitch: float = 0.0

var _swing: float = 0.0

var _last_car_yaw: float = 0.0

var _sway: Vector2 = Vector2.ZERO
var _sway_first: Vector2 = Vector2.ZERO

var _bump: float = 0.0
var _bump_velocity: float = 0.0

var _sway_shown: Vector2 = Vector2.ZERO
var _bump_shown: float = 0.0

var _speed_back_m: float = 0.0
var _last_car_velocity: Vector3 = Vector3.ZERO

var _look_idle_s: float = 0.0

var _smooth_position: Vector3 = Vector3.ZERO
var _smooth_ready: bool = false

var _clip_ratio: float = 1.0
var _clip_shape: SphereShape3D = SphereShape3D.new()

var _clip_exclude: Array[RID] = []
var _clip_exclude_age_s: float = 0.0


func _ready() -> void:
	add_to_group("car_followers")
	add_to_group("game_camera")

	_yaw = rotation.y
	_pitch = rotation.x
	_follow_near = near

	_clip_shape.radius = clip_radius

	if current_mode == CameraMode.FOLLOW:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	var car := target_vehicle as Vehicle
	if car != null:
		car.input_enabled = current_mode != CameraMode.FLY

	if current_mode == CameraMode.FLY:
		_process_debug_fly(delta)
	elif current_mode == CameraMode.FOLLOW and is_instance_valid(target_vehicle):
		if _cockpit:
			_process_cockpit(delta)
		else:
			_process_follow_car(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		toggle_cockpit()

	if current_mode == CameraMode.FLY:
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				if event.pressed:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_yaw -= event.relative.x * mouse_sensitivity

			_pitch -= event.relative.y * mouse_sensitivity
			_pitch = clamp(_pitch, -PI / 2 + 0.01, PI / 2 - 0.01)

			rotation = Vector3(_pitch, _yaw, 0)
	elif current_mode == CameraMode.FOLLOW:
		if (
			event is InputEventMouseButton and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
		):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_look_idle_s = 0.0
			_follow_yaw -= event.relative.x * mouse_sensitivity

			_follow_pitch -= event.relative.y * mouse_sensitivity
			_follow_pitch = clamp(_follow_pitch, deg_to_rad(-80.0), deg_to_rad(80.0))

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_inside() -> bool:
	return _cockpit and current_mode == CameraMode.FOLLOW


func toggle_cockpit() -> void:
	if current_mode != CameraMode.FOLLOW:
		return

	_cockpit = not _cockpit
	_follow_yaw = 0.0
	_follow_pitch = 0.0
	_smooth_ready = false

	_apply_near()


func _apply_near() -> void:
	if _cockpit and current_mode == CameraMode.FOLLOW:
		near = cockpit_near
	else:
		near = _follow_near


func set_fly_mode(enabled: bool) -> void:
	current_mode = CameraMode.FLY if enabled else CameraMode.FOLLOW
	_apply_near()

	if current_mode == CameraMode.FOLLOW:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_follow_yaw = 0.0
		_follow_pitch = 0.0
		_smooth_ready = false
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func follow_car(car: Vehicle) -> void:
	target_vehicle = car

	var definition: CarDefinition = (car.get_node("Body") as CarBody).definition
	follow_offset = definition.camera_offset
	max_follow_distance = maxf(follow_offset.length() + 0.8, 5.0)

	_follow_yaw = 0.0
	_follow_pitch = 0.0
	_smooth_ready = false

	if current_mode == CameraMode.FOLLOW:
		if _cockpit:
			_process_cockpit(1.0)
		else:
			_process_follow_car(1.0)


func _process_debug_fly(delta: float) -> void:
	var direction := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		direction.z -= 1
	if Input.is_key_pressed(KEY_S):
		direction.z += 1
	if Input.is_key_pressed(KEY_A):
		direction.x -= 1
	if Input.is_key_pressed(KEY_D):
		direction.x += 1
	if Input.is_key_pressed(KEY_E):
		direction.y += 1
	if Input.is_key_pressed(KEY_Q):
		direction.y -= 1

	if direction != Vector3.ZERO:
		direction = direction.normalized()

		var current_speed := base_speed
		if Input.is_key_pressed(KEY_SHIFT):
			current_speed *= fast_multiplier

		global_position += (global_transform.basis * direction) * current_speed * delta


func _process_follow_car(delta: float) -> void:
	var car_basis := target_vehicle.global_transform.basis
	_update_swing(car_basis, delta)
	_update_head(car_basis, delta)

	var lean: Vector2 = _sway_shown * follow_bump_strength
	var sway := Basis(Vector3.RIGHT, lean.x) * Basis(Vector3.BACK, lean.y)

	var yaw_basis := (car_basis * sway).rotated(Vector3.UP, _follow_yaw + _swing)
	var orbit_basis := yaw_basis.rotated(yaw_basis.x, _follow_pitch)

	var lift: float = _bump_shown * FOLLOW_BUMP_REACH * follow_bump_strength
	var pivot: Vector3 = target_vehicle.global_position + Vector3.UP * lift

	var target_position: Vector3 = pivot + (orbit_basis * follow_offset)
	var look_target: Vector3 = pivot + Vector3(0.0, follow_offset.y * 0.5, 0.0)

	var target_transform := Transform3D().looking_at(look_target - target_position, Vector3.UP)
	target_transform.origin = target_position

	if not _smooth_ready:
		_smooth_position = global_position
		_smooth_ready = true

	var weight = 1.0 - exp(-follow_smoothing * delta)
	_smooth_position = _smooth_position.lerp(target_transform.origin, weight)
	global_basis = global_basis.slerp(target_transform.basis, weight)

	var offset_from_car: Vector3 = _smooth_position - target_vehicle.global_position
	if offset_from_car.length() > max_follow_distance:
		_smooth_position = target_vehicle.global_position + offset_from_car.normalized() * max_follow_distance

	global_position = _clear_of_world(look_target, _smooth_position, delta)

	_yaw = rotation.y
	_pitch = rotation.x


func _process_cockpit(delta: float) -> void:
	var body := target_vehicle.get_node_or_null(^"Body") as CarBody
	if body == null:
		return

	var car_basis := target_vehicle.global_transform.basis
	_update_speed_back(car_basis, delta)
	_update_head(car_basis, delta)

	_smooth_ready = true
	_recenter_look(car_basis, delta)

	var eye: Vector3 = body.driver_eye(car_basis) + car_basis.y * _bump_shown
	eye += car_basis.z * _speed_back_m

	var yaw_limit: float = deg_to_rad(cockpit_yaw_limit_deg)
	var pitch_limit: float = deg_to_rad(cockpit_pitch_limit_deg)
	_follow_yaw = clampf(_follow_yaw, -yaw_limit, yaw_limit)
	_follow_pitch = clampf(_follow_pitch, -pitch_limit, pitch_limit)

	var look := Basis.from_euler(Vector3(_follow_pitch, _follow_yaw, 0.0))
	var sway := Basis(Vector3.RIGHT, _sway_shown.x) * Basis(Vector3.BACK, _sway_shown.y)
	var head := car_basis * sway * look
	global_transform = Transform3D(head, eye)

	_smooth_position = eye
	_yaw = rotation.y
	_pitch = rotation.x


func _update_swing(car_basis: Basis, delta: float) -> void:
	var forward: Vector3 = -car_basis.z
	if Vector2(forward.x, forward.z).length() < 0.2:
		return

	var car_yaw: float = atan2(-forward.x, -forward.z)
	var turned: float = wrapf(car_yaw - _last_car_yaw, -PI, PI)
	_last_car_yaw = car_yaw

	if not _smooth_ready:
		_swing = 0.0
		return

	var limit: float = deg_to_rad(max_swing_deg)
	_swing = clampf((_swing - turned) * exp(-swing_smoothing * delta), -limit, limit)


func _update_speed_back(car_basis: Basis, delta: float) -> void:
	var car := target_vehicle as RigidBody3D
	if car == null:
		return

	var ahead: float = car.linear_velocity.dot(-car_basis.z.normalized())
	var goal: float = clampf(ahead / SPEED_BACK_FULL_MPS, 0.0, 1.0) * cockpit_speed_back_m
	if not _smooth_ready:
		_speed_back_m = goal
		return

	_speed_back_m = lerpf(_speed_back_m, goal, 1.0 - exp(-SPEED_BACK_SMOOTHING * delta))


func _recenter_look(car_basis: Basis, delta: float) -> void:
	var car := target_vehicle as RigidBody3D
	var forward: Vector3 = -car_basis.z.normalized()
	if car == null or car.linear_velocity.dot(forward) < COCKPIT_RECENTER_MIN_MPS:
		_look_idle_s = 0.0
		return

	_look_idle_s += delta
	var strength: float = clampf(_look_idle_s - cockpit_recenter_delay, 0.0, 1.0)
	var keep: float = exp(-cockpit_recenter_speed * strength * delta)
	_follow_yaw *= keep
	_follow_pitch *= keep


func _update_head(car_basis: Basis, delta: float) -> void:
	var car := target_vehicle as RigidBody3D
	if car == null:
		return

	var jolt: float = (car.linear_velocity - _last_car_velocity).dot(car_basis.y.normalized())
	_last_car_velocity = car.linear_velocity

	if not _smooth_ready:
		_sway_first = Vector2.ZERO
		_sway = Vector2.ZERO
		_sway_shown = Vector2.ZERO
		_bump = 0.0
		_bump_velocity = 0.0
		_bump_shown = 0.0

		return

	var turned := Vector2(car.angular_velocity.dot(car_basis.x.normalized()), car
		.angular_velocity
		.dot(car_basis.z.normalized())) * delta

	var tipped: Vector2 = turned * sway_amount
	var keep: float = exp(-sway_speed * delta)
	var sway_room: float = MAX_SWAY_RAD * 2.0

	_sway_first = ((_sway_first - tipped) * keep).clampf(-sway_room, sway_room)
	_sway = _sway_first.lerp(_sway - tipped, keep).clampf(-sway_room, sway_room)

	var pull: float = bump_speed * bump_speed * _bump
	var drag: float = 2.0 * bump_speed * _bump_velocity
	_bump_velocity -= jolt * bump_amount + (pull + drag) * delta
	_bump += _bump_velocity * delta

	var bump_room: float = MAX_BUMP_M * 2.0
	if absf(_bump) > bump_room:
		_bump = clampf(_bump, -bump_room, bump_room)
		_bump_velocity = 0.0

	var carried: float = exp(-ease_speed * delta)
	var sway_goal := Vector2(_soft_limit(_sway.x, MAX_SWAY_RAD), _soft_limit(_sway.y, MAX_SWAY_RAD))
	_sway_shown = sway_goal.lerp(_sway_shown - turned, carried)
	_bump_shown = lerpf(_soft_limit(_bump, MAX_BUMP_M), _bump_shown, carried)


func _soft_limit(value: float, limit: float) -> float:
	return limit * tanh(value / limit)


func _clear_of_world(pivot: Vector3, wanted: Vector3, delta: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_refresh_clip_exclude(delta)

	var ground_ray := PhysicsRayQueryParameters3D.create(
		wanted + Vector3.UP * 1.5,
		wanted + Vector3.DOWN,
		clip_mask,
		_clip_exclude,
	)
	var ground: Dictionary = space.intersect_ray(ground_ray)
	if not ground.is_empty():
		wanted.y = maxf(wanted.y, ground.position.y + ground_clearance)

	var motion: Vector3 = wanted - pivot
	var length: float = motion.length()
	if length < 0.01:
		return wanted

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _clip_shape
	query.transform = Transform3D(Basis.IDENTITY, pivot)
	query.motion = motion
	query.collision_mask = clip_mask
	query.exclude = _clip_exclude

	var reach: PackedFloat32Array = space.cast_motion(query)
	var ratio: float = reach[0] if reach.size() > 0 else 1.0
	ratio = maxf(ratio, minf(clip_min_distance / length, 1.0))

	if ratio < _clip_ratio:
		_clip_ratio = ratio
	else:
		_clip_ratio = lerpf(_clip_ratio, ratio, 1.0 - exp(-clip_release_speed * delta))

	return pivot + motion * _clip_ratio


func _refresh_clip_exclude(delta: float) -> void:
	_clip_exclude_age_s += delta
	if _clip_exclude_age_s < 0.25 and not _clip_exclude.is_empty():
		return

	_clip_exclude_age_s = 0.0
	_clip_exclude.clear()

	for car in get_tree().get_nodes_in_group("crash_cars"):
		if car is CollisionObject3D:
			_clip_exclude.append(car.get_rid())

class_name TrafficReactions
extends RefCounted

const CHECK_FROM_MPS: float = 9.0
const CHECK_BEHIND_M: float = 11.0

const CHECK_CHANCE: float = 0.05
const CHECK_REST_S: float = 12.0

const GAWK_REACH_M: float = 30.0

const CIRCLE_REACH: int = 12

const SHOCK_MPS: float = 4.0
const SHOCK_REACH_M: float = 28.0
const CULPRIT_REACH_M: float = 6.5

var _road: TrafficRoad


func _init(road: TrafficRoad) -> void:
	_road = road


func brake_check(driver: AIDriver) -> void:
	if (
		not driver.persona.brake_checks or not is_instance_valid(_road.player)
		or driver.brake_check_s > -CHECK_REST_S or driver.car.speed_mps < CHECK_FROM_MPS
		or driver.route[0].junction != null
	):
		return

	var local: Vector3 = driver.car.global_transform.affine_inverse() * _road.player.global_position
	if (
		local.z > 4.0 and local.z < CHECK_BEHIND_M and absf(local.x) < 1.8
		and _road.player.linear_velocity.dot(-driver.car.global_basis.z) > CHECK_FROM_MPS
		and randf() < CHECK_CHANCE
	):
		driver.brake_check_s = AIDriver.CHECK_S


func sees_wreck(driver: AIDriver) -> bool:
	var car: AICar = driver.car
	var ahead: Vector3 = -car.global_basis.z

	for other in _road.drivers:
		var wreck: AICar = other.car
		if wreck == car or wreck.wear < 0.2 or not other.is_stunned():
			continue

		var to: Vector3 = wreck.global_position - car.global_position
		if to.length_squared() < GAWK_REACH_M * GAWK_REACH_M and to.dot(ahead) > 0.0:
			return true

	return false


func shock(driver: AIDriver) -> void:
	var car: AICar = driver.car
	var at: Vector3 = car.global_position

	var nearest: RigidBody3D = null
	var closest: float = CULPRIT_REACH_M * CULPRIT_REACH_M

	for other in _road.drivers:
		var away: float = other.car.global_position.distance_squared_to(at)
		if other != driver and away < closest:
			nearest = other.car
			closest = away

	var player: Vehicle = _road.player
	if is_instance_valid(player) and player.global_position.distance_squared_to(at) < closest:
		nearest = player

	driver.blame = nearest

	if car.bumped < SHOCK_MPS:
		return

	for other in _road.drivers:
		if (
			other == driver or other.car == nearest or other.persona.brake_checks
			or other.persona.launches or other.startle_s > -3.0
		):
			continue

		if other.car.global_position.distance_squared_to(at) < SHOCK_REACH_M * SHOCK_REACH_M:
			other.startle_s = randf_range(0.3, 1.2)


func breaks_circle(driver: AIDriver) -> bool:
	var by: Dictionary = { }
	for other in _road.drivers:
		by[other.car] = other

	var own: int = driver.car.get_instance_id()
	var next: AICar = driver.blocker

	for i in range(CIRCLE_REACH):
		if next == null or not by.has(next):
			return false

		if next == driver.car:
			return true

		if next.get_instance_id() > own:
			return false

		next = (by[next] as AIDriver).blocker

	return false


func blocks(who: AICar, whom: AICar) -> bool:
	for driver in _road.drivers:
		if driver.car == who:
			return driver.blocker == whom

	return false

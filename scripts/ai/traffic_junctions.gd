class_name TrafficJunctions
extends RefCounted

const ASK_BEYOND_M: float = 18.0
const GIVE_WAY_LIMIT_S: float = 20.0
const STARVED_S: float = 7.0

const FULL_STOP_S: float = 0.9
const EXIT_ROOM_M: float = 7.0


class Claim extends RefCounted:
	var driver: AIDriver
	var lane: RoadMap.Lane

	var arrives_s: float = 0.0
	var waited_s: float = 0.0

	var since: int = 0
	var granted: bool = false


var tick: int = 0

var _road: TrafficRoad
var _claims: Dictionary = { }
var _on_lane: Dictionary = { }


func _init(road: TrafficRoad) -> void:
	_road = road


func clear() -> void:
	_claims.clear()
	_on_lane.clear()


func stop_distance(driver: AIDriver, delta: float) -> float:
	var half: float = driver.car.model.size.z * 0.5
	var held: Array = _claims.get(driver, [])

	for i in range(held.size() - 1, -1, -1):
		var claim: Claim = held[i]
		if driver.route.has(claim.lane):
			continue

		var clearing: bool = (
			claim.granted and driver.route[0].junction == null and driver.s < half + 1.0
		)
		if not clearing:
			_release(held, claim)

	var speed: float = maxf(driver.car.speed_mps, 0.0)
	var reach: float = speed * speed / 4.0 + ASK_BEYOND_M

	var ahead: float = -driver.s

	for lane in driver.route:
		var start: float = ahead
		ahead += lane.length

		if lane.junction == null or ahead <= 0.0:
			continue

		if start > reach:
			break

		var claim: Claim = null
		for other: Claim in held:
			if other.lane == lane:
				claim = other

		if claim == null:
			claim = _ask(driver, lane)
			held = _claims[driver]

		if claim.granted:
			continue

		var distance: float = start - half
		claim.arrives_s = maxf(distance, 0.0) / maxf(speed, 2.0)
		if speed < 0.8 and distance < 6.0:
			claim.waited_s += delta

		var stopping: bool = (
			driver.persona.stops_at_junctions and driver.mood == AIDriver.Mood.NORMAL
			and claim.waited_s < FULL_STOP_S
		)

		if start <= 0.0 or (not stopping and _may_enter(claim)):
			claim.granted = true

			continue

		return maxf(distance, 0.05)

	return INF


func _ask(driver: AIDriver, lane: RoadMap.Lane) -> Claim:
	var claim := Claim.new()
	claim.driver = driver
	claim.lane = lane
	claim.since = tick

	if not _claims.has(driver):
		_claims[driver] = []

	_claims[driver].append(claim)

	if not _on_lane.has(lane.junction):
		_on_lane[lane.junction] = []

	_on_lane[lane.junction].append(claim)

	return claim


func _release(held: Array, claim: Claim) -> void:
	held.erase(claim)
	_on_lane[claim.lane.junction].erase(claim)


func _may_enter(claim: Claim) -> bool:
	var junction: RoadMap.Junction = claim.lane.junction
	var forced: bool = claim.waited_s > GIVE_WAY_LIMIT_S

	var patience: float = claim.driver.persona.patience_s
	var gives_way: float = claim.driver.yield_s()

	for other: Claim in _on_lane[junction]:
		if other == claim or not junction.conflicts(claim.lane, other.lane):
			continue

		if other.granted:
			if (
				not forced or other.driver.car.speed_mps > 0.5
				or other.driver.route[0].junction != null
			):
				return false

			other.granted = false
			other.waited_s = 0.0

			continue

		if (
			other.waited_s > STARVED_S and other.waited_s > claim.waited_s + 2.0
			and not _exit_full(other)
		):
			return false

		if forced or claim.waited_s > patience:
			if other.waited_s > claim.waited_s:
				return false

			continue

		if other.lane.rank > claim.lane.rank and other.arrives_s < gives_way:
			return false

		if other.lane.rank == claim.lane.rank and other.since < claim.since \
				and other.arrives_s < gives_way:
			return false

	return not _exit_full(claim)


func _exit_full(claim: Claim) -> bool:
	var exit: RoadMap.Lane = claim.lane.exit

	for driver in _road.drivers:
		if driver == claim.driver or driver.car.speed_mps > 1.0:
			continue

		if driver.route[0] == exit and driver.s < EXIT_ROOM_M:
			return true

	return false


func drop(driver: AIDriver) -> void:
	for claim: Claim in _claims.get(driver, []):
		_on_lane[claim.lane.junction].erase(claim)

	_claims.erase(driver)


func waits_at_line(who: AICar) -> bool:
	if who.speed_mps > 0.4:
		return false

	for claim_driver: AIDriver in _claims:
		if claim_driver.car == who:
			for claim: Claim in _claims[claim_driver]:
				if not claim.granted:
					return true

	return false

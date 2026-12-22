class_name AIEffects
extends Node3D

const RANGE_M: float = 110.0
const LINGER_S: float = 3.0

const STIR_W: float = 1500.0
const FOCUS_EVERY_S: float = 0.5


class Rig extends RefCounted:
	var smoke: TireSmoke
	var marks: TireMarks
	var cold_s: float = 0.0


var smoke: TireSmoke
var sparks: ScrapeSparks
var shards: CrashShards

var _rigs: Dictionary[AICar, Rig] = { }
var _focus: AICar = null
var _since_focus_s: float = FOCUS_EVERY_S


func begin(first: AICar) -> void:
	if smoke != null:
		return

	_focus = first

	smoke = TireSmoke.new(first)
	add_child(smoke)

	sparks = ScrapeSparks.new()
	add_child(sparks)

	shards = CrashShards.new()
	add_child(shards)


func forget(car: AICar, others: Array[AIDriver]) -> void:
	if _rigs.has(car):
		_drop(car)

	if _focus != car:
		return

	_focus = null
	for driver in others:
		if driver.car != car:
			_look_from(driver.car)

			return


func release() -> void:
	for car: AICar in _rigs.keys():
		_drop(car)

	_focus = null


func _process(_delta: float) -> void:
	if smoke == null or _focus == null:
		return

	if shards.is_showing() and not smoke.obstacles.car_boxes().is_empty():
		shards.hide_inside(smoke.obstacles.car_boxes())


func open(delta: float) -> void:
	if smoke == null:
		return

	smoke.open(delta)
	shards.advance(delta)


func step(delta: float, drivers: Array[AIDriver], eye: Vector3) -> void:
	if smoke == null or _focus == null:
		return

	var nearest: AICar = null
	var near_sq: float = INF

	for driver in drivers:
		var car: AICar = driver.car
		if car.on_rails:
			continue

		var away: float = car.global_position.distance_squared_to(eye)
		if away > RANGE_M * RANGE_M:
			continue

		var rig: Rig = _rigs.get(car)

		if car.sliding_w > STIR_W:
			if rig == null:
				rig = _make(car)

			rig.cold_s = 0.0

		if rig == null or rig.cold_s > LINGER_S:
			continue

		rig.cold_s += delta

		rig.smoke.step(delta)
		rig.marks.step(delta, rig.smoke.sources)

		if away < near_sq:
			nearest = car
			near_sq = away

	_since_focus_s += delta
	if nearest != null and _since_focus_s >= FOCUS_EVERY_S:
		_since_focus_s = 0.0
		_look_from(nearest)


func close(delta: float) -> void:
	if smoke == null or _focus == null:
		return

	smoke.close(delta)
	shards.settle(delta)
	sparks.settle(delta)


func _look_from(car: AICar) -> void:
	_focus = car
	smoke.obstacles.follow(car)


func _drop(car: AICar) -> void:
	var rig: Rig = _rigs[car]
	_rigs.erase(car)

	rig.smoke.free()


func _make(car: AICar) -> Rig:
	var rig := Rig.new()
	rig.smoke = TireSmoke.new(car, smoke)
	rig.marks = TireMarks.new(car)

	_rigs[car] = rig

	return rig

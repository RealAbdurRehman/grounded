class_name AIEffects
extends Node3D

const RANGE_M: float = 110.0
const LINGER_S: float = 3.0
const STIR_W: float = 1500.0
const CRAWL_MPS: float = 0.3
const FOCUS_EVERY_S: float = 0.5


class Rig extends RefCounted:
	var smoke: TireSmoke
	var marks: TireMarks
	var spray: TerrainSpray
	var rut: TireRut
	var cold_s: float = 0.0


var smoke: TireSmoke
var dust: DustClouds
var debris: TireDebris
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

	dust = DustClouds.new(first)
	add_child(dust)

	debris = TireDebris.new()
	add_child(debris)

	sparks = ScrapeSparks.new()
	add_child(sparks)

	shards = CrashShards.new()
	add_child(shards)


func forget(car: AICar, others: Array[AIDriver]) -> void:
	var rig: Rig = _rigs.get(car)
	if rig != null:
		_rigs.erase(car)
		car.terrain_spray = null
		rig.smoke.free()
		rig.spray.free()

	if _focus != car:
		return

	_focus = null
	for driver in others:
		if driver.car != car:
			_look_from(driver.car)

			return


func release() -> void:
	for car: AICar in _rigs.keys():
		var rig: Rig = _rigs[car]
		car.terrain_spray = null
		rig.smoke.free()
		rig.spray.free()

	_rigs.clear()
	_focus = null


func rig_count() -> int:
	var live: int = 0

	for car in _rigs:
		if _rigs[car].cold_s <= LINGER_S:
			live += 1

	return live


func _process(_delta: float) -> void:
	if smoke == null or _focus == null:
		return

	debris.hide_inside(dust.obstacles)

	if shards.is_showing() and not smoke.obstacles.car_boxes().is_empty():
		shards.hide_inside(smoke.obstacles.car_boxes())


func open(delta: float) -> void:
	if smoke == null:
		return

	smoke.open(delta)
	dust.advance(delta)
	debris.advance(delta)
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

		if car.sliding_w > STIR_W or (car.on_soft_ground and absf(car.speed_mps) > CRAWL_MPS):
			if rig == null:
				rig = _make(car)
			rig.cold_s = 0.0

		if rig == null or rig.cold_s > LINGER_S:
			continue

		rig.cold_s += delta

		rig.smoke.step(delta)
		rig.marks.step(delta, rig.smoke.sources)
		rig.spray.step(delta)
		rig.rut.step(delta)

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
	dust.settle(delta)
	debris.settle(delta)
	shards.settle(delta)
	sparks.settle(delta)


func _look_from(car: AICar) -> void:
	_focus = car
	smoke.obstacles.follow(car)
	dust.obstacles.follow(car)


func _make(car: AICar) -> Rig:
	var rig := Rig.new()
	rig.smoke = TireSmoke.new(car, smoke)
	rig.marks = TireMarks.new(car)
	rig.spray = TerrainSpray.new(car, dust, debris)
	rig.rut = TireRut.new(car)

	car.terrain_spray = rig.spray
	_rigs[car] = rig

	return rig

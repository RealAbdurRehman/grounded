class_name Traffic
extends Node3D

const MAX_CARS: int = 64

const THINK_EVERY: int = 6
const RAILS_EVERY: int = 2
const SORT_EVERY: int = 30

const RAILS_MARGIN_M: float = 25.0

const SPAWN_CLEAR_M: float = 11.0
const SPAWN_CLEAR_S: float = 2.5

const SPAWN_AWAY_M: float = 25.0
const RESPAWN_AWAY_M: float = 55.0

const SPAWN_TRIES: int = 120
const SPAWN_SPEED_SHARE: float = 0.35

const LEAST_LANE_M: float = 14.0
const SPAWN_END_M: float = 4.0

const WRECK_CLEAR_M: float = 120.0
const REJOIN_REACH_M: float = 40.0

const SIGHT_MIN_M: float = 18.0
const SIGHT_MAX_M: float = 110.0

const PARKED_MPS: float = 0.4

const PARK_ROOM_AHEAD_M: float = 30.0

const CIRCLE_AFTER_S: float = 6.0
const STANDOFF_AFTER_S: float = 3.0

const ROUND_AFTER_SHARE: float = 0.3

const RECOVER_BACK_M: float = 6.0
const RECOVER_CLEAR_M: float = 7.0
const RECOVER_TRIES: int = 6

@export_range(0, 64) var car_count: int = 12

@export var car_scenes: Array[PackedScene] = [
	preload("res://scenes/vehicles/honda/civic_fd2.tscn"),
	preload("res://scenes/vehicles/jeep/wrangler.tscn"),
	preload("res://scenes/vehicles/mitsubishi/lancer_evo6.tscn"),
	preload("res://scenes/vehicles/nissan/march.tscn"),
	preload("res://scenes/vehicles/subaru/impreza_wagon.tscn"),
	preload("res://scenes/vehicles/volkswagen/golf.tscn"),
]

@export_group("Racers")
@export var easy_racers: Array[PackedScene] = [
	preload("res://scenes/vehicles/jeep/wrangler.tscn"),
	preload("res://scenes/vehicles/nissan/march.tscn"),
	preload("res://scenes/vehicles/subaru/impreza_wagon.tscn"),
]

@export var medium_racers: Array[PackedScene] = [
	preload("res://scenes/vehicles/nissan/march.tscn"),
	preload("res://scenes/vehicles/subaru/impreza_wagon.tscn"),
	preload("res://scenes/vehicles/volkswagen/golf.tscn"),
	preload("res://scenes/vehicles/honda/civic_fd2.tscn"),
]

@export var hard_racers: Array[PackedScene] = [
	preload("res://scenes/vehicles/volkswagen/golf.tscn"),
	preload("res://scenes/vehicles/honda/civic_fd2.tscn"),
	preload("res://scenes/vehicles/mitsubishi/lancer_evo6.tscn"),
	preload("res://scenes/vehicles/subaru/impreza.tscn"),
	preload("res://scenes/vehicles/porsche/930_turbo.tscn"),
]

@export_range(30.0, 500.0, 5.0) var full_physics_m: float = 90.0

@export_group("Drivers")
@export_range(0.0, 100.0, 1.0) var careful_share: float = 15.0
@export_range(0.0, 100.0, 1.0) var calm_share: float = 33.0
@export_range(0.0, 100.0, 1.0) var hurried_share: float = 22.0

@export_range(0.0, 100.0, 1.0) var reckless_share: float = 12.0
@export_range(0.0, 100.0, 1.0) var distracted_share: float = 10.0
@export_range(0.0, 100.0, 1.0) var racer_share: float = 8.0

@export_group("Paint")
@export var paint_materials: Array[String] = [
	"Bodycolor",
	"Carpaint",
	"car_paint",
	"vehicle_generic_smallspecmap_PRIMARY.004",
]

@export var paint_colors: Array[Color] = [
	Color(0.05, 0.42, 0.95),
	Color(0.85, 0.06, 0.05),
	Color(0.92, 0.92, 0.9),
	Color(0.06, 0.06, 0.07),
	Color(0.62, 0.64, 0.66),
	Color(0.05, 0.32, 0.16),
	Color(0.96, 0.7, 0.05),
	Color(0.42, 0.04, 0.09),
]

var map: RoadMap

var drivers: Array[AIDriver] = []
var racers: Array[RaceDriver] = []

var damage: AIDamage
var effects: AIEffects

var player: Vehicle
var suspended: bool = false

var _models: Array[AICarModel] = []
var _visuals: Array[AITrafficVisuals] = []

var _of_model: Dictionary = { }
var _colors: Dictionary = { }

var _road: TrafficRoad
var _junctions: TrafficJunctions
var _manoeuvres: TrafficManoeuvres

var _reactions: TrafficReactions
var _racing: TrafficRacers

var _racer_pools: Array = []
var _racer_bag: Array[int] = []

var _tick: int = 0
var _ready_to_drive: bool = false

var _made: int = 0
var _scene_count: int = 0


func _ready() -> void:
	add_to_group("car_followers")
	add_to_group("traffic")

	_road = TrafficRoad.new(self, drivers)
	_junctions = TrafficJunctions.new(_road)
	_manoeuvres = TrafficManoeuvres.new(_road, _junctions)
	_reactions = TrafficReactions.new(_road)
	_racing = TrafficRacers.new(_road)

	await get_tree().physics_frame
	await get_tree().physics_frame

	var managers: Array[Node] = get_parent().find_children("*", "RoadManager", true, false)
	var cars: Array[Node] = get_parent().find_children("*", "Vehicle", true, false)
	if not cars.is_empty():
		player = cars[0]
		_road.player = player

	if car_scenes.is_empty():
		push_warning("Traffic needs at least one car scene.")

		return

	if not managers.is_empty():
		map = RoadMap.build(managers[0])

	if car_count > 0 and not _has_roads():
		push_warning("Traffic needs a RoadManager with road lanes to drive on.")

	effects = AIEffects.new()
	add_child(effects)

	damage = AIDamage.new()
	damage.effects = effects
	add_child(damage)

	var scenes: Array[PackedScene] = car_scenes.duplicate()
	for scene in easy_racers + medium_racers + hard_racers:
		if not scenes.has(scene):
			scenes.append(scene)

	_scene_count = scenes.size()

	for scene in scenes:
		var model: AICarModel = await AICarModel.make(scene, self)
		var visuals := AITrafficVisuals.new()
		add_child(visuals)
		visuals.setup(model, MAX_CARS, paint_materials)
		damage.add_model(model)

		_models.append(model)
		_visuals.append(visuals)

	for pool in [easy_racers, medium_racers, hard_racers]:
		_racer_pools.append(_kinds_of(pool, scenes))

	_ready_to_drive = true
	set_count(car_count)
	add_child(TrafficAudio.new(self))


func load_share() -> float:
	if car_scenes.is_empty():
		return 1.0

	if not _ready_to_drive:
		return 0.2 * _models.size() / maxf(_scene_count, 1.0)

	return 0.2 + 0.8 * damage.prepared_share()


func _exit_tree() -> void:
	_ready_to_drive = false
	if damage != null:
		damage.release()

	if effects != null:
		effects.release()

	drivers.clear()
	racers.clear()
	_junctions.clear()

	if map != null:
		map.release()


func follow_car(car: Vehicle) -> void:
	player = car
	if _road != null:
		_road.player = car

	for driver in drivers:
		driver.player = car
		driver.threat = car


func set_count(count: int) -> void:
	car_count = clampi(count, 0, MAX_CARS)
	if not _ready_to_drive:
		return

	var wanted: int = 0 if suspended else car_count

	while drivers.size() - racers.size() > wanted:
		var at: int = drivers.size() - 1
		while drivers[at] is RaceDriver:
			at -= 1

		_remove(drivers[at])

	var tries: int = 0
	while drivers.size() - racers.size() < wanted and tries < wanted * 4 and _has_roads():
		tries += 1
		_add_car()


func suspend(on: bool) -> void:
	suspended = on
	set_count(car_count)


func can_race() -> bool:
	return _ready_to_drive and not _models.is_empty()


func add_racer(
		line: RaceLine,
		at: Vector3,
		facing: Vector3,
		level: int,
		skill: float,
) -> RaceDriver:
	if not can_race():
		return null

	var kind: int = _draw_kind(level)

	var model: AICarModel = _models[kind]
	var car := AICar.new()
	car.setup(model)

	var who := AIPersonality.racing(skill, RaceDriver.grip_scale(model))
	var driver := RaceDriver.new(car, who, line)
	driver.player = player
	driver.threat = player

	add_child(car)
	drivers.append(driver)
	racers.append(driver)
	_register(driver, kind)

	var facing_basis := Basis.looking_at(facing, Vector3.UP)

	damage.fresh(car)
	car.set_rails(false)
	car.place(Transform3D(facing_basis, at + facing_basis.y * model.ride_height), 0.0)
	driver.line_up(at)

	return driver


func clear_racers() -> void:
	for racer in racers.duplicate():
		_racing.forget(racer)
		_remove(racer)

	racers.clear()
	_racer_bag.clear()


func _kinds_of(pool: Array[PackedScene], scenes: Array[PackedScene]) -> Array[int]:
	var kinds: Array[int] = []

	for scene in pool:
		var kind: int = scenes.find(scene)
		if kind >= 0:
			kinds.append(kind)

	if kinds.is_empty():
		for kind in range(_models.size()):
			kinds.append(kind)

	return kinds


func _draw_kind(level: int) -> int:
	if _racer_bag.is_empty():
		_racer_bag.assign(_racer_pools[level])
		_racer_bag.shuffle()

	return _racer_bag.pop_back()


func _has_roads() -> bool:
	return map != null and not map.roads.is_empty()


func _remove(driver: AIDriver) -> void:
	drivers.erase(driver)
	if driver is RaceDriver:
		racers.erase(driver)

	_junctions.drop(driver)
	damage.forget(driver.car)
	effects.forget(driver.car, drivers)
	_of_model.erase(driver.car)
	_colors.erase(driver.car)
	driver.car.queue_free()


func _add_car() -> void:
	var kind: int = _made % car_scenes.size()
	var car := AICar.new()
	car.setup(_models[kind])

	var who := AIPersonality.roll(
		[
			careful_share,
			calm_share,
			hurried_share,
			reckless_share,
			distracted_share,
			racer_share,
		]
	)
	var driver := AIDriver.new(car, who)
	driver.player = player
	driver.threat = player

	var spot: Array = _find_spot(SPAWN_AWAY_M if _made < car_count else RESPAWN_AWAY_M)
	if spot.is_empty():
		car.free()

		return

	add_child(car)
	drivers.append(driver)
	_register(driver, kind)
	_put(driver, spot[0], spot[1])


func _register(driver: AIDriver, kind: int) -> void:
	var car: AICar = driver.car

	_of_model[car] = kind
	_colors[car] = paint_colors[_made % paint_colors.size()] if not paint_colors.is_empty() \
			else Color.WHITE
	_made += 1

	effects.begin(car)
	damage.watch(car, kind, _colors[car])


func _put(driver: AIDriver, lane: RoadMap.Lane, at: float) -> void:
	var car: AICar = driver.car
	_junctions.drop(driver)
	damage.fresh(car)

	var speed: float = lane.safe_at(at) * SPAWN_SPEED_SHARE
	car.set_rails(false)
	driver.calm_down()
	driver.start(lane, at)
	car.place(_frame_on(driver, car.model), speed)
	car.set_rails(_focus().distance_to(car.global_position) > full_physics_m)


func _find_spot(away_m: float) -> Array:
	var focus: Vector3 = _focus()

	for i in range(SPAWN_TRIES):
		var lane: RoadMap.Lane = map.roads[randi() % map.roads.size()]
		if lane.length < LEAST_LANE_M:
			continue

		var at: float = randf_range(SPAWN_END_M, lane.length - SPAWN_END_M)
		var point: Vector3 = lane.point_at(at)
		if point.distance_to(focus) < away_m:
			continue

		var free: bool = true
		for driver in drivers:
			var to: Vector3 = point - driver.car.global_position
			var clear_m: float = SPAWN_CLEAR_M
			if to.dot(-driver.car.global_basis.z) > 0.0:
				clear_m += absf(driver.car.speed_mps) * SPAWN_CLEAR_S

			if to.length() < clear_m:
				free = false

				break

		if free:
			return [lane, at]

	return []


func _focus() -> Vector3:
	if is_instance_valid(player):
		return player.global_position

	var camera: Camera3D = get_viewport().get_camera_3d()

	return camera.global_position if camera != null else Vector3.ZERO


func _frame_on(driver: AIDriver, model: AICarModel) -> Transform3D:
	var half: float = model.wheelbase_m * 0.5
	var forward: Vector3 = driver.point_ahead(half) - driver.point_ahead(-half)
	if forward.length_squared() < 0.01:
		forward = driver.direction_ahead(0.0)

	var facing := Basis.looking_at(forward.normalized(), Vector3.UP)

	return Transform3D(facing, driver.point_ahead(0.0) + facing.y * model.ride_height)


func _physics_process(delta: float) -> void:
	if not _ready_to_drive:
		return

	_tick += 1
	_junctions.tick = _tick
	effects.open(delta)
	damage.step(player, delta)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var focus: Vector3 = _focus()

	for i in range(drivers.size()):
		var driver: AIDriver = drivers[i]
		var car: AICar = driver.car
		var racer := driver as RaceDriver

		if racer == null and (_tick + i) % SORT_EVERY == 0:
			_sort(driver, focus)

		var every: int = RAILS_EVERY if car.on_rails else 1
		if (_tick + i) % every != 0:
			continue

		var step: float = delta * every
		driver.follow(step)

		var thinks: int = THINK_EVERY * every
		if (_tick + i) % thinks == 0:
			if racer != null:
				_racing.think(racer, delta * thinks)
			else:
				_think(driver, delta * thinks)

		if car.bumped > 0.0 and racer == null:
			_reactions.shock(driver)

		driver.drive(step, space)

		if driver.needs_road:
			if racer != null:
				_recover(racer)
			else:
				_rejoin(driver)

		if car.on_rails:
			var speed: float = maxf(car.speed_mps + driver.wanted_accel * step, 0.0)
			car.glide(_frame_on(driver, car.model), speed, step)
		else:
			car.drive(step, space)

	var camera: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = camera.global_position if camera != null else focus
	effects.step(delta, drivers, eye)
	effects.close(delta)


func _process(_delta: float) -> void:
	if not _ready_to_drive:
		return

	var camera: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = camera.global_position if camera != null else Vector3.ZERO

	damage.update_visuals()

	for visuals in _visuals:
		visuals.begin()

	for driver in drivers:
		var car: AICar = driver.car
		_visuals[_of_model[car]].show_car(car, _colors[car], eye)

	for visuals in _visuals:
		visuals.end()


func _sort(driver: AIDriver, focus: Vector3) -> void:
	var car: AICar = driver.car
	var gap: float = car.global_position.distance_to(focus)
	var loose: bool = driver.is_stunned() or driver.mood == AIDriver.Mood.CHASING

	if car.on_rails and gap < full_physics_m:
		car.set_rails(false)
	elif not car.on_rails and gap > full_physics_m + RAILS_MARGIN_M and not loose:
		car.set_rails(true)

	if not car.on_rails and car.global_position.y < -20.0:
		driver.lost = true

	if not car.on_rails and not loose and driver.is_off_route():
		_rejoin(driver)

	if driver.is_broken():
		driver.lost = gap > WRECK_CLEAR_M

	if driver.lost and (gap > RESPAWN_AWAY_M or driver.held_s > AIDriver.GIVE_UP_S * 2.0):
		var spot: Array = _find_spot(RESPAWN_AWAY_M)
		if not spot.is_empty():
			_put(driver, spot[0], spot[1])


func _recover(racer: RaceDriver) -> void:
	var car: AICar = racer.car
	racer.needs_road = false

	var way: float = -1.0 if racer.skip_ahead_m > 0.0 else 1.0
	var back: float = RECOVER_BACK_M if way > 0.0 else -racer.skip_ahead_m
	var at: float = racer.s
	racer.skip_ahead_m = 0.0

	for i in range(RECOVER_TRIES):
		at = fposmod(racer.s - back, racer.line.length)

		var spot: Vector3 = racer.line.lane.point_at(at)
		var crowded: bool = false

		for other in _road.others(racer):
			if other.global_position.distance_to(spot) < RECOVER_CLEAR_M:
				crowded = true

				break

		if not crowded:
			break

		back += RECOVER_CLEAR_M * way

	damage.fresh(car)
	racer.respawn(at)
	car.place(_frame_on(racer, car.model), 0.0)


func _rejoin(driver: AIDriver) -> void:
	var car: AICar = driver.car
	driver.needs_road = false

	var found: Array = map.nearest_road(car.global_position, -car.global_basis.z)
	if found[0] == null or found[2] > REJOIN_REACH_M:
		driver.lost = true

		return

	if found[0] == driver.route[0]:
		return

	_junctions.drop(driver)
	driver.start(found[0], found[1])


func _think(driver: AIDriver, delta: float) -> void:
	var car: AICar = driver.car

	if driver.mood == AIDriver.Mood.CHASING or driver.is_broken():
		_junctions.drop(driver)

		if driver.is_broken():
			driver.think(delta, INF, 0.0, INF)

		return

	var speed: float = maxf(car.speed_mps, 0.0)
	var sight: float = clampf(
		speed * speed / 5.0 + SIGHT_MIN_M,
		SIGHT_MIN_M,
		SIGHT_MAX_M,
	)

	var lead: Array = _road.look(driver, sight, driver.passing_to)

	var gap_m: float = lead[0]
	var lead_mps: float = lead[1]
	var other: AICar = lead[2]

	driver.blocker = other

	if other == null and gap_m < INF and lead_mps < PARKED_MPS:
		gap_m = maxf(gap_m - AIDriver.PULL_OUT_M, 0.05)
	elif other != null and other.stopped_hard and lead_mps < PARKED_MPS:
		gap_m = maxf(gap_m - AIDriver.PULL_OUT_M, 0.05)

	if (
		other != null and speed < 0.4 and lead_mps < 0.4 and driver.blocked_s > 2.0
		and other.get_instance_id() > car.get_instance_id() and _reactions.blocks(other, car)
	):
		gap_m = INF

	if driver.skirting != null:
		_manoeuvres.watch_round(driver)
	elif driver.wants_round(ROUND_AFTER_SHARE):
		_manoeuvres.go_round(driver, lead[3], lead[0])

	if speed < 0.4 and driver.blocked_s > CIRCLE_AFTER_S and _reactions.breaks_circle(driver):
		gap_m = INF

	if (
		speed < 0.4 and driver.blocked_s > STANDOFF_AFTER_S and driver.route[0].junction != null
		and other != null and _junctions.waits_at_line(other)
	):
		gap_m = INF

	if driver.passed != null:
		_manoeuvres.watch_pass(driver, gap_m, lead_mps)
	elif (
		driver.skirting == null and driver.passing_to < 0.0 and lead_mps < -3.0
		and gap_m < speed * 1.5 + 15.0
	):
		driver.end_pass()

	driver.lane_wait_s -= delta
	if driver.lane_wait_s <= 0.0:
		var eager: bool = driver.persona.boldness >= TrafficManoeuvres.BOLD_FROM
		driver.lane_wait_s = randf_range(0.35, 0.7) if eager else randf_range(0.7, 1.5)
		_manoeuvres.choose_lane(driver, gap_m, lead_mps, lead[3])

		if driver.wants_to_park() and gap_m > PARK_ROOM_AHEAD_M:
			var kerb: Array = _road.look(driver, PARK_ROOM_AHEAD_M, AIDriver.PARK_ASIDE_M)
			if kerb[0] > PARK_ROOM_AHEAD_M - 2.0:
				driver.pull_over()

	_manoeuvres.dodge(driver)
	_manoeuvres.tailgate(driver, delta, gap_m, lead_mps, lead[3])
	_reactions.brake_check(driver)

	if driver.persona.gawks and _reactions.sees_wreck(driver):
		driver.gawk_s = 0.6

	var stop_m: float = _junctions.stop_distance(driver, delta)

	driver.room_ahead_m = gap_m
	driver.think(delta, gap_m, lead_mps, stop_m)

class_name Traffic
extends Node3D

const MAX_CARS: int = 64

const THINK_EVERY: int = 6
const RAILS_EVERY: int = 2
const LOOK_BEHIND_M: float = 8.0
const CORRIDOR_REACH_SQ: float = 60.0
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
const SIGHT_STEP_M: float = 3.0
const LANE_SPARE_M: float = 0.25
const DECK_M: float = 3.0

const ASK_BEYOND_M: float = 18.0
const GIVE_WAY_LIMIT_S: float = 20.0
const STARVED_S: float = 7.0
const FULL_STOP_S: float = 0.9
const EXIT_ROOM_M: float = 7.0
const PARKED_MPS: float = 0.4

const LANE_CHANGE_ROOM_M: float = 28.0
const LANE_HALF_M: float = 2.3
const CLEAR_AHEAD_M: float = 10.0
const CLEAR_BEHIND_M: float = 9.0
const FOLLOWING_M: float = 32.0
const RESTLESS_CHANCE: float = 0.05
const HOME_CHANCE: float = 0.25

const BOLD_FROM: float = 0.6
const BOLD_CLEARANCE: float = 0.65
const HOP_REACH_M: float = 60.0
const HOP_GAIN_M: float = 14.0
const HOP_FROM_MPS: float = 5.0

const OVERTAKE_SIGHT_M: Vector2 = Vector2(40.0, 110.0)
const OVERTAKE_GAP_M: Vector2 = Vector2(3.0, 24.0)
const OVERTAKE_MOST_MPS: float = 28.0
const OVERTAKE_PAST_M: float = 13.0
const OVERTAKE_BEFORE_M: float = 10.0
const OVERTAKE_BEND_SHARE: float = 0.6
const SLOT_M: float = 16.0
const ONCOMING_MPS: float = 11.0

const PAST_M: float = 7.0
const MERGE_BEHIND_M: float = 6.5
const MERGE_AHEAD_M: float = 7.0
const MERGE_HALF_M: float = 1.8
const MERGE_CLOSING_S: float = 0.8
const ABORT_TIME_S: float = 2.6
const ABORT_JUNCTION_M: float = 18.0
const ABORT_BELOW_MPS: float = 4.0
const OVERTAKE_LEAD_MPS: float = 2.0
const LANE_CHANGE_S: float = 2.2

const DODGE_REACH_M: float = 32.0
const DODGE_TIME_S: float = 1.7
const DODGE_ONCOMING_MPS: float = 4.0

const LABEL_HEIGHT_M: float = 1.8

const PEEK_AFTER_S: float = 0.6
const PEEK_SIGHT_M: float = 40.0
const PUSH_AFTER_S: float = 1.4
const PUSH_REST_S: float = 5.0
const PUSH_FROM_MPS: float = 3.0

const CHECK_FROM_MPS: float = 9.0
const CHECK_BEHIND_M: float = 11.0
const CHECK_CHANCE: float = 0.05
const CHECK_REST_S: float = 12.0

const PARK_ROOM_AHEAD_M: float = 30.0
const GAWK_REACH_M: float = 30.0

const CIRCLE_AFTER_S: float = 6.0
const CIRCLE_REACH: int = 12
const STANDOFF_AFTER_S: float = 3.0

const ROUND_ASIDES_M: Array[float] = [-2.7, 2.7, -3.6, 3.6, -4.7, 4.7]
const ROUND_AFTER_SHARE: float = 0.3
const ROUND_LOOK_M: float = 55.0
const ROUND_ONCOMING_M: float = 45.0
const ROUND_BEYOND_M: float = 10.0
const ROUND_ROOM_M: float = 2.4
const ROUND_ROOM_PER_M: float = 1.1
const ROUND_PAST_M: float = 7.0
const ROUND_STUCK_S: float = 4.0
const ROUND_BACK_M: float = 5.0
const ROUND_ITS_SIDE_M: float = 1.0
const STILL_MPS: float = 0.5
const MOVED_OFF_MPS: float = 2.0
const QUEUE_AHEAD_M: float = 11.0

const PROBE_STEP_M: float = 2.5
const PROBE_SWING_M: float = 7.0
const PROBE_UP_M: float = 1.2
const PROBE_DOWN_M: float = 1.2
const PROBE_LEVEL_M: float = 0.8
const PROBE_FLAT: float = 0.8
const PROBE_WALL_M: float = 0.5
const PROBE_SPARE_M: float = 0.35

const SHOCK_MPS: float = 4.0
const SHOCK_REACH_M: float = 28.0
const CULPRIT_REACH_M: float = 6.5


class Claim extends RefCounted:
	var driver: AIDriver
	var lane: RoadMap.Lane
	var arrives_s: float = 0.0
	var waited_s: float = 0.0
	var since: int = 0
	var granted: bool = false


@export_range(0, 64) var car_count: int = 12

@export var car_scenes: Array[PackedScene] = [
	preload("res://scenes/vehicles/subaru/impreza.tscn"),
]

@export_range(30.0, 500.0, 5.0) var full_physics_m: float = 90.0

@export var use_dirt_roads: bool = false

@export_group("Drivers")
@export_range(0.0, 100.0, 1.0) var careful_share: float = 15.0
@export_range(0.0, 100.0, 1.0) var calm_share: float = 33.0
@export_range(0.0, 100.0, 1.0) var hurried_share: float = 22.0
@export_range(0.0, 100.0, 1.0) var reckless_share: float = 12.0
@export_range(0.0, 100.0, 1.0) var distracted_share: float = 10.0
@export_range(0.0, 100.0, 1.0) var racer_share: float = 8.0

@export var show_driver_styles: bool = false

@export_group("Paint")
@export var paint_materials: Array[String] = [
	"material",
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
var damage: AIDamage
var effects: AIEffects

var player: Vehicle

var _models: Array[AICarModel] = []
var _visuals: Array[AITrafficVisuals] = []
var _of_model: Dictionary = { }
var _colors: Dictionary = { }
var _labels: Dictionary = { }

var _claims: Dictionary = { }
var _probe: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _on_lane: Dictionary = { }

var _tick: int = 0
var _ready_to_drive: bool = false
var _made: int = 0


func _ready() -> void:
	add_to_group("car_followers")
	add_to_group("traffic")

	await get_tree().physics_frame
	await get_tree().physics_frame

	var managers: Array[Node] = get_parent().find_children("*", "RoadManager", true, false)
	var cars: Array[Node] = get_parent().find_children("*", "Vehicle", true, false)
	if not cars.is_empty():
		player = cars[0]

	if managers.is_empty() or car_scenes.is_empty():
		push_warning("Traffic needs a RoadManager in the same scene and at least one car scene.")

		return

	map = RoadMap.build(managers[0], use_dirt_roads)
	if map.roads.is_empty():
		push_warning("Traffic found no road lanes to drive on.")

		return

	effects = AIEffects.new()
	add_child(effects)

	damage = AIDamage.new()
	damage.effects = effects
	add_child(damage)

	for scene in car_scenes:
		var model: AICarModel = await AICarModel.make(scene, self)
		var visuals := AITrafficVisuals.new()
		add_child(visuals)
		visuals.setup(model, MAX_CARS, paint_materials)
		damage.add_model(model)

		_models.append(model)
		_visuals.append(visuals)

	_ready_to_drive = true
	set_count(car_count)


func _exit_tree() -> void:
	_ready_to_drive = false
	if damage != null:
		damage.release()

	if effects != null:
		effects.release()

	drivers.clear()
	_labels.clear()
	_claims.clear()
	_on_lane.clear()

	if map != null:
		map.release()


func follow_car(car: Vehicle) -> void:
	player = car

	for driver in drivers:
		driver.player = car
		driver.threat = car


func set_count(count: int) -> void:
	car_count = clampi(count, 0, MAX_CARS)
	if not _ready_to_drive:
		return

	while drivers.size() > car_count:
		var driver: AIDriver = drivers.pop_back()
		_drop_claims(driver)
		damage.forget(driver.car)
		effects.forget(driver.car, drivers)
		_of_model.erase(driver.car)
		_colors.erase(driver.car)
		_labels.erase(driver.car)
		driver.car.queue_free()

	var tries: int = 0
	while drivers.size() < car_count and tries < car_count * 4:
		tries += 1
		_add_car()


func _add_car() -> void:
	var kind: int = _made % _models.size()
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

	_of_model[car] = kind
	_colors[car] = paint_colors[_made % paint_colors.size()] if not paint_colors.is_empty() \
			else Color.WHITE
	_made += 1

	effects.begin(car)
	damage.watch(car, kind, _colors[car])
	_put(driver, spot[0], spot[1])


func _put(driver: AIDriver, lane: RoadMap.Lane, at: float) -> void:
	var car: AICar = driver.car
	_drop_claims(driver)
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
	effects.open(delta)
	damage.step(player, delta)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var focus: Vector3 = _focus()

	for i in range(drivers.size()):
		var driver: AIDriver = drivers[i]
		var car: AICar = driver.car

		if (_tick + i) % SORT_EVERY == 0:
			_sort(driver, focus)

		var every: int = RAILS_EVERY if car.on_rails else 1
		if (_tick + i) % every != 0:
			continue

		var step: float = delta * every
		driver.follow(step)

		var thinks: int = THINK_EVERY * every
		if (_tick + i) % thinks == 0:
			_think(driver, delta * thinks)

		if car.bumped > 0.0:
			_shock(driver)

		driver.drive(step, space)

		if driver.needs_road:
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
		_label(driver)

	for visuals in _visuals:
		visuals.end()


func _label(driver: AIDriver) -> void:
	var label: Label3D = _labels.get(driver.car)

	if not show_driver_styles:
		if label != null:
			label.queue_free()
			_labels.erase(driver.car)

		return

	if label == null:
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.pixel_size = 0.007
		label.outline_size = 8
		label.position = Vector3(0.0, LABEL_HEIGHT_M, 0.0)
		driver.car.add_child(label)
		_labels[driver.car] = label

	var doing: String = ""
	if driver.is_broken():
		doing = " - broken down"
	elif driver.mood == AIDriver.Mood.CHASING:
		doing = " - chasing you"
	elif driver.mood == AIDriver.Mood.FLEEING:
		doing = " - fleeing"
	elif driver.is_stunned():
		doing = " - stopped"
	elif driver.park != AIDriver.Park.NONE:
		doing = " - parking"
	elif driver.brake_check_s > 0.0:
		doing = " - brake checking"
	elif driver.gawk_s > 0.0:
		doing = " - looking"
	elif driver.backing_m > 0.0:
		doing = " - backing up"
	elif driver.skirting != null:
		doing = " - going around"
	elif driver.passing_to != 0.0:
		doing = " - overtaking"
	elif driver.tailgating:
		doing = " - tailgating"

	label.text = AIPersonality.NAMES[driver.persona.style] + doing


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


func _rejoin(driver: AIDriver) -> void:
	var car: AICar = driver.car
	driver.needs_road = false

	var found: Array = map.nearest_road(car.global_position, -car.global_basis.z)
	if found[0] == null or found[2] > REJOIN_REACH_M:
		driver.lost = true

		return

	if found[0] == driver.route[0]:
		return

	_drop_claims(driver)
	driver.start(found[0], found[1])


func _think(driver: AIDriver, delta: float) -> void:
	var car: AICar = driver.car

	if driver.mood == AIDriver.Mood.CHASING or driver.is_broken():
		_drop_claims(driver)

		if driver.is_broken():
			driver.think(delta, INF, 0.0, INF)

		return

	var speed: float = maxf(car.speed_mps, 0.0)
	var sight: float = clampf(
		speed * speed / 5.0 + SIGHT_MIN_M,
		SIGHT_MIN_M,
		SIGHT_MAX_M,
	)

	var lead: Array = _look(driver, sight, driver.passing_to)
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
		and other.get_instance_id() > car.get_instance_id() and _blocks(other, car)
	):
		gap_m = INF

	if driver.skirting != null:
		_watch_round(driver)
	elif driver.wants_round(ROUND_AFTER_SHARE):
		_go_round(driver, lead[3], lead[0])

	if speed < 0.4 and driver.blocked_s > CIRCLE_AFTER_S and _breaks_circle(driver):
		gap_m = INF

	if (
		speed < 0.4 and driver.blocked_s > STANDOFF_AFTER_S and driver.route[0].junction != null
		and other != null and _waits_at_line(other)
	):
		gap_m = INF

	if driver.passed != null:
		_watch_pass(driver, gap_m, lead_mps)
	elif (
		driver.skirting == null and driver.passing_to < 0.0 and lead_mps < -3.0
		and gap_m < speed * 1.5 + 15.0
	):
		driver.end_pass()

	driver.lane_wait_s -= delta
	if driver.lane_wait_s <= 0.0:
		var eager: bool = driver.persona.boldness >= BOLD_FROM
		driver.lane_wait_s = randf_range(0.35, 0.7) if eager else randf_range(0.7, 1.5)
		_choose_lane(driver, gap_m, lead_mps, lead[3])

		if driver.wants_to_park() and gap_m > PARK_ROOM_AHEAD_M:
			var kerb: Array = _look(driver, PARK_ROOM_AHEAD_M, AIDriver.PARK_ASIDE_M)
			if kerb[0] > PARK_ROOM_AHEAD_M - 2.0:
				driver.pull_over()

	_dodge(driver)
	_tailgate(driver, delta, gap_m, lead_mps, lead[3])
	_brake_check(driver)

	if driver.persona.gawks and _sees_wreck(driver):
		driver.gawk_s = 0.6

	var stop_m: float = _junction(driver, delta)

	driver.room_ahead_m = gap_m
	driver.think(delta, gap_m, lead_mps, stop_m)


func _choose_lane(driver: AIDriver, gap_m: float, lead_mps: float, slower: RigidBody3D) -> void:
	var car: AICar = driver.car
	var lane: RoadMap.Lane = driver.route[0]

	if (
		lane.junction != null or car.speed_mps < 1.5 or driver.passing_to != 0.0
		or absf(driver.passing) > 0.5 or driver.is_stunned() or driver.park != AIDriver.Park.NONE
	):
		return

	var who: AIPersonality = driver.persona
	var fleeing: bool = driver.mood == AIDriver.Mood.FLEEING
	var wish: float = driver.wish_mps()
	var below: float = 0.97 if fleeing else who.overtake_below
	var bold: float = 1.0 if fleeing else who.boldness
	var needed_m: float = maxf(LANE_CHANGE_ROOM_M, car.speed_mps * LANE_CHANGE_S + 8.0)
	var changing: bool = lane.length - driver.s >= needed_m

	if gap_m < FOLLOWING_M * (1.0 + bold * 0.5) and lead_mps < wish * below:
		var better: RoadMap.Lane = _best_side(driver, bold) if changing else null
		if better != null:
			_move_over(driver, better)
		elif (who.uses_oncoming_lane or fleeing) and lane.two_way and lane.left == null:
			_overtake(driver, slower, gap_m, lead_mps, wish)

		return

	if not changing:
		return

	if bold >= BOLD_FROM and gap_m < HOP_REACH_M and car.speed_mps > HOP_FROM_MPS:
		var open: RoadMap.Lane = _best_side(driver, bold)
		if open != null and _open_ahead(driver, open) > gap_m + HOP_GAIN_M:
			_move_over(driver, open)

			return

	var side: RoadMap.Lane = null

	if who.keeps_to != 0 and randf() < HOME_CHANCE and gap_m > FOLLOWING_M:
		side = lane.left if who.keeps_to < 0 else lane.right
	elif who.keeps_to < 0 and randf() < RESTLESS_CHANCE:
		side = lane.right

	if side != null and _lane_is_free(driver, side, bold):
		_move_over(driver, side)


func _best_side(driver: AIDriver, bold: float) -> RoadMap.Lane:
	var lane: RoadMap.Lane = driver.route[0]
	var best: RoadMap.Lane = null
	var most: float = 0.0

	for side: RoadMap.Lane in [lane.left, lane.right]:
		if side == null or not _lane_is_free(driver, side, bold):
			continue

		var open: float = _open_ahead(driver, side)
		if open > most:
			best = side
			most = open

	return best


func _open_ahead(driver: AIDriver, lane: RoadMap.Lane) -> float:
	var at: float = lane.project(driver.car.global_position, driver.s - 6.0, 20.0)
	var open: float = HOP_REACH_M * 2.0

	for other in drivers:
		if other != driver and other.route[0] == lane and other.s > at:
			open = minf(open, other.s - at)

	return open


func _tailgate(
		driver: AIDriver,
		delta: float,
		gap_m: float,
		lead_mps: float,
		slower: RigidBody3D,
) -> void:
	if not driver.persona.pushes:
		return

	var speed: float = driver.car.speed_mps
	var stuck: bool = (
		slower != null and speed > PUSH_FROM_MPS and driver.passing_to == 0.0
		and driver.park == AIDriver.Park.NONE and gap_m < driver.persona.gap_m + speed * 1.1 + 4.0
		and lead_mps > 0.0 and lead_mps < driver.wish_mps() * 0.9
	)

	driver.behind_s = driver.behind_s + delta if stuck else 0.0
	driver.tailgating = driver.behind_s > PEEK_AFTER_S
	driver.peek_to = _peek_side(driver) if driver.tailgating else 0.0

	driver.tailing_s = driver.tailing_s + delta if stuck else minf(driver.tailing_s + delta, 0.0)
	if driver.tailing_s < PUSH_AFTER_S:
		return

	driver.tailing_s = -PUSH_REST_S

	for ahead in drivers:
		if ahead.car == slower:
			var lane: RoadMap.Lane = ahead.route[0]
			if (
				ahead.persona.keeps_to > 0 and lane.right != null and lane.junction == null
				and lane.length - ahead.s >= LANE_CHANGE_ROOM_M and absf(ahead.passing) < 0.5
				and _lane_is_free(ahead, lane.right)
			):
				_move_over(ahead, lane.right)

			return


func _peek_side(driver: AIDriver) -> float:
	var lane: RoadMap.Lane = driver.route[0]
	var coming: Array = driver.next_junction()
	if lane.junction != null or lane.loose or (not coming.is_empty() and coming[1] < ABORT_JUNCTION_M):
		return 0.0

	if lane.left != null:
		return -AIDriver.PEEK_M

	if not lane.two_way:
		return AIDriver.PEEK_M if lane.right != null else 0.0

	var clear: Array = _look(driver, PEEK_SIGHT_M, -AIDriver.PASS_WIDTH_M)

	return -AIDriver.PEEK_M if clear[0] > PEEK_SIGHT_M - 4.0 else 0.0


func _brake_check(driver: AIDriver) -> void:
	if (
		not driver.persona.brake_checks or not is_instance_valid(player)
		or driver.brake_check_s > -CHECK_REST_S or driver.car.speed_mps < CHECK_FROM_MPS
		or driver.route[0].junction != null
	):
		return

	var local: Vector3 = driver.car.global_transform.affine_inverse() * player.global_position
	if (
		local.z > 4.0 and local.z < CHECK_BEHIND_M and absf(local.x) < 1.8
		and player.linear_velocity.dot(-driver.car.global_basis.z) > CHECK_FROM_MPS
		and randf() < CHECK_CHANCE
	):
		driver.brake_check_s = AIDriver.CHECK_S


func _sees_wreck(driver: AIDriver) -> bool:
	var car: AICar = driver.car
	var ahead: Vector3 = -car.global_basis.z

	for other in drivers:
		var wreck: AICar = other.car
		if wreck == car or wreck.wear < 0.2 or not other.is_stunned():
			continue

		var to: Vector3 = wreck.global_position - car.global_position
		if to.length_squared() < GAWK_REACH_M * GAWK_REACH_M and to.dot(ahead) > 0.0:
			return true

	return false


func _shock(driver: AIDriver) -> void:
	var car: AICar = driver.car
	var at: Vector3 = car.global_position

	var nearest: RigidBody3D = null
	var closest: float = CULPRIT_REACH_M * CULPRIT_REACH_M

	for other in drivers:
		var away: float = other.car.global_position.distance_squared_to(at)
		if other != driver and away < closest:
			nearest = other.car
			closest = away

	if is_instance_valid(player) and player.global_position.distance_squared_to(at) < closest:
		nearest = player

	driver.blame = nearest

	if car.bumped < SHOCK_MPS:
		return

	for other in drivers:
		if (
			other == driver or other.car == nearest or other.persona.brake_checks
			or other.persona.launches or other.startle_s > -3.0
		):
			continue

		if other.car.global_position.distance_squared_to(at) < SHOCK_REACH_M * SHOCK_REACH_M:
			other.startle_s = randf_range(0.3, 1.2)


func _move_over(driver: AIDriver, lane: RoadMap.Lane) -> void:
	_drop_claims(driver)
	driver.change_lane(lane, lane.project(driver.car.global_position, driver.s - 6.0, 20.0))


func _lane_is_free(
		driver: AIDriver,
		lane: RoadMap.Lane,
		bold: float = 0.0,
		least_m: float = LANE_CHANGE_ROOM_M,
) -> bool:
	var car: AICar = driver.car
	var at: float = lane.project(car.global_position, driver.s - 6.0, 20.0)
	if lane.length - at < least_m:
		return false

	var here: Vector3 = lane.point_at(at)
	var ahead: Vector3 = lane.direction_at(at)
	var speed: float = car.speed_mps

	var room: float = lerpf(1.0, BOLD_CLEARANCE, bold)
	var near: Array = []

	for other in drivers:
		if other == driver:
			continue

		if (
			other.route[0] == lane
			and absf(other.s - at) < (CLEAR_AHEAD_M + CLEAR_BEHIND_M * 0.5) * room
		):
			return false

		near.append(other.car)

	if is_instance_valid(player):
		near.append(player)

	for node: RigidBody3D in near:
		var offset: Vector3 = node.global_position - here
		if offset.length_squared() > 3600.0 or absf(offset.y) > DECK_M:
			continue

		var along: float = offset.dot(ahead)
		if (offset - ahead * along).length() > LANE_HALF_M:
			continue

		var theirs: float = _speed_along(node, ahead)
		if (
			along > -(CLEAR_BEHIND_M * room + maxf(theirs - speed, 0.0) * 2.5)
			and along < CLEAR_AHEAD_M * room + maxf(speed - theirs, 0.0) * 1.5
		):
			return false

	return true


func _overtake(
		driver: AIDriver,
		slower: RigidBody3D,
		gap_m: float,
		lead_mps: float,
		wish: float,
) -> void:
	if (
		slower == null or lead_mps < OVERTAKE_LEAD_MPS
		or gap_m < OVERTAKE_GAP_M.x or gap_m > OVERTAKE_GAP_M.y
	):
		return

	var push: float = 1.2 + 0.2 * driver.persona.boldness
	var speed: float = clampf(wish * push, lead_mps + 8.0, OVERTAKE_MOST_MPS)
	var gain: float = maxf(speed - lead_mps, 4.0)
	var pull: float = driver.persona.accel * AIDriver.OVERTAKE_PULL
	var need: float = gap_m + OVERTAKE_PAST_M
	var winding: float = gain / pull
	var wound: float = 0.5 * gain * winding
	var took: float = sqrt(2.0 * need / pull) if need < wound else winding + (need - wound) / gain
	var length: float = maxf(lead_mps, 0.0) * took + need

	for other in drivers:
		if (
			other.car == slower
			and (other.room_ahead_m < SLOT_M or other.line_ahead_m < length + OVERTAKE_BEFORE_M)
		):
			return

	var coming: Array = driver.next_junction()
	if not coming.is_empty() and coming[1] < length + OVERTAKE_BEFORE_M:
		return

	for ahead in range(0, ceili(minf(length, 60.0)), 8):
		var found: Array = driver.where(ahead)
		var lane: RoadMap.Lane = found[0]
		if lane.safe_at(found[1]) < lane.limit * OVERTAKE_BEND_SHARE:
			return

	var sight: float = clampf(
		length * (1.0 + ONCOMING_MPS / speed) + 6.0,
		OVERTAKE_SIGHT_M.x,
		OVERTAKE_SIGHT_M.y,
	)
	var clear: Array = _look(driver, sight, -AIDriver.PASS_WIDTH_M)
	if clear[0] < sight - 4.0:
		return

	driver.overtake(slower, speed)


func _watch_pass(driver: AIDriver, gap_m: float, lead_mps: float) -> void:
	var car: AICar = driver.car
	var clear: bool = _can_merge(driver)

	if not is_instance_valid(driver.passed):
		if clear:
			driver.end_pass()

		return

	var theirs: float = _speed_along(driver.passed, -car.global_basis.z)
	driver.abort_mps = maxf(theirs - ABORT_BELOW_MPS, 0.0)

	if driver.aborting:
		if clear and not car.reversing:
			driver.end_pass()

		return

	var past: float = (car.global_position - driver.passed.global_position).dot(-car.global_basis.z)
	if past > PAST_M and clear:
		driver.end_pass()

		return

	var closing: float = maxf(car.speed_mps - lead_mps, 0.0)
	var meeting: bool = lead_mps < -1.0 and gap_m < closing * ABORT_TIME_S + 6.0
	var coming: Array = driver.next_junction()
	var running_out: bool = not coming.is_empty() and coming[1] < ABORT_JUNCTION_M

	if not meeting and not running_out:
		return

	if clear:
		driver.end_pass()
	elif past < -1.0 and theirs > OVERTAKE_LEAD_MPS:
		driver.aborting = true


func _can_merge(driver: AIDriver) -> bool:
	var lane: RoadMap.Lane = driver.route[0]
	var here: Vector3 = lane.point_at(driver.s)
	var ahead: Vector3 = lane.direction_at(driver.s)

	var near: Array = []
	for other in drivers:
		if other != driver:
			near.append(other.car)

	if is_instance_valid(player):
		near.append(player)

	for node: RigidBody3D in near:
		var offset: Vector3 = node.global_position - here
		if absf(offset.y) > DECK_M:
			continue

		var along: float = offset.dot(ahead)
		var closing: float = driver.car.speed_mps - _speed_along(node, ahead)
		if (
			along < -MERGE_BEHIND_M - maxf(-closing, 0.0) * MERGE_CLOSING_S
			or along > MERGE_AHEAD_M + maxf(closing, 0.0) * MERGE_CLOSING_S
		):
			continue

		if (offset - ahead * along).length() < MERGE_HALF_M:
			return false

	return true


func _dodge(driver: AIDriver) -> void:
	if not driver.persona.dodges or not is_instance_valid(player) or driver.passing_to != 0.0:
		return

	var car: AICar = driver.car
	if car.speed_mps < 3.0 or driver.route[0].junction != null:
		return

	var local: Vector3 = car.global_transform.affine_inverse() * player.global_position
	if local.z > -4.0 or local.z < -DODGE_REACH_M or absf(local.x) > 2.4:
		return

	var toward: float = player.linear_velocity.dot(car.global_basis.z)
	if toward < DODGE_ONCOMING_MPS or -local.z / (toward + car.speed_mps) > DODGE_TIME_S:
		return

	driver.swerve(AIDriver.SWERVE_M if local.x <= 0.0 else -AIDriver.SWERVE_M)


func _speed_along(node: RigidBody3D, ahead: Vector3) -> float:
	var other := node as AICar
	if other != null and other.on_rails:
		return -other.global_basis.z.dot(ahead) * other.speed_mps

	return node.linear_velocity.dot(ahead)


func _go_round(driver: AIDriver, obstacle: RigidBody3D, gap_m: float) -> void:
	if not is_instance_valid(obstacle) or obstacle.linear_velocity.length() > STILL_MPS:
		return

	var car: AICar = driver.car
	var other := obstacle as AICar
	if other != null and (not other.stopped_hard or absf(other.speed_mps) > STILL_MPS):
		return

	if _is_queued(driver, obstacle):
		return

	var length: float = other.model.size.z if other != null else car.model.size.z
	var reach: float = gap_m + length + ROUND_BEYOND_M
	var sits: float = (car.global_transform.affine_inverse() * obstacle.global_position).x

	for aside: float in ROUND_ASIDES_M:
		if absf(sits) > ROUND_ITS_SIDE_M and signf(sits) == signf(aside):
			continue

		driver.steady = true
		var clear: Array = _look(driver, ROUND_LOOK_M, aside)
		var open: bool = (
			clear[0] >= reach and (clear[1] >= -1.0 or clear[0] >= ROUND_ONCOMING_M)
			and _is_drivable(driver, aside, reach)
		)
		driver.steady = false
		if not open:
			continue

		var needed: float = ROUND_ROOM_M + absf(aside) * ROUND_ROOM_PER_M
		if gap_m < needed and not car.on_rails:
			if _is_free_behind(driver, needed - gap_m + 1.0):
				driver.back_off(needed - gap_m + 0.7)
		else:
			driver.go_round(obstacle, aside)

		return


func _watch_round(driver: AIDriver) -> void:
	if not is_instance_valid(driver.skirting):
		if _can_merge(driver):
			driver.end_pass()

		return

	var car: AICar = driver.car
	var way: Vector3 = driver.direction_ahead(0.0)
	var past: float = (car.global_position - driver.skirting.global_position).dot(way)
	var left: bool = _speed_along(driver.skirting, way) > MOVED_OFF_MPS

	if (past > ROUND_PAST_M or left) and _can_merge(driver):
		driver.end_pass()
	elif driver.blocked_s > ROUND_STUCK_S:
		driver.blocked_s = 0.0

		if past < 0.0 and _is_free_behind(driver, ROUND_BACK_M):
			driver.end_pass()
			driver.back_off(ROUND_BACK_M)
		elif _can_merge(driver):
			driver.end_pass()


func _is_queued(driver: AIDriver, obstacle: RigidBody3D) -> bool:
	var way: Vector3 = -driver.car.global_basis.z

	for other in drivers:
		var car: AICar = other.car
		if car == obstacle or car == driver.car or car.stopped_hard or car.speed_mps > STILL_MPS:
			continue

		var to: Vector3 = car.global_position - obstacle.global_position
		var along: float = to.dot(way)
		if (
			along > 0.0 and along < QUEUE_AHEAD_M and (to - way * along).length() < MERGE_HALF_M
			and (-car.global_basis.z).dot(way) > 0.7
		):
			return true

	return false


func _is_free_behind(driver: AIDriver, length_m: float) -> bool:
	var car: AICar = driver.car
	var into: Transform3D = car.global_transform.affine_inverse()
	var reach: float = car.model.size.z + length_m

	var near: Array = []
	for other in drivers:
		if other != driver:
			near.append(other.car)

	if is_instance_valid(player):
		near.append(player)

	for node: RigidBody3D in near:
		var at: Vector3 = into * node.global_position
		if at.z > 1.0 and at.z < reach and absf(at.x) < LANE_HALF_M:
			return false

	return true


func _is_drivable(driver: AIDriver, aside: float, reach_m: float) -> bool:
	var half: float = driver.car.model.size.x * 0.5
	var last: Vector3 = Vector3.INF
	var ahead: float = PROBE_STEP_M

	while ahead <= reach_m:
		var found: Array = driver.where(ahead)
		var lane: RoadMap.Lane = found[0]
		var side: Vector3 = lane.direction_at(found[1]).cross(Vector3.UP)
		var road: Vector3 = lane.point_at(found[1])
		var middle: Vector3 = road + side * aside * minf(ahead / PROBE_SWING_M, 1.0)

		for edge: float in [-half, half]:
			var at: Vector3 = middle + side * edge
			var ground: Dictionary = _probed(
				at + Vector3.UP * PROBE_UP_M,
				at + Vector3.DOWN * PROBE_DOWN_M,
			)
			if ground.is_empty():
				return false

			if not ground["collider"] is RigidBody3D and (
				(ground["normal"] as Vector3).y < PROBE_FLAT
				or absf((ground["position"] as Vector3).y - road.y) > PROBE_LEVEL_M
			):
				return false

		var outer: Vector3 = (
			middle + side * signf(aside) * (half + PROBE_SPARE_M) + Vector3.UP * PROBE_WALL_M
		)
		if _is_walled(road + Vector3.UP * PROBE_WALL_M, outer):
			return false

		if last != Vector3.INF and _is_walled(last, outer):
			return false

		last = outer
		ahead += PROBE_STEP_M

	return true


func _is_walled(from: Vector3, to: Vector3) -> bool:
	var hit: Dictionary = _probed(from, to)

	return not hit.is_empty() and not hit["collider"] is RigidBody3D


func _probed(from: Vector3, to: Vector3) -> Dictionary:
	_probe.collision_mask = 1
	_probe.from = from
	_probe.to = to

	return get_world_3d().direct_space_state.intersect_ray(_probe)


func _breaks_circle(driver: AIDriver) -> bool:
	var by: Dictionary = { }
	for other in drivers:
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


func _waits_at_line(who: AICar) -> bool:
	if who.speed_mps > 0.4:
		return false

	for claim_driver: AIDriver in _claims:
		if claim_driver.car == who:
			for claim: Claim in _claims[claim_driver]:
				if not claim.granted:
					return true

	return false


func _blocks(who: AICar, whom: AICar) -> bool:
	for driver in drivers:
		if driver.car == who:
			return driver.blocker == whom

	return false


func _look(driver: AIDriver, sight: float, aside: float) -> Array:
	var car: AICar = driver.car
	var origin: Vector3 = car.global_position
	var near: Array = []

	var forward_way: Vector3 = -car.global_basis.z
	var far_sq: float = (sight + 8.0) * (sight + 8.0)

	for other_driver in drivers:
		var other: AICar = other_driver.car
		var to: Vector3 = other.global_position - origin
		if other != car and to.length_squared() < far_sq and to.dot(forward_way) > -LOOK_BEHIND_M:
			near.append(other)

	if is_instance_valid(player) and origin.distance_squared_to(player.global_position) < far_sq:
		near.append(player)

	if near.is_empty():
		return [INF, 0.0, null, null]

	var points: PackedVector3Array = PackedVector3Array()
	var headings: PackedVector3Array = PackedVector3Array()
	var kept: float = driver.passing_to
	var now: float = driver.passing
	driver.passing_to = aside
	if aside != kept:
		driver.passing = aside

	var ahead: float = 0.0
	while ahead <= sight:
		points.append(driver.point_ahead(ahead))
		headings.append(driver.direction_ahead(ahead))
		ahead += SIGHT_STEP_M

	driver.passing_to = kept
	driver.passing = now

	var best: float = INF
	var best_speed: float = 0.0
	var found: AICar = null
	var body: RigidBody3D = null
	var half: float = car.model.size.x * 0.5

	for node: RigidBody3D in near:
		var other := node as AICar
		var size: Vector3 = other.model.size if other != null else Vector3(1.8, 1.4, 4.4)
		var at: Vector3 = node.global_position
		var long: Vector3 = node.global_basis.z * size.z * 0.38

		for end: Vector3 in [at, at - long, at + long]:
			var closest: float = INF
			var index: int = -1

			for i in range(1, points.size(), 2):
				var x: float = points[i].x - end.x
				var z: float = points[i].z - end.z
				var off: float = x * x + z * z
				if off < closest and absf(points[i].y - end.y) < DECK_M:
					closest = off
					index = i

			if index < 0 or closest > CORRIDOR_REACH_SQ:
				continue

			for i: int in [index - 1, index + 1]:
				if i < 1 or i >= points.size():
					continue

				var x: float = points[i].x - end.x
				var z: float = points[i].z - end.z
				var off: float = x * x + z * z
				if off < closest:
					closest = off
					index = i

			var from: Vector3 = points[index - 1]
			var along: Vector3 = (points[index] - from).normalized()
			var offset: Vector3 = end - from
			var forward: float = offset.dot(along)
			var sideways: float = Vector2(
				offset.x - along.x * forward,
				offset.z - along.z * forward,
			).length()

			if sideways > half + size.x * 0.5 + LANE_SPARE_M:
				continue

			var distance: float = (index - 1) * SIGHT_STEP_M + forward
			if distance < car.model.size.z * 0.35:
				continue

			var gap: float = maxf(distance - car.model.size.z * 0.5 - size.z * 0.12, 0.05)
			if gap < best:
				best = gap
				best_speed = _speed_along(node, headings[index])
				found = other
				body = node

	return [best, best_speed, found, body]


func _junction(driver: AIDriver, delta: float) -> float:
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
	claim.since = _tick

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

	for driver in drivers:
		if driver == claim.driver or driver.car.speed_mps > 1.0:
			continue

		if driver.route[0] == exit and driver.s < EXIT_ROOM_M:
			return true

	return false


func _drop_claims(driver: AIDriver) -> void:
	for claim: Claim in _claims.get(driver, []):
		_on_lane[claim.lane.junction].erase(claim)

	_claims.erase(driver)

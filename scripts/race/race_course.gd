class_name RaceCourse
extends Node3D

signal timed(lap: int, laps: int, time: float)
signal ended
signal marked(finish: RaceGate, checkpoint: RaceGate)

enum State { ROAM, COUNTDOWN, RACING, FINISHED }

const TRACKS_DIR: String = "res://resources/tracks"

const SPACING_M: float = 200.0
const LEAST_GATES: int = 3

const SETTLE_FRAMES: int = 10

const RAY_UP_M: float = 1.5
const RAY_DOWN_M: float = 3.0
const RAY_TRIES: int = 4

const CROSS_SPARE_M: float = 3.0
const CROSS_RISE_M: float = 5.0
const CROSS_STEP_M: float = 10.0

const PROMPT_BEHIND_M: float = 30.0
const PROMPT_AHEAD_M: float = 8.0
const PROMPT_MAX_MPS: float = 2.0

const GRID_BACK_M: float = 8.0
const GRID_ASIDE_SHARE: float = 0.25

const COUNT_FROM: int = 3
const LEAD_IN_S: float = 0.6

var _car: Vehicle
var _menu: RaceMenu
var _traffic: Traffic

var _gates: Array[RaceGate] = []
var _next: int = 0
var _past: float = 0.0

var _grid: Vector3 = Vector3.ZERO
var _grid_facing: Vector3 = Vector3.FORWARD

var _state: State = State.ROAM
var _staging: bool = false
var _count_s: float = 0.0

var _laps: int = 1
var _lap: int = 1
var _time: float = 0.0

var _roam_cars: int = -1


func _init() -> void:
	top_level = true


func _ready() -> void:
	_car = get_parent() as Vehicle
	_car.visibility_changed.connect(_on_car_visibility_changed)

	set_physics_process(false)
	set_process_unhandled_input(false)

	_load.call_deferred()


func _physics_process(delta: float) -> void:
	if _staging:
		_staging = false
		_stage()

	match _state:
		State.ROAM:
			_menu.prompt("Race" if _at_start() else "")

			return

		State.COUNTDOWN:
			_count_down(delta)

		State.RACING:
			_race(delta)

	timed.emit(_lap, _laps, _time)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("race_menu"):
		return

	if _state != State.ROAM:
		_menu.open_pause("FINISHED" if _state == State.FINISHED else "PAUSED")
	elif _at_start():
		_menu.open_setup(_traffic_available())
	else:
		return

	get_viewport().set_input_as_handled()


func _load() -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return

	var file: String = "%s/%s.tres" % [TRACKS_DIR, scene.scene_file_path.get_file().get_basename()]
	if not ResourceLoader.exists(file):
		return

	var track := load(file) as TrackPath
	if track == null or track.points.size() < 3:
		return

	for i in SETTLE_FRAMES:
		await get_tree().physics_frame

	if not _car.visible:
		return

	_build(track)
	marked.emit(_gates[0], null)

	_traffic = get_tree().get_first_node_in_group("traffic") as Traffic

	_menu = RaceMenu.new()
	_menu.chosen.connect(_on_menu_chosen)
	add_child(_menu)

	set_physics_process(true)
	set_process_unhandled_input(true)


func _build(track: TrackPath) -> void:
	var points: PackedVector3Array = track.points
	var size: int = points.size()

	var run := PackedFloat32Array([0.0])
	for i in range(1, size):
		run.append(run[-1] + points[i - 1].distance_to(points[i]))

	var length: float = run[-1] + points[-1].distance_to(points[0])
	var count: int = maxi(roundi(length / SPACING_M), LEAST_GATES)

	for n in count:
		var index: int = mini(run.bsearch(length * n / count), size - 1)

		var gate := RaceGate.new()
		add_child(gate)
		gate.build(
			points[index],
			points[(index + 1) % size] - points[posmod(index - 1, size)],
			track.half_width,
			n == 0,
			_ground,
		)
		gate.hide_now()

		_gates.append(gate)

	_gates[0].show_gate(true)

	var back: int = mini(run.bsearch(length - GRID_BACK_M), size - 1)
	var along: Vector3 = points[(back + 1) % size] - points[posmod(back - 1, size)]

	_grid_facing = Vector3(along.x, 0.0, along.z).normalized()
	_grid = points[back] + _grid_facing.cross(Vector3.UP) * track.half_width * GRID_ASIDE_SHARE


func _on_menu_chosen(id: StringName) -> void:
	match id:
		&"start", &"restart":
			_staging = true

		&"quit":
			_leave()


func _on_car_visibility_changed() -> void:
	if _car.visible or _menu == null:
		return

	_leave()

	_menu.queue_free()
	_menu = null

	set_physics_process(false)
	set_process_unhandled_input(false)


func _at_start() -> bool:
	var line: RaceGate = _gates[0]
	var at: Vector3 = _car.global_position
	var past: float = line.distance_past(at)

	return (
		past > -PROMPT_BEHIND_M and past < PROMPT_AHEAD_M
		and line.spans(at, CROSS_SPARE_M) and absf(at.y - line.centre.y) < CROSS_RISE_M
		and _car.linear_velocity.length() < PROMPT_MAX_MPS
	)


func _stage() -> void:
	for gate in _gates.slice(1):
		gate.hide_now()

	_car.damage.reset()
	_place_on_grid()
	_set_traffic(_menu.traffic_on())

	_laps = _menu.laps()
	_lap = 1
	_time = 0.0

	_next = 1
	_gates[0].show_gate(true)
	_gates[_next].show_gate(true)
	_past = _gates[_next].distance_past(_car.global_position)
	marked.emit(_gates[0], _gates[_next])

	_car.held = true
	_count_s = COUNT_FROM + LEAD_IN_S
	_state = State.COUNTDOWN

	_menu.prompt("")
	_menu.flash("")


func _place_on_grid() -> void:
	var height: float = _ground(_grid).y - Garage.ground_height(_car) + Garage.DROP_M

	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_car.global_transform = Transform3D(
		Basis.looking_at(_grid_facing),
		Vector3(_grid.x, height, _grid.z),
	)
	_car.reset_physics_interpolation()

	for wheel in _car.wheels:
		wheel.angular_velocity_rad_s = 0.0

	_car.drivetrain_node.current_gear_index = 2
	_car.handbrake_latched = false

	var camera := get_tree().get_first_node_in_group("game_camera") as GameCamera
	if camera != null:
		camera.follow_car(_car)


func _count_down(delta: float) -> void:
	var before: int = ceili(_count_s)
	_count_s -= delta

	if _count_s <= 0.0:
		_car.held = false
		_state = State.RACING
		_menu.flash("GO")

		return

	var now: int = ceili(_count_s)
	if now != before and now <= COUNT_FROM:
		_menu.flash(str(now))


func _race(delta: float) -> void:
	_time += delta

	var gate: RaceGate = _gates[_next]
	var at: Vector3 = _car.global_position
	var past: float = gate.distance_past(at)

	var crossed: bool = _past < 0.0 and past >= 0.0 and past < CROSS_STEP_M
	var late: float = delta * past / (past - _past) if crossed else 0.0
	_past = past

	if crossed and gate.spans(at, CROSS_SPARE_M) and absf(at.y - gate.centre.y) < CROSS_RISE_M:
		_cross(late)


func _cross(late: float) -> void:
	if _next == 0:
		if _lap == _laps:
			_time -= late
			_state = State.FINISHED
			_menu.flash("FINISH")
			_menu.prompt("Menu")

			return

		_lap += 1

	_advance()


func _advance() -> void:
	if _next > 0:
		_gates[_next].show_gate(false)

	_next = (_next + 1) % _gates.size()
	_gates[_next].show_gate(true)
	_past = _gates[_next].distance_past(_car.global_position)
	marked.emit(_gates[0], _gates[_next] if _next > 0 else null)


func _leave() -> void:
	if _state == State.ROAM and not _staging:
		return

	_state = State.ROAM
	_staging = false
	_car.held = false

	for gate in _gates:
		if gate.visible:
			gate.show_gate(false)

	_gates[0].show_gate(true)
	_restore_traffic()

	_menu.flash("")
	marked.emit(_gates[0], null)
	ended.emit()


func _traffic_available() -> bool:
	return (
		_traffic != null and _traffic.map != null and not _traffic.map.roads.is_empty()
		and _traffic.car_count > 0
	)


func _set_traffic(on: bool) -> void:
	if _traffic == null:
		return

	if _roam_cars < 0:
		_roam_cars = _traffic.car_count

	_traffic.set_count(0)
	if on:
		_traffic.set_count(_roam_cars)


func _restore_traffic() -> void:
	if _traffic == null or _roam_cars < 0:
		return

	if _traffic.car_count != _roam_cars:
		_traffic.set_count(_roam_cars)

	_roam_cars = -1


func _ground(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(
		at + Vector3.UP * RAY_UP_M,
		at + Vector3.DOWN * RAY_DOWN_M,
	)

	var skip: Array[RID] = []
	for i in RAY_TRIES:
		query.exclude = skip

		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break

		if not hit.collider is RigidBody3D:
			return hit.position

		skip.append(hit.rid)

	return at

class_name RaceCourse
extends Node3D

signal timed(lap: int, laps: int, time: float, place: int, field: int)
signal ended

signal marked(finish: RaceGate, checkpoint: RaceGate)
signal fielded(rivals: Array[RaceDriver])

enum State { ROAM, COUNTDOWN, RACING, FINISHED }

const SPACING_M: float = 200.0
const LEAST_GATES: int = 3

const SETTLE_FRAMES: int = 10

const RAY_UP_M: float = 1.5
const RAY_DOWN_M: float = 3.0
const RAY_TRIES: int = 4

const CROSS_STEP_M: float = 10.0

const PROMPT_BEHIND_M: float = 30.0
const PROMPT_AHEAD_M: float = 8.0
const PROMPT_MAX_MPS: float = 2.0

const GRID_BACK_M: float = 8.0
const GRID_ROW_M: float = 5.5
const GRID_ASIDE_SHARE: float = 0.3

const COUNT_FROM: int = 3
const LEAD_IN_S: float = 0.6

const RESULTS_WAIT_S: float = 2.5

var _car: Vehicle
var _menu: RaceMenu
var _traffic: Traffic

var _line: RaceLine
var _racers: Array[RaceDriver] = []

var _along: float = 0.0
var _progress: float = 0.0
var _final_place: int = 1

var _gates: Array[RaceGate] = []
var _next: int = 0
var _past: float = 0.0

var _state: State = State.ROAM
var _staging: bool = false
var _count_s: float = 0.0

var _laps: int = 1
var _lap: int = 1
var _time: float = 0.0

var _lap_from_s: float = 0.0
var _best_lap_s: float = INF

var _after_s: float = 0.0
var _results_due: bool = false

var _captured: bool = false


func _init() -> void:
	top_level = true


func _ready() -> void:
	_car = get_parent() as Vehicle
	_car.visibility_changed.connect(_on_car_visibility_changed)

	set_physics_process(false)
	set_process_unhandled_input(false)

	_load.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_captured = false


func _physics_process(delta: float) -> void:
	if OS.has_feature("web"):
		_watch_mouse()

	if _staging and _field_ready():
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

		State.FINISHED:
			_run_on(delta)

	timed.emit(_lap, _laps, _time, _place(), _racers.size() + 1)


func _exit_tree() -> void:
	if _line != null:
		_line.release()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_pause()
	elif not event.is_action_pressed("race_menu"):
		return
	elif _state == State.FINISHED:
		_show_results()
	elif _state != State.ROAM:
		_pause()
	elif _at_start():
		_menu.open_setup(_traffic != null)
	else:
		return

	get_viewport().set_input_as_handled()


func cover_hud(covered: bool) -> void:
	if _menu != null:
		_menu.cover_hud(covered)


func _load() -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return

	var track: TrackPath = TrackPath.of_scene(scene)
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

	_line = RaceLine.new(track, _grip_at)


func _on_menu_chosen(id: StringName) -> void:
	match id:
		&"start", &"restart":
			_staging = true

		&"quit", &"roam":
			_leave()

		&"menu":
			MainMenu.return_to(get_tree())


func _pause() -> void:
	_menu.open_pause(_state != State.ROAM)


func _watch_mouse() -> void:
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var lost: bool = _captured and not captured
	_captured = captured

	if lost and not _car.has_node(^"Loading"):
		_pause()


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
		_field_ready() and past > -PROMPT_BEHIND_M and past < PROMPT_AHEAD_M
		and line.on_line(at) and _car.linear_velocity.length() < PROMPT_MAX_MPS
	)


func _stage() -> void:
	for gate in _gates.slice(1):
		gate.hide_now()

	_car.damage.reset()
	_hold_traffic(true)
	_set_field(_menu.opponents(), _menu.difficulty())
	fielded.emit(_racers)
	_place_on_grid(_racers.size())

	_laps = _menu.laps()
	_lap = 1
	_time = 0.0
	_lap_from_s = 0.0
	_best_lap_s = INF

	_next = 1
	_gates[0].show_gate(true)
	_gates[_next].show_gate(true)
	_past = _gates[_next].distance_past(_car.global_position)
	marked.emit(_gates[0], _gates[_next])

	_along = _line.along_any(_car.global_position)
	_progress = _line.gap(0.0, _along)

	_car.held = true
	_count_s = COUNT_FROM + LEAD_IN_S
	_state = State.COUNTDOWN

	_menu.prompt("")
	_menu.flash("")


func _set_field(count: int, level: int) -> void:
	_racers.clear()

	if _traffic == null:
		return

	_traffic.clear_racers()

	for i in count:
		var slot: Array = _slot(i)
		var racer: RaceDriver = _traffic.add_racer(
			_line,
			_ground(slot[0]),
			slot[1],
			level,
			RaceDifficulty.skill(level),
		)

		if racer != null:
			_racers.append(racer)


func _slot(index: int) -> Array:
	var side: float = 1.0 if index % 2 == 0 else -1.0

	return _line.slot(GRID_BACK_M + index * GRID_ROW_M, side * GRID_ASIDE_SHARE * _line.half_width)


func _place_on_grid(index: int) -> void:
	var slot: Array = _slot(index)
	var spot: Vector3 = slot[0]
	var height: float = _ground(spot).y - Garage.ground_height(_car) + Garage.DROP_M

	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_car.global_transform = Transform3D(Basis.looking_at(slot[1]), Vector3(spot.x, height, spot.z))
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

		for racer in _racers:
			racer.go()

		return

	var now: int = ceili(_count_s)
	if now != before and now <= COUNT_FROM:
		_menu.flash(str(now))


func _race(delta: float) -> void:
	_time += delta
	_track_field(_time)

	var gate: RaceGate = _gates[_next]
	var at: Vector3 = _car.global_position
	var past: float = gate.distance_past(at)

	var crossed: bool = _past < 0.0 and past >= 0.0 and past < CROSS_STEP_M
	var late: float = delta * past / (past - _past) if crossed else 0.0
	_past = past

	if crossed and gate.on_line(at):
		_cross(late)


func _cross(late: float) -> void:
	if _next == 0:
		var crossed_s: float = _time - late
		_best_lap_s = minf(_best_lap_s, crossed_s - _lap_from_s)
		_lap_from_s = crossed_s

		if _lap == _laps:
			_finish(crossed_s)

			return

		_lap += 1

	_advance()


func _finish(at_s: float) -> void:
	_time = at_s
	_state = State.FINISHED
	_after_s = 0.0
	_results_due = true

	var ahead := func(racer: RaceDriver) -> bool:
		return racer.finished and racer.finish_s <= at_s
	_final_place = 1 + _racers.filter(ahead).size()

	_menu.flash(_ordinal(_final_place) if not _racers.is_empty() else "FINISH")
	_menu.prompt("Results")


func _run_on(delta: float) -> void:
	_after_s += delta
	_track_field(_time + _after_s)

	if _results_due and _after_s >= RESULTS_WAIT_S:
		_show_results()


func _show_results() -> void:
	_results_due = false

	var times: Array[PackedStringArray] = [PackedStringArray(["Time", _clock(_time)])]
	if _laps > 1:
		times.append(PackedStringArray(["Best lap", _clock(_best_lap_s)]))

	var order: Array[RaceDriver] = _racers.duplicate()
	order.sort_custom(_came_before)

	var standings: Array[PackedStringArray] = []
	for racer in order:
		var made: String = racer.car.model.spec.car_name.get_slice(" (", 0)
		var result: String = _clock(racer.finish_s)
		if not racer.finished:
			result = "%d m to go" % ceili(_laps * _line.length - racer.progress)

		standings.append(PackedStringArray([made, result]))

	var title: String = "Finished"
	if not _racers.is_empty():
		title = "%s place" % _ordinal(_final_place).to_lower()
		standings.insert(_final_place - 1, PackedStringArray(["You", _clock(_time)]))

	_menu.open_results(title, times, standings, _final_place - 1)


func _came_before(a: RaceDriver, b: RaceDriver) -> bool:
	if a.finished != b.finished:
		return a.finished

	return a.finish_s < b.finish_s if a.finished else a.progress > b.progress


func _clock(seconds: float) -> String:
	var time_ms: int = int(seconds * 1000.0)

	return "%s.%03d" % [HudStyle.clock(time_ms), time_ms % 1000]


func _track_field(clock_s: float) -> void:
	var now: float = _line.along(_car.global_position, _along)
	_progress += _line.gap(_along, now)
	_along = now

	var goal: float = _laps * _line.length
	for racer in _racers:
		if not racer.finished and racer.progress >= goal:
			racer.finished = true
			racer.finish_s = clock_s - (racer.progress - goal) / maxf(racer.car.speed_mps, 1.0)


func _place() -> int:
	return _final_place if _state == State.FINISHED else _rank()


func _rank() -> int:
	var rank: int = 1

	for racer in _racers:
		if racer.finished or racer.progress > _progress:
			rank += 1

	return rank


func _ordinal(place: int) -> String:
	match place:
		1:
			return "1ST"
		2:
			return "2ND"
		3:
			return "3RD"

	return "%dTH" % place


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

	if _traffic != null:
		_traffic.clear_racers()

	_racers.clear()
	_hold_traffic(false)

	_menu.flash("")
	marked.emit(_gates[0], null)
	ended.emit()


func _field_ready() -> bool:
	return _traffic == null or _traffic.can_race()


func _hold_traffic(on: bool) -> void:
	if _traffic != null:
		_traffic.suspend(on)


func _ground(at: Vector3) -> Vector3:
	return _hit(at).get("position", at)


func _grip_at(at: Vector3) -> float:
	var hit: Dictionary = _hit(at)

	return SurfaceType.of_body(hit["collider_id"]).grip if not hit.is_empty() else 1.0


func _hit(at: Vector3) -> Dictionary:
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
			return hit

		skip.append(hit.rid)

	return { }

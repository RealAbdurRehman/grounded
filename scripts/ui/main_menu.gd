class_name MainMenu
extends RaceMenu

const MAPS: Array[StringName] = [&"world", &"highway", &"canyon", &"wetlands"]

const NAMES: Dictionary = {
	&"start": "Start game",
	&"world": "Valley",
	&"highway": "Highway",
	&"canyon": "Canyon",
	&"wetlands": "Wetlands",
	&"title": "Back",
	&"random": "Random car",
}

const SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"
const MAP_PATH: String = "res://scenes/world/%s.tscn"
const PICTURE_PATH: String = "res://assets/menu/%s.jpg"

const MAIN_TITLE_SHARE: float = 0.075
const PICTURE_SHADE: float = 0.12

const DRAW_FIRST_FRAMES: int = 2
const READING_SHARE: float = 0.2

const CAR_COLUMN_SHARE: float = 0.37
const REFIT_S: float = 0.18

const MAP_TRAFFIC: Dictionary = { &"world": 3, &"highway": 18, &"canyon": 0 }
const TRAFFIC_COUNTS: Array[int] = [0, 3, 6, 12, 18, 24, 32]

const DRIVERS: Array[String] = ["Calm", "Mixed", "Wild"]
const DRIVER_SHARES: Array[Array] = [[40, 60, 0, 0, 0, 0], [], [0, 0, 30, 40, 0, 30]]
const SHARE_NAMES: Array[StringName] = [
	&"careful_share",
	&"calm_share",
	&"hurried_share",
	&"reckless_share",
	&"distracted_share",
	&"racer_share",
]

const SETTLE_S: float = 0.12
const LIGHTS_UP_S: float = 0.35

const DIMMED: float = 0.14
const DARK_AT_FIRST: float = 0.15

static var _last_car: String = ""

static var _traffic_picks: Dictionary = { }
static var _drivers_at: int = 1

var _pictures: Dictionary = { }
var _shown_picture: StringName = &"title"

var _map_path: String = ""
var _car_path: String = ""

var _showroom: CarShowroom
var _car_names: Dictionary = { }

var _tune: TunePage
var _tune_path: String = ""
var _refit_s: float = 0.0

var _car_shown: String = ""
var _figures: Dictionary = { }

var _wanted: String = ""
var _rest_s: float = 0.0
var _lights: float = 0.0

var _wait_frames: int = 0
var _read_share: float = 0.0

var _loading_font: FontVariation = HudStyle.slanted(2)


func _ready() -> void:
	for id: StringName in [&"title"] + MAPS:
		_pictures[id] = load(PICTURE_PATH % id)

	chosen.connect(_on_chosen)
	_open_title()


func _process(delta: float) -> void:
	super(delta)

	if _car_path.is_empty():
		if _tune != null:
			_keep_tuning(delta)
		elif _on_cars():
			_show_picked(delta)

		return

	if _wait_frames > 0:
		_wait_frames -= 1
		if _wait_frames == 0:
			ResourceLoader.load_threaded_request(_map_path)
			ResourceLoader.load_threaded_request(_car_path)

		return

	var progress: Array = []
	var map: int = ResourceLoader.load_threaded_get_status(_map_path, progress)
	var car: int = ResourceLoader.load_threaded_get_status(_car_path)

	_read_share = progress[0]
	_canvas.queue_redraw()

	if (
		map != ResourceLoader.THREAD_LOAD_IN_PROGRESS
		and car != ResourceLoader.THREAD_LOAD_IN_PROGRESS
	):
		_enter_map()


static func return_to(tree: SceneTree) -> void:
	var world: Node = tree.current_scene
	var menu: Node = (load(SCENE_PATH) as PackedScene).instantiate()

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tree.root.add_child(menu)
	tree.current_scene = menu
	world.queue_free()


func _open_title() -> void:
	_title_share = MAIN_TITLE_SHARE
	_column_share = COLUMN_SHARE
	var rows: Array[StringName] = [&"start", &"settings", &"controls"]
	_add_exit(rows)
	_open(ProjectSettings.get_setting("application/config/name"), rows, 0)


func _open_maps() -> void:
	var rows: Array[StringName] = MAPS.duplicate()
	rows.append(&"title")

	_title_share = TITLE_CAP_SHARE
	_column_share = COLUMN_SHARE
	_leave_showroom()
	_open("Select map", rows, maxi(rows.find(_map_id()), 0))


func _open_setup() -> void:
	_shown_picture = _map_id()
	_column_share = COLUMN_SHARE

	_leave_showroom()
	_open("Free roam", [&"traffic", &"drivers", &"start", &"back"], 2)


func _open_cars() -> void:
	var rows: Array[StringName] = []
	for path in Garage.CARS:
		rows.append(StringName(path))
		_car_names[StringName(path)] = _car_name(path)

	rows.append_array([&"random", &"back"])

	if _showroom == null:
		_showroom = CarShowroom.new()
		add_child(_showroom)

		_car_shown = ""
		_figures = { }

	_column_share = CAR_COLUMN_SHARE
	_open("Select car", rows, maxi(rows.find(StringName(_last_car)), 0))


func _open_tune(path: String) -> void:
	if _car_shown != path:
		_car_shown = path
		_wanted = path
		_figures = _showroom.show_car(path)

	_lights = 1.0
	_last_car = path

	_tune_path = path
	_tune = TunePage.new(CarSetup.of(path))
	_refit_s = 0.0

	_showroom.frame(true)
	_open("Tune", _tune.rows(), 1)


func _close_tune() -> void:
	if _refit_s > 0.0:
		_figures = _showroom.refit(_tune_path)

	_tune = null
	_showroom.frame(false)
	_open_cars()


func _keep_tuning(delta: float) -> void:
	if _refit_s <= 0.0:
		return

	_refit_s -= delta
	if _refit_s <= 0.0:
		_figures = _showroom.refit(_tune_path)
		_canvas.queue_redraw()


func _tuned() -> void:
	_tune.setup.save()
	_tune.refresh()

	var id: StringName = _rows[_picked]
	_rows = _tune.rows()
	_picked = maxi(_rows.find(id), 0)

	_row_rects.resize(mini(_row_rects.size(), _rows.size()))
	_zone_rects.resize(mini(_zone_rects.size(), _rows.size()))

	_refit_s = REFIT_S
	_canvas.queue_redraw()


func _step_tab(by: int) -> void:
	var on_tabs: bool = _rows[_picked] == TunePage.TABS_ROW

	_tune.open_tab(_tune.tab + by)
	_rows = _tune.rows()
	_pick(0 if on_tabs else 1)


func _press() -> void:
	if _tune == null:
		super()

		return

	var id: StringName = _rows[_picked]
	var setup: CarSetup = _tune.setup

	match id:
		TunePage.TABS_ROW:
			_step_tab(1)

		&"drive":
			_tune = null
			close()
			_drive(_tune_path)

		&"reset":
			setup.reset_all()
			_tuned()

		&"back":
			_close_tune()

		_:
			if setup.is_choice(id):
				_change(1)
			elif setup.changed(id):
				setup.reset(id)
				_tuned()


func _click(at: int, point: Vector2) -> void:
	if _tune == null:
		super(at, point)

		return

	_pick(at)

	var id: StringName = _rows[at]
	if id == TunePage.TABS_ROW:
		for i in _tune.tab_rects.size():
			if _tune.tab_rects[i].has_point(point):
				_step_tab(i - _tune.tab)

		return

	if TunePage.ACTIONS.has(id):
		_press()

		return

	var zone: Rect2 = _zone_rects[at]
	if not zone.has_point(point) or not _tune.setup.usable(id):
		return

	if _tune.setup.is_choice(id):
		_change(1 if point.x > zone.get_center().x else -1)
	else:
		_drag = at
		_slide(point.x)


func _slide(x: float) -> void:
	if _tune == null:
		super(x)

		return

	var id: StringName = _rows[_drag]
	var to: float = _tune.share_at(_zone_rects[_drag], _canvas.size.y, x)
	if is_equal_approx(to, _tune.setup.share(id, _tune.setup.value(id))):
		return

	_tune.setup.set_share(id, to)
	_tuned()


func _unhandled_input(event: InputEvent) -> void:
	if _tune != null and is_open():
		var by: int = 0
		if event.is_action_pressed("gear_down"):
			by = -1
		elif event.is_action_pressed("gear_up"):
			by = 1

		if by != 0:
			_step_tab(by)
			get_viewport().set_input_as_handled()

			return

	super(event)


func _leave_showroom() -> void:
	if _showroom != null:
		_showroom.queue_free()
		_showroom = null


func _on_cars() -> bool:
	return _showroom != null


func _map_id() -> StringName:
	return StringName(_map_path.get_file().get_basename())


func _traffic_at() -> int:
	var map: StringName = _map_id()

	return _traffic_picks.get(map, TRAFFIC_COUNTS.find(MAP_TRAFFIC[map]))


func _set_up_traffic(world: Node) -> void:
	if not MAP_TRAFFIC.has(_map_id()):
		return

	var traffic := world.get_node(^"Traffic") as Traffic
	traffic.car_count = TRAFFIC_COUNTS[_traffic_at()]

	var shares: Array = DRIVER_SHARES[_drivers_at]
	for i in shares.size():
		traffic.set(SHARE_NAMES[i], shares[i])


func _usable(id: StringName) -> bool:
	return id == &"traffic" or TRAFFIC_COUNTS[_traffic_at()] > 0


func _value(id: StringName) -> int:
	return _traffic_at() if id == &"traffic" else _drivers_at


func _most(id: StringName) -> int:
	return (TRAFFIC_COUNTS.size() if id == &"traffic" else DRIVERS.size()) - 1


func _text(id: StringName) -> String:
	var count: int = TRAFFIC_COUNTS[_traffic_at()]
	if id == &"traffic":
		return str(count) if count > 0 else "None"

	return DRIVERS[_drivers_at] if count > 0 else "-"


func _change(step: int) -> void:
	var id: StringName = _rows[_picked]
	if _tune != null:
		_change_tune(id, step)

		return

	if not VALUE_ROWS.has(id):
		super(step)
		return

	if not _can_step(id, step):
		return

	if id == &"traffic":
		_traffic_picks[_map_id()] = _traffic_at() + step
	else:
		_drivers_at += step

	_canvas.queue_redraw()


func _change_tune(id: StringName, step: int) -> void:
	if id == TunePage.TABS_ROW:
		_step_tab(step)

		return

	if TunePage.ACTIONS.has(id):
		var at: int = TunePage.ACTIONS.find(id) + step
		if at >= 0 and at < TunePage.ACTIONS.size():
			_pick(_picked + step)

		return

	if not _tune.setup.usable(id):
		return

	var before: float = _tune.setup.value(id)
	_tune.setup.step(id, step)

	if not is_equal_approx(before, _tune.setup.value(id)):
		_tuned()


func _car_name(path: String) -> String:
	var car: Node = (load(path) as PackedScene).instantiate()
	var definition: CarDefinition = car.get_node(^"Body").get("definition")
	car.free()

	return definition.car_name.get_slice(" (", 0)


func _show_picked(delta: float) -> void:
	var id: StringName = _rows[_picked]
	if _car_names.has(id) and String(id) != _wanted:
		_wanted = String(id)
		_rest_s = 0.0 if _car_shown.is_empty() else SETTLE_S

	_rest_s -= delta
	if _wanted != _car_shown and _rest_s <= 0.0:
		_car_shown = _wanted
		_figures = _showroom.show_car(_car_shown)
		_lights = DARK_AT_FIRST

	var full: float = DIMMED if id == &"random" else 1.0
	if _lights != full:
		_lights = move_toward(_lights, full, delta / LIGHTS_UP_S)

	_canvas.queue_redraw()


func _drive(path: String) -> void:
	_last_car = path
	_car_path = path
	_wait_frames = DRAW_FIRST_FRAMES

	_leave_showroom()
	_canvas.queue_redraw()


func _on_chosen(id: StringName) -> void:
	match id:
		&"start":
			if _rows.has(&"traffic"):
				_open_cars()
			else:
				_open_maps()

		&"title":
			_open_title()

		&"random":
			_drive(Garage.CARS.pick_random())

		_:
			if _car_names.has(id):
				_open_tune(String(id))
			else:
				_map_path = MAP_PATH % id
				if MAP_TRAFFIC.has(id):
					_open_setup()
				else:
					_open_cars()


func _enter_map() -> void:
	set_process(false)

	var world: Node = (ResourceLoader.load_threaded_get(_map_path) as PackedScene).instantiate()
	var scene := ResourceLoader.load_threaded_get(_car_path) as PackedScene
	Garage.place_in(world, scene, CarSetup.of(_car_path).build())
	_set_up_traffic(world)

	LoadingScreen.head_share = READING_SHARE
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	queue_free()


func _cancel() -> void:
	if _tune != null:
		_close_tune()
	elif _sheet:
		super()
	elif _on_cars() and MAP_TRAFFIC.has(_map_id()):
		_open_setup()
	elif _on_cars() or _rows.has(&"traffic"):
		_open_maps()
	elif _rows.has(&"title"):
		_open_title()


func _label(id: StringName) -> String:
	if _car_names.has(id):
		return _car_names[id]

	if id == &"start" and _rows.has(&"traffic"):
		return "Choose car"

	return NAMES.get(id, LABELS.get(id, ""))


func _on_gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion

	if _on_cars() and motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT and _drag < 0:
		if _tune == null or motion.position.x > _canvas.size.y * TunePage.RIGHT_SHARE:
			_showroom.spin(motion.relative.x)
			return

	super(event)


func _draw_canvas() -> void:
	if not _car_path.is_empty():
		LoadingScreen.paint(_canvas, _loading_font, READING_SHARE * _read_share)

		return

	if _tune != null:
		_draw_tune()

		return

	if _on_cars():
		_draw_showroom()
		super()

		return

	if _picked < _rows.size():
		var id: StringName = &"title" if _rows[_picked] == &"start" else _rows[_picked]
		if _pictures.has(id):
			_shown_picture = id

	_draw_picture(_pictures[_shown_picture])
	super()


func _draw_tune() -> void:
	_row_rects.clear()
	_zone_rects.clear()

	_draw_stage()
	_tune.paint(
		_canvas,
		_slanted,
		_shine,
		_shade_side,
		_shade_spot,
		_rows[_picked],
		smoothstep(0.0, FADE_IN_S, _shown_s),
		_row_rects,
		_zone_rects,
	)


func _draw_stage() -> void:
	var view := Rect2(Vector2.ZERO, _canvas.size)

	_canvas.draw_rect(view, HudStyle.SHADE)
	_canvas.draw_texture_rect(
		_showroom.get_texture(),
		view,
		false,
		Color(_lights, _lights, _lights),
	)


func _draw_showroom() -> void:
	_draw_stage()

	if _figures.is_empty():
		return

	if _rows[_picked] == &"random":
		CarCard.paint(_canvas, _slanted, NAMES[&"random"], "", [], 1.0)
	else:
		CarCard.paint(
			_canvas,
			_slanted,
			_figures["name"],
			_figures["year"],
			_figures["stats"],
			smoothstep(DARK_AT_FIRST, 1.0, _lights),
		)


func _draw_picture(picture: Texture2D) -> void:
	var view: Vector2 = _canvas.size
	var size: Vector2 = picture.get_size()
	var fit: float = maxf(view.x / size.x, view.y / size.y)

	_canvas.draw_texture_rect(picture, Rect2((view - size * fit) * 0.5, size * fit), false)
	_canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(HudStyle.SHADE, PICTURE_SHADE))

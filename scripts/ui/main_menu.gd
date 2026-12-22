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
	&"maps": "Back",
}

const SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"
const MAP_PATH: String = "res://scenes/world/%s.tscn"
const PICTURE_PATH: String = "res://assets/menu/%s.jpg"

const MAIN_TITLE_SHARE: float = 0.075
const PICTURE_SHADE: float = 0.12

const DRAW_FIRST_FRAMES: int = 2
const READING_SHARE: float = 0.2

const CAR_COLUMN_SHARE: float = 0.37

const SETTLE_S: float = 0.12
const LIGHTS_UP_S: float = 0.35

const DIMMED: float = 0.14
const DARK_AT_FIRST: float = 0.15

static var _last_car: String = ""

var _pictures: Dictionary = { }
var _shown_picture: StringName = &"title"

var _map_path: String = ""
var _car_path: String = ""

var _showroom: CarShowroom
var _car_names: Dictionary = { }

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
		if _on_cars():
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
	_open("Select map", rows, maxi(rows.find(StringName(_map_path.get_file().get_basename())), 0))


func _open_cars() -> void:
	var rows: Array[StringName] = []
	for path in Garage.CARS:
		rows.append(StringName(path))
		_car_names[StringName(path)] = _car_name(path)

	rows.append_array([&"random", &"maps"])

	_showroom = CarShowroom.new()
	add_child(_showroom)

	_car_shown = ""
	_figures = { }

	_column_share = CAR_COLUMN_SHARE
	_open("Select car", rows, maxi(rows.find(StringName(_last_car)), 0))


func _leave_showroom() -> void:
	if _showroom != null:
		_showroom.queue_free()
		_showroom = null


func _on_cars() -> bool:
	return _showroom != null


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
		&"start", &"maps":
			_open_maps()

		&"title":
			_open_title()

		&"random":
			_drive(Garage.CARS.pick_random())

		_:
			if _car_names.has(id):
				_drive(String(id))
			else:
				_map_path = MAP_PATH % id
				_open_cars()


func _enter_map() -> void:
	set_process(false)

	var world: Node = (ResourceLoader.load_threaded_get(_map_path) as PackedScene).instantiate()
	Garage.place_in(world, ResourceLoader.load_threaded_get(_car_path) as PackedScene)

	LoadingScreen.head_share = READING_SHARE
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	queue_free()


func _cancel() -> void:
	if _sheet:
		super()
	elif _rows.has(&"maps"):
		_open_maps()
	elif _rows.has(&"title"):
		_open_title()


func _label(id: StringName) -> String:
	if _car_names.has(id):
		return _car_names[id]

	return NAMES.get(id, LABELS.get(id, ""))


func _on_gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion

	if _on_cars() and motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_showroom.spin(motion.relative.x)
		return

	super(event)


func _draw_canvas() -> void:
	if not _car_path.is_empty():
		LoadingScreen.paint(_canvas, _loading_font, READING_SHARE * _read_share)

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


func _draw_showroom() -> void:
	var view := Rect2(Vector2.ZERO, _canvas.size)

	_canvas.draw_rect(view, HudStyle.SHADE)
	_canvas.draw_texture_rect(
		_showroom.get_texture(),
		view,
		false,
		Color(_lights, _lights, _lights),
	)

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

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
}

const SCENE_PATH: String = "res://scenes/ui/main_menu.tscn"
const MAP_PATH: String = "res://scenes/world/%s.tscn"
const PICTURE_PATH: String = "res://assets/menu/%s.jpg"

const MAIN_TITLE_SHARE: float = 0.075
const PICTURE_SHADE: float = 0.12

const DRAW_FIRST_FRAMES: int = 2
const READING_SHARE: float = 0.2

var _pictures: Dictionary = { }
var _shown_picture: StringName = &"title"

var _map_path: String = ""
var _car_path: String = ""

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

	if _map_path.is_empty():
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
	_open(ProjectSettings.get_setting("application/config/name"), [&"start", &"controls"], 0)


func _open_maps() -> void:
	var rows: Array[StringName] = MAPS.duplicate()
	rows.append(&"title")

	_title_share = TITLE_CAP_SHARE
	_open("Select map", rows, 0)


func _on_chosen(id: StringName) -> void:
	match id:
		&"start":
			_open_maps()

		&"title":
			_open_title()

		_:
			_map_path = MAP_PATH % id
			_car_path = Garage.CARS.pick_random()
			_wait_frames = DRAW_FIRST_FRAMES
			_canvas.queue_redraw()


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
	elif _rows.has(&"title"):
		_open_title()


func _label(id: StringName) -> String:
	return NAMES.get(id, LABELS.get(id, ""))


func _draw_canvas() -> void:
	if not _map_path.is_empty():
		LoadingScreen.paint(_canvas, _loading_font, READING_SHARE * _read_share)

		return

	if _picked < _rows.size():
		var id: StringName = &"title" if _rows[_picked] == &"start" else _rows[_picked]
		if _pictures.has(id):
			_shown_picture = id

	_draw_picture(_pictures[_shown_picture])
	super()


func _draw_picture(picture: Texture2D) -> void:
	var view: Vector2 = _canvas.size
	var size: Vector2 = picture.get_size()
	var fit: float = maxf(view.x / size.x, view.y / size.y)

	_canvas.draw_texture_rect(picture, Rect2((view - size * fit) * 0.5, size * fit), false)
	_canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(HudStyle.SHADE, PICTURE_SHADE))

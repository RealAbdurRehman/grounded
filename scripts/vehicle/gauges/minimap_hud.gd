class_name MinimapHud
extends CanvasLayer

const SHADER: Shader = preload("res://shaders/vehicle/minimap.gdshader")
const TRACKS_DIR: String = "res://resources/tracks"

const HEIGHT_SHARE: float = 0.2
const WIDTH_PER_HEIGHT: float = 0.9

const MARGIN_PX: Vector2 = Vector2(18.0, 12.0)
const DRAW_LAYER: int = 5

const CAR_DOWN_SHARE: float = 0.7
const AHEAD_M: float = 300.0

const OPACITY: float = 0.6
const FADE_FROM: float = 0.45

const LINE_SHARE: float = 0.0038
const MINOR_WIDTH: float = 0.7
const DOT_SHARE: float = 0.0026

const LINE_COLOR: Color = Color(0.93, 0.94, 0.95)
const MINOR_COLOR: Color = Color(0.76, 0.78, 0.8)
const DOT_COLOR: Color = Color(0.95, 0.76, 0.26, 0.92)

const HEADING_RATE: float = 10.0
const SAMPLE_M: float = 5.0
const JOIN_M: float = 30.0
const MET_M: float = 2.0
const MERGE_REACH: float = 2.5
const MERGE_STEPS: int = 8
const BEND_SHARE: float = 0.55

var _car: Node3D

var _view: SubViewport
var _map: Node2D
var _screen: TextureRect
var _marker: Node2D

var _roads: Array[PackedVector2Array] = []
var _lanes: PackedInt32Array = PackedInt32Array()

var _car_px: Vector2 = Vector2.ZERO
var _scale: float = 1.0
var _line_px: float = 1.0
var _dot_px: float = 1.0
var _heading: float = 0.0


func _init() -> void:
	layer = DRAW_LAYER
	visible = false

	_view = SubViewport.new()
	_view.disable_3d = true
	_view.transparent_bg = true
	_view.gui_disable_input = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)

	_map = Node2D.new()
	_map.draw.connect(_draw_roads)
	_view.add_child(_map)

	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"opacity", OPACITY)
	material.set_shader_parameter(&"fade_from", FADE_FROM)

	_screen = TextureRect.new()
	_screen.texture = _view.get_texture()
	_screen.material = material
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)

	_marker = Node2D.new()
	_marker.draw.connect(_draw_marker)
	add_child(_marker)


func _ready() -> void:
	_car = get_parent() as Node3D
	_car.visibility_changed.connect(_on_car_visibility_changed)
	set_process(false)

	_load.call_deferred()


func _process(delta: float) -> void:
	_heading = lerp_angle(_heading, _car_heading(), 1.0 - exp(-HEADING_RATE * delta))
	_place()


func _on_car_visibility_changed() -> void:
	visible = not _roads.is_empty() and _car.visible


func _load() -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return

	_read_road_network(scene)
	if _roads.is_empty():
		_read_track(scene)

	if _roads.is_empty():
		return

	_heading = _car_heading()

	get_viewport().size_changed.connect(_fit)
	_fit()

	visible = _car.visible
	set_process(true)


func _read_road_network(scene: Node) -> void:
	var points: Array[RoadPoint] = []
	for node in scene.find_children("*", "Node3D", true, false):
		if node is RoadPoint:
			points.append(node)

	var links: Dictionary = { }
	for point in points:
		links[point] = []

		for path: NodePath in [point.prior_pt_init, point.next_pt_init]:
			var other := point.get_node_or_null(path) as RoadPoint
			if other != null:
				links[point].append(other)

	var ends: Array[RoadPoint] = points.filter(
		func(point: RoadPoint) -> bool:
			return links[point].size() == 1,
	)

	var walked: Dictionary = { }
	for start: RoadPoint in ends + points:
		for next: RoadPoint in links[start]:
			if walked.has(_segment_key(start, next)):
				continue

			var line := PackedVector2Array()
			var from: RoadPoint = start
			var to: RoadPoint = next

			while to != null and not walked.has(_segment_key(from, to)):
				walked[_segment_key(from, to)] = true
				_append_segment(line, from, to)

				var onward: RoadPoint = null
				for other: RoadPoint in links[to]:
					if other != from:
						onward = other

				from = to
				to = onward

			_roads.append(line)
			_lanes.append(start.traffic_dir.size())

	_join_loose_ends()


func _segment_key(a: RoadPoint, b: RoadPoint) -> Array:
	return [a, b] if a.get_instance_id() < b.get_instance_id() else [b, a]


func _append_segment(line: PackedVector2Array, a: RoadPoint, b: RoadPoint) -> void:
	var from: Vector3 = a.global_position
	var to: Vector3 = b.global_position

	var first: Vector3 = from + _handle(a, b)
	var second: Vector3 = to + _handle(b, a)

	var steps: int = maxi(ceili(from.distance_to(to) / SAMPLE_M), 2)
	for i in range(0 if line.is_empty() else 1, steps + 1):
		var at: Vector3 = from.bezier_interpolate(first, second, to, float(i) / steps)
		line.append(Vector2(at.x, at.z))


func _handle(point: RoadPoint, toward: RoadPoint) -> Vector3:
	var forward: bool = point.get_node_or_null(point.next_pt_init) == toward

	return point.global_basis.z * (point.next_mag if forward else -point.prior_mag)


func _join_loose_ends() -> void:
	var drawn: Array[PackedVector2Array] = _roads.duplicate()

	var narrowest_first: Array = range(drawn.size())
	narrowest_first.sort_custom(
		func(a: int, b: int) -> bool:
			return _lanes[a] < _lanes[b],
	)

	var met: PackedVector2Array = PackedVector2Array()
	for index: int in narrowest_first:
		var line: PackedVector2Array = drawn[index]
		if line[0].distance_to(line[-1]) < 1.0:
			continue

		for at_start: bool in [true, false]:
			var end: Vector2 = line[0] if at_start else line[-1]
			if Array(met).any(
				func(at: Vector2) -> bool:
					return at.distance_to(end) < MET_M,
			):
				continue

			var into: int = _nearest_road(drawn, index, end)
			if into < 0:
				continue

			var heading: Vector2 = (end - (line[1] if at_start else line[-2])).normalized()
			var gap: float = end.distance_to(_closest_on(drawn[into], end))

			var meet: Vector2 = _closest_on(drawn[into], end + heading * gap * MERGE_REACH)
			var bend: Vector2 = end + heading * maxf((meet - end).dot(heading), 0.0) * BEND_SHARE
			met.append(meet)

			for step in range(1, MERGE_STEPS + 1):
				var share: float = float(step) / MERGE_STEPS
				var point: Vector2 = end.lerp(bend, share).lerp(bend.lerp(meet, share), share)

				if at_start:
					_roads[index].insert(0, point)
				else:
					_roads[index].append(point)


func _nearest_road(drawn: Array[PackedVector2Array], skip: int, at: Vector2) -> int:
	var found: int = -1
	var nearest: float = JOIN_M

	for index in drawn.size():
		if index == skip:
			continue

		var away: float = at.distance_to(_closest_on(drawn[index], at))
		if away < nearest:
			nearest = away
			found = index

	return found


func _closest_on(line: PackedVector2Array, at: Vector2) -> Vector2:
	var best: Vector2 = line[0]

	for i in line.size() - 1:
		var on: Vector2 = Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])
		if at.distance_squared_to(on) < at.distance_squared_to(best):
			best = on

	return best


func _read_track(scene: Node) -> void:
	var file: String = "%s/%s.tres" % [TRACKS_DIR, scene.scene_file_path.get_file().get_basename()]
	if not ResourceLoader.exists(file):
		return

	var track := load(file) as TrackPath
	if track == null or track.points.size() < 2:
		return

	var line := PackedVector2Array()
	for point in track.points:
		line.append(Vector2(point.x, point.z))

	line.append(line[0])

	_roads.append(line)
	_lanes.append(1)


func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var pixel: float = get_viewport().get_screen_transform().get_scale().y

	var height: float = view.y * HEIGHT_SHARE
	var size := Vector2(height * WIDTH_PER_HEIGHT, height)
	var car_in_map := size * Vector2(0.5, CAR_DOWN_SHARE)

	_view.size = Vector2i((size * pixel).ceil())
	_screen.position = MARGIN_PX
	_screen.size = size

	_car_px = car_in_map * pixel
	_scale = height * CAR_DOWN_SHARE / AHEAD_M * pixel
	_line_px = view.y * LINE_SHARE * pixel
	_dot_px = view.y * DOT_SHARE

	_marker.position = MARGIN_PX + car_in_map
	_marker.queue_redraw()
	_map.queue_redraw()

	_place()


func _car_heading() -> float:
	var forward: Vector3 = -_car.global_basis.z
	var flat := Vector2(forward.x, forward.z)

	return flat.angle() if flat.length() > 0.3 else _heading


func _place() -> void:
	var turn: float = -PI / 2.0 - _heading
	var at := Vector2(_car.global_position.x, _car.global_position.z)

	_map.rotation = turn
	_map.position = _car_px - (at * _scale).rotated(turn)


func _draw_roads() -> void:
	var widest: int = 0
	for count in _lanes:
		widest = maxi(widest, count)

	for main: bool in [false, true]:
		for index in _roads.size():
			if (_lanes[index] == widest) != main:
				continue

			var line := PackedVector2Array()
			for point in _roads[index]:
				line.append(point * _scale)

			_map.draw_polyline(
				line,
				LINE_COLOR if main else MINOR_COLOR,
				_line_px if main else _line_px * MINOR_WIDTH,
				true,
			)


func _draw_marker() -> void:
	_marker.draw_circle(Vector2.ZERO, _dot_px, DOT_COLOR, true, -1.0, true)

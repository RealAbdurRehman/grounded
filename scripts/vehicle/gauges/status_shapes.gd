class_name StatusShapes
extends RefCounted

const MIDDLE_X: float = 256.0

const CORNER_STEPS: int = 5
const ARC_STEPS: int = 18
const ARC_POWER: float = 2.5

static var _cache: Array[Shape] = []
static var _bounds: Rect2 = Rect2()


class Shape extends RefCounted:
	var outline: PackedVector2Array = PackedVector2Array()
	var details: Array[PackedVector2Array] = []


static func all() -> Array[Shape]:
	if _cache.is_empty():
		_cache = _build()

	return _cache


static func bounds() -> Rect2:
	if _bounds.size == Vector2.ZERO:
		var first: bool = true

		for shape in all():
			for point in shape.outline:
				if first:
					_bounds = Rect2(point, Vector2.ZERO)
					first = false
				else:
					_bounds = _bounds.expand(point)

	return _bounds


static func _build() -> Array[Shape]:
	var shapes: Array[Shape] = []
	shapes.resize(CarStatus.Item.COUNT)

	var front_left: PackedVector2Array = _band(
		Vector2(248.0, 155.0),
		Vector2(174.0, 128.0),
		Vector2(149.0, 108.0),
		-1.0,
	)
	var rear_left: PackedVector2Array = _band(
		Vector2(248.0, 717.0),
		Vector2(174.0, 105.0),
		Vector2(149.0, 85.0),
		1.0,
	)

	_put(shapes, CarStatus.Item.BUMPER_FRONT_LEFT, front_left)
	_put(shapes, CarStatus.Item.BUMPER_FRONT_RIGHT, _mirrored(front_left))
	_put(shapes, CarStatus.Item.BUMPER_REAR_LEFT, rear_left)
	_put(shapes, CarStatus.Item.BUMPER_REAR_RIGHT, _mirrored(rear_left))

	var door: PackedVector2Array = _rounded(Rect2(73.0, 319.0, 18.0, 238.0), 3.0)
	_put(shapes, CarStatus.Item.DOOR_LEFT, door)
	_put(shapes, CarStatus.Item.DOOR_RIGHT, _mirrored(door))

	var mirror: PackedVector2Array = PackedVector2Array(
		[
			Vector2(75.0, 366.0),
			Vector2(62.0, 372.0),
			Vector2(48.0, 380.0),
			Vector2(37.0, 387.0),
			Vector2(31.0, 393.0),
			Vector2(32.0, 400.0),
			Vector2(41.0, 402.0),
			Vector2(57.0, 401.0),
			Vector2(75.0, 398.0),
		],
	)
	_put(shapes, CarStatus.Item.MIRROR_LEFT, mirror)
	_put(shapes, CarStatus.Item.MIRROR_RIGHT, _mirrored(mirror))

	_put(shapes, CarStatus.Item.RADIATOR, _rounded(Rect2(192.0, 58.0, 130.0, 43.0), 5.0))
	for i in range(7):
		var slot: Rect2 = Rect2(198.0 + 17.5 * i, 66.0, 11.0, 27.0)
		shapes[CarStatus.Item.RADIATOR].details.append(_closed(_rounded(slot, 3.0)))

	_put(shapes, CarStatus.Item.ENGINE, _engine())
	_put(shapes, CarStatus.Item.GEARBOX, _gearbox())
	_put(shapes, CarStatus.Item.DRIVESHAFT, _driveshaft())

	var front_wheel: PackedVector2Array = _rounded(Rect2(74.0, 165.0, 54.0, 142.0), 7.0)
	var rear_wheel: PackedVector2Array = _rounded(Rect2(74.0, 566.0, 54.0, 143.0), 7.0)

	_put(shapes, CarStatus.Item.WHEEL_FRONT_LEFT, front_wheel)
	_put(shapes, CarStatus.Item.WHEEL_FRONT_RIGHT, _mirrored(front_wheel))
	_put(shapes, CarStatus.Item.WHEEL_REAR_LEFT, rear_wheel)
	_put(shapes, CarStatus.Item.WHEEL_REAR_RIGHT, _mirrored(rear_wheel))

	var front_hub: PackedVector2Array = _hub(192.0)
	var rear_hub: PackedVector2Array = _hub(594.0)

	_put(shapes, CarStatus.Item.HUB_FRONT_LEFT, front_hub)
	_put(shapes, CarStatus.Item.HUB_FRONT_RIGHT, _mirrored(front_hub))
	_put(shapes, CarStatus.Item.HUB_REAR_LEFT, rear_hub)
	_put(shapes, CarStatus.Item.HUB_REAR_RIGHT, _mirrored(rear_hub))

	var front_axle: PackedVector2Array = _rounded(Rect2(157.0, 228.0, 77.0, 14.0), 6.0)
	var rear_axle: PackedVector2Array = _rounded(Rect2(157.0, 631.0, 77.0, 14.0), 6.0)

	_put(shapes, CarStatus.Item.AXLE_FRONT_LEFT, front_axle)
	_put(shapes, CarStatus.Item.AXLE_FRONT_RIGHT, _mirrored(front_axle))
	_put(shapes, CarStatus.Item.AXLE_REAR_LEFT, rear_axle)
	_put(shapes, CarStatus.Item.AXLE_REAR_RIGHT, _mirrored(rear_axle))

	return shapes


static func _put(shapes: Array[Shape], item: int, outline: PackedVector2Array) -> void:
	var shape := Shape.new()
	shape.outline = outline
	shapes[item] = shape


static func _mirrored(points: PackedVector2Array) -> PackedVector2Array:
	var flipped: PackedVector2Array = PackedVector2Array()

	for i in range(points.size() - 1, -1, -1):
		flipped.append(Vector2(2.0 * MIDDLE_X - points[i].x, points[i].y))

	return flipped


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var loop: PackedVector2Array = points.duplicate()
	loop.append(points[0])

	return loop


static func _rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()

	var centers: Array[Vector2] = [
		rect.end - Vector2(radius, radius),
		Vector2(rect.position.x + radius, rect.end.y - radius),
		rect.position + Vector2(radius, radius),
		Vector2(rect.end.x - radius, rect.position.y + radius),
	]

	for corner in range(4):
		for step in range(CORNER_STEPS + 1):
			var angle: float = deg_to_rad(90.0 * corner + 90.0 * step / CORNER_STEPS)
			points.append(centers[corner] + Vector2(cos(angle), sin(angle)) * radius)

	return points


static func _band(
	centre: Vector2,
	outer: Vector2,
	inner: Vector2,
	toward: float,
) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var curve: float = 2.0 / ARC_POWER

	for step in range(ARC_STEPS + 1):
		var angle: float = 0.5 * PI * step / ARC_STEPS
		points.append(
			centre
			+ Vector2(-outer.x * pow(sin(angle), curve), toward * outer.y * pow(cos(angle), curve)),
		)

	for step in range(ARC_STEPS, -1, -1):
		var angle: float = 0.5 * PI * step / ARC_STEPS
		points.append(
			centre
			+ Vector2(-inner.x * pow(sin(angle), curve), toward * inner.y * pow(cos(angle), curve)),
		)

	return points


static func _engine() -> PackedVector2Array:
	return PackedVector2Array(
		[
			Vector2(224.0, 112.0),
			Vector2(280.0, 112.0),
			Vector2(280.0, 124.0),
			Vector2(268.0, 124.0),
			Vector2(268.0, 142.0),
			Vector2(298.0, 142.0),
			Vector2(310.0, 150.0),
			Vector2(327.0, 150.0),
			Vector2(331.0, 154.0),
			Vector2(331.0, 192.0),
			Vector2(327.0, 196.0),
			Vector2(310.0, 196.0),
			Vector2(299.0, 208.0),
			Vector2(289.0, 212.0),
			Vector2(223.0, 212.0),
			Vector2(210.0, 206.0),
			Vector2(204.0, 198.0),
			Vector2(186.0, 196.0),
			Vector2(182.0, 192.0),
			Vector2(182.0, 154.0),
			Vector2(186.0, 150.0),
			Vector2(202.0, 150.0),
			Vector2(209.0, 142.0),
			Vector2(236.0, 142.0),
			Vector2(236.0, 124.0),
			Vector2(224.0, 124.0),
		],
	)


static func _gearbox() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()

	for step in range(13):
		var angle: float = PI + PI * step / 12.0
		points.append(Vector2(256.0, 233.0) + Vector2(cos(angle), sin(angle)) * 18.0)

	points.append(Vector2(273.0, 242.0))
	points.append(Vector2(266.0, 249.0))
	points.append(Vector2(266.0, 252.0))
	points.append(Vector2(246.0, 252.0))
	points.append(Vector2(246.0, 249.0))
	points.append(Vector2(239.0, 242.0))

	return points


static func _driveshaft() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array(
		[Vector2(247.0, 252.0), Vector2(265.0, 252.0), Vector2(265.0, 618.0), Vector2(272.0, 625.0)],
	)

	for step in range(13):
		var angle: float = PI * step / 12.0
		points.append(Vector2(256.0, 637.0) + Vector2(cos(angle), sin(angle)) * 17.0)

	points.append(Vector2(240.0, 625.0))
	points.append(Vector2(247.0, 618.0))

	return points


static func _hub(top: float) -> PackedVector2Array:
	return PackedVector2Array(
		[
			Vector2(142.0, top + 1.0),
			Vector2(151.0, top + 1.0),
			Vector2(151.0, top + 86.0),
			Vector2(142.0, top + 86.0),
			Vector2(142.0, top + 51.0),
			Vector2(134.0, top + 51.0),
			Vector2(134.0, top + 35.0),
			Vector2(142.0, top + 35.0),
		],
	)

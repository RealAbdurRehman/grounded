class_name RutStamp
extends RefCounted

const TILE_M: float = 1.6
const SAMPLES: int = 49
const STEP_M: float = TILE_M / (SAMPLES - 1)

const CHANNELS: int = 4

const OVERLAP_M: float = 0.035

const OPEN_FLOOR: float = 0.3

const SLOW_CELL_M: float = 0.14
const MEANDER_M: float = 0.08

const HEAP_SIDE_M: float = 0.1
const HEAP_GROWTH: float = 0.3

const NOISE_SIZE: int = 128
const NOISE_CELL_M: float = 0.045

static var _noise: PackedFloat32Array = PackedFloat32Array()

var style: RutStyle

var from: Vector2
var along: Vector2 = Vector2.UP
var length: float = 0.0

var half_m: float = 0.1
var cap_m: float = 0.0

var depth_from: float = 0.0
var depth_to: float = 0.0

var pattern_m: float = 0.0

var churn_from: float = 0.0
var churn_to: float = 0.0

var shove: float = 0.0

var mound_m: float = 0.0
var mound_radius_m: float = 0.0


func reach_m() -> float:
	if mound_m > 0.0:
		return maxf(mound_radius_m, half_m + HEAP_SIDE_M)

	var deepest: float = maxf(depth_from, depth_to)

	return half_m + _wall_m(deepest) * 0.5 + _ridge_m(deepest) * 1.5 + style.ragged_m + MEANDER_M


func area() -> Rect2:
	var spread: float = reach_m()
	var over: float = maxf(cap_m, OVERLAP_M)

	var first: Vector2 = from - along * over
	var last: Vector2 = from + along * (length + over)

	return Rect2(first, Vector2.ZERO).expand(last).grow(spread)


func press(data: PackedFloat32Array, origin: Vector2) -> PackedFloat32Array:
	var bounds: Rect2 = area()

	var first_x: int = maxi(ceili((bounds.position.x - origin.x) / STEP_M), 0)
	var last_x: int = mini(floori((bounds.end.x - origin.x) / STEP_M), SAMPLES - 1)

	var first_z: int = maxi(ceili((bounds.position.y - origin.y) / STEP_M), 0)
	var last_z: int = mini(floori((bounds.end.y - origin.y) / STEP_M), SAMPLES - 1)

	if mound_m > 0.0:
		var cells := Rect2i(first_x, first_z, last_x - first_x, last_z - first_z)

		return _heap(data, origin, cells)

	var over: float = maxf(cap_m, OVERLAP_M)
	var reach: float = reach_m()

	var ragged: float = style.ragged_m
	var lumps: float = style.lumps_m

	var wall: float = style.wall
	var berm: float = style.berm
	var berm_max: float = style.berm_max_m

	var clods: float = style.clods
	var tears: bool = style.tear > 0.0
	var slide_only: bool = style.slide_only > 0.0

	var band: float = reach + (ragged + MEANDER_M) * 0.5
	var shift: float = from.x - origin.x

	for j in range(first_z, last_z + 1):
		var z: float = origin.y + j * STEP_M
		var off_z: float = z - from.y
		var grain_row: int = (floori(z / NOISE_CELL_M) & (NOISE_SIZE - 1)) * NOISE_SIZE

		var ahead: Vector2 = _span(along.x, off_z * along.y, -over, length + over)
		var aside: Vector2 = _span(-along.y, off_z * along.x, -band, band)

		var start: float = (maxf(ahead.x, aside.x) + shift) / STEP_M
		var stop: float = (minf(ahead.y, aside.y) + shift) / STEP_M

		var row_from: int = floori(clampf(start, first_x, last_x + 1))
		var row_to: int = ceili(clampf(stop, first_x - 1, last_x))

		for i in range(row_from, row_to + 1):
			var x: float = origin.x + i * STEP_M
			var off_x: float = x - from.x

			var forward: float = off_x * along.x + off_z * along.y
			if forward < -over or forward > length + over:
				continue

			var sideways: float = off_z * along.x - off_x * along.y
			if absf(sideways) >= band:
				continue

			var grain: float = _noise[grain_row + (floori(x / NOISE_CELL_M) & (NOISE_SIZE - 1))]

			var slow: float = _slow(x, z)
			var across: float = absf(sideways) + grain * ragged + slow * MEANDER_M
			if across >= reach:
				continue

			var share: float = 0.0
			if length > 0.001:
				share = clampf(forward / length, 0.0, 1.0)

			var depth: float = lerpf(depth_from, depth_to, share)
			var churn: float = lerpf(churn_from, churn_to, share)

			var end: float = 1.0
			if cap_m > 0.0:
				var past: float = maxf(-forward, forward - length) / cap_m
				if past > 0.0:
					end = sqrt(maxf(1.0 - past * past, 0.0))
					depth *= end

			var slope: float = clampf(depth * wall, 0.015, 0.22)
			var inside: float = 1.0 - smoothstep(half_m - slope * 0.5, half_m + slope * 0.5, across)

			var k: int = (j * SAMPLES + i) * CHANNELS
			var pattern: float = pattern_m + forward + across * 0.8

			if inside > 0.001:
				var height: float = -depth * inside + grain * lumps * inside * (0.3 + churn)
				if height < data[k]:
					data[k] = height

				var floor_here: float = inside * smoothstep(0.0, 0.7, end)
				if slide_only:
					floor_here *= smoothstep(0.1, 0.7, churn)

				if floor_here > 0.5 or data[k + 1] < 0.5:
					data[k + 2] = pattern

					if tears:
						data[k + 3] = maxf(data[k + 3], churn)
					else:
						data[k + 3] = churn

				data[k + 1] = maxf(data[k + 1], floor_here)
			elif data[k + 1] < OPEN_FLOOR and data[k] > -0.004:
				data[k + 2] = pattern

				var ridge: float = _ridge_m(depth) * (1.0 + _slow(x + 41.0, z + 17.0) * 1.2)
				var t: float = (across - half_m - slope * 0.5) / ridge
				var bump: float = 0.0
				if t > 0.0 and t < 1.0:
					bump = sin(PI * pow(t, 0.7))

				var side: float = 1.0 if sideways >= 0.0 else -1.0
				var raised: float = depth * berm * (1.0 + shove * side) * bump * end
				raised *= maxf(1.0 + grain * clods + slow * 1.4, 0.2)
				raised = berm_max * tanh(raised / berm_max)

				if raised > data[k]:
					data[k] = raised

	return data


func _heap(data: PackedFloat32Array, origin: Vector2, cells: Rect2i) -> PackedFloat32Array:
	var across_m: float = half_m + HEAP_SIDE_M

	for j in range(cells.position.y, cells.end.y + 1):
		var z: float = origin.y + j * STEP_M

		for i in range(cells.position.x, cells.end.x + 1):
			var x: float = origin.x + i * STEP_M

			var off := Vector2(x, z) - from

			var u: float = off.dot(along) / mound_radius_m
			var v: float = off.cross(along) / across_m
			var share: float = 1.0 - u * u - v * v
			if share <= 0.0:
				continue

			var k: int = (j * SAMPLES + i) * CHANNELS
			var base: float = 0.0
			if data[k + 1] >= OPEN_FLOOR or data[k] <= -0.004:
				base = -depth_to

			var cell_x: int = floori(x / NOISE_CELL_M)
			var cell_z: int = floori(z / NOISE_CELL_M)
			var grain: float = _noise[
				(cell_z & (NOISE_SIZE - 1)) * NOISE_SIZE + (cell_x & (NOISE_SIZE - 1))
			]

			var lift: float = mound_m * share * share * (1.0 + grain * 1.6)
			if base + lift > data[k]:
				data[k] = minf(base + lift, data[k] + lift * HEAP_GROWTH)
				data[k + 3] = 1.0

	return data


static func _span(slope: float, base: float, low: float, high: float) -> Vector2:
	if absf(slope) < 0.001:
		return Vector2(-TILE_M * 4.0, TILE_M * 4.0)

	var first: float = (low - base) / slope
	var second: float = (high - base) / slope

	return Vector2(minf(first, second), maxf(first, second))


func _wall_m(depth: float) -> float:
	return clampf(depth * style.wall, 0.015, 0.22)


func _ridge_m(depth: float) -> float:
	return clampf(0.04 + depth * 0.6, 0.04, 0.11) * style.ridge


static func _slow(x: float, z: float) -> float:
	var fx: float = x / SLOW_CELL_M
	var fz: float = z / SLOW_CELL_M

	var ix: int = floori(fx)
	var iz: int = floori(fz)

	var tx: float = smoothstep(0.0, 1.0, fx - ix)
	var tz: float = smoothstep(0.0, 1.0, fz - iz)

	var x0: int = ix & (NOISE_SIZE - 1)
	var x1: int = (ix + 1) & (NOISE_SIZE - 1)

	var z0: int = (iz & (NOISE_SIZE - 1)) * NOISE_SIZE
	var z1: int = ((iz + 1) & (NOISE_SIZE - 1)) * NOISE_SIZE

	return lerpf(
		lerpf(_noise[z0 + x0], _noise[z0 + x1], tx),
		lerpf(_noise[z1 + x0], _noise[z1 + x1], tx),
		tz,
	)


static func prepare() -> void:
	if not _noise.is_empty():
		return

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.frequency = 0.16
	noise.seed = 83

	var image: Image = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE)
	var bytes: PackedByteArray = image.get_data()

	_noise.resize(NOISE_SIZE * NOISE_SIZE)

	for i in range(_noise.size()):
		_noise[i] = float(bytes[i]) / 255.0 - 0.5

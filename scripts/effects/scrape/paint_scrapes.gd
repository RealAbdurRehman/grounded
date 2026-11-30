class_name PaintScrapes
extends RefCounted

const SHADER: Shader = preload("res://shaders/effects/scrape/paint_scrape.gdshader")

const CELL_M: float = 0.05
const MARGIN_M: float = 0.2
const MOST_CELLS: int = 128

const LAYERS_PER_SLICE: int = 2
const SLOTS: int = 8

const MOST_STROKES: int = 255

const DEPTH_M: float = 0.09

const NARROWEST_M: float = 0.028
const WIDEST_M: float = 0.05
const HAIR_NARROWEST_M: float = 0.006
const HAIR_WIDEST_M: float = 0.017

const HAIRS: int = 3
const HAIR_SPREAD_M: float = 0.085

const CONTACT_M: float = 0.08
const LONGEST_M: float = 1.1
const DRAG_M: float = 0.45
const REGROW_M: float = 0.03

const SAME_WIDTH_SHARE: float = 1.1
const SAME_DEPTH_M: float = 0.07
const SAME_ALIGNMENT: float = 0.93
const SAME_STAIN: float = 0.08
const CROWDED_REACH_M: float = 0.25

const SAMPLE_M: float = 0.055

const REACH_ALONG_M: float = 0.4
const REACH_ACROSS_M: float = 0.2
const REACH_IN_M: float = 0.08
const REACH_OUT_M: float = 0.1
const QUERY_SLACK_M: float = 0.05

const TOUCH_BAND_M: float = 0.025
const LEAST_FACING: float = 0.3
const SPOTS_PER_RUB: int = 2

const MERGE_M: float = 0.12
const MOST_PENDING: int = 96
const MOST_PER_TICK: int = 1
const DRAWN_PER_TICK: int = 2

const NOISE_SIZE: int = 256

const BARE_WORDS: Array[String] = [
	"INT_",
	"INTERIOR",
	"TYRE",
	"TIRE",
	"WHEEL",
	"ROTOR",
	"CALIPER",
	"GLASS",
	"HUBFACE",
	"PAD_",
	"SPARE",
	"engine",
	"Dashboard",
	"dials",
	"cabin",
]

const TRIM_WORDS: Array[String] = [
	"BUMPER",
	"MIRROR",
	"TRIM",
	"misc",
	"black",
	"light",
	"darkgrey",
	"grid",
	"badge",
	"logo",
]

enum Finish {
	NONE,
	PAINT,
	TRIM,
}

static var _noise: ImageTexture


class Rub extends RefCounted:
	var point: Vector3
	var normal: Vector3
	var along: Vector3
	var amount: float
	var stain: float
	var pieces: Array[CarDeformer.Piece] = []


class Samples extends RefCounted:
	var welds: PackedInt32Array
	var facing: PackedVector3Array


class Stroke extends RefCounted:
	var id: int

	var middle: Vector3
	var along: Vector3
	var normal: Vector3
	var across: Vector3

	var behind: float
	var ahead: float
	var half_width: float

	var wear: float
	var stain: float
	var weight: float = 1.0

	var drawn_behind: float = -1.0
	var drawn_ahead: float = -1.0

	var cells: PackedInt32Array = PackedInt32Array()
	var hairs: Array[Stroke] = []


var _deformer: CarDeformer

var _origin: Vector3
var _cells: Vector3i

var _index: PackedByteArray = PackedByteArray()
var _index_texture: Texture2DArray
var _changed: Dictionary[int, bool] = { }

var _rows: PackedFloat32Array = PackedFloat32Array()
var _rows_texture: ImageTexture
var _rows_changed: bool = false

var _marks: Array[Stroke] = []
var _by_id: Array[Stroke] = []
var _free: Array[int] = []
var _undrawn: Dictionary[Stroke, bool] = { }

var _pending: Dictionary[Array, Rub] = { }
var _samples: Dictionary[CarDeformer.Piece, Dictionary] = { }

var _paint: ShaderMaterial
var _trim: ShaderMaterial
var _paint_worn: ShaderMaterial
var _trim_worn: ShaderMaterial

var _finishes: Dictionary[CarDeformer.Piece, Finish] = { }
var _coated: Dictionary[CarDeformer.Piece, bool] = { }
var _waiting: Dictionary[CarDeformer.Piece, bool] = { }


func _init(deformer: CarDeformer) -> void:
	_deformer = deformer
	_build()


func overlay() -> Material:
	return _paint


func rub(
	point: Vector3,
	normal: Vector3,
	along: Vector3,
	amount: float,
	stain: float,
	body: int,
	pieces: Array[CarDeformer.Piece],
) -> void:
	var key: Array = [body, Vector3i((point / MERGE_M).floor())]

	var found: Rub = _pending.get(key)
	if found == null:
		if _pending.size() >= MOST_PENDING:
			_pending.erase(_pending.keys()[0])

		found = Rub.new()
		_pending[key] = found

	found.point = point
	found.normal = normal
	found.along = along
	found.amount += amount
	found.stain = stain
	found.pieces = pieces


func step(upload: bool) -> void:
	var done: int = 0

	while (
		_index_texture != null and done < MOST_PER_TICK
		and not _pending.is_empty() and not _deformer.is_busy()
	):
		var key: Array = _pending.keys()[0]
		var one: Rub = _pending[key]
		_pending.erase(key)

		_lay(one)

		done += 1

	_draw_waiting()

	if not upload:
		return

	_upload()

	for piece: CarDeformer.Piece in _waiting.keys():
		if piece.ready:
			_waiting.erase(piece)
			_coat(piece)


func clear() -> void:
	var marked: bool = not _marks.is_empty()

	_pending.clear()
	_waiting.clear()

	for piece: CarDeformer.Piece in _coated:
		_deformer.coat(piece, null, null)

	_coated.clear()

	if _index_texture == null or not marked:
		return

	_index.fill(0)
	_rows.fill(0.0)

	for layer in range(_cells.x * LAYERS_PER_SLICE):
		_changed[layer] = true

	_rows_changed = true
	_reset_ids()
	_upload()


func _build() -> void:
	var bounds: AABB = _deformer.bounds().grow(MARGIN_M)
	if not bounds.has_volume():
		return

	_origin = bounds.position
	_cells = Vector3i((bounds.size / CELL_M).ceil()).clamp(Vector3i.ONE, Vector3i.ONE * MOST_CELLS)

	_index.resize(_cells.x * _cells.y * _cells.z * SLOTS)

	var blank: Image = Image.create_empty(_cells.z, _cells.y, false, Image.FORMAT_RGBA8)

	var layers: Array[Image] = []
	layers.resize(_cells.x * LAYERS_PER_SLICE)
	layers.fill(blank)

	_index_texture = Texture2DArray.new()
	_index_texture.create_from_images(layers)

	_rows.resize((MOST_STROKES + 1) * 12)
	_rows_texture = ImageTexture.create_from_image(_rows_image())

	_reset_ids()

	if _noise == null:
		_noise = _make_noise()

	_paint = _make_material(false)
	_trim = _make_material(true)
	_paint_worn = _over_grit(_paint)
	_trim_worn = _over_grit(_trim)


func _draw_waiting() -> void:
	for i in range(mini(_undrawn.size(), DRAWN_PER_TICK)):
		var stroke: Stroke = _undrawn.keys()[0]
		_undrawn.erase(stroke)

		_draw(stroke)


func _reset_ids() -> void:
	_undrawn.clear()
	_marks.clear()
	_by_id.clear()
	_by_id.resize(MOST_STROKES + 1)
	_free.clear()

	for id in range(MOST_STROKES, 0, -1):
		_free.append(id)


func _scratch(one: Rub) -> void:
	var normal: Vector3 = one.normal
	var along: Vector3 = -(one.along - normal * one.along.dot(normal))

	if along.length_squared() < 0.0001:
		along = normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT)

	along = along.normalized()

	var mark: Stroke = _matching(one.point, along, one.stain, SAME_WIDTH_SHARE, 0.0)

	if mark == null and _free.size() <= HAIRS:
		mark = _matching(one.point, along, one.stain, SAME_WIDTH_SHARE, CROWDED_REACH_M)

		if mark == null:
			_forget_faintest()

	if mark == null:
		_start(one, along)
		return

	_drag_on(mark, (one.point - mark.middle).dot(mark.along), one.amount)


func _matching(
	point: Vector3,
	along: Vector3,
	stain: float,
	share: float,
	slack_m: float,
) -> Stroke:
	var best: Stroke = null
	var nearest: float = INF

	for mark in _marks:
		if absf(mark.stain - stain) > SAME_STAIN or mark.along.dot(along) < SAME_ALIGNMENT:
			continue

		var from: Vector3 = point - mark.middle
		var side: float = absf(from.dot(mark.across))
		var run: float = from.dot(mark.along)
		var off: float = maxf(-run - mark.behind, 0.0) + maxf(run - mark.ahead, 0.0)

		if (
			absf(from.dot(mark.normal)) > SAME_DEPTH_M + slack_m
			or side > mark.half_width * share + slack_m or off > CONTACT_M + slack_m
		):
			continue

		if side + off < nearest:
			nearest = side + off
			best = mark

	return best


func _start(one: Rub, along: Vector3) -> void:
	var mark: Stroke = _stroke(
		one.point,
		along,
		one.normal,
		one.stain,
		randf_range(NARROWEST_M, WIDEST_M),
	)
	if mark == null:
		return

	mark.behind = randf_range(0.04, CONTACT_M)
	mark.ahead = randf_range(0.1, 0.24)
	mark.wear = minf(one.amount, 1.0)

	for i in range(HAIRS):
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var away: float = side * randf_range(0.3, 1.0) * HAIR_SPREAD_M
		var shift: float = randf_range(-0.08, 0.14)

		var hair: Stroke = _stroke(
			one.point + mark.across * away + along * shift,
			along,
			one.normal,
			one.stain,
			randf_range(HAIR_NARROWEST_M, HAIR_WIDEST_M),
		)
		if hair == null:
			break

		hair.behind = randf_range(0.03, 0.14)
		hair.ahead = randf_range(0.12, 0.45)
		hair.weight = randf_range(0.5, 1.0)
		hair.wear = minf(one.amount * hair.weight, 1.0)

		mark.hairs.append(hair)

	_marks.append(mark)

	_undrawn[mark] = true
	for hair in mark.hairs:
		_undrawn[hair] = true


func _stroke(
	middle: Vector3,
	along: Vector3,
	normal: Vector3,
	stain: float,
	half_width: float,
) -> Stroke:
	if _free.is_empty():
		return null

	var stroke := Stroke.new()
	stroke.id = _free.pop_back()

	stroke.middle = middle
	stroke.along = along
	stroke.normal = (normal - along * normal.dot(along)).normalized()
	stroke.across = stroke.normal.cross(along)

	stroke.stain = stain
	stroke.half_width = half_width

	_by_id[stroke.id] = stroke

	return stroke


func _drag_on(mark: Stroke, run: float, amount: float) -> void:
	var pulled: float = amount * DRAG_M

	var ahead: float = maxf(mark.ahead + pulled, run + CONTACT_M)
	var behind: float = maxf(mark.behind, -run + CONTACT_M * 0.5)

	_lengthen(mark, behind, ahead, amount)

	for hair in mark.hairs:
		var shift: float = (hair.middle - mark.middle).dot(mark.along)

		_lengthen(
			hair,
			maxf(hair.behind, behind + shift - CONTACT_M),
			maxf(hair.ahead + pulled * hair.weight * 1.4, run - shift + CONTACT_M * hair.weight),
			amount * hair.weight,
		)


func _lengthen(stroke: Stroke, behind: float, ahead: float, amount: float) -> void:
	stroke.wear = minf(stroke.wear + amount, 1.0)

	stroke.ahead = clampf(ahead, stroke.ahead, maxf(LONGEST_M - stroke.behind, stroke.ahead))
	stroke.behind = clampf(behind, stroke.behind, maxf(LONGEST_M - stroke.ahead, stroke.behind))

	if (
		stroke.ahead > stroke.drawn_ahead + REGROW_M
		or stroke.behind > stroke.drawn_behind + REGROW_M
	):
		_undrawn[stroke] = true

	if stroke.drawn_ahead >= 0.0:
		_write_row(stroke)


func _write_row(stroke: Stroke) -> void:
	var from: Vector3 = stroke.middle - stroke.along * stroke.drawn_behind
	var to: Vector3 = stroke.middle + stroke.along * stroke.drawn_ahead
	var at: int = stroke.id * 12

	var values: Array[float] = [
		from.x,
		from.y,
		from.z,
		stroke.half_width,
		to.x,
		to.y,
		to.z,
		stroke.wear,
		stroke.normal.x,
		stroke.normal.y,
		stroke.normal.z,
		stroke.stain,
	]

	for i in range(values.size()):
		_rows[at + i] = values[i]

	_rows_changed = true


func _draw(stroke: Stroke) -> void:
	stroke.drawn_behind = stroke.behind
	stroke.drawn_ahead = stroke.ahead

	_write_row(stroke)

	var along: Vector3 = stroke.along
	var across: Vector3 = stroke.across
	var normal: Vector3 = stroke.normal

	var half_run: float = (stroke.ahead + stroke.behind) * 0.5
	var center: Vector3 = stroke.middle + along * ((stroke.ahead - stroke.behind) * 0.5)

	var reach: Vector3 = (
		along.abs() * half_run + across.abs() * stroke.half_width
		+ normal.abs() * DEPTH_M + Vector3.ONE * CELL_M
	)

	var low := Vector3i(((center - reach - _origin) / CELL_M).floor()).clamp(
		Vector3i.ZERO,
		_cells - Vector3i.ONE,
	)
	var high := Vector3i(((center + reach - _origin) / CELL_M).floor()).clamp(
		Vector3i.ZERO,
		_cells - Vector3i.ONE,
	)

	var spare: float = CELL_M * 0.75
	var most_run: float = half_run + spare
	var most_side: float = stroke.half_width + spare
	var most_deep: float = DEPTH_M + spare * 0.5

	var corner: Vector3 = _origin + Vector3.ONE * (CELL_M * 0.5) - center

	var step_run: float = along.z * CELL_M
	var step_side: float = across.z * CELL_M
	var step_deep: float = normal.z * CELL_M

	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var from := Vector3(
				corner.x + x * CELL_M,
				corner.y + y * CELL_M,
				corner.z + low.z * CELL_M,
			)

			var run: float = from.dot(along)
			var side: float = from.dot(across)
			var deep: float = from.dot(normal)

			for z in range(low.z, high.z + 1):
				if absf(run) <= most_run and absf(side) <= most_side and absf(deep) <= most_deep:
					_enter(stroke, x, y, z)

				run += step_run
				side += step_side
				deep += step_deep

	_coat_within(AABB(center - reach, reach * 2.0))


func _offset(x: int, y: int, z: int, slot: int) -> int:
	var layer: int = x * LAYERS_PER_SLICE + (slot >> 2)

	return (layer * _cells.y * _cells.z + y * _cells.z + z) * 4 + (slot & 3)


func _enter(stroke: Stroke, x: int, y: int, z: int) -> void:
	var empty: int = -1
	var weakest: int = -1
	var least: float = stroke.wear

	for slot in range(SLOTS):
		var at: int = _offset(x, y, z, slot)
		var id: int = _index[at]

		if id == stroke.id:
			return

		if id == 0:
			if empty < 0:
				empty = at
		elif _by_id[id] != null and _by_id[id].wear < least:
			least = _by_id[id].wear
			weakest = at

	var chosen: int = empty if empty >= 0 else weakest
	if chosen < 0:
		return

	_index[chosen] = stroke.id
	stroke.cells.append(chosen)

	_changed[x * LAYERS_PER_SLICE] = true
	_changed[x * LAYERS_PER_SLICE + 1] = true


func _forget_faintest() -> void:
	if _marks.is_empty():
		return

	var faintest: int = 0
	for i in range(1, _marks.size()):
		if _marks[i].wear < _marks[faintest].wear:
			faintest = i

	var mark: Stroke = _marks[faintest]
	_marks.remove_at(faintest)

	for hair in mark.hairs:
		_erase(hair)

	_erase(mark)


func _erase(stroke: Stroke) -> void:
	var layer_bytes: int = _cells.y * _cells.z * 4

	for at in stroke.cells:
		if _index[at] == stroke.id:
			_index[at] = 0
			_changed[floori(float(at) / layer_bytes)] = true

	_undrawn.erase(stroke)
	_by_id[stroke.id] = null
	_free.append(stroke.id)


func _coat_within(box: AABB) -> void:
	for piece in _deformer.pieces:
		if piece.skip or not piece.painted or _coated.has(piece):
			continue

		if not piece.bounds.intersects(box):
			continue

		if piece.ready:
			_coat(piece)
		else:
			_waiting[piece] = true


func _lay(one: Rub) -> void:
	var into: Vector3 = one.normal.normalized()
	var spots: Array[Rub] = _touching(one, into)

	for spot in spots:
		spot.along = one.along
		spot.amount = one.amount / sqrt(float(spots.size()))
		spot.stain = one.stain

		_scratch(spot)


func _touching(one: Rub, into: Vector3) -> Array[Rub]:
	var run: Vector3 = one.along - into * one.along.dot(into)
	if run.length_squared() < 0.0001:
		run = into.cross(Vector3.UP if absf(into.y) < 0.9 else Vector3.RIGHT)

	run = run.normalized()
	var side: Vector3 = into.cross(run)

	var room: Vector3 = (
		run.abs() * REACH_ALONG_M + side.abs() * REACH_ACROSS_M
		+ into.abs() * ((REACH_IN_M + REACH_OUT_M) * 0.5) + Vector3.ONE * QUERY_SLACK_M
	)
	var middle: Vector3 = (
		_deformer.uncrushed(one.point) + into * ((REACH_IN_M - REACH_OUT_M) * 0.5)
	)
	var area := AABB(middle - room, room * 2.0)

	var low := Vector3i((area.position / CarDeformer.CELL_M).floor())
	var high := Vector3i((area.end / CarDeformer.CELL_M).floor())

	var owners: Array[CarDeformer.Piece] = []
	var welds := PackedInt32Array()
	var facings := PackedVector3Array()
	var depths := PackedFloat32Array()
	var closest: float = INF

	for piece in one.pieces:
		if (
			piece.skip or not piece.ready or not piece.painted
			or not piece.bounds.intersects(area) or _finish_of(piece) == Finish.NONE
		):
			continue

		var now: PackedVector3Array = piece.w_pos

		var from_cell: Vector3i = low.max(
			Vector3i((piece.bounds.position / CarDeformer.CELL_M).floor()),
		)
		var to_cell: Vector3i = high.min(Vector3i((piece.bounds.end / CarDeformer.CELL_M).floor()))

		for x in range(from_cell.x, to_cell.x + 1):
			for y in range(from_cell.y, to_cell.y + 1):
				for z in range(from_cell.z, to_cell.z + 1):
					var samples: Samples = _samples_in(piece, Vector3i(x, y, z))

					for i in range(samples.welds.size()):
						if samples.facing[i].dot(into) > -LEAST_FACING:
							continue

						var w: int = samples.welds[i]
						var from: Vector3 = now[w] - one.point
						var depth: float = from.dot(into)

						if (
							depth > minf(REACH_IN_M, closest + TOUCH_BAND_M)
							or depth < -REACH_OUT_M or absf(from.dot(run)) > REACH_ALONG_M
							or absf(from.dot(side)) > REACH_ACROSS_M
						):
							continue

						closest = minf(closest, depth)

						owners.append(piece)
						welds.append(w)
						facings.append(samples.facing[i])
						depths.append(depth)

	var near: Array[int] = []
	for i in range(depths.size()):
		if depths[i] <= closest + TOUCH_BAND_M:
			near.append(i)

	near.shuffle()

	var spots: Array[Rub] = []
	for i: int in near.slice(0, SPOTS_PER_RUB):
		var spot := Rub.new()
		spot.point = owners[i].w_rest[welds[i]]
		spot.normal = (into - facings[i]).normalized()
		spots.append(spot)

	return spots


func _samples_in(piece: CarDeformer.Piece, cell: Vector3i) -> Samples:
	var known: Dictionary = _samples.get_or_add(piece, { })
	var found: Samples = known.get(cell)
	if found != null:
		return found

	var chosen: Dictionary[Vector4i, int] = { }
	var normals: Dictionary[Vector4i, Vector3] = { }

	var rest: PackedVector3Array = piece.w_rest
	var normals_of: PackedVector3Array = piece.auth_normal
	var verts: PackedInt32Array = piece.w_verts
	var start: PackedInt32Array = piece.w_vert_start
	var turn: Basis = piece.to_car.basis

	for w: int in piece.cells.get(cell, []):
		var at: Vector3 = rest[w]
		var facing: Vector3 = (turn * normals_of[verts[start[w]]]).normalized()
		var axis: int = facing.abs().max_axis_index()

		var key := Vector4i(
			floori(at.x / SAMPLE_M),
			floori(at.y / SAMPLE_M),
			floori(at.z / SAMPLE_M),
			axis * 2 + int(facing[axis] > 0.0),
		)

		var held: int = chosen.get(key, -1)
		if held < 0 or (at - rest[held]).dot(facing) > 0.0:
			chosen[key] = w
			normals[key] = facing

	found = Samples.new()
	found.welds = PackedInt32Array(chosen.values())
	found.facing = PackedVector3Array(normals.values())
	known[cell] = found

	return found


func _rows_image() -> Image:
	return Image.create_from_data(
		3,
		MOST_STROKES + 1,
		false,
		Image.FORMAT_RGBAF,
		_rows.to_byte_array(),
	)


func _upload() -> void:
	if _rows_changed:
		_rows_changed = false
		_rows_texture.update(_rows_image())

	var layer_bytes: int = _cells.y * _cells.z * 4

	for layer in _changed:
		var image: Image = Image.create_from_data(
			_cells.z,
			_cells.y,
			false,
			Image.FORMAT_RGBA8,
			_index.slice(layer * layer_bytes, (layer + 1) * layer_bytes),
		)
		_index_texture.update_layer(image, layer)

	_changed.clear()


func _coat(piece: CarDeformer.Piece) -> void:
	if _coated.has(piece) or not is_instance_valid(piece.node):
		return

	match _finish_of(piece):
		Finish.PAINT:
			_deformer.coat(piece, _paint, _paint_worn)
		Finish.TRIM:
			_deformer.coat(piece, _trim, _trim_worn)
		_:
			return

	_coated[piece] = true


func _finish_of(piece: CarDeformer.Piece) -> Finish:
	if not _finishes.has(piece):
		_finishes[piece] = _read_finish(piece)

	return _finishes[piece]


func _read_finish(piece: CarDeformer.Piece) -> Finish:
	var text: String = String(piece.node.name) + "|" + String(piece.node.get_parent().name)

	if piece.material != null:
		text += "|" + piece.material.resource_name

	for word in BARE_WORDS:
		if text.contains(word):
			return Finish.NONE

	for word in TRIM_WORDS:
		if text.contains(word):
			return Finish.TRIM

	return Finish.PAINT


func _make_material(is_trim: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER

	material.set_shader_parameter("cells", _index_texture)
	material.set_shader_parameter("strokes", _rows_texture)
	material.set_shader_parameter("noise_tex", _noise)
	material.set_shader_parameter("volume_origin", _origin)
	material.set_shader_parameter("volume_cells", Vector3(_cells))
	material.set_shader_parameter("cell_m", CELL_M)
	material.set_shader_parameter("depth_m", DEPTH_M)
	material.set_shader_parameter("trim", is_trim)

	return material


func _over_grit(scrape: ShaderMaterial) -> ShaderMaterial:
	var worn := CrashGrit.overlay().duplicate() as ShaderMaterial
	worn.next_pass = scrape

	return worn


static func _make_noise() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 2

	noise.frequency = 0.045
	noise.seed = 29
	var broad: PackedByteArray = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE).get_data()

	noise.frequency = 0.11
	noise.seed = 41
	var fine: PackedByteArray = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE).get_data()

	noise.frequency = 0.07
	noise.seed = 53
	var breaks: PackedByteArray = noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE).get_data()

	var data := PackedByteArray()
	data.resize(NOISE_SIZE * NOISE_SIZE * 3)

	for i in range(NOISE_SIZE * NOISE_SIZE):
		data[i * 3] = broad[i]
		data[i * 3 + 1] = fine[i]
		data[i * 3 + 2] = breaks[i]

	var image: Image = Image.create_from_data(
		NOISE_SIZE,
		NOISE_SIZE,
		false,
		Image.FORMAT_RGB8,
		data,
	)

	image.generate_mipmaps()

	return ImageTexture.create_from_image(image)

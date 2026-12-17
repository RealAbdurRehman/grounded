class_name GaugeFace
extends RefCounted

const SIZE: Vector2i = Vector2i(2048, 2048)
const SHAPE_SIZE: Vector2i = Vector2i(1024, 512)
const TILE: float = 1024.0
const RADIUS: float = 480.0
const SWEEP: float = 2.2689

const GLYPHS: String = "0123456789RNMAPD"

const WHITE: Color = Color(0.8, 0.82, 0.85)
const GREY: Color = Color(0.46, 0.48, 0.52)
const RED: Color = Color(0.76, 0.09, 0.07)
const INK: Color = Color.WHITE

static var _cache: Dictionary = { }
static var _pending: Dictionary = { }


static func bake(host: Node, rpm_max: float, redline: float, speed_max: float) -> Texture2D:
	var key: String = "face_%d_%d_%d" % [rpm_max, redline, speed_max]
	if _cache.has(key):
		return _cache[key]

	if _pending.has(key):
		while _pending.has(key):
			await host.get_tree().process_frame

		return _cache.get(key)

	_pending[key] = true

	var painter := Painter.new()
	painter.rpm_max = rpm_max
	painter.redline = redline
	painter.speed_max = speed_max

	var texture: Texture2D = await _render(host, painter, SIZE, true)

	_cache[key] = texture
	_pending.erase(key)

	return texture


static func bake_shape(host: Node, key: String, shape: PackedVector2Array) -> Texture2D:
	var cache_key: String = "shape_" + key
	if _cache.has(cache_key):
		return _cache[cache_key]

	if _pending.has(cache_key):
		while _pending.has(cache_key):
			await host.get_tree().process_frame

		return _cache.get(cache_key)

	_pending[cache_key] = true

	var painter := ShapePainter.new()
	painter.shape = shape

	var texture: Texture2D = await _render(host, painter, SHAPE_SIZE, false)

	_cache[cache_key] = texture
	_pending.erase(cache_key)

	return texture


static func _render(host: Node, painter: Control, size: Vector2i, mipmaps: bool) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		viewport.msaa_2d = Viewport.MSAA_4X

	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	painter.size = Vector2(size)
	viewport.add_child(painter)

	host.add_child(viewport)

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()

	if mipmaps:
		image.generate_mipmaps()

	return ImageTexture.create_from_image(image)


class ShapePainter extends Control:
	var shape: PackedVector2Array = PackedVector2Array()


	func _draw() -> void:
		var points := PackedVector2Array()
		for p in shape:
			points.append(p * size)

		draw_colored_polygon(points, Color.WHITE)


class Painter extends Control:
	var rpm_max: float = 8000.0
	var redline: float = 7000.0
	var speed_max: float = 240.0

	const STROKE: float = 23.0
	const ROUND: float = 24.0
	const CLOSED: String = "08D"
	const PATHS: Dictionary = {
		"0": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]],
		"1": [[Vector2(0.0, 0.3), Vector2(0.5, 0.0), Vector2(0.5, 1.0)]],
		"2": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 0.5), Vector2(0, 1), Vector2(1, 1)]],
		"3": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [Vector2(0.3, 0.5), Vector2(1, 0.5)]],
		"4": [[Vector2(0, 0), Vector2(0, 0.58), Vector2(1, 0.58)], [Vector2(0.72, 0), Vector2(0.72, 1)]],
		"5": [[Vector2(1, 0), Vector2(0, 0), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(1, 1), Vector2(0, 1)]],
		"6": [[Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0.5), Vector2(0, 0.5)]],
		"7": [[Vector2(0, 0), Vector2(1, 0), Vector2(0.35, 1)]],
		"8": [[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [Vector2(0, 0.5), Vector2(1, 0.5)]],
		"9": [[Vector2(1, 0.5), Vector2(0, 0.5), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]],
		"R": [[Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 0.5)], [Vector2(0.45, 0.5), Vector2(1, 1)]],
		"N": [[Vector2(0, 1), Vector2(0, 0), Vector2(1, 1), Vector2(1, 0)]],
		"M": [[Vector2(0, 1), Vector2(0, 0), Vector2(0.5, 0.55), Vector2(1, 0), Vector2(1, 1)]],
		"A": [[Vector2(0, 1), Vector2(0.5, 0), Vector2(1, 1)], [Vector2(0.2, 0.68), Vector2(0.8, 0.68)]],
		"P": [[Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.5), Vector2(0, 0.5)]],
		"D": [[Vector2(0, 0), Vector2(0.65, 0), Vector2(1, 0.3), Vector2(1, 0.7), Vector2(0.65, 1), Vector2(0, 1)]],
	}

	var _numbers: FontVariation
	var _cut: Dictionary = { }


	func _draw() -> void:
		_numbers = _font(0.5, 0.9, 0.0)

		_dial(Vector2(TILE * 0.5, TILE * 0.5), speed_max, _speed_steps(), 1.0, -1.0)
		_dial(Vector2(TILE * 1.5, TILE * 0.5), rpm_max, [1000.0, 500.0, 100.0], 1000.0, redline)
		_text(_narrow(44), "x1000", Vector2(TILE * 1.5, TILE * 0.5 + 0.42 * RADIUS), 44, GREY)

		draw_set_transform(Vector2(0.0, TILE))
		_glyphs()
		_icons()
		_text(_narrow(60), "km/h", Vector2(128.0, 352.0), 60, INK)


	func _font(embolden: float, squeeze: float, spacing: float) -> FontVariation:
		var font := FontVariation.new()
		font.base_font = ThemeDB.fallback_font
		font.variation_embolden = embolden
		font.variation_transform = Transform2D(Vector2(squeeze, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		font.spacing_glyph = int(spacing)

		return font


	func _narrow(font_size: int) -> FontVariation:
		if not _cut.has(font_size):
			_cut[font_size] = _font(0.4, 0.8, -0.13 * float(font_size))

		return _cut[font_size]


	func _text(font: Font, text: String, at: Vector2, font_size: int, color: Color) -> void:
		var extent: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var origin := Vector2(at.x - extent.x * 0.5, at.y + font_size * 0.36)

		draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


	func _speed_steps() -> Array[float]:
		if speed_max <= 200.0:
			return [20.0, 10.0, 5.0]

		return [40.0, 20.0, 10.0]


	func _dial(c: Vector2, vmax: float, steps: Array[float], label_div: float, red_from: float) -> void:
		for k in range(24):
			var share: float = float(k) / 23.0
			var shade: Color = Color(0.016, 0.017, 0.021).lerp(Color(0.034, 0.036, 0.043), share)
			draw_circle(c, RADIUS * (1.02 - share * 1.02), shade)

		draw_arc(c, RADIUS * 1.0, 0.0, TAU, 160, Color(0.3, 0.32, 0.36), 6.0, true)

		if red_from > 0.0:
			var from: float = lerpf(-SWEEP, SWEEP, red_from / vmax) - PI * 0.5
			draw_arc(c, RADIUS * 0.935, from, SWEEP - PI * 0.5, 64, RED, 12.0, true)

		var fine: float = steps[2]
		var count: int = int(roundf(vmax / fine))

		for i in range(count + 1):
			var value: float = float(i) * fine
			var major: bool = _on_step(value, steps[0])
			var medium: bool = _on_step(value, steps[1])

			var theta: float = lerpf(-SWEEP, SWEEP, value / vmax)
			var dir := Vector2(sin(theta), -cos(theta))
			var red: bool = red_from > 0.0 and value >= red_from - 0.01
			var color: Color = RED if red else (WHITE if major or medium else GREY)

			var inner: float = 0.83 if major else (0.88 if medium else 0.92)
			var width: float = 10.0 if major else (6.0 if medium else 3.5)
			draw_line(c + dir * RADIUS * inner, c + dir * RADIUS * 0.915, color, width, true)

			if major:
				_text(_numbers, str(int(roundf(value / label_div))), c + dir * RADIUS * 0.63, 80, color)


	func _on_step(value: float, step: float) -> bool:
		var left: float = fmod(value, step)
		return left < 0.001 or step - left < 0.001


	func _glyphs() -> void:
		for i in range(GLYPHS.length()):
			var key: String = GLYPHS[i]
			for path in PATHS[key]:
				var points := PackedVector2Array()
				for p in path:
					points.append(Vector2(float(i) * 128.0 + 14.0 + p.x * 100.0, 31.0 + p.y * 130.0))

				var closed: bool = key in CLOSED and path == PATHS[key][0]
				_stroke_path(_rounded(points, closed))


	func _stroke_path(points: PackedVector2Array) -> void:
		var run := PackedVector2Array()
		var last: int = points.size() - 1
		for i in range(points.size()):
			var p: Vector2 = points[i]
			run.append(p)
			if i == 0 or i == last:
				continue

			var back: Vector2 = (points[i - 1] - p).normalized()
			var ahead: Vector2 = (points[i + 1] - p).normalized()
			if back.dot(ahead) > 0.3:
				draw_polyline(run, INK, STROKE, true)
				draw_circle(p, STROKE * 0.5, INK)
				run = PackedVector2Array([p])

		if run.size() > 1:
			draw_polyline(run, INK, STROKE, true)


	func _rounded(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
		var out := PackedVector2Array()
		var n: int = points.size()
		for i in range(n):
			var p: Vector2 = points[i]
			if not closed and (i == 0 or i == n - 1):
				out.append(p)
				continue

			var a: Vector2 = points[(i - 1 + n) % n]
			var b: Vector2 = points[(i + 1) % n]
			var da: Vector2 = (a - p).normalized()
			var db: Vector2 = (b - p).normalized()
			if absf(da.dot(db)) > 0.3:
				out.append(p)
				continue

			var t: float = minf(ROUND, minf(p.distance_to(a), p.distance_to(b)) * 0.5)
			var start: Vector2 = p + da * t
			var end: Vector2 = p + db * t
			var centre: Vector2 = p + da * t + db * t
			for k in range(7):
				out.append(centre + (start - centre).slerp(end - centre, float(k) / 6.0))

		if closed:
			out.append(out[0])

		return out


	func _icons() -> void:
		_brake_ring(0, "P")
		_brake_ring(1, "!")
		_abs_ring(2)
		_skid(3, "TCS")
		_skid(4, "")
		_engine(5)
		_thermometer(6)
		_oil(7)
		_steering(8)
		_gearbox(9)
		_axle(10)
		_suspension(11)
		_tyre(12)


	func _u(cell: int, x: float, y: float) -> Vector2:
		return Vector2(float(cell) * 128.0 + x * 128.0, 192.0 + y * 128.0)


	func _stroke(cell: int, points: Array, width: float = 9.0, closed: bool = false) -> void:
		var line := PackedVector2Array()
		for p in points:
			line.append(_u(cell, p.x, p.y))

		if closed:
			line.append(line[0])

		draw_polyline(line, INK, width, true)

		for p in line:
			draw_circle(p, width * 0.5, INK)


	func _dot(cell: int, at: Vector2, radius: float) -> void:
		draw_circle(_u(cell, at.x, at.y), radius * 128.0, INK)


	func _ring(cell: int, at: Vector2, radius: float, width: float) -> void:
		draw_arc(_u(cell, at.x, at.y), radius * 128.0, 0.0, TAU, 48, INK, width, true)


	func _arc(cell: int, at: Vector2, radius: float, from_deg: float, to_deg: float, width: float) -> void:
		draw_arc(
			_u(cell, at.x, at.y),
			radius * 128.0,
			deg_to_rad(from_deg),
			deg_to_rad(to_deg),
			32,
			INK,
			width,
			true,
		)


	func _label(cell: int, text: String, at: Vector2, font_size: int) -> void:
		_text(_narrow(font_size), text, _u(cell, at.x, at.y), font_size, INK)


	func _brake_ring(cell: int, mark: String) -> void:
		_ring(cell, Vector2(0.5, 0.5), 0.27, 9.0)
		_arc(cell, Vector2(0.5, 0.5), 0.42, 140.0, 220.0, 9.0)
		_arc(cell, Vector2(0.5, 0.5), 0.42, -40.0, 40.0, 9.0)

		if mark == "!":
			_stroke(cell, [Vector2(0.5, 0.36), Vector2(0.5, 0.54)], 11.0)
			_dot(cell, Vector2(0.5, 0.65), 0.06)
		else:
			_label(cell, mark, Vector2(0.5, 0.5), 64)


	func _abs_ring(cell: int) -> void:
		_ring(cell, Vector2(0.5, 0.5), 0.33, 9.0)
		_arc(cell, Vector2(0.5, 0.5), 0.45, 145.0, 215.0, 9.0)
		_arc(cell, Vector2(0.5, 0.5), 0.45, -35.0, 35.0, 9.0)
		_label(cell, "ABS", Vector2(0.5, 0.5), 38)


	func _skid(cell: int, mark: String) -> void:
		if mark != "":
			_label(cell, mark, Vector2(0.5, 0.3), 56)
		else:
			_stroke(
				cell,
				[
					Vector2(0.14, 0.48),
					Vector2(0.14, 0.34),
					Vector2(0.27, 0.3),
					Vector2(0.36, 0.14),
					Vector2(0.66, 0.14),
					Vector2(0.76, 0.3),
					Vector2(0.88, 0.34),
					Vector2(0.88, 0.48),
				],
				8.0,
				true,
			)
			_dot(cell, Vector2(0.3, 0.5), 0.07)
			_dot(cell, Vector2(0.72, 0.5), 0.07)

		for row in [0.72, 0.88]:
			var wave: Array = []
			for k in range(9):
				var x: float = 0.1 + 0.8 * float(k) / 8.0
				wave.append(Vector2(x, row + 0.05 * sin(float(k) * 1.6)))

			_stroke(cell, wave, 8.0)


	func _engine(cell: int) -> void:
		_stroke(
			cell,
			[
				Vector2(0.22, 0.40),
				Vector2(0.34, 0.40),
				Vector2(0.41, 0.31),
				Vector2(0.63, 0.31),
				Vector2(0.70, 0.40),
				Vector2(0.77, 0.40),
				Vector2(0.77, 0.50),
				Vector2(0.83, 0.50),
				Vector2(0.83, 0.43),
				Vector2(0.90, 0.43),
				Vector2(0.90, 0.73),
				Vector2(0.83, 0.73),
				Vector2(0.83, 0.66),
				Vector2(0.77, 0.66),
				Vector2(0.77, 0.76),
				Vector2(0.40, 0.76),
				Vector2(0.30, 0.66),
				Vector2(0.22, 0.66),
			],
			10.0,
			true,
		)
		_stroke(cell, [Vector2(0.10, 0.44), Vector2(0.10, 0.68)], 10.0)
		_stroke(cell, [Vector2(0.10, 0.56), Vector2(0.22, 0.56)], 10.0)
		_stroke(cell, [Vector2(0.52, 0.31), Vector2(0.52, 0.2)], 10.0)
		_stroke(cell, [Vector2(0.40, 0.2), Vector2(0.64, 0.2)], 10.0)


	func _thermometer(cell: int) -> void:
		_stroke(cell, [Vector2(0.45, 0.14), Vector2(0.45, 0.62)], 17.0)
		_dot(cell, Vector2(0.45, 0.65), 0.13)

		for height in [0.18, 0.31, 0.44]:
			_stroke(cell, [Vector2(0.52, height), Vector2(0.7, height)], 9.0)

		_stroke(
			cell,
			[
				Vector2(0.1, 0.88),
				Vector2(0.23, 0.81),
				Vector2(0.36, 0.88),
				Vector2(0.5, 0.81),
				Vector2(0.64, 0.88),
				Vector2(0.77, 0.81),
				Vector2(0.9, 0.88),
			],
			9.0,
		)


	func _oil(cell: int) -> void:
		_stroke(
			cell,
			[
				Vector2(0.20, 0.46),
				Vector2(0.62, 0.46),
				Vector2(0.62, 0.72),
				Vector2(0.32, 0.72),
				Vector2(0.20, 0.58),
			],
			10.0,
			true,
		)
		_stroke(cell, [Vector2(0.62, 0.55), Vector2(0.9, 0.36)], 10.0)
		_stroke(cell, [Vector2(0.20, 0.50), Vector2(0.08, 0.40)], 10.0)
		_stroke(cell, [Vector2(0.32, 0.46), Vector2(0.32, 0.34), Vector2(0.50, 0.34), Vector2(0.50, 0.46)], 10.0)
		_dot(cell, Vector2(0.88, 0.62), 0.07)


	func _steering(cell: int) -> void:
		_ring(cell, Vector2(0.5, 0.5), 0.36, 12.0)
		_dot(cell, Vector2(0.5, 0.52), 0.1)
		_stroke(cell, [Vector2(0.15, 0.46), Vector2(0.5, 0.52), Vector2(0.85, 0.46)], 10.0)
		_stroke(cell, [Vector2(0.5, 0.52), Vector2(0.5, 0.86)], 10.0)


	func _gearbox(cell: int) -> void:
		for across in [0.24, 0.5, 0.76]:
			_stroke(cell, [Vector2(across, 0.26), Vector2(across, 0.74)], 9.0)
			_dot(cell, Vector2(across, 0.22), 0.08)
			_dot(cell, Vector2(across, 0.78), 0.08)

		_stroke(cell, [Vector2(0.24, 0.5), Vector2(0.76, 0.5)], 9.0)


	func _axle(cell: int) -> void:
		for left in [0.06, 0.78]:
			draw_rect(Rect2(_u(cell, left, 0.24), Vector2(0.16, 0.52) * 128.0), INK)

		_stroke(cell, [Vector2(0.22, 0.5), Vector2(0.78, 0.5)], 12.0)
		_dot(cell, Vector2(0.5, 0.5), 0.13)


	func _suspension(cell: int) -> void:
		_stroke(cell, [Vector2(0.26, 0.13), Vector2(0.74, 0.13)], 12.0)
		_stroke(
			cell,
			[
				Vector2(0.5, 0.13),
				Vector2(0.5, 0.2),
				Vector2(0.69, 0.28),
				Vector2(0.31, 0.39),
				Vector2(0.69, 0.5),
				Vector2(0.31, 0.61),
				Vector2(0.69, 0.72),
				Vector2(0.5, 0.8),
				Vector2(0.5, 0.87),
			],
			9.0,
		)
		_stroke(cell, [Vector2(0.26, 0.87), Vector2(0.74, 0.87)], 12.0)


	func _tyre(cell: int) -> void:
		_arc(cell, Vector2(0.5, 0.46), 0.34, 125.0, 415.0, 11.0)
		_stroke(cell, [Vector2(0.18, 0.88), Vector2(0.82, 0.88)], 9.0)

		for across in [0.32, 0.5, 0.68]:
			_stroke(cell, [Vector2(across, 0.88), Vector2(across, 0.78)], 9.0)

		_stroke(cell, [Vector2(0.5, 0.26), Vector2(0.5, 0.5)], 12.0)
		_dot(cell, Vector2(0.5, 0.63), 0.065)

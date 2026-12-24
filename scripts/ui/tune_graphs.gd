class_name TuneGraphs
extends RefCounted

const STOCK_ALPHA: float = 0.32

const NOW: Color = HudStyle.ACCENT
const OTHER: Color = Color(HudStyle.INK, 0.92)

const STOCK_NOW: Color = Color(HudStyle.ACCENT, STOCK_ALPHA)
const STOCK_OTHER: Color = Color(HudStyle.INK, STOCK_ALPHA)

const SOFT: Color = Color(HudStyle.INK, 0.6)

const SAMPLES: int = 72

const SURFACES: Array[StringName] = [&"asphalt", &"gravel", &"dirt", &"grass", &"sand", &"mud"]


static func of(tab: String, stock: CarBuild, now: CarBuild) -> Dictionary:
	match tab:
		"Engine":
			return _engine(stock, now)

		"Gearbox":
			return _gears(stock, now)

		"Drivetrain":
			return _layout(now)

		"Suspension":
			return _springs(stock, now)

		"Dampers":
			return _dampers(stock, now)

		"Tires":
			return _surfaces(stock, now)

		"Wheels":
			return _wheels(stock, now)

		"Brakes":
			return _stopping(stock, now)

	return _downforce(stock, now)


static func _line(points: PackedVector2Array, color: Color, wide: float = 2.0) -> Dictionary:
	return { "points": points, "color": color, "width": wide }


static func _differs(held: Array[Dictionary], made: Array[Dictionary]) -> bool:
	for i in made.size():
		if held[i]["points"] != made[i]["points"]:
			return true

	return false


static func _highest(points: PackedVector2Array) -> Vector2:
	var best: Vector2 = points[0]

	for point in points:
		if point.y > best.y:
			best = point

	return best


static func _engine(stock: CarBuild, now: CarBuild) -> Dictionary:
	var right: float = ceilf(
		maxf(stock.engine.rev_limiter_rpm, now.engine.rev_limiter_rpm) / 1000.0
	)
	var span := Vector2(0.0, right * 1000.0)

	var held: Array[Dictionary] = []
	var made: Array[Dictionary] = []

	for build in [stock, now]:
		var engine: EngineConfig = build.engine
		var torque := PackedVector2Array()
		var power := PackedVector2Array()

		for i in SAMPLES + 1:
			var rpm: float = lerpf(engine.idle_rpm, engine.rev_limiter_rpm, float(i) / SAMPLES)
			var nm: float = engine.torque_nm(rpm, engine.boost)

			torque.append(Vector2(rpm, nm))
			power.append(Vector2(rpm, nm * rpm / CarFigures.NM_RPM_PER_KW * CarFigures.KW_TO_HP))

		if build == stock:
			held = [_line(torque, STOCK_OTHER, 1.6), _line(power, STOCK_NOW, 1.6)]
		else:
			made = [_line(torque, OTHER, 2.4), _line(power, NOW, 2.4)]

	made[1]["fill"] = true

	var pull: Vector2 = _highest(made[0]["points"])
	var peak: Vector2 = _highest(made[1]["points"])
	var tuned: bool = _differs(held, made)

	var top: float = maxf(pull.y, peak.y)
	if tuned:
		top = maxf(top, maxf(_highest(held[0]["points"]).y, _highest(held[1]["points"]).y))

	return {
		"title": "Power and torque",
		"x": span,
		"y": Vector2(0.0, top * 1.1),
		"x_unit": "rpm",
		"series": held + made if tuned else made,
		"tags": [
			[peak, "%d hp" % roundi(peak.y), NOW, true],
			[pull, "%d Nm" % roundi(pull.y), OTHER, true],
		],
		"legend": [["Stock", STOCK_OTHER]] if tuned else [],
	}


static func _speed(build: CarBuild, gear: int, rpm: float) -> float:
	var ratio: float = absf(build.drivetrain.gear_ratios[gear]) * build.drivetrain.final_drive_ratio
	var mps: float = rpm / CarFigures.RAD_S_TO_RPM / maxf(ratio, 0.01) * CarFigures.rolling_radius(
		build
	)

	return mps * GameSettings.speed_per_mps()


static func _sawtooth(build: CarBuild) -> PackedVector2Array:
	var shift: float = build.drivetrain.auto_upshift_rpm
	var path := PackedVector2Array([Vector2.ZERO])
	var last: int = build.drivetrain.gear_ratios.size() - 1

	for gear in range(2, last + 1):
		var rpm: float = shift if gear < last else build.engine.rev_limiter_rpm

		if gear > 2:
			path.append(Vector2(path[-1].x, _rpm_in(build, gear, path[-1].x)))

		path.append(Vector2(_speed(build, gear, rpm), rpm))

	return path


static func _gears(stock: CarBuild, now: CarBuild) -> Dictionary:
	var held: Array[Dictionary] = [_line(_sawtooth(stock), STOCK_OTHER, 1.6)]
	var made: Array[Dictionary] = [_line(_sawtooth(now), NOW, 2.4)]
	var tuned: bool = _differs(held, made)

	var path: PackedVector2Array = made[0]["points"]
	var far: float = path[-1].x
	if tuned:
		far = maxf(far, held[0]["points"][-1].x)

	var tags: Array = []
	for i in range(1, path.size(), 2):
		tags.append([path[i], str(tags.size() + 1), SOFT, false])

	var high: float = maxf(stock.engine.rev_limiter_rpm, now.engine.rev_limiter_rpm)

	return {
		"title": "Speed in each gear",
		"x": Vector2(0.0, far * 1.02),
		"y": Vector2(0.0, high * 1.14),
		"ticks": 4,
		"snap": false,
		"x_unit": GameSettings.speed_unit(),
		"series": held + made if tuned else made,
		"tags": tags,
		"legend": [["Stock", STOCK_OTHER]] if tuned else [],
	}


static func _rpm_in(build: CarBuild, gear: int, shown_speed: float) -> float:
	var mps: float = shown_speed / GameSettings.speed_per_mps()

	return CarFigures.rpm_at(build, gear, mps)


static func _layout(now: CarBuild) -> Dictionary:
	var front: float = 0.0
	if now.driven[0]:
		front = now.drivetrain.center_front_torque_share if now.driven[1] else 1.0

	var names: Array[String] = []
	var types: Array[DifferentialConfig.Type] = []

	for diff in [
		now.drivetrain.front_differential,
		now.drivetrain.rear_differential,
		now.drivetrain.center_differential,
	]:
		var type: DifferentialConfig.Type = DifferentialConfig.Type.OPEN
		if diff != null:
			type = diff.type

		types.append(type)

		match type:
			DifferentialConfig.Type.OPEN:
				names.append(TuneCatalog.DIFFS[0])

			DifferentialConfig.Type.LOCKED:
				names.append(TuneCatalog.DIFFS[2])

			_:
				names.append(TuneCatalog.DIFFS[1])

	return {
		"kind": "layout",
		"title": "Torque split",
		"front": front,
		"rear": 1.0 - front,
		"driven": now.driven,
		"diffs": names,
		"types": types,
	}


static func _springs(stock: CarBuild, now: CarBuild) -> Dictionary:
	var held: Array[Dictionary] = []
	var made: Array[Dictionary] = []

	var span := Vector2(0.0, 0.0)
	var top: float = 1.0

	for build in [stock, now]:
		for end in 2:
			var config: SuspensionConfig = build.suspension[end]
			var points := PackedVector2Array()

			var most: float = config.wheel_rate() * config.travel_m() / 500.0

			for i in SAMPLES + 1:
				var travel: float = config.travel_m() * i / SAMPLES
				var force: float = config.wheel_rate() * travel + config.bump_stop_force(travel)
				var moved: float = (travel - config.alignment_compression) * 1000.0

				if force / 1000.0 > most:
					break

				points.append(Vector2(moved, force / 1000.0))
				span = Vector2(minf(span.x, moved), maxf(span.y, moved))
				top = maxf(top, force / 1000.0)

			if build == stock:
				held.append(_line(points, STOCK_NOW if end == 0 else STOCK_OTHER, 1.6))
			else:
				made.append(_line(points, NOW if end == 0 else OTHER, 2.4))

	var tuned: bool = _differs(held, made)

	return {
		"title": "Spring load (kN)",
		"x": span,
		"y": Vector2(0.0, top * 1.05),
		"x_unit": "mm",
		"series": held + made if tuned else made,
		"marks": [[0.0, "Ride height", 1.0]],
		"legend": _ends(tuned),
	}


static func _ends(tuned: bool) -> Array:
	var legend: Array = [["Front", NOW], ["Rear", OTHER]]
	if tuned:
		legend.append(["Stock", STOCK_OTHER])

	return legend


static func _dampers(stock: CarBuild, now: CarBuild) -> Dictionary:
	var held: Array[Dictionary] = []
	var made: Array[Dictionary] = []
	var top: float = 1.0

	for build in [stock, now]:
		for end in 2:
			var config: SuspensionConfig = build.suspension[end]
			var points := PackedVector2Array()

			for i in SAMPLES + 1:
				var speed: float = lerpf(-3.0, 3.0, float(i) / SAMPLES)
				var force: float = config.damper_force(speed) / 1000.0

				points.append(Vector2(speed, force))
				top = maxf(top, absf(force))

			if build == stock:
				held.append(_line(points, STOCK_NOW if end == 0 else STOCK_OTHER, 1.6))
			else:
				made.append(_line(points, NOW if end == 0 else OTHER, 2.4))

	var tuned: bool = _differs(held, made)

	return {
		"title": "Damper force (kN)",
		"x": Vector2(-3.0, 3.0),
		"y": Vector2(-top * 1.05, top * 1.05),
		"x_unit": "m/s",
		"series": held + made if tuned else made,
		"marks": [[0.0, "Rebound", 1.0], [0.0, "Bump", 0.0]],
		"legend": _ends(tuned),
	}


static func _corner_load(build: CarBuild, end: int) -> float:
	var share: float = build.front_weight if end == 0 else 1.0 - build.front_weight

	return build.chassis.vehicle_mass * CarFigures.GRAVITY * share * 0.5


static func _surfaces(stock: CarBuild, now: CarBuild) -> Dictionary:
	var names: Array[String] = []
	var bars: Array = []

	var road: float = 1.0
	var top: float = 100.0

	for key in SURFACES:
		var surface: SurfaceType = SurfaceType.preset(key)
		var group: Array[float] = []

		for build in [stock, now]:
			var total: float = 0.0
			for end in 2:
				var tire: Tire = build.tires[end]
				var load_n: float = _corner_load(build, end)
				total += tire.peak_lateral_force_n(load_n, tire.surface_grip(surface)) / load_n

			group.append(total * 0.5)

		if bars.is_empty():
			road = group[0]

		for i in group.size():
			group[i] *= 100.0 / road
			top = maxf(top, group[i])

		names.append(surface.label)
		bars.append(group)

	return { "kind": "rows", "title": "Grip by surface", "names": names, "bars": bars, "most": top }


static func _wheels(stock: CarBuild, now: CarBuild) -> Dictionary:
	var tuned: bool = false

	for end in 2:
		var before: SuspensionConfig = stock.suspension[end]
		var after: SuspensionConfig = now.suspension[end]

		if not is_equal_approx(before.wheel_radius, after.wheel_radius):
			tuned = true

		if not is_equal_approx(before.wheel_width, after.wheel_width):
			tuned = true

	return {
		"kind": "wheels",
		"title": "Tire size",
		"stock": stock.suspension,
		"now": now.suspension,
		"legend": [["Stock", NOW]] if tuned else [],
	}


static func _one_line(
	title: String,
	x: Vector2,
	y: Vector2,
	held: PackedVector2Array,
	made: PackedVector2Array,
) -> Dictionary:
	var before: Dictionary = _line(held, STOCK_OTHER, 1.6)
	var after: Dictionary = _line(made, NOW, 2.4)
	after["fill"] = true

	var tuned: bool = held != made

	return {
		"title": title,
		"x": x,
		"y": y,
		"x_unit": GameSettings.speed_unit(),
		"series": [before, after] if tuned else [after],
		"legend": [["Stock", STOCK_OTHER]] if tuned else [],
	}


static func _stopping(stock: CarBuild, now: CarBuild) -> Dictionary:
	var lines: Array[PackedVector2Array] = []
	var top: float = 10.0
	var most_mps: float = 55.0

	for build in [stock, now]:
		var points := PackedVector2Array([Vector2.ZERO])

		for i in range(1, 12):
			var mps: float = most_mps * i / 11.0
			var metres: float = CarFigures.braking_m(build, mps)

			points.append(Vector2(mps * GameSettings.speed_per_mps(), metres))
			top = maxf(top, metres)

		lines.append(points)

	var x := Vector2(0.0, most_mps * GameSettings.speed_per_mps())

	return _one_line("Stopping distance (m)", x, Vector2(0.0, top * 1.05), lines[0], lines[1])


static func _downforce(stock: CarBuild, now: CarBuild) -> Dictionary:
	var lines: Array[PackedVector2Array] = []
	var reach := Vector2(0.0, 1.0)
	var most_mps: float = 80.0

	for build in [stock, now]:
		var points := PackedVector2Array()

		for i in SAMPLES + 1:
			var mps: float = most_mps * i / SAMPLES
			var force: float = CarFigures.downforce_n(build, mps) / 1000.0

			points.append(Vector2(mps * GameSettings.speed_per_mps(), force))
			reach = Vector2(minf(reach.x, force), maxf(reach.y, force))

		lines.append(points)

	var x := Vector2(0.0, most_mps * GameSettings.speed_per_mps())

	return _one_line("Downforce (kN)", x, reach * 1.05, lines[0], lines[1])

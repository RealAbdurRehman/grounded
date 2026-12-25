class_name CarScraping
extends RefCounted

const SPARK_FRICTION: float = 0.35

const LEAST_SPARK_W: float = 700.0
const WATTS_PER_SPARK: float = 20.0

const MOST_SPARKS_PER_S: float = 1500.0
const MOST_PER_TICK: int = 26

const SPARK_FROM_MPS: float = 3.0
const SPARK_FULL_MPS: float = 11.0

const SPARKS_PER_S: float = 2200.0
const SPARK_RESERVE: float = 120.0

const SHORTEST_PULSE_S: float = 0.025
const LONGEST_PULSE_S: float = 0.12

const QUIETEST_PULSE: float = 0.08
const LOUDEST_PULSE: float = 2.8

const SPIT_CHANCE: float = 0.04

const STRAY_CHANCE: float = 0.36
const STRAY_SCATTER: float = 3.5
const GLINT_CHANCE: float = 0.4

const HIT_MPS: float = 1.5
const HIT_FULL_MPS: float = 7.0

const SPARKS_PER_CLOSING_MPS: float = 24.0
const SPARKS_PER_SLIDE_MPS: float = 6.0

const MOST_BURST: int = 300
const BURSTS_PER_S: float = 700.0
const BURST_RESERVE: float = 440.0

const FAN_MPS: float = 2.5

const RUB_FROM_MPS: float = 0.4
const RUB_FROM_N: float = 150.0

const MOST_RUB_N: float = 25000.0

const FULL_WEAR_J: float = 60000.0
const FULL_WEAR_M: float = 24.0

const RUB_EVERY_TICKS: int = 4

const FORCE_SMOOTH_S: float = 0.05
const FORGET_S: float = 0.15

const SEPARATING_MPS: float = 0.05

const FLOOR_NORMAL_Y: float = 0.7
const WALL_NORMAL_Y: float = 0.5

const GROUND_REFRESH_S: float = 0.1
const GROUND_REACH_M: float = 5.0

const TRIM_SPARKS: float = 0.45
const TRIM_WORDS: Array[String] = ["Bumper", "Mirror", "Spoiler"]

const PANEL_CONTACTS: int = 6
const PANEL_DRAG_G: float = 16.0

const RIM_FLAT_FROM: float = 0.8

const RIM_FROM: float = 0.6
const RIM_FULL: float = 0.85

const RIM_ROLLING_SLIP: float = 0.05

const DUST_FROM_MPS: float = 2.0
const DUST_PER_S: float = 18.0


class Spot extends RefCounted:
	var seen_s: float = -INF

	var force_n: float = 0.0
	var owed_sparks: float = 0.0
	var owed_dust: float = 0.0

	var ground: Plane
	var ground_s: float = -INF

	var pulse: float = 1.0
	var pulse_until_s: float = -INF
	var jet: Vector3 = Vector3.ZERO


class Touch extends RefCounted:
	var points: PackedVector3Array = PackedVector3Array()
	var weights: PackedFloat32Array = PackedFloat32Array()

	var impulse_ns: float = 0.0

	var normal: Vector3 = Vector3.ZERO
	var slide: Vector3 = Vector3.ZERO
	var closing_mps: float = 0.0

	var surface: SurfaceType
	var spark_share: float = 1.0


var sparks: ScrapeSparks
var paint: PaintScrapes

var _vehicle: RoadCar
var _own_sparks: bool = true

var _spots: Dictionary = { }
var _pieces: Dictionary[MeshInstance3D, CarDeformer.Piece] = { }

var _was_moving: Vector3 = Vector3.ZERO
var _was_spinning: Vector3 = Vector3.ZERO

var _clock_s: float = 0.0
var _ticks: int = 0

var _spare_sparks: float = SPARK_RESERVE
var _spare_burst: float = BURST_RESERVE

var rub_power_w: float = 0.0
var rub_speed_mps: float = 0.0

var _rub_sum_w: float = 0.0
var _rub_fast_mps: float = 0.0


func _init(vehicle: RoadCar, shared_sparks: ScrapeSparks = null) -> void:
	_vehicle = vehicle

	paint = PaintScrapes.new(vehicle.deformer)

	_own_sparks = shared_sparks == null
	if not _own_sparks:
		sparks = shared_sparks
		return

	sparks = ScrapeSparks.new()
	vehicle.add_child(sparks)
	sparks.warm(paint.overlay())


func step(delta: float) -> void:
	_clock_s += delta
	_ticks += 1
	_rub_sum_w = 0.0
	_rub_fast_mps = 0.0
	_spare_sparks = minf(_spare_sparks + SPARKS_PER_S * delta, SPARK_RESERVE)
	_spare_burst = minf(_spare_burst + BURSTS_PER_S * delta, BURST_RESERVE)

	_body(delta)
	_panels(delta)
	_wheels(delta)

	paint.step(_ticks % RUB_EVERY_TICKS == 0)

	if _own_sparks:
		sparks.settle(delta)

	rub_power_w = _rub_sum_w
	rub_speed_mps = _rub_fast_mps

	_was_moving = _vehicle.linear_velocity
	_was_spinning = _vehicle.angular_velocity


func repair() -> void:
	_spots.clear()
	paint.clear()

	if _own_sparks:
		sparks.clear()


func _body(delta: float) -> void:
	var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(_vehicle.get_rid())
	if state == null:
		return

	var touches: Dictionary = _read(state, _vehicle, _vehicle.damage.impulse_scale)

	for key: Array in touches:
		var touch: Touch = touches[key]
		var trim: bool = _is_trim(key[0])

		if trim:
			touch.spark_share = TRIM_SPARKS

		var arm: Vector3 = (touch.points[0] - _vehicle.global_transform * _vehicle.center_of_mass)
		var before: Vector3 = _was_moving + _was_spinning.cross(arm)
		touch.closing_mps = maxf(touch.closing_mps, -before.dot(touch.normal))

		_scrape(key, touch, delta)
		_rub_body(key, touch, delta)


func _read(state: PhysicsDirectBodyState3D, body: RigidBody3D, scale: float) -> Dictionary:
	var touches: Dictionary = { }

	for i in range(state.get_contact_count()):
		var other: Object = state.get_contact_collider_object(i)
		if other == null or other is LostWheel or other == _vehicle:
			continue

		var normal: Vector3 = state.get_contact_local_normal(i)
		var at: Vector3 = state.get_contact_local_position(i)

		var own: Vector3 = state.get_velocity_at_local_position(at - body.global_position)
		var moving: Vector3 = own - state.get_contact_collider_velocity_at_position(i)

		var parting: float = moving.dot(normal)

		var impulse: float = absf(state.get_contact_impulse(i).dot(normal)) * scale
		if impulse <= 0.0 and parting > SEPARATING_MPS:
			continue

		var key: Array = [state.get_contact_local_shape(i), other.get_instance_id()]

		var touch: Touch = touches.get(key)
		if touch == null:
			touch = Touch.new()
			touch.surface = _surface_of(other.get_instance_id(), normal, at)
			touches[key] = touch

		var weight: float = impulse + 0.5

		touch.points.append(at + own * state.step)
		touch.weights.append(weight)

		touch.impulse_ns += impulse
		touch.normal += normal * weight
		touch.slide += (moving - normal * parting) * weight
		touch.closing_mps = maxf(touch.closing_mps, -parting)

	for touch: Touch in touches.values():
		var total: float = 0.0
		for weight in touch.weights:
			total += weight

		touch.normal = touch.normal.normalized()
		touch.slide /= total

	return touches


func _surface_of(id: int, normal: Vector3, point: Vector3) -> SurfaceType:
	var surface: SurfaceType = SurfaceType.at(id, point)

	if absf(normal.y) < WALL_NORMAL_Y and surface == SurfaceType.preset(&"asphalt"):
		return SurfaceType.preset(&"concrete")

	return surface


func _is_trim(shape: int) -> bool:
	var node: CollisionShape3D = _shape(shape)

	return node != null and _names_trim(node.name)


func _shape(index: int) -> CollisionShape3D:
	return _vehicle.shape_owner_get_owner(_vehicle.shape_find_owner(index)) as CollisionShape3D


func _names_trim(text: String) -> bool:
	for word in TRIM_WORDS:
		if text.contains(word):
			return true

	return false


func _spot(key: Variant) -> Spot:
	var spot: Spot = _spots.get(key)
	if spot == null:
		spot = Spot.new()
		_spots[key] = spot

	return spot


func _scrape(key: Variant, touch: Touch, delta: float) -> void:
	var spot: Spot = _spot(key)

	var fresh: bool = _clock_s - spot.seen_s > FORGET_S
	spot.seen_s = _clock_s

	var force_now: float = minf(touch.impulse_ns / delta, MOST_RUB_N)

	if fresh:
		spot.force_n = force_now
		spot.owed_sparks = 0.0
		spot.owed_dust = 0.0
	else:
		spot.force_n = lerpf(spot.force_n, force_now, 1.0 - exp(-delta / FORCE_SMOOTH_S))

	var rubbing_at: Vector3 = _point_of(touch)
	if WaterArea.level_at(rubbing_at) > rubbing_at.y:
		return

	var slide_mps: float = touch.slide.length()
	var share: float = touch.surface.spark_scale * touch.spark_share

	_rub_sum_w += SPARK_FRICTION * spot.force_n * slide_mps * lerpf(0.3, 1.0, touch.surface.spark_scale)
	_rub_fast_mps = maxf(_rub_fast_mps, slide_mps)

	if share > 0.0 and slide_mps > SPARK_FROM_MPS:
		if _clock_s >= spot.pulse_until_s:
			_chatter(spot, slide_mps, share)

		var power: float = SPARK_FRICTION * spot.force_n * slide_mps
		var rate: float = (
			clampf((power - LEAST_SPARK_W) / WATTS_PER_SPARK, 0.0, MOST_SPARKS_PER_S)
			* share * smoothstep(SPARK_FROM_MPS, SPARK_FULL_MPS, slide_mps)
		)

		spot.owed_sparks = minf(spot.owed_sparks + rate * spot.pulse * delta, MOST_PER_TICK * 2.0)

		var count: int = mini(int(spot.owed_sparks), MOST_PER_TICK)
		spot.owed_sparks -= float(count)

		count = mini(count, int(_spare_sparks))
		_spare_sparks -= float(count)

		if count > 0:
			_spray(spot, touch, count, delta)

	if fresh and share > 0.0 and touch.closing_mps > HIT_MPS:
		_hit(spot, touch, share, delta)

	if touch.surface.spray != null and slide_mps > DUST_FROM_MPS:
		spot.owed_dust += DUST_PER_S * delta * smoothstep(DUST_FROM_MPS, 12.0, slide_mps)

		while spot.owed_dust >= 1.0:
			spot.owed_dust -= 1.0
			_raise_dust(spot, touch, delta)


func _chatter(spot: Spot, slide_mps: float, share: float) -> void:
	var swing: float = randf()

	spot.pulse_until_s = _clock_s + randf_range(SHORTEST_PULSE_S, LONGEST_PULSE_S)
	spot.pulse = lerpf(QUIETEST_PULSE, LOUDEST_PULSE, swing * swing)
	spot.jet = Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 0.7), randf_range(-1.0, 1.0)) * (
		slide_mps * 0.03
	)

	if randf() < SPIT_CHANCE * share:
		spot.owed_sparks += randf_range(3.0, 5.0)


func _spray(spot: Spot, touch: Touch, count: int, delta: float) -> void:
	var ground: Plane = _ground_under(spot, touch)

	var slide: Vector3 = touch.slide
	var slide_mps: float = slide.length()
	var normal: Vector3 = touch.normal

	var heat: float = clampf(0.82 + slide_mps * 0.01, 0.0, 1.05)
	var scatter: float = 0.2 + slide_mps * 0.025

	var on_floor: bool = normal.y > WALL_NORMAL_Y
	var across: Vector3 = slide.cross(normal).normalized()
	var spread_mps: float = 1.0 + slide_mps * 0.16

	for i in range(count):
		var at: Vector3 = _point_of(touch)
		var back_s: float = randf() * delta

		var carried: float = randf_range(0.42, 0.88)
		var wild: float = 1.0

		if randf() < STRAY_CHANCE:
			carried = randf_range(0.1, 0.45)
			wild = STRAY_SCATTER

		var velocity: Vector3 = slide * carried + spot.jet * randf_range(0.4, 1.0)
		velocity += Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0)) * (
			scatter * wild * randf()
		)

		if on_floor:
			velocity += across * (randfn(0.0, 0.5) * spread_mps)
		else:
			velocity += Vector3.UP * (randf_range(-0.7, 1.0) * spread_mps)

		var leaving: float = (
			randf_range(0.1, 0.6 + slide_mps * 0.06)
			if on_floor
			else randf_range(-0.05, 0.2)
		)
		velocity += normal * (leaving - velocity.dot(normal))

		sparks.emit(
			at + normal * 0.012 - slide * back_s,
			velocity,
			ground,
			heat * randf_range(0.75, 1.2),
			back_s,
		)

	if randf() < GLINT_CHANCE:
		var back_s: float = randf() * delta
		sparks.glint(_point_of(touch) + normal * 0.02 - slide * back_s, slide, ground, heat, back_s)


func _hit(spot: Spot, touch: Touch, share: float, delta: float) -> void:
	var slide_mps: float = touch.slide.length()

	var count: int = mini(
		int(
			(
				(touch.closing_mps - HIT_MPS) * SPARKS_PER_CLOSING_MPS
				+ slide_mps * SPARKS_PER_SLIDE_MPS
			)
			* share * smoothstep(HIT_MPS, HIT_FULL_MPS, touch.closing_mps),
		),
		mini(MOST_BURST, int(_spare_burst)),
	)

	if count <= 0:
		return

	_spare_burst -= float(count)

	var ground: Plane = _ground_under(spot, touch)
	var normal: Vector3 = touch.normal
	var fan_mps: float = FAN_MPS + touch.closing_mps * 0.4 + slide_mps * 0.15

	for i in range(count):
		var around := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0))
		around = (around - normal * around.dot(normal)).normalized()

		var way: Vector3 = (around + normal * randf_range(0.0, 0.35)).normalized()

		var velocity: Vector3 = (
			touch.slide * randf_range(0.1, 0.85) + way * (fan_mps * randf_range(0.25, 1.0))
			+ Vector3.UP * (fan_mps * randf_range(0.0, 0.3))
		)

		var back_s: float = randf() * delta

		sparks.emit(
			_point_of(touch) + normal * 0.03 + way * randf_range(0.0, 0.32),
			velocity,
			ground,
			randf_range(0.75, 1.2),
			back_s,
			randf_range(0.9, 1.7),
		)

	sparks.glint(_point_of(touch) + normal * 0.03, touch.slide * 0.9, ground, 1.0, 0.0)


func _point_of(touch: Touch) -> Vector3:
	var first: int = randi() % touch.points.size()
	var at: Vector3 = touch.points[first]

	if touch.points.size() > 1:
		var second: int = randi() % touch.points.size()
		at = at.lerp(touch.points[second], randf() * 0.5)

	return at + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.008


func _ground_under(spot: Spot, touch: Touch) -> Plane:
	var at: Vector3 = touch.points[0]

	if touch.normal.y > FLOOR_NORMAL_Y:
		return Plane(touch.normal, at)

	if _clock_s - spot.ground_s > GROUND_REFRESH_S:
		spot.ground_s = _clock_s

		var from: Vector3 = at + touch.normal * 0.15
		var query := PhysicsRayQueryParameters3D.create(
			from,
			from + Vector3.DOWN * GROUND_REACH_M,
			_vehicle.wheels[0].collision_mask,
			[_vehicle.get_rid()],
		)
		var hit: Dictionary = _vehicle.get_world_3d().direct_space_state.intersect_ray(query)

		spot.ground = (
			Plane(Vector3.UP, at + Vector3.DOWN * GROUND_REACH_M)
			if hit.is_empty()
			else Plane(hit["normal"] as Vector3, hit["position"] as Vector3)
		)

	return spot.ground


func _raise_dust(spot: Spot, touch: Touch, delta: float) -> void:
	var style: SprayStyle = touch.surface.spray
	var spray: TerrainSpray = _vehicle.terrain_spray

	if style.dust <= 0.0 or spray == null:
		return

	var at: Vector3 = _point_of(touch)
	var ground: Plane = _ground_under(spot, touch)
	var back_s: float = randf() * delta

	var velocity: Vector3 = touch.slide * randf_range(0.2, 0.5) + touch.normal * randf_range(
		0.2,
		0.9,
	)

	spray.dust.add(
		style,
		at + Vector3.UP * (style.dust_size_m * 0.3) - touch.slide * back_s,
		velocity,
		Atmosphere.wind_at(at),
		ground.project(at).y,
		style.dust_size_m * randf_range(0.6, 0.9),
		style.dust_growth_m * randf_range(0.5, 0.8),
		style.dust_life_s * randf_range(0.5, 0.8),
		clampf(style.dust_opacity * style.dust * 0.8, 0.0, 1.0),
		back_s,
	)


func _rub_body(key: Variant, touch: Touch, delta: float) -> void:
	var amount: float = _wear_of(key, touch, delta)
	if amount <= 0.0 or not GameSettings.body_damage():
		return

	var to_car: Transform3D = _vehicle.global_transform.affine_inverse()

	var normal: Vector3 = to_car.basis * touch.normal
	var along: Vector3 = to_car.basis * touch.slide.normalized()

	var share: float = amount / sqrt(float(touch.points.size()))
	var pieces: Array[CarDeformer.Piece] = _attached_pieces()

	for point in touch.points:
		paint.rub(to_car * point, normal, along, share, touch.surface.stain, 0, pieces)


func _attached_pieces() -> Array[CarDeformer.Piece]:
	var loose: Dictionary[MeshInstance3D, bool] = { }

	if _vehicle.panel_damage != null:
		for panel in _vehicle.panel_damage.panels:
			if panel.body != null:
				for node in panel.nodes:
					loose[node] = true

	var attached: Array[CarDeformer.Piece] = []

	for piece in _vehicle.deformer.pieces:
		if is_instance_valid(piece.node) and not loose.has(piece.node):
			attached.append(piece)

	return attached


func _wear_of(key: Variant, touch: Touch, delta: float) -> float:
	var spot: Spot = _spot(key)

	var slide_mps: float = touch.slide.length()
	if slide_mps < RUB_FROM_MPS or spot.force_n < RUB_FROM_N:
		return 0.0

	var rate: float = maxf(spot.force_n * slide_mps / FULL_WEAR_J, slide_mps / FULL_WEAR_M)

	return rate * delta * touch.surface.scuff_scale


func _panels(delta: float) -> void:
	var damage: PanelDamage = _vehicle.panel_damage
	if damage == null:
		return

	for panel in damage.panels:
		var body: RigidBody3D = panel.body
		if body == null:
			continue

		if not body.contact_monitor:
			body.contact_monitor = true
			body.max_contacts_reported = PANEL_CONTACTS

			continue

		var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
		if state == null or state.get_contact_count() == 0:
			continue

		var trim: bool = _names_trim(panel.def.panel_name)
		var touches: Dictionary = _read(state, body, 1.0)

		for found: Array in touches:
			var touch: Touch = touches[found]
			var key: Array = [body.get_instance_id(), found[1]]

			if trim:
				touch.spark_share = TRIM_SPARKS

			touch.impulse_ns = maxf(
				touch.impulse_ns,
				panel.def.mass_kg * 9.81 * PANEL_DRAG_G * delta,
			)

			_scrape(key, touch, delta)
			_rub_panel(key, panel, touch, delta)


func _rub_panel(key: Variant, panel: PanelDamage.PanelState, touch: Touch, delta: float) -> void:
	var amount: float = _wear_of(key, touch, delta)
	if amount <= 0.0 or not GameSettings.body_damage():
		return

	if _pieces.is_empty():
		for piece in _vehicle.deformer.pieces:
			_pieces[piece.node] = piece

	var pieces: Array[CarDeformer.Piece] = []
	var to_piece := Transform3D.IDENTITY

	for i in range(mini(panel.nodes.size(), panel.offsets.size())):
		var piece: CarDeformer.Piece = _pieces.get(panel.nodes[i])
		if piece == null or not is_instance_valid(piece.node):
			continue

		if pieces.is_empty():
			to_piece = (
				panel.body.global_transform * panel.offsets[i] * piece.from_car
			).affine_inverse()

		pieces.append(piece)

	if pieces.is_empty():
		return

	var normal: Vector3 = (to_piece.basis * touch.normal).normalized()
	var along: Vector3 = (to_piece.basis * touch.slide.normalized()).normalized()

	var share: float = amount / sqrt(float(touch.points.size()))

	for point in touch.points:
		paint.rub(
			to_piece * point,
			normal,
			along,
			share,
			touch.surface.stain,
			panel.body.get_instance_id(),
			pieces,
		)


func _wheels(delta: float) -> void:
	for i in range(_vehicle.wheels.size()):
		var wheel: Wheel = _vehicle.wheels[i]
		if not wheel.is_grounded:
			continue

		var power: float = 0.0

		if wheel.detached:
			power = wheel.sliding_power_w
		elif wheel.inflation.flat > RIM_FLAT_FROM:
			power = _rim_power_w(wheel)

		if power <= 0.0:
			continue

		_grind(i, wheel, power, delta)


func _rim_power_w(wheel: Wheel) -> float:
	var squash: float = wheel.normal_load_n / maxf(wheel.tire_stiffness_n_m(), 1.0)
	var down: float = squash / wheel.suspension_config.sidewall_m()

	if down <= RIM_FROM:
		return 0.0

	var slip_mps: float = (
		wheel.sliding_power_w / maxf(wheel.normal_load_n, 1.0)
		+ wheel.ground_speed_mps * RIM_ROLLING_SLIP
	)

	return wheel.normal_load_n * slip_mps * smoothstep(RIM_FROM, RIM_FULL, down) * 2.0


func _grind(index: int, wheel: Wheel, power_w: float, delta: float) -> void:
	var surface: SurfaceType = wheel.surface

	var at: Vector3 = wheel.contact_point
	var normal: Vector3 = wheel.contact_normal

	var moving: Vector3 = RoadCar.velocity_at(_vehicle, at)
	moving -= normal * moving.dot(normal)

	if moving.length() < 0.5:
		return

	var touch := Touch.new()
	touch.points.append(at)
	touch.weights.append(1.0)
	touch.normal = normal
	touch.slide = moving
	touch.surface = surface

	touch.impulse_ns = power_w / (SPARK_FRICTION * moving.length()) * delta

	_scrape(["wheel", index], touch, delta)

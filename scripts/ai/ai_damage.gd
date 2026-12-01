class_name AIDamage
extends Node3D

const MOST_WRECKS: int = 12
const MOST_WRECKS_ON_WEB: int = 6
const KEEP_NEAR_M: float = 40.0

const MOST_CONTACTS: int = 8
const TRIM_EDGE_M: float = 0.13
const GRACE_MS: int = 600

const WEAR_FREE_MPS: float = 3.0
const WEAR_FULL_MPS: float = 22.0

const SCRAPE_FROM_MPS: float = 2.5
const LIVELY_S: float = 4.0


class Kind extends RefCounted:
	var model: AICarModel
	var meshes: Array[ArrayMesh] = []
	var names: Array[String] = []
	var template: CarDeformer
	var ready: bool = false


class Wreck extends RefCounted:
	var holder: Node3D
	var quiet_s: float = 0.0


var effects: AIEffects

var _kinds: Array[Kind] = []

var _of_car: Dictionary[AICar, Kind] = { }
var _colors: Dictionary[AICar, Color] = { }
var _wrecks: Dictionary[AICar, Wreck] = { }

var _threaded: bool = OS.has_feature("threads")


func add_model(model: AICarModel) -> void:
	var kind := Kind.new()
	kind.model = model

	var copies: Dictionary = { }

	for surface in range(model.damage_mesh.get_surface_count()):
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES,
			model.damage_mesh.surface_get_arrays(surface),
		)

		var source: Material = model.damage_mesh.surface_get_material(surface)
		if not copies.has(source):
			copies[source] = source.duplicate()
		mesh.surface_set_material(0, copies[source])

		kind.meshes.append(mesh)
		kind.names.append(
			"GLASS_%d" % surface if source.has_meta(&"glass")
			else "%s_%d" % [source.resource_name.validate_node_name(), surface]
		)

	var body := RigidBody3D.new()
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.position = Vector3(0.0, -600.0, 0.0)
	add_child(body)

	var skin: Node3D = _hang_skin(kind, body)
	kind.template = CarDeformer.new(body, skin)
	kind.template.use_definition(model.spec)
	skin.visible = false

	for piece in kind.template.pieces:
		if not piece.material is ShaderMaterial:
			piece.max_edge_m = TRIM_EDGE_M

	_kinds.append(kind)


func watch(car: AICar, kind: int, color: Color) -> void:
	var sensor := CarDamage.new(car)
	car.max_contacts_reported = MOST_CONTACTS
	sensor.part_hit.connect(_on_hit.bind(car))
	car.damage = sensor

	_of_car[car] = _kinds[kind]
	_colors[car] = color


func forget(car: AICar) -> void:
	repair(car)
	car.damage = null

	_of_car.erase(car)
	_colors.erase(car)


func fresh(car: AICar) -> void:
	if not _of_car.has(car):
		return

	repair(car)
	car.damage.protect(GRACE_MS)


func repair(car: AICar) -> void:
	car.wear = 0.0

	var wreck: Wreck = _wrecks.get(car)
	if wreck == null:
		return

	_wrecks.erase(car)

	car.panel_damage.repair()
	car.wheel_damage.repair()
	car.crash_effects.repair()
	car.deformer.release()

	for wheel in car.wheels:
		wheel.inflation.update(wheel.tire_model, wheel.tire_model.inflation_temp_c, 0.0)

		if wheel.visual_mesh != null:
			wheel.visual_mesh.queue_free()
			wheel.visual_mesh = null

	car.remove_child(wreck.holder)
	wreck.holder.queue_free()

	car.dents = null
	car.deformer = null
	car.wheel_damage = null
	car.panel_damage = null
	car.crash_effects = null
	car.scraping = null
	car.impacts = null
	car.hull_node.shape = car.model.hull


func wreck_count() -> int:
	return _wrecks.size()


func is_prepared() -> bool:
	for kind in _kinds:
		if not kind.ready:
			return false

	return not _kinds.is_empty()


func release() -> void:
	for car in _wrecks:
		car.deformer.release()

	_wrecks.clear()

	for kind in _kinds:
		kind.template.release()

	_of_car.clear()
	_colors.clear()


func step(player: Vehicle, delta: float) -> void:
	_prepare(player)

	for car in _of_car:
		if car.on_rails:
			continue

		car.damage.step()

		if not _wrecks.has(car) and _is_touched(car):
			_wreck(car)

	var bent: bool = false

	for car in _wrecks:
		if car.deformer.has_work():
			car.deformer.on_hold = bent and not _threaded
			bent = true
			car.deformer.step()

		if not car.on_rails:
			_run(car, _wrecks[car], delta)


func update_visuals() -> void:
	for car in _wrecks:
		car.panel_damage.update_visuals()

		for i in range(car.wheels.size()):
			var wheel: Wheel = car.wheels[i]
			if wheel.visual_mesh != null and not wheel.detached:
				wheel.visual_mesh.transform = (
					wheel.transform.affine_inverse() * car.wheel_frame(i, true)
				)


func _run(car: AICar, wreck: Wreck, delta: float) -> void:
	wreck.quiet_s = 0.0 if car.get_contact_count() > 0 else wreck.quiet_s + delta

	var lively: bool = (
		wreck.quiet_s < LIVELY_S or car.crash_effects.is_pouring()
		or car.wheel_damage.needs_watching() or _has_loose(car)
	)

	for wheel in car.wheels:
		lively = lively or wheel.bottomed_mps > WheelDamage.LAND_SAFE_MPS

	if not lively:
		return

	car.wheel_damage.step(delta)
	car.panel_damage.step(delta)
	car.scraping.step(delta)
	car.crash_effects.step(delta)
	car.impacts.step(car.damage.impulse_scale)


func _has_loose(car: AICar) -> bool:
	for panel in car.panel_damage.panels:
		if panel.body != null and not panel.body.sleeping:
			return true

	return false


func _is_touched(car: AICar) -> bool:
	for wheel in car.wheels:
		if wheel.bottomed_mps > WheelDamage.LAND_SAFE_MPS:
			return true

	if car.get_contact_count() == 0:
		return false

	var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(car.get_rid())
	if state == null:
		return false

	for i in range(state.get_contact_count()):
		var at: Vector3 = state.get_contact_local_position(i)
		var moving: Vector3 = (
			state.get_velocity_at_local_position(at - car.global_position)
			- state.get_contact_collider_velocity_at_position(i)
		)
		var normal: Vector3 = state.get_contact_local_normal(i)

		if (moving - normal * moving.dot(normal)).length() > SCRAPE_FROM_MPS:
			return true

	return false


func _prepare(player: Vehicle) -> void:
	for kind in _kinds:
		if kind.ready:
			continue

		if (
			is_instance_valid(player) and player.deformer != null
			and not player.deformer.is_prepared()
		):
			return

		kind.template.step()
		kind.ready = kind.template.is_prepared()

		return


func _on_hit(
		part_name: String,
		points: PackedVector3Array,
		direction: Vector3,
		delta_v: float,
		from_car: bool,
		car: AICar,
) -> void:
	car.wear = minf(car.wear + maxf(delta_v - WEAR_FREE_MPS, 0.0) / WEAR_FULL_MPS, 1.0)

	var gain: float = CarDeformer.CAR_HIT_GAIN if from_car else 1.0
	if delta_v * gain <= CarDeformer.FORGIVEN_DELTA_V_MPS:
		return

	if not _wrecks.has(car):
		_wreck(car)

	if _wrecks.has(car):
		car.deformer.dent(part_name, points, direction, delta_v, from_car)


func _wreck(car: AICar) -> void:
	var kind: Kind = _of_car[car]
	var most: int = MOST_WRECKS_ON_WEB if OS.has_feature("web") else MOST_WRECKS

	if effects == null or not kind.ready or (_wrecks.size() >= most and not _make_room()):
		return

	var wreck := Wreck.new()
	wreck.holder = Node3D.new()
	car.add_child(wreck.holder)

	var skin: Node3D = _hang_skin(kind, wreck.holder)
	var panels: Node3D = _hang_panels(kind, wreck.holder)

	var deformer := CarDeformer.new(car, skin)
	deformer.use_definition(kind.model.spec)
	deformer.copy_pieces(kind.template)
	_paint(deformer, panels, _colors[car])

	car.dents = wreck.holder
	car.deformer = deformer

	for i in range(car.wheels.size()):
		var view := MeshInstance3D.new()
		view.mesh = kind.model.wheel_mesh
		view.layers = 0
		car.wheels[i].add_child(view)
		car.wheels[i].visual_mesh = view

	car.wheel_damage = WheelDamage.new(car, car.wheels, deformer)
	car.wheel_damage.use_definition(kind.model.spec)
	deformer.crashed.connect(car.wheel_damage.on_crash)

	car.crash_effects = CrashEffects.new(car, effects.shards)
	car.crash_effects.use_paint(_colors[car])
	wreck.holder.add_child(car.crash_effects)
	deformer.crashed.connect(car.crash_effects.on_crash)

	car.panel_damage = PanelDamage.new(car, panels, kind.model.panels)
	car.panel_damage.taken.connect(_take_off.bind(car))
	deformer.crashed.connect(car.panel_damage.on_crash)

	car.scraping = CarScraping.new(car, effects.sparks)
	car.impacts = ImpactResponse.new(car)

	var before: Vector3 = car.velocity_before()
	car.wheel_damage.remember(before)
	car.panel_damage.remember(before)
	car.crash_effects.remember(before)

	_wrecks[car] = wreck


func _take_off(state: PanelDamage.PanelState, car: AICar) -> void:
	for node in state.nodes:
		if node.layers != 0:
			continue

		var tag: int = node.get_meta(&"tag")
		var dented: ArrayMesh = car.deformer.extract(tag)
		if dented.get_surface_count() > 0:
			node.mesh = dented

			for surface in range(dented.get_surface_count()):
				node.set_surface_override_material(surface, null)

		node.layers = 1
		car.deformer.hide_tag(tag)


func _paint(deformer: CarDeformer, panels: Node3D, color: Color) -> void:
	var own: Dictionary = { }

	for piece in deformer.pieces:
		var shared := piece.material as ShaderMaterial
		if shared == null:
			continue

		if not own.has(shared):
			own[shared] = _own_paint(shared, color)

		piece.material = own[shared]
		piece.painted = true
		piece.node.material_override = own[shared]

	for node: MeshInstance3D in panels.get_children():
		for surface in range(node.mesh.get_surface_count()):
			var shared := node.mesh.surface_get_material(surface) as ShaderMaterial
			if shared == null:
				continue

			if not own.has(shared):
				own[shared] = _own_paint(shared, color)

			node.set_surface_override_material(surface, own[shared])


static func _own_paint(shared: ShaderMaterial, color: Color) -> ShaderMaterial:
	var own := shared.duplicate() as ShaderMaterial
	own.set_shader_parameter(&"own_color", true)
	own.set_shader_parameter(&"body_color", Vector3(color.r, color.g, color.b))

	return own


func _make_room() -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return false

	var farthest: AICar = null
	var most: float = KEEP_NEAR_M

	for car in _wrecks:
		var away: float = camera.global_position.distance_to(car.global_position)
		if away > most:
			farthest = car
			most = away

	if farthest != null:
		repair(farthest)

	return farthest != null


static func _hang_skin(kind: Kind, body: Node3D) -> Node3D:
	var skin := Node3D.new()
	skin.name = "Skin"

	for i in range(kind.meshes.size()):
		var node := MeshInstance3D.new()
		node.name = kind.names[i]
		node.mesh = kind.meshes[i]
		node.set_meta(&"tags", kind.model.damage_tags[i])
		skin.add_child(node)

	body.add_child(skin)

	return skin


static func _hang_panels(kind: Kind, holder: Node3D) -> Node3D:
	var panels := Node3D.new()
	panels.name = "Panels"

	for proxy in kind.model.proxies:
		var node := MeshInstance3D.new()
		node.name = proxy.name.validate_node_name()
		node.mesh = proxy.mesh
		node.layers = 0
		node.set_meta(&"tag", proxy.tag)
		panels.add_child(node)

	holder.add_child(panels)

	return panels

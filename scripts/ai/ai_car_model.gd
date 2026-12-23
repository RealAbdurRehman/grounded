class_name AICarModel
extends RefCounted

const CORNER_CUT_M: float = 0.28

const FAR_TRIANGLES: int = 6000
const DAMAGE_TRIANGLES: int = 60000
const WHEEL_TRIANGLES: int = 6000

const KEEP_WHOLE: int = 100
const MOST_TAGS: int = 64
const KEEP_AREA: float = 0.75


class Hub extends RefCounted:
	var mount: Vector3
	var front: bool = false

	var steers: bool = false
	var drive_share: float = 0.0

	var suspension: SuspensionConfig
	var tire: Tire

	var radius: float = 0.31
	var loaded_radius: float = 0.3

	var static_travel: float = 0.1
	var static_load: float = 3000.0

	var brake_nm: float = 1500.0
	var arb: float = 0.0
	var partner: int = -1

	var fit: Vector3 = Vector3.ONE


class Proxy extends RefCounted:
	var tag: int = 0
	var name: String = ""
	var mesh: ArrayMesh


var mass: float = 1400.0
var inertia: Vector3
var centre: Vector3

var corners: Array[Hub] = []

var engine: EngineConfig

var gears: Array[float] = []
var first_gear: int = 2

var final_drive: float = 4.0
var efficiency: float = 0.85
var upshift_rpm: float = 6000.0

var drag: float = 0.35
var frontal_m2: float = 2.0
var rolling: float = 0.012

var wheelbase_m: float = 2.6

var max_steer_rad: float = 0.55
var steer_rate_rad: float = 1.6
var steering: ChassisConfig

var ride_height: float = 0.27
var size: Vector3 = Vector3(1.7, 1.4, 4.4)

var hull: ConvexPolygonShape3D

var spec: CarDefinition

var body_mesh: ArrayMesh
var far_mesh: ArrayMesh
var damage_mesh: ArrayMesh

var damage_tags: Array[PackedByteArray] = []
var proxies: Array[Proxy] = []
var panels: Array[CarPanel] = []

var wheel_mesh: ArrayMesh
var hub_mesh: ArrayMesh


static func make(scene: PackedScene, host: Node) -> AICarModel:
	var holder := Node3D.new()
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.visible = false

	var car := scene.instantiate() as Vehicle

	var chassis: ChassisConfig = car.config
	var engine_config: EngineConfig = car.get_node(^"Engine").config
	var drivetrain: DrivetrainConfig = car.get_node(^"Drivetrain").config

	var car_inertia: Vector3 = car.inertia

	car.set_script(null)
	car.position = Vector3(0.0, -500.0, 0.0)
	holder.add_child(car)
	host.add_child(holder)

	await host.get_tree().process_frame
	await host.get_tree().process_frame

	var model := AICarModel.new()
	var body := car.get_node(^"Body") as CarBody
	var definition: CarDefinition = body.definition
	model.spec = definition

	model.mass = chassis.vehicle_mass
	model.inertia = car_inertia
	model.centre = car.global_transform.affine_inverse() * (
		(car.find_child("CenterOfMass", true, false) as Node3D).global_position
	)

	model.engine = engine_config
	model.gears = drivetrain.gear_ratios
	model.first_gear = model.gears.find(0.0) + 1
	model.final_drive = drivetrain.final_drive_ratio
	model.efficiency = drivetrain.drivetrain_efficiency
	model.upshift_rpm = drivetrain.auto_upshift_rpm * 0.75

	model.drag = definition.drag_coefficient
	model.frontal_m2 = definition.frontal_area_m2
	model.rolling = definition.rolling_resistance

	model.max_steer_rad = deg_to_rad(chassis.max_steer_angle_deg)
	model.steer_rate_rad = deg_to_rad(chassis.steer_rate_deg_s)
	model.steering = chassis

	model._read_corners(car, chassis, definition, drivetrain)
	model._read_hull(car)
	model._read_meshes(car, body, definition)

	holder.queue_free()

	return model


func _read_corners(
		car: Node3D,
		chassis: ChassisConfig,
		definition: CarDefinition,
		drivetrain: DrivetrainConfig,
) -> void:
	var wheels: Array[Node] = car.find_children("*", "Wheel", true, false)
	var front_z: float = 0.0
	var rear_z: float = 0.0

	for node in wheels:
		var wheel := node as Wheel
		var corner := Hub.new()

		corner.mount = car.global_transform.affine_inverse() * wheel.global_position
		corner.front = corner.mount.z < 0.0
		corner.steers = wheel.can_steer
		corner.suspension = wheel.suspension_config
		corner.tire = wheel.tire_model
		corner.radius = corner.suspension.wheel_radius

		var brakes: BrakeConfig = chassis.front_brakes if corner.front else chassis.rear_brakes
		corner.brake_nm = brakes.max_torque_nm if brakes != null else 1500.0
		corner.arb = chassis.front_arb_stiffness if corner.front else chassis.rear_arb_stiffness

		if corner.front:
			front_z = corner.mount.z
		else:
			rear_z = corner.mount.z

		corners.append(corner)

	var ref: Hub = null
	for corner in corners:
		if corner.front and corner.mount.x < 0.0:
			ref = corner

	if ref != null:
		for corner in corners:
			corner.fit = Vector3(
				corner.suspension.wheel_width / ref.suspension.wheel_width,
				corner.radius / ref.radius,
				corner.radius / ref.radius,
			)

	wheelbase_m = rear_z - front_z

	var front_share: float = clampf((rear_z - centre.z) / wheelbase_m, 0.2, 0.8)
	var driven_front: float = drivetrain.center_front_torque_share
	if not definition.front_driven:
		driven_front = 0.0
	elif not definition.rear_driven:
		driven_front = 1.0

	var height: float = 0.0

	for i in range(corners.size()):
		var corner: Hub = corners[i]
		corner.static_load = mass * 9.81 * (front_share if corner.front else 1.0 - front_share) * 0.5
		corner.drive_share = (driven_front if corner.front else 1.0 - driven_front) * 0.5
		corner.loaded_radius = corner.radius - corner.static_load / corner.suspension.tire_stiffness
		corner.static_travel = corner.static_load / corner.suspension.wheel_rate()
		height += corner.loaded_radius - (
			corner.mount.y - corner.suspension.suspension_rest_length + corner.static_travel
		)

		for j in range(corners.size()):
			var other: Hub = corners[j]
			if i != j and other.front == corner.front:
				corner.partner = j

	ride_height = height / corners.size()


func _read_hull(car: Node3D) -> void:
	var box := AABB()
	var any: bool = false

	for node in car.get_children():
		var piece := node as CollisionShape3D
		if piece == null or not piece.shape is ConvexPolygonShape3D:
			continue

		for point in (piece.shape as ConvexPolygonShape3D).points:
			var at: Vector3 = piece.transform * point
			box = box.expand(at) if any else AABB(at, Vector3.ZERO)
			any = true

	size = box.size

	var side: float = box.size.x * 0.5 - 0.05

	var bottom: float = box.position.y + 0.06
	var waist: float = box.position.y + box.size.y * 0.55

	var front: float = box.position.z + 0.03
	var back: float = box.end.z - 0.03

	var points := PackedVector3Array()

	for x: float in [-1.0, 1.0]:
		for y: float in [bottom, waist]:
			points.append(Vector3(x * side, y, front + CORNER_CUT_M))
			points.append(Vector3(x * (side - CORNER_CUT_M), y, front))
			points.append(Vector3(x * side, y, back - CORNER_CUT_M))
			points.append(Vector3(x * (side - CORNER_CUT_M), y, back))

		points.append(Vector3(x * side * 0.72, box.end.y, front * 0.2))
		points.append(Vector3(x * side * 0.72, box.end.y, back * 0.5))

	hull = ConvexPolygonShape3D.new()
	hull.points = points


func _read_meshes(car: Node3D, body: CarBody, definition: CarDefinition) -> void:
	var to_car: Transform3D = car.global_transform.affine_inverse()
	var wheel_words: Array[String] = [definition.tire_word]
	wheel_words.append_array(definition.spinning_words)

	var parts: Dictionary = { }
	var tags: Dictionary = { }

	var signatures: Array[String] = [""]
	var loose: Array[Dictionary] = [{ }]

	var skipped: Array[String] = definition.interior_words

	panels = definition.damage_panels()

	for node in body.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or not _shown(part, car):
			continue

		var path: String = str(car.get_path_to(part)).to_upper()
		if _holds(path, skipped) or _holds(path, wheel_words):
			continue

		var placed: Transform3D = to_car * part.global_transform

		var tag: int = _tag_of(part, signatures)
		if tag >= loose.size():
			loose.append({ })

			var proxy := Proxy.new()
			proxy.tag = tag
			proxy.name = "%s_%s" % [part.get_parent().name, part.name]
			proxies.append(proxy)

		_gather(parts, part, placed)
		_count_tags(tags, part, tag)

		if tag > 0:
			_gather(loose[tag], part, placed)

	for proxy in proxies:
		proxy.mesh = _join(loose[proxy.tag])

	body_mesh = _join(parts)
	far_mesh = _simplify(body_mesh, FAR_TRIANGLES)

	for material: Material in parts:
		damage_tags.append(tags[material])

	damage_mesh = body_mesh
	if _triangles(body_mesh) > DAMAGE_TRIANGLES:
		_simplify_tagged(float(DAMAGE_TRIANGLES) / _triangles(body_mesh))

	var hub: Node3D = _front_left_hub(car)
	var turning: Dictionary = { }
	var from_hub: Transform3D = Transform3D(Basis.IDENTITY, to_car * hub.global_position).affine_inverse()

	for node in car.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue

		var path: String = str(car.get_path_to(part)).to_upper()
		if not _holds(path, wheel_words):
			continue

		var placed: Transform3D = to_car * part.global_transform
		var middle: Vector3 = placed * part.get_aabb().get_center()
		if middle.distance_to(to_car * hub.global_position) > 0.2:
			continue

		var is_tire: bool = definition.tire_word.to_upper() in path
		if is_tire == _shown(part, car):
			continue

		if is_tire:
			placed.origin += to_car * hub.global_position - middle

		_gather(turning, part, from_hub * placed)

	wheel_mesh = _simplify(_join(turning), WHEEL_TRIANGLES)

	var holding: Dictionary = { }
	for node in hub.get_parent().find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var path: String = str(car.get_path_to(part)).to_upper()
		if (
			part.mesh != null and _shown(part, car)
			and _holds(path, definition.fixed_words)
		):
			_gather(holding, part, from_hub * to_car * part.global_transform)

	hub_mesh = _join(holding)


static func _front_left_hub(car: Node3D) -> Node3D:
	for node in car.find_children("*", "Wheel", true, false):
		var wheel := node as Wheel
		var at: Vector3 = car.to_local(wheel.global_position)
		if at.x < 0.0 and at.z < 0.0:
			if wheel.visual_mesh != null:
				return wheel.visual_mesh

			return wheel

	return car


static func _shown(part: Node3D, root: Node) -> bool:
	var node: Node = part

	while node != null and node != root:
		if node is Node3D and not (node as Node3D).visible:
			return false

		node = node.get_parent()

	return true


static func _holds(path: String, words: Array) -> bool:
	for word: String in words:
		if not word.is_empty() and word.to_upper() in path:
			return true

	return false


static func _gather(parts: Dictionary, part: MeshInstance3D, placed: Transform3D) -> void:
	for surface in range(part.mesh.get_surface_count()):
		var material: Material = part.get_active_material(surface)
		if material == null:
			continue

		if not parts.has(material):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			parts[material] = tool

		(parts[material] as SurfaceTool).append_from(part.mesh, surface, placed)


func _tag_of(part: MeshInstance3D, signatures: Array[String]) -> int:
	var signature: String = ""

	for i in range(panels.size()):
		if panels[i].matches(part):
			signature += "%d " % i

	var tag: int = signatures.find(signature)
	if tag >= 0:
		return tag

	if signatures.size() >= MOST_TAGS:
		return 0

	signatures.append(signature)

	return signatures.size() - 1


static func _count_tags(tags: Dictionary, part: MeshInstance3D, tag: int) -> void:
	for surface in range(part.mesh.get_surface_count()):
		var material: Material = part.get_active_material(surface)
		if material == null:
			continue

		var mesh := part.mesh as ArrayMesh
		var drawn: int = mesh.surface_get_array_index_len(surface)
		if drawn == 0:
			drawn = mesh.surface_get_array_len(surface)

		var list: PackedByteArray = tags.get(material, PackedByteArray())
		for i in range(floori(drawn / 3.0)):
			list.append(tag)

		tags[material] = list


func _simplify_tagged(share: float) -> void:
	var mesh := ArrayMesh.new()
	var kept: Array[PackedByteArray] = []

	for surface in range(body_mesh.get_surface_count()):
		var arrays: Array = body_mesh.surface_get_arrays(surface)
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var groups: Dictionary = { }

		for t in range(damage_tags[surface].size()):
			var tag: int = damage_tags[surface][t]
			var group: PackedInt32Array = groups.get(tag, PackedInt32Array())
			group.append_array(index.slice(t * 3, t * 3 + 3))
			groups[tag] = group

		var joined := PackedInt32Array()
		var tags := PackedByteArray()

		for tag: int in groups:
			arrays[Mesh.ARRAY_INDEX] = groups[tag]
			var best: PackedInt32Array = _thinned(arrays, share)
			joined.append_array(best)

			for i in range(floori(best.size() / 3.0)):
				tags.append(tag)

		arrays[Mesh.ARRAY_INDEX] = joined
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface, body_mesh.surface_get_material(surface))
		kept.append(tags)

	damage_mesh = mesh
	damage_tags = kept


static func _thinned(arrays: Array, share: float) -> PackedInt32Array:
	var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var least: float = maxf(best.size() / 3.0 * share, KEEP_WHOLE)

	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var whole: float = _area_of(vertices, best)

	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 25.0, [])

	for level in range(importer.get_surface_lod_count(0)):
		var order: PackedInt32Array = importer.get_surface_lod_indices(0, level)
		if (
			order.size() >= least * 3.0 and order.size() < best.size()
			and _area_of(vertices, order) >= whole * KEEP_AREA
		):
			best = order

	return best


static func _area_of(vertices: PackedVector3Array, order: PackedInt32Array) -> float:
	var total: float = 0.0

	for i in range(0, order.size(), 3):
		var from: Vector3 = vertices[order[i]]
		total += (vertices[order[i + 1]] - from).cross(vertices[order[i + 2]] - from).length()

	return total * 0.5


static func _join(parts: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()

	for material: Material in parts:
		var tool: SurfaceTool = parts[material]
		tool.index()
		tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)

	return mesh


static func _triangles(mesh: ArrayMesh) -> int:
	var total: int = 0
	for surface in range(mesh.get_surface_count()):
		if not _is_bay(mesh, surface):
			total += floori(mesh.surface_get_array_index_len(surface) / 3.0)

	return total


static func _is_bay(mesh: ArrayMesh, surface: int) -> bool:
	return mesh.surface_get_material(surface).resource_name == "bay"


static func _simplify(source: ArrayMesh, wanted: int) -> ArrayMesh:
	var share: float = float(wanted) / maxi(_triangles(source), 1)
	var mesh := ArrayMesh.new()

	for surface in range(source.get_surface_count()):
		if _is_bay(source, surface):
			continue

		var arrays: Array = source.surface_get_arrays(surface)
		arrays[Mesh.ARRAY_INDEX] = _thinned(arrays, share)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, source.surface_get_material(surface))

	return mesh

class_name CarGlass
extends RefCounted

const SHADER: Shader = preload("res://shaders/effects/crash/broken_glass.gdshader")

const MOST_EDGES: int = 96

const SNAP_M: float = 0.001

var _shattered: Dictionary[MeshInstance3D, bool] = { }


static func blank() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = 1

	return material


static func is_glass(node: MeshInstance3D) -> bool:
	if node.mesh == null or node.mesh.get_surface_count() == 0:
		return false

	var surface: Material = node.mesh.surface_get_material(0)
	if surface != null and surface.has_meta(&"glass"):
		return true

	var material := surface as BaseMaterial3D

	return material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


func shatter(node: MeshInstance3D) -> void:
	if not is_glass(node):
		node.visible = false
		return

	var material: ShaderMaterial = _make_material(node)
	var edges: Array[PackedVector3Array] = _open_edges(node.mesh)

	var from: PackedVector3Array = edges[0]
	var to: PackedVector3Array = edges[1]
	var count: int = from.size()

	from.resize(MOST_EDGES)
	to.resize(MOST_EDGES)

	material.set_shader_parameter("shattered", true)
	material.set_shader_parameter("edge_from", from)
	material.set_shader_parameter("edge_to", to)
	material.set_shader_parameter("edge_count", mini(count, MOST_EDGES))

	node.material_override = material

	_shattered[node] = true


func restore() -> void:
	for node: MeshInstance3D in _shattered:
		if is_instance_valid(node):
			node.material_override = null

	_shattered.clear()


func _make_material(node: MeshInstance3D) -> ShaderMaterial:
	var material: ShaderMaterial = blank()

	var normals: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]

	var facing: Vector3 = normals[0]
	for normal in normals:
		facing += normal if normal.dot(facing) >= 0.0 else -normal

	facing = facing.normalized()

	var up: Vector3 = (node.global_basis.inverse() * Vector3.UP).normalized()
	if absf(up.dot(facing)) > 0.95:
		up = (node.global_basis.inverse() * Vector3.FORWARD).normalized()

	var across: Vector3 = up.cross(facing).normalized()

	material.set_shader_parameter("across", across)
	material.set_shader_parameter("upward", facing.cross(across).normalized())
	material.set_shader_parameter("metres", node.global_basis.get_scale().x)

	return material


func _open_edges(mesh: Mesh) -> Array[PackedVector3Array]:
	var arrays: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

	var welded: Dictionary[Vector3i, int] = { }
	var weld := PackedInt32Array()

	for point in points:
		weld.append(welded.get_or_add(Vector3i((point / SNAP_M).round()), welded.size()))

	var used: Dictionary[Vector2i, int] = { }
	var ends: Dictionary[Vector2i, Vector2i] = { }

	for i in range(0, index.size(), 3):
		for k in range(3):
			var a: int = index[i + k]
			var b: int = index[i + (k + 1) % 3]

			var key := Vector2i(mini(weld[a], weld[b]), maxi(weld[a], weld[b]))

			used[key] = used.get(key, 0) + 1
			ends[key] = Vector2i(a, b)

	var from := PackedVector3Array()
	var to := PackedVector3Array()

	for key: Vector2i in used:
		if used[key] == 1:
			from.append(points[ends[key].x])
			to.append(points[ends[key].y])

	return [from, to]

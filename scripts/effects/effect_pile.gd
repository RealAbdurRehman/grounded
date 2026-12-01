class_name EffectPile
extends RefCounted

const WARM_UP_S: float = 0.5
const EVERYWHERE: AABB = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)

var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
var pieces: MultiMesh = MultiMesh.new()
var material: ShaderMaterial = ShaderMaterial.new()

var born_at: PackedVector3Array = PackedVector3Array()
var dies_s: PackedFloat32Array = PackedFloat32Array()

var next: int = 0
var empty_s: float = WARM_UP_S

var bounds: AABB = AABB()


func build(mesh: Mesh, most: int) -> void:
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_custom_data = true
	pieces.use_colors = true
	pieces.mesh = mesh
	pieces.instance_count = most

	node.multimesh = pieces
	node.material_override = material
	node.custom_aabb = EVERYWHERE

	born_at.resize(most)
	dies_s.resize(most)


func shrink(clock_s: float, reach_m: float) -> void:
	var found: bool = false

	for i in range(dies_s.size()):
		if dies_s[i] <= clock_s:
			continue

		if found:
			bounds = bounds.expand(born_at[i])
		else:
			bounds = AABB(born_at[i], Vector3.ZERO)
			found = true

	if found:
		node.custom_aabb = bounds.grow(reach_m)

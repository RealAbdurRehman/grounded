@tool
extends EditorScript

const HEIGHT: float = 0.60


func _run() -> void:
	var root: Node = get_scene()
	var count: int = 0

	for node in root.find_children("*", "RoadPoint", true, false):
		var point := node as RoadPoint
		var forward: Vector3 = point.global_basis.z
		var turn: float = atan2(forward.x, forward.z)
		var at: Vector3 = point.global_position

		point.global_transform = Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, HEIGHT, at.z))
		count += 1

	for node in root.find_children("*", "RoadContainer", true, false):
		(node as RoadContainer).rebuild_segments(true)

	EditorInterface.mark_scene_as_unsaved()
	print("Flattened %d road points" % count)

class_name TrackPath
extends Resource

const DIR: String = "res://resources/tracks"

@export var points: PackedVector3Array = PackedVector3Array()
@export var half_width: float = 3.75


static func of_scene(scene: Node) -> TrackPath:
	var file: String = "%s/%s.tres" % [DIR, scene.scene_file_path.get_file().get_basename()]
	if not ResourceLoader.exists(file):
		return null

	return load(file) as TrackPath

extends DirectionalLight3D

const COMPATIBILITY_EXPOSURE: float = 0.78
const COMPATIBILITY_FOG: float = 0.75

@export var compatibility_color: Color = Color.WHITE
@export var compatibility_energy: float = 1.0


func _ready() -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return

	light_color = compatibility_color
	light_energy = compatibility_energy

	for around: WorldEnvironment in get_parent().find_children("*", "WorldEnvironment", false, false):
		var environment: Environment = around.environment.duplicate()
		environment.tonemap_exposure *= COMPATIBILITY_EXPOSURE
		environment.fog_density *= COMPATIBILITY_FOG
		around.environment = environment

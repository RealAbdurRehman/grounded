extends DirectionalLight3D

@export var compatibility_color: Color = Color.WHITE
@export var compatibility_energy: float = 1.0


func _ready() -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return

	light_color = compatibility_color
	light_energy = compatibility_energy

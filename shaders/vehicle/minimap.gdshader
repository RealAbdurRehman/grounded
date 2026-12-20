shader_type canvas_item;
render_mode blend_premul_alpha;

uniform float opacity : hint_range(0.0, 1.0) = 0.5;
uniform float fade_from : hint_range(0.0, 1.0) = 0.45;


void fragment() {
	float away = length(UV * 2.0 - 1.0);
	COLOR *= opacity * (1.0 - smoothstep(fade_from, 1.0, away));
}

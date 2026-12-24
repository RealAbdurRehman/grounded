shader_type canvas_item;
render_mode blend_premul_alpha;

uniform float opacity : hint_range(0.0, 1.0) = 0.5;
uniform float fade_from : hint_range(0.0, 1.0) = 0.45;

uniform float quiet : hint_range(0.0, 1.0) = 0.0;
uniform vec2 quiet_reach = vec2(0.46, 0.24);


void fragment() {
	float away = length(UV * 2.0 - 1.0);
	float under_text = 1.0 - smoothstep(0.55, 1.0, length((UV - 0.5) / quiet_reach));
	COLOR *= opacity * (1.0 - smoothstep(fade_from, 1.0, away)) * (1.0 - quiet * under_text);
}

// Partes emissivas que acendem à noite (luminárias, faróis, letreiros).
//   COLOR = cor da luz | UV2.x = intensidade noturna | UV2.y = intensidade diurna
shader_type spatial;
render_mode cull_back, diffuse_burley;

#include "res://shaders/common.gdshaderinc"

global uniform float night_factor;

void fragment() {
	float energy = mix(UV2.y, UV2.x, night_factor);
	ALBEDO = light_out(to_linear(COLOR.rgb) * 0.6);
	EMISSION = light_out(to_linear(COLOR.rgb) * energy);
	ROUGHNESS = 0.3;
}

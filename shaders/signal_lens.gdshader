// Lentes dos semáforos: três discos por cabeça, um aceso por vez (TrafficLights).
//   UV2.x = qual lente (0 vermelha, 1 amarela, 2 verde) | UV = posição no disco (−1 a 1)
//   INSTANCE_CUSTOM.x = acesa (0, 1, 2; 3 = amarela piscando) | .y = defasagem do pisca
shader_type spatial;
render_mode cull_back, diffuse_burley;

#include "res://shaders/common.gdshaderinc"

global uniform float night_factor;

varying flat vec3 v_color;
varying float v_on;

void vertex() {
	int lens = int(UV2.x + 0.5);
	int lit = int(INSTANCE_CUSTOM.x + 0.5);
	float blink = step(0.5, fract(TIME * 0.9 + INSTANCE_CUSTOM.y));
	v_on = lit == 3 ? (lens == 1 ? blink : 0.0) : float(lit == lens);
	v_color = lens == 0 ? vec3(1.0, 0.045, 0.02) : (lens == 1 ? vec3(1.0, 0.5, 0.03) : vec3(0.05, 0.95, 0.4));
}

void fragment() {
	// miolo de LEDs: pontos em grade, mais apagados na borda
	float r = length(UV);
	vec2 g = abs(fract(UV * 5.5) - 0.5);
	float dots = mix(0.72, 1.0, smoothstep(0.42, 0.2, length(g)));
	ALBEDO = light_out(mix(v_color * 0.05 + 0.01, v_color * 0.3, v_on));
	EMISSION = light_out(v_color * v_on * dots * smoothstep(1.05, 0.7, r) * mix(1.9, 2.4, night_factor));
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
}

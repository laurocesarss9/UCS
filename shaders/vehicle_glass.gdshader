// Vidros dos veículos vistos de perto: fumê, com o céu refletido mais forte de lado.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/vehicle_dents.gdshaderinc"

global uniform float wetness;
uniform float tint = 0.42;
instance uniform vec3 part_offset = vec3(0.0);

varying vec3 v_at;
varying float v_crack;

void vertex() {
	vec3 p = VERTEX + part_offset;
	v_at = p;
	v_crack = apply_dents(p, NORMAL);
	VERTEX = p - part_offset;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.5);
	// trinca: linhas claras em teia onde a batida pegou
	float web = min(abs(vnoise(v_at.zy * 21.0 + v_at.x * 15.0) - 0.5), abs(vnoise(v_at.zy * 47.0 - v_at.x * 31.0) - 0.5));
	float crack = smoothstep(0.035, 0.0, web) * smoothstep(0.08, 0.3, v_crack);
	ALBEDO = light_out(mix(vec3(0.012, 0.016, 0.017), vec3(0.75), crack));
	ROUGHNESS = mix(mix(0.03, 0.12, wetness), 0.7, crack);
	SPECULAR = 0.8;
	ALPHA = max(mix(tint, 0.92, edge), crack * 0.85);
}

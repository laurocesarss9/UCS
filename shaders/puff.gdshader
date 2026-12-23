// Tufo de fumaça, vapor ou poeira (Puff): um quadrado de partícula virado para a câmera. A luz atravessa o ar em vez
// de bater numa superfície (contra o sol ele clareia, não fica preto), e o tufo se apoia no chão e se desfaz perto
// dele e da câmera, em vez de ser cortado em linha reta.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

#include "res://shaders/common.gdshaderinc"

uniform float ground = -1000.0;        // altura do chão embaixo de quem solta a fumaça
uniform float half_size = 0.55;

varying float v_over;                  // metros acima do chão
varying float v_age;
varying flat vec2 v_seed;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 at = MODEL_MATRIX[3].xyz;
	at.y = max(at.y, ground + size * half_size * 0.55);
	float turn = INSTANCE_CUSTOM.x + float(INSTANCE_ID % 7) * 0.9;
	vec2 p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	vec3 world = at + INV_VIEW_MATRIX[0].xyz * p.x + INV_VIEW_MATRIX[1].xyz * p.y;
	v_over = world.y - ground;
	v_age = INSTANCE_CUSTOM.y;
	v_seed = vec2(float(INSTANCE_ID % 13) * 3.7, float(INSTANCE_ID % 5) * 5.3);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(1.0);
	VERTEX = world;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	vec2 p = c * 1.5 + v_seed + vec2(0.0, v_age * 0.6);
	float n = vnoise(p) * 0.62 + vnoise(p * 2.3 + 4.1) * 0.38;
	float body = 1.0 - smoothstep(0.25, 1.0, length(c) + (n - 0.5) * 0.9);
	float a = COLOR.a * body * mix(0.7, 1.0, n);
	a *= smoothstep(-0.02, 0.34, v_over) * smoothstep(0.35, 1.4, -VERTEX.z);
	ALBEDO = light_out(COLOR.rgb * mix(0.82, 1.06, n));
	ALPHA = a;
	ROUGHNESS = 1.0;
	// a luz do céu entra por cima; a do sol e dos postes, por todos os lados (light)
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.8));
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.55 / PI);
}

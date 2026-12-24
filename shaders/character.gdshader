// Personagens: uma malha com skinning por personagem, materiais por vértice.
//   COLOR.rgb = cor | COLOR.a = tipo (0 pele, 0.2 tecido, 0.4 camuflado, 0.6 couro/borracha, 0.8 cabelo, 1 olhos)
//   UV/UV2.x = posição de repouso (padrão do camuflado não "escorrega" com a animação)
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/lamps.gdshaderinc"

global uniform float wetness;

uniform vec3 camo_a = vec3(0.21, 0.23, 0.26);
uniform vec3 camo_b = vec3(0.33, 0.35, 0.38);
uniform vec3 camo_c = vec3(0.47, 0.49, 0.52);

void fragment() {
	float kind = COLOR.a;
	vec3 col = COLOR.rgb;
	float rough = 0.82;
	float spec = 0.3;
	float glint = 0.0;
	vec3 rest = vec3(UV.x, UV.y, UV2.x);

	if (kind < 0.1) {
		// Pele
		rough = 0.58;
		spec = 0.35;
	} else if (kind < 0.3) {
		// Tecido liso
		col *= 0.92 + 0.12 * vnoise(rest.xy * 60.0 + rest.z * 30.0);
	} else if (kind < 0.5) {
		// Camuflado urbano digital (cinza), como os uniformes das unidades táticas
		vec3 q = floor(rest * 34.0);
		float big = vnoise(rest.xy * 7.0 + rest.z * 5.0 + 3.0);
		float px = hash12(q.xy + q.z * 17.0);
		float v = big * 0.7 + px * 0.3;
		col = v < 0.38 ? camo_a : (v < 0.6 ? camo_b : camo_c);
		col *= COLOR.rgb / vec3(0.3);
		rough = 0.88;
	} else if (kind < 0.7) {
		// Couro, borracha, plástico (botas, coldre, colete)
		rough = 0.45;
		spec = 0.45;
	} else if (kind < 0.9) {
		// Cabelo
		rough = 0.55;
		spec = 0.4;
		col *= 0.9 + 0.2 * vnoise(rest.xz * 90.0);
	} else {
		// Olhos: sombra da pálpebra em cima e um brilho que está sempre lá, venha a luz de onde vier
		rough = 0.1;
		spec = 0.5;
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		col *= 1.0 - 0.42 * smoothstep(0.05, 0.42, up);
		glint = pow(max(dot(NORMAL, normalize(normalize(vec3(-0.45, 0.55, 0.9)) + VIEW)), 0.0), 700.0);
	}
	float far = length(VERTEX);
	vec4 lamp = shelter_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, far);
	float dark = sun_gone(lamp.a, far);
	col *= 1.0 - wetness * 0.12;
	ALBEDO = mix(paint_out(col), vec3(1.0), glint * 0.9);
	EMISSION = ALBEDO * light_out(lamp.rgb) * (0.65 + 0.35 * dot(NORMAL, VIEW_MATRIX[1].xyz));
	AO = sky_left(lamp.a, dark);
	AO_LIGHT_AFFECT = dark;
	ROUGHNESS = rough;
	SPECULAR = spec;
}

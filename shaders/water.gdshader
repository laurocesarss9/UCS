// Oceano: ondas Gerstner simplificadas, faixa rasa verde-esmeralda junto à praia e arrebentação.
// Baía (a leste do porto): água abrigada, mais escura, sem arrebentação.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"

global uniform float wind_strength;

uniform vec3 deep_color : source_color = vec3(0.02, 0.16, 0.27);
uniform vec3 shallow_color : source_color = vec3(0.07, 0.45, 0.47);
uniform vec3 foam_color : source_color = vec3(0.9, 0.93, 0.93);
// Linha da costa: z = shore_base + shore_curve * (x / shore_half)^2  (mesma fórmula do CityLayout)
uniform float shore_base = 290.0;
uniform float shore_curve = 18.0;
uniform float shore_half = 600.0;
// Margem da baía: x para cada z (Ocean._draw_bay). bay_rect = (z do começo, 1 / comprimento, x de base); com 0 no
// segundo, não há baía
uniform sampler2D bay_shore : filter_linear, repeat_disable, hint_default_black;
uniform vec3 bay_rect = vec3(0.0);
uniform vec3 bay_color : source_color = vec3(0.045, 0.15, 0.17);
// 1 = malha próxima com ondas; 0 = plano distante (sem deslocamento)
uniform float wave_scale = 1.0;

varying vec3 v_wpos;

float shore_z(float x) {
	float t = x / shore_half;
	return shore_base + shore_curve * t * t;
}

// Metros até a terra (negativo: em terra). y = quanto é mar aberto (1) ou baía (0).
vec2 to_shore(vec2 p) {
	float sea = p.y - shore_z(clamp(p.x, -shore_half * 1.8, shore_half * 1.8));
	if (bay_rect.y <= 0.0) {
		return vec2(sea, 1.0);
	}
	float bay = p.x - bay_rect.z - textureLod(bay_shore, vec2((p.y - bay_rect.x) * bay_rect.y, 0.5), 0.0).r;
	return vec2(max(sea, bay), max(smoothstep(-90.0, 60.0, sea), step(bay, -30.0)));
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	float amp = 0.18 + wind_strength * 0.22;
	vec2 dirs[3] = vec2[3](normalize(vec2(0.15, -1.0)), normalize(vec2(-0.35, -1.0)), normalize(vec2(0.6, -1.0)));
	float lens[3] = float[3](38.0, 21.0, 13.0);
	float amps[3] = float[3](1.0, 0.45, 0.22);
	float h = 0.0;
	vec2 grad = vec2(0.0);
	for (int i = 0; i < 3; i++) {
		float k = 6.2831 / lens[i];
		float c = sqrt(9.8 / k);
		float ph = k * dot(dirs[i], w.xz) - c * k * t * 0.35;
		h += amps[i] * amp * sin(ph);
		grad += amps[i] * amp * k * cos(ph) * dirs[i];
	}
	vec2 shore = to_shore(w.xz);
	float damp_shore = smoothstep(-2.0, 35.0, shore.x) * wave_scale * mix(0.3, 1.0, shore.y);
	h *= damp_shore;
	grad *= damp_shore;
	VERTEX.y += h;
	NORMAL = normalize(vec3(-grad.x, 1.0, -grad.y));
	v_wpos = w;
}

void fragment() {
	vec2 p = v_wpos.xz;
	// distância à costa por fragmento (o plano distante tem poucos vértices)
	vec2 shore = to_shore(p);
	float dist = shore.x;
	float shallow = 1.0 - smoothstep(0.0, 70.0, dist);
	vec3 col = mix(deep_color, shallow_color, shallow * shallow);
	col = mix(bay_color, col, shore.y);
	float n1 = vnoise(p * 0.08 + vec2(TIME * 0.05, TIME * 0.02));
	float n2 = vnoise(p * 0.31 - vec2(TIME * 0.11, -TIME * 0.07));
	col *= 0.9 + 0.2 * n1;

	// Arrebentação: linhas de espuma que avançam para a areia
	float wobble = vnoise(p * 0.04) * 6.0;
	float lines = smoothstep(0.82, 1.0, sin(dist * 0.32 + TIME * 1.15 + wobble));
	float surf = lines * (1.0 - smoothstep(4.0, 26.0, dist)) * smoothstep(0.0, 3.0, dist) * shore.y;
	float edge = 1.0 - smoothstep(0.0, mix(0.7, 2.2, shore.y) + n2 * 1.6, dist);
	edge *= mix(0.45, 1.0, shore.y);
	float foam = clamp(max(surf * (0.6 + 0.4 * n2), edge), 0.0, 1.0);
	col = mix(col, foam_color, foam);

	// Microondulações no normal (espaço de mundo -> espaço de visão)
	vec3 wn = normalize(vec3((n2 - 0.5) * 0.35, 1.0, (n1 - 0.5) * 0.35));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(wn, 0.0)).xyz, 0.45));

	ALBEDO = col;
	ROUGHNESS = mix(0.035, 0.55, foam);
	SPECULAR = 0.6;
}

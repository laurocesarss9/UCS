// Figurante de fundo (FarFigure): malha única numa MultiMesh, cores pela paleta e caminhada no
// vértice (as mesmas fórmulas do HumanoidRig, sem esqueleto).
//   COLOR.r = região/15 (0..7 = coluna da paleta; 8..10 = guarda-chuva) · COLOR.g = membro/15
//   INSTANCE_CUSTOM = (linha da paleta, fase do passo 0..1, quanto anda 0..1,
//                      guarda-chuva: 0 sem, 1..N = coluna da cor na linha umbrella_row da paleta)
// A cor por instância é sempre branca (a engine a multiplica na cor do vértice, que aqui guarda códigos).
// No renderizador de compatibilidade os dados da instância são meia precisão: só valores pequenos.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/lamps.gdshaderinc"

global uniform float wetness;

uniform sampler2D palette : filter_nearest, repeat_disable;
uniform int umbrella_row = 0;

varying flat vec4 v_col;

vec3 rot_x(vec3 p, vec3 pivot, float a) {
	vec3 d = p - pivot;
	float c = cos(a);
	float s = sin(a);
	return pivot + vec3(d.x, d.y * c - d.z * s, d.y * s + d.z * c);
}

void vertex() {
	int region = int(COLOR.r * 15.0 + 0.5);
	int limb = int(COLOR.g * 15.0 + 0.5);
	float row = INSTANCE_CUSTOM.x;
	float ph = INSTANCE_CUSTOM.y * TAU;
	float g = INSTANCE_CUSTOM.z;
	int umb = int(INSTANCE_CUSTOM.w + 0.5);
	bool umbrella = umb > 0;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (limb == 9) {
		if (!umbrella) {
			v = vec3(0.0);
		}
	} else if (limb >= 1 && limb <= 4) {
		// pernas: quadril e joelho (lado esquerdo na fase, direito meio ciclo depois)
		float off = limb <= 2 ? 0.0 : PI;
		float s = sin(ph + off);
		float sw = max(0.0, cos(ph + off + 0.35));
		float hip = 0.42 * g * s;
		float knee = -(0.08 * g + 0.75 * g * pow(sw, 1.4));
		float x = limb <= 2 ? -0.095 : 0.095;
		if (limb == 2 || limb == 4) {
			v = rot_x(v, vec3(x, 0.49, 0.0), knee);
			n = rot_x(n, vec3(0.0), knee);
		}
		v = rot_x(v, vec3(x, 0.93, 0.0), hip);
		n = rot_x(n, vec3(0.0), hip);
	} else if (limb >= 5 && limb <= 8) {
		// braços: balanço oposto ao da perna do mesmo lado; guarda-chuva na mão direita
		bool right = limb >= 7;
		float s = sin(ph + (right ? PI : 0.0));
		float arm = -0.32 * g * s;
		float fore = 0.12 + 0.15 * g + max(0.0, -arm) * 0.25;
		if (right && umbrella) {
			arm = 0.55;
			fore = 1.45;
		}
		float x = right ? 0.2 : -0.2;
		if (limb == 6 || limb == 8) {
			v = rot_x(v, vec3(x, 1.2, 0.0), fore);
			n = rot_x(n, vec3(0.0), fore);
		}
		v = rot_x(v, vec3(x, 1.49, 0.0), arm);
		n = rot_x(n, vec3(0.0), arm);
	}
	v.y -= 0.028 * g * (0.5 - 0.5 * cos(ph * 2.0));
	VERTEX = v;
	NORMAL = n;
	if (region == 8 || region == 9) {
		vec4 u = texelFetch(palette, ivec2(max(umb - 1, 0), umbrella_row), 0);
		v_col = vec4(u.rgb * (region == 9 ? 0.75 : 1.0), 0.2);
	} else if (region == 10) {
		v_col = vec4(0.2, 0.2, 0.22, 0.6);
	} else {
		v_col = texelFetch(palette, ivec2(region, int(row + 0.5)), 0);
	}
}

void fragment() {
	float kind = v_col.a;
	vec3 col = v_col.rgb;
	float rough = 0.82;
	float spec = 0.3;
	if (kind < 0.1) {
		rough = 0.58;
		spec = 0.35;
	} else if (kind < 0.5) {
		col *= 0.98;
	} else if (kind < 0.7) {
		rough = 0.45;
		spec = 0.45;
	} else {
		rough = 0.55;
		spec = 0.4;
	}
	col *= 1.0 - wetness * 0.12;
	ALBEDO = paint_out(col);
	float far = length(VERTEX);
	vec4 lamp = shelter_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, far);
	float dark = sun_gone(lamp.a, far);
	EMISSION = ALBEDO * light_out(lamp.rgb) * (0.65 + 0.35 * dot(NORMAL, VIEW_MATRIX[1].xyz));
	AO = sky_left(lamp.a, dark);
	AO_LIGHT_AFFECT = dark;
	ROUGHNESS = rough;
	SPECULAR = spec;
}

// Material único dos objetos do cenário (mobiliário urbano, carros, interiores).
//   COLOR.rgb = cor | COLOR.a = classe do material:
//     0.0 fosco · 0.2 plástico · 0.4 pintura automotiva · 0.6 metal · 0.8 vidro · 1.0 emissivo
//   UV2 (só emissivos) = energia à noite (x) e de dia (y)
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/lamps.gdshaderinc"

global uniform float wetness;
// 1 no material "interior" (mobília e tetos de lojas e casas): não molha e a luz do céu entra fraca.
uniform float indoor = 0.0;
// 0 no material "exam" (objetos examinados no caderno): nunca molha, mesmo com chuva lá fora.
uniform float rain = 1.0;
// Fibra de papel e de tecido nos foscos vistos de perto (UV em metros).
uniform float grain = 0.0;
// 1 no material "tunnel_prop": dentro do túnel, sem chuva, com as lâmpadas de lá.
uniform float buried = 0.0;

void fragment() {
	float k = COLOR.a;
	vec3 col = COLOR.rgb;
	float rough = 0.85;
	float metal = 0.0;
	float spec = 0.4;
	vec3 emit = vec3(0.0);
	if (k < 0.1) {
		rough = 0.85;
		if (grain > 0.0) {
			float texel = max(fwidth(UV.x), fwidth(UV.y));       // cada fibra some quando fica menor que um pixel
			float fine = (vnoise(UV * 1300.0) - 0.5) * (1.0 - smoothstep(0.5, 1.4, texel * 1300.0));
			float mid = (vnoise(UV.yx * 470.0) - 0.5) * (1.0 - smoothstep(0.5, 1.4, texel * 470.0));
			col *= 1.0 + grain * (0.12 * fine + 0.1 * mid + 0.1 * (vnoise(UV * 46.0) - 0.5));
		}
	} else if (k < 0.3) {
		rough = 0.45;
		spec = 0.5;
	} else if (k < 0.5) {
		rough = 0.22;
		metal = 0.15;
		spec = 0.65;
	} else if (k < 0.7) {
		rough = 0.35;
		metal = 0.75;
	} else if (k < 0.9) {
		col *= 0.35;
		rough = 0.04;
		spec = 0.95;
		metal = 0.1;
	} else {
		float e = mix(UV2.y, UV2.x, night_factor);
		emit = COLOR.rgb * e;
		col *= 0.88;
		rough = 0.3;
	}
	float wet = wetness * rain * step(k, 0.85) * (1.0 - indoor) * (1.0 - buried);
	col *= 1.0 - wet * 0.18;
	rough = mix(rough, rough * 0.45, wet);
	ALBEDO = paint_out(col);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 lamp = buried > 0.5 ? shelter_light(world, length(VERTEX)) : vec4(lamp_light(world, length(VERTEX)), 0.0);
	vec3 street = light_out(lamp.rgb) * (0.7 + 0.3 * dot(NORMAL, VIEW_MATRIX[1].xyz));
	EMISSION = paint_out(emit) + ALBEDO * mix(street * rain, indoor_fill(), indoor);
	AO = min(1.0 - indoor * INDOOR_SHADE, sky_left(lamp.a, 0.0));
}

// Pisos urbanos: asfalto, pedra portuguesa, calçadão em ondas, cimentado, granito, pintura, grama.
//   UV2.y = tipo de piso | COLOR = cor base (usada por pintura e grama)
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"
#include "res://shaders/lamps.gdshaderinc"

global uniform float wetness;
// 1 no material "tunnel_ground": dentro do túnel, sem chuva, com as lâmpadas de lá.
uniform float buried = 0.0;

varying vec3 v_wpos;
varying float v_up;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

// Mosaico de pedras portuguesas: retorna a máscara de rejunte e a variação por pedra.
float stones(vec2 p, out float tone) {
	vec2 g = p / 0.08;
	g.x += mod(floor(g.y), 2.0) * 0.37;
	vec2 i = floor(g);
	vec2 f = fract(g);
	tone = hash12(i);
	vec2 fwg = fwidth(g) + 1e-4;
	float gap = 1.0 - rect_aa(f, vec2(0.09), vec2(0.91), fwg);
	float fade = smoothstep(0.35, 0.8, fwg.x);
	return mix(gap, 0.18, fade);
}

void fragment() {
	int kind = int(UV2.y + 0.5);
	vec2 p = v_wpos.xz;
	vec3 col = COLOR.rgb;
	float rough = 0.85;
	float spec = 0.3;
	float puddle_ok = 0.0;
	float indoor = 0.0;

	if (kind == 0) {
		// Asfalto com remendos e desgaste
		float n = fbm3(p * 0.09);
		col = vec3(0.28, 0.279, 0.275) * (0.82 + 0.4 * n);
		float patch = smoothstep(0.62, 0.66, vnoise(p * 0.035 + 7.0));
		col = mix(col, vec3(0.2, 0.201, 0.203), patch * 0.8);
		// a brita aparece de perto e se dissolve na distância, sem cintilar
		vec2 g = p * 62.0;
		float near = 1.0 - smoothstep(0.35, 1.1, max(fwidth(g.x), fwidth(g.y)));
		col *= 0.86 + 0.14 * vnoise(p * 5.0) + 0.3 * mix(0.5, vnoise(g), near * 0.8);
		rough = 0.9;
		puddle_ok = 1.0;
	} else if (kind == 1) {
		// Pedra portuguesa clara com motivo geométrico (losangos)
		float tone;
		float gap = stones(p, tone);
		vec2 q = abs(fract(p / 2.4) - 0.5);
		float motif = step(0.36, q.x + q.y) * step(q.x + q.y, 0.44);
		vec3 white = vec3(0.86, 0.84, 0.8) * (0.9 + 0.12 * tone);
		vec3 black = vec3(0.13, 0.13, 0.14) * (0.9 + 0.2 * tone);
		col = mix(white, black, motif);
		col = mix(col, vec3(0.42, 0.4, 0.37), gap * 0.75);
		rough = 0.75;
	} else if (kind == 2) {
		// Calçadão em ondas (preto e branco), paralelo à praia
		float tone;
		float gap = stones(p, tone);
		float wave = fract((p.y + 0.55 * sin(p.x * 6.2831 / 5.2)) / 1.5);
		vec2 fwp = fwidth(p) + 1e-4;
		float band = smoothstep(0.5 - fwp.y, 0.5 + fwp.y, wave) * (1.0 - smoothstep(1.0 - fwp.y, 1.0, wave));
		vec3 white = vec3(0.88, 0.86, 0.82) * (0.9 + 0.12 * tone);
		vec3 black = vec3(0.1, 0.1, 0.11) * (0.9 + 0.25 * tone);
		col = mix(white, black, band);
		col = mix(col, vec3(0.4, 0.39, 0.36), gap * 0.7);
		rough = 0.72;
	} else if (kind == 3) {
		// Cimentado (vielas, quintais)
		float n = fbm3(p * 0.4);
		col = vec3(0.56, 0.55, 0.51) * (0.78 + 0.35 * n);
		col *= 1.0 - smoothstep(0.6, 0.85, vnoise(p * 0.15)) * 0.25;
		rough = 0.88;
		puddle_ok = 1.0;
	} else if (kind == 4) {
		// Placas de granito (praças, pátio)
		vec2 g = p / vec2(1.2, 0.8);
		vec2 f = fract(g);
		float joint = 1.0 - rect_aa(f, vec2(0.02), vec2(0.98), fwidth(g) + 1e-4);
		col = vec3(0.66, 0.65, 0.62) * (0.88 + 0.18 * hash12(floor(g)));
		col = mix(col, vec3(0.4, 0.39, 0.37), joint * 0.6);
		rough = 0.7;
		puddle_ok = 0.6;
	} else if (kind == 5) {
		// Sinalização horizontal (pintura)
		col = COLOR.rgb * (0.85 + 0.15 * vnoise(p * 3.0));
		rough = 0.6;
	} else if (kind == 6) {
		// Grama de praça
		col = mix(vec3(0.2, 0.34, 0.13), vec3(0.32, 0.46, 0.18), fbm3(p * 0.5));
		rough = 0.95;
		spec = 0.15;
	} else if (kind == 7) {
		// Meio-fio de granito
		col = vec3(0.6, 0.59, 0.56) * (0.9 + 0.12 * vnoise(p * 4.0));
		rough = 0.78;
	} else if (kind == 9) {
		// Lajota cerâmica de interior (COLOR = cor; UV2.x = 1: xadrez miúdo com bege)
		float checker = step(0.5, UV2.x);
		float size = mix(0.6, 0.3, checker);
		vec2 g = p / size;
		vec2 f = fract(g);
		vec2 cell = floor(g);
		float joint = 1.0 - rect_aa(f, vec2(0.025), vec2(0.975), fwidth(g) + 1e-4);
		float alt = mod(cell.x + cell.y, 2.0) * checker;
		col = mix(COLOR.rgb, vec3(0.86, 0.83, 0.76), alt) * (0.93 + 0.1 * hash12(cell));
		col = mix(col, col * 0.62, joint * 0.7);
		rough = 0.32;
		spec = 0.55;
		indoor = 1.0;
	} else if (kind == 10) {
		// Cimento queimado de interior (casas)
		col = COLOR.rgb * (0.84 + 0.22 * fbm3(p * 0.7));
		rough = 0.55;
		indoor = 1.0;
	} else if (kind == 11) {
		// Pátio industrial: placas de concreto gastas, terra acumulada e manchas de óleo
		vec2 g = p / 4.2;
		float joint = 1.0 - rect_aa(fract(g), vec2(0.008), vec2(0.992), fwidth(g) + 1e-4);
		float tone = hash12(floor(g));
		float n = fbm3(p * 0.22);
		col = vec3(0.47, 0.455, 0.425) * (0.8 + 0.14 * tone + 0.16 * n);
		col = mix(col, col * 0.55, joint * 0.8);
		float dust = smoothstep(0.46, 0.66, fbm3(p * 0.085 + 11.0));
		col = mix(col, vec3(0.44, 0.35, 0.26) * (0.85 + 0.25 * n), dust * 0.75);
		float oil = smoothstep(0.72, 0.8, vnoise(p * 0.55 + 31.0)) * smoothstep(0.35, 0.6, vnoise(p * 1.7 + 5.0));
		col = mix(col, vec3(0.13, 0.12, 0.11), oil * 0.6);
		rough = mix(0.92, 0.74, oil);
		puddle_ok = 1.0;
	} else {
		// Terra batida
		col = vec3(0.45, 0.36, 0.27) * (0.8 + 0.3 * fbm3(p * 0.3));
		rough = 0.95;
	}

	// Chuva: escurece, aumenta reflexo e forma poças em superfícies planas
	float flat_ground = smoothstep(0.85, 0.98, v_up);
	float wet = wetness * (1.0 - indoor) * (1.0 - buried);
	float puddle = smoothstep(0.55, 0.62, fbm3(p * 0.11 + 3.0)) * puddle_ok * flat_ground * smoothstep(0.35, 0.9, wet);
	col *= 1.0 - wet * 0.35;
	rough = mix(rough, rough * 0.45, wet);
	col = mix(col, col * 0.6, puddle);
	rough = mix(rough, 0.03, puddle);
	spec = mix(spec, 0.6, max(wet * 0.5, puddle));

	ALBEDO = paint_out(col);
	vec4 lamp = buried > 0.5 ? shelter_light(v_wpos, length(VERTEX)) : vec4(lamp_light(v_wpos, length(VERTEX)), 0.0);
	AO = min(1.0 - indoor * INDOOR_SHADE, sky_left(lamp.a, 0.0));
	EMISSION = ALBEDO * mix(light_out(lamp.rgb) * (1.0 + wet * 0.5), indoor_fill(), indoor);
	ROUGHNESS = rough;
	SPECULAR = spec;
}

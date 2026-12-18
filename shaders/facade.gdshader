// Fachadas procedurais da cidade. Um único material para todas as construções:
//   COLOR.rgb = cor da parede | UV = metros (x ao longo da parede, y acima do solo)
//   UV2.x = semente do prédio | UV2.y = estilo (ver STYLE_* em src/world/mesh_builder.gd)
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/common.gdshaderinc"

global uniform float night_factor;
global uniform float wetness;

varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 window_light(vec2 cell, float seed, float ratio) {
	float h = hash12(cell + vec2(seed * 173.0, seed * 91.0));
	float on = step(h, ratio) * night_factor;
	float hue = hash12(cell * 1.7 + vec2(seed * 37.0, 3.0));
	vec3 warm = mix(vec3(1.0, 0.66, 0.36), vec3(1.0, 0.86, 0.64), hue);
	vec3 c = mix(warm, vec3(0.55, 0.72, 1.0), step(0.9, hue));
	return c * on;
}

vec3 brick_color(vec2 uv, float seed, out float mortar) {
	vec2 b = vec2(uv.x / 0.40, uv.y / 0.20);
	float row = floor(b.y);
	b.x += mod(row, 2.0) * 0.5;
	vec2 bf = fract(b);
	vec2 bid = vec2(floor(b.x), row);
	vec2 bfw = fwidth(b) + 1e-4;
	mortar = 1.0 - rect_aa(bf, vec2(0.05, 0.09), vec2(0.95, 0.91), bfw);
	float far = smoothstep(0.08, 0.25, bfw.x);
	mortar = mix(mortar, 0.25, far);
	vec3 brick = vec3(0.67, 0.34, 0.21) * (0.76 + 0.36 * hash12(bid + vec2(seed * 13.0, 1.0)));
	brick = mix(brick, vec3(0.56, 0.44, 0.37), step(0.93, hash12(bid * 1.31)));
	return mix(brick, vec3(0.63, 0.61, 0.57), mortar * 0.85);
}

void fragment() {
	int style = int(UV2.y + 0.5);
	float seed = UV2.x;
	vec3 wall = COLOR.rgb;
	vec2 uv = UV;
	vec2 fw = fwidth(uv) * 0.7 + vec2(1e-4);
	vec3 col = wall;
	float rough = 0.86;
	float spec = 0.32;
	vec3 emit = vec3(0.0);
	float glass = 0.0;

	if (style == 9) {
		// Laje / cobertura de concreto
		float n = vnoise(v_wpos.xz * 0.6) * 0.5 + vnoise(v_wpos.xz * 2.7) * 0.3;
		col = wall * (0.8 + n * 0.32);
		col *= 1.0 - smoothstep(0.55, 0.85, vnoise(v_wpos.xz * 0.21 + seed * 10.0)) * 0.3;
		rough = 0.93;
	} else if (style == 10) {
		// Telhado cerâmico (telhas em fileiras)
		vec2 t = v_wpos.xz * vec2(4.0, 3.2);
		float rows = fract(t.y);
		float tile = smoothstep(0.0, 0.25, rows) * smoothstep(1.0, 0.7, rows);
		col = mix(vec3(0.48, 0.2, 0.12), vec3(0.72, 0.36, 0.2), tile) * (0.85 + 0.3 * hash12(floor(t)));
		rough = 0.8;
	} else if (style == 11 || uv.y < 0.0) {
		// Muro liso / fundação
		col = wall * (0.86 + 0.2 * fbm3(uv * 0.8 + seed * 7.0));
		if (uv.y < 0.0) {
			col = mix(col, vec3(0.5, 0.49, 0.46), 0.6);
		}
	} else if (style <= 1) {
		// Residencial moderno (Zona Sul): sacadas, janelas, ar-condicionado, térreo comercial
		float gh = (style == 1) ? 4.2 : 0.0;
		if (uv.y < gh) {
			float sx = fract(uv.x / 4.6) * 4.6;
			float pane = rect_aa(vec2(sx, uv.y), vec2(0.18, 0.2), vec2(4.42, 3.05), fw);
			col = mix(wall * 0.55, vec3(0.09, 0.1, 0.11), pane);
			col = mix(col, wall * 0.92, step(3.25, uv.y));
			glass = pane;
			vec2 shop = vec2(floor(uv.x / 4.6), seed * 31.0);
			col = mix(col, vec3(0.27, 0.22, 0.17), pane * 0.4);
			emit += vec3(1.0, 0.86, 0.66) * pane * (0.15 + night_factor * 1.1) * step(hash12(shop), 0.85);
		} else {
			float fh = 2.95;
			float bw = 3.1;
			float y = uv.y - gh;
			vec2 cell = vec2(floor(uv.x / bw), floor(y / fh));
			vec2 f = vec2(fract(uv.x / bw) * bw, fract(y / fh) * fh);
			float inset = 0.5 + 0.35 * hash12(vec2(seed * 5.0, 1.0));
			float win = rect_aa(f, vec2(inset, 0.95), vec2(bw - inset, fh - 0.38), fw);
			float slab = 1.0 - smoothstep(0.17 - fw.y, 0.17 + fw.y, f.y);
			float rail = rect_aa(f, vec2(0.22, 0.18), vec2(bw - 0.22, 1.08), fw)
				* step(0.4, hash12(vec2(cell.y, seed * 7.0)));
			float curtain = step(0.6, hash12(cell + vec2(seed * 3.0, 0.0)));
			vec3 glass_col = mix(vec3(0.07, 0.09, 0.12), vec3(0.62, 0.58, 0.5), curtain * 0.55);
			col = mix(wall, glass_col, win);
			glass = win;
			col = mix(col, min(wall * 1.1 + 0.05, vec3(1.0)), slab);
			col = mix(col, vec3(0.17, 0.2, 0.22), rail * 0.6);
			float ac = rect_aa(f, vec2(bw * 0.62, 0.5), vec2(bw * 0.62 + 0.62, 0.92), fw)
				* step(0.62, hash12(cell * 1.9 + vec2(seed, 5.0)));
			col = mix(col, vec3(0.84, 0.84, 0.82), ac);
			emit += window_light(cell, seed, 0.42) * win * (1.0 - rail * 0.5) * 1.7;
		}
	} else if (style <= 3) {
		// Eclético / colonial (Centro): pilastras, cornijas, janelas altas em arco, venezianas
		vec3 trim = vec3(0.93, 0.91, 0.86);
		float gh = 4.6;
		float fh = 4.0;
		float bw = 3.4;
		float y = uv.y < gh ? uv.y : uv.y - gh;
		float floor_id = uv.y < gh ? 0.0 : floor(y / fh) + 1.0;
		float fy = uv.y < gh ? uv.y : fract(y / fh) * fh;
		float fhh = uv.y < gh ? gh : fh;
		vec2 cell = vec2(floor(uv.x / bw), floor_id);
		vec2 f = vec2(fract(uv.x / bw) * bw, fy);
		float pil = 1.0 - rect_aa(f, vec2(0.32, -1.0), vec2(bw - 0.32, 99.0), fw);
		float cornice = 1.0 - smoothstep(fhh - 0.38 - fw.y, fhh - 0.38 + fw.y, f.y);
		cornice = 1.0 - cornice;
		col = mix(wall, trim, max(pil * 0.85, cornice));
		float ww = floor_id == 0.0 ? 1.15 : 0.92;
		float top = fhh - (floor_id == 0.0 ? 0.75 : 0.62);
		float bottom = floor_id == 0.0 ? 0.0 : 0.85;
		float r = (bw * 0.5 - ww);
		vec2 c = vec2(bw * 0.5, top - r);
		float arch = step(f.y, top - r) + (1.0 - smoothstep(r - fw.x, r + fw.x, length(f - c))) * step(top - r, f.y);
		float win = rect_aa(f, vec2(ww, bottom), vec2(bw - ww, top), fw) * clamp(arch, 0.0, 1.0);
		float frame = rect_aa(f, vec2(ww - 0.12, bottom - 0.1), vec2(bw - ww + 0.12, top + 0.12), fw) - win;
		col = mix(col, trim, clamp(frame, 0.0, 1.0));
		float shut = step(hash12(cell + vec2(seed * 9.0, 2.0)), 0.38) * step(0.5, floor_id);
		float slats = 0.75 + 0.25 * step(0.5, fract(f.y * 9.0));
		vec3 shutter = mix(vec3(0.16, 0.36, 0.26), vec3(0.35, 0.22, 0.14), step(0.5, hash12(vec2(seed, 4.0)))) * slats;
		vec3 glass_col = floor_id == 0.0 && style == 3 ? vec3(0.12, 0.12, 0.12) : vec3(0.08, 0.1, 0.12);
		col = mix(col, mix(glass_col, shutter, shut), win);
		glass = win * (1.0 - shut);
		float balcony = rect_aa(f, vec2(ww - 0.2, bottom), vec2(bw - ww + 0.2, bottom + 0.62), fw) * step(0.5, floor_id);
		float bars = step(0.6, fract(f.x / 0.13));
		col = mix(col, vec3(0.08, 0.08, 0.09), balcony * bars * 0.85);
		float plinth = 1.0 - smoothstep(0.85, 0.85 + fw.y, uv.y);
		col = mix(col, vec3(0.56, 0.55, 0.52), plinth);
		emit += window_light(cell, seed, floor_id == 0.0 ? 0.65 : 0.3) * glass * 1.5;
	} else if (style == 4) {
		// Torre comercial envidraçada
		float fh = 3.6;
		vec2 cell = vec2(floor(uv.x / 1.5), floor(uv.y / fh));
		vec2 f = vec2(fract(uv.x / 1.5) * 1.5, fract(uv.y / fh) * fh);
		float pane = rect_aa(f, vec2(0.06, 0.95), vec2(1.44, fh - 0.06), fw);
		vec3 gl = vec3(0.2, 0.33, 0.4) * (0.85 + 0.25 * hash12(cell + vec2(seed, 0.0)));
		col = mix(vec3(0.3, 0.32, 0.34), gl, pane);
		glass = pane;
		emit += window_light(vec2(floor(cell.x / 3.0), cell.y), seed, 0.28) * pane * vec3(0.8, 0.9, 1.0) * 1.3;
	} else if (style <= 7) {
		// Construções de comunidade: tijolo aparente, reboco pintado ou bloco de concreto
		float mortar;
		vec3 brick = brick_color(uv, seed, mortar);
		if (style == 5) {
			col = brick;
		} else if (style == 6) {
			float peel = smoothstep(0.7, 0.74, vnoise(uv * 0.85 + seed * 20.0));
			col = wall * (0.86 + 0.18 * vnoise(uv * 1.7 + seed));
			col = mix(col, brick, peel);
		} else {
			vec2 bb = fract(vec2(uv.x / 0.4 + mod(floor(uv.y / 0.2), 2.0) * 0.5, uv.y / 0.2));
			float joint = 1.0 - rect_aa(bb, vec2(0.03, 0.06), vec2(0.97, 0.94), fwidth(uv / vec2(0.4, 0.2)) + 1e-4);
			col = mix(vec3(0.57, 0.56, 0.53), vec3(0.45, 0.44, 0.42), joint * 0.7) * (0.9 + 0.15 * vnoise(uv * 2.0));
		}
		float fh = 2.75;
		float bw = 3.3;
		vec2 cell = vec2(floor(uv.x / bw), floor(uv.y / fh));
		vec2 f = vec2(fract(uv.x / bw) * bw, fract(uv.y / fh) * fh);
		float beam = 1.0 - smoothstep(0.24, 0.26, f.y);
		float column = 1.0 - smoothstep(0.2, 0.22, f.x);
		vec3 concrete = vec3(0.58, 0.57, 0.54) * (0.88 + 0.2 * vnoise(uv * 3.0));
		if (style == 5) {
			col = mix(col, concrete, max(beam, column));
		}
		float has_win = step(0.4, hash12(cell + vec2(seed * 5.0, 0.0)));
		float wx = 0.9 + hash12(cell * 3.1) * 0.7;
		float win = rect_aa(f, vec2(wx, 0.95), vec2(wx + 1.0, 1.95), fw) * has_win;
		float wframe = rect_aa(f, vec2(wx - 0.09, 0.86), vec2(wx + 1.09, 2.04), fw) * has_win - win;
		vec3 paint = vec3(0.15, 0.42, 0.62);
		float pick = hash12(cell + vec2(seed * 2.0, 7.0));
		paint = pick < 0.25 ? vec3(0.85, 0.85, 0.82) : (pick < 0.5 ? vec3(0.2, 0.5, 0.3) : (pick < 0.75 ? vec3(0.62, 0.16, 0.14) : paint));
		col = mix(col, paint, clamp(wframe, 0.0, 1.0));
		float bars = (1.0 - smoothstep(0.018, 0.03, abs(fract((f.x - wx) / 0.17) - 0.5) * 0.17)) * step(0.45, pick);
		col = mix(col, vec3(0.08, 0.1, 0.12), win);
		col = mix(col, vec3(0.2, 0.2, 0.21), win * bars);
		glass = win * (1.0 - bars);
		float door = rect_aa(f, vec2(0.45, 0.0), vec2(1.35, 2.05), fw) * step(cell.y, 0.5)
			* step(hash12(cell + vec2(seed * 4.0, 11.0)), 0.32);
		col = mix(col, paint * 0.8, door);
		emit += window_light(cell, seed, 0.6) * win * 1.6;
	} else {
		// Institucional (base, associação): faixa de janelas em fita
		float fh = 3.5;
		vec2 cell = vec2(floor(uv.x / 1.4), floor(uv.y / fh));
		vec2 f = vec2(fract(uv.x / 1.4) * 1.4, fract(uv.y / fh) * fh);
		float win = rect_aa(f, vec2(0.08, 1.1), vec2(1.32, 2.6), fw) * step(1.0, uv.y);
		col = mix(wall, vec3(0.1, 0.12, 0.14), win);
		col = mix(col, wall * 0.6, 1.0 - smoothstep(0.9, 0.9 + fw.y, uv.y));
		glass = win;
		emit += window_light(vec2(floor(cell.x / 4.0), cell.y), seed, 0.55) * win * vec3(0.9, 0.95, 1.0) * 1.2;
	}

	// Desgaste: sujeira junto ao chão e escorridos de umidade
	if (style != 9 && style != 10) {
		float dirt = 1.0 - smoothstep(0.0, 1.5, uv.y);
		col *= 1.0 - dirt * 0.2;
		float streak = vnoise(vec2(uv.x * 2.1 + seed * 50.0, uv.y * 0.07));
		col *= 1.0 - smoothstep(0.62, 0.95, streak) * 0.16 * (1.0 - glass);
	}

	float wet = wetness * (1.0 - glass * 0.5);
	col *= 1.0 - wet * 0.22;
	rough = mix(rough, rough * 0.5, wet);
	rough = mix(rough, 0.14, glass);
	spec = mix(spec, 0.62, glass);

	ALBEDO = to_linear(col);
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = to_linear(emit);
}

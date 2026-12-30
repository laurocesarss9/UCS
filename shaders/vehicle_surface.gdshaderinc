// Fragmento comum dos veículos (incluído depois do vertex() de cada variante).

void fragment() {
	float k = COLOR.a;
	vec3 col = to_linear(COLOR.rgb);
	float rough = 0.9;
	float metal = 0.0;
	float spec = 0.4;
	float coat = 0.0;
	vec3 emit = vec3(0.0);
	float film = smoothstep(0.35, 1.0, dirt);        // além da poeira de todo carro: um véu, que sobe até o teto
	float grime = smoothstep(0.85 + film * 0.7, 0.2, v_pos.y) * dirt + film * 0.3;
	float speck = vnoise(vec2(v_pos.z * 3.1 + v_pos.x * 1.7, v_pos.y * 5.3) + 7.0) * 0.6 + vnoise(v_pos.zy * 17.0 + v_pos.x * 11.0) * 0.4;
	if (k < 0.05) {
		rough = 0.92;
		spec = 0.2;
	} else if (k < 0.15) {
		rough = 0.82;
		spec = 0.3;
		col = mix(col, vec3(0.12, 0.105, 0.085), grime * 0.35 * speck);
	} else if (k < 0.25) {
		rough = 0.52;
		spec = 0.45;
		col = mix(col, vec3(0.2, 0.17, 0.13), grime * 0.4 * speck);
	} else if (k < 0.35) {
		rough = 1.0;
		spec = 0.15;
	} else if (k < 0.45) {
		vec4 art = livery_at(v_pos, normalize(v_nor));
		col *= mix(v_paint, linear_in(art.rgb), art.a);
		rough = 0.34;
		metal = flake * (1.0 - art.a);
		spec = 0.55;
		coat = 1.0;
		float dust = min(grime * mix(speck, 0.35 + speck, film), 1.0);
		col = mix(col, vec3(0.3, 0.255, 0.2), dust * 0.55);
		rough = mix(rough, 0.8, dust);
		coat *= 1.0 - dust;
#ifdef VEHICLE_SCARS
		// tinta arrancada: primeiro o fundo claro, no meio da batida a chapa
		float worn = v_scar * smoothstep(0.42, 0.6, vnoise(v_pos.zy * vec2(26.0, 9.0) + v_pos.x * 13.0));
		col = mix(col, mix(vec3(0.38), vec3(0.1, 0.095, 0.09), smoothstep(0.45, 0.8, v_scar)), smoothstep(0.12, 0.4, worn));
		rough = mix(rough, 0.6, smoothstep(0.12, 0.4, worn));
#endif
	} else if (k < 0.55) {
		metal = 1.0;
		rough = 0.1;
	} else if (k < 0.65) {
		metal = 0.85;
		rough = 0.36;
		col = mix(col, vec3(0.2, 0.17, 0.13), grime * 0.3 * speck);
	} else if (k < 0.75) {
		rough = 0.4;
		float id = floor(v_plate + 0.5);             // interpolado, 56 pode chegar como 55,9999 e cair na placa vizinha
		if (UV.x < 1.5) {
			col *= linear_in(texture(plates, (UV + vec2(mod(id, 8.0), floor(id / 8.0))) * vec2(0.125, 0.0625)).rgb);
		} else if (UV.x < 3.5) {
			// letreiro de lâmpadas: 8 linhas, uma por fileira do atlas (tools/vehicles/gen_liveries.py)
			vec3 led = linear_in(texture(signs, vec2(UV.x - 2.0, (UV.y + mod(id, 8.0)) * 0.1)).rgb);
			emit = led * mix(1.5, 2.6, night_factor);
			col = vec3(0.012);
			rough = 0.16;
		} else {
			col = linear_in(texture(signs, vec2((UV.x - 4.0 + mod(id, 4.0)) * 0.25, 0.8 + (UV.y + floor(mod(id, 32.0) / 4.0)) * 0.025)).rgb);
		}
	} else if (k < 0.85) {
		emit = vec3(0.3, 0.33, 0.27) * v_glow;       // janela de ônibus vista de longe, com o salão aceso
		col *= 0.25;
		rough = 0.05;
		spec = 0.8;
		metal = 0.0;
	} else if (k < 0.95) {
		rough = 0.08;
		spec = 0.7;
	} else {
		emit = col * v_glow;
		col *= 0.55;
		rough = 0.12;
		spec = 0.7;
#ifdef VEHICLE_DIALS
		if (v_screen > 0.5) {
			vec3 art = screen(UV);
			emit = art * v_glow * 0.35;
			col = art * 0.25 + 0.01;
		}
#endif
	}
	if (k < 0.65) {
		emit = col * v_glow * 0.62;                  // salão do ônibus clareado pelas lâmpadas dele
	}
	float wet = wetness * step(k, 0.75);
	col *= 1.0 - wet * 0.15;
	rough = mix(rough, rough * 0.5, wet);
	float far = length(VERTEX);
	vec4 lamp = shelter_light((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, far);
	float dark = sun_gone(lamp.a, far);
	emit += col * lamp.rgb * (0.65 + 0.35 * dot(NORMAL, VIEW_MATRIX[1].xyz));
	AO = sky_left(lamp.a, dark);
	AO_LIGHT_AFFECT = dark;
	ALBEDO = light_out(col);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
#ifdef VEHICLE_COAT
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.06;
#endif
	EMISSION = light_out(emit);
}

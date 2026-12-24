// Luz dos postes à noite sem lâmpadas de verdade: a imagem do mapa inteiro visto de cima, com a mancha de cada
// uma (LampMap). O sombreador soma `ALBEDO * lamp_fill(...)` à emissão, e assim o chão, a gente e os carros
// embaixo do poste clareiam juntos em qualquer aparelho. Perto da câmera a força é `lamp_near`: quase nada onde
// há lâmpadas de verdade (StreetLights). Incluir depois de common.gdshaderinc.
//
// O canal A da imagem diz onde há um túnel: 0 a céu aberto, quase nada na boca, 1 onde a luz do dia já não chega.
// Lá as lâmpadas não apagam. O que está dentro (material "tunnel_*") ou se move (gente, carros) usa shelter_light;
// o resto, lamp_light, que deixa no escuro o morro por cima.
global uniform float night_factor;
global uniform sampler2D lamp_map : filter_linear, repeat_disable;
global uniform vec4 lamp_rect;                 // canto noroeste (x, z) e 1 / tamanho, em metros
global uniform float lamp_near;
global uniform vec3 tunnel_roof;               // altura do teto do túnel: x·X + y·Z + z
global uniform float shade_reach;              // até onde a sombra do sol é desenhada (m)

const float LAMP_POWER = 0.72;
const float DEEP_SHADE = 0.93;                 // da luz do céu, o que não chega ao meio do túnel
const float ROOFED = 0.012;                    // abaixo disto, A é céu aberto

float under_roof(vec3 world) {
	return step(world.y, dot(tunnel_roof, vec3(world.xz, 1.0)));
}

float lamp_reach(float far) {
	return LAMP_POWER * mix(lamp_near, 1.0, smoothstep(24.0, 62.0, far));
}

// Luz que chega ao ponto do mundo, em linear. `far` = distância da câmera.
vec3 lamp_light(vec3 world, float far) {
	if (night_factor < 0.01) {
		return vec3(0.0);
	}
	vec4 m = texture(lamp_map, (world.xz - lamp_rect.xy) * lamp_rect.zw);
	return m.rgb * (lamp_reach(far) * night_factor * (1.0 - step(ROOFED, m.a) * (1.0 - under_roof(world))));
}

// A mesma, pronta para multiplicar o ALBEDO já gravado.
vec3 lamp_fill(vec3 world, float far) {
	return light_out(lamp_light(world, far));
}

// Para o que está ou pode estar dentro do túnel: a luz (rgb) e quanto o ponto está lá dentro (a).
vec4 shelter_light(vec3 world, float far) {
	vec4 m = texture(lamp_map, (world.xz - lamp_rect.xy) * lamp_rect.zw);
	float roofed = step(ROOFED, m.a);
	float inside = roofed * under_roof(world);
	return vec4(m.rgb * (lamp_reach(far) * mix(night_factor * (1.0 - roofed), 1.0, inside)), m.a * inside);
}

// Quem se move pega sol pela sombra desenhada; dentro do túnel, onde ela já não alcança, quem o tira é o material:
// AO = sky_left(...) e AO_LIGHT_AFFECT = sun_gone(...).
float sun_gone(float inside, float far) {
	return step(ROOFED, inside) * smoothstep(shade_reach * 0.8, shade_reach, far);
}

float sky_left(float inside, float gone) {
	return 1.0 - DEEP_SHADE * max(inside, gone);
}

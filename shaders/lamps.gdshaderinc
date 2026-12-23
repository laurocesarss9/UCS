// Luz dos postes à noite sem lâmpadas de verdade: a imagem do mapa inteiro visto de cima, com a mancha de cada
// uma (LampMap). O sombreador soma `ALBEDO * lamp_fill(...)` à emissão, e assim o chão, a gente e os carros
// embaixo do poste clareiam juntos em qualquer aparelho. Perto da câmera a força é `lamp_near`: quase nada onde
// há lâmpadas de verdade (StreetLights). Incluir depois de common.gdshaderinc.
global uniform float night_factor;
global uniform sampler2D lamp_map : filter_linear, repeat_disable;
global uniform vec4 lamp_rect;                 // canto noroeste (x, z) e 1 / tamanho, em metros
global uniform float lamp_near;

const float LAMP_POWER = 0.72;

// Luz que chega ao ponto do mundo, em linear. `far` = distância da câmera.
vec3 lamp_light(vec3 world, float far) {
	if (night_factor < 0.01) {
		return vec3(0.0);
	}
	vec3 c = texture(lamp_map, (world.xz - lamp_rect.xy) * lamp_rect.zw).rgb;
	return c * (LAMP_POWER * night_factor * mix(lamp_near, 1.0, smoothstep(24.0, 62.0, far)));
}

// A mesma, pronta para multiplicar o ALBEDO já gravado.
vec3 lamp_fill(vec3 world, float far) {
	return light_out(lamp_light(world, far));
}

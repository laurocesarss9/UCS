// Funções compartilhadas pelos shaders do UCS (hash sem seno: estável em GPUs móveis).

// Interiores (lojas, casas): o céu azul quase não entra (AO reduz só a luz ambiente; lâmpadas
// OmniLight e o sol pela porta continuam iguais) e uma luz de preenchimento neutra-quente faz o
// papel das lâmpadas do teto e da luz rebatida. Somada como emissão sobre o albedo.
const float INDOOR_SHADE = 0.7;
const vec3 INDOOR_FILL = vec3(0.16, 0.15, 0.135);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

// Retângulo com borda suavizada (antisserrilhado) em coordenadas locais.
float rect_aa(vec2 p, vec2 lo, vec2 hi, vec2 fw) {
	vec2 a = smoothstep(lo - fw, lo + fw, p);
	vec2 b = smoothstep(hi + fw, hi - fw, p);
	return a.x * a.y * b.x * b.y;
}

// As cores do projeto (vértices e constantes) são escritas em sRGB; o pipeline espera linear.
vec3 to_linear(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

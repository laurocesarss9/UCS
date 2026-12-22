// Imagem de câmera de segurança: pouca cor, pouca definição, linhas de varredura, chiado e borda escura.
shader_type canvas_item;

uniform float time = 0.0;
uniform float lines = 300.0;       // linhas de imagem na altura do quadro
uniform float jump = 0.0;          // 1 = acabou de pular de trecho: a imagem rasga por um instante

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 grid = vec2(lines * size.x / size.y, lines);
	float row = floor(UV.y * lines);
	float tear = (hash(vec2(floor(row / 9.0), floor(time * 24.0))) - 0.5) * 0.09 * jump;
	vec2 uv = vec2(UV.x + tear, UV.y);
	vec2 cell = (floor(uv * grid) + 0.5) / grid;
	// a cor escorre um pouco para o lado, como em vídeo barato
	vec3 sharp = texture(TEXTURE, mix(cell, uv, 0.45)).rgb;
	vec3 smear = texture(TEXTURE, cell + vec2(2.2 / grid.x, 0.0)).rgb;
	float light = dot(sharp, vec3(0.3, 0.59, 0.11));
	vec3 col = mix(vec3(light), vec3(light) + (smear - vec3(dot(smear, vec3(0.3, 0.59, 0.11)))), 0.55);
	col = pow(max(col, vec3(0.0)), vec3(0.92)) * vec3(0.93, 1.0, 0.96) * 1.06;
	float grain = hash(floor(uv * grid) + floor(time * 15.0) * 7.31) - 0.5;
	col += grain * mix(0.09, 0.3, jump);
	col *= 0.93 + 0.07 * step(0.5, fract(UV.y * lines * 0.5));
	vec2 d = (UV - 0.5) * vec2(1.05, 1.0);
	col *= 1.0 - smoothstep(0.34, 0.8, length(d)) * 0.75;
	COLOR = vec4(col, 1.0);
}

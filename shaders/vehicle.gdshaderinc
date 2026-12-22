// Aparência dos veículos: a mesma para o carro dirigível (vehicle.gdshader) e para a frota estacionada e do
// trânsito, desenhada em MultiMesh (vehicle_fleet.gdshader).
//   COLOR.rgb = cor (na pintura, multiplica a cor do carro) | COLOR.a = classe do material:
//     0.0 fosco · 0.1 borracha · 0.2 plástico · 0.3 tecido · 0.4 pintura · 0.5 cromado · 0.6 metal
//     0.7 placa · 0.8 vidro opaco · 0.9 lente · 1.0 lâmpada
//   UV2.x = canal de luz (CarShell.Lamp) | UV2.y = roda (0 não · 1 traseira · 2 dianteira)
//   UV = posição na placa ou, nas rodas, o centro do cubo (z, y)
#include "res://shaders/common.gdshaderinc"

global uniform float night_factor;
global uniform float wetness;

// Adesivos (faixas, letras, brasão): as duas laterais, o capô, o teto e a traseira num atlas (tools/vehicles).
uniform sampler2D livery : source_color, hint_default_transparent, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 livery_box = vec4(-2.3, 4.6, 0.2, 1.55);      // z da frente, comprimento, y de baixo, altura
uniform vec2 livery_top = vec2(0.0);                        // meia largura e largura do carro; 0 = sem adesivo em cima
uniform sampler2D plates : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float half_track = 0.75;                            // do meio do carro ao centro da roda
uniform float flake = 0.3;                                  // brilho metálico da pintura
uniform float dirt = 0.35;

const int L_HEAD = 1;
const int L_STOP = 2;
const int L_LEFT = 4;
const int L_RIGHT = 8;
const int L_REVERSE = 16;
const int L_SIREN = 32;
const int L_ON = 64;                                        // chave ligada (painel, luz de rodagem)

varying vec3 v_pos;
varying vec3 v_nor;
varying vec3 v_paint;
varying float v_glow;
varying float v_plate;
#ifdef VEHICLE_SCARS
varying float v_scar;
#endif

// Rodas que fazem parte da malha: giram em volta do cubo (z, y em `at`) e as da frente esterçam.
void turn_wheel(inout vec3 p, inout vec3 n, vec2 at, float kind, float spin_angle, float steer_angle) {
	if (kind < 0.5) {
		return;
	}
	vec3 hub = vec3(sign(p.x) * half_track, at.y, at.x);
	float c = cos(spin_angle);
	float s = sin(spin_angle);
	mat3 m = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
	if (kind > 1.5) {
		float a = cos(steer_angle);
		float b = sin(steer_angle);
		m = mat3(vec3(a, 0.0, -b), vec3(0.0, 1.0, 0.0), vec3(b, 0.0, a)) * m;
	}
	p = hub + m * (p - hub);
	n = m * n;
}

// Pisca do giroflex: lado A e lado B se revezam, cada um em rajada dupla.
float siren_flash(float t, float side) {
	float c = fract(t * 1.35 + side * 0.5);
	return step(c, 0.42) * step(0.3, fract(c * 9.5));
}

// Energia da lâmpada deste vértice.
float lamp_glow(int channel, int on, float t) {
	float dark = mix(0.35, 1.0, night_factor);
	float blink = smoothstep(0.42, 0.5, abs(fract(t * 1.45) - 0.5) * 2.0);
	if (channel == 1) return (on & L_HEAD) != 0 ? 5.0 * dark : 0.0;
	if (channel == 2) return (on & L_ON) != 0 ? 2.2 : 0.0;
	if (channel == 3) return (on & L_HEAD) != 0 ? 1.3 * dark : 0.0;
	if (channel == 4) return (on & L_STOP) != 0 ? 3.6 : ((on & L_HEAD) != 0 ? 0.5 * dark : 0.0);
	if (channel == 5) return (on & L_REVERSE) != 0 ? 2.4 : 0.0;
	if (channel == 6) return (on & L_LEFT) != 0 ? 3.0 * blink : 0.0;
	if (channel == 7) return (on & L_RIGHT) != 0 ? 3.0 * blink : 0.0;
	if (channel == 8) return (on & L_SIREN) != 0 ? 7.0 * siren_flash(t, 0.0) : 0.0;
	if (channel == 9) return (on & L_SIREN) != 0 ? 7.0 * siren_flash(t, 1.0) : 0.0;
	if (channel == 10) return (on & L_ON) != 0 ? 0.25 + 0.5 * night_factor : 0.0;
	if (channel == 11) return 0.9 * night_factor;
	return 0.0;
}

// Adesivo no ponto do carro: cor e cobertura.
vec4 livery_at(vec3 p, vec3 n) {
	float u = (p.z - livery_box.x) / livery_box.y;
	float v = 1.0 - (p.y - livery_box.z) / livery_box.w;
	// atlas: lateral direita (0 a 0,34), lateral esquerda (0,34 a 0,68), embaixo: capô e teto, traseira
	if (abs(n.x) > 0.42 && v > 0.0 && v < 1.0) {
		vec2 at = n.x > 0.0 ? vec2(1.0 - u, v * 0.34) : vec2(u, 0.34 + v * 0.34);
		return texture(livery, at) * smoothstep(0.42, 0.55, abs(n.x));
	}
	if (livery_top.y <= 0.0) {
		return vec4(0.0);
	}
	float x = (p.x + livery_top.x) / livery_top.y;
	if (n.y > 0.55) {
		return texture(livery, vec2(clamp(u, 0.0, 1.0) * 0.68, 0.68 + 0.32 * clamp(1.0 - x, 0.0, 1.0)));
	}
	if (n.z > 0.45) {
		return texture(livery, vec2(0.68 + 0.32 * clamp(x, 0.0, 1.0), 0.68 + 0.32 * clamp(v, 0.0, 1.0)));
	}
	return vec4(0.0);
}

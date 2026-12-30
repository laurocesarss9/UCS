// Aparência dos veículos: a mesma para o carro dirigível (vehicle.gdshader) e para a frota estacionada e do
// trânsito, desenhada em MultiMesh (vehicle_fleet.gdshader).
//   COLOR.rgb = cor (na pintura, multiplica a cor do carro) | COLOR.a = classe do material:
//     0.0 fosco · 0.1 borracha · 0.2 plástico · 0.3 tecido · 0.4 pintura · 0.5 cromado · 0.6 metal
//     0.7 impresso (placa, letreiro) · 0.8 vidro opaco · 0.9 lente · 1.0 lâmpada
//   UV2.x = canal de luz (CarShell.Lamp) | UV2.y = o que se mexe (CarShell.Moves; ver move_part)
//   UV = posição no impresso ou, no que se mexe, o que move_part precisa saber
#include "res://shaders/common.gdshaderinc"
#include "res://shaders/lamps.gdshaderinc"

global uniform float wetness;

// Adesivos (faixas, letras, brasão): as duas laterais, o capô, o teto e a traseira num atlas (tools/vehicles).
uniform sampler2D livery : source_color, hint_default_transparent, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 livery_box = vec4(-2.3, 4.6, 0.2, 1.55);      // z da frente, comprimento, y de baixo, altura
uniform vec2 livery_top = vec2(0.0);                        // meia largura e largura do carro; 0 = sem adesivo em cima
uniform float livery_split = 0.68;                          // onde acaba o teto no atlas; o que sobra até 0,68 é a frente
uniform sampler2D plates : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D signs : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;   // ônibus
uniform sampler2D people : hint_default_white, filter_nearest, repeat_disable;   // quem dirige, por placa (Motorist)
uniform ivec2 crew = ivec2(-1, 1);                          // nela, as colunas de quem trabalha no carro: (primeira, quantas)
uniform float crowding = 0.6;                               // quanto dos lugares do ônibus vai ocupado
uniform float half_track = 0.75;                            // do meio do carro ao centro da roda
uniform vec4 fork = vec4(0.0);                              // moto: por onde passa o eixo da direção (y, z) e a inclinação dele (seno, cosseno)
uniform mat4 thigh_down = mat4(1.0);                        // e, parada, por onde a perna esquerda de quem a pilota vai da
uniform mat4 shin_down = mat4(1.0);                         // pedaleira ao chão (CarPeople.foot_down)
uniform mat4 boot_down = mat4(1.0);
uniform float flake = 0.3;                                  // brilho metálico da pintura
uniform float dirt = 0.35;

const int L_HEAD = 1;
const int L_STOP = 2;
const int L_LEFT = 4;
const int L_RIGHT = 8;
const int L_REVERSE = 16;
const int L_SIREN = 32;
const int L_ON = 64;                                        // chave ligada (painel, luz de rodagem)
const int L_CREW = 128;                                     // há gente dentro (FleetCar.DRIVER)
const int L_DEAD = 256;                                     // a lanterna esquerda queimou (FleetCar.DEAD_LAMP)

const float PAINT_SLOTS = 16.0;                             // cores na paleta (VehicleCatalog.PAINT_SLOTS)

const vec3 SKINS[6] = {vec3(0.94, 0.76, 0.63), vec3(0.82, 0.61, 0.47), vec3(0.69, 0.48, 0.35), vec3(0.55, 0.37, 0.26), vec3(0.41, 0.27, 0.19), vec3(0.3, 0.2, 0.15)};
const vec3 HAIRS[5] = {vec3(0.07, 0.06, 0.06), vec3(0.13, 0.09, 0.07), vec3(0.24, 0.16, 0.11), vec3(0.52, 0.5, 0.48), vec3(0.4, 0.27, 0.15)};
const vec3 SHIRTS[8] = {vec3(0.88, 0.87, 0.84), vec3(0.16, 0.24, 0.42), vec3(0.62, 0.16, 0.15), vec3(0.2, 0.2, 0.22), vec3(0.86, 0.66, 0.2), vec3(0.22, 0.45, 0.36), vec3(0.45, 0.55, 0.68), vec3(0.72, 0.42, 0.5)};

varying vec3 v_pos;
varying vec3 v_nor;
varying vec3 v_paint;
varying float v_glow;
varying float v_plate;
#ifdef VEHICLE_SCARS
varying float v_scar;
#endif

// Frente da moto: gira em volta do eixo inclinado da direção.
void turn_fork(inout vec3 p, inout vec3 n, float angle) {
	vec3 axis = vec3(0.0, fork.w, fork.z);
	vec3 from = vec3(0.0, fork.x, fork.y);
	float c = cos(angle);
	float s = sin(angle);
	vec3 d = p - from;
	p = from + d * c + cross(axis, d) * s + axis * dot(axis, d) * (1.0 - c);
	n = n * c + cross(axis, n) * s + axis * dot(axis, n) * (1.0 - c);
}

// Rodas que fazem parte da malha: giram em volta do cubo (z, y em `at`) e as da frente esterçam.
void turn_wheel(inout vec3 p, inout vec3 n, vec2 at, float kind, float spin_angle, float steer_angle) {
	if (kind < 0.5) {
		return;
	}
	vec3 hub = vec3(sign(p.x) * half_track, at.y, at.x);
	float c = cos(spin_angle);
	float s = sin(spin_angle);
	mat3 m = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
	if (kind > 1.5 && fork.w > 0.0) {
		p = hub + m * (p - hub);
		n = m * n;
		turn_fork(p, n, steer_angle);
		return;
	}
	if (kind > 1.5) {
		float a = cos(steer_angle);
		float b = sin(steer_angle);
		m = mat3(vec3(a, 0.0, -b), vec3(0.0, 1.0, 0.0), vec3(b, 0.0, a)) * m;
	}
	p = hub + m * (p - hub);
	n = m * n;
}

// Gente dentro do carro (CarPeople): `at` = lugar e pedaço. Quem não está some num ponto só, debaixo do piso. As cores de
// quem dirige vêm da textura `people` (uma coluna por placa, uma fileira por pedaço); as dos passageiros, de um sorteio.
// Na moto, as mãos (e, em parte, os antebraços) vão com o guidão, e o pé esquerdo desce ao chão (`foot`: 0 na pedaleira).
void seat_person(inout vec3 p, inout vec3 n, inout vec4 col, vec2 at, int on, float plate, float steer_angle, float foot) {
	float seat = floor(at.x + 0.5);
	vec2 who = vec2(seat * 1.7 + 0.3, plate * 3.1 + 0.7);
	if ((on & L_CREW) == 0 || (seat > 0.5 && hash12(who) > crowding)) {
		p = vec3(0.0, 0.35, 0.0);
		return;
	}
	if (fork.w > 0.0 && abs(p.x) > 0.1 && (at.y < 0.5 || abs(at.y - 2.0) < 0.5)) {
		turn_fork(p, n, steer_angle * (1.0 - smoothstep(fork.y + 0.14, fork.y + 0.36, p.z)));
	}
	float bone = floor((at.x - seat) * 10.0 + 0.5);
	if (bone > 0.5 && foot > 0.0) {
		mat4 down = bone < 1.5 ? thigh_down : (bone < 2.5 ? shin_down : boot_down);
		p = mix(p, (down * vec4(p, 1.0)).xyz, foot);
		n = normalize(mix(n, mat3(down) * n, foot));
	}
	if (seat < 0.5) {
		int i = int(plate + 0.5);
		col.rgb = texelFetch(people, ivec2(crew.x < 0 ? i : crew.x + i % crew.y, int(at.y + 0.5)), 0).rgb;
	} else if (at.y < 0.5) {
		col.rgb = SKINS[int(hash12(who + 5.3) * 5.99)];
	} else if (at.y < 1.5) {
		col.rgb = HAIRS[int(hash12(who + 9.1) * 4.99)];
	} else if (at.y < 2.5) {
		col.rgb = SHIRTS[int(hash12(who + 2.9) * 7.99)];
	} else {
		col.rgb = mix(vec3(0.12, 0.15, 0.22), vec3(0.3, 0.27, 0.23), step(0.6, hash12(who + 3.7)));
	}
}

// Folha de porta do ônibus: gira para dentro em volta da dobradiça (`at` = z, x); `way` = para que lado ela vai em z.
void fold_leaf(inout vec3 p, inout vec3 n, vec2 at, float way, float open) {
	float a = open * 1.5;
	float c = cos(a);
	float s = sin(a) * way;
	mat2 m = mat2(vec2(c, s), vec2(-s, c));       // colunas: para onde vão x e z
	vec2 q = m * (p.xz - at.yx);
	p.xz = at.yx + q;
	n.xz = m * n.xz;
}

// O que se mexe dentro da malha (CarShell.Moves): 1 e 2 rodas, 3 gente, 4 e 5 folhas de porta, 6 frente da moto, 7 descanso
// dela, recolhido enquanto houver alguém em cima.
void move_part(inout vec3 p, inout vec3 n, inout vec4 col, vec2 at, float kind, float spin_angle, float steer_angle, float open, int on, float plate, float foot) {
	if (kind < 0.5) {
		return;
	}
	if (kind < 2.5) {
		turn_wheel(p, n, at, kind, spin_angle, steer_angle);
	} else if (kind < 3.5) {
		seat_person(p, n, col, at, on, plate, steer_angle, foot);
	} else if (kind < 5.5) {
		fold_leaf(p, n, at, kind < 4.5 ? 1.0 : -1.0, open);
	} else if (kind < 6.5) {
		turn_fork(p, n, steer_angle);
	} else if ((on & L_CREW) != 0) {
		p = vec3(0.0, 0.35, 0.0);
	}
}

// Pisca do giroflex: lado A e lado B se revezam, cada um em rajada dupla.
float siren_flash(float t, float side) {
	float c = fract(t * 1.35 + side * 0.5);
	return step(c, 0.42) * step(0.3, fract(c * 9.5));
}

// Energia da lâmpada deste vértice (`x`: lado do carro em que ele está).
float lamp_glow(int channel, int on, float t, float x) {
	if ((on & L_DEAD) != 0 && (x < -0.2 || fork.w > 0.0) && (channel == 3 || channel == 4)) return 0.0;      // a moto só tem uma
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
	if (channel == 10) return (on & L_ON) != 0 ? 2.0 + 3.0 * night_factor : 0.0;
	if (channel == 11) return 0.9 * night_factor;
	if (channel == 12) return (on & L_ON) != 0 ? night_factor : 0.0;
	if (channel == 13) return (on & L_SIREN) != 0 ? 600.0 * siren_flash(t, 0.0) : 0.0;      // lente fumê, 85 vezes mais escura
	if (channel == 14) return (on & L_SIREN) != 0 ? 600.0 * siren_flash(t, 1.0) : 0.0;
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
		return texture(livery, vec2(clamp(u, 0.0, 1.0) * livery_split, 0.68 + 0.32 * clamp(1.0 - x, 0.0, 1.0)));
	}
	if (n.z < -0.45 && livery_split < 0.67) {
		return texture(livery, vec2(mix(livery_split, 0.68, clamp(1.0 - x, 0.0, 1.0)), 0.68 + 0.32 * clamp(v, 0.0, 1.0)));
	}
	if (n.z > 0.45) {
		return texture(livery, vec2(0.68 + 0.32 * clamp(x, 0.0, 1.0), 0.68 + 0.32 * clamp(v, 0.0, 1.0)));
	}
	return vec4(0.0);
}

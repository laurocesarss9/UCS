// Carro dirigível (nós próprios: carroceria, portas, rodas, amassados). Ver vehicle.gdshaderinc.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#define VEHICLE_SCARS
#define VEHICLE_DIALS
#include "res://shaders/vehicle.gdshaderinc"
#include "res://shaders/vehicle_dents.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.9);
uniform int lights = 0;
uniform float clock = 0.0;              // relógio do pisca, o mesmo das luzes de verdade
uniform float plate = 0.0;
uniform float spin = 0.0;               // giro e esterço das rodas nas malhas de longe
uniform float steer = 0.0;
uniform float leaves = 0.0;             // portas do ônibus: 0 fechadas, 1 abertas
uniform float foot = 0.0;               // moto: o pé esquerdo de quem a pilota, da pedaleira (0) ao chão (1)
uniform vec3 dials = vec3(0.0);         // ponteiros: giro e velocidade (0 a 1) e combustível
instance uniform vec3 part_offset = vec3(0.0);   // onde a peça (porta) fica no carro

varying float v_screen;

float bar(float x, float at, float half_wide) {
	float w = fwidth(x) + 0.0001;
	return 1.0 - smoothstep(half_wide, half_wide + w, abs(x - at));
}

// Mostrador redondo (p em raios do disco): marcas, faixa vermelha e ponteiro em `k`.
vec3 dial(vec2 p, float k, float marks, float red_from) {
	float r = length(p);
	if (r > 1.0) {
		return vec3(0.0);
	}
	float a = atan(p.x, p.y);
	float t = (a + 2.3) / 4.6;
	float on_arc = step(0.0, t) * step(t, 1.0);
	float step_at = abs(fract(t * marks + 0.5) - 0.5) / marks * 4.6 * r;
	float tick = (1.0 - smoothstep(0.02, 0.045, step_at)) * step(0.7, r) * step(r, 0.88) * on_arc;
	vec3 c = mix(vec3(0.75, 0.85, 0.9), vec3(1.0, 0.12, 0.08), step(red_from, t)) * tick;
	c += vec3(0.05, 0.32, 0.4) * bar(r, 0.95, 0.018);
	vec2 to = vec2(sin(mix(-2.3, 2.3, k)), cos(mix(-2.3, 2.3, k)));
	float along = dot(p, to);
	float beside = abs(p.x * to.y - p.y * to.x);
	float needle = (1.0 - smoothstep(0.035, 0.07, beside + max(along, 0.0) * 0.02)) * step(-0.12, along) * step(along, 0.82);
	c = mix(c, vec3(1.0, 0.32, 0.05), needle);
	return mix(c, vec3(0.06), 1.0 - smoothstep(0.12, 0.15, r));
}

// O que aparece nas telas do painel: mostradores (uv.x de 0 a 1) e rádio (de 2 a 3).
vec3 screen(vec2 uv) {
	if (uv.x < 1.5) {
		vec2 p = vec2(uv.x * 3.46, 1.0 - uv.y);
		vec3 c = dial((p - vec2(0.62, 0.5)) / 0.47, dials.x, 7.0, 0.86) + dial((p - vec2(2.84, 0.5)) / 0.47, dials.y, 9.0, 1.1);
		// combustível e temperatura, no meio
		vec2 m = (p - vec2(1.38, 0.0)) / vec2(0.7, 1.0);
		if (m.x > 0.0 && m.x < 1.0) {
			float lit = step(m.x, dials.z) * step(0.12, fract(m.x * 8.0));
			c += vec3(0.2, 0.75, 0.85) * lit * bar(m.y, 0.26, 0.05) + vec3(0.16, 0.2, 0.22) * step(0.12, fract(m.x * 8.0)) * bar(m.y, 0.26, 0.05);
			c += vec3(0.5, 0.85, 0.9) * step(0.5, fract(m.x * 9.0 + floor(m.y * 14.0) * 0.37)) * bar(m.y, 0.66, 0.14) * step(0.2, m.x) * step(m.x, 0.8);
		}
		return c;
	}
	vec2 p = vec2(uv.x - 2.0, uv.y);
	float frame = step(0.04, p.x) * step(p.x, 0.96) * step(0.07, p.y) * step(p.y, 0.93);
	float row = step(0.5, fract(p.x * 13.0 + floor(p.y * 5.0) * 0.61)) * step(0.35, fract(p.y * 5.0)) * step(p.x, 0.35 + 0.5 * fract(floor(p.y * 5.0) * 0.43));
	return (vec3(0.02, 0.09, 0.13) + vec3(0.35, 0.8, 0.95) * row * step(0.1, p.x)) * frame;
}

void vertex() {
	move_part(VERTEX, NORMAL, COLOR, UV, UV2.y, spin, steer, leaves, lights, plate, foot);
	vec3 p = VERTEX + part_offset;
	v_pos = p;
	v_nor = NORMAL;
	v_scar = apply_dents(p, NORMAL);
	VERTEX = p - part_offset;
	v_paint = linear_in(paint);
	v_glow = lamp_glow(int(UV2.x + 0.5), lights, clock, p.x);
	v_plate = plate;
	v_screen = abs(UV2.x - 10.0) < 0.1 ? 1.0 : 0.0;
}

#include "res://shaders/vehicle_surface.gdshaderinc"

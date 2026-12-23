// Clarão das lentes acesas dos semáforos: um quadrado virado para a câmera, que não encolhe além de um tanto
// na tela (o sinal continua legível de longe, também sem o brilho do pós-processamento).
//   UV2.x = qual lente | UV = canto do quadrado (−1 a 1) | NORMAL = para onde a lente aponta
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

global uniform float night_factor;

uniform float size = 0.17;
uniform float least = 0.0062;               // tamanho mínimo, em fração da distância

varying flat vec3 v_color;
varying float v_on;

void vertex() {
	int lens = int(UV2.x + 0.5);
	int lit = int(INSTANCE_CUSTOM.x + 0.5);
	float blink = step(0.5, fract(TIME * 0.9 + INSTANCE_CUSTOM.y));
	float on = lit == 3 ? (lens == 1 ? blink : 0.0) : float(lit == lens);
	v_color = lens == 0 ? vec3(1.0, 0.045, 0.02) : (lens == 1 ? vec3(1.0, 0.5, 0.03) : vec3(0.05, 0.95, 0.4));
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_dir = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float dist = length(at);
	float facing = dot(out_dir, -at / max(dist, 0.001));
	v_on = on * smoothstep(0.05, 0.35, facing);
	float half_size = max(size * mix(1.0, 1.9, night_factor), dist * least) * step(0.001, v_on);
	at += out_dir * 0.03;
	at.xy += UV * half_size;
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float r = length(UV);
	float core = pow(clamp(1.0 - r, 0.0, 1.0), 2.6);
	ALBEDO = light_out(v_color * core * v_on * mix(0.5, 0.95, night_factor));
	ALPHA = 1.0;
}

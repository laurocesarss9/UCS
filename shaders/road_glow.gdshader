// Luz que um carro joga na rua à noite, somada ao chão (FleetLights): o facho dos faróis baixos ou, com
// INSTANCE_CUSTOM.a = 1, uma mancha de borda macia (lanternas, salão do ônibus). Uma instância por mancha.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

global uniform float wetness;

varying flat vec4 v_glow;
varying vec2 v_at;                 // x: −1..1 de um lado ao outro; y: 0 no para-choque, 1 no fim do alcance

void vertex() {
	v_glow = INSTANCE_CUSTOM;
	v_at = vec2(VERTEX.x * 2.0, -VERTEX.z);
}

float lobe(float x, float w) {
	x /= w;
	return exp(-x * x * 2.2);
}

void fragment() {
	float k;
	if (v_glow.a > 0.5) {
		vec2 c = max(abs(vec2(v_at.x, v_at.y * 2.0 - 1.0)) - 0.3, vec2(0.0)) / 0.7;
		k = pow(clamp(1.0 - length(c), 0.0, 1.0), 1.7);
	} else {
		// dois faróis que abrem e se juntam; o clarão mais forte fica alguns metros à frente
		float w = mix(0.17, 0.7, v_at.y);
		float off = mix(0.15, 0.22, v_at.y);
		k = lobe(v_at.x - off, w) + lobe(v_at.x + off, w);
		k *= smoothstep(0.0, 0.16, v_at.y) * pow(max(1.0 - v_at.y, 0.0), 1.45);
		k *= smoothstep(1.0, 0.72, abs(v_at.x));
	}
	ALBEDO = added_out(to_linear(v_glow.rgb) * k * (0.62 + wetness * 0.5));
}

// Frota (carros estacionados e do trânsito) em MultiMesh. Ver vehicle.gdshaderinc.
//   INSTANCE_CUSTOM: x = cor na paleta + 16 × placa | w = luzes acesas (bits)
//   y = giro das rodas; na moto, mais 8 × (0 a 7) conforme o pé de quem a pilota vai da pedaleira ao chão
//   z = esterço; de 10 em diante, parado de portas abertas: 10 + quanto estão abertas (0 a 1)
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/vehicle.gdshaderinc"

uniform sampler2D palette : source_color, filter_nearest, repeat_disable;

void vertex() {
	float look = floor(INSTANCE_CUSTOM.x + 0.5);
	v_plate = floor(look / PAINT_SLOTS);
	int on = int(INSTANCE_CUSTOM.w + 0.5);
	float open = max(INSTANCE_CUSTOM.z - 10.0, 0.0);
	float foot = floor(INSTANCE_CUSTOM.y / 8.0);
	move_part(VERTEX, NORMAL, COLOR, UV, UV2.y, INSTANCE_CUSTOM.y - foot * 8.0, INSTANCE_CUSTOM.z < 5.0 ? INSTANCE_CUSTOM.z : 0.0, open, on, v_plate, foot / 7.0);
	v_pos = VERTEX;
	v_nor = NORMAL;
	v_paint = linear_in(textureLod(palette, vec2((mod(look, PAINT_SLOTS) + 0.5) / float(textureSize(palette, 0).x), 0.5), 0.0).rgb);
	v_glow = lamp_glow(int(UV2.x + 0.5), on, TIME + v_plate * 0.37, VERTEX.x);
}

#include "res://shaders/vehicle_surface.gdshaderinc"

// Frota (carros estacionados e do trânsito) em MultiMesh. Ver vehicle.gdshaderinc.
//   INSTANCE_CUSTOM: x = cor na paleta + 64 × placa | y = giro das rodas | z = esterço | w = luzes acesas (bits)
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/vehicle.gdshaderinc"

uniform sampler2D palette : source_color, filter_nearest, repeat_disable;

void vertex() {
	turn_wheel(VERTEX, NORMAL, UV, UV2.y, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z);
	v_pos = VERTEX;
	v_nor = NORMAL;
	float look = floor(INSTANCE_CUSTOM.x + 0.5);
	v_plate = floor(look / 64.0);
	v_paint = textureLod(palette, vec2((mod(look, 64.0) + 0.5) / float(textureSize(palette, 0).x), 0.5), 0.0).rgb;
	v_glow = lamp_glow(int(UV2.x + 0.5), int(INSTANCE_CUSTOM.w + 0.5), TIME + v_plate * 0.37);
}

#include "res://shaders/vehicle_surface.gdshaderinc"

// Carro dirigível (nós próprios: carroceria, portas, rodas, amassados). Ver vehicle.gdshaderinc.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#define VEHICLE_SCARS
#include "res://shaders/vehicle.gdshaderinc"
#include "res://shaders/vehicle_dents.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.9);
uniform int lights = 0;
uniform float clock = 0.0;              // relógio do pisca, o mesmo das luzes de verdade
uniform float plate = 0.0;
uniform float spin = 0.0;               // giro e esterço das rodas nas malhas de longe
uniform float steer = 0.0;
instance uniform vec3 part_offset = vec3(0.0);   // onde a peça (porta) fica no carro

void vertex() {
	turn_wheel(VERTEX, NORMAL, UV, UV2.y, spin, steer);
	vec3 p = VERTEX + part_offset;
	v_pos = p;
	v_nor = NORMAL;
	v_scar = apply_dents(p, NORMAL);
	VERTEX = p - part_offset;
	v_paint = paint;
	v_glow = lamp_glow(int(UV2.x + 0.5), lights, clock);
	v_plate = plate;
}

#include "res://shaders/vehicle_surface.gdshaderinc"

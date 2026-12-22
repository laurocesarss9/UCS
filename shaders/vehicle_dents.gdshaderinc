// Amassados do carro dirigível: cada batida empurra a lataria em volta de um ponto (VehicleVisual.dent).
uniform int dent_count = 0;
uniform vec4 dents[8];            // ponto no carro e raio
uniform vec4 dent_push[8];        // para onde a chapa foi (m)

float apply_dents(inout vec3 p, inout vec3 n) {
	float scar = 0.0;
	for (int i = 0; i < dent_count; i++) {
		vec3 d = p - dents[i].xyz;
		float r2 = dents[i].w * dents[i].w;
		float q = dot(d, d) / r2;
		if (q < 1.0) {
			float f = (1.0 - q) * (1.0 - q);
			vec3 push = dent_push[i].xyz * (0.5 + vnoise(p.zy * 11.0 + p.x * 7.0));      // chapa enrugada
			p += push * f;
			n = normalize(n + d * (4.0 * (1.0 - q) / r2) * dot(push, n));
			scar = max(scar, f * min(length(push) * 10.0, 1.0));
		}
	}
	return scar;
}

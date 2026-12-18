// Céu procedural do Rio: gradiente por hora do dia, sol e lua, brilho alaranjado da cidade à noite,
// estrelas e nuvens tropicais (cobertura controlada pelo clima).
// Não usa TIME de propósito: TIME força recalcular os reflexos do céu a cada quadro.
shader_type sky;

#include "res://shaders/common.gdshaderinc"

uniform vec3 zenith_color : source_color = vec3(0.16, 0.36, 0.74);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.76, 0.9);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.6, 0.3);
uniform vec3 ground_color : source_color = vec3(0.3, 0.32, 0.34);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform float sun_glow = 0.5;
uniform float sun_disk_energy = 18.0;
uniform float star_intensity = 0.0;
uniform float cloud_coverage = 0.3;
uniform float cloud_darkness = 0.0;
uniform vec3 cloud_light : source_color = vec3(1.0, 1.0, 1.0);
uniform float time_offset = 0.0;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	float t = pow(clamp(h, 0.0, 1.0), 0.42);
	vec3 col = mix(horizon_color, zenith_color, t);

	// Brilho do sol próximo ao horizonte (nascer/pôr do sol)
	float sd = max(dot(dir, normalize(sun_dir)), 0.0);
	float glow_mask = pow(sd, 6.0) * sun_glow + pow(sd, 48.0) * sun_glow * 1.5;
	col += sun_glow_color * glow_mask * (1.0 - t * 0.6);

	// Abaixo do horizonte: névoa escura sobre o mar/terra
	if (h < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-h * 3.0, 0.0, 1.0));
	}

	// Estrelas (noite limpa)
	if (star_intensity > 0.001 && h > 0.0) {
		vec3 sdir = dir * 220.0;
		vec2 cell = floor(sdir.xz / (sdir.y + 40.0) * 160.0);
		float s = hash12(cell);
		float star = step(0.9965, s) * (0.35 + 0.65 * hash12(cell + 7.0));
		col += vec3(star) * star_intensity * smoothstep(0.05, 0.3, h) * (1.0 - cloud_coverage);
	}

	// Disco solar e lua
	if (!AT_CUBEMAP_PASS) {
		float sun_disk = smoothstep(0.99955, 0.99975, sd);
		col += sun_color * sun_disk * sun_disk_energy * (1.0 - cloud_coverage * 0.85);
	}
	float md = max(dot(dir, normalize(moon_dir)), 0.0);
	float moon = smoothstep(0.99935, 0.9996, md);
	col += vec3(0.85, 0.9, 1.0) * moon * 2.5 * star_intensity + vec3(0.35, 0.42, 0.6) * pow(md, 60.0) * 0.3 * star_intensity;

	// Nuvens: camada plana projetada, mais densa perto do horizonte
	if (h > 0.0 && cloud_coverage > 0.01) {
		vec2 cp = dir.xz / (h + 0.12) * 1.4 + vec2(time_offset, time_offset * 0.35);
		float c = fbm3(cp * 1.3) * 0.65 + vnoise(cp * 5.0) * 0.35;
		float cov = mix(0.82, 0.2, cloud_coverage);
		float cloud = smoothstep(cov, cov + 0.22, c) * smoothstep(0.0, 0.12, h);
		vec3 lit = cloud_light * (0.85 + 0.25 * pow(sd, 4.0));
		vec3 ccol = mix(lit, lit * 0.35, cloud_darkness);
		col = mix(col, ccol, cloud * 0.92);
	}

	COLOR = col;
}

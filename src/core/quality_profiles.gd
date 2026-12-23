class_name QualityProfiles
extends RefCounted
## Perfis de qualidade escaláveis (PC ↔ celular). Todo sistema caro lê daqui.

const ORDER: Array[String] = ["baixo", "medio", "alto", "ultra"]

const LABELS := {
	"baixo": "Baixo (celular)",
	"medio": "Médio",
	"alto": "Alto",
	"ultra": "Ultra",
}

const PROFILES := {
	"baixo": {
		"render_scale": 0.7, "msaa": 0, "fxaa": true,
		"shadows": true, "shadow_size": 1024, "shadow_distance": 45.0, "shadow_splits": 1,
		"ssao": false, "ssr": false, "glow": false, "volumetric_fog": false, "dof": false,
		"detail_distance": 70.0, "foliage_density": 0.45, "npc_density": 0.35,
		"light_pool": 0, "fps_cap": 30, "rain_particles": 900, "sky_radiance": 64,
		"anim_far_rate": 4,
		"npc_far": 50, "far_range": 110.0, "npc_shadow_distance": 18.0, "far_shadows": false,
		"car_beacons": false, "car_voices": 4, "cars": 18, "body_detail": 0.75,
	},
	"medio": {
		"render_scale": 0.85, "msaa": 0, "fxaa": true,
		"shadows": true, "shadow_size": 2048, "shadow_distance": 80.0, "shadow_splits": 2,
		"ssao": false, "ssr": false, "glow": true, "volumetric_fog": false, "dof": false,
		"detail_distance": 120.0, "foliage_density": 0.7, "npc_density": 0.6,
		"light_pool": 6, "fps_cap": 60, "rain_particles": 1800, "sky_radiance": 128,
		"anim_far_rate": 3,
		"npc_far": 110, "far_range": 140.0, "npc_shadow_distance": 32.0, "far_shadows": false,
		"car_lamps": 2, "car_voices": 6, "cars": 34, "body_detail": 1.0,
	},
	"alto": {
		"render_scale": 1.0, "msaa": 0, "fxaa": true,
		"shadows": true, "shadow_size": 4096, "shadow_distance": 150.0, "shadow_splits": 4,
		"ssao": true, "ssr": true, "glow": true, "volumetric_fog": true, "dof": true,
		"detail_distance": 200.0, "foliage_density": 1.0, "npc_density": 1.0,
		"light_pool": 14, "fps_cap": 0, "rain_particles": 3500, "sky_radiance": 256,
		"anim_far_rate": 2,
		"npc_far": 220, "far_range": 170.0, "npc_shadow_distance": 0.0, "far_shadows": true,
		"car_light_shadows": true, "car_lamps": 5, "car_voices": 8, "cars": 56, "body_detail": 1.0,
	},
	"ultra": {
		"render_scale": 1.0, "msaa": 2, "fxaa": false,
		"shadows": true, "shadow_size": 4096, "shadow_distance": 220.0, "shadow_splits": 4,
		"ssao": true, "ssr": true, "glow": true, "volumetric_fog": true, "dof": true,
		"detail_distance": 280.0, "foliage_density": 1.25, "npc_density": 1.3,
		"light_pool": 24, "fps_cap": 0, "rain_particles": 5000, "sky_radiance": 256,
		"anim_far_rate": 1,
		"npc_far": 300, "far_range": 200.0, "npc_shadow_distance": 0.0, "far_shadows": true,
		"car_light_shadows": true, "car_lamps": 9, "car_voices": 10, "cars": 80, "body_detail": 1.0,
	},
}


static func profile(profile_name: String) -> Dictionary:
	return PROFILES.get(profile_name, PROFILES["medio"])


static func detect_default() -> String:
	if OS.has_feature("web"):
		return "baixo"
	if OS.has_feature("mobile"):
		return "baixo"
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return "medio"
	return "alto"


static func is_compatibility_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

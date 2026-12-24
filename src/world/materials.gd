class_name Materials
extends RefCounted
## Biblioteca de materiais compartilhados (um por tipo de superfície → menos trocas de estado na GPU).

static var _cache: Dictionary = {}

const SHADERS := {
	"facade": "res://shaders/facade.gdshader",
	"ground": "res://shaders/ground.gdshader",
	"terrain": "res://shaders/terrain.gdshader",
	"water": "res://shaders/water.gdshader",
	"rock": "res://shaders/rock.gdshader",
	"foliage": "res://shaders/foliage.gdshader",
	"character": "res://shaders/character.gdshader",
	"lamp": "res://shaders/lamp.gdshader",
	"sky": "res://shaders/sky.gdshader",
	"prop": "res://shaders/prop.gdshader",
	"interior": "res://shaders/prop.gdshader",
	"exam": "res://shaders/prop.gdshader",
	"tunnel_ground": "res://shaders/ground.gdshader",
	"tunnel_facade": "res://shaders/facade.gdshader",
	"tunnel_prop": "res://shaders/prop.gdshader",
}

## Parâmetros por material quando dois materiais dividem o mesmo shader.
const PARAMS := {
	"interior": {"indoor": 1.0},
	"exam": {"rain": 0.0, "grain": 1.0},
	"tunnel_ground": {"buried": 1.0},
	"tunnel_facade": {"buried": 1.0},
	"tunnel_prop": {"buried": 1.0},
}

## Classes de material codificadas em COLOR.a no shader de props.
const K_MATTE := 0.0
const K_PLASTIC := 0.2
const K_PAINT := 0.4
const K_METAL := 0.6
const K_GLASS := 0.8
const K_EMISSIVE := 1.0


static func get_material(mat_name: String) -> Material:
	if _cache.has(mat_name):
		return _cache[mat_name]
	var m: Material = null
	if SHADERS.has(mat_name):
		var sm := ShaderMaterial.new()
		sm.shader = load(SHADERS[mat_name])
		var params: Dictionary = PARAMS.get(mat_name, {})
		for k: String in params:
			sm.set_shader_parameter(k, params[k])
		m = sm
	else:
		var std := StandardMaterial3D.new()
		std.vertex_color_use_as_albedo = true
		match mat_name:
			"prop_glossy":
				std.roughness = 0.22
				std.metallic = 0.35
				std.metallic_specular = 0.6
			"prop_metal":
				std.roughness = 0.4
				std.metallic = 0.7
			"glass":
				std.roughness = 0.05
				std.metallic = 0.1
				std.metallic_specular = 0.9
			"fabric":
				std.roughness = 0.95
				std.cull_mode = BaseMaterial3D.CULL_DISABLED
			"unshaded":
				std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_:
				std.roughness = 0.8
		m = std
	_cache[mat_name] = m
	return m


static func clear_cache() -> void:
	_cache.clear()

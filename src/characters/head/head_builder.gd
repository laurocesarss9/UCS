class_name HeadBuilder
extends RefCounted
## Monta a cabeça inteira (pele, olhos, boca, orelhas, cabelo, barba e o que se veste nela) dentro da
## malha de um personagem.
##
## Elenco da história: cada um esculpido com os próprios traços, no detalhe máximo. Gente da rua:
## 16 rostos prontos (FACES) em detalhe menor; as peças de cada rosto são montadas uma vez, em
## branco, e cada pessoa só tinge com a sua pele, o seu cabelo e a sua roupa.

# rostos da multidão: 0 a 7 masculinos, 8 a 15 femininos
const FACES := [
	{"age": 0.1, "eyes": "#2E1D12"},
	{"width": 1.05, "jaw": 1.08, "nose_w": 1.12, "brow": 1.15, "age": 0.35, "eyes": "#3B2416"},
	{"width": 0.96, "jaw": 0.95, "nose_len": 1.08, "chin": 1.05, "age": 0.05, "eyes": "#4A3524", "eye_tilt": 0.4},
	{"width": 1.02, "jaw": 1.02, "nose_w": 1.16, "lips": 1.15, "cheek": 1.12, "age": 0.2, "eyes": "#22140B"},
	{"width": 0.98, "jaw": 1.05, "nose_len": 1.1, "lips": 0.85, "cheek": 0.85, "age": 0.75, "eyes": "#4E4A3A", "stubble": 0.7},
	{"width": 1.07, "jaw": 1.12, "chin": 0.9, "nose_w": 1.05, "cheek": 1.1, "age": 0.5, "eyes": "#2A1A10"},
	{"width": 0.95, "jaw": 0.97, "chin": 1.1, "lips": 1.08, "brow": 0.9, "age": 0.0, "eyes": "#2E1D12", "stubble": 0.15},
	{"width": 1.0, "jaw": 1.0, "nose_w": 1.2, "nose_len": 1.04, "lips": 1.1, "age": 0.95, "eyes": "#22140B", "stubble": 0.6},
	{"fem": 1.0, "age": 0.1, "eyes": "#2E1D12"},
	{"fem": 1.0, "width": 1.04, "cheek": 1.15, "lips": 1.15, "nose_w": 1.12, "age": 0.2, "eyes": "#22140B"},
	{"fem": 1.0, "width": 0.96, "jaw": 0.95, "nose_len": 1.05, "chin": 1.05, "age": 0.05, "eyes": "#4A3524", "eye_tilt": 1.6},
	{"fem": 1.0, "width": 1.0, "jaw": 1.05, "lips": 0.88, "brow": 0.85, "age": 0.55, "eyes": "#5B4A2E"},
	{"fem": 1.0, "width": 1.06, "jaw": 1.06, "chin": 0.9, "cheek": 1.1, "nose_w": 1.08, "age": 0.4, "eyes": "#2A1A10"},
	{"fem": 1.0, "width": 0.98, "nose_w": 1.15, "nose_len": 0.95, "lips": 1.2, "eye_open": 1.08, "age": 0.0, "eyes": "#1E120A"},
	{"fem": 1.0, "width": 1.02, "jaw": 0.96, "nose_len": 1.08, "lips": 0.9, "age": 0.95, "eyes": "#4E4A3A"},
	{"fem": 1.0, "width": 0.97, "jaw": 1.0, "cheek": 0.9, "chin": 1.08, "age": 0.25, "eyes": "#3B2416", "eye_tilt": 0.6},
]
const FIRST_FEM := 8

static var _kits: Array[Kit] = _new_kits()


## Um rosto da multidão: a superfície e as peças em branco, prontas para tingir. As pessoas são
## montadas em paralelo (HumanoidMesh.prebuild): quem usa a caixa de peças segura a trava.
class Kit:
	var lock := Mutex.new()
	var ready := false
	var face: Dictionary
	var surface: Dictionary
	var masks := PackedVector4Array()      # cor da pele, na ordem dos vértices de `skin`
	var skin := HumanoidMesh.W.new()
	var fixed := HumanoidMesh.W.new()      # olhos e boca: cor própria
	var tinted := HumanoidMesh.W.new()     # pálpebras e orelhas: cor da pele
	var brows := HumanoidMesh.W.new()
	var parts: Dictionary = {}             # cabelo, barba e chapéus já pedidos


static func _new_kits() -> Array[Kit]:
	var out: Array[Kit] = []
	for i in FACES.size():
		out.append(Kit.new())
	return out


static func build(w: HumanoidMesh.W, a: Dictionary, skin: Color, hair: Color) -> void:
	if bool(a.get("hero", false)):
		_hero(w, a, skin, hair)
	else:
		_crowd(w, a, skin, hair)


static func clear_cache() -> void:
	_kits = _new_kits()


## Rosto (traços) de uma aparência: o dela ou o da multidão a que foi sorteada.
static func face_of(a: Dictionary) -> Dictionary:
	if bool(a.get("hero", false)):
		return FaceSculpt.params(a)
	return FaceSculpt.params({"face": FACES[posmod(int(a.get("face_id", 0)), FACES.size())]})


# ------------------------------------------------------------------ elenco

static func _hero(w: HumanoidMesh.W, a: Dictionary, skin: Color, hair: Color) -> void:
	var f := FaceSculpt.params(a)
	if "moto_helmet" in (a.get("extras", []) as Array):
		# por dentro do capacete só o pescoço aparece: o rosto leve basta
		var plain := FaceSculpt.surface(f, FaceSculpt.CROWD)
		_skin(w, plain, _masks(plain, f), skin, float(f.fem))
		var paint := MotoHelmet.colors(a)
		MotoHelmet.build(w, paint[0], paint[1], paint[2], FaceSculpt.HERO)
		return
	var s := FaceSculpt.surface(f, FaceSculpt.HERO)
	var extras: Array = a.get("extras", [])
	var style := _hair_of(a)
	var fem := float(f.fem)
	_skin(w, s, _masks(s, f), skin, fem)
	FaceParts.eyes(w, f, FaceSculpt.HERO)
	FaceParts.eyelids(w, f, skin, FaceSculpt.HERO)
	FaceParts.mouth(w, s, f, FaceSculpt.HERO)
	FaceParts.brows(w, f, brow_color(a, hair, float(f.age)), FaceSculpt.HERO)
	FaceParts.ears(w, f, skin, extras, FaceSculpt.HERO)
	if HeadHair.has_hair(style):
		HeadHair.hair(w, s, f, style, hair, _covered(extras), FaceSculpt.HERO)
	if String(a.get("facial_hair", "")) != "":
		HeadHair.beard(w, s, f, String(a.facial_hair), hair)
	if style == "wrap":
		Headwear.wrap(w, s, f, hair)
	if "hood" in extras:
		Headwear.hood(w, s, f, HumanoidMesh._c(a.top, HumanoidMesh.K_FABRIC))
	elif "helmet" in extras:
		Headwear.helmet(w, s, f, _helmet_color(a))
	elif "cap" in extras:
		Headwear.cap(w, s, f, _cap_color(a))
	elif "cap_flat" in extras:
		Headwear.beret(w, s, f, HumanoidMesh._c("#5C5446", HumanoidMesh.K_FABRIC))
	if "glasses" in extras:
		Headwear.glasses(w, f)


## O penteado que aparece: de capuz, o cabelo comprido vai por dentro da roupa.
static func _hair_of(a: Dictionary) -> String:
	var style := String(a.get("hair", "short"))
	return "bun" if style == "long" and "hood" in (a.get("extras", []) as Array) else style


static func _covered(extras: Array) -> bool:
	return "hood" in extras or "cap" in extras or "cap_flat" in extras or "helmet" in extras


static func _cap_color(a: Dictionary) -> Color:
	return HumanoidMesh._c("#2E3238" if a.outfit == "tactical" else a.top, HumanoidMesh.K_FABRIC, 0.9)


static func _helmet_color(a: Dictionary) -> Color:
	return HumanoidMesh._c(a.get("helmet_color", "#F2C21B"), HumanoidMesh.K_LEATHER)


## Sobrancelha: da cor do cabelo, puxada para o escuro nos grisalhos. De lenço, a cor é a do pano:
## vale "brow_color" ou castanho, clareando com a idade.
static func brow_color(a: Dictionary, hair: Color, age: float) -> Color:
	if a.has("brow_color"):
		return Util.color(a.brow_color)
	if String(a.get("hair", "")) == "wrap":
		return Color(0.10, 0.075, 0.06).lerp(Color(0.50, 0.48, 0.46), smoothstep(0.55, 1.0, age))
	return hair.lerp(Color(0.20, 0.18, 0.17), 0.55 * smoothstep(0.35, 0.8, hair.get_luminance()))


static func _masks(s: Dictionary, f: Dictionary) -> Array:
	var out: Array = []
	var ph: PackedFloat32Array = s.ph
	for i in (s.ys as PackedFloat32Array).size():
		var src: PackedVector3Array = s.pts[i]
		var row := PackedVector4Array()
		for j in src.size():
			row.append(FaceSculpt.mask_at(src[j].x, src[j].y, cos(ph[j]), f))
		out.append(row)
	return out


## Pele em duas grades: da testa ao lábio de cima e do lábio de baixo ao queixo.
static func _skin(w: HumanoidMesh.W, s: Dictionary, masks: Array, skin: Color, fem: float) -> void:
	var cut := int(s.mouth) + 1
	var pts: Array = []
	var cols: Array = []
	for i in (s.pts as Array).size():
		var src: PackedVector3Array = s.pts[i]
		var mrow: PackedVector4Array = masks[i]
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		for j in src.size():
			row.append(FaceSculpt.C + src[j])
			crow.append(FaceSculpt.tint(skin, mrow[j], fem))
		pts.append(row)
		cols.append(crow)
	var wts: Array = s.wts
	var nrm: Array = s.nrm
	w.grid(pts.slice(0, cut), cols.slice(0, cut), wts.slice(0, cut), true, false, nrm.slice(0, cut))
	w.grid(pts.slice(cut), cols.slice(cut), wts.slice(cut), true, false, nrm.slice(cut))


# ------------------------------------------------------------------ gente da rua

static func _crowd(w: HumanoidMesh.W, a: Dictionary, skin: Color, hair: Color) -> void:
	var id := posmod(int(a.get("face_id", 0)), FACES.size())
	var kit := _kits[id]
	kit.lock.lock()
	if not kit.ready:
		_fill(kit, FACES[id])
	_dress(w, kit, a, skin, hair)
	kit.lock.unlock()


## Uma pessoa a partir do rosto pronto: tinge as peças e acrescenta cabelo, barba e o que ela veste.
static func _dress(w: HumanoidMesh.W, kit: Kit, a: Dictionary, skin: Color, hair: Color) -> void:
	var f: Dictionary = kit.face
	var extras: Array = a.get("extras", [])
	var style := _hair_of(a)
	# pele: as cores saem da máscara, na ordem dos vértices da peça
	var cols := PackedColorArray()
	cols.resize(kit.skin.verts.size())
	var masks := kit.masks
	var plain := Color(skin.r, skin.g, skin.b, HumanoidMesh.K_SKIN)
	var fem := float(f.fem)
	for i in masks.size():
		cols[i] = plain if masks[i] == Vector4.ZERO else FaceSculpt.tint(skin, masks[i], fem)
	w.append_part(kit.skin, cols)
	if "moto_helmet" in extras:
		var paint := MotoHelmet.colors(a)
		MotoHelmet.build(w, paint[0], paint[1], paint[2], FaceSculpt.CROWD)
		return
	w.append_part(kit.fixed)
	w.append_part(kit.tinted, _dyed(kit.tinted, skin))
	w.append_part(kit.brows, _dyed(kit.brows, brow_color(a, hair, float(f.age))))
	if HeadHair.has_hair(style):
		var flat := _covered(extras)
		_part(w, kit, "cabelo_%s_%s" % [style, flat], hair, func(p: HumanoidMesh.W, c: Color) -> void:
			HeadHair.hair(p, kit.surface, f, style, c, flat, FaceSculpt.CROWD))
	var beard := String(a.get("facial_hair", ""))
	if beard != "":
		_part(w, kit, "barba_" + beard, hair, func(p: HumanoidMesh.W, c: Color) -> void:
			HeadHair.beard(p, kit.surface, f, beard, c))
	if style == "wrap":
		_part(w, kit, "lenco", hair, func(p: HumanoidMesh.W, c: Color) -> void:
			Headwear.wrap(p, kit.surface, f, c))
	if "hood" in extras:
		_part(w, kit, "capuz", Util.color(a.top), func(p: HumanoidMesh.W, c: Color) -> void:
			Headwear.hood(p, kit.surface, f, Color(c.r, c.g, c.b, HumanoidMesh.K_FABRIC)))
	elif "helmet" in extras:
		_part(w, kit, "capacete", _helmet_color(a), func(p: HumanoidMesh.W, c: Color) -> void:
			Headwear.helmet(p, kit.surface, f, Color(c.r, c.g, c.b, HumanoidMesh.K_LEATHER)))
	elif "cap" in extras:
		_part(w, kit, "bone", _cap_color(a), func(p: HumanoidMesh.W, c: Color) -> void:
			Headwear.cap(p, kit.surface, f, Color(c.r, c.g, c.b, HumanoidMesh.K_FABRIC)))
	elif "cap_flat" in extras:
		_part(w, kit, "boina", Util.color("#5C5446"), func(p: HumanoidMesh.W, c: Color) -> void:
			Headwear.beret(p, kit.surface, f, Color(c.r, c.g, c.b, HumanoidMesh.K_FABRIC)))
	if "glasses" in extras:
		_part(w, kit, "oculos", Color.WHITE, func(p: HumanoidMesh.W, _c: Color) -> void:
			Headwear.glasses(p, f))


## Peça do rosto `kit` montada em branco na primeira vez e tingida com `col`.
static func _part(w: HumanoidMesh.W, kit: Kit, key: String, col: Color, make: Callable) -> void:
	if not kit.parts.has(key):
		var p := HumanoidMesh.W.new()
		make.call(p, Color.WHITE)
		kit.parts[key] = p
	w.append_part(kit.parts[key], _dyed(kit.parts[key], col))


static func _dyed(part: HumanoidMesh.W, col: Color) -> PackedColorArray:
	var out := part.colors.duplicate()
	var c := Color(col.r, col.g, col.b, 1.0)
	for i in out.size():
		out[i] *= c
	return out


## Peças fixas de um rosto da multidão: pele (com a máscara de cor), globos e boca, pálpebras e orelhas.
static func _fill(kit: Kit, traits: Dictionary) -> void:
	var f := FaceSculpt.params({"face": traits})
	var s := FaceSculpt.surface(f, FaceSculpt.CROWD)
	kit.face = f
	kit.surface = s
	var rows := _masks(s, f)
	for r: PackedVector4Array in rows:
		kit.masks.append_array(r)
	_skin(kit.skin, s, rows, Color.WHITE, 0.0)
	FaceParts.eyes(kit.fixed, f, FaceSculpt.CROWD)
	FaceParts.mouth(kit.fixed, s, f, FaceSculpt.CROWD)
	FaceParts.eyelids(kit.tinted, f, Color.WHITE, FaceSculpt.CROWD)
	FaceParts.ears(kit.tinted, f, Color.WHITE, [], FaceSculpt.CROWD)
	FaceParts.brows(kit.brows, f, Color.WHITE, FaceSculpt.CROWD)
	kit.ready = true

class_name ModelLibrary
extends RefCounted
## Personagens prontos que vêm com o app (res://models). Os desmontados entram
## como peças separadas, já ligadas (master/slave) e com âncora nas articulações.

const ROOT := "res://models"

static var _cache: Array = []
static var _bases: Array = []


static func list() -> Array:
	if _cache.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "/models.json"))
		if d is Dictionary and d.get("models") is Array:
			_cache = d["models"]
	return _cache


static func thumb(id: String) -> Texture2D:
	return load("%s/%s/thumb.png" % [ROOT, id]) as Texture2D


## Silhuetas prontas: [{name, base}].
static func bases() -> Array:
	if _bases.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "/bases.json"))
		_bases = d if d is Array else []
	return _bases


## Animações feitas para esta vista. De costas valem as de frente.
static func animations(view: String) -> Array:
	return list().filter(func(m): return m.has("keys") and ViewGuess.is_side(m["view"]) == ViewGuess.is_side(view))


static func find(id: String) -> Dictionary:
	for m in list():
		if m["id"] == id:
			return m
	return {}


## Animação pronta usa as peças (e as imagens) de outro modelo, o "base".
static func parts(model: Dictionary) -> Array:
	return find(model["base"])["parts"] if model.has("base") else model["parts"]


## Adiciona o modelo ao projeto. Retorna {"id": peça raiz} ou {"error": texto}.
static func add(project: AnimProject, dir_name: String, model_id: String, layer_id: String) -> Dictionary:
	var model := find(model_id)
	if model.is_empty():
		return {"error": "Modelo não encontrado"}
	var defs := parts(model)
	var img_dir: String = model.get("base", model_id)
	var was_empty := project.pieces.is_empty()
	if project.pieces.size() + defs.size() > Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var box := Rect2(model["box"][0], model["box"][1], model["box"][2], model["box"][3])
	var cv := Vector2(project.canvas)
	var k := minf(cv.x * 0.94 / box.size.x, cv.y * 0.94 / box.size.y)
	var ids := {}
	for d in defs:
		var tex := load("%s/%s/%s.png" % [ROOT, img_dir, d["key"]]) as Texture2D
		var img: Image = tex.get_image() if tex != null else null
		var p := Piece.new()
		p.id = project.new_id("p")
		p.image = "images/%s.png" % p.id
		if img == null or ProjectIO.save_image(dir_name, p.image, img) != OK:
			for id in ids.values():
				project.remove_piece(id)
			return {"error": "Falha ao copiar o modelo"}
		p.name = Limits.clean_name(d["name"], "Peça")
		p.layer_id = layer_id
		p.size = Vector2(img.get_size())
		p.pivot = Vector2(d["pivot"][0], d["pivot"][1])
		p.pos = Vector2(d["pos"][0], d["pos"][1])
		p.rot = d["rot"]
		p.scl = Vector2(d["scl"][0], d["scl"][1])
		p.z = int((model.get("z", {}) as Dictionary).get(d["key"], d["z"]))
		p.parent_id = ids.get(d["parent"], "")
		if p.parent_id == "":
			p.view = ViewGuess.valid(model.get("view"))
			p.pos = cv * 0.5 + (p.pos - box.get_center()) * k
			p.scl *= k
		project.add_piece(p)
		ids[d["key"]] = p.id
	if model.get("swap", false):
		_swap_keys(project, ids.values())
	if model.has("keys"):
		_anim_keys(project, model, ids, k, was_empty)
	return {"id": ids[defs[0]["key"]]}


## Chaves da animação pronta, guardadas como diferença da pose de repouso. Numa
## folha vazia o projeto adota o FPS e a duração dela; senão ela se adapta ao FPS
## do projeto, que só cresce se for curto.
static func _anim_keys(project: AnimProject, model: Dictionary, ids: Dictionary, k: float, was_empty: bool) -> void:
	var clip := project.clips[0]
	var n := int(model["length"])
	if was_empty:
		clip.fps = int(model["fps"])
		clip.length = n
	var rate := float(clip.fps) / float(model["fps"])
	clip.length = clampi(maxi(clip.length, roundi(n * rate)), 1, Limits.MAX_FRAMES)
	for key in model["keys"]:
		var p: Piece = project.pieces[ids[key]]
		var move := k if p.parent_id == "" else 1.0
		var tracks: Dictionary = model["keys"][key]
		for prop in tracks:
			for q in tracks[prop]:
				var v := float(q[1])
				match prop:
					"x": v = p.pos.x + v * move
					"y": v = p.pos.y + v * move
					"r": v += p.rot
					"sx": v *= p.scl.x
					"sy": v *= p.scl.y
				clip.set_key(p.id, prop, mini(roundi(float(q[0]) * rate), clip.length - 1), v, int(q[2]))


## Sequência desenhada quadro a quadro: uma peça por desenho, e a opacidade
## mostra uma de cada vez, em volta contínua.
static func _swap_keys(project: AnimProject, ids: Array) -> void:
	var clip := project.clips[0]
	var hold := maxi(1, roundi(clip.fps / 12.0)) # frames por desenho
	for i in ids.size():
		(project.pieces[ids[i]] as Piece).opacity = 1.0 if i == 0 else 0.0
		for slot in ceili(float(clip.length) / hold):
			if slot % ids.size() == i:
				clip.set_key(ids[i], "o", slot * hold, 1.0, Track.Interp.STEP)
			elif slot == 0 or (slot - 1) % ids.size() == i:
				clip.set_key(ids[i], "o", slot * hold, 0.0, Track.Interp.STEP)

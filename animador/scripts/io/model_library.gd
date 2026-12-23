class_name ModelLibrary
extends RefCounted
## Personagens prontos que vêm com o app (res://models). Os desmontados entram
## como peças separadas, já ligadas (master/slave) e com âncora nas articulações.

const ROOT := "res://models"

static var _cache: Array = []


static func list() -> Array:
	if _cache.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "/models.json"))
		if d is Dictionary and d.get("models") is Array:
			_cache = d["models"]
	return _cache


static func thumb(id: String) -> Texture2D:
	return load("%s/%s/thumb.png" % [ROOT, id]) as Texture2D


## Adiciona o modelo ao projeto. Retorna {"id": peça raiz} ou {"error": texto}.
static func add(project: AnimProject, dir_name: String, model_id: String, layer_id: String) -> Dictionary:
	var model: Dictionary = {}
	for m in list():
		if m["id"] == model_id:
			model = m
	if model.is_empty():
		return {"error": "Modelo não encontrado"}
	var parts: Array = model["parts"]
	if project.pieces.size() + parts.size() > Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var box := Rect2(model["box"][0], model["box"][1], model["box"][2], model["box"][3])
	var cv := Vector2(project.canvas)
	var k := minf(cv.x * 0.94 / box.size.x, cv.y * 0.94 / box.size.y)
	var ids := {}
	for d in parts:
		var tex := load("%s/%s/%s.png" % [ROOT, model_id, d["key"]]) as Texture2D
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
		p.z = int(d["z"])
		p.parent_id = ids.get(d["parent"], "")
		if p.parent_id == "":
			p.pos = cv * 0.5 + (p.pos - box.get_center()) * k
			p.scl *= k
		project.add_piece(p)
		ids[d["key"]] = p.id
	if model.get("swap", false):
		_swap_keys(project, ids.values())
	return {"id": ids[parts[0]["key"]]}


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

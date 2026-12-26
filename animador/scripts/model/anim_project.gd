class_name AnimProject
extends RefCounted
## Projeto completo: camadas, peças (com hierarquia) e animações.

const VERSION := 1

var name := "Sem título"
var canvas := Vector2i(1280, 720)
var layers: Array[Layer] = []
var pieces := {}                  # id -> Piece
var piece_order: Array[String] = [] # ordem de criação (estável)
var clips: Array[AnimClip] = []
var screws: Array[Screw] = []
var physics := PhysicsSettings.new()
var base: BaseShape = null        # silhueta guia (null = sem base)
var scene := ""                   # cenário (Backdrop.LIST); "" = sem
var photo := ""                   # imagem do cenário "imagem"
var blocks: Array[Block] = []     # modo construção, de trás para a frente
var pixel := 1                    # lado do pixel na folha (PixelView.SIZES); 1 = lisa
var _counter := 0


static func create_default() -> AnimProject:
	var p := AnimProject.new()
	var l := Layer.new()
	l.id = "l1"
	l.name = "Camada 1"
	p.layers.append(l)
	p.clips.append(AnimClip.new())
	return p


## Copia o conteúdo de `o` para este objeto (mantém as referências da UI).
## O contador de ids nunca diminui: ids de peças desfeitas não são reutilizados.
func assign(o: AnimProject) -> void:
	name = o.name
	canvas = o.canvas
	layers = o.layers
	pieces = o.pieces
	piece_order = o.piece_order
	clips = o.clips
	screws = o.screws
	physics = o.physics
	base = o.base
	scene = o.scene
	pixel = o.pixel
	photo = o.photo
	blocks = o.blocks
	_counter = maxi(_counter, o._counter)


func block_by_id(id: String) -> Block:
	for b in blocks:
		if b.id == id:
			return b
	return null


func new_id(prefix: String) -> String:
	while true:
		_counter += 1
		var id := "%s%d" % [prefix, _counter]
		if not pieces.has(id) and _layer_index(id) < 0 and block_by_id(id) == null and photo != "images/%s.png" % id:
			return id
	return ""


func add_layer(layer_name := "Camada") -> Layer:
	if layers.size() >= Limits.MAX_LAYERS:
		return null
	var l := Layer.new()
	l.id = new_id("l")
	l.name = Limits.clean_name(layer_name, "Camada")
	layers.append(l)
	return l


## Apaga uma camada; as peças dela vão para a camada vizinha. A última não pode ser apagada.
func remove_layer(id: String) -> bool:
	var i := _layer_index(id)
	if i < 0 or layers.size() <= 1:
		return false
	var target := layers[i - 1 if i > 0 else 1].id
	for pid in pieces:
		if (pieces[pid] as Piece).layer_id == id:
			(pieces[pid] as Piece).layer_id = target
	layers.remove_at(i)
	return true


## Reordena: delta +1 = para a frente, -1 = para trás.
func move_layer(id: String, delta: int) -> bool:
	var i := _layer_index(id)
	var j := i + delta
	if i < 0 or delta == 0 or j < 0 or j >= layers.size():
		return false
	var l := layers[i]
	layers.remove_at(i)
	layers.insert(j, l)
	return true


func set_piece_layer(piece_id: String, layer_id: String) -> bool:
	if not pieces.has(piece_id) or _layer_index(layer_id) < 0:
		return false
	(pieces[piece_id] as Piece).layer_id = layer_id
	return true


func layer_by_id(id: String) -> Layer:
	var i := _layer_index(id)
	return layers[i] if i >= 0 else null


func is_piece_locked(id: String) -> bool:
	if not pieces.has(id):
		return false
	var l := layer_by_id((pieces[id] as Piece).layer_id)
	return l != null and l.locked


func add_piece(p: Piece) -> bool:
	if pieces.size() >= Limits.MAX_PIECES or pieces.has(p.id) or not Limits.valid_id(p.id):
		return false
	if _layer_index(p.layer_id) < 0 and not layers.is_empty():
		p.layer_id = layers[0].id
	pieces[p.id] = p
	piece_order.append(p.id)
	return true


func remove_piece(id: String) -> void:
	if not pieces.has(id):
		return
	var par: String = (pieces[id] as Piece).parent_id
	for pid in pieces:
		if (pieces[pid] as Piece).parent_id == id:
			(pieces[pid] as Piece).parent_id = par
	pieces.erase(id)
	piece_order.erase(id)
	for c in clips:
		c.remove_piece(id)
	clean_links()


## Define o master de uma peça. Recusa ciclos. new_parent "" = sem master.
func set_master(id: String, new_parent: String) -> bool:
	if not pieces.has(id) or (new_parent != "" and not pieces.has(new_parent)):
		return false
	var cur := new_parent
	var guard := 0
	while cur != "":
		if cur == id or guard > Limits.MAX_DEPTH:
			return false
		cur = (pieces[cur] as Piece).parent_id
		guard += 1
	(pieces[id] as Piece).parent_id = new_parent
	return true


## Parafuso em que esta peça gira, ou null.
func screw_of(id: String) -> Screw:
	for s in screws:
		if s.hung.has(id):
			return s
	return null


func screw_by_id(id: String) -> Screw:
	for s in screws:
		if s.id == id:
			return s
	return null


## Descarta ligações que deixaram de valer (peça apagada ou presa em outro lugar).
func clean_links() -> void:
	var seen := {}
	var keep: Array[Screw] = []
	for s in screws:
		var hung: Array[String] = []
		for k in s.hung:
			if pieces.has(k) and not seen.has(k) and (pieces[k] as Piece).parent_id == s.hub:
				seen[k] = true
				hung.append(k)
		s.hung = hung
		for k in s.pins.keys():
			if not pieces.has(k) or k == s.hub or hung.has(k):
				s.pins.erase(k)
		if pieces.has(s.hub) and s.hung.size() + s.pins.size() > 0:
			keep.append(s)
	screws = keep
	for id in pieces:
		var p: Piece = pieces[id]
		p.glued = p.glued and pieces.has(p.parent_id)


## Colisão entre camadas: mesmo grupo (> 0), ou a própria camada.
func can_collide(layer_a: String, layer_b: String) -> bool:
	var a := _layer_index(layer_a)
	var b := _layer_index(layer_b)
	if a < 0 or b < 0:
		return false
	var ga := layers[a].collision_group
	return ga != 0 if a == b else (ga > 0 and ga == layers[b].collision_group)


## Ordem de desenho: camada (de baixo p/ cima), depois z, depois criação.
func draw_order() -> Array[String]:
	var ids: Array[String] = []
	for l in layers:
		if l.visible:
			for id in layer_pieces(l.id):
				if (pieces[id] as Piece).visible:
					ids.append(id)
	return ids


## Peças de uma camada, de trás para a frente (inclui as ocultas).
func layer_pieces(layer_id: String) -> Array[String]:
	var ids: Array[String] = []
	var at := {}
	for id in piece_order:
		if (pieces[id] as Piece).layer_id == layer_id:
			at[id] = at.size()
			ids.append(id)
	ids.sort_custom(func(a, b):
		var d: int = (pieces[a] as Piece).z - (pieces[b] as Piece).z
		return d < 0 or (d == 0 and at[a] < at[b]))
	return ids


func _layer_index(id: String) -> int:
	for i in layers.size():
		if layers[i].id == id:
			return i
	return -1


func to_dict() -> Dictionary:
	var ps := []
	for id in piece_order:
		ps.append((pieces[id] as Piece).to_dict())
	var d := {
		"version": VERSION, "name": name, "canvas": [canvas.x, canvas.y], "counter": _counter,
		"layers": layers.map(func(l): return l.to_dict()),
		"pieces": ps, "physics": physics.to_dict(),
		"clips": clips.map(func(c): return c.to_dict()),
	}
	if not screws.is_empty():
		d["screws"] = screws.map(func(s): return s.to_dict())
	if base != null:
		d["base"] = base.to_dict()
	if scene != "":
		d["scene"] = scene
	if pixel > 1:
		d["pixel"] = pixel
	if photo != "":
		d["photo"] = photo
	if not blocks.is_empty():
		d["blocks"] = blocks.map(func(b): return b.to_dict())
	return d


## Retorna {"project": AnimProject|null, "error": String}. Nunca lança nem
## confia no conteúdo: cada campo é validado e limitado.
static func from_dict(d: Variant) -> Dictionary:
	if typeof(d) != TYPE_DICTIONARY:
		return {"project": null, "error": "Arquivo inválido"}
	if int(Limits.num(d.get("version"), 0, 0, 1000)) != VERSION:
		return {"project": null, "error": "Versão de projeto não suportada"}
	var rl = d.get("layers", [])
	var rp = d.get("pieces", [])
	var rc = d.get("clips", [])
	if not (rl is Array and rp is Array and rc is Array):
		return {"project": null, "error": "Estrutura inválida"}
	if rl.size() > Limits.MAX_LAYERS or rp.size() > Limits.MAX_PIECES or rc.size() > Limits.MAX_CLIPS:
		return {"project": null, "error": "Projeto excede os limites"}
	var pr := AnimProject.new()
	pr.name = Limits.clean_name(d.get("name"), "Sem título")
	var cv := Limits.vec2(d.get("canvas"), Vector2(1280, 720))
	pr.canvas = Vector2i(clampi(int(cv.x), 16, Limits.MAX_IMAGE_DIM), clampi(int(cv.y), 16, Limits.MAX_IMAGE_DIM))
	pr.physics = PhysicsSettings.from_dict(d.get("physics"))
	if d.has("base"):
		pr.base = BaseShape.from_dict(d["base"])
		if pr.base == null:
			return {"project": null, "error": "Base inválida"}
	pr.photo = d["photo"] if Limits.valid_image_path(d.get("photo")) else ""
	pr.scene = Backdrop.valid(d.get("scene"))
	if pr.scene == Backdrop.PHOTO and pr.photo == "":
		pr.scene = ""
	var rb: Variant = d.get("blocks", [])
	if not (rb is Array) or rb.size() > Limits.MAX_BLOCKS:
		return {"project": null, "error": "Construção inválida"}
	var ids := {}
	for x in rb:
		var b := Block.from_dict(x)
		if b == null or ids.has(b.id):
			return {"project": null, "error": "Bloco inválido"}
		ids[b.id] = true
		pr.blocks.append(b)
	pr.pixel = int(Limits.num(d.get("pixel"), 1, 1, PixelView.SIZES[0]))
	pr._counter = int(Limits.num(d.get("counter"), 0, 0, 1000000))
	for x in rl:
		var l := Layer.from_dict(x)
		if l == null or pr._layer_index(l.id) >= 0:
			return {"project": null, "error": "Camada inválida"}
		pr.layers.append(l)
	if pr.layers.is_empty():
		return {"project": null, "error": "Projeto sem camadas"}
	var images := 0
	for x in rp:
		var p := Piece.from_dict(x)
		if p == null or not pr.add_piece(p):
			return {"project": null, "error": "Peça inválida ou duplicada"}
		images += p.images().size()
	if images > Limits.MAX_IMAGES:
		return {"project": null, "error": "Projeto excede os limites"}
	for id in pr.piece_order:
		var p: Piece = pr.pieces[id]
		var par := p.parent_id
		p.parent_id = ""
		if par != "" and not pr.set_master(id, par):
			return {"project": null, "error": "Hierarquia inválida (ciclo ou master inexistente)"}
	var rs: Variant = d.get("screws", [])
	if not (rs is Array) or rs.size() > Limits.MAX_SCREWS:
		return {"project": null, "error": "Parafusos inválidos"}
	for x in rs:
		var s := Screw.from_dict(x)
		if s == null or pr.screw_by_id(s.id) != null:
			return {"project": null, "error": "Parafuso inválido"}
		pr.screws.append(s)
	pr.clean_links()
	for x in rc:
		var c := AnimClip.from_dict(x)
		if c == null:
			return {"project": null, "error": "Animação inválida"}
		for pid in c.tracks:
			if c.tracks[pid].has("m"):
				var mesh: PieceMesh = pr.pieces[pid].mesh if pr.pieces.has(pid) else null
				for sh in (c.tracks[pid]["m"] as DeformTrack).shapes:
					if mesh == null or sh.size() != mesh.count():
						return {"project": null, "error": "Malha inválida"}
		pr.clips.append(c)
	if pr.clips.is_empty():
		pr.clips.append(AnimClip.new())
	return {"project": pr, "error": ""}

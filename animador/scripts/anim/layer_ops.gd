class_name LayerOps
extends RefCounted
## Camadas de uma personagem inteira: enviar, copiar e separar em frente, meio e trás.


## A peça e tudo que está preso a ela, master antes dos slaves.
static func tree(project: AnimProject, id: String) -> Array[String]:
	var out: Array[String] = [id]
	var i := 0
	while i < out.size():
		for k in project.piece_order:
			if (project.pieces[k] as Piece).parent_id == out[i]:
				out.append(k)
		i += 1
	return out


static func send(project: AnimProject, id: String, layer: String, with_tree := true) -> void:
	for k in (tree(project, id) if with_tree else [id]):
		project.set_piece_layer(k, layer)


## Copia a peça com as presas a ela e os parafusos, no mesmo lugar.
static func copy_tree(project: AnimProject, dir: String, id: String) -> Dictionary:
	var ids := tree(project, id)
	if project.pieces.size() + ids.size() > Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var family := AnimApply.family(project, id)
	var names := family.map(func(k): return (project.pieces[k] as Piece).name)
	var slots := family.map(func(k): return (project.pieces[k] as Piece).slot)
	var map := {}
	for k in ids:
		var res := PieceOps.copy_piece(project, dir, k, 0.0)
		if res.has("error"):
			return res
		var src: Piece = project.pieces[k]
		var np: Piece = project.pieces[res["id"]]
		map[k] = np.id
		np.parent_id = map.get(src.parent_id, src.parent_id)
		var other := _other_side(src.name) # a cópia da "Coxa E" é a "Coxa D", se ainda não houver
		if other != "" and not names.has(other):
			np.name = other
		if src.slot.length() == 2:
			var slot := src.slot[0] + ("d" if src.slot[1] == "e" else "e")
			np.slot = slot if BaseShape.is_part(slot) and not slots.has(slot) else ""
	for s in project.screws.duplicate():
		if map.has(s.hub):
			var c := Screw.from_dict(s.to_dict())
			c.id = project.new_id("s")
			c.hub = map[s.hub]
			c.hung.clear()
			c.pins.clear()
			for k in s.hung:
				c.hung.append(map[k])
			for k in s.pins:
				if map.has(k):
					c.pins[map[k]] = s.pins[k]
			if project.screws.size() < Limits.MAX_SCREWS:
				project.screws.append(c)
		elif s.hung.has(id):
			s.hung.append(map[id])
	return {"id": map[id], "count": ids.size()}


static func _other_side(n: String) -> String:
	if n.ends_with(" E"):
		return n.left(-1) + "D"
	return n.left(-1) + "E" if n.ends_with(" D") else ""


## Perna e braço de um lado na frente, corpo no meio, os outros atrás. Cada camada
## só bate nela mesma, então algo pode entrar entre as pernas (montar num cavalo).
static func split(project: AnimProject, id: String) -> Dictionary:
	var family := AnimApply.family(project, id)
	var parts := AutoRig.parts_of(project, family)
	var legs := [_first(parts, ["ce", "pe", "fe"]), _first(parts, ["cd", "pd", "fd"])]
	var arms := [_first(parts, ["be", "ae", "he"]), _first(parts, ["bd", "ad", "hd"])]
	if legs.has(""):
		return {"error": "Não reconheci as duas pernas. Dê nome às peças (Coxa E, Coxa D) ou diga o que são em Base, \"Esta peça\"."}
	if project.layers.size() + 2 > Limits.MAX_LAYERS:
		return {"error": "Limite de camadas atingido"}
	var z := func(k: String) -> int: return (project.pieces[k] as Piece).z
	var middle := project.layer_by_id((project.pieces[family[0]] as Piece).layer_id)
	if middle.name.begins_with("Camada "): # nome automático
		middle.name = "Meio"
	var front := project.add_layer("Frente")
	var back := project.add_layer("Trás")
	var at := project._layer_index(middle.id)
	project.layers.erase(front)
	project.layers.erase(back)
	project.layers.insert(at, back)
	project.layers.insert(at + 2, front)
	for l in [back, middle, front]:
		if l.collision_group == 0:
			l.collision_group = Layer.OWN
	var near := 0 if z.call(legs[0]) >= z.call(legs[1]) else 1
	for k in family:
		project.set_piece_layer(k, middle.id)
	send(project, legs[near], front.id)
	send(project, legs[1 - near], back.id)
	var body: int = z.call(parts.get("tronco", family[0]))
	for a in arms:
		if a != "": # braço continua como está desenhado: na frente ou atrás do tronco
			send(project, a, front.id if z.call(a) > body else back.id)
	return {"front": front.id, "back": back.id}


static func _first(parts: Dictionary, keys: Array) -> String:
	for k in keys:
		if parts.has(k):
			return parts[k]
	return ""


enum Doll { NONE, PUPPET, RAG }

## Física da personagem inteira. PUPPET: a raiz obedece à animação ou ao dedo e o
## resto balança. RAG: tudo cai.
static func set_doll(project: AnimProject, id: String, kind: int) -> void:
	var family := AnimApply.family(project, id)
	var parts := AutoRig.parts_of(project, family)
	for k in family:
		var p: Piece = project.pieces[k]
		p.physics = kind == Doll.RAG or (kind == Doll.PUPPET and k != family[0])
		p.loose = false
		var body: bool = k == parts.get("tronco", "") or k == parts.get("cabeca", "")
		p.stiffness = 0.0 if kind == Doll.NONE else ((0.75 if body else 0.35) if kind == Doll.PUPPET else (0.3 if body else 0.12))

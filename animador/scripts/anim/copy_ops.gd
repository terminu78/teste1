class_name CopyOps
extends RefCounted
## Copiar, colar e inverter peças (sem UI). Uma cópia guarda a peça com tudo que está
## preso a ela, os movimentos e os bytes das imagens: vale mesmo depois de recortar
## a original ou de abrir outro projeto.


static func locked(project: AnimProject, ids: Array[String]) -> bool:
	return ids.any(func(k): return project.is_piece_locked(k))


## Retorna a cópia, ou {"error"}. `alone` = só a peça, sem as presas a ela.
static func copy(project: AnimProject, clip: AnimClip, frame: float, dir: String, id: String, alone := false) -> Dictionary:
	if not project.pieces.has(id):
		return {"error": "Escolha uma peça para copiar"}
	var ids: Array[String] = [id]
	if not alone:
		ids = LayerOps.tree(project, id)
	var pieces := []
	for k in ids:
		var p: Piece = project.pieces[k]
		var files := []
		for rel in p.images():
			files.append(ProjectIO.read_bytes(dir, rel))
			if files[-1].is_empty():
				return {"error": "Falha ao ler a imagem de " + p.name}
		pieces.append({"piece": p.to_dict(), "images": files})
	var tracks := []
	for c in project.clips:
		var per := {}
		for k in ids:
			for prop in c.tracks.get(k, {}):
				var t: Track = c.tracks[k][prop]
				for i in t.times.size():
					per.get_or_add(k, []).append([prop, t.times[i], t.key_value(i), t.modes[i]])
		tracks.append(per)
	var screws := []
	for s in project.screws:
		if ids.has(s.hub) and not alone:
			screws.append(s.to_dict())
	var outer := project.screw_of(id)
	return {"root": id, "pieces": pieces, "tracks": tracks, "screws": screws,
		"outer": outer.to_dict() if outer != null else {}, "view": ViewGuess.of_character(project, id),
		"parent": (project.pieces[id] as Piece).parent_id, "world": _pose(project, clip, frame)[id]}


## Tira a peça e as presas a ela.
static func remove(project: AnimProject, id: String) -> void:
	var ids := LayerOps.tree(project, id)
	ids.reverse()
	for k in ids:
		project.remove_piece(k)


## Cola deslocada `by` unidades da folha. `layer` = usada se a original não existe mais.
## Com `to`, o meio do conjunto fica nesse ponto da folha.
static func paste(project: AnimProject, clip: AnimClip, frame: float, dir: String, data: Dictionary, by: float, layer: String, to := Vector2.INF) -> Dictionary:
	if to.is_finite():
		by = 0.01 # colada longe da original: solta, na frente; o lugar exato vem no fim
	var list: Array = data["pieces"]
	if project.pieces.size() + list.size() > Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var root: String = data["root"]
	var parent: String = data["parent"]
	var held := parent != "" and project.pieces.has(parent)
	var names := []
	var slots := []
	if held: # na mesma personagem a cópia da "Mão E" é a "Mão D", se ainda não houver
		for k in AnimApply.family(project, parent):
			names.append((project.pieces[k] as Piece).name)
			slots.append((project.pieces[k] as Piece).slot)
	var top_z := {} # camada -> z da peça mais à frente, antes de colar
	for l in project.layers:
		var ids := project.layer_pieces(l.id)
		top_z[l.id] = (project.pieces[ids[-1]] as Piece).z if not ids.is_empty() else null
	var map := {}
	for e in list:
		var p := Piece.from_dict(e["piece"])
		var old := p.id
		p.id = project.new_id("p")
		var own: Array[String] = []
		for bytes in e["images"]:
			own.append("images/%s.png" % project.new_id("q"))
			if ProjectIO.write_bytes(dir, own[-1], bytes) != OK:
				return {"error": "Falha ao gravar a imagem"}
		p.set_images(own)
		p.origin = ""
		if project.layer_by_id(p.layer_id) == null or project.layer_by_id(p.layer_id).locked:
			p.layer_id = layer
		if old == root:
			p.parent_id = parent if held else ""
		else:
			p.parent_id = map[p.parent_id]
		if names.has(p.name):
			var other := LayerOps._other_side(p.name)
			p.name = other if other != "" and not names.has(other) else Limits.clean_name(p.name.left(Limits.MAX_NAME - 8) + " (cópia)", "Cópia")
		if p.slot != "" and slots.has(p.slot):
			var side := swap_side(p.slot)
			p.slot = side if side != p.slot and not slots.has(side) else ""
		map[old] = p.id
		if not project.add_piece(p):
			return {"error": "Não foi possível adicionar a peça"}
	var top: Piece = project.pieces[map[root]]
	if not held and by != 0.0: # personagem inteira: na frente da original, sem entrelaçar
		var low := {}
		for k in map.values():
			var p: Piece = project.pieces[k]
			low[p.layer_id] = mini(low.get(p.layer_id, p.z), p.z)
		for k in map.values():
			var p: Piece = project.pieces[k]
			if top_z[p.layer_id] != null:
				p.z += top_z[p.layer_id] + 1 - low[p.layer_id]
	var off := Vector2(by, by)
	var free := parent != "" and not held # quem a segurava não existe: fica solta, onde estava
	if free:
		var w: Transform2D = data["world"]
		top.pos = w.origin
		top.rot = w.get_rotation()
		top.scl = w.get_scale()
		top.view = data["view"]
		top.glued = false
	elif held and by != 0.0:
		var m: Transform2D = _pose(project, clip, frame)[parent]
		off = m.affine_inverse().basis_xform(off) if absf(m.determinant()) > 0.000001 else off
		top.glued = false
	top.pos += off
	for i in mini(project.clips.size(), data["tracks"].size()):
		for k in data["tracks"][i]:
			for q in data["tracks"][i][k]:
				var v: Variant = q[2]
				if k == root and q[0] in AnimClip.PROPS:
					if free:
						continue
					v += off.x if q[0] == "x" else (off.y if q[0] == "y" else 0.0)
				project.clips[i].set_key(map[k], q[0], q[1], v, q[3])
	for d in data["screws"]:
		_add_screw(project, d, map, func(k): return map.has(k))
	var o: Dictionary = data["outer"]
	if held and by == 0.0 and not o.is_empty(): # volta para o mesmo parafuso
		var s := project.screw_by_id(o["id"])
		if s != null and s.hub == parent:
			s.hung.append(map[root])
		else:
			_add_screw(project, o, map, func(k): return k == root)
	if to.is_finite():
		var pose := _pose(project, clip, frame)
		var box := Rect2()
		for k in map.values():
			var p: Piece = project.pieces[k]
			var r := (pose[k] as Transform2D) * Rect2(-p.pivot, p.size)
			box = r if not box.has_area() else box.merge(r)
		shift(project, top, to - box.get_center(), pose)
	return {"id": map[root], "count": list.size()}


## Desloca a peça, com todo o caminho dela, em unidades da folha.
static func shift(project: AnimProject, p: Piece, by: Vector2, pose: Dictionary) -> void:
	if pose.has(p.parent_id):
		var m: Transform2D = pose[p.parent_id]
		if absf(m.determinant()) < 0.000001:
			return
		by = m.affine_inverse().basis_xform(by)
	p.pos += by
	for c in project.clips:
		for axis in ["x", "y"]:
			var t := c.track(p.id, axis)
			if t != null:
				for i in t.values.size():
					t.values[i] += by.x if axis == "x" else by.y


static func _add_screw(project: AnimProject, d: Dictionary, map: Dictionary, keep: Callable) -> void:
	if project.screws.size() >= Limits.MAX_SCREWS:
		return
	var s := Screw.from_dict(d)
	var hung: Array[String] = []
	for k in s.hung:
		if keep.call(k):
			hung.append(map[k])
	var pins := {}
	for k in s.pins:
		if keep.call(k):
			pins[map[k]] = s.pins[k]
	s.id = project.new_id("s")
	s.hub = map.get(s.hub, s.hub)
	s.hung = hung
	s.pins = pins
	project.screws.append(s)


static func _pose(project: AnimProject, clip: AnimClip, frame: float) -> Dictionary:
	var rig := Rig.new()
	rig.rebuild(project)
	var pose := {}
	rig.solve(project, clip, frame, pose)
	return pose


static func swap_side(slot: String) -> String:
	if slot.length() != 2 or not slot[1] in ["e", "d"]:
		return slot
	var other := slot[0] + ("d" if slot[1] == "e" else "e")
	return other if BaseShape.is_part(other) else slot


## Espelha a peça, com as presas a ela, em torno da âncora: imagens, malhas, chaves e
## parafusos. Nada fica com escala negativa, então física, jogo e animações prontas
## continuam iguais. Solta, vira como num espelho, inclusive o caminho que ela faz;
## presa, vira no próprio eixo e continua no lugar. `alone` = só a imagem dela vira; as
## peças presas a ela não se mexem.
static func flip(project: AnimProject, clip: AnimClip, frame: float, dir: String, id: String, sideways := true, alone := false) -> Dictionary:
	if not project.pieces.has(id):
		return {"error": "Escolha uma peça para inverter"}
	var ids: Array[String] = [id]
	if not alone:
		ids = LayerOps.tree(project, id)
	if locked(project, ids):
		return {"error": "Há peças em camada travada"}
	var root: Piece = project.pieces[id]
	var free := not alone and (root.parent_id == "" or not project.pieces.has(root.parent_id))
	var pivot := root.pivot
	var view := ViewGuess.of_character(project, id)
	var m := Vector2(-1, 1) if sideways else Vector2(1, -1)
	var turn: float = 0.0 if free else (_pose(project, clip, frame)[id] as Transform2D).x.angle() * 2.0
	for k in ids: # primeiro as imagens: se uma falhar, nada mudou no projeto
		var p: Piece = project.pieces[k]
		var turned: Array[String] = []
		for rel in p.images():
			var img := ProjectIO.load_image(dir, rel)
			if img == null:
				return {"error": "Falha ao ler a imagem de " + p.name}
			if sideways:
				img.flip_x()
			else:
				img.flip_y()
			turned.append("images/%s.png" % project.new_id("q")) # arquivo novo: desfazer usa o antigo
			if ProjectIO.save_image(dir, turned[-1], img) != OK:
				return {"error": "Falha ao gravar a imagem"}
		p.set_images(turned)
	for k in ids:
		var p: Piece = project.pieces[k]
		p.pivot = _mirror(p.pivot, p.size, m)
		for i in p.pins.size():
			p.pins[i] = _mirror(p.pins[i], p.size, m)
		p.auto = false # se a base mudar, não volta ao desenho antigo
		var add := 0.0 if p.inherit_rotation else turn
		var still := k == id and not free # presa: posição e giro não mudam
		if not still:
			p.rot = add - p.rot
		if k != id:
			p.pos *= m
		if p.mesh != null:
			p.mesh.hard = _mirror_grid(p.mesh, p.mesh.hard, sideways)
		for c in project.clips:
			var at := Vector2.ZERO # solta: o caminho vira em torno de onde ela está agora
			if k == id:
				for axis in ["x", "y"]:
					var t0 := c.track(id, axis)
					at[0 if axis == "x" else 1] = 0.0 if t0 == null else t0.sample(frame if c == clip else 0.0, 0.0)
			for prop in c.tracks.get(k, {}):
				var t: Track = c.tracks[k][prop]
				if prop == "m":
					var d := t as DeformTrack
					for i in d.shapes.size():
						if p.mesh != null and d.shapes[i].size() == p.mesh.count():
							d.shapes[i] = Transform2D(0.0, m, 0.0, Vector2.ZERO) * (_mirror_grid(p.mesh, d.shapes[i], sideways) as PackedVector2Array)
				elif prop in ["x", "y", "r"] and not still:
					for i in t.values.size():
						match prop:
							"r": t.values[i] = add - t.values[i]
							"x": t.values[i] = at.x + (t.values[i] - at.x) * m.x
							"y": t.values[i] = at.y + (t.values[i] - at.y) * m.y
	for s in project.screws:
		if alone: # o parafuso fica no mesmo lugar da folha
			if s.hub == id:
				s.at += root.pivot - pivot
			if s.pins.has(id):
				s.pins[id] += root.pivot - pivot
			continue
		if ids.has(s.hub):
			s.at = _mirror(s.at, (project.pieces[s.hub] as Piece).size, m)
		for k in s.pins:
			if ids.has(k):
				s.pins[k] = _mirror(s.pins[k], (project.pieces[k] as Piece).size, m)
	if free and sideways:
		if ViewGuess.is_side(view):
			root.view = "lado_e" if view == "lado_d" else "lado_d"
		else: # de frente, o braço que estava à esquerda agora está à direita
			for k in ids:
				var p: Piece = project.pieces[k]
				var other := LayerOps._other_side(p.name)
				p.name = other if other != "" else p.name
				p.slot = swap_side(p.slot)
	return {"count": ids.size()}


static func _mirror(v: Vector2, size: Vector2, m: Vector2) -> Vector2:
	return Vector2(size.x - v.x if m.x < 0.0 else v.x, size.y - v.y if m.y < 0.0 else v.y)


static func _mirror_grid(mesh: PieceMesh, field: Variant, sideways: bool) -> Variant:
	var out: Variant = field.duplicate()
	for y in mesh.rows + 1:
		for x in mesh.cols + 1:
			var from := (y * (mesh.cols + 1) + mesh.cols - x) if sideways else ((mesh.rows - y) * (mesh.cols + 1) + x)
			out[y * (mesh.cols + 1) + x] = field[from]
	return out

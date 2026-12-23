class_name ScrewOps
extends RefCounted
## Parafusos e cola (sem UI). Tudo parte da pose do frame que está na tela.

const TOUCH := 5 # folga, em pixels da imagem, para "a peça está embaixo do toque"


## Peças visíveis e destravadas com desenho sob o ponto, da frente para trás.
static func under(project: AnimProject, dir: String, pose: Dictionary, point: Vector2) -> Array[String]:
	var out: Array[String] = []
	var order := project.draw_order()
	order.reverse()
	for id in order:
		var p: Piece = project.pieces[id]
		var xf: Transform2D = pose.get(id, Transform2D())
		if project.is_piece_locked(id) or absf(xf.determinant()) < 0.000001:
			continue
		var q := xf.affine_inverse() * point + p.pivot
		if not Rect2(Vector2.ZERO, p.size).grow(TOUCH).has_point(q):
			continue
		if p.image != "":
			var img := ProjectIO.load_image(dir, p.image)
			if img == null or not _drawn(img, Vector2i(q)):
				continue
		out.append(id)
	return out


static func _drawn(img: Image, at: Vector2i) -> bool:
	var r := Rect2i(at - Vector2i(TOUCH, TOUCH), Vector2i(TOUCH, TOUCH) * 2 + Vector2i.ONE).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if img.get_pixel(x, y).a > 0.3:
				return true
	return false


## Só as peças que o parafuso alcança: `reach` camadas, da primeira tocada para trás.
static func within(project: AnimProject, ids: Array[String], reach: int, layer := "") -> Array[String]:
	var out: Array[String] = []
	if ids.is_empty():
		return out
	var top := project._layer_index(layer if layer != "" else (project.pieces[ids[0]] as Piece).layer_id)
	for id in ids:
		var i := project._layer_index((project.pieces[id] as Piece).layer_id)
		if reach == Screw.ALL or (i <= top and i > top - reach):
			out.append(id)
	return out


## Põe um parafuso em `point`. Retorna {"id"} ou {"error"}.
static func add(project: AnimProject, clip: AnimClip, frame: float, ids: Array[String], point: Vector2, reach: int, prefer := "") -> Dictionary:
	if ids.size() < 2:
		return {"error": "O parafuso precisa de duas peças. Toque onde elas se sobrepõem."}
	if project.screws.size() >= Limits.MAX_SCREWS:
		return {"error": "Limite de parafusos atingido"}
	var s := Screw.new()
	s.id = project.new_id("s")
	s.reach = reach
	s.hub = prefer if ids.has(prefer) else _best_hub(project, ids)
	for id in ids:
		if id == s.hub:
			continue
		if _can_hang(project, id, s.hub) and PieceOps.reparent(project, id, s.hub, frame):
			s.hung.append(id)
		else:
			s.pins[id] = Vector2.ZERO
	project.screws.append(s)
	move(project, clip, frame, s, point)
	return {"id": s.id}


## Muda o ponto em que as peças giram. As imagens não saem do lugar.
static func move(project: AnimProject, clip: AnimClip, frame: float, s: Screw, point: Vector2) -> void:
	var pose := _pose(project, clip, frame)
	s.at = _in_image(project, pose, s.hub, point)
	for id in s.pins:
		s.pins[id] = _in_image(project, pose, id, point)
	for id in s.hung:
		var p: Piece = project.pieces[id]
		PieceOps.move_pivot(project, id, _in_image(project, pose, id, point))
		pose = _pose(project, clip, frame)
		var par: Transform2D = pose[s.hub]
		if absf(par.determinant()) > 0.000001:
			p.pos = par.affine_inverse() * (pose[id] as Transform2D).origin
		_drop(project, id, ["x", "y"]) # parafusada: só gira


static func position(project: AnimProject, pose: Dictionary, s: Screw) -> Vector2:
	return (pose[s.hub] as Transform2D) * (s.at - (project.pieces[s.hub] as Piece).pivot)


## Sem o parafuso as peças ficam livres, no mesmo lugar.
static func remove(project: AnimProject, s: Screw, frame: float) -> void:
	for id in s.hung.duplicate():
		PieceOps.reparent(project, id, "", frame)
	project.screws.erase(s)


## Troca quantas camadas ele atravessa, contando da peça da frente.
static func set_reach(project: AnimProject, clip: AnimClip, frame: float, dir: String, s: Screw, reach: int) -> Dictionary:
	var pose := _pose(project, clip, frame)
	var point := position(project, pose, s)
	var top := 0
	for id in s.members():
		top = maxi(top, project._layer_index((project.pieces[id] as Piece).layer_id))
	var ids := within(project, under(project, dir, pose, point), reach, project.layers[top].id)
	if ids.size() < 2:
		return {"error": "Com esse alcance o parafuso pegaria só uma peça"}
	remove(project, s, frame)
	return add(project, clip, frame, ids, point, reach, s.hub)


## Cola a peça da frente na de trás: passam a se mexer como uma só.
static func glue(project: AnimProject, clip: AnimClip, frame: float, ids: Array[String]) -> Dictionary:
	if ids.size() < 2:
		return {"error": "A cola precisa de duas peças. Toque onde elas se sobrepõem."}
	var a := ids[0]
	var b := ids[1]
	if (project.pieces[b] as Piece).parent_id == a or (not _can_hang(project, a, b) and _can_hang(project, b, a)):
		var c := a
		a = b
		b = c
	var p: Piece = project.pieces[a]
	if p.parent_id != b and not _can_hang(project, a, b):
		return {"error": "Essas duas já estão ligadas a outras peças"}
	PieceOps.reparent(project, a, b, frame)
	var l := PieceOps._local(_pose(project, clip, frame), p, _pose(project, clip, frame)[a])
	p.pos = l["pos"]
	p.rot = l["r"]
	p.scl = l["scl"]
	_drop(project, a, AnimClip.PROPS)
	for s in project.screws:
		s.hung.erase(a)
	project.clean_links()
	p.glued = true
	return {"id": a, "to": b}


static func unglue(project: AnimProject, id: String, frame: float) -> void:
	(project.pieces[id] as Piece).glued = false
	PieceOps.reparent(project, id, "", frame)


## Peça que comanda as coladas: é ela que se move.
static func glue_root(project: AnimProject, id: String) -> String:
	var p: Piece = project.pieces.get(id)
	while p != null and p.glued and project.pieces.has(p.parent_id):
		id = p.parent_id
		p = project.pieces[id]
	return id


# ---------- apoio ----------
## Pode ficar presa ao hub sem desfazer outra ligação?
static func _can_hang(project: AnimProject, id: String, hub: String) -> bool:
	var p: Piece = project.pieces[id]
	if p.parent_id == hub:
		return project.screw_of(id) == null and not p.glued
	return p.parent_id == "" and AnimApply.family(project, hub)[0] != id


## Quem segura mais peças; no empate, a que já faz parte de algo, a mais perto da raiz e a maior.
static func _best_hub(project: AnimProject, ids: Array[String]) -> String:
	var best := ""
	var score := -INF
	for h in ids:
		var p: Piece = project.pieces[h]
		var n := ids.filter(func(q): return q != h and _can_hang(project, q, h)).size()
		var depth := 0
		var cur := p
		while cur.parent_id != "":
			depth += 1
			cur = project.pieces[cur.parent_id]
		var linked := depth > 0 or project.pieces.values().any(func(q): return q.parent_id == h)
		var area := p.size.x * p.size.y * absf(p.scl.x * p.scl.y)
		var v := n * 1000.0 + (500.0 if linked else 0.0) - depth + area / (area + 1e6)
		if v > score:
			score = v
			best = h
	return best


static func _in_image(project: AnimProject, pose: Dictionary, id: String, point: Vector2) -> Vector2:
	var p: Piece = project.pieces[id]
	var xf: Transform2D = pose[id]
	return p.pivot if absf(xf.determinant()) < 0.000001 else xf.affine_inverse() * point + p.pivot


static func _pose(project: AnimProject, clip: AnimClip, frame: float) -> Dictionary:
	var rig := Rig.new()
	rig.rebuild(project)
	var out := {}
	rig.solve(project, clip, frame, out)
	return out


static func _drop(project: AnimProject, id: String, props: Array) -> void:
	for c in project.clips:
		if c.tracks.has(id):
			for k in props:
				(c.tracks[id] as Dictionary).erase(k)
			if (c.tracks[id] as Dictionary).is_empty():
				c.tracks.erase(id)

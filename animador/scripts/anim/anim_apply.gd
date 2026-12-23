class_name AnimApply
extends RefCounted
## Aplica uma animação pronta a qualquer personagem ligada da mesma vista,
## com qualquer quantidade de peças. A cada chave da original:
##  tronco e cabeça giram o mesmo tanto;
##  braços apontam para a mesma direção;
##  pés vão para o ponto equivalente e as pernas dobram para alcançar;
##  o corpo sobe ou desce até tocar o chão quando a original toca.
## As de frente foram feitas com a Nica; as de lado, com a personagem de perfil,
## e são espelhadas para quem olha para a esquerda.
## Peças que não são parte do corpo (cabelo, saia, rabo) acompanham o master.

const SAME := 0.35   # rad: diferença de pose que é estilo da personagem e fica como está
const SHORT := 0.45  # segunda parte bem menor que a primeira é mão, pé ou meia, não um segmento


## Um corpo em repouso, medido.
class Body:
	var project: AnimProject
	var rig := Rig.new()
	var rest := {}
	var root := ""
	var parts := {}   # parte -> peça
	var hull := {}    # peça -> contorno convexo, em coordenadas da peça
	var tip := {}     # parte -> ponta livre, em coordenadas da peça
	var low := 0.0    # ponto mais baixo em repouso
	var high := 0.0

	func lowest(pose: Dictionary) -> float:
		var y := -INF
		for id in hull:
			for v in (pose[id] as Transform2D) * (hull[id] as PackedVector2Array):
				y = maxf(y, v.y)
		return y

	func at(pose: Dictionary, k: String) -> Vector2:
		return (pose[parts[k]] as Transform2D).origin

	## Fim do membro: ponta da última parte dele.
	func end(pose: Dictionary, up: String, down: String) -> Vector2:
		var k := down if parts.has(down) else up
		return (pose[parts[k]] as Transform2D) * (tip[k] as Vector2)


## A animação original vista pela personagem que vai recebê-la.
class Guide:
	var body: Body
	var clip := AnimClip.new()
	var flip := 1.0    # -1 = espelhada
	var swap := false  # o membro mais próximo da câmera é o do outro lado
	var side := false  # de perfil: os dois joelhos dobram para a frente

	func part(k: String) -> String:
		return k if not swap else k[0] + ("d" if k[1] == "e" else "e")

	func to(v: Vector2) -> Vector2:
		return Vector2(v.x * flip, v.y)

	func spin(k: String, f: int) -> float:
		var t := clip.track(k, "r")
		return 0.0 if t == null else (t.sample(f, 0.0) - (body.project.pieces[k] as Piece).rot) * flip


static var _sources := {}


## Aplica a partir do frame `from`. Retorna {"start", "length", "parts"} ou {"error"}.
static func apply(project: AnimProject, clip: AnimClip, dir_name: String, piece_id: String, anim_id: String, from: int) -> Dictionary:
	var model := ModelLibrary.find(anim_id)
	if not model.has("keys"):
		return {"error": "Animação não encontrada"}
	if not project.pieces.has(piece_id):
		return {"error": "Escolha uma peça da personagem"}
	var ids := family(project, piece_id)
	var body := _measure(project, ids, func(p: Piece): return ProjectIO.load_image(dir_name, p.image))
	if body.parts.size() < 3:
		return {"error": "Não reconheci o corpo. Diga em Base > Esta peça o que é cada peça."}
	var moved := _moved(body)
	for id in moved:
		if project.is_piece_locked(id):
			return {"error": "Há peças em camada travada"}
	var view := ViewGuess.of_character(project, piece_id)
	var n := int(model["length"])
	var fresh: bool = ids.all(func(id): return clip.key_frames(id).is_empty())
	if fresh:
		from = 0
	if clip.tracks.is_empty():
		clip.fps = int(model["fps"])
		clip.length = n
	var rate := float(clip.fps) / float(model["fps"])
	var size := maxi(1, roundi(n * rate))
	if from + size > Limits.MAX_FRAMES:
		return {"error": "Não cabe: o limite é de %d frames" % Limits.MAX_FRAMES}
	clip.length = maxi(clip.length, from + size)
	_clear(project, clip, moved, body.root, from, size)
	_write(model, body, view, clip, from, rate, size)
	if model.has("z") and view != "costas":
		_arms_in_front(body)
	var kept := _fit(body, clip) if fresh else 1.0
	return {"start": from, "length": size, "parts": moved.size(), "scale": kept}


## Mede a personagem uma vez, para montar vários movimentos (modo de jogo).
static func measure(project: AnimProject, dir_name: String, ids: Array) -> Body:
	return _measure(project, ids, func(p: Piece): return ProjectIO.load_image(dir_name, p.image))


## Um movimento pronto num clipe à parte: não mexe no projeto.
static func clip_for(body: Body, view: String, model: Dictionary) -> AnimClip:
	var c := AnimClip.new()
	c.name = model["id"]
	c.fps = int(model["fps"])
	c.length = int(model["length"])
	_write(model, body, view, c, 0, 1.0, c.length)
	return c


## Quanto a personagem é maior que a da animação original.
static func scale_of(body: Body, model: Dictionary) -> float:
	return _scale(_source(model["base"]), body)


## Escreve as chaves da animação em `clip`, a partir de `from`.
static func _write(model: Dictionary, body: Body, view: String, clip: AnimClip, from: int, rate: float, size: int) -> void:
	var src := _source(model["base"])
	var g := Guide.new()
	g.body = src
	g.side = ViewGuess.is_side(model["view"])
	g.flip = -1.0 if g.side and view == "lado_e" else 1.0
	g.swap = g.side and _depth(body, "bd", "cd") > _depth(body, "be", "ce")
	var orig := g.clip
	orig.length = int(model["length"])
	var frames := {}
	for key in model["keys"]:
		for prop in model["keys"][key]:
			for q in model["keys"][key][prop]:
				var p: Piece = src.project.pieces[key]
				var v := float(q[1])
				match prop:
					"x": v += p.pos.x
					"y": v += p.pos.y
					"r": v += p.rot
					"sx": v *= p.scl.x
					"sy": v *= p.scl.y
				orig.set_key(key, prop, int(q[0]), v, int(q[2]))
				frames[int(q[0])] = int(q[2])
	var order := frames.keys()
	order.sort()
	var last := {}
	var used := {}
	for f in order:
		var to := from + mini(roundi(f * rate), size - 1)
		if used.has(to): # FPS baixo: duas chaves no mesmo frame, vale a primeira
			continue
		used[to] = true
		_pose(g, f, body, clip, to, frames[f], last)


## Um pulo não pode sair da folha: se preciso, a personagem diminui, com os pés
## no mesmo chão. Quem atravessa a folha de propósito só conta na altura.
static func _fit(b: Body, clip: AnimClip) -> float:
	var r := Rect2()
	var pose := {}
	var xs := clip.track(b.root, "x")
	var cv := Vector2(b.project.canvas)
	for f in range(0, clip.length, 2):
		b.rig.solve(b.project, clip, f, pose)
		for id in b.hull:
			for v in (pose[id] as Transform2D) * (b.hull[id] as PackedVector2Array):
				r = Rect2(v, Vector2.ZERO) if r.size == Vector2.ZERO and r.position == Vector2.ZERO else r.expand(v)
	var travel: bool = Array(xs.values).max() - Array(xs.values).min() > cv.x * 0.4
	if Rect2(Vector2.ZERO, cv).encloses(r) or (travel and r.position.y >= 0.0 and r.end.y <= cv.y):
		return 1.0
	var k := minf(1.0, cv.y * 0.96 / r.size.y)
	if not travel:
		k = minf(k, cv.x * 0.96 / r.size.x)
	var p: Piece = b.project.pieces[b.root]
	var c := Vector2(p.pos.x, b.low)
	var top := c.y + (r.position.y - c.y) * k
	var end := c.y + (r.end.y - c.y) * k
	var off := Vector2(0.0, maxf(0.0, cv.y * 0.02 - top) - maxf(0.0, end - cv.y * 0.98))
	if not travel:
		var x0 := c.x + (r.position.x - c.x) * k
		var x1 := c.x + (r.end.x - c.x) * k
		off.x = maxf(0.0, cv.x * 0.02 - x0) - maxf(0.0, x1 - cv.x * 0.98)
	var add := c * (1.0 - k) + off
	var guide := b.project.base
	if guide != null and absf(guide.rect().end.y - b.low) + absf(guide.rect().position.y - b.high) < (b.low - b.high) * 0.1:
		guide.transform(k, add) # a silhueta é a desta personagem: acompanha
	p.pos = p.pos * k + add
	p.scl *= k
	for q in [["x", add.x], ["y", add.y], ["sx", 0.0], ["sy", 0.0]]:
		var t := clip.track(b.root, q[0])
		if t != null:
			for i in t.values.size():
				t.values[i] = t.values[i] * k + q[1]
	return k


## Todas as peças ligadas a esta, com os masters primeiro.
static func family(project: AnimProject, id: String) -> Array:
	var root := id
	for i in Limits.MAX_DEPTH:
		var up: String = project.pieces[root].parent_id
		if up == "" or not project.pieces.has(up):
			break
		root = up
	var kids := {}
	for k in project.piece_order:
		var up: String = project.pieces[k].parent_id
		if not kids.has(up):
			kids[up] = []
		kids[up].append(k)
	var out := [root]
	var i := 0
	while i < out.size() and out.size() <= Limits.MAX_PIECES:
		out.append_array(kids.get(out[i], []))
		i += 1
	return out


# ---------- medir ----------
static func _source(id: String) -> Body:
	if not _sources.has(id):
		var pr := AnimProject.create_default()
		for d in ModelLibrary.find(id)["parts"]:
			var p := Piece.new()
			p.id = d["key"]
			p.slot = d["key"]
			p.parent_id = d["parent"]
			p.pivot = Vector2(d["pivot"][0], d["pivot"][1])
			p.pos = Vector2(d["pos"][0], d["pos"][1])
			p.rot = d["rot"]
			p.scl = Vector2(d["scl"][0], d["scl"][1])
			pr.add_piece(p)
		_sources[id] = _measure(pr, pr.piece_order, func(p: Piece): return (load("%s/%s/%s.png" % [ModelLibrary.ROOT, id, p.id]) as Texture2D).get_image())
	return _sources[id]


## Ordem de desenho do braço ou, sem ele, da perna.
static func _depth(b: Body, arm: String, leg: String) -> float:
	for k in [arm, leg]:
		if b.parts.has(k):
			return (b.project.pieces[b.parts[k]] as Piece).z
	return 0.0


static func _measure(project: AnimProject, ids: Array, image: Callable) -> Body:
	var b := Body.new()
	b.project = project
	b.root = ids[0]
	b.parts = AutoRig.parts_of(project, ids)
	b.rig.rebuild(project)
	b.rig.solve(project, null, 0, b.rest)
	var part_by_id := {}
	for k in b.parts:
		part_by_id[b.parts[k]] = k
	for id in ids:
		var p: Piece = project.pieces[id]
		if p.opacity <= 0.0:
			continue
		var box := Rect2(-p.pivot, p.size)
		var pts := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
		var img: Image = image.call(p)
		if img != null:
			if img.is_compressed():
				img.decompress()
			var s := AutoRig.shape_of(img)
			if s != null:
				pts = Transform2D(0.0, -p.pivot) * s.edge
		b.hull[id] = Geometry2D.convex_hull(pts)
		if part_by_id.has(id):
			b.tip[part_by_id[id]] = _far(pts)
	_drop_short(b)
	b.low = b.lowest(b.rest)
	b.high = INF
	for id in b.hull:
		for v in (b.rest[id] as Transform2D) * (b.hull[id] as PackedVector2Array):
			b.high = minf(b.high, v.y)
	return b


## Ponta livre: média dos pontos mais distantes da âncora.
static func _far(pts: PackedVector2Array) -> Vector2:
	var top := 0.0
	for v in pts:
		top = maxf(top, v.length())
	var sum := Vector2.ZERO
	var n := 0
	for v in pts:
		if v.length() >= top * 0.93:
			sum += v
			n += 1
	return sum / maxi(n, 1)


## Uma "segunda parte" muito curta (meia, luva) segue a primeira, que vira o membro todo.
static func _drop_short(b: Body) -> void:
	for q in [["be", "ae"], ["bd", "ad"], ["ce", "pe"], ["cd", "pd"]]:
		if not (b.parts.has(q[0]) and b.parts.has(q[1]) and b.tip.has(q[1])):
			continue
		var mid := b.at(b.rest, q[1])
		var end := b.end(b.rest, q[0], q[1])
		if mid.distance_to(end) < b.at(b.rest, q[0]).distance_to(mid) * SHORT:
			b.tip[q[0]] = (b.rest[b.parts[q[0]]] as Transform2D).affine_inverse() * end
			b.parts.erase(q[1])


# ---------- pose de uma chave ----------
static func _pose(g: Guide, f: int, b: Body, clip: AnimClip, to: int, mode: int, last: Dictionary) -> void:
	var src := g.body
	var orig := g.clip
	var a := {}
	src.rig.solve(src.project, orig, f, a)
	var size := _scale(src, b)
	var root: Piece = b.project.pieces[b.root]
	var hips: Transform2D = a["quadril"]
	var move := g.to(hips.origin - (src.rest["quadril"] as Transform2D).origin) * size
	clip.set_key(b.root, "x", to, root.pos.x + move.x, mode)
	clip.set_key(b.root, "y", to, root.pos.y + move.y, mode)
	for q in [["sx", root.scl.x], ["sy", root.scl.y]]:
		if orig.track("quadril", q[0]) != null:
			clip.set_key(b.root, q[0], to, q[1] * orig.track("quadril", q[0]).sample(f, 1.0) / (src.project.pieces["quadril"] as Piece).scl[0 if q[0] == "sx" else 1], mode)
	var pose := {}
	# corpo: o mesmo giro da original
	var hip := g.spin("quadril", f)
	var chest := hip + g.spin("tronco", f)
	var head := chest + g.spin("cabeca", f)
	var turn := {"corpo": (hip + chest) * 0.5, "quadril": hip, "tronco": chest, "cabeca": head}
	if not b.parts.has("quadril") or not b.parts.has("tronco"):
		turn["quadril"] = turn["corpo"]
		turn["tronco"] = turn["corpo"]
	var done := {}
	for id in b.rig.order: # masters primeiro
		for k in turn:
			if b.parts.get(k) == id:
				b.rig.solve(b.project, clip, to, pose)
				var up := _above(b, id, done)
				var spin: float = turn[k] - (done[up] if up != "" else 0.0)
				clip.set_key(id, "r", to, _rest_rot(b, id) + spin * _mirror(b, id), mode)
				done[id] = turn[k]
	# braços: a mesma direção
	for q in [["be", "ae"], ["bd", "ad"]]:
		var u := g.part(q[0])
		var d := g.part(q[1])
		var up0 := g.to(src.at(src.rest, d) - src.at(src.rest, u))
		var up1 := g.to(src.at(a, d) - src.at(a, u))
		var low0 := g.to(src.end(src.rest, u, d) - src.at(src.rest, d))
		var low1 := g.to(src.end(a, u, d) - src.at(a, d))
		if b.parts.has(q[0]) and b.parts.has(q[1]):
			var mid := b.at(b.rest, q[1])
			_aim(b, clip, to, mode, last, q[0], mid - b.at(b.rest, q[0]), up0, up1, g.spin(u, f))
			_aim(b, clip, to, mode, last, q[1], b.end(b.rest, q[0], q[1]) - mid, low0, low1, g.spin(d, f))
		else:
			for k in q:
				if b.parts.has(k):
					_aim(b, clip, to, mode, last, k, b.end(b.rest, k, k) - b.at(b.rest, k), up0 + low0, up1 + low1, g.spin(u, f))
	# pernas: o pé no ponto equivalente
	for q in [["ce", "pe"], ["cd", "pd"]]:
		var u := g.part(q[0])
		var d := g.part(q[1])
		var leg0 := g.to(src.end(src.rest, u, d) - src.at(src.rest, u))
		var leg1 := g.to(src.end(a, u, d) - src.at(a, u))
		if b.parts.has(q[0]) and b.parts.has(q[1]):
			var foot := g.to(src.end(a, u, d) - src.end(src.rest, u, d)) * size
			var bend := leg1.normalized().cross(g.to(src.at(a, d) - src.at(a, u)).normalized())
			_reach(b, clip, to, mode, last, q, b.end(b.rest, q[0], q[1]) + foot, bend, -g.flip if g.side else 0.0, g.spin(u, f), g.spin(d, f))
		else:
			for k in q:
				if b.parts.has(k):
					_aim(b, clip, to, mode, last, k, b.end(b.rest, k, k) - b.at(b.rest, k), leg0, leg1, g.spin(u, f))
	# chão: se a original toca, esta também toca
	var gap := src.lowest(a) - src.low # negativo = no ar
	b.rig.solve(b.project, clip, to, pose)
	var fix := gap * size - (b.lowest(pose) - b.low)
	if gap > -(src.low - src.high) * 0.03 or fix < 0.0:
		clip.set_key(b.root, "y", to, clip.track(b.root, "y").sample(to, 0.0) + fix, mode)


## Quanto a personagem é maior que a Nica: pelas pernas ou, sem elas, pela altura.
static func _scale(src: Body, b: Body) -> float:
	var sum := 0.0
	var n := 0
	for q in [["ce", "pe"], ["cd", "pd"]]:
		var k: String = q[0] if b.parts.has(q[0]) else q[1]
		if b.parts.has(k):
			sum += b.at(b.rest, k).distance_to(b.end(b.rest, q[0], q[1])) / src.at(src.rest, q[0]).distance_to(src.end(src.rest, q[0], q[1]))
			n += 1
	return sum / n if n > 0 else (b.low - b.high) / maxf(src.low - src.high, 1.0)


static func _rest_rot(b: Body, id: String) -> float:
	return (b.project.pieces[id] as Piece).rot


static func _above(b: Body, id: String, done: Dictionary) -> String:
	var p: Piece = b.project.pieces[id]
	while p.parent_id != "" and p.inherit_rotation and b.project.pieces.has(p.parent_id):
		if done.has(p.parent_id):
			return p.parent_id
		p = b.project.pieces[p.parent_id]
	return ""


static func _master(b: Body, id: String, pose: Dictionary) -> Transform2D:
	var p: Piece = b.project.pieces[id]
	return pose[p.parent_id] if p.inherit_rotation and pose.has(p.parent_id) else Transform2D.IDENTITY


static func _mirror(b: Body, id: String) -> float:
	return -1.0 if _master(b, id, b.rest).determinant() < 0.0 else 1.0


## Vira a peça para que o osso dela, `bone` no repouso, siga a original, que foi de `from` para `now`.
static func _aim(b: Body, clip: AnimClip, to: int, mode: int, last: Dictionary, k: String, bone: Vector2, from: Vector2, now: Vector2, like: float) -> void:
	var id: String = b.parts[k]
	var want := now.angle()
	if absf(bone.angle_to(from)) < SAME:
		want = bone.angle() + from.angle_to(now)
	var pose := {}
	b.rig.solve(b.project, clip, to, pose)
	var a := (_master(b, id, b.rest).affine_inverse().basis_xform(bone)).angle()
	var c := (_master(b, id, pose).affine_inverse().basis_xform(Vector2.from_angle(want))).angle()
	_turn(b, clip, to, mode, last, id, c - a, like)


## Grava o giro no mesmo sentido da original: `like` é o giro dela nesta chave.
## Só pelo caminho mais curto, um braço que gira quase meia-volta poderia passar por trás.
static func _turn(b: Body, clip: AnimClip, to: int, mode: int, last: Dictionary, id: String, by: float, like: float) -> void:
	var near: float = last.get(id, 0.0)
	if last.has(id):
		near += (like - last[id + "~"]) * _mirror(b, id)
	by = near + wrapf(by - near, -PI, PI)
	last[id] = by
	last[id + "~"] = like
	clip.set_key(id, "r", to, _rest_rot(b, id) + by, mode)


## Coxa e perna dobram para a ponta do pé chegar em `foot` (na folha).
static func _reach(b: Body, clip: AnimClip, to: int, mode: int, last: Dictionary, q: Array, foot: Vector2, bend: float, usual: float, like1: float, like2: float) -> void:
	var up: String = b.parts[q[0]]
	var down: String = b.parts[q[1]]
	var pose := {}
	b.rig.solve(b.project, clip, to, pose)
	var inv0 := _master(b, up, b.rest).affine_inverse()
	var hip := inv0 * b.at(b.rest, q[0])
	var knee := inv0 * b.at(b.rest, q[1])
	var end := inv0 * b.end(b.rest, q[0], q[1])
	var m := _master(b, up, pose)
	var d := m.affine_inverse() * foot - (hip if m != Transform2D.IDENTITY else (pose[up] as Transform2D).origin)
	var l1 := maxf(hip.distance_to(knee), 0.01)
	var l2 := maxf(knee.distance_to(end), 0.01)
	var far := clampf(d.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.9995)
	var open := acos(clampf((l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far), -1.0, 1.0))
	var mirror := -1.0 if m.determinant() < 0.0 else 1.0
	var side := signf(bend) * mirror
	if absf(bend) < 0.02: # quase reta: o joelho continua do lado em que estava
		side = last.get(up + "/", usual * mirror if usual != 0.0 else signf((end - hip).cross(knee - hip)))
	last[up + "/"] = side
	var a1 := d.angle() + open * side
	var e := d.normalized() * far - Vector2.from_angle(a1) * l1
	var t1 := a1 - (knee - hip).angle()
	_turn(b, clip, to, mode, last, up, t1, like1)
	_turn(b, clip, to, mode, last, down, e.angle() - (end - knee).angle() - t1, like2)


# ---------- chaves e ordem ----------
static func _moved(b: Body) -> Array:
	var out := [b.root]
	for k in b.parts:
		if not k in ["he", "hd", "fe", "fd"] and not out.has(b.parts[k]):
			out.append(b.parts[k])
	return out


## Abre espaço no trecho. O que vem antes e depois fica como está.
static func _clear(project: AnimProject, clip: AnimClip, ids: Array, root: String, from: int, size: int) -> void:
	for id in ids:
		var p: Piece = project.pieces[id]
		var rest := {"x": p.pos.x, "y": p.pos.y, "r": p.rot, "sx": p.scl.x, "sy": p.scl.y}
		for prop in rest if id == root else ["r"]:
			var t := clip.track(id, prop)
			if from > 0 and prop in ["x", "y", "r"]:
				clip.set_key(id, prop, from - 1, t.sample(from - 1, rest[prop]) if t != null else rest[prop], Track.Interp.LINEAR)
				t = clip.track(id, prop)
			if t == null:
				continue
			if from + size < clip.length and not t.has_key(from + size) and t.times[-1] >= from:
				t.set_key(from + size, t.sample(from + size, rest[prop]))
			for f in t.times.duplicate():
				if f >= from and f < from + size:
					t.remove_key(f)
			if t.is_empty():
				clip.tracks[id].erase(prop)
				if clip.tracks[id].is_empty():
					clip.tracks.erase(id)


## Soco e twerk usam os braços à frente do corpo.
static func _arms_in_front(b: Body) -> void:
	var z := front_z(b)
	for id in z:
		(b.project.pieces[id] as Piece).z = z[id]


## Peças dos braços que precisam passar para a frente: id -> z novo.
static func front_z(b: Body) -> Dictionary:
	var top := -INF
	var out := {}
	for k in ["corpo", "quadril", "tronco"]:
		if b.parts.has(k):
			top = maxf(top, (b.project.pieces[b.parts[k]] as Piece).z)
	if top == -INF:
		return out
	for q in [["be", 1], ["ae", 2], ["bd", 1], ["ad", 2]]:
		if b.parts.has(q[0]) and (b.project.pieces[b.parts[q[0]]] as Piece).z <= top:
			out[b.parts[q[0]]] = int(top) + q[1]
	return out

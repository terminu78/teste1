class_name AutoRig
extends RefCounted
## Montagem e rig automáticos dentro da silhueta base:
##  make     cria as peças recortando a própria silhueta;
##  split    separa uma folha de peças em imagens;
##  classify descobre que parte do corpo é cada imagem;
##  assemble encaixa imagens na silhueta, liga master/slave e põe as âncoras nas juntas.

const GRID := 200          # células no lado maior da base
const MAX_SHEET := 32      # pedaços aceitos numa folha
const STRETCH := 1.25      # quanto a montagem pode esticar um desenho para preencher


# ---------- parte do corpo ----------
static func slot_of(p: Piece) -> String:
	return p.slot if p.slot != "" else guess_slot(p.name)


## Pelo nome, em português ou inglês ("Braço E", "coxa_esq", "arm_left"...).
static func guess_slot(text: String) -> String:
	var s := " " + text.to_lower() + " "
	for q in ["áa", "âa", "ãa", "ée", "êe", "çc", "_ ", "- ", ". "]:
		s = s.replace(q[0], q[1])
	var has := func(list): return list.any(func(w): return s.contains(w))
	if has.call(["cabeca", "head"]): return "cabeca"
	if has.call(["tronco", "torso", "peito", "chest"]): return "tronco"
	if has.call(["quadril", "bacia", "pelvis", "hips"]): return "quadril"
	var side := ""
	if has.call([" e ", " esq", " left", " l "]): side = "e"
	elif has.call([" d ", " dir", " right", " r "]): side = "d"
	if side == "":
		return ""
	if has.call(["antebraco", "forearm", "lower arm"]): return "a" + side
	if has.call(["braco", " arm", "upper arm"]): return "b" + side
	if has.call(["coxa", "thigh", "upper leg"]): return "c" + side
	if has.call(["perna", "canela", "shin", " leg"]): return "p" + side
	return ""


# ---------- medidas da base ----------
class Field:
	var origin: Vector2
	var cell: float
	var w: int
	var h: int
	var dist: PackedFloat32Array  # em unidades da folha: + dentro, - fora
	var owner_of: PackedInt32Array # índice da parte, -1 fora
	var radius := {}               # espessura do osso de cada parte
	var twins := {}                # pernas sobrepostas (perfil): dividem a mesma região

	func index(p: Vector2) -> int:
		var c := (p - origin) / cell
		return int(clampf(c.y, 0, h - 1)) * w + int(clampf(c.x, 0, w - 1))

	func at(p: Vector2) -> float:
		var c := (p - origin) / cell - Vector2(0.5, 0.5)
		var x := clampi(floori(c.x), 0, w - 2)
		var y := clampi(floori(c.y), 0, h - 2)
		var u := clampf(c.x - x, 0.0, 1.0)
		var v := clampf(c.y - y, 0.0, 1.0)
		var i := y * w + x
		var d := lerpf(lerpf(dist[i], dist[i + 1], u), lerpf(dist[i + w], dist[i + w + 1], u), v)
		var out := (c - c.clamp(Vector2.ZERO, Vector2(w - 1, h - 1))).length() * cell
		return d - out


static func measure(b: BaseShape) -> Field:
	var f := Field.new()
	var r := b.rect()
	f.cell = maxf(maxf(r.size.x, r.size.y) / GRID, 0.001)
	var pad := 6
	f.origin = r.position - Vector2.ONE * pad * f.cell
	f.w = ceili(r.size.x / f.cell) + pad * 2
	f.h = ceili(r.size.y / f.cell) + pad * 2
	var m := BaseOps.raster(b.polys, Rect2(f.origin, Vector2(f.w, f.h) * f.cell), Vector2i(f.w, f.h))
	var inn := _distance(m, f.w, f.h, 0)
	var out := _distance(m, f.w, f.h, 255)
	f.dist.resize(m.size())
	for i in m.size():
		f.dist[i] = (inn[i] - 0.5 if m[i] > 0 else 0.5 - out[i]) * f.cell
	_regions(b, f)
	return f


## Distância de cada célula até a mais próxima de valor `to` (duas passadas).
static func _distance(m: PackedByteArray, w: int, h: int, to: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(m.size())
	for i in m.size():
		d[i] = 0.0 if m[i] == to else 1e6
	const S := 1.41421
	for y in h:
		for x in w:
			var i := y * w + x
			var v := d[i]
			if v == 0.0:
				continue
			if x > 0: v = minf(v, d[i - 1] + 1.0)
			if y > 0:
				v = minf(v, d[i - w] + 1.0)
				if x > 0: v = minf(v, d[i - w - 1] + S)
				if x < w - 1: v = minf(v, d[i - w + 1] + S)
			d[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var v := d[i]
			if v == 0.0:
				continue
			if x < w - 1: v = minf(v, d[i + 1] + 1.0)
			if y < h - 1:
				v = minf(v, d[i + w] + 1.0)
				if x < w - 1: v = minf(v, d[i + w + 1] + S)
				if x > 0: v = minf(v, d[i + w - 1] + S)
			d[i] = v
	return d


static func bone(b: BaseShape, slot: String) -> PackedVector2Array:
	var s: Array = BaseShape.SLOTS[slot]
	return PackedVector2Array([b.joint(s[2]), b.joint(s[3])])


## Corta a silhueta em cada junta pela passagem mais estreita e deixa cada parte
## crescer a partir do meio do osso dela até encontrar um corte.
static func _regions(b: BaseShape, f: Field) -> void:
	var keys := BaseShape.SLOTS.keys()
	for k in keys:
		var e := bone(b, k)
		var rs := range(5).map(func(i): return f.at(e[0].lerp(e[1], i / 4.0)))
		rs.sort()
		f.radius[k] = maxf(rs[2], f.cell * 2.0)
	for q in [["ce", "cd"], ["pe", "pd"]]:
		var a := bone(b, q[0])
		var c := bone(b, q[1])
		var gap := ((a[0] + a[1]) * 0.5).distance_to((c[0] + c[1]) * 0.5)
		if gap < (f.radius[q[0]] + f.radius[q[1]]) * 0.8:
			f.twins[q[0]] = q[1]
			f.twins[q[1]] = q[0]
	var wall := PackedByteArray()
	wall.resize(f.w * f.h)
	for k in keys:
		if k == "quadril":
			continue
		var e := bone(b, k)
		var at := e[0]
		if f.twins.has(k): # pernas de perfil: um corte só, entre as duas juntas
			at = (at + bone(b, f.twins[k])[0]) * 0.5
		if f.at(at) <= 0.0:
			continue
		var cut := _narrowest(f, at, (e[1] - e[0]).angle() + PI / 2.0)
		var n := maxi(1, ceili(cut[0].distance_to(cut[1]) / f.cell * 2.0))
		for i in n + 1:
			wall[f.index(cut[0].lerp(cut[1], float(i) / n))] = 1
	f.owner_of.resize(f.w * f.h)
	f.owner_of.fill(-1)
	var queue := PackedInt32Array()
	for k in keys.size():
		var e := bone(b, keys[k])
		for t: float in [0.5, 0.4, 0.6, 0.3, 0.7]:
			var c := f.index(e[0].lerp(e[1], t))
			if f.dist[c] > 0.0 and wall[c] == 0 and f.owner_of[c] < 0:
				f.owner_of[c] = k
				queue.append(c)
	_grow(f, queue, wall)
	wall.fill(0) # os cortes ficam com o vizinho
	queue.clear()
	for i in f.owner_of.size():
		if f.owner_of[i] >= 0:
			queue.append(i)
	_grow(f, queue, wall)


static func _grow(f: Field, queue: PackedInt32Array, wall: PackedByteArray) -> void:
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for s in [1, -1, f.w, -f.w]:
			var n: int = c + s
			if n >= 0 and n < wall.size() and f.owner_of[n] < 0 and f.dist[n] > 0.0 and wall[n] == 0:
				f.owner_of[n] = f.owner_of[c]
				queue.append(n)


## A travessia mais curta da silhueta passando por `at`, perto do ângulo `across`.
static func _narrowest(f: Field, at: Vector2, across: float) -> PackedVector2Array:
	var best := PackedVector2Array([at, at])
	var size := INF
	for i in range(-12, 13):
		var u := Vector2.from_angle(across + deg_to_rad(i * 5.0))
		var a := _edge(f, at, u)
		var c := _edge(f, at, -u)
		if a.distance_to(c) < size - f.cell * 0.5:
			size = a.distance_to(c)
			best = PackedVector2Array([a, c])
	return best


static func _edge(f: Field, at: Vector2, u: Vector2) -> Vector2:
	var p := at
	for i in GRID * 3:
		var d := f.at(p)
		if d <= 0.0:
			break
		p += u * maxf(d * 0.9, f.cell * 0.5)
	return p


# ---------- criar peças da silhueta ----------
## Recorta a silhueta em partes ligadas, com sobra redonda nas juntas para não
## abrir ao dobrar. Peças criadas antes por aqui são atualizadas, com as chaves.
static func make(project: AnimProject, dir_name: String, b: BaseShape, layer_id: String) -> Dictionary:
	var old := {}
	for id in project.piece_order:
		var p: Piece = project.pieces[id]
		if p.auto and p.slot != "":
			old[p.slot] = id
	if project.pieces.size() + BaseShape.SLOTS.size() - old.size() > Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var f := measure(b)
	var r := b.rect()
	var res := clampf(1400.0 / maxf(r.size.x, r.size.y), 0.25, 2.0) # pixels por unidade da folha
	var keys := BaseShape.SLOTS.keys()
	var placed := {}
	for k in keys:
		var tex := _part(b, f, keys, k, res)
		if tex.is_empty():
			continue
		var rel := "images/%s.png" % project.new_id("i")
		if ProjectIO.save_image(dir_name, rel, tex["image"]) != OK:
			return {"error": "Falha ao gravar a imagem"}
		var p: Piece
		if old.has(k):
			p = project.pieces[old[k]]
			p.mesh = null # a malha era da forma antiga
			for c in project.clips:
				(c.tracks.get(p.id, {}) as Dictionary).erase("m")
				KeyOps._prune(c)
		else:
			p = _new_piece(project, k, layer_id)
			p.auto = true
		p.image = rel
		p.size = Vector2(tex["image"].get_size())
		var pivot: Vector2 = (_pivot(b, k) - tex["rect"].position) * res
		placed[k] = {"id": p.id, "pivot": pivot, "xf": Transform2D(0.0, Vector2.ONE / res, 0.0, _pivot(b, k))}
	if placed.is_empty():
		return {"error": "A base está vazia"}
	_link(project, placed)
	return {"id": placed.values()[0]["id"], "count": placed.size()}


static func _pivot(b: BaseShape, slot: String) -> Vector2:
	return b.joint("hips") if slot == "quadril" else b.joint(BaseShape.SLOTS[slot][2])


static func _new_piece(project: AnimProject, slot: String, layer_id: String) -> Piece:
	var p := Piece.new()
	p.id = project.new_id("p")
	p.name = BaseShape.SLOTS[slot][0]
	p.slot = slot
	p.layer_id = layer_id
	project.add_piece(p)
	return p


## Juntas que a parte compartilha: a própria e as dos filhos.
static func _discs(slot: String) -> Array:
	var out := [] if slot == "quadril" else [BaseShape.SLOTS[slot][2]]
	for k in BaseShape.SLOTS:
		if BaseShape.SLOTS[k][1] == slot:
			out.append(BaseShape.SLOTS[k][2])
	return out


static func _part(b: BaseShape, f: Field, keys: Array, slot: String, res: float) -> Dictionary:
	var me := keys.find(slot)
	var twin := keys.find(f.twins.get(slot, ""))
	var lo := Vector2i(f.w, f.h)
	var hi := Vector2i(-1, -1)
	var m := PackedByteArray()
	m.resize(f.w * f.h)
	for y in f.h:
		for x in f.w:
			var i := y * f.w + x
			var o := f.owner_of[i]
			if o >= 0 and (o == me or o == twin):
				for n in [i, i - 1, i + 1, i - f.w, i + f.w]: # uma célula de sobra: sem fresta
					m[n] = 255
				lo = lo.min(Vector2i(x, y))
				hi = hi.max(Vector2i(x, y))
	if hi.x < 0:
		return {}
	var area := Rect2(f.origin + Vector2(lo) * f.cell, Vector2(hi - lo + Vector2i.ONE) * f.cell)
	var discs: Array[PackedVector2Array] = []
	for j in _discs(slot):
		var c := b.joint(j)
		var rad := minf(f.at(c), f.radius[slot] * 1.2)
		if rad > f.cell:
			discs.append(BaseOps.circle(c, rad))
			area = area.merge(Rect2(c - Vector2.ONE * rad, Vector2.ONE * rad * 2.0))
	area = area.grow(f.cell * 1.5)
	var size := Vector2i((area.size * res).ceil())
	area.size = Vector2(size) / res
	# região: célula -> pixel, com borda suave
	var small := Image.create_from_data(f.w, f.h, false, Image.FORMAT_L8, m)
	var c0 := ((area.position - f.origin) / f.cell).floor()
	var c1 := ((area.end - f.origin) / f.cell).ceil()
	var part := small.get_region(Rect2i(Vector2i(c0), Vector2i(c1 - c0)))
	var up := f.cell * res
	part.resize(maxi(1, roundi(part.get_width() * up)), maxi(1, roundi(part.get_height() * up)), Image.INTERPOLATE_BILINEAR)
	part = part.get_region(Rect2i(Vector2i(((area.position - f.origin - c0 * f.cell) * res).round()), size))
	var shape := _smooth(b.polys, area, size)
	var joint := _smooth(discs, area, size) if not discs.is_empty() else PackedByteArray()
	var region := part.get_data()
	var out := PackedByteArray()
	out.resize(size.x * size.y * 4)
	var cr := b.color.r8
	var cg := b.color.g8
	var cb := b.color.b8
	for i in shape.size():
		var a := shape[i]
		if a > 0:
			var g := clampi((region[i] - 96) * 4, 0, 255)
			if not joint.is_empty():
				g = maxi(g, joint[i])
			a = mini(a, g)
		var o := i * 4
		out[o] = cr
		out[o + 1] = cg
		out[o + 2] = cb
		out[o + 3] = a
	return {"image": Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, out), "rect": area}


## Preenchimento com borda suave: o dobro do tamanho, reduzido.
static func _smooth(polys: Array[PackedVector2Array], area: Rect2, size: Vector2i) -> PackedByteArray:
	var img := Image.create_from_data(size.x * 2, size.y * 2, false, Image.FORMAT_L8, BaseOps.raster(polys, area, size * 2))
	img.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	return img.get_data()


# ---------- ligar ----------
## placed: parte -> {id, pivot (pixels da imagem), xf (transformação na folha)}.
## Põe cada peça no lugar e a prende à parte de cima mais próxima que exista.
static func _link(project: AnimProject, placed: Dictionary) -> void:
	var before := {}
	for k in placed:
		var p: Piece = project.pieces[placed[k]["id"]]
		before[k] = [p.pos, p.scl]
		p.parent_id = "" # solta tudo antes: a ordem antiga poderia formar um ciclo
	for k in BaseShape.SLOTS: # masters primeiro
		if not placed.has(k):
			continue
		var p: Piece = project.pieces[placed[k]["id"]]
		var up: String = BaseShape.SLOTS[k][1]
		while up != "" and not placed.has(up):
			up = BaseShape.SLOTS[up][1]
		p.inherit_rotation = true
		p.z = BaseShape.SLOTS[k][4]
		p.pivot = placed[k]["pivot"]
		p.slot = k
		var xf: Transform2D = placed[k]["xf"]
		var pose := {}
		if up != "":
			var master: String = placed[up]["id"]
			if project.set_master(p.id, master):
				pose[master] = placed[up]["xf"]
		var l := PieceOps._local(pose, p, xf)
		p.pos = l["pos"]
		p.rot = l["r"]
		p.scl = l["scl"]
		_shift_keys(project, p, before[k][0], before[k][1])


## As chaves acompanham o novo repouso; os giros ficam como estavam.
static func _shift_keys(project: AnimProject, p: Piece, pos: Vector2, scl: Vector2) -> void:
	for c in project.clips:
		var tr: Dictionary = c.tracks.get(p.id, {})
		for prop in tr:
			var add := 0.0
			var mul := 1.0
			match prop:
				"x": add = p.pos.x - pos.x
				"y": add = p.pos.y - pos.y
				"sx": mul = p.scl.x / scl.x if scl.x != 0.0 else 1.0
				"sy": mul = p.scl.y / scl.y if scl.y != 0.0 else 1.0
				_: continue
			var t: Track = tr[prop]
			for i in t.values.size():
				t.values[i] = clampf(t.values[i] * mul + add, -Limits.MAX_COORD, Limits.MAX_COORD)


# ---------- folha de peças ----------
## Separa os desenhos soltos. Retorna [{image, rect}] da esquerda para a direita, de cima para baixo.
static func split(src: Image) -> Array:
	var img := BaseOps.prepare(src)
	var out := []
	for poly in BaseOps.outline(img):
		if out.size() >= MAX_SHEET:
			break
		var r := Rect2(poly[0], Vector2.ZERO)
		for v in poly:
			r = r.expand(v)
		var box := Rect2i(r.grow(2.0)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var part := img.get_region(box)
		# só este desenho: um vizinho pode invadir o retângulo
		var one: Array[PackedVector2Array] = [Geometry2D.offset_polygon(poly, 2.0)[0]]
		var m := BaseOps.raster(one, Rect2(box), box.size)
		var mask := Image.create_from_data(box.size.x, box.size.y, false, Image.FORMAT_L8, m)
		mask.convert(Image.FORMAT_LA8)
		var md := mask.get_data()
		for i in m.size():
			md[i * 2 + 1] = m[i]
		mask = Image.create_from_data(box.size.x, box.size.y, false, Image.FORMAT_LA8, md)
		mask.convert(Image.FORMAT_RGBA8)
		var clean := Image.create_empty(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
		clean.blit_rect_mask(part, mask, Rect2i(Vector2i.ZERO, box.size), Vector2i.ZERO)
		out.append({"image": clean, "rect": box})
	out.sort_custom(func(a, c): return a["rect"].position.y * 0.25 + a["rect"].position.x < c["rect"].position.y * 0.25 + c["rect"].position.x)
	return out


## Pontos de amostra de uma imagem, em pixels dela.
class Shape:
	var inside := PackedVector2Array() # um ponto representa `each` pixels²
	var each := 1.0
	var edge := PackedVector2Array()   # contorno, a cada `gap` pixels
	var gap := 1.0
	var axis := 0.0                    # direção do comprimento
	var length := 1.0
	var width := 1.0
	var center := Vector2.ZERO

	func area() -> float:
		return inside.size() * each


static func shape_of(img: Image) -> Shape:
	var s := Shape.new()
	var polys := BaseOps.outline(img)
	if polys.is_empty():
		return null
	var r := Rect2(polys[0][0], Vector2.ZERO)
	var total := 0.0
	for p in polys:
		for i in p.size():
			r = r.expand(p[i])
			total += p[i].distance_to(p[i - 1])
	var step := maxf(sqrt(r.size.x * r.size.y / 220.0), 0.5)
	s.each = step * step
	var n := Vector2i((r.size / step).ceil()).max(Vector2i.ONE)
	var m := BaseOps.raster(polys, Rect2(r.position, Vector2(n) * step), n)
	for y in n.y:
		for x in n.x:
			if m[y * n.x + x] > 0:
				s.inside.append(r.position + Vector2(x + 0.5, y + 0.5) * step)
	if s.inside.is_empty():
		return null
	s.gap = maxf(total / 70.0, 0.5)
	var left := 0.0
	for p in polys:
		for i in p.size():
			var a := p[i - 1]
			var d := a.distance_to(p[i])
			while left < d:
				s.edge.append(a.lerp(p[i], left / d))
				left += s.gap
			left -= d
	for v in s.inside:
		s.center += v
	s.center /= s.inside.size()
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for v in s.inside:
		var d := v - s.center
		xx += d.x * d.x
		yy += d.y * d.y
		xy += d.x * d.y
	s.axis = 0.5 * atan2(2.0 * xy, xx - yy)
	var u := Vector2.from_angle(s.axis)
	var lo := Vector2(INF, INF)
	var hi := -lo
	for v in s.edge:
		var q := Vector2(v.dot(u), v.dot(u.orthogonal()))
		lo = lo.min(q)
		hi = hi.max(q)
	s.length = maxf(hi.x - lo.x, 1.0)
	s.width = maxf(hi.y - lo.y, 1.0)
	return s


## Parte do corpo de cada desenho, na ordem da folha ("" = não reconhecido).
## Os 8 mais compridos são braços (os 4 menores) e pernas; os outros três são
## comparados com o tamanho que cabeça, tronco e quadril têm na base.
static func classify(shapes: Array, f: Field) -> Array:
	var out := []
	out.resize(shapes.size())
	out.fill("")
	if shapes.size() != 11 or shapes.has(null):
		return out
	var ids := range(11)
	ids.sort_custom(func(a, c): return shapes[a].length / shapes[a].width > shapes[c].length / shapes[c].width)
	var limbs := ids.slice(0, 8)
	limbs.sort_custom(func(a, c): return shapes[a].area() < shapes[c].area())
	for group in [[limbs.slice(0, 4), "b", "a"], [limbs.slice(4, 8), "c", "p"]]:
		var g: Array = group[0]
		g.sort_custom(func(a, c): return shapes[a].area() > shapes[c].area())
		var up := g.slice(0, 2)
		var low := g.slice(2, 4)
		if shapes[g[1]].area() < shapes[g[2]].area() * 1.08: # iguais: vale a ordem da folha
			g.sort()
			up = [g[0], g[2]]
			low = [g[1], g[3]]
		up.sort()
		low.sort()
		out[up[0]] = group[1] + "e"
		out[up[1]] = group[1] + "d"
		out[low[0]] = group[2] + "e"
		out[low[1]] = group[2] + "d"
	var size := {}
	var keys := BaseShape.SLOTS.keys()
	for o in f.owner_of:
		if o >= 0:
			size[keys[o]] = size.get(keys[o], 0) + 1
	var rest := ids.slice(8, 11)
	var best := INF
	for q in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]:
		var logs := []
		for i in 3:
			logs.append(log(shapes[rest[q[i]]].area() / maxf(size.get(["cabeca", "tronco", "quadril"][i], 1), 1.0)))
		var cost: float = logs.max() - logs.min() # mesma proporção nas três = combinação certa
		if cost < best:
			best = cost
			for i in 3:
				out[rest[q[i]]] = ["cabeca", "tronco", "quadril"][i]
	return out


# ---------- montar ----------
## parts: parte -> {id, image}. `same_scale`: todas vieram da mesma folha.
## Cada peça procura a posição, o giro e o tamanho que cobrem o que ainda está
## vazio na silhueta, sem sair dela.
static func assemble(project: AnimProject, dir_name: String, b: BaseShape, parts: Dictionary, same_scale: bool, stretch := true) -> Dictionary:
	var f := measure(b)
	var shapes := {}
	for k in parts:
		var s := shape_of(parts[k]["image"])
		if s != null:
			shapes[k] = s
	if shapes.is_empty():
		return {"error": "Nenhuma peça reconhecida. Escolha a parte do corpo de cada uma."}
	var fits := {}
	for k in shapes:
		fits[k] = _start(b, f, k, shapes[k])
	var cover := PackedInt32Array()
	cover.resize(f.owner_of.size())
	var keys := BaseShape.SLOTS.keys()
	for k in fits:
		_search(f, keys, k, shapes[k], fits[k], cover, true, 0.0, false)
	var s0 := 0.0
	if same_scale:
		var all := fits.values().map(func(q): return q[2])
		all.sort()
		s0 = all[all.size() / 2]
		for k in fits:
			fits[k][2] = clampf(fits[k][2], s0 * 0.85, s0 * 1.15)
	for k in fits:
		_stamp(f, shapes[k], fits[k], cover, 1)
	for turn in 3:
		for k in fits:
			_stamp(f, shapes[k], fits[k], cover, -1)
			if turn == 0:
				_search_wide(f, keys, k, shapes[k], fits[k], cover, s0, false)
			else:
				_search(f, keys, k, shapes[k], fits[k], cover, false, s0, stretch)
			_stamp(f, shapes[k], fits[k], cover, 1)
	var joints := _joints_from_overlap(shapes, fits)
	var placed := {}
	for k in fits:
		var q: Array = fits[k]
		var p: Piece = project.pieces[parts[k]["id"]]
		var img: Image = parts[k]["image"]
		var center: Vector2 = shapes[k].center
		var changed := false
		if absf(q[3] - 1.0) > 0.01 and p.mesh == null: # esticada: o desenho é regravado
			img = img.duplicate()
			var n := Vector2(img.get_size()) * _aspect(q[3])
			center = center * _aspect(q[3])
			img.resize(maxi(1, roundi(n.x)), maxi(1, roundi(n.y)), Image.INTERPOLATE_LANCZOS)
			changed = true
		var xf := Transform2D(q[1], Vector2(q[2], q[2]), 0.0, q[0]) * Transform2D(0.0, -center)
		var over := 0.0
		for v in shapes[k].edge:
			over = maxf(over, -f.at(_place(shapes[k], q) * v))
		if over > 0.7 and over < _max_trim(f): # sobra pequena: apara na linha da base
			img = _trim(img, b, xf)
			changed = true
		if changed:
			var rel := "images/%s.png" % project.new_id("i") # arquivo novo: o desfazer usa o antigo
			if ProjectIO.save_image(dir_name, rel, img) != OK:
				return {"error": "Falha ao gravar a imagem"}
			p.image = rel
			p.size = Vector2(img.get_size())
		var at: Vector2 = joints.get(k, _pivot(b, k))
		var pivot := (xf.affine_inverse() * at).clamp(Vector2.ZERO, Vector2(img.get_size()))
		xf.origin = xf * pivot
		placed[k] = {"id": p.id, "pivot": pivot, "xf": xf}
	_link(project, placed)
	var rep := report(f, cover)
	rep["id"] = placed.values()[0]["id"]
	rep["count"] = placed.size()
	return rep


## Maior sobra que a montagem apara sozinha; acima disso o desenho fica inteiro.
static func _max_trim(f: Field) -> float:
	return f.cell * GRID * 0.03


static func _trim(src: Image, b: BaseShape, xf: Transform2D) -> Image:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var inv := xf.affine_inverse()
	var local: Array[PackedVector2Array] = []
	for p in b.polys:
		local.append(inv * p)
	var m := _smooth(local, Rect2(Vector2.ZERO, Vector2(img.get_size())), img.get_size())
	var d := img.get_data()
	for i in m.size():
		if m[i] < 255 and d[i * 4 + 3] > m[i]:
			d[i * 4 + 3] = m[i]
	return Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)


## Onde duas peças ligadas se sobrepõem é onde elas dobram melhor: a âncora vai
## para o meio dessa área. Sem sobreposição, fica a junta da base.
static func _joints_from_overlap(shapes: Dictionary, fits: Dictionary) -> Dictionary:
	var out := {}
	for k in fits:
		var up: String = BaseShape.SLOTS[k][1]
		if up == "" or not fits.has(up):
			continue
		var master := _place(shapes[up], fits[up]) * (shapes[up] as Shape).edge
		var xf := _place(shapes[k], fits[k])
		var sum := Vector2.ZERO
		var n := 0
		for v in shapes[k].inside:
			if Geometry2D.is_point_in_polygon(xf * v, master):
				sum += xf * v
				n += 1
		if n >= 4:
			out[k] = sum / n
	return out


## Pixels do desenho -> folha.
static func _place(s: Shape, q: Array) -> Transform2D:
	var asp := _aspect(q[3])
	return Transform2D(q[1], Vector2(q[2], q[2]), 0.0, q[0]) * Transform2D(0.0, asp, 0.0, -s.center * asp)


## fit = [centro na folha, giro, tamanho, esticada]
static func _aspect(a: float) -> Vector2:
	return Vector2(1.0 / sqrt(a), sqrt(a))


static func _start(b: BaseShape, f: Field, slot: String, s: Shape) -> Array:
	var e := bone(b, slot)
	var dir := (e[1] - e[0]).angle()
	var rot := 0.0
	var size := 1.0
	if slot in ["cabeca", "tronco", "quadril"]: # desenhadas em pé
		var n := 0
		var me := BaseShape.SLOTS.keys().find(slot)
		var c := Vector2.ZERO
		for i in f.owner_of.size():
			if f.owner_of[i] == me:
				n += 1
				c += Vector2(i % f.w, i / f.w)
		size = sqrt(maxf(n, 1.0) * f.cell * f.cell / s.area())
		if n > 0:
			return [f.origin + (c / n + Vector2.ONE * 0.5) * f.cell, 0.0, size, 1.0]
	else:
		rot = wrapf(dir - s.axis, -PI / 2.0, PI / 2.0) # o menor giro que alinha
		if absf(rot) > PI / 4.0: # desenhada em outra direção: a ponta de cima é a junta
			var down := s.axis if s.axis > 0.0 else s.axis + PI
			rot = wrapf(dir - down, -PI, PI)
		size = minf(f.radius[slot] * 2.0 / s.width, (e[0].distance_to(e[1]) + f.radius[slot] * 2.0) * 1.5 / s.length)
	return [(e[0] + e[1]) * 0.5, rot, size, 1.0]


static func _score(f: Field, me: int, twin: int, s: Shape, q: Array, cover: PackedInt32Array, first: bool, home: Array, s0: float) -> float:
	var xf := _place(s, q)
	var each: float = s.each * q[2] * q[2]
	var sum := 0.0
	var o := xf.origin - f.origin
	var cx := xf.x
	var cy := xf.y
	for v in s.inside:
		var p: Vector2 = (o + cx * v.x + cy * v.y) / f.cell
		var x := int(p.x)
		var y := int(p.y)
		if p.x < 0.0 or p.y < 0.0 or x >= f.w or y >= f.h:
			continue
		var i := y * f.w + x
		var own := f.owner_of[i]
		if own < 0:
			continue
		if first:
			sum += 1.0 if own == me else (0.6 if own == twin else -0.15)
		elif cover[i] == 0:
			sum += 1.0 if own == me or own == twin else 0.75
	var out := 0.0
	for v in s.edge:
		var d := f.at(xf * v)
		if d < 0.0:
			out -= d
	var total: float = s.area() * q[2] * q[2]
	var far: float = q[0].distance_to(home[0]) / (s.length * q[2])
	var turn: float = wrapf(q[1] - home[1], -PI, PI)
	var loss := total * (0.12 * far * far + 0.8 * turn * turn + 0.6 * pow(log(q[3]), 2.0))
	if s0 > 0.0:
		loss += total * 1.5 * pow(log(q[2] / s0), 2.0)
	return sum * each - out * s.gap * q[2] * 5.0 - loss


## Tenta também a partir de pontos em volta, para não parar no primeiro encaixe razoável.
static func _search_wide(f: Field, keys: Array, slot: String, s: Shape, q: Array, cover: PackedInt32Array, s0: float, stretch: bool) -> void:
	var from := q.duplicate()
	var best := -INF
	var d: float = s.width * q[2] * 0.15
	for t: Vector2 in [Vector2.ZERO, Vector2(d, 0), Vector2(-d, 0), Vector2(0, d), Vector2(0, -d)]:
		var c := from.duplicate()
		c[0] += t
		var v := _search(f, keys, slot, s, c, cover, false, s0, stretch)
		if v > best + 0.0001:
			best = v
			for i in 4: q[i] = c[i]


static func _search(f: Field, keys: Array, slot: String, s: Shape, q: Array, cover: PackedInt32Array, first: bool, s0: float, stretch: bool) -> float:
	var me := keys.find(slot)
	var twin := keys.find(f.twins.get(slot, ""))
	var home := q.duplicate()
	var best := _score(f, me, twin, s, q, cover, first, home, s0)
	var size0: float = q[2]
	for step: float in ([0.1, 0.05, 0.025] if first else [0.04, 0.02, 0.01, 0.005]):
		for again in 4:
			var moved := false
			var d: float = s.length * q[2] * step
			var u := Vector2.from_angle(q[1])
			for t in [[u * d, 0.0, 1.0, 1.0], [u * -d, 0.0, 1.0, 1.0], [u.orthogonal() * d, 0.0, 1.0, 1.0], [u.orthogonal() * -d, 0.0, 1.0, 1.0],
					[Vector2.ZERO, step, 1.0, 1.0], [Vector2.ZERO, -step, 1.0, 1.0], [Vector2.ZERO, 0.0, 1.0 + step, 1.0], [Vector2.ZERO, 0.0, 1.0 / (1.0 + step), 1.0],
					[Vector2.ZERO, 0.0, 1.0, 1.0 + step], [Vector2.ZERO, 0.0, 1.0, 1.0 / (1.0 + step)]]:
				if t[3] != 1.0 and not stretch:
					continue
				var c := [q[0] + t[0], q[1] + t[1], q[2] * t[2], clampf(q[3] * t[3], 1.0 / STRETCH, STRETCH)]
				if c[2] < size0 * 0.5 or c[2] > size0 * 2.0:
					continue
				var v := _score(f, me, twin, s, c, cover, first, home, s0)
				if v > best + 0.0001:
					best = v
					for i in 4: q[i] = c[i]
					moved = true
			if not moved:
				break
	return best


## Soma (+1) ou tira (-1) a peça do mapa do que já está coberto.
static func _stamp(f: Field, s: Shape, q: Array, cover: PackedInt32Array, by: int) -> void:
	var xf := _place(s, q)
	var poly := xf * s.edge
	var one: Array[PackedVector2Array] = [poly]
	var r := Rect2(poly[0], Vector2.ZERO)
	for v in poly:
		r = r.expand(v)
	var a := Vector2i(((r.position - f.origin) / f.cell).floor()).clamp(Vector2i.ZERO, Vector2i(f.w - 1, f.h - 1))
	var z := Vector2i(((r.end - f.origin) / f.cell).ceil()).clamp(a + Vector2i.ONE, Vector2i(f.w, f.h))
	var n := z - a
	var m := BaseOps.raster(one, Rect2(f.origin + Vector2(a) * f.cell, Vector2(n) * f.cell), n)
	for y in n.y:
		for x in n.x:
			if m[y * n.x + x] > 0:
				cover[(y + a.y) * f.w + x + a.x] += by


## Quanto das peças ficou dentro e quanto da silhueta foi preenchida (0 a 1).
static func report(f: Field, cover: PackedInt32Array) -> Dictionary:
	var inn := 0
	var out := 0
	var total := 0
	for i in cover.size():
		if f.owner_of[i] >= 0:
			total += 1
			if cover[i] > 0: inn += 1
		elif cover[i] > 0:
			out += 1
	return {"inside": float(inn) / maxi(inn + out, 1), "filled": float(inn) / maxi(total, 1)}

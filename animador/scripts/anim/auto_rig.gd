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


## Muda o que a peça é. Se outra já era essa parte, as duas trocam.
static func set_slot(project: AnimProject, id: String, slot: String) -> void:
	var p: Piece = project.pieces[id]
	var was := slot_of(p)
	for other in AnimApply.family(project, id):
		var q: Piece = project.pieces[other]
		if other != id and slot != "" and slot_of(q) == slot:
			q.slot = was
			if was == "" and guess_slot(q.name) == slot: # sem isto o nome a devolveria ao mesmo lugar
				q.name = "Peça"
	p.slot = slot


## Pelo nome, em português ou inglês ("Braço E", "coxa_esq", "arm_left"...).
static func guess_slot(text: String) -> String:
	var s := _plain(text)
	var has := func(list): return list.any(func(w): return s.contains(w))
	if has.call(["cabeca", "head"]): return "cabeca"
	if has.call(["tronco", "torso", "peito", "chest"]): return "tronco"
	if has.call(["quadril", "bacia", "pelvis", "hips"]): return "quadril"
	if has.call([" corpo ", " body ", " corpo inteiro "]): return "corpo"
	var side := _side(s)
	if side == "":
		return ""
	if has.call(["antebraco", "forearm", "lower arm"]): return "a" + side
	if has.call([" mao ", " hand "]): return "h" + side
	if has.call([" pe ", " foot "]): return "f" + side
	if has.call(["braco", " arm", "upper arm"]): return "b" + side
	if has.call(["coxa", "thigh", "upper leg"]): return "c" + side
	if has.call(["perna", "canela", "shin", " leg"]): return "p" + side
	return ""


static func _plain(text: String) -> String:
	var s := " " + text.to_lower() + " "
	for q in ["áa", "âa", "ãa", "ée", "êe", "çc", "_ ", "- ", ". "]:
		s = s.replace(q[0], q[1])
	return s


static func _side(s: String) -> String:
	var has := func(list): return list.any(func(w): return s.contains(w))
	if has.call([" e ", " esq", " left", " l "]): return "e"
	if has.call([" d ", " dir", " right", " r "]): return "d"
	return ""


## Que peça é cada parte do corpo, entre as `ids`: {parte: id}. Roupas de membro
## (manga, meia, bota) só valem como parte se não houver outra peça para ela.
static func parts_of(project: AnimProject, ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		var k := slot_of(project.pieces[id])
		if k != "":
			out[k] = id
	for id in ids:
		var p: Piece = project.pieces[id]
		var s := _plain(p.name)
		var side := _side(s)
		if p.slot != "" or side == "" or guess_slot(p.name) != "":
			continue
		var k := ""
		if s.contains("manga") or s.contains("sleeve"): k = "a" + side
		elif ["meia", "bota", "sock", "boot"].any(func(w): return s.contains(w)): k = "p" + side
		if k != "" and not out.has(k):
			out[k] = id
	return out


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


## Corta uma imagem nas juntas: cada parte vira uma peça com o desenho dela, já ligada.
## `b` está nas coordenadas da imagem; `world` leva da imagem para a folha.
static func cut_out(project: AnimProject, dir_name: String, b: BaseShape, img: Image, world: Transform2D, layer_id: String, joined: Array = []) -> Dictionary:
	if project.pieces.size() + BaseShape.SLOTS.size() > Limits.MAX_PIECES:
		return {"error": "Limite de peças atingido"}
	var f := measure(b)
	var keys := BaseShape.SLOTS.keys()
	if not joined.is_empty(): # partes que não dá para soltar ficam com quem as segura
		var to := range(keys.size())
		for i in keys.size():
			while joined.has(keys[to[i]]):
				to[i] = keys.find(BaseShape.SLOTS[keys[to[i]]][1])
		for i in f.owner_of.size():
			if f.owner_of[i] >= 0:
				f.owner_of[i] = to[f.owner_of[i]]
	var made := {}
	for k in keys:
		if joined.has(k):
			continue
		var tex := _part(b, f, keys, k, 1.0, img)
		if tex.is_empty() or not (tex["image"] as Image).get_used_rect().has_area():
			continue
		made[k] = [tex, "images/%s.png" % project.new_id("i")]
		if ProjectIO.save_image(dir_name, made[k][1], tex["image"]) != OK:
			return {"error": "Falha ao gravar a imagem"}
	if made.size() < 3:
		return {"error": "Não reconheci um corpo nesta imagem. Ajuste as juntas na aba Base."}
	var placed := {}
	for k in made:
		var p := _new_piece(project, k, layer_id)
		p.image = made[k][1]
		p.size = Vector2(made[k][0]["image"].get_size())
		var at := _pivot(b, k)
		placed[k] = {"id": p.id, "pivot": at - made[k][0]["rect"].position, "xf": world * Transform2D(0.0, at)}
	_link(project, placed)
	return {"id": placed.values()[0]["id"], "count": placed.size()}


static func _pivot(b: BaseShape, slot: String, zone: Array = []) -> Vector2:
	if slot in ["quadril", "corpo"] or (slot == "tronco" and zone.has("quadril")):
		return b.joint("hips")
	return _span(b, slot, zone if not zone.is_empty() else [slot], {})[0]


## Osso da peça na base, conforme as regiões que ela ocupa.
static func _span(b: BaseShape, slot: String, zone: Array, has: Dictionary) -> PackedVector2Array:
	var e := PackedVector2Array([b.joint(BaseShape.part(zone[0])[2]), b.joint(BaseShape.part(zone[-1])[3])])
	var cut: float = {"h": 0.7, "f": 0.8}.get(slot[0], 0.0) if BaseShape.EXTRA.has(slot) and slot != "corpo" else 0.0
	if cut > 0.0:
		e[0] = e[0].lerp(e[1], cut)
	elif slot[0] in ["a", "b"] and has.has("h" + slot[1]) and zone[-1][0] == "a": # a mão ocupa a ponta
		var el := b.joint(BaseShape.part(zone[-1])[2])
		e[1] = el.lerp(e[1], 0.7)
	elif slot[0] in ["c", "p"] and has.has("f" + slot[1]) and zone[-1][0] == "p":
		var kn := b.joint(BaseShape.part(zone[-1])[2])
		e[1] = kn.lerp(e[1], 0.8)
	return e


## Regiões que cada peça ocupa. Se uma parte não existe, a vizinha pode ser a
## peça inteira (braço sem antebraço separado): vale se o formato combina ou se
## a folha está completa (`whole`).
static func _zones(f: Field, shapes: Dictionary, whole: bool) -> Dictionary:
	var out := {}
	for k in shapes:
		out[k] = {"h": ["a" + k[1]], "f": ["p" + k[1]]}.get(k[0], [k]) if BaseShape.EXTRA.has(k) and k != "corpo" else [k]
	if out.has("corpo"):
		out["corpo"] = ["quadril", "tronco", "cabeca"].filter(func(k): return not out.has(k))
		if out["corpo"].is_empty():
			out["corpo"] = ["quadril", "tronco"]
	for q in [["be", "ae"], ["bd", "ad"], ["ce", "pe"], ["cd", "pd"], ["quadril", "tronco"]]:
		if out.has(q[0]) == out.has(q[1]) or (q[0] == "quadril" and out.has("corpo")):
			continue
		var k: String = q[0] if out.has(q[0]) else q[1]
		var s: Shape = shapes[k]
		var one := _extent(f, [k])
		var both := _extent(f, q)
		var shape := log(s.length / s.width)
		if whole or absf(shape - log(both[1])) < absf(shape - log(one[1])):
			out[k] = q
	return out


## [área, comprimento / largura] das regiões juntas.
static func _extent(f: Field, zone: Array) -> Array:
	var on := _mine(f, zone)
	var n := 0
	var c := Vector2.ZERO
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for i in f.owner_of.size():
		if f.owner_of[i] >= 0 and on[f.owner_of[i]] > 0.0:
			var x := i % f.w
			var y := i / f.w
			n += 1
			c += Vector2(x, y)
			xx += x * x
			yy += y * y
			xy += x * y
	if n < 2:
		return [f.cell * f.cell, 1.0]
	c /= n
	xx = xx / n - c.x * c.x
	yy = yy / n - c.y * c.y
	xy = xy / n - c.x * c.y
	var m := (xx + yy) * 0.5
	var d := sqrt(pow((xx - yy) * 0.5, 2.0) + xy * xy)
	return [n * f.cell * f.cell, sqrt((m + d) / maxf(m - d, 0.05))]


## Peso de cada região para uma peça: 1 = dela, 0,6 = perna gêmea, 0 = de outra.
static func _mine(f: Field, zone: Array) -> PackedFloat32Array:
	var keys := BaseShape.SLOTS.keys()
	var out := PackedFloat32Array()
	out.resize(keys.size())
	for k in zone:
		if f.twins.has(k):
			out[keys.find(f.twins[k])] = maxf(out[keys.find(f.twins[k])], 0.6)
	for k in zone:
		out[keys.find(k)] = 1.0
	return out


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


## Com `skin` (imagem nas mesmas coordenadas da base), a peça sai com o desenho dela.
static func _part(b: BaseShape, f: Field, keys: Array, slot: String, res: float, skin: Image = null) -> Dictionary:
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
	if skin != null:
		area.position = area.position.floor() # ponto por ponto com a imagem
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
	var own := PackedByteArray()
	if skin != null:
		var cut := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		cut.blit_rect(skin, Rect2i(Vector2i(area.position), size), Vector2i.ZERO) # fora da imagem fica vazio
		if area.position.x < 0.0 or area.position.y < 0.0:
			var skip := Vector2i(-area.position.min(Vector2.ZERO))
			cut.fill(Color(0, 0, 0, 0))
			cut.blit_rect(skin, Rect2i(Vector2i(area.position) + skip, size - skip), skip)
		own = cut.get_data()
	for i in shape.size():
		var a := shape[i] if own.is_empty() else own[i * 4 + 3]
		if a > 0:
			var g := clampi((region[i] - 96) * 4, 0, 255)
			if not joint.is_empty():
				g = maxi(g, joint[i])
			a = mini(a, g)
		var o := i * 4
		if own.is_empty():
			out[o] = cr
			out[o + 1] = cg
			out[o + 2] = cb
		else:
			out[o] = own[o]
			out[o + 1] = own[o + 1]
			out[o + 2] = own[o + 2]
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
static func _up(k: String, has: Dictionary) -> String:
	var up: String = BaseShape.part(k)[1]
	while up != "" and not has.has(up):
		up = BaseShape.part(up)[1]
	if up == "": # sem quadril, as pernas vão para o tronco ou para o corpo inteiro
		for c in ["corpo", "quadril", "tronco", "cabeca"]:
			if has.has(c):
				return c if c != k else ""
	return up


static func _link(project: AnimProject, placed: Dictionary) -> void:
	var before := {}
	for k in placed:
		var p: Piece = project.pieces[placed[k]["id"]]
		before[k] = [p.pos, p.scl]
		p.parent_id = "" # solta tudo antes: a ordem antiga poderia formar um ciclo
	for k in BaseShape.all_parts(): # masters primeiro
		if not placed.has(k):
			continue
		var p: Piece = project.pieces[placed[k]["id"]]
		var up := _up(k, placed)
		p.inherit_rotation = true
		p.z = BaseShape.part(k)[4]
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
		if up == "" and project.base != null and project.base.view != "":
			p.view = project.base.view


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


## Parte do corpo de cada desenho, na ordem da folha ("" = não é parte do corpo
## ou não reconhecido). Personagens têm quantidades diferentes de peças: testa
## as divisões possíveis (braço e perna em 1 ou 2 partes, com ou sem mão e pé,
## corpo inteiro ou separado) e fica com a que melhor combina com a base.
## Pista principal: membros vêm em pares parecidos; cabeça, tronco e quadril são únicos.
static func classify(shapes: Array, b: BaseShape, f: Field) -> Array:
	const EXTRA_COST := 0.35 # desenho que sobra: cabelo, saia, acessório
	var out := []
	out.resize(shapes.size())
	out.fill("")
	var ids := range(shapes.size()).filter(func(i): return shapes[i] != null)
	if ids.size() < 5: # nem corpo e quatro membros
		return out
	var pairs := _pairs(shapes, ids)
	var core_size := {}
	for z in [["cabeca"], ["tronco"], ["quadril"], ["quadril", "tronco"], ["quadril", "tronco", "cabeca"]]:
		core_size["+".join(z)] = _box(f, z)
	var best := INF
	for core in [["cabeca", "tronco", "quadril"], ["cabeca", "quadril+tronco"], ["quadril+tronco+cabeca"]]:
		for arm in 4:
			for leg in 4:
				var limbs := _limb(b, f, ["b", "a", "h"], arm, 0.7) + _limb(b, f, ["c", "p", "f"], leg, 0.85)
				var spare: int = ids.size() - limbs.size() * 2 - core.size()
				if spare < 0 or pairs.size() < limbs.size():
					continue
				var two := pairs.slice(0, limbs.size())
				var one := ids.duplicate()
				var total := spare * EXTRA_COST
				for q in two:
					total += q[0]
					one.erase(q[1])
					one.erase(q[2])
				var want: Array = core.map(func(z): return [{"quadril+tronco": "tronco", "quadril+tronco+cabeca": "corpo"}.get(z, z), core_size[z]])
				var fit := _match(limbs, two.map(func(q): return (_size(shapes[q[1]]) + _size(shapes[q[2]])) * 0.5),
					want, one.map(func(i): return _upright(shapes[i])))
				if total + fit[0] < best:
					best = total + fit[0]
					out.fill("")
					for j in limbs.size():
						var q: Array = two[fit[1][j]]
						out[mini(q[1], q[2])] = limbs[j][0] + "e"
						out[maxi(q[1], q[2])] = limbs[j][0] + "d"
					for j in want.size():
						out[one[fit[2][j]]] = want[j][0]
	_halves(out, shapes)
	return out


## Pares mais parecidos primeiro: [diferença, desenho, desenho].
static func _pairs(shapes: Array, ids: Array) -> Array:
	var all := []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var d := _size(shapes[ids[i]]) - _size(shapes[ids[j]])
			all.append([d.length_squared() + pow(log(shapes[ids[i]].area() / shapes[ids[j]].area()), 2.0), ids[i], ids[j]])
	all.sort_custom(func(x, y): return x[0] < y[0])
	var used := {}
	var out := []
	for q in all:
		if not used.has(q[1]) and not used.has(q[2]):
			used[q[1]] = true
			used[q[2]] = true
			out.append(q)
	return out


## Medidas em logaritmo: a diferença vira proporção.
static func _size(s: Shape) -> Vector2:
	return Vector2(log(s.length), log(s.width))


static func _upright(s: Shape) -> Vector2:
	var r := Rect2(s.edge[0], Vector2.ZERO)
	for v in s.edge:
		r = r.expand(v)
	return Vector2(log(maxf(r.size.y, 1.0)), log(maxf(r.size.x, 1.0)))


static func _box(f: Field, zone: Array) -> Vector2:
	var on := _mine(f, zone)
	var lo := Vector2(INF, INF)
	var hi := -lo
	for i in f.owner_of.size():
		if f.owner_of[i] >= 0 and on[f.owner_of[i]] == 1.0:
			lo = lo.min(Vector2(i % f.w, i / f.w))
			hi = hi.max(Vector2(i % f.w, i / f.w))
	return Vector2(log(maxf(hi.y - lo.y, 1.0) * f.cell), log(maxf(hi.x - lo.x, 1.0) * f.cell)) if hi.x >= 0.0 else Vector2.ZERO


## Partes esperadas de um membro: [letra, (comprimento, largura)], pelas juntas.
## how: bit 1 = em duas partes; bit 2 = mão ou pé separado.
static func _limb(b: BaseShape, f: Field, c: Array, how: int, keep: float) -> Array:
	var l1 := 0.0
	var l2 := 0.0
	var r1 := 0.0
	var r2 := 0.0
	for side in ["e", "d"]:
		var u := bone(b, c[0] + side)
		var d := bone(b, c[1] + side)
		l1 += u[0].distance_to(u[1]) * 0.5
		l2 += d[0].distance_to(d[1]) * 0.5
		r1 += f.radius[c[0] + side] * 0.5
		r2 += f.radius[c[1] + side] * 0.5
	var out := []
	var cut := keep if how & 2 else 1.0
	if how & 1:
		out.append([c[0], Vector2(log(l1 + r1), log(r1 * 2.0))])
		out.append([c[1], Vector2(log(l2 * cut + r2), log(r2 * 2.0))])
	else:
		out.append([c[0], Vector2(log(l1 + l2 * cut + r1), log(maxf(r1, r2) * 2.0))])
	if how & 2:
		out.append([c[2], Vector2(log(l2 * (1.0 - keep) + r2), log(r2 * 2.0))])
	return out


## Melhor combinação, seja qual for a escala da folha: [custo, par de cada membro, desenho de cada parte única].
static func _match(limbs: Array, pairs: Array, core: Array, single: Array) -> Array:
	var best := [INF, [], []]
	var top: float = pairs.map(func(v): return v.x).max() - limbs.map(func(q): return q[1].x).max()
	for start: float in [top - 0.3, top, top + 0.3]:
		var scale := start
		for again in 3:
			var total := 0.0
			var off := []
			var picks := []
			for g in [[limbs, pairs, 2.0], [core, single, 1.0]]:
				var cost := []
				for q in g[0]:
					var row := PackedFloat32Array()
					for v in g[1]:
						row.append((v - q[1] - Vector2(scale, scale)).length_squared() * g[2])
					cost.append(row)
				var pick := _assign(cost, g[1].size())
				picks.append(pick)
				for j in pick.size():
					total += cost[j][pick[j]]
					var d: Vector2 = g[1][pick[j]] - g[0][j][1]
					off.append((d.x + d.y) * 0.5)
			if total < best[0]:
				best = [total, picks[0], picks[1]]
			off.sort()
			scale = off[off.size() / 2]
	return best


## Atribuição de menor custo (método húngaro): coluna de cada linha.
static func _assign(cost: Array, m: int) -> PackedInt32Array:
	var n := cost.size()
	var u := PackedFloat64Array()
	var v := PackedFloat64Array()
	var by := PackedInt32Array()
	var way := PackedInt32Array()
	u.resize(n + 1)
	v.resize(m + 1)
	by.resize(m + 1)
	way.resize(m + 1)
	for i in range(1, n + 1):
		by[0] = i
		var j0 := 0
		var low := PackedFloat64Array()
		low.resize(m + 1)
		low.fill(1e18)
		var seen := PackedByteArray()
		seen.resize(m + 1)
		while true:
			seen[j0] = 1
			var row: PackedFloat32Array = cost[by[j0] - 1]
			var i0 := by[j0]
			var d := 1e18
			var j1 := 0
			for j in range(1, m + 1):
				if seen[j] == 0:
					var c := row[j - 1] - u[i0] - v[j]
					if c < low[j]:
						low[j] = c
						way[j] = j0
					if low[j] < d:
						d = low[j]
						j1 = j
			if j1 == 0: # custo inválido (não é número): sem isto o laço não teria fim
				return PackedInt32Array(range(n))
			for j in m + 1:
				if seen[j] == 1:
					u[by[j]] += d
					v[j] -= d
				else:
					low[j] -= d
			j0 = j1
			if by[j0] == 0:
				break
		while j0 != 0:
			by[j0] = by[way[j0]]
			j0 = way[j0]
	var out := PackedInt32Array()
	out.resize(n)
	for j in range(1, m + 1):
		if by[j] > 0:
			out[by[j] - 1] = j - 1
	return out


## Se as duas metades do membro são iguais, só a ordem da folha diz qual é a de
## cima: cima, baixo, cima, baixo.
static func _halves(out: Array, shapes: Array) -> void:
	for q in [["b", "a"], ["c", "p"]]:
		var g := [out.find(q[0] + "e"), out.find(q[0] + "d"), out.find(q[1] + "e"), out.find(q[1] + "d")]
		if g[0] < 0 or g[2] < 0:
			continue
		g.sort_custom(func(x, y): return shapes[x].area() > shapes[y].area())
		if shapes[g[1]].area() < shapes[g[2]].area() * 1.08:
			g.sort()
			for i in 4:
				out[g[i]] = q[i % 2] + ("e" if i < 2 else "d")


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
	var zones := _zones(f, shapes, same_scale)
	var mine := {}
	var fits := {}
	for k in shapes:
		mine[k] = _mine(f, zones[k])
		fits[k] = _start(b, f, k, shapes[k], zones[k], shapes)
	var cover := PackedInt32Array()
	cover.resize(f.owner_of.size())
	for k in fits:
		_search(f, mine[k], shapes[k], fits[k], cover, true, 0.0, false)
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
				_search_wide(f, mine[k], shapes[k], fits[k], cover, s0, false)
			else:
				_search(f, mine[k], shapes[k], fits[k], cover, false, s0, stretch)
			_stamp(f, shapes[k], fits[k], cover, 1)
	var rep := report(f, cover)
	rep["final"] = not same_scale or (rep["inside"] > 0.98 and rep["filled"] > 0.91)
	if not rep["final"]: # talvez alguma parte tenha sido confundida: não mexe nos desenhos
		for k in fits:
			fits[k][3] = 1.0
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
		if rep["final"] and over > 0.7 and over < _max_trim(f): # sobra pequena: apara na linha da base
			img = _trim(img, b, xf)
			changed = true
		if changed:
			var rel := "images/%s.png" % project.new_id("i") # arquivo novo: o desfazer usa o antigo
			if ProjectIO.save_image(dir_name, rel, img) != OK:
				return {"error": "Falha ao gravar a imagem"}
			p.image = rel
			p.size = Vector2(img.get_size())
		var at: Vector2 = joints.get(k, _pivot(b, k, zones[k]))
		var pivot := (xf.affine_inverse() * at).clamp(Vector2.ZERO, Vector2(img.get_size()))
		xf.origin = xf * pivot
		placed[k] = {"id": p.id, "pivot": pivot, "xf": xf}
	_link(project, placed)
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
		var up := _up(k, fits)
		if up == "":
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


static func _start(b: BaseShape, f: Field, slot: String, s: Shape, zone: Array, has: Dictionary) -> Array:
	var e := _span(b, slot, zone, has)
	var dir := (e[1] - e[0]).angle()
	var rot := 0.0
	var size := 1.0
	if slot in ["cabeca", "tronco", "quadril", "corpo"]: # desenhadas em pé
		var n := 0
		var on := _mine(f, zone)
		var c := Vector2.ZERO
		for i in f.owner_of.size():
			if f.owner_of[i] >= 0 and on[f.owner_of[i]] == 1.0:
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
		var rad := 0.0
		for k in zone:
			rad = maxf(rad, f.radius[k])
		if BaseShape.EXTRA.has(slot): # mão ou pé: quase redondos, e o pé aponta para fora do osso
			if slot[0] == "f":
				rot = 0.0
			return [(e[0] + e[1]) * 0.5, rot, rad * 2.0 / s.width, 1.0]
		size = minf(rad * 2.0 / s.width, (e[0].distance_to(e[1]) + rad * 2.0) * 1.5 / s.length)
	return [(e[0] + e[1]) * 0.5, rot, size, 1.0]


static func _score(f: Field, mine: PackedFloat32Array, s: Shape, q: Array, cover: PackedInt32Array, first: bool, home: Array, s0: float) -> float:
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
			sum += mine[own] if mine[own] > 0.0 else -0.15
		elif cover[i] == 0:
			sum += 1.0 if mine[own] > 0.0 else 0.75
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
static func _search_wide(f: Field, mine: PackedFloat32Array, s: Shape, q: Array, cover: PackedInt32Array, s0: float, stretch: bool) -> void:
	var from := q.duplicate()
	var best := -INF
	var d: float = s.width * q[2] * 0.15
	for t: Vector2 in [Vector2.ZERO, Vector2(d, 0), Vector2(-d, 0), Vector2(0, d), Vector2(0, -d)]:
		var c := from.duplicate()
		c[0] += t
		var v := _search(f, mine, s, c, cover, false, s0, stretch)
		if v > best + 0.0001:
			best = v
			for i in 4: q[i] = c[i]


static func _search(f: Field, mine: PackedFloat32Array, s: Shape, q: Array, cover: PackedInt32Array, first: bool, s0: float, stretch: bool) -> float:
	var home := q.duplicate()
	var best := _score(f, mine, s, q, cover, first, home, s0)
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
				var v := _score(f, mine, s, c, cover, first, home, s0)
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

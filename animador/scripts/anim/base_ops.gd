class_name BaseOps
extends RefCounted
## Cria e edita a silhueta base (sem UI): contorno a partir de imagem ou das
## peças, juntas automáticas e pincéis. Contorno anti-horário = forma;
## horário = vão (entre o braço e o corpo, por exemplo).

const SCAN := 256 # lado da imagem reduzida usada nas medições


# ---------- criar ----------
## Contorno de uma imagem. Sem transparência, a cor do canto é tratada como fundo.
static func from_image(src: Image) -> BaseShape:
	var img := prepare(src)
	var polys := outline(img)
	if polys.is_empty():
		return null
	var b := BaseShape.new()
	polys.append_array(_gaps(img))
	b.polys = _biggest(polys)
	b.color = _average(img)
	b.joints = detect_joints(polys)
	b.view = ViewGuess.from_shape(b.polys)
	return b


## Contorno das peças como estão no repouso; as juntas vêm das âncoras delas.
static func from_pieces(project: AnimProject, dir_name: String) -> BaseShape:
	var rig := Rig.new()
	rig.rebuild(project)
	var pose := {}
	rig.solve(project, null, 0, pose)
	var all: Array[PackedVector2Array] = []
	var b := BaseShape.new()
	var best := 0.0
	for id in project.draw_order():
		var p: Piece = project.pieces[id]
		var img := ProjectIO.load_image(dir_name, p.image)
		if img == null or p.opacity <= 0.0:
			continue
		for poly in outline(img):
			var w: PackedVector2Array = (pose[id] as Transform2D) * Transform2D(0.0, -p.pivot) * poly
			all = _union(all, w)
		if p.size.x * p.size.y > best:
			best = p.size.x * p.size.y
			b.color = _average(img)
	all = _biggest(all)
	if all.is_empty():
		return null
	b.polys = all
	b.joints = detect_joints(all)
	var parts := AutoRig.parts_of(project, project.piece_order)
	b.view = ViewGuess.from_shape(all) if parts.is_empty() else ViewGuess.of_character(project, parts.values()[0])
	var at := func(k): return (pose[parts[k]] as Transform2D).origin
	var end := func(k):
		var p: Piece = project.pieces[parts[k]]
		var img := ProjectIO.load_image(dir_name, p.image)
		var sh := AutoRig.shape_of(img) if img != null else null
		return at.call(k) if sh == null else _tip(sh, (pose[p.id] as Transform2D) * Transform2D(0.0, -p.pivot), at.call(k))
	if parts.has("tronco"):
		b.joints["waist"] = at.call("tronco")
	if parts.has("cabeca"):
		b.joints["neck"] = at.call("cabeca")
		b.joints["head"] = end.call("cabeca")
	for q in [["b", "a", "h", "sh_", "el_", "hand_"], ["c", "p", "f", "hip_", "knee_", "foot_"]]:
		for side in ["e", "d"]:
			var has := [q[0], q[1], q[2]].map(func(c): return c + side).filter(func(k): return parts.has(k))
			if has.is_empty() or has[0][0] == q[2]:
				continue
			b.joints[q[3] + side] = at.call(has[0])
			b.joints[q[5] + side] = end.call(has[-1])
			b.joints[q[4] + side] = at.call(q[1] + side) if has[0][0] == q[0] and parts.has(q[1] + side) else (b.joints[q[3] + side] + b.joints[q[5] + side]) * 0.5
	return b


## Ponta livre de uma peça: o extremo oposto à âncora, um pouco para dentro.
static func _tip(s: AutoRig.Shape, xf: Transform2D, from: Vector2) -> Vector2:
	var dir := (xf * s.center - from).normalized()
	var far := 0.0
	for v in s.edge:
		far = maxf(far, (xf * v - from).dot(dir))
	return from + dir * maxf(far - s.width * xf.get_scale().x * 0.35, far * 0.5)


static func prepare(src: Image) -> Image:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	if img.detect_alpha() == Image.ALPHA_NONE:
		var k := 1024.0 / maxi(img.get_width(), img.get_height()) # a varredura é ponto a ponto
		if k < 1.0:
			img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
		_drop_background(img)
	return img


## Apaga o fundo liso ligado às bordas (não mexe em claros dentro do desenho).
static func _drop_background(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var d := img.get_data()
	var bg := [d[0], d[1], d[2]]
	var stack := PackedInt32Array()
	for x in w: stack.append_array([x, x + (h - 1) * w])
	for y in h: stack.append_array([y * w, y * w + w - 1])
	while not stack.is_empty():
		var i := stack[-1]
		stack.remove_at(stack.size() - 1)
		var o := i * 4
		if d[o + 3] == 0 or absi(d[o] - bg[0]) + absi(d[o + 1] - bg[1]) + absi(d[o + 2] - bg[2]) > 60:
			continue
		d[o + 3] = 0
		var x := i % w
		if x > 0: stack.append(i - 1)
		if x < w - 1: stack.append(i + 1)
		if i >= w: stack.append(i - w)
		if i < w * (h - 1): stack.append(i + w)
	img.set_data(w, h, false, Image.FORMAT_RGBA8, d)


## Contornos externos da parte opaca, sem sujeiras pequenas.
static func outline(img: Image) -> Array[PackedVector2Array]:
	var bm := BitMap.new()
	bm.create_from_image_alpha(img, 0.5)
	var out: Array[PackedVector2Array] = []
	for p in bm.opaque_to_polygons(Rect2i(Vector2i.ZERO, img.get_size()), 1.2):
		out.append(_turned(p, false))
	return _biggest(out)


## Vãos fechados da imagem: partes transparentes que não encostam na borda.
static func _gaps(img: Image) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var k := minf(1.0, 512.0 / maxi(img.get_width(), img.get_height()))
	var small := img.duplicate() as Image
	small.resize(maxi(2, int(img.get_width() * k)), maxi(2, int(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	var d := small.get_data()
	for i in range(3, d.size(), 4):
		d[i] = 255 - d[i]
	var n := small.get_size()
	var inv := Image.create_from_data(n.x, n.y, false, Image.FORMAT_RGBA8, d)
	var bm := BitMap.new()
	bm.create_from_image_alpha(inv, 0.5)
	for p in bm.opaque_to_polygons(Rect2i(Vector2i.ZERO, n), 0.8):
		var r := Rect2(p[0], Vector2.ZERO)
		for v in p:
			r = r.expand(v)
		if r.position.x > 1 and r.position.y > 1 and r.end.x < n.x - 1 and r.end.y < n.y - 1:
			out.append(Transform2D(0.0, Vector2(img.get_size()) / Vector2(n), 0.0, Vector2.ZERO) * _turned(p, true))
	return out


static func _turned(p: PackedVector2Array, clockwise: bool) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(p) == clockwise:
		return p
	var q := p.duplicate()
	q.reverse()
	return q


## Tira sujeiras: formas com menos de 1% da maior e vãos minúsculos.
static func _biggest(polys: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var top := 0.0
	for p in polys:
		top = maxf(top, area(p))
	var out: Array[PackedVector2Array] = []
	for p in polys:
		var least := 0.0015 if Geometry2D.is_polygon_clockwise(p) else 0.01
		if p.size() >= 3 and area(p) > top * least and out.size() < BaseShape.MAX_POLYS:
			out.append(p)
	return out


static func area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i - 1].cross(p[i])
	return absf(s) * 0.5


static func _average(img: Image) -> Color:
	var c := img.duplicate() as Image
	c.resize(32, 32, Image.INTERPOLATE_TRILINEAR)
	var sum := Vector3.ZERO
	var n := 0.0
	for y in 32:
		for x in 32:
			var q := c.get_pixel(x, y)
			if q.a > 0.9:
				sum += Vector3(q.r, q.g, q.b)
				n += 1.0
	return Color(0.38, 0.38, 0.38) if n == 0.0 else Color(sum.x / n, sum.y / n, sum.z / n)


## Une `add` à lista. Vãos cobertos por ela somem ou diminuem.
static func _union(list: Array[PackedVector2Array], add: PackedVector2Array) -> Array[PackedVector2Array]:
	var cur := _turned(add, false)
	var out: Array[PackedVector2Array] = []
	var gaps: Array[PackedVector2Array] = []
	for p in list:
		if Geometry2D.is_polygon_clockwise(p):
			for q in Geometry2D.clip_polygons(_turned(p, false), _turned(add, false)):
				if not Geometry2D.is_polygon_clockwise(q):
					gaps.append(_turned(q, true))
			continue
		var solid := []
		var holes := []
		for q in Geometry2D.merge_polygons(p, cur):
			if Geometry2D.is_polygon_clockwise(q): holes.append(q)
			else: solid.append(q)
		if solid.size() == 1:
			cur = solid[0]
			gaps.append_array(holes)
		else:
			out.append(p) # não se tocam
	out.append(cur)
	out.append_array(gaps)
	return out


# ---------- preencher ----------
## Máscara (L8, 0 ou 255) dos contornos vistos por `area_rect`, em `size` pixels.
static func raster(polys: Array[PackedVector2Array], area_rect: Rect2, size: Vector2i) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size.x * size.y)
	var k := Vector2(size) / area_rect.size
	var rows := []
	rows.resize(size.y)
	for p in polys:
		var n := p.size()
		for i in n:
			var a := (p[i - 1] - area_rect.position) * k
			var b := (p[i] - area_rect.position) * k
			if a.y == b.y:
				continue
			var dir := 1.0 if a.y < b.y else -1.0
			if dir < 0.0:
				var t := a
				a = b
				b = t
			var slope := (b.x - a.x) / (b.y - a.y)
			for y in range(maxi(0, ceili(a.y - 0.5)), mini(size.y, ceili(b.y - 0.5))):
				if rows[y] == null:
					rows[y] = []
				rows[y].append(Vector2(a.x + (y + 0.5 - a.y) * slope, dir))
	for y in size.y:
		if rows[y] == null:
			continue
		var r: Array = rows[y]
		r.sort_custom(func(u, v): return u.x < v.x)
		var wind := 0.0
		for i in r.size() - 1:
			wind += r[i].y
			if wind != 0.0:
				for x in range(maxi(0, ceili(r[i].x - 0.5)), mini(size.x, ceili(r[i + 1].x - 0.5))):
					out[y * size.x + x] = 255
	return out


# ---------- juntas automáticas ----------
## Estima as juntas pela forma. Funciona melhor em pose T; nas outras é um
## começo que a pessoa ajusta arrastando.
static func detect_joints(polys: Array[PackedVector2Array]) -> Dictionary:
	var r := Rect2(polys[0][0], Vector2.ZERO)
	for p in polys:
		for v in p:
			r = r.expand(v)
	var h := SCAN
	var cell := maxf(r.size.y / h, 0.0001)
	var w := clampi(ceili(r.size.x / cell), 1, SCAN * 4)
	var m := raster(polys, Rect2(r.position, Vector2(w, h) * cell), Vector2i(w, h))
	var runs := [] # por linha: [[início, fim], ...]
	for y in h:
		var line := []
		var from := -1
		for x in w + 1:
			var on := x < w and m[y * w + x] > 0
			if on and from < 0:
				from = x
			elif not on and from >= 0:
				if x - from > 1:
					line.append([from, x])
				from = -1
		runs.append(line if not line.is_empty() else [[w / 2, w / 2 + 1]])
	var left := func(y): return float(runs[clampi(y, 0, h - 1)][0][0])
	var right := func(y): return float(runs[clampi(y, 0, h - 1)][-1][1])
	var span := func(y): return right.call(y) - left.call(y)
	var j := {}

	# braços abertos: faixa de linhas bem mais larga que o corpo
	var body := []
	for y in range(int(h * 0.45), int(h * 0.65)):
		body.append(span.call(y))
	body.sort()
	var wide := 0.0
	for y in range(int(h * 0.05), int(h * 0.45)):
		wide = maxf(wide, span.call(y))
	var tpose: bool = wide > float(body[body.size() / 2]) * 1.6
	var a0 := h
	var a1 := 0
	if tpose:
		for y in range(int(h * 0.05), int(h * 0.45)):
			if span.call(y) > wide * 0.85:
				a0 = mini(a0, y)
				a1 = maxi(a1, y)
	else:
		a0 = int(h * 0.2)
		a1 = int(h * 0.24)

	var neck_y := int(h * 0.1)
	var best := INF
	for y in range(int(h * 0.06), maxi(int(h * 0.06) + 1, mini(int(h * 0.28), a0))):
		if span.call(y) <= best:
			best = span.call(y)
			neck_y = y
	var mid := func(y): return (left.call(y) + right.call(y)) * 0.5
	j["neck"] = Vector2(mid.call(neck_y), neck_y)
	j["head"] = Vector2(mid.call(int(neck_y * 0.4)), 2)

	var ay := (a0 + a1) * 0.5
	var t := maxf(a1 - a0, 2.0) * 0.5
	var under := mini(a1 + int(h * 0.03), h - 1)
	if tpose:
		j["sh_e"] = Vector2(left.call(under) + t, ay)
		j["sh_d"] = Vector2(right.call(under) - t, ay)
		j["hand_e"] = Vector2(left.call(int(ay)) + t, ay)
		j["hand_d"] = Vector2(right.call(int(ay)) - t, ay)
	else:
		var hy := int(h * 0.5)
		var s: float = span.call(int(ay)) * 0.12
		j["sh_e"] = Vector2(left.call(int(ay)) + s, ay)
		j["sh_d"] = Vector2(right.call(int(ay)) - s, ay)
		j["hand_e"] = Vector2(left.call(hy) + s, hy)
		j["hand_d"] = Vector2(right.call(hy) - s, hy)
	j["el_e"] = (j["sh_e"] + j["hand_e"]) * 0.5
	j["el_d"] = (j["sh_d"] + j["hand_d"]) * 0.5

	# cintura: a menor distância entre os dois lados, mesmo inclinada
	best = INF
	var top := maxi(under, int(h * 0.2))
	j["waist"] = Vector2(mid.call(int(h * 0.38)), h * 0.38)
	for y in range(top, int(h * 0.48)):
		for q in range(maxi(top, y - int(h * 0.12)), mini(int(h * 0.48), y + int(h * 0.12))):
			var a := Vector2(left.call(y), y)
			var b := Vector2(right.call(q), q)
			if a.distance_to(b) < best:
				best = a.distance_to(b)
				j["waist"] = (a + b) * 0.5

	# joelho: a linha mais estreita da região, se houver estreitamento
	var knee_y := int(h * 0.72)
	best = INF
	for y in range(int(h * 0.6), int(h * 0.8)):
		var here: float = _legs(runs[y])[2]
		if here < best and here < _legs(runs[y - 6])[2] and here <= _legs(runs[y + 6])[2]:
			best = here
			knee_y = y
	var wy: float = j["waist"].y
	var hip_y := wy + (knee_y - wy) * 0.48
	for q in [["hip", hip_y, wy + (knee_y - wy) * 0.75], ["knee", knee_y, knee_y], ["foot", h * 0.97, h * 0.88]]:
		var l := _legs(runs[int(q[2])])
		j[q[0] + "_e"] = Vector2(l[0], q[1])
		j[q[0] + "_d"] = Vector2(l[1], q[1])
	for n in j:
		j[n] = r.position + j[n] * cell
	return j


## Centros das duas pernas numa linha e a largura total. Juntas ou de perfil, ficam lado a lado.
static func _legs(line: Array) -> Array:
	var a: Array = line[0]
	var b: Array = line[-1]
	if line.size() > 1:
		return [(a[0] + a[1]) * 0.5, (b[0] + b[1]) * 0.5, float(a[1] - a[0] + b[1] - b[0])]
	var w := float(a[1] - a[0])
	return [a[0] + w * 0.38, a[0] + w * 0.62, w]


# ---------- editar ----------
## Puxa o contorno (e as juntas próximas) como massinha.
static func push(b: BaseShape, at: Vector2, delta: Vector2, radius: float) -> void:
	for i in b.polys.size():
		var p := _dense(b.polys[i], at, radius)
		for n in p.size():
			p[n] += delta * _falloff(p[n].distance_to(at) / radius)
		b.polys[i] = p


static func _falloff(t: float) -> float:
	return 0.0 if t >= 1.0 else (1.0 - t * t) * (1.0 - t * t)


## Pontos extras perto do pincel, para a curva sair lisa.
static func _dense(p: PackedVector2Array, at: Vector2, radius: float) -> PackedVector2Array:
	var step := maxf(radius * 0.2, 2.0)
	var out := PackedVector2Array()
	for i in p.size():
		var a := p[i]
		var c := p[(i + 1) % p.size()]
		out.append(a)
		if a.distance_to(c) > step and Geometry2D.get_closest_point_to_segment(at, a, c).distance_to(at) < radius:
			var n := mini(ceili(a.distance_to(c) / step), 40)
			for k in range(1, n):
				out.append(a.lerp(c, float(k) / n))
	return out if out.size() < BaseShape.MAX_POINTS / 2 else p


## Soma ou apaga um círculo.
static func dab(b: BaseShape, at: Vector2, radius: float, add: bool) -> void:
	var c := circle(at, radius)
	var out: Array[PackedVector2Array] = []
	if add:
		out = _union(b.polys, c)
	else:
		var hole := _turned(c, false)
		for p in b.polys: # vãos que o pincel toca viram um só
			if Geometry2D.is_polygon_clockwise(p):
				var m := Geometry2D.merge_polygons(_turned(p, false), hole).filter(func(q): return not Geometry2D.is_polygon_clockwise(q))
				if m.size() == 1:
					hole = m[0]
				else:
					out.append(p)
		for p in b.polys:
			if not Geometry2D.is_polygon_clockwise(p):
				out.append_array(Geometry2D.clip_polygons(p, hole)) # um furo no meio volta em sentido horário
	out = _biggest(out)
	var points := 0
	for p in out:
		points += p.size()
	if points <= BaseShape.MAX_POINTS and out.any(func(p): return not Geometry2D.is_polygon_clockwise(p)):
		b.polys = out


static func circle(at: Vector2, radius: float) -> PackedVector2Array:
	var c := PackedVector2Array()
	for i in 32:
		c.append(at + Vector2.from_angle(TAU * i / 32.0) * radius)
	return c


## Tira pontos que não fazem falta (chamado ao soltar o pincel).
static func simplify(b: BaseShape) -> void:
	for i in b.polys.size():
		var p := b.polys[i]
		var out := PackedVector2Array()
		for n in p.size():
			var a := out[-1] if not out.is_empty() else p[-1]
			var c := p[(n + 1) % p.size()]
			if Geometry2D.get_closest_point_to_segment(p[n], a, c).distance_to(p[n]) > 0.15 or a.distance_to(c) > 40.0:
				out.append(p[n])
		if out.size() >= 3:
			b.polys[i] = out

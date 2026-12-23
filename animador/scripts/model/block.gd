class_name Block
extends RefCounted
## Peça do modo construção: bloco, rampa, degraus ou risco. Faz parte do
## cenário. `shown` e `solid` são independentes: dá para ter parede invisível
## que segura e enfeite que não segura.

const KINDS := ["box", "ramp", "stairs", "line"]
const MAX_POINTS := 80
const STEP := 36.0            # altura aproximada de cada degrau
const THIN := 8.0             # meia espessura mínima na física, para nada atravessar

var id := ""
var kind := "box"
var points := PackedVector2Array() # 2 cantos opostos; no risco, o caminho
var width := 16.0             # só no risco
var color := Color("8a5a3c")
var shown := true
var solid := true


func rect() -> Rect2:
	var r := Rect2(points[0], Vector2.ZERO)
	for p in points:
		r = r.expand(p)
	return r.grow(width * 0.5) if kind == "line" else r


## Sobe do ponto mais baixo para o mais alto.
func _low() -> Vector2:
	return points[0] if points[0].y >= points[1].y else points[1]


func _high() -> Vector2:
	return points[1] if points[0].y >= points[1].y else points[0]


func steps() -> int:
	return clampi(roundi(absf(points[1].y - points[0].y) / STEP), 2, 40)


## Partes convexas, usadas no desenho, no toque e na colisão do jogo.
func polys() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	match kind:
		"box":
			out.append(_quad(Rect2(points[0], points[1] - points[0]).abs()))
		"ramp":
			var l := _low()
			var h := _high()
			out.append(PackedVector2Array([l, Vector2(h.x, l.y), h]))
		"stairs":
			var l := _low()
			var h := _high()
			var n := steps()
			for i in n:
				var a := Vector2(lerpf(l.x, h.x, float(i) / n), lerpf(l.y, h.y, float(i + 1) / n))
				out.append(_quad(Rect2(a, Vector2(lerpf(l.x, h.x, float(i + 1) / n), l.y) - a).abs()))
		"line":
			for i in points.size() - 1:
				var t := (points[i + 1] - points[i]).normalized()
				var s := t.orthogonal() * width * 0.5
				var e := t * width * 0.25 # emenda as dobras
				out.append(PackedVector2Array([points[i] - e + s, points[i + 1] + e + s, points[i + 1] + e - s, points[i] - e - s]))
	return out


static func _quad(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Retângulos girados para a física: [centro, metade, ângulo].
func boxes() -> Array:
	var out := []
	match kind:
		"box", "stairs":
			for q in polys():
				out.append([(q[0] + q[2]) * 0.5, ((q[2] - q[0]) * 0.5).abs().max(Vector2(THIN, THIN)), 0.0])
		"ramp": # o lado inclinado, a base e o fundo
			var l := _low()
			var h := _high()
			var c := Vector2(h.x, l.y)
			var inside := (l + h + c) / 3.0
			for q in [[l, h], [l, c], [c, h]]:
				var d: Vector2 = q[1] - q[0]
				if d.length() < 1.0:
					continue
				var n := d.orthogonal().normalized()
				if n.dot(inside - q[0]) < 0.0:
					n = -n
				out.append([(q[0] + q[1]) * 0.5 + n * THIN, Vector2(d.length() * 0.5, THIN), d.angle()])
		"line":
			for i in points.size() - 1:
				var d := points[i + 1] - points[i]
				out.append([(points[i] + points[i + 1]) * 0.5, Vector2(d.length() * 0.5 + width * 0.25, maxf(width * 0.5, THIN)), d.angle()])
	return out


func hit(p: Vector2, slack: float) -> bool:
	if not rect().grow(slack).has_point(p):
		return false
	if kind == "line":
		for i in points.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, points[i], points[i + 1]).distance_to(p) <= width * 0.5 + slack:
				return true
		return false
	return polys().any(func(q): return Geometry2D.is_point_in_polygon(p, q))


func paint(ci: CanvasItem) -> void:
	if kind == "line":
		for i in points.size() - 1:
			ci.draw_line(points[i], points[i + 1], color, width)
		for p in points:
			ci.draw_circle(p, width * 0.5, color)
		return
	var edge := color.lightened(0.18)
	for q in polys():
		if absf(_area(q)) > 0.5:
			ci.draw_colored_polygon(q, color)
	# filete claro na parte onde se pisa
	match kind:
		"box": ci.draw_rect(Rect2(rect().position, Vector2(rect().size.x, minf(6.0, rect().size.y))), edge)
		"stairs":
			for q in polys():
				ci.draw_rect(Rect2(q[0], Vector2(q[1].x - q[0].x, 4.0)), edge)


static func _area(q: PackedVector2Array) -> float:
	var a := 0.0
	for i in q.size():
		a += q[i].cross(q[(i + 1) % q.size()])
	return a * 0.5


func move(by: Vector2) -> void:
	for i in points.size():
		points[i] += by


func valid() -> bool:
	if points.size() < 2:
		return false
	var s := points[1] - points[0]
	if kind == "line":
		for i in points.size() - 1:
			if points[i].distance_to(points[i + 1]) < 0.5:
				return false
		return true
	return absf(s.x) >= 4.0 and absf(s.y) >= 4.0


## Risco à mão: tira pontos que não mudam o desenho.
static func simplify(pts: PackedVector2Array) -> PackedVector2Array:
	var clean := PackedVector2Array()
	for p in pts:
		if clean.is_empty() or p.distance_to(clean[-1]) >= 1.0:
			clean.append(p)
	if clean.size() < 3:
		return clean
	var tol := 1.5
	while true:
		var keep := {0: true, clean.size() - 1: true}
		var stack := [Vector2i(0, clean.size() - 1)]
		while not stack.is_empty():
			var s: Vector2i = stack.pop_back()
			var worst := tol
			var at := -1
			for i in range(s.x + 1, s.y):
				var d := Geometry2D.get_closest_point_to_segment(clean[i], clean[s.x], clean[s.y]).distance_to(clean[i])
				if d > worst:
					worst = d
					at = i
			if at >= 0:
				keep[at] = true
				stack.append(Vector2i(s.x, at))
				stack.append(Vector2i(at, s.y))
		if keep.size() <= MAX_POINTS:
			var out := PackedVector2Array()
			for i in clean.size():
				if keep.has(i):
					out.append(clean[i])
			return out
		tol *= 1.6
	return clean


func to_dict() -> Dictionary:
	var ps := []
	for p in points:
		ps.append_array([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	return {"id": id, "kind": kind, "pts": ps, "w": width, "color": color.to_html(false), "shown": shown, "solid": solid}


static func from_dict(d: Variant) -> Block:
	if typeof(d) != TYPE_DICTIONARY or not Limits.valid_id(d.get("id")) or not d.get("kind") in KINDS:
		return null
	var raw: Variant = d.get("pts")
	if not raw is Array or raw.size() % 2 != 0 or raw.size() < 4 or raw.size() > MAX_POINTS * 2:
		return null
	var b := Block.new()
	b.id = d["id"]
	b.kind = d["kind"]
	if b.kind != "line" and raw.size() != 4:
		return null
	for i in range(0, raw.size(), 2):
		if not Limits.is_num(raw[i]) or not Limits.is_num(raw[i + 1]):
			return null
		b.points.append(Limits.vec2([raw[i], raw[i + 1]], Vector2.ZERO).clampf(-Limits.MAX_IMAGE_DIM * 2.0, Limits.MAX_IMAGE_DIM * 2.0))
	b.width = Limits.num(d.get("w"), 16.0, 2.0, 200.0)
	var c: Variant = d.get("color")
	if c is String and Color.html_is_valid(c):
		b.color = Color(Color.html(c), 1.0)
	b.shown = d.get("shown", true) == true
	b.solid = d.get("solid", true) == true
	return b if b.valid() else null

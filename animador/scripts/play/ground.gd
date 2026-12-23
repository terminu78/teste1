class_name Ground
extends RefCounted
## Onde se pisa e o que segura, no modo de jogo. As partes convexas ficam em
## colunas: cada consulta só olha as que estão naquele trecho da folha.

const COL := 64.0

var floor_y := 0.0
var empty := true
var _cols := {}


func _init(blocks: Array, y: float) -> void:
	floor_y = y
	for b: Block in blocks:
		if not b.solid:
			continue
		for q in b.polys():
			var x0 := INF
			var x1 := -INF
			for p in q:
				x0 = minf(x0, p.x)
				x1 = maxf(x1, p.x)
			for c in range(floori(x0 / COL), floori(x1 / COL) + 1):
				if not _cols.has(c):
					_cols[c] = []
				_cols[c].append(q)
			empty = false


## Trechos ocupados na vertical que passa por x: [topo, base].
func spans(x: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for q: PackedVector2Array in _cols.get(floori(x / COL), []):
		var lo := INF
		var hi := -INF
		for i in q.size():
			var a := q[i]
			var b := q[(i + 1) % q.size()]
			if (a.x <= x and b.x >= x) or (b.x <= x and a.x >= x):
				if absf(b.x - a.x) < 0.001:
					lo = minf(lo, minf(a.y, b.y))
					hi = maxf(hi, maxf(a.y, b.y))
				else:
					var y := lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
					lo = minf(lo, y)
					hi = maxf(hi, y)
		if lo < hi:
			out.append(Vector2(lo, hi))
	return out


## Primeiro lugar de pisar abaixo de `foot`, aceitando subir até `reach`.
func top(x: float, foot: float, reach: float) -> float:
	var y := floor_y
	for s in spans(x):
		if s.x >= foot - reach and s.x < y:
			y = s.x
	return y


func wall(x: float, foot: float, height: float, reach: float) -> bool:
	for s in spans(x):
		if s.x < foot - reach and s.y > foot - height:
			return true
	return false


## Teto entre a cabeça de antes e a de agora?
func ceiling(x: float, from: float, to: float) -> bool:
	for s in spans(x):
		if s.y <= from + 1.0 and s.y > to:
			return true
	return false


## Anda até `dx`, parando na parede. Quem já está dentro consegue sair.
func slide(x: float, dx: float, foot: float, height: float, reach: float) -> float:
	if empty:
		return x + dx
	var side := signf(dx) * height * 0.13
	var left := absf(dx)
	while left > 0.0:
		var d := minf(left, 8.0) * signf(dx)
		if wall(x + d + side, foot, height, reach) and not wall(x + side, foot, height, reach):
			break
		x += d
		left -= 8.0
	return x


## Lugar livre para aparecer: em cima do que estiver no caminho.
func spawn(x: float, height: float) -> float:
	var y := floor_y
	for i in 64:
		var up := y
		for s in spans(x):
			if s.x < y and s.y > y - height:
				up = minf(up, s.x)
		if up == y:
			break
		y = up
	return y

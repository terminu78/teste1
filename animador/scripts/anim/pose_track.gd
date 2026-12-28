class_name PoseTrack
extends RefCounted
## Segue as partes de uma personagem pelos quadros de um GIF ou vídeo e escreve as
## chaves de giro e posição (sem UI). Para cada quadro procura, do quadril para as
## pontas, o giro em que as cores e o contorno de cada parte combinam com a imagem,
## começando da pose do quadro vizinho.

const TALL := 88.0        # altura da personagem no tamanho de trabalho
const POINTS := 70        # pontos de amostra por parte (até 4x nas grandes)
const LOST := 0.62        # custo de um membro que não está onde deveria
const CELL := 5            # quadrículas para saber que área da figura já tem peça
const HOLE := 0.05         # sobra de figura sem peça que faz procurar de novo
const GAIN := 0.5          # vantagem de cobrir uma área sem peça
const FAR := 190.0        # diferença de cor que conta como "nada a ver"

var clip: AnimClip
var src: Piece
var ids: Array[String] = []        # masters primeiro
var quality := 0.0                 # 0 a 1: quanto o resultado lembra o original
var _project: AnimProject
var _dir := ""
var _up := PackedInt32Array()
var _sub: Array[PackedInt32Array] = [] # a parte e tudo que depende dela
var _joint := PackedVector2Array()  # âncora de cada parte, no tamanho de trabalho
var _pts: Array[PackedVector2Array] = []
var _col: Array[PackedByteArray] = []
var _edge: Array[PackedByteArray] = [] # 1 = estava no contorno da personagem
var _k := 1.0                      # imagem -> tamanho de trabalho
var _w := 0
var _h := 0
var _px: PackedByteArray           # quadro atual
var _deep: PackedFloat32Array      # distância até o contorno, para dentro (< 0 fora)
var _gw := 0                       # figura em quadrículas CELL x CELL
var _solid: PackedByteArray
var _cells := 1
var _free: PackedByteArray
var _mass := Vector2.ZERO          # centro da personagem
var _world := Transform2D.IDENTITY # tamanho de trabalho -> folha
var _flip := 1.0


## Pose: [deslocamento, giro da raiz, giro da parte 1, ...]
class Pose:
	var move := Vector2.ZERO
	var turn := PackedFloat32Array()

	func copy() -> Pose:
		var p := Pose.new()
		p.move = move
		p.turn = turn.duplicate()
		return p


## `root` = raiz das peças cortadas; `source` = peça com os quadros. No repouso as
## peças formam a imagem do quadro de onde foram cortadas.
func setup(project: AnimProject, dir: String, c: AnimClip, root: String, source: String, box: Rect2) -> String:
	_project = project
	_dir = dir
	clip = c
	src = project.pieces[source]
	var rig := Rig.new()
	rig.rebuild(project)
	var tree := LayerOps.tree(project, root)
	for id in rig.order:
		if tree.has(id) and (project.pieces[id] as Piece).image != "":
			ids.append(id)
	if ids.size() < 2 or ids[0] != root:
		return "As peças não formam uma personagem ligada"
	_k = minf(1.0, TALL / maxf(box.size.y, 8.0))
	_w = maxi(4, roundi(src.size.x * _k))
	_h = maxi(4, roundi(src.size.y * _k))
	var rest := {}
	rig.solve(project, null, 0, rest) # sem animação
	_world = (rest[source] as Transform2D) * Transform2D(0.0, Vector2.ONE / _k, 0.0, -src.pivot)
	if absf(_world.determinant()) < 0.000001:
		return "A imagem está com tamanho zero"
	_flip = signf(_world.determinant())
	var back := _world.affine_inverse()
	for i in ids.size():
		var p: Piece = project.pieces[ids[i]]
		_up.append(ids.find(p.parent_id))
		_joint.append(back * (rest[p.id] as Transform2D).origin)
		_sample(p, back * (rest[p.id] as Transform2D) * Transform2D(0.0, -p.pivot))
	for i in ids.size():
		var list := PackedInt32Array()
		for j in ids.size():
			var q := j
			while q > i:
				q = _up[q]
			if q == i:
				list.append(j)
		_sub.append(list)
	return ""


func _sample(p: Piece, xf: Transform2D) -> void:
	var img := ProjectIO.load_image(_dir, p.image)
	var pts := PackedVector2Array()
	var col := PackedByteArray()
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
		var s := (xf.x.length() + xf.y.length()) * 0.5
		var size := Vector2i((p.size * s).ceil()).max(Vector2i.ONE)
		img.resize(size.x, size.y, Image.INTERPOLATE_TRILINEAR if s < 0.5 else Image.INTERPOLATE_BILINEAR)
		var d := img.get_data()
		var all := PackedInt32Array()
		for i in size.x * size.y:
			if d[i * 4 + 3] > 160:
				all.append(i)
		var step := maxf(1.0, all.size() / clampf(all.size() / 9.0, POINTS, POINTS * 4.0)) # peça grande: mais pontos, sem buracos entre eles
		var to := xf * Transform2D(0.0, p.size / Vector2(size), 0.0, Vector2.ZERO)
		var gap := sqrt(step) # grade regular: cobre a peça por igual, sem listras
		var y := gap * 0.5
		var odd := 0.0
		while y < size.y:
			var x := gap * (0.25 + odd * 0.5)
			while x < size.x:
				var i := int(y) * size.x + int(x)
				if d[i * 4 + 3] > 160:
					pts.append(to * Vector2(int(x) + 0.5, int(y) + 0.5))
					for o in 3:
						col.append(d[i * 4 + o])
				x += gap
			y += gap
			odd = 1.0 - odd
	_pts.append(pts)
	_col.append(col)
	var e := PackedByteArray()
	e.resize(pts.size())
	_edge.append(e)


func _load(i: int) -> bool:
	var img := ProjectIO.load_image(_dir, src.images()[i])
	if img == null:
		return false
	img.convert(Image.FORMAT_RGBA8)
	img.resize(_w, _h, Image.INTERPOLATE_TRILINEAR if _k < 0.5 else Image.INTERPOLATE_BILINEAR)
	_px = img.get_data()
	var n := _w * _h
	_deep.resize(n)
	_mass = Vector2.ZERO
	var count := 0
	for j in n:
		if _px[j * 4 + 3] > 110:
			_deep[j] = 99.0
			_mass += Vector2(j % _w, j / _w)
			count += 1
		else:
			_deep[j] = -1.0
	if count == 0:
		return false
	_mass = _mass / count + Vector2(0.5, 0.5)
	_gw = ceili(float(_w) / CELL)
	_solid = PackedByteArray()
	_solid.resize(_gw * ceili(float(_h) / CELL))
	for j in n:
		if _deep[j] > 0.0:
			_solid[j / _w / CELL * _gw + j % _w / CELL] += 1
	_cells = 0
	for c in _solid.size():
		_solid[c] = 1 if _solid[c] > CELL * CELL / 2 else 0
		_cells += _solid[c]
	_cells = maxi(_cells, 1)
	for back in [false, true]: # distância aproximada em duas varreduras
		for t in n:
			var j := n - 1 - t if back else t
			if _deep[j] < 0.0:
				continue
			var s := 1 if back else -1
			var x := j % _w
			var y := j / _w
			var a := _deep[j + s] if x + s >= 0 and x + s < _w else -1.0
			var b := _deep[j + s * _w] if y + s >= 0 and y + s < _h else -1.0
			_deep[j] = minf(_deep[j], minf(maxf(a, 0.0), maxf(b, 0.0)) + 1.0)
	for j in n: # do lado de fora a distância é negativa: mostra o caminho de volta
		if _deep[j] < 0.0:
			_deep[j] = -99.0
	for back in [false, true]:
		for t in n:
			var j := n - 1 - t if back else t
			if _deep[j] > 0.0:
				continue
			var s := 1 if back else -1
			var x := j % _w
			var y := j / _w
			if x + s >= 0 and x + s < _w:
				_deep[j] = maxf(_deep[j], minf(_deep[j + s], 0.0) - 1.0)
			if y + s >= 0 and y + s < _h:
				_deep[j] = maxf(_deep[j], minf(_deep[j + s * _w], 0.0) - 1.0)
	return true


# ---------- custo ----------
func _place(p: Pose) -> Array[Transform2D]:
	var out: Array[Transform2D] = []
	for i in ids.size():
		var turn := Transform2D(p.turn[i], _joint[i]) * Transform2D(0.0, -_joint[i])
		out.append(Transform2D(0.0, p.move) * turn if i == 0 else out[_up[i]] * turn)
	return out


## Custo médio de uma parte nesta posição, de 0 (igual) a ~1.
func _cost(i: int, m: Transform2D) -> float:
	var pts := _pts[i]
	var n := pts.size()
	if n == 0:
		return 0.0
	var col := _col[i]
	var edge := _edge[i]
	var ax := m.x.x
	var ay := m.x.y
	var bx := m.y.x
	var by := m.y.y
	var ox := m.origin.x
	var oy := m.origin.y
	var sum := 0.0
	for j in n:
		var v := pts[j]
		var x := int(ax * v.x + bx * v.y + ox)
		var y := int(ay * v.x + by * v.y + oy)
		if x < 0 or y < 0 or x >= _w or y >= _h:
			sum += 0.8 # fora da imagem: pode estar cortada
			continue
		var c := y * _w + x
		var d := _deep[c]
		if d < 0.0:
			sum += 1.1 - maxf(d, -20.0) * 0.05
			continue
		var o := c * 4
		var q := j * 3
		sum += minf((absi(_px[o] - col[q]) + absi(_px[o + 1] - col[q + 1]) + absi(_px[o + 2] - col[q + 2])) / FAR, 1.0)
		if edge[j]:
			sum += minf((d - 1.0) * 0.16, 0.8)
	return sum / n


func _cost_of(i: int, p: Pose, all: Array[Transform2D]) -> float:
	# a parte vale inteira; as que ela carrega ainda vão se ajustar, valem menos
	var m := (Transform2D(0.0, p.move) if i == 0 else all[_up[i]]) * Transform2D(p.turn[i], _joint[i]) * Transform2D(0.0, -_joint[i])
	var move := m * all[i].affine_inverse()
	var sum := 0.0
	var w := 0.0
	for j in _sub[i]:
		var k := 1.0 if j == i or i == 0 else 0.35
		sum += _cost(j, move * all[j]) * k * sqrt(_pts[j].size())
		w += k * sqrt(_pts[j].size())
	return sum / maxf(w, 0.001)


# ---------- busca ----------
func _fit(from: Pose, wide: float) -> Pose:
	var best := from.copy()
	var all := _place(best)
	# corpo inteiro: parte da pose vizinha ou do centro da figura
	var low := INF
	var mid := Vector2.ZERO
	var n := 0
	for i in ids.size():
		for j in range(0, _pts[i].size(), 4):
			mid += all[i] * _pts[i][j]
			n += 1
	for d: Vector2 in [Vector2.ZERO, _mass - mid / maxi(n, 1)]:
		var p := from.copy()
		p.move += d
		var c := _cost_of(0, p, all)
		if c < low:
			low = c
			best = p
	low = INF
	for step: float in [4.0, 2.0, 1.0]:
		low = _walk_root(best, step, step * 0.03, all, from, low)
	all = _place(best)
	for i in range(1, ids.size()):
		var home := from.turn[i]
		var was := best.turn[i]
		low = INF
		for a in range(-3, 4):
			best.turn[i] = home + a * wide / 3.0
			var c := _cost_of(i, best, all) + _stray(i, best.turn[i], home)
			if c < low - 0.0001:
				low = c
				was = best.turn[i]
		best.turn[i] = was
		_refine(i, best, wide / 6.0, all, home, low)
		all = _place(best)
	for again in 2:
		_walk_root(best, 1.0 - again * 0.5, 0.02, all, from, INF)
		all = _place(best)
		for i in range(1, ids.size()):
			_refine(i, best, 0.08 if again == 0 else 0.03, all, from.turn[i], INF)
			all = _place(best)
	# membro perdido (mexeu depressa demais): procura o par de cima e de baixo em volta toda
	for i in range(1, ids.size()):
		if _pts[i].is_empty() or _sub[i].size() > 3 or _slot(i) == "cabeca": # só braços e pernas
			continue
		if _cost_of(i, best, all) > LOST or _holes(all) > HOLE:
			_recover(i, best, all)
			all = _place(best)
	return best


## Marca em `_free` as quadrículas da figura sem nenhuma peça, sem contar as de `skip`.
func _holes(all: Array[Transform2D], skip := PackedInt32Array()) -> float:
	_free = _solid.duplicate()
	var left := _cells
	for i in ids.size():
		if skip.has(i):
			continue
		var m := all[i]
		for v in _pts[i]:
			var q := m * v
			if q.x >= 0.0 and q.y >= 0.0 and q.x < _w and q.y < _h:
				var c := int(q.y) / CELL * _gw + int(q.x) / CELL
				left -= _free[c]
				_free[c] = 0
	return float(left) / _cells


## Parte dos pontos de `i` que cai em área ainda sem peça.
func _fills(i: int, m: Transform2D) -> float:
	var n := 0
	for v in _pts[i]:
		var q := m * v
		if q.x >= 0.0 and q.y >= 0.0 and q.x < _w and q.y < _h:
			n += _free[int(q.y) / CELL * _gw + int(q.x) / CELL]
	return float(n) / maxi(_pts[i].size(), 1)


func _slot(i: int) -> String:
	return (_project.pieces[ids[i]] as Piece).slot


func _recover(i: int, p: Pose, all: Array[Transform2D]) -> void:
	var kid := _sub[i][1] if _sub[i].size() > 1 else -1
	_holes(all, _sub[i])
	var low := _cost(i, all[i]) - GAIN * _fills(i, all[i])
	if kid >= 0:
		low = (low + _cost(kid, all[kid]) - GAIN * _fills(kid, all[kid])) * 0.5
	var was := p.copy()
	var top := [low, p.turn[i], p.turn[kid] if kid >= 0 else 0.0]
	for a in 18:
		p.turn[i] = was.turn[i] + a * TAU / 18.0
		var now := _place(p)
		var one := _cost(i, now[i]) - GAIN * _fills(i, now[i])
		if one > top[0] + 0.35:
			continue
		if kid < 0:
			if one < top[0]:
				top = [one, p.turn[i], 0.0]
			continue
		for b in 14:
			p.turn[kid] = was.turn[kid] + b * TAU / 14.0
			var m := now[i] * Transform2D(p.turn[kid], _joint[kid]) * Transform2D(0.0, -_joint[kid])
			var v := (one + _cost(kid, m) - GAIN * _fills(kid, m)) * 0.5 + 0.02 * (absf(wrapf(b * TAU / 14.0, -PI, PI)) + absf(wrapf(a * TAU / 18.0, -PI, PI)))
			if v < top[0]:
				top = [v, p.turn[i], p.turn[kid]]
		p.turn[kid] = was.turn[kid]
	p.turn[i] = top[1]
	if kid >= 0:
		p.turn[kid] = top[2]
	if top[0] >= low - 0.12: # só troca se for bem melhor
		p.turn = was.turn
		return
	for again in 2:
		for j in _sub[i]:
			_refine(j, p, 0.12, _place(p), p.turn[j], INF)
	for j in _sub[i]: # mesma pose, pelo caminho mais curto desde o quadro vizinho
		p.turn[j] = was.turn[j] + wrapf(p.turn[j] - was.turn[j], -PI, PI)


## Prefere pouca mudança entre quadros e não deixa a parte dar a volta.
func _stray(_i: int, a: float, home: float) -> float:
	return 0.035 * (a - home) * (a - home) + 0.004 * a * a


func _walk_root(p: Pose, step: float, turn: float, all: Array[Transform2D], from: Pose, low: float) -> float:
	if low == INF:
		low = _cost_of(0, p, all) + _stray(0, p.turn[0], from.turn[0])
	for t in 5:
		var moved := false
		for d: Vector3 in [Vector3(step, 0, 0), Vector3(-step, 0, 0), Vector3(0, step, 0), Vector3(0, -step, 0), Vector3(0, 0, turn), Vector3(0, 0, -turn)]:
			p.move += Vector2(d.x, d.y)
			p.turn[0] += d.z
			var c := _cost_of(0, p, all) + _stray(0, p.turn[0], from.turn[0])
			if c < low - 0.0001:
				low = c
				moved = true
			else:
				p.move -= Vector2(d.x, d.y)
				p.turn[0] -= d.z
		if not moved:
			break
	return low


func _refine(i: int, p: Pose, step: float, all: Array[Transform2D], home: float, low: float) -> void:
	if low == INF:
		low = _cost_of(i, p, all) + _stray(i, p.turn[i], home)
	while step > 0.012:
		var moved := false
		for s in [step, -step]:
			p.turn[i] += s
			var c := _cost_of(i, p, all) + _stray(i, p.turn[i], home)
			if c < low - 0.0001:
				low = c
				moved = true
				break
			p.turn[i] -= s
		if not moved:
			step *= 0.5


## Quanto a figura montada cobre a do quadro, com as mesmas cores (0 a 1).
func _likeness(p: Pose) -> float:
	var all := _place(p)
	var good := 0.0
	var n := 0
	for i in ids.size():
		good += (1.0 - minf(_cost(i, all[i]), 1.0)) * _pts[i].size()
		n += _pts[i].size()
	return good / maxi(n, 1) * maxf(1.0 - 3.0 * _holes(all), 0.0) # braço que sumiu pesa muito aos olhos


# ---------- tudo ----------
## Segue a partir do quadro `start` (índice da imagem) para os dois lados, ou só
## para a frente. A pose inicial vem das chaves em `frame` se `keyed`.
func run(start: int, keyed: bool, frame: int, forward_only: bool, step: Callable, stride := 1) -> Dictionary:
	var count := src.images().size()
	if not _load(start):
		return {"error": "Não foi possível ler os quadros"}
	var first := _from_keys(frame) if keyed else Pose.new()
	first.turn.resize(ids.size())
	_mark_edges(first)
	var found := {start: first}
	var sum := _likeness(first)
	var done := 1
	for dir in ([1] if forward_only else [1, -1]):
		var last := first
		var speed := Pose.new()
		speed.turn.resize(ids.size())
		var i: int = start + dir * stride
		while i >= 0 and i < count:
			if _load(i):
				last = _fit(last, 0.75 if stride == 1 else 1.0)
				sum += _likeness(last)
			found[i] = last
			done += 1
			if not await step.call(minf(float(done) * stride / count, 1.0)):
				return {"error": "Cancelado"}
			i += dir * stride
	quality = sum / done
	if stride > 1: # só um ensaio
		return {"quality": quality, "keys": 0}
	_write(found, frame if forward_only else 0)
	return {"quality": quality, "keys": _count_keys()}


## Pontos que no quadro de partida estavam no contorno da figura.
func _mark_edges(p: Pose) -> void:
	var all := _place(p)
	for i in ids.size():
		for j in _pts[i].size():
			var v := Vector2i(all[i] * _pts[i][j])
			if v.x >= 0 and v.y >= 0 and v.x < _w and v.y < _h:
				_edge[i][j] = 1 if absf(_deep[v.y * _w + v.x]) < 2.5 else 0


func _from_keys(frame: int) -> Pose:
	var p := Pose.new()
	for i in ids.size():
		var q: Piece = _project.pieces[ids[i]]
		var t := clip.track(q.id, "r")
		p.turn.append(((t.sample(frame, q.rot) if t != null else q.rot) - q.rot) * _flip)
	var root: Piece = _project.pieces[ids[0]]
	var at := root.pos
	for a in 2:
		var t := clip.track(root.id, "xy"[a])
		if t != null:
			at[a] = t.sample(frame, at[a])
	p.move = _world.affine_inverse() * at - _joint[0]
	return p


func _write(found: Dictionary, since: int) -> void:
	var pics := clip.track(src.id, "i")
	var shown := [] # [frame, índice da imagem]
	if pics == null:
		shown = [[0, 0]]
	else:
		for i in pics.times.size():
			shown.append([pics.times[i], clampi(int(pics.values[i]), 0, src.images().size() - 1)])
	shown = shown.filter(func(q): return q[0] >= since and found.has(q[1]))
	if shown.is_empty():
		return
	var root: Piece = _project.pieces[ids[0]]
	var at := PackedVector2Array()
	for q in shown:
		at.append(_world * (_joint[0] + (found[q[1]] as Pose).move))
	var small := absf(_world.x.length()) * 0.35
	_keys(root.id, "x", shown.map(func(q): return q[0]), Array(at).map(func(v): return v.x), small, since)
	_keys(root.id, "y", shown.map(func(q): return q[0]), Array(at).map(func(v): return v.y), small, since)
	for i in ids.size():
		var p: Piece = _project.pieces[ids[i]]
		_keys(p.id, "r", shown.map(func(q): return q[0]), shown.map(func(q): return p.rot + (found[q[1]] as Pose).turn[i] * _flip), 0.022, since)


## Grava só as chaves que fazem falta: o resto a interpolação já faz.
func _keys(id: String, prop: String, times: Array, values: Array, slack: float, since: int) -> void:
	var t := clip.track(id, prop)
	if t != null:
		for f in t.times.duplicate():
			if f >= since:
				t.remove_key(f)
	var keep := {0: true, times.size() - 1: true}
	var todo := [[0, times.size() - 1]]
	while not todo.is_empty():
		var q: Array = todo.pop_back()
		var worst := slack
		var at := -1
		for i in range(q[0] + 1, q[1]):
			var v := lerpf(values[q[0]], values[q[1]], float(times[i] - times[q[0]]) / (times[q[1]] - times[q[0]]))
			if absf(values[i] - v) > worst:
				worst = absf(values[i] - v)
				at = i
		if at > 0:
			keep[at] = true
			todo.append([q[0], at])
			todo.append([at, q[1]])
	if keep.size() == 2 and since == 0 and absf(values[0] - values[-1]) < slack: # parada: uma chave basta
		keep.erase(times.size() - 1)
	for i in keep:
		clip.set_key(id, prop, times[i], values[i])


func _count_keys() -> int:
	var n := 0
	for id in ids:
		for prop in clip.tracks.get(id, {}):
			n += (clip.tracks[id][prop] as Track).times.size()
	return n


# ---------- quadro de partida ----------
## Quadros com o corpo mais aberto, do melhor para o pior: é onde as juntas aparecem.
static func best_frames(dir: String, files: Array[String], most: int) -> Array[int]:
	var found := []
	var n := mini(files.size(), 12)
	for t in n:
		var i := t * files.size() / n
		var img := ProjectIO.load_image(dir, files[i])
		if img == null:
			continue
		var k := 200.0 / maxf(img.get_width(), img.get_height())
		if k < 1.0:
			img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
		var area := 0.0
		var all := PackedVector2Array()
		for poly in BaseOps.outline(img):
			var a := 0.0
			for j in poly.size():
				a += poly[j - 1].cross(poly[j]) * 0.5
			all.append_array(poly)
			area += absf(a)
		var hull := Geometry2D.convex_hull(all)
		var room := 0.0
		for j in range(1, hull.size()):
			room += hull[j - 1].cross(hull[j]) * 0.5
		var v := absf(room) / maxf(area, 1.0) # figura espalhada = membros soltos
		found.append([v, i])
	found.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array[int] = []
	for q in found.slice(0, most):
		out.append(q[1])
	return out

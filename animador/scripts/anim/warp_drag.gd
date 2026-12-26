class_name WarpDrag
extends RefCounted
## Um arrasto de pino. O que não muda durante o gesto é calculado uma vez só; cada
## movimento do mouse custa poucas contas por vértice, com qualquer número de pinos.
## (Mínimos quadrados móveis, versão rígida: o desenho gira e acompanha sem esticar.)

var moved := false
var _base: PackedVector2Array  # forma no começo do gesto
var _zero: PackedVector2Array  # solução sem mover nada
var _give: PackedFloat32Array
var _w: PackedFloat32Array     # peso do pino arrastado
var _u: PackedVector2Array     # ele em relação ao centro dos pinos
var _v: PackedVector2Array     # o vértice em relação ao centro dos pinos
var _b: PackedVector2Array     # centro dos alvos
var _c: PackedFloat32Array
var _s: PackedFloat32Array
var _alone: PackedFloat32Array # um pino só: puxa o que está em volta


func _init(p: Piece, now: PackedVector2Array, pin: int, far: Array[PackedFloat32Array]) -> void:
	var m := p.mesh
	var n := m.count()
	_base = now.duplicate()
	_base.resize(n)
	_give.resize(n)
	for i in n:
		_give[i] = m.give(i)
	var count := p.pins.size()
	if count == 1:
		_alone.resize(n)
		var r := maxf(p.size.x, p.size.y) * 0.45
		for i in n:
			_alone[i] = MeshOps.falloff(far[0][i], r) * _give[i]
		return
	for a in [_w, _c, _s]:
		a.resize(n)
	for a in [_u, _v, _b]:
		a.resize(n)
	var to := PackedVector2Array()
	for k in count:
		to.append(WarpOps.pin_at(p, now, k))
	var unit := maxf(p.size.x, p.size.y) * 0.02
	var weight := PackedFloat32Array()
	weight.resize(count)
	for i in n:
		var sum := 0.0
		var from := Vector2.ZERO
		var into := Vector2.ZERO
		for k in count:
			var d := far[k][i] / unit
			var q := 1.0 / (d * d * d + 0.02)
			weight[k] = q
			sum += q
			from += p.pins[k] * q
			into += to[k] * q
		from /= sum
		into /= sum
		var c := 0.0
		var s := 0.0
		for k in count:
			var u := p.pins[k] - from
			c += weight[k] * u.dot(to[k] - into)
			s += weight[k] * u.cross(to[k] - into)
		_w[i] = weight[pin] / sum
		_u[i] = p.pins[pin] - from
		_v[i] = m.uvs[i] * p.size - from
		_b[i] = into
		_c[i] = c / sum
		_s[i] = s / sum
	_zero = _solve(Vector2.ZERO)


func _solve(d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(_w.size())
	for i in out.size():
		var c := _c[i] + _w[i] * _u[i].dot(d)
		var s := _s[i] + _w[i] * _u[i].cross(d)
		var v := _v[i]
		if absf(c) + absf(s) > 0.0001:
			v = v.rotated(atan2(s, c))
		out[i] = v + _b[i] + d * _w[i]
	return out


## Forma da malha com o pino deslocado `d` (pixels da imagem) desde o começo.
func shape(d: Vector2) -> PackedVector2Array:
	moved = true
	var out := _base.duplicate()
	if not _alone.is_empty():
		for i in out.size():
			out[i] += d * _alone[i]
		return out
	var now := _solve(d)
	for i in out.size():
		out[i] += (now[i] - _zero[i]) * _give[i]
	return out

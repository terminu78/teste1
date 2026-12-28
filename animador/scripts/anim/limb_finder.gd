class_name LimbFinder
extends RefCounted
## Ajusta as juntas da base a uma pose qualquer: anda por dentro da silhueta a partir do
## peito e vê onde ficam as pontas. O cotovelo e o joelho ficam no meio do caminho.

const TALL := 90


## Retorna os braços que não aparecem soltos do corpo (["be", "ae"], por exemplo).
static func improve(b: BaseShape) -> Array:
	var stuck := []
	var r := b.rect()
	if r.size.x < 2.0 or r.size.y < 2.0:
		return stuck
	var cell := r.size.y / TALL
	var h := TALL + 2
	var w := clampi(ceili(r.size.x / cell) + 2, 4, TALL * 4)
	var org := r.position - Vector2.ONE * cell
	var on := BaseOps.raster(b.polys, Rect2(org, Vector2(w, h) * cell), Vector2i(w, h))
	var j := b.joints
	var spot := func(v: Vector2) -> int:
		var q := Vector2i(((v - org) / cell).floor()).clamp(Vector2i.ZERO, Vector2i(w - 1, h - 1))
		if on[q.y * w + q.x] > 0:
			return q.y * w + q.x
		var best := -1
		var far := 1e9
		for i in on.size():
			if on[i] > 0:
				var d := Vector2(i % w - q.x, i / w - q.y).length_squared()
				if d < far:
					far = d
					best = i
		return best
	var at := func(i: int) -> Vector2: return org + Vector2(i % w + 0.5, i / w + 0.5) * cell
	var tall := r.size.y
	var hips: Vector2 = (j["hip_e"] + j["hip_d"]) * 0.5
	var even: bool = absf(j["sh_e"].x + j["sh_d"].x - 2.0 * j["head"].x) < tall * 0.12
	if even and j["head"].x - j["hand_e"].x > tall * 0.28 and j["hand_d"].x - j["head"].x > tall * 0.28:
		return stuck # braços abertos em T: as juntas da base já são as melhores
	# em outra pose os ombros saem das proporções do corpo, não da largura da figura
	var half := tall * (0.03 if ViewGuess.is_side(b.view) else 0.085)
	var chest := Vector2(lerpf(j["head"].x, hips.x, 0.4), r.position.y + tall * 0.26)
	for side in ["e", "d"]:
		j["sh_" + side] = chest + Vector2(-half if side == "e" else half, 0.0)
		j["el_" + side] = (j["sh_" + side] + j["hand_" + side]) * 0.5
	var from: int = spot.call(chest)
	if from < 0:
		return stuck
	var back := PackedInt32Array()
	var dist := _walk(on, w, from, back)
	var tips := [] # [distância, ponto]: pontas da figura, da mais longe para a mais perto
	var order := []
	for i in on.size():
		if on[i] > 0 and dist[i] < 1e8:
			order.append(i)
	order.sort_custom(func(a, c): return dist[a] > dist[c])
	var taken := PackedByteArray()
	taken.resize(on.size())
	for i: int in order:
		if dist[i] < TALL * 0.2 or tips.size() >= 9:
			break
		if taken[i] or not _is_end(on, w, dist, i):
			continue
		tips.append(i)
		for k in on.size(): # o resto desta ponta já está visto
			if absi(k % w - i % w) + absi(k / w - i / w) < TALL * 0.2:
				taken[k] = 1
	var hip_line := (hips.y - org.y) / cell
	for side in ["e", "d"]:
		var s := -1.0 if side == "e" else 1.0
		var sh: Vector2 = j["sh_" + side]
		var best := -1
		var top := 0.0
		for i: int in tips:
			var p: Vector2 = at.call(i)
			var out: float = (p.x - chest.x) * s / r.size.y
			var up := i / w < TALL * 0.16 and absf(p.x - j["head"].x) < r.size.y * 0.12
			if out < 0.12 or up or i / w > hip_line + TALL * 0.16:
				continue
			if not _thin(on, w, i, back): # quadril e cabelo são largos; mão é ponta de um caminho fino
				continue
			var v := dist[i] + out * 20.0
			if v > top:
				top = v
				best = i
		if best < 0:
			stuck.append_array(["b" + side, "a" + side])
			continue
		var path := _path(back, best, from)
		# o ombro é onde o caminho sai do corpo; o cotovelo, a metade do resto
		var hand: Vector2 = at.call(path[mini(3, path.size() - 1)])
		if hand.distance_to(sh) < r.size.y * 0.1:
			stuck.append_array(["b" + side, "a" + side])
			continue
		var n := 0
		while n < path.size() - 1 and (at.call(path[n]) as Vector2).distance_to(hand) < sh.distance_to(hand) * 0.52:
			n += 1
		j["hand_" + side] = hand
		j["el_" + side] = _middle(on, w, path[n], path, n, at)
	return stuck


static func _walk(on: PackedByteArray, w: int, from: int, back: PackedInt32Array) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(on.size())
	d.fill(1e9)
	back.resize(on.size())
	back.fill(-1)
	d[from] = 0.0
	var list := PackedInt32Array([from])
	var at := 0
	while at < list.size():
		var c := list[at]
		at += 1
		for s in [-1, 1, -w, w, -w - 1, -w + 1, w - 1, w + 1]:
			var n: int = c + s
			if n < 0 or n >= on.size() or on[n] == 0 or absi(n % w - c % w) > 1:
				continue
			var v := d[c] + (1.0 if absi(s) == 1 or absi(s) == w else 1.414)
			if v < d[n] - 0.01:
				d[n] = v
				back[n] = c
				list.append(n)
	return d


## Nada mais longe por perto, andando por dentro: é mesmo uma ponta.
static func _is_end(on: PackedByteArray, w: int, dist: PackedFloat32Array, i: int) -> bool:
	var list := [i]
	var seen := {i: 0}
	while not list.is_empty():
		var c: int = list.pop_front()
		if dist[c] > dist[i] + 0.01:
			return false
		if seen[c] >= 5:
			continue
		for s in [-1, 1, -w, w]:
			var n: int = c + s
			if n >= 0 and n < on.size() and on[n] > 0 and not seen.has(n) and absi(n % w - c % w) <= 1:
				seen[n] = seen[c] + 1
				list.append(n)
	return true


static func _path(back: PackedInt32Array, i: int, to: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	while i >= 0 and out.size() < back.size():
		out.append(i)
		if i == to:
			break
		i = back[i]
	return out


## A ponta é de um membro? Perto dela a figura é estreita.
static func _thin(on: PackedByteArray, w: int, tip: int, _back: PackedInt32Array) -> bool:
	var n := 0
	var r := int(TALL * 0.13)
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			var i := tip + y * w + x
			if x * x + y * y <= r * r and i >= 0 and i < on.size() and absi(i % w - tip % w) <= r and on[i] > 0:
				n += 1
	return n < PI * r * r * 0.42


## Centro da largura do membro no ponto `n` do caminho.
static func _middle(on: PackedByteArray, w: int, i: int, path: PackedInt32Array, n: int, at: Callable) -> Vector2:
	var a: Vector2 = at.call(path[maxi(n - 4, 0)])
	var b: Vector2 = at.call(path[mini(n + 4, path.size() - 1)])
	var u := (b - a).orthogonal().normalized()
	var ends := []
	for s in [1.0, -1.0]:
		var k := 0.0
		while k < TALL * 0.12:
			var x := int(i % w + 0.5 + u.x * s * k)
			var y := int(i / w + 0.5 + u.y * s * k)
			if x < 0 or x >= w or y < 0 or y * w + x >= on.size() or on[y * w + x] == 0:
				break
			k += 0.5
		ends.append(k * s)
	var cell: float = (at.call(1) as Vector2).x - (at.call(0) as Vector2).x
	return at.call(i) + u * (ends[0] + ends[1]) * 0.5 * cell

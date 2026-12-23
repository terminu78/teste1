class_name ViewGuess
extends RefCounted
## Vista da personagem: de frente, de costas ou de lado (e para onde olha).
## Decide quais animações servem. É um palpite pela geometria; a pessoa corrige.
## Frente e costas têm o mesmo contorno: sem escolha da pessoa, vale frente.

const NAMES := {"frente": "de frente", "costas": "de costas",
	"lado_d": "de lado, olhando para a direita", "lado_e": "de lado, olhando para a esquerda"}
const SHORT := {"frente": "Frente", "costas": "Costas", "lado_d": "Lado (direita)", "lado_e": "Lado (esquerda)"}
const LEGS_APART := 0.35 # distância entre as coxas / largura da coxa: de lado fica abaixo


static func valid(v: Variant) -> String:
	return v if v is String and NAMES.has(v) else ""


static func is_side(v: String) -> bool:
	return v.begins_with("lado")


## Vista escolhida para a personagem ou, sem escolha, a que as peças indicam.
static func of_character(project: AnimProject, id: String) -> String:
	var root: Piece = project.pieces[AnimApply.family(project, id)[0]]
	return root.view if root.view != "" else from_pieces(project, id)


## Pelas âncoras: de lado as duas coxas (ou os ombros) ficam quase no mesmo lugar.
static func from_pieces(project: AnimProject, id: String) -> String:
	var parts := AutoRig.parts_of(project, AnimApply.family(project, id))
	var rig := Rig.new()
	rig.rebuild(project)
	var pose := {}
	rig.solve(project, null, 0, pose)
	var box := func(k: String) -> Rect2:
		var p: Piece = project.pieces[parts[k]]
		return (pose[p.id] as Transform2D) * Rect2(-p.pivot, p.size)
	var apart := func(l: String, r: String) -> float:
		return absf((pose[parts[l]] as Transform2D).origin.x - (pose[parts[r]] as Transform2D).origin.x)
	var side := false
	var l := "ce" if parts.has("ce") else "pe"
	var r := "cd" if parts.has("cd") else "pd"
	if parts.has(l) and parts.has(r):
		var w := minf((box.call(l) as Rect2).size.x, (box.call(r) as Rect2).size.x)
		side = apart.call(l, r) < w * LEGS_APART
	elif parts.has("be") and parts.has("bd") and parts.has("tronco"):
		side = apart.call("be", "bd") < (box.call("tronco") as Rect2).size.x * 0.25
	if not side:
		return "frente"
	if parts.has("tronco") and parts.has("quadril"): # o peito fica à frente do quadril
		var chest: Rect2 = box.call("tronco")
		var hips: Rect2 = box.call("quadril")
		if chest.get_center().x < hips.get_center().x:
			return "lado_e"
	return "lado_d"


## Só pelo contorno: de lado não há vão entre as pernas e um lado não espelha o outro.
static func from_shape(polys: Array[PackedVector2Array]) -> String:
	var m := measure(polys)
	if m["gap"] >= 0.2 or m["mirror"] >= 0.76:
		return "frente"
	return "lado_d" if m["facing"] >= 0.0 else "lado_e"


## gap = fração das pernas com vão; mirror = semelhança com o espelho (0 a 1);
## facing = para onde apontam peito e pés (+ direita).
static func measure(polys: Array[PackedVector2Array]) -> Dictionary:
	const H := 120
	var r := Rect2(polys[0][0], Vector2.ZERO)
	for p in polys:
		for v in p:
			r = r.expand(v)
	var cell := maxf(r.size.y / H, 0.0001)
	var w := clampi(ceili(r.size.x / cell), 1, H * 4)
	var m := BaseOps.raster(polys, Rect2(r.position, Vector2(w, H) * cell), Vector2i(w, H))
	var lo := PackedInt32Array()
	var hi := PackedInt32Array()
	var total := 0
	var gaps := 0
	for y in H:
		var a := w
		var b := -1
		var n := 0
		for x in w:
			if m[y * w + x] > 0:
				a = mini(a, x)
				b = x
				n += 1
		lo.append(a)
		hi.append(b)
		total += n
		if y >= int(H * 0.6) and y < int(H * 0.95) and n < b - a + 1:
			gaps += 1
	var best := 0
	for sum in range(int(w * 0.6), int(w * 1.4)): # eixo do espelho em sum / 2
		var both := 0
		for y in H:
			for x in range(maxi(lo[y], sum - hi[y]), mini(hi[y], sum - lo[y]) + 1):
				if m[y * w + x] > 0 and m[y * w + sum - x] > 0:
					both += 1
		best = maxi(best, both)
	var mid := func(from: float, to: float) -> float:
		var s := 0.0
		var n := 0
		for y in range(int(H * from), int(H * to)):
			if hi[y] >= 0:
				s += (lo[y] + hi[y]) * 0.5
				n += 1
		return s / maxi(n, 1)
	var chest: float = mid.call(0.22, 0.32) - mid.call(0.4, 0.52)
	var feet: float = mid.call(0.965, 1.0) - mid.call(0.87, 0.93)
	return {"gap": gaps / (H * 0.35), "mirror": float(best) / maxi(2 * total - best, 1), "facing": (chest + feet * 2.0) / H,
		"chest": chest / H, "feet": feet / H}

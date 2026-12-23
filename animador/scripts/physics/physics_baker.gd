class_name PhysicsBaker
extends RefCounted
## Grava a física em chaves x/y/r. O cálculo não altera o projeto: pode ser
## feito aos poucos (sem travar a tela) e cancelado. Só apply() modifica.

const TOL_POS := 0.5     # px
const TOL_ROT := 0.01    # rad

var project: AnimProject
var clip: AnimClip
var start := 0
var world := PhysicsWorld.new()
var live := false        # gravação ao vivo: o editor avança o mundo e as peças tocadas também viram chaves
var _rec := {}           # id -> [xs, ys, rs] (PackedFloat32Array)
var _done := 0


func begin(p: AnimProject, c: AnimClip, from: int) -> String:
	project = p
	clip = c
	start = clampi(from, 0, c.length - 1)
	var err := world.setup(p, c, start)
	if err != "":
		return err
	if world.dynamic_count == 0:
		return "Nenhuma peça com física"
	_record()
	return ""


## Gravação ao vivo a partir de `from`, por até `frames` frames.
func begin_live(p: AnimProject, c: AnimClip, from: int, frames: int) -> String:
	project = p
	clip = c
	live = true
	start = clampi(from, 0, c.length - 1)
	var err := world.setup(p, c, start)
	if err != "":
		return err
	world.limit = mini(start + frames, Limits.MAX_FRAMES - 1)
	world.on_frame = _record
	_record()
	return ""


func total() -> int:
	return clip.length - 1 - start


func progress() -> float:
	return 1.0 if total() == 0 else float(_done) / total()


## Simula por até `budget_ms`. Retorna true quando terminar.
func step(budget_ms: float) -> bool:
	var t0 := Time.get_ticks_usec()
	while _done < total():
		world.step_frame()
		_record()
		_done += 1
		if Time.get_ticks_usec() - t0 > budget_ms * 1000.0:
			break
	return _done >= total()


func _record() -> void:
	var poses := world.local_pose()
	if live:
		poses.append_array(world.still_pose())
	for e in poses:
		var id: String = e[0]
		if not _rec.has(id):
			_rec[id] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
			var p: Piece = project.pieces[id]
			var t := clip.track(id, "r")
			var r0 := p.rot if t == null else t.sample(start, p.rot)
			e[3] = r0 + angle_difference(r0, e[3])
		else:
			var last: float = _rec[id][2][-1]
			e[3] = last + angle_difference(last, e[3]) # rotação contínua (sem salto em ±180°)
		for i in 3:
			_rec[id][i].append(e[i + 1])


## Substitui as chaves x/y/r de `start` em diante. Retorna "" ou erro (sem alterar nada).
func apply() -> String:
	var skip := {}
	if live:
		for e in world.still_pose():
			skip[e[0]] = true
		for id in world.touched():
			skip.erase(id)
	var plan := []
	var loosen := 0.5 if live else 1.0
	while true:
		plan.clear()
		var err := _plan(plan, skip, loosen)
		if err == "":
			break
		if not live or loosen > 16.0 or not err.begins_with("Chaves"):
			return err
		loosen *= 2.0 # ao vivo não dá para repetir: simplifica mais
	var last := start
	for e in plan:
		last = maxi(last, start + (e[2] as PackedFloat32Array).size() - 1)
	clip.length = maxi(clip.length, last + 1)
	for e in plan:
		var t := clip.track(e[0], e[1], true)
		for f in t.times.duplicate():
			if f >= start and f <= last:
				t.remove_key(f)
		for k in e[3]:
			clip.set_key(e[0], e[1], start + k, e[2][k])
	return ""


func _plan(plan: Array, skip: Dictionary, loosen: float) -> String:
	var count := 0
	for id in _rec:
		if skip.has(id):
			continue
		for i in 3:
			var vals: PackedFloat32Array = _rec[id][i]
			for v in vals:
				if not is_finite(v):
					return "A simulação ficou instável"
			var keep := simplify(vals, (TOL_ROT if i == 2 else TOL_POS) * loosen)
			count += keep.size()
			plan.append([id, ["x", "y", "r"][i], vals, keep])
	if count > Limits.MAX_BAKE_KEYS:
		return "Chaves demais: use menos peças ou um clipe menor"
	return ""


## Índices das chaves necessárias para que a interpolação linear fique dentro
## de `tol` da curva original (Ramer-Douglas-Peucker, sem recursão).
static func simplify(vals: PackedFloat32Array, tol: float) -> PackedInt32Array:
	var n := vals.size()
	var keep := PackedInt32Array()
	if n == 0:
		return keep
	keep.append(0)
	if n == 1:
		return keep
	keep.append(n - 1)
	var stack := [Vector2i(0, n - 1)]
	while not stack.is_empty():
		var s: Vector2i = stack.pop_back()
		var worst := tol
		var at := -1
		for i in range(s.x + 1, s.y):
			var err := absf(vals[i] - lerpf(vals[s.x], vals[s.y], float(i - s.x) / (s.y - s.x)))
			if err > worst:
				worst = err
				at = i
		if at >= 0:
			keep.append(at)
			stack.append(Vector2i(s.x, at))
			stack.append(Vector2i(at, s.y))
	keep.sort()
	return keep

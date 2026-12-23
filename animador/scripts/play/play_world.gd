class_name PlayWorld
extends RefCounted
## O jogo, sem interface: as personagens, quem está sendo controlada e a
## gravação da cena. Recebe comandos e tempo; devolve a pose de cada peça.
## Usa cópias dos movimentos: jogar não muda o projeto, só apply() muda.

const PLAY_HEIGHT := 0.62     # altura máxima da personagem na folha: sobra lugar para pular
const REACH := 0.42           # alcance do soco, em alturas
const REC_SECONDS := 60
const TOL := [0.4, 0.4, 0.004, 0.003, 0.003] # erro aceito ao simplificar x, y, r, sx, sy

var project: AnimProject
var clip: AnimClip
var rig: Rig
var actors: Array[PlayActor] = []
var current := 0
var walk := 0.0
var crouch := false
var recording := false
var watching := false         # revendo a cena gravada
var start := 0
var frame := 0.0
var fps := 24                 # da gravação: linha do tempo vazia adota 24, senão vale a dela

var _who := {}                # id da peça -> PlayActor
var _still := AnimClip.new()  # clipe vazio: peça em repouso
var _rec := {}                # id -> [x[], y[], r[], sx[], sy[]]
var _looks := {}              # id -> [[opacidade...], [formas...]]
var _count := 0


## Retorna "" ou o motivo de não dar para jogar.
func setup(p: AnimProject, c: AnimClip, stage_rig: Rig, dir_name: String, at: int, selected := "") -> String:
	project = p
	clip = c
	rig = stage_rig
	start = at
	frame = at
	var pose_now := {}
	rig.solve(project, clip, frame, pose_now)
	var seen := {}
	var order := project.piece_order.duplicate()
	if project.pieces.has(selected):
		order.push_front(selected)
	for id in order:
		if seen.has(id):
			continue
		var ids := AnimApply.family(project, id)
		for k in ids:
			seen[k] = true
		# camada travada ou escondida é cenário, não personagem
		if ids.any(func(k): return project.is_piece_locked(k)) or not ids.any(func(k): return _shown(k)):
			continue
		var a := PlayActor.new()
		a.setup(project, dir_name, ids)
		a.pos.x = clampf((pose_now[ids[0]] as Transform2D).origin.x, 0.0, project.canvas.x)
		a.size = minf(1.0, project.canvas.y * PLAY_HEIGHT / maxf(a.height(), 1.0))
		_ground(a)
		a.set_customs(project.clips)
		actors.append(a)
		for k in ids:
			_who[k] = a
	if actors.is_empty():
		return "Nenhuma personagem para controlar: destrave ou mostre a camada dela"
	if not project.pieces.has(selected) or not _who.has(selected): # a mais completa primeiro
		for i in actors.size():
			if actors[i].ids.size() > actors[current].ids.size():
				current = i
	return ""


func _shown(id: String) -> bool:
	var i := project._layer_index((project.pieces[id] as Piece).layer_id)
	return (project.pieces[id] as Piece).visible and i >= 0 and project.layers[i].visible


func _floor(a: PlayActor) -> float:
	var h := float(project.canvas.y)
	return h * Backdrop.FLOOR if not project.scene in ["", Backdrop.PHOTO] else clampf(a.body.low, h * 0.6, h * 0.94)


func refresh_floor() -> void:
	for a in actors:
		_ground(a)


func _ground(a: PlayActor) -> void:
	a.ground = Ground.new(project.blocks, _floor(a))
	a.pos.y = a.ground.spawn(a.pos.x, a.height())


func actor() -> PlayActor:
	return actors[current]


## Passa o controle; durante a gravação, quem é escolhida sai da reprodução.
func select(i: int) -> void:
	if i < 0 or i >= actors.size():
		return
	watch(false)
	current = i
	if recording and not actors[i].replay:
		actors[i].touched = true
	elif recording:
		_take_over(actors[i])


func select_piece(id: String) -> bool:
	if not _who.has(id):
		return false
	select(actors.find(_who[id]))
	return true


## Movimentos do botão: os prontos (menos os que já têm tecla) e os da pessoa.
func choices() -> Array:
	var a := actor()
	var out := []
	for k in a.moves:
		if not k in ["andar", "agachar", "pulo", "soco"]:
			out.append(a.moves[k])
	out.append_array(a.customs)
	return out


func act(kind: String) -> void:
	actor().act(actor().moves.get(kind))


# ---------- tempo ----------
func advance(delta: float) -> void:
	delta = clampf(delta, 0.0, 0.1)
	if watching:
		frame += delta * clip.fps
		if frame >= clip.length - 1:
			watch(false)
		return
	if not recording:
		_step(delta)
		return
	while delta > 0.0 and recording: # um passo termina exatamente em cada frame gravado
		var rest := (floorf(frame + 0.0001) + 1.0 - frame) / fps
		var dt := minf(delta, rest)
		_step(dt)
		frame += dt * fps
		delta -= dt
		if dt >= rest - 0.000001:
			frame = roundf(frame)
			_capture()


func full() -> bool:
	return recording and (_count >= fps * REC_SECONDS or start + _count >= Limits.MAX_FRAMES)


func _step(delta: float) -> void:
	for i in actors.size():
		var a := actors[i]
		if a.replay:
			continue
		a.step(delta, walk if i == current else 0.0, crouch and i == current)
		if a.hit:
			a.hit = false
			_punch(a)


## Quem está na frente e perto cai.
func _punch(a: PlayActor) -> void:
	for b in actors:
		if b == a or b.replay:
			continue
		var gap := (b.pos.x - a.pos.x) * a.dir
		if absf(b.pos.y - a.pos.y) < a.height() * 0.5 and gap > 0.0 and gap < a.height() * REACH + b.height() * 0.15:
			b.touched = true
			b.knock(a.dir)


func pose(out: Dictionary) -> void:
	rig.solve(project, clip, frame, out) # cenário e quem segue a animação
	for a in actors:
		if not a.replay:
			a.pose(out)


## Animação de onde saem a opacidade e a forma da malha de cada peça.
func clip_of(id: String) -> AnimClip:
	var a: PlayActor = _who.get(id)
	if a == null or a.replay:
		return clip
	return a.current().clip if a.current() != null and a.current().custom else _still


func frame_of(id: String) -> float:
	var a: PlayActor = _who.get(id)
	return frame if a == null or a.replay or a.current() == null else a._t


## Peças em ordem, com os braços na frente de quem já fez um movimento que pede isso.
func order() -> Array[String]:
	var saved := {}
	for a in actors:
		if a.front_on:
			for id in a.front:
				saved[id] = (project.pieces[id] as Piece).z
				(project.pieces[id] as Piece).z = a.front[id]
	var out := project.draw_order()
	for id in saved:
		(project.pieces[id] as Piece).z = saved[id]
	return out


# ---------- gravar ----------
func watch(on: bool) -> void:
	if recording or on == watching:
		return
	watching = on
	frame = start
	for a in actors:
		a.replay = on


## As outras personagens que já têm animação daqui em diante tocam junto: dá
## para gravar uma cena com uma personagem de cada vez.
func record() -> void:
	watch(false)
	recording = true
	frame = start
	fps = 24 if clip.tracks.is_empty() else clip.fps
	_rec.clear()
	_looks.clear()
	_count = 0
	for i in actors.size():
		var a := actors[i]
		a.touched = i == current
		a.replay = i != current and a.ids.any(func(id):
			var f := clip.key_frames(id)
			return not f.is_empty() and f[-1] > start)
	_capture()


func stop() -> void:
	recording = false
	for a in actors:
		if a.replay:
			_take_over(a)
	frame = start


func _take_over(a: PlayActor) -> void:
	var now := {}
	rig.solve(project, clip, frame, now)
	a.pos.x = clampf((now[a.root] as Transform2D).origin.x, 0.0, project.canvas.x)
	var low := -INF
	for id in a.body.hull:
		for v in (now[id] as Transform2D) * (a.body.hull[id] as PackedVector2Array):
			low = maxf(low, v.y)
	a.pos.y = minf(low, a.ground.floor_y) if not a.ground.empty else a.ground.floor_y
	a.replay = false
	if recording: # o que ela já fez nesta cena fica; grava daqui em diante
		a.touched = true


func _capture() -> void:
	for a in actors:
		var vals := a.values()
		for id in a.ids:
			if not _rec.has(id):
				_rec[id] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
				_looks[id] = [PackedFloat32Array(), []]
			var v: PackedFloat32Array = vals[id]
			var tr: Dictionary = clip.tracks.get(id, {}) if a.replay else {}
			for i in 5:
				var list: PackedFloat32Array = _rec[id][i]
				var x := v[i]
				if a.replay:
					var t: Track = tr.get(AnimClip.PROPS[i])
					var p: Piece = project.pieces[id]
					x = [p.pos.x, p.pos.y, p.rot, p.scl.x, p.scl.y][i]
					x = x if t == null else t.sample(start + _count, x)
				if i == 2 and not list.is_empty(): # volta inteira não vira giro ao contrário
					x = list[-1] + wrapf(x - list[-1], -PI, PI)
				list.append(x)
				_rec[id][i] = list
			var op: PackedFloat32Array = _looks[id][0]
			op.append(PieceOps.opacity(clip_of(id), project.pieces[id], frame_of(id)))
			_looks[id][0] = op
			(_looks[id][1] as Array).append(MeshOps.shape_at(clip_of(id), id, frame_of(id)))
	_count += 1


## Escreve a cena no clipe, de `start` em diante. Só mexe em quem foi controlada
## ou atingida. Retorna "" ou erro (sem alterar nada).
func apply() -> String:
	var who := actors.filter(func(a): return a.touched)
	if _count < 2 or who.is_empty():
		return "Cena curta demais"
	var plan := []
	var loosen := 1.0
	while true:
		plan = []
		var keys := 0
		for a in who:
			var cuts := _turns(a)
			for id in a.ids:
				for i in 5:
					var vals: PackedFloat32Array = _rec[id][i]
					for x in vals:
						if not is_finite(x):
							return "A gravação ficou inválida"
					var k := _keys(vals, TOL[i] * loosen, cuts)
					keys += k.size()
					plan.append([id, AnimClip.PROPS[i], vals, k, cuts])
		if keys <= Limits.MAX_BAKE_KEYS:
			break
		loosen *= 2.0
		if loosen > 32.0:
			return "Cena longa demais para tantas peças"
	var last := start + _count - 1
	var others := 0
	for id in clip.tracks:
		if not _who.has(id) or not (_who[id] as PlayActor).touched:
			var f := clip.key_frames(id)
			others = maxi(others, (f[-1] if not f.is_empty() else 0) + 1)
	clip.fps = fps
	clip.length = maxi(clip.length, last + 1)
	for a in who:
		for id in a.ids:
			_clear(id)
	for e in plan:
		var vals: PackedFloat32Array = e[2]
		var had := clip.track(e[0], e[1]) != null # chaves de antes de `start`
		if not had and e[3].size() == 1 and is_equal_approx(vals[0], _rest(e[0], e[1])):
			continue # parada no repouso: não precisa de chave
		if not had and start > 0:
			clip.set_key(e[0], e[1], start - 1, _rest(e[0], e[1]))
		for k in e[3]:
			clip.set_key(e[0], e[1], start + k, vals[k], Track.Interp.STEP if e[4].has(k) else Track.Interp.LINEAR)
	for a in who:
		for id in a.ids:
			_write_look(id)
		if a.front_on:
			for id in a.front:
				(project.pieces[id] as Piece).z = a.front[id]
	clip.length = maxi(last + 1, others)
	return ""


func _rest(id: String, prop: String) -> float:
	var p: Piece = project.pieces[id]
	return {"x": p.pos.x, "y": p.pos.y, "r": p.rot, "sx": p.scl.x, "sy": p.scl.y}[prop]


## Frames em que a personagem vira de lado: a troca é instantânea, sem achatar.
func _turns(a: PlayActor) -> Dictionary:
	var out := {}
	var sx: PackedFloat32Array = _rec[a.root][3]
	for i in range(1, sx.size()):
		if sx[i] * sx[i - 1] < 0.0:
			out[i - 1] = true
	return out


## Chaves de cada trecho entre viradas; uma curva parada fica com uma chave só.
static func _keys(vals: PackedFloat32Array, tol: float, cuts: Dictionary) -> PackedInt32Array:
	var lo := vals[0]
	var hi := vals[0]
	for v in vals:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	if hi - lo < 0.00001:
		return PackedInt32Array([0])
	var out := PackedInt32Array()
	var a := 0
	var ends := cuts.keys()
	ends.append(vals.size() - 1)
	for b: int in ends:
		for k in PhysicsBaker.simplify(vals.slice(a, b + 1), tol):
			out.append(a + k)
		a = b + 1
	return out


## Tira as chaves de `start` em diante e segura a pose de antes.
func _clear(id: String) -> void:
	if not clip.tracks.has(id):
		return
	for prop in clip.tracks[id].keys():
		var t: Track = clip.tracks[id][prop]
		if start > 0 and not t.has_key(start - 1) and t.times[0] < start:
			var v: Variant = (t as DeformTrack).sample_shape(start - 1) if prop == "m" else t.sample(start - 1, 0.0)
			clip.set_key(id, prop, start - 1, v)
		for f in t.times.duplicate():
			if f >= start:
				t.remove_key(f)
		if t.is_empty():
			clip.tracks[id].erase(prop)
	if clip.tracks[id].is_empty():
		clip.tracks.erase(id)


## Opacidade e deformação, só se a animação da pessoa usou.
func _write_look(id: String) -> void:
	var op: PackedFloat32Array = _looks[id][0]
	var before := -1.0
	var rest: float = (project.pieces[id] as Piece).opacity
	var had := clip.track(id, "o") != null
	if had or Array(op).any(func(v): return absf(v - rest) > 0.001):
		if not had and start > 0:
			clip.set_key(id, "o", start - 1, rest, Track.Interp.STEP)
		for k in op.size():
			if op[k] != before:
				clip.set_key(id, "o", start + k, op[k], Track.Interp.STEP)
				before = op[k]
	var shapes: Array = _looks[id][1]
	if clip.track(id, "m") != null or shapes.any(func(s): return not s.is_empty()):
		var mesh := (project.pieces[id] as Piece).mesh
		if mesh == null:
			return
		var last: Variant = null
		if clip.track(id, "m") == null and start > 0:
			var flat := PackedVector2Array()
			flat.resize(mesh.count())
			clip.set_key(id, "m", start - 1, flat)
		for k in shapes.size():
			var s: PackedVector2Array = shapes[k]
			if s.is_empty():
				s = PackedVector2Array()
				s.resize(mesh.count())
			if last == null or s != last:
				if last != null and clip.track(id, "m").times[-1] < start + k - 1:
					clip.set_key(id, "m", start + k - 1, last)
				clip.set_key(id, "m", start + k, s)
				last = s

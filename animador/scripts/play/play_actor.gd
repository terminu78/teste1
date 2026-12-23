class_name PlayActor
extends RefCounted
## Uma personagem no modo de jogo. Cada movimento é um clipe montado uma única
## vez; por quadro só se amostram as curvas. Nunca altera o projeto: posição,
## tamanho e lado ficam aqui e são somados à peça raiz.

const BLEND := 0.12          # s para passar de um movimento a outro
const WALK_RATE := 1.25      # passo um pouco mais rápido que na animação
const LOOPS := ["andar", "twerk", "passinho"]
const FIRM := ["pulo", "soco", "queda"]   # vão até o fim: andar não interrompe
const STEP := 0.2             # degrau que sobe andando, em alturas
const GRAVITY := 5.2          # queda livre, em alturas por s²
const CLIMB := 3.0            # rapidez ao subir degrau, em alturas por s
const FALL_FRAME := 26.0      # pose do pulo usada ao cair de um lugar alto
const HIT_FRAME := 11.0      # soco: braço esticado
## Trecho usado no jogo e velocidade: responde logo ao botão.
const PARTS := {"pulo": [4, 34, 1.1], "soco": [5, 30, 1.4]}
const NAMES := {"twerk": "Twerk", "passinho": "Passinho", "espacate": "Espacate", "queda": "Cair", "arremesso": "Arremessada"}


class Move:
	var kind := ""
	var label := ""
	var model := {}
	var clip: AnimClip       # null até o primeiro uso
	var from := 0.0
	var to := 0.0
	var rate := 1.0
	var hold := -1.0         # frame em que para enquanto o botão estiver apertado
	var loop := false
	var custom := false


var project: AnimProject
var body: AnimApply.Body
var root := ""
var ids: Array = []
var title := ""
var moves := {}              # tipo -> Move
var customs: Array[Move] = []
var view := ""
var pos := Vector2.ZERO      # x da raiz e y do chão, na folha
var dir := 1.0
var size := 1.0
var replay := false          # segue a animação do projeto (gravação em camadas)
var touched := false         # foi controlada ou atingida nesta gravação
var front := {}              # braços que passam para a frente: id -> z
var front_on := false
var hit := false             # o soco chegou ao ponto de acertar

var ground := Ground.new([], 0.0)
var falling := false
var _speed_y := 0.0
var _air := PackedFloat32Array() # pulo: altura dos pés em cada frame
var _native := 1.0           # lado para onde a personagem está desenhada
var _simple := false         # sem corpo reconhecido: a peça se move inteira
var _now: Move
var _t := 0.0
var _time := 0.0
var _local := {}             # id -> [x, y, r, sx, sy] sem posição, lado nem tamanho
var _old := {}               # pose de onde vem a transição
var _mix := 1.0


func setup(p: AnimProject, dir_name: String, family: Array) -> void:
	project = p
	ids = family
	root = ids[0]
	body = AnimApply.measure(p, dir_name, ids)
	view = ViewGuess.of_character(p, root)
	_native = -1.0 if view == "lado_e" else 1.0
	dir = _native
	_simple = body.parts.size() < 3
	title = (p.pieces[root] as Piece).name if ids.size() == 1 else "Personagem de %d peças" % ids.size()
	if not _simple:
		front = AnimApply.front_z(body) if view != "costas" else {}
		for m in ModelLibrary.animations(view):
			_register((m["id"] as String).get_slice("_", 1), m)
	else:
		for k in ["andar", "agachar", "pulo", "soco", "twerk", "queda"]:
			_register(k, {})
	pos = Vector2((p.pieces[root] as Piece).pos.x, body.low)
	step(0.0, 0.0, false)


func height() -> float:
	return (body.low - body.high) * size


func _register(kind: String, model: Dictionary) -> void:
	var m := Move.new()
	m.kind = kind
	m.label = NAMES.get(kind, kind.capitalize())
	m.model = model
	m.loop = kind in LOOPS
	moves[kind] = m


## Animações da pessoa: a do projeto e as guardadas, se mexem nesta personagem.
func set_customs(clips: Array) -> void:
	customs.clear()
	for c: AnimClip in clips:
		var first := Limits.MAX_FRAMES
		var last := -1
		for id in ids:
			var f := c.key_frames(id)
			if not f.is_empty():
				first = mini(first, f[0])
				last = maxi(last, f[-1])
		if last <= first:
			continue
		var m := Move.new()
		m.custom = true
		m.kind = "minha"
		m.label = c.name
		m.clip = AnimClip.from_dict(c.to_dict()) # cópia: gravar não muda o que está tocando
		m.from = first
		m.to = last
		m.loop = c.loop
		customs.append(m)


func _ready_move(m: Move) -> void:
	if m.clip != null:
		return
	m.clip = AnimApply.clip_for(body, view, m.model) if not _simple else _whole(m.kind)
	m.to = m.clip.length - 1
	if PARTS.has(m.kind):
		m.from = PARTS[m.kind][0]
		m.to = PARTS[m.kind][1]
		m.rate = PARTS[m.kind][2]
	if m.kind == "agachar":
		m.hold = float(m.model.get("hold", 14))
		m.rate = 1.6
	elif m.kind == "andar":
		m.rate = WALK_RATE


## Movimentos de quem é uma imagem só: pulinhos, inclinação e achatamento.
func _whole(kind: String) -> AnimClip:
	var c := AnimClip.new()
	c.fps = 24
	var h := body.low - body.high
	var p: Piece = project.pieces[root]
	# frame, x, y (alturas), giro em graus, escala x, escala y
	var keys: Array = {
		"andar": [[0, 0, 0, -5, 1, 1], [6, 0, -.05, 0, .99, 1.02], [12, 0, 0, 5, 1, 1], [18, 0, -.05, 0, .99, 1.02], [23, 0, 0, -5, 1, 1]],
		"agachar": [[0, 0, 0, 0, 1, 1], [10, 0, 0, 0, 1.12, .7], [24, 0, 0, 0, 1.12, .7], [35, 0, 0, 0, 1, 1]],
		"pulo": [[0, 0, 0, 0, 1, 1], [8, 0, 0, 0, 1.08, .85], [19, 0, -.42, 0, .97, 1.05], [28, 0, 0, 0, 1.08, .88], [39, 0, 0, 0, 1, 1]],
		"soco": [[0, 0, 0, 0, 1, 1], [8, -.06, 0, -10, 1, 1], [11, .16, 0, 14, 1.05, .98], [18, .14, 0, 11, 1, 1], [35, 0, 0, 0, 1, 1]],
		"twerk": [[0, 0, 0, 0, 1.04, .95], [6, -.03, -.03, -6, 1, 1.02], [12, 0, 0, 0, 1.04, .95], [18, .03, -.03, 6, 1, 1.02], [23, 0, 0, 0, 1.04, .95]],
		"queda": [[0, 0, 0, 0, 1, 1], [12, -.1, 0, -25, 1, 1], [22, -.3, 0, -88, 1, 1], [26, -.34, -.03, -84, 1, 1], [30, -.36, 0, -88, 1, 1], [59, -.36, 0, -88, 1, 1]],
	}[kind]
	c.length = int(keys[-1][0]) + 1
	var pivot := p.pos
	for k in keys:
		var xf := Transform2D(deg_to_rad(k[3]) * _native, Vector2(k[4], k[5]), 0.0, Vector2.ZERO)
		var low := -INF
		for id in body.hull:
			for v in (body.rest[id] as Transform2D) * (body.hull[id] as PackedVector2Array):
				low = maxf(low, (xf * (v - pivot)).y)
		var y: float = body.low - low + k[2] * h
		for q in [["x", pivot.x + k[1] * h * _native], ["y", y], ["r", p.rot + deg_to_rad(k[3]) * _native], ["sx", p.scl.x * k[4]], ["sy", p.scl.y * k[5]]]:
			c.set_key(root, q[0], k[0], q[1], Track.Interp.EASE)
	return c


# ---------- comandos ----------
func busy() -> bool:
	return _now != null and _now.kind in FIRM


func doing() -> String:
	return "" if _now == null else _now.kind


func current() -> Move:
	return _now


## Pulo, soco, dança ou animação da pessoa. O mesmo de novo para (se repete).
func act(m: Move) -> void:
	if m == null or busy():
		return
	if m == _now and (m.loop or m.custom):
		_start(null)
	else:
		_start(m)


## Levou um soco que empurra para `from_dir` (-1 = esquerda, 1 = direita).
func knock(from_dir: float) -> void:
	if doing() == "queda" or not moves.has("queda"):
		return
	_start(moves["queda"])
	# de lado cai de costas; de frente a queda vai para onde a personagem olha
	dir = -from_dir if ViewGuess.is_side(view) or _simple else from_dir


func _start(m: Move) -> void:
	_settle()
	_old = _local.duplicate()
	_mix = 0.0
	if m != null:
		_ready_move(m)
		_t = m.from
		if not m.custom and m.model.has("z"):
			front_on = true
	_now = m
	hit = false


## O que o movimento andou vira posição (queda, arremesso, animação da pessoa).
func _settle() -> void:
	if _now == null or not _local.has(root) or (_now.loop and not _now.custom):
		return
	var v: PackedFloat32Array = _local[root]
	var home := (project.pieces[root] as Piece).pos.x
	var dx := (v[0] - home) * size * dir * _native
	pos.x = ground.slide(pos.x, dx, pos.y, height(), STEP * height())
	v[0] = home
	v[1] += _lift() / size # quem estava caindo: a pose fica onde está
	falling = false
	_local[root] = v


## `walk` = -1, 0 ou 1.
func step(delta: float, walk: float, crouch: bool) -> void:
	_time += delta
	_mix = minf(1.0, _mix + delta / BLEND)
	var free := not busy()
	if free and crouch and moves.has("agachar"):
		if doing() != "agachar":
			_start(moves["agachar"])
	elif free and walk != 0.0:
		if doing() != "andar":
			_start(moves["andar"])
		dir = signf(walk) # depois de _start, que fecha o movimento anterior no lado antigo
	elif doing() in ["andar", "agachar"]:
		_start(null)
	if doing() == "andar":
		_walk(dir * _speed() * delta)
	elif doing() == "pulo" and walk != 0.0:
		_walk(walk * _speed() * 1.3 * delta)
	var height0 := _height()
	if falling:
		_t = FALL_FRAME
	elif _now != null:
		var before := _t
		_t += delta * _now.clip.fps * _now.rate
		if _now.kind == "soco" and before < HIT_FRAME and _t >= HIT_FRAME:
			hit = true
		if _now.hold >= 0.0:
			_t = minf(_t, _now.hold)
		elif _now.loop and _t >= _now.to + 1.0:
			_wrap()
		elif not _now.loop and _t >= _now.to:
			_t = _now.to
			_sample()
			_start(null)
	pos.x = clampf(pos.x, 0.0, project.canvas.x)
	_sample()
	_stand(delta, height0)


func _walk(dx: float) -> void:
	pos.x = ground.slide(pos.x, dx, pos.y - _height(), height(), STEP * height())


## Altura dos pés sobre pos.y durante o pulo.
func _height() -> float:
	return _air_at(_t) if doing() == "pulo" and not falling else 0.0


func _air_at(t: float) -> float:
	if _air.is_empty():
		var c: AnimClip = moves["pulo"].clip
		var out := {}
		for f in c.length:
			body.rig.solve(project, c, f, out)
			var low := -INF
			for id in body.hull:
				for v in (out[id] as Transform2D) * (body.hull[id] as PackedVector2Array):
					low = maxf(low, v.y)
			_air.append(maxf(0.0, body.low - low))
	var i := clampi(int(t), 0, _air.size() - 1)
	return lerpf(_air[i], _air[mini(i + 1, _air.size() - 1)], clampf(t - i, 0.0, 1.0)) * size


## Caindo, pos.y são os pés: desconta a altura que já vem na pose do pulo.
func _lift() -> float:
	return _air_at(_t) * _mix * _mix * (3.0 - 2.0 * _mix) if falling else 0.0


## Chão, blocos e rampas: sobe degraus, cai das beiradas e pousa.
func _stand(delta: float, height0: float) -> void:
	if ground.empty and pos.y == ground.floor_y and not falling:
		return
	var reach := STEP * height()
	if falling:
		var from := pos.y
		_speed_y = minf(_speed_y + GRAVITY * height() * delta, height() * 5.0)
		pos.y += _speed_y * delta
		var y := ground.top(pos.x, from, reach) # pé um pouco abaixo da beirada: sobe
		if pos.y >= y:
			_land(y)
		return
	if doing() == "pulo":
		var now := _height()
		var feet := pos.y - now
		if now > height0 and ground.ceiling(pos.x, pos.y - height0 - height(), feet - height()):
			_drop(feet, 0.0)
		elif now < height0:
			var y := ground.top(pos.x, pos.y - height0, reach)
			if y < pos.y and feet >= y:
				_land(y)
			elif y > pos.y + reach and now < height() * 0.1:
				_drop(feet, (height0 - now) / maxf(delta, 0.001))
		return
	var y := ground.top(pos.x, pos.y, reach)
	if y > pos.y + reach:
		_drop(pos.y, 0.0)
	else:
		pos.y = move_toward(pos.y, y, CLIMB * height() * delta)


func _drop(feet: float, speed: float) -> void:
	if not moves.has("pulo"):
		pos.y = ground.top(pos.x, feet, 1.0)
		return
	var gap := pos.y - feet # quanto a pose atual já está acima de pos.y
	_start(moves["pulo"])
	var o: PackedFloat32Array = (_old[root] as PackedFloat32Array).duplicate()
	o[1] += gap / size
	_old[root] = o
	_t = FALL_FRAME
	pos.y = feet
	_speed_y = speed
	falling = true
	_sample()


func _land(y: float) -> void:
	_settle()
	var v: PackedFloat32Array = _local[root]
	v[1] += (pos.y - y) / size
	_local[root] = v
	pos.y = y
	_now = null
	_start(null)
	_sample()


func _wrap() -> void:
	if _now.custom: # se a animação anda, continua de onde chegou
		_t = _now.to
		_sample()
		_settle()
	_t = _now.from + fmod(_t - _now.from, _now.to + 1.0 - _now.from) if not _now.custom else _now.from


## Folha por segundo: o pé de apoio fica parado no chão.
func _speed() -> float:
	var m: Move = moves["andar"]
	_ready_move(m)
	if not m.model.has("step"):
		return height() * 0.6
	return float(m.model["step"]) * AnimApply.scale_of(body, m.model) * size * m.clip.fps * m.rate / m.clip.length


# ---------- pose ----------
func _sample() -> void:
	for id in ids:
		var p: Piece = project.pieces[id]
		var v := PackedFloat32Array([p.pos.x, p.pos.y, p.rot, p.scl.x, p.scl.y])
		if _now != null:
			var tr: Dictionary = _now.clip.tracks.get(id, {})
			for i in 5:
				var t: Track = tr.get(AnimClip.PROPS[i])
				if t == null:
					continue
				v[i] = t.sample(minf(_t, _now.to), v[i])
				if _now.loop and _t > _now.to and not _now.custom: # emenda do fim com o começo
					var first := t.sample(_now.from, v[i])
					v[i] += (wrapf(first - v[i], -PI, PI) if i == 2 else first - v[i]) * (_t - _now.to)
		elif id == root: # parada: respira
			var s := 1.0 + 0.008 * sin(_time * 3.2)
			v[4] *= s
			v[1] -= (body.low - p.pos.y) * (s - 1.0)
		if id == root and _now != null and _now.custom:
			_center(v, p)
		if _mix < 1.0 and _old.has(id):
			var o: PackedFloat32Array = _old[id]
			var w := _mix * _mix * (3.0 - 2.0 * _mix)
			for i in 5:
				v[i] = v[i] + (wrapf(o[i] - v[i], -PI, PI) if i == 2 else o[i] - v[i]) * (1.0 - w)
		_local[id] = v


## A animação da pessoa começa em qualquer lugar da folha (e em qualquer tamanho,
## se foi gravada no jogo): aqui ela parte do lugar e do tamanho atuais.
func _center(v: PackedFloat32Array, p: Piece) -> void:
	var tr: Dictionary = _now.clip.tracks.get(root, {})
	var first := func(prop: String, rest: float) -> float: return (tr[prop] as Track).sample(_now.from, rest) if tr.has(prop) else rest
	var k: float = absf(first.call("sx", p.scl.x) / p.scl.x) if p.scl.x != 0.0 else 1.0
	if k < 0.01 or absf(k - 1.0) < 0.01:
		k = 1.0
	v[0] = p.pos.x + (v[0] - first.call("x", p.pos.x)) / k
	if k != 1.0:
		v[1] = p.pos.y + (v[1] - first.call("y", p.pos.y)) / k
	v[3] /= k
	v[4] /= k


## Valores que iriam para as chaves: [x, y, r, sx, sy] de cada peça.
func values() -> Dictionary:
	var out := {}
	var flip := dir * _native
	for id in ids:
		var v: PackedFloat32Array = (_local[id] as PackedFloat32Array).duplicate()
		var p: Piece = project.pieces[id]
		if id == root:
			v[0] = pos.x + (v[0] - p.pos.x) * size * flip
			v[1] = pos.y + (v[1] - body.low) * size + _lift()
		if id == root or not p.inherit_rotation: # quem não herda do master precisa virar sozinho
			v[2] *= flip
			v[3] *= size * flip
			v[4] *= size
		out[id] = v
	return out


func pose(out: Dictionary) -> void:
	var vals := values()
	for id in ids:
		var v: PackedFloat32Array = vals[id]
		var p: Piece = project.pieces[id]
		var at := Vector2(v[0], v[1])
		if id == root:
			out[id] = Transform2D(v[2], Vector2(v[3], v[4]), 0.0, at)
		else:
			var up: Transform2D = out[p.parent_id]
			if p.inherit_rotation:
				out[id] = up * Transform2D(v[2], Vector2(v[3], v[4]), 0.0, at)
			else:
				out[id] = Transform2D(v[2], Vector2(v[3], v[4]), 0.0, up * at)

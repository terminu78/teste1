class_name PhysicsWorld
extends RefCounted
## Física 2D própria (corpos rígidos retangulares, método XPBD) em passo fixo:
## a prévia e a gravação em chaves dão exatamente o mesmo resultado.
##
## Cada peça vira um nó de um destes tipos:
##  KIN    - segue a animação; empurra os outros, mas nunca é empurrada.
##  DYN    - `physics` ligado: cai, colide e, se não for `loose`, fica presa ao master.
##  ATTACH - sem física, mas slave de uma DYN: acompanha o master, não colide.
##
## Peça colada (`glued`) faz parte do corpo do master: soma massa e contorno.
## Pontos extras de parafuso (Screw.pins) unem dois corpos que já têm master.
## `grab` puxa uma peça com o dedo: as DYN por uma mola; as outras, marionete,
## giram na âncora (a raiz anda) e ficam onde foram deixadas.
##
## Só colidem peças cujas camadas permitem (AnimProject.can_collide).
## Pares que já começam sobrepostos (braço sobre o tronco) só passam a colidir
## depois de se separarem; sem isso o personagem "explodiria" no início.

enum { KIN, DYN, ATTACH }

const HZ := 240.0
const MAX_TICKS_PER_ADVANCE := 12  # em aparelho lento a física atrasa, mas não trava
const BROAD_EVERY := 4             # ticks entre buscas de pares próximos
const MAX_SPEED := 5000.0          # px/s; evita atravessar peças
const MAX_SPIN := 40.0             # rad/s
const MAX_PUSH := 4.0              # px por tick ao desfazer sobreposição
const CONTACT_ITERATIONS := 3
const BOUNCE_SPEED := -40.0         # px/s; impactos mais lentos não quicam
const LINEAR_DAMP := 0.2
const ANGULAR_DAMP := 0.8
const STIFF_HZ := 12.0             # frequência da "mola" com firmeza 1
const GRAB_HZ := 5.0               # mola do dedo
const FOLLOW := 0.15               # marionete: fração do caminho por tick
const PIN_ITERATIONS := 4
const MAX_WALLS := 6               # paredes conferidas por peça
const WALL_COL := 96.0             # largura das colunas de paredes


class Body:
	var pos := Vector2.ZERO
	var ang := 0.0
	var ppos := Vector2.ZERO
	var pang := 0.0
	var vel := Vector2.ZERO
	var om := 0.0
	var im := 0.0            # massa inversa (0 = não é empurrado)
	var ii := 0.0            # inércia inversa
	var half := Vector2.ONE
	var rel := Transform2D.IDENTITY # transformação da peça vista do corpo
	# corpo com peças coladas: um contorno por peça, que acompanha o dono
	var shapes: Array[Body] = []
	var owner: Body
	var off := Vector2.ZERO
	var turn := 0.0

	func follow() -> void:
		pos = owner.pos + off.rotated(owner.ang)
		ang = owner.ang + turn
		vel = owner.vel

	func xf() -> Transform2D:
		return Transform2D(ang, pos) * rel


class Nd:
	var id := ""
	var piece: Piece
	var kind := KIN
	var parent := -1
	var tracks := {}
	var local := Transform2D.IDENTITY
	var g := Transform2D.IDENTITY
	var moved := false
	var body: Body           # null em ATTACH
	var carrier: Body        # corpo que carrega este nó
	# articulação (só DYN presa)
	var jointed := false
	var anchor := Vector2.ZERO
	var target := 0.0
	# marionete: quanto a pessoa mexeu além da animação
	var touched := false
	var shift := Vector2.ZERO
	var spin := 0.0

	func sticks() -> bool:
		return piece.glued and parent >= 0


class Contact:
	var a: Body              # empurrado no sentido de n
	var b: Body
	var p := Vector2.ZERO
	var n := Vector2.ZERO
	var depth := 0.0
	var lambda := 0.0
	var vn := 0.0
	var a0 := Vector3.ZERO   # (x, y, ângulo) na detecção
	var b0 := Vector3.ZERO

	## Profundidade atual: a da detecção menos o que os corpos já se afastaram.
	func now() -> float:
		var da := Vector2(a.pos.x - a0.x, a.pos.y - a0.y).dot(n) + (a.ang - a0.z) * (p - a.pos).cross(n)
		var db := Vector2(b.pos.x - b0.x, b.pos.y - b0.y).dot(n) + (b.ang - b0.z) * (p - b.pos).cross(n)
		return depth - da + db


var frame := 0.0
var limit := 0                     # frame em que termina (0 = fim do clipe)
var on_frame := Callable()         # chamada a cada frame inteiro (gravação ao vivo)
var dynamic_count := 0

var _nodes: Array[Nd] = []
var _dyn: Array[Nd] = []
var _pairs: Array = []        # [Body, Body, ativo]
var _near: Array = []
var _contacts: Array[Contact] = []
var _static := Body.new()
var _walls := {}              # coluna da folha -> contornos do modo construção (fixos)
var _free := {}               # [corpo, parede] que começaram sobrepostos: só colidem depois de se separar
var _near_walls: Array = []
var _pins: Array = []         # [Body, ponto local, Body, ponto local]
var _grabs := {}              # dedo -> [Nd, ponto local, alvo]
var _index := {}
var _cfg: PhysicsSettings
var _canvas := Vector2.ZERO
var _length := 1
var _start := 0
var _ticks := 0
var _per_frame := 1
var _h := 1.0 / HZ
var _acc := 0.0


## Monta o mundo na pose do frame `at`. Retorna "" ou mensagem de erro.
func setup(project: AnimProject, clip: AnimClip, at: int) -> String:
	var rig := Rig.new()
	var err := rig.rebuild(project)
	if err != "":
		return err
	_cfg = project.physics
	_canvas = Vector2(project.canvas)
	_length = clip.length
	_start = clampi(at, 0, clip.length - 1)
	frame = float(_start)
	_per_frame = maxi(1, ceili(HZ / clip.fps))
	_h = 1.0 / (clip.fps * _per_frame)
	var index := {}
	for id in rig.order:
		var n := Nd.new()
		n.id = id
		n.piece = project.pieces[id]
		n.tracks = clip.tracks.get(id, {})
		n.parent = index.get(n.piece.parent_id, -1)
		n.local = _eval(n)
		var par: Nd = _nodes[n.parent] if n.parent >= 0 else null
		n.g = _compose(par, n)
		var degenerate := absf(n.g.determinant()) < 0.000001
		var stuck := par != null and n.sticks()
		if n.piece.physics and not stuck and not project.is_piece_locked(id) and not degenerate:
			n.kind = DYN
		elif par != null and par.kind != KIN:
			n.kind = ATTACH
		if n.kind == ATTACH:
			n.carrier = par.carrier
		else:
			n.body = _make_body(n)
			n.carrier = n.body
		if n.kind == DYN:
			n.jointed = par != null and not n.piece.loose
			_dyn.append(n)
		index[id] = _nodes.size()
		_nodes.append(n)
	_index = index
	dynamic_count = _dyn.size()
	if dynamic_count > Limits.MAX_DYNAMIC:
		return "Máximo de %d peças com física" % Limits.MAX_DYNAMIC
	_join_glued()
	_build_pairs(project)
	_build_pins(project)
	_build_walls(project)
	return ""


func finished() -> bool:
	return frame >= (limit if limit > 0 else _length)


## Avança em tempo real (prévia).
func advance(delta: float) -> void:
	_acc += delta
	var n := 0
	while _acc >= _h and not finished():
		if n >= MAX_TICKS_PER_ADVANCE:
			_acc = 0.0
			break
		_acc -= _h
		_tick()
		n += 1


## Avança exatamente um frame da animação (gravação).
func step_frame() -> void:
	for i in _per_frame:
		_tick()


## Avança a parte `i` de `n` de um frame; as n partes somam exatamente step_frame().
func step_part(i: int, n: int) -> void:
	for t in range(_per_frame * i / n, _per_frame * (i + 1) / n):
		_tick()


## Escreve em `out` a Transform2D global de cada peça.
func pose(out: Dictionary) -> void:
	out.clear()
	for n in _nodes:
		if n.kind == ATTACH:
			n.g = _compose(_nodes[n.parent], n)
		out[n.id] = n.g


## Pose local (relativa ao master) das peças com física: [[id, x, y, rot], ...]
func local_pose() -> Array:
	pose({})
	var out := []
	for n in _dyn:
		var pos := n.g.origin
		var axis := n.g.x
		if n.parent >= 0:
			var pg := _nodes[n.parent].g
			if absf(pg.determinant()) < 0.000001:
				continue
			var inv := pg.affine_inverse()
			pos = inv * pos
			if n.piece.inherit_rotation:
				axis = inv.basis_xform(axis)
		out.append([n.id, pos.x, pos.y, axis.angle() + (PI if n.local.x.dot(Vector2.from_angle(_rot_of(n))) < 0.0 else 0.0)])
	return out


## Pose local das peças sem física, com o que a pessoa mexeu: [[id, x, y, rot], ...]
func still_pose() -> Array:
	var out := []
	for n in _nodes:
		if n.kind != DYN and not n.sticks():
			out.append([n.id, n.local.origin.x, n.local.origin.y, _rot_of(n) + n.spin])
	return out


## Peças sem física que a pessoa mexeu.
func touched() -> Array:
	return _nodes.filter(func(n): return n.touched).map(func(n): return n.id)


# ---------- dedo ----------
## `key` identifica o dedo: dá para puxar várias peças ao mesmo tempo.
func grab(key: int, id: String, point: Vector2) -> bool:
	if not _index.has(id):
		return false
	var n := _nodes[_index[id]]
	while n.sticks():
		n = _nodes[n.parent]
	# marionete: o tronco firme leva a raiz, senão o corpo só se esticaria
	if n.kind == DYN and n.jointed and n.piece.stiffness >= 0.6 and _nodes[n.parent].kind == KIN and _nodes[n.parent].parent < 0:
		n = _nodes[n.parent]
	# tocar em cima da âncora não gira nada: puxa quem segura a peça
	while n.kind != DYN and n.parent >= 0 and point.distance_to(n.g.origin) < 12.0:
		n = _nodes[n.parent]
	var at := Vector2.ZERO
	if n.kind == DYN:
		at = (point - n.body.pos).rotated(-n.body.ang)
	elif absf(n.g.determinant()) < 0.000001:
		return false
	else:
		at = n.g.affine_inverse() * point
	_grabs[key] = [n, at, point]
	return true


func drag(key: int, point: Vector2) -> void:
	if _grabs.has(key):
		_grabs[key][2] = point


func drop(key: int) -> void:
	_grabs.erase(key)


## [[onde está preso, onde está o dedo], ...] para desenhar.
func grab_lines() -> Array:
	return _grabs.values().map(func(q): return [_held(q), q[2]])


static func _held(q: Array) -> Vector2:
	var n: Nd = q[0]
	return n.body.pos + (q[1] as Vector2).rotated(n.body.ang) if n.kind == DYN else n.g * (q[1] as Vector2)


## Marionete: a raiz anda até o dedo; as outras giram na âncora.
func _puppet(n: Nd, par: Nd, q: Array) -> void:
	n.touched = true
	var now := _held(q)
	if par == null:
		n.shift += ((q[2] - now) * FOLLOW).limit_length(MAX_SPEED * _h)
		return
	var a := now - n.g.origin
	var b: Vector2 = q[2] - n.g.origin
	if a.length() > 1.0 and b.length() > 4.0:
		var side := -1.0 if n.piece.inherit_rotation and par.g.determinant() < 0.0 else 1.0
		n.spin += clampf(a.angle_to(b) * FOLLOW, -MAX_SPIN * _h, MAX_SPIN * _h) * side


## Mola entre o ponto agarrado e o dedo.
func _pull(q: Array) -> void:
	var n: Nd = q[0]
	var d: Vector2 = q[2] - _held(q)
	if n.kind != DYN or d.length() < 0.01:
		return
	var x := TAU * GRAB_HZ * _h
	x *= x
	_push(n.body, _static, _held(q), d.normalized(), minf(d.length(), 600.0) * x / (1.0 + x))


## Freia o ponto agarrado, senão a peça fica oscilando em volta do dedo.
func _calm(q: Array) -> void:
	var n: Nd = q[0]
	if n.kind != DYN:
		return
	var b := n.body
	var r := _held(q) - b.pos
	var v := b.vel + Vector2(-r.y, r.x) * b.om
	if v.length() < 0.001:
		return
	var dir := v.normalized()
	var c := r.cross(dir)
	var l := -v.length() * 0.06 / (b.im + b.ii * c * c)
	b.vel += dir * (l * b.im)
	b.om += l * b.ii * c


# ---------- montagem ----------
func _rot_of(n: Nd) -> float:
	return Rig._s(n.tracks, "r", minf(frame, _length - 1), n.piece.rot)


func _eval(n: Nd) -> Transform2D:
	var p := n.piece
	var f := minf(frame, _length - 1)
	var scl := Vector2(Rig._s(n.tracks, "sx", f, p.scl.x), Rig._s(n.tracks, "sy", f, p.scl.y))
	var pos := Vector2(Rig._s(n.tracks, "x", f, p.pos.x), Rig._s(n.tracks, "y", f, p.pos.y)) + n.shift
	return Transform2D(Rig._s(n.tracks, "r", f, p.rot) + n.spin, scl, 0.0, pos)


static func _compose(par: Nd, n: Nd) -> Transform2D:
	if par == null:
		return n.local
	if n.piece.inherit_rotation:
		return par.g * n.local
	return Transform2D(n.local.x, n.local.y, par.g * n.local.origin)


static func _make_body(n: Nd) -> Body:
	var b := Body.new()
	_place(b, n)
	b.ppos = b.pos
	b.pang = b.ang
	b.rel = Transform2D(b.ang, b.pos).affine_inverse() * n.g
	if n.kind == DYN:
		b.im = 1.0 / maxf(4.0 * b.half.x * b.half.y, 1.0)
		b.ii = 3.0 * b.im / b.half.length_squared() # retângulo: I = m(w²+h²)/12
	return b


## Posiciona o corpo sobre o retângulo da peça.
static func _place(b: Body, n: Nd) -> void:
	b.pos = n.g * (n.piece.size * 0.5 - n.piece.pivot)
	b.ang = n.g.x.angle()
	b.half = (n.piece.size * 0.5 * Vector2(n.g.x.length(), n.g.y.length())).max(Vector2(2, 2))


## Junta as peças coladas no corpo de quem as segura: massa somada e centro novo.
func _join_glued() -> void:
	for n in _nodes:
		if n.kind != ATTACH or not n.sticks():
			continue
		var b := n.carrier
		if b.shapes.is_empty():
			b.shapes.append(_shape(b, b.pos, b.ang, b.half))
		var q := Body.new()
		_place(q, n)
		b.shapes.append(_shape(b, q.pos, q.ang, q.half))
	for n in _dyn:
		var b := n.body
		if b.shapes.is_empty():
			continue
		var mass := 0.0
		var center := Vector2.ZERO
		for s in b.shapes:
			var m := 4.0 * s.half.x * s.half.y
			mass += m
			center += s.pos * m
		center /= mass
		var inertia := 0.0
		for s in b.shapes:
			inertia += 4.0 * s.half.x * s.half.y * (s.half.length_squared() / 3.0 + s.pos.distance_squared_to(center))
			s.off = (s.pos - center).rotated(-b.ang)
			s.turn = s.ang - b.ang
		b.pos = center
		b.ppos = center
		b.im = 1.0 / maxf(mass, 1.0)
		b.ii = 1.0 / maxf(inertia, 1.0)
		b.rel = Transform2D(b.ang, b.pos).affine_inverse() * n.g


static func _shape(b: Body, pos: Vector2, ang: float, half: Vector2) -> Body:
	var s := Body.new()
	s.owner = b
	s.pos = pos
	s.ang = ang
	s.half = half
	return s


func _build_pairs(project: AnimProject) -> void:
	var solid: Array = [] # [nó, contorno, nó que comanda]
	var used := {}
	for n in _nodes:
		var l := project.layer_by_id(n.piece.layer_id)
		var holder := n
		while holder.kind == ATTACH or holder.sticks():
			holder = _nodes[holder.parent]
		var part := n.body
		if not n.carrier.shapes.is_empty() and (n.body != null or n.sticks()):
			used[n.carrier] = used.get(n.carrier, -1) + 1 # mesma ordem de _join_glued
			part = n.carrier.shapes[used[n.carrier]]
		if part != null and n.piece.visible and l != null and l.visible and l.collision_group != 0:
			solid.append([n, part, holder])
	var together := {}
	for s in project.screws: # presas no mesmo parafuso não se batem
		var ids := s.members()
		for a in ids:
			for b in ids:
				together[a + "/" + b] = true
	for i in solid.size():
		for j in range(i + 1, solid.size()):
			var a: Nd = solid[i][2]
			var b: Nd = solid[j][2]
			if a == b or (a.kind != DYN and b.kind != DYN):
				continue
			if not project.can_collide(solid[i][0].piece.layer_id, solid[j][0].piece.layer_id):
				continue
			if (a.jointed and _nodes[a.parent].carrier == b.body) or (b.jointed and _nodes[b.parent].carrier == a.body):
				continue
			if together.has(solid[i][0].id + "/" + solid[j][0].id):
				continue
			_pairs.append([solid[i][1], solid[j][1], _touch(solid[i][1], solid[j][1]).is_empty()])


## Blocos, rampas, degraus e riscos com colisão seguram as peças como o chão.
func _build_walls(project: AnimProject) -> void:
	for bl in project.blocks:
		if not bl.solid:
			continue
		for q in bl.boxes():
			var w := Body.new()
			w.pos = q[0]
			w.half = q[1]
			w.ang = q[2]
			var ex: float = absf(cos(w.ang)) * w.half.x + absf(sin(w.ang)) * w.half.y
			for c in range(floori((w.pos.x - ex) / WALL_COL), floori((w.pos.x + ex) / WALL_COL) + 1):
				if not _walls.has(c):
					_walls[c] = []
				_walls[c].append(w)
	for n in _dyn:
		for s: Body in _outlines(n.body):
			for w in _walls_near(s, 0.0):
				# encostada ou um pouco enfiada: segura desde o começo
				if _touch(s, w).any(func(c): return c.depth > maxf(8.0, minf(s.half.x, s.half.y) * 0.4)):
					_free[[s, w]] = true


static func _outlines(b: Body) -> Array:
	return [b] if b.shapes.is_empty() else b.shapes


func _walls_near(b: Body, slack: float) -> Array:
	if b.owner != null:
		b.follow()
	var r := b.half.length() + slack
	var seen := {}
	var out := []
	for c in range(floori((b.pos.x - r) / WALL_COL), floori((b.pos.x + r) / WALL_COL) + 1):
		for w: Body in _walls.get(c, []):
			if absf(b.pos.y - w.pos.y) > r + w.half.x + w.half.y or seen.has(w):
				continue
			seen[w] = true
			var d := ((b.pos - w.pos).rotated(-w.ang).abs() - w.half).max(Vector2.ZERO).length()
			if d < r:
				out.append([d, w])
	if out.size() > MAX_WALLS: # riscos amontoados: bastam os mais próximos
		out.sort_custom(func(x, y): return x[0] < y[0])
		out.resize(MAX_WALLS)
	return out.map(func(e): return e[1])


func _build_pins(project: AnimProject) -> void:
	for s in project.screws:
		if not _index.has(s.hub):
			continue
		var h := _nodes[_index[s.hub]]
		var at := h.g * (s.at - h.piece.pivot)
		for id in s.pins:
			var n := _nodes[_index[id]]
			var p: Vector2 = n.g * (s.pins[id] - n.piece.pivot)
			var a := h.carrier
			var b := n.carrier
			if a != b and a.im + b.im > 0.0:
				_pins.append([a, (at - a.pos).rotated(-a.ang), b, (p - b.pos).rotated(-b.ang)])


# ---------- simulação ----------
func _tick() -> void:
	_ticks += 1
	frame = _start + float(_ticks) / _per_frame
	# 1. peças animadas e articulações
	for n in _nodes:
		var par: Nd = _nodes[n.parent] if n.parent >= 0 else null
		for q in _grabs.values():
			if q[0] == n and n.kind != DYN:
				_puppet(n, par, q)
		if n.touched or not n.tracks.is_empty():
			n.local = _eval(n)
		if n.kind == DYN:
			if n.jointed:
				var c := par.carrier
				n.anchor = (par.g * n.local.origin - c.pos).rotated(-c.ang)
				n.target = _compose(par, n).x.angle() - c.ang
		elif n.kind == ATTACH:
			n.g = _compose(par, n)
		else:
			var b := n.body
			b.ppos = b.pos
			b.pang = b.ang
			n.moved = n.touched or not n.tracks.is_empty() or (par != null and par.moved)
			if n.moved:
				n.g = _compose(par, n)
				_place(b, n)
			b.vel = (b.pos - b.ppos) / _h
			b.om = angle_difference(b.pang, b.ang) / _h
	# 2. integração
	var damp := 1.0 / (1.0 + LINEAR_DAMP * _h)
	var adamp := 1.0 / (1.0 + ANGULAR_DAMP * _h)
	for n in _dyn:
		var b := n.body
		b.vel.y += _cfg.gravity * _h
		b.vel = (b.vel * damp).limit_length(MAX_SPEED)
		b.om = clampf(b.om * adamp, -MAX_SPIN, MAX_SPIN)
		b.ppos = b.pos
		b.pang = b.ang
		b.pos += b.vel * _h
		b.ang += b.om * _h
	# 3. restrições de posição
	_find_contacts()
	for n in _dyn:
		if n.jointed:
			_solve_joint(n)
	if not _pins.is_empty() or not _grabs.is_empty():
		for q in _grabs.values():
			_pull(q)
		for it in PIN_ITERATIONS:
			for q in _pins:
				_hold(q[0], q[1], q[2], q[3])
			for n in _dyn:
				if n.jointed:
					_hold(n.body, n.body.rel.origin, _nodes[n.parent].carrier, n.anchor)
	for it in CONTACT_ITERATIONS:
		for c in _contacts:
			var depth := c.now()
			if depth > 0.0:
				c.lambda += _push(c.a, c.b, c.p, c.n, minf(depth, MAX_PUSH))
	# 4. velocidades a partir das posições
	for n in _dyn:
		var b := n.body
		b.vel = (b.pos - b.ppos) / _h
		b.om = (b.ang - b.pang) / _h
	for n in _dyn:
		if n.jointed and n.piece.stiffness > 0.0:
			_damp_joint(n)
	for q in _grabs.values():
		_calm(q)
	var iterations := CONTACT_ITERATIONS
	for c in _contacts:
		if c.vn < BOUNCE_SPEED:
			iterations = 10 # impacto: resolve melhor para cair reto não virar giro
			break
	for it in iterations:
		for c in _contacts:
			_solve_contact_velocity(c, iterations)
	for n in _dyn:
		n.g = n.body.xf()
	if _ticks % _per_frame == 0 and on_frame.is_valid():
		on_frame.call()


## Aplica uma correção de posição de `depth` px ao longo de n. Retorna o impulso.
static func _push(a: Body, b: Body, p: Vector2, n: Vector2, depth: float) -> float:
	var ca := (p - a.pos).cross(n)
	var cb := (p - b.pos).cross(n)
	var w := a.im + a.ii * ca * ca + b.im + b.ii * cb * cb
	if w <= 0.0:
		return 0.0
	var l := depth / w
	a.pos += n * (l * a.im)
	a.ang += l * a.ii * ca
	b.pos -= n * (l * b.im)
	b.ang -= l * b.ii * cb
	return l


func _solve_joint(n: Nd) -> void:
	var b := n.body
	var c := _nodes[n.parent].carrier
	if n.piece.stiffness > 0.0:
		var x := TAU * STIFF_HZ * n.piece.stiffness * n.piece.stiffness * _h
		x *= x
		var err := angle_difference(b.ang + b.rel.x.angle(), c.ang + n.target)
		var l := err * x / (1.0 + x) / (b.ii + c.ii)
		b.ang += l * b.ii
		c.ang -= l * c.ii
	_hold(b, b.rel.origin, c, n.anchor)


## Une o ponto `at_b` de b ao ponto `at_c` de c (coordenadas locais).
static func _hold(b: Body, at_b: Vector2, c: Body, at_c: Vector2) -> void:
	if b.im + c.im <= 0.0:
		return
	var pb := b.pos + at_b.rotated(b.ang)
	var pc := c.pos + at_c.rotated(c.ang)
	var d := pc - pb
	var dist := d.length()
	if dist > 0.0001:
		# cada corpo usa o próprio ponto; coincidem quando a articulação fecha
		var dir := d / dist
		var rb := (pb - b.pos).cross(dir)
		var rc := (pc - c.pos).cross(dir)
		var l := dist / (b.im + b.ii * rb * rb + c.im + c.ii * rc * rc)
		b.pos += dir * (l * b.im)
		b.ang += l * b.ii * rb
		c.pos -= dir * (l * c.im)
		c.ang -= l * c.ii * rc


func _damp_joint(n: Nd) -> void:
	var b := n.body
	var c := _nodes[n.parent].carrier
	var k := minf(1.0, TAU * STIFF_HZ * n.piece.stiffness * n.piece.stiffness * _h)
	var l := (c.om - b.om) * k / (b.ii + c.ii)
	b.om += l * b.ii
	if c.im > 0.0:
		c.om -= l * c.ii


# ---------- contatos ----------
func _find_contacts() -> void:
	_contacts.clear()
	if (_ticks - 1) % BROAD_EVERY == 0:
		_near.clear()
		for pr in _pairs:
			var a: Body = pr[0]
			var b: Body = pr[1]
			if a.owner != null: a.follow()
			if b.owner != null: b.follow()
			var reach := a.half.length() + b.half.length()
			var slack := (a.vel.length() + b.vel.length()) * _h * BROAD_EVERY + 8.0
			if a.pos.distance_squared_to(b.pos) < (reach + slack) * (reach + slack):
				_near.append(pr)
			else:
				pr[2] = true
	for pr in _near:
		var hits := _touch(pr[0], pr[1])
		if hits.is_empty():
			pr[2] = true
		elif pr[2]:
			_contacts.append_array(hits)
	if not _walls.is_empty():
		if (_ticks - 1) % BROAD_EVERY == 0:
			_near_walls.clear()
			for n in _dyn:
				for s: Body in _outlines(n.body):
					for w in _walls_near(s, n.body.vel.length() * _h * BROAD_EVERY + 8.0):
						var q := [s, w]
						if not _free.has(q):
							_near_walls.append(q)
						elif _touch(s, w).is_empty(): # saiu de dentro: agora segura
							_free.erase(q)
							_near_walls.append(q)
		for q in _near_walls:
			_contacts.append_array(_touch(q[0], q[1]))
	if _cfg.bounds != PhysicsSettings.Bounds.NONE:
		for n in _dyn:
			if n.body.shapes.is_empty():
				_hit_bounds(n.body)
			else:
				for s in n.body.shapes:
					s.follow()
					var from := _contacts.size()
					_hit_bounds(s)
					for i in range(from, _contacts.size()):
						_give(_contacts[i])
	if _ticks % 2 == 0:
		_contacts.reverse() # alterna a ordem para não favorecer um lado
	for c in _contacts:
		c.vn = _rel_vel(c).dot(c.n)


func _hit_bounds(b: Body) -> void:
	var r := b.half.length()
	var box := _cfg.bounds == PhysicsSettings.Bounds.BOX
	var inside := b.pos.y + r < _canvas.y
	if inside and (not box or (b.pos.y > r and b.pos.x > r and b.pos.x + r < _canvas.x)):
		return
	var ex := Vector2.from_angle(b.ang) * b.half.x
	var ey := Vector2.from_angle(b.ang).orthogonal() * b.half.y
	for p: Vector2 in [b.pos + ex + ey, b.pos + ex - ey, b.pos - ex + ey, b.pos - ex - ey]:
		if p.y > _canvas.y:
			_add_bound(b, p, Vector2.UP, p.y - _canvas.y)
		if box:
			if p.y < 0.0:
				_add_bound(b, p, Vector2.DOWN, -p.y)
			if p.x < 0.0:
				_add_bound(b, p, Vector2.RIGHT, -p.x)
			elif p.x > _canvas.x:
				_add_bound(b, p, Vector2.LEFT, p.x - _canvas.x)


func _add_bound(b: Body, p: Vector2, n: Vector2, depth: float) -> void:
	_contacts.append(_contact(b, _static, p, n, depth))


## _hit entre contornos que podem pertencer a um corpo colado.
static func _touch(a: Body, b: Body) -> Array[Contact]:
	if a.owner == null and b.owner == null:
		return _hit(a, b)
	if a.owner != null: a.follow()
	if b.owner != null: b.follow()
	var out := _hit(a, b)
	for c in out:
		_give(c)
	return out


## O contato age no dono do contorno.
static func _give(c: Contact) -> void:
	if c.a.owner != null:
		c.a = c.a.owner
		c.a0 = Vector3(c.a.pos.x, c.a.pos.y, c.a.ang)
	if c.b.owner != null:
		c.b = c.b.owner
		c.b0 = Vector3(c.b.pos.x, c.b.pos.y, c.b.ang)


static func _contact(a: Body, b: Body, p: Vector2, n: Vector2, depth: float) -> Contact:
	var c := Contact.new()
	c.a = a
	c.b = b
	c.p = p
	c.n = n
	c.depth = depth
	c.a0 = Vector3(a.pos.x, a.pos.y, a.ang)
	c.b0 = Vector3(b.pos.x, b.pos.y, b.ang)
	return c


## Retângulo x retângulo: eixo de menor sobreposição (SAT) + recorte da face.
static func _hit(a: Body, b: Body) -> Array[Contact]:
	var out: Array[Contact] = []
	var d := b.pos - a.pos
	var reach := a.half.length() + b.half.length()
	if d.length_squared() >= reach * reach:
		return out
	var ax := Vector2.from_angle(a.ang)
	var bx := Vector2.from_angle(b.ang)
	var ay := Vector2(-ax.y, ax.x)
	var by := Vector2(-bx.y, bx.x)
	var c := absf(ax.dot(bx))
	var s := absf(ax.dot(by))
	var best := a.half.x + b.half.x * c + b.half.y * s - absf(d.dot(ax))
	var axis := 0
	var o := a.half.y + b.half.x * s + b.half.y * c - absf(d.dot(ay))
	if o < best:
		best = o
		axis = 1
	o = b.half.x + a.half.x * c + a.half.y * s - absf(d.dot(bx))
	if o < best - 0.05:
		best = o
		axis = 2
	o = b.half.y + a.half.x * s + a.half.y * c - absf(d.dot(by))
	if o < best - 0.05:
		best = o
		axis = 3
	if best <= 0.0:
		return out
	# corpo de referência (dono da face) e incidente
	var rf := a if axis < 2 else b
	var inc := b if axis < 2 else a
	var n: Vector2 = [ax, ay, bx, by][axis]
	if (inc.pos - rf.pos).dot(n) < 0.0:
		n = -n
	var rn := rf.half.x if axis % 2 == 0 else rf.half.y
	var rt := rf.half.y if axis % 2 == 0 else rf.half.x
	var t := Vector2(-n.y, n.x)
	var ix := bx if axis < 2 else ax
	var iy := by if axis < 2 else ay
	var mid: Vector2
	var side: Vector2
	if absf(ix.dot(n)) > absf(iy.dot(n)):
		mid = inc.pos - ix * inc.half.x * signf(ix.dot(n))
		side = iy * inc.half.y
	else:
		mid = inc.pos - iy * inc.half.y * signf(iy.dot(n))
		side = ix * inc.half.x
	var m := (mid - rf.pos).dot(t)
	var st := side.dot(t)
	var lo := -1.0
	var hi := 1.0
	if absf(st) > 0.0001:
		var k0 := (-rt - m) / st
		var k1 := (rt - m) / st
		lo = maxf(lo, minf(k0, k1))
		hi = minf(hi, maxf(k0, k1))
	if lo > hi:
		return out
	for k: float in [lo, hi]:
		var p := mid + side * k
		var depth := rn - (p - rf.pos).dot(n)
		if depth > 0.0:
			out.append(_contact(inc, rf, p, n, depth))
	return out


static func _rel_vel(c: Contact) -> Vector2:
	var ra := c.p - c.a.pos
	var rb := c.p - c.b.pos
	return c.a.vel + Vector2(-ra.y, ra.x) * c.a.om - c.b.vel - Vector2(-rb.y, rb.x) * c.b.om


## Quique e atrito. Também descarta a velocidade artificial criada ao desfazer
## a sobreposição.
func _solve_contact_velocity(c: Contact, iterations: int) -> void:
	if c.lambda <= 0.0:
		return
	var vn := _rel_vel(c).dot(c.n)
	var goal := maxf(c.vn, 0.0)
	if c.vn < BOUNCE_SPEED:
		goal = -_cfg.bounce * c.vn
	_impulse(c, c.n, goal - vn)
	var v := _rel_vel(c)
	var vt := v - c.n * v.dot(c.n)
	var speed := vt.length()
	if speed > 0.001:
		var limit := _cfg.friction * c.lambda / _h / iterations
		_impulse(c, vt / speed, -speed, limit)


static func _impulse(c: Contact, dir: Vector2, dv: float, limit := INF) -> void:
	var ca := (c.p - c.a.pos).cross(dir)
	var cb := (c.p - c.b.pos).cross(dir)
	var w := c.a.im + c.a.ii * ca * ca + c.b.im + c.b.ii * cb * cb
	if w <= 0.0:
		return
	var l := clampf(dv / w, -limit, limit)
	c.a.vel += dir * (l * c.a.im)
	c.a.om += l * c.a.ii * ca
	c.b.vel -= dir * (l * c.b.im)
	c.b.om -= l * c.b.ii * cb

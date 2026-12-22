class_name Puppet
extends Node2D
## Desenho com ossos: a malha segue articulações ligadas por distâncias.
## FLOOR: mole, visto de cima. SPRING: volta para a pose do desenho. FALL: mole, com gravidade e chão.

enum { FLOOR, SPRING, FALL }
enum { TOP, NECK, HIP, SHO_L, ELB_L, HAND_L, SHO_R, ELB_R, HAND_R, THI_L, KNEE_L, FOOT_L, THI_R, KNEE_R, FOOT_R, EXTRA }

const TRUNK := [NECK, HIP, SHO_L, SHO_R, THI_L, THI_R]
const LIMBS := [[SHO_L, ELB_L, HAND_L], [SHO_R, ELB_R, HAND_R], [THI_L, KNEE_L, FOOT_L], [THI_R, KNEE_R, FOOT_R]]
const THICK := [80.0, 60.0, 75.0, 45.0, 30.0, 22.0, 45.0, 30.0, 22.0, 70.0, 45.0, 26.0, 70.0, 45.0, 26.0]

var mode := FLOOR
var pos := PackedVector2Array() ## articulações, em pixels do desenho
var rest := PackedVector2Array()
var lean := PackedVector2Array() ## desvio da pose no modo SPRING
var grab := -1
var grab_to := Vector2.ZERO
var bounds := Rect2(-9999, -9999, 19998, 19998) ## limites em pixels do desenho
var hair: Array[int] = [] ## pontas de cabelo
var eyes: Array = [] ## [textura, centro, lado]
var spin := 3.0
var shadow := false
var settle := INF ## FALL: depois deste tempo (s) sem apanhar, ajeita-se deitada de costas
var asleep := false ## parada: não calcula nada
var squash := 0.5 ## 0 a 1: quanto a pele amassa num golpe
var sway := 0.5 ## 0 a 1: quanto o corpo balança
var dents: Array = [] ## amassados na pele: [articulação, centro no desenho, raio, direção, força, idade]

var _old := PackedVector2Array()
var _bones: Array = []
var _verts := PackedVector2Array()
var _uvs := PackedVector2Array()
var _which := PackedInt32Array()
var _weight := PackedFloat32Array()
var _tris := PackedInt32Array()
var _skin := PackedVector2Array()
var _links: Array = []
var _tex: Texture2D
var _t := 0.0
var _still := 0.0
var _calm := 0.0


func setup(file: String) -> void:
	_tex = load("res://art/cenas/%s_corpo.png" % file)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/cenas/%s.json" % file))
	for j: Array in d.joints:
		rest.append(Vector2(j[0], j[1]))
	pos = rest.duplicate()
	_old = rest.duplicate()
	lean.resize(rest.size())
	for b: Array in d.bones:
		_bones.append([int(b[0]), int(b[1])])
	for v: Array in d.verts:
		_verts.append(Vector2(v[0], v[1]))
		_uvs.append(Vector2(v[0] / d.size[0], v[1] / d.size[1]))
		for i in 3:
			_which.append(int(v[2 + i]))
			_weight.append(v[5 + i])
	for i: float in d.tris:
		_tris.append(int(i))
	_skin.resize(_verts.size())
	for i in range(EXTRA, d.names.size()):
		if (d.names[i] as String).begins_with("cabelo"):
			hair.append(i)
	_make_links()
	_bend()


func size() -> Vector2:
	return _tex.get_size()


func gap(a: int, b: int) -> float:
	return rest[a].distance_to(rest[b])


func _link(a: int, b: int, lo: float, hi: float) -> void:
	_links.append([a, b, gap(a, b) * lo, gap(a, b) * hi])


func _make_links() -> void:
	for i in TRUNK.size():
		for j in range(i + 1, TRUNK.size()):
			_link(TRUNK[i], TRUNK[j], 1.0, 1.0)
	for b: Array in _bones:
		if not (b[0] in TRUNK and b[1] in TRUNK):
			_link(b[0], b[1], 1.0, 1.0)
	_link(TOP, SHO_L, 0.75, 1.25)
	_link(TOP, SHO_R, 0.75, 1.25)
	for l: Array in LIMBS:
		var whole := gap(l[0], l[1]) + gap(l[1], l[2])
		_links.append([l[0], l[2], minf(whole * 0.45, gap(l[0], l[2])), whole])
	_link(KNEE_L, NECK, 0.75, 9.0)
	_link(KNEE_R, NECK, 0.75, 9.0)
	_link(FOOT_L, HIP, 0.5, 9.0)
	_link(FOOT_R, HIP, 0.5, 9.0)
	for h in hair:
		_link(h, NECK, 0.7, 1.4)
	if not hair.is_empty(): # em pé numa perna só: a de apoio quase não dobra
		_link(KNEE_R, HIP, 0.9, 1.1)
		_link(FOOT_R, HIP, 0.86, 1.1)
		_link(KNEE_L, KNEE_R, 0.6, 1.6)
		_link(KNEE_L, HIP, 0.8, 1.1)
	if hair.is_empty() and rest.size() > EXTRA: # o rabo nasce no quadril
		_link(EXTRA, HIP, 1.0, 1.0)
		_link(EXTRA, THI_L, 1.0, 1.0)
		_link(EXTRA, EXTRA + 2, 0.6, 1.3)
		_link(EXTRA + 1, EXTRA + 3, 0.6, 1.3)


## Empurrão numa articulação, em pixels por passo. O balanço regula a força.
func kick(i: int, v: Vector2) -> void:
	_old[i] -= v * (0.4 + sway * 1.2)
	wake()


func kick_all(v: Vector2, wild := 0.0) -> void:
	for i in pos.size():
		_old[i] -= v + Vector2.from_angle(randf() * TAU) * wild
	wake()


func wake() -> void:
	asleep = false
	_still = 0.0
	_calm = 0.0


## Amassado de desenho animado: a pele afunda na direção do golpe e volta balançando.
## force de 0 a 1; at e dir em pixels do desenho.
func dent(i: int, at: Vector2, dir: Vector2, force: float, radius := 130.0) -> void:
	if squash <= 0.0:
		return
	dents.append([i, rest[i] + (at - pos[i]), radius * (0.7 + force * 0.6), dir.normalized(), clampf(force, 0.0, 1.0), 0.0])
	if dents.size() > 4:
		dents.pop_front()
	wake()


## Coloca as articulações numa pose, sem velocidade.
func place(to: PackedVector2Array) -> void:
	pos = to.duplicate()
	_old = to.duplicate()
	wake()


## A articulação da lista mais perto do ponto, ou -1.
func nearest(at: Vector2, among: Array, reach: float) -> int:
	var best := reach
	var who := -1
	for i: int in among:
		var d := at.distance_to(pos[i])
		if d < best:
			best = d
			who = i
	return who


func thick(i: int) -> float:
	return THICK[i] if i < THICK.size() else 16.0


func step(delta: float) -> void:
	if asleep and grab < 0 and dents.is_empty():
		return
	_t += delta
	var life := lerpf(0.6, 2.0, sway)
	for d: Array in dents:
		d[5] += delta
	while not dents.is_empty() and dents[0][5] > life:
		dents.pop_front()
	var drag := exp(-(4.5 if mode == FLOOR else (lerpf(9.0, 3.0, sway) if mode == SPRING else 1.2)) * delta)
	var fast := 0.0
	_calm += delta
	var flat := PI - (rest[NECK] - rest[HIP]).angle()
	for i in pos.size():
		var v := (pos[i] - _old[i]) * drag
		_old[i] = pos[i]
		if mode == SPRING:
			var k := 340.0 if i in TRUNK else (900.0 if i == FOOT_R else (90.0 if i in hair else 170.0))
			v += (rest[i] + lean[i] - pos[i]) * k * delta * delta
		elif mode == FALL:
			v.y += 2600.0 * delta * delta
			if _calm > settle and grab < 0 and (i == TOP or i in TRUNK): # braços e pernas só caem
				v += (pos[HIP] + (rest[i] - rest[HIP]).rotated(flat) - pos[i]) * 90.0 * delta * delta
			if _calm > settle:
				v *= 0.94
		pos[i] += v.limit_length(80.0)
		fast = maxf(fast, v.length_squared())
	for n in 10:
		if grab >= 0:
			pos[grab] = pos[grab].lerp(grab_to, 0.3)
		for l: Array in _links:
			var a: int = l[0]
			var b: int = l[1]
			var d := pos[b] - pos[a]
			var m := maxf(d.length(), 0.01)
			var fix := d * ((m - clampf(m, l[2], l[3])) / m * 0.5)
			pos[a] += fix
			pos[b] -= fix
		if mode != SPRING:
			_walls()
	_still = _still + delta if fast < (0.05 if mode == FLOOR else 2.5) else 0.0
	asleep = mode != SPRING and _still > 0.5 and grab < 0 and dents.is_empty()
	_bend()
	queue_redraw()


func _walls() -> void:
	for i in pos.size():
		var r := thick(i) if mode == FALL else 0.0
		var c := pos[i].clamp(bounds.position + Vector2(r, 0), bounds.end - Vector2(r, r))
		if c == pos[i]:
			continue
		var v := pos[i] - _old[i]
		if c.y < pos[i].y: # chão: atrito e quique pequeno
			_old[i] = c - Vector2(v.x * 0.7, -v.y * 0.25)
		else:
			_old[i] = c + v * 0.4
		pos[i] = c


func _bend() -> void:
	var xf: Array[Transform2D] = []
	for b: Array in _bones:
		var turn := (pos[b[1]] - pos[b[0]]).angle() - (rest[b[1]] - rest[b[0]]).angle()
		var m := Transform2D(turn, Vector2.ZERO)
		m.origin = pos[b[0]] - m * rest[b[0]]
		xf.append(m)
	for i in _verts.size():
		var v := _verts[i]
		var k := i * 3
		_skin[i] = xf[_which[k]] * v * _weight[k] + xf[_which[k + 1]] * v * _weight[k + 1] + xf[_which[k + 2]] * v * _weight[k + 2]
	# amassados: afunda, estufa dos lados e balança até parar
	var fade := lerpf(7.0, 2.2, sway)
	for d: Array in dents:
		var t: float = d[5]
		var wave := cos(t * 24.0) * exp(-t * fade) * (1.0 - smoothstep(0.0, 0.05, 0.05 - t)) # entra em 0,05 s
		var amp: float = d[4] * squash * 70.0 * wave
		var c: Vector2 = d[1]
		var r: float = d[2]
		var way: Vector2 = d[3]
		for i in _verts.size():
			var off := _verts[i] - c
			var near := off.length_squared()
			if near < r * r:
				var f := 1.0 - sqrt(near) / r
				f *= f
				_skin[i] += (way + off.normalized() * 0.5) * amp * f


## Leva um ponto do rosto junto com a cabeça.
func head() -> Transform2D:
	var m := Transform2D((pos[TOP] - pos[NECK]).angle() - (rest[TOP] - rest[NECK]).angle(), Vector2.ZERO)
	m.origin = pos[NECK] - m * rest[NECK]
	return m


func _draw() -> void:
	if shadow:
		draw_set_transform(Vector2(12, 16))
		_mesh(Color(0.03, 0.02, 0.06, 0.4))
		draw_set_transform(Vector2.ZERO)
	_mesh(Color.WHITE)
	for e: Array in eyes:
		draw_set_transform_matrix(head() * Transform2D(_t * spin, e[1]))
		draw_texture_rect(e[0], Rect2(Vector2.ONE * -e[2], Vector2.ONE * e[2] * 2.0), false)
	draw_set_transform(Vector2.ZERO)


func _mesh(tint: Color) -> void:
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _tris, _skin, PackedColorArray([tint]), _uvs, PackedInt32Array(), PackedFloat32Array(), _tex.get_rid())


static func witch() -> Puppet:
	var p := Puppet.new()
	p.setup("bruxa")
	p.eyes = [[load("res://art/cenas/bruxa_olho0.png"), Vector2(380, 262), 23.0], [load("res://art/cenas/bruxa_olho1.png"), Vector2(441, 221), 22.0]]
	return p

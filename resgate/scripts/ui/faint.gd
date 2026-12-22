class_name Faint
extends Control
## Game over: ela desmaiada no asfalto, com o desenho enviado virando boneco articulado.
## Arrastar puxa o corpo mole. Clicar gasta uma estrela e tem uma chance pequena de acordá-la.

signal finished ## acabou a abertura
signal waking
signal woke
signal gave_up ## acabaram as estrelas

const TRIES := 5 ## uma estrela por tentativa
const CHANCE := 0.08 ## por clique; com 5 estrelas, cerca de 1 em 3
const CLOSE := 1.5
const OPEN := 0.9
const FOCUS := Vector2(480, 200)
const PICK := 150.0 ## distância máxima do toque ao corpo, em pixels do desenho
const GRUMBLES := ["Só mais cinco minutos...", "O chão tá quentinho.", "Hoje não tem expediente.", "Ele que pegue um ônibus.", "Zzz... karaokê...", "Tira a mão, eu tô ótima."]

enum { TOP, NECK, HIP, SHO_L, ELB_L, HAND_L, SHO_R, ELB_R, HAND_R, THI_L, KNEE_L, FOOT_L, THI_R, KNEE_R, FOOT_R }

var stars := TRIES
var chance := CHANCE ## os testes forçam 0 ou 1
var pos := PackedVector2Array() ## articulações, em pixels do desenho

var _rest := PackedVector2Array()
var _old := PackedVector2Array()
var _from := PackedVector2Array()
var _goal := PackedVector2Array()
var _bones: Array = []
var _verts := PackedVector2Array()
var _uvs := PackedVector2Array()
var _which := PackedInt32Array()
var _weight := PackedFloat32Array()
var _tris := PackedInt32Array()
var _skin := PackedVector2Array()
var _links: Array = [] ## [a, b, distância mínima, distância máxima]
var _dirty := true
var _her: Texture2D
var _floor: Texture2D
var _star: Texture2D
var _eye: Texture2D
var _awake_face: Texture2D
var _t := 0.0
var _open := false
var _wake := -1.0
var _grab := -1
var _grab_off := Vector2.ZERO
var _mouse := Vector2.ZERO
var _press_at := Vector2.ZERO
var _press_t := -1.0
var _pops: Array = [] ## estrelas gastas: [posição, velocidade, idade]
var _say := Label.new()
var _origin := Vector2.ZERO
var _zoom := 1.0
var _dim := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_her = load("res://art/cenas/desmaio_ela.png")
	_floor = load("res://art/cenas/desmaio_fundo.jpg")
	_star = load("res://art/cenas/desmaio_estrela.png")
	_eye = load("res://art/cenas/desmaio_olho.png")
	_awake_face = load("res://art/cenas/desmaio_garra.png")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/cenas/desmaio.json"))
	for j: Array in d.joints:
		_rest.append(Vector2(j[0], j[1]))
	pos = _rest.duplicate()
	_old = _rest.duplicate()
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
	_make_links()
	_say = Hint.tip(0.0)
	_say.add_theme_font_size_override("font_size", 30)
	_say.size = Vector2(500, 40)
	_say.modulate.a = 0.0
	add_child(_say)


func _len(a: int, b: int) -> float:
	return _rest[a].distance_to(_rest[b])


func _make_links() -> void:
	var trunk := [NECK, HIP, SHO_L, SHO_R, THI_L, THI_R]
	for i in trunk.size():
		for j in range(i + 1, trunk.size()):
			_link(trunk[i], trunk[j], 1.0, 1.0)
	for b: Array in _bones:
		if not (b[0] in trunk and b[1] in trunk):
			_link(b[0], b[1], 1.0, 1.0)
	_link(TOP, SHO_L, 0.72, 1.3)
	_link(TOP, SHO_R, 0.72, 1.3)
	for limb: Array in [[SHO_L, ELB_L, HAND_L], [SHO_R, ELB_R, HAND_R], [THI_L, KNEE_L, FOOT_L], [THI_R, KNEE_R, FOOT_R]]:
		var whole := _len(limb[0], limb[1]) + _len(limb[1], limb[2])
		_links.append([limb[0], limb[2], whole * 0.55, whole])
	# o joelho não dobra para dentro do tronco, nem uma coxa atravessa a outra
	_link(KNEE_L, NECK, 0.8, 9.0)
	_link(KNEE_R, NECK, 0.8, 9.0)
	_link(KNEE_L, KNEE_R, 0.7, 2.2)
	_link(ELB_L, HIP, 0.7, 9.0)
	_link(ELB_R, HIP, 0.7, 9.0)
	_link(ELB_L, SHO_R, 0.85, 9.0)
	_link(ELB_R, SHO_L, 0.9, 9.0)
	_link(HAND_L, NECK, 0.45, 9.0)
	_link(HAND_R, NECK, 0.7, 9.0)
	_link(FOOT_L, HIP, 0.55, 9.0)
	_link(FOOT_R, HIP, 0.55, 9.0)
	_link(FOOT_L, FOOT_R, 0.3, 9.0)


func _link(a: int, b: int, lo: float, hi: float) -> void:
	_links.append([a, b, _len(a, b) * lo, _len(a, b) * hi])


# --- Entrada: soltar rápido e no lugar é clique; mover é arrastar ---

func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		if _t > 0.4 and event.is_pressed() and not event.is_echo():
			get_viewport().set_input_as_handled()
			_t = CLOSE + OPEN
		return
	var b := event as InputEventMouseButton
	if b != null and b.pressed and b.button_index == MOUSE_BUTTON_LEFT and _wake < 0.0:
		var at := _to_art(b.position)
		_grab = _nearest(at)
		if _grab >= 0:
			_grab_off = at - pos[_grab]
			_press_at = b.position
			_press_t = 0.0
			get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position
	var b := event as InputEventMouseButton
	if b == null or b.pressed or b.button_index != MOUSE_BUTTON_LEFT or _grab < 0:
		return
	_grab = -1
	if _press_t >= 0.0 and _press_t < 0.3:
		poke()


func _to_art(screen: Vector2) -> Vector2:
	return (screen - _origin) / _zoom


func _nearest(at: Vector2) -> int:
	var best := PICK
	var who := -1
	for b: Array in _bones:
		var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at, pos[b[0]], pos[b[1]]))
		if d < best:
			best = d
			who = b[0] if at.distance_to(pos[b[0]]) < at.distance_to(pos[b[1]]) else b[1]
	return who


## Uma tentativa de acordar.
func poke() -> void:
	if stars <= 0 or _wake >= 0.0 or not _open:
		return
	stars -= 1
	_pops.append([_halo(stars), Vector2(randf_range(-500, 500), -900), 0.0])
	for i in pos.size(): # ela se contorce
		_old[i] -= Vector2.from_angle(randf() * TAU) * randf_range(6.0, 20.0)
	Sfx.play("hit", 0.8)
	if randf() < chance:
		_stand()
		return
	_speak(GRUMBLES.pick_random(), 1.4)
	if stars == 0:
		await get_tree().create_timer(1.6).timeout
		if is_inside_tree() and _wake < 0.0:
			gave_up.emit()


func _speak(text: String, time: float) -> void:
	_say.text = text
	var tw := create_tween()
	tw.tween_property(_say, "modulate:a", 1.0, 0.1)
	tw.tween_interval(time)
	tw.tween_property(_say, "modulate:a", 0.0, 0.3)


## Acordou: monta a pose em pé, punhos para cima, com os comprimentos do próprio desenho.
func _stand() -> void:
	_wake = 0.0
	_grab = -1
	waking.emit()
	_from = pos.duplicate()
	_goal = _rest.duplicate()
	var hip := Vector2(656, 470)
	var turn := PI / 2.0 - (_rest[HIP] - _rest[NECK]).angle()
	for j: int in [NECK, SHO_L, SHO_R, THI_L, THI_R]:
		_goal[j] = hip + (_rest[j] - _rest[HIP]).rotated(turn)
	_goal[HIP] = hip
	for part: Array in [[NECK, TOP, -90], [SHO_L, ELB_L, 160], [ELB_L, HAND_L, -80], [SHO_R, ELB_R, 20], [ELB_R, HAND_R, -85],
			[THI_L, KNEE_L, 100], [KNEE_L, FOOT_L, 126], [THI_R, KNEE_R, 80], [KNEE_R, FOOT_R, 52]]:
		_goal[part[1]] = _goal[part[0]] + Vector2.from_angle(deg_to_rad(part[2])) * _len(part[0], part[1])
	Sfx.play("roar", 1.6)


# --- Física: pontos ligados por distâncias, vistos de cima (atrito em vez de gravidade) ---

func _physics_process(delta: float) -> void:
	if not _open:
		return
	if _wake >= 0.0:
		_rise(delta)
		return
	if _press_t >= 0.0:
		_press_t += delta
	if _grab >= 0 and _mouse.distance_to(_press_at) > 16.0:
		_press_t = 9.0 # virou arrasto
	var drag := exp(-4.5 * delta)
	var moving := _grab >= 0
	for i in pos.size():
		var v := (pos[i] - _old[i]) * drag
		_old[i] = pos[i]
		if v.length_squared() > 0.02:
			pos[i] += v.limit_length(90.0)
			moving = true
	if not moving:
		return
	_dirty = true
	var lo := _to_art(Vector2.ZERO)
	var hi := _to_art(size)
	for n in 10:
		if _grab >= 0:
			pos[_grab] = pos[_grab].lerp(_to_art(_mouse) - _grab_off, 0.35)
		for l: Array in _links:
			var a: int = l[0]
			var b: int = l[1]
			var gap := pos[b] - pos[a]
			var d := maxf(gap.length(), 0.01)
			var fix := gap * ((d - clampf(d, l[2], l[3])) / d * 0.5)
			pos[a] += fix
			pos[b] -= fix
	for i in pos.size(): # a tela é a parede
		var c := pos[i].clamp(lo, hi)
		if c != pos[i]:
			var speed := (pos[i] - _old[i]).length()
			_old[i] = c + (pos[i] - _old[i]) * 0.4
			pos[i] = c
			if speed > 30.0:
				Sfx.play("land", 0.8)


func _rise(delta: float) -> void:
	var before := _wake
	_wake += delta
	_dirty = true
	var k := clampf((_wake - 0.55) / 0.5, 0.0, 1.0)
	var back := 1.0 + 2.7 * pow(k - 1.0, 3) + 1.7 * pow(k - 1.0, 2)
	for i in pos.size():
		pos[i] = _from[i].lerp(_goal[i], back)
		if _wake < 0.55: # treme antes de levantar
			pos[i] += Vector2(randf_range(-5, 5), randf_range(-5, 5))
	if before < 0.55 and _wake >= 0.55:
		Sfx.play("win")
	if before < 1.0 and _wake >= 1.0:
		_speak("Ninguém encosta no MEU namorado!", 1.3)
		Sfx.play("slam")
	if _wake > 2.7: # abaixa, pega impulso e some por cima
		var j := _wake - 2.7
		for i in pos.size():
			pos[i].y += sin(minf(j / 0.25, 1.0) * PI / 2.0) * 60.0 - maxf(0.0, j - 0.25) * 5200.0
	if before < 2.95 and _wake >= 2.95:
		Sfx.play("dash", 0.7)
	if before < 3.4 and _wake >= 3.4:
		woke.emit()


# --- Desenho ---

func _process(delta: float) -> void:
	var before := _t
	_t += delta
	if before < 0.12 and _t >= 0.12:
		Sfx.play("slam", 0.8)
	if not _open and _t >= CLOSE + OPEN:
		_open = true
		finished.emit()
	_dim = move_toward(_dim, 1.0 if _open and _wake < 0.0 else 0.0, delta * 3.0)
	for p: Array in _pops.duplicate():
		p[1] += Vector2(0, 2600) * delta
		p[0] += p[1] * delta
		p[2] += delta
		if p[2] > 1.2:
			_pops.erase(p)
	_say.position = (_origin + (pos[TOP] + Vector2(60, -130)) * _zoom - Vector2(250, 20)).clamp(Vector2(10, 14), (size - Vector2(510, 60)).max(Vector2(10, 14)))
	if _dirty:
		_dirty = false
		_bend()
	queue_redraw()


## Leva cada ponto da malha junto com os ossos que o seguram.
func _bend() -> void:
	var xf: Array[Transform2D] = []
	for b: Array in _bones:
		var turn := (pos[b[1]] - pos[b[0]]).angle() - (_rest[b[1]] - _rest[b[0]]).angle()
		var m := Transform2D(turn, Vector2.ZERO)
		m.origin = pos[b[0]] - m * _rest[b[0]]
		xf.append(m)
	for i in _verts.size():
		var v := _verts[i]
		var k := i * 3
		_skin[i] = xf[_which[k]] * v * _weight[k] + xf[_which[k + 1]] * v * _weight[k + 1] + xf[_which[k + 2]] * v * _weight[k + 2]


func _head() -> Transform2D:
	var m := Transform2D((pos[TOP] - pos[NECK]).angle() - (_rest[TOP] - _rest[NECK]).angle(), Vector2.ZERO)
	m.origin = pos[NECK] - m * _rest[NECK]
	return m


func _halo(i: int) -> Vector2:
	var a := _t * 2.4 + i * TAU / maxi(stars, 1)
	return _head() * (Vector2(425, 56) + Vector2(cos(a) * 195.0, sin(a) * 40.0))


func _draw() -> void:
	var tex := _her.get_size()
	var wide := size.x > size.y
	var cover := maxf(size.x / tex.x, size.y / tex.y)
	var area := Rect2(size * Vector2(0.02, 0.05), size * Vector2(0.55, 0.9)) if wide else Rect2(size * Vector2(0.03, 0.05), size * Vector2(0.94, 0.52))
	var fit := minf(area.size.x / tex.x, area.size.y / tex.y)
	var k := ease(clampf((_t - CLOSE) / OPEN, 0.0, 1.0), -2.6)
	var near := cover * (1.5 + _t * 0.06)
	var hit := maxf(0.0, 1.0 - _t * 2.2)
	if _wake > 1.0:
		hit = maxf(0.0, 1.0 - (_wake - 1.0) * 3.0)
	var jolt := Vector2(sin(_t * 91.0), cos(_t * 77.0)) * 22.0 * hit
	var close := size / 2.0 - FOCUS * near # canto do desenho no detalhe
	_zoom = lerpf(near, fit, k)
	var home := area.get_center()
	var middle := tex / 2.0
	if _wake > 0.0: # em pé, vem inteira para o meio da tela
		var up := smoothstep(0.5, 1.1, _wake)
		home = home.lerp(size * Vector2(0.5, 0.48), up)
		middle = middle.lerp(Vector2(656, 420), up)
		_zoom = minf(_zoom, minf(size.x / 1250.0, size.y / 1330.0)) if up >= 1.0 else lerpf(_zoom, minf(size.x / 1250.0, size.y / 1330.0), up)
	_origin = close.lerp(home - middle * _zoom, k) if k < 1.0 or _wake < 0.0 else home - middle * _zoom
	var ground := lerpf(near, cover, k)
	var corner := close.lerp((size - tex * cover) / 2.0, k) + jolt
	draw_rect(Rect2(Vector2.ZERO, size), Color("4e4753"))
	draw_texture_rect(_floor, Rect2(corner - Vector2(0, tex.y * ground - 1.0), Vector2(tex.x, -tex.y) * ground), false) # espelhado, cobre a borda na tremida
	draw_texture_rect(_floor, Rect2(corner, tex * ground), false)
	if _dim > 0.0: # sombra atrás do menu
		var side := Rect2(size.x * 0.56, 0, size.x * 0.44, size.y) if wide else Rect2(0, size.y * 0.58, size.x, size.y * 0.42)
		draw_rect(side, Color(0.05, 0.03, 0.13, 0.55 * _dim))
	if _wake > 0.5: # raios de motivação
		var c := size / 2.0
		for i in 16:
			var a := i * TAU / 16.0 + _t * 0.5
			draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * 1600.0, c + Vector2.from_angle(a + 0.2) * 1600.0]), Color(1.0, 0.85, 0.3, 0.32 * minf(1.0, (_wake - 0.5) * 3.0)))
	var breath := Vector2.ONE * (_zoom * (1.0 + 0.007 * sin(_t * 2.4)))
	var at := _origin + jolt
	draw_set_transform(at + Vector2(12, 16) * _zoom, 0.0, breath)
	_mesh(Color(0.03, 0.02, 0.06, 0.4))
	draw_set_transform(at, 0.0, breath)
	_mesh(Color.WHITE)
	var head := _head()
	var place := Transform2D(0.0, breath, 0.0, at)
	if _wake < 0.0:
		draw_set_transform_matrix(place * head * Transform2D(_t * 3.0, Vector2(444, 186)))
		draw_texture_rect(_eye, Rect2(-27, -27, 54, 54), false)
	else:
		draw_set_transform_matrix(place * head)
		draw_texture_rect(_awake_face, Rect2(400, 130, 200, 150), false)
	if _wake < 0.0:
		for i in stars:
			draw_set_transform_matrix(place * Transform2D(_t * 2.0 + i, _halo(i)))
			draw_texture_rect(_star, Rect2(-37, -37, 74, 74), false)
	for p: Array in _pops:
		draw_set_transform_matrix(place * Transform2D(p[2] * 12.0, p[0]))
		draw_texture_rect(_star, Rect2(-37, -37, 74, 74), false, Color(1, 1, 1, 1.0 - p[2] / 1.2))
	draw_set_transform(Vector2.ZERO)
	if _t < 0.25:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 1.0 - _t * 4.0))


func _mesh(tint: Color) -> void:
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _tris, _skin, PackedColorArray([tint]), _uvs, PackedInt32Array(), PackedFloat32Array(), _her.get_rid())

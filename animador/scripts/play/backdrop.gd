class_name Backdrop
extends Control
## Cenário desenhado por código: nítido em qualquer tamanho, sem imagem para
## baixar. Só é redesenhado quando muda; a cada quadro a placa reaproveita os
## mesmos comandos. As medidas são frações da folha. Também mostra a imagem da
## pessoa e o que foi feito no modo construção.

const LIST := [["", "Sem cenário"], ["deserto", "Deserto"], ["cidade", "Cidade"], ["floresta", "Floresta"], ["praia", "Praia"], ["imagem", "Minha imagem"]]
const PHOTO := "imagem"
const FLOOR := 0.9 # altura do chão onde as personagens pisam

var scene := "":
	set(v):
		scene = v
		queue_redraw()
var photo: Texture2D
var blocks: Array = []
var paper := Color(0, 0, 0, 0)


## Só nomes da lista: vem de arquivo.
static func valid(v: Variant) -> String:
	return v if v is String and LIST.any(func(e): return e[0] == v) else ""


func _init(id := "") -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene = id


func _draw() -> void:
	if paper.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), paper)
	match scene:
		"deserto": _desert()
		"cidade": _city()
		"floresta": _forest()
		"praia": _beach()
		PHOTO: _photo()
	for b: Block in blocks:
		if b.shown:
			b.paint(self)


# ---------- desenho ----------
## Preenche a folha sem deformar: o que sobra fica de fora.
func _photo() -> void:
	if photo == null:
		return
	var s := photo.get_size()
	var part := size / maxf(size.x / s.x, size.y / s.y)
	draw_texture_rect_region(photo, Rect2(Vector2.ZERO, size), Rect2((s - part) * 0.5, part))


func _at(x: float, y: float) -> Vector2:
	return Vector2(x, y) * size


func _shade(y0: float, y1: float, a: Color, b: Color) -> void:
	draw_polygon(PackedVector2Array([_at(0, y0), _at(1, y0), _at(1, y1), _at(0, y1)]), PackedColorArray([a, a, b, b]))


func _box(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(_at(x, y), _at(w, h)), c)


func _ball(x: float, y: float, r: float, c: Color) -> void:
	draw_circle(_at(x, y), r * size.y, c)


func _poly(pts: Array, c: Color) -> void:
	var v := PackedVector2Array()
	for p in pts:
		v.append(p * size)
	draw_colored_polygon(v, c)


## Faixa com o topo ondulado, até embaixo.
func _hills(y: float, amp: float, waves: float, shift: float, c: Color, foot := 1.0) -> void:
	var v := PackedVector2Array()
	for i in 41:
		var x := i / 40.0
		v.append(_at(x, y - amp * (sin(x * waves * TAU + shift) * 0.7 + sin(x * waves * 2.3 * TAU + shift * 1.7) * 0.3)))
	v.append(_at(1, foot))
	v.append(_at(0, foot))
	draw_colored_polygon(v, c)


func _cloud(x: float, y: float, s: float, c: Color) -> void:
	for q in [[-0.09, 0.0, 0.03], [-0.045, -0.02, 0.045], [0.0, -0.035, 0.055], [0.05, -0.015, 0.042], [0.09, 0.0, 0.028]]:
		_ball(x + q[0] * s, y + q[1] * s, q[2] * s, c)
	_box(x - 0.09 * s, y - 0.002 * s, 0.18 * s, 0.03 * s, c)


# ---------- deserto ----------
func _desert() -> void:
	_shade(0, 0.72, Color("f2a65a"), Color("fde3b0"))
	_ball(0.76, 0.24, 0.13, Color(1, 0.95, 0.75, 0.35))
	_ball(0.76, 0.24, 0.09, Color("fff4cf"))
	# mesas de pedra ao longe
	_poly([Vector2(0.05, 0.66), Vector2(0.09, 0.45), Vector2(0.22, 0.45), Vector2(0.26, 0.55), Vector2(0.31, 0.55), Vector2(0.36, 0.66)], Color("cf7d4e"))
	_poly([Vector2(0.09, 0.45), Vector2(0.22, 0.45), Vector2(0.235, 0.49), Vector2(0.08, 0.49)], Color("e09462"))
	_poly([Vector2(0.56, 0.66), Vector2(0.6, 0.52), Vector2(0.68, 0.52), Vector2(0.73, 0.66)], Color("cf7d4e"))
	_hills(0.63, 0.03, 1.2, 0.4, Color("eab06a"))
	_hills(0.71, 0.035, 0.9, 2.2, Color("e39d55"))
	_cactus(0.13, 0.76, 0.75)
	_cactus(0.9, 0.79, 1.05)
	_cactus(0.44, 0.73, 0.4)
	_hills(0.8, 0.012, 1.1, 5.0, Color("d98d48"))
	for q in [[0.08, 0.86, 0.12], [0.35, 0.93, 0.16], [0.62, 0.86, 0.1], [0.78, 0.95, 0.14], [0.5, 0.97, 0.1]]:
		_box(q[0], q[1], q[2], 0.004, Color("c67c3c"))
	for q in [[0.28, 0.83, 0.012], [0.3, 0.835, 0.008], [0.71, 0.835, 0.011]]:
		_ball(q[0], q[1], q[2], Color("b56a3a"))


func _cactus(x: float, y: float, s: float) -> void:
	var c := Color("4d8a4a")
	var dark := Color("3b703c")
	var w := 0.036 * s * size.y
	var u := size.y * s
	var b := _at(x, y)
	draw_line(b, b + Vector2(0, -0.3 * u), c, w)
	draw_circle(b + Vector2(0, -0.3 * u), w * 0.5, c)
	draw_line(b + Vector2(w * 0.25, 0), b + Vector2(w * 0.25, -0.3 * u), dark, w * 0.2)
	for q in [[-1.0, 0.12, 0.24], [1.0, 0.16, 0.27]]:
		var e := b + Vector2(q[0] * 0.06 * u, -q[1] * u)
		draw_line(b + Vector2(0, -q[1] * u), e, c, w * 0.8)
		draw_circle(e, w * 0.4, c)
		draw_line(e, b + Vector2(q[0] * 0.06 * u, -q[2] * u), c, w * 0.8)
		draw_circle(b + Vector2(q[0] * 0.06 * u, -q[2] * u), w * 0.4, c)


# ---------- cidade ----------
func _city() -> void:
	_shade(0, 0.78, Color("5b86c9"), Color("f6cfa8"))
	_cloud(0.2, 0.17, 0.9, Color("c3cfe4"))
	_cloud(0.72, 0.11, 1.1, Color("b4c4e2"))
	var rng := RandomNumberGenerator.new() # semente fixa: a cidade é sempre a mesma
	rng.seed = 7
	var x := -0.02
	while x < 1.0:
		var w := rng.randf_range(0.05, 0.09)
		_box(x, rng.randf_range(0.32, 0.5), w + 0.002, 0.5, Color("8a92b8"))
		x += w
	x = -0.03
	var walls := [Color("4f5a86"), Color("6b4f78"), Color("3f6b80"), Color("7a5561")]
	var n := 0
	while x < 1.0:
		var w := rng.randf_range(0.1, 0.15)
		var y := rng.randf_range(0.3, 0.52)
		var wall: Color = walls[n % walls.size()]
		_box(x, y, w, 0.79 - y, wall)
		_box(x, y, w, 0.012, wall.lightened(0.25))
		var cols := 4
		var rows := int((0.72 - y) / 0.055)
		for i in cols:
			for j in rows:
				var lit := rng.randf() < 0.55
				_box(x + w * (0.12 + i * 0.21), y + 0.035 + j * 0.055, w * 0.12, 0.03, Color("ffe08a") if lit else wall.darkened(0.3))
		x += w + 0.008
		n += 1
	_box(0, 0.78, 1, 0.055, Color("a9a7ad")) # calçada
	_box(0, 0.78, 1, 0.006, Color("c9c7cc"))
	_box(0, 0.832, 1, 0.008, Color("77757d"))
	_box(0, 0.84, 1, 0.16, Color("45464f"))
	for i in 7:
		_box(0.02 + i * 0.155, 0.945, 0.08, 0.01, Color("e9d9a0"))
	for px in [0.17, 0.83]: # postes
		_box(px, 0.42, 0.006, 0.38, Color("2b2d38"))
		_box(px - 0.03, 0.42, 0.036, 0.01, Color("2b2d38"))
		_ball(px - 0.028, 0.437, 0.014, Color("fff0b8"))


# ---------- floresta ----------
func _forest() -> void:
	_shade(0, 0.8, Color("8fd0c4"), Color("e6f3cf"))
	_hills(0.5, 0.04, 1.3, 1.0, Color("a5cfa6"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 15:
		_pine(i / 14.0 + rng.randf_range(-0.02, 0.02), 0.74, rng.randf_range(0.3, 0.42), Color("6fa787"))
	_hills(0.72, 0.012, 1.5, 3.0, Color("6da364"))
	for i in 7:
		_pine(i / 6.0 + rng.randf_range(-0.03, 0.03), 0.79, rng.randf_range(0.42, 0.56), Color("3f7f5c"))
	for q in [[0.04, 1.15], [0.95, 1.25]]:
		_tree(q[0], 0.83, q[1])
	_hills(0.79, 0.008, 2.0, 0.5, Color("5a9a4c"))
	_hills(0.86, 0.006, 1.7, 2.5, Color("4c8a42"))
	for i in 26: # tufos de capim
		var x := rng.randf()
		var y := rng.randf_range(0.82, 0.99)
		var c := Color("6fb35a") if i % 2 == 0 else Color("3d7537")
		_poly([Vector2(x - 0.006, y), Vector2(x - 0.008, y - 0.022), Vector2(x, y - 0.006), Vector2(x + 0.002, y - 0.03), Vector2(x + 0.004, y - 0.005), Vector2(x + 0.01, y - 0.02), Vector2(x + 0.007, y)], c)
	for q in [[0.3, 0.85], [0.68, 0.84], [0.8, 0.97], [0.14, 0.96]]: # flores
		_ball(q[0], q[1], 0.008, Color("ffd2e6"))
		_ball(q[0], q[1], 0.003, Color("f2b134"))


func _pine(x: float, y: float, h: float, c: Color) -> void:
	var w := h * 0.42 * size.y / size.x
	_box(x - w * 0.06, y - h * 0.15, w * 0.12, h * 0.18, Color("6b4a35"))
	for i in 3:
		var top := y - h + i * h * 0.24
		var half := w * (0.26 + i * 0.12)
		_poly([Vector2(x, top), Vector2(x + half, top + h * 0.4), Vector2(x - half, top + h * 0.4)], c.darkened(i * 0.06))


func _tree(x: float, y: float, s: float) -> void:
	var k := size.y / size.x
	_poly([Vector2(x - 0.03 * s * k, y - 0.5 * s), Vector2(x + 0.03 * s * k, y - 0.5 * s), Vector2(x + 0.05 * s * k, y), Vector2(x - 0.05 * s * k, y)], Color("6b4630"))
	for q in [[-0.11, -0.5, 0.12], [0.11, -0.5, 0.12], [0.0, -0.62, 0.15], [-0.08, -0.66, 0.1], [0.09, -0.65, 0.1]]:
		_ball(x + q[0] * s * k, y + q[1] * s, q[2] * s, Color("2f6b45"))
	for q in [[-0.05, -0.62, 0.07], [0.07, -0.56, 0.06]]:
		_ball(x + q[0] * s * k, y + q[1] * s, q[2] * s, Color("3f8252"))


# ---------- praia ----------
func _beach() -> void:
	_shade(0, 0.55, Color("49b3e8"), Color("d3f1fb"))
	_ball(0.2, 0.18, 0.12, Color(1, 1, 0.8, 0.35))
	_ball(0.2, 0.18, 0.08, Color("fff6c2"))
	_cloud(0.52, 0.16, 1.0, Color("f3fbff"))
	_cloud(0.8, 0.27, 0.7, Color("eaf8fd"))
	_poly([Vector2(0.6, 0.55), Vector2(0.67, 0.49), Vector2(0.73, 0.515), Vector2(0.79, 0.47), Vector2(0.88, 0.55)], Color("5fa98c")) # ilha
	_shade(0.55, 0.76, Color("1f88b8"), Color("5fd0d3"))
	for q in [[0.08, 0.6, 0.1], [0.3, 0.63, 0.14], [0.55, 0.6, 0.09], [0.74, 0.65, 0.15], [0.12, 0.69, 0.16], [0.46, 0.7, 0.12]]:
		_box(q[0], q[1], q[2], 0.004, Color(1, 1, 1, 0.55))
	_hills(0.75, 0.01, 1.6, 0.6, Color(1, 1, 1, 0.9)) # espuma
	_hills(0.765, 0.01, 1.6, 0.6, Color("dcb878"))
	_hills(0.79, 0.01, 1.4, 1.0, Color("f3d9a0"))
	_palm(0.91, 0.84, 1.0)
	_palm(0.05, 0.82, 0.8)
	# guarda-sol
	draw_line(_at(0.24, 0.84), _at(0.255, 0.58), Color("f5f0e6"), 0.008 * size.y)
	for i in 4:
		var a := 0.165 + i * 0.045
		_poly([Vector2(0.255, 0.55), Vector2(a + 0.045, 0.635 - (0.0 if i < 3 else 0.004)), Vector2(a, 0.635)], Color("e8564f") if i % 2 == 0 else Color("fff4e2"))
	for q in [[0.36, 0.95], [0.6, 0.86], [0.72, 0.96], [0.14, 0.93], [0.5, 0.9]]:
		_box(q[0], q[1], 0.05, 0.004, Color("dcb878"))


func _palm(x: float, y: float, s: float) -> void:
	var u := size.y * s
	var p := _at(x, y)
	var lean := 1.0 if x < 0.5 else -1.0
	for i in 8:
		var q := p + Vector2(lean * u * 0.0045 * (i + 1) * (i + 1) * 0.5, -0.065 * u)
		draw_line(p, q + Vector2(0, -2), Color("a9764a") if i % 2 == 0 else Color("94643d"), 0.03 * u * (1.0 - i * 0.05))
		p = q
	for i in 7:
		var a := -PI * 0.5 + (i - 3) * 0.62
		var mid := p + Vector2.from_angle(a) * 0.12 * u
		var tip := p + Vector2.from_angle(a) * 0.2 * u + Vector2(0, 0.09 * u)
		var side := (tip - p).orthogonal().normalized() * 0.026 * u
		draw_colored_polygon(PackedVector2Array([p, mid + side, tip, mid - side]), Color("2f8f56") if i % 2 == 0 else Color("3ca765"))
	draw_circle(p + Vector2(0.012, 0.02) * u, 0.016 * u, Color("7a4e2c"))

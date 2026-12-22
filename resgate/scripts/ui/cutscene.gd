class_name Cutscene
extends Control
## Cena com um desenho inteiro: começa perto do rosto, cai com impacto e abre no quadro.
## Serve para qualquer imagem em art/cenas (game over agora, finais depois).

signal finished

const CLOSE := 1.5 ## segundos no detalhe
const OPEN := 0.9

var _image: Texture2D
var _focus := Vector2.ZERO ## ponto do detalhe, em pixels da imagem
var _halo := Rect2() ## elipse onde giram as estrelas; vazia = sem estrelas
var _t := 0.0
var _done := false


func setup(image: String, focus: Vector2, halo := Rect2()) -> void:
	_image = load("res://art/cenas/" + image)
	_focus = focus
	_halo = halo


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var before := _t
	_t += delta
	if before < 0.12 and _t >= 0.12:
		Sfx.play("slam", 0.8)
	if not _done and _t >= CLOSE + OPEN:
		_done = true
		finished.emit()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not _done and _t > 0.4 and event.is_pressed() and not event.is_echo():
		get_viewport().set_input_as_handled()
		_t = CLOSE + OPEN # pular a cena


func _draw() -> void:
	var tex := _image.get_size()
	var wide := size.x > size.y
	# fundo: a própria imagem, ampliada e escura
	var cover := maxf(size.x / tex.x, size.y / tex.y)
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b0816"))
	draw_texture_rect(_image, Rect2((size - tex * cover) / 2.0, tex * cover), false, Color(0.13, 0.1, 0.22))
	# quadro final: à esquerda na tela deitada, em cima na tela em pé
	var area := Rect2(size * Vector2(0.03, 0.06), size * Vector2(0.5, 0.88)) if wide else Rect2(size * Vector2(0.04, 0.04), size * Vector2(0.92, 0.5))
	var fit := minf(area.size.x / tex.x, area.size.y / tex.y)
	var k := ease(clampf((_t - CLOSE) / OPEN, 0.0, 1.0), -2.6)
	var zoom := lerpf(cover * (1.5 + _t * 0.06), fit, k)
	var center := (size / 2.0 - (_focus - tex / 2.0) * zoom).lerp(area.get_center(), k)
	var hit := maxf(0.0, 1.0 - _t * 2.2) # tremida do tombo
	center += Vector2(sin(_t * 91.0), cos(_t * 77.0)) * 22.0 * hit
	draw_set_transform(center, lerpf(0.05, -0.035, k), Vector2(zoom, zoom))
	var r := Rect2(-tex / 2.0, tex)
	draw_rect(r.grow(26.0), Color("08070a"))
	draw_rect(r.grow(16.0), Color("fff6ff"))
	draw_texture_rect(_image, r, false)
	if _halo.has_area():
		for i in 3:
			var a := _t * 2.4 + i * TAU / 3.0
			var at := _halo.get_center() - tex / 2.0 + Vector2(cos(a), sin(a)) * _halo.size / 2.0
			_star(at, 24.0 + 8.0 * sin(a), _t * 3.0 + i)
	draw_set_transform(Vector2.ZERO)
	if _t < 0.25: # clarão do impacto
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 1.0 - _t * 4.0))


func _star(at: Vector2, radius: float, turn: float) -> void:
	for pass_: Array in [[radius + 6.0, Color("08070a")], [radius, Color("ffd84d")]]:
		var pts := PackedVector2Array()
		for i in 10:
			pts.append(at + Vector2.from_angle(turn + i * TAU / 10.0) * (pass_[0] as float) * (1.0 if i % 2 == 0 else 0.5))
		draw_colored_polygon(pts, pass_[1])

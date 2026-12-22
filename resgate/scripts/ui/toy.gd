class_name Toy
extends Control
## Base dos minigames com boneco articulado: fundo, enquadramento, toque, balão de fala e partículas.

const WHO := Color("fff6ff")

var doll: Puppet
var frame := Rect2() ## parte do desenho que precisa caber na tela
var back: Texture2D
var tint := Color.WHITE
var closed := false
var squeeze := 1.0 ## largura do boneco, para a virada
var say_top := 0.1 ## a fala não sobe além disto (fração da tela)

var _item := Sprite2D.new() ## mão, taco, travesseiro...
var _say := Hint.tip(0.0)
var _bits: Array = [] ## [textura, posição, velocidade, idade, lado, cor, gravidade]
var _words: Array = [] ## [texto, posição, idade, cor]
var _t := 0.0
var _jolt := 0.0
var _zoom := 1.0
var _press := -1.0
var _press_at := Vector2.ZERO
var _mouse := Vector2.ZERO
var _font: Font = load("res://fonts/LilitaOne.ttf")


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(doll)
	_item.visible = false
	_item.z_index = 2
	add_child(_item)
	_say.add_theme_font_size_override("font_size", 28)
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_say.size = Vector2(460, 70)
	_say.modulate.a = 0.0
	add_child(_say)
	var top := Top.new()
	top.toy = self
	top.z_index = 3
	add_child(top)
	_fit()


## Área livre do menu: metade esquerda, ou a parte de cima com o celular em pé.
func area() -> Rect2:
	return Rect2(size * Vector2(0.02, 0.12), size * Vector2(0.54, 0.86)) if size.x > size.y else Rect2(size * Vector2(0.03, 0.09), size * Vector2(0.94, 0.45))


func _fit() -> void:
	var a := area()
	_zoom = minf(a.size.x / frame.size.x, a.size.y / frame.size.y)
	doll.scale = Vector2(_zoom * squeeze, _zoom)
	doll.squash = Game.squash
	doll.sway = Game.sway
	doll.position = a.get_center() - frame.get_center() * doll.scale + Vector2(sin(_t * 91.0), cos(_t * 77.0)) * _jolt


func to_art(screen: Vector2) -> Vector2:
	return (screen - doll.position) / doll.scale


func to_screen(art: Vector2) -> Vector2:
	return doll.position + art * doll.scale


# --- Toque: soltar rápido e no lugar é toque; mover é arrastar ---

func _unhandled_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if closed or b == null or not b.pressed or b.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	_mouse = b.position
	_press_at = b.position
	_press = 0.0
	pressed(to_art(b.position))


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var m := event as InputEventMouse
		if _press >= 0.0:
			dragged(to_art(m.position), (m.position - _mouse).length())
		_mouse = m.position
	var b := event as InputEventMouseButton
	if b == null or b.pressed or b.button_index != MOUSE_BUTTON_LEFT or _press < 0.0:
		return
	var quick := _press < 0.3 and b.position.distance_to(_press_at) < 16.0
	_press = -1.0
	doll.grab = -1
	if quick and not closed:
		tapped(to_art(b.position))


func pressed(_at: Vector2) -> void:
	pass


func dragged(at: Vector2, _way: float) -> void:
	doll.grab_to = at


func tapped(_at: Vector2) -> void:
	pass


# --- Efeitos ---

func speak(text: String, time := 1.5) -> void:
	_say.text = text
	var tw := _say.create_tween()
	tw.tween_property(_say, "modulate:a", 1.0, 0.1)
	tw.tween_interval(time)
	tw.tween_property(_say, "modulate:a", 0.0, 0.3)


func word(text: String, at: Vector2, color := Color("ffe24d")) -> void:
	_words.append([text, at, 0.0, color])


func burst(item: String, at: Vector2, n: int, side := 40.0, color := Color.WHITE, fall := 900.0) -> void:
	var tex := Sprites.item(item)
	for i in n:
		if _bits.size() < 90:
			_bits.append([tex, at, Vector2.from_angle(randf() * TAU) * randf_range(120, 520) - Vector2(0, 200), 0.0, side * randf_range(0.7, 1.3), color, fall])


## O objeto vem de fora, acerta o ponto e volta.
func swing(item: String, at: Vector2, from: Vector2, tall: float, turn: float, on_hit: Callable) -> void:
	_item.texture = Sprites.item(item)
	_item.scale = Vector2.ONE * (tall / _item.texture.get_height())
	_item.visible = true
	_item.position = at + from
	_item.rotation = -turn
	var tw := _item.create_tween().set_parallel()
	tw.tween_property(_item, "position", at, 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(_item, "rotation", turn * 0.35, 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.chain().tween_callback(on_hit)
	tw.chain().tween_interval(0.08)
	tw.chain().tween_property(_item, "position", at + from * 1.3, 0.2)
	tw.chain().tween_callback(_item.hide)


func _physics_process(delta: float) -> void:
	if _press >= 0.0:
		_press += delta
	doll.step(delta)


func _process(delta: float) -> void:
	_t += delta
	_jolt = move_toward(_jolt, 0.0, delta * 60.0)
	for b: Array in _bits.duplicate():
		b[2] += Vector2(0, b[6]) * delta
		b[1] += b[2] * delta
		b[3] += delta
		if b[3] > 1.1:
			_bits.erase(b)
	for w: Array in _words.duplicate():
		w[2] += delta
		w[1] += Vector2(0, -90) * delta
		if w[2] > 0.8:
			_words.erase(w)
	_fit()
	_say.position = (to_screen(doll.pos[Puppet.TOP] if doll.visible else Vector2(frame.get_center().x, 0.0)) + Vector2(-230, -170 * _zoom - 70)).clamp(Vector2(8, size.y * say_top), Vector2(maxf(8.0, area().end.x - 460.0), size.y))
	queue_redraw()


func _draw() -> void:
	var tex := back.get_size()
	var k := maxf(size.x / tex.x, size.y / tex.y)
	draw_texture_rect(back, Rect2(Vector2(minf(0.0, (size.x - tex.x * k) * 0.3), size.y - tex.y * k), tex * k), false, tint)
	var side := Rect2(size.x * 0.56, 0, size.x * 0.44, size.y) if size.x > size.y else Rect2(0, size.y * 0.55, size.x, size.y * 0.45)
	draw_rect(side, Color(0.05, 0.03, 0.13, 0.6))


## Força do próximo golpe: o medidor sobe e desce sozinho; acertar o alto é o tapa forte.
func power() -> float:
	return 0.12 + 0.88 * (0.5 - 0.5 * cos(_t * 3.4))


func shows_power() -> bool:
	return true


## Amassa a pele no ponto do golpe e empurra a articulação, os dois pela força.
func smack(i: int, dir: Vector2, force: float, radius := 130.0) -> void:
	doll.dent(i, doll.pos[i], dir, force, radius)
	doll.kick(i, dir.normalized() * (10.0 + 50.0 * force))
	_jolt = 3.0 + 14.0 * force
	if force > 0.85:
		word("NO TALO!", to_screen(doll.pos[i]) + Vector2(0, 70), Color("ff5d8f"))


## Barra no alto, desenhada pela camada de cima.
func bar() -> Array: # [texto, 0..1, cor]
	return []


func on_top(_c: Control) -> void:
	pass


class Top extends Control:
	var toy: Toy

	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		for b: Array in toy._bits:
			var c: Color = b[5]
			c.a = 1.0 - b[3] / 1.1
			draw_set_transform(b[1], b[3] * 5.0)
			draw_texture_rect(b[0], Rect2(Vector2.ONE * -b[4] / 2.0, Vector2.ONE * b[4]), false, c)
		for w: Array in toy._words:
			var c: Color = w[3]
			c.a = minf(1.0, (0.8 - w[2]) * 4.0)
			var s := 1.0 + 0.6 * maxf(0.0, 0.15 - w[2]) / 0.15
			draw_set_transform(w[1], -0.12, Vector2(s, s))
			var wide := toy._font.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
			draw_string_outline(toy._font, Vector2(-wide / 2.0, 0), w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 54, 16, Color(0.03, 0.03, 0.04, c.a))
			draw_string(toy._font, Vector2(-wide / 2.0, 0), w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 54, c)
		draw_set_transform(Vector2.ZERO)
		var b := toy.bar()
		if not b.is_empty():
			var a := toy.area()
			var r := Rect2(a.position.x + 10, 34, a.size.x - 20, 26)
			draw_rect(r.grow(5), Color("08070a"))
			draw_rect(r, Color("2b2346"))
			draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(b[1], 0.0, 1.0), r.size.y)), b[2])
			draw_string_outline(toy._font, r.position + Vector2(10, 21), b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 8, Color("08070a"))
			draw_string(toy._font, r.position + Vector2(10, 21), b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		if toy.shows_power(): # medidor de força, de pé, na beira da área
			var a := toy.area()
			var p := toy.power()
			var m := Rect2(a.end.x - 34.0, a.position.y + 90.0, 22.0, minf(300.0, a.size.y * 0.5))
			draw_rect(m.grow(5), Color("08070a"))
			draw_rect(m, Color("2b2346"))
			draw_rect(Rect2(m.position.x, m.end.y - m.size.y * p, m.size.x, m.size.y * p), Color("ffe24d").lerp(Color("ff3f74"), p))
			draw_rect(Rect2(m.position.x - 4.0, m.position.y + m.size.y * 0.15, m.size.x + 8.0, 3.0), Color.WHITE)
			draw_string_outline(toy._font, Vector2(m.position.x - 52.0, m.end.y + 30.0), "FORÇA", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 8, Color("08070a"))
			draw_string(toy._font, Vector2(m.position.x - 52.0, m.end.y + 30.0), "FORÇA", HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		toy.on_top(self)

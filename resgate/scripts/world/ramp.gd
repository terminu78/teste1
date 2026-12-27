class_name Ramp
extends StaticBody2D
## Telhado inclinado: 6 blocos de base por 3 de altura, sobe para a direita.
## No shopping é escada rolante: `flow` empurra quem pisa (1 sobe, -1 desce).

const SIZE := Vector2(384, 192)
const PULL := 130.0

var flow := 0.0
var _roll := 0.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	z_index = 1
	var poly := CollisionPolygon2D.new()
	poly.polygon = PackedVector2Array([Vector2.ZERO, Vector2(SIZE.x, -SIZE.y), Vector2(SIZE.x, 0)])
	add_child(poly)
	set_process(false)
	if flow != 0.0:
		constant_linear_velocity = Vector2(2, -1).normalized() * PULL * flow
		var eye := VisibleOnScreenNotifier2D.new()
		eye.rect = Rect2(0, -SIZE.y - 80, SIZE.x, SIZE.y + 80)
		eye.screen_entered.connect(set_process.bind(true))
		eye.screen_exited.connect(set_process.bind(false))
		add_child(eye)


func _process(delta: float) -> void:
	_roll = fposmod(_roll + PULL * 0.9 * flow * delta, 32.0)
	queue_redraw()


func inside(p: Vector2) -> bool:
	var l := p - position
	return l.x >= 0.0 and l.x <= SIZE.x and l.y <= 0.0 and l.y >= -l.x * SIZE.y / SIZE.x


func _draw() -> void:
	if flow != 0.0:
		_draw_escalator()
		return
	var park: bool = (get_parent() as Level).theme == "parque"
	var a := Vector2.ZERO
	var b := Vector2(SIZE.x + 5, -SIZE.y)
	draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, 0)]), Color("1d4b57" if park else "4a3c7d"))
	for row in 12: # tijolos só onde cabem inteiros
		for col in 14:
			var r := Rect2(col * 32 - (16 if row % 2 else 0) + 1.5, -(row + 1) * 16 + 1.5, 29, 13)
			if r.position.x > 0 and r.end.x <= b.x and r.position.y > -r.position.x * 0.5 + 16:
				draw_rect(r, Color(("2f7584" if park else "5f4f9c") if (col * 7 + row * 5) % 4 == 0 else ("27616f" if park else "54458c")))
	var n := Vector2(1, 2).normalized() # para dentro do telhado
	for band: Array in [[15.0, 4.0, "08070a"], [8.0, 12.0, "f0435f" if park else "8f7fd6"], [2.5, 4.0, "ffd35c" if park else "d5caff"], [0.0, 3.0, "08070a"]]:
		var off: Vector2 = n * band[0]
		draw_line(a + off, Vector2(b.x, -SIZE.y) + off, Color(band[2]), band[1], true)


func _draw_escalator() -> void:
	var ink := Color("08070a")
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(SIZE.x + 5, -SIZE.y), Vector2(SIZE.x + 5, 0)]), Color("4a1c36"))
	var x := _roll - 32.0
	while x < SIZE.x: # degraus correndo
		var l := maxf(x, 0.0)
		var r := minf(x + 32.0, SIZE.x)
		if r - l > 1.0:
			draw_rect(Rect2(l, -l * 0.5 - 3.0, r - l, minf(13.0, l * 0.5 + 4.0)), Color("dfe6f2"))
			draw_line(Vector2(l, -l * 0.5 - 3.0), Vector2(r, -l * 0.5 - 3.0), Color("ffd35c"), 4.0)
			draw_line(Vector2(l, -l * 0.5 + 11.0), Vector2(l, -l * 0.5 - 4.0), ink, 3.0)
		x += 32.0
	var end := Vector2(SIZE.x, -SIZE.y)
	for band: Array in [[9.0, 42.0, ink], [13.0, 38.0, Color("c8395f")], [13.0, 18.0, Color("ff8fb8")]]: # termina rente ao piso
		draw_colored_polygon(PackedVector2Array([Vector2(band[0] * 2.0, 0), end + Vector2(0, band[0]), end + Vector2(0, band[1]), Vector2(band[1] * 2.0, 0)]), band[2])
	for i in 4: # setas do sentido
		var c := Vector2(96 + i * 76, 28 - (96 + i * 76) * 0.5)
		var way := Vector2(2, -1).normalized() * 9.0 * flow
		var side := way.orthogonal() * 0.7
		draw_polyline(PackedVector2Array([c - way * 0.5 + side, c + way * 0.6, c - way * 0.5 - side]), Color("fff3df"), 4.0, true)
	# corrimão ao fundo
	draw_line(Vector2(4, -70), end + Vector2(0, -68), ink, 11.0, true)
	draw_line(Vector2(4, -70), end + Vector2(0, -68), Color("7a56b3"), 5.0, true)
	for i in 5:
		var px := 8.0 + i * 92.0
		draw_line(Vector2(px, -px * 0.5 - 4.0), Vector2(px, -px * 0.5 - 66.0), Color(0.56, 0.9, 1.0, 0.5), 4.0)

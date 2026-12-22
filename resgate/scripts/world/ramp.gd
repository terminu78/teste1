class_name Ramp
extends StaticBody2D
## Telhado inclinado: 6 blocos de base por 3 de altura, sobe para a direita.

const SIZE := Vector2(384, 192)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	z_index = 1
	var poly := CollisionPolygon2D.new()
	poly.polygon = PackedVector2Array([Vector2.ZERO, Vector2(SIZE.x, -SIZE.y), Vector2(SIZE.x, 0)])
	add_child(poly)


func inside(p: Vector2) -> bool:
	var l := p - position
	return l.x >= 0.0 and l.x <= SIZE.x and l.y <= 0.0 and l.y >= -l.x * SIZE.y / SIZE.x


func _draw() -> void:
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

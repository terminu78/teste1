class_name LayerShape
extends Resource
## Forma simples usada enquanto não há PNG. Coordenadas no espaço da personagem
## (origem entre os pés, Y negativo para cima).

enum Kind { ELLIPSE, SMOOTH, POLYGON, LINE }

@export var kind := Kind.SMOOTH
@export var color := Color.WHITE
@export var points := PackedVector2Array()
@export var center := Vector2.ZERO
@export var radius := Vector2(10, 10)
@export_range(1, 12) var subdivisions := 3
@export var outline_width := 0.0
@export var outline_color := Color(0.12, 0.06, 0.15)


## Gera o contorno final. Chamado só na montagem, nunca por quadro.
func build_points() -> PackedVector2Array:
	match kind:
		Kind.ELLIPSE:
			var result := PackedVector2Array()
			var count := subdivisions * 8
			for i in count:
				result.append(center + Vector2.from_angle(TAU * i / count) * radius)
			return result
		Kind.SMOOTH:
			return _smooth(true)
		Kind.LINE:
			return _smooth(false)
	return points


func _smooth(closed: bool) -> PackedVector2Array:
	var count := points.size()
	if count < 3:
		return points
	var result := PackedVector2Array()
	for i in (count if closed else count - 1):
		var a := points[(i - 1 + count) % count] if closed else points[maxi(i - 1, 0)]
		var b := points[i]
		var c := points[(i + 1) % count]
		var d := points[(i + 2) % count] if closed else points[mini(i + 2, count - 1)]
		for step in subdivisions:
			result.append(b.cubic_interpolate(c, a, d, float(step) / subdivisions))
	if not closed:
		result.append(points[count - 1])
	return result

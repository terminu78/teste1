class_name Dust
extends Node2D
## Poeira dos pés: um único nó desenha todos os grãos, reaproveitados.

const MAX := 28

var _at := PackedVector2Array()
var _v := PackedVector2Array()
var _life := PackedFloat32Array()
var _next := 0
var _on := false


func _ready() -> void:
	z_index = 4
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_at.resize(MAX)
	_v.resize(MAX)
	_life.resize(MAX)


func puff(at: Vector2, n: int, way := 0.0) -> void:
	for i in n:
		_at[_next] = at + Vector2(randf_range(-14, 14), randf_range(-6, 0))
		_v[_next] = Vector2(randf_range(-70, 70) + way * 90.0, randf_range(-70, -15))
		_life[_next] = randf_range(0.7, 1.0)
		_next = (_next + 1) % MAX
	_on = true


func _process(delta: float) -> void:
	if not _on:
		return
	_on = false
	for i in MAX:
		if _life[i] > 0.0:
			_life[i] -= delta * 2.4
			_at[i] += _v[i] * delta
			_v[i] *= 0.95
			_on = true
	queue_redraw()


func _draw() -> void:
	for i in MAX:
		if _life[i] > 0.0:
			draw_circle(_at[i], 4.0 + 9.0 * (1.0 - _life[i]), Color(0.93, 0.9, 1.0, 0.42 * _life[i]))

class_name Jiggle
extends Node2D
## Molejo de desenho animado: o desenho entra aqui dentro e estica, amassa e balança
## conforme o corpo acelera. Escala a partir dos pés (a origem do dono).
## Distorção (Game.squash) é o tamanho; Balanço (Game.sway) é quanto tempo ele treme.

const STIFF := 260.0
const DRIVE := 0.00006 ## aceleração em px/s² vira deformação
const MAX := 0.28

var loose := false ## corpo mais solto: balança mais e por mais tempo
var _q := Vector2.ZERO ## x: inclinação, y: estica (+) ou amassa (-)
var _v := Vector2.ZERO
var _last := Vector2.INF
var _speed := Vector2.ZERO


## Põe o desenho dentro do molejo, sem mudar onde ele aparece.
static func wrap(art: Node2D) -> Jiggle:
	var j := Jiggle.new()
	var owner_node := art.get_parent()
	owner_node.add_child(j)
	owner_node.move_child(j, art.get_index())
	art.reparent(j, false)
	return j


## Pancada direta: dir em px/s, como um tranco.
func bump(dir: Vector2) -> void:
	_v += Vector2(-dir.x, dir.y) * 0.0012 * Game.squash * 2.0


func _physics_process(delta: float) -> void:
	var at: Vector2 = (get_parent() as Node2D).global_position if get_parent() is Node2D else Vector2.ZERO
	if _last == Vector2.INF or delta <= 0.0:
		_last = at
		return
	var speed := (at - _last) / delta
	_last = at
	var push := (speed - _speed) / delta
	_speed = speed
	if push.length_squared() > 1.0e11: # teleporte: ignora
		push = Vector2.ZERO
	var size := Game.squash * 2.0
	var fade := lerpf(26.0, 5.0, Game.sway) * (0.55 if loose else 1.0)
	# parado no ar estica um pouco; tranco para cima ou para baixo amassa e treme
	var goal := Vector2(clampf(-speed.x * 0.00012, -0.08, 0.08), clampf(absf(speed.y) * 0.00005, 0.0, 0.05)) * size
	_v += (Vector2(-push.x * 0.4, push.y) * DRIVE * size) + (goal - _q) * STIFF * delta
	_v *= exp(-fade * delta)
	_q = (_q + _v * delta).clamp(Vector2(-MAX, -MAX), Vector2(MAX, MAX))
	if size <= 0.0:
		_q = Vector2.ZERO
	scale = Vector2(1.0 - _q.y * 0.6, 1.0 + _q.y)
	skew = _q.x

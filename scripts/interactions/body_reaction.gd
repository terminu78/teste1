class_name BodyReaction
extends Node
## Tranco leve do tronco (travesseiro) e esquiva. Mola própria, com limite.

const STIFFNESS := 130.0
const DAMPING := 11.0
const MAX_DEGREES := 5.0
const HAIR_PUSH := 0.35
## Só cabelo e acessórios recebem o tranco; o corpo não.
const PUSHED: Array[StringName] = [&"hair", &"hair_tip", &"fringe", &"chain", &"pendant"]

@export var idle: IdleAnimator
@export var springs: SpringSystem
@export var reactions: ReactionSystem

var _angle := 0.0
var _speed := 0.0


func _ready() -> void:
	process_physics_priority = -2
	reactions.dodged.connect(dodge)


func bump(direction: Vector2) -> void:
	_speed += signf(direction.x) * 45.0
	var impulse := direction.limit_length(1.0) * 700.0 * HAIR_PUSH
	for spring in springs.springs:
		if spring.profile.id in PUSHED:
			spring.push(impulse)


## Sai da frente, no mesmo sentido do movimento da mão.
func dodge(direction: Vector2) -> void:
	_speed += (1.0 if direction.x >= 0.0 else -1.0) * 75.0


func _physics_process(delta: float) -> void:
	_speed += (-STIFFNESS * _angle - DAMPING * _speed) * delta
	_angle = clampf(_angle + _speed * delta, -MAX_DEGREES, MAX_DEGREES)
	if absf(_angle) >= MAX_DEGREES:
		_speed = 0.0
	idle.bump_degrees = _angle

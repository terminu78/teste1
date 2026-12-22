class_name SpringBone
extends RefCounted
## Mola amortecida de um osso, com passo fixo e limites.

# Mantêm a integração estável a 60 passos/s com quaisquer valores de ajuste.
const MAX_STIFFNESS := 900.0
const MAX_DAMPING := 40.0
const MAX_ACCELERATION := 6000.0
## Aceleração (px/s²) de uma inclinação completa do celular.
const TILT_ACCELERATION := 900.0
## Teto do alargamento temporário dos limites e da velocidade de um impulso.
const MAX_LIMIT_SCALE := 3.0
const MAX_PUSH_SPEED := 2400.0
## Quanto o alargamento volta por segundo.
const LIMIT_DECAY := 2.5

var id: StringName
var profile: SpringProfile
## Posição de equilíbrio; muda enquanto o dedo pressiona.
var target := Vector2.ZERO
var offset := Vector2.ZERO
var velocity := Vector2.ZERO
var angle := 0.0
var angular_velocity := 0.0

## Multiplica os limites de deslocamento e giro; decai sozinho até 1.
var limit_scale := 1.0

var _bone: Bone2D
var _parent: Node2D
var _skeleton: Skeleton2D
var _rest_position: Vector2
var _tip: Vector2
var _pivot: Vector2
var _last_anchor: Vector2
var _last_anchor_velocity: Vector2
var _started := false


func _init(data: BoneData, bone: Bone2D, skeleton: Skeleton2D) -> void:
	id = data.id
	profile = data.spring
	_bone = bone
	_parent = bone.get_parent()
	_skeleton = skeleton
	_rest_position = bone.rest.origin
	_tip = data.tip
	_pivot = data.pivot


func reset() -> void:
	target = Vector2.ZERO
	offset = Vector2.ZERO
	velocity = Vector2.ZERO
	angle = 0.0
	angular_velocity = 0.0
	limit_scale = 1.0
	_started = false
	_apply()


## Impulso em px/s, no espaço da personagem.
func push(impulse: Vector2) -> void:
	velocity = (velocity + impulse).limit_length(MAX_PUSH_SPEED)
	if _tip != Vector2.ZERO:
		angular_velocity += _tip.cross(impulse) / _tip.length_squared()


## Deixa a mola passar do limite por um instante (tapa, pancada). Sempre limitado.
func overshoot(amount: float) -> void:
	limit_scale = clampf(maxf(limit_scale, amount), 1.0, MAX_LIMIT_SCALE)


func step(delta: float, tilt: Vector2) -> void:
	limit_scale = maxf(limit_scale - LIMIT_DECAY * delta, 1.0)
	# Tudo relativo ao esqueleto: mover ou redimensionar a cena não sacode a personagem.
	var parent_transform := _skeleton.global_transform.affine_inverse() * _parent.global_transform
	var anchor := parent_transform * _rest_position
	if not _started:
		_started = true
		_last_anchor = anchor
		_last_anchor_velocity = Vector2.ZERO
	var anchor_velocity := (anchor - _last_anchor) / delta
	var anchor_acceleration := ((anchor_velocity - _last_anchor_velocity) / delta).limit_length(MAX_ACCELERATION)
	_last_anchor = anchor
	_last_anchor_velocity = anchor_velocity

	var drive := tilt * TILT_ACCELERATION * profile.tilt - anchor_acceleration * profile.inertia
	drive = drive.rotated(-parent_transform.get_rotation())
	var stiffness := minf(profile.stiffness / profile.mass, MAX_STIFFNESS)
	var damping := minf(profile.damping / profile.mass, MAX_DAMPING)

	velocity += (-stiffness * (offset - target) - damping * velocity + drive) * delta
	offset += velocity * delta
	var max_offset := profile.max_offset * limit_scale
	if offset.length_squared() > max_offset * max_offset:
		offset = offset.limit_length(max_offset)
		var outward := offset.normalized()
		velocity -= outward * maxf(velocity.dot(outward), 0.0)

	var torque := _tip.cross(drive) / _tip.length_squared() if _tip != Vector2.ZERO else 0.0
	angular_velocity += (-stiffness * angle - damping * angular_velocity + torque) * delta
	angle += angular_velocity * delta
	var limit := deg_to_rad(profile.max_rotation * limit_scale)
	if absf(angle) > limit:
		angle = clampf(angle, -limit, limit)
		angular_velocity = 0.0
	_apply()


## Ponto médio do osso em repouso, no espaço da personagem.
func middle() -> Vector2:
	return _pivot + _tip * 0.5


func _apply() -> void:
	_bone.position = _rest_position + offset
	_bone.rotation = angle

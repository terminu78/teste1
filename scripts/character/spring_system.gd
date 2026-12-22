class_name SpringSystem
extends Node
## Avança todas as molas no passo fixo de física e lê a inclinação do celular.

const PUSH_RADIUS := 220.0

@export var rig: CharacterRig

## Inclinação simulada pela tela de ajuste, de -1 a 1. Soma-se ao sensor.
var simulated_tilt := 0.0
var springs: Array[SpringBone] = []
var _tilt := Vector2.ZERO


func _ready() -> void:
	# Depois da animação, para reagir ao movimento do mesmo passo.
	process_physics_priority = 10
	rig.built.connect(_bind)
	if rig.skeleton:
		_bind()


func _bind() -> void:
	springs.clear()
	for bone_data in rig.data.bones:
		if bone_data.spring:
			springs.append(SpringBone.new(bone_data, rig.get_bone(bone_data.id), rig.skeleton))


func _physics_process(delta: float) -> void:
	_tilt = _tilt.lerp(_read_tilt(), 0.15)
	for spring in springs:
		spring.step(delta, _tilt)


func push_profile(profile: SpringProfile, impulse: Vector2) -> void:
	for spring in springs:
		if spring.profile == profile:
			spring.push(impulse)


## Empurra as molas de um perfil, com mais força perto do ponto.
func push_near(profile_id: StringName, point: Vector2, impulse: Vector2) -> void:
	for spring in springs:
		if spring.profile.id == profile_id:
			var strength := 1.0 - spring.middle().distance_to(point) / PUSH_RADIUS
			if strength > 0.0:
				spring.push(impulse * strength)


## Empurra todas as molas de um perfil e alarga o limite por um instante.
func slap_profile(profile_id: StringName, impulse: Vector2, overshoot: float) -> void:
	for spring in springs:
		if spring.profile.id == profile_id:
			spring.push(impulse)
			spring.overshoot(overshoot)


func find(bone_id: StringName) -> SpringBone:
	for spring in springs:
		if spring.id == bone_id:
			return spring
	return null


func reset() -> void:
	for spring in springs:
		spring.reset()


func _read_tilt() -> Vector2:
	var tilt := Vector2(simulated_tilt, 0.0)
	var gravity := Input.get_gravity()
	# Zero significa aparelho sem sensor (ou computador).
	if gravity.length_squared() > 1.0:
		tilt.x += gravity.x / 9.8
	return tilt.clampf(-1.0, 1.0)

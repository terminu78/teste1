class_name ArmGesture
extends Node
## Gesto de afastar a mão do jogador, com o braço do lado tocado
## ou com o outro, quando só um deles tem mão solta (osso do antebraço com ponta).

const DURATION := 1.0
const REACH_END := 0.22
const SWEEP_END := 0.6
## Distância horizontal entre o dedo e a mão dela, no início e no fim do gesto.
const SWEEP := Vector2(110, 290)
const HOLD_SPEED := 9.0
const RELEASE_TIME := 0.5
## Recuo da mão depois do soquinho (px).
const RECOIL := 60.0
const LEAN_DEGREES := 1.8

@export var rig: CharacterRig
@export var idle: IdleAnimator
@export var reactions: ReactionSystem

var _time := -1.0
var _side := 1.0
var _lean := 1.0
var _point := Vector2.ZERO
var _holding := false
var _releasing := false
var _hold_weight := 0.0
var _recoil := 0.0
var _arm: Bone2D
var _forearm: Bone2D
var _hand := Vector2.ZERO


func _ready() -> void:
	process_physics_priority = -3
	reactions.hand_refused.connect(play)
	rig.built.connect(_on_built)


func _on_built() -> void:
	_arm = null
	_finish()


func play(point: Vector2) -> void:
	_finish()
	_side = -1.0 if point.x < 0.0 else 1.0
	_lean = -_side
	if rig.get_tip(&"forearm_l" if _side < 0.0 else &"forearm_r") == Vector2.ZERO:
		_side = -_side
	var suffix := "_l" if _side < 0.0 else "_r"
	_arm = rig.get_bone("arm" + suffix)
	_forearm = rig.get_bone("forearm" + suffix)
	_hand = rig.get_tip("forearm" + suffix)
	if _arm == null or _forearm == null or _hand == Vector2.ZERO:
		return
	_point = point
	_time = 0.0


## Ergue a mão até um ponto e espera release_hold().
func hold(point: Vector2) -> void:
	play(point)
	if _time >= 0.0:
		_holding = true


func release_hold(bumped: bool) -> void:
	if not _holding:
		return
	_holding = false
	_releasing = true
	_time = 0.0
	_recoil = RECOIL if bumped else 0.0


func is_playing() -> bool:
	return _time >= 0.0


func _physics_process(delta: float) -> void:
	if _time < 0.0:
		return
	_time += delta
	if _holding or _releasing:
		_update_hold(delta)
		return
	var progress := _time / DURATION
	if progress >= 1.0:
		_finish()
		return
	var weight := smoothstep(0.0, REACH_END, progress) * (1.0 - smoothstep(SWEEP_END, 1.0, progress))
	var sweep := smoothstep(REACH_END, SWEEP_END, progress)
	_pose(_point + Vector2(_side * lerpf(SWEEP.x, SWEEP.y, sweep), 0.0), weight)
	idle.lean_degrees = _lean * LEAN_DEGREES * weight


func _update_hold(delta: float) -> void:
	if _holding:
		_hold_weight = lerpf(_hold_weight, 1.0, 1.0 - exp(-HOLD_SPEED * delta))
		_pose(_point, _hold_weight)
		return
	var progress := _time / RELEASE_TIME
	if progress >= 1.0:
		_finish()
		return
	_pose(_point + Vector2(_side, -0.3) * _recoil * sin(progress * PI), _hold_weight * (1.0 - smoothstep(0.3, 1.0, progress)))


func _finish() -> void:
	_time = -1.0
	_holding = false
	_releasing = false
	_hold_weight = 0.0
	idle.lean_degrees = 0.0
	if _arm and is_instance_valid(_arm):
		_arm.rotation = 0.0
		_forearm.rotation = 0.0


## Cinemática inversa de dois ossos, com o cotovelo sempre para fora.
func _pose(target: Vector2, weight: float) -> void:
	var to_character := rig.global_transform.affine_inverse()
	var shoulder := to_character * _arm.global_position
	var upper := _forearm.rest.origin
	var a := upper.length()
	var b := _hand.length()
	var reach := target - shoulder
	var distance := clampf(reach.length(), absf(a - b) + 5.0, a + b - 5.0)
	var bend := acos(clampf((a * a + distance * distance - b * b) / (2.0 * a * distance), -1.0, 1.0))
	var elbow_angle := reach.angle() - _side * bend
	var elbow := shoulder + Vector2.from_angle(elbow_angle) * a
	var hand := shoulder + reach.normalized() * distance
	var arm_rotation := wrapf(elbow_angle - upper.angle(), -PI, PI)
	var forearm_rotation := wrapf((hand - elbow).angle() - _hand.angle() - arm_rotation, -PI, PI)
	_arm.rotation = arm_rotation * weight
	_forearm.rotation = forearm_rotation * weight

class_name TwerkController
extends Node
## Modo de dança: quadril e busto balançam no ritmo, com as molas. Opcional, com afeto
## mínimo e energia; dura pouco e gasta energia.

signal mode_changed(active: bool)

const MIN_AFFECTION := 50.0
const MIN_ENERGY := 20.0
const ENERGY_COST := 8.0
const DURATION := 15.0
## 120 batidas por minuto, com um balanço a cada meia batida.
const STEP := 0.25
const HIP_IMPULSE := 500.0
const BUST_IMPULSE := 260.0
const OVERSHOOT := 2.5
const WIGGLE_DEGREES := 2.5
const HEART_EVERY := 2.0

@export var touch: TouchSystem
@export var springs: SpringSystem
@export var idle: IdleAnimator
@export var needs: NeedsSystem
@export var mood: MoodState
@export var reactions: ReactionSystem
@export var effects: Effects
@export var rig: CharacterRig

var active := false
var _left := 0.0
var _beat := 0.0
var _hearts := 0.0
var _side := 1.0


func toggle() -> void:
	if active:
		stop(false)
	else:
		start()


func start() -> bool:
	if active:
		return false
	if not touch.enabled:
		return false
	if mood.affection < MIN_AFFECTION or mood.current() == MoodState.Mood.ANNOYED:
		reactions.trigger(&"twerk_no")
		return false
	if needs.value(NeedsSystem.Need.ENERGY) < MIN_ENERGY:
		reactions.trigger(&"twerk_no")
		return false
	active = true
	_left = DURATION
	_beat = 0.0
	_hearts = 0.0
	idle.wiggle = WIGGLE_DEGREES
	reactions.trigger(&"twerk_start")
	mode_changed.emit(true)
	return true


func stop(finished: bool) -> void:
	if not active:
		return
	active = false
	idle.wiggle = 0.0
	if finished:
		needs.add(NeedsSystem.Need.ENERGY, -ENERGY_COST)
		reactions.trigger(&"twerk_end")
	mode_changed.emit(false)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_left -= delta
	# Dormindo, no banho ou em outra pose, o toque fica desligado.
	if not touch.enabled:
		stop(false)
		return
	if _left <= 0.0:
		stop(true)
		return
	_beat -= delta
	if _beat <= 0.0:
		_beat += STEP
		_side = -_side
		springs.slap_profile(&"thigh", Vector2(_side * HIP_IMPULSE, -HIP_IMPULSE * 0.5), OVERSHOOT)
		springs.slap_profile(&"bust", Vector2(-_side * BUST_IMPULSE * 0.5, BUST_IMPULSE), OVERSHOOT)
	_hearts -= delta
	if _hearts <= 0.0:
		_hearts = HEART_EVERY
		effects.burst(&"heart", rig.get_pivot(&"face"))

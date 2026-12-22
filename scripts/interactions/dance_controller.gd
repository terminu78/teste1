class_name DanceController
extends Node
## Danças (twerk, samba e balé): as molas balançam no ritmo, com um leve movimento do
## corpo. Opcional, com afeto mínimo e energia; dura pouco e gasta energia.

signal mode_changed(active: bool)

const MIN_AFFECTION := 50.0
const MIN_ENERGY := 20.0
const ENERGY_COST := 8.0
const DURATION := 15.0
const OVERSHOOT := 2.5
const HEART_EVERY := 2.0
## `step`: segundos por movimento; `hip`/`bust`/`hair`: impulso nas molas; `wiggle`: tremor do
## tronco (graus); `lean`: balanço lateral (graus); `bob`: sobe e desce do corpo (px);
## `slide`: vai e vem lateral do corpo (px).
const STYLES: Dictionary = {
	&"twerk": {"step": 0.25, "hip": 500.0, "bust": 260.0, "hair": 0.0, "wiggle": 2.5, "lean": 0.0, "bob": 0.0, "slide": 0.0},
	&"samba": {"step": 0.3, "hip": 380.0, "bust": 200.0, "hair": 220.0, "wiggle": 1.2, "lean": 4.0, "bob": 10.0, "slide": 14.0},
	&"ballet": {"step": 0.5, "hip": 120.0, "bust": 80.0, "hair": 160.0, "wiggle": 0.0, "lean": 3.0, "bob": 22.0, "slide": 0.0},
}

@export var touch: TouchSystem
@export var springs: SpringSystem
@export var idle: IdleAnimator
@export var needs: NeedsSystem
@export var mood: MoodState
@export var reactions: ReactionSystem
@export var effects: Effects
@export var rig: CharacterRig

var active := false
var style: StringName = &""
var _left := 0.0
var _beat := 0.0
var _hearts := 0.0
var _side := 1.0
var _time := 0.0
var _body: Bone2D


func toggle(next: StringName) -> void:
	if active and style == next:
		stop(false)
	else:
		stop(false)
		start(next)


func start(next: StringName) -> bool:
	if active or not STYLES.has(next) or not touch.enabled:
		return false
	if mood.affection < MIN_AFFECTION or mood.current() == MoodState.Mood.ANNOYED \
			or needs.value(NeedsSystem.Need.ENERGY) < MIN_ENERGY:
		reactions.trigger(&"twerk_no")
		return false
	active = true
	style = next
	_left = DURATION
	_beat = 0.0
	_hearts = 0.0
	_time = 0.0
	_body = rig.get_bone(&"body")
	idle.wiggle = STYLES[next]["wiggle"]
	reactions.trigger(StringName(String(next) + "_start"))
	mode_changed.emit(true)
	return true


func stop(finished: bool) -> void:
	if not active:
		return
	active = false
	idle.wiggle = 0.0
	idle.lean_degrees = 0.0
	if _body:
		_body.position = _body.rest.origin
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
	var data: Dictionary = STYLES[style]
	var step: float = data["step"]
	_time += delta
	var phase := _time / (step * 4.0) * TAU
	idle.lean_degrees = sin(phase) * float(data["lean"])
	if _body:
		_body.position = _body.rest.origin + Vector2(sin(phase) * float(data["slide"]), -absf(sin(phase * 2.0)) * float(data["bob"]))
	_beat -= delta
	if _beat <= 0.0:
		_beat += step
		_side = -_side
		var hip: float = data["hip"]
		var bust: float = data["bust"]
		springs.slap_profile(&"thigh", Vector2(_side * hip, -hip * 0.5), OVERSHOOT)
		springs.slap_profile(&"bust", Vector2(-_side * bust * 0.5, bust), OVERSHOOT)
		if float(data["hair"]) > 0.0:
			springs.slap_profile(&"hair", Vector2(_side * float(data["hair"]), 0.0), 1.5)
			springs.slap_profile(&"hair_tip", Vector2(_side * float(data["hair"]), 0.0), 1.5)
	_hearts -= delta
	if _hearts <= 0.0:
		_hearts = HEART_EVERY
		effects.burst(&"heart", rig.get_pivot(&"face"))

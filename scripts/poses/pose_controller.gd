class_name PoseController
extends Node
## Vira de costas, alonga e faz o espacate. Só uma transição por vez.

signal stretched

const TURN_TIME := 0.2
const DESCENT_TIME := 1.5
const RISE_TIME := 1.0
const THIN := 0.04
const HAIR_KICK := 55.0
const STRETCH_TIME := 3.0
const STRETCH_DEGREES := 7.0
const STRETCH_ENERGY := 5.0
const MIN_ENERGY := 15.0
const FRONT := &""
const BACK := &"back"
const SPLIT := &"split"
const SPLIT_BACK := &"split_back"
const SELFIE := &"selfie"
const ALL_FOURS := &"all_fours"

@export var rig: CharacterRig
@export var puppet: PosePuppet
@export var idle: IdleAnimator
@export var touch: TouchSystem
@export var tray: ItemTray
@export var needs: NeedsSystem
@export var agility: AgilitySystem
@export var reactions: ReactionSystem
@export var effects: Effects
@export var stage: StageLayout

var current := FRONT
var moving := false
## Ligado por um minigame que usa a pose: tocar não a faz voltar de frente.
var locked := false
var _stretch := -1.0
var _tween: Tween


func _ready() -> void:
	tray.pose_pressed.connect(_on_pressed)
	agility.changed.connect(tray.show_agility)
	agility.unlocked.connect(_on_unlocked)
	# A barra fica pronta depois desta cena.
	tray.show_agility.call_deferred(agility.value)


func is_busy() -> bool:
	return moving or current != FRONT or _stretch >= 0.0


## Tocar nela em qualquer pose só a faz voltar de frente.
func _unhandled_input(event: InputEvent) -> void:
	if current != FRONT and not locked and not moving and event is InputEventScreenTouch and event.pressed:
		get_viewport().set_input_as_handled()
		reactions.trigger(&"pose_back_touched" if current == BACK else (&"selfie_end" if current == SELFIE else &"split_end"))
		go(FRONT)


func _on_pressed(id: StringName) -> void:
	if moving or locked or _stretch >= 0.0:
		return
	match id:
		&"leave":
			go(FRONT)
			tray.show_row(&"main")
		&"turn":
			if go(BACK if current == FRONT else FRONT):
				reactions.trigger(&"pose_back" if current == BACK else &"pose_front")
		&"stretch":
			stretch()
		&"selfie":
			if go(SELFIE if current != SELFIE else FRONT):
				reactions.trigger(&"selfie_start" if current == SELFIE else &"selfie_end")
		&"split_back":
			if not agility.is_unlocked():
				reactions.trigger(&"split_locked")
			elif go(SPLIT_BACK if current != SPLIT_BACK else FRONT):
				reactions.trigger(&"split_back_start" if current == SPLIT_BACK else &"split_end")
		&"split":
			if not agility.is_unlocked():
				reactions.trigger(&"split_locked")
			elif go(SPLIT if current != SPLIT else FRONT):
				reactions.trigger(&"split_start" if current == SPLIT else &"split_end")


func stretch() -> bool:
	if is_busy():
		return false
	if needs.value(NeedsSystem.Need.ENERGY) < MIN_ENERGY:
		reactions.trigger(&"stretch_tired")
		return false
	_stretch = 0.0
	touch.enabled = false
	reactions.trigger(&"stretch")
	return true


func go(target: StringName) -> bool:
	if moving or _stretch >= 0.0 or target == current:
		return false
	if target != FRONT and not rig.data.poses.has(target):
		return false
	var leaving := current
	current = target
	moving = true
	touch.enabled = false
	if _tween:
		_tween.kill()
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	if leaving != FRONT and puppet.pose.has_descent():
		_tween.tween_property(puppet, ^"openness", 0.0, RISE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tween.parallel().tween_property(stage, ^"zoom", 1.0, RISE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_squash, 1.0, THIN, TURN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_swap)
	_tween.tween_method(_squash, THIN, 1.0, TURN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if target != FRONT and rig.data.poses[target].has_descent():
		_tween.tween_property(puppet, ^"openness", 1.0, DESCENT_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_tween.parallel().tween_property(stage, ^"zoom", rig.data.poses[target].camera_zoom, DESCENT_TIME * 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_arrive)
	return true


func _squash(amount: float) -> void:
	if puppet.visible:
		puppet.scale = Vector2(amount, 1.0) * puppet.pose.scale
	else:
		rig.scale.x = amount


func _swap() -> void:
	if current == FRONT:
		puppet.close_pose()
		rig.visible = true
	else:
		rig.visible = false
		rig.scale.x = 1.0
		puppet.open_pose(rig.data.poses[current])
		puppet.openness = 0.0
		puppet.kick(HAIR_KICK)
	_squash(THIN)


func _arrive() -> void:
	moving = false
	if current == FRONT:
		rig.scale.x = 1.0
		touch.enabled = true


func _physics_process(delta: float) -> void:
	if _stretch < 0.0:
		return
	_stretch += delta
	var progress := _stretch / STRETCH_TIME
	if progress >= 1.0:
		_stretch = -1.0
		idle.stretch_degrees = 0.0
		touch.enabled = true
		needs.add(NeedsSystem.Need.ENERGY, -STRETCH_ENERGY)
		agility.add(AgilitySystem.STRETCH)
		stretched.emit()
		return
	# Um lado, depois o outro, parando um instante em cada um.
	var wave := sin(progress * TAU)
	idle.stretch_degrees = STRETCH_DEGREES * signf(wave) * smoothstep(0.0, 0.8, absf(wave))


func _on_unlocked() -> void:
	effects.burst(&"star", rig.get_pivot(&"face"))
	reactions.trigger(&"split_unlocked")

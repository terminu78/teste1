class_name FistBump
extends Node
## Ela ergue a mão e espera o jogador tocar: soquinho!

signal bumped

const WAIT_TIME := 5.0

@export var rig: CharacterRig
@export var touch: TouchSystem
@export var arm: ArmGesture
@export var reactions: ReactionSystem
@export var effects: Effects

var _left := 0.0


func _ready() -> void:
	touch.touch_started.connect(_on_touched)
	reactions.hand_refused.connect(func(_point: Vector2) -> void: _stop())


func is_waiting() -> bool:
	return _left > 0.0


func ask() -> void:
	if is_waiting() or arm.is_playing():
		return
	_left = WAIT_TIME
	reactions.muted_zone = &"hand"
	arm.hold(rig.data.fist_point)
	reactions.trigger(&"fist_ready")


func _on_touched(zone: TouchZone, point: Vector2) -> void:
	if not is_waiting() or zone.id != &"hand":
		return
	_left = 0.0
	arm.release_hold(true)
	effects.burst(&"star", point)
	reactions.trigger(&"fist_bump")
	bumped.emit()
	# O mesmo toque não deve virar também um carinho na mão.
	touch.gesture_finished.connect(_stop, CONNECT_ONE_SHOT)


func _physics_process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_stop()
		arm.release_hold(false)
		reactions.trigger(&"fist_missed")


func _stop() -> void:
	_left = 0.0
	reactions.muted_zone = &""

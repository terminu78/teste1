class_name SleepController
extends Node
## Apaga a luz e recupera energia. Dormindo, ela não recebe toques nem itens.

const NIGHT_ALPHA := 0.58
const FADE := 0.8
const SNORE_INTERVAL := 2.6

@export var rig: CharacterRig
@export var needs: NeedsSystem
@export var touch: TouchSystem
@export var tray: ItemTray
@export var expressions: ExpressionController
@export var reactions: ReactionSystem
@export var effects: Effects
@export var night: Polygon2D

var active := false
var _snore := 0.0
var _tween: Tween


func _ready() -> void:
	night.modulate.a = 0.0
	needs.woke_up.connect(func() -> void: stop(true))


func start(announce := true) -> void:
	if active:
		return
	if announce and needs.value(NeedsSystem.Need.ENERGY) >= 95.0:
		reactions.trigger(&"sleep_not_tired")
		return
	active = true
	needs.sleeping = true
	touch.enabled = false
	_snore = SNORE_INTERVAL
	tray.show_row(&"sleep")
	if announce:
		reactions.trigger(&"sleep_start")
	expressions.hold(&"asleep")
	_fade(NIGHT_ALPHA)


func stop(rested := false) -> void:
	if not active:
		return
	active = false
	needs.sleeping = false
	touch.enabled = true
	tray.show_row(&"main")
	expressions.release()
	reactions.trigger(&"sleep_rested" if rested else &"sleep_woken")
	_fade(0.0)


func _process(delta: float) -> void:
	if not active:
		return
	_snore -= delta
	if _snore <= 0.0:
		_snore = SNORE_INTERVAL
		effects.burst(&"zzz", rig.get_pivot(&"face") + Vector2(120, -120))


func _fade(alpha: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(night, ^"modulate:a", alpha, FADE)

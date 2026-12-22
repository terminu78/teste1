class_name SlapController
extends Node
## Tapinha brincalhão no busto e no quadril, só com o modo ligado de propósito e com
## afeto alto. A física vem das molas: o impulso é limitado e o efeito, passageiro.

signal mode_changed(active: bool)
signal slapped(zone: StringName)

const MIN_AFFECTION := 60.0
## O modo desliga sozinho, para não ficar ligado sem querer.
const MODE_TIME := 20.0
const COOLDOWN := 0.35
## Mais que LIMIT tapas em WINDOW segundos e ela se cansa.
const LIMIT := 6
const WINDOW := 10.0
const IMPULSE := 900.0
const OVERSHOOT := 3.0
## Zona tocada → perfil de mola que balança.
const JIGGLE: Dictionary[StringName, StringName] = {
	&"chest": &"bust",
	&"hips": &"thigh",
}

@export var touch: TouchSystem
@export var springs: SpringSystem
@export var mood: MoodState
@export var reactions: ReactionSystem
@export var effects: Effects

var active := false
var _left := 0.0
var _wait := 0.0
var _times: Array[float] = []


func _ready() -> void:
	touch.slap_made.connect(_on_slap)


func toggle() -> void:
	set_active(not active)


func set_active(value: bool) -> void:
	if value == active:
		return
	active = value
	touch.slap_mode = value
	_left = MODE_TIME if value else 0.0
	mode_changed.emit(value)


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if not active:
		return
	_left -= delta
	# Dormindo, no banho ou de costas, o toque fica desligado.
	if _left <= 0.0 or not touch.enabled:
		set_active(false)


func _on_slap(zone: TouchZone, point: Vector2) -> void:
	if _wait > 0.0 or not JIGGLE.has(zone.id):
		return
	_wait = COOLDOWN
	if mood.affection < MIN_AFFECTION or mood.current() == MoodState.Mood.ANNOYED:
		touch.refuse(zone, point)
		set_active(false)
		return
	var now := Time.get_ticks_msec() / 1000.0
	_times = _times.filter(func(t: float) -> bool: return now - t <= WINDOW)
	_times.append(now)
	if _times.size() > LIMIT:
		_times.clear()
		reactions.trigger(&"slap_enough")
		set_active(false)
		return
	_left = MODE_TIME
	var side := 1.0 if randf() < 0.5 else -1.0
	var impulse := Vector2(side, -0.35).normalized() * IMPULSE
	springs.slap_profile(JIGGLE[zone.id], impulse, OVERSHOOT)
	effects.burst(&"star", point)
	reactions.trigger(StringName("slap_" + zone.id))
	slapped.emit(zone.id)

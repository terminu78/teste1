class_name GrabController
extends Node
## Toque que gruda: o dedo segura uma parte do corpo e as molas seguem a mão; ao soltar,
## ela balança de volta. Mexer forte demais a irrita. Só com o modo ligado e com afeto.

signal mode_changed(active: bool)

const MODE_TIME := 20.0
## Quanto a parte acompanha o dedo, em px do espaço da personagem.
const MAX_PULL := 45.0
const PULL_GAIN := 0.5
const OVERSHOOT := 2.0
const DRAG_PUSH := 0.06
const RELEASE_PUSH := 0.3
const ROUGH_SPEED := 2200.0
## Segundos acumulados de movimento brusco até ela se irritar.
const ROUGH_LIMIT := 1.2
## Zona → evento de fala, afeto mínimo e perfis de mola que acompanham o dedo.
const PARTS: Dictionary = {
	&"face": {"event": &"grab_head", "min": 0.0, "profiles": [&"hair", &"fringe", &"cheek"]},
	&"forehead": {"event": &"grab_head", "min": 0.0, "profiles": [&"hair", &"fringe"]},
	&"hair": {"event": &"grab_head", "min": 0.0, "profiles": [&"hair", &"hair_tip", &"fringe"]},
	&"legs": {"event": &"grab_legs", "min": 40.0, "profiles": [&"thigh"]},
	&"chest": {"event": &"grab_chest", "min": 60.0, "profiles": [&"bust"]},
	&"hips": {"event": &"grab_hips", "min": 60.0, "profiles": [&"thigh"]},
}

@export var touch: TouchSystem
@export var springs: SpringSystem
@export var mood: MoodState
@export var reactions: ReactionSystem

var active := false
var _left := 0.0
var _held: Array[SpringBone] = []
var _start := Vector2.ZERO
var _last_time := 0
var _velocity := Vector2.ZERO
var _rough := 0.0


func _ready() -> void:
	touch.grab_started.connect(_on_started)
	touch.grab_moved.connect(_on_moved)
	touch.grab_ended.connect(_release)


func toggle() -> void:
	set_active(not active)


func set_active(value: bool) -> void:
	if value == active:
		return
	active = value
	touch.grab_mode = value
	_left = MODE_TIME if value else 0.0
	if not value:
		touch.cancel()
		_release()
	mode_changed.emit(value)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_left -= delta
	if _left <= 0.0 or not touch.enabled:
		set_active(false)


func _on_started(zone: TouchZone, point: Vector2) -> void:
	if not PARTS.has(zone.id):
		return
	var part: Dictionary = PARTS[zone.id]
	if mood.affection < part["min"] or mood.current() == MoodState.Mood.ANNOYED:
		touch.refuse(zone, point)
		set_active(false)
		return
	_release()
	for spring in springs.springs:
		if part["profiles"].has(spring.profile.id):
			_held.append(spring)
	_start = point
	_velocity = Vector2.ZERO
	_rough = 0.0
	_last_time = Time.get_ticks_msec()
	_left = MODE_TIME
	reactions.trigger(part["event"])


func _on_moved(point: Vector2, motion: Vector2) -> void:
	if _held.is_empty():
		return
	var now := Time.get_ticks_msec()
	var elapsed := maxf((now - _last_time) / 1000.0, 0.004)
	_last_time = now
	var velocity := motion / elapsed
	_velocity = _velocity.lerp(velocity, 0.5)
	var pull := (point - _start).limit_length(MAX_PULL) * PULL_GAIN
	for spring in _held:
		spring.target = pull
		spring.overshoot(OVERSHOOT)
		spring.push(velocity * DRAG_PUSH)
	if velocity.length() > ROUGH_SPEED:
		_rough += elapsed
	else:
		_rough = maxf(_rough - elapsed, 0.0)
	if _rough >= ROUGH_LIMIT:
		reactions.trigger(&"grab_rough")
		set_active(false)


## Solta: a mola volta ao lugar com um balanço.
func _release() -> void:
	for spring in _held:
		spring.target = Vector2.ZERO
		spring.push(_velocity.limit_length(1500.0) * RELEASE_PUSH)
	_held.clear()

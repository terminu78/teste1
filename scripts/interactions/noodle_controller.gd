class_name NoodleController
extends Node
## Brinquedos de bater (macarrão, guarda-chuva e banana): rápido dá uma batida mole;
## devagar, uma cutucada. Solto sobre ela, o guarda-chuva abre e protege das travessuras.
## Em zona íntima só com afeto alto; fora disso ela recusa.

signal whacked
signal poked

const WHACK_SPEED := 600.0
const WHACK_COOLDOWN := 0.35
const POKE_SPEED := 250.0
const POKE_HOVER := 0.4
const POKE_COOLDOWN := 1.2
const INTIMATE_AFFECTION := 60.0
## Batidas seguidas até ela reclamar, e a janela em segundos.
const LIMIT := 5
const WINDOW := 6.0
const MAX_TILT := 0.6
const TILT_GAIN := 0.0006

@export var rig: CharacterRig
@export var drag: ItemDrag
@export var touch: TouchSystem
@export var body: BodyReaction
@export var mood: MoodState
@export var reactions: ReactionSystem
@export var effects: Effects
@export var prank: PrankController

var _wait := 0.0
var _poke_wait := 0.0
var _hover_since := -1.0
var _times: Array[float] = []


func _ready() -> void:
	drag.moved.connect(_on_moved)
	drag.dropped.connect(_on_dropped)
	drag.canceled.connect(func(_item: ItemData) -> void: _reset_tilt())


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_poke_wait = maxf(_poke_wait - delta, 0.0)


func _on_moved(item: ItemData, point: Vector2, velocity: Vector2) -> void:
	if not _is_toy(item):
		return
	# Ele é mole: pende para o lado contrário ao movimento.
	drag.sprite.rotation = lerpf(drag.sprite.rotation, clampf(velocity.x * TILT_GAIN, -MAX_TILT, MAX_TILT), 0.3)
	var zone := touch.zone_at(rig.to_global(point))
	if zone == null:
		_hover_since = -1.0
		return
	var speed := velocity.length()
	if speed >= WHACK_SPEED:
		_hover_since = -1.0
		_whack(zone, point, velocity)
	elif speed <= POKE_SPEED and item.kind != ItemData.Kind.FOOD:
		var now := Time.get_ticks_msec() / 1000.0
		if _hover_since < 0.0:
			_hover_since = now
		elif now - _hover_since >= POKE_HOVER:
			_hover_since = -1.0
			_poke(zone, point)
	else:
		_hover_since = -1.0


func _on_dropped(item: ItemData, point: Vector2, velocity: Vector2) -> void:
	if not _is_toy(item):
		return
	_reset_tilt()
	_hover_since = -1.0
	var zone := touch.zone_at(rig.to_global(point))
	if zone == null or velocity.length() >= WHACK_SPEED:
		return
	if item.kind == ItemData.Kind.UMBRELLA:
		prank.shield()
	elif item.kind != ItemData.Kind.FOOD:
		_poke(zone, point)


func _is_toy(item: ItemData) -> bool:
	return item.kind == ItemData.Kind.NOODLE or item.kind == ItemData.Kind.UMBRELLA \
		or (item.kind == ItemData.Kind.FOOD and item.id == &"banana")


func _reset_tilt() -> void:
	drag.sprite.rotation = 0.0


func _allowed(zone: TouchZone, point: Vector2) -> bool:
	if zone.intimate and (mood.affection < INTIMATE_AFFECTION or mood.current() == MoodState.Mood.ANNOYED):
		touch.refuse(zone, point)
		return false
	return true


func _whack(zone: TouchZone, point: Vector2, velocity: Vector2) -> void:
	if _wait > 0.0 or not _allowed(zone, point):
		return
	_wait = WHACK_COOLDOWN
	var now := Time.get_ticks_msec() / 1000.0
	_times = _times.filter(func(t: float) -> bool: return now - t <= WINDOW)
	_times.append(now)
	body.bump(velocity.normalized())
	effects.burst(&"star", point)
	whacked.emit()
	if _times.size() > LIMIT:
		_times.clear()
		drag.cancel()
		reactions.trigger(&"noodle_enough")
	else:
		reactions.trigger(&"noodle_whack")


func _poke(zone: TouchZone, point: Vector2) -> void:
	if _poke_wait > 0.0 or not _allowed(zone, point):
		return
	_poke_wait = POKE_COOLDOWN
	effects.burst(&"heart", point)
	poked.emit()
	reactions.trigger(&"noodle_poke")

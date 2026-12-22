class_name PillowController
extends Node
## Guerra de travesseiros: acertos macios fazem rir e, depois de alguns, ela revida.

signal hit(count: int)
signal countered

const HIT_SPEED := 650.0
const HIT_COOLDOWN := 0.4
const FLIGHT_TIME := 0.7
const COUNTER_AFTER := 3
const COUNTER_WINDUP := 0.45
const COUNTER_FLIGHT := 0.4

@export var rig: CharacterRig
@export var drag: ItemDrag
@export var touch: TouchSystem
@export var body: BodyReaction
@export var arm: ArmGesture
@export var reactions: ReactionSystem
@export var effects: Effects
@export var stage: StageLayout
## Travesseiro solto no ar.
@export var sprite: Sprite2D

var hits := 0
var _wait := 0.0
var _velocity := Vector2.ZERO
var _flight := -1.0
var _counter := -1.0
var _scale := 1.0


func _ready() -> void:
	drag.started.connect(_on_started)
	drag.moved.connect(_on_moved)
	drag.dropped.connect(_on_dropped)


func is_countering() -> bool:
	return _counter >= 0.0


func _on_started(item: ItemData) -> void:
	if item.kind == ItemData.Kind.PILLOW:
		_scale = ItemDrag.ITEM_SIZE / item.texture.get_width()
		if not is_countering():
			sprite.texture = item.texture
			sprite.visible = false
			_flight = -1.0


func _on_moved(item: ItemData, point: Vector2, velocity: Vector2) -> void:
	if item.kind == ItemData.Kind.PILLOW and velocity.length() >= HIT_SPEED:
		_try_hit(point, velocity)


func _on_dropped(item: ItemData, point: Vector2, velocity: Vector2) -> void:
	if item.kind != ItemData.Kind.PILLOW or is_countering():
		return
	sprite.position = point
	sprite.scale = Vector2.ONE * _scale
	sprite.rotation = 0.0
	sprite.modulate.a = 1.0
	sprite.visible = true
	_velocity = velocity.limit_length(2600.0)
	_flight = 0.0


func _try_hit(point: Vector2, velocity: Vector2) -> bool:
	if _wait > 0.0 or is_countering() or touch.zone_at(rig.to_global(point)) == null:
		return false
	_wait = HIT_COOLDOWN
	hits += 1
	body.bump(velocity.normalized())
	effects.burst(&"feather", point)
	hit.emit(hits)
	if hits >= COUNTER_AFTER:
		_start_counter()
	else:
		reactions.trigger(&"pillow_hit")
	return true


func _start_counter() -> void:
	hits = 0
	_counter = 0.0
	_flight = -1.0
	drag.cancel()
	sprite.visible = false
	arm.play(Vector2(150, -900))
	reactions.trigger(&"pillow_counter")


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if is_countering():
		_update_counter(delta)
	elif _flight >= 0.0:
		_flight += delta
		_velocity.y += 1500.0 * delta
		sprite.position += _velocity * delta
		sprite.rotation += _velocity.x * 0.002 * delta
		sprite.modulate.a = 1.0 - smoothstep(0.6, 1.0, _flight / FLIGHT_TIME)
		if _velocity.length() >= HIT_SPEED and _try_hit(sprite.position, _velocity):
			_velocity *= -0.25
		if _flight >= FLIGHT_TIME:
			_flight = -1.0
			sprite.visible = false


func _update_counter(delta: float) -> void:
	_counter += delta
	var progress := (_counter - COUNTER_WINDUP) / COUNTER_FLIGHT
	if progress < 0.0:
		return
	# Vem na direção da tela, crescendo.
	sprite.visible = true
	sprite.modulate.a = 1.0
	sprite.position = Vector2(260, -950).lerp(Vector2(0, -850), minf(progress, 1.0))
	sprite.scale = Vector2.ONE * _scale * lerpf(1.0, 6.5, minf(progress, 1.0) ** 2)
	sprite.rotation = progress * 0.7
	if progress >= 1.0:
		_counter = -1.0
		sprite.visible = false
		stage.shake()
		effects.burst(&"feather", Vector2(0, -850))
		countered.emit()

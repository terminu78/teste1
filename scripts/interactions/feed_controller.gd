class_name FeedController
extends Node
## Abre a boca conforme a comida se aproxima, come, mastiga e reage.

signal eaten(item: ItemData)

## Acima disto ela agradece e recusa comida; bebida sempre cabe.
const FULL_ABOVE := 97.0

enum State { IDLE, OFFER, BITE, CHEW, SIP }

const OPEN_START := 420.0
const OPEN_FULL := 130.0
const EAT_RADIUS := 130.0
const AUTO_EAT_RADIUS := 45.0
const BITE_TIME := 0.28
const CHEW_TIME := 1.5
const CHEW_STEP := 0.17
const SIP_TIME := 1.2

@export var rig: CharacterRig
@export var drag: ItemDrag
@export var expressions: ExpressionController
@export var look: LookController
@export var reactions: ReactionSystem
@export var springs: SpringSystem
@export var needs: NeedsSystem
@export var effects: Effects
## Comida em cena, depois que o jogador solta.
@export var sprite: Sprite2D

var state := State.IDLE
var openness := 0.0
var _open_target := 0.0
var _item: ItemData
var _from := Vector2.ZERO
var _scale := 1.0
var _time := 0.0
var _chews := 0
var _mouth: Bone2D


func _ready() -> void:
	process_physics_priority = -3
	drag.started.connect(_on_started)
	drag.moved.connect(_on_moved)
	drag.dropped.connect(_on_dropped)
	drag.canceled.connect(func(_i: ItemData) -> void: _stop_offer())
	rig.built.connect(_bind)
	if rig.skeleton:
		_bind()


func _bind() -> void:
	_mouth = rig.get_bone(&"mouth")
	state = State.IDLE
	sprite.visible = false


func mouth_point() -> Vector2:
	return rig.to_local(_mouth.global_position)


func _is_too_full(item: ItemData) -> bool:
	return item.kind == ItemData.Kind.FOOD and needs.value(NeedsSystem.Need.HUNGER) > FULL_ABOVE


func _is_edible(item: ItemData) -> bool:
	return item.kind == ItemData.Kind.FOOD or item.kind == ItemData.Kind.DRINK


func _on_started(item: ItemData) -> void:
	if _is_edible(item) and state == State.IDLE and not _is_too_full(item):
		state = State.OFFER
		openness = 0.0
		_open_target = 0.0


func _on_moved(item: ItemData, point: Vector2, _velocity: Vector2) -> void:
	look.aim(point)
	if state != State.OFFER or not _is_edible(item):
		return
	var distance := point.distance_to(mouth_point())
	_open_target = 1.0 - smoothstep(OPEN_FULL, OPEN_START, distance)
	if distance < AUTO_EAT_RADIUS:
		drag.consume()
		_eat(item, point)


func _on_dropped(item: ItemData, point: Vector2, _velocity: Vector2) -> void:
	look.release()
	if not _is_edible(item):
		return
	var close := point.distance_to(mouth_point()) <= EAT_RADIUS
	if state != State.OFFER:
		if close and state == State.IDLE:
			reactions.trigger(&"eat_full")
		return
	if close:
		_eat(item, point)
	else:
		_stop_offer()


func _stop_offer() -> void:
	look.release()
	if state == State.OFFER:
		state = State.IDLE
		_open_target = 0.0
		expressions.release()


func _eat(item: ItemData, point: Vector2) -> void:
	_item = item
	_from = point
	_time = 0.0
	_chews = 0
	_open_target = 1.0
	state = State.BITE
	sprite.texture = item.texture
	_scale = ItemDrag.ITEM_SIZE / item.texture.get_width()
	sprite.modulate.a = 1.0
	sprite.rotation = 0.0
	sprite.visible = true
	look.release()


func _physics_process(delta: float) -> void:
	if state == State.IDLE and openness < 0.01:
		return
	openness = lerpf(openness, _open_target, 1.0 - exp(-16.0 * delta))
	_time += delta
	match state:
		State.OFFER:
			_show_openness()
		State.BITE:
			_show_openness()
			_bite()
		State.CHEW:
			_chew()
		State.SIP:
			_sip()
		State.IDLE:
			openness = 0.0
			_mouth.scale.y = 1.0


func _show_openness() -> void:
	if openness > 0.12:
		expressions.hold(&"eager")
		_mouth.scale.y = lerpf(0.35, 1.15, openness)
	else:
		expressions.release()
		_mouth.scale.y = 1.0


func _bite() -> void:
	var progress := minf(_time / BITE_TIME, 1.0)
	var drink := _item.kind == ItemData.Kind.DRINK
	# A bebida para junto aos lábios; a comida entra na boca e some.
	var goal := mouth_point() + (Vector2(52, 38) if drink else Vector2.ZERO)
	sprite.position = _from.lerp(goal, progress)
	sprite.scale = Vector2.ONE * _scale * lerpf(1.0, 0.75 if drink else 0.2, progress)
	if progress < 1.0:
		return
	_time = 0.0
	_open_target = 0.0
	_mouth.scale.y = 1.0
	if drink:
		state = State.SIP
		expressions.hold(&"sipping")
		return
	state = State.CHEW
	sprite.visible = false
	effects.burst(&"crumb", mouth_point())


func _chew() -> void:
	var step := int(_time / CHEW_STEP)
	if step != _chews:
		_chews = step
		expressions.hold(&"chewing" if step % 2 == 0 else &"chewing_open")
		var cheek := springs.find(&"cheek_r" if step % 4 < 2 else &"cheek_l")
		if cheek:
			cheek.push(Vector2(0, -90 if step % 2 == 0 else 90))
	if _time >= CHEW_TIME:
		_finish()


func _sip() -> void:
	var progress := minf(_time / SIP_TIME, 1.0)
	sprite.position = mouth_point() + Vector2(52, 38)
	sprite.rotation = -0.6 * sin(progress * PI)
	sprite.modulate.a = 1.0 - smoothstep(0.8, 1.0, progress)
	if progress >= 1.0:
		_finish()


func _finish() -> void:
	state = State.IDLE
	sprite.visible = false
	expressions.release()
	reactions.trigger(_item.eat_event())
	if _item.favorite:
		effects.burst(&"heart", mouth_point() + Vector2(0, -120))
	eaten.emit(_item)

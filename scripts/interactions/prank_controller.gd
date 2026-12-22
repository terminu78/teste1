class_name PrankController
extends Node
## Travessuras de desenho animado: marreta, torta, balde e bigorna. Cada uma irrita um
## pouco; passando do limite ela revida e fica emburrada por um tempo.

signal pranked(kind: ItemData.Kind)
signal raged

const ANGER: Dictionary[ItemData.Kind, float] = {
	ItemData.Kind.MALLET: 1.0,
	ItemData.Kind.PIE: 1.0,
	ItemData.Kind.BUCKET: 1.2,
	ItemData.Kind.ANVIL: 2.0,
}
const EVENTS: Dictionary[ItemData.Kind, StringName] = {
	ItemData.Kind.MALLET: &"prank_mallet",
	ItemData.Kind.PIE: &"prank_pie",
	ItemData.Kind.BUCKET: &"prank_water",
	ItemData.Kind.ANVIL: &"prank_anvil",
}
const RAGE_AT := 4.0
const SHIELD_TIME := 15.0
const UMBRELLA := preload("res://art/items/umbrella.png")
## A raiva baixa sozinha, por segundo.
const CALM_RATE := 0.12
const SULK_TIME := 25.0
const SPLAT_TIME := 5.0
const WET_TIME := 6.0
const WET_COLOR := Color(0.72, 0.84, 1.0)
const ANVIL_FALL := 0.22
const RAGE_WINDUP := 0.45
const RAGE_FLIGHT := 0.4
const AFFECTION_LOSS := 2.0
const SPLAT := preload("res://art/items/splat.png")
const ANVIL := preload("res://art/items/anvil.png")
const PIE := preload("res://art/items/pie.png")

@export var rig: CharacterRig
@export var drag: ItemDrag
@export var touch: TouchSystem
@export var body: BodyReaction
@export var reactions: ReactionSystem
@export var effects: Effects
@export var stage: StageLayout
@export var mood: MoodState

var anger := 0.0
var _sulk := 0.0
var _shield := 0.0
var _umbrella: Sprite2D
var _splat: Sprite2D
var _tween: Tween
var _wet_tween: Tween


func _ready() -> void:
	drag.dropped.connect(_on_dropped)
	rig.built.connect(_clear_splat)


## Guarda-chuva aberto: por um tempo, as travessuras são barradas.
func shield() -> void:
	_shield = SHIELD_TIME
	if not is_instance_valid(_umbrella):
		_umbrella = _overlay(UMBRELLA, rig, 3.0)
		_umbrella.position = Vector2(0, -1500)
	reactions.trigger(&"umbrella_open")


func is_shielded() -> bool:
	return _shield > 0.0


## Deixa-a emburrada (por exemplo, depois de uma briga).
func sulk() -> void:
	_sulk = SULK_TIME
	mood.annoy()


func is_sulking() -> bool:
	return _sulk > 0.0


func _physics_process(delta: float) -> void:
	anger = maxf(anger - CALM_RATE * delta, 0.0)
	if _shield > 0.0:
		_shield -= delta
		if _shield <= 0.0 and is_instance_valid(_umbrella):
			_umbrella.queue_free()
	if _sulk > 0.0:
		_sulk -= delta
		# Emburrada, ela recusa também tapinha e agarrão.
		if mood.current() != MoodState.Mood.ANNOYED:
			mood.annoy()


func _on_dropped(item: ItemData, point: Vector2, velocity: Vector2) -> void:
	if not ANGER.has(item.kind) or touch.zone_at(rig.to_global(point)) == null:
		return
	if is_sulking():
		reactions.trigger(&"prank_sulk")
		return
	if is_shielded():
		effects.burst(&"drop", point)
		reactions.trigger(&"umbrella_block")
		return
	match item.kind:
		ItemData.Kind.MALLET:
			body.bump(velocity.normalized() if velocity.length() > 1.0 else Vector2.RIGHT)
			effects.burst(&"star", point)
		ItemData.Kind.PIE:
			_throw_pie()
			effects.burst(&"crumb", point)
		ItemData.Kind.BUCKET:
			_soak(point)
		ItemData.Kind.ANVIL:
			_drop_anvil(point)
	pranked.emit(item.kind)
	mood.annoy()
	anger += ANGER[item.kind]
	if anger >= RAGE_AT:
		_rage()
	else:
		reactions.trigger(EVENTS[item.kind])


func _overlay(texture: Texture2D, parent: Node, scale: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = Vector2.ONE * scale
	sprite.z_as_relative = false
	sprite.z_index = 70
	parent.add_child(sprite)
	return sprite


func _throw_pie() -> void:
	_clear_splat()
	_splat = _overlay(SPLAT, rig.get_bone(&"head"), 1.5)
	_splat.global_position = rig.get_bone(&"nose").global_position
	_tween = create_tween()
	_tween.tween_interval(SPLAT_TIME)
	_tween.tween_property(_splat, ^"modulate:a", 0.0, 0.8)
	_tween.tween_callback(_clear_splat)


func _clear_splat() -> void:
	if _tween:
		_tween.kill()
	if is_instance_valid(_splat):
		_splat.queue_free()
	_splat = null


func _soak(point: Vector2) -> void:
	for offset in [Vector2.ZERO, Vector2(-90, -40), Vector2(90, -40)]:
		effects.burst(&"drop", point + offset)
	if _wet_tween:
		_wet_tween.kill()
	_wet_tween = create_tween()
	_wet_tween.tween_property(rig, ^"modulate", WET_COLOR, 0.2)
	_wet_tween.tween_interval(WET_TIME)
	_wet_tween.tween_property(rig, ^"modulate", Color.WHITE, 1.0)


func _drop_anvil(point: Vector2) -> void:
	var sprite := _overlay(ANVIL, rig, 2.0)
	sprite.position = Vector2(point.x, point.y - 1500.0)
	var fall := create_tween()
	fall.tween_property(sprite, ^"position:y", point.y - 60.0, ANVIL_FALL).set_ease(Tween.EASE_IN)
	fall.tween_callback(func() -> void:
		stage.shake()
		body.bump(Vector2.DOWN)
		effects.burst(&"star", point))
	fall.tween_interval(0.6)
	fall.tween_property(sprite, ^"modulate:a", 0.0, 0.4)
	fall.tween_callback(sprite.queue_free)


## Revide: uma torta vem na direção da tela e ela fica emburrada.
func _rage() -> void:
	anger = 0.0
	_sulk = SULK_TIME
	mood.affection -= AFFECTION_LOSS
	drag.cancel()
	reactions.trigger(&"prank_rage")
	var pie := _overlay(PIE, rig, 1.0)
	pie.visible = false
	var flight := create_tween()
	flight.tween_interval(RAGE_WINDUP)
	flight.tween_callback(pie.set_visible.bind(true))
	flight.tween_method(_fly.bind(pie), 0.0, 1.0, RAGE_FLIGHT)
	flight.tween_callback(func() -> void:
		pie.queue_free()
		stage.shake()
		effects.burst(&"crumb", Vector2(0, -850))
		raged.emit())


## Vem na direção da tela, crescendo.
func _fly(t: float, pie: Sprite2D) -> void:
	pie.position = Vector2(260, -950).lerp(Vector2(0, -850), t)
	pie.scale = Vector2.ONE * lerpf(1.0, 6.5, t * t)
	pie.rotation = t * 0.7

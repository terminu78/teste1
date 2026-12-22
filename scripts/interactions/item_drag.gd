class_name ItemDrag
extends Node
## Leva um item da bandeja até a personagem, seguindo um único dedo.
## Os pontos emitidos estão no espaço da personagem; a velocidade, em px/s.

signal started(item: ItemData)
signal moved(item: ItemData, point: Vector2, velocity: Vector2)
signal dropped(item: ItemData, point: Vector2, velocity: Vector2)
signal canceled(item: ItemData)

const ITEM_SIZE := 150.0
## O item fica um pouco acima do dedo, para não ser tapado.
const LIFT := Vector2(0, -60)

@export var tray: ItemTray
@export var touch: TouchSystem
@export var sprite: Sprite2D
## Campos pintados (atração, repulsão, sucção, vazio); opcional.
@export var field: BodyPaint

var item: ItemData
var _finger := -1
var _last_time := 0
var _velocity := Vector2.ZERO
var _point := Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and item == null:
			var picked := tray.item_at(event.position)
			if picked:
				_begin(picked, event)
				get_viewport().set_input_as_handled()
		elif event.index == _finger and item:
			get_viewport().set_input_as_handled()
			if event.canceled:
				cancel()
			elif not event.pressed:
				_end()
	elif event is InputEventScreenDrag and item and event.index == _finger:
		get_viewport().set_input_as_handled()
		_follow(event.position)
		if item:
			moved.emit(item, _point, _velocity)


## Encerra o arrasto sem soltar o item; quem chamou assume o que acontece depois.
func consume() -> void:
	item = null
	_finger = -1
	sprite.visible = false


func cancel() -> void:
	if item:
		var old := item
		consume()
		canceled.emit(old)


func _begin(picked: ItemData, event: InputEventScreenTouch) -> void:
	item = picked
	_finger = event.index
	_velocity = Vector2.ZERO
	_last_time = Time.get_ticks_msec()
	sprite.texture = picked.texture
	sprite.scale = Vector2.ONE * ITEM_SIZE / picked.texture.get_width()
	sprite.position = event.position + LIFT
	sprite.visible = true
	_point = touch.to_character(sprite.position)
	started.emit(picked)


func _follow(screen_point: Vector2) -> void:
	sprite.position = screen_point + LIFT
	var point := touch.to_character(sprite.position)
	var now := Time.get_ticks_msec()
	var elapsed := maxf((now - _last_time) / 1000.0, 0.004)
	_velocity = _velocity.lerp((point - _point) / elapsed, 0.5)
	_last_time = now
	_point = point
	if field:
		# Atração e repulsão deslocam o item (e o desenho) sob o dedo.
		var shift := field.drag_offset(point)
		if shift != Vector2.ZERO:
			_point = point + shift
			sprite.position = touch.rig.get_global_transform_with_canvas() * _point


func _end() -> void:
	# Dedo parado antes de soltar não é arremesso.
	if Time.get_ticks_msec() - _last_time > 120:
		_velocity = Vector2.ZERO
	var old := item
	consume()
	var landing := _point
	if field:
		var verdict := field.judge_drop(old, _point)
		if verdict.is_empty():
			return
		landing = verdict["point"]
	dropped.emit(old, landing, _velocity)

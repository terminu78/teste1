class_name TouchSystem
extends Node
## Lê o primeiro dedo, descobre a zona (Area2D) e emite gestos.
## Todos os pontos emitidos estão no espaço da personagem.

signal touch_started(zone: TouchZone, point: Vector2)
signal touch_moved(zone: TouchZone, point: Vector2, motion: Vector2)
signal touch_ended
signal gesture_made(zone: TouchZone, gesture: GestureRecognizer.Gesture, point: Vector2)
## Depois do último gesto do toque.
signal gesture_finished
signal intimate_touched(zone: TouchZone, point: Vector2)
## Toque numa zona `slappable` com `slap_mode` ligado.
signal slap_made(zone: TouchZone, point: Vector2)
signal grab_started(zone: TouchZone, point: Vector2)
signal grab_moved(point: Vector2, motion: Vector2)
signal grab_ended

const ZONE_LAYER := 1 << 8
const ELLIPSE_POINTS := 14

@export var rig: CharacterRig
## Zonas de vazio pintadas deixam o toque passar; opcional.
@export var field: BodyPaint

## Desligado enquanto ela dorme.
var enabled := true:
	set(value):
		enabled = value
		if not value:
			cancel()
## Abaixo deste Y, no espaço da personagem, algo tapa o toque (banheira).
var lower_limit := INF
## Ligado só pelo SlapController; fora dele, zona íntima sempre recusa.
var slap_mode := false
## Ligado só pelo GrabController.
var grab_mode := false
var _grabbing := false
var _recognizer := GestureRecognizer.new()
var _query := PhysicsPointQueryParameters2D.new()
var _zones: Dictionary[int, TouchZone] = {}
var _finger := -1
var _zone: TouchZone
var _point: Vector2


func _ready() -> void:
	_query.collide_with_areas = true
	_query.collide_with_bodies = false
	_query.collision_mask = ZONE_LAYER
	_recognizer.recognized.connect(_on_recognized)
	rig.built.connect(_bind)
	if rig.skeleton:
		_bind()


func _bind() -> void:
	cancel()
	_zones.clear()
	for zone in rig.data.zones:
		var points := PackedVector2Array()
		for i in ELLIPSE_POINTS:
			points.append(Vector2.from_angle(TAU * i / ELLIPSE_POINTS) * zone.radius)
		var shape := ConvexPolygonShape2D.new()
		shape.points = points
		var collision := CollisionShape2D.new()
		collision.shape = shape
		var area := Area2D.new()
		area.collision_layer = ZONE_LAYER
		area.collision_mask = 0
		area.monitoring = false
		area.input_pickable = false
		area.add_child(collision)
		area.position = zone.center - rig.get_pivot(zone.bone_id)
		rig.get_bone(zone.bone_id).add_child(area)
		_zones[area.get_instance_id()] = zone


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.canceled:
			if event.index == _finger:
				cancel()
		elif event.pressed and _finger == -1:
			_press(event)
		elif not event.pressed and event.index == _finger:
			_release()
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(event)


func _physics_process(_delta: float) -> void:
	if _recognizer.pressed:
		_recognizer.tick(_now())


## Zona sob um ponto da tela, ou null.
func zone_at(canvas_point: Vector2) -> TouchZone:
	if not enabled or rig.to_local(canvas_point).y > lower_limit:
		return null
	if field and field.is_void(rig.to_local(canvas_point)):
		return null
	_query.position = canvas_point
	var best: TouchZone = null
	for hit in rig.get_world_2d().direct_space_state.intersect_point(_query, 16):
		var zone: TouchZone = _zones.get(hit.collider_id)
		if zone and (best == null or zone.priority > best.priority):
			best = zone
	return best


func cancel() -> void:
	_recognizer.cancel()
	_zone = null
	if _grabbing:
		_grabbing = false
		grab_ended.emit()
	if _finger != -1:
		_finger = -1
		touch_ended.emit()
		gesture_finished.emit()


## Mesma recusa do toque direto, para itens soltos em zona íntima.
func refuse(zone: TouchZone, point: Vector2) -> void:
	intimate_touched.emit(zone, point)


func swipe_direction() -> Vector2:
	return _recognizer.swipe_direction


## Converte um ponto da tela para o espaço da personagem.
func to_character(screen_point: Vector2) -> Vector2:
	return rig.global_transform.affine_inverse() * _to_canvas(screen_point)


func _press(event: InputEventScreenTouch) -> void:
	_zone = zone_at(_to_canvas(event.position))
	if _zone == null:
		return
	_point = to_character(event.position)
	if slap_mode and _zone.slappable:
		# Tapa é instantâneo: nenhum dedo fica preso, e arrastar depois não faz nada.
		var slapped := _zone
		_zone = null
		slap_made.emit(slapped, _point)
		return
	_finger = event.index
	if grab_mode and _zone.grabbable:
		_grabbing = true
		grab_started.emit(_zone, _point)
		return
	if _zone.intimate:
		_refuse()
		return
	touch_started.emit(_zone, _point)
	_recognizer.press(_point, _zone.id, _now())


func _drag(event: InputEventScreenDrag) -> void:
	if _grabbing:
		var held := to_character(event.position)
		var shift := held - _point
		_point = held
		grab_moved.emit(held, shift)
		return
	var zone := zone_at(_to_canvas(event.position))
	var point := to_character(event.position)
	var motion := point - _point
	_point = point
	if zone and zone.intimate:
		_zone = zone
		_refuse()
		return
	# Ao sair do corpo, mantém a última zona, para o gesto ainda ter dono.
	if zone:
		_zone = zone
	touch_moved.emit(zone, point, motion)
	_recognizer.move(point, zone.id if zone else &"", _now())


func _release() -> void:
	if _grabbing:
		_grabbing = false
		_finger = -1
		_zone = null
		grab_ended.emit()
		touch_ended.emit()
		gesture_finished.emit()
		return
	_finger = -1
	_recognizer.release(_now())
	_zone = null
	touch_ended.emit()
	gesture_finished.emit()


## Encerra o toque: para continuar, é preciso levantar o dedo.
func _refuse() -> void:
	var zone := _zone
	cancel()
	intimate_touched.emit(zone, _point)


func _on_recognized(gesture: GestureRecognizer.Gesture) -> void:
	if _zone:
		gesture_made.emit(_zone, gesture, _point)


func _to_canvas(screen_point: Vector2) -> Vector2:
	return rig.get_canvas_transform().affine_inverse() * screen_point


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

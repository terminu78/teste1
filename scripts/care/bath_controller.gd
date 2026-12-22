class_name BathController
extends Node
## Banho de banheira: ensaboar com a esponja e enxaguar com o chuveirinho.

signal finished

const FOAM := preload("res://art/items/foam.png")
const FOAM_TARGET := 14
const FOAM_SPACING := 58.0
const RINSE_RADIUS := 120.0
const DROP_INTERVAL := 0.18
## Quanto ela desce para dentro da banheira (px).
const SINK := 330.0
## Abaixo disto, no espaço dela, a banheira tapa o toque.
const RIM := -850.0
## Espuma fixa sobre o colo e o maiô, do início ao fim.
const COVER: Array[Vector2] = [
	Vector2(-60, -1000), Vector2(10, -985), Vector2(80, -990), Vector2(150, -970),
	Vector2(-50, -925), Vector2(25, -910), Vector2(100, -915), Vector2(165, -900),
]

@export var rig: CharacterRig
@export var drag: ItemDrag
@export var touch: TouchSystem
@export var tray: ItemTray
@export var needs: NeedsSystem
@export var reactions: ReactionSystem
@export var effects: Effects
@export var scenery: Node2D

var active := false
var _home := Vector2.ZERO
var _free: Array[Sprite2D] = []
var _foams: Array[Sprite2D] = []
var _covers: Array[Sprite2D] = []
var _soaped := 0
var _gain := 0.0
var _drop_wait := 0.0


func _ready() -> void:
	scenery.visible = false
	drag.moved.connect(_on_moved)


func soaped() -> int:
	return _soaped


func foam_left() -> int:
	return _foams.size()


func start() -> void:
	if active:
		return
	active = true
	_soaped = 0
	_gain = (NeedsSystem.FULL - needs.value(NeedsSystem.Need.HYGIENE)) / FOAM_TARGET
	_home = rig.position
	rig.position.y += SINK
	rig.set_outfit(&"bath")
	scenery.visible = true
	touch.lower_limit = RIM
	for i in FOAM_TARGET:
		_free.append(_make_foam())
	for point in COVER:
		var foam := _make_foam()
		_place(foam, &"torso", point)
		_covers.append(foam)
	tray.show_row(&"bath")
	reactions.trigger(&"bath_start")


func stop() -> void:
	if not active:
		return
	active = false
	for group: Array[Sprite2D] in [_free, _foams, _covers]:
		for foam in group:
			foam.queue_free()
		group.clear()
	rig.position = _home
	rig.set_outfit(CharacterRig.DEFAULT_OUTFIT)
	scenery.visible = false
	touch.lower_limit = INF
	tray.show_row(&"main")


func _on_moved(item: ItemData, point: Vector2, _velocity: Vector2) -> void:
	if not active:
		return
	if item.kind == ItemData.Kind.SPONGE:
		_soap(point)
	elif item.kind == ItemData.Kind.SHOWER:
		_rinse(point)


func _soap(point: Vector2) -> void:
	if _free.is_empty() or point.y > RIM:
		return
	var zone := touch.zone_at(rig.to_global(point))
	# Zonas íntimas já estão cobertas de espuma e não reagem.
	if zone == null or zone.intimate:
		return
	for foam in _foams:
		if rig.to_local(foam.global_position).distance_to(point) < FOAM_SPACING:
			return
	var added: Sprite2D = _free.pop_back()
	_place(added, zone.bone_id, point)
	_foams.append(added)
	_soaped += 1
	if _free.is_empty():
		reactions.trigger(&"bath_soaped")


func _rinse(point: Vector2) -> void:
	if _drop_wait <= 0.0:
		_drop_wait = DROP_INTERVAL
		effects.burst(&"drop", point + Vector2(-40, 40))
	for i in range(_foams.size() - 1, -1, -1):
		var foam := _foams[i]
		if rig.to_local(foam.global_position).distance_to(point) <= RINSE_RADIUS:
			_foams.remove_at(i)
			foam.visible = false
			foam.queue_free()
			needs.add(NeedsSystem.Need.HYGIENE, _gain)
	if _foams.is_empty() and _free.is_empty() and _soaped == FOAM_TARGET:
		_soaped = 0
		needs.set_value(NeedsSystem.Need.HYGIENE, NeedsSystem.FULL)
		effects.burst(&"star", rig.get_pivot(&"face"))
		reactions.trigger(&"bath_done")
		finished.emit()


func _process(delta: float) -> void:
	_drop_wait = maxf(_drop_wait - delta, 0.0)


func _make_foam() -> Sprite2D:
	var foam := Sprite2D.new()
	foam.texture = FOAM
	foam.scale = Vector2.ONE * randf_range(0.85, 1.15)
	foam.z_as_relative = false
	foam.z_index = 34
	foam.visible = false
	rig.add_child(foam)
	return foam


func _place(foam: Sprite2D, bone_id: StringName, point: Vector2) -> void:
	var bone := rig.get_bone(bone_id)
	foam.reparent(bone, false)
	foam.position = bone.to_local(rig.to_global(point))
	foam.visible = true

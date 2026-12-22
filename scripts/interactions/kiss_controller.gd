class_name KissController
extends Node
## Beijo levado com o dedo: bochecha, testa, mão e, com afeto, um selinho.

signal kissed(place: StringName)

const LIPS_RADIUS := 42.0
const MARK_TIME := 4.0
const LIPS_AFFECTION := 50.0
const MARK := preload("res://art/items/kiss_mark.png")

@export var rig: CharacterRig
@export var drag: ItemDrag
@export var touch: TouchSystem
@export var mood: MoodState
@export var reactions: ReactionSystem
@export var effects: Effects

var _mark: Sprite2D
var _tween: Tween


func _ready() -> void:
	drag.dropped.connect(_on_dropped)
	rig.built.connect(_remove_mark)


func _on_dropped(item: ItemData, point: Vector2, _velocity: Vector2) -> void:
	if item.kind != ItemData.Kind.KISS:
		return
	var zone := touch.zone_at(rig.to_global(point))
	if zone == null:
		return
	if zone.intimate:
		touch.refuse(zone, point)
		return
	var lips := rig.to_local(rig.get_bone(&"mouth").global_position)
	if point.distance_to(lips) <= LIPS_RADIUS:
		if mood.affection >= LIPS_AFFECTION and mood.current() != MoodState.Mood.ANNOYED:
			_kiss(&"lips", point)
		else:
			reactions.trigger(&"kiss_offer_cheek")
		return
	match zone.id:
		&"cheek", &"face":
			_kiss(&"cheek", point)
			_leave_mark(zone, point)
		&"forehead", &"hair":
			_kiss(&"forehead", point)
		&"hand", &"shoulder":
			_kiss(&"hand", point)
			_leave_mark(zone, point)
		_:
			reactions.trigger(&"kiss_tickle")


func _kiss(place: StringName, point: Vector2) -> void:
	reactions.trigger("kiss_" + place)
	effects.burst(&"heart", point)
	kissed.emit(place)


func _leave_mark(zone: TouchZone, point: Vector2) -> void:
	_remove_mark()
	_mark = Sprite2D.new()
	_mark.texture = MARK
	_mark.scale = Vector2.ONE * 0.7
	_mark.rotation = randf_range(-0.3, 0.3)
	_mark.z_as_relative = false
	_mark.z_index = 29
	var bone := rig.get_bone(zone.bone_id)
	bone.add_child(_mark)
	_mark.global_position = rig.to_global(point)
	_tween = create_tween()
	_tween.tween_interval(MARK_TIME)
	_tween.tween_property(_mark, ^"modulate:a", 0.0, 0.6)
	_tween.tween_callback(_remove_mark)


func _remove_mark() -> void:
	if _tween:
		_tween.kill()
	if is_instance_valid(_mark):
		_mark.queue_free()
	_mark = null

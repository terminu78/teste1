class_name LookController
extends Node
## Olhos, rosto e cabeça seguem o dedo; a bochecha cede no ponto tocado.

const FOLLOW_SPEED := 9.0
const RETURN_DELAY := 0.7
const REACH := 420.0
const HEAD_DEGREES := 5.0
const FACE_SHIFT := Vector2(8, 6)
const NOSE_SHIFT := Vector2(5, 3)
const IRIS_SHIFT := Vector2(9, 5)
const PRESS_DEPTH := 7.0
const DRAG_PUSH := 9.0
const FACE_CENTER := &"face"

@export var rig: CharacterRig
@export var idle: IdleAnimator
@export var touch: TouchSystem
@export var springs: SpringSystem

var look := Vector2.ZERO
var _target := Vector2.ZERO
var _touching := false
var _wait := 0.0
var _center := Vector2.ZERO
var _face: Bone2D
var _nose: Bone2D
var _iris_left: Bone2D
var _iris_right: Bone2D
var _pressed: SpringBone
var _press_start := Vector2.ZERO


func _ready() -> void:
	process_physics_priority = -4
	rig.built.connect(_bind)
	touch.touch_started.connect(_on_started)
	touch.touch_moved.connect(_on_moved)
	touch.touch_ended.connect(_on_ended)
	if rig.skeleton:
		_bind()


func _bind() -> void:
	_pressed = null
	_face = rig.get_bone(FACE_CENTER)
	_nose = rig.get_bone(&"nose")
	_iris_left = rig.get_bone(&"iris_l")
	_iris_right = rig.get_bone(&"iris_r")
	_center = rig.get_pivot(FACE_CENTER)


func _on_started(zone: TouchZone, point: Vector2) -> void:
	aim(point)
	if zone.press_bone.is_empty():
		return
	_pressed = springs.find(zone.press_bone)
	if _pressed:
		_press_start = point
		# Uma vez por toque: a deformação passa a ter centro no dedo.
		rig.recenter_binding(zone.press_bone, point)
		_pressed.target = _press_offset(point)


func _on_moved(zone: TouchZone, point: Vector2, motion: Vector2) -> void:
	aim(point)
	if _pressed:
		_pressed.target = _press_offset(point)
	elif zone:
		for profile_id in zone.drag_profiles:
			springs.push_near(profile_id, point, motion * DRAG_PUSH)


func _on_ended() -> void:
	_touching = false
	_wait = RETURN_DELAY
	if _pressed:
		_pressed.target = Vector2.ZERO
		_pressed = null


func release() -> void:
	_on_ended()


func aim(point: Vector2) -> void:
	_touching = true
	_target = ((point - _center) / REACH).limit_length(1.0)


func _press_offset(point: Vector2) -> Vector2:
	var inward := (_center - _press_start).normalized() * PRESS_DEPTH
	return inward + (point - _press_start) * 0.5


func _physics_process(delta: float) -> void:
	if not _touching and _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_target = Vector2.ZERO
	look = look.lerp(_target, 1.0 - exp(-FOLLOW_SPEED * delta))
	idle.look_degrees = look.x * HEAD_DEGREES
	_shift(_face, FACE_SHIFT)
	_shift(_nose, NOSE_SHIFT)
	_shift(_iris_left, IRIS_SHIFT)
	_shift(_iris_right, IRIS_SHIFT)


func _shift(bone: Bone2D, amount: Vector2) -> void:
	if bone:
		bone.position = bone.rest.origin + look * amount

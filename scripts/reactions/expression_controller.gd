class_name ExpressionController
extends Node
## Aplica expressões com transição suave e volta à expressão do humor atual.

const BLEND_SPEED := 12.0
const BROW_LEFT := &"brow_l"
const BROW_RIGHT := &"brow_r"

@export var rig: CharacterRig
@export var idle: IdleAnimator
@export var mood: MoodState
@export var reactions: ReactionSystem

var current: ExpressionData
var _held := false
var _by_id: Dictionary[StringName, ExpressionData] = {}
var _brow_left: Bone2D
var _brow_right: Bone2D
var _blush: CanvasItem
var _left := 0.0
var _lid := 0.3
var _raise := 0.0
var _tilt := 0.0
var _blush_amount := 0.4


func _ready() -> void:
	process_physics_priority = -5
	rig.built.connect(_bind)
	reactions.expression_requested.connect(show_expression)
	mood.changed.connect(_on_mood_changed)
	if rig.skeleton:
		_bind()


func _bind() -> void:
	_by_id.clear()
	for expression in rig.data.expressions:
		_by_id[expression.id] = expression
	_brow_left = rig.get_bone(BROW_LEFT)
	_brow_right = rig.get_bone(BROW_RIGHT)
	_blush = rig.get_mesh(&"cheeks")
	_left = 0.0
	_held = false
	_apply(_resting())


func show_expression(id: StringName) -> void:
	var expression: ExpressionData = _by_id.get(id)
	if expression and not _held:
		_left = expression.duration
		_apply(expression)


## Mantém uma expressão até release(), por exemplo enquanto come.
func hold(id: StringName) -> void:
	var expression: ExpressionData = _by_id.get(id)
	if expression and (not _held or current != expression):
		_held = true
		_left = 0.0
		_apply(expression)


func release() -> void:
	if _held:
		_held = false
		_apply(_resting())


func _on_mood_changed() -> void:
	if _left <= 0.0 and not _held:
		_apply(_resting())


func _resting() -> ExpressionData:
	var id: StringName = rig.data.mood_expressions.get(mood.current(), &"neutral")
	return _by_id.get(id, rig.data.expressions[0])


func _apply(expression: ExpressionData) -> void:
	current = expression
	rig.show_variant(&"mouth", expression.mouth)


func _physics_process(delta: float) -> void:
	if current == null:
		return
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			_apply(_resting())
	var blend := 1.0 - exp(-BLEND_SPEED * delta)
	_lid = lerpf(_lid, current.lid, blend)
	_raise = lerpf(_raise, current.brow_raise, blend)
	_tilt = lerpf(_tilt, current.brow_tilt, blend)
	_blush_amount = lerpf(_blush_amount, current.blush, blend)
	idle.lid_rest = _lid
	idle.wiggle = current.wiggle
	if _brow_left:
		_brow_left.position.y = _brow_left.rest.origin.y - _raise
		_brow_left.rotation_degrees = -_tilt
	if _brow_right:
		_brow_right.position.y = _brow_right.rest.origin.y - _raise
		_brow_right.rotation_degrees = _tilt
	if _blush:
		_blush.modulate.a = _blush_amount

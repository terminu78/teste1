class_name IdleAnimator
extends Node
## Respiração, piscadas e balanço. Roda no passo fixo, junto com as molas.

const TEST_SWAY_PIXELS := 45.0
const CLOSED_AT := 0.85
const WIGGLE_SPEED := 32.0
const TEST_SWAY_PERIOD := 1.1

@export var rig: CharacterRig

## Balanço exagerado, usado só na tela de ajuste.
var test_sway := false:
	set(value):
		test_sway = value
		_test_phase = 0.0
		if _body:
			_body.position = _body.rest.origin
## Valores somados por outros sistemas (expressão, olhar e gestos).
var lid_rest := 0.3
var look_degrees := 0.0
var lean_degrees := 0.0
var bump_degrees := 0.0
var stretch_degrees := 0.0
var wiggle := 0.0
var _wiggle_phase := 0.0
var _profile: IdleProfile
var _body: Bone2D
var _torso: Bone2D
var _head: Bone2D
var _lid_left: Bone2D
var _lid_right: Bone2D
var _closed_left: Polygon2D
var _closed_right: Polygon2D
var _open_left: Polygon2D
var _open_right: Polygon2D
var _breath_phase := 0.0
var _sway_phase := 0.0
var _test_phase := 0.0
var _until_blink := 1.0
var _blink_time := -1.0


func _ready() -> void:
	rig.built.connect(_bind)
	if rig.skeleton:
		_bind()


func _bind() -> void:
	_profile = rig.data.idle
	_body = rig.get_bone(&"body")
	_torso = rig.get_bone(&"torso")
	_head = rig.get_bone(&"head")
	_lid_left = rig.get_bone(&"eyelid_l")
	_lid_right = rig.get_bone(&"eyelid_r")
	_closed_left = rig.get_mesh(&"eyelid_closed_l")
	_closed_right = rig.get_mesh(&"eyelid_closed_r")
	_open_left = rig.get_mesh(&"eyelid_l")
	_open_right = rig.get_mesh(&"eyelid_r")
	if _closed_left and _closed_right:
		_closed_left.visible = false
		_closed_right.visible = false
	_blink_time = -1.0
	lid_rest = _profile.lid_open
	_schedule_blink()
	_set_lids(lid_rest)


func _physics_process(delta: float) -> void:
	if _profile == null:
		return
	_breath_phase = fposmod(_breath_phase + delta * TAU / _profile.breath_period, TAU)
	_sway_phase = fposmod(_sway_phase + delta * TAU / _profile.sway_period, TAU)
	_wiggle_phase = fposmod(_wiggle_phase + delta * WIGGLE_SPEED, TAU)
	var breath := sin(_breath_phase)
	var sway := sin(_sway_phase)
	if _torso:
		_torso.scale = Vector2(1.0 + breath * _profile.breath_scale * 0.6, 1.0 + breath * _profile.breath_scale)
		_torso.rotation_degrees = sway * _profile.torso_sway_degrees + lean_degrees + bump_degrees + stretch_degrees + sin(_wiggle_phase) * wiggle
	if _head:
		_head.rotation_degrees = sin(_sway_phase + 0.8) * _profile.sway_degrees + look_degrees
	if test_sway and _body:
		_test_phase = fposmod(_test_phase + delta * TAU / TEST_SWAY_PERIOD, TAU)
		_body.position.x = _body.rest.origin.x + sin(_test_phase) * TEST_SWAY_PIXELS
	_update_blink(delta)


func is_blinking() -> bool:
	return _blink_time >= 0.0


func _update_blink(delta: float) -> void:
	if _blink_time < 0.0:
		_until_blink -= delta
		if _until_blink <= 0.0:
			_blink_time = 0.0
		_set_lids(lid_rest)
		return
	_blink_time += delta
	var progress := _blink_time / _profile.blink_duration
	if progress >= 1.0:
		_blink_time = -1.0
		_set_lids(lid_rest)
		_schedule_blink()
		return
	_set_lids(lerpf(lid_rest, 1.0, sin(progress * PI)))


func _schedule_blink() -> void:
	if randf() < _profile.double_blink_chance:
		_until_blink = 0.12
	else:
		_until_blink = randf_range(_profile.blink_min_interval, _profile.blink_max_interval)


func _set_lids(amount: float) -> void:
	# Com PNG próprio de olho fechado, ele substitui a pálpebra esticada.
	var closed := amount >= CLOSED_AT
	if _closed_left and _closed_right and _open_left and _open_right and closed != _closed_left.visible:
		_closed_left.visible = closed
		_closed_right.visible = closed
		_open_left.visible = not closed
		_open_right.visible = not closed
	amount *= _profile.lid_closed_scale
	if _lid_left:
		_lid_left.scale.y = amount
	if _lid_right:
		_lid_right.scale.y = amount

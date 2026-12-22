class_name IdleAnimator
extends Node
## Respiração, piscadas e balanço da cabeça. Não aloca memória por quadro.

@export var rig: CharacterRig

var _profile: IdleProfile
var _torso: Node2D
var _head: Node2D
var _lid_left: Node2D
var _lid_right: Node2D
var _breath_phase := 0.0
var _sway_phase := 0.0
var _until_blink := 1.0
var _blink_time := -1.0


func _ready() -> void:
	rig.built.connect(_bind)
	if rig.get_layer(&"torso"):
		_bind()


func _bind() -> void:
	_profile = rig.data.idle
	_torso = rig.get_layer(&"torso")
	_head = rig.get_layer(&"head")
	_lid_left = rig.get_layer(&"eyelid_l")
	_lid_right = rig.get_layer(&"eyelid_r")
	_blink_time = -1.0
	_schedule_blink()
	_set_lids(_profile.lid_open)


func _process(delta: float) -> void:
	if _profile == null:
		return
	# Após um engasgo, continua de onde parou em vez de saltar.
	delta = minf(delta, 0.1)
	_breath_phase = fposmod(_breath_phase + delta * TAU / _profile.breath_period, TAU)
	_sway_phase = fposmod(_sway_phase + delta * TAU / _profile.sway_period, TAU)
	var breath := sin(_breath_phase)
	if _torso:
		_torso.scale = Vector2(1.0 + breath * _profile.breath_scale * 0.6, 1.0 + breath * _profile.breath_scale)
	if _head:
		_head.rotation_degrees = sin(_sway_phase) * _profile.sway_degrees
	_update_blink(delta)


func is_blinking() -> bool:
	return _blink_time >= 0.0


func _update_blink(delta: float) -> void:
	if _blink_time < 0.0:
		_until_blink -= delta
		if _until_blink <= 0.0:
			_blink_time = 0.0
		return
	_blink_time += delta
	var progress := _blink_time / _profile.blink_duration
	if progress >= 1.0:
		_blink_time = -1.0
		_set_lids(_profile.lid_open)
		_schedule_blink()
		return
	_set_lids(lerpf(_profile.lid_open, 1.0, sin(progress * PI)))


func _schedule_blink() -> void:
	if randf() < _profile.double_blink_chance:
		_until_blink = 0.12
	else:
		_until_blink = randf_range(_profile.blink_min_interval, _profile.blink_max_interval)


func _set_lids(amount: float) -> void:
	if _lid_left:
		_lid_left.scale.y = amount
	if _lid_right:
		_lid_right.scale.y = amount

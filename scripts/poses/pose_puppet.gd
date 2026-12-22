class_name PosePuppet
extends Node2D
## Mostra uma PoseData e dá vida a ela: respiração, balanço, piscada e descida.

const BREATH := 0.006
const BREATH_SPEED := 1.9
const SWAY_SPEED := 1.1
const HAIR_STIFFNESS := 60.0
const HAIR_DAMPING := 6.0
const HAIR_MAX := 6.0
const BLINK_TIME := 0.14

var pose: PoseData
## 0 = em pé, 1 = pose completa. Só importa para poses com pernas.
var openness := 1.0:
	set(value):
		openness = clampf(value, 0.0, 1.0)
		_apply_openness()
var _nodes: Array[Sprite2D] = []
var _phase := 0.0
var _hair := 0.0
var _hair_speed := 0.0
var _blink := 2.0


func _ready() -> void:
	visible = false
	set_physics_process(false)


func open_pose(data: PoseData) -> void:
	close_pose()
	pose = data
	var by_id: Dictionary[StringName, Sprite2D] = {}
	for layer in pose.layers:
		var sprite := Sprite2D.new()
		sprite.texture = layer.texture
		sprite.centered = false
		sprite.offset = layer.offset - layer.pivot
		sprite.z_index = layer.draw_order
		sprite.z_as_relative = false
		var parent: Sprite2D = by_id.get(layer.parent_id)
		if parent:
			parent.add_child(sprite)
			sprite.position = layer.pivot - pose.layers[_nodes.find(parent)].pivot
		else:
			add_child(sprite)
			sprite.position = layer.pivot - pose.origin
		sprite.visible = layer.role != PoseLayer.Role.LIDS
		by_id[layer.id] = sprite
		_nodes.append(sprite)
	_hair = 0.0
	_hair_speed = 0.0
	visible = true
	set_physics_process(true)
	_apply_openness()


## Libera as texturas da pose, que não ficam na memória sem uso.
func close_pose() -> void:
	for i in pose.layers.size() if pose else 0:
		if pose.layers[i].parent_id.is_empty():
			remove_child(_nodes[i])
			_nodes[i].queue_free()
	_nodes.clear()
	pose = null
	visible = false
	set_physics_process(false)


## Balança o cabelo, por exemplo ao virar.
func kick(speed: float) -> void:
	_hair_speed += speed


func _apply_openness() -> void:
	if pose == null:
		return
	# A perna mais curta define a altura do quadril; a outra ajusta o ângulo.
	# Assim os dois pés ficam sempre no chão.
	var drop := INF
	for layer in pose.layers:
		if layer.role == PoseLayer.Role.LEG:
			var foot := layer.foot - layer.pivot
			drop = minf(drop, foot.rotated(deg_to_rad(layer.degrees) * (1.0 - openness)).y - foot.y)
	if is_inf(drop):
		return
	for i in _nodes.size():
		var layer := pose.layers[i]
		if layer.role == PoseLayer.Role.LEG:
			var foot := layer.foot - layer.pivot
			var length := foot.length()
			var angle := asin(clampf((foot.y + drop) / length, -1.0, 1.0)) - asin(foot.y / length)
			_nodes[i].rotation = angle * signf(layer.degrees)
	for i in _nodes.size():
		var layer := pose.layers[i]
		if layer.role == PoseLayer.Role.GROUND:
			_nodes[i].scale.x = lerpf(0.35, 1.0, openness)
		elif layer.parent_id.is_empty():
			_nodes[i].position.y = layer.pivot.y - pose.origin.y - drop


func _physics_process(delta: float) -> void:
	_phase = fposmod(_phase + delta, 1000.0)
	_hair_speed += (-HAIR_STIFFNESS * _hair - HAIR_DAMPING * _hair_speed) * delta
	_hair = clampf(_hair + _hair_speed * delta, -HAIR_MAX, HAIR_MAX)
	_blink -= delta
	if _blink <= 0.0:
		_blink = randf_range(2.5, 5.5)
	var breath := 1.0 + sin(_phase * BREATH_SPEED) * BREATH
	var sway := sin(_phase * SWAY_SPEED)
	for i in _nodes.size():
		match pose.layers[i].role:
			PoseLayer.Role.BODY:
				if pose.layers[i].parent_id.is_empty():
					_nodes[i].scale.y = breath
			PoseLayer.Role.SWAY:
				var layer := pose.layers[i]
				_nodes[i].rotation = deg_to_rad(sway * layer.degrees + _hair + layer.standing_degrees * (1.0 - openness))
			PoseLayer.Role.LIDS:
				_nodes[i].visible = _blink < BLINK_TIME

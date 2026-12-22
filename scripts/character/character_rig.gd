class_name CharacterRig
extends Node2D
## Monta a personagem a partir de um CharacterData. Não contém nada específico dela.

signal built

@export var data: CharacterData

## Vértices de polígono (não inclui os contornos provisórios).
var vertex_count := 0
var _layers: Dictionary[StringName, Node2D] = {}


func _ready() -> void:
	if data:
		build(data)


func build(new_data: CharacterData) -> bool:
	var errors := new_data.validate()
	if not errors.is_empty():
		push_error("Personagem inválida: " + " | ".join(errors))
		return false
	for child in get_children():
		if child is Node2D:
			remove_child(child)
			child.queue_free()
	_layers.clear()
	vertex_count = 0
	data = new_data
	var pivots: Dictionary[StringName, Vector2] = {}
	for layer in data.layers:
		var node := Node2D.new()
		node.name = layer.id
		node.z_as_relative = false
		node.z_index = layer.draw_order
		var parent: Node2D = _layers.get(layer.parent_id, self)
		node.position = layer.pivot - pivots.get(layer.parent_id, Vector2.ZERO)
		parent.add_child(node)
		_layers[layer.id] = node
		pivots[layer.id] = layer.pivot
		if layer.texture:
			_add_sprite(node, layer)
		else:
			for shape in layer.shapes:
				_add_shape(node, shape, layer.pivot)
	built.emit()
	return true


## Guarde o resultado em vez de chamar por quadro. Pode ser null.
func get_layer(id: StringName) -> Node2D:
	return _layers.get(id)


func _add_sprite(parent: Node2D, layer: CharacterLayer) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = layer.texture
	sprite.centered = false
	sprite.position = layer.texture_origin - layer.pivot
	sprite.scale = layer.texture_scale
	parent.add_child(sprite)
	vertex_count += 4


func _add_shape(parent: Node2D, shape: LayerShape, pivot: Vector2) -> void:
	var points := shape.build_points()
	for i in points.size():
		points[i] -= pivot
	if shape.kind == LayerShape.Kind.LINE:
		_add_line(parent, points, shape.outline_width, shape.color, false)
		return
	var polygon := Polygon2D.new()
	polygon.polygon = points
	polygon.color = shape.color
	parent.add_child(polygon)
	vertex_count += points.size()
	if shape.outline_width > 0.0:
		_add_line(parent, points, shape.outline_width, shape.outline_color, true)


func _add_line(parent: Node2D, points: PackedVector2Array, width: float, color: Color, closed: bool) -> void:
	var line := Line2D.new()
	line.points = points
	line.closed = closed
	line.width = width
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = true
	parent.add_child(line)

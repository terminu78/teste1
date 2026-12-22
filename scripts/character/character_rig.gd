class_name CharacterRig
extends Node2D
## Monta esqueleto e malhas a partir de um CharacterData. Não contém nada específico dela.

signal built

const DEFAULT_OUTFIT := &"casual"

@export var data: CharacterData

var skeleton: Skeleton2D
var _bones: Dictionary[StringName, Bone2D] = {}
var _pivots: Dictionary[StringName, Vector2] = {}
var _tips: Dictionary[StringName, Vector2] = {}
var _meshes: Dictionary[StringName, Polygon2D] = {}


func _ready() -> void:
	if data:
		build(data)


func build(new_data: CharacterData) -> bool:
	var errors := new_data.validate()
	if not errors.is_empty():
		push_error("Personagem inválida: " + " | ".join(errors))
		return false
	for mesh: Polygon2D in _meshes.values():
		remove_child(mesh)
		mesh.queue_free()
	if skeleton:
		remove_child(skeleton)
		skeleton.queue_free()
	_bones.clear()
	_meshes.clear()
	_pivots.clear()
	_tips.clear()
	data = new_data
	_build_skeleton()
	var groups := {}
	for layer in data.layers:
		_build_mesh(layer)
		if not layer.variant_group.is_empty():
			_meshes[layer.id].visible = not groups.has(layer.variant_group)
			groups[layer.variant_group] = true
	set_outfit(DEFAULT_OUTFIT)
	built.emit()
	return true


## Guarde o resultado em vez de chamar por quadro. Podem devolver null.
func get_bone(id: StringName) -> Bone2D:
	return _bones.get(id)


func get_mesh(id: StringName) -> Polygon2D:
	return _meshes.get(id)


## Âncora do osso em repouso, no espaço da personagem.
func get_pivot(id: StringName) -> Vector2:
	return _pivots.get(id, Vector2.ZERO)


func get_tip(id: StringName) -> Vector2:
	return _tips.get(id, Vector2.ZERO)


func set_outfit(id: StringName) -> void:
	for layer in data.layers:
		if not layer.outfits.is_empty():
			_meshes[layer.id].visible = layer.outfits.has(id)


## Mostra uma camada do grupo e esconde as outras.
func show_variant(group: StringName, id: StringName) -> void:
	for layer in data.layers:
		if layer.variant_group == group:
			_meshes[layer.id].visible = layer.id == id


## Move o centro da região que segue um osso. Recalcula pesos: use uma vez por toque.
func recenter_binding(bone_id: StringName, center: Vector2) -> void:
	for layer in data.layers:
		for binding in layer.bindings:
			if binding.bone_id == bone_id:
				var mesh := _meshes[layer.id]
				var weights := compute_weights(layer, mesh.polygon, bone_id, center)
				for i in mesh.get_bone_count():
					var id := StringName(mesh.get_bone_path(i).get_name(mesh.get_bone_path(i).get_name_count() - 1))
					mesh.set_bone_weights(i, weights[id])
				break


func _build_skeleton() -> void:
	skeleton = Skeleton2D.new()
	for bone_data in data.bones:
		var bone := Bone2D.new()
		bone.name = bone_data.id
		bone.position = bone_data.pivot - _pivots.get(bone_data.parent_id, Vector2.ZERO)
		bone.rest = Transform2D(0.0, bone.position)
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(maxf(bone_data.tip.length(), 10.0))
		var parent: Node2D = _bones.get(bone_data.parent_id, skeleton)
		parent.add_child(bone)
		_bones[bone_data.id] = bone
		_pivots[bone_data.id] = bone_data.pivot
		_tips[bone_data.id] = bone_data.tip
	add_child(skeleton)


func _build_mesh(layer: CharacterLayer) -> void:
	var texture := layer.texture
	var uv_offset := Vector2.ZERO
	var size := texture.get_size()
	# Polygon2D ignora a região de um AtlasTexture; ela é aplicada nas UVs.
	if texture is AtlasTexture:
		uv_offset = texture.region.position
		size = texture.region.size
		texture = texture.atlas
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for y in layer.grid.y + 1:
		for x in layer.grid.x + 1:
			var pixel := size * Vector2(x, y) / Vector2(layer.grid)
			uvs.append(uv_offset + pixel)
			points.append(layer.texture_origin + pixel * layer.texture_scale)
	var triangles: Array[PackedInt32Array] = []
	var stride := layer.grid.x + 1
	for y in layer.grid.y:
		for x in layer.grid.x:
			var i := y * stride + x
			triangles.append(PackedInt32Array([i, i + 1, i + stride + 1]))
			triangles.append(PackedInt32Array([i, i + stride + 1, i + stride]))
	var mesh := Polygon2D.new()
	mesh.name = "mesh_" + layer.id
	mesh.z_as_relative = false
	mesh.z_index = layer.draw_order
	mesh.texture = texture
	mesh.polygon = points
	mesh.uv = uvs
	mesh.polygons = triangles
	add_child(mesh)
	mesh.skeleton = mesh.get_path_to(skeleton)
	var weights := compute_weights(layer, points)
	for bone_id: StringName in weights:
		mesh.add_bone(skeleton.get_path_to(_bones[bone_id]), weights[bone_id])
	_meshes[layer.id] = mesh


## Cada ligação toma sua parte do peso das anteriores, então a soma é sempre 1.
static func compute_weights(layer: CharacterLayer, points: PackedVector2Array, moved_bone := &"", moved_center := Vector2.ZERO) -> Dictionary[StringName, PackedFloat32Array]:
	var result: Dictionary[StringName, PackedFloat32Array] = {}
	var base := PackedFloat32Array()
	base.resize(points.size())
	base.fill(1.0)
	result[layer.base_bone] = base
	for binding in layer.bindings:
		var own := PackedFloat32Array()
		own.resize(points.size())
		for i in points.size():
			var point := points[i]
			if binding.bone_id == moved_bone:
				point += binding.center - moved_center
			own[i] = binding.weight_at(point)
		for bone_id: StringName in result:
			var previous := result[bone_id]
			for i in points.size():
				previous[i] *= 1.0 - own[i]
			result[bone_id] = previous
		if result.has(binding.bone_id):
			var merged := result[binding.bone_id]
			for i in points.size():
				merged[i] += own[i]
			own = merged
		result[binding.bone_id] = own
	return result

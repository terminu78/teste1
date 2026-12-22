class_name CharacterData
extends Resource
## Define uma personagem inteira. Trocar este arquivo troca a personagem.

const MAX_SPRINGS := 25
const MAX_VERTICES := 1500

@export var display_name := ""
@export_range(18, 120) var age := 25
@export var idle: IdleProfile
## Um osso-pai deve vir antes dos filhos.
@export var bones: Array[BoneData] = []
@export var layers: Array[CharacterLayer] = []


func vertex_count() -> int:
	var total := 0
	for layer in layers:
		total += layer.vertex_count()
	return total


## Perfis de mola sem repetição, na ordem dos ossos.
func spring_profiles() -> Array[SpringProfile]:
	var result: Array[SpringProfile] = []
	for bone in bones:
		if bone.spring and not result.has(bone.spring):
			result.append(bone.spring)
	return result


## Devolve os problemas encontrados; vazio significa válido.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if age < 18:
		errors.append("A personagem precisa ser adulta.")
	if idle == null:
		errors.append("Perfil de animação parada ausente.")
	var known := {}
	var springs := 0
	for bone in bones:
		if bone == null or bone.id.is_empty():
			errors.append("Há um osso vazio ou sem id.")
			continue
		if known.has(bone.id):
			errors.append("Osso repetido: %s" % bone.id)
		if not bone.parent_id.is_empty() and not known.has(bone.parent_id):
			errors.append("Osso %s: pai %s ausente ou depois do filho." % [bone.id, bone.parent_id])
		known[bone.id] = true
		springs += 1 if bone.spring else 0
	if springs > MAX_SPRINGS:
		errors.append("%d molas; o limite é %d." % [springs, MAX_SPRINGS])
	var vertices := 0
	for layer in layers:
		if layer == null or layer.texture == null:
			errors.append("Camada sem PNG: %s" % (layer.id if layer else &"?"))
			continue
		if layer.grid.x < 1 or layer.grid.y < 1:
			errors.append("Camada %s: divisões da malha inválidas." % layer.id)
			continue
		vertices += layer.vertex_count()
		if not known.has(layer.base_bone):
			errors.append("Camada %s: osso %s não existe." % [layer.id, layer.base_bone])
		for binding in layer.bindings:
			if binding == null or not known.has(binding.bone_id):
				errors.append("Camada %s: ligação com osso inexistente." % layer.id)
	if vertices > MAX_VERTICES:
		errors.append("%d vértices; o limite é %d." % [vertices, MAX_VERTICES])
	return errors

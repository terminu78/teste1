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
@export var zones: Array[TouchZone] = []
@export var expressions: Array[ExpressionData] = []
## Expressão de repouso de cada humor.
@export var mood_expressions: Dictionary[MoodState.Mood, StringName] = {}
@export var reactions: ReactionSet
## Onde ela segura a mão para o soquinho.
@export var fist_point := Vector2.ZERO
## Poses desenhadas à parte: "back" e "split".
@export var poses: Dictionary[StringName, PoseData] = {}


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
	_validate_reactions(known, errors)
	if vertices > MAX_VERTICES:
		errors.append("%d vértices; o limite é %d." % [vertices, MAX_VERTICES])
	return errors


func _validate_reactions(bone_ids: Dictionary, errors: PackedStringArray) -> void:
	for zone in zones:
		if zone == null or not bone_ids.has(zone.bone_id):
			errors.append("Zona de toque com osso inexistente: %s" % (zone.id if zone else &"?"))
		elif not zone.press_bone.is_empty() and not bone_ids.has(zone.press_bone):
			errors.append("Zona %s: osso de pressão inexistente." % zone.id)
	var layer_ids := {}
	for layer in layers:
		if layer:
			layer_ids[layer.id] = true
	var expression_ids := {}
	for expression in expressions:
		if expression == null or not layer_ids.has(expression.mouth):
			errors.append("Expressão sem boca válida: %s" % (expression.id if expression else &"?"))
			continue
		expression_ids[expression.id] = true
	if expression_ids.is_empty() or reactions == null:
		errors.append("Faltam expressões ou reações.")
		return
	for id: StringName in mood_expressions.values():
		if not expression_ids.has(id):
			errors.append("Humor usa expressão inexistente: %s" % id)
	for rule: ReactionRule in reactions.touch_rules + reactions.refusal_rules + reactions.event_rules:
		if rule == null or not expression_ids.has(rule.expression):
			errors.append("Reação usa expressão inexistente.")

class_name CharacterData
extends Resource
## Define uma personagem inteira. Trocar este arquivo troca a personagem.

@export var display_name := ""
@export_range(18, 120) var age := 25
@export var idle: IdleProfile
## Uma camada-mãe deve vir antes das filhas.
@export var layers: Array[CharacterLayer] = []


## Devolve os problemas encontrados; vazio significa válido.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if age < 18:
		errors.append("A personagem precisa ser adulta.")
	if idle == null:
		errors.append("Perfil de animação parada ausente.")
	var known := {}
	for layer in layers:
		if layer == null or layer.id.is_empty():
			errors.append("Há uma camada vazia ou sem id.")
			continue
		if known.has(layer.id):
			errors.append("Camada repetida: %s" % layer.id)
		if not layer.parent_id.is_empty() and not known.has(layer.parent_id):
			errors.append("Camada %s: mãe %s ausente ou depois da filha." % [layer.id, layer.parent_id])
		known[layer.id] = true
	return errors

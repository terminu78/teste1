class_name ItemData
extends Resource
## Um objeto que o jogador arrasta até a personagem.

enum Kind { FOOD, DRINK, KISS, PILLOW }

@export var id: StringName
@export var kind := Kind.FOOD
@export var texture: Texture2D
## Quanto alimenta. Usado pelo sistema de necessidades (etapa 4).
@export_range(0, 100) var nutrition := 0
@export var favorite := false


## Evento procurado nas regras de reação da personagem.
func eat_event() -> StringName:
	return StringName("eat_" + id)

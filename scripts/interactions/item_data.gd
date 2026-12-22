class_name ItemData
extends Resource
## Um objeto que o jogador arrasta até a personagem.

enum Kind { FOOD, DRINK, KISS, PILLOW, SPONGE, SHOWER, PIE, BUCKET, ANVIL, MALLET, NOODLE, UMBRELLA }

@export var id: StringName
@export var kind := Kind.FOOD
@export var texture: Texture2D
## Quanto enche a fome e a energia.
@export_range(0, 100) var nutrition := 0
@export_range(0, 100) var energy := 0
@export var favorite := false


## Evento procurado nas regras de reação da personagem.
func eat_event() -> StringName:
	return StringName("eat_" + id)

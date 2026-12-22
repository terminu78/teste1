class_name ReactionSet
extends Resource
## Regras em ordem: a primeira que combinar é usada.

@export var touch_rules: Array[ReactionRule] = []
## Beijos, comidas e brincadeiras. O nome do evento fica em `zones`.
@export var event_rules: Array[ReactionRule] = []
## Usadas quando ela afasta a mão do jogador.
@export var refusal_rules: Array[ReactionRule] = []

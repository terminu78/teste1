class_name BoneData
extends Resource
## Um osso. Coordenadas no espaço da personagem (origem entre os pés, Y negativo para cima).

@export var id: StringName
@export var parent_id: StringName
## Âncora em torno da qual o osso gira.
@export var pivot := Vector2.ZERO
## Vetor da âncora até a ponta. Define como a força vira rotação.
@export var tip := Vector2.ZERO
## Vazio = osso rígido, controlado só pela animação.
@export var spring: SpringProfile

class_name PoseLayer
extends Resource
## Um recorte de uma pose. Coordenadas em pixels do desenho da pose.

enum Role { BODY, SWAY, LEG, GROUND, LIDS }

@export var id: StringName
@export var texture: Texture2D
@export var offset := Vector2.ZERO
## Ponto em torno do qual a camada gira.
@export var pivot := Vector2.ZERO
@export var draw_order := 0
@export var role := Role.BODY
## SWAY: graus de balanço. LEG: graus da perna em pé (0 = aberta no chão).
@export var degrees := 0.0
## SWAY: inclinação extra quando a pose ainda está em pé.
@export var standing_degrees := 0.0
## LEG: ponta do pé, usada para mantê-lo no chão.
@export var foot := Vector2.ZERO
## Camada que esta acompanha (por exemplo, pálpebras na cabeça).
@export var parent_id: StringName

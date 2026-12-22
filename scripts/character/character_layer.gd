class_name CharacterLayer
extends Resource
## Uma camada da personagem. Se `texture` existir, o PNG substitui as formas.

@export var id: StringName
@export var parent_id: StringName
## Ponto em torno do qual a camada gira e escala.
@export var pivot := Vector2.ZERO
## Ordem de desenho; maior fica na frente.
@export_range(-100, 100) var draw_order := 0
@export var texture: Texture2D
## Posição do canto superior esquerdo do PNG no espaço da personagem.
@export var texture_origin := Vector2.ZERO
@export var texture_scale := Vector2.ONE
@export var shapes: Array[LayerShape] = []

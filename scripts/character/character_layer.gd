class_name CharacterLayer
extends Resource
## Um PNG da personagem, transformado em malha e ligado a ossos.

@export var id: StringName
@export var texture: Texture2D
## Canto superior esquerdo do PNG no espaço da personagem.
@export var texture_origin := Vector2.ZERO
@export var texture_scale := Vector2.ONE
## Ordem de desenho; maior fica na frente.
@export_range(-100, 100) var draw_order := 0
## Osso que move a camada inteira.
@export var base_bone: StringName
## Divisões da malha. 1x1 basta para camadas rígidas.
@export var grid := Vector2i.ONE
## Camadas do mesmo grupo se alternam (por exemplo, bocas). A primeira começa visível.
@export var variant_group: StringName
## Roupas em que a camada aparece. Vazio = sempre.
@export var outfits: Array[StringName] = []
@export var bindings: Array[BoneBinding] = []


func vertex_count() -> int:
	return (grid.x + 1) * (grid.y + 1)

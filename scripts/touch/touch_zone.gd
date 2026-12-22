class_name TouchZone
extends Resource
## Elipse sensível ao toque, presa a um osso. Várias zonas podem ter o mesmo id.

@export var id: StringName
@export var bone_id: StringName
## No espaço da personagem.
@export var center := Vector2.ZERO
@export var radius := Vector2(50, 50)
## Onde duas zonas se cruzam, vale a de maior prioridade.
@export var priority := 0
## Ela afasta a mão do jogador; nenhuma mola nem carinho é acionado.
@export var intimate := false
## Com o modo de tapa ligado, o toque vira tapa em vez de recusa.
@export var slappable := false
## Com o modo de agarrar ligado, o dedo segura esta zona e as molas seguem a mão.
@export var grabbable := false
## Bochecha: osso que cede no ponto tocado.
@export var press_bone: StringName
## Perfis de mola que o dedo arrasta (por exemplo, cabelo).
@export var drag_profiles: Array[StringName] = []

class_name PoseData
extends Resource
## Pose desenhada à parte, como de costas ou espacate.

@export var id: StringName
## Ponto do desenho que fica na origem da personagem.
@export var origin := Vector2.ZERO
@export var scale := 1.0
## Afastamento da câmera quando a pose está completa (1 = normal).
@export_range(0.3, 1.0) var camera_zoom := 1.0
## Um pai deve vir antes dos filhos.
@export var layers: Array[PoseLayer] = []


func has_descent() -> bool:
	return layers.any(func(layer: PoseLayer) -> bool: return layer.role == PoseLayer.Role.LEG)

class_name SpringProfile
extends Resource
## Parâmetros de mola. Ossos do mesmo tipo (esquerdo/direito) compartilham um perfil.

const TUNABLE: Array[StringName] = [&"stiffness", &"damping", &"mass", &"max_offset", &"max_rotation", &"inertia", &"tilt"]
const LIMITS: Dictionary[StringName, Vector2] = {
	&"stiffness": Vector2(5, 600), &"damping": Vector2(0.5, 40), &"mass": Vector2(0.2, 5),
	&"max_offset": Vector2(0, 40), &"max_rotation": Vector2(0, 45),
	&"inertia": Vector2(0, 3), &"tilt": Vector2(0, 3),
}

@export var id: StringName
@export_range(5.0, 600.0) var stiffness := 120.0
@export_range(0.5, 40.0) var damping := 10.0
@export_range(0.2, 5.0) var mass := 1.0
## Limite em pixels.
@export_range(0.0, 40.0) var max_offset := 6.0
## Limite em graus.
@export_range(0.0, 45.0) var max_rotation := 0.0
## Quanto reage ao movimento do corpo.
@export_range(0.0, 3.0) var inertia := 1.0
## Quanto reage à inclinação do celular.
@export_range(0.0, 3.0) var tilt := 1.0


## Aplica um valor de origem externa; recusa o que não for número finito.
func set_checked(property: StringName, value: Variant) -> bool:
	if not LIMITS.has(property) or not (value is float or value is int) or not is_finite(value):
		return false
	var limit := LIMITS[property]
	set(property, clampf(value, limit.x, limit.y))
	return true

class_name BoneBinding
extends Resource
## Liga parte da malha a um osso. O restante do peso fica no osso-base da camada.

enum Falloff {
	RADIAL, ## 1 no centro, 0 na borda da elipse.
	GRADIENT, ## 0 em `start`, 1 em `end`.
}

@export var bone_id: StringName
@export var falloff := Falloff.RADIAL
@export var center := Vector2.ZERO
@export var radius := Vector2(100, 100)
@export var start := Vector2.ZERO
@export var end := Vector2(0, 100)


func weight_at(point: Vector2) -> float:
	if falloff == Falloff.RADIAL:
		return 1.0 - smoothstep(0.0, 1.0, ((point - center) / radius).length())
	var axis := end - start
	return smoothstep(0.0, 1.0, (point - start).dot(axis) / axis.length_squared())

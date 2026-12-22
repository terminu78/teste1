class_name BoneOverlay
extends Node2D
## Desenha âncoras, pontas e limites dos ossos. Só trabalha enquanto visível.

var rig: CharacterRig
var highlighted: SpringProfile


func _ready() -> void:
	z_index = 90
	z_as_relative = false


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var to_local_space := global_transform.affine_inverse()
	for bone_data in rig.data.bones:
		var bone := rig.get_bone(bone_data.id)
		var pose := to_local_space * bone.global_transform
		var color := Color(1, 1, 1, 0.55)
		if bone_data.spring:
			color = Color.YELLOW if bone_data.spring == highlighted else Color.CYAN
			if bone_data.spring == highlighted:
				draw_arc(bone_data.pivot, maxf(bone_data.spring.max_offset, 1.0), 0, TAU, 20, color, 2)
		draw_circle(pose.origin, 8, color)
		if bone_data.tip != Vector2.ZERO:
			draw_line(pose.origin, pose * bone_data.tip, color, 4)

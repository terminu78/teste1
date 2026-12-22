class_name Effects
extends Node2D
## Partículas prontas para uso, criadas uma vez só.

const KINDS: Dictionary[StringName, Texture2D] = {
	&"heart": preload("res://art/items/heart.png"),
	&"star": preload("res://art/items/star.png"),
	&"feather": preload("res://art/items/feather.png"),
	&"crumb": preload("res://art/items/crumb.png"),
}

var _emitters: Dictionary[StringName, CPUParticles2D] = {}


func _ready() -> void:
	z_index = 60
	for kind in KINDS:
		var particles := CPUParticles2D.new()
		particles.texture = KINDS[kind]
		particles.one_shot = true
		particles.emitting = false
		particles.explosiveness = 0.85
		particles.amount = 10
		particles.lifetime = 1.1
		particles.spread = 70.0
		particles.direction = Vector2.UP
		particles.initial_velocity_min = 120.0
		particles.initial_velocity_max = 300.0
		particles.angular_velocity_min = -160.0
		particles.angular_velocity_max = 160.0
		particles.scale_amount_min = 0.7
		particles.scale_amount_max = 1.2
		particles.gravity = Vector2(0, -60) if kind == &"heart" else Vector2(0, 420)
		var fade := Gradient.new()
		fade.set_color(0, Color.WHITE)
		fade.set_color(1, Color(1, 1, 1, 0))
		fade.add_point(0.6, Color.WHITE)
		particles.color_ramp = fade
		add_child(particles)
		_emitters[kind] = particles


## Ponto no espaço da personagem.
func burst(kind: StringName, point: Vector2) -> void:
	var particles := _emitters[kind]
	particles.position = point
	particles.restart()

class_name FallingSign
extends StaticBody2D
## Placa de duas casas que racha ao ser pisada, cai e volta.

var level: Level
var _t := 0.0
var _state := 0 # 0 firme, 1 tremendo, 2 caída
var _sprite := Sprite2D.new()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	Level._add_shape(self, Rect2(0, 0, 128, 14), true)
	_sprite.texture = Sprites.item("placa")
	_sprite.position = Vector2(64, 24)
	add_child(_sprite)


func _physics_process(delta: float) -> void:
	_t -= delta
	match _state:
		0:
			var d := level.player.global_position - global_position
			if level.player.is_on_floor() and absf(d.y) < 5.0 and d.x > -18 and d.x < 146:
				_state = 1
				_t = 0.55
				Sfx.play("crack")
		1:
			_sprite.position.x = 64 + sin(_t * 90.0) * 3.0
			if _t <= 0.0:
				_state = 2
				_t = 2.0
				collision_layer = 0
				var tw := create_tween().set_parallel()
				tw.tween_property(_sprite, "position:y", 520.0, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
				tw.tween_property(_sprite, "modulate:a", 0.0, 0.6)
		2:
			if _t <= 0.0:
				_state = 0
				collision_layer = 2
				_sprite.position = Vector2(64, 24)
				_sprite.reset_physics_interpolation()
				_sprite.modulate.a = 1.0

class_name CloudStep
extends StaticBody2D
## Nuvem que se desfaz pouco depois da pisada e volta.

const HOLD := 0.75
const GONE := 2.2

var level: Level
var _t := 0.0
var _touched := false
var _shape: CollisionShape2D
var _sprite := Sprite2D.new()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	z_index = 2
	Level._add_shape(self, Rect2(-62, 0, 124, 14), true)
	_shape = get_child(0) as CollisionShape2D
	_sprite.texture = Sprites.item("nuvem")
	_sprite.scale = Vector2(0.66, 0.66)
	_sprite.position.y = 16
	add_child(_sprite)


func _physics_process(delta: float) -> void:
	if not _touched:
		var d := level.player.global_position - global_position
		if level.player.is_on_floor() and absf(d.x) < 78.0 and absf(d.y) < 6.0:
			_touched = true
			_t = 0.0
		return
	_t += delta
	var gone := _t > HOLD
	_shape.disabled = gone
	_sprite.position.x = 0.0 if gone else sin(_t * 60.0) * 2.0
	_sprite.modulate.a = move_toward(_sprite.modulate.a, 0.0 if gone and _t < HOLD + GONE - 0.3 else 1.0, delta * 4.0)
	if _t > HOLD + GONE:
		_touched = false
		_shape.disabled = false

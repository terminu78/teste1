class_name Gondola
extends AnimatableBody2D
## Andaime de limpar janelas: vai e volta com pausa nas pontas.

var travel := Vector2(448, 0)
var _origin := Vector2.ZERO
var _t := 0.0
var _dip := 0.0 ## mola dos cabos: cede quando ela pousa
var _dip_v := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	sync_to_physics = false
	_origin = position
	Level._add_shape(self, Rect2(-64, 0, 128, 14), true)
	var s := Sprite2D.new()
	s.texture = Sprites.item("gondola")
	s.scale = Vector2(0.52, 0.52)
	s.position.y = 5
	add_child(s)


func _physics_process(delta: float) -> void:
	var period := travel.length() / 130.0
	_t = fmod(_t + delta, 2.0 * period + 2.0)
	var k := clampf((_t - 1.0) / period, 0.0, 1.0) - clampf((_t - 2.0 - period) / period, 0.0, 1.0)
	_dip_v += (-_dip * 140.0 - _dip_v * 9.0) * delta
	_dip += _dip_v * delta
	position = _origin + travel * smoothstep(0.0, 1.0, k) + Vector2(0, _dip)


func weigh(fall: float) -> void:
	_dip_v += minf(fall, 900.0) * 0.16

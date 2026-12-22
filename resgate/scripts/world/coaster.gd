class_name Coaster
extends Gondola
## Carrinho de montanha-russa: parte quando ela sobe, segue os morros do trilho e
## volta sozinho para buscá-la se ela cair ou descer.

const LENGTH := 26.0 * 64.0
const HILL := 95.0
const HILLS := 2.0
const RIDE := 400.0 ## velocidade
const RETURN := 900.0

var _x := 0.0
var _gone := 0.0 ## tempo sem ninguém em cima


static func at(foot: Vector2) -> Coaster:
	var c := Coaster.new()
	c.position = foot
	c.travel = Vector2(LENGTH, 0)
	return c


static func _hill(x: float) -> float:
	return -HILL * (0.5 - 0.5 * cos(x / LENGTH * TAU * HILLS))


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	sync_to_physics = false
	_origin = position
	Level._add_shape(self, Rect2(-74, 0, 148, 14), true)
	var s := Sprite2D.new()
	s.texture = Sprites.item("carrinho")
	s.scale = Vector2(0.6, 0.6)
	s.position.y = 26
	add_child(s)
	var rail := Rail.new()
	rail.position = _origin
	get_parent().add_child.call_deferred(rail)


func _physics_process(delta: float) -> void:
	var p := (get_parent() as Level).player
	if p == null:
		return
	var on := p.is_on_floor() and absf(p.global_position.x - position.x) < 92.0 and absf(p.global_position.y - position.y) < 12.0
	var near := absf(p.global_position.x - position.x) < 260.0 and p.global_position.y < position.y + 60.0 and not p.is_on_floor()
	_gone = 0.0 if on or near else _gone + delta # pulou: o carrinho espera por ela
	if on or (near and _x > 0.0):
		_x = minf(_x + RIDE * minf(1.0, 0.25 + _x / 160.0) * delta, LENGTH)
	elif _gone > 0.8:
		_x = maxf(_x - RETURN * delta, 0.0)
	_dip_v += (-_dip * 140.0 - _dip_v * 9.0) * delta
	_dip += _dip_v * delta
	position = _origin + Vector2(_x, _hill(_x) + _dip)


## Trilho desenhado uma vez só.
class Rail extends Node2D:
	func _ready() -> void:
		z_index = -1

	func _draw() -> void:
		var top := PackedVector2Array()
		for i in 105:
			var x := i * LENGTH / 104.0
			top.append(Vector2(x, Coaster._hill(x) + 64.0))
		for i in range(4, 104, 8):
			draw_line(top[i], Vector2(top[i].x, 420), Color("08070a"), 14.0)
			draw_line(top[i], Vector2(top[i].x, 420), Color("2c6d7c"), 7.0)
		for w: Array in [[15.0, "08070a"], [8.0, "ffb13d"]]:
			draw_polyline(top, Color(w[1]), w[0])
		for i in range(2, 104, 4):
			draw_circle(top[i], 4.0, Color("ffe48a"))

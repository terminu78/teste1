class_name FerrisWheel
extends Node2D
## Roda-gigante: cabines que servem de elevador. O nó fica no chão; o eixo, no alto.

const RADIUS := 236.0
const HUB := Vector2(0, -430)
const CABINS := 7
const TURN := TAU / 17.0
const DECK := 119.0 ## do pino ao piso da cabine

var level: Level
var _a := 0.0
var _cabins: Array[AnimatableBody2D] = []
var _rim := Rim.new()


func _ready() -> void:
	_rim.position = HUB
	_rim.z_index = -1
	add_child(_rim)
	for i in CABINS:
		var b := AnimatableBody2D.new()
		b.collision_layer = 2
		b.collision_mask = 0
		b.sync_to_physics = false
		Level._add_shape(b, Rect2(-58, 0, 116, 14), true)
		var s := Sprite2D.new()
		s.texture = Sprites.item("cabine")
		s.centered = false
		s.scale = Vector2(0.6, 0.6)
		s.position = Vector2(-63.6, -DECK - 2.0)
		b.add_child(s)
		add_child(b)
		_cabins.append(b)
	_turn()


func _physics_process(delta: float) -> void:
	_a = fposmod(_a + TURN * delta, TAU)
	_turn()


func _turn() -> void:
	_rim.rotation = _a
	for i in CABINS:
		_cabins[i].position = HUB + Vector2.from_angle(_a + i * TAU / CABINS) * RADIUS + Vector2(0, DECK)


func _draw() -> void:
	for side: float in [-150.0, 150.0]:
		draw_line(HUB, Vector2(side, 0), Color("08070a"), 24.0)
		draw_line(HUB, Vector2(side, 0), Color("2c6d7c"), 14.0)


class Rim extends Node2D:
	func _draw() -> void:
		var ink := Color("08070a")
		for i in CABINS:
			var p := Vector2.from_angle(i * TAU / CABINS) * RADIUS
			draw_line(Vector2.ZERO, p, ink, 13.0)
			draw_line(Vector2.ZERO, p, Color("4db8c9"), 6.0)
		for ring: Array in [[RADIUS, 18.0, ink], [RADIUS, 9.0, Color("f0435f")], [RADIUS * 0.6, 12.0, ink], [RADIUS * 0.6, 5.0, Color("4db8c9")]]:
			draw_arc(Vector2.ZERO, ring[0], 0, TAU, 64, ring[2], ring[1])
		for i in 28:
			draw_circle(Vector2.from_angle(i * TAU / 28.0) * RADIUS, 5.0, Color("ffe48a") if i % 2 else Color("8ff3ff"))
		draw_circle(Vector2.ZERO, 30.0, ink)
		draw_circle(Vector2.ZERO, 22.0, Color("ffd35c"))

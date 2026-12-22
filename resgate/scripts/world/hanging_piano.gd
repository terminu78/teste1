class_name HangingPiano
extends Node2D
## Piano pendurado: a corda range quando alguém passa embaixo e arrebenta.
## Bolsada na hora certa derruba o piano em cima dos inimigos.

const WARN := 0.5

var level: Level
var _prop: Prop
var _t := -1.0


func _ready() -> void:
	z_index = 3
	_prop = level.spawn("piano", position, Vector2.ZERO)
	_prop.freeze = true


func _draw() -> void:
	if is_instance_valid(_prop) and _prop.freeze:
		for x: float in [-62.0, 62.0]:
			draw_line(Vector2(x, -58), Vector2(0, -130), Color("08070a"), 8.0)
			draw_line(Vector2(x, -58), Vector2(0, -130), Color("e8c27a"), 4.0)
	draw_line(Vector2(0, -130), Vector2(0, -900), Color("08070a"), 8.0)
	draw_line(Vector2(0, -130), Vector2(0, -900), Color("e8c27a"), 4.0)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_prop) or not _prop.freeze: # caiu
		queue_redraw()
		set_physics_process(false)
		return
	var d := level.player.global_position - global_position
	if _t < 0.0:
		if absf(d.x) < 95.0 and d.y > 0.0 and d.y < 520.0:
			_t = WARN
			Sfx.play("crack", 0.8)
		return
	_t = maxf(0.0, _t - delta)
	_prop.position.x = position.x + sin(_t * 70.0) * 3.0
	if _t <= 0.0:
		_prop.drop()

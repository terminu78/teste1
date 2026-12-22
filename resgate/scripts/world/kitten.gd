class_name Kitten
extends Node2D
## Gatinho para abraçar com o botão do café: devolve dois corações, uma vez por fase.
## Com a vida cheia o abraço continua valendo, só não gasta a cura.

const COATS := ["ffffff", "ffcf94", "c3c6de", "f2b8a0"]
const REACH := 74.0

var level: Level
var used := false
var _sprite: AnimatedSprite2D
var _pet_t := 0.0
var _tip := Label.new()


func _ready() -> void:
	z_index = 4
	_sprite = Sprites.make("gatinho", "idle", Vector2(62, 124), 0.55)
	_sprite.modulate = Color(COATS[int(position.x / Level.T) % COATS.size()])
	add_child(_sprite)
	_tip.add_theme_font_override("font", load("res://fonts/LilitaOne.ttf"))
	_tip.add_theme_font_size_override("font_size", 20)
	_tip.add_theme_color_override("font_outline_color", Color("08070a"))
	_tip.add_theme_constant_override("outline_size", 8)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.size = Vector2(240, 30)
	_tip.position = Vector2(-120, -190)
	_tip.z_index = 9
	add_child(_tip)


func _physics_process(delta: float) -> void:
	_pet_t -= delta
	var dx := level.player.global_position.x - global_position.x
	_tip.visible = _sprite.visible and level.kitten_near(level.player.global_position) == self
	if _tip.visible:
		_tip.text = "ABRAÇAR: " + ("botão amarelo" if Game.touch else "L ou E")
	if absf(dx) < 400.0:
		_sprite.flip_h = dx < 0.0


func near(p: Vector2) -> bool:
	return absf(p.x - global_position.x) < REACH and absf(p.y - global_position.y) < 50.0


## Carinho com a mão: não cura, mas ele adora.
func pet() -> void:
	if _pet_t <= 0.0 and _sprite.visible:
		_pet_t = 1.4
		love()
		Sfx.play("lamp", 1.6)


func held(on: bool) -> void:
	_sprite.visible = not on


func love() -> void:
	_sprite.play("feliz")
	for i in 5:
		var h := Sprite2D.new()
		h.texture = Sprites.item("amor")
		h.scale = Vector2(0.5, 0.5)
		h.position = Vector2(randf_range(-30, 30), -50)
		h.z_index = 8
		add_child(h)
		var tw := h.create_tween().set_parallel()
		tw.tween_property(h, "position", h.position + Vector2(randf_range(-30, 30), randf_range(-120, -70)), 0.9).set_delay(i * 0.08)
		tw.tween_property(h, "modulate:a", 0.0, 0.5).set_delay(0.4 + i * 0.08)
		tw.chain().tween_callback(h.queue_free)

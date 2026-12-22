class_name CatchGame
extends Control
## Minigame: gatos caem do céu e ela, de quatro, precisa pegá-los nas costas. Arraste para
## os lados para mover a personagem. Perde uma vida a cada gato que chega ao chão.

signal finished(score: int)

const POSE := &"all_fours"
const START_LIVES := 3
const TIME_LIMIT := 60.0
const MIN_ENERGY := 15.0
const ENERGY_COST := 6.0
const CARE_GAIN := 4.0
## Um ponto de afeto a cada tantos gatos, até o máximo.
const CATS_PER_AFFECTION := 5
const MAX_AFFECTION_GAIN := 3.0
const SPAWN_START := 1.4
const SPAWN_MIN := 0.65
const RAMP_CATS := 30.0
const FALL_START := 420.0
const FALL_MAX := 900.0
const FALL_GAIN := 14.0
## Centro das costas em relação à origem da pose (escala 0,6) e meia largura da área de pegar.
const CATCH_OFFSET := Vector2(-84, -429)
const CATCH_HALF := 135.0
const FLOOR_Y := 1740.0
const HOME_X := 540.0
const X_MIN := 150.0
const X_MAX := 930.0
const MOVE_SPEED := 2000.0
const CAT_SIZE := 130.0
const SPAWN_Y := -120.0
const STACK_SHOWN := 5
const STACK_STEP := 12.0
const CAT := preload("res://art/items/cat.png")

@export var poses: PoseController
@export var puppet: PosePuppet
@export var stage: StageLayout
@export var touch: TouchSystem
@export var tray: ItemTray
@export var needs: NeedsSystem
@export var mood: MoodState
@export var reactions: ReactionSystem
@export var effects: Effects

var playing := false
var score := 0
var lives := 0
var _starting := false
var _time_left := 0.0
var _spawn := 0.0
var _target_x := HOME_X
var _falling: Array[Dictionary] = []
var _caught: Array[Dictionary] = []
var _hud: Label
var _exit: Button


static func is_caught(cat_x: float, catch_x: float) -> bool:
	return absf(cat_x - catch_x) <= CATCH_HALF


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud = Label.new()
	_hud.add_theme_font_size_override(&"font_size", 34)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hud.offset_top = 230.0
	_hud.visible = false
	add_child(_hud)
	_exit = Button.new()
	_exit.text = tr("CATS_EXIT")
	_exit.focus_mode = Control.FOCUS_NONE
	_exit.add_theme_font_size_override(&"font_size", 26)
	_exit.offset_left = 20.0
	_exit.offset_top = 250.0
	_exit.offset_right = 230.0
	_exit.offset_bottom = 320.0
	_exit.visible = false
	_exit.pressed.connect(end_game)
	add_child(_exit)


func start() -> void:
	if playing or _starting or not touch.enabled or poses.is_busy():
		return
	if needs.value(NeedsSystem.Need.ENERGY) < MIN_ENERGY:
		reactions.trigger(&"cats_tired")
		return
	_starting = true
	poses.locked = true
	tray.visible = false
	if not poses.go(POSE):
		poses.locked = false
		tray.visible = true
		_starting = false
		return
	while poses.moving:
		await get_tree().process_frame
	_starting = false
	score = 0
	lives = START_LIVES
	_time_left = TIME_LIMIT
	_spawn = 0.5
	_target_x = HOME_X
	puppet.position.x = HOME_X
	playing = true
	_hud.visible = true
	_exit.visible = true
	_update_hud()
	reactions.trigger(&"cats_start")


func end_game() -> void:
	if not playing:
		return
	playing = false
	_hud.visible = false
	_exit.visible = false
	for cat in _falling + _caught:
		cat["sprite"].queue_free()
	_falling.clear()
	_caught.clear()
	puppet.position.x = HOME_X
	poses.locked = false
	poses.go(PoseController.FRONT)
	tray.visible = true
	needs.add(NeedsSystem.Need.ENERGY, -ENERGY_COST)
	if score > 0:
		needs.add(NeedsSystem.Need.CARE, CARE_GAIN)
		mood.affection += minf(floorf(score / float(CATS_PER_AFFECTION)), MAX_AFFECTION_GAIN)
	reactions.trigger(&"cats_end")
	finished.emit(score)


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var canvas: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * event.position
		_target_x = clampf(stage.to_local(canvas).x, X_MIN, X_MAX)


func _catch_point() -> Vector2:
	return puppet.position + CATCH_OFFSET


func _physics_process(delta: float) -> void:
	if not playing:
		return
	puppet.position.x = move_toward(puppet.position.x, _target_x, MOVE_SPEED * delta)
	_time_left -= delta
	if _time_left <= 0.0:
		end_game()
		return
	_spawn -= delta
	if _spawn <= 0.0:
		_spawn = lerpf(SPAWN_START, SPAWN_MIN, clampf(score / RAMP_CATS, 0.0, 1.0))
		_spawn_cat()
	var base := _catch_point()
	for cat in _caught:
		cat["sprite"].position = base + cat["offset"]
	var speed := minf(FALL_START + FALL_GAIN * score, FALL_MAX)
	for cat: Dictionary in _falling.duplicate():
		var sprite: Sprite2D = cat["sprite"]
		sprite.position.y += speed * delta
		sprite.rotation += cat["spin"] * delta
		var line := base.y - _caught.size() * STACK_STEP * 0.5
		if not cat["checked"] and sprite.position.y >= line:
			cat["checked"] = true
			if is_caught(sprite.position.x, base.x):
				_land(cat)
				continue
		if sprite.position.y >= FLOOR_Y:
			_miss(cat)
			if not playing:
				return
	_update_hud()


func _spawn_cat() -> void:
	var sprite := Sprite2D.new()
	sprite.texture = CAT
	sprite.scale = Vector2.ONE * CAT_SIZE / CAT.get_width()
	sprite.z_index = 50
	var base := _catch_point()
	sprite.position = Vector2(randf_range(maxf(base.x - 450.0, 90.0), minf(base.x + 450.0, 990.0)), SPAWN_Y)
	stage.add_child(sprite)
	_falling.append({"sprite": sprite, "spin": randf_range(-2.0, 2.0), "checked": false})


func _land(cat: Dictionary) -> void:
	_falling.erase(cat)
	score += 1
	var sprite: Sprite2D = cat["sprite"]
	sprite.rotation = 0.0
	cat["offset"] = Vector2(randf_range(-90.0, 90.0), -_caught.size() * STACK_STEP)
	_caught.append(cat)
	if _caught.size() > STACK_SHOWN:
		var old: Dictionary = _caught.pop_front()
		_hop_off(old["sprite"])
	puppet.kick(30.0)
	effects.burst(&"heart", puppet.position + CATCH_OFFSET)
	if score % 3 == 0:
		reactions.trigger(&"cats_catch")


func _miss(cat: Dictionary) -> void:
	_falling.erase(cat)
	lives -= 1
	_hop_off(cat["sprite"])
	reactions.trigger(&"cats_miss")
	if lives <= 0:
		end_game()


## O gato salta para o lado e some.
func _hop_off(sprite: Sprite2D) -> void:
	var tween := create_tween()
	tween.tween_property(sprite, ^"position:x", sprite.position.x + signf(randf() - 0.5) * 220.0, 0.5)
	tween.parallel().tween_property(sprite, ^"modulate:a", 0.0, 0.5)
	tween.tween_callback(sprite.queue_free)


func _update_hud() -> void:
	_hud.text = tr("CATS_HUD") % [score, lives, maxi(ceili(_time_left), 0)]

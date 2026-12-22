class_name Fallen
extends Node2D
## Bruxa derrotada: boneca de pano no chão da arena. Leva bolsada, tapa e abre o minigame do smash.

const SIZE := 0.42
const FLOOR_Y := 800.0 ## chão, em pixels do desenho
const REACH := 170.0

var level: Level
var doll := Puppet.witch()
var _hat := Sprite2D.new()
var _hat_v := Vector2(-160, -620)
var _tip := Hint.tip(-230.0)
var _t := 0.0


func _ready() -> void:
	z_index = 3
	doll.mode = Puppet.FALL
	doll.settle = 0.7
	doll.scale = Vector2(SIZE, SIZE)
	doll.position = Vector2(-doll.rest[Puppet.HIP].x, -FLOOR_Y) * SIZE
	doll.bounds = Rect2(_art_x(2.0 * Level.T), -9999, 0, 9999 + FLOOR_Y)
	doll.bounds.end.x = _art_x((level.width - 2.0) * Level.T)
	# de pé, tonta, e então desaba
	var up := doll.rest.duplicate()
	var hip := Vector2(doll.rest[Puppet.HIP].x, FLOOR_Y - 430.0)
	var turn := PI / 2.0 - (doll.rest[Puppet.HIP] - doll.rest[Puppet.NECK]).angle()
	for i in up.size():
		up[i] = hip + (up[i] - doll.rest[Puppet.HIP]).rotated(turn)
	doll.place(up)
	for i: int in [Puppet.TOP, Puppet.NECK, Puppet.SHO_L, Puppet.SHO_R]:
		doll.kick(i, Vector2(-13, -6))
	add_child(doll)
	_hat.texture = load("res://art/cenas/bruxa_chapeu.png")
	_hat.scale = Vector2(SIZE, SIZE)
	_hat.position = Vector2(0, -320)
	add_child(_hat)
	add_child(_tip)
	level.targets.append(self)


func _art_x(world: float) -> float:
	return (world - position.x) / SIZE + doll.rest[Puppet.HIP].x


func _physics_process(delta: float) -> void:
	_t += delta
	doll.step(delta)
	if _hat_v != Vector2.ZERO: # o chapéu voa separado
		_hat_v.y += 1500.0 * delta
		_hat.position += _hat_v * delta
		_hat.rotation += _hat_v.x * delta * 0.012
		if _hat.position.y > -46.0 and _hat_v.y > 0.0:
			_hat.position.y = -46.0
			_hat_v = Vector2(_hat_v.x * 0.6, -_hat_v.y * 0.35)
			if absf(_hat_v.y) < 60.0:
				_hat_v = Vector2.ZERO
	var p := level.player
	var near := _t > 1.2 and not p.locked and not p.dead and absf(p.global_position.x - middle().x) < REACH and absf(p.global_position.y - global_position.y) < 90.0
	_tip.visible = near
	if near:
		_tip.position = Vector2(middle().x - global_position.x - 150.0, -210.0)
		_tip.text = "SMASH: " + ("botão amarelo" if Game.touch else "E")
		if Input.is_action_just_pressed("heal"):
			level.smash_wanted.emit(self)


func _joint(i: int) -> Vector2:
	return global_position + doll.position + doll.pos[i] * SIZE


func middle() -> Vector2:
	return _joint(Puppet.HIP)


func hit_rect() -> Rect2:
	var r := Rect2(_joint(0), Vector2.ZERO)
	for i in Puppet.EXTRA:
		r = r.expand(_joint(i))
	return r.grow(14)


func take_hit(from: Vector2, power := 1) -> void:
	var way := from.x if from.x != 0.0 else randf_range(-1.0, 1.0)
	doll.kick_all(Vector2(way * 9.0, -11.0) * (1.0 + power * 0.25), 5.0)
	level.floating_text(["Ai.", "Eu já perdi!", "Meu chapéu...", "Miau..."].pick_random(), middle() - Vector2(0, 130))


## A mão dela puxa a bruxa caída pela parte mais perto: cabeça, braço ou perna.
func pull(at: Vector2) -> void:
	doll.grab = doll.nearest(_art(at), Smash.SPOTS, INF)
	drag(at)


func drag(at: Vector2) -> void:
	doll.grab_to = _art(at)


func _art(at: Vector2) -> Vector2:
	return (at - global_position - doll.position) / SIZE


func leave() -> void:
	level.targets.erase(self)
	level.effect("poof", middle())
	queue_free()

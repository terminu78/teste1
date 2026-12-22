class_name Ally
extends Node2D
## Gatinho de armadura feita de lixo. Procura o inimigo mais perto e luta até cansar.

const ORDER := ["garfo", "tampinha", "panela"]
## reach: alcance | power: dano | rate: segundos entre golpes
const KINDS := {
	"garfo": {"cost": 3, "hp": 4, "speed": 235.0, "reach": 84.0, "power": 1, "rate": 0.75},
	"tampinha": {"cost": 4, "hp": 3, "speed": 170.0, "reach": 470.0, "power": 1, "rate": 1.15},
	"panela": {"cost": 5, "hp": 10, "speed": 165.0, "reach": 74.0, "power": 1, "rate": 1.3},
}
const NAPS := ["Hora do cochilo.", "Fui.", "Cadê meu sachê?", "Intervalo!"]

var level: Level
var kind := "garfo"
var hp := 4
var _d: Dictionary
var _sprite: AnimatedSprite2D
var _vy := -420.0
var _dir := 1.0
var _cd := 0.3
var _inv := 0.0
var _charm := 0.0
var _struck := true
var _foe: Enemy
var _look := 0.0
var _heart := Sprite2D.new()


func _ready() -> void:
	_d = KINDS[kind]
	hp = _d.hp
	z_index = 4
	_sprite = Sprites.make("gato_" + kind, "idle", Vector2(80, 160), 0.62)
	_sprite.animation_finished.connect(func() -> void: _sprite.play("idle"))
	add_child(_sprite)
	Jiggle.wrap(_sprite)
	_heart.texture = Sprites.item("amor")
	_heart.position.y = -112
	_heart.scale = Vector2(0.7, 0.7)
	_heart.visible = false
	add_child(_heart)


func hit_rect() -> Rect2:
	return Rect2(global_position + Vector2(-28, -76), Vector2(56, 76))


func _physics_process(delta: float) -> void:
	_cd -= delta
	_inv -= delta
	_look -= delta
	_sprite.modulate = Color(2.5, 2.5, 2.5) if _inv > 0.42 else Color.WHITE
	# queda simples: os gatos lutam no chão
	_vy = minf(_vy + 1900.0 * delta, 900.0)
	position.y += _vy * delta
	if _vy > 0.0 and level.is_solid(global_position + Vector2(0, 2)):
		position.y = floorf((position.y + 2.0) / Level.T) * Level.T
		_vy = 0.0
	if position.y > level.bottom + 100.0:
		nap()
		return
	if _charm > 0.0:
		_charm -= delta
		_heart.visible = _charm > 0.0
		_heart.position.y = -112.0 + sin(_charm * 8.0) * 5.0
		_sprite.play("idle")
		return
	_bruise()
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if _look <= 0.0 or not is_instance_valid(_foe) or not _foe.alive:
		_look = 0.25
		_foe = _find()
	if _sprite.animation == &"hit":
		if not _struck and _sprite.frame >= (2 if kind == "tampinha" else 1):
			_struck = true
			_strike()
		return
	var goal := level.player.global_position.x - level.player.facing * (70.0 + 42.0 * level.allies.find(self))
	var stop := 26.0
	if _foe != null:
		goal = _foe.hit_rect().get_center().x
		stop = (_d.reach as float) * 0.8 + _foe.body.size.x * 0.5
	var dx := goal - global_position.x
	# com a barreira de pé não adianta bater: espera de longe
	var hold := _foe is Witch and (_foe as Witch).guarded() and kind != "tampinha"
	if hold:
		stop = 280.0
	if absf(dx) > stop:
		_face(dx)
		var step := signf(dx) * (_d.speed as float) * delta
		if not level.is_solid(global_position + Vector2(step + signf(dx) * 30.0, -20)):
			position.x += step
		_sprite.play("walk")
	elif _foe != null:
		_face(dx)
		if _cd <= 0.0 and not (_foe is Witch and (_foe as Witch).guarded()):
			_cd = _d.rate
			_struck = false
			_sprite.play("hit")
		else:
			_sprite.play("idle")
	else:
		_sprite.play("idle")
	for a in level.allies: # não se empilham
		if a != self and absf(a.position.x - position.x) < 30.0 and a.get_index() < get_index() and not level.is_solid(global_position + Vector2(40, -20)):
			position.x += 40.0 * delta


func _face(to: float) -> void:
	_dir = signf(to + 0.01)
	_sprite.flip_h = _dir < 0.0
	_sprite.offset.x = -80.0 if _dir > 0.0 else -140.0


func _find() -> Enemy:
	var best: Enemy = null
	var near := INF
	for t in level.targets:
		var e := t as Enemy
		if e == null or not e.alive or e.limp or (e is Witch and (e as Witch)._s in ["wait", "gone"]):
			continue
		var r := e.hit_rect()
		if kind != "tampinha" and r.end.y < global_position.y - 120.0: # alto demais para o garfo
			continue
		var d := absf(r.get_center().x - global_position.x)
		if e is Witch and (e as Witch).guarded():
			d += 900.0 # primeiro os capangas
		if d < near:
			near = d
			best = e
	return best


func _strike() -> void:
	if not is_instance_valid(_foe) or not _foe.alive:
		return
	if kind == "tampinha":
		var at := global_position + Vector2(_dir * 30.0, -56.0)
		var to := _foe.hit_rect().get_center() - at
		var fly := clampf(to.length() / 620.0, 0.25, 0.9)
		level.shoot(at, to / fly - Vector2(0, 0.5 * Projectile.GRAVITY * fly), "tampinha")
		Sfx.play("swing", 1.6)
		return
	if absf(_foe.hit_rect().get_center().x - global_position.x) > (_d.reach as float) + _foe.body.size.x * 0.5 + 20.0:
		return
	Sfx.play("hit", 1.5)
	level.effect("hit", global_position + Vector2(_dir * 60.0, -40.0))
	_foe.take_hit(Vector2(_dir, 0), _d.power)
	if kind == "panela" and is_instance_valid(_foe) and _foe.alive and not _foe is Boss:
		_foe.slapped(_dir) # escudada


## Encostar em inimigo acordado machuca o gatinho, não a heroína.
func _bruise() -> void:
	if _inv > 0.0:
		return
	for t in level.targets:
		var e := t as Enemy
		if e != null and e.alive and not e.harmless() and e.hit_rect().grow(-6).intersects(hit_rect()):
			hurt(1, signf(global_position.x - e.global_position.x))
			return


func hurt(power: int, _way: float) -> void:
	if _inv > 0.0:
		return
	_inv = 0.55 if kind != "panela" else 0.8
	hp -= power
	if hp <= 0:
		nap()


func charm(time: float) -> void:
	_charm = time


## Ninguém se machuca de verdade: ele só vai dormir.
func nap() -> void:
	level.allies.erase(self)
	level.effect("poof", global_position - Vector2(0, 40))
	level.floating_text(NAPS.pick_random(), global_position - Vector2(0, 90))
	Sfx.play("land", 1.5)
	queue_free()

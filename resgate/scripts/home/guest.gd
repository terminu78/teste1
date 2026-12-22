class_name Guest
extends Node2D
## Amigo de visita: passeia, conversa e pede comida. Bolsada só faz pular.

var level: Level
var home: Home
var who := 0
var lifted := false ## na mão do namorado
var wants := -1
var _d: Dictionary
var _sprite: AnimatedSprite2D
var _goal := 0.0
var _wait := 1.0
var _ask := 0.0
var _vy := 0.0
var _vx := 0.0
var _purr := 0.0
var _hop := 0.0
var _bubble := Sprite2D.new()
var _food := Sprite2D.new()


func _ready() -> void:
	_d = Pantry.FRIENDS[who]
	z_index = 3
	_sprite = Sprites.make(_d.set, _d.idle, _d.foot, _d.size)
	add_child(_sprite)
	Jiggle.wrap(_sprite)
	_bubble.texture = Sprites.item("pedido")
	_bubble.scale = Vector2(0.62, 0.62)
	_bubble.position.y = -tall() - 46.0
	_bubble.visible = false
	_food.scale = Vector2(0.95, 0.95)
	_food.position.y = -11
	_bubble.add_child(_food)
	add_child(_bubble)
	_goal = position.x
	_ask = randf_range(4.0, 14.0)
	level.targets.append(self)


func tall() -> float:
	return _d.foot.y * _d.size * 0.92


func _physics_process(delta: float) -> void:
	_wait -= delta
	_purr -= delta
	if wants < 0:
		_ask -= delta
		if _ask <= 0.0:
			ask(_d.food if randf() < 0.65 else randi() % Pantry.FOODS.size())
	if lifted:
		_sprite.position.y = _hop
		_sprite.rotation = sin(Time.get_ticks_msec() * 0.02) * 0.2 # esperneia
		return
	_sprite.rotation = 0.0
	if _hop < 0.0 or _vy != 0.0:
		_vy += 1700.0 * delta
		_hop = minf(0.0, _hop + _vy * delta)
		position.x = clampf(position.x + _vx * delta, 1.6 * Level.T, (home.level.width - 1.6) * Level.T)
		if _hop == 0.0:
			_vy = 0.0
			_vx = 0.0
			_goal = position.x
	_sprite.position.y = _hop
	var dx := _goal - position.x
	if absf(dx) < 6.0:
		_sprite.play(_d.idle)
		if _wait <= 0.0:
			_wait = randf_range(2.0, 6.0)
			_goal = randf_range(2.5, home.level.width - 2.5) * Level.T
			if randf() < 0.3:
				say(_d.says.pick_random())
	elif _wait <= 0.0:
		_sprite.play(_d.walk)
		_sprite.flip_h = _faces_left() != (dx < 0.0)
		var w: float = _sprite.sprite_frames.get_frame_texture(_d.idle, 0).get_width()
		_sprite.offset.x = -_d.foot.x if not _sprite.flip_h else _d.foot.x - w
		position.x += signf(dx) * minf(absf(dx), 70.0 * delta)
	_bubble.position.y = -tall() - 46.0 + sin(Time.get_ticks_msec() * 0.005) * 3.0


## Os inimigos foram desenhados olhando para a esquerda; os gatinhos e a bruxa, para a direita.
func _faces_left() -> bool:
	return who < Pantry.DJ


func ask(food: int) -> void:
	wants = food
	_food.texture = Sprites.item(Pantry.FOODS[food][0])
	_bubble.visible = true


func say(text: String) -> void:
	level.floating_text(text, global_position - Vector2(0, tall() + 30.0))


## Recebe a comida e devolve a gorjeta em moedas.
func feed(food: int) -> int:
	var right := food == wants
	var loved: bool = food == _d.food
	jump(360.0)
	if wants < 0:
		say("Nem pedi, mas aceito.")
		return 0
	if not right:
		say("Não era isso... mas eu como.")
		return 0
	wants = -1
	_bubble.visible = false
	_ask = randf_range(12.0, 24.0)
	for i in 4:
		Home.heart(level, global_position + Vector2(randf_range(-30, 30), -tall()))
	say("MEU FAVORITO!" if loved else "Delícia!")
	Sfx.play("heal", 1.2)
	return (Pantry.FOODS[food][2] as int) + (3 if loved else 2)


## Mão parada na cabeça: a bruxa e os gatinhos ronronam. Falso se não é cabeça de gato.
func pet(at: Vector2) -> bool:
	if who < Pantry.WITCH or lifted or at.y > global_position.y + _hop - tall() * 0.7:
		return false
	_goal = position.x
	_wait = 1.2
	if _purr <= 0.0:
		_purr = 0.7
		Home.heart(level, global_position + Vector2(randf_range(-24, 24), -tall()))
		Sfx.play("heal", 1.6)
		if randf() < 0.5:
			say((["Prrr... digo, tira a mão.", "Mais pra esquerda.", "Isso não muda nada. Continua."] if who == Pantry.WITCH else ["Prrr.", "Miau!"]).pick_random())
	return true


## Agarrada pela mão dela ou dele.
func lift() -> void:
	lifted = true
	Sfx.play("land", 1.8)
	say((["Me solta! Eu sou MÁ!", "Bruxa voa de vassoura, não de braço!", "Cuidado com o vestido!"] if who == Pantry.WITCH else ["Me põe no chão!", "Uau, que vista.", "Isso não estava no convite."]).pick_random())


## Pendurado na mão: a altura do corpo segue a mão, o chão continua o mesmo.
func hang(y: float) -> void:
	_hop = minf(0.0, y - global_position.y)


## Solto no ar: cai até o chão com o empurrão que levou.
func toss(vx: float) -> void:
	_vx = vx
	_vy = -200.0
	if _hop == 0.0:
		_vy = 0.0


func jump(v: float) -> void:
	if _vy == 0.0:
		_vy = -v


func hit_rect() -> Rect2:
	return Rect2(global_position + Vector2(-34, -tall()), Vector2(68, tall()))


func take_hit(_from: Vector2, _power := 1) -> void:
	jump(420.0)
	say((["Miau?! Eu já pedi desculpa!", "Eu arranho, hein.", "Vai ter glitter no seu café."] if who == Pantry.WITCH else ["Ei! Sou visita!", "É assim que recebe?", "Ui."]).pick_random())


func leave() -> void:
	level.targets.erase(self)
	level.effect("poof", global_position - Vector2(0, tall() * 0.5))
	queue_free()

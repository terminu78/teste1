class_name Guest
extends Node2D
## Amigo de visita: passeia, conversa, pede comida, comenta o beijo do casal e aguenta pancada de desenho animado.

const KNOCKOUT := 3 ## golpes seguidos até cair tonto
const DIZZY_TIME := 3.0
const FAINT := 7.0 ## pancadas acumuladas até desmaiar
const FAINT_TIME := 14.0
const HEAL_RATE := 0.33 ## pancadas esquecidas por segundo
const ANGER_TIME := 7.0
## Como cada um revida: [animação, arremesso ou "" se vai para cima, fala]. Ordem de Pantry.FRIENDS.
const REVENGE := [["charge", "", "Isso é por ela, a gravata!"], ["dive", "", "PRU DE GUERRA!"], ["throw", "garrafa", "Devolvo reciclado!"], ["throw", "bola", "Contra-ataque!"],
	["punch", "", "Surpresa!"], ["slam", "onda", "Aumenta o GRAVE!"], ["throw", "glitter", "Glitter não sai na lavagem!"],
	["hit", "", "Greve!"], ["hit", "tampinha", "Mirei no orgulho!"], ["hit", "", "PÉIM em você!"], ["throw", "chinelo", "OLHA O CHINELO!"]]
## Uma linha por amigo, na ordem de Pantry.FRIENDS.
const OUCH := [
	["Minha gravata!", "Bate no queijo, não em mim!"], ["PRU?!", "Minhas penas!"], ["Amassou a tampa!", "Isso é reciclável!"],
	["Falta! Juiz!", "Dois lances livres!"], ["Surpresa pra mim.", "Quebrou a mola!"], ["Cuidado com o fone!", "Isso não tá no set!"],
	["Miau?! Eu já pedi desculpa!", "Eu arranho, hein.", "Vai ter glitter no seu café."],
	["Miau!", "Isso é hora extra!"], ["Miau!", "Eu tenho estilingue!"], ["PÉIM!", "Pra isso serve a panela."], ["Eu sou mãe dele!", "Olha o respeito, menina!"]]
const KISS := ["Eca. Tem queijo?", "Pru... que lindo.", "Isso eu não reciclo.", "CESTA!", "Por essa eu não esperava.", "Vou tocar uma lenta!",
	"Arrumem um quarto.", "Não tô vendo nada!", "Avisa quando acabar.", "Minha panela! Meus olhos!", "Pelo menos ele comeu hoje?"]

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
var dizzy := 0.0 ## caído, vendo estrelas
var out := false ## desmaiado: comida ou uma sacudida acorda
var _bruise := 0.0
var _snore := 0.0
var _foe: Node2D ## em quem vai revidar
var _anger := 0.0
var _delay := 0.0
var _act := 0.0
var _spin := 0.0
var _turn := 0.0 ## giro do corpo no ar
var _hits := 0
var _combo := 0.0
var _knock := 0.0 ## logo depois do golpe ainda derruba os outros
var _stars: Array[Sprite2D] = []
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
	for i in 3:
		var st := Sprite2D.new()
		st.texture = Sprites.item("estrelinha")
		st.visible = false
		add_child(st)
		_stars.append(st)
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
	_combo -= delta
	_knock -= delta
	_bruise = maxf(0.0, _bruise - HEAL_RATE * delta)
	if _combo <= 0.0:
		_hits = 0
	if lifted:
		if out: # sacudir acorda depressa
			dizzy -= delta * FAINT_TIME / 1.4
			if dizzy <= 0.0:
				_come_to()
		else:
			dizzy = 0.0
		_turn = 0.0
		_spin = 0.0
		_twirl()
		_sprite.position.y = _hop
		_sprite.rotation = 0.4 if out else sin(Time.get_ticks_msec() * 0.02) * 0.2 # mole, ou esperneando
		return
	if _hop < 0.0 or _vy != 0.0:
		_vy += 1700.0 * delta
		_hop = minf(0.0, _hop + _vy * delta)
		position.x = clampf(position.x + _vx * delta, 1.6 * Level.T, (home.level.width - 1.6) * Level.T)
		_turn = wrapf(_turn + _spin * delta, -PI, PI)
		if _knock > 0.0:
			_bump()
		if _hop == 0.0:
			_spin = 0.0
			_vy = 0.0
			_vx = 0.0
			_goal = position.x
	_settle(delta)
	_twirl()
	if dizzy > 0.0:
		dizzy -= delta
		_sprite.play(_d.idle)
		_snore -= delta
		if out and _snore <= 0.0 and dizzy > 1.0:
			_snore = 1.8
			level.floating_text("Zzz...", global_position - Vector2(0, 90))
		if dizzy <= 0.0 and out:
			_come_to()
		elif dizzy <= 0.0:
			jump(300.0)
			_wait = 1.5
			say(["Quem apagou a luz?", "Gostei da massagem.", "Estou ótimo. Qual é meu nome?"].pick_random())
		return
	if _act > 0.0: # no meio do golpe
		_act -= delta
		return
	if _foe != null and _hop == 0.0 and _get_even(delta):
		return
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
		_face(dx < 0.0)
		position.x += signf(dx) * minf(absf(dx), 70.0 * delta)
	_bubble.position.y = -tall() - 46.0 + sin(Time.get_ticks_msec() * 0.005) * 3.0


## Vai tirar satisfação com quem bateu. Falso quando não dá: aí segue passeando.
func _get_even(delta: float) -> bool:
	_anger -= delta
	if _anger <= 0.0 or not is_instance_valid(_foe) or _foe != home.actor():
		_foe = null
		return false
	var d := _foe.global_position - global_position
	if absf(d.y) > 90.0 or level.player.locked:
		return false
	_goal = position.x
	_wait = 1.0
	_face(d.x < 0.0)
	_delay -= delta
	if _delay > 0.0:
		_sprite.play(_d.idle)
		return true
	var way := REVENGE[who] as Array
	if absf(d.x) > (64.0 if way[1] == "" else 460.0):
		_sprite.play(_d.walk)
		position.x += signf(d.x) * 230.0 * delta
		return true
	_foe = null
	_act = 0.55
	_sprite.stop()
	_sprite.play(way[0])
	say(way[2])
	var side := signf(d.x + 0.01)
	if way[1] == "":
		home.struck(Rect2(global_position + Vector2(-90, -110), Vector2(180, 110)), global_position, false)
	elif way[1] == "onda":
		Sfx.play("slam")
		level.shoot(global_position + Vector2(side * 70.0, -34), Vector2(side * 460.0, 0), "onda")
	else:
		Sfx.play("throw")
		var from := global_position + Vector2(side * 30.0, -tall() * 0.6)
		var to := _foe_center(d)
		level.shoot(from, Vector2((to.x - from.x) / 0.55, (to.y - from.y) / 0.55 - 0.5 * Projectile.GRAVITY * 0.55), way[1])
	return true


func _foe_center(d: Vector2) -> Vector2:
	return global_position + d - Vector2(0, 60)


func _come_to() -> void:
	out = false
	dizzy = 0.0
	_bruise = 0.0
	_wait = 1.5
	jump(300.0)
	say(["Sonhei que era um tapete.", "Que ano é hoje?", "Eu tava só descansando os olhos."].pick_random())


func _face(left: bool) -> void:
	_sprite.flip_h = left # todos foram desenhados olhando para a direita
	_sprite.offset.x = -_d.foot.x if not _sprite.flip_h else _d.foot.x - _wide()


func _wide() -> float:
	return _sprite.sprite_frames.get_frame_texture(_d.idle, 0).get_width()


## No chão o corpo volta a ficar em pé, ou deitado se está tonto.
func _settle(delta: float) -> void:
	if _hop < 0.0:
		return
	var rest := 0.0
	if dizzy > 0.0: # quem é comprido (o rato) cai de barriga para cima
		rest = PI if _wide() * _d.size > tall() * 1.2 else PI / 2.0 * (1.0 if _turn >= 0.0 else -1.0)
	_turn = lerp_angle(_turn, rest, minf(1.0, 14.0 * delta))


## Gira em torno do meio do corpo, sem afundar no chão, e põe as estrelas na cabeça.
func _twirl() -> void:
	var mid := Vector2(0, -tall() * 0.5)
	# deitada, o que encosta no chão é o lado do corpo que ficou para baixo
	var right: float = (_sprite.offset.x + _wide()) * _d.size
	var under: float = right if _turn > 0.0 else -_sprite.offset.x * _d.size
	var sink := (tall() * 0.5 - under * 0.92) * absf(sin(_turn))
	_sprite.rotation = _turn
	_sprite.position = mid - mid.rotated(_turn) + Vector2(0, _hop + (sink if _hop == 0.0 else 0.0))
	_bubble.visible = wants >= 0 and dizzy <= 0.0
	var head := _sprite.position + Vector2(0, -tall() * 0.85).rotated(_turn)
	for i in _stars.size():
		_stars[i].visible = dizzy > 0.0 and not out
		if dizzy > 0.0:
			var a := Time.get_ticks_msec() * 0.006 + i * TAU / 3.0
			_stars[i].position = head + Vector2(cos(a) * 34.0, -30.0 + sin(a) * 10.0)


func ask(food: int) -> void:
	wants = food
	_food.texture = Sprites.item(Pantry.FOODS[food][0])
	_bubble.visible = true


func say(text: String) -> void:
	level.floating_text(text, global_position - Vector2(0, tall() + (96.0 if _bubble.visible else 30.0)))


## Recebe a comida e devolve a gorjeta em moedas.
func feed(food: int) -> int:
	var right := food == wants
	var loved: bool = food == _d.food
	if out:
		_come_to()
		Sfx.play("heal", 1.2)
		return 0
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
	if who < Pantry.WITCH or who == Pantry.MOTHER or lifted or dizzy > 0.0 or at.y > global_position.y + _hop - tall() * 0.7:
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
	say((["Me solta! Eu sou MÁ!", "Bruxa voa de vassoura, não de braço!", "Cuidado com o vestido!"] if who == Pantry.WITCH else ["Me põe no chão, menina!", "Minha pressão!"] if who == Pantry.MOTHER else ["Me põe no chão!", "Uau, que vista.", "Isso não estava no convite."]).pick_random())


## Pendurado na mão: a altura do corpo segue a mão, o chão continua o mesmo.
func hang(y: float) -> void:
	_hop = minf(0.0, y - global_position.y)


## Solto no ar: cai até o chão com o empurrão que levou.
func toss(vx: float) -> void:
	_vx = vx
	_vy = -200.0
	if absf(vx) > 200.0: # arremessada, também derruba
		_knock = 0.7
	if _hop == 0.0:
		_vy = 0.0


func jump(v: float) -> void:
	if _vy == 0.0:
		_vy = -v


func hit_rect() -> Rect2:
	if dizzy > 0.0 and _hop == 0.0:
		return Rect2(global_position + Vector2(-tall() * 0.5, -64), Vector2(tall(), 64))
	return Rect2(global_position + Vector2(-34, _hop - tall()), Vector2(68, tall()))


## Golpe empurra e faz girar; três seguidos derrubam. Ninguém se machuca: é visita de desenho animado.
func take_hit(from: Vector2, power := 1) -> void:
	var way := signf(from.x) if from.x != 0.0 else (1.0 if randf() < 0.5 else -1.0)
	shove(way * (170.0 + 70.0 * mini(power, 3)))
	_combo = 1.6
	_hits += 1
	if out:
		return
	_bruise += 1.0
	if _bruise >= FAINT:
		out = true
		dizzy = FAINT_TIME
		_foe = null
		_hits = 0
		_snore = 1.2
		Sfx.play("slam", 0.8)
		say(["Diz pra mamãe... que eu fui à festa...", "Apagaram... a luz...", "Tchau, mundo cruel. Volto já."].pick_random())
		for g in home.guests:
			if g != self and not g.out:
				g.say(["Tem algum médico na sala?", "Dá comida que passa!", "Sacode que acorda!"].pick_random())
				break
		return
	_foe = home.actor()
	_anger = ANGER_TIME
	_delay = 0.45
	if dizzy > 0.0:
		return
	if _hits >= KNOCKOUT:
		_hits = 0
		dizzy = DIZZY_TIME
		Sfx.play("land", 0.7)
		say(["Tô vendo três sofás...", "Chamem um táxi.", "Vou deitar aqui um pouquinho."].pick_random())
	else:
		say(OUCH[who].pick_random())


## Sai voando e girando. Quem só foi esbarrado não conta golpe.
func shove(vx: float) -> void:
	_vx = vx
	_spin = signf(vx) * 9.0
	_knock = 0.7
	if _hop > -160.0: # no ar ainda dá para rebater, até certa altura
		_vy = -420.0


## Quem voa derruba quem está no caminho.
func _bump() -> void:
	for g in home.guests:
		if g != self and not g.lifted and g._hop == 0.0 and g.dizzy <= 0.0 and g.hit_rect().intersects(hit_rect()):
			level.effect("hit", g.global_position - Vector2(0, g.tall() * 0.6))
			Sfx.play("hit", 1.2)
			g.shove(signf(_vx) * 220.0)
			g.say(OUCH[g.who].pick_random())
			_vx *= 0.5
			return


## O casal se beijou: cada visita olha e comenta; os gatinhos viram de costas.
func react(at: Vector2, delay: float) -> void:
	if lifted or dizzy > 0.0:
		return
	_goal = position.x
	_wait = delay + 2.4
	_sprite.play(_d.idle)
	await get_tree().create_timer(delay, false, true).timeout
	if lifted or dizzy > 0.0:
		return
	var left := at.x < global_position.x
	if who > Pantry.WITCH and who != Pantry.MOTHER:
		left = not left
	_face(left)
	jump(260.0)
	say(KISS[who])


func leave() -> void:
	level.targets.erase(self)
	level.effect("poof", global_position - Vector2(0, tall() * 0.5))
	queue_free()

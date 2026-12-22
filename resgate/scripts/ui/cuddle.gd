class_name Cuddle
extends Toy
## Quarto: o namorado cuida da namorada. Ela pede, ele atende: dengo, "toca aqui", comida e bagunça.
## Os refris coletados abrem brincadeiras novas. Ela pode virar de costas (outro desenho, mesmos ossos).
## Carinho e tapa valem na cabeça, nas mãos, nos joelhos, nas canelas e nos pés; em qualquer outro lugar ela desvia.

signal menu_changed ## abriu brincadeira nova
signal loved ## encheu a barra

const ACTS := [
	{"id": "carinho", "text": "Cafuné", "asks": "Quero cafuné.", "can": -1},
	{"id": "tapa", "text": "Toca aqui!", "asks": "Toca aqui! Com força!", "can": -1},
	{"id": "comida", "text": "Dar comida", "asks": "Tô com fome.", "can": -1},
	{"id": "travesseiro", "text": "Travesseirada", "asks": "Guerra de travesseiro!", "can": -1},
	{"id": "perna", "text": "Tapinha na perna", "asks": "Tapinha na perna! Pra acordar.", "can": -1},
	{"id": "abraco", "text": "Abraço de dengo", "asks": "Quero dengo!", "can": 0},
	{"id": "cocegas", "text": "Cócegas no pé", "asks": "Duvido você me fazer rir.", "can": 1},
	{"id": "dancar", "text": "Dançar", "asks": "Dança comigo?", "can": 2},
	{"id": "beijo", "text": "Beijo na bochecha", "asks": "Cadê meu beijinho?", "can": 3},
	{"id": "boneca", "text": "Boneca de pano", "asks": "Me joga no chão molinha!", "can": 4},
]
const GRABS := [Puppet.TOP, Puppet.ELB_L, Puppet.HAND_L, Puppet.ELB_R, Puppet.HAND_R, Puppet.KNEE_L, Puppet.KNEE_R, Puppet.FOOT_L, Puppet.FOOT_R, Puppet.EXTRA, Puppet.EXTRA + 1]
const MOUTH := Vector2(582, 305)
const FACE := ["comida", "abraco", "beijo"] ## precisam dela de frente
const HIS_FOOT := Vector2(415, 1100) ## pés do namorado no desenho dele
const HIS_SIZE := 0.97
const PATIENCE := 14.0

var love := 0.0 ## 0 a 100
var wish := 0
var _wish_t := 3.0
var _last := ""
var _same := 0
var _busy := 0.0
var _stroke := 0.0
var _dance := 0.0
var _limp := 0.0
var _chew := 0.0
var _blush := 0.0
var back_on := false
var _front: Puppet
var _back: Puppet
var _him: Puppet
var _reach := 0.0
var _leg := Puppet.KNEE_R ## perna do próximo tapinha
var _him_hop := 0.0
var _hug := 0.0


func _ready() -> void:
	_front = _her("ela")
	_back = _her("ela_costas")
	doll = _front
	frame = Rect2(-500, -110, 1660, 1590)
	back = load("res://art/cenas/quarto.jpg")
	say_top = 0.2
	super()
	_back.visible = false
	add_child(_back)
	move_child(_back, doll.get_index())
	_him = Puppet.new()
	_him.setup("ele")
	_him.mode = Puppet.SPRING
	add_child(_him)
	move_child(_him, 0)
	_new_wish()


func _her(file: String) -> Puppet:
	var p := Puppet.new()
	p.setup(file)
	p.mode = Puppet.SPRING
	p.bounds = Rect2(-250, -200, 1700, 1690)
	return p


## Vira de costas ou de frente: achata, troca o desenho e abre de novo.
func turn() -> void:
	if _busy > 0.0 or closed or _limp > 0.0:
		return
	_busy = 0.4
	back_on = not back_on
	Sfx.play("swing", 1.2)
	var tw := create_tween()
	tw.tween_property(self, "squeeze", 0.04, 0.14).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		var to := _back if back_on else _front
		to.place(to.rest)
		to.lean = doll.lean
		doll.visible = false
		doll.grab = -1
		to.visible = true
		doll = to
		doll.kick_all(Vector2(0, -6)))
	tw.tween_property(self, "squeeze", 1.0, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	if back_on and randf() < 0.6:
		speak(["Repara no cabelo. Escovei.", "Tô de costas, não de mal.", "Pose de foto, amor."].pick_random())
	menu_changed.emit()


static func open(act: Dictionary) -> bool:
	return act.can < 0 or Game.bond >> (act.can as int) & 1 == 1


func _act(id: String) -> Dictionary:
	for a: Dictionary in ACTS:
		if a.id == id:
			return a
	return {}


func _new_wish() -> void:
	var pool: Array[int] = []
	for i in ACTS.size():
		if open(ACTS[i]) and i != wish:
			pool.append(i)
	wish = pool.pick_random()
	_wish_t = PATIENCE


# --- Toque direto ---

func pressed(at: Vector2) -> void:
	_stroke = 0.0
	var i := doll.nearest(at, GRABS, 190.0)
	var trunk := doll.nearest(at, Puppet.TRUNK, 190.0)
	if i < 0 or (trunk >= 0 and at.distance_to(doll.pos[trunk]) < at.distance_to(doll.pos[i])):
		if trunk >= 0:
			_dodge(at)
		return
	doll.grab = i
	doll.grab_to = at


## Ela se afasta e reclama; não conta ponto.
func _dodge(at: Vector2) -> void:
	_press = -1.0
	doll.kick_all(Vector2(6.0 * signf(doll.pos[Puppet.HIP].x - at.x + 0.1), 0))
	speak(["Olha a mão, engraçadinho.", "Aí não. Cafuné é na cabeça.", "Ei! Eu disse dengo."].pick_random())


func dragged(at: Vector2, way: float) -> void:
	super(at, way)
	if doll.grab == Puppet.TOP:
		_stroke += way
		if _stroke > 260.0:
			_stroke = -500.0
			do("carinho")


func tapped(at: Vector2) -> void:
	match doll.nearest(at, GRABS, 190.0):
		Puppet.HAND_R, Puppet.HAND_L: do("tapa")
		Puppet.FOOT_L, Puppet.FOOT_R: do("cocegas")
		Puppet.KNEE_L, Puppet.KNEE_R:
			_leg = doll.nearest(at, [Puppet.KNEE_L, Puppet.KNEE_R], 999.0)
			do("perna")
		Puppet.TOP: do("carinho")


# --- Brincadeiras ---

func do(id: String) -> void:
	var act := _act(id)
	if act.is_empty() or _busy > 0.0 or closed or _limp > 0.0:
		return
	if not open(act):
		speak("Isso só com o refri %s." % Game.SODAS[act.can])
		return
	if back_on and id in FACE: # vira de frente primeiro
		turn()
		await get_tree().create_timer(0.42).timeout
		if closed:
			return
		_busy = 0.0
	_busy = 0.55
	_reach = 0.4
	_same = _same + 1 if id == _last else 0
	_last = id
	_him_hop = 1.0
	call("_do_" + id)
	if id == ACTS[wish].id:
		_gain(18.0)
		word("ISSO!", to_screen(doll.pos[Puppet.TOP]) - Vector2(0, 130 * _zoom), Color("ff8fb8"))
		burst("amor", to_screen(doll.pos[Puppet.NECK]), 10, 46.0, Color.WHITE, -150.0)
		_new_wish()
	elif _same >= 3:
		speak("De novo, amor? Varia.")
	else:
		_gain(4.0)


func _gain(n: float) -> void:
	love += n
	if love < 100.0:
		return
	love = 0.0
	burst("amor", size * Vector2(0.3, 0.5), 40, 60.0, Color.WHITE, -100.0)
	Sfx.play("win", 1.2)
	loved.emit()


func _do_carinho() -> void:
	var at := to_screen(doll.pos[Puppet.TOP])
	doll.kick(Puppet.TOP, Vector2(12, 6))
	doll.dent(Puppet.TOP, doll.pos[Puppet.TOP] + Vector2(0, -60), Vector2(0, 1), 0.2, 170.0)
	for h in doll.hair:
		doll.kick(h, Vector2(randf_range(-16, 16), 4))
	if _press < 0.0:
		swing("luva", at, Vector2(-120, -120), 110.0, 0.5, func() -> void: pass)
	burst("amor", at, 3, 36.0, Color.WHITE, -200.0)
	Sfx.play("heal", 1.5)


func _do_tapa() -> void:
	var force := power()
	swing("luva", to_screen(doll.pos[Puppet.HAND_R]), Vector2(260, 60), 130.0, 0.5, func() -> void:
		smack(Puppet.HAND_R, Vector2(-1, -0.15), force, 110.0)
		doll.kick(Puppet.ELB_R, Vector2(-8 - 30 * force, 0))
		word("PLÁ!" if force < 0.6 else "PLAAAÁ!", to_screen(doll.pos[Puppet.HAND_R]))
		burst("estrelinha", to_screen(doll.pos[Puppet.HAND_R]), 4 + int(force * 16.0), 34.0, Color("ffe24d"))
		Sfx.play("hit", 1.7 - force * 0.5)
		if force < 0.3:
			speak(["Isso foi um tapa ou um carinho?", "Mais força, amor."].pick_random())
		elif force > 0.85:
			speak(["AI! Mão pesada!", "Essa ardeu. De novo!"].pick_random()))


## Tapinha na canela, logo abaixo do joelho: estala, amassa e a perna balança.
func _do_perna() -> void:
	var force := power()
	var knee := _leg
	var foot := Puppet.FOOT_L if knee == Puppet.KNEE_L else Puppet.FOOT_R
	var at := doll.pos[knee].lerp(doll.pos[foot], 0.3)
	swing("luva", to_screen(at), Vector2(-240, 40), 120.0, 0.5, func() -> void:
		doll.dent(knee, doll.pos[knee].lerp(doll.pos[foot], 0.3), Vector2(1, 0.2), force, 120.0)
		doll.kick(foot, Vector2(14.0 + 40.0 * force, -6.0 - 20.0 * force))
		doll.kick(knee, Vector2(6.0 + 16.0 * force, 0))
		_jolt = 3.0 + 10.0 * force
		word("PLEC!" if force < 0.6 else "PLÉÉÉC!", to_screen(at))
		burst("estrelinha", to_screen(at), 3 + int(force * 12.0), 30.0, Color("ffe24d"))
		Sfx.play("hit", 1.8 - force * 0.5)
		if force > 0.85:
			speak(["Ai! Acordei!", "Perna de pau, é? Toma!"].pick_random())
		elif randf() < 0.3:
			speak(["Hihi, faz de novo.", "Isso é massagem?"].pick_random()))
	_leg = Puppet.KNEE_R if randf() < 0.5 else Puppet.KNEE_L


func _do_travesseiro() -> void:
	var force := power()
	swing("travesseiro", to_screen(doll.pos[Puppet.TOP]), Vector2(-420, -40), 190.0, 0.9, func() -> void:
		smack(Puppet.TOP, Vector2(1, 0.1), force, 230.0)
		doll.kick_all(Vector2(4 + 12 * force, -3), 6.0 * force)
		word("FOFT!", to_screen(doll.pos[Puppet.TOP]), Color("fff6ff"))
		burst("estrelinha", to_screen(doll.pos[Puppet.TOP]), 26, 30.0, Color("fff6ff"), 260.0)
		Sfx.play("land", 0.8)
		if randf() < 0.4:
			speak(["Vai ter volta!", "Meu cabelo!", "Isso foi declaração de guerra."].pick_random()))


func _do_comida() -> void:
	var food: Array = Pantry.FOODS.pick_random()
	swing(food[0], to_screen(doll.head() * MOUTH), Vector2(-320, 120), 90.0, 0.4, func() -> void:
		_chew = 1.4
		_item.hide()
		speak(["Nham.", "Hmm, %s!" % (food[1] as String).to_lower(), "Tá, você cozinha bem."].pick_random(), 0.9)
		Sfx.play("lamp", 1.6))


func _do_abraco() -> void:
	_hug = 1.2
	_busy = 1.3
	speak("Isso. Dengo. Finalmente.")
	burst("amor", to_screen(doll.pos[Puppet.NECK]), 14, 44.0, Color.WHITE, -200.0)
	doll.kick_all(Vector2(10, -4))
	Sfx.play("heal", 0.9)


func _do_cocegas() -> void:
	for f: int in [Puppet.FOOT_L, Puppet.HAND_L, Puppet.HAND_R, Puppet.TOP]:
		doll.kick(f, Vector2(randf_range(-30, 30), randf_range(-36, 4)))
	swing("luva", to_screen(doll.pos[Puppet.FOOT_L]), Vector2(-160, 60), 100.0, 0.6, func() -> void:
		doll.dent(Puppet.FOOT_L, doll.pos[Puppet.FOOT_L], Vector2(0.3, -1), 0.5, 90.0))
	speak("HAHAHA! PARA! PARA!", 0.9)
	Sfx.play("jump", 1.6)


func _do_dancar() -> void:
	_dance = 5.0
	_busy = 0.9
	speak("Você pisa no meu pé, mas tem ritmo.")
	Sfx.play("win", 1.4)


func _do_beijo() -> void:
	_blush = 3.0
	_hug = 0.6
	burst("amor", to_screen(doll.head() * Vector2(660, 280)), 8, 44.0, Color.WHITE, -160.0)
	word("SMACK!", to_screen(doll.head() * Vector2(700, 230)), Color("ff8fb8"))
	speak("...De novo, amor.")
	Sfx.play("click", 0.7)


func _do_boneca() -> void:
	_limp = 3.4
	doll.mode = Puppet.FALL
	doll.kick_all(Vector2(randf_range(-16, 16), -26), 6.0)
	word("PLOFT!", to_screen(doll.pos[Puppet.HIP]))
	Sfx.play("slam", 1.3)


## Entrega um refri guardado e abre a brincadeira daquela letra.
func drink() -> void:
	var i := Game.next_can()
	if i < 0:
		speak("Acabou? Vai buscar mais.")
		return
	if _busy > 0.0:
		return
	if back_on:
		turn()
		await get_tree().create_timer(0.42).timeout
		if closed:
			return
		_busy = 0.0
	_busy = 0.8
	var fresh := Game.bond >> i & 1 == 0
	Game.give_can(i)
	swing("refri_%d" % i, to_screen(doll.head() * MOUTH), Vector2(-320, 120), 110.0, 0.4, func() -> void:
		_chew = 1.2
		_item.hide())
	Sfx.play("heal", 1.3)
	_gain(12.0)
	if fresh:
		for a: Dictionary in ACTS:
			if a.can == i:
				word(a.text.to_upper() + "!", size * Vector2(0.3, 0.45), Color("4de3dc"))
	else:
		speak("Geladinho!")
	menu_changed.emit()


func _physics_process(delta: float) -> void:
	_busy -= delta
	_dance -= delta
	_blush -= delta
	_hug -= delta
	_chew -= delta
	_reach -= delta
	# ele respira e estica o braço para ela quando faz alguma coisa
	for i in _him.lean.size():
		_him.lean[i] = Vector2(0, sin(_t * 2.1) * 4.0 * clampf((1100.0 - _him.rest[i].y) / 900.0, 0.0, 1.0))
	if _reach > 0.0 or _dance > 0.0:
		_him.lean[Puppet.HAND_R] += Vector2(170, 150) if _dance <= 0.0 else Vector2(sin(_t * 7.0) * 90.0, 60)
		_him.lean[Puppet.ELB_R] += Vector2(90, 60)
	_him.step(delta)
	_wish_t -= delta
	if _wish_t <= 0.0:
		love = maxf(0.0, love - 5.0)
		_new_wish()
	if _limp > 0.0:
		_limp -= delta
		if _limp <= 0.0:
			doll.mode = Puppet.SPRING
			doll.wake()
			speak("Ta-dá!")
	# respira, balança e dança: a pose se inclina a partir do pé de apoio
	var amp := 60.0 if _dance > 0.0 else 9.0
	var sway := sin(_t * (7.0 if _dance > 0.0 else 1.6)) * amp
	for i in doll.lean.size():
		var up := clampf((doll.rest[Puppet.FOOT_R].y - doll.rest[i].y) / 1250.0, 0.0, 1.0)
		doll.lean[i] = Vector2(sway * up * up, sin(_t * 2.4) * 5.0 * up)
	if _dance > 0.0:
		for i: int in [Puppet.HAND_L, Puppet.HAND_R, Puppet.FOOT_L]:
			doll.lean[i].y += sin(_t * 14.0 + i) * 46.0
	if _chew > 0.0:
		doll.lean[Puppet.TOP].y += sin(_t * 26.0) * 14.0
	super(delta)


func _process(delta: float) -> void:
	super(delta)
	_him_hop = move_toward(_him_hop, 0.0, delta * 2.6)
	var tall := _zoom * HIS_SIZE
	var close := smoothstep(0.0, 0.35, _hug)
	_him.scale = Vector2(tall, tall)
	_him.position = doll.position + Vector2(lerpf(-150.0, 120.0, close) + (sin(_t * 7.0) * 40.0 if _dance > 0.0 else 0.0), 1450.0) * _zoom - HIS_FOOT * tall - Vector2(0, absf(sin(_him_hop * PI)) * 50.0)


func bar() -> Array:
	return ["DENGO  nível %d" % Game.love, love / 100.0, Color("ff3f74")]


func on_top(c: Control) -> void:
	if _blush > 0.0 and not back_on:
		for x: float in [500.0, 672.0]:
			c.draw_circle(to_screen(doll.head() * Vector2(x, 285)), 24.0 * _zoom, Color(1.0, 0.35, 0.5, 0.4 * minf(1.0, _blush)))
	# pedido dela, no alto à direita da cabeça
	var text: String = ACTS[wish].asks
	var wide := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var a := area()
	var r := Rect2(a.end.x - wide - 44.0, a.position.y + 4.0, wide + 32.0, 50.0)
	c.draw_rect(r.grow(5), Color("08070a"))
	c.draw_rect(r, WHO)
	c.draw_rect(Rect2(r.position + Vector2(0, 45), Vector2(r.size.x * clampf(_wish_t / PATIENCE, 0.0, 1.0), 5)), Color("ff3f74"))
	c.draw_string(_font, r.position + Vector2(16, 33), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("171033"))

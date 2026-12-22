class_name Smash
extends Toy
## Bruxa caída: tapas ou taco até ela criar juízo, acordar e pedir desculpas. Pancada de desenho animado.

signal sorry ## acordou
signal finished ## terminou de pedir desculpas

const NEED := 30.0
const POWER := {"luva": 1.0, "taco": 3.0}
const REST := {"luva": 0.16, "taco": 0.42}
const SPOTS := [Puppet.TOP, Puppet.ELB_L, Puppet.HAND_L, Puppet.ELB_R, Puppet.HAND_R, Puppet.KNEE_L, Puppet.FOOT_L, Puppet.KNEE_R, Puppet.FOOT_R]
const WORDS := ["POF!", "TUM!", "PLAFT!", "BONC!", "TOIN!", "SMASH!"]
const GRUMBLES := ["Cinco minutinhos...", "Meu glitter...", "Quem apagou a lua?", "Isso é bullying felino.", "Já tô quase com remorso."]

var tool := "luva"
var sense := 0.0
var _cd := 0.0
var _combo := 0
var _combo_t := 0.0
var _awake := -1.0
var _hat: Texture2D = load("res://art/cenas/bruxa_chapeu.png")
var _hat_at := Vector2(200, 215)
var _hat_v := Vector2.ZERO
var _hat_turn := 0.0
var _up: Texture2D = load("res://art/bruxa/frente.png")
var _star: Texture2D = load("res://art/cenas/desmaio_estrela.png")


func _ready() -> void:
	doll = Puppet.witch()
	doll.shadow = true
	frame = Rect2(40, 30, 1070, 820)
	back = load("res://art/cenas/desmaio_fundo.jpg")
	tint = Color(0.75, 0.62, 1.05)
	super()


func pressed(at: Vector2) -> void:
	if _awake < 0.0:
		doll.grab = doll.nearest(at, SPOTS, 150.0)
		doll.grab_to = at


func tapped(at: Vector2) -> void:
	var i := doll.nearest(at, SPOTS, 230.0)
	if i >= 0:
		hit(i)


## Uma pancada na articulação i; -1 escolhe uma qualquer (botão, teclado ou controle).
func hit(i := -1, with := "") -> void:
	if with != "":
		tool = with
	if _cd > 0.0 or _awake >= 0.0 or closed:
		return
	if i < 0:
		i = SPOTS.pick_random()
	_cd = REST[tool]
	_combo = _combo + 1 if _combo_t > 0.0 else 1
	_combo_t = 0.9
	Sfx.play("swing", 1.4 if tool == "luva" else 0.8)
	var side := 1.0 if randf() < 0.5 else -1.0
	var force := power()
	swing(tool, to_screen(doll.pos[i]), Vector2(side * 120, -190), 130.0 if tool == "luva" else 300.0, side * 1.1, func() -> void: _land(i, side, force))


func _land(i: int, side: float, force: float) -> void:
	var power: float = POWER[tool]
	smack(i, Vector2(-side * (14.0 + power * 9.0), 10.0 + power * 5.0).rotated(randf_range(-0.6, 0.6)), force * (0.6 + power * 0.15), 150.0 if i == Puppet.TOP else 110.0)
	doll.kick_all(Vector2(-side, 0.4) * power * 1.6 * force, power * 1.4 * force)
	if randf() < 0.4:
		_hat_v = Vector2(randf_range(-500, 100), randf_range(-400, 400))
	_jolt += power * 3.0
	var at := to_screen(doll.pos[i])
	word(WORDS.pick_random() if _combo % 5 else "COMBO x%d" % _combo, at - Vector2(0, 40), [Color("ffe24d"), Color("ff8fb8"), Color("4de3dc")].pick_random())
	burst("estrelinha", at, 4 + int(power * 2.0 + force * 8.0), 34.0, Color("ffe24d"))
	Sfx.play("hit", (1.3 if tool == "luva" else 0.7) + 0.3 - force * 0.3)
	sense = minf(NEED, sense + power * (0.5 + force) + minf(_combo, 10) * 0.08)
	if sense >= NEED:
		_wake_up()
	elif randf() < 0.22:
		speak(GRUMBLES.pick_random())


func _wake_up() -> void:
	_awake = 0.0
	doll.grab = -1
	doll.visible = false
	burst("estrelinha", to_screen(doll.pos[Puppet.HIP]), 40, 50.0, Color("ff8fe0"))
	Sfx.play("win", 0.9)
	_jolt = 20.0
	sorry.emit()
	speak("TÁ BOM, TÁ BOM! DESCULPA!", 1.8)
	await get_tree().create_timer(2.3).timeout
	if is_inside_tree():
		speak("Eu só queria um humano de estimação...", 1.9)
	await get_tree().create_timer(2.4).timeout
	if is_inside_tree():
		finished.emit()


func _process(delta: float) -> void:
	super(delta)
	_cd -= delta
	_combo_t -= delta
	_hat_at = (_hat_at + _hat_v * delta).clamp(Vector2(60, 60), Vector2(1050, 780))
	_hat_turn += _hat_v.x * delta * 0.004
	_hat_v *= exp(-3.5 * delta)
	if _awake >= 0.0:
		_awake += delta


func _draw() -> void:
	super()
	if _awake < 0.0:
		draw_set_transform(to_screen(_hat_at), _hat_turn, Vector2(_zoom, _zoom))
		draw_texture(_hat, -_hat.get_size() / 2.0)
		draw_set_transform(Vector2.ZERO)
		return
	# de pé, curvada, com lágrimas de desenho
	var a := area()
	var tex := _up.get_size()
	var k := a.size.y * 0.9 / tex.y
	var bow := 0.16 * absf(sin(minf(_awake, 4.5) * 2.2))
	var foot := Vector2(a.get_center().x, a.end.y)
	draw_set_transform_matrix(Transform2D(bow, Vector2(k, k * (1.0 + 0.2 * exp(-_awake * 6.0))), 0.0, foot))
	draw_texture(_up, Vector2(-tex.x / 2.0, -tex.y + 8.0))
	draw_set_transform(Vector2.ZERO)


func on_top(c: Control) -> void:
	if _awake < 0.0:
		for i in 4:
			var a := _t * 2.4 + i * TAU / 4.0
			var at := to_screen(doll.head() * (Vector2(415, 105) + Vector2(cos(a) * 130.0, sin(a) * 30.0)))
			c.draw_set_transform(at, _t * 2.0 + i, Vector2(_zoom, _zoom))
			c.draw_texture_rect(_star, Rect2(-30, -30, 60, 60), false)
		c.draw_set_transform(Vector2.ZERO)
		return
	var r := area()
	for i in 6: # choro em jato
		var k := fposmod(_awake * 1.6 + i / 6.0, 1.0)
		var way := 1.0 if i % 2 else -1.0
		c.draw_circle(Vector2(r.get_center().x + way * (18.0 + 110.0 * k), r.position.y + r.size.y * (0.27 + 0.5 * k * k) - 40.0 * k), 8.0 * (1.0 - k * 0.5), Color("8ff3ff"))


func shows_power() -> bool:
	return _awake < 0.0


func bar() -> Array:
	return ["JUÍZO", sense / NEED, Color("c56bff")]

class_name Player
extends CharacterBody2D
## Heroína: corrida, pulo, dash com invencibilidade, bolsada em quatro direções,
## quique ao acertar para baixo e café para recuperar vida.

signal changed
signal died(cause: String)

# --- Ajuste de sensação: mexa aqui ---
const SPEED := 335.0
const WALK := 145.0 ## alavanca de leve ou Q
const WALK_TILT := 0.6
const LOOK_DELAY := 0.3 ## segurar para cima até a câmera subir
const LAND_TIME := 0.25
const HARD_FALL := 650.0
const ACCEL := 3000.0
const AIR_ACCEL := 2300.0
const FRICTION := 3600.0
const JUMP := 1010.0
const GRAVITY_UP := 2500.0
const GRAVITY_DOWN := 3000.0
const MAX_FALL := 960.0
const COYOTE := 0.1
const BUFFER := 0.13
const DASH_SPEED := 860.0
const DASH_TIME := 0.19
const DASH_COOLDOWN := 0.42
const ATTACK_COOLDOWN := 0.32
const ATTACK_ACTIVE := 0.13
const DASH_HIT := 0.2 ## golpe dourado: bolsada durante o dash
const DASH_HIT_POWER := 2
const DASH_GRACE := 0.4 ## proteção depois de acertar o golpe dourado, para sair de cima do inimigo
const SLIDE := 1300.0 ## atrito ao entrar no espacate correndo
const SLOPE_SLIDE := 1500.0 ## espacate ladeira abaixo ganha velocidade
const MAX_SLIDE := 640.0
const WAX_GRIP := 0.16 ## piso encerado: quase não freia
const WAX_SPEED := 1.25
const CRAWL := 125.0 ## rastejando
const STAND := Vector2(38, 112)
const LOW := Vector2(38, 84) ## agachada: cabe nos túneis
const NOD := 1.6 ## da cama ao sonho
const LIMP := Vector2(38, 40) ## boneca de pano
const RAG_MAX := 760.0
const HUG_TIME := 0.95
const HUG_HEAL := 2
const WEAK_HP := 2 ## daqui para baixo, expressão de dor
const POGO := 820.0
const HEAL_TIME := 0.55
const INVULNERABLE := 1.2
const MAX_HP := 5 ## vermelhos; os dourados somam por cima
const MAX_COFFEE := 9 ## 3 acertos enchem um copo; 1 copo recupera 1 coração
const CUP := 3

var hp := max_hp()
var coffee := 0
var facing := 1.0
var locked := false ## diálogo ou cena
var dead := false
var level: Level
var crouching := false
var crawling := false
var sleeping := false
var looking := 0.0 ## tempo olhando para cima
var look := Vector2.ZERO ## olhando ao redor: -1 a 1 em cada eixo
var rag: Ragdoll
var hands: Hands
var god := false ## só para os testes
var benched := false ## em casa, enquanto se joga com o namorado

var _coyote := 0.0
var _buffer := 0.0
var _dash := 0.0
var _dash_cd := 0.0
var _can_dash := true
var _attack := 0.0
var _attack_cd := 0.0
var _attack_buffer := 0.0
var _dir := Vector2.RIGHT
var _hit_ids := {}
var _heal := 0.0
var _hurt := 0.0
var _inv := 0.0
var _drop := 0.0
var _dash_hit := 0.0
var _grace := 0.0
var _pushing := 0.0 ## empurrando caixote
var _box := RectangleShape2D.new()
var _shape := CollisionShape2D.new()
var _low := false ## teto baixo: não dá para levantar
var _hug := 0.0
var _hug_low := false ## abraço ajoelhada: agachada ou em túnel
var _kitten: Kitten
var _rag_t := 0.0 ## tombo automático: tempo até levantar
var _rag_auto := false
var _bed: Node2D
var _sleep_t := 0.0
var _sprung := false ## quique da ovelha: soltar o pulo não o encurta
var _shot := 0.0 ## voando do canhão: ainda sem controle
var _land := 0.0
var _fall_speed := 0.0
var _safe := Vector2.ZERO
var _safe_t := 0.0
var _was_floor := true
var _ghost_t := 0.0
var _ghosts: Array[Sprite2D] = []
var _sprite: AnimatedSprite2D
var _jig: Jiggle
var _squat := false ## estava agachada no passo anterior
var _creep := 0.0
var _slash: AnimatedSprite2D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | Prop.CRATE_LAYER # 1: sólido, 2: plataformas atravessáveis, 8: caixotes
	floor_snap_length = 8.0
	z_index = 5
	_shape.shape = _box
	add_child(_shape)
	_fit(STAND)
	_sprite = Sprites.make("heroina", "idle", Vector2(210, 384))
	add_child(_sprite)
	_jig = Jiggle.wrap(_sprite)
	_slash = Sprites.make("fx", "slash", Vector2(120, 130), 0.72)
	_slash.visible = false
	_slash.animation_finished.connect(func() -> void: _slash.visible = false)
	add_child(_slash)
	for i in 4: # rastro do dash: quatro cópias reaproveitadas
		var g := Sprite2D.new()
		g.centered = false
		g.offset = _sprite.offset
		g.scale = _sprite.scale
		g.top_level = true
		g.z_index = 4
		g.modulate.a = 0.0
		g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(g)
		_ghosts.append(g)
	hands = Hands.new()
	hands.level = level
	hands.player = self
	add_child(hands)
	rag = Ragdoll.new()
	rag.level = level
	rag.player = self
	add_child(rag)
	_safe = global_position


static func max_hp() -> int:
	return MAX_HP + Game.gold()


func _fit(size: Vector2) -> void:
	if _box.size != size:
		_box.size = size
		_shape.position.y = -size.y / 2.0


## Há teto entre a altura agachada e a altura em pé?
func _ceiling() -> bool:
	return level.is_solid(global_position + Vector2(-18, -110)) or level.is_solid(global_position + Vector2(18, -110))


func hurtbox() -> Rect2:
	if sleeping:
		return Rect2(global_position + Vector2(-46, -46), Vector2(92, 42))
	if rag.active:
		return Rect2(global_position + Vector2(-30, -46), Vector2(60, 44))
	if crawling or (_low and not crouching):
		return Rect2(global_position + Vector2(-30, -80), Vector2(60, 76))
	if crouching:
		return Rect2(global_position + Vector2(-26, -54), Vector2(52, 50))
	return Rect2(global_position + Vector2(-17, -104), Vector2(34, 98))


func center() -> Vector2:
	return global_position + Vector2(0, -60)


func is_dashing() -> bool:
	return _dash > 0.0


func _physics_process(delta: float) -> void:
	if dead:
		look = Vector2.ZERO
		hands.stop()
		# boneca de pano: rola, quica e para
		velocity.x = move_toward(velocity.x, 0, (520.0 if is_on_floor() else 60.0) * delta)
		velocity.y = minf(velocity.y + GRAVITY_UP * 0.8 * (Level.DREAM_AIR if level.dream else 1.0) * delta, MAX_FALL)
		var was := velocity
		move_and_slide()
		if is_on_wall() and absf(was.x) > 120.0:
			velocity.x = was.x * -0.5
		if is_on_floor() and was.y > 260.0:
			velocity.y = was.y * -0.45
			rag.kick(Vector2(was.x, velocity.y))
			Sfx.play("land", 0.9)
		return
	_tick(delta)
	_look_around()
	if not locked and not benched and _hug <= 0.0 and Input.is_action_just_pressed("ragdoll"):
		if rag.active:
			_stand_up()
		else:
			go_limp()
	if rag.active:
		_rag_move(delta)
		return
	if sleeping:
		_doze(delta)
		return
	if not locked and not benched and _hurt <= 0.0 and _hug <= 0.0 and _dash <= 0.0 and is_on_floor() and Input.is_action_just_pressed("sleep"):
		_lie_down()
		return
	_low = _ceiling()
	var free := not locked and not benched and _hurt <= 0.0 and _hug <= 0.0
	var axis := Vector2(Input.get_axis("left", "right"), Input.get_axis("up", "down")) if free else Vector2.ZERO
	if free:
		_read_actions(axis)
	else:
		_heal = 0.0
	# baixo + lado rasteja; debaixo de teto baixo ela continua agachada mesmo sem apertar
	crouching = is_on_floor() and _dash <= 0.0 and (_low or (axis.y > 0.5 and axis.y >= absf(axis.x) * 0.7 and _attack_cd <= 0.0 and _heal <= 0.0 and _hug <= 0.0))
	crawling = crouching and absf(axis.x) > 0.25
	_fit(LOW if crouching or _low or _hug > 0.0 and _hug_low else STAND)
	_bounce_low(delta)
	if _dash > 0.0:
		velocity = Vector2(facing * DASH_SPEED, 0)
		_trail(delta)
	else:
		_move(axis.x, delta)
	if _attack > 0.0:
		_strike()
	_fall_speed = velocity.y
	move_and_slide()
	_after_move(delta)
	var still := is_on_floor() and absf(axis.x) <= 0.25 and _dash <= 0.0 and _attack_cd <= 0.0 and _heal <= 0.0
	looking = looking + delta if still and axis.y < -0.5 else 0.0
	if not still:
		_land = 0.0 # qualquer ação cancela o agachamento do pouso
	hands.tick(delta, free and not crouching and not _low, _hands_shown())
	if hands.active and absf(axis.x) <= 0.25 and absf(hands.aim().x - global_position.x) > 12.0 and _attack <= 0.0 and _dash <= 0.0:
		facing = signf(hands.aim().x - global_position.x)
	_animate(axis.x)


## Agachar, levantar e rastejar dão um tranco no corpo todo, que fica balançando até assentar.
func _bounce_low(delta: float) -> void:
	var down := crouching or _low
	if down != _squat:
		_squat = down
		_jig.bump(Vector2(-facing * 500.0, 2600.0 if down else -2200.0))
	_jig.loose = down
	if crawling:
		_creep += delta * absf(velocity.x) / CRAWL
		if _creep > 0.36: # a cada braçada
			_creep = 0.0
			_jig.bump(Vector2(facing * 420.0, 900.0))


## Dorme em qualquer chão. Na cama, depois de um instante, começa o sonho.
func _lie_down() -> void:
	sleeping = true
	_sleep_t = 0.0
	_heal = 0.0
	_attack = 0.0
	_buffer = 0.0
	_attack_buffer = 0.0
	_slash.visible = false
	crouching = false
	crawling = false
	velocity = Vector2.ZERO
	hands.stop()
	_fit(LOW)
	_bed = level.bed_near(global_position)
	if _bed != null:
		global_position.x = _bed.global_position.x
		facing = -1.0 # cabeça no travesseiro
		reset_physics_interpolation()
	_sprite.speed_scale = 1.0
	_sprite.flip_h = facing < 0
	_sprite.play("sleep")
	Sfx.play("land", 0.7)


func wake() -> void:
	if not sleeping:
		return
	sleeping = false
	_bed = null
	_sprite.position = Vector2.ZERO


func _doze(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
	velocity.y = minf(velocity.y + GRAVITY_DOWN * delta, MAX_FALL)
	move_and_slide()
	_after_move(delta)
	_sprite.position = Vector2(4, -31) if _bed != null else Vector2(0, _sprite.position.y)
	var before := _sleep_t
	_sleep_t += delta
	if _bed != null and before < NOD and _sleep_t >= NOD:
		locked = true
		level.fell_asleep.emit()
	if locked:
		if _bed == null:
			wake()
		return
	for a: String in ["left", "right", "up", "jump", "attack", "dash", "heal", "sleep", "ragdoll", "hand_l", "hand_r"]:
		if _sleep_t > 0.25 and Input.is_action_just_pressed(a):
			wake()
			return


## Impulso da ovelha.
func spring(speed: float) -> void:
	velocity.y = -speed
	_sprung = true
	_can_dash = true
	_coyote = 0.0
	if rag.active:
		rag.kick(velocity)


## Disparo do canhão.
func launch(v: Vector2) -> void:
	spring(-v.y)
	velocity.x = v.x
	facing = signf(v.x)
	_shot = 1.0
	_ghost_t = 0.0


func _hands_shown() -> bool:
	return _dash <= 0.0 and _dash_hit <= 0.0 and _attack_cd <= ATTACK_COOLDOWN - 0.24 and _heal <= 0.0


## Segurar V (ou o analógico direito) desloca a câmera na direção do mouse.
func _look_around() -> void:
	look = Vector2.ZERO
	if locked:
		return
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if Input.is_action_pressed("look"):
		var view := get_viewport_rect().size
		look = (get_viewport().get_mouse_position() / view * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	elif stick.length() > 0.3:
		look = stick.limit_length()
	if absf(look.x) > 0.2 and absf(velocity.x) < 20.0 and not rag.active:
		facing = signf(look.x)


## Vira boneca de pano. time > 0: tombo que passa sozinho.
func go_limp(time := 0.0) -> void:
	if rag.active or dead:
		return
	hands.stop()
	_rag_auto = time > 0.0
	_rag_t = time
	_dash = 0.0
	_attack = 0.0
	_heal = 0.0
	_slash.visible = false
	crouching = false
	crawling = false
	_fit(LIMP)
	if not _rag_auto:
		velocity += Vector2(facing * 90.0, -240.0 if is_on_floor() else 0.0)
	_sprite.visible = false
	rag.start(velocity)


func _stand_up() -> void:
	rag.stop()
	_sprite.visible = true
	_buffer = 0.0
	level.effect("poof", global_position - Vector2(0, 20))


func _rag_move(delta: float) -> void:
	if _rag_auto:
		_rag_t -= delta
	if locked or (_rag_auto and _rag_t <= 0.0 and is_on_floor()):
		_stand_up()
		return
	velocity.y = minf(velocity.y + GRAVITY_UP * 0.8 * delta, MAX_FALL)
	var x := Input.get_axis("left", "right")
	if is_on_floor():
		var slope := get_floor_normal().x
		velocity.x += slope * SLOPE_SLIDE * 1.4 * delta
		if absf(slope) < 0.1 or velocity.x * slope < 0.0:
			velocity.x = move_toward(velocity.x, 0.0, 620.0 * delta)
		if Input.is_action_just_pressed("jump") and not _low_limp(): # pulo de peixe fora d'água
			velocity = Vector2(velocity.x + x * 160.0, -560.0)
			rag.kick(velocity)
			Sfx.play("jump", 0.8)
	if absf(x) > 0.25 and velocity.x * x < 210.0:
		velocity.x += x * 1100.0 * delta
	velocity.x = clampf(velocity.x, -RAG_MAX, RAG_MAX)
	var was := velocity
	move_and_slide()
	if is_on_wall() and absf(was.x) > 160.0:
		velocity.x = was.x * -0.5
		rag.kick(Vector2(velocity.x, -200.0))
		Sfx.play("land", 1.2)
	if is_on_floor() and was.y > 420.0:
		velocity.y = was.y * -0.38
		rag.kick(Vector2(was.x, velocity.y))
	rag.modulate.a = _sprite.modulate.a
	_run_over(was)
	_after_move(delta)


func _low_limp() -> bool:
	return level.is_solid(global_position + Vector2(0, -90))


## Rolando depressa, a boneca de pano atropela os inimigos.
func _run_over(v: Vector2) -> void:
	if v.length() < 380.0 or _grace > 0.0:
		return
	for t in level.targets:
		var e := t as Enemy
		if e != null and e.alive and not e.limp and e.hit_rect().intersects(hurtbox().grow(12)):
			_grace = DASH_GRACE
			level.effect("hit", e.hit_rect().get_center())
			Sfx.play("hit")
			level.shake(6.0)
			velocity = Vector2(v.x * -0.35, -330.0)
			rag.kick(velocity)
			e.take_hit(Vector2(signf(v.x + 0.01), 0), 1)
			return


func _tick(delta: float) -> void:
	_coyote = COYOTE if is_on_floor() else _coyote - delta
	_buffer -= delta
	_dash_cd -= delta
	_attack -= delta
	_attack_cd -= delta
	_attack_buffer -= delta
	_hurt -= delta
	_inv -= delta
	_land -= delta
	_pushing -= delta
	if _hug > 0.0:
		_hug -= delta
		if _hug <= 0.0:
			_end_hug(true)
	_dash_hit -= delta
	_grace -= delta
	if is_on_floor():
		_can_dash = true
	if _dash > 0.0:
		_dash -= delta
		if _dash <= 0.0:
			velocity.x = facing * SPEED
	if _drop > 0.0:
		_drop -= delta
		if _drop <= 0.0:
			set_collision_mask_value(2, true)
	for g in _ghosts:
		g.modulate.a = maxf(0.0, g.modulate.a - delta * 3.2)
	# pisca enquanto está invencível
	_sprite.modulate.a = 0.45 if _inv > 0.0 and fmod(_inv, 0.16) > 0.08 else 1.0


func _read_actions(axis: Vector2) -> void:
	if _low: # no túnel só dá para rastejar
		_buffer = 0.0
		_attack_buffer = 0.0
		return
	if Input.is_action_just_pressed("jump"):
		_buffer = BUFFER
	if Input.is_action_just_pressed("attack"):
		_attack_buffer = BUFFER
	if Input.is_action_just_pressed("dash") and _dash_cd <= 0.0 and _can_dash:
		if absf(axis.x) > 0.3:
			facing = signf(axis.x)
		_dash = DASH_TIME
		_dash_cd = DASH_TIME + DASH_COOLDOWN
		_can_dash = false
		_heal = 0.0
		_attack = 0.0
		_ghost_t = 0.0
		Sfx.play("dash")
		if is_on_floor():
			level.dust.puff(global_position, 5, -facing)
	if _attack_buffer > 0.0 and _dash > 0.0 and _dash_hit <= 0.0:
		_start_dash_attack()
	if _attack_buffer > 0.0 and _attack_cd <= 0.0 and _dash <= 0.0:
		_start_attack(axis)
	if _buffer > 0.0 and _dash <= 0.0:
		if axis.y > 0.5 and is_on_floor() and level.on_platform(global_position):
			_drop = 0.22
			set_collision_mask_value(2, false)
			position.y += 2
			_buffer = 0.0
		elif _coyote > 0.0:
			velocity.y = -JUMP
			_buffer = 0.0
			_coyote = 0.0
			_heal = 0.0
			Sfx.play("jump")
	if Input.is_action_just_released("jump") and not _sprung and velocity.y < -JUMP * 0.4 and _coyote <= 0.0:
		velocity.y *= 0.45 # soltar cedo dá um pulo baixo
	if Input.is_action_just_pressed("heal") and is_on_floor() and _attack <= 0.0 and _dash <= 0.0:
		var k := level.kitten_near(global_position)
		if k != null:
			_start_hug(k)
			return
	if Input.is_action_just_pressed("heal") and _heal <= 0.0 and is_on_floor() and coffee >= CUP and hp < max_hp() and _attack <= 0.0:
		_heal = HEAL_TIME


func _move(x: float, delta: float) -> void:
	var wax := is_on_floor() and level.waxed(global_position)
	var grip := WAX_GRIP if wax else 1.0
	if wax and absf(velocity.x) > 200.0 and randf() < 0.25:
		level.dust.puff(global_position, 1, -signf(velocity.x))
	if _heal > 0.0:
		x = 0.0
		_heal -= delta
		if _heal <= 0.0:
			coffee -= CUP
			hp = mini(hp + 1, max_hp())
			Sfx.play("heal")
			changed.emit()
	if _shot > 0.0: # voa em arco; o controle volta perto do pouso
		_shot -= delta
		_trail(delta)
		if (is_on_floor() and velocity.y >= 0.0) or is_on_wall():
			_shot = 0.0
	elif absf(x) > 0.25:
		var top := WALK if absf(x) < WALK_TILT or Input.is_action_pressed("walk") else SPEED
		if not is_on_floor():
			top = SPEED # no ar, sempre controle total
		if is_on_floor(): # subida pesa, descida embala
			top *= 1.0 + get_floor_normal().x * signf(x) * 0.35
		if wax:
			top *= WAX_SPEED
		x = signf(x)
		if _attack <= 0.0:
			facing = x
		if crawling:
			top = CRAWL
		var sliding := crawling and velocity.x * x > CRAWL # entra deslizando e depois rasteja
		velocity.x = move_toward(velocity.x, x * top, (SLIDE if sliding else ACCEL * grip if is_on_floor() else AIR_ACCEL) * delta)
	elif _hurt <= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, ((SLIDE if crouching else FRICTION) * grip if is_on_floor() else AIR_ACCEL) * delta)
	if crouching and not crawling and absf(get_floor_normal().x) > 0.1:
		velocity.x = clampf(velocity.x + get_floor_normal().x * (SLOPE_SLIDE + SLIDE / absf(get_floor_normal().x)) * delta, -MAX_SLIDE, MAX_SLIDE)
	if velocity.y >= 0.0:
		_sprung = false
	velocity.y = minf(velocity.y + (GRAVITY_UP if velocity.y < 0.0 else GRAVITY_DOWN) * (Level.DREAM_AIR if level.dream else 1.0) * delta, MAX_FALL)


func _start_hug(k: Kitten) -> void:
	_kitten = k
	_hug = HUG_TIME
	_heal = 0.0
	velocity.x = 0.0
	k.held(true)
	_sprite.stop()
	_hug_low = crouching or _low
	if _hug_low:
		_jig.bump(Vector2(0, 1500))
	_sprite.play("hug_low" if _hug_low else "hug")
	Sfx.play("lamp", 1.4)


## Interrompido por um golpe, o abraço não cura e o gatinho continua disponível.
func _end_hug(done: bool) -> void:
	_hug = 0.0
	var k := _kitten
	_kitten = null
	if not is_instance_valid(k):
		return
	k.held(false)
	if done and hp < max_hp():
		hp = mini(hp + HUG_HEAL, max_hp())
		k.used = true
		changed.emit()
	if done:
		k.love()
		Sfx.play("heal")


func _start_attack(axis: Vector2) -> void:
	_attack = ATTACK_ACTIVE
	_attack_cd = ATTACK_COOLDOWN
	_attack_buffer = 0.0
	_heal = 0.0
	_hit_ids.clear()
	var anim := "attack"
	_dir = Vector2(facing, 0)
	if axis.y < -0.5:
		_dir = Vector2.UP
		anim = "attack_up"
	elif axis.y > 0.5 and not is_on_floor():
		_dir = Vector2.DOWN
		anim = "attack_down"
	_sprite.stop()
	_sprite.play(_mood(anim))
	_slash.position = Vector2(0, -72) + _dir * Vector2(38, 34)
	_slash.rotation = _dir.angle() if _dir.x == 0.0 else 0.0
	_slash.scale = Vector2(0.72 * (facing if _dir.x != 0.0 else 1.0), 0.72)
	_slash.visible = true
	_slash.reset_physics_interpolation()
	_slash.stop()
	_slash.play("slash")
	Sfx.play("swing")


## Golpe dourado: atravessa o inimigo com o dobro do dano.
func _start_dash_attack() -> void:
	_dash = DASH_HIT
	_dash_hit = DASH_HIT + 0.08
	_dash_cd = DASH_HIT + DASH_COOLDOWN
	_attack = DASH_HIT
	_attack_cd = DASH_HIT + ATTACK_COOLDOWN
	_attack_buffer = 0.0
	_dir = Vector2(facing, 0)
	_hit_ids.clear()
	_sprite.stop()
	_sprite.play("dash_attack")
	Sfx.play("swing", 0.7)
	Sfx.play("throw", 1.6)


func attack_rect() -> Rect2:
	var c := center()
	if _dash_hit > 0.0:
		return Rect2(c + Vector2(-25 if facing > 0 else -110, -70), Vector2(135, 126))
	if _dir.x != 0.0:
		return Rect2(c + Vector2(-10 if facing > 0 else -108, -56), Vector2(118, 104))
	if _dir.y < 0.0:
		return Rect2(c + Vector2(-54, -134), Vector2(108, 110))
	return Rect2(c + Vector2(-50, 10), Vector2(100, 118))


func _strike() -> void:
	var area := attack_rect()
	var bounced := false
	for t: Node2D in level.targets:
		if not is_instance_valid(t) or _hit_ids.has(t.get_instance_id()) or not area.intersects(t.call("hit_rect")):
			continue
		_hit_ids[t.get_instance_id()] = true
		t.call("take_hit", _dir, DASH_HIT_POWER if _dash_hit > 0.0 else 1)
		if _dash_hit > 0.0:
			_grace = _dash + DASH_GRACE
		bounced = true
		if t is Enemy or t is Projectile: # bater em caixote não rende café
			coffee = mini(coffee + 1, MAX_COFFEE)
			changed.emit()
		level.effect("hit", area.get_center().lerp((t.call("hit_rect") as Rect2).get_center(), 0.6))
		Sfx.play("hit")
		level.hit_stop(0.05)
		if _dir.x != 0.0 and _dash_hit <= 0.0:
			velocity.x = -facing * 170.0
	if _dir.y > 0.0 and not is_on_floor() and (bounced or level.spikes_in(area)):
		if not bounced:
			Sfx.play("hit", 1.4)
			level.effect("hit", global_position)
		velocity.y = -POGO
		_can_dash = true
		_attack = 0.0


## Peso e força dela sobre os objetos soltos.
func _push_props() -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var p := hit.get_collider() as Prop
		if p == null:
			continue
		var n := hit.get_normal()
		if absf(n.x) > 0.7 and is_on_floor():
			p.push(-n.x)
			velocity.x = -n.x * Prop.PUSH
			_pushing = 0.1
		elif n.y < -0.7 and _fall_speed > 300.0:
			p.apply_central_impulse(Vector2(0, _fall_speed * 0.6))


func _after_move(delta: float) -> void:
	_push_props()
	# em ladeira a caixa de colisão toca só pela quina: encosta e inclina o desenho
	var slope := get_floor_normal().x if is_on_floor() else 0.0
	_sprite.position.y = lerpf(_sprite.position.y, absf(slope) * 21.0, 0.35)
	_sprite.rotation = lerp_angle(_sprite.rotation, asin(slope) * (1.0 if crouching else 0.35), 0.25)
	if is_on_floor() and not _was_floor:
		Sfx.play("land")
		if _fall_speed > 260.0:
			level.dust.puff(global_position, 3 if _fall_speed < HARD_FALL else 8)
		var base := get_last_slide_collision()
		if base != null and base.get_collider() is Gondola:
			(base.get_collider() as Gondola).weigh(_fall_speed)
		if _fall_speed > HARD_FALL:
			_land = LAND_TIME
	_was_floor = is_on_floor()
	_safe_t -= delta
	if is_on_floor() and _safe_t <= 0.0:
		_safe_t = 0.15
		if level.is_safe(global_position):
			_safe = global_position
	if level.spikes_in(Rect2(global_position + Vector2(-13, -30), Vector2(26, 30))) and _dash <= 0.0:
		_fall_back("espinho")
	elif global_position.y > level.bottom + 90:
		_fall_back("queda")


## Espinho e buraco tiram vida e devolvem ao último chão seguro.
func _fall_back(cause: String) -> void:
	if not _damage(cause, true):
		return
	if not dead:
		velocity = Vector2.ZERO
		_dash = 0.0
		locked = true
		await level.blink()
		if not is_inside_tree():
			return
		global_position = _safe
		velocity = Vector2.ZERO
		reset_physics_interpolation()
		level.snap_camera()
		locked = false


## Dano de inimigos. Dash atravessa ileso.
## momentum: velocidade de quem bateu; parte dela passa para a heroína.
func hurt(from: Vector2, cause: String, momentum := Vector2.ZERO) -> void:
	if locked or _dash > 0.0 or _inv > 0.0 or _grace > 0.0 or dead:
		return
	if _damage(cause, false):
		_hurt = 0.22
		velocity = Vector2(signf(global_position.x - from.x + 0.01) * 420.0, -430.0)
		if momentum != Vector2.ZERO:
			velocity.x = signf(momentum.x + 0.01) * clampf(absf(momentum.x) * 0.9, 260.0, 720.0)
			if cause in ["pedra", "piano", "carro"] and not _low:
				go_limp(0.55) # atropelada
		if rag.active:
			rag.kick(velocity)
		level.hit_stop(0.09)


## Empurrão de brincadeira em casa: joga longe, mas não tira vida.
func shove(way: float, heavy: bool) -> bool:
	if locked or _dash > 0.0 or _inv > 0.0 or _grace > 0.0 or dead:
		return false
	wake()
	if _hug > 0.0:
		_end_hug(false)
	_inv = INVULNERABLE
	_hurt = 0.22
	velocity = Vector2(way * 380.0, -380.0)
	if heavy:
		go_limp(0.6)
	if rag.active:
		rag.kick(velocity)
	Sfx.play("hurt")
	level.effect("hit", center())
	level.shake(5.0)
	return true


func _damage(cause: String, force: bool) -> bool:
	if dead or locked or (_inv > 0.0 and not force):
		return false
	_inv = INVULNERABLE
	_heal = 0.0
	wake()
	if _hug > 0.0:
		_end_hug(false)
	_attack = 0.0
	_dash_hit = 0.0
	_slash.visible = false
	if not god:
		hp -= 1
	Sfx.play("hurt")
	level.shake(9.0)
	changed.emit()
	if hp <= 0:
		velocity = Vector2(-facing * 260.0, -640.0)
		go_limp(9.0)
		dead = true
		_sprite.modulate.a = 1.0
		rag.modulate.a = 1.0
		died.emit(cause)
	return true


func give_coffee(amount: int) -> void:
	coffee = mini(coffee + amount, MAX_COFFEE)
	changed.emit()


func _trail(delta: float) -> void:
	_ghost_t -= delta
	if _ghost_t > 0.0:
		return
	_ghost_t = 0.045
	var g: Sprite2D = _ghosts.pop_front()
	_ghosts.append(g)
	g.texture = _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	g.flip_h = facing < 0
	g.global_position = global_position
	g.modulate = Color(1.0, 0.8, 0.2, 0.4) if _dash_hit > 0.0 else Color(1.0, 0.45, 0.75, 0.55)


## Com pouca vida, usa a versão com expressão de dor, se existir.
func _mood(anim: String) -> String:
	return anim + "_dor" if hp <= WEAK_HP and _sprite.sprite_frames.has_animation(anim + "_dor") else anim


func _animate(x: float) -> void:
	_sprite.flip_h = facing < 0
	var anim := "idle"
	if dead:
		return
	_sprite.speed_scale = 1.0
	if _hug > 0.0 or _dash_hit > 0.0:
		return
	if crawling or _low:
		anim = "crawl"
		if not crawling:
			_sprite.speed_scale = 0.0 # parada no túnel
	elif _dash > 0.0:
		anim = "dash"
	elif _hurt > 0.0:
		anim = "hurt"
	elif _attack_cd > ATTACK_COOLDOWN - 0.24:
		return # deixa o golpe terminar
	elif crouching:
		anim = "crouch"
	elif _heal > 0.0:
		anim = "heal"
	elif not is_on_floor():
		anim = "jump" if velocity.y < 120.0 else "fall"
	elif absf(x) > 0.25 and absf(velocity.x) > 20.0:
		anim = "walk" if _pushing > 0.0 or absf(velocity.x) <= WALK + 5.0 and (absf(x) < WALK_TILT or Input.is_action_pressed("walk")) else "run"
	elif _land > 0.0:
		anim = "land"
	elif looking > 0.0:
		anim = "look_up"
	if hands.active and _hands_shown() and _hurt <= 0.0 and not crouching and not _low:
		# corpo sem os braços: quem desenha as mãos é Hands
		anim = {"walk": "m_walk", "run": "m_run", "jump": "m_jump", "fall": "m_fall"}.get(anim, "m_idle")
	elif anim == "idle" and look.y < -0.35:
		anim = "look_up"
	# o passo acompanha a velocidade de verdade: nada de pernas correndo no lugar
	if anim in ["walk", "m_walk"]:
		_sprite.speed_scale = clampf(absf(velocity.x) / WALK, 0.4, 1.2)
	elif anim in ["run", "m_run"]:
		_sprite.speed_scale = clampf(absf(velocity.x) / SPEED, 0.45, 1.15)
	anim = _mood(anim)
	if _sprite.animation != anim:
		_sprite.play(anim)

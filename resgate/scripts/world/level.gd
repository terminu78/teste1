class_name Level
extends Node2D
## Lê data/fase_XX.txt e monta a fase. Legenda dos caracteres no README.

signal boss_started(boss: Boss)
signal boss_defeated
signal reached_boyfriend
signal checkpoint_lit
signal fell_asleep ## dormiu na cama
signal dream_won
signal life_found
signal soda_found(index: int)
signal portal_entered
signal smash_wanted(who: Fallen)

const T := 64
const VIEW := Vector2(1280, 720)
const TILES := {"": preload("res://art/blocos.png"), "sonho": preload("res://art/blocos_sonho.png"), "parque": preload("res://art/blocos_parque.png"), "lixao": preload("res://art/blocos_lixao.png"), "casa": preload("res://art/blocos_casa.png"), "shopping": preload("res://art/blocos_shopping.png")}
const SODA := "dmqu?" ## caracteres dos refrigerantes, na ordem de Game.SODAS
const DREAM_AIR := 0.55 ## gravidade no sonho
const CHUNK := 16
const LINTEL := 20.0 ## viga do teto dos túneis: sobram 108 px de vão

var player: Player
var targets: Array[Node2D] = [] ## tudo que a bolsa acerta
var allies: Array[Ally] = [] ## gatinhos de armadura
var arena: Arena ## só na fase de ondas
var props: Array[Prop] = [] ## objetos com física
var kittens: Array[Kitten] = []
var ramps: Array[Ramp] = []
var bottom := 0.0
var width := 0
var height := 0
var checkpoints: Array[Vector2] = []
var boss: Boss
var boyfriend: AnimatedSprite2D
var theme := "" ## definir antes de build(): "", sonho, parque, lixao (arena) ou casa
var dream: bool:
	get: return theme == "sonho"
var home: Home ## só na casa
var focus: Node2D ## a câmera segue isto em vez dela (o namorado, em casa)
var beds: Array[Node2D] = []
var sheep_count := 0
var camera := Camera2D.new()
var dust := Dust.new()

var _rows: PackedStringArray = []
var _lamps: Array[Sprite2D] = []
var _coffees: Array[Sprite2D] = []
var _pool: Array[Projectile] = []
var _effects: Array[AnimatedSprite2D] = []
var _gates: Array[Node2D] = []
var _gate_x := 0.0
var _shake := 0.0
var _fight := false
var _met := false
var _balloons: Array[Sprite2D] = []
var _sodas := {} ## índice do sabor: desenho
var _prize: Sprite2D
var _bed_tips: Array[Label] = []
var _fade: ColorRect
var _stopping := false
var _view := VIEW


func build(text: String) -> void:
	_rows = text.replace("\r", "").rstrip("\n").split("\n")
	height = _rows.size()
	for r in _rows:
		width = maxi(width, r.length())
	bottom = height * T
	_build_solids()
	for c in range(0, width, CHUNK):
		var chunk := LevelChunk.new()
		chunk.setup(self, c, mini(c + CHUNK, width))
		add_child(chunk)
	for y in height:
		for x in width:
			if cell(x, y) in ["R", "J"]:
				var ramp := Ramp.new()
				if theme == "shopping":
					ramp.flow = 1.0 if cell(x, y) == "J" else -1.0
				ramp.position = Vector2(x * T, (y + 1) * T)
				add_child(ramp)
				ramps.append(ramp)
	for i in 14:
		var p := Projectile.new()
		p.level = self
		add_child(p)
		_pool.append(p)
	for i in 10:
		var fx := Sprites.make("fx", "poof", Vector2(80, 80), 0.8)
		fx.visible = false
		fx.z_index = 8
		fx.animation_finished.connect(fx.hide)
		add_child(fx)
		_effects.append(fx)
	var start := Vector2.ZERO
	for y in height:
		for x in width:
			var foot := Vector2((x + 0.5) * T, (y + 1) * T)
			match cell(x, y):
				"P": start = foot
				"r": _enemy(Rat.new(), foot)
				"p": _enemy(Pigeon.new(), foot - Vector2(0, 32))
				"l": _enemy(Trashcan.new(), foot)
				"C": _checkpoint(foot)
				"c": _coffee(foot)
				"S": _place(Vent.new(), foot)
				"X": _place(FallingSign.new(), Vector2(x * T, y * T))
				"G": _mover(foot, Vector2(T * 7, 0))
				"E": _mover(foot, Vector2(0, -T * 6))
				"D": _gate_x = foot.x
				"B":
					boss = Mother.new() if theme == "shopping" else Boss.new()
					boss.encore = theme == "parque"
					_enemy(boss, foot)
				"N": _boyfriend(foot)
				"g": _kitten(foot)
				"T": _hint(10, foot)
				"A": _hint(11, foot)
				"M": _hint(12, foot)
				"V": _hint(13, foot)
				"Z": _bed(foot)
				"+": _balloon(foot)
				"a": _enemy(Alarm.new(), foot)
				"o": _place(Sheep.new(), foot)
				"h": _dream_heart(foot)
				"Q": _place(Cannon.new(), foot)
				"t": _place(Trampoline.new(), foot)
				"j": _enemy(JackBox.new(), foot)
				"W": _place(FerrisWheel.new(), foot)
				"(": add_child(Coaster.at(foot))
				"d", "m", "q", "u", "?": _soda(SODA.find(cell(x, y)), foot)
				"y": _hint(16, foot)
				"z": _hint(17, foot)
				"Y": _hint(18, foot)
				"x": _hint(19, foot)
				"v": _hint(20, foot)
				"s": _hint(21, foot)
				"U": _hint(22, foot)
				"I": _hint(23, foot)
				"w": _hint(14, foot)
				"n": _hint(15, foot)
				"~":
					if cell(x - 1, y) != "~":
						_place(CloudStep.new(), Vector2((x + 1) * T, y * T))
				"f": _enemy(Mannequin.new(), foot)
				"<": _hint(24, foot)
				"!": _hint(25, foot)
				"@": _hint(26, foot)
				"$": _hint(27, foot)
				"&": _hint(28, foot)
				"*": _hint(29, foot)
				"b": _enemy(Cat.new(), foot)
				"k": spawn("caixote", foot - Vector2(0, 36), Vector2.ZERO)
				"O": _place(WreckingBall.new(), foot)
				"K": _place(RockChute.new(), foot)
				"H": _place(HangingPiano.new(), foot)
				"1", "2", "3", "4", "5", "6", "7", "8", "9": _hint(int(cell(x, y)), foot)
	add_child(dust)
	player = Player.new()
	player.level = self
	player.position = start if Game.checkpoint < 0 or Game.checkpoint >= checkpoints.size() else checkpoints[Game.checkpoint]
	add_child(player)
	for i in mini(Game.checkpoint + 1, checkpoints.size()):
		_lamps[i].texture = Sprites.item("poste_on")
	if theme == "lixao":
		arena = Arena.new()
		arena.level = self
		add_child(arena)
	elif theme == "casa":
		home = Home.new()
		home.level = self
		add_child(home)
		move_child(home, 0)
	camera.limit_left = 0
	camera.limit_right = width * T
	_fit_view()
	get_viewport().size_changed.connect(_fit_view)
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	add_child(camera)
	camera.make_current()
	snap_camera()


func set_fade(rect: ColorRect) -> void:
	_fade = rect


# --- Consultas ao mapa ---

func cell(x: int, y: int) -> String:
	if y < 0 or y >= height or x < 0 or x >= _rows[y].length():
		return " "
	return _rows[y][x]


func is_solid(p: Vector2) -> bool:
	var c := cell(floori(p.x / T), floori(p.y / T))
	return c == "#" or (c == "%" and fposmod(p.y, T) < LINTEL) or _on_ramp(p)


## Dentro de um prédio: túnel ou sala, com parede ao fundo.
func is_inside(x: int, y: int) -> bool:
	var c := cell(x, y)
	return c in [":", "%"] or ((c != "" and c in "gc" + SODA) and cell(x - 1, y) == ":")


func kitten_near(p: Vector2) -> Kitten:
	for k in kittens:
		if k.near(p) and (not k.used or player.hp >= player.max_hp()):
			return k
	return null


func _on_ramp(p: Vector2) -> bool:
	for r in ramps:
		if r.inside(p):
			return true
	return false


## Tem chão embaixo, está livre e sem espinho?
func walkable(foot: Vector2) -> bool:
	return is_solid(foot + Vector2(0, 6)) and not is_solid(foot - Vector2(0, 20)) and cell(floori(foot.x / T), floori((foot.y - 20) / T)) not in ["^", "S"]


func is_safe(foot: Vector2) -> bool:
	for dx in [-T, 0, T]:
		if not walkable(foot + Vector2(dx, 0)):
			return false
	return true


func on_platform(foot: Vector2) -> bool:
	return not is_solid(foot + Vector2(-19, 6)) and not is_solid(foot + Vector2(19, 6))


func spikes_in(r: Rect2) -> bool:
	for y in range(floori(r.position.y / T), floori(r.end.y / T) + 1):
		for x in range(floori(r.position.x / T), floori(r.end.x / T) + 1):
			if cell(x, y) == "^" and r.intersects(Rect2(x * T + 6, y * T + 26, T - 12, T - 26)):
				return true
	return false


# --- Efeitos ---

func effect(anim: String, at: Vector2) -> void:
	var fx: AnimatedSprite2D = _effects.pop_front()
	_effects.append(fx)
	fx.global_position = at
	fx.reset_physics_interpolation()
	fx.visible = true
	fx.stop()
	fx.play(anim)


func shoot(at: Vector2, v: Vector2, kind: String) -> void:
	for p in _pool:
		if not p.active:
			p.launch(at, v, kind)
			return


## Cria um objeto com física. Lascas são só enfeite e param de surgir se houver muita coisa solta.
func spawn(kind: String, at: Vector2, v: Vector2) -> Prop:
	if kind == "lasca" and props.size() > 24:
		return null
	var p := Prop.new()
	p.level = self
	p.kind = kind
	p.position = at
	p.linear_velocity = v
	p.angular_velocity = v.x * 0.02
	add_child(p)
	props.append(p)
	if kind != "lasca":
		targets.append(p)
	return p


func count_props(kind: String) -> int:
	var n := 0
	for p in props:
		if p.kind == kind:
			n += 1
	return n


func floating_text(text: String, at: Vector2) -> void:
	var t := Hint.tip(0.0)
	t.text = text
	t.position = at - Vector2(150, 0)
	add_child(t)
	var tw := t.create_tween()
	tw.tween_property(t, "position:y", at.y - 60.0, 0.9)
	tw.parallel().tween_property(t, "modulate:a", 0.0, 0.4).set_delay(0.5)
	tw.tween_callback(t.queue_free)


func bed_near(p: Vector2) -> Node2D:
	for b in beds:
		if absf(p.x - b.position.x) < 100.0 and absf(p.y - b.position.y) < 40.0:
			return b
	return null


func shake(power: float) -> void:
	_shake = maxf(_shake, power)


func hit_stop(time: float) -> void:
	if _stopping:
		return
	_stopping = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(time, true, false, true).timeout
	Engine.time_scale = 1.0
	_stopping = false


## Golpe final de chefe: um instante em câmera lenta.
func slow_motion(time: float) -> void:
	if _stopping:
		return
	_stopping = true
	Engine.time_scale = 0.3
	await get_tree().create_timer(time, true, false, true).timeout
	Engine.time_scale = 1.0
	_stopping = false


## Piso encerado sob estes pés?
func waxed(p: Vector2) -> bool:
	return cell(floori(p.x / T), floori((p.y - 20.0) / T)) == "_"


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func blink() -> void:
	if _fade == null:
		await get_tree().create_timer(0.2).timeout
		return
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.16)
	await tw.finished
	create_tween().tween_property(_fade, "color:a", 0.0, 0.25).set_delay(0.1)


## Em telas altas, sobe o chão para não ficar atrás dos dedos.
func _fit_view() -> void:
	if not is_inside_tree(): # fase guardada enquanto ela sonha
		return
	_view = get_viewport_rect().size / camera.zoom.x
	camera.limit_bottom = int(bottom + maxf(0.0, _view.y - VIEW.y) * 0.55)


## Roda do mouse, teclas + e - e pinça mudam Game.zoom; a câmera chega lá aos poucos.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		Game.zoom_by(0.06 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.06)
	elif event.is_action_pressed("zoom_in", true):
		Game.zoom_by(0.1)
	elif event.is_action_pressed("zoom_out", true):
		Game.zoom_by(-0.1)
	elif event.is_action_pressed("zoom_rest"):
		Game.zoom_by(Game.ZOOM_REST - Game.zoom)


func _apply_zoom(k: float) -> void:
	var z := lerpf(camera.zoom.x, Game.lens(), k)
	if absf(z - Game.lens()) < 0.002:
		z = Game.lens()
	if z != camera.zoom.x:
		camera.zoom = Vector2(z, z)
		_fit_view()


## O dedo que guia a mão, em coordenadas da fase.
func finger_at() -> Vector2:
	return get_canvas_transform().affine_inverse() * Game.finger


## Dedo encostado perto de quem se joga move a mão, em vez da alavanca.
func near_hands(at: Vector2) -> bool:
	if not is_inside_tree() or player.locked or player.dead or player.sleeping or player.rag.active:
		return false
	var who: Node2D = focus if focus != null else player
	return (get_canvas_transform().affine_inverse() * at).distance_to(who.global_position - Vector2(0, 80)) < 170.0


func snap_camera() -> void:
	_apply_zoom(1.0)
	camera.position = _camera_goal()
	camera.reset_physics_interpolation()
	camera.force_update_scroll() # sem isto o primeiro quadro mostra o canto do mapa


func _camera_goal() -> Vector2:
	if focus != null:
		return focus.global_position + Vector2(float(focus.get("facing")) * 90.0, -130.0)
	if player.look != Vector2.ZERO:
		return player.center() + player.look * _view * Vector2(0.45, 0.48)
	if _fight:
		var x := _gate_x + 10.0 * T
		var slack := 10.0 * T - _view.x / 2.0
		if slack > 0.0: # tela estreita: acompanha dentro da arena
			x = clampf(player.global_position.x + player.facing * 60.0, x - slack, x + slack)
		return Vector2(x, camera.limit_bottom - _view.y / 2.0)
	return player.global_position + Vector2(player.facing * 90.0, -330.0 if player.looking > Player.LOOK_DELAY else -130.0)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if not player.dead and not player.locked and not dream and home == null:
		Game.time += delta
	_apply_zoom(1.0 - exp(-9.0 * delta))
	var goal := _camera_goal()
	camera.position.x = lerpf(camera.position.x, goal.x, 1.0 - exp(-5.0 * delta))
	camera.position.y = lerpf(camera.position.y, goal.y, 1.0 - exp(-7.0 * delta))
	_shake = move_toward(_shake, 0.0, 40.0 * delta)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake if _shake > 0.0 else Vector2.ZERO
	var p := player.global_position
	for i in checkpoints.size():
		if i > Game.checkpoint and not player.dead and absf(p.x - checkpoints[i].x) < 50 and absf(p.y - checkpoints[i].y) < 80:
			Game.checkpoint = i
			Game.save()
			player.hp = player.max_hp()
			player.changed.emit()
			_lamps[i].texture = Sprites.item("poste_on")
			Sfx.play("lamp")
			checkpoint_lit.emit()
	for c in _coffees:
		if c.visible and player.center().distance_to(c.global_position) < 62:
			c.visible = false
			player.give_coffee(Player.CUP)
			Sfx.play("heal")
	for i in _balloons.size():
		if _balloons[i].visible and player.center().distance_to(_balloons[i].global_position) < 70.0 and not player.dead:
			_balloons[i].visible = false
			Game.balloons |= 1 << i + Game.phase * 4
			Game.lives = mini(Game.lives + 1, Game.MAX_LIVES)
			Game.save()
			effect("poof", _balloons[i].global_position)
			Sfx.play("win", 1.5)
			player.changed.emit()
			life_found.emit()
	for i: int in _sodas:
		var can: Sprite2D = _sodas[i]
		if can.visible and player.center().distance_to(can.global_position) < 66.0 and not player.dead:
			can.visible = false
			Game.sodas |= 1 << (Game.phase * Game.SODAS.size() + i)
			Game.save()
			effect("poof", can.global_position)
			Sfx.play("heal", 1.4)
			player.changed.emit()
			soda_found.emit(i)
	for i in beds.size():
		_bed_tips[i].visible = not player.sleeping and bed_near(p) == beds[i]
		_bed_tips[i].text = "DORMIR: " + ("botão SONO" if Game.touch else "F")
	if _prize != null and _prize.visible and player.center().distance_to(_prize.global_position) < 74.0:
		_prize.visible = false
		effect("poof", _prize.global_position)
		dream_won.emit()
	if boss != null and not _fight and boss.alive and _gate_x > 0.0 and p.x > _gate_x + 90:
		_start_fight()
	if boyfriend != null and not _met and boss != null and not boss.alive and (p.x > boyfriend.position.x - 110 if arena == null else arena.freed and absf(p.x - boyfriend.position.x) < 120.0 and player.is_on_floor()):
		_met = true
		reached_boyfriend.emit()


## O chefe acorda, agarra o namorado e some por cima dos prédios.
func kidnap(b: Boss) -> void:
	var s := b.sprite
	b.global_position.y = boyfriend.global_position.y
	b.global_position.x = maxf(b.global_position.x, player.global_position.x - 760.0)
	b.reset_physics_interpolation()
	b.z_index = 6
	b.face(1.0)
	s.play("windup")
	Sfx.play("roar")
	shake(8.0)
	await get_tree().create_timer(0.7, false).timeout
	s.play("jump")
	Sfx.play("jump", 0.5)
	await _leap(b, boyfriend.global_position + Vector2(-46, 0), 330.0, 0.75)
	s.play("slam")
	shake(16.0)
	Sfx.play("slam")
	effect("poof", boyfriend.global_position - Vector2(0, 60))
	player.facing = 1.0
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(player, "global_position:x", boyfriend.global_position.x - 215.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	boyfriend.play("preso")
	boyfriend.reparent(b)
	boyfriend.position = Vector2(80, -115) if b is Witch else Vector2(56, -80) if b is Mother else Vector2(66, -92) # debaixo do braço
	boyfriend.rotation = 0.5
	boyfriend.reset_physics_interpolation()


## Ladrão novo, que surge de fora da tela só para a cena.
func thief(b: Boss) -> Boss:
	b.level = self
	b.position = Vector2(player.global_position.x - 760.0, boyfriend.global_position.y)
	add_child(b)
	b.alive = false
	return b


## Abre a volta para casa e manda o namorado na frente. Com outro texto, abre só a passagem.
func open_portal(x: float, text := "PARA CASA") -> void:
	var door := Portal.new()
	door.text = text
	_place(door, Vector2(x, player.global_position.y if text != "PARA CASA" else boyfriend.global_position.y))
	door.entered.connect(portal_entered.emit)
	if text != "PARA CASA":
		return
	var tw := boyfriend.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_interval(1.0)
	tw.tween_property(boyfriend, "global_position:x", x, absf(x - boyfriend.global_position.x) / 230.0)
	tw.tween_property(boyfriend, "scale", Vector2.ZERO, 0.3)
	tw.tween_callback(boyfriend.hide)


func carry_away(b: Boss) -> void:
	b.sprite.play("jump")
	Sfx.play("jump", 0.45)
	shake(10.0)
	await _leap(b, b.global_position + Vector2(620, -1000), 260.0, 1.3)
	b.visible = false


func _leap(n: Node2D, to: Vector2, height: float, time: float) -> void:
	var from := n.global_position
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(func(k: float) -> void: n.global_position = from.lerp(to, k) - Vector2(0, sin(k * PI) * height), 0.0, 1.0, time)
	await tw.finished


func _start_fight() -> void:
	_fight = true
	for x: float in [_gate_x, _gate_x + 20.0 * T]:
		var gate := _box(Rect2(-24, -T * 8, 48, T * 8), 1)
		gate.position = Vector2(x, boss.position.y)
		for i in 2:
			var s := Sprite2D.new()
			s.texture = Sprites.item("portao")
			s.position.y = -T * (1 + i * 2)
			s.scale = Vector2(0.75, 0.5)
			gate.add_child(s)
		add_child(gate)
		_gates.append(gate)
	boss.left = _gate_x + 24
	boss.right = _gate_x + 20.0 * T - 24
	boss.defeated.connect(_end_fight)
	Sfx.play("slam")
	shake(8)
	boss_started.emit(boss)


func _end_fight() -> void:
	_fight = false
	for p in _pool:
		p.stop()
	for p: Prop in props.duplicate():
		if p.kind == "globo":
			effect("poof", p.global_position)
			p.remove()
	for g in _gates:
		effect("poof", g.global_position - Vector2(0, 80))
		g.queue_free()
	_gates.clear()
	boss_defeated.emit()


# --- Montagem ---

## Junta blocos vizinhos em retângulos grandes: menos formas e sem emendas no chão.
func _build_solids() -> void:
	var used := {}
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	for y in height:
		var x := 0
		while x < width:
			var ch := cell(x, y)
			if ch == "-":
				var n := x
				while cell(n, y) == "-":
					n += 1
				var plat := _box(Rect2(x * T, y * T, (n - x) * T, 14), 2, true)
				add_child(plat)
				x = n
				continue
			if ch == "%":
				var n := x
				while cell(n, y) == "%":
					n += 1
				_add_shape(body, Rect2(x * T, y * T, (n - x) * T, LINTEL))
				x = n
				continue
			if ch != "#" or used.has(Vector2i(x, y)):
				x += 1
				continue
			var x1 := x
			while cell(x1, y) == "#" and not used.has(Vector2i(x1, y)):
				x1 += 1
			var y1 := y + 1
			while _row_free(x, x1, y1, used):
				y1 += 1
			for yy in range(y, y1):
				for xx in range(x, x1):
					used[Vector2i(xx, yy)] = true
			_add_shape(body, Rect2(x * T, y * T, (x1 - x) * T, (y1 - y) * T))
			x = x1
	add_child(body)


func _row_free(x0: int, x1: int, y: int, used: Dictionary) -> bool:
	for x in range(x0, x1):
		if cell(x, y) != "#" or used.has(Vector2i(x, y)):
			return false
	return true


static func _add_shape(body: CollisionObject2D, r: Rect2, one_way := false) -> void:
	var s := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = r.size
	s.shape = box
	s.position = r.get_center()
	s.one_way_collision = one_way
	body.add_child(s)


static func _box(r: Rect2, layer: int, one_way := false) -> StaticBody2D:
	var b := StaticBody2D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	_add_shape(b, r, one_way)
	return b


func _enemy(e: Enemy, at: Vector2) -> Enemy:
	e.level = self
	e.position = at
	e.z_index = 3
	add_child(e)
	targets.append(e)
	return e


func _place(n: Node2D, at: Vector2) -> void:
	n.set("level", self)
	n.position = at
	add_child(n)


func _mover(at: Vector2, travel: Vector2) -> void:
	var m := Gondola.new()
	m.travel = travel
	m.position = at
	add_child(m)


func _kitten(at: Vector2) -> void:
	var k := Kitten.new()
	_place(k, at)
	kittens.append(k)


## Vida extra. Balão já pego nesta fuga não volta.
func _balloon(at: Vector2) -> void:
	var b := Sprite2D.new()
	b.texture = Sprites.item("balao")
	b.scale = Vector2(0.55, 0.55)
	b.z_index = 4
	b.visible = Game.balloons >> (_balloons.size() + Game.phase * 4) & 1 == 0
	_place(b, at - Vector2(0, 32))
	_balloons.append(b)
	var tw := b.create_tween().set_loops()
	tw.tween_property(b, "offset:y", -18.0, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(b, "offset:y", 8.0, 1.1).set_trans(Tween.TRANS_SINE)


func _soda(i: int, at: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = Sprites.item("refri_%d" % i)
	s.scale = Vector2(0.55, 0.55)
	s.z_index = 4
	s.visible = not Game.has_soda(i)
	_place(s, at - Vector2(0, 38))
	_sodas[i] = s
	var tw := s.create_tween().set_loops()
	tw.tween_property(s, "rotation", 0.16, 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(s, "rotation", -0.16, 0.5).set_trans(Tween.TRANS_SINE)


func _bed(at: Vector2) -> void:
	var b := Sprite2D.new()
	b.texture = Sprites.item("cama")
	b.scale = Vector2(0.5, 0.5)
	b.centered = false
	b.offset = Vector2(-184, -154)
	b.z_index = 2
	_place(b, at)
	beds.append(b)
	var t := Hint.tip(-200.0)
	t.position += at
	add_child(t)
	_bed_tips.append(t)


func _dream_heart(at: Vector2) -> void:
	_prize = Sprite2D.new()
	_prize.texture = Sprites.item("premio")
	_prize.scale = Vector2(0.6, 0.6)
	_prize.z_index = 4
	_place(_prize, at - Vector2(0, 80))
	var tw := _prize.create_tween().set_loops()
	tw.tween_property(_prize, "scale", Vector2(0.68, 0.68), 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_prize, "scale", Vector2(0.6, 0.6), 0.5).set_trans(Tween.TRANS_SINE)


func _checkpoint(at: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = Sprites.item("poste_off")
	s.scale = Vector2(0.6, 0.6)
	s.position = at + Vector2(16, -96)
	add_child(s)
	_lamps.append(s)
	checkpoints.append(at)


func _coffee(at: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = Sprites.item("cafe")
	s.scale = Vector2(0.7, 0.7)
	s.position = at - Vector2(0, 40)
	add_child(s)
	_coffees.append(s)
	var tw := s.create_tween().set_loops()
	tw.tween_property(s, "offset:y", -10.0, 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(s, "offset:y", 4.0, 0.7).set_trans(Tween.TRANS_SINE)


func _boyfriend(at: Vector2) -> void:
	boyfriend = Sprites.make("namorado", "preso", Vector2(120, 326))
	boyfriend.position = at
	boyfriend.flip_h = true
	add_child(boyfriend)
	if dream:
		boyfriend.play("livre")


func _hint(id: int, at: Vector2) -> void:
	var h := Hint.new()
	h.id = id
	h.position = at
	h.z_index = -1
	add_child(h)

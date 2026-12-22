extends Node
## Fotografa pontos da fase: godot --path . res://tests/shots.tscn (salva em user://)

func _ready() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	Game.checkpoint = -1
	await _snap("menu", 20)
	if OS.has_environment("SO_SONHO"):
		await _sonho(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_FIM"):
		await _fim(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_MAOS"):
		await _maos(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_TUNEIS"):
		await _tuneis(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_FISICA"):
		await _fisica(m)
		get_tree().quit()
		return
	m.start_level()
	var q: Player = m.level.player
	Input.action_press("right", 0.45)
	for i in 4:
		await _snap("andar_%d" % i, 9)
	Input.action_release("right")
	Input.action_press("up")
	await _snap("olhar", 70)
	Input.action_release("up")
	Input.action_press("jump")
	await _snap("pulo_1", 6)
	await _snap("pulo_2", 14)
	await _snap("queda", 12)
	Input.action_release("jump")
	while not q.is_on_floor():
		await get_tree().physics_frame
	await _snap("pouso", 3)
	Input.action_press("down")
	await _snap("espacate", 30)
	q.hp = 2
	await _snap("espacate_dor", 20)
	Input.action_release("down")
	await _snap("dor", 20)
	Input.action_press("right")
	await _snap("corrida_dor", 12)
	Input.action_release("right")
	await _snap("espera", 10)
	for side in ["right", "left"]:
		Input.action_press(side)
		await _snap("espera", 4)
		Input.action_press("dash")
		await _snap("espera", 3)
		Input.action_press("attack")
		await _snap("dourado_" + side, 9)
		for a in [side, "dash", "attack"]:
			Input.action_release(a)
		await _snap("espera", 50)
	q.god = true
	q.global_position = Vector2(92 * 64, 14 * 64)
	m.level.snap_camera()
	await _snap("placa_espacate", 40)
	if OS.has_environment("SO_POSES"):
		get_tree().quit()
		return
	for col: float in [33, 57, 81, 97, 107, 118, 128, 141]:
		m.start_level()
		var lv: Level = m.level
		lv.player.god = true
		lv.player.position = Vector2(col * 64, (14 if col < 119 else (7 if col < 135 else 4)) * 64)
		lv.snap_camera()
		if col == 107.0:
			Game.touch = true
			Game.touch_changed.emit()
		if col == 57.0:
			lv.player.position.y = 11 * 64
		await _snap("fase_%d" % col, 75 if col != 141.0 else 5)
		Game.touch = false
		Game.touch_changed.emit()
	m.start_level()
	m.level.player.god = true
	m.level.player.position = Vector2(m.level._gate_x + 120, 14 * 64)
	m.level.snap_camera()
	await _snap("chefe_fala", 90)
	for i in 4:
		m.hud.advanced.emit()
		await get_tree().process_frame
	for i in 5:
		await _snap("chefe_%d" % i, 50)
	Input.action_press("attack")
	await _snap("golpe", 6)
	Input.action_release("attack")
	m.level.boss.die()
	m.level.player.position = m.level.boyfriend.position - Vector2(80, 0)
	await _snap("resgate", 60)
	for i in 5:
		m.hud.advanced.emit()
		await get_tree().process_frame
	await _snap("fim", 20)
	get_tree().quit()


func _sonho(m: Node) -> void:
	Game.dreams = 0
	m.start_level()
	var p: Player = m.level.player
	await frames(20)
	Input.action_press("sleep")
	await _snap("d_chao", 40)
	Input.action_release("sleep")
	p.wake()
	p.global_position = m.level.beds[0].global_position + Vector2(-60, 0)
	m.level.snap_camera()
	await _snap("d_dica", 10)
	Input.action_press("sleep")
	await _snap("d_cama", 60)
	Input.action_release("sleep")
	await _snap("d_entrou", 160)
	for i in 6:
		m.hud.advanced.emit()
		await frames(3)
	var lv: Level = m.level
	p = lv.player
	p.god = true
	for c: Array in [["d_ovelha", 26.4, 8.0, 34], ["d_nuvens", 40.0, 7.0, 20], ["d_relogio", 56.0, 14.0, 70], ["d_void", 71.5, 9.0, 40]]:
		p.global_position = Vector2(c[1], c[2]) * 64.0
		p.velocity = Vector2.ZERO
		lv.snap_camera()
		await _snap(c[0], c[3])
	p.global_position = Vector2(131, 14) * 64.0
	lv.snap_camera()
	await _snap("d_fim", 20)
	p.global_position.x += 170
	await _snap("d_ouro", 90)
	for i in 6:
		m.hud.advanced.emit()
		await frames(3)
	await _snap("d_acordou", 90)
	Game.dreams = 0
	Game.save()


func _fim(m: Node) -> void:
	Game.new_run()
	Game.lives = 1
	m.start_level()
	var p: Player = m.level.player
	await _snap("g_balao", 10)
	p.global_position = m.level._balloons[0].global_position + Vector2(-90, 200)
	m.level.snap_camera()
	await _snap("g_balao", 10)
	p.hp = 1
	p.hurt(p.global_position + Vector2(40, 0), "rato")
	for i in 4:
		await _snap("g_m%d" % i, 18)
	await frames(48)
	for i in 5:
		await _snap("g_%d" % i, [20, 50, 40, 30, 60][i])
	get_window().size = Vector2i(540, 960)
	await _snap("g_pe", 30)


func _maos(m: Node) -> void:
	m.start_level()
	var lv: Level = m.level
	var p := lv.player
	var h := p.hands
	p.god = true
	var base := Vector2(28 * 64, 14 * 64)
	p.global_position = base
	lv.snap_camera()
	h.aim_override = base + Vector2(300, -140)
	Input.action_press("hand_l")
	await _snap("h_estica", 25)
	h.aim_override = base + Vector2(40, -60)
	Input.action_press("hand_r")
	await _snap("h_perto", 25)
	var en: Array = lv.targets.filter(func(t: Node) -> bool: return t is Rat or t is Pigeon or t is Cat)
	Input.action_release("hand_l")
	Input.action_release("hand_r")
	await frames(20)
	for i in 2:
		var e: Enemy = en[0] if i == 0 else en.filter(func(t: Node) -> bool: return t is Cat)[0]
		p.global_position = base
		e.global_position = base + Vector2(95, 0)
		e._dizzy = 9.0
		h.aim_override = e.global_position + e.body.get_center()
		Input.action_press("hand_r")
		await frames(26)
		h.aim_override = base + Vector2(90, -230)
		await _snap("h_agarra%d" % i, 20)
		h.aim_override = base + Vector2(400, -200)
		await frames(4)
		Input.action_release("hand_r")
		await _snap("h_joga%d" % i, 14)
	Input.action_press("right")
	Input.action_press("hand_l")
	h.aim_override = base + Vector2(900, -300)
	await _snap("h_corre", 14)
	Input.action_release("right")
	Input.action_release("hand_l")
	await frames(60)
	p.go_limp()
	for i in 4:
		await _snap("r_%d" % i, [6, 14, 24, 70][i])
	p._stand_up()
	p.global_position = Vector2(lv.ramps[0].position.x, lv.ramps[0].position.y - 200)
	lv.snap_camera()
	await frames(4)
	p.facing = -1.0
	p.go_limp()
	p.velocity = Vector2(-500, -300)
	await _snap("r_rampa", 40)
	p._stand_up()


func _tuneis(m: Node) -> void:
	m.start_level()
	var lv: Level = m.level
	var p := lv.player
	p.god = true
	var y := lv.ramps[0].position.y
	var stops := {"t_entrada": 157, "t_dentro": 161, "t_ponte": 188, "t_sala": 271}
	for n: String in stops:
		p.global_position = Vector2(stops[n] * 64, y)
		p.velocity = Vector2.ZERO
		lv.snap_camera()
		if n != "t_entrada":
			Input.action_press("down")
			Input.action_press("right")
		await _snap(n, 30)
		Input.action_release("down")
		Input.action_release("right")
	p.global_position = lv.kittens[0].global_position + Vector2(-46, 0)
	p.hp = 2
	lv.snap_camera()
	await _snap("t_dica", 20)
	Input.action_press("heal")
	await _snap("t_abraco", 26)
	Input.action_release("heal")
	await _snap("t_amor", 48)
	lv.boss.die()
	lv.boss.position.x = lv._gate_x + 900
	p.global_position = lv.boyfriend.position - Vector2(95, 0)
	lv.snap_camera()
	await _snap("s_0", 60)
	for i in 14:
		for k in (2 if i < 5 or i > 9 else 0):
			m.hud.advanced.emit()
			await get_tree().process_frame
		await _snap("s_%d" % (i + 1), 24)


func _fisica(m: Node) -> void:
	m.start_level()
	var lv: Level = m.level
	var p := lv.player
	p.god = true
	var b := lv.ramps[0].position
	var stops := {"f_ladeira": Vector2(-60, 0), "f_topo": Vector2(560, -192), "f_piano": Vector2(1250, 0), "f_gato": Vector2(1800, 0), "f_demolicao": Vector2(2330, 0)}
	for n: String in stops:
		p.global_position = b + stops[n]
		p.velocity = Vector2.ZERO
		p.facing = 1.0
		lv.snap_camera()
		await _snap(n, 150 if n != "f_piano" else 20)
		await _snap(n + "_2", 34)
	p.global_position = b + Vector2(300, -170)
	lv.snap_camera()
	Input.action_press("down")
	await _snap("f_desliza", 26)
	Input.action_release("down")
	p.global_position = Vector2(lv._gate_x + 160, b.y)
	lv.snap_camera()
	await _snap("f_chefe", 90)
	for i in 5:
		m.hud.advanced.emit()
		await get_tree().process_frame
	for i in 12:
		await _snap("f_chefe_%d" % i, 38)
	lv.boss.die()
	p.global_position = lv.boyfriend.position - Vector2(230, 0)
	await _snap("f_namorado", 60)


func _snap(n: String, wait: int) -> void:
	for i in wait:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://" + n + ".png")


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

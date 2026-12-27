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
	if OS.has_environment("SO_FINAIS"):
		for good: bool in [true, false]:
			m._ending(good)
			await _snap("e_%s" % good, 160)
		Game.new_run()
		Game.phase = 0
		m.start_level()
		m.level.player.global_position = m.level.boyfriend.global_position - Vector2(260, 0)
		await _snap("e_fase", 60)
		get_tree().quit()
		return
	if OS.has_environment("SO_SHOP"):
		await _shop(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_AJUSTES"):
		await _ajustes(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_CASA"):
		await _casa(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_FASE3"):
		await _fase3(m)
		get_tree().quit()
		return
	if OS.has_environment("SO_FASE2"):
		await _fase2(m)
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


func _casa(m: Node) -> void:
	Game.new_run()
	Game.phase = 2
	Game.checkpoint = 4
	Game.sodas = 32767
	m.start_level()
	var lv: Level = m.level
	lv.player.god = true
	lv.player.global_position.x = 7 * 64
	lv.arena._enter_witch()
	while m.hud.talking:
		m.hud.advanced.emit()
		await get_tree().process_frame
	lv.boss.begin()
	lv.boss.die()
	await _snap("k_a", 14)
	await _snap("k_b", 25)
	await _snap("k_c", 200)
	await _snap("k_c2", 1)
	lv.player.global_position.x = lv.boss.global_position.x - 60.0
	lv.open_portal(29.2 * 64)
	await _snap("k_d", 60)
	for f in lv.get_children():
		if f is Fallen:
			m._smash(f)
	await _snap("k_e", 40)
	m._scene._t = PI / 3.4
	m._on_choice("mini:taco")
	await _snap("k_f", 12)
	for i in 14:
		m._on_choice("mini:taco")
		await frames(28)
	await _snap("k_g", 60)
	m._on_choice("mini:sair")
	await frames(300)
	Game.home = true
	Game.purse = 99
	Game.love = 1
	Game.witch_sorry = true
	Game.friends = 1 << 6 | 1 << 5 | 1 | 1 << 7 | 1 << 9
	m.go_home()
	lv = m.level
	var h := lv.home
	await _snap("k_h", 60)
	for i in 10:
		h.decorate(i, [1, 5, 7, 4, 6, 8, 11, 9, 13, 12][i])
		Game.purse = 99
	h.cook(5)
	lv.player.global_position.x = 12 * 64
	h.guests[1].ask(3)
	h.guests[0].ask(2)
	await _snap("k_i", 160)
	lv.player.global_position = Vector2(7.2, 8) * 64
	await _snap("k_j", 120)
	lv.player.global_position = Vector2(21, 8) * 64
	await _snap("k_j2", 120)
	lv.player.global_position = Vector2(7.2, 8) * 64
	h.carrying = -1
	h.refresh()
	await _snap("a_0", 60)
	h._embrace()
	await _snap("a_1", 45)
	h.couple.again()
	await _snap("a_2", 62)
	await _snap("a_3", 40)
	for i in 6:
		await _snap("a_4%d" % i, 7)
	await _snap("a_5", 120)
	h.boyfriend.position = Vector2(14, 14) * 64
	lv.player.global_position = Vector2(12.8, 14) * 64
	for i in h.guests.size():
		h.guests[i].position.x = [9.5, 11.2, 16.0, 17.8, 19.4][i] * 64
		h.guests[i]._goal = h.guests[i].position.x
		h.guests[i]._wait = 99.0
	await frames(30)
	h._embrace()
	await _snap("v_1", 140)
	await _snap("v_2", 45)
	h._part()
	await frames(60)
	h.guests[2].take_hit(Vector2.RIGHT, 2)
	await _snap("v_3", 14)
	for g in h.guests:
		g._wait = 99.0
		for i in 3:
			g.take_hit(Vector2.LEFT if i % 2 else Vector2.RIGHT)
	await _snap("v_4", 75)
	await frames(200)
	var act := [["r_bruxa", 6, 24], ["r_dj", 5, 12], ["r_caixa", 4, 8], ["r_rato", 0, 8], ["r_gato", 3, 24]]
	for o in h.guests:
		o.position.x = 27.0 * 64
		o._foe = null
	for a: Array in act:
		var o := Guest.new()
		o.level = lv
		o.home = h
		o.who = a[1]
		o.position = Vector2(16, 14) * 64
		h.add_child(o)
		lv.player.global_position = Vector2(13, 14) * 64
		lv.player._inv = 0.0
		await frames(30)
		o.take_hit(Vector2.RIGHT)
		for i in 300:
			await frames(1)
			if o._act > 0.0:
				break
		await _snap(a[0], a[2])
		await frames(60)
		o.leave()
	h.guests[0].position.x = 15 * 64
	for i in 8:
		h.guests[0].take_hit(Vector2.RIGHT if i % 2 else Vector2.LEFT)
	lv.player.global_position = Vector2(13.5, 14) * 64
	h.cook(5)
	await _snap("r_out", 100)
	h.guests[0]._come_to()
	h.carrying = -1
	await frames(60)
	h.boyfriend.position = Vector2(8.6, 8) * 64
	h.cook(5)
	lv.player.global_position = Vector2(15, 12) * 64
	await _snap("c_vao", 90)
	lv.player.global_position = Vector2(14, 14) * 64
	var wit: Guest
	for g in h.guests:
		if g.who == Pantry.WITCH:
			wit = g
	wit.position.x = 15 * 64
	wit._goal = wit.position.x
	wit._wait = 99.0
	await frames(30)
	lv.player.hands.aim_override = wit.global_position - Vector2(0, 70)
	Input.action_press("hand_r")
	await frames(25)
	lv.player.hands.aim_override = lv.player.global_position + Vector2(60, -190)
	await _snap("c_bruxa", 25)
	Input.action_release("hand_r")
	lv.player.hands.aim_override = Vector2.INF
	await frames(60)
	lv.player.global_position = Vector2(12, 14) * 64
	await frames(30)
	h.swap()
	var bud: Buddy = h.buddy
	bud.global_position = Vector2(14, 14) * 64
	await _snap("b_0", 40)
	Input.action_press("right")
	await _snap("b_1", 14)
	Input.action_release("right")
	bud.velocity.y = -900.0
	await _snap("b_2", 12)
	await frames(60)
	var gst: Guest = h.guests[0]
	gst.position.x = bud.global_position.x + 70.0
	gst._goal = gst.position.x
	gst._wait = 99.0
	await frames(3)
	bud.aim_override = gst.global_position - Vector2(0, 40)
	Input.action_press("hand_l")
	await frames(25)
	bud.aim_override = bud.center() + Vector2(30, -200)
	await _snap("b_3", 20)
	Input.action_release("hand_l")
	bud.aim_override = Vector2.INF
	await frames(40)
	bud._go_limp(true)
	await _snap("b_4", 50)
	bud._go_limp(false)
	await frames(40)
	h.swap()
	await frames(10)
	h.menu_wanted.emit("fone", 0)
	await _snap("k_k", 10)
	m._on_choice("fechar")
	await frames(5)
	h.menu_wanted.emit("decorar", 0)
	await _snap("k_l", 10)
	m._on_choice("fechar")
	await frames(5)
	h.menu_wanted.emit("quarto", 0)
	await _snap("k_m", 40)
	var c: Cuddle = m._scene
	Game.bond = 31
	m._cuddle_menu()
	for id in ["tapa", "travesseiro", "abraco", "cocegas", "dancar", "beijo", "boneca"]:
		c._busy = 0.0
		c.do(id)
		await _snap("k_n_" + id, 12)
		await frames(40)
	await _snap("k_o", 20)
	await frames(240)
	c._t = PI / 3.4
	c._busy = 0.0
	c._leg = Puppet.KNEE_R
	c.do("perna")
	await _snap("k_l1", 13)
	await _snap("k_l2", 4)
	await frames(90)
	c._t = PI / 3.4
	c._busy = 0.0
	c.do("tapa")
	await _snap("k_q0", 3)
	await _snap("k_q1", 5)
	await _snap("k_q2", 3)
	c._busy = 0.0
	c.turn()
	await _snap("k_r1", 8)
	await _snap("k_r2", 40)
	c._t = PI / 3.4
	c._busy = 0.0
	c.do("travesseiro")
	await _snap("k_r3", 13)
	await _snap("k_r4", 60)
	get_window().size = Vector2i(540, 960)
	await _snap("k_p", 200)


func _fase3(m: Node) -> void:
	Game.new_run()
	Game.phase = 2
	m.start_level()
	var lv: Level = m.level
	var p: Player = lv.player
	p.god = true
	await _snap("o_a", 30)
	lv.arena.earn(30)
	for i in 5:
		lv.arena.summon(i % 3)
		await _snap("o_b", 12)
	for k in ["rato", "rato", "pombo", "lixeira", "gato"]:
		lv.arena.release(k)
	await _snap("o_c", 130)
	await _snap("o_d", 90)
	Game.checkpoint = 4
	m.start_level()
	lv = m.level
	p = lv.player
	p.god = true
	lv.arena._t = 0.1
	await _snap("o_e", 40)
	while m.hud.talking:
		m.hud.advanced.emit()
		await get_tree().process_frame
	lv.arena.earn(20)
	for i in 3:
		lv.arena.summon(i)
	var w := lv.boss as Witch
	for i in 400:
		await get_tree().physics_frame
		if w._s == "windup":
			break
	await _snap("o_f", 25)
	await _snap("o_g", 26)
	w._charm_cd = 0.0
	w._to("idle", 0.0)
	await _snap("o_h", 25)
	w._ammo = 0
	w._to("idle", 0.0)
	await _snap("o_i", 60)
	w.take_hit(Vector2.ZERO, 99)
	await _snap("o_j", 200)
	Game.touch = true
	Game.touch_changed.emit()
	Game.checkpoint = 1
	m.start_level()
	m.level.arena._t = 0.1
	await _snap("o_tq", 200)
	get_window().size = Vector2i(540, 960)
	await _snap("o_pe", 60)
	get_window().size = Vector2i(1280, 720)
	Game.touch = false
	Game.touch_changed.emit()
	Game.phase = 1
	Game.checkpoint = -1
	m.start_level()
	lv = m.level
	lv.player.god = true
	lv.boss.alive = false
	lv.boss.visible = false
	lv.boss._state = Boss.WAIT
	lv.player.global_position = lv.boyfriend.position - Vector2(80, 0)
	for k in 9:
		for i in 45:
			await get_tree().physics_frame
			if m.hud.talking and i % 15 == 0:
				m.hud.advanced.emit()
		await _snap("o_r%d" % k, 1)

func _fase2(m: Node) -> void:
	Game.new_run()
	Game.phase = 1
	m.start_level()
	for shot: Array in [["a", 12, 14, 40], ["b", 36, 14, 60], ["c", 64, 14, 10], ["d", 88, 14, 60], ["e", 104, 14, 70], ["f", 129, 13, 1], ["g", 165, 11, 80], ["h", 187, 14, 40], ["i", 200, 14, 40], ["j", 222, 12, 60]]:
		var p: Player = m.level.player
		p.god = true
		p.global_position = Vector2(shot[1] * 64, shot[2] * 64)
		p.velocity = Vector2.ZERO
		m.level.snap_camera()
		await _snap("p_" + shot[0], shot[3])
		if shot[0] == "c": # canhão
			p.global_position = Vector2(66.5 * 64, 14 * 64)
			await _snap("p_c1", 30)
			await _snap("p_c2", 34)
		if shot[0] == "f":
			for c in m.level.get_children():
				if c is Coaster:
					p.global_position = c.position - Vector2(0, 4)
			await _snap("p_f1", 90)
			await _snap("p_f2", 60)


func _toque(at: Vector2, down: bool) -> void:
	for ev: InputEventMouse in [InputEventMouseMotion.new(), InputEventMouseButton.new()]:
		ev.position = at
		ev.global_position = at
		if ev is InputEventMouseButton:
			(ev as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
			(ev as InputEventMouseButton).pressed = down
		Input.parse_input_event(ev)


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
	await _snap("g_0", 20)
	await _snap("g_1", 170)
	var f: Faint = m._scene
	f.chance = 0.0
	for pull: Array in [[Faint.HAND_L, Vector2(330, -260), "g_2"], [Faint.FOOT_R, Vector2(-420, -300), "g_3"], [Faint.TOP, Vector2(-60, 330), "g_4"]]:
		var at := f._origin + f.pos[pull[0]] * f._zoom
		_toque(at, true)
		for i in 40:
			Input.warp_mouse(at + pull[1] * (i / 40.0))
			await get_tree().physics_frame
		await _snap(pull[2], 5)
		_toque(at + pull[1], false)
	f.poke()
	await _snap("g_5", 12)
	f.chance = 1.0
	f.poke()
	await _snap("g_6", 60)
	await _snap("g_7", 60)
	await _snap("g_8", 60)
	m._ending(true)
	await _snap("g_bom", 200)
	m._ending(false)
	await _snap("g_ruim", 200)
	m._game_over("Tempo: 1:23   |   Derrotas: 3")
	await _snap("g_9", 180)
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


## Zoom, braços, caixote e abraço ajoelhada.
func _ajustes(m: Node) -> void:
	Game.new_run()
	m.start_level()
	var lv: Level = m.level
	var p := lv.player
	p.locked = false
	p.god = true
	var crate: Prop = lv.props.filter(func(q: Prop) -> bool: return q.kind == "caixote")[0]
	p.global_position = crate.global_position + Vector2(-110, 36)
	await _snap("j_caixote", 90)
	Input.action_press("right")
	await _snap("j_empurra", 40)
	await frames(24)
	Input.action_release("right")
	await _snap("j_suba", 30)
	Game.zoom = 1.0
	await _snap("j_parada", 70)
	for i in 4:
		p.hands.aim_override = p.global_position + [Vector2(120, -70), Vector2(90, -160), Vector2(-60, -150), Vector2(70, -20)][i]
		Input.action_press("hand_l")
		if i == 1:
			Input.action_press("hand_r")
		await _snap("j_braco%d" % i, 25)
	Input.action_release("hand_l")
	Input.action_release("hand_r")
	p.hands.aim_override = Vector2.INF
	await frames(60)
	Input.action_press("attack")
	await _snap("j_bolsa", 6)
	Input.action_release("attack")
	await frames(40)
	p.global_position = crate.global_position + Vector2(-500, 36)
	Input.action_press("right")
	await _snap("j_corre", 20)
	Input.action_release("right")
	var k: Kitten = lv.kittens[0]
	p.global_position = k.global_position + Vector2(-50, 0)
	Input.action_press("down")
	await _snap("j_agacha", 40)
	Input.action_press("heal")
	await _snap("j_abraco", 25)
	Input.action_release("heal")
	Input.action_release("down")
	Game.zoom = 0.0
	await _snap("j_longe", 90)
	Game.zoom = Game.ZOOM_REST


func _shop(m: Node) -> void:
	Game.new_run()
	Game.phase = 3
	m.start_level()
	var lv: Level = m.level
	var p := lv.player
	p.god = true
	var at := {"p1": 10.0, "p2": 28.0, "p3": 55.0, "p4": 84.0, "p5": 117.0, "p6": 141.0, "p7": 157.0, "p8": 178.0, "p9": 196.0, "p10": 218.0, "p11": 242.0, "p12": 262.0}
	for k: String in at:
		var y := 14.0
		while lv.is_solid(Vector2(at[k], y - 0.2) * 64):
			y -= 1.0
		p.global_position = Vector2(at[k], y) * 64
		p.velocity = Vector2.ZERO
		p.locked = false
		if p.rag.active:
			p._stand_up()
		lv.snap_camera()
		await _snap(k, 40 if k != "p6" else 170)
	p.global_position = Vector2(271, 14) * 64
	await _snap("p13", 40)
	while m.hud.talking:
		m.hud.advanced.emit()
		await get_tree().process_frame
	var b := lv.boss as Mother
	for move: String in ["aim", "inhale", "swing", "crouch"]:
		b.position = Vector2(283 * 64, b._floor)
		p.global_position = Vector2(277, 14) * 64
		b._shot = 1
		b.sprite.play({"aim": "windup", "inhale": "inhale", "swing": "windup", "crouch": "slam"}[move])
		b._to(move, 0.3)
		await _snap("q_" + move, 34)
	b._rain = 99.0
	b._lunch()
	await _snap("q_lunch", 58)
	b.take_hit(Vector2.LEFT, 99)
	await _snap("q_cry", 40)
	p.global_position = lv.boyfriend.position - Vector2(100, 0)
	await _snap("q_fim", 60)


func _snap(n: String, wait: int) -> void:
	for i in wait:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://" + n + ".png")


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

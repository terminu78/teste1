extends Node
## Fotografa pontos da fase: godot --path . res://tests/shots.tscn (salva em user://)

func _ready() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	Game.checkpoint = -1
	await _snap("menu", 20)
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
	m.level.player.position = Vector2(164 * 64, 14 * 64)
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
	m.level.player.position = Vector2(187 * 64, 14 * 64)
	await _snap("resgate", 60)
	for i in 5:
		m.hud.advanced.emit()
		await get_tree().process_frame
	await _snap("fim", 20)
	get_tree().quit()


func _snap(n: String, wait: int) -> void:
	for i in wait:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://" + n + ".png")

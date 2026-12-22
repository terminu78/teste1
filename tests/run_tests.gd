extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd

const TEST_SAVE := "user://test_save.json"
const TEST_SETTINGS := "user://test_settings.cfg"
var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_saves().path = TEST_SAVE
	_clear_saves()
	_test_age()
	_test_needs()
	_test_save()
	_test_settings()
	_test_background_pause()
	await _test_character()
	_clear_saves()
	print("%d verificações, %d falhas" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHOU: " + label)


func _test_age() -> void:
	var today := {"year": 2026, "month": 3, "day": 10}
	var R := AgeVerifier.Result
	var cases := [
		[10, 3, 2008, R.APPROVED, "18 anos hoje"], [11, 3, 2008, R.DENIED, "18 amanhã"],
		[1, 1, 1990, R.APPROVED, "adulto"], [1, 1, 2015, R.DENIED, "menor"],
		[31, 4, 1990, R.INVALID, "31 de abril"], [29, 2, 2001, R.INVALID, "não bissexto"],
		[29, 2, 2000, R.APPROVED, "bissexto"], [1, 1, 2030, R.INVALID, "futuro"],
		[1, 1, 1800, R.INVALID, "antigo demais"], [-1, -1, -1, R.INVALID, "campos vazios"],
	]
	for c: Array in cases:
		_check(SelfDeclaredAgeVerifier.evaluate(c[0], c[1], c[2], today) == c[3], c[4])
	var results := []
	var base := AgeVerifier.new()
	base.completed.connect(func(r: int) -> void: results.append(r))
	base.verify(1, 1, 1990)
	_check(results == [R.DENIED], "verificador sem implementação nega")


func _test_settings() -> void:
	var settings := root.get_node("Settings")
	var original_economy: bool = settings.economy_mode
	var original_gate: bool = settings.age_gate_passed
	settings.path = TEST_SETTINGS
	settings.economy_mode = false
	settings.age_gate_passed = false
	settings.set_economy_mode(true)
	_check(Engine.max_fps == 30, "economia limita a 30")
	settings.mark_age_gate_passed()
	settings.load_settings()
	_check(settings.economy_mode and settings.age_gate_passed, "salva e recarrega")
	settings.set_economy_mode(false)
	_check(Engine.max_fps == 60, "normal limita a 60")
	var file := FileAccess.open(TEST_SETTINGS, FileAccess.WRITE)
	file.store_string("[performance]\neconomy_mode=\"x\"\n[age_gate]\npassed_version=\"1\"\n")
	file.close()
	settings.load_settings()
	_check(not settings.economy_mode and not settings.age_gate_passed, "tipos inválidos voltam ao padrão")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	settings.path = settings.DEFAULT_PATH
	settings.economy_mode = original_economy
	settings.age_gate_passed = original_gate


func _test_background_pause() -> void:
	var manager := root.get_node("PerformanceManager")
	manager.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(paused, "pausa em segundo plano")
	manager.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(not paused, "retoma ao voltar")


func _test_character() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var rig: CharacterRig = main.get_node("Stage/Character")
	var idle: IdleAnimator = rig.get_node("IdleAnimator")
	var system: SpringSystem = rig.get_node("SpringSystem")
	idle.set_physics_process(false)
	for node_name: String in ["NeedsSystem", "GameSession"]:
		rig.get_node(node_name).set_process(false)
	system.set_physics_process(false)
	_check(rig.data.validate().is_empty(), "dados válidos")
	_check(rig.data.display_name == "Letícia" and rig.data.age >= 18, "identidade")
	print("Vértices: %d, camadas: %d, molas: %d" % [rig.data.vertex_count(), rig.data.layers.size(), system.springs.size()])
	_test_weights(rig)
	_test_idle(rig, idle)
	_test_springs(rig, idle, system)
	_test_tuning(rig)
	await _test_touch(main, rig, system)
	await _test_items(main, rig)
	await _test_care(main, rig)
	await _test_poses(main, rig)
	_test_rebuild(rig, system)
	main.queue_free()
	await process_frame


func _test_weights(rig: CharacterRig) -> void:
	var sums_ok := true
	for layer in rig.data.layers:
		var mesh := rig.get_mesh(layer.id)
		var weights := CharacterRig.compute_weights(layer, mesh.polygon)
		for i in mesh.polygon.size():
			var total := 0.0
			for bone_id: StringName in weights:
				total += weights[bone_id][i]
			sums_ok = sums_ok and absf(total - 1.0) < 0.001
	_check(sums_ok, "pesos somam 1")
	var binding := BoneBinding.new()
	_check(is_equal_approx(binding.weight_at(Vector2.ZERO), 1.0), "centro solto")
	_check(is_zero_approx(binding.weight_at(Vector2(100, 0))) and is_zero_approx(binding.weight_at(Vector2(300, 0))), "borda presa")
	# A borda da camada do busto não pode se soltar do corpo.
	for layer in rig.data.layers:
		if layer.id == &"torso":
			var mesh := rig.get_mesh(&"torso")
			var torso := CharacterRig.compute_weights(layer, mesh.polygon)[&"torso"]
			var pinned := true
			for i in torso.size():
				var column := i % (layer.grid.x + 1)
				var row := i / (layer.grid.x + 1)
				if row == 0 or row == layer.grid.y or column == 0 or column == layer.grid.x:
					pinned = pinned and torso[i] > 0.95
			_check(pinned, "bordas do busto presas")


func _test_idle(rig: CharacterRig, idle: IdleAnimator) -> void:
	var blinks := 0
	var was := false
	var stable := true
	for i in 60 * 60:
		idle._physics_process(1.0 / 60.0)
		if idle.is_blinking() and not was:
			blinks += 1
		was = idle.is_blinking()
		stable = stable and absf(rig.get_bone(&"torso").scale.y - 1.0) < 0.05
	_check(blinks >= 8 and blinks <= 40, "piscadas em 1 min: %d" % blinks)
	idle._set_lids(1.0)
	_check(rig.get_mesh(&"eyelid_closed_r").visible, "olho fecha por completo")
	idle._set_lids(0.5)
	_check(not rig.get_mesh(&"eyelid_closed_r").visible, "olho volta a abrir")
	_check(stable, "respiração limitada")


func _within_limits(system: SpringSystem) -> bool:
	for spring in system.springs:
		if not spring.offset.is_finite() or not is_finite(spring.angle):
			return false
		if spring.offset.length() > spring.profile.max_offset + 0.01:
			return false
		if absf(rad_to_deg(spring.angle)) > spring.profile.max_rotation + 0.01:
			return false
	return true


func _test_springs(rig: CharacterRig, idle: IdleAnimator, system: SpringSystem) -> void:
	const STEP := 1.0 / 60.0
	system.reset()
	var moved := false
	var bounded := true
	idle.test_sway = true
	for i in 600:
		idle._physics_process(STEP)
		system._physics_process(STEP)
		bounded = bounded and _within_limits(system)
		for spring in system.springs:
			moved = moved or spring.offset.length() > 1.0
	idle.test_sway = false
	_check(moved, "molas reagem ao corpo")
	_check(bounded, "molas dentro dos limites")
	system.reset()
	for spring in system.springs:
		spring.push(Vector2(500, -500))
	for i in 600:
		system._physics_process(STEP)
	var rested := true
	for spring in system.springs:
		rested = rested and spring.offset.length() < 0.05 and absf(spring.angle) < 0.01
	_check(rested, "molas voltam ao repouso")
	system.simulated_tilt = 1.0
	for i in 300:
		system._physics_process(STEP)
	var leaned := true
	for spring in system.springs:
		leaned = leaned and spring.offset.x >= 0.0 and spring.angle <= 0.0
	_check(leaned and _within_limits(system), "inclinação puxa para o mesmo lado")
	system.simulated_tilt = 0.0
	# Todas as combinações extremas dos controles precisam continuar estáveis.
	var profiles := rig.data.spring_profiles()
	var backup := SpringTuningStore.to_text(profiles)
	var stable := true
	for mask in 8:
		for profile in profiles:
			var keys: Array[StringName] = [&"stiffness", &"damping", &"mass"]
			for k in 3:
				var limit := SpringProfile.LIMITS[keys[k]]
				profile.set(keys[k], limit.y if mask & (1 << k) else limit.x)
		system.reset()
		for spring in system.springs:
			spring.push(Vector2(4000, 4000))
		for i in 900:
			system._physics_process(STEP)
			stable = stable and _within_limits(system)
		if mask == 3:
			var energy := 0.0
			for spring in system.springs:
				energy = maxf(energy, spring.velocity.length())
			_check(energy < 1.0, "rigidez extrema não vibra")
	_check(stable, "estável com valores extremos")
	var parsed: Dictionary = JSON.parse_string(backup)
	for profile in profiles:
		for property in SpringProfile.TUNABLE:
			profile.set_checked(property, parsed[String(profile.id)][String(property)])
	system.reset()
	var start := Time.get_ticks_usec()
	for i in 1000:
		idle._physics_process(STEP)
		system._physics_process(STEP)
	print("Custo por passo neste computador: %.3f ms" % ((Time.get_ticks_usec() - start) / 1000000.0))


func _art(x: float, y: float) -> Vector2:
	return (Vector2(x, y) - Vector2(535, 1388)) * 1.08


func _send_touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func _send_drag(point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = point
	root.push_input(event, true)


func _test_touch(main: Node, rig: CharacterRig, system: SpringSystem) -> void:
	var G := GestureRecognizer.Gesture
	var got: Array[int] = []
	var recognizer := GestureRecognizer.new()
	recognizer.recognized.connect(func(g: int) -> void: got.append(g))
	recognizer.press(Vector2.ZERO, &"a", 0.0); recognizer.release(0.1)
	recognizer.press(Vector2.ZERO, &"a", 10.0); recognizer.tick(10.6); recognizer.tick(10.9); recognizer.release(11.0)
	recognizer.press(Vector2.ZERO, &"a", 20.0)
	for i in 21:
		recognizer.move(Vector2(i * 10, 0), &"a", 20.0 + i * 0.05)
	recognizer.release(21.0)
	_check(got == [G.TAP, G.LONG_PRESS, G.STROKE], "toque, longo e carinho")
	got.clear()
	recognizer.press(Vector2.ZERO, &"a", 25.0)
	for i in 4:
		recognizer.move(Vector2(i * -80, 0), &"a", 25.0 + i * 0.03)
	recognizer.release(25.12)
	_check(got == [G.SWIPE] and recognizer.swipe_direction.x < 0.0, "passada rápida")
	got.clear()
	for i in 4:
		recognizer.press(Vector2.ZERO, &"a", 30.0 + i * 0.3); recognizer.release(30.1 + i * 0.3)
	recognizer.press(Vector2.ZERO, &"b", 31.5); recognizer.release(31.6)
	_check(got == [G.TAP, G.TAP, G.TAP, G.REPEATED, G.TAP], "toques repetidos na mesma zona")

	for i in 3:
		await physics_frame
	var touch: TouchSystem = rig.get_node("TouchSystem")
	var mood: MoodState = rig.get_node("MoodState")
	var reactions: ReactionSystem = rig.get_node("ReactionSystem")
	var look: LookController = rig.get_node("LookController")
	var arm: ArmGesture = rig.get_node("ArmGesture")
	# Pontos em pixels do desenho original.
	var spots := {
		Vector2(510, 80): &"hair", Vector2(390, 230): &"hair", Vector2(664, 300): &"hair", Vector2(500, 175): &"forehead",
		Vector2(590, 290): &"cheek", Vector2(472, 310): &"cheek", Vector2(530, 250): &"face", Vector2(648, 670): &"hand",
		Vector2(700, 590): &"hand", Vector2(425, 385): &"shoulder", Vector2(300, 290): &"shoulder", Vector2(560, 595): &"belly",
		Vector2(600, 470): &"chest", Vector2(500, 450): &"chest", Vector2(420, 750): &"hips", Vector2(640, 850): &"hips",
	}
	var expected := {}
	for spot: Vector2 in spots:
		expected[_art(spot.x, spot.y)] = spots[spot]
	for point: Vector2 in expected:
		var zone := touch.zone_at(rig.global_transform * point)
		_check(zone != null and zone.id == expected[point], "zona %s em %s" % [expected[point], point])
	_check(touch.zone_at(rig.global_transform * _art(780, 1100)) == null, "fora do corpo não há zona")

	# Falas: todas existem nas duas línguas.
	var missing := false
	for rule: ReactionRule in rig.data.reactions.touch_rules + rig.data.reactions.refusal_rules + rig.data.reactions.event_rules:
		for key in rule.lines:
			for locale: String in ["pt_BR", "en"]:
				missing = missing or TranslationServer.get_translation_object(locale).get_message(key) == &""
	_check(not missing, "falas traduzidas")
	# Toda combinação tem reação.
	var covered := true
	for zone in rig.data.zones:
		if not zone.intimate:
			for gesture: int in G.values():
				for m: int in [0, 1, 2]:
					for a in [0.0, 29.0, 29.5, 30.0, 100.0]:
						mood.base_mood = m as MoodState.Mood
						mood.affection = a
						covered = covered and reactions.find_rule(zone.id, gesture) != null
	_check(covered, "toda combinação tem reação")
	mood.base_mood = MoodState.Mood.NEUTRAL
	mood.affection = 20.0

	var to_screen := rig.get_global_transform_with_canvas()
	var seen: Array[StringName] = []
	var lines: Array[StringName] = []
	reactions.expression_requested.connect(func(id: StringName) -> void: seen.append(id))
	reactions.line_requested.connect(func(id: StringName) -> void: lines.append(id))
	# Bochecha: deforma, olha para o dedo e volta.
	var cheek := system.find(&"cheek_r")
	_send_touch(to_screen * _art(596, 290), true)
	for i in 30:
		look._physics_process(1.0 / 60.0); system._physics_process(1.0 / 60.0)
	_check(cheek.offset.length() > 4.0 and cheek.offset.x < 0.0, "bochecha cede para dentro")
	_check(look.look.x > 0.05, "olhar segue o dedo")
	_send_touch(to_screen * _art(596, 290), false)
	for i in 240:
		look._physics_process(1.0 / 60.0); system._physics_process(1.0 / 60.0)
	_check(cheek.offset.length() < 0.1 and look.look.length() < 0.02, "bochecha e olhar voltam")
	_check(seen == [&"shy"] and lines.size() == 1, "afeto baixo: tímida")
	mood.affection = 60.0
	_send_touch(to_screen * _art(596, 290), true); _send_touch(to_screen * _art(596, 290), false)
	_check(seen.back() == &"happy", "afeto alto: feliz")
	# Zona íntima: afasta a mão e não move o corpo.
	for spring in system.springs:
		spring.reset()
	seen.clear()
	_send_touch(to_screen * _art(620, 470), true)
	_send_drag(to_screen * _art(600, 480))
	_send_touch(to_screen * _art(600, 480), false)
	_check(arm.is_playing() and seen == [&"teasing"], "zona íntima afasta a mão uma vez")
	_check(system.find(&"bust_r").velocity == Vector2.ZERO, "zona íntima não aciona molas")
	arm.set_physics_process(false)
	var clear := true
	for i in 90:
		arm._physics_process(1.0 / 60.0)
		clear = clear and is_finite(rig.get_bone(&"arm_r").rotation)
	_check(clear and not arm.is_playing() and rig.get_bone(&"arm_r").rotation == 0.0, "braço volta ao lugar")
	# Arrastar de uma zona permitida para uma íntima também é recusado.
	reactions._refusal_wait = 0.0
	_send_touch(to_screen * _art(560, 600), true)
	_send_drag(to_screen * _art(540, 720))
	_check(arm.is_playing(), "arrastar até zona íntima é recusado")
	_send_touch(to_screen * _art(540, 720), false)
	arm._finish()
	# Insistência irrita; cafuné acalma.
	for i in 4:
		_send_touch(to_screen * _art(530, 250), true); _send_touch(to_screen * _art(530, 250), false)
	_check(mood.current() == MoodState.Mood.ANNOYED, "insistir irrita")
	_send_touch(to_screen * _art(420, 75), true)
	touch._recognizer._start_time -= 1.0
	for i in 24:
		_send_drag(to_screen * _art(420 + i * 9, 75))
	_send_touch(to_screen * _art(627, 75), false)
	_check(mood.current() == MoodState.Mood.NEUTRAL, "cafuné acalma")
	# Botão do HUD não pode atravessar para a personagem.
	seen.clear()
	var button: Button = main.get_node("Interface/HUD").get_node("%FpsMode")
	# Coloca o rosto da personagem exatamente atrás do botão.
	var home := rig.position
	rig.global_position += button.get_global_rect().get_center() - to_screen * _art(530, 250)
	await physics_frame
	await physics_frame
	var center := button.get_global_rect().get_center()
	_check(touch.zone_at(center) != null, "há personagem atrás do botão")
	button.set_block_signals(true)
	_send_touch(center, true); _send_touch(center, false)
	_check(seen.is_empty(), "toque em botão não chega à personagem")
	rig.position = home


func _saves() -> Node:
	return root.get_node("SaveManager")


func _clear_saves() -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(TEST_SAVE + suffix):
			DirAccess.remove_absolute(TEST_SAVE + suffix)


func _write(file_path: String, text: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)


func _test_needs() -> void:
	var N := NeedsSystem.Need
	var needs := NeedsSystem.new()
	for need: int in N.values():
		needs.set_value(need, 100.0)
	needs.advance(5 * 3600.0)
	_check(is_equal_approx(needs.value(N.HUNGER), 50.0), "fome cai 50 em 5 h")
	needs.advance(-9999.0)
	needs.advance(NAN)
	_check(is_equal_approx(needs.value(N.HUNGER), 50.0), "tempo negativo ou inválido é ignorado")
	needs.advance(1000 * 3600.0)
	_check(needs.value(needs.lowest()) == 0.0, "para no zero")
	var woke: Array[bool] = []
	needs.woke_up.connect(func() -> void: woke.append(true))
	needs.sleeping = true
	needs.advance(3 * 3600.0)
	_check(needs.sleeping and is_equal_approx(needs.value(N.ENERGY), 50.0), "3 h de sono dão 50 de energia")
	needs.set_value(N.HUNGER, 100.0)
	needs.advance(10 * 3600.0)
	# 3 h dormindo, com queda pela metade, e 7 h acordada.
	_check(woke.size() == 1 and not needs.sleeping and is_equal_approx(needs.value(N.ENERGY), 50.0), "acorda sozinha e volta a gastar")
	_check(is_equal_approx(needs.value(N.HUNGER), 15.0), "fome cai mais devagar no sono")
	needs.free()


func _test_save() -> void:
	var saves := _saves()
	_check(saves.load_game().saved_at == 0, "sem arquivo: jogo novo")
	var data := {"saved_at": 1000, "needs": {"hunger": 33.0, "hygiene": 44.0, "energy": 55.0, "care": 66.0}, "affection": 71.0, "agility": 35.0, "coins": 9, "sleeping": true}
	_check(saves.save_game(data) == OK and saves.load_game() == data, "salva e recarrega")
	data.coins = 10
	saves.save_game(data)
	var good := FileAccess.get_file_as_string(TEST_SAVE)
	for bad: String in ["", "lixo", "{}", good.left(good.length() / 2), good.replace("71", "99"), good.replace("\"version\":1", "\"version\":99")]:
		_write(TEST_SAVE, bad)
		_check(saves.load_game().coins == 9, "arquivo ruim usa o backup")
	saves.save_game(data)
	_check(saves._read(TEST_SAVE + ".bak") != null and saves.load_game().coins == 10, "arquivo ruim não estraga o backup")
	_write(TEST_SAVE, "x")
	_write(TEST_SAVE + ".bak", "y")
	_check(saves.load_game().saved_at == 0, "tudo corrompido: recomeça sem travar")
	var clean: Dictionary = saves.sanitize({"needs": {"hunger": 9e9, "care": "a", "energy": NAN, "hygiene": -5}, "coins": -3, "affection": INF, "sleeping": 1, "saved_at": -7, "extra": 1})
	_check(clean.needs == {"hunger": 100.0, "hygiene": 0.0, "energy": 70.0, "care": 70.0} and clean.coins == 0 and clean.affection == 20.0 and not clean.sleeping and clean.saved_at == 0 and not clean.has("extra"), "valores fora da faixa são corrigidos")
	_check(saves.offline_seconds(1000, 500) == 0 and saves.offline_seconds(1000, 1600) == 600 and saves.offline_seconds(1000, 9999999) == 43200 and saves.offline_seconds(0, 9999) == 0, "relógio adulterado")
	_clear_saves()


func _test_poses(main: Node, rig: CharacterRig) -> void:
	const STEP := 1.0 / 60.0
	var poses: PoseController = rig.get_node("PoseController")
	var agility: AgilitySystem = rig.get_node("AgilitySystem")
	var needs: NeedsSystem = rig.get_node("NeedsSystem")
	var touch: TouchSystem = rig.get_node("TouchSystem")
	var tray: ItemTray = main.get_node("Interface/HUD/Tray")
	var stage: StageLayout = main.get_node("Stage")
	var puppet := poses.puppet
	# Encerra o tremor do teste do travesseiro.
	stage._shake = 0.0
	stage._process(0.0)
	var home := stage.position
	poses.set_physics_process(false)
	tray.show_row(&"pose")
	# De costas e de volta.
	tray.pose_pressed.emit(&"turn")
	_check(poses.moving and not touch.enabled and not poses.go(&"split"), "uma transição por vez")
	poses._tween.custom_step(5.0)
	_check(poses.current == &"back" and puppet.visible and not rig.visible and is_equal_approx(puppet.scale.x, puppet.pose.scale), "vira de costas")
	_check(not rig.get_node("BathController").active and rig.get_node("GameSession")._is_busy(), "outros cuidados esperam")
	puppet.kick(9999.0)
	for i in 600:
		puppet._physics_process(STEP)
	_check(absf(puppet._hair) < 0.1, "cabelo estabiliza")
	_send_touch(Vector2(540, 900), true)
	_send_touch(Vector2(540, 900), false)
	poses._tween.custom_step(5.0)
	_check(poses.current == &"" and rig.visible and rig.scale == Vector2.ONE and touch.enabled and puppet.pose == null, "tocar faz virar de frente")
	# Agilidade.
	agility.restore(0.0)
	tray.pose_pressed.emit(&"split")
	_check(poses.current == &"" and not poses.moving, "espacate começa bloqueado")
	needs.set_value(NeedsSystem.Need.ENERGY, 10.0)
	_check(not poses.stretch() and agility.value == 0.0, "cansada não alonga")
	needs.set_value(NeedsSystem.Need.ENERGY, 100.0)
	var unlocks: Array[bool] = []
	agility.unlocked.connect(func() -> void: unlocks.append(true))
	for round in 10:
		_check(not agility.is_unlocked() and poses.stretch() and not poses.stretch(), "alongamento %d" % round)
		for i in 200:
			poses._physics_process(STEP)
	_check(unlocks.size() == 1 and is_equal_approx(needs.value(NeedsSystem.Need.ENERGY), 50.0) and touch.enabled, "dez alongamentos liberam o espacate")
	agility.add(NAN)
	agility.add(50.0)
	_check(agility.value == 100.0 and unlocks.size() == 1, "libera uma vez só")
	_check(_saves().load_game().agility == 100.0, "agilidade fica salva")
	# Espacate: pés no chão durante toda a descida.
	tray.pose_pressed.emit(&"split")
	poses._tween.custom_step(5.0)
	_check(poses.current == &"split" and puppet.openness == 1.0 and is_equal_approx(stage.zoom, puppet.pose.camera_zoom), "faz o espacate")
	for i in puppet.pose.layers.size():
		var layer := puppet.pose.layers[i]
		if layer.role != PoseLayer.Role.LEG:
			continue
		for step in 11:
			puppet.openness = step / 10.0
			var foot := puppet._nodes[i].transform * (layer.foot - layer.pivot)
			_check(absf(foot.y - (layer.foot.y - puppet.pose.origin.y)) < 8.0, "pé no chão")
		var tip := puppet.to_global(layer.foot - puppet.pose.origin)
		_check(absf(tip.x - root.get_visible_rect().size.x * 0.5) < StageLayout.BASE_SIZE.x * 0.5, "espacate cabe na tela")
	tray.pose_pressed.emit(&"leave")
	poses._tween.custom_step(9.0)
	_check(poses.current == &"" and stage.zoom == 1.0 and stage.position == home and tray.current_row() == &"main" and touch.enabled, "levanta e volta ao normal")


func _test_care(main: Node, rig: CharacterRig) -> void:
	var N := NeedsSystem.Need
	var tray: ItemTray = main.get_node("Interface/HUD/Tray")
	var needs: NeedsSystem = rig.get_node("NeedsSystem")
	var bath: BathController = rig.get_node("BathController")
	var sleep: SleepController = rig.get_node("SleepController")
	var touch: TouchSystem = rig.get_node("TouchSystem")
	# Sem tipo: usa um autoload, que ainda não existe quando este script compila.
	var session: Node = rig.get_node("GameSession")
	var expressions: ExpressionController = rig.get_node("ExpressionController")
	var home := rig.position
	rig.get_node("ArmGesture")._finish()
	needs.set_value(N.HYGIENE, 40.0)
	tray.bath_pressed.emit()
	for i in 3:
		await physics_frame
	_check(bath.active and tray.current_row() == &"bath" and rig.get_mesh(&"torso_bath").visible and not rig.get_mesh(&"jeans").visible, "entra no banho")
	var screen := rig.get_global_transform_with_canvas()
	_check(touch.zone_at(rig.to_global(_art(520, 800))) == null, "banheira tapa o toque")
	# Esponja sobre o maiô não faz nada.
	await _drag_item(tray, tray.catalog.sponge, screen * _art(600, 470))
	_check(bath.soaped() == 0, "esponja ignora zona íntima")
	var spots: Array[Vector2] = []
	for y in range(40, 420, 40):
		for x in range(250, 700, 40):
			spots.append(_art(x, y))
	_send_touch(_slot_center(tray, tray.catalog.sponge), true)
	for spot in spots:
		_send_drag(screen * spot - ItemDrag.LIFT)
	_send_touch(screen * spots[-1], false)
	_check(bath.soaped() == BathController.FOAM_TARGET and needs.value(N.HYGIENE) == 40.0, "ensaboa por completo")
	_send_touch(_slot_center(tray, tray.catalog.shower), true)
	for spot in spots:
		_send_drag(screen * spot - ItemDrag.LIFT)
	_send_touch(screen * spots[-1], false)
	_check(bath.foam_left() == 0 and needs.value(N.HYGIENE) == 100.0, "enxágue deixa limpa")
	tray.bath_pressed.emit()
	await process_frame
	_check(not bath.active and rig.position == home and rig.get_mesh(&"torso").visible and rig.get_mesh(&"jeans").visible and not rig.get_mesh(&"torso_bath").visible, "sai do banho como entrou")
	# Sono.
	needs.set_value(N.ENERGY, 100.0)
	tray.sleep_pressed.emit()
	_check(not sleep.active, "descansada não dorme")
	needs.set_value(N.ENERGY, 10.0)
	tray.sleep_pressed.emit()
	_check(sleep.active and needs.sleeping and expressions.current.id == &"asleep" and tray.current_row() == &"sleep", "dorme")
	_check(touch.zone_at(rig.to_global(_art(530, 250))) == null, "dormindo não recebe toque")
	tray.bath_pressed.emit()
	_check(not bath.active, "não toma banho dormindo")
	# Fecha dormindo e volta 2 h depois.
	session.save()
	var saved: Dictionary = _saves().load_game()
	_check(saved.sleeping and absf(saved.needs.energy - 10.0) < 0.1, "save guarda o sono")
	session._saved_at -= 7200
	session._resume()
	_check(absf(needs.value(N.ENERGY) - 43.33) < 0.2 and sleep.active, "sono continua com o jogo fechado")
	needs.advance(6 * 3600.0)
	_check(not sleep.active and touch.enabled and tray.current_row() == &"main", "acorda descansada")
	# Humor vem das necessidades.
	for need: int in N.values():
		needs.set_value(need, 90.0)
	_check(rig.get_node("MoodState").base_mood == MoodState.Mood.HAPPY, "bem cuidada fica feliz")
	needs.set_value(N.ENERGY, 5.0)
	_check(rig.get_node("MoodState").base_mood == MoodState.Mood.SLEEPY, "cansada fica com sono")


func _test_items(main: Node, rig: CharacterRig) -> void:
	const STEP := 1.0 / 60.0
	var tray: ItemTray = main.get_node("Interface/HUD/Tray")
	var drag: ItemDrag = main.get_node("Interface/ItemDrag")
	var feed: FeedController = rig.get_node("FeedController")
	var expressions: ExpressionController = rig.get_node("ExpressionController")
	var mood: MoodState = rig.get_node("MoodState")
	var reactions: ReactionSystem = rig.get_node("ReactionSystem")
	var pillow: PillowController = rig.get_node("PillowController")
	var fist: FistBump = rig.get_node("FistBump")
	var arm: ArmGesture = rig.get_node("ArmGesture")
	var kiss: KissController = rig.get_node("KissController")
	for node: Node in [feed, expressions, pillow, fist, arm]:
		node.set_physics_process(false)
	mood.calm_down()
	tray.show_row(&"food")
	await process_frame
	var screen := rig.get_global_transform_with_canvas()
	var eaten: Array[StringName] = []
	feed.eaten.connect(func(item: ItemData) -> void: eaten.append(item.id))
	_check(tray.catalog.foods.size() == 8, "oito comidas")
	var needs: NeedsSystem = rig.get_node("NeedsSystem")
	for food in tray.catalog.foods:
		needs.set_value(NeedsSystem.Need.HUNGER, 30.0)
		_check(reactions.rig.data.reactions.event_rules.any(func(r: ReactionRule) -> bool: return r.zones.has(food.eat_event())), "reação para %s" % food.id)
		var slot := _slot_center(tray, food)
		_check(tray.item_at(slot) == food, "bandeja: %s" % food.id)
		_send_touch(slot, true)
		_send_drag(screen * (feed.mouth_point() + Vector2(500, 300)) - ItemDrag.LIFT)
		for i in 20:
			feed._physics_process(STEP)
		_check(feed.openness < 0.1, "boca fechada com comida longe")
		_send_drag(screen * (feed.mouth_point() + Vector2(100, 20)) - ItemDrag.LIFT)
		for i in 20:
			feed._physics_process(STEP)
		_check(feed.openness > 0.9 and expressions.current.id == &"eager" and rig.get_mesh(&"mouth_open").visible, "abre a boca")
		_send_touch(screen * (feed.mouth_point() + Vector2(100, 20)) - ItemDrag.LIFT, false)
		_check(feed.state == FeedController.State.BITE and not drag.sprite.visible, "soltar perto alimenta")
		for i in 150:
			feed._physics_process(STEP)
		_check(eaten.back() == food.id and feed.state == FeedController.State.IDLE, "termina de comer")
		_check(is_equal_approx(needs.value(NeedsSystem.Need.HUNGER), 30.0 + food.nutrition), "comida alimenta")
		_check(is_equal_approx(rig.get_bone(&"mouth").scale.y, 1.0), "boca volta ao normal")
	needs.set_value(NeedsSystem.Need.HUNGER, 100.0)
	await _drag_item(tray, tray.catalog.foods[3], screen * feed.mouth_point())
	_check(eaten.size() == 8 and feed.state == FeedController.State.IDLE, "satisfeita recusa comida")
	needs.set_value(NeedsSystem.Need.HUNGER, 50.0)
	# Soltar longe não alimenta; cancelar no meio também não trava.
	var slot := _slot_center(tray, tray.catalog.foods[1])
	_send_touch(slot, true)
	_send_drag(screen * _art(800, 1000))
	_send_touch(screen * _art(800, 1000), false)
	_check(eaten.size() == 8 and feed.state == FeedController.State.IDLE, "longe da boca não come")
	_send_touch(slot, true)
	_send_drag(screen * (feed.mouth_point() + Vector2(100, 20)) - ItemDrag.LIFT)
	drag.cancel()
	_check(feed.state == FeedController.State.IDLE and drag.item == null, "cancelar limpa o estado")
	tray.show_row(&"main")
	await process_frame

	# Beijos.
	var places: Array[StringName] = []
	kiss.kissed.connect(func(place: StringName) -> void: places.append(place))
	var seen: Array[StringName] = []
	reactions.expression_requested.connect(func(id: StringName) -> void: seen.append(id))
	mood.affection = 20.0
	var lips: Vector2 = feed.mouth_point()
	for target: Vector2 in [_art(600, 290), _art(500, 170), _art(648, 670), lips]:
		await _drag_item(tray, tray.catalog.kiss, screen * target)
	_check(places == [&"cheek", &"forehead", &"hand"], "beijos por lugar; na boca só com afeto")
	mood.affection = 60.0
	await _drag_item(tray, tray.catalog.kiss, screen * lips)
	_check(places.back() == &"lips" and seen.back() == &"kissing", "selinho com afeto")
	reactions._refusal_wait = 0.0
	places.clear()
	await _drag_item(tray, tray.catalog.kiss, screen * _art(600, 470))
	_check(places.is_empty() and seen.back() == &"teasing" and arm.is_playing(), "beijo em zona íntima é recusado")
	arm._finish()

	# Travesseiro: três acertos e ela revida.
	var bust := rig.get_node("SpringSystem").find(&"bust_r") as SpringBone
	bust.reset()
	var countered: Array[bool] = []
	pillow.countered.connect(func() -> void: countered.append(true))
	drag.started.emit(tray.catalog.pillow)
	for i in 3:
		pillow._wait = 0.0
		drag.moved.emit(tray.catalog.pillow, _art(540, 250), Vector2(1500, 0))
	_check(pillow.is_countering() and bust.velocity == Vector2.ZERO, "revida e não aciona o corpo")
	for i in 90:
		pillow._physics_process(STEP)
	_check(countered.size() == 1 and not pillow.sprite.visible, "contra-ataque termina")
	arm._finish()
	pillow._wait = 0.0
	drag.moved.emit(tray.catalog.pillow, _art(540, 250), Vector2(50, 0))
	_check(pillow.hits == 0, "movimento lento não é golpe")

	# Soquinho.
	fist.ask()
	for i in 60:
		arm._physics_process(STEP)
	await physics_frame
	await physics_frame
	var hand := rig.to_local(rig.get_bone(&"forearm_r").to_global(rig.get_tip(&"forearm_r")))
	_check(hand.distance_to(rig.data.fist_point) < 40.0, "ergue a mão até o ponto")
	var bumps: Array[bool] = []
	fist.bumped.connect(func() -> void: bumps.append(true))
	seen.clear()
	_send_touch(screen * hand, true)
	_send_touch(screen * hand, false)
	_check(bumps.size() == 1 and seen == [&"happy"] and reactions.muted_zone.is_empty(), "soquinho conta uma vez")
	for i in 60:
		arm._physics_process(STEP)
	_check(not arm.is_playing(), "braço desce depois do soquinho")
	fist.ask()
	for i in 360:
		fist._physics_process(STEP)
		arm._physics_process(STEP)
	_check(not fist.is_waiting() and not arm.is_playing(), "soquinho expira sozinho")

	# Tapa: ela desvia.
	seen.clear()
	_send_touch(screen * _art(470, 250), true)
	for i in 5:
		_send_drag(screen * _art(470 + i * 32, 250))
	_send_touch(screen * _art(598, 250), false)
	_check(seen == [&"teasing"], "desvia do tapa")
	mood.calm_down()
	expressions.release()

	# Tapinha: só com o modo ligado, afeto alto e limite de repetição.
	var slap: SlapController = rig.get_node("SlapController")
	var touch: TouchSystem = rig.get_node("TouchSystem")
	var slap_bust: SpringBone = rig.get_node("SpringSystem").find(&"bust_l")
	var slaps: Array[StringName] = []
	slap.slapped.connect(func(zone: StringName) -> void: slaps.append(zone))
	slap.set_physics_process(false)
	var chest := screen * Vector2(50.8, -1000.1)
	var hips := screen * Vector2(-16.2, -635.0)
	mood.affection = 90.0
	_send_touch(chest, true)
	_send_touch(chest, false)
	_check(slaps.is_empty() and not touch.slap_mode, "sem o modo, zona íntima só recusa")
	slap.set_active(true)
	_check(touch.slap_mode, "modo de tapa liga o toque")
	_send_touch(chest, true)
	_send_touch(chest, false)
	_check(slaps == [&"chest"], "tapa no busto com afeto")
	_check(slap_bust.limit_scale > 1.0 and slap_bust.velocity.length() > 0.0, "tapa balança as molas")
	slap_bust.overshoot(99.0)
	_check(slap_bust.limit_scale == SpringBone.MAX_LIMIT_SCALE, "alargamento tem teto")
	for i in 120:
		slap_bust.step(STEP, Vector2.ZERO)
	_check(is_equal_approx(slap_bust.limit_scale, 1.0) and slap_bust.offset.length() <= slap_bust.profile.max_offset + 0.01, "volta ao limite normal")
	slap._wait = 0.0
	_send_touch(hips, true)
	_send_touch(hips, false)
	_check(slaps == [&"chest", &"hips"], "tapa no quadril")
	slap._wait = 0.0
	for i in SlapController.LIMIT - 1:
		slap.set_active(true)
		slap._wait = 0.0
		_send_touch(chest, true)
		_send_touch(chest, false)
	_check(not slap.active and slaps.size() <= SlapController.LIMIT + 2, "excesso de tapas encerra o modo")
	mood.calm_down()
	slap._times.clear()
	slap._wait = 0.0
	mood.affection = 20.0
	slaps.clear()
	slap.set_active(true)
	_send_touch(chest, true)
	_send_touch(chest, false)
	_check(slaps.is_empty() and not slap.active and not touch.slap_mode, "sem afeto recusa e desliga")
	slap.set_active(true)
	tray.show_row(&"main")
	_check(not slap.active, "sair da linha Brincar desliga o modo")
	mood.affection = 50.0
	mood.calm_down()
	expressions.release()

	# Travessuras: cada uma irrita; passando do limite, ela revida e emburra.
	var prank: PrankController = rig.get_node("PrankController")
	var springs_sys: SpringSystem = rig.get_node("SpringSystem")
	prank.set_physics_process(false)
	var face := Vector2(10.8, -1216.0)
	var pranked: Array[ItemData.Kind] = []
	prank.pranked.connect(func(kind: ItemData.Kind) -> void: pranked.append(kind))
	mood.calm_down()
	mood.affection = 90.0
	drag.dropped.emit(tray.catalog.mallet, Vector2(900, -300), Vector2.ZERO)
	_check(pranked.is_empty(), "travessura fora do corpo não conta")
	drag.dropped.emit(tray.catalog.mallet, face, Vector2(800, 0))
	_check(pranked == [ItemData.Kind.MALLET] and mood.current() == MoodState.Mood.ANNOYED, "marreta irrita")
	drag.dropped.emit(tray.catalog.pie, face, Vector2.ZERO)
	drag.dropped.emit(tray.catalog.bucket, face, Vector2.ZERO)
	_check(prank._splat != null and rig.modulate != Color.WHITE or prank._wet_tween != null, "torta e água deixam marca")
	drag.dropped.emit(tray.catalog.anvil, face, Vector2.ZERO)
	_check(prank.is_sulking() and is_equal_approx(mood.affection, 88.0), "muita travessura: revide e bico")
	var before := pranked.size()
	drag.dropped.emit(tray.catalog.mallet, face, Vector2.ZERO)
	_check(pranked.size() == before, "emburrada, recusa travessuras")
	prank._sulk = 0.0
	rig.modulate = Color.WHITE

	# Agarrar: segura a parte, as molas seguem o dedo e voltam ao soltar.
	var grab: GrabController = rig.get_node("GrabController")
	grab.set_physics_process(false)
	mood.calm_down()
	mood.affection = 90.0
	grab.set_active(true)
	_check(touch.grab_mode and not slap.active, "modo de agarrar liga")
	var fringe := springs_sys.find(&"fringe")
	var hair_spot := Vector2(-21.6, -1401.8)
	_send_touch(screen * hair_spot, true)
	_send_drag(screen * (hair_spot + Vector2(60, 0)))
	_check(fringe != null and fringe.target.length() > 0.0, "cabelo acompanha o dedo")
	_send_touch(screen * (hair_spot + Vector2(60, 0)), false)
	_check(fringe.target == Vector2.ZERO, "soltar libera a mola")
	mood.affection = 20.0
	_send_touch(chest, true)
	_send_touch(chest, false)
	_check(not grab.active and not touch.grab_mode, "sem afeto não agarra o busto e desliga")

	# Danças: gastam energia e exigem afeto.
	var dance: DanceController = rig.get_node("DanceController")
	dance.set_physics_process(false)
	mood.calm_down()
	mood.affection = 90.0
	needs.set_value(NeedsSystem.Need.ENERGY, 80.0)
	_check(dance.start(&"samba") and dance.active and dance.style == &"samba", "samba começa")
	dance.stop(true)
	_check(not dance.active and is_equal_approx(needs.value(NeedsSystem.Need.ENERGY), 72.0), "dança gasta energia")
	mood.affection = 20.0
	_check(not dance.start(&"ballet"), "sem afeto não dança")
	mood.affection = 90.0

	# Tinta e campos pintados.
	var body_paint: BodyPaint = rig.get_node("BodyPaint")
	var spot := Vector2(0, -1000)
	var square := PackedVector2Array([spot + Vector2(-60, -60), spot + Vector2(60, -60), spot + Vector2(60, 60), spot + Vector2(-60, 60)])
	body_paint.stamp_paint(spot, 30.0, Color.RED, 1.0, false)
	_check(body_paint.pick_color(spot).r > 0.9 and body_paint.pick_color(spot).g < 0.1, "pincel pinta")
	body_paint.push_undo()
	body_paint.stamp_paint(spot, 30.0, Color.RED, 1.0, true)
	_check(body_paint.pick_color(spot).a == 0.0, "borracha apaga")
	_check(body_paint.undo() and body_paint.pick_color(spot).a > 0.0, "desfazer restaura")
	body_paint.cut_polygon(square)
	_check(body_paint.pick_color(spot).a == 0.0, "tesoura apaga o laço")
	body_paint.stamp_props(spot, 40.0, BodyPaint.Prop.VOID, 1.0, 1.0)
	_check(body_paint.is_void(spot) and touch.zone_at(rig.to_global(spot)) == null, "vazio deixa o toque passar")
	var swallowed: Array[StringName] = []
	body_paint.swallowed.connect(func(item: ItemData, _p: Vector2) -> void: swallowed.append(item.id))
	body_paint.stamp_props(spot, 40.0, BodyPaint.Prop.CLEAR, 1.0, 1.0)
	body_paint.stamp_props(spot, 40.0, BodyPaint.Prop.SUCTION, 1.0, 1.0)
	_check(body_paint.judge_drop(tray.catalog.pie, spot).is_empty() and swallowed == [&"pie"], "sucção engole o item")
	body_paint.stamp_props(spot, 40.0, BodyPaint.Prop.CLEAR, 1.0, 1.0)
	body_paint.stamp_props(spot, 40.0, BodyPaint.Prop.REPEL, 1.0, 1.0)
	_check(body_paint.judge_drop(tray.catalog.pie, spot).is_empty() and swallowed.size() == 1, "repulsão rebate o item")
	body_paint.stamp_props(spot, 40.0, BodyPaint.Prop.CLEAR, 1.0, 1.0)
	_check(body_paint.judge_drop(tray.catalog.pie, spot).has("point"), "sem campo o item cai normal")
	body_paint.stamp_paint(spot, 30.0, Color.BLUE, 1.0, false)
	_check(body_paint.save_slot(3) == OK, "salva a personagem")
	body_paint.clear()
	_check(body_paint.pick_color(spot).a == 0.0, "limpar apaga")
	var load_error := body_paint.load_slot(3)
	_check(load_error == OK and body_paint.pick_color(spot).b > 0.9, "carrega a personagem")
	for suffix in [".json", "_paint.png", "_props.png"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://custom/slot3" + suffix))
	body_paint.clear()

	# Minigame dos gatos: pose registrada e regra de pegar.
	_check(rig.data.poses.has(&"all_fours"), "pose de quatro registrada")
	_check(CatchGame.is_caught(500.0, 500.0 + CatchGame.CATCH_HALF) and not CatchGame.is_caught(500.0, 500.0 + CatchGame.CATCH_HALF + 1.0), "área de pegar do gato")

	# Celular: fotos dão ciúmes; na terceira, ela briga.
	var phone: PhoneUi = main.get_node("Interface/PhoneUi")
	prank._sulk = 0.0
	mood.calm_down()
	phone.open()
	_check(phone.is_open and not tray.visible, "abre o celular")
	phone._view(1)
	phone._view(2)
	_check(is_equal_approx(phone.suspicion, 2.0) and phone.is_open, "fotos aumentam a suspeita")
	phone._view(3)
	_check(not phone.is_open and tray.visible and prank.is_sulking() and is_equal_approx(mood.affection, 85.0), "ela briga e toma o celular")
	phone.open()
	_check(not phone.is_open, "emburrada, o celular fica com ela")
	prank._sulk = 0.0
	mood.affection = 50.0
	mood.calm_down()
	mood.affection = 50.0
	mood.calm_down()
	expressions.release()


func _slot_center(tray: ItemTray, item: ItemData) -> Vector2:
	for slot: Button in tray._slots:
		if tray._slots[slot] == item:
			return slot.get_global_rect().get_center()
	return Vector2.ZERO


func _drag_item(tray: ItemTray, item: ItemData, target: Vector2) -> void:
	_send_touch(_slot_center(tray, item), true)
	_send_drag(target - ItemDrag.LIFT)
	_send_touch(target - ItemDrag.LIFT, false)
	await process_frame


func _test_tuning(rig: CharacterRig) -> void:
	var store := SpringTuningStore.new()
	store.path = "user://test_tuning.json"
	var profile := SpringProfile.new()
	profile.id = &"x"
	var list: Array[SpringProfile] = [profile]
	profile.stiffness = 77.0
	_check(store.save(list) == OK, "salva ajuste")
	profile.stiffness = 10.0
	store.load_into(list)
	_check(is_equal_approx(profile.stiffness, 77.0), "recarrega ajuste")
	for bad: String in ["{{{", "[]", "{\"x\": 3}", "{\"x\": {\"stiffness\": \"a\", \"script\": 1}}", "{\"x\": {\"mass\": -9, \"damping\": 1e99}}"]:
		var file := FileAccess.open(store.path, FileAccess.WRITE)
		file.store_string(bad)
		file.close()
		store.load_into(list)
	_check(is_equal_approx(profile.stiffness, 77.0) and is_equal_approx(profile.mass, 0.2) and is_equal_approx(profile.damping, 40.0), "ajuste corrompido é ignorado ou limitado")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store.path))
	_check(rig.data.spring_profiles().size() == 8, "8 perfis de mola")


func _test_rebuild(rig: CharacterRig, system: SpringSystem) -> void:
	var nodes := rig.get_child_count()
	var springs := system.springs.size()
	_check(rig.build(rig.data) and rig.get_child_count() == nodes and system.springs.size() == springs, "remontar não duplica")
	# Troca de PNG por região de um atlas, sem mudar código.
	var swapped: CharacterData = rig.data.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	var atlas := AtlasTexture.new()
	atlas.atlas = ImageTexture.create_from_image(Image.create_empty(64, 64, false, Image.FORMAT_RGBA8))
	atlas.region = Rect2(32, 16, 8, 8)
	swapped.layers[0].texture = atlas
	_check(rig.build(swapped), "aceita outro PNG")
	_check(rig.get_mesh(swapped.layers[0].id).uv[0] == Vector2(32, 16), "UV respeita o atlas")
	swapped.layers[0].base_bone = &"inexistente"
	_check(not swapped.validate().is_empty(), "osso inexistente é recusado")

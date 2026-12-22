extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd

const TEST_SETTINGS := "user://test_settings.cfg"
var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_age()
	_test_settings()
	_test_background_pause()
	await _test_character()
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
	system.set_physics_process(false)
	_check(rig.data.validate().is_empty(), "dados válidos")
	_check(rig.data.display_name == "Letícia" and rig.data.age >= 18, "identidade")
	print("Vértices: %d, camadas: %d, molas: %d" % [rig.data.vertex_count(), rig.data.layers.size(), system.springs.size()])
	_test_weights(rig)
	_test_idle(rig, idle)
	_test_springs(rig, idle, system)
	_test_tuning(rig)
	await _test_touch(main, rig, system)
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
		recognizer.move(Vector2(i * 10, 0), &"a")
	recognizer.release(21.0)
	_check(got == [G.TAP, G.LONG_PRESS, G.STROKE], "toque, longo e carinho")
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
	for rule: ReactionRule in rig.data.reactions.touch_rules + rig.data.reactions.refusal_rules:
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

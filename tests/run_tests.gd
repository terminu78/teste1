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
		if layer.id == &"bust":
			var mesh := rig.get_mesh(&"bust")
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

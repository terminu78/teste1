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
	_check(rig.data.validate().is_empty(), "dados válidos")
	_check(rig.vertex_count > 0 and rig.vertex_count <= 1500, "até 1500 vértices")
	print("Vértices: %d, camadas: %d" % [rig.vertex_count, rig.data.layers.size()])
	for id: StringName in [&"torso", &"head", &"eyelid_l", &"eyelid_r", &"bust", &"thigh_l", &"hair_back", &"mouth"]:
		_check(rig.get_layer(id) != null, "camada " + id)
	var bad := false
	for polygon: Polygon2D in rig.find_children("*", "Polygon2D", true, false):
		bad = bad or Geometry2D.triangulate_polygon(polygon.polygon).is_empty()
	_check(not bad, "polígonos sem autointerseção")
	var idle: IdleAnimator = rig.get_node("IdleAnimator")
	idle.set_process(false)
	var blinks := 0
	var was := false
	var stable := true
	for i in 60 * 60:
		# Inclui engasgos para simular FPS baixo.
		idle._process(2.0 if i % 500 == 0 else 1.0 / 60.0)
		if idle.is_blinking() and not was:
			blinks += 1
		was = idle.is_blinking()
		stable = stable and absf(rig.get_layer(&"torso").scale.y - 1.0) < 0.05
	_check(blinks >= 8 and blinks <= 40, "piscadas em 1 min: %d" % blinks)
	_check(stable, "respiração limitada")
	var nodes := rig.get_child_count()
	_check(rig.build(rig.data) and rig.get_child_count() == nodes, "remontar não duplica")
	_check(rig.get_node_or_null("IdleAnimator") != null, "remontar preserva o animador")
	# Troca de forma por PNG, sem mudar código.
	var swapped: CharacterData = rig.data.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	swapped.layers[0].texture = ImageTexture.create_from_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	_check(rig.build(swapped) and rig.get_layer(swapped.layers[0].id).get_child(0) is Sprite2D, "PNG substitui a forma")
	main.queue_free()
	await process_frame

extends SceneTree
## godot --headless --path . --script res://tests/physics_tests.gd

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FALHOU: ", msg)


func _init() -> void:
	test_layers()
	test_fall()
	test_groups()
	test_joint()
	test_stiffness()
	test_overlap_start()
	test_attach_and_locked()
	test_stack()
	test_bake()
	test_roundtrip()
	perf()
	print("FÍSICA RESULTADO: ", "OK" if fails == 0 else "%d falhas" % fails)
	quit(1 if fails else 0)


func proj(len := 48, fps := 24) -> AnimProject:
	var p := AnimProject.create_default()
	p.clips[0].length = len
	p.clips[0].fps = fps
	p.layers[0].collision_group = 1
	return p


func add(p: AnimProject, id: String, pos: Vector2, phys := true, size := Vector2(100, 100), parent := "") -> Piece:
	var x := Piece.new()
	x.id = id
	x.size = size
	x.pivot = size * 0.5
	x.pos = pos
	x.physics = phys
	x.parent_id = parent
	p.add_piece(x)
	return x


func run(p: AnimProject, frames: int) -> Dictionary:
	var w := PhysicsWorld.new()
	var e := w.setup(p, p.clips[0], 0)
	check(e == "", e)
	for i in frames:
		w.step_frame()
	var out := {}
	w.pose(out)
	for id in out:
		check((out[id] as Transform2D).is_finite(), "pose finita")
	return out


func test_layers() -> void:
	var p := proj()
	add(p, "a", Vector2.ZERO)
	var l1 := p.layers[0].id
	check(not p.remove_layer(l1), "não apaga a última camada")
	var l2 := p.add_layer("B").id
	check(p.set_piece_layer("a", l2) and not p.set_piece_layer("a", "nada"), "trocar de camada")
	add(p, "b", Vector2.ZERO)
	check(Array(p.draw_order()) == ["b", "a"], "camada da frente por cima")
	check(p.move_layer(l2, -1) and Array(p.draw_order()) == ["a", "b"], "reordenar")
	check(not p.move_layer(l2, -1), "não passa do limite")
	p.layers[0].visible = false
	check(Array(p.draw_order()) == ["b"], "ocultar")
	p.layers[0].locked = true
	check(p.is_piece_locked("a") and not p.is_piece_locked("b"), "travar")
	check(p.remove_layer(l2) and p.pieces["a"].layer_id == l1, "peças vão para a vizinha")


func test_fall() -> void:
	var p := proj()
	p.physics.bounce = 0.0
	add(p, "a", Vector2(300, 100))
	var early := run(p, 6) # 0,25 s: 1/2 g t² = 46,9 px
	check(absf(early["a"].origin.y - 146.9) < 4.0, "queda livre %s" % early["a"].origin)
	var o := run(p, 48)
	check(absf(o["a"].origin.y - 670) < 1.0 and absf(o["a"].get_rotation()) < 0.01, "para no chão %s" % o["a"])
	p.physics.bounds = PhysicsSettings.Bounds.NONE
	check(run(p, 48)["a"].origin.y > 1000, "sem limites cai para sempre")
	# quique devolve altura, sem ganhar energia
	p.physics.bounds = PhysicsSettings.Bounds.FLOOR
	p.physics.bounce = 1.0
	var w := PhysicsWorld.new()
	w.setup(p, p.clips[0], 0)
	var top := 9999.0
	for i in 47:
		w.step_frame()
		var d := {}
		w.pose(d)
		if i > 25:
			top = minf(top, d["a"].origin.y)
	check(top > 95 and top < 250, "quique volta sem ganhar energia %s" % top)


func test_groups() -> void:
	var p := proj()
	p.physics.bounce = 0.0
	add(p, "base", Vector2(300, 500), false, Vector2(400, 40))
	var a := add(p, "a", Vector2(300, 200))
	check(absf(run(p, 48)["a"].origin.y - 430) < 1.0, "mesma camada/grupo: apoia na base")
	var l2 := p.add_layer("B")
	a.layer_id = l2.id
	l2.collision_group = 2
	check(run(p, 48)["a"].origin.y > 600, "grupo diferente: atravessa")
	l2.collision_group = 1
	check(absf(run(p, 48)["a"].origin.y - 430) < 1.0, "camadas distintas, mesmo grupo: colide")
	p.layers[0].collision_group = 0
	l2.collision_group = 0
	check(run(p, 48)["a"].origin.y > 600, "grupo 0 nunca colide")
	# base animada empurra
	p.layers[0].collision_group = 1
	l2.collision_group = 1
	p.clips[0].set_key("base", "y", 24, 500.0)
	p.clips[0].set_key("base", "y", 47, 300.0)
	check(absf(run(p, 47)["a"].origin.y - 230) < 12.0, "base animada levanta a peça")


func test_joint() -> void:
	var p := proj()
	add(p, "m", Vector2(400, 200), false)
	var s := add(p, "s", Vector2(50, 0), true, Vector2(200, 30), "m")
	s.pivot = Vector2(0, 15)
	for f in [5, 20, 47]:
		check(run(p, f)["s"].origin.distance_to(Vector2(450, 200)) < 1.0, "âncora presa ao master")
	# corrente de 6 peças
	var prev := "s"
	for i in 6:
		var k := add(p, "c%d" % i, Vector2(200 if i == 0 else 60, 0) , true, Vector2(60, 20), prev)
		k.pivot = Vector2(0, 10)
		if i == 0: k.pos = Vector2(200, 0)
		prev = k.id
	var o := run(p, 47)
	for i in range(1, 6):
		var end: Vector2 = o["c%d" % (i - 1)] * Vector2(60, 0)
		check(end.distance_to(o["c%d" % i].origin) < 2.0, "corrente unida %d: %s" % [i, end.distance_to(o["c%d" % i].origin)])
	s.loose = true
	check(run(p, 40)["s"].origin.y > 400, "peça solta cai")


func test_stiffness() -> void:
	var p := proj()
	add(p, "m", Vector2(400, 200), false)
	var s := add(p, "s", Vector2(50, 0), true, Vector2(200, 30), "m")
	s.pivot = Vector2(0, 15)
	s.stiffness = 1.0
	var firm := absf(run(p, 47)["s"].get_rotation())
	s.stiffness = 0.3
	var soft := absf(run(p, 47)["s"].get_rotation())
	check(firm < 0.1, "firme quase não cede %s" % firm)
	check(soft > firm * 2.0, "mole cede mais %s" % soft)


func test_overlap_start() -> void:
	var p := proj()
	p.physics.gravity = 0.0
	add(p, "a", Vector2(300, 300))
	add(p, "b", Vector2(320, 310))
	var o := run(p, 24)
	check(o["a"].origin.distance_to(Vector2(300, 300)) < 0.01, "sobrepostas no início não explodem")


func test_attach_and_locked() -> void:
	var p := proj()
	var a := add(p, "a", Vector2(300, 100))
	add(p, "h", Vector2(20, -40), false, Vector2(20, 20), "a")
	var o := run(p, 20)
	check((o["a"] * Vector2(20, -40)).distance_to(o["h"].origin) < 0.01, "slave sem física acompanha o master que cai")
	p.layers[0].locked = true
	check(run(p, 20)["a"].origin == a.pos, "camada travada não simula")
	p.layers[0].locked = false
	a.scl = Vector2.ZERO
	run(p, 10) # escala zero não pode gerar NaN


func test_stack() -> void:
	var p := proj(120)
	p.physics.bounce = 0.0
	for i in 5:
		add(p, "k%d" % i, Vector2(600 + i * 3, 660 - i * 102))
	var o := run(p, 119)
	for i in 5:
		check(absf(o["k%d" % i].origin.y - (670 - i * 100)) < 4.0, "pilha estável %d %s" % [i, o["k%d" % i].origin])


func test_bake() -> void:
	var p := proj()
	add(p, "m", Vector2(400, 200), false).rot = 0.4
	p.pieces["m"].scl = Vector2(-1.5, 1.5) # espelhado
	var s := add(p, "s", Vector2(50, 0), true, Vector2(120, 30), "m")
	s.pivot = Vector2(0, 15)
	add(p, "livre", Vector2(700, 100)).rot = 0.7
	add(p, "esp", Vector2(1000, 100)).scl = Vector2(-1, 1)
	var c := p.clips[0]
	c.set_key("s", "r", 0, 0.0)
	c.set_key("s", "r", 5, 0.5)
	c.set_key("s", "r", 30, 1.0)
	var b := PhysicsBaker.new()
	check(b.begin(p, c, 5) == "", "bake começa")
	while not b.step(5.0):
		pass
	check(c.track("s", "r").times.size() == 3, "simular não altera o projeto")
	check(b.apply() == "", "bake aplica")
	check(c.track("s", "r").sample(0, 9) == 0.0, "chaves anteriores preservadas")
	var w := PhysicsWorld.new()
	var p0 := AnimProject.from_dict(p.to_dict())["project"] as AnimProject
	check(p0 != null, "projeto gravado é válido")
	# a animação gravada reproduz a simulação
	var ref := PhysicsBaker.new()
	var q := proj()
	q.assign(p0)
	q.clips[0].tracks.clear()
	q.clips[0].set_key("s", "r", 0, 0.0)
	q.clips[0].set_key("s", "r", 5, 0.5)
	q.clips[0].set_key("s", "r", 30, 1.0)
	check(w.setup(q, q.clips[0], 5) == "", "ref")
	var rig := Rig.new()
	rig.rebuild(p)
	var worst := 0.0
	for f in range(5, 48):
		var sim := {}
		var anim := {}
		w.pose(sim)
		rig.solve(p, c, f, anim)
		for id in sim:
			for corner: Vector2 in [Vector2.ZERO, Vector2(60, 0), Vector2(0, 40)]:
				worst = maxf(worst, (sim[id] * corner).distance_to(anim[id] * corner))
		w.step_frame()
	check(worst < 3.0, "chaves reproduzem a simulação (erro %.2f px)" % worst)
	print("  erro da gravação: %.2f px; chaves de livre.y: %d de 43" % [worst, c.track("livre", "y").times.size()])
	check(PhysicsBaker.simplify(PackedFloat32Array([0, 1, 2, 3]), 0.1) == PackedInt32Array([0, 3]), "simplifica reta")
	var none := PhysicsBaker.new()
	var e := proj()
	check(none.begin(e, e.clips[0], 0) != "", "sem peças com física avisa")
	# prévia == gravação
	var w1 := PhysicsWorld.new()
	var w2 := PhysicsWorld.new()
	w1.setup(q, q.clips[0], 0)
	w2.setup(q, q.clips[0], 0)
	for i in 10: w1.step_frame()
	while w2._ticks < w1._ticks: w2.advance(0.0043)
	var o1 := {}
	var o2 := {}
	w1.pose(o1)
	w2.pose(o2)
	check(o1 == o2, "prévia e gravação idênticas")


func test_roundtrip() -> void:
	var p := proj()
	var a := add(p, "a", Vector2.ZERO)
	a.loose = true
	a.stiffness = 0.5
	p.physics.gravity = -200
	var d: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	var q: AnimProject = AnimProject.from_dict(d)["project"]
	check(q.pieces["a"].loose and q.pieces["a"].stiffness == 0.5 and q.physics.gravity == -200.0, "salva ajustes")
	d["physics"] = {"g": 1e30, "bounce": "x", "bounds": 99}
	d["pieces"][0]["stiff"] = -5
	q = AnimProject.from_dict(d)["project"]
	check(q.physics.gravity == 5000.0 and q.physics.bounce == 0.2 and q.physics.bounds == 2 and q.pieces["a"].stiffness == 0.0, "limita valores do arquivo")
	d.erase("physics")
	check(AnimProject.from_dict(d)["project"] != null, "projeto antigo abre")
	for i in 70:
		add(p, "z%d" % i, Vector2.ZERO)
	check(PhysicsWorld.new().setup(p, p.clips[0], 0) != "", "limite de peças com física")


func perf() -> void:
	for n in [12, 30, 64]:
		var p := proj(240)
		for i in n:
			add(p, "k%d" % i, Vector2(60 + (i % 10) * 115, 600 - (i / 10) * 95), true, Vector2(80, 80))
		var w := PhysicsWorld.new()
		w.setup(p, p.clips[0], 0)
		var t := Time.get_ticks_usec()
		for i in 48:
			w.step_frame()
		print("  %d peças colidindo: %.2f ms por quadro de 60 FPS (neste computador)" % [n, (Time.get_ticks_usec() - t) / 1000.0 / 120.0])

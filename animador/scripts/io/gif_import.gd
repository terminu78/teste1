class_name GifImport
extends RefCounted
## GIF -> uma peça com vários quadros (Piece.frames) e uma chave por troca de quadro.

const MAX_PIXELS := 48 * 1000 * 1000 # soma dos quadros: é o que ocupa a memória de vídeo


## Quadros por segundo que representa as durações: quase todo GIF usa uma só.
static func fps_of(delays: PackedInt32Array) -> int:
	var seen := {}
	for d in delays:
		var v := d if d > 1 else 10 # 0 e 1: os navegadores também usam 10
		seen[v] = seen.get(v, 0) + 1
	var best := 10
	for v in seen:
		if seen[v] > seen.get(best, 0) or (seen[v] == seen.get(best, 0) and v < best):
			best = v
	return clampi(roundi(100.0 / best), 1, DocOps.MAX_FPS)


## Lê tudo e grava as imagens. `step` é chamado entre os quadros com a fração pronta
## pode esperar a tela e responde se deve continuar. Retorna {"frames", "starts" (s), "time" (s), "size", "fps", "cut"} ou {"error"}.
static func read(project: AnimProject, dir: String, bytes: PackedByteArray, step: Callable) -> Dictionary:
	var g := GifReader.new()
	var err := g.open(bytes)
	if err != "":
		return {"error": err}
	var room := MAX_PIXELS / (2 if OS.has_feature("web") else 1) # celular tem menos memória
	var k := minf(1.0, sqrt(float(room) / (float(g.size.x) * g.size.y * g.count)))
	var size := Vector2i((Vector2(g.size) * k).round()).max(Vector2i.ONE)
	var files: Array[String] = []
	var starts := PackedFloat32Array()
	var time := 0.0
	var before := PackedByteArray()
	var i := 0
	while i < g.count:
		var img := g.next()
		if img == null:
			break
		var raw := img.get_data()
		if raw != before: # quadro repetido só aumenta a duração do anterior
			before = raw
			if size != g.size:
				img = img.duplicate()
				img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
			var rel := "images/%s.png" % project.new_id("q")
			if ProjectIO.save_image(dir, rel, img) != OK:
				return {"error": "Falha ao gravar as imagens. Falta espaço?"}
			files.append(rel)
			starts.append(time)
		time += (g.delays[i] if g.delays[i] > 1 else 10) / 100.0
		i += 1
		if not await step.call(float(i) / g.count):
			return {"error": "Cancelado"}
	if files.is_empty():
		return {"error": "Não consegui ler esse GIF"}
	return {"frames": files, "starts": starts, "time": time, "size": size, "fps": fps_of(g.delays),
		"cut": i >= Limits.MAX_GIF_FRAMES or i < g.count}


## Cria a peça. Num projeto vazio a folha, a duração e o FPS passam a ser os do GIF.
static func add(project: AnimProject, clip: AnimClip, res: Dictionary, name: String, layer: String, z: int) -> Piece:
	var p := Piece.new()
	p.id = project.new_id("p")
	p.name = Limits.clean_name(name, "GIF")
	p.frames.assign(res["frames"])
	p.image = p.frames[0]
	p.size = Vector2(res["size"])
	p.pivot = p.size * 0.5
	p.layer_id = layer
	p.z = z
	var time: float = res["time"]
	if project.pieces.is_empty() and project.photo == "" and project.blocks.is_empty():
		var up := 1.0
		while minf(p.size.x, p.size.y) * up < 480.0 and up < 8.0: # pixel art pequeno: aumenta por inteiro
			up += 1.0
		DocOps.resize_canvas(project, Vector2i(p.size * up), false)
		clip.tracks.clear()
		clip.fps = res["fps"]
		clip.length = clampi(roundi(time * clip.fps), 1, Limits.MAX_FRAMES)
	var fit := Vector2(project.canvas) / p.size
	p.scl = Vector2.ONE * minf(fit.x, fit.y)
	p.pos = Vector2(project.canvas) * 0.5
	if not project.add_piece(p):
		return null
	set_keys(clip, p, res["starts"], time)
	return p


## Repete o GIF até o fim da animação. Se ela for mais curta, aumenta para caber uma volta.
static func set_keys(clip: AnimClip, p: Piece, starts: PackedFloat32Array, time: float) -> void:
	var one := maxi(1, roundi(time * clip.fps))
	clip.length = clampi(maxi(clip.length, one), 1, Limits.MAX_FRAMES)
	if starts.size() < 2:
		return
	var turn := 0
	while turn * one < clip.length:
		for i in starts.size():
			var f := turn * one + roundi(starts[i] * clip.fps)
			if f < clip.length and f < (turn + 1) * one:
				clip.set_key(p.id, "i", f, i, Track.Interp.STEP)
		turn += 1

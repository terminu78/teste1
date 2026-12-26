class_name SceneBuild
extends RefCounted
## Transforma o resultado do SceneSplit em peças: a personagem (no lugar da peça
## original, com as chaves dela) e o cenário, com o buraco preenchido.

const LAYER := "Cenário"


## O cenário também se mexe (água, luzes, câmera)?
static func scene_moves(s: SceneSplit) -> bool:
	if s.count < 2:
		return false
	if not s.still:
		return true
	var n := 0
	var all := 0
	for f in range(0, s.count, maxi(1, s.count / 8)):
		var m := s.mask(f)
		var img := s._small[f]
		for i in m.size():
			var x := i % s.w # longe da personagem e onde a chapa mostra mesmo o cenário
			if m[i] < -0.5 and s._body[i] < -0.5 and s._sure[i] > 40 and x > 1 and x < s.w - 2 \
					and m[i - 2] < 0.0 and m[i + 2] < 0.0 and m[maxi(i - s.w * 2, 0)] < 0.0 and m[mini(i + s.w * 2, m.size() - 1)] < 0.0:
				all += 1
				n += 1 if SceneSplit._far(img, s._plate, i) > s._limit * 1.5 else 0
	return n > all * 0.004


## `step(fração)` pode esperar a tela. Só mexe no projeto no fim, se tudo deu certo.
static func build(project: AnimProject, dir: String, id: String, s: SceneSplit, with_scene: bool, step: Callable) -> Dictionary:
	var src: Piece = project.pieces[id]
	var full := Rect2i(Vector2i.ZERO, s.size)
	var lo := Vector2i(s.w, s.h)
	var hi := Vector2i(-1, -1)
	for f in s.count:
		var m := s.mask(f)
		for i in m.size():
			if m[i] > 0.0:
				var c := Vector2i(i % s.w, i / s.w)
				lo = lo.min(c)
				hi = hi.max(c)
		if not await step.call(0.3 * (f + 1) / s.count):
			return {"error": "Cancelado"}
	if hi.x < 0:
		return {"error": "Nada foi marcado como personagem. Use \"É personagem\" e clique nela."}
	var k := Vector2(s.size) / Vector2(s.w, s.h)
	var crop := Rect2i(Vector2i((Vector2(lo - Vector2i.ONE * 2) * k).floor()), Vector2i.ZERO)
	crop.end = Vector2i((Vector2(hi + Vector2i.ONE * 3) * k).ceil())
	crop = crop.intersection(full)
	with_scene = with_scene and not s.clear
	var moves := with_scene and scene_moves(s)
	var who: Array[String] = []
	var holes: Array[BitMap] = []
	var back := Image.create(s.size.x, s.size.y, false, Image.FORMAT_RGBA8) # cenário visto em algum quadro
	var clean := Image.create(s.size.x, s.size.y, false, Image.FORMAT_RGBA8)
	for f in s.count:
		var img := s._full(f)
		var mask := s.full_mask(f, img)
		var one := Image.create(crop.size.x, crop.size.y, false, Image.FORMAT_RGBA8)
		one.blit_rect_mask(img, mask, crop, Vector2i.ZERO)
		who.append("images/%s.png" % project.new_id("q"))
		if ProjectIO.save_image(dir, who[-1], one) != OK:
			return {"error": "Falha ao gravar as imagens. Falta espaço?"}
		if with_scene:
			var bm := BitMap.new()
			bm.create_from_image_alpha(mask, 0.5)
			bm.grow_mask(2 + s.size.x / 400, full) # sem sobra do contorno dela
			if moves:
				holes.append(bm)
			if s.still or s.count == 1:
				var now := _outside(img, bm)
				now.blend_rect(back, full, Vector2i.ZERO)
				back = now
				if s.count > 1: # visto com folga de qualquer contorno dela: é o que vale mais
					now = _outside(img, null, _wide(s, f))
					now.blend_rect(clean, full, Vector2i.ZERO)
					clean = now
		if not await step.call(0.3 + (0.35 if moves else 0.65) * (f + 1) / s.count):
			return {"error": "Cancelado"}
	var scenes: Array[String] = []
	if with_scene:
		back.blend_rect(clean, full, Vector2i.ZERO)
		back = fill(back, Vector2i(s.w, s.h))
		for f in (s.count if moves else 1):
			var out := back
			if moves:
				var seen := _outside(s._full(f), holes[f])
				out = back.duplicate() if s.still else fill(seen, Vector2i(s.w, s.h))
				out.blend_rect(seen, full, Vector2i.ZERO)
			scenes.append("images/%s.png" % project.new_id("q"))
			if ProjectIO.save_image(dir, scenes[-1], out) != OK:
				return {"error": "Falha ao gravar as imagens. Falta espaço?"}
			if not await step.call(0.65 + 0.35 * (f + 1) / s.count):
				return {"error": "Cancelado"}
		if not _add_scene(project, src, scenes):
			return {"error": "Limite de peças atingido"}
	src.name = "Personagem"
	src.set_images(who)
	MeshOps.remove(project, id)
	src.pins.clear()
	src.auto = false
	src.size = Vector2(crop.size)
	src.pivot -= Vector2(crop.position)
	PieceOps.move_pivot(project, id, src.size * 0.5)
	return {"id": id, "scene": with_scene, "moves": moves}


## A área da personagem com folga larga. Feita no tamanho reduzido: crescer a máscara
## inteira custaria caro.
static func _wide(s: SceneSplit, f: int) -> Image:
	var m := s.mask(f)
	var r := 1 + s.w / 60
	var d := PackedByteArray()
	d.resize(m.size())
	for i in m.size():
		if m[i] > 0.0:
			var x := i % s.w
			for y in range(maxi(0, i / s.w - r), mini(s.h, i / s.w + r + 1)):
				if d[y * s.w + x] == 0:
					d[y * s.w + x] = 255
	var out := PackedByteArray()
	out.resize(m.size() * 2)
	for y in s.h:
		var last := -999
		for x in s.w: # da esquerda, e depois da direita
			if d[y * s.w + x]: last = x
			if x - last <= r: out[(y * s.w + x) * 2 + 1] = 255
		last = 99999
		for x in range(s.w - 1, -1, -1):
			if d[y * s.w + x]: last = x
			if last - x <= r: out[(y * s.w + x) * 2 + 1] = 255
	var img := Image.create_from_data(s.w, s.h, false, Image.FORMAT_LA8, out)
	img.resize(s.size.x, s.size.y, Image.INTERPOLATE_NEAREST)
	return img


static func _outside(img: Image, hole: BitMap, mask: Image = null) -> Image:
	var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	var none := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	out.blit_rect_mask(none, mask if mask != null else SceneSplit.bit_image(hole), Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	return out


## Cenário na camada do fundo, travada: não atrapalha ao mexer na personagem.
## A camada do cenário, atrás de todas; cria se não houver (null = limite de camadas).
static func scene_layer(project: AnimProject) -> Layer:
	for l in project.layers:
		if l.name == LAYER:
			return l
	var layer := project.add_layer(LAYER)
	if layer != null:
		project.layers.erase(layer)
		project.layers.insert(0, layer)
	return layer


static func _add_scene(project: AnimProject, src: Piece, files: Array[String]) -> bool:
	var layer := scene_layer(project)
	var p := Piece.from_dict(src.to_dict())
	p.id = project.new_id("p")
	p.name = LAYER
	p.slot = ""
	p.view = ""
	p.mesh = null
	p.pins.clear()
	p.physics = false
	p.auto = false
	p.image = files[0]
	p.frames.clear()
	if files.size() > 1:
		p.frames.assign(files)
	if layer != null:
		p.layer_id = layer.id
		layer.locked = true
	else:
		p.z = src.z - 1
	if not project.add_piece(p):
		return false
	for c in project.clips:
		for prop in c.tracks.get(src.id, {}):
			if prop == "m" or (prop == "i" and p.frames.is_empty()):
				continue
			var t: Track = c.tracks[src.id][prop]
			for i in t.times.size():
				c.set_key(p.id, prop, t.times[i], t.values[i], t.modes[i])
	return true


## Completa os pontos vazios espalhando as cores de volta do buraco para dentro.
static func fill(img: Image, small: Vector2i) -> Image:
	if img.detect_alpha() == Image.ALPHA_NONE:
		return img
	var low := img.duplicate() as Image
	low.resize(small.x, small.y, Image.INTERPOLATE_NEAREST)
	var d := low.get_data()
	var n := small.x * small.y
	var w := small.x
	var known := PackedByteArray()
	known.resize(n)
	var ring := PackedInt32Array()
	var holes := PackedInt32Array()
	for i in n:
		if d[i * 4 + 3] > 127:
			known[i] = 1
			ring.append(i)
		else:
			holes.append(i)
	if ring.is_empty():
		return img
	var at := 0
	while at < ring.size():
		var c := ring[at]
		at += 1
		for q in [c - 1 if c % w > 0 else -1, c + 1 if c % w < w - 1 else -1, c - w, c + w]:
			if q < 0 or q >= n or known[q]:
				continue
			known[q] = 1
			for o in 3:
				d[q * 4 + o] = d[c * 4 + o]
			d[q * 4 + 3] = 255
			ring.append(q)
	var turns := clampi(3000000 / maxi(holes.size() * 30, 1), 4, 40)
	for t in turns: # amacia só o que foi inventado
		for i in holes:
			var x := i % w
			var a := (i - 1 if x > 0 else i) * 4
			var b := (i + 1 if x < w - 1 else i) * 4
			var u := (i - w if i >= w else i) * 4
			var v := (i + w if i < n - w else i) * 4
			for o in 3:
				d[i * 4 + o] = (d[a + o] + d[b + o] + d[u + o] + d[v + o] + 2) >> 2
	var out := Image.create_from_data(w, small.y, false, Image.FORMAT_RGBA8, d)
	out.resize(img.get_width(), img.get_height(), Image.INTERPOLATE_BILINEAR)
	out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	return out

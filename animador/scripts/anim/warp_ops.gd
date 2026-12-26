class_name WarpOps
extends RefCounted
## Distorção da imagem por pinos e movimentos prontos (sem UI). Tudo vira chave de
## forma da malha ("m"), então animação, exportação e desfazer são os de sempre.

const CELLS := 18
const MOTIONS := {"respirar": "Respirar", "balancar": "Balançar", "vento": "Vento", "onda": "Onda",
	"dancar": "Dançar", "gelatina": "Gelatina", "pulsar": "Pulsar", "tremer": "Tremer"}


static func ensure_mesh(project: AnimProject, id: String) -> void:
	if (project.pieces[id] as Piece).mesh == null:
		MeshOps.set_detail(project, id, CELLS)


## Onde o pino está com esta forma, em pixels da imagem.
static func pin_at(p: Piece, shape: PackedVector2Array, i: int) -> Vector2:
	if shape.size() != p.mesh.count():
		return p.pins[i]
	return p.pins[i] + (p.mesh.sample_field(shape, p.pins[i] / p.size) as Vector2)


## Ponto da imagem original que aparece em `at` com a forma atual.
static func to_rest(p: Piece, shape: PackedVector2Array, at: Vector2) -> Vector2:
	if shape.size() != p.mesh.count():
		return at
	var q := at
	for i in 12:
		q -= q + (p.mesh.sample_field(shape, q / p.size) as Vector2) - at
	return q.clamp(Vector2.ZERO, p.size)


## Vértices que têm desenho por perto. `solid` = BitMap do desenho (ou null).
static func inside(p: Piece, solid: BitMap) -> PackedByteArray:
	var m := p.mesh
	var on := PackedByteArray()
	on.resize(m.count())
	on.fill(1)
	if solid == null:
		return on
	var cell := p.size / Vector2(m.cols, m.rows)
	var area := Rect2i(Vector2i.ZERO, solid.get_size())
	for i in on.size():
		on[i] = 0
		for k in 9: # basta um ponto desenhado em volta do vértice
			var q := Vector2i(m.uvs[i] * p.size + (Vector2(k % 3, k / 3) - Vector2.ONE) * cell * 0.35)
			if area.has_point(q) and solid.get_bitv(q):
				on[i] = 1
				break
	return on


## Distância de cada vértice até o pino andando por dentro do desenho: mexer a mão
## não puxa a cintura que está ao lado dela.
static func reach(p: Piece, on: PackedByteArray, pin: Vector2) -> PackedFloat32Array:
	var m := p.mesh
	var w := m.cols + 1
	var n := m.count()
	var cell := p.size / Vector2(m.cols, m.rows)
	var d := PackedFloat32Array()
	d.resize(n)
	for i in n:
		var v := (m.uvs[i] * p.size).distance_to(pin)
		d[i] = v if v < cell.length() * 1.1 else INF
	for turn in m.cols + m.rows: # malha pequena: varrer até parar é rápido
		var changed := false
		for back in [false, true]:
			for k in n:
				var i := n - 1 - k if back else k
				var x := i % w
				for s in [-1, 1, -w, w, -w - 1, -w + 1, w - 1, w + 1]:
					var j: int = i + s
					if j < 0 or j >= n or absi(j % w - x) > 1:
						continue
					var step := ((m.uvs[i] - m.uvs[j]) * p.size).length() * (1.0 if on[i] and on[j] else 5.0)
					if d[j] + step < d[i] - 0.01:
						d[i] = d[j] + step
						changed = true
		if not changed:
			break
	return d


## Lugares bons para pinos: cabeça, mãos, pés e cintura quando dá para reconhecer um
## corpo; senão, as pontas e o meio.
static func auto_pins(p: Piece, img: Image) -> PackedVector2Array:
	var out := PackedVector2Array()
	if img != null and img.detect_alpha() != Image.ALPHA_NONE:
		var polys := BaseOps.outline(img)
		if not polys.is_empty():
			var j := BaseOps.detect_joints(polys)
			for k in ["head", "neck", "waist", "hand_e", "hand_d", "el_e", "el_d", "knee_e", "knee_d", "foot_e", "foot_d"]:
				_add_pin(out, _inside(polys, j[k]), p.size)
	if out.size() < 4:
		out.clear()
		for q in [Vector2(.5, .5), Vector2(.08, .08), Vector2(.92, .08), Vector2(.08, .92), Vector2(.92, .92)]:
			out.append(q * p.size)
	return out


static func _add_pin(list: PackedVector2Array, at: Vector2, size: Vector2) -> void:
	for q in list:
		if q.distance_to(at) < minf(size.x, size.y) * 0.1:
			return
	list.append(at)


static func _inside(polys: Array[PackedVector2Array], at: Vector2) -> Vector2:
	var best := at
	var far := INF
	for poly in polys:
		if Geometry2D.is_point_in_polygon(at, poly):
			return at
		for i in poly.size():
			var c := Geometry2D.get_closest_point_to_segment(at, poly[i - 1], poly[i])
			if c.distance_to(at) < far:
				far = c.distance_to(at)
				best = c
	return best


## Escreve um movimento contínuo na animação inteira, com um número certo de voltas:
## o fim emenda no começo. Partes endurecidas não se mexem.
static func motion(project: AnimProject, clip: AnimClip, id: String, kind: String, power: float, turns: int) -> void:
	ensure_mesh(project, id)
	var p: Piece = project.pieces[id]
	clear(clip, id)
	# entre as chaves a forma é interpolada; o teto mantém o projeto leve
	var step := maxi(maxi(1, clip.fps / 12), ceili(clip.length / 240.0))
	step = mini(step, maxi(1, clip.length / (turns * 8)))
	for f in range(0, clip.length, step):
		var t := float(f) / clip.length * turns
		var sh := PackedVector2Array()
		sh.resize(p.mesh.count())
		for i in sh.size():
			sh[i] = _offset(kind, p.mesh.uvs[i], t) * p.size * power * p.mesh.give(i)
		clip.set_key(id, "m", f, sh)


static func clear(clip: AnimClip, id: String) -> void:
	if clip.tracks.has(id):
		clip.tracks[id].erase("m")
		if clip.tracks[id].is_empty():
			clip.tracks.erase(id)


## Deslocamento, em fração do tamanho, do ponto `u` no momento `t` (uma volta = 1).
static func _offset(kind: String, u: Vector2, t: float) -> Vector2:
	var a := t * TAU
	var up := 1.0 - u.y # 0 nos pés, 1 no topo
	var x := u.x - 0.5
	match kind:
		"respirar": # o peito enche e os ombros sobem; os pés não saem do lugar
			var s := sin(a) * 0.5 + 0.5
			var chest := exp(-pow((up - 0.62) / 0.22, 2.0))
			return Vector2(x * chest * 0.09, -smoothstep(0.35, 0.8, up) * 0.022) * s
		"balancar": return Vector2(sin(a) * pow(up, 1.6) * 0.1, 0.0)
		"vento": return Vector2((0.6 + sin(a) * 0.4 + sin(a * 2.0 - up * 5.0) * 0.3) * pow(up, 1.8) * 0.12, 0.0)
		"onda": return Vector2(0.0, sin(a - u.x * TAU) * 0.05 * smoothstep(0.0, 0.25, u.x)) # presa à esquerda, como bandeira
		"dancar": return Vector2((sin(a) * sin(up * PI) * 0.07 + sin(a + PI) * smoothstep(0.6, 1.0, up) * 0.04), -absf(sin(a)) * up * 0.02)
		"gelatina":
			var q := sin(a) * 0.08
			return Vector2(x * q, up * q * 0.9 + sin(a * 2.0 + up * 4.0) * up * 0.008)
		"pulsar":
			var b := pow(maxf(0.0, sin(a)), 3.0) * 0.12
			return (u - Vector2(0.5, 0.5)) * b
		"tremer": return Vector2(sin(a * 5.0 + u.y * 9.0), cos(a * 7.0 + u.x * 8.0)) * 0.008
	return Vector2.ZERO

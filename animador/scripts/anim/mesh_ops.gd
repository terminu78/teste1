class_name MeshOps
extends RefCounted
## Edição da malha de deformação (sem UI).


static func shape_at(clip: AnimClip, id: String, frame: float) -> PackedVector2Array:
	var per: Variant = clip.tracks.get(id)
	if per == null or not per.has("m"):
		return PackedVector2Array()
	return (per["m"] as DeformTrack).sample_shape(frame)


## Cria a malha ou muda a resolução, preservando deformações e durezas.
static func set_detail(project: AnimProject, id: String, cells: int) -> bool:
	if not project.pieces.has(id):
		return false
	var p: Piece = project.pieces[id]
	var old := p.mesh
	var m := PieceMesh.for_size(p.size, clampi(cells, 2, PieceMesh.MAX_CELLS))
	if old != null:
		for i in m.count():
			m.hard[i] = int(round(old.sample_field(old.hard, m.uvs[i])))
		for clip in project.clips:
			var t := clip.track(id, "m") as DeformTrack
			if t == null:
				continue
			for k in t.shapes.size():
				var sh := PackedVector2Array()
				for i in m.count():
					sh.append(old.sample_field(t.shapes[k], m.uvs[i]))
				t.set_shape(t.times[k], sh, t.modes[k])
	p.mesh = m
	return true


static func remove(project: AnimProject, id: String) -> void:
	if not project.pieces.has(id):
		return
	(project.pieces[id] as Piece).mesh = null
	for clip in project.clips:
		if clip.tracks.has(id):
			clip.tracks[id].erase("m")
			if clip.tracks[id].is_empty():
				clip.tracks.erase(id)


## 1 no centro do pincel, 0 na borda, suave.
static func falloff(dist: float, radius: float) -> float:
	if dist >= radius:
		return 0.0
	var k := 1.0 - (dist * dist) / (radius * radius)
	return k * k


## Peso de cada vértice para um arrasto que começa em `at` (coord. da imagem).
static func grab(p: Piece, shape: PackedVector2Array, at: Vector2, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var pts := p.mesh.points(p.size, Vector2.ZERO, shape)
	for i in pts.size():
		out.append(falloff(pts[i].distance_to(at), radius) * p.mesh.give(i))
	return out


static func dragged(shape: PackedVector2Array, weights: PackedFloat32Array, delta: Vector2) -> PackedVector2Array:
	var out := shape.duplicate()
	if out.is_empty():
		out.resize(weights.size())
	for i in weights.size():
		out[i] += delta * weights[i]
	return out


## Pinta a dureza: amount < 0 amolece, > 0 endurece (0..255 por toque).
static func paint(p: Piece, shape: PackedVector2Array, at: Vector2, radius: float, amount: float) -> void:
	var pts := p.mesh.points(p.size, Vector2.ZERO, shape)
	for i in pts.size():
		var k := falloff(pts[i].distance_to(at), radius)
		if k > 0.0:
			p.mesh.hard[i] = clampi(roundi(p.mesh.hard[i] + amount * k), 0, 255)

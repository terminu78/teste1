class_name DocOps
extends RefCounted
## Mudanças na folha inteira: formato, quadros por segundo e duração.

const MIN_SIDE := 64
const MAX_FPS := 60


## Troca o tamanho da folha. Com `fit`, o desenho aumenta ou diminui para ocupar
## a folha nova tanto quanto ocupava a antiga; sem, só continua centralizado.
## Só as peças sem master mudam: as outras acompanham.
static func resize_canvas(project: AnimProject, size: Vector2i, fit := true) -> bool:
	size = size.clamp(Vector2i.ONE * MIN_SIDE, Vector2i.ONE * Limits.MAX_IMAGE_DIM)
	if size == project.canvas:
		return false
	var a := Vector2(project.canvas)
	var b := Vector2(size)
	var k := 1.0
	var off := (b - a) * 0.5
	var box := content_rect(project)
	if fit and box.size.x > 1.0 and box.size.y > 1.0:
		var fill := maxf(box.size.x / a.x, box.size.y / a.y)
		k = clampf(fill * minf(b.x / box.size.x, b.y / box.size.y), 0.01, 100.0)
		var center := box.get_center() / a * b
		if fill <= 1.0: # cabia na folha: continua cabendo
			var half := box.size * k * 0.5
			center = center.clamp(half, (b - half).max(half))
		off = center - box.get_center() * k
	project.canvas = size
	for bl in project.blocks: # a construção acompanha o cenário
		for i in bl.points.size():
			bl.points[i] = bl.points[i] / a * b
		bl.width = clampf(bl.width * b.y / a.y, 2.0, 200.0)
	if project.base != null:
		project.base.transform(k, off)
	for id in project.pieces:
		var p: Piece = project.pieces[id]
		if p.parent_id != "":
			continue
		p.pos = p.pos * k + off
		p.scl *= k
		for clip in project.clips:
			var tr: Dictionary = clip.tracks.get(id, {})
			for prop in tr:
				if not prop in ["x", "y", "sx", "sy"]:
					continue
				var add: float = off.x if prop == "x" else (off.y if prop == "y" else 0.0)
				var t: Track = tr[prop]
				for i in t.values.size():
					t.values[i] = clampf(t.values[i] * k + add, -Limits.MAX_COORD, Limits.MAX_COORD)
	return true


## Área ocupada pelas peças ao longo da animação (amostra até ~48 frames).
static func content_rect(project: AnimProject) -> Rect2:
	var rig := Rig.new()
	rig.rebuild(project)
	var out := Rect2()
	var pose := {}
	var clip := project.clips[0]
	for f in range(0, clip.length, maxi(1, clip.length / 48)):
		rig.solve(project, clip, f, pose)
		for id in pose:
			var p: Piece = project.pieces[id]
			var r: Rect2 = (pose[id] as Transform2D) * Rect2(-p.pivot, p.size)
			out = r if out.size == Vector2.ZERO else out.merge(r)
	return out


## Quantos frames a animação passa a ter para durar o mesmo tempo em `fps`.
static func length_for(clip: AnimClip, fps: int) -> int:
	return maxi(1, roundi(float(clip.length) * fps / clip.fps))


## `keep_time` = a animação dura o mesmo tempo (as chaves mudam de frame).
## Sem isso os frames ficam onde estão e a animação acelera ou desacelera.
static func set_fps(clip: AnimClip, fps: int, keep_time := true) -> bool:
	fps = clampi(fps, 1, MAX_FPS)
	if fps == clip.fps:
		return false
	var n := length_for(clip, fps)
	if keep_time and n > Limits.MAX_FRAMES:
		return false
	if keep_time:
		var k := float(fps) / clip.fps
		var old := clip.tracks
		clip.tracks = {}
		clip.length = n
		for pid in old:
			for prop in old[pid]:
				var t: Track = old[pid][prop]
				for i in t.times.size(): # duas chaves no mesmo frame: fica a última
					clip.set_key(pid, prop, mini(roundi(t.times[i] * k), n - 1), t.key_value(i), t.modes[i])
	clip.fps = fps
	return true


## Encurtar apaga as chaves que ficam depois do fim.
static func set_length(clip: AnimClip, n: int) -> bool:
	n = clampi(n, 1, Limits.MAX_FRAMES)
	if n == clip.length:
		return false
	if n < clip.length:
		return KeyOps.remove_frames(clip, n, clip.length - n)
	clip.length = n
	return true

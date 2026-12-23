class_name SwaySim
extends RefCounted
## Balanço das partes moles da malha: cada vértice mole persegue sua posição
## animada como uma mola. Só efeito visual na reprodução; não altera o projeto.

const H := 1.0 / 120.0
const MAX_TICKS := 6
const FREQ := TAU * 2.6     # velocidade do balanço
const DAMP := 0.16          # 0 = balança para sempre, 1 = não passa do ponto
const MAX_STRETCH := 0.3    # deslocamento máximo, fração do lado menor da peça

var points := {}            # id -> PackedVector2Array (espaço local da peça)
var _st := {}               # id -> [índices, balanço, posição, velocidade, alvo anterior]
var _acc := 0.0


func reset() -> void:
	points.clear()
	_st.clear()
	_acc = 0.0


## `pose` = id -> Transform2D global do quadro atual.
func update(project: AnimProject, clip: AnimClip, frame: float, pose: Dictionary, delta: float, play: PlayWorld = null) -> void:
	points.clear()
	var strength := project.physics.sway
	if strength <= 0.0:
		_st.clear()
		return
	_acc += delta
	var ticks := int(_acc / H)
	_acc -= ticks * H
	ticks = mini(ticks, MAX_TICKS)
	for id in project.pieces:
		var p: Piece = project.pieces[id]
		if p.mesh == null or not pose.has(id):
			continue
		var xf: Transform2D = pose[id]
		if absf(xf.determinant()) < 0.000001:
			continue
		var pts := p.mesh.points(p.size, p.pivot, MeshOps.shape_at(clip if play == null else play.clip_of(id), id, frame if play == null else play.frame_of(id)))
		if not _st.has(id):
			var idx := PackedInt32Array()
			var amt := PackedFloat32Array()
			var pos := PackedVector2Array()
			for i in pts.size():
				var s := p.mesh.sway(i)
				if s > 0.0:
					idx.append(i)
					amt.append(s)
					pos.append(xf * pts[i])
			var vel := PackedVector2Array()
			vel.resize(idx.size())
			_st[id] = [idx, amt, pos, vel, pos.duplicate()]
		var idx: PackedInt32Array = _st[id][0]
		if idx.is_empty():
			continue
		var amt: PackedFloat32Array = _st[id][1]
		var pos: PackedVector2Array = _st[id][2]
		var vel: PackedVector2Array = _st[id][3]
		var prev: PackedVector2Array = _st[id][4]
		var inv := xf.affine_inverse()
		var limit := MAX_STRETCH * minf(p.size.x * xf.x.length(), p.size.y * xf.y.length())
		var a := H * FREQ * FREQ
		var b := 1.0 / (1.0 + 2.0 * DAMP * FREQ * H + FREQ * FREQ * H * H)
		for k in idx.size():
			var target := xf * pts[idx[k]]
			var x := pos[k]
			var v := vel[k]
			for t in ticks: # integração implícita: estável em qualquer velocidade
				var goal := prev[k].lerp(target, float(t + 1) / ticks)
				v = (v + (goal - x) * a) * b
				x += v * H
			var off := (x - target).limit_length(limit)
			x = target + off
			pos[k] = x
			vel[k] = v
			if ticks > 0:
				prev[k] = target
			pts[idx[k]] = inv * (target + off * amt[k] * strength)
		_st[id][2] = pos
		_st[id][3] = vel
		_st[id][4] = prev
		points[id] = pts

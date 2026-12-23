class_name Rig
extends RefCounted
## Resolve a hierarquia master/slave: calcula a Transform2D global de cada peça
## para um frame. A ordem (pais antes dos filhos) é calculada uma vez em
## rebuild() e reaproveitada a cada frame; solve() não aloca nada além do
## dicionário de saída, que o chamador pode reutilizar.

var order: Array[String] = []


## Retorna "" se ok, ou mensagem de erro (ciclo / profundidade excessiva).
func rebuild(project: AnimProject) -> String:
	var depth := {}
	for id in project.piece_order:
		var d := 0
		var cur: String = id
		while true:
			var par: String = (project.pieces[cur] as Piece).parent_id
			if par == "":
				break
			if not project.pieces.has(par):
				break # mestre inexistente: trata como raiz
			d += 1
			if d > Limits.MAX_DEPTH:
				return "Hierarquia com ciclo ou profundidade excessiva em '%s'" % id
			cur = par
		depth[id] = d
	var ids: Array[String] = project.piece_order.duplicate()
	ids.sort_custom(func(a, b): return depth[a] < depth[b])
	order = ids
	return ""


func solve(project: AnimProject, clip: AnimClip, frame: float, out: Dictionary) -> void:
	out.clear()
	for id in order:
		var p: Piece = project.pieces[id]
		var tr: Dictionary = clip.tracks.get(id, {}) if clip else {}
		var pos := Vector2(_s(tr, "x", frame, p.pos.x), _s(tr, "y", frame, p.pos.y))
		var rot := _s(tr, "r", frame, p.rot)
		var scl := Vector2(_s(tr, "sx", frame, p.scl.x), _s(tr, "sy", frame, p.scl.y))
		var parent_xf = out.get(p.parent_id) if p.parent_id != "" else null
		if parent_xf == null:
			out[id] = Transform2D(rot, scl, 0.0, pos)
		elif p.inherit_rotation:
			out[id] = (parent_xf as Transform2D) * Transform2D(rot, scl, 0.0, pos)
		else:
			out[id] = Transform2D(rot, scl, 0.0, (parent_xf as Transform2D) * pos)


static func _s(tracks: Dictionary, prop: String, frame: float, default: float) -> float:
	var t: Track = tracks.get(prop)
	return default if t == null else t.sample(frame, default)

class_name MyModels
extends RefCounted
## Biblioteca do usuário: personagens, partes e cenários guardados neste aparelho.
## Cada modelo é um projeto pequeno (.animador), conferido pelo mesmo leitor de projetos.

const DIR := "user://modelos"
const MAX := 200
const THUMB := 160
const TEMP := "modelo_tmp"


static func _file(id: String, ext: String) -> String:
	return "%s/%s.%s" % [DIR, id, ext]


## [{"id", "name", "scene"}], do mais novo para o mais antigo.
static func list() -> Array:
	var out := []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		var id := f.get_basename()
		if f.get_extension() != "txt" or not Limits.valid_id(id) or not FileAccess.file_exists(_file(id, ProjectFile.EXT)):
			continue
		var t := FileAccess.open(_file(id, "txt"), FileAccess.READ)
		var line := t.get_buffer(mini(t.get_length(), 400)).get_string_from_utf8() if t != null else ""
		out.append({"id": id, "name": Limits.clean_name(line.substr(1), "Modelo"), "scene": line.begins_with("C")})
	out.sort_custom(func(a, b): return a["id"] > b["id"])
	return out


static func thumb(id: String) -> Texture2D:
	var f := FileAccess.open(_file(id, "png"), FileAccess.READ) if Limits.valid_id(id) else null
	if f == null or f.get_length() > 400000:
		return null
	var img := ImageSniffer.decode(f.get_buffer(f.get_length()))
	return ImageTexture.create_from_image(img) if img != null else null


## Guarda a peça com as presas a ela e os movimentos desta animação. "" ou o erro.
static func save(project: AnimProject, clip: AnimClip, frame: float, dir: String, id: String, alone: bool, name: String) -> String:
	if list().size() >= MAX:
		return "Limite de %d modelos. Exclua algum antes" % MAX
	var data := CopyOps.copy(project, clip, frame, dir, id, alone)
	if data.has("error"):
		return data["error"]
	data["tracks"] = [data["tracks"][project.clips.find(clip)]]
	for e in data["pieces"]: # uma peça escondida viraria um modelo invisível
		if e["piece"]["id"] == id:
			e["piece"]["visible"] = true
	var mini := AnimProject.create_default()
	mini.name = Limits.clean_name(name, "Modelo")
	mini.canvas = project.canvas
	mini.clips[0].fps = clip.fps
	mini.clips[0].length = clip.length
	var layer := project.layer_by_id((project.pieces[id] as Piece).layer_id)
	var scene := layer != null and layer.name == SceneBuild.LAYER
	mini.layers[0].name = SceneBuild.LAYER if scene else "Modelo"
	ProjectFile._wipe(TEMP)
	var res := CopyOps.paste(mini, mini.clips[0], 0, TEMP, data, 0.0, mini.layers[0].id)
	if not res.has("error"):
		mini.clean_links()
		res = ProjectFile.pack(mini, TEMP)
	var pic := _draw(mini, TEMP, frame) if not res.has("error") else null
	ProjectFile._wipe(TEMP)
	if res.has("error"):
		return res["error"]
	DirAccess.make_dir_recursive_absolute(DIR)
	var new_id := "m%d" % Time.get_unix_time_from_system()
	while FileAccess.file_exists(_file(new_id, "txt")):
		new_id += "a"
	for q in [[ProjectFile.EXT, res["bytes"]], ["png", pic.save_png_to_buffer()], ["txt", (("C" if scene else "P") + mini.name).to_utf8_buffer()]]:
		var f := FileAccess.open(_file(new_id, q[0]), FileAccess.WRITE)
		if f == null or not f.store_buffer(q[1]):
			remove(new_id)
			return "Sem espaço para guardar o modelo"
	return ""


static func remove(id: String) -> void:
	if Limits.valid_id(id):
		for ext in [ProjectFile.EXT, "png", "txt"]:
			if FileAccess.file_exists(_file(id, ext)):
				DirAccess.remove_absolute(_file(id, ext))


## Põe o modelo no projeto, com os movimentos. {"id"} ou {"error"}.
static func add(project: AnimProject, clip: AnimClip, dir: String, id: String, layer: String) -> Dictionary:
	var f := FileAccess.open(_file(id, ProjectFile.EXT), FileAccess.READ) if Limits.valid_id(id) else null
	if f == null or f.get_length() > Limits.MAX_PROJECT_FILE:
		return {"error": "Não consegui ler esse modelo"}
	var got := ProjectFile.unpack(f.get_buffer(f.get_length()), TEMP)
	var mini: AnimProject = got["project"]
	if mini == null:
		ProjectFile._wipe(TEMP)
		return {"error": got["error"]}
	var roots := mini.piece_order.filter(func(k): return (mini.pieces[k] as Piece).parent_id == "")
	var data := CopyOps.copy(mini, mini.clips[0], 0, TEMP, roots[0]) if not roots.is_empty() else {"error": "Modelo vazio"}
	ProjectFile._wipe(TEMP)
	if data.has("error"):
		return data
	var from: AnimClip = mini.clips[0]
	var tracks := []
	for c in project.clips: # os movimentos vão para a animação aberta
		tracks.append(data["tracks"][0] if c == clip else {})
	data["tracks"] = tracks
	if project.pieces.is_empty() and project.blocks.is_empty():
		clip.fps = from.fps
		clip.length = from.length
	elif not data["tracks"][project.clips.find(clip)].is_empty():
		clip.length = maxi(clip.length, from.length)
	for e in data["pieces"]: # as camadas do modelo não são as daqui
		e["piece"]["layer"] = ""
	var scene := mini.layers[0].name == SceneBuild.LAYER
	var back: Layer = SceneBuild.scene_layer(project) if scene else null
	var res := CopyOps.paste(project, clip, 0, dir, data, 0.0 if scene else 0.01, back.id if back != null else layer)
	if res.has("error"):
		return res
	var p: Piece = project.pieces[res["id"]]
	if scene: # cobre a folha inteira
		var k := maxf(project.canvas.x / (p.size.x * absf(p.scl.x)), project.canvas.y / (p.size.y * absf(p.scl.y)))
		if not clip.tracks.has(p.id) or not clip.tracks[p.id].has("sx"):
			p.scl *= k
		if back != null:
			back.locked = true
	return res


## Miniatura do conjunto, feita ponto a ponto (não depende da tela).
static func _draw(project: AnimProject, _dir: String, frame: float) -> Image:
	var rig := Rig.new()
	rig.rebuild(project)
	var pose := {}
	rig.solve(project, project.clips[0], frame, pose)
	var ids := project.draw_order()
	var box := Rect2()
	for id in ids:
		var p: Piece = project.pieces[id]
		var r := (pose[id] as Transform2D) * Rect2(-p.pivot, p.size)
		box = r if not box.has_area() else box.merge(r)
	var k := THUMB / maxf(maxf(box.size.x, box.size.y), 1.0)
	var out := Image.create(THUMB, THUMB, false, Image.FORMAT_RGBA8)
	var base := Transform2D(0.0, Vector2(k, k), 0.0, Vector2(THUMB, THUMB) * 0.5 - box.get_center() * k)
	for id in ids:
		var p: Piece = project.pieces[id]
		var img := ProjectIO.load_image(TEMP, PieceOps.image_at(project.clips[0], p, frame)) if p.visible and p.image != "" else null
		var m := base * (pose[id] as Transform2D) * Transform2D(0.0, -p.pivot)
		if img == null or absf(m.determinant()) < 0.0000001:
			continue
		img.convert(Image.FORMAT_RGBA8)
		var s := Vector2(img.get_size())
		var small := (s * minf(1.0, m.x.length() * p.size.x / s.x)).ceil().max(Vector2.ONE)
		img.resize(int(small.x), int(small.y), Image.INTERPOLATE_LANCZOS)
		var back := Transform2D(0.0, small / p.size, 0.0, Vector2.ZERO) * m.affine_inverse()
		var area := Rect2i((m * Rect2(Vector2.ZERO, p.size)).grow(1.0)).intersection(Rect2i(0, 0, THUMB, THUMB))
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var q := Vector2i((back * Vector2(x + 0.5, y + 0.5)).floor())
				if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height():
					var c := img.get_pixelv(q)
					if c.a > 0.0:
						out.set_pixel(x, y, out.get_pixel(x, y).blend(c))
	return out

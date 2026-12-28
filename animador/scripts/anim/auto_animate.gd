class_name AutoAnimate
extends RefCounted
## De uma personagem com quadros (GIF ou vídeo já sem o cenário) para peças ligadas,
## com chaves: escolhe o quadro mais aberto, corta nas juntas e segue as partes.

const TRIES := 5
const SAME := 0.006     # semelhança que vale perder para não rasgar o desenho
const SAME_CUT := 0.03 # o mesmo, para pernas que saem da imagem
const TRIAL_FRAMES := 24 # quadros vistos em cada ensaio

## A peça original fica escondida, para conferir ou voltar a ela.
## Retorna {"id", "count", "quality", "keys", "frame"} ou {"error"}. `base` (na folha) é opcional.
static func run(project: AnimProject, dir: String, clip: AnimClip, source: String, step: Callable, base: BaseShape = null, frame := -1) -> Dictionary:
	var src: Piece = project.pieces[source]
	if src.frames.size() < 2:
		return {"error": "Escolha um GIF ou vídeo com mais de um quadro"}
	var best := frame
	if frame < 0:
		# cada quadro de partida corta as peças de um jeito: ensaia os melhores numa
		# cópia do projeto e fica com o que mais se parece com o original
		var tries := PoseTrack.best_frames(dir, src.frames, TRIES)
		best = tries[0] if not tries.is_empty() else 0
		var top := -1.0
		var stride := ceili(src.frames.size() / float(TRIAL_FRAMES))
		for t in tries.size():
			var copy: AnimProject = AnimProject.from_dict(project.to_dict())["project"]
			if copy == null:
				break
			copy._counter = project._counter # não reaproveita nomes de imagens já usadas
			var part := func(v: float) -> bool: return await step.call((t + v) / (tries.size() + 2))
			var res := await _once(copy, dir, copy.clips[project.clips.find(clip)], source, part, null, tries[t], maxi(stride, 2))
			if res.get("error", "") == "Cancelado":
				return res
			if res.get("quality", -1.0) > top:
				top = res["quality"]
				best = tries[t]
		# braço na frente do corpo ou perna cortada pela borda: se juntar não piora, junta
		var arms := _stuck(dir, src.frames[best])
		var joined := []
		var cut := _legs_cut(dir, src.frames)
		var plans := [arms]
		if cut: # sem joelho nem pé à vista, a perna não tem onde dobrar
			plans = [arms, arms + ["pe", "pd"], arms + ["pe", "pd", "ce", "cd"]]
		var high := top
		for n in plans.size():
			var more: Array = plans[n]
			if more.is_empty():
				continue
			var copy: AnimProject = AnimProject.from_dict(project.to_dict())["project"]
			copy._counter = project._counter
			var part := func(v: float) -> bool: return await step.call((tries.size() + (n + v) / plans.size()) / (tries.size() + 2))
			var res := await _once(copy, dir, copy.clips[project.clips.find(clip)], source, part, null, best, maxi(stride, 2), more)
			if res.get("error", "") == "Cancelado":
				return res
			if res.get("quality", -1.0) >= high - (SAME_CUT if n > 0 else SAME):
				joined = more
		var rest := func(v: float) -> bool: return await step.call((tries.size() + 1.0 + v) / (tries.size() + 2))
		return await _once(project, dir, clip, source, rest, null, best, 1, joined)
	return await _once(project, dir, clip, source, step, base, best)


## A figura sai pela borda de baixo, larga, em todos os quadros?
static func _legs_cut(dir: String, files: Array[String]) -> bool:
	for t in mini(files.size(), 6):
		var img := ProjectIO.load_image(dir, files[t * files.size() / mini(files.size(), 6)])
		if img == null:
			return false
		var used := img.get_used_rect()
		var wide := 0
		for x in img.get_width():
			if img.get_pixel(x, img.get_height() - 1).a > 0.5:
				wide += 1
		if wide < used.size.y * 0.12:
			return false
	return true


## Partes que não aparecem soltas do corpo neste quadro.
static func _stuck(dir: String, file: String) -> Array:
	var img := ProjectIO.load_image(dir, file)
	var b := BaseOps.from_image(img) if img != null else null
	return LimbFinder.improve(b) if b != null else []


static func _once(project: AnimProject, dir: String, clip: AnimClip, source: String, step: Callable, base: BaseShape, best: int, stride := 1, joined: Array = []) -> Dictionary:
	var src: Piece = project.pieces[source]
	var img := ProjectIO.load_image(dir, src.frames[best])
	if img == null:
		return {"error": "Não foi possível ler os quadros"}
	img.convert(Image.FORMAT_RGBA8)
	var world := (CopyOps._pose(project, null, 0)[source] as Transform2D) * Transform2D(0.0, -src.pivot)
	if absf(world.determinant()) < 0.000001:
		return {"error": "A imagem está com tamanho zero"}
	var b := base
	if b == null:
		b = BaseOps.from_image(img)
		if b != null:
			LimbFinder.improve(b)
	else:
		b = BaseShape.from_dict(base.to_dict())
		b.map(world.affine_inverse())
	if b == null:
		return {"error": "Não encontrei uma silhueta nessa imagem"}
	var made := AutoRig.cut_out(project, dir, b, img, world, src.layer_id, joined)
	if made.has("error"):
		return made
	var root: String = AnimApply.family(project, made["id"])[0]
	var t := PoseTrack.new()
	var err := t.setup(project, dir, clip, root, source, Rect2(img.get_used_rect()))
	if err != "":
		return {"error": err}
	var res := await t.run(best, false, 0, false, step, stride)
	if res.has("error"):
		return res
	src.visible = false
	(project.pieces[root] as Piece).view = b.view
	(project.pieces[root] as Piece).origin = source
	return {"id": root, "count": made["count"], "quality": res["quality"], "keys": res["keys"], "frame": best}


## Imagem parada: só separa em peças.
static func still(project: AnimProject, dir: String, source: String) -> Dictionary:
	var src: Piece = project.pieces[source]
	var img := ProjectIO.load_image(dir, src.image)
	if img == null:
		return {"error": "Não foi possível ler a imagem"}
	img.convert(Image.FORMAT_RGBA8)
	var b := BaseOps.from_image(img)
	if b == null:
		return {"error": "Não encontrei uma silhueta nessa imagem"}
	var joined := LimbFinder.improve(b)
	var world := (CopyOps._pose(project, null, 0)[source] as Transform2D) * Transform2D(0.0, -src.pivot)
	var made := AutoRig.cut_out(project, dir, b, img, world, src.layer_id, joined)
	if not made.has("error"):
		src.visible = false
	return made


## Refaz as chaves do frame `frame` para a frente, a partir da pose que está nele.
static func follow(project: AnimProject, dir: String, clip: AnimClip, root: String, source: String, frame: int, step: Callable) -> Dictionary:
	var src: Piece = project.pieces[source]
	var pics := clip.track(source, "i")
	var at := clampi(int(pics.sample(frame, 0.0)), 0, src.frames.size() - 1) if pics != null else 0
	var img := ProjectIO.load_image(dir, src.frames[at])
	if img == null:
		return {"error": "Não foi possível ler os quadros"}
	var t := PoseTrack.new()
	var err := t.setup(project, dir, clip, root, source, Rect2(img.get_used_rect()))
	if err != "":
		return {"error": err}
	return await t.run(at, true, frame, true, step)

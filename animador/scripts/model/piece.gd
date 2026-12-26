class_name Piece
extends RefCounted
## Peça de personagem. parent_id = "master"; a peça é "slave" dele.
## pivot é a âncora (em pixels da imagem): é o ponto que fica em `pos` e em
## torno do qual a peça gira/escala.

var id := ""
var name := "Peça"
var layer_id := ""
var parent_id := ""
var image := ""            # "images/<arquivo>.png" ou "" (retângulo de teste)
var frames: Array[String] = [] # GIF: um arquivo por quadro (o primeiro é `image`); a chave "i" escolhe
var origin := ""                 # peça com os quadros de onde a personagem foi tirada
var pins := PackedVector2Array() # pinos do modo Distorcer, em pixels da imagem
var size := Vector2(100, 100)
var pos := Vector2.ZERO
var rot := 0.0
var scl := Vector2.ONE
var pivot := Vector2(50, 50)
var z := 0
var opacity := 1.0         # 0 = invisível; chaves "o" do clipe têm prioridade
var visible := true
var inherit_rotation := true
var physics := false       # física liga/desliga por peça
var loose := false         # true = solta do master; false = presa a ele pela âncora
var glued := false         # colada no master: não gira sozinha
var mesh: PieceMesh = null # malha de deformação (null = imagem rígida)
var slot := ""             # parte do corpo na base (BaseShape.part); "" = pelo nome
var view := ""             # na raiz: vista da personagem (ViewGuess); "" = automática
var auto := false          # criada da silhueta: é refeita quando a base muda
var stiffness := 0.0       # 0 = mole (boneco de pano) ... 1 = dura (segue a animação)


func to_dict() -> Dictionary:
	var d := {
		"id": id, "name": name, "layer": layer_id, "parent": parent_id, "image": image,
		"size": [size.x, size.y], "pos": [pos.x, pos.y], "rot": rot, "scl": [scl.x, scl.y],
		"pivot": [pivot.x, pivot.y], "z": z, "op": opacity, "visible": visible,
		"inh_rot": inherit_rotation, "physics": physics,
		"loose": loose, "stiff": stiffness,
	}
	if not frames.is_empty():
		d["frames"] = frames
	if not pins.is_empty():
		var flat := []
		for v in pins:
			flat.append_array([snappedf(v.x, 0.01), snappedf(v.y, 0.01)])
		d["pins"] = flat
	if slot != "":
		d["slot"] = slot
	if view != "":
		d["view"] = view
	if glued:
		d["glued"] = true
	if origin != "":
		d["origin"] = origin
	if auto:
		d["auto"] = true
	if mesh != null:
		d["mesh"] = mesh.to_dict()
	return d


static func from_dict(d: Variant) -> Piece:
	if typeof(d) != TYPE_DICTIONARY or not Limits.valid_id(d.get("id")):
		return null
	var p := Piece.new()
	p.id = d["id"]
	p.name = Limits.clean_name(d.get("name"), "Peça")
	p.layer_id = d.get("layer", "") if Limits.valid_id(d.get("layer", "")) else ""
	var par = d.get("parent", "")
	p.parent_id = par if (par is String and (par == "" or Limits.valid_id(par))) else ""
	var img = d.get("image", "")
	if not Limits.valid_image_path(img):
		return null
	p.image = img
	p.origin = d["origin"] if Limits.valid_id(d.get("origin", "")) else ""
	var fr: Variant = d.get("frames", [])
	if not fr is Array or fr.size() > Limits.MAX_GIF_FRAMES:
		return null
	for f in fr:
		if not Limits.valid_image_path(f) or f == "":
			return null
		p.frames.append(f)
	if not p.frames.is_empty() and p.image != p.frames[0]:
		return null
	var pn: Variant = d.get("pins", [])
	if not pn is Array or pn.size() > Limits.MAX_PINS * 2 or pn.size() % 2 != 0:
		return null
	for i in range(0, pn.size(), 2):
		p.pins.append(Limits.vec2([pn[i], pn[i + 1]], Vector2.ZERO))
	p.size = Limits.vec2(d.get("size"), Vector2(100, 100)).clamp(Vector2.ONE, Vector2(Limits.MAX_IMAGE_DIM, Limits.MAX_IMAGE_DIM))
	p.pos = Limits.vec2(d.get("pos"), Vector2.ZERO)
	p.rot = Limits.num(d.get("rot"), 0.0, -1000.0, 1000.0)
	p.scl = Limits.vec2(d.get("scl"), Vector2.ONE)
	p.pivot = Limits.vec2(d.get("pivot"), p.size * 0.5)
	p.z = int(Limits.num(d.get("z"), 0, -10000, 10000))
	p.opacity = Limits.num(d.get("op"), 1.0, 0.0, 1.0)
	p.visible = d.get("visible", true) == true
	p.inherit_rotation = d.get("inh_rot", true) == true
	p.physics = d.get("physics", false) == true
	p.slot = d["slot"] if BaseShape.is_part(d.get("slot")) else ""
	p.view = ViewGuess.valid(d.get("view"))
	p.auto = d.get("auto", false) == true
	p.glued = d.get("glued", false) == true
	p.loose = d.get("loose", false) == true
	if d.has("mesh"):
		p.mesh = PieceMesh.from_dict(d["mesh"])
		if p.mesh == null:
			return null
	p.stiffness = Limits.num(d.get("stiff"), 0.0, 0.0, 1.0)
	return p


## Todos os arquivos de imagem da peça.
func images() -> Array[String]:
	if not frames.is_empty():
		return frames
	var one: Array[String] = []
	if image != "":
		one.append(image)
	return one


## Troca os arquivos mantendo a ordem dos quadros.
func set_images(list: Array[String]) -> void:
	if not frames.is_empty():
		frames = list
	image = list[0] if not list.is_empty() else ""

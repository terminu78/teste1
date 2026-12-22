class_name Sprites
## Monta SpriteFrames a partir das folhas em art/ e das medidas em art/sprites.json.
## Para trocar uma animação, basta substituir o PNG mantendo a mesma grade.

static var _cache := {}
static var _data := {}


static func frames(set_name: String) -> SpriteFrames:
	if _cache.has(set_name):
		return _cache[set_name]
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://art/sprites.json"))
	var sf := SpriteFrames.new()
	sf.remove_animation(&"default")
	for anim: String in _data[set_name]:
		var d: Dictionary = _data[set_name][anim]
		var sheet: Texture2D = load("res://art/%s/%s.png" % [set_name, d.get("file", anim)])
		sf.add_animation(anim)
		sf.set_animation_speed(anim, d.fps)
		sf.set_animation_loop(anim, d.loop)
		for i in int(d.n):
			var at := AtlasTexture.new()
			at.atlas = sheet
			at.filter_clip = true # o quadro vizinho não vaza na borda
			at.region = Rect2(i % int(d.cols) * d.cw, i / int(d.cols) * d.ch, d.cw, d.ch)
			if d.has("ox"): # folha compactada: devolve o quadro ao tamanho original
				at.margin = Rect2(d.ox, d.oy, d.fw - d.cw, d.fh - d.ch)
			sf.add_frame(anim, at)
	_cache[set_name] = sf
	return sf


## foot: ponto do quadro (em pixels da folha) que fica na origem do nó.
static func make(set_name: String, anim: String, foot: Vector2, size := 0.5) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = frames(set_name)
	s.centered = false
	s.offset = -foot
	s.scale = Vector2(size, size)
	s.play(anim)
	return s


static func item(item_name: String) -> Texture2D:
	return load("res://art/itens/%s.png" % item_name)

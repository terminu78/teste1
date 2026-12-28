class_name SceneSplit
extends RefCounted
## Separa a personagem do cenário numa imagem ou num GIF (sem UI).
## 1. Num GIF de câmera parada, a mediana de cada ponto no tempo dá a "chapa": o que
##    quase sempre está ali. O que difere dela num quadro está na frente.
## 2. A chapa (ou a imagem) é dividida por cor: o que encosta nas bordas ensina as cores
##    do cenário, o resto as da personagem, e as fronteiras preferem os contornos.
## 3. As marcas da pessoa valem mais que tudo e corrigem as cores aprendidas.
## Tudo em tamanho reduzido; só a faixa da borda é decidida no tamanho real.

const SCENE := 2
const PERSON := 1
const BINS := 4096
const FLOOD := 3.0       # peso de ser alcançado a partir do cenário
const BUDGET := 1600000   # pontos reduzidos, somando os quadros

var size := Vector2i.ZERO
var count := 0
var w := 0
var h := 0
var still := false        # câmera parada: a chapa vale
var clear := false        # a imagem já veio sem fundo
var marks := {}           # quadro -> PackedByteArray (0, PERSON ou SCENE)

var _load: Callable       # (quadro) -> Image RGBA8
var _small: Array[PackedByteArray] = []
var _plate := PackedByteArray()
var _sure := PackedByteArray()  # % dos quadros iguais à chapa
var _body := PackedFloat32Array() # -1 cenário ... +1 personagem, na chapa
var _lr := PackedFloat32Array() # cor -> quanto parece personagem
var _limit := 40          # diferença de cor que conta como "outra coisa"
var _known := PackedByteArray() # 1 = quase certo que é cenário: ensina as primeiras cores
var _hint := PackedFloat32Array()
var _done := {}           # quadro -> máscara pronta


## `step` recebe a fração pronta, pode esperar a tela e responde se deve continuar.
func start(n: int, dims: Vector2i, loader: Callable, step: Callable) -> bool:
	count = n
	size = dims
	_load = loader
	var per := clampf(float(BUDGET) / n, 9000.0, 36000.0)
	var k := minf(1.0, sqrt(per / (float(size.x) * size.y)))
	w = maxi(4, roundi(size.x * k))
	h = maxi(4, roundi(size.y * k))
	for i in n:
		var img := _full(i)
		if img.get_size() != Vector2i(w, h):
			img.resize(w, h, Image.INTERPOLATE_TRILINEAR if k < 0.5 else Image.INTERPOLATE_BILINEAR)
		_small.append(img.get_data())
		if not await step.call(0.6 * (i + 1) / n):
			return false
	_find_clear()
	_make_plate()
	await step.call(0.8)
	if not clear:
		learn()
	else:
		_body = mask(0)
	return await step.call(1.0)


func _full(i: int) -> Image:
	var img: Image = _load.call(i)
	if img == null:
		img = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	return img


## Fundo já transparente: a borda inteira vazia.
func _find_clear() -> void:
	var empty := 0
	var all := 0
	var d := _small[0]
	for x in w:
		for y in [0, h - 1]:
			all += 1
			empty += 1 if d[(y * w + x) * 4 + 3] < 128 else 0
	for y in h:
		for x in [0, w - 1]:
			all += 1
			empty += 1 if d[(y * w + x) * 4 + 3] < 128 else 0
	clear = empty > all * 0.6


func _make_plate() -> void:
	var total := w * h
	_sure.resize(total)
	if count < 3:
		_plate = _small[0]
		_sure.fill(100)
		still = count == 2
		return
	var picks: Array[PackedByteArray] = []
	var n := mini(count, 15)
	for i in n:
		picks.append(_small[i * count / n])
	_plate.resize(total * 4)
	var v := PackedByteArray()
	v.resize(n)
	var mid := n / 2
	for o in total * 4:
		for i in n:
			v[i] = picks[i][o]
		v.sort()
		_plate[o] = v[mid]
	var noise := PackedInt32Array()
	for i in range(0, total, 7):
		noise.append(_far(picks[0], _plate, i))
	noise.sort()
	_limit = clampi(noise[noise.size() / 2] * 4, 40, 110)
	var edge := 0
	var edge_ok := 0
	for i in total:
		var same := 0
		for p in picks:
			if _far(p, _plate, i) < _limit:
				same += 1
		_sure[i] = same * 100 / n
		var x := i % w
		var y := i / w
		if x < w * 0.07 or x > w * 0.93 or y < h * 0.07:
			edge += 1
			edge_ok += 1 if same >= n * 0.7 else 0
	still = edge_ok > edge * 0.6


static func _far(a: PackedByteArray, b: PackedByteArray, i: int) -> int:
	var o := i * 4
	return absi(a[o] - b[o]) + absi(a[o + 1] - b[o + 1]) + absi(a[o + 2] - b[o + 2]) + absi(a[o + 3] - b[o + 3])


## Aprende (ou reaprende, depois de uma marca) as cores e divide a chapa.
func learn() -> void:
	_done.clear()
	var total := w * h
	_hint.resize(total)
	_hint.fill(0.0)
	var moved := _moving_box()
	_known.resize(total)
	_known.fill(0)
	for i in total:
		var x := i % w
		var y := i / w
		var side := minf(minf(x, w - 1 - x) / float(w), y / float(h)) # embaixo a personagem pode estar cortada
		_hint[i] = lerpf(-2.2, 0.3, smoothstep(0.0, 0.2, side))
		if y > h * 0.97:
			_hint[i] -= 0.8
		if moved.has_area() and not moved.has_point(Vector2(x, y)):
			_hint[i] -= 1.4
			_known[i] = 1
		elif x < w * 0.06 or x > w * 0.94 or y < h * 0.06:
			_known[i] = 1
	var img := _plate if still or count == 1 else _small[0]
	_flood(img)
	var fixed := PackedByteArray()
	fixed.resize(total)
	for f in marks: # onde o quadro mostra a chapa, a marca vale para todos
		var m: PackedByteArray = marks[f]
		for i in total:
			if m[i] > 0 and (not still or _far(_small[f], _plate, i) < _limit) and (still or f == 0):
				fixed[i] = m[i]
	_body = _divide(img, _hint, fixed, true)


## Do que é quase certo cenário, anda por passos suaves de cor (céu, chão, parede em
## degradê). Contorno de personagem é um degrau e barra o caminho.
func _flood(img: PackedByteArray) -> void:
	var total := w * h
	var steps := PackedInt32Array()
	for i in range(0, total - w - 1, 3):
		if _known[i]:
			steps.append(absi(img[i * 4] - img[i * 4 + 4]) + absi(img[i * 4 + 1] - img[i * 4 + 5]) + absi(img[i * 4 + 2] - img[i * 4 + 6]))
	if steps.is_empty():
		return
	steps.sort()
	var limit := clampi(roundi(steps[steps.size() * 7 / 10] * 1.3), 8, 30)
	var seen := _known.duplicate()
	var list := PackedInt32Array()
	for i in total:
		if seen[i]:
			list.append(i)
	var at := 0
	while at < list.size():
		var c := list[at]
		at += 1
		var x := c % w
		for n in [c - 1 if x > 0 else -1, c + 1 if x < w - 1 else -1, c - w, c + w]:
			if n < 0 or n >= total or seen[n]:
				continue
			var a: int = n * 4
			var b := c * 4
			if absi(img[a] - img[b]) + absi(img[a + 1] - img[b + 1]) + absi(img[a + 2] - img[b + 2]) <= limit:
				seen[n] = 1
				list.append(n)
				_hint[n] -= FLOOD


## Área onde algo se mexe, com folga para o corpo que fica parado embaixo.
func _moving_box() -> Rect2:
	if not still or count < 3:
		return Rect2()
	var on := PackedFloat32Array()
	on.resize(w * h)
	for i in on.size():
		on[i] = 1.0 if _sure[i] < 85 else -1.0
	_keep_main(on, PackedByteArray(), 0.3)
	var r := Rect2()
	for i in on.size():
		if on[i] > 0.0:
			var q := Rect2(i % w, i / w, 1, 1)
			r = q if not r.has_area() else r.merge(q)
	if r.get_area() < w * h * 0.003 or r.get_area() > w * h * 0.8:
		return Rect2()
	return r.grow_individual(w * 0.08, h * 0.08, w * 0.08, h * 0.25)


static func _bin(d: PackedByteArray, i: int) -> int:
	var o := i * 4
	return ((d[o] >> 4) << 8) | ((d[o + 1] >> 4) << 4) | (d[o + 2] >> 4)


## -1 (cenário) a +1 (personagem) por ponto. `teach` = refaz as cores aprendidas.
func _divide(img: PackedByteArray, hint: PackedFloat32Array, fixed: PackedByteArray, teach: bool) -> PackedFloat32Array:
	var total := w * h
	var bins := PackedInt32Array()
	bins.resize(total)
	var m := PackedFloat32Array()
	m.resize(total)
	for i in total:
		bins[i] = _bin(img, i)
		m[i] = clampf(hint[i] * 0.6, -1.0, 1.0)
	var right := PackedFloat32Array()
	var down := PackedFloat32Array()
	right.resize(total)
	down.resize(total)
	var sum := 0.0
	for i in total: # diferença entre vizinhos: fronteira fácil onde há contorno
		var o := i * 4
		if i % w < w - 1:
			right[i] = absi(img[o] - img[o + 4]) + absi(img[o + 1] - img[o + 5]) + absi(img[o + 2] - img[o + 6])
		if i < total - w:
			var q := o + w * 4
			down[i] = absi(img[o] - img[q]) + absi(img[o + 1] - img[q + 1]) + absi(img[o + 2] - img[q + 2])
		sum += right[i] + down[i]
	var soft := maxf(sum / total, 6.0)
	for i in total:
		right[i] = 0.15 + 1.5 / (1.0 + pow(right[i] / soft, 2.0)) if i % w < w - 1 else 0.0
		down[i] = 0.15 + 1.5 / (1.0 + pow(down[i] / soft, 2.0)) if i < total - w else 0.0
	var pull := PackedFloat32Array()
	pull.resize(total)
	for turn in (4 if teach else 1):
		if teach and turn == 0:
			_first_colors(bins, fixed)
		elif teach:
			_learn_colors(bins, m, fixed)
		for i in total:
			pull[i] = hint[i] * 0.7 + _lr[bins[i]] * 1.1
			if img[i * 4 + 3] < 64:
				pull[i] = -50.0
			elif clear:
				pull[i] = 6.0
		if not fixed.is_empty():
			for i in total:
				if fixed[i] > 0:
					pull[i] = 60.0 if fixed[i] == PERSON else -60.0
		for pass_ in 6:
			for i in total:
				var s := pull[i]
				if i >= w: s += m[i - w] * down[i - w]
				if i > 0: s += m[i - 1] * right[i - 1]
				if i < total - 1: s += m[i + 1] * right[i]
				if i < total - w: s += m[i + w] * down[i]
				m[i] = clampf(s * 0.6, -1.0, 1.0)
	_keep_main(m, fixed, 0.2)
	return m


## Sem saber ainda quem é a personagem: cor comum na borda é cenário, cor que quase não
## aparece lá é dela.
func _first_colors(bins: PackedInt32Array, fixed: PackedByteArray) -> void:
	var a := PackedFloat32Array()
	var b := PackedFloat32Array()
	a.resize(BINS)
	b.resize(BINS)
	var nb := 0.0
	for i in bins.size():
		a[bins[i]] += 1.0
		if _known[i] and (fixed.is_empty() or fixed[i] != PERSON):
			b[bins[i]] += 1.0
			nb += 1.0
	a = _blur(a)
	b = _blur(b)
	_lr.resize(BINS)
	for i in BINS:
		var share := (b[i] / maxf(nb, 1.0) + 0.00002) / (a[i] / bins.size() + 0.00002)
		_lr[i] = clampf(-1.5 * log(share * 4.0), -4.0, 4.0)


## Histogramas de cor dos dois lados, suavizados entre cores vizinhas.
func _learn_colors(bins: PackedInt32Array, m: PackedFloat32Array, fixed: PackedByteArray) -> void:
	var a := PackedFloat32Array()
	var b := PackedFloat32Array()
	a.resize(BINS)
	b.resize(BINS)
	var na := 0.0
	var nb := 0.0
	for i in bins.size():
		var q := m[i]
		if q > 0.0:
			a[bins[i]] += q
			na += q
		else:
			b[bins[i]] -= q
			nb -= q
	for f in marks: # o que a pessoa marcou ensina mais
		var mk: PackedByteArray = marks[f]
		var n := 0
		for v in mk:
			n += 1 if v > 0 else 0
		var extra := (na + nb) * 0.25 / maxi(n, 1)
		for i in mk.size():
			if mk[i] == PERSON:
				a[_bin(_small[f], i)] += extra
				na += extra
			elif mk[i] == SCENE:
				b[_bin(_small[f], i)] += extra
				nb += extra
	a = _blur(a)
	b = _blur(b)
	_lr.resize(BINS)
	for i in BINS:
		_lr[i] = clampf(log((a[i] / maxf(na, 1.0) + 0.00008) / (b[i] / maxf(nb, 1.0) + 0.00008)), -4.0, 4.0)


static func _blur(v: PackedFloat32Array) -> PackedFloat32Array:
	for step in [1, 16, 256]:
		var out := v.duplicate()
		for i in BINS:
			var c: int = (i / step) % 16
			out[i] = v[i] * 0.6 + (v[i - step] if c > 0 else 0.0) * 0.2 + (v[i + step] if c < 15 else 0.0) * 0.2
		v = out
	return v


## Fica com o pedaço principal (e os grandes ou marcados); tampa furinhos.
func _keep_main(m: PackedFloat32Array, fixed: PackedByteArray, least: float) -> void:
	for sign_ in [1.0, -1.0]:
		var seen := PackedByteArray()
		seen.resize(m.size())
		var parts := []
		var top := 0
		for i in m.size():
			if seen[i] or m[i] * sign_ <= 0.0:
				continue
			var list := PackedInt32Array([i])
			seen[i] = 1
			var at := 0
			var keep := false
			while at < list.size():
				var c := list[at]
				at += 1
				var x := c % w
				if not fixed.is_empty() and fixed[c] == (PERSON if sign_ > 0.0 else SCENE):
					keep = true
				if sign_ < 0.0 and (x == 0 or x == w - 1 or c < w or c >= m.size() - w):
					keep = true # cenário que chega à borda
				if x > 0 and not seen[c - 1] and m[c - 1] * sign_ > 0.0:
					seen[c - 1] = 1
					list.append(c - 1)
				if x < w - 1 and not seen[c + 1] and m[c + 1] * sign_ > 0.0:
					seen[c + 1] = 1
					list.append(c + 1)
				if c >= w and not seen[c - w] and m[c - w] * sign_ > 0.0:
					seen[c - w] = 1
					list.append(c - w)
				if c < m.size() - w and not seen[c + w] and m[c + w] * sign_ > 0.0:
					seen[c + w] = 1
					list.append(c + w)
			top = maxi(top, list.size())
			parts.append([list, keep])
		var small: float = top * least if sign_ > 0.0 else m.size() * 0.0015
		if sign_ < 0.0 and count == 1:
			# imagem parada: sem movimento para comparar, uma área fechada dentro da figura
			# quase sempre é roupa ou cabelo da cor do fundo; um clique em "É cenário" abre
			small = INF
		for p in parts:
			if not p[1] and p[0].size() < small and not (clear and sign_ > 0.0):
				for c in p[0]:
					m[c] = -m[c] if m[c] != 0.0 else -sign_


# ---------- por quadro ----------
## Máscara reduzida do quadro: > 0 = personagem.
func mask(f: int) -> PackedFloat32Array:
	if _done.has(f):
		return _done[f]
	var out: PackedFloat32Array
	var fixed: PackedByteArray = marks.get(f, PackedByteArray())
	if clear and fixed.is_empty():
		out = PackedFloat32Array()
		out.resize(w * h)
		for i in out.size():
			out[i] = 1.0 if _small[f][i * 4 + 3] > 63 else -1.0
	elif count == 1:
		out = _body
	elif not still or clear:
		out = _divide(_small[f], _hint, fixed, false)
	else:
		var img := _small[f]
		var hint := PackedFloat32Array()
		hint.resize(w * h)
		for i in hint.size():
			var d := _far(img, _plate, i)
			var t := clampf((d - _limit * 0.5) / (_limit * 0.7), 0.0, 1.0)
			var other: float = 5.0 if _body[i] < 0.0 else _lr[_bin(img, i)] * 1.5
			hint[i] = lerpf(_body[i] * 6.0, other, t)
		out = _divide(img, hint, fixed, false)
	_done[f] = out
	return out


## Marca um ponto (raio em pontos reduzidos). Chamar learn() no fim do gesto.
func paint(f: int, at: Vector2, radius: float, kind: int) -> void:
	if not marks.has(f):
		var e := PackedByteArray()
		e.resize(w * h)
		marks[f] = e
	var m: PackedByteArray = marks[f]
	for y in range(maxi(0, floori(at.y - radius)), mini(h, ceili(at.y + radius) + 1)):
		for x in range(maxi(0, floori(at.x - radius)), mini(w, ceili(at.x + radius) + 1)):
			if Vector2(x + 0.5, y + 0.5).distance_to(at) <= maxf(radius, 0.71):
				m[y * w + x] = kind
	marks[f] = m


## Clique: marca a região inteira de cor parecida em volta do ponto.
func paint_region(f: int, at: Vector2, kind: int) -> void:
	var p := Vector2i(at).clamp(Vector2i.ZERO, Vector2i(w - 1, h - 1))
	paint(f, at, 1.0, kind)
	var img := _small[f]
	var from := p.y * w + p.x
	var m: PackedByteArray = marks[f]
	var seen := PackedByteArray()
	seen.resize(w * h)
	var list := PackedInt32Array([from])
	seen[from] = 1
	var at_i := 0
	while at_i < list.size() and list.size() < w * h / 3:
		var c := list[at_i]
		at_i += 1
		m[c] = kind
		for s in [-1, 1, -w, w]:
			var n: int = c + s
			if n < 0 or n >= w * h or seen[n] or (absi(s) == 1 and n / w != c / w):
				continue
			var a := n * 4
			var b := c * 4
			var o := from * 4
			var near := absi(img[a] - img[b]) + absi(img[a + 1] - img[b + 1]) + absi(img[a + 2] - img[b + 2])
			var far := absi(img[a] - img[o]) + absi(img[a + 1] - img[o + 1]) + absi(img[a + 2] - img[o + 2])
			if near < 22 and far < 60 and img[a + 3] > 63:
				seen[n] = 1
				list.append(n)
	marks[f] = m


## Imagem LA8 do tamanho real: alfa 255 = personagem. A faixa em volta da borda é
## decidida ponto a ponto pela cor.
func full_mask(f: int, img: Image) -> Image:
	if clear and not marks.has(f): # o recorte já veio pronto
		var own := BitMap.new()
		own.create_from_image_alpha(img, 0.25)
		return bit_image(own)
	var m := mask(f)
	var la := PackedByteArray()
	la.resize(m.size() * 2)
	for i in m.size():
		la[i * 2 + 1] = clampi(roundi(127.5 + m[i] * 127.5), 0, 255)
	var out := Image.create_from_data(w, h, false, Image.FORMAT_LA8, la)
	if size == Vector2i(w, h):
		return _hard(out)
	out.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	var a := out.get_data()
	var px := img.get_data()
	var kx := float(size.x) / w
	var ky := float(size.y) / h
	for i in m.size():
		var x := i % w
		var y := i / w
		var here := m[i] > 0.0
		if not ((x > 0 and (m[i - 1] > 0.0) != here) or (x < w - 1 and (m[i + 1] > 0.0) != here)
				or (y > 0 and (m[i - w] > 0.0) != here) or (y < h - 1 and (m[i + w] > 0.0) != here)):
			continue
		# cores dos dois lados aqui perto
		var ca := Vector3.ZERO
		var cb := Vector3.ZERO
		var na := 0
		var nb := 0
		for yy in range(maxi(0, y - 2), mini(h, y + 3)):
			for xx in range(maxi(0, x - 2), mini(w, x + 3)):
				var j := yy * w + xx
				var o := j * 4
				var c := Vector3(_small[f][o], _small[f][o + 1], _small[f][o + 2])
				if m[j] > 0.5:
					ca += c
					na += 1
				elif m[j] < -0.5:
					cb += c
					nb += 1
		if na == 0 or nb == 0:
			continue
		ca /= na
		cb /= nb
		var gap := maxf(ca.distance_to(cb), 20.0)
		for fy in range(floori(y * ky), mini(size.y, ceili((y + 1) * ky))):
			for fx in range(floori(x * kx), mini(size.x, ceili((x + 1) * kx))):
				var j := fy * size.x + fx
				var c := Vector3(px[j * 4], px[j * 4 + 1], px[j * 4 + 2])
				var lean := clampf((c.distance_to(cb) - c.distance_to(ca)) / gap, -1.0, 1.0)
				a[j * 2 + 1] = clampi(roundi(a[j * 2 + 1] + lean * 110.0), 0, 255)
	return _hard(Image.create_from_data(size.x, size.y, false, Image.FORMAT_LA8, a))


## Alfa 0 ou 255: é o que blit_rect_mask e BitMap esperam.
static func _hard(img: Image) -> Image:
	var bm := BitMap.new()
	bm.create_from_image_alpha(img, 0.5)
	return bit_image(bm)


static func bit_image(bm: BitMap) -> Image:
	var l := bm.convert_to_image() # 1 byte por ponto: 0 ou 255
	var size_ := l.get_size()
	l.resize(size_.x * 2, size_.y, Image.INTERPOLATE_NEAREST) # cada byte duas vezes = luz e alfa
	return Image.create_from_data(size_.x, size_.y, false, Image.FORMAT_LA8, l.get_data())

class_name GifReader
extends RefCounted
## Lê GIF quadro a quadro, já composto (cada quadro sai inteiro). O arquivo pode vir
## de qualquer lugar: tudo tem limite e nada é lido fora dele.
## Uso: open(bytes) == "" e depois next() até vir null.

const MAX_WORK := 500 * 1000 * 1000 # pontos decodificados num arquivo

var size := Vector2i.ZERO
var count := 0                    # quadros no arquivo
var delays := PackedInt32Array()  # centésimos de segundo

var _b := PackedByteArray()
var _at := 0
var _start := 0
var _global := PackedInt32Array()
var _canvas: Image
var _undo: Image                  # como estava antes do quadro que pede "voltar"
var _wipe := Rect2i()             # área a limpar antes do próximo quadro
var _dispose := 0
var _clear := -1                  # índice transparente
var _work := 0


static func is_gif(b: PackedByteArray) -> bool:
	return b.size() > 13 and b.slice(0, 6).get_string_from_ascii() in ["GIF87a", "GIF89a"]


## "" ou o motivo da recusa.
func open(bytes: PackedByteArray) -> String:
	if not is_gif(bytes) or bytes.size() > Limits.MAX_GIF_BYTES:
		return "GIF inválido ou com mais de %d MB" % (Limits.MAX_GIF_BYTES / 1048576)
	_b = bytes
	size = Vector2i(_b.decode_u16(6), _b.decode_u16(8))
	if size.x < 1 or size.y < 1 or size.x > Limits.IMPORT_MAX_DIM or size.y > Limits.IMPORT_MAX_DIM:
		return "GIF grande demais (até %d pixels de lado)" % Limits.IMPORT_MAX_DIM
	_at = 13
	if _b[10] & 0x80:
		_global = _palette(2 << (_b[10] & 7))
	_start = _at
	_scan()
	if count == 0:
		return "GIF sem imagens"
	_at = _start
	_canvas = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	return ""


## Conta os quadros e lê as durações sem decodificar nada.
func _scan() -> void:
	var delay := 0
	while _at < _b.size() and count < Limits.MAX_GIF_FRAMES:
		var kind := _b[_at]
		_at += 1
		if kind == 0x21 and _at + 6 < _b.size():
			if _b[_at] == 0xF9:
				delay = _b.decode_u16(_at + 3)
			_at += 1
			_skip()
		elif kind == 0x2C and _at + 9 < _b.size():
			var flags := _b[_at + 8]
			_at += 9 + (3 * (2 << (flags & 7)) if flags & 0x80 else 0) + 1
			_skip()
			delays.append(delay)
			delay = 0
			count += 1
		else:
			return


func _skip() -> void:
	while _at < _b.size():
		var n := _b[_at]
		_at += 1 + n
		if n == 0:
			return


func _palette(n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(256) # índice fora da paleta = transparente
	if _at + n * 3 <= _b.size():
		for i in n:
			out[i] = _b[_at + i * 3] | (_b[_at + i * 3 + 1] << 8) | (_b[_at + i * 3 + 2] << 16) | (255 << 24)
	_at += n * 3
	return out


## O próximo quadro inteiro (não modificar), ou null no fim.
func next() -> Image:
	while _at < _b.size() and _work < MAX_WORK:
		var kind := _b[_at]
		_at += 1
		if kind == 0x21 and _at + 6 < _b.size():
			if _b[_at] == 0xF9:
				_dispose = (_b[_at + 2] >> 2) & 7
				_clear = _b[_at + 5] if _b[_at + 2] & 1 else -1
			_at += 1
			_skip()
		elif kind == 0x2C and _at + 9 < _b.size():
			return _frame()
		else:
			break
	_at = _b.size()
	return null


func _frame() -> Image:
	if _undo != null:
		_canvas = _undo
		_undo = null
	if _wipe.has_area():
		_canvas.fill_rect(_wipe, Color(0, 0, 0, 0))
		_wipe = Rect2i()
	var r := Rect2i(_b.decode_u16(_at), _b.decode_u16(_at + 2), _b.decode_u16(_at + 4), _b.decode_u16(_at + 6))
	var flags := _b[_at + 8]
	_at += 9
	var colors := _palette(2 << (flags & 7)) if flags & 0x80 else _global.duplicate()
	if colors.is_empty():
		colors.resize(256)
	if _clear >= 0:
		colors[_clear] = 0
	var bits := _b[_at] if _at < _b.size() else 0
	_at += 1
	var data := PackedByteArray()
	while _at < _b.size():
		var n := _b[_at]
		if n == 0:
			_at += 1
			break
		data.append_array(_b.slice(_at + 1, _at + 1 + n))
		_at += 1 + n
	var total := r.size.x * r.size.y
	_work += total
	if bits >= 2 and bits <= 8 and total > 0 and r.size.x <= Limits.IMPORT_MAX_DIM and r.size.y <= Limits.IMPORT_MAX_DIM:
		var px := _lzw(data, bits, colors, total)
		px.resize(total) # quadro cortado: o resto fica transparente
		var img := Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, px.to_byte_array())
		if flags & 0x40:
			img = _rows(img)
		if _dispose == 3:
			_undo = _canvas.duplicate()
		_canvas.blend_rect(img, Rect2i(Vector2i.ZERO, r.size), r.position)
		if _dispose == 2:
			_wipe = r
	_dispose = 0
	_clear = -1
	return _canvas


## Entrelaçado: as linhas vêm de 8 em 8, depois as do meio.
static func _rows(img: Image) -> Image:
	var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	var from := 0
	for pass_ in [[0, 8], [4, 8], [2, 4], [1, 2]]:
		for y in range(pass_[0], img.get_height(), pass_[1]):
			out.blit_rect(img, Rect2i(0, from, img.get_width(), 1), Vector2i(0, y))
			from += 1
	return out


## Cada código repete um trecho que já saiu, mais um ponto: guarda só onde ele começa.
## Assim o trabalho é por código, não por ponto. Já escreve a cor final.
static func _lzw(data: PackedByteArray, bits: int, colors: PackedInt32Array, total: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var starts := PackedInt32Array()
	var sizes := PackedInt32Array()
	starts.resize(4096)
	sizes.resize(4096)
	var clear := 1 << bits
	var free := clear + 2
	var width := bits + 1
	var mask := (1 << width) - 1
	var acc := 0
	var have := 0
	var pos := 0
	var n := data.size()
	var last := -1
	var last_size := 0
	var made := 0
	while made < total:
		while have < width:
			if pos >= n:
				return out
			acc |= data[pos] << have
			pos += 1
			have += 8
		var code := acc & mask
		acc >>= width
		have -= width
		var now := 1
		if code < clear:
			out.append(colors[code])
		elif code == clear:
			free = clear + 2
			width = bits + 1
			mask = (1 << width) - 1
			last = -1
			continue
		elif code == clear + 1:
			break
		elif code < free:
			now = sizes[code]
			out.append_array(out.slice(starts[code], starts[code] + now))
		elif code == free and last >= 0:
			now = last_size + 1
			out.append_array(out.slice(last, last + last_size))
			out.append(out[last])
		else:
			break # corrompido
		if last >= 0 and free < 4096:
			starts[free] = last
			sizes[free] = last_size + 1
			free += 1
			if free > mask and width < 12:
				width += 1
				mask = (1 << width) - 1
		last = made
		last_size = now
		made += now
	return out

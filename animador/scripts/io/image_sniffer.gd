class_name ImageSniffer
extends RefCounted
## Lê só o cabeçalho de PNG/JPEG/WebP para descobrir formato e dimensões ANTES
## de decodificar (evita "bombas de descompressão": arquivo pequeno que vira
## imagem gigante na memória). Não confia na extensão do arquivo.
## Retorna {"format": "png"|"jpg"|"webp", "w": int, "h": int} ou {} se inválido.


static func inspect(b: PackedByteArray) -> Dictionary:
	if b.size() >= 24 and b[0] == 0x89 and b[1] == 0x50 and b[2] == 0x4E and b[3] == 0x47:
		return _png(b)
	if b.size() >= 4 and b[0] == 0xFF and b[1] == 0xD8 and b[2] == 0xFF:
		return _jpg(b)
	if b.size() >= 30 and b.slice(0, 4).get_string_from_ascii() == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WEBP":
		return _webp(b)
	return {}


static func _be32(b: PackedByteArray, i: int) -> int:
	return (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3]


static func _png(b: PackedByteArray) -> Dictionary:
	if b.slice(12, 16).get_string_from_ascii() != "IHDR":
		return {}
	return _ok("png", _be32(b, 16), _be32(b, 20))


static func _jpg(b: PackedByteArray) -> Dictionary:
	var i := 2
	var n := b.size()
	while i + 4 <= n:
		if b[i] != 0xFF:
			return {}
		while i < n and b[i] == 0xFF:
			i += 1
		if i >= n:
			return {}
		var m := b[i]
		i += 1
		if m == 0xD8 or m == 0x01 or (m >= 0xD0 and m <= 0xD7):
			continue
		if m == 0xD9 or m == 0xDA:
			return {} # fim/scan antes de achar o SOF
		if i + 2 > n:
			return {}
		var seg := (b[i] << 8) | b[i + 1]
		if m >= 0xC0 and m <= 0xCF and m != 0xC4 and m != 0xC8 and m != 0xCC:
			if i + 7 > n:
				return {}
			return _ok("jpg", (b[i + 5] << 8) | b[i + 6], (b[i + 3] << 8) | b[i + 4])
		if seg < 2:
			return {}
		i += seg
	return {}


static func _webp(b: PackedByteArray) -> Dictionary:
	var kind := b.slice(12, 16).get_string_from_ascii()
	match kind:
		"VP8X":
			return _ok("webp", 1 + (b[24] | (b[25] << 8) | (b[26] << 16)), 1 + (b[27] | (b[28] << 8) | (b[29] << 16)))
		"VP8L":
			if b[20] != 0x2F:
				return {}
			var bits := b[21] | (b[22] << 8) | (b[23] << 16) | (b[24] << 24)
			return _ok("webp", (bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1)
		"VP8 ":
			if b[23] != 0x9D or b[24] != 0x01 or b[25] != 0x2A:
				return {}
			return _ok("webp", (b[26] | (b[27] << 8)) & 0x3FFF, (b[28] | (b[29] << 8)) & 0x3FFF)
	return {}


static func _ok(fmt: String, w: int, h: int) -> Dictionary:
	if w <= 0 or h <= 0 or w > Limits.MAX_IMAGE_DIM or h > Limits.MAX_IMAGE_DIM:
		return {}
	return {"format": fmt, "w": w, "h": h}


## Decodifica com segurança. Retorna null se inválido ou grande demais.
static func decode(b: PackedByteArray) -> Image:
	var info := inspect(b)
	if info.is_empty():
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match info["format"]:
		"png": err = img.load_png_from_buffer(b)
		"jpg": err = img.load_jpg_from_buffer(b)
		"webp": err = img.load_webp_from_buffer(b)
	if err != OK or img.is_empty() or img.get_width() > Limits.MAX_IMAGE_DIM or img.get_height() > Limits.MAX_IMAGE_DIM:
		return null
	return img

class_name AnimClip
extends RefCounted
## Uma animação: tracks[piece_id][prop] -> Track.
## Props: "x","y" (posição), "r" (rotação, rad), "sx","sy" (escala)
## "o" (opacidade, 0 a 1), "i" (qual quadro de Piece.frames, sempre em degrau) e "m" (forma da malha, DeformTrack).

const PROPS := ["x", "y", "r", "sx", "sy"]
const NUMERIC := ["x", "y", "r", "sx", "sy", "o"] # as que têm curva

var name := "Animação"
var fps := 12
var length := 24 # frames
var loop := true
var tracks := {}


func track(piece_id: String, prop: String, create := false) -> Track:
	if not tracks.has(piece_id):
		if not create:
			return null
		tracks[piece_id] = {}
	var per: Dictionary = tracks[piece_id]
	if not per.has(prop):
		if not create:
			return null
		per[prop] = DeformTrack.new() if prop == "m" else Track.new()
	return per[prop]


func set_key(piece_id: String, prop: String, frame: int, value: Variant, mode: int = Track.Interp.LINEAR) -> bool:
	if prop == "m":
		if frame < 0 or frame >= length or not value is PackedVector2Array:
			return false
		return (track(piece_id, "m", true) as DeformTrack).set_shape(frame, value, mode)
	if prop == "i":
		mode = Track.Interp.STEP
	if not (prop in NUMERIC or prop == "i") or frame < 0 or frame >= length:
		return false
	return track(piece_id, prop, true).set_key(frame, value, mode)


func key_frames(piece_id: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	if tracks.has(piece_id):
		for prop in tracks[piece_id]:
			for f in (tracks[piece_id][prop] as Track).times:
				if not out.has(f):
					out.append(f)
	out.sort()
	return out


func remove_piece(piece_id: String) -> void:
	tracks.erase(piece_id)


func wrap_frame(frame: float) -> float:
	if loop and length > 0:
		return fposmod(frame, float(length))
	return clampf(frame, 0.0, float(maxi(length - 1, 0)))


func to_dict() -> Dictionary:
	var t := {}
	for pid in tracks:
		t[pid] = {}
		for prop in tracks[pid]:
			t[pid][prop] = (tracks[pid][prop] as Track).to_dict()
	return {"name": name, "fps": fps, "length": length, "loop": loop, "tracks": t}


static func from_dict(d: Variant) -> AnimClip:
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var c := AnimClip.new()
	c.name = Limits.clean_name(d.get("name"), "Animação")
	c.fps = int(Limits.num(d.get("fps"), 12, 1, 120))
	c.length = int(Limits.num(d.get("length"), 24, 1, Limits.MAX_FRAMES))
	c.loop = d.get("loop", true) == true
	var raw = d.get("tracks", {})
	if typeof(raw) != TYPE_DICTIONARY or raw.size() > Limits.MAX_PIECES:
		return null
	for pid in raw:
		if not Limits.valid_id(pid) or typeof(raw[pid]) != TYPE_DICTIONARY:
			return null
		for prop in raw[pid]:
			if not prop in ["m", "i"] and not prop in NUMERIC:
				return null
			var tr: Track = DeformTrack.parse(raw[pid][prop]) if prop == "m" else Track.from_dict(raw[pid][prop])
			if tr == null:
				return null
			if not c.tracks.has(pid):
				c.tracks[pid] = {}
			c.tracks[pid][prop] = tr
	return c

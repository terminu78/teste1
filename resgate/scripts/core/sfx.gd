extends Node
## Efeitos com canais reaproveitados e uma trilha em laço.

const VOICES := 8
const NAMES := ["jump", "land", "dash", "swing", "hit", "hurt", "kill", "heal", "lamp", "throw", "slam", "roar", "click", "crack", "win"]

var _sounds := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _music := AudioStreamPlayer.new()
var _track := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: String in NAMES:
		_sounds[n] = load("res://audio/%s.wav" % n)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.volume_db = -5.0
		add_child(p)
		_voices.append(p)
	_music.volume_db = -11.0
	add_child(_music)


func play(sound: String, pitch := 1.0) -> void:
	if not Game.sfx_on:
		return
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = _sounds[sound]
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()


func music(track: String) -> void:
	_track = track
	_music.stop()
	if track == "" or not Game.music_on:
		return
	var s: AudioStreamOggVorbis = load("res://audio/%s.ogg" % track)
	s.loop = true
	_music.stream = s
	_music.play()


func refresh_music() -> void:
	music(_track)

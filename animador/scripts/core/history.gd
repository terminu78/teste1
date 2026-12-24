class_name History
extends RefCounted
## Desfazer/refazer por instantâneos. Cada edição (ou gesto inteiro, como um
## arrasto) = begin() ... commit(). Guarda o JSON do projeto e, se informado,
## os bytes de imagens que a operação sobrescreve (ex.: corte).
## Limites de memória: MAX_ENTRIES entradas e MAX_BYTES no total.

const MAX_ENTRIES := 100
const MAX_BYTES := 64 * 1024 * 1024

var dir_name := ""
var _undo: Array = []
var _redo: Array = []
var _pending := {}
var _bytes := 0


func _init(dir := "") -> void:
	dir_name = dir


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func clear() -> void:
	_undo.clear()
	_redo.clear()
	_pending = {}
	_bytes = 0


## Marca o estado ANTES da edição. `files` = caminhos relativos de imagens que serão sobrescritas.
func begin(project: AnimProject, label: String, files: Variant = []) -> void:
	if _pending.is_empty():
		_pending = _snapshot(project, label, files)


## A edição falhou no meio: volta ao que era antes dela.
func rollback(project: AnimProject) -> void:
	if not _pending.is_empty():
		_restore(project, _pending)
	_pending = {}


func cancel() -> void:
	_pending = {}


## Fecha a edição. Retorna false (e não cria entrada) se nada mudou.
func commit(project: AnimProject) -> bool:
	if _pending.is_empty():
		return false
	var e := _pending
	_pending = {}
	if JSON.stringify(project.to_dict()) == e["json"]:
		return false
	_undo.append(e)
	_bytes += e["bytes"]
	for r in _redo:
		_bytes -= r["bytes"]
	_redo.clear()
	while (_undo.size() > MAX_ENTRIES or _bytes > MAX_BYTES) and not _undo.is_empty():
		_bytes -= _undo.pop_front()["bytes"]
	return true


## Retorna o rótulo da ação desfeita, ou "" se não havia nada.
func undo(project: AnimProject) -> String:
	return _step(project, _undo, _redo)


func redo(project: AnimProject) -> String:
	return _step(project, _redo, _undo)


func _step(project: AnimProject, from: Array, to: Array) -> String:
	if not _pending.is_empty() or from.is_empty():
		return ""
	var e: Dictionary = from.back()
	var cur := _snapshot(project, e["label"], e["files"].keys())
	if not _restore(project, e):
		return ""
	from.pop_back()
	_bytes += cur["bytes"] - e["bytes"]
	to.append(cur)
	return e["label"]


func _snapshot(project: AnimProject, label: String, files: Variant) -> Dictionary:
	var json := JSON.stringify(project.to_dict())
	var fb := {}
	var total := json.length()
	for rel in files:
		var b := ProjectIO.read_bytes(dir_name, rel)
		if not b.is_empty():
			fb[rel] = b
			total += b.size()
	return {"label": label, "json": json, "files": fb, "bytes": total}


func _restore(project: AnimProject, e: Dictionary) -> bool:
	var parser := JSON.new()
	if parser.parse(e["json"]) != OK:
		return false
	var r := AnimProject.from_dict(parser.data)
	if r["project"] == null:
		return false
	for rel in e["files"]:
		ProjectIO.write_bytes(dir_name, rel, e["files"][rel])
	project.assign(r["project"])
	return true

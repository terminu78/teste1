class_name AgeVerifier
extends RefCounted
## Ponto de integração da verificação de idade.
## Para usar um serviço real, estenda esta classe, inicie o serviço em verify()
## e emita `completed`. Ele pode ser assíncrono. A tela não muda.

enum Result { APPROVED, DENIED, INVALID }

signal completed(result: Result)


func verify(_day: int, _month: int, _year: int) -> void:
	# Falha fechada: sem implementação, ninguém passa.
	completed.emit(Result.DENIED)

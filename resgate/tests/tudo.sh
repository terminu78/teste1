#!/bin/sh
# Roda as treze partes dos testes ao mesmo tempo, cada uma com a sua pasta de save.
cd "$(dirname "$0")/.."
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
for p in combate vidas maos sonho fisica robo robo2 robo3 robo4 sogra ondas casa finais; do
	(XDG_DATA_HOME="$D/$p" PARTE=$p timeout 100 godot --headless --path . --fixed-fps 60 res://tests/tests.tscn > "$D/$p.txt" 2>&1; echo "== $p: saída $?" >> "$D/$p.txt") &
done
wait
cat "$D"/*.txt | grep -vE "^Godot Engine|^$"
! grep -qE "^FALHA|SCRIPT ERROR|saída [1-9]" "$D"/*.txt

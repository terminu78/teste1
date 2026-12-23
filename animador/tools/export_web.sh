#!/usr/bin/env bash
# Gera o site do animador em <repo>/docs (pasta publicada pelo GitHub Pages).
# Uso: GODOT=/caminho/do/godot tools/export_web.sh   (requer os export templates)
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(cd .. && pwd)/docs"
mkdir -p "$out"
"${GODOT:-godot}" --headless --path . --import
"${GODOT:-godot}" --headless --path . --export-release Web "$out/index.html"
cp web/import.js web/video.js "$out/"
touch "$out/.nojekyll" "$out/.gdignore" # .gdignore: o outro projeto Godot ignora esta pasta
ls -la "$out"

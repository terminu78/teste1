#!/bin/sh
# Gera build/pagina (web, pronta para hospedar) e build/windows/DeNovoAmor.exe.
set -e
cd "$(dirname "$0")/.."
rm -rf build/web build/pagina build/windows && mkdir -p build/web build/pagina build/windows
godot --headless --path . --import
godot --headless --path . --export-release Web & godot --headless --path . --export-release Windows; wait
cp build/web/index.js build/web/index.pck build/web/*.worklet.js build/pagina/
split -b 20M -d -a 1 --additional-suffix=.wasm build/web/index.wasm build/pagina/motor-
mv build/pagina/motor-1.wasm build/pagina/motor-2.wasm && mv build/pagina/motor-0.wasm build/pagina/motor-1.wasm
sed "s/WASM_SIZE/$(stat -c %s build/web/index.wasm)/; s/PCK_SIZE/$(stat -c %s build/web/index.pck)/" web/index.html > build/pagina/index.html

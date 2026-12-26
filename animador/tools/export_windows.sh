#!/usr/bin/env bash
# Gera build/AnimadorDePecas-Windows.zip (programa para Windows 10/11 de 64 bits).
# Uso: GODOT=/caminho/do/godot TEMPLATE=windows_release_x86_64.exe tools/export_windows.sh
#        OPENH264=/pasta/do/codigo/openh264-2.7.0   (https://github.com/cisco/openh264)
# Requer mingw (gcc e g++ x86_64-w64-mingw32) e nasm para o codificador de GIF e MP4.
# Ícone do .exe (opcional): RCEDIT=rcedit.exe WINE=wine
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
dir=build/AnimadorDePecas
mkdir -p "$dir"
touch build/.gdignore
cross=x86_64-w64-mingw32
make -C "$OPENH264" -j"$(nproc)" OS=mingw_nt ARCH=x86_64 CC=$cross-gcc CXX=$cross-g++ AR=$cross-ar libopenh264.a >/dev/null
$cross-gcc -O2 -Wall -Wextra -I"$OPENH264/codec/api/wels" -c -o build/video.o pc/video.c
$cross-gcc -O2 -Wall -Wextra -c -o build/read_video.o pc/read_video.c
$cross-g++ -s -static -mwindows -o "$dir/animador_video.exe" build/video.o build/read_video.o "$OPENH264/libopenh264.a" -lshell32 -lole32
rm build/video.o build/read_video.o
cp "$TEMPLATE" build/modelo.exe
if [ -n "${RCEDIT:-}" ]; then
	${WINE:-wine} "$RCEDIT" build/modelo.exe --set-icon pc/icone.ico --set-version-string FileDescription "Animador de Peças" \
		--set-version-string ProductName "Animador de Peças" --set-version-string OriginalFilename "AnimadorDePecas.exe"
fi
"$godot" --headless --path . --import
"$godot" --headless --path . --export-release Windows "$dir/AnimadorDePecas.exe"
cp pc/LEIA-ME.txt pc/OPENH264-LICENCA.txt "$dir/"
rm -f build/modelo.exe build/AnimadorDePecas-Windows.zip
(cd build && zip -qr -9 AnimadorDePecas-Windows.zip AnimadorDePecas)
ls -la "$dir" build/*.zip

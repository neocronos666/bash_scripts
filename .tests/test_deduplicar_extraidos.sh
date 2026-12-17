#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/scrapping/peinar-datos/deduplicar.sh"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
PASADOS=0
ok() { printf 'OK %s\n' "$1"; ((PASADOS+=1)); }
run() { "$SCRIPT" "$@" > "$TMP/salida" 2>&1 || { cat "$TMP/salida"; return 1; }; }
rechazar() { if "$SCRIPT" "$@" > "$TMP/salida" 2>&1; then printf 'Se aceptó indebidamente: %s\n' "$*"; return 1; fi; }

d="$TMP/mover_extraidos"; mkdir "$d"
touch "$d/juego.7z" "$d/juego.iso" "$d/juego2.zip" "$d/juego2.cue" "$d/juego2.bin" "$d/juego2.otro" "$d/juego2" "$d/juego2.001" "$d/juego2.rev"
printf 'FILE "juego2.bin" BINARY\n' > "$d/juego2.cue"
run --comprimidos "$d" --mover-archivos --dry-run
grep -q 'Plan: 4 elemento(s)' "$TMP/salida"
[[ ! -e "$d/.DUPLICADOS" && -f "$d/juego.iso" ]]
ok simulacion
run --comprimidos "$d" --mover-archivos -y
[[ -f "$d/juego.7z" && -f "$d/juego2.zip" ]]
[[ -f "$d/.DUPLICADOS/juego.iso" && ! -e "$d/juego.iso" ]]
for e in cue bin otro; do [[ -f "$d/.DUPLICADOS/juego2---extraidos/juego2.$e" && ! -e "$d/juego2.$e" ]]; done
grep -q 'FILE "juego2.bin"' "$d/.DUPLICADOS/juego2---extraidos/juego2.cue"
[[ -f "$d/juego2" && -f "$d/juego2.001" && -f "$d/juego2.rev" ]]
ok conservar_comprimidos_y_grupo_extraido

d="$TMP/mover_comprimidos"; mkdir "$d"
touch "$d/Game.7z" "$d/Game.ISO" "$d/otro.zip" "$d/otro.bin" "$d/otro.cue" "$d/Solo.zip" "$d/Solo.7z" "$d/solo2.iso" "$d/Game2.zip" "$d/game2.iso"
run --comprimidos "$d" --archivos --mover-comprimido -y
[[ -f "$d/.DUPLICADOS/Game.7z" && -f "$d/.DUPLICADOS/otro.zip" ]]
[[ -f "$d/Game.ISO" && -f "$d/otro.bin" && -f "$d/otro.cue" ]]
[[ -f "$d/Solo.zip" && -f "$d/Solo.7z" && -f "$d/Game2.zip" && -f "$d/game2.iso" && -f "$d/solo2.iso" ]]
ok conservar_sueltos_sin_confundir_comprimidos_ni_mayusculas

d="$TMP/multipartes"; mkdir "$d"
touch "$d/Serie.part01.rar" "$d/Serie.part03.rar" "$d/Serie.iso" "$d/Serie.cue" "$d/Completo.7z.001" "$d/Completo.7z.002" "$d/Completo.bin"
run --comprimidos "$d" --archivos --mover-comprimido -y
grep -q 'posiblemente incompleto.*Serie' "$TMP/salida"
[[ -f "$d/.DUPLICADOS/Serie---partes/Serie.part01.rar" && -f "$d/.DUPLICADOS/Serie---partes/Serie.part03.rar" ]]
[[ -f "$d/.DUPLICADOS/Completo---partes/Completo.7z.001" && -f "$d/.DUPLICADOS/Completo---partes/Completo.7z.002" ]]
[[ -f "$d/Serie.iso" && -f "$d/Serie.cue" && -f "$d/Completo.bin" ]]
ok multipartes_con_sueltos

d="$TMP/multipartes_conservar"; mkdir "$d"
touch "$d/Game.zip.001" "$d/Game.zip.002" "$d/Game.bin" "$d/Game.cue" "$d/Game.rar"
run --comprimidos "$d" --mover-archivos -y
[[ -f "$d/Game.zip.001" && -f "$d/Game.zip.002" && -f "$d/Game.rar" ]]
[[ -f "$d/.DUPLICADOS/Game---extraidos/Game.cue" && -f "$d/.DUPLICADOS/Game---extraidos/Game.bin" ]]
ok varios_formatos_mueven_grupo_una_vez

d="$TMP/recursivo"; mkdir -p "$d/uno" "$d/dos" "$d/Juego" "$d/.DUPLICADOS/Juego---extraidos"
touch "$d/uno/Game.zip" "$d/uno/Game.cue" "$d/uno/Game.bin" "$d/dos/Game.7z" "$d/dos/Game.cue" "$d/dos/Game.bin"
touch "$d/Juego.zip" "$d/Juego/Hijo.zip" "$d/Juego/Hijo.iso" "$d/.DUPLICADOS/Juego---extraidos/previo"
touch "$d/uno/Distinto.zip" "$d/dos/Distinto.iso" "$d/.DUPLICADOS/reserva.zip" "$d/.DUPLICADOS/reserva.iso"
run --comprimidos "$d" --mover-archivos --dry-run
grep -q 'No hay coincidencias\|Plan: 0 elemento(s)' "$TMP/salida"
run --comprimidos "$d" --mover-archivos -r -y
for grupo in Game---extraidos Game---extraidos---2; do
    [[ -f "$d/.DUPLICADOS/$grupo/Game.cue" && -f "$d/.DUPLICADOS/$grupo/Game.bin" ]]
done
[[ -f "$d/Juego/Hijo.iso" && -f "$d/uno/Distinto.zip" && -f "$d/dos/Distinto.iso" ]]
[[ -f "$d/.DUPLICADOS/reserva.iso" && -f "$d/.DUPLICADOS/Juego---extraidos/previo" ]]
ok recursivo_poda_mismo_padre_y_grupos_separados

d="$TMP/colision"; mkdir -p "$d/.DUPLICADOS/Disco---extraidos"
printf anterior > "$d/.DUPLICADOS/Disco---extraidos/Disco.cue"
touch "$d/Disco.zip" "$d/Disco.cue" "$d/Disco.bin" "$d/Nuevo.tar.gz" "$d/Nuevo.xyz"
run --comprimidos "$d" --mover-archivos -y
[[ $(cat "$d/.DUPLICADOS/Disco---extraidos/Disco.cue") == anterior ]]
[[ -f "$d/.DUPLICADOS/Disco---extraidos---2/Disco.cue" && -f "$d/.DUPLICADOS/Disco---extraidos---2/Disco.bin" ]]
[[ -f "$d/.DUPLICADOS/Nuevo.xyz" && -f "$d/Nuevo.tar.gz" ]]
ok colision_extension_compuesta_y_extension_arbitraria

d="$TMP/especial"; mkdir "$d" "$TMP/exterior"
n=$'Juego [a]*\nversión'
touch "$d/$n.zip" "$d/$n.iso" "$d/Enlace.zip" "$TMP/exterior/Enlace.iso" "$d/X.iso" "$TMP/exterior/X.zip"
ln -s "$TMP/exterior/Enlace.iso" "$d/Enlace.iso"
ln -s "$TMP/exterior/X.zip" "$d/X.zip"
run --comprimidos "$d" --archivos --mover-comprimido -y
[[ -f "$d/.DUPLICADOS/$n.zip" && -f "$d/$n.iso" ]]
[[ -L "$d/Enlace.iso" && -L "$d/X.zip" && -f "$d/Enlace.zip" && -f "$d/X.iso" ]]
ok nombres_especiales_y_enlaces

rechazar --comprimidos "$d" --archivos --mover-carpeta
rechazar --comprimidos "$d" --mover-carpeta --archivos
rechazar --comprimidos "$d" --archivos
rechazar --hash "$d" --archivos
rechazar --comprimidos "$d" --mover-archivos --mover-comprimido
ok opciones_invalidas

if command -v script >/dev/null; then
    d="$TMP/menu"; mkdir "$d"
    touch "$d/Disco.7z" "$d/Disco.iso"
    printf -v comando '%q ' "$SCRIPT"
    printf '1\n\n7\n2\n1\n*\n\n0\n' | (cd "$d"; TERM=dumb script -qec "$comando" /dev/null) > "$TMP/salida"
    grep -q 'Separar extraídos de comprimidos' "$TMP/salida"
    grep -q 'Archivos sueltos' "$TMP/salida"
    grep -q 'Operación cancelada' "$TMP/salida"
    [[ -f "$d/Disco.7z" && -f "$d/Disco.iso" && ! -e "$d/.DUPLICADOS" ]]
    ok nuevo_menu_cancelacion
fi
printf '\n%d casos aprobados.\n' "$PASADOS"

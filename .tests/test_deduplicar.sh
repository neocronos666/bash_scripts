#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/scrapping/peinar-datos/deduplicar.sh"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
PASSED=0

ok() { printf 'OK %s\n' "$1"; ((PASSED+=1)); }
run() { "$SCRIPT" "$@" > "$TMP/salida" 2>&1 || { cat "$TMP/salida"; return 1; }; }
rechazar() { if "$SCRIPT" "$@" > "$TMP/salida" 2>&1; then echo "Se aceptó indebidamente: $*"; return 1; fi; }

d="$TMP/frase"; mkdir -p "$d/sub" "$d/.DUPLICADOS"
for f in 'Doom (ES).zip' 'Doom (Es).zip' 'Doom (es).zip' 'Doom (eS).zip' 'Doom (EN).zip' 'x[ab].zip' 'xa.zip'; do
    printf '%s' "$f" > "$d/$f"
done
printf a > "$d/sub/otra (ES).zip"
printf previo > "$d/.DUPLICADOS/Doom (ES).zip"
ln -s "$d/Doom (ES).zip" "$d/enlace (ES)"
run --literal '(ES)' "$d" --dry-run
[[ ! -e "$d/.DUPLICADOS/Doom (ES).zip---2" ]]; ok simulacion
run --literal '(ES)' "$d" -y
[[ -f "$d/Doom (ES).zip" && -f "$d/.DUPLICADOS/Doom (ES).zip---2" ]]
[[ $(cat "$d/.DUPLICADOS/Doom (ES).zip") == previo && ! -e "$d/.DUPLICADOS/Doom (Es).zip" ]]
[[ ! -e "$d/.DUPLICADOS/otra (ES).zip" && ! -e "$d/.DUPLICADOS/enlace (ES)" ]]; ok literal_colision_no_recursivo
run --literal '[ab]' "$d" --mover -y
[[ -f "$d/.DUPLICADOS/x[ab].zip" && -f "$d/xa.zip" && ! -e "$d/x[ab].zip" ]]; ok metacaracteres
run --ignorar-mayusculas '(es)' "$d" --mover -r -y
for variante in ES Es es eS; do [[ ! -e "$d/Doom ($variante).zip" ]]; done
[[ -f "$d/.DUPLICADOS/otra (ES).zip" && -f "$d/Doom (EN).zip" ]]
[[ -L "$d/enlace (ES)" && ! -e "$d/.DUPLICADOS/.DUPLICADOS" ]]; ok insensible_recursivo_enlace
run --literal ausente "$d" -y
grep -q 'No hay coincidencias' "$TMP/salida"; ok sin_resultados

o="$TMP/origen"; t="$TMP/destino"; mkdir "$o" "$t"
printf original > "$t/Doom.zip"; printf mismo_nombre > "$o/Doom.zip"; printf otro > "$o/doom.zip"; printf nuevo > "$o/Heretic.zip"
run --unir "$o" "$t" -y
[[ $(cat "$t/Doom.zip") == original && $(cat "$t/.DUPLICADOS/Doom.zip") == mismo_nombre ]]
[[ -f "$t/doom.zip" && -f "$t/Heretic.zip" && -z $(ls -A "$o") ]]; ok union_sensible

mkdir -p "$o/sub" "$t/sub" "$o/.DUPLICADOS"
printf duplicado > "$o/sub/DOOM.zip"; printf nuevo > "$o/sub/Quake.zip"; printf excluir > "$o/.DUPLICADOS/Z"
run --unir "$o" "$t" -r -i -y
[[ -f "$t/.DUPLICADOS/DOOM.zip" && -f "$t/sub/Quake.zip" && -f "$o/.DUPLICADOS/Z" ]]; ok union_recursiva_insensible
rechazar --unir "$t/sub" "$t" -r -y; ok anidamiento_rechazado

h="$TMP/hash"; mkdir -p "$h/a" "$h/z" "$h/.DUPLICADOS"
printf 123 > "$h/a/Z.zip"; printf 123 > "$h/z/A.zip"; printf 456 > "$h/otro.zip"
printf 123 > "$h/"$'con\nsalto.zip'; printf 123 > "$h/.DUPLICADOS/anterior"
touch "$h/vacio1" "$h/vacio2"
run --hash "$h" -r -y
[[ -f "$h/z/A.zip" && -f "$h/.DUPLICADOS/A.zip---Z.zip" && -f "$h/.DUPLICADOS/A.zip---"$'con\nsalto.zip' ]]
[[ -f "$h/vacio1" && -f "$h/.DUPLICADOS/vacio1---vacio2" && -f "$h/otro.zip" && -f "$h/.DUPLICADOS/anterior" ]]; ok hash_contenido_orden_y_especiales
run --hash "$h" -r -y
grep -q 'No hay coincidencias' "$TMP/salida"; ok hash_idempotente

s="$TMP/seguridad"; mkdir "$s" "$TMP/externo"; printf test > "$s/x"
ln -s "$TMP/externo" "$s/.DUPLICADOS"
rechazar --literal x "$s" --mover -y
[[ -f "$s/x" && -z $(ls -A "$TMP/externo") ]]; ok cuarentena_enlace_rechazado
rechazar --literal '' "$d" -y; rechazar --hash "$TMP/no-existe" -y
rechazar --hash "$d" --mover; rechazar --literal x "$d" --copiar --mover
rechazar --hash "$d" --unir; ok entradas_invalidas

mkdir "$TMP/nuevo"; printf x > "$TMP/nuevo/abc"
rechazar --literal abc "$TMP/nuevo" </dev/null
[[ ! -e "$TMP/nuevo/.DUPLICADOS" ]]; ok confirmacion_no_interactiva
run --literal abc "$TMP/nuevo" --dry-run
[[ ! -e "$TMP/nuevo/.DUPLICADOS" ]]; ok simulacion_sin_creacion
run --literal abc "$TMP/nuevo" -y
[[ -f "$TMP/nuevo/.DUPLICADOS/abc" ]]; ok crear_cuarentena
printf '\n%d casos aprobados.\n' "$PASSED"

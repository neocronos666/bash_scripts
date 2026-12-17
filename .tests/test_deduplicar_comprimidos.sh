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

d="$TMP/simple"; mkdir -p "$d/Juego con espacios" "$d/Serie" "$d/Otro" "$d/solo/directorio" "$d/sub/Juego" "$d/.DUPLICADOS/Reserva"
printf contenido > "$d/Juego con espacios/rom.n64"
touch "$d/Juego con espacios.ZIP" "$d/Serie.tar.gz" "$d/Otro.7zip" "$d/solo.zip" "$d/directorio.zip" "$d/sub/Juego.rar" "$d/.DUPLICADOS/Reserva.zip"
mkdir "$d/MAYUS"; touch "$d/mayus.zip"
ln -s "$d/Serie.tar.gz" "$d/solo/directorio.zip"
run --comprimidos "$d" --mover-comprimido --dry-run
[[ ! -e "$d/.DUPLICADOS/Juego con espacios.ZIP" && -f "$d/Juego con espacios.ZIP" ]]
grep -q 'Plan: 4 elemento(s)' "$TMP/salida"
ok simulacion_nombre_y_extension
run --comprimidos "$d" --mover-comprimido -y
for f in 'Juego con espacios.ZIP' Serie.tar.gz Otro.7zip solo.zip; do [[ -f "$d/.DUPLICADOS/$f" && ! -e "$d/$f" ]]; done
[[ -f "$d/Juego con espacios/rom.n64" && -f "$d/directorio.zip" && -f "$d/sub/Juego.rar" && -f "$d/mayus.zip" ]]
[[ -f "$d/.DUPLICADOS/Reserva.zip" && -d "$d/.DUPLICADOS/Reserva" ]]
ok archivos_no_recursivo_y_coincidencia_exacta

d="$TMP/recursivo"; mkdir -p "$d/Padre/Hijo" "$d/Rama/Juego" "$d/Otra/Juego" "$d/.DUPLICADOS/Juego"
touch "$d/Padre.zip" "$d/Padre/Hijo.rar" "$d/Rama/Juego.7z" "$d/Otra/Juego.7z" "$d/.DUPLICADOS/Juego.7z"
run --comprimidos "$d" --mover-carpeta -r -y
[[ -d "$d/.DUPLICADOS/Padre/Hijo" && -f "$d/.DUPLICADOS/Padre/Hijo.rar" ]]
[[ -f "$d/Padre.zip" && -d "$d/.DUPLICADOS/Juego---2" && -d "$d/.DUPLICADOS/Juego---3" ]]
[[ -f "$d/Rama/Juego.7z" && -f "$d/Otra/Juego.7z" && ! -e "$d/Rama/Juego" && ! -e "$d/Otra/Juego" ]]
ok mover_carpeta_completa_poda_y_colisiones

d="$TMP/recursivo_archivo"; mkdir -p "$d/Padre/Hijo" "$d/Rama/Juego"
touch "$d/Padre.zip" "$d/Padre/Hijo.rar" "$d/Rama/Juego.7z"
run --comprimidos "$d" --mover-comprimido -r -y
[[ -f "$d/Padre/Hijo.rar" && -d "$d/Padre/Hijo" && -f "$d/.DUPLICADOS/Padre.zip" && -f "$d/.DUPLICADOS/Juego.7z" ]]
ok poda_recursiva_al_conservar_carpeta

d="$TMP/partes"; mkdir -p "$d/RAR" "$d/Siete" "$d/ZIP" "$d/Antiguo" "$d/Parcial" "$d/SoloParte" "$d/.DUPLICADOS/RAR---partes"
touch "$d/RAR.part01.rar" "$d/RAR.part02.RAR" "$d/Siete.7z.001" "$d/Siete.7z.002" "$d/ZIP.zip" "$d/ZIP.z01" "$d/ZIP.z02" "$d/Antiguo.rar" "$d/Antiguo.r00" "$d/Antiguo.r01" "$d/Parcial.part01.rar" "$d/Parcial.part03.rar" "$d/SoloParte.7z.004"
printf anterior > "$d/.DUPLICADOS/RAR---partes/RAR.part01.rar"
run --comprimidos "$d" --mover-comprimido -y
grep -q 'posiblemente incompleto.*Parcial' "$TMP/salida"
grep -q 'posiblemente incompleto.*SoloParte' "$TMP/salida"
if grep -q 'posiblemente incompleto.*RAR$' "$TMP/salida"; then exit 1; fi
[[ $(cat "$d/.DUPLICADOS/RAR---partes/RAR.part01.rar") == anterior ]]
[[ -f "$d/.DUPLICADOS/RAR---partes---2/RAR.part01.rar" && -f "$d/.DUPLICADOS/RAR---partes---2/RAR.part02.RAR" ]]
[[ -f "$d/.DUPLICADOS/Siete---partes/Siete.7z.001" && -f "$d/.DUPLICADOS/Siete---partes/Siete.7z.002" ]]
[[ -f "$d/.DUPLICADOS/ZIP---partes/ZIP.zip" && -f "$d/.DUPLICADOS/ZIP---partes/ZIP.z02" ]]
[[ -f "$d/.DUPLICADOS/Antiguo---partes/Antiguo.rar" && -f "$d/.DUPLICADOS/Antiguo---partes/Antiguo.r00" ]]
[[ -f "$d/.DUPLICADOS/Parcial---partes/Parcial.part03.rar" && -f "$d/.DUPLICADOS/SoloParte---partes/SoloParte.7z.004" ]]
[[ -d "$d/RAR" && ! -e "$d/RAR.part01.rar" ]]
ok conjuntos_multiparte_con_avisos_y_nombres_intactos

d="$TMP/multipartes_carpetas"; mkdir -p "$d/Foo/Hijo" "$d/Bar"
touch "$d/Foo.part03.rar" "$d/Foo/Hijo.7z" "$d/Bar.zip" "$d/Bar.7z" "$d/Bar.rar"
mkdir "$d/Foo/Hijo/carpeta"
run --comprimidos "$d" --mover-carpeta -r -y
grep -q 'posiblemente incompleto.*Foo' "$TMP/salida"
grep -q 'Completados: 2' "$TMP/salida"
[[ -d "$d/.DUPLICADOS/Foo/Hijo" && -f "$d/Foo.part03.rar" && -f "$d/.DUPLICADOS/Foo/Hijo.7z" ]]
[[ -d "$d/.DUPLICADOS/Bar" && -f "$d/Bar.zip" && -f "$d/Bar.rar" && -f "$d/Bar.7z" ]]
ok carpeta_unica_por_conjunto_o_formatos_multiples

d="$TMP/simbolicos"; mkdir "$d" "$TMP/ext"; mkdir "$d/Real" "$TMP/ext/Enlace"; touch "$TMP/ext/archivo.zip" "$d/Enlace.zip"
ln -s "$TMP/ext/archivo.zip" "$d/Real.zip"; ln -s "$TMP/ext/Enlace" "$d/Enlace"
run --comprimidos "$d" --mover-carpeta -r -y
[[ -L "$d/Real.zip" && -L "$d/Enlace" && -d "$d/Real" && ! -e "$d/.DUPLICADOS" ]]
ok enlaces_no_se_siguen

d="$TMP/especial"; mkdir "$d"
nombre=$'Archivo [a]*\ncon salto'
mkdir "$d/$nombre"; touch "$d/$nombre.7z"
run --comprimidos "$d" --mover-carpeta -y
[[ -d "$d/.DUPLICADOS/$nombre" && -f "$d/$nombre.7z" ]]
ok caracteres_especiales

rechazar --comprimidos "$d" -y
rechazar --comprimidos "$d" --mover-carpeta --mover-comprimido
rechazar --hash "$d" --mover-carpeta
rechazar --comprimidos "$d" --mover-carpeta --copiar
ok argumentos_invalidos
d="$TMP/grupos_repetidos"; mkdir -p "$d/uno/Juego" "$d/dos/Juego"
touch "$d/uno/Juego.7z.001" "$d/uno/Juego.7z.002" "$d/dos/Juego.7z.001" "$d/dos/Juego.7z.002"
printf uno > "$d/uno/Juego.7z.001"; printf dos > "$d/dos/Juego.7z.001"
run --comprimidos "$d" --mover-comprimido -r -y
[[ -f "$d/.DUPLICADOS/Juego---partes/Juego.7z.002" && -f "$d/.DUPLICADOS/Juego---partes---2/Juego.7z.002" ]]
[[ $(cat "$d/.DUPLICADOS/Juego---partes/Juego.7z.001") != $(cat "$d/.DUPLICADOS/Juego---partes---2/Juego.7z.001") ]]
ok grupos_homonimos_separados

if command -v script >/dev/null; then
    d="$TMP/menu"; mkdir -p "$d/Juego"
    touch "$d/Juego.zip"
    printf -v comando '%q ' "$SCRIPT"
    printf '1\n\n7\n1\n2\n*\n\n0\n' | (cd "$d"; TERM=dumb script -qec "$comando" /dev/null) > "$TMP/salida"
    grep -q 'Operación cancelada' "$TMP/salida"
    [[ -d "$d/Juego" && -f "$d/Juego.zip" && ! -e "$d/.DUPLICADOS" ]]
    ok menu_cancelacion_y_confirmacion
fi
printf '\n%d casos aprobados.\n' "$PASSED"

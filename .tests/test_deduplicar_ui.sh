#!/usr/bin/env bash
# Contratos visuales y navegación con pseudoterminal, sin depender de un SSH real.
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/scrapping/peinar-datos/deduplicar.sh"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
if ! command -v script >/dev/null; then
    printf 'skip - script (util-linux) no está disponible\n'; exit 0
fi
mkdir -p "$TMP/datos" "$TMP/otra"
printf a > "$TMP/datos/a"; printf b > "$TMP/datos/b"
printf -v comando '%q ' "$SCRIPT"

# El menú inicial elige equipo antes de solicitar directorio y mostrar acciones.
printf '1\n%s\n5\n%s\n0\n' "$TMP/datos" "$TMP/otra" |
    TERM=dumb NO_COLOR=1 script -qec "$comando" /dev/null > "$TMP/salida"
grep -q 'Seleccioná el equipo de trabajo' "$TMP/salida"
grep -q "Directorio: $TMP/datos" "$TMP/salida"
grep -q "Directorio: $TMP/otra" "$TMP/salida"
[[ $(grep -c 'Conectar por SSH' "$TMP/salida") == 1 ]]
printf 'OK equipo primero y cambio de directorio en el mismo equipo\n'

# ENTER selecciona equipo local y directorio actual, sin gris oscuro.
printf '\n\n4\n\n0\n' | (cd "$TMP/datos"; env -u NO_COLOR TERM=xterm script -qec "$comando" /dev/null) > "$TMP/salida"
grep -Fq $'\033[32m[1] Separar por frase literal' "$TMP/salida"
grep -Fq $'\033[36m[3] Unir directorios' "$TMP/salida"
grep -Fq $'\033[33m[4] Deduplicar por contenido' "$TMP/salida"
grep -Fq $'\033[97m[5] Cambiar directorio' "$TMP/salida"
grep -Fq $'\033[31m[0] Salir' "$TMP/salida"
grep -Fq $'\033[97mAnalizando SHA-256 de archivos con tamaños repetidos...' "$TMP/salida"
if grep -Fq $'\033[90m' "$TMP/salida"; then exit 1; fi
if grep -Fq '\e[97m' "$TMP/salida"; then exit 1; fi
printf 'OK colores por acción y SHA-256 en blanco visible\n'

# NO_COLOR debe conservar el texto, no los códigos de color.
printf '1\n\n4\n\n0\n' | (cd "$TMP/datos"; TERM=dumb NO_COLOR=1 script -qec "$comando" /dev/null) > "$TMP/salida"
grep -q 'Analizando SHA-256' "$TMP/salida"
if grep -Eq $'\033\\[(31|32|33|36|90|97)m' "$TMP/salida"; then exit 1; fi
printf 'OK NO_COLOR y terminal sin color\n'

# Salir desde el selector no solicita directorio.
printf '0\n' | TERM=dumb script -qec "$comando" /dev/null > "$TMP/salida"
if grep -q 'Directorio de trabajo (ruta' "$TMP/salida"; then exit 1; fi
printf 'OK salir desde el selector inicial\n'

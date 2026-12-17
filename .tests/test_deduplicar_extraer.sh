#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/scrapping/peinar-datos/deduplicar.sh"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
PASADOS=0
ok() { printf 'OK %s\n' "$1"; ((PASADOS+=1)); }
run() { "$SCRIPT" --extraer-duplicados "$@" > "$TMP/salida" 2>&1 || { cat "$TMP/salida"; return 1; }; }
rechazar() { if "$SCRIPT" --extraer-duplicados "$@" > "$TMP/salida" 2>&1; then printf 'Se aceptó indebidamente: %s\n' "$*"; return 1; fi; }

d="$TMP/basico"; mkdir -p "$d/o/.DUPLICADOS/grupo" "$d/o/sub/.DUPLICADOS" "$d/d"
printf parte > "$d/o/.DUPLICADOS/grupo/rom.7z.001"
printf normal > "$d/o/normal"
printf interno > "$d/o/sub/.DUPLICADOS/interno"
run "$d/o" "$d/d" --dry-run
grep -q 'Plan: 1 carpeta(s)' "$TMP/salida"
[[ -d "$d/o/.DUPLICADOS" && ! -e "$d/d/dup-o" ]]
ok simulacion
run "$d/o" "$d/d" -y
[[ $(cat "$d/d/dup-o/grupo/rom.7z.001") == parte && -f "$d/o/normal" && ! -e "$d/o/.DUPLICADOS" ]]
[[ -d "$d/o/sub/.DUPLICADOS" ]]
ok no_recursivo_preserva_grupos

d="$TMP/rec"; mkdir -p "$d/o/a/PSX/.DUPLICADOS" "$d/o/b/PSX/.DUPLICADO" "$d/o/c/b/PSX/.DUPLICADOS" "$d/d"
printf A > "$d/o/a/PSX/.DUPLICADOS/A"
printf B > "$d/o/b/PSX/.DUPLICADO/B"
printf C > "$d/o/c/b/PSX/.DUPLICADOS/C"
run "$d/o" "$d/d" -r -y
[[ -f "$d/d/dup-PSX/A" && -f "$d/d/dup-PSX-b/B" && -f "$d/d/dup-PSX-b---2/C" ]]
[[ -d "$d/o/a/PSX" && -d "$d/o/b/PSX" && -d "$d/o/c/b/PSX" ]]
[[ ! -e "$d/d/a" && ! -e "$d/d/b" && ! -e "$d/d/c" ]]
ok recursivo_colisiones_jerarquia_plana
run "$d/o" "$d/d" -r -y
grep -q 'No hay coincidencias' "$TMP/salida"
ok idempotencia

d="$TMP/previos"; mkdir -p "$d/o/abuela/madre/.DUPLICADOS" "$d/d/dup-madre-abuela---2" "$d/externo"
printf original > "$d/d/dup-madre"
ln -s "$d/externo" "$d/d/dup-madre-abuela"
printf nuevo > "$d/o/abuela/madre/.DUPLICADOS/a"
run "$d/o" "$d/d" -r -y
[[ $(cat "$d/d/dup-madre") == original && -L "$d/d/dup-madre-abuela" && -f "$d/d/dup-madre-abuela---3/a" ]]
[[ ! -e "$d/externo/a" ]]
ok colisiones_preexistentes_archivo_enlace_directorio

d="$TMP/poda"; mkdir -p "$d/o/roms/.DUPLICADOS/a/.DUPLICADOS" "$d/o/resultado [x]/previo/.DUPLICADOS" "$d/externo/.DUPLICADOS" "$d/o/falso"
ln -s "$d/externo" "$d/o/enlace"
ln -s "$d/externo/.DUPLICADOS" "$d/o/falso/.DUPLICADOS"
printf falso > "$d/o/.DUPLICADOS"
run "$d/o" "$d/o/resultado [x]" -r -y
[[ -d "$d/o/resultado [x]/dup-roms/a/.DUPLICADOS" && -d "$d/o/resultado [x]/previo/.DUPLICADOS" ]]
[[ -d "$d/externo/.DUPLICADOS" && -L "$d/o/falso/.DUPLICADOS" && -f "$d/o/.DUPLICADOS" ]]
ok poda_cuarentena_destino_enlaces_y_archivos

d="$TMP/especiales"; nombre=$'ROM [a]*\nÑ'; mkdir -p "$d/o/$nombre/.DUPLICADOS" "$d/d"
printf x > "$d/o/$nombre/.DUPLICADOS/$nombre"
run "$d/o" "$d/d" -r -y
[[ -f "$d/d/dup-$nombre/$nombre" ]]
ok nombres_especiales

d="$TMP/mismo"; mkdir -p "$d/o/.DUPLICADOS"
touch "$d/o/.DUPLICADOS/a"
run "$d/o" "$d/o" -y
[[ -f "$d/o/dup-o/a" && ! -e "$d/o/.DUPLICADOS" ]]
ok destino_mismo_directorio

d="$TMP/rechazar"; mkdir -p "$d/o/.DUPLICADOS/nested" "$d/o/.DUPLICADO/nested" "$d/d"
rechazar "$d/o" "$d/o/.DUPLICADOS/nested" -r -y
rechazar "$d/o" "$d/o/.DUPLICADO/nested" -r -y
rechazar "$d/o/.DUPLICADO" "$d/d" -r -y
rechazar "$d/o" "$d/d/noexiste" -y
rechazar "$d/o" -y
rechazar "$d/o" "$d/d" --copiar -y
rechazar "$d/o" "$d/d" -i -y
[[ -d "$d/o/.DUPLICADOS" && -d "$d/o/.DUPLICADO" ]]
ok argumentos_y_destinos_invalidos

# Un fallo de movimiento no se disfraza de éxito ni ejecuta lo pendiente.
d="$TMP/fallo"; mkdir -p "$d/o/a/.DUPLICADOS" "$d/o/b/.DUPLICADOS" "$d/d" "$d/bin"
cat > "$d/bin/mv" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
chmod +x "$d/bin/mv"
PATH="$d/bin:$PATH" rechazar "$d/o" "$d/d" -r -y
grep -q 'Pendientes: 1' "$TMP/salida"
[[ -d "$d/o/a/.DUPLICADOS" && -d "$d/o/b/.DUPLICADOS" ]]
ok fallo_detiene_plan

if command -v script >/dev/null; then
    d="$TMP/menu"; mkdir -p "$d/o/a/.DUPLICADOS" "$d/d"
    touch "$d/o/a/.DUPLICADOS/a"
    printf -v comando '%q ' "$SCRIPT"
    printf '1\n%s\n6\n8\n%s\n*\n\n8\n%s\n1\n\n0\n' "$d/o" "$d/d" "$d/d" |
        TERM=dumb script -qec "$comando" /dev/null > "$TMP/salida"
    grep -q 'Operación cancelada' "$TMP/salida"
    grep -q 'Completados: 1' "$TMP/salida"
    [[ -f "$d/d/dup-a/a" && ! -e "$d/o/a/.DUPLICADOS" ]]
    ok menu_cancelar_y_confirmar
fi
printf '\n%d casos aprobados.\n' "$PASADOS"

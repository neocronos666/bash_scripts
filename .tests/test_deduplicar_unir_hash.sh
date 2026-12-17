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

d="$TMP/prioridad"; mkdir -p "$d/o" "$d/d/.DUPLICADOS"
printf ROM > "$d/d/Zelda catalogado.zip"
printf ROM > "$d/d/Zelda copia previa.zip"
printf ROM > "$d/o/A Zelda.zip"
printf 'metadatos' > "$d/d/metadata.txt"
printf otro > "$d/o/GoldenEye.zip"
printf otro > "$d/o/GoldenEye copia.zip"
printf anterior > "$d/d/.DUPLICADOS/A Zelda.zip"
# El destino no se toca ni siquiera cuando el nombre de origen va primero por orden alfabético.
run --unir "$d/o" "$d/d" --por-hash --dry-run
grep -q 'Incorporar: 1 (renombrados: 0).*Duplicados: 2' "$TMP/salida"
[[ -f "$d/o/A Zelda.zip" && ! -e "$d/d/.DUPLICADOS/A Zelda.zip---2" ]]
ok simulacion_y_destino_prioritario
run --unir "$d/o" "$d/d" --por-hash -y
[[ $(cat "$d/d/Zelda catalogado.zip") == ROM && $(cat "$d/d/Zelda copia previa.zip") == ROM ]]
[[ $(cat "$d/d/metadata.txt") == metadatos && $(cat "$d/d/.DUPLICADOS/A Zelda.zip") == anterior ]]
[[ -f "$d/d/.DUPLICADOS/A Zelda.zip---2" && -f "$d/d/GoldenEye copia.zip" && -f "$d/d/.DUPLICADOS/GoldenEye.zip" ]]
[[ ! -e "$d/o/A Zelda.zip" && ! -e "$d/o/GoldenEye.zip" ]]
ok preservar_nombre_metadatos_y_duplicados_internos

d="$TMP/conflicto"; mkdir -p "$d/o" "$d/d"
printf uno > "$d/d/A.zip"
printf dos > "$d/o/A.zip"
printf dos > "$d/o/B.zip"
printf tres > "$d/o/C.zip"
run --unir "$d/o" "$d/d" --por-hash -y
[[ $(cat "$d/d/A.zip") == uno && $(cat "$d/d/.DUPLICADOS/A.zip") == dos ]]
[[ $(cat "$d/d/B.zip") == dos && $(cat "$d/d/C.zip") == tres && ! -e "$d/d/.DUPLICADOS/B.zip" ]]
grep -q 'Conflictos: 1' "$TMP/salida"
ok conflicto_no_indexado_como_original

d="$TMP/renombrar"; mkdir -p "$d/o" "$d/d"
printf uno > "$d/d/A.zip"
printf previo > "$d/d/A---2.zip"
printf dos > "$d/o/A.zip"
printf futuro > "$d/o/A---3.zip"
printf dos > "$d/o/Z.zip"
run --unir "$d/o" "$d/d" --por-hash --conflicto-renombrar -y
[[ $(cat "$d/d/A.zip") == uno && $(cat "$d/d/A---2.zip") == previo ]]
[[ $(cat "$d/d/A---3.zip") == futuro && $(cat "$d/d/A---4.zip") == dos ]]
[[ $(cat "$d/d/.DUPLICADOS/Z.zip") == dos && ! -e "$d/d/Z.zip" ]]
grep -q 'Conservado:.*A---4.zip' "$TMP/salida"
ok renombrar_sin_colision_y_referencia_al_incorporado

d="$TMP/combinado"; mkdir -p "$d/o" "$d/d"
printf uno > "$d/d/A.zip"
printf otro > "$d/d/Original.zip"
printf dos > "$d/o/a.ZIP"
printf otro > "$d/o/B.zip"
printf tres > "$d/o/C.zip"
run --unir "$d/o" "$d/d" --por-nombre-o-hash -i -y
[[ $(cat "$d/d/A.zip") == uno && $(cat "$d/d/Original.zip") == otro ]]
[[ -f "$d/d/.DUPLICADOS/a.ZIP" && -f "$d/d/.DUPLICADOS/B.zip" && -f "$d/d/C.zip" ]]
grep -q 'duplicado-nombre.*a.ZIP' "$TMP/salida"
grep -q 'duplicado-hash.*B.zip' "$TMP/salida"
ok combinado_nombre_insensible_o_hash

d="$TMP/recursivo"; mkdir -p "$d/o/sub" "$d/o/otro" "$d/d/catalogado" "$d/d/.DUPLICADOS"
printf ROM > "$d/d/catalogado/Original.rom"
printf ROM > "$d/o/sub/A.rom"
printf nuevo > "$d/o/sub/B.rom"
printf nuevo > "$d/o/otro/C.rom"
printf distinto > "$d/o/Original.rom"
printf externo > "$d/d/.DUPLICADOS/previo"
printf externo > "$d/o/nuevo.rom"
ln -s "$d/d/catalogado/Original.rom" "$d/o/enlace"
run --unir "$d/o" "$d/d" --por-hash -r -y
[[ -f "$d/d/catalogado/Original.rom" && -f "$d/d/.DUPLICADOS/A.rom" ]]
[[ -f "$d/d/otro/C.rom" && -f "$d/d/.DUPLICADOS/B.rom" ]]
[[ -f "$d/d/.DUPLICADOS/Original.rom" && -f "$d/d/nuevo.rom" && -L "$d/o/enlace" ]]
ok recursivo_conserva_rutas_excluye_cuarentena

d="$TMP/rutas"; mkdir -p "$d/o/dir" "$d/o/enlace" "$d/d" "$d/externo"
printf original > "$d/d/dir"
ln -s "$d/externo" "$d/d/enlace"
printf nuevo > "$d/o/dir/A"
printf otro > "$d/o/enlace/B"
run --unir "$d/o" "$d/d" --por-hash --conflicto-renombrar -r -y
[[ -f "$d/d/.DUPLICADOS/A" && -f "$d/d/.DUPLICADOS/B" && -f "$d/d/dir" && -L "$d/d/enlace" ]]
[[ ! -e "$d/externo/B" ]]
ok padres_bloqueados_separados_sin_seguir_enlaces

d="$TMP/optimizacion"; mkdir -p "$d/o" "$d/d"
printf x > "$d/d/sin_candidato"
printf yyyy > "$d/o/unico"
run --unir "$d/o" "$d/d" --por-hash -y
grep -q 'SHA-256 calculados: 0.' "$TMP/salida"
[[ -f "$d/d/unico" ]]
ok no_hash_tamanos_unicos

d="$TMP/nombres"; mkdir -p "$d/o" "$d/d"
nombre=$'Archivo [a]*\nversión'; printf mismo > "$d/d/$nombre"
printf mismo > "$d/o/$nombre.otro"
printf distinto > "$d/o/$nombre"
run --unir "$d/o" "$d/d" --por-hash -y
[[ -f "$d/d/.DUPLICADOS/$nombre" && -f "$d/d/.DUPLICADOS/$nombre.otro" ]]
ok nombres_especiales

# Cambiar el destino justo después del hash: la validación previa debe
# detectar nuevos archivos antes de mover nada.
d="$TMP/cambio"; mkdir -p "$d/o" "$d/d" "$d/bin"
printf mismo > "$d/d/original"; printf mismo > "$d/o/copia"; printf nuevo > "$d/o/nuevo"
export UNION_TEST_D=$d
cat > "$d/bin/sha256sum" <<'MOCK'
#!/usr/bin/env bash
/usr/bin/sha256sum "$@" || exit
printf intruso > "$UNION_TEST_D/d/archivo_nuevo"
MOCK
chmod +x "$d/bin/sha256sum"
if PATH="$d/bin:$PATH" "$SCRIPT" --unir "$d/o" "$d/d" --por-hash -y > "$TMP/salida" 2>&1; then exit 1; fi
grep -q 'Cambió el inventario' "$TMP/salida"
[[ -f "$d/o/copia" && -f "$d/o/nuevo" && ! -e "$d/d/.DUPLICADOS" ]]
ok preflight_detecta_cambios

# Si falla la incorporación de un representante del origen, no separar
# los duplicados dependientes de ese archivo que nunca llegó al destino.
d="$TMP/fallo"; mkdir -p "$d/o" "$d/d" "$d/bin"
printf mismo > "$d/o/A.zip"; printf mismo > "$d/o/B.zip"
cat > "$d/bin/mv" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
chmod +x "$d/bin/mv"
if PATH="$d/bin:$PATH" "$SCRIPT" --unir "$d/o" "$d/d" --por-hash -y > "$TMP/salida" 2>&1; then exit 1; fi
[[ -f "$d/o/A.zip" && -f "$d/o/B.zip" && ! -e "$d/d/.DUPLICADOS/B.zip" ]]
grep -q 'Pendientes: 1' "$TMP/salida"
ok falla_incorporacion_detiene_dependencias

rechazar --unir "$d/o" "$d/d" --por-hash --por-nombre-o-hash
rechazar --unir "$d/o" "$d/d" --por-nombre-o-hash --conflicto-renombrar
rechazar --unir "$d/o" "$d/d" --conflicto-renombrar
rechazar --hash "$d/o" --por-hash
rechazar --unir "$d/o" "$d/o" --por-hash
ok opciones_invalidas

if command -v script >/dev/null; then
    d="$TMP/menu"; mkdir -p "$d/o" "$d/d"
    printf mismo > "$d/o/A.zip"; printf mismo > "$d/d/B.zip"
    printf -v comando '%q ' "$SCRIPT"
    printf '1\n%s\n3\n\n%s\n3\n1\n*\n\n0\n' "$d/d" "$d/o" |
        TERM=dumb script -qec "$comando" /dev/null > "$TMP/salida"
    grep -q 'Contenido (SHA-256)' "$TMP/salida"
    grep -q 'Operación cancelada' "$TMP/salida"
    [[ -f "$d/o/A.zip" && -f "$d/d/B.zip" && ! -e "$d/d/.DUPLICADOS" ]]
    ok menu_cancelacion
fi
printf '\n%d casos aprobados.\n' "$PASADOS"

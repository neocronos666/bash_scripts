#!/usr/bin/env bash
# Pruebas de integración del menú y lanzador SSH sin red ni servidor externo.
# El doble de SSH verifica los argumentos y ejecuta el comando remoto en otro
# HOME, con una pseudoterminal provista por script(1).
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/scrapping/peinar-datos/deduplicar.sh"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT

if ! command -v script >/dev/null; then
    printf 'skip - script (util-linux) no está disponible\n'; exit 0
fi
mkdir -p "$TMP/bin" "$TMP/local" "$TMP/remote/datos con espacios" "$TMP/remote/destino" "$TMP/remote/origen"
export SSH_TEST_ROOT=$TMP
export PATH="$TMP/bin:$PATH" TERM=dumb NO_COLOR=1
cat > "$TMP/bin/ssh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $# == 6 && $1 == -tt && $2 == -o && $3 == RemoteCommand=none && $4 == -- ]] || exit 98
printf '%s\n' "$5" >> "$SSH_TEST_ROOT/conexiones"
[[ $5 != fallo ]] || exit 255
# Usar una ubicación remota distinta y un hostname reconocible.
export HOME="$SSH_TEST_ROOT/remote" HOSTNAME=servidor-prueba
cd "$HOME"
bash -c "$6"
MOCK
chmod +x "$TMP/bin/ssh"
# Registrar exclusivamente los temporales creados por el lanzador.
cat > "$TMP/bin/mktemp" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
if [[ ${*:-} == *bash-scripts-deduplicar.XXXXXXXX* ]]; then
    dir=$(/usr/bin/mktemp "$@")
    printf '%s\n' "$dir" >> "$SSH_TEST_ROOT/temporales"
    printf '%s\n' "$dir"
else
    /usr/bin/mktemp "$@"
fi
MOCK
chmod +x "$TMP/bin/mktemp"
ejecutar_pty() {
    local entrada=$1 comando
    shift
    printf -v comando '%q ' "$SCRIPT" "$@"
    printf '%s' "$entrada" | script -qec "$comando" /dev/null > "$TMP/salida"
}
comprobar_limpieza() {
    local temporal
    while IFS= read -r temporal; do [[ ! -e $temporal ]]; done < "$TMP/temporales"
}

printf igual > "$TMP/remote/datos con espacios/A.zip"
printf igual > "$TMP/remote/datos con espacios/B.zip"
printf local > "$TMP/local/archivo"
# Seleccionar equipo local, volver con * y elegir SSH. 0 cierra el programa.
printf -v entrada '1\n%s\n*\n2\nmi-alias\n~/datos con espacios\n4\n1\n\n0\n' "$TMP/local"
ejecutar_pty "$entrada"
grep -q 'Equipo SSH: servidor-prueba' "$TMP/salida"
grep -q 'Sesión SSH finalizada' "$TMP/salida"
grep -q "Directorio: $TMP/local" "$TMP/salida"
[[ $(grep -c 'Seleccioná el equipo de trabajo' "$TMP/salida") == 2 ]]
[[ $(grep -c 'Equipo: Local' "$TMP/salida") == 2 ]]
if grep -q 'Salir de SSH y volver al local' "$TMP/salida"; then exit 1; fi
[[ -f "$TMP/local/archivo" && -f "$TMP/remote/datos con espacios/.DUPLICADOS/A.zip---B.zip" ]]
[[ ! -e "$TMP/remote/datos con espacios/B.zip" ]]
[[ $(cat "$TMP/conexiones") == mi-alias ]]
comprobar_limpieza
printf 'OK SSH por alias, hash remoto, salida completa y limpieza\n'

# Abrir directamente por usuario@IP, unir directorios y conservar originales.
printf original > "$TMP/remote/destino/A.zip"
printf otro > "$TMP/remote/origen/a.zip"
printf nuevo > "$TMP/remote/origen/N.zip"
ejecutar_pty $'.\n3\n~/destino\n~/origen\n2\n1\n\n0\n' --ssh usuario@192.0.2.10
[[ $(cat "$TMP/remote/destino/A.zip") == original ]]
[[ -f "$TMP/remote/destino/.DUPLICADOS/a.zip" && -f "$TMP/remote/destino/N.zip" ]]
comprobar_limpieza
printf 'OK SSH por usuario@IP y unión remota\n'

# Cancelar antes de mover o copiar.
printf original > "$TMP/remote/datos con espacios/otro.txt"
ejecutar_pty $'~/datos con espacios\n1\notro\n2\n*\n\n0\n' --ssh mi-alias
grep -q 'Operación cancelada' "$TMP/salida"
[[ -f "$TMP/remote/datos con espacios/otro.txt" && ! -e "$TMP/remote/datos con espacios/.DUPLICADOS/otro.txt" ]]
comprobar_limpieza
printf 'OK cancelación remota sin cambios\n'

# Rechazo de opciones inyectadas y sin terminal (el doble no debe ser invocado).
antes=$(wc -l < "$TMP/conexiones")
if "$SCRIPT" --ssh '-oProxyCommand=malicioso' > "$TMP/salida" 2>&1; then exit 1; fi
if "$SCRIPT" --ssh mi-alias </dev/null > "$TMP/salida" 2>&1; then exit 1; fi
[[ $(wc -l < "$TMP/conexiones") == "$antes" ]]
printf 'OK validación de destino y terminal\n'

# Error de conexión: el selector de equipo continúa operativo.
ejecutar_pty $'2\nfallo\n\n0\n'
grep -q 'No se completó la sesión SSH' "$TMP/salida"
[[ $(grep -c 'Seleccioná el equipo de trabajo' "$TMP/salida") == 2 ]]
printf 'OK recuperación tras error de conexión\n'

# * en el menú SSH vuelve al selector; 0 desde local termina.
ejecutar_pty $'2\nmi-alias\n.\n*\n1\n\n0\n'
[[ $(grep -c 'Seleccioná el equipo de trabajo' "$TMP/salida") == 2 ]]
grep -q 'Equipo: Local' "$TMP/salida"
comprobar_limpieza
printf 'OK cambiar equipo desde SSH con *\n'


# La nueva operación usa exactamente el mismo menú en el equipo remoto.
mkdir -p "$TMP/remote/emulacion/Juego/Hijo"
touch "$TMP/remote/emulacion/Juego.7z.001" "$TMP/remote/emulacion/Juego.7z.002" "$TMP/remote/emulacion/Juego/Hijo.zip"
ejecutar_pty $'~/emulacion\n6\n7\n1\n1\n1\n\n0\n' --ssh mi-alias
grep -q 'Completados: 2' "$TMP/salida"
[[ -f "$TMP/remote/emulacion/.DUPLICADOS/Juego---partes/Juego.7z.001" ]]
[[ -f "$TMP/remote/emulacion/.DUPLICADOS/Juego---partes/Juego.7z.002" ]]
[[ -f "$TMP/remote/emulacion/Juego/Hijo.zip" && -d "$TMP/remote/emulacion/Juego/Hijo" ]]
comprobar_limpieza
printf 'OK comprimidos remotos, partes y poda recursiva\n'

# En remoto, mover archivos sueltos relacionados sin alterar los nombres.
mkdir -p "$TMP/remote/extraidos"
touch "$TMP/remote/extraidos/Juego.zip" "$TMP/remote/extraidos/Juego.cue" "$TMP/remote/extraidos/Juego.bin"
ejecutar_pty $'~/extraidos\n7\n2\n2\n1\n\n0\n' --ssh mi-alias
grep -q 'Completados: 2' "$TMP/salida"
[[ -f "$TMP/remote/extraidos/Juego.zip" ]]
[[ -f "$TMP/remote/extraidos/.DUPLICADOS/Juego---extraidos/Juego.cue" ]]
[[ -f "$TMP/remote/extraidos/.DUPLICADOS/Juego---extraidos/Juego.bin" ]]
comprobar_limpieza
printf 'OK archivos extraídos remotos, CUE y BIN en conjunto\n'

# La unión por hash conserva el original catalogado en el equipo remoto.
mkdir -p "$TMP/remote/unionhash/o" "$TMP/remote/unionhash/d"
printf rom > "$TMP/remote/unionhash/d/Zelda catalogado.zip"
printf rom > "$TMP/remote/unionhash/o/A.zip"
printf otro > "$TMP/remote/unionhash/o/Nuevo.zip"
ejecutar_pty $'~/unionhash/d\n3\n\n~/unionhash/o\n3\n1\n1\n\n0\n' --ssh mi-alias
grep -q 'Completados: 2' "$TMP/salida"
[[ $(cat "$TMP/remote/unionhash/d/Zelda catalogado.zip") == rom ]]
[[ -f "$TMP/remote/unionhash/d/.DUPLICADOS/A.zip" && -f "$TMP/remote/unionhash/d/Nuevo.zip" ]]
[[ ! -e "$TMP/remote/unionhash/o/A.zip" && ! -e "$TMP/remote/unionhash/o/Nuevo.zip" ]]
comprobar_limpieza
printf 'OK unión remota por hash preservando destino\n'

# Extraer la cuarentena del equipo remoto sin enviar su contenido al local.
mkdir -p "$TMP/remote/extraccion/PSX/.DUPLICADOS/grupo" "$TMP/remote/reunidos"
printf parte > "$TMP/remote/extraccion/PSX/.DUPLICADOS/grupo/juego.7z.001"
ejecutar_pty $'~/extraccion\n6\n8\n~/reunidos\n1\n\n0\n' --ssh mi-alias
grep -q 'Completados: 1' "$TMP/salida"
[[ -f "$TMP/remote/reunidos/dup-PSX/grupo/juego.7z.001" && ! -e "$TMP/remote/extraccion/PSX/.DUPLICADOS" ]]
comprobar_limpieza
printf 'OK extracción remota de cuarentenas completas\n'

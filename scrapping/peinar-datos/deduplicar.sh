#!/usr/bin/env bash
# bash_scripts · scrapping/peinar-datos/deduplicar.sh
set -o errexit
set -o pipefail
set -o nounset

VERSION="0.6.0"
VOLVER_EQUIPO=42
DUP_DIR=".DUPLICADOS"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
LIB_DIR="$SCRIPT_DIR/../../.lib"

# shellcheck source=.lib/colores.sh
source "$LIB_DIR/colores.sh"
# shellcheck source=.lib/comunes.sh
source "$LIB_DIR/comunes.sh"
if [[ ! -t 1 || -n ${NO_COLOR:-} || ${TERM:-dumb} == dumb ]]; then
    RED= GREEN= CYAN= YELLOW= WHITE= NC=
fi

declare -a ARCHIVOS=() ORIGENES=() DESTINOS=() ACCIONES=() REFERENCIAS=()
declare -A RESERVADOS=() GRUPOS_COMPRIMIDOS=() PRESERVADOS_COMPRIMIDOS=()
declare -A UNION_FIRMAS=()
UNION_NORIGEN=0 UNION_NDESTINO=0
UNION_CRITERIO=nombre UNION_CONFLICTO=separar
MODO="" FRASE="" DIRECTORIO="." ORIGEN="" DESTINO=""
RECURSIVO=0 INSENSIBLE=0 COPIAR=1 SIMULAR=0 CONFIRMADO=0
SESION_REMOTA=0
DUP_COMPRIMIDO=-1
TIPO_EXTRAIDO=carpetas

########################################
# INTERFAZ
########################################
ui_error() { printf '%bError:%b %s\n' "$RED" "$NC" "$*" >&2; }
ui_item() {
    local color=${3-$YELLOW}
    printf '    %b[%s] %s%b\n' "$color" "$1" "$2" "$NC"
}
ui_banner() {
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then clear || :; fi
    printf '%b🔰  ╭──────────────────────────────────────────────╮\n' "$CYAN"
    printf '    │          %bPEINAR DATOS · DEDUPLICAR%b           │\n' "$NC" "$CYAN"
    printf '    ╰──╥───────────────────────────────────────────╯%b\n' "$NC"
}
ui_cabecera() {
    ui_banner
    if (( SESION_REMOTA )); then
        printf '       ║ %bEquipo SSH:%b %q\n' "$YELLOW" "$NC" "${HOSTNAME:-remoto}"
    else
        printf '       ║ %bEquipo:%b Local (%q)\n' "$GREEN" "$NC" "${HOSTNAME:-local}"
    fi
    printf '       ║ %bDirectorio:%b %q\n' "$GREEN" "$NC" "$DIRECTORIO"
    printf '       ║ %bRecursivo:%b %s    v%s\n' "$GREEN" "$NC" "$([[ $RECURSIVO == 1 ]] && printf Sí || printf No)" "$VERSION"
    printf '%b       ╙───────────────────────────────────────────╾%b\n' "$CYAN" "$NC"
}
ui_pausa() { printf '\n    %b[ENTER]%b Continuar ' "$YELLOW" "$NC"; IFS= read -r _ || :; }
ui_ayuda() {
    cat <<'HELP'
deduplicar.sh — separar y organizar archivos por nombre o contenido.

Uso:
  deduplicar.sh                                 Menú interactivo
  deduplicar.sh --literal FRASE [DIRECTORIO] [--copiar|--mover]
  deduplicar.sh --ignorar-mayusculas FRASE [DIRECTORIO] [--copiar|--mover]
  deduplicar.sh --unir ORIGEN DESTINO [-i] [--por-hash|--por-nombre-o-hash]
  deduplicar.sh --hash [DIRECTORIO]
  deduplicar.sh --extraer-duplicados ORIGEN DESTINO [-r]
  deduplicar.sh --comprimidos [DIRECTORIO] --mover-comprimido|--mover-carpeta
  deduplicar.sh --comprimidos [DIRECTORIO] --archivos --mover-comprimido
  deduplicar.sh --comprimidos [DIRECTORIO] --mover-archivos
  deduplicar.sh --ssh ALIAS|USUARIO@IP           Abrir menú remoto
  deduplicar.sh --help

Opciones:
  -r, --recursivo       Incluir subdirectorios (por defecto, solo el nivel actual).
  -i                   Ignorar mayúsculas en la unión.
  --por-hash           Unión por contenido SHA-256; el destino tiene prioridad.
  --por-nombre-o-hash  Unión por nombre o contenido SHA-256.
  --conflicto-renombrar Incorporar con otro nombre los conflictos de nombre
                       y distinto contenido (solo --por-hash).
  --mover-comprimido   Cuarentena de archivos comprimidos (modo comprimidos).
  --mover-carpeta      Cuarentena de carpetas extraídas (modo comprimidos).
  --archivos           Comparar comprimidos con archivos sueltos, no carpetas.
  --mover-archivos     Cuarentena de archivos sueltos; implica --archivos.
  --copiar             Copiar coincidencias por frase (predeterminado).
  --mover              Mover coincidencias por frase.
  --dry-run            Mostrar el plan sin modificar archivos.
  -y, --yes            Ejecutar sin pedir confirmación.
  --                   Terminar las opciones (para rutas que comienzan con -).

Reglas:
  • .DUPLICADOS se crea dentro del directorio de trabajo o del destino.
  • Se excluyen todos los directorios .DUPLICADOS y los enlaces simbólicos.
  • La frase se busca literalmente en el nombre completo, incluida la extensión.
  • La unión compara nombres completos, aun en subdirectorios con -r.
    Los archivos nuevos conservan su ruta relativa; los duplicados se concentran
    en .DUPLICADOS. No se eliminan directorios de origen ni enlaces.
  • En unión por hash, se comparan tamaños primero y luego SHA-256 de
    candidatos. Los archivos del destino nunca se mueven ni renombran.
    También se comparan con los nuevos archivos aceptados del origen.
    Los conflictos de nombre con contenido distinto se separan por defecto;
    --conflicto-renombrar permite conservarlos con sufijo antes de la extensión.
    En nombre-o-hash, toda coincidencia de nombre se separa.
    Se cotejan inventarios y firmas antes de iniciar la ejecución.
  • El hash conserva el primer nombre en orden alfabético byte a byte (C);
    si coinciden los nombres, conserva la primera ruta. Usa tamaño y SHA-256,
    verificando el contenido con cmp antes de mover.
  • Extraídos/comprimidos: compara el nombre base exacto con una carpeta
    hermana (por defecto), o con uno o varios archivos sueltos hermanos
    de otra extensión (--archivos). Se quita solo la última extensión
    de cada archivo suelto. No se incluyen otros comprimidos, archivos
    sin extensión, volúmenes numéricos ambiguos ni recuperación RAR.
    La extensión es insensible a mayúsculas (ZIP, RAR, 7z, TAR.GZ, etc.).
    Reconoce .partN.rar, .partN.7z, .partN.zip, .7z.001, .rar.001,
    .zip.001, .r00 junto a .rar y .z01 junto a .zip.
    Agrupa los volúmenes disponibles sin renombrarlos dentro de la cuarentena.
    Agrupa los archivos sueltos homónimos cuando son varios, conservando
    sus nombres (por ejemplo, un CUE y su BIN).
    Avisa si el conjunto parece incompleto; no puede certificar su integridad
    ni detectar el último volumen por nombre. No abre ni extrae archivos.
    En modo recursivo no se entra en ninguna carpeta que tenga comprimido
    homónimo, incluso si el conjunto de partes parece incompleto.
  • Extraer duplicados: mueve carpetas .DUPLICADOS y .DUPLICADO completas
    a un directorio existente, sin reproducir la jerarquía de origen.
    Usa dup-madre, luego dup-madre-abuela y sufijos ---2, ---3... si colisiona.
    Sin -r solo busca en el primer nivel. No entra en las cuarentenas ni
    en el destino si está dentro del origen. Conserva su contenido intacto.
  • No se sobrescribe: las colisiones en .DUPLICADOS reciben sufijos ---2, ---3...
  • No ejecutar mientras otros procesos están modificando los mismos archivos.
  • Al iniciar, elegir equipo local o SSH y luego el directorio.
    En el menú de acciones, opción 5 cambia el directorio del equipo actual.
    Se utiliza la configuración normal de OpenSSH (alias, usuario, clave,
    puerto, agente, ProxyJump o contraseña). Las contraseñas se ingresan
    únicamente en el propio SSH; no se guardan en el script.
  • En remoto se ejecutan los mismos modos sobre los archivos del
    servidor. Solo se transfiere el código temporal, nunca los archivos
    que se analizan. Las dos rutas de una unión pertenecen al mismo equipo.
  • Menú: 0 salir (también desde SSH), * volver, ? ayuda.
    Desde el menú de acciones, * permite seleccionar otro equipo.
HELP
}

########################################
# INVENTARIO Y PLANIFICACIÓN
########################################
ruta_canonica() {
    # NUL evita perder saltos de línea al final de rutas válidas.
    local -n salida=$2
    local entrada=$1
    case $entrada in
        '~') entrada=$HOME ;;
        '~/'*) entrada="$HOME/${entrada:2}" ;;
    esac
    [[ -d $entrada ]] || { ui_error "No existe el directorio: $entrada"; return 1; }
    IFS= read -r -d '' salida < <(realpath -ez -- "$entrada") ||
        { ui_error "No se pudo resolver el directorio: $1"; return 1; }
    if [[ $salida == / || $salida == */"$DUP_DIR" || $salida == */"$DUP_DIR"/* ]]; then
        ui_error "No se admite trabajar en / ni dentro de $DUP_DIR."
        return 1
    fi
}

inventario() {
    local raiz=$1 temporal
    local -a profundidad=()
    (( RECURSIVO )) || profundidad=(-maxdepth 1)
    temporal=$(crear_temporal deduplicar) || return 1
    if ! find "$raiz" "${profundidad[@]}" \
        \( -type d -name "$DUP_DIR" -prune \) -o -type f -print0 |
        LC_ALL=C sort -z > "$temporal"; then
        rm -f -- "$temporal"
        ui_error "Inventario incompleto; no se ejecutarán movimientos."
        return 1
    fi
    mapfile -d '' -t ARCHIVOS < "$temporal"
    rm -f -- "$temporal"
}

existe() { [[ -e $1 || -L $1 ]]; }

# Verificar cada componente antes de crear directorios o escribir.
ruta_segura() {
    local raiz=$1 ruta=$2 padre
    [[ $ruta == "$raiz/"* ]] || return 1
    padre=${ruta%/*}
    while [[ $padre != "$raiz" ]]; do
        if [[ -L $padre || ( -e $padre && ! -d $padre ) ]]; then
            ui_error "Ruta bloqueada por enlace o archivo: $padre"; return 1
        fi
        padre=${padre%/*}
    done
    [[ -d $raiz && ! -L $raiz ]]
}

plan_reiniciar() {
    ORIGENES=() DESTINOS=() ACCIONES=() REFERENCIAS=() RESERVADOS=() GRUPOS_COMPRIMIDOS=() PRESERVADOS_COMPRIMIDOS=()
    UNION_FIRMAS=() UNION_NORIGEN=0 UNION_NDESTINO=0
}

plan_agregar() {
    local archivo=$1 objetivo=$2 accion=$3 referencia=${4:-}
    local base=$objetivo contador=2
    # Solo los destinos de duplicados pueden adoptar un nombre alternativo.
    if [[ $objetivo == "$DESTINO/$DUP_DIR/"* ]]; then
        while existe "$objetivo" || [[ ${RESERVADOS["$objetivo"]+x} ]]; do
            objetivo="$base---$contador"
            ((contador+=1))
        done
    elif existe "$objetivo" || [[ ${RESERVADOS["$objetivo"]+x} ]]; then
        ui_error "El destino ya existe: $objetivo"; return 1
    fi
    ruta_segura "$DESTINO" "$objetivo" || return 1
    # Los nombres combinados pueden superar el límite del sistema de archivos.
    local LC_ALL=C
    local nombre=${objetivo##*/}
    if (( ${#nombre} > 255 )); then
        ui_error "Nombre de destino demasiado largo (más de 255 bytes): $nombre"; return 1
    fi
    RESERVADOS["$objetivo"]=1
    ORIGENES+=("$archivo") DESTINOS+=("$objetivo") ACCIONES+=("$accion") REFERENCIAS+=("$referencia")
}

plan_frase() {
    local archivo nombre patron=$FRASE accion=mover
    [[ -n $FRASE ]] || { ui_error "La frase no puede estar vacía."; return 1; }
    (( COPIAR )) && accion=copiar
    (( INSENSIBLE )) && patron=${patron,,}
    inventario "$DESTINO" || return 1
    for archivo in "${ARCHIVOS[@]}"; do
        nombre=${archivo##*/}
        (( INSENSIBLE )) && nombre=${nombre,,}
        if [[ $nombre == *"$patron"* ]]; then
            plan_agregar "$archivo" "$DESTINO/$DUP_DIR/${archivo##*/}" "$accion" || return 1
        fi
    done
}

plan_unir() {
    local archivo nombre clave objetivo
    local -A nombres=()
    if [[ $ORIGEN == "$DESTINO" || $ORIGEN == "$DESTINO/"* || $DESTINO == "$ORIGEN/"* ]]; then
        ui_error "Origen y destino deben ser directorios separados, no anidados."; return 1
    fi
    if [[ $UNION_CRITERIO != nombre ]]; then
        plan_unir_hash
        return $?
    fi
    inventario "$DESTINO" || return 1
    for archivo in "${ARCHIVOS[@]}"; do
        clave=${archivo##*/}
        (( INSENSIBLE )) && clave=${clave,,}
        nombres["$clave"]=1
    done
    inventario "$ORIGEN" || return 1
    for archivo in "${ARCHIVOS[@]}"; do
        nombre=${archivo##*/}; clave=$nombre
        (( INSENSIBLE )) && clave=${clave,,}
        if [[ ${nombres["$clave"]+x} ]]; then
            objetivo="$DESTINO/$DUP_DIR/$nombre"
        else
            objetivo="$DESTINO/${archivo#"$ORIGEN/"}"
            nombres["$clave"]=1
        fi
        plan_agregar "$archivo" "$objetivo" mover || return 1
    done
}

# La firma detecta cambios de archivo entre el inventario y la ejecución
# sin tener que volver a leer todos los archivos grandes.
unir_firma() {
    [[ -f $1 && ! -L $1 ]] || return 1
    LC_ALL=C stat -c '%s|%d|%i|%y' -- "$1"
}

unir_clave_nombre() {
    local -n salida_nombre=$2
    salida_nombre=$1
    (( ! INSENSIBLE )) || salida_nombre=${salida_nombre,,}
}

# Comprobar los componentes del destino y las reservas del plan.
# No emitir errores aquí: una colisión puede resolverse en cuarentena.
unir_padre_libre() {
    local padre=${1%/*}
    while [[ $padre != "$DESTINO" ]]; do
        if [[ -L $padre || ( -e $padre && ! -d $padre ) || ${RESERVADOS["$padre"]+x} ]]; then
            return 1
        fi
        padre=${padre%/*}
    done
    [[ -d $DESTINO && ! -L $DESTINO ]]
}

unir_objetivo_libre() {
    local objetivo=$1
    ! existe "$objetivo" && [[ ! ${RESERVADOS["$objetivo"]+x} ]] &&
        unir_padre_libre "$objetivo"
}

unir_renombrar() {
    local ruta_original=$1
    local -n nombres_usados=$2 nombres_entrantes=$3 objetivo_nuevo=$4
    local nombre=${ruta_original##*/} padre=${ruta_original%/*} base extension="" candidato clave contador=2
    unir_padre_libre "$ruta_original" || return 1
    base=$nombre
    if [[ $nombre == *.* && $nombre != *. && -n ${nombre%.*} ]]; then
        base=${nombre%.*}; extension=.${nombre##*.}
    fi
    while :; do
        candidato="$base---$contador$extension"
        unir_clave_nombre "$candidato" clave
        if [[ ! ${nombres_usados["$clave"]+x} && ! ${nombres_entrantes["$clave"]+x} ]] &&
           unir_objetivo_libre "$padre/$candidato" &&
           [[ ! -d "$ORIGEN/${padre#"$DESTINO"}/$candidato" ]]; then
            objetivo_nuevo="$padre/$candidato"
            return 0
        fi
        ((contador+=1))
    done
}

plan_unir_hash() {
    local archivo nombre clave objetivo firma tamano digest huella referencia accion
    local original hashes_calculados=0
    local -a destino_archivos=() origen_archivos=()
    local -A cantidad_destino=() cantidad_origen=() nombres=() nombres_origen=()
    local -A representante_actual=() representante_final=()

    inventario "$DESTINO" || return 1
    destino_archivos=("${ARCHIVOS[@]}"); UNION_NDESTINO=${#destino_archivos[@]}
    inventario "$ORIGEN" || return 1
    origen_archivos=("${ARCHIVOS[@]}"); UNION_NORIGEN=${#origen_archivos[@]}
    printf '%bInventario: %d archivo(s) en destino, %d en origen. El destino tiene prioridad.%b\n' \
        "$WHITE" "$UNION_NDESTINO" "$UNION_NORIGEN" "$NC"
    for archivo in "${destino_archivos[@]}"; do
        firma=$(unir_firma "$archivo") || return 1
        UNION_FIRMAS["$archivo"]=$firma; tamano=${firma%%|*}
        cantidad_destino["$tamano"]=$((${cantidad_destino["$tamano"]:-0}+1))
        unir_clave_nombre "${archivo##*/}" clave; nombres["$clave"]=1
    done
    for archivo in "${origen_archivos[@]}"; do
        firma=$(unir_firma "$archivo") || return 1
        UNION_FIRMAS["$archivo"]=$firma; tamano=${firma%%|*}
        cantidad_origen["$tamano"]=$((${cantidad_origen["$tamano"]:-0}+1))
        unir_clave_nombre "${archivo##*/}" clave; nombres_origen["$clave"]=1
    done

    printf '%bAnalizando SHA-256 de archivos con tamaños coincidentes...%b\n' "$WHITE" "$NC"
    # Indexar primero el destino. Si ya contiene duplicados, no se modifican.
    for archivo in "${destino_archivos[@]}"; do
        firma=${UNION_FIRMAS["$archivo"]}; tamano=${firma%%|*}
        (( ${cantidad_origen["$tamano"]:-0} > 0 )) || continue
        digest=$(sha256sum < "$archivo") || return 1
        ((hashes_calculados+=1))
        huella="${digest%% *}:$tamano"
        if [[ ! ${representante_actual["$huella"]+x} ]]; then
            representante_actual["$huella"]=$archivo
            representante_final["$huella"]=$archivo
        fi
    done
    for archivo in "${origen_archivos[@]}"; do
        firma=${UNION_FIRMAS["$archivo"]}; tamano=${firma%%|*}
        nombre=${archivo##*/}; unir_clave_nombre "$nombre" clave
        objetivo="$DESTINO/${archivo#"$ORIGEN/"}"
        huella=""; referencia=""; accion=incorporar
        if (( ${cantidad_destino["$tamano"]:-0} > 0 || ${cantidad_origen["$tamano"]:-0} > 1 )); then
            digest=$(sha256sum < "$archivo") || return 1
            ((hashes_calculados+=1))
            huella="${digest%% *}:$tamano"
        fi
        if [[ -n $huella && ${representante_actual["$huella"]+x} ]]; then
            original=${representante_actual["$huella"]}
            if ! cmp -s -- "$original" "$archivo"; then
                ui_error "Coincidencia SHA-256 sin igualdad byte a byte: $archivo"; return 1
            fi
            referencia=${representante_final["$huella"]}
            objetivo="$DESTINO/$DUP_DIR/$nombre"; accion=duplicado-hash
        elif [[ ${nombres["$clave"]+x} ]] || ! unir_objetivo_libre "$objetivo"; then
            if [[ $UNION_CRITERIO == nombre-o-hash && ${nombres["$clave"]+x} ]]; then
                objetivo="$DESTINO/$DUP_DIR/$nombre"; accion=duplicado-nombre
            elif [[ $UNION_CONFLICTO == renombrar ]] &&
                 unir_renombrar "$objetivo" nombres nombres_origen objetivo; then
                accion=incorporar-renombrado
            else
                objetivo="$DESTINO/$DUP_DIR/$nombre"; accion=conflicto-nombre-o-ruta
            fi
        fi
        plan_agregar "$archivo" "$objetivo" "$accion" "$referencia" || return 1
        # Solo los archivos que se incorporarán a la biblioteca son originales
        # válidos para comparar los siguientes archivos del origen.
        if [[ $accion == incorporar* ]]; then
            unir_clave_nombre "${objetivo##*/}" clave; nombres["$clave"]=1
            if [[ -n $huella ]]; then
                representante_actual["$huella"]=$archivo
                representante_final["$huella"]=$objetivo
            fi
        fi
    done
    printf '%bSHA-256 calculados: %d.%b\n' "$WHITE" "$hashes_calculados" "$NC"
}

unir_prevalidar() {
    local raiz archivo firma cantidad
    for raiz in "$DESTINO" "$ORIGEN"; do
        inventario "$raiz" || return 1
        cantidad=$UNION_NORIGEN
        [[ $raiz != "$DESTINO" ]] || cantidad=$UNION_NDESTINO
        if (( ${#ARCHIVOS[@]} != cantidad )); then
            ui_error "Cambió el inventario de $raiz; recalculá la unión."; return 1
        fi
        for archivo in "${ARCHIVOS[@]}"; do
            firma=$(unir_firma "$archivo") || return 1
            if [[ ${UNION_FIRMAS["$archivo"]:-} != "$firma" ]]; then
                ui_error "Cambió el archivo desde el análisis: $archivo"; return 1
            fi
        done
    done
}

# Extraer las cuarentenas como unidades completas: no recorrer su contenido.
plan_extraer_duplicados() {
    local temporal carpeta madre abuela nombre base objetivo contador
    local -a profundidad=() excluir_destino=() carpetas=()
    if [[ $ORIGEN == */.DUPLICADO || $ORIGEN == */.DUPLICADO/* ||
          $DESTINO == */.DUPLICADO || $DESTINO == */.DUPLICADO/* ]]; then
        ui_error 'El origen y destino no pueden estar dentro de una cuarentena.'; return 1
    fi
    (( RECURSIVO )) || profundidad=(-maxdepth 1)
    if [[ $DESTINO == "$ORIGEN/"* ]]; then
        # -samefile no interpreta metacaracteres en rutas como -path.
        excluir_destino=(-samefile "$DESTINO" -prune -o)
    fi
    temporal=$(crear_temporal deduplicar) || return 1
    if ! find "$ORIGEN" "${profundidad[@]}" "${excluir_destino[@]}" \
        -type d \( -name "$DUP_DIR" -o -name .DUPLICADO \) -print0 -prune |
        LC_ALL=C sort -z > "$temporal"; then
        rm -f -- "$temporal"
        ui_error 'Búsqueda incompleta; no se moverán carpetas.'; return 1
    fi
    mapfile -d '' -t carpetas < "$temporal"
    rm -f -- "$temporal"
    for carpeta in "${carpetas[@]}"; do
        madre=${carpeta%/*}; abuela=${madre%/*}
        nombre="dup-${madre##*/}"
        objetivo="$DESTINO/$nombre"
        if existe "$objetivo" || [[ ${RESERVADOS["$objetivo"]+x} ]]; then
            if [[ -n ${abuela##*/} ]]; then
                objetivo="$DESTINO/$nombre-${abuela##*/}"
            fi
            base=$objetivo; contador=2
            while existe "$objetivo" || [[ ${RESERVADOS["$objetivo"]+x} ]]; do
                objetivo="$base---$contador"
                ((contador+=1))
            done
        fi
        plan_agregar "$carpeta" "$objetivo" mover-carpeta || return 1
    done
}

plan_hash() {
    local archivo tamano digest clave original nombre
    local -A cantidades=() tamanos=() hashes=() originales=()
    inventario "$DESTINO" || return 1
    for archivo in "${ARCHIVOS[@]}"; do
        tamano=$(stat -c %s -- "$archivo") || return 1
        tamanos["$archivo"]=$tamano
        cantidades["$tamano"]=$(( ${cantidades["$tamano"]:-0} + 1 ))
    done
    printf '%bAnalizando SHA-256 de archivos con tamaños repetidos...%b\n' "$WHITE" "$NC"
    local LC_ALL=C
    for archivo in "${ARCHIVOS[@]}"; do
        tamano=${tamanos["$archivo"]}
        (( cantidades["$tamano"] > 1 )) || continue
        # Leer desde stdin evita el formato escapado de sha256sum con nombres especiales.
        digest=$(sha256sum < "$archivo") || return 1
        clave="${digest%% *}:$tamano"
        hashes["$archivo"]=$clave
        original=${originales["$clave"]:-}
        if [[ -z $original || ${archivo##*/} < ${original##*/} ]]; then
            originales["$clave"]=$archivo
        fi
    done
    for archivo in "${ARCHIVOS[@]}"; do
        [[ ${hashes["$archivo"]+x} ]] || continue
        clave=${hashes["$archivo"]}; original=${originales["$clave"]}
        [[ $archivo != "$original" ]] || continue
        if ! cmp -s -- "$original" "$archivo"; then
            ui_error "Los contenidos dejaron de coincidir: $archivo"; return 1
        fi
        nombre="${original##*/}---${archivo##*/}"
        plan_agregar "$archivo" "$DESTINO/$DUP_DIR/$nombre" mover "$original" || return 1
    done
}

########################################
# COMPRIMIDOS Y CARPETAS EXTRAÍDAS
########################################
# Devuelve base exacta, familia y número (si es un volumen).
# Solo se interpreta la extensión: no se adivinan partes sin extensión conocida.
comprimido_nombre() {
    local nombre=$1 minus
    local -n salida_base=$2 salida_familia=$3 salida_numero=$4
    minus=${nombre,,}; salida_numero=""
    if [[ $minus =~ ^(.+)\.part([0-9]+)\.(rar|7z|7zip|zip)$ ]]; then
        salida_base=${nombre:0:${#BASH_REMATCH[1]}}
        salida_numero=${BASH_REMATCH[2]}; salida_familia="part-${BASH_REMATCH[3]}"
    elif [[ $minus =~ ^(.+)\.(rar|7z|7zip|zip)\.([0-9]{3,})$ ]]; then
        salida_base=${nombre:0:${#BASH_REMATCH[1]}}
        salida_familia="num-${BASH_REMATCH[2]}"; salida_numero=${BASH_REMATCH[3]}
    elif [[ $minus =~ ^(.+)\.([rz])([0-9]{2})$ ]]; then
        salida_base=${nombre:0:${#BASH_REMATCH[1]}}
        salida_familia="leg-${BASH_REMATCH[2]}"; salida_numero=${BASH_REMATCH[3]}
    elif [[ $minus =~ ^(.+)\.(tar\.(gz|bz2|xz|zst|lz|lzma))$ ]]; then
        salida_base=${nombre:0:${#BASH_REMATCH[1]}}
        salida_familia="simple-${BASH_REMATCH[2]}"
    elif [[ $minus =~ ^(.+)\.(zip|rar|7z|7zip|tar|tgz|tbz|tbz2|txz|tzst|gz|bz2|xz|zst|lz|lzma|cab|arj|lha|lzh|ace)$ ]]; then
        salida_base=${nombre:0:${#BASH_REMATCH[1]}}
        salida_familia="simple-${BASH_REMATCH[2]}"
    else
        return 1
    fi
    [[ -n $salida_base ]]
}

# Reservar una carpeta exclusiva para conjuntos conserva los nombres y
# evita mezclar volúmenes o archivos relacionados de distintos directorios.
comprimido_reservar_grupo() {
    local base=$1 candidato contador=2 sufijo=${3:-partes}
    local -n grupo_resultado=$2
    candidato="$DESTINO/$DUP_DIR/$base---$sufijo"
    local inicial=$candidato
    while existe "$candidato" || [[ ${RESERVADOS["$candidato"]+x} ]]; do
        candidato="$inicial---$contador"
        ((contador+=1))
    done
    local LC_ALL=C nombre=${candidato##*/}
    if (( ${#nombre} > 255 )); then
        ui_error "Nombre del grupo demasiado largo: $nombre"; return 1
    fi
    ruta_segura "$DESTINO" "$candidato" || return 1
    RESERVADOS["$candidato"]=1; GRUPOS_COMPRIMIDOS["$candidato"]=1
    grupo_resultado=$candidato
}

comprimido_plan_par() {
    local nombre_par=$1
    local -n par_rutas=$2 par_familias=$3 par_numeros=$4 par_extraidos=$5
    shift 5
    local i familia numero clave indice inicio cantidad maximo advertir multipart=0 grupo archivo
    local -A presentes=() cuenta=() max_partes=() vistos=() raro=()
    # Todos los formatos y volúmenes que coinciden con el nombre base.
    for i in "$@"; do
        familia=${par_familias[i]}
        presentes["$familia"]=1
        [[ $familia != simple-* ]] || continue
        multipart=1
        numero=${par_numeros[i]}
        # Limitar la aritmética a números seguros; nunca evaluar texto libre.
        while [[ $numero == 0?* ]]; do numero=${numero:1}; done
        if (( ${#numero} > 6 )); then raro["$familia"]=1; continue; fi
        indice=$((10#$numero))
        clave="$familia:$indice"
        if [[ ${vistos["$clave"]+x} ]]; then raro["$familia"]=1; continue; fi
        vistos["$clave"]=1
        cuenta["$familia"]=$((${cuenta["$familia"]:-0}+1))
        maximo=${max_partes["$familia"]:-0}
        if (( indice > maximo )); then max_partes["$familia"]=$indice; fi
    done
    for familia in "${!presentes[@]}"; do
        [[ $familia != simple-* ]] || continue
        inicio=1; advertir=0
        case $familia in
            leg-r)
                inicio=0
                [[ ${presentes[simple-rar]+x} ]] || advertir=1 ;;
            leg-z)
                [[ ${presentes[simple-zip]+x} ]] || advertir=1 ;;
            *)
                # Una sola parte numerada no acredita un conjunto completo.
                (( ${cuenta["$familia"]:-0} >= 2 )) || advertir=1 ;;
        esac
        cantidad=${cuenta["$familia"]:-0}
        maximo=${max_partes["$familia"]:-0}
        if [[ ${raro["$familia"]+x} || ! ${vistos["$familia:$inicio"]+x} ]] ||
           (( cantidad != maximo - inicio + 1 )); then advertir=1; fi
        if (( advertir )); then
            printf '%b[AVISO] Multipartes posiblemente incompleto (%s): %q. Se permiten las partes disponibles.%b\n' \
                "$YELLOW" "$familia" "$nombre_par" "$NC"
        fi
    done
    if (( multipart )); then
        printf '%b[AVISO] No se verifica el contenido ni si existe un volumen final faltante: %q.%b\n' \
            "$YELLOW" "$nombre_par" "$NC"
    fi
    if (( DUP_COMPRIMIDO )); then
        grupo="$DESTINO/$DUP_DIR"
        if (( multipart )); then comprimido_reservar_grupo "${nombre_par##*/}" grupo || return 1; fi
        for archivo in "${par_extraidos[@]}"; do
            if [[ $TIPO_EXTRAIDO == carpetas ]]; then
                PRESERVADOS_COMPRIMIDOS["$archivo"]=d
            else
                PRESERVADOS_COMPRIMIDOS["$archivo"]=f
            fi
        done
        for i in "$@"; do
            archivo=${par_rutas[i]}
            plan_agregar "$archivo" "$grupo/${archivo##*/}" mover "${par_extraidos[0]}" || return 1
        done
    else
        for i in "$@"; do PRESERVADOS_COMPRIMIDOS["${par_rutas[i]}"]=f; done
        if [[ $TIPO_EXTRAIDO == carpetas ]]; then
            # Se mueve la carpeta una sola vez, incluso si hay varios volúmenes.
            plan_agregar "${par_extraidos[0]}" "$DESTINO/$DUP_DIR/${par_extraidos[0]##*/}" mover-carpeta "${par_rutas[$1]}" || return 1
        else
            grupo="$DESTINO/$DUP_DIR"
            if (( ${#par_extraidos[@]} > 1 )); then
                comprimido_reservar_grupo "${nombre_par##*/}" grupo extraidos || return 1
            fi
            for archivo in "${par_extraidos[@]}"; do
                plan_agregar "$archivo" "$grupo/${archivo##*/}" mover "${par_rutas[$1]}" || return 1
            done
        fi
    fi
}

# Extraer el nombre base de un archivo suelto. Los comprimidos conocidos ya
# fueron clasificados; excluir extensiones numéricas (posibles volúmenes
# sin formato explícito) y archivos de recuperación RAR.
extraido_nombre() {
    local nombre=$1 extension
    local -n resultado=$2
    [[ $nombre == *.* && $nombre != *. ]] || return 1
    resultado=${nombre%.*}; extension=${nombre##*.}
    [[ -n $resultado && ! $extension =~ ^[0-9]+$ && ${extension,,} != rev ]]
}

plan_comprimidos() {
    local padre item base familia numero i cursor=0 temporal directorio
    local -a pendientes=("$DESTINO") hijos=() archivos=() formatos=() numeros=() indices=()
    local -a bases=() sueltos=() indices_sueltos=() extraidos=()
    local -A grupos=() grupos_sueltos=()
    # Recorrido por niveles: primero se identifican pares entre hermanos;
    # nunca se visita el interior de una carpeta que ya tiene un comprimido.
    while (( cursor < ${#pendientes[@]} )); do
        padre=${pendientes[cursor]}; ((cursor+=1))
        temporal=$(crear_temporal deduplicar-comprimidos) || return 1
        if ! find "$padre" -mindepth 1 -maxdepth 1 \
            \( -type d -name "$DUP_DIR" -prune \) -o \
            \( -type f -o -type d \) -print0 | LC_ALL=C sort -z > "$temporal"; then
            rm -f -- "$temporal"; ui_error "Inventario incompleto: $padre"; return 1
        fi
        mapfile -d '' -t hijos < "$temporal"; rm -f -- "$temporal"
        archivos=(); formatos=(); numeros=(); grupos=()
        bases=(); sueltos=(); grupos_sueltos=()
        for item in "${hijos[@]}"; do
            [[ -f $item && ! -L $item ]] || continue
            if comprimido_nombre "${item##*/}" base familia numero; then
                i=${#archivos[@]}
                archivos+=("$item"); formatos+=("$familia"); numeros+=("$numero")
                [[ ${grupos["$base"]+x} ]] || bases+=("$base")
                grupos["$base"]="${grupos["$base"]:-} $i"
            elif [[ $TIPO_EXTRAIDO == archivos ]] && extraido_nombre "${item##*/}" base; then
                i=${#sueltos[@]}
                sueltos+=("$item")
                grupos_sueltos["$base"]="${grupos_sueltos["$base"]:-} $i"
            fi
        done
        if [[ $TIPO_EXTRAIDO == archivos ]]; then
            for base in "${bases[@]}"; do
                [[ ${grupos_sueltos["$base"]+x} ]] || continue
                read -r -a indices <<< "${grupos["$base"]}"
                read -r -a indices_sueltos <<< "${grupos_sueltos["$base"]}"
                extraidos=()
                for i in "${indices_sueltos[@]}"; do extraidos+=("${sueltos[i]}"); done
                comprimido_plan_par "$padre/$base" archivos formatos numeros extraidos "${indices[@]}" || return 1
            done
        fi
        for directorio in "${hijos[@]}"; do
            [[ -d $directorio && ! -L $directorio ]] || continue
            base=${directorio##*/}
            if [[ ${grupos["$base"]+x} ]]; then
                # No recorrer carpetas homónimas, en ninguno de los dos modos.
                if [[ $TIPO_EXTRAIDO == carpetas ]]; then
                    read -r -a indices <<< "${grupos["$base"]}"
                    extraidos=("$directorio")
                    comprimido_plan_par "$directorio" archivos formatos numeros extraidos "${indices[@]}" || return 1
                fi
            elif (( RECURSIVO )); then
                pendientes+=("$directorio")
            fi
        done
    done
}

########################################
# EJECUCIÓN
########################################
plan_mostrar() {
    local i
    local nuevos=0 duplicados=0 conflictos=0 renombrados=0
    local etiqueta='archivo(s)'
    [[ $MODO != comprimidos ]] || etiqueta='elemento(s)'
    [[ $MODO != extraer-duplicados ]] || etiqueta='carpeta(s)'
    printf '\n%bPlan: %d %s%b\n' "$CYAN" "${#ORIGENES[@]}" "$etiqueta" "$NC"
    for i in "${!ORIGENES[@]}"; do
        printf '  [%s] %q → %q\n' "${ACCIONES[i]}" "${ORIGENES[i]}" "${DESTINOS[i]}"
        if [[ ${ACCIONES[i]} == duplicado-hash ]]; then
            printf '      Conservado: %q\n' "${REFERENCIAS[i]}"
        fi
        case ${ACCIONES[i]} in
            incorporar) ((nuevos+=1)) ;;
            incorporar-renombrado) ((renombrados+=1)) ;;
            duplicado-*) ((duplicados+=1)) ;;
            conflicto-*) ((conflictos+=1)) ;;
        esac
    done
    if [[ $MODO == unir && $UNION_CRITERIO != nombre ]]; then
        printf '%bIncorporar: %d (renombrados: %d)%b | %bDuplicados: %d | Conflictos: %d%b\n' \
            "$GREEN" "$((nuevos+renombrados))" "$renombrados" "$NC" "$YELLOW" "$duplicados" "$conflictos" "$NC"
    fi
}

copiar_seguro() {
    local archivo=$1 objetivo=$2 temporal
    # Escribir primero en la misma carpeta para no dejar una copia incompleta
    # con el nombre final ni sobrescribir si aparece una colisión imprevista.
    temporal=$(mktemp -- "${objetivo%/*}/.deduplicar.XXXXXX") || return 1
    if cp -pT -- "$archivo" "$temporal" &&
       mv -nT -- "$temporal" "$objetivo" && ! existe "$temporal"; then
        return 0
    fi
    rm -f -- "$temporal"
    ui_error "No se pudo completar la copia: $archivo"
    return 1
}

plan_validar_item() {
    local raiz=$1 archivo=$2 objetivo=$3 accion=$4 referencia=$5
    local firma
    ruta_segura "$raiz" "$archivo" && ruta_segura "$DESTINO" "$objetivo" &&
        ! existe "$objetivo" && [[ ! -L $archivo ]] || return 1
    if [[ $accion == mover-carpeta ]]; then
        [[ -d $archivo ]] || return 1
    else
        [[ -f $archivo ]] || return 1
    fi
    if [[ $MODO == unir && $UNION_CRITERIO != nombre ]]; then
        firma=$(unir_firma "$archivo") || return 1
        [[ $firma == "${UNION_FIRMAS["$archivo"]:-}" ]] || return 1
        [[ -n $referencia ]] || return 0
        # Un duplicado SHA puede depender de un archivo ya presente en el
        # destino o de uno que se acaba de incorporar en un paso anterior.
        ruta_segura "$DESTINO" "$referencia" && [[ -f $referencia && ! -L $referencia ]] &&
            cmp -s -- "$referencia" "$archivo"
        return $?
    fi
    [[ -n $referencia ]] || return 0
    ruta_segura "$raiz" "$referencia" && [[ ! -L $referencia ]] || return 1
    if [[ $MODO == comprimidos ]]; then
        if [[ $TIPO_EXTRAIDO == carpetas ]] && (( DUP_COMPRIMIDO )); then
            [[ -d $referencia ]]
        else
            [[ -f $referencia ]]
        fi
    else
        [[ -f $referencia ]] && cmp -s -- "$referencia" "$archivo"
    fi
}

plan_ejecutar() {
    local i archivo objetivo referencia padre grupo ejecutados=0 fallos=0
    local -A grupos_creados=()
    local total=${#ORIGENES[@]} raiz
    local detener_ante_fallo=0
    raiz=$DESTINO
    [[ $MODO != unir && $MODO != extraer-duplicados ]] || raiz=$ORIGEN
    if [[ $MODO == unir && $UNION_CRITERIO != nombre ]]; then
        detener_ante_fallo=1
        unir_prevalidar || return 1
        for i in "${!ORIGENES[@]}"; do
            # Los originales de origen aún no se movieron al destino: su
            # comparación byte a byte se repetirá al efectuar cada movimiento.
            if ! plan_validar_item "$raiz" "${ORIGENES[i]}" "${DESTINOS[i]}" "${ACCIONES[i]}" ""; then
                ui_error "El plan cambió; no se movió ningún elemento: ${ORIGENES[i]}"; return 1
            fi
        done
    fi
    # Prevalidar el plan completo antes de mover partes o carpetas.
    if [[ $MODO == comprimidos || $MODO == extraer-duplicados ]]; then
        detener_ante_fallo=1
        for referencia in "${!PRESERVADOS_COMPRIMIDOS[@]}"; do
            if ! ruta_segura "$raiz" "$referencia" || [[ -L $referencia ]] ||
               { [[ ${PRESERVADOS_COMPRIMIDOS["$referencia"]} == d ]] && [[ ! -d $referencia ]]; } ||
               { [[ ${PRESERVADOS_COMPRIMIDOS["$referencia"]} == f ]] && [[ ! -f $referencia ]]; }; then
                ui_error "Un elemento a conservar cambió; operación cancelada: $referencia"; return 1
            fi
        done
        for grupo in "${!GRUPOS_COMPRIMIDOS[@]}"; do
            if existe "$grupo"; then
                ui_error "El destino de un grupo cambió; operación cancelada: $grupo"; return 1
            fi
        done
        for i in "${!ORIGENES[@]}"; do
            if ! plan_validar_item "$raiz" "${ORIGENES[i]}" "${DESTINOS[i]}" "${ACCIONES[i]}" "${REFERENCIAS[i]}"; then
                ui_error "El plan cambió; no se movió ningún elemento: ${ORIGENES[i]}"
                return 1
            fi
        done
    fi
    for i in "${!ORIGENES[@]}"; do
        archivo=${ORIGENES[i]}; objetivo=${DESTINOS[i]}; referencia=${REFERENCIAS[i]}
        printf '  [%d/%d] %q\n' "$((i+1))" "$total" "$archivo"
        if ! plan_validar_item "$raiz" "$archivo" "$objetivo" "${ACCIONES[i]}" "$referencia"; then
            ui_error "El origen, referencia o destino cambió; se conserva el elemento."
            ((fallos+=1)); (( ! detener_ante_fallo )) || break; continue
        fi
        padre=${objetivo%/*}
        if [[ ${GRUPOS_COMPRIMIDOS["$padre"]+x} && ! ${grupos_creados["$padre"]+x} ]]; then
            # mkdir sin -p reserva el grupo de forma exclusiva en ejecución.
            if ! mkdir -p -- "${padre%/*}" || ! mkdir -- "$padre"; then
                ui_error "No se pudo reservar el grupo de volúmenes: $padre"
                ((fallos+=1)); break
            fi
            grupos_creados["$padre"]=1
        elif ! mkdir -p -- "$padre"; then
            ((fallos+=1)); (( ! detener_ante_fallo )) || break; continue
        fi
        if [[ ${ACCIONES[i]} == copiar ]]; then
            if copiar_seguro "$archivo" "$objetivo"; then ((ejecutados+=1)); else ((fallos+=1)); fi
        else
            # -T impide que un directorio aparecido después del plan absorba el archivo.
            # -n nunca sobrescribe, pero GNU mv puede informar éxito al omitir.
            if mv -nT -- "$archivo" "$objetivo" && ! existe "$archivo"; then
                ((ejecutados+=1))
            else
                ui_error "No se movió el elemento: $archivo"; ((fallos+=1))
                (( ! detener_ante_fallo )) || break
            fi
        fi
    done
    printf '\n%bCompletados: %d%b  |  %bFallos: %d%b\n' "$GREEN" "$ejecutados" "$NC" "$RED" "$fallos" "$NC"
    if (( detener_ante_fallo && fallos > 0 )); then
        printf '%b[AVISO] Plan interrumpido. Pendientes: %d; los movimientos completados se conservan. Revisá el resultado antes de reintentar.%b\n' \
            "$YELLOW" "$((total-ejecutados-fallos))" "$NC"
    fi
    (( fallos == 0 ))
}

ejecutar_modo() {
    local respuesta
    plan_reiniciar
    if [[ $MODO == unir || $MODO == extraer-duplicados ]]; then
        ruta_canonica "$ORIGEN" ORIGEN && ruta_canonica "$DESTINO" DESTINO || return 1
    else
        ruta_canonica "$DIRECTORIO" DESTINO || return 1
    fi
    # Evitar escribir en una cuarentena preexistente que sea enlace o archivo.
    [[ $MODO == extraer-duplicados ]] || ruta_segura "$DESTINO" "$DESTINO/$DUP_DIR/prueba" || return 1
    case $MODO in
        frase) plan_frase || return 1 ;;
        unir) plan_unir || return 1 ;;
        hash) plan_hash || return 1 ;;
        comprimidos) plan_comprimidos || return 1 ;;
        extraer-duplicados) plan_extraer_duplicados || return 1 ;;
        *) return 2 ;;
    esac
    plan_mostrar
    if (( SIMULAR )); then printf 'Simulación: no se modificó ningún archivo.\n'; return 0; fi
    if (( ${#ORIGENES[@]} == 0 )); then printf 'No hay coincidencias.\n'; return 0; fi
    if (( ! CONFIRMADO )); then
        if [[ ! -t 0 ]]; then
            ui_error "Para ejecutar sin terminal, usá --yes o --dry-run."; return 2
        fi
        while :; do
            ui_item 1 'Ejecutar plan' "$GREEN"
            ui_item '*' 'Volver / cancelar' "$CYAN"
            ui_item 0 'Salir' "$RED"
            ui_item '?' 'Ayuda' "$WHITE"
            printf '    Opción: '
            IFS= read -r respuesta || return 0
            case $respuesta in
                1) break ;;
                0) exit 0 ;;
                '*') printf 'Operación cancelada.\n'; return 0 ;;
                '?') ui_ayuda ;;
                *) ui_error 'Opción inválida.' ;;
            esac
        done
    fi
    plan_ejecutar
}

########################################
# SESIONES SSH
########################################
ssh_destino_valido() {
    # Sin opciones ni comandos adicionales: ssh resolverá alias, usuarios e IP.
    [[ $1 =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.:@%+-]*$ || $1 =~ ^:[a-fA-F0-9:.%]+$ ]] &&
        [[ $1 != *@*@* && $1 != *@ && $1 != -* ]]
}

# Citar un argumento para el shell remoto POSIX, sin interpretar entradas.
ssh_citar() {
    local texto=$1
    printf "'%s'" "${texto//\'/\'\\\'\'}"
}

ssh_sesion() {
    local destino=$1 paquete lanzador comando estado
    if ! ssh_destino_valido "$destino"; then
        ui_error 'Alias, IP o usuario@host inválido.'; return 2
    fi
    requerir_comando ssh && requerir_comando tar &&
        requerir_comando gzip && requerir_comando base64 || return 127
    [[ -t 0 ]] || { ui_error 'La sesión SSH requiere una terminal interactiva.'; return 2; }

    # Enviar un paquete pequeño de código en el comando SSH deja stdin libre
    # para el menú y permite autenticarse una sola vez, incluso con contraseña.
    # No se transfieren los datos del usuario ni se requiere SCP o multiplexación.
    paquete=$(tar -C "$SCRIPT_DIR/../.." -czf - -- \
        scrapping/peinar-datos/deduplicar.sh .lib/colores.sh .lib/comunes.sh |
        base64 -w0) || return 1
    if (( ${#paquete} > 60000 )); then
        ui_error 'El paquete supera el tamaño seguro para un comando SSH.'; return 1
    fi
    # El comando se ejecuta mediante Bash incluso si el shell remoto es distinto.
    # Solo se elimina el directorio temporal privado que acaba de crear mktemp.
    lanzador='set -euo pipefail
umask_original=$(umask)
umask 077
for dep in mktemp rm base64 tar gzip; do
    command -v "$dep" >/dev/null || { printf "Falta dependencia remota: %s\n" "$dep" >&2; exit 127; }
done
temporal=$(mktemp -d /tmp/bash-scripts-deduplicar.XXXXXXXX)
limpiar() { rm -rf -- "$temporal"; }
trap limpiar EXIT
trap "exit 129" HUP
trap "exit 130" INT
trap "exit 143" TERM
printf "%s" "$1" | base64 -d | tar -xzf - -C "$temporal"
umask "$umask_original"
bash "$temporal/scrapping/peinar-datos/deduplicar.sh" --sesion-remota'
    comando="bash -c $(ssh_citar "$lanzador") bash $(ssh_citar "$paquete")"

    printf '\n%bConectando por SSH a %q...%b\n' "$CYAN" "$destino" "$NC"
    if ssh -tt -o RemoteCommand=none -- "$destino" "$comando"; then
        printf '\n%bSesión SSH finalizada.%b\n' "$GREEN" "$NC"
        return 0
    else
        estado=$?
        if (( estado == VOLVER_EQUIPO )); then return "$VOLVER_EQUIPO"; fi
        ui_error 'No se completó la sesión SSH (conexión, autenticación o ejecución).'
        return 1
    fi
}

########################################
# MENÚ Y CLI
########################################
ui_pedir() {
    local -n valor=$1
    local mensaje=$2 entrada predeterminado=${3:-}
    while :; do
        printf '\n    %s' "$mensaje"
        if [[ -n $predeterminado ]]; then printf ' [ENTER: %q]' "$predeterminado"; fi
        printf ' (0=salir, *=volver, ?=ayuda): '
        IFS= read -r entrada || return 1
        case $entrada in
            0) exit 0 ;;
            '*') return 1 ;;
            '?') ui_ayuda ;;
            '') if [[ -n $predeterminado ]]; then valor=$predeterminado; return 0; fi
                ui_error 'Ingresá un valor.' ;;
            *) valor=$entrada; return 0 ;;
        esac
    done
}

ui_elegir() {
    local -n valor=$1
    local primero=$2 segundo=$3 entrada color_primero=${4-$GREEN} color_segundo=${5-$YELLOW}
    while :; do
        ui_item 1 "$primero (predeterminado)" "$color_primero"
        ui_item 2 "$segundo" "$color_segundo"
        ui_item '*' 'Volver' "$CYAN"; ui_item 0 'Salir' "$RED"; ui_item '?' 'Ayuda' "$WHITE"
        printf '    Opción [1]: '
        IFS= read -r entrada || return 1
        case $entrada in
            ''|1) valor=1; return 0 ;;
            2) valor=0; return 0 ;;
            0) exit 0 ;;
            '*') return 1 ;;
            '?') ui_ayuda ;;
            *) ui_error 'Opción inválida.' ;;
        esac
    done
}

ui_directorio() {
    local ruta resuelta etiqueta='Directorio de trabajo'
    (( ! SESION_REMOTA )) || etiqueta='Directorio de trabajo remoto'
    while :; do
        ui_cabecera
        ui_pedir ruta "$etiqueta (ruta absoluta, relativa o ~/)" "$DIRECTORIO" || return 1
        if ruta_canonica "$ruta" resuelta; then DIRECTORIO=$resuelta; return 0; fi
        ui_pausa
    done
}

ui_inicio() {
    local opcion host estado
    while :; do
        ui_banner
        printf '       ║ %bSeleccioná el equipo de trabajo%b  v%s\n' "$WHITE" "$NC" "$VERSION"
        printf '%b       ╙───────────────────────────────────────────╾%b\n' "$CYAN" "$NC"
        ui_item 1 'Equipo local (predeterminado)' "$GREEN"
        ui_item 2 'Conectar por SSH' "$CYAN"
        ui_item '?' 'Ayuda' "$WHITE"
        ui_item 0 'Salir' "$RED"
        printf '\n    Opción [1]: '
        IFS= read -r opcion || return 0
        case $opcion in
            ''|1)
                SESION_REMOTA=0
                DIRECTORIO=$(pwd -P) || return 1
                ui_directorio || continue
                if ui_menu; then return 0; else estado=$?; fi
                (( estado == VOLVER_EQUIPO )) || return "$estado" ;;
            2)
                ui_pedir host 'Alias SSH, IP o usuario@host' || continue
                if ssh_sesion "$host"; then return 0; else estado=$?; fi
                if (( estado != VOLVER_EQUIPO )); then ui_pausa; fi ;;
            '?') ui_banner; ui_ayuda; ui_pausa ;;
            0) return 0 ;;
            *) ui_error 'Opción inválida.'; ui_pausa ;;
        esac
    done
}

ui_unir_criterio() {
    local seleccion separar
    UNION_CRITERIO=nombre; UNION_CONFLICTO=separar; INSENSIBLE=0
    while :; do
        printf '%bCriterio de detección de duplicados (el destino tiene prioridad)%b\n' "$CYAN" "$NC"
        ui_item 1 'Nombre completo (predeterminado)' "$GREEN"
        ui_item 2 'Nombre completo ignorando mayúsculas' "$GREEN"
        ui_item 3 'Contenido (SHA-256)' "$YELLOW"
        ui_item 4 'Nombre o contenido (SHA-256)' "$YELLOW"
        ui_item '*' 'Volver' "$CYAN"; ui_item 0 'Salir' "$RED"; ui_item '?' 'Ayuda' "$WHITE"
        printf '    Opción [1]: '
        IFS= read -r seleccion || return 1
        case $seleccion in
            1|'') return 0 ;;
            2) INSENSIBLE=1; return 0 ;;
            3)
                UNION_CRITERIO=hash
                printf '%bSi coincide el nombre pero no el contenido:%b\n' "$YELLOW" "$NC"
                ui_elegir separar 'Separar conflicto en .DUPLICADOS/' 'Incorporar con nombre alternativo' || return 1
                (( separar )) || UNION_CONFLICTO=renombrar
                return 0 ;;
            4) UNION_CRITERIO=nombre-o-hash; return 0 ;;
            '*') return 1 ;;
            0) exit 0 ;;
            '?') ui_ayuda ;;
            *) ui_error 'Opción inválida.' ;;
        esac
    done
}

ui_menu() {
    local opcion buscar_carpeta
    while :; do
        ui_cabecera
        # Mantener los números conocidos y agrupar por finalidad.
        ui_item 1 'Separar por frase literal' "$GREEN"
        ui_item 2 'Separar ignorando mayúsculas' "$GREEN"
        ui_item 3 'Unir directorios' "$CYAN"
        ui_item 4 'Deduplicar por contenido (SHA-256)' "$YELLOW"
        ui_item 7 'Separar extraídos de comprimidos' "$YELLOW"
        ui_item 8 'Extraer duplicados' "$CYAN"
        printf '%b    ────────────────────────────────────────────%b\n' "$CYAN" "$NC"
        if (( SESION_REMOTA )); then
            ui_item 5 'Cambiar directorio remoto' "$WHITE"
        else
            ui_item 5 'Cambiar directorio de trabajo' "$WHITE"
        fi
        ui_item 6 'Alternar recorrido recursivo' "$WHITE"
        ui_item '*' 'Cambiar equipo' "$CYAN"
        ui_item '?' 'Ayuda' "$WHITE"
        ui_item 0 'Salir' "$RED"
        printf '\n    %b[TIP]%b Los duplicados se guardan en %s/\n' "$GREEN" "$NC" "$DUP_DIR"
        printf '    🗿%s⭕ ' "${USER:-usuario}"
        IFS= read -r opcion || return 0
        case $opcion in
            1|2)
                ui_cabecera; MODO=frase; INSENSIBLE=0
                [[ $opcion == 1 ]] || INSENSIBLE=1
                ui_pedir FRASE 'Frase en el nombre' || continue
                ui_elegir COPIAR 'Copiar' 'Mover' || continue
                ejecutar_modo || ui_error 'Operación incompleta.'
                ui_pausa ;;
            3)
                ui_cabecera; MODO=unir
                ui_pedir DESTINO 'Directorio destino (originales)' "$DIRECTORIO" || continue
                ui_pedir ORIGEN 'Directorio origen' || continue
                ui_unir_criterio || continue
                ejecutar_modo || ui_error 'Operación incompleta.'
                ui_pausa ;;
            4)
                ui_cabecera; MODO=hash
                ejecutar_modo || ui_error 'Operación incompleta.'
                ui_pausa ;;
            8)
                ui_cabecera; MODO=extraer-duplicados; ORIGEN=$DIRECTORIO
                ui_pedir DESTINO 'Directorio destino de las carpetas de duplicados (existente)' || continue
                ejecutar_modo || ui_error 'Operación incompleta.'
                ui_pausa ;;
            5) ui_directorio || : ;;
            6) RECURSIVO=$((1-RECURSIVO)) ;;
            7)
                ui_cabecera; MODO=comprimidos
                printf '%b¿Qué tipo de extraídos querés buscar junto al comprimido?%b\n' "$YELLOW" "$NC"
                ui_elegir buscar_carpeta 'Carpetas' 'Archivos sueltos' || continue
                TIPO_EXTRAIDO=carpetas
                (( buscar_carpeta )) || TIPO_EXTRAIDO=archivos
                ui_cabecera
                printf '%b¿Qué considerás duplicado?%b Se compara el nombre, no el contenido.\n' "$YELLOW" "$NC"
                if [[ $TIPO_EXTRAIDO == carpetas ]]; then
                    ui_elegir DUP_COMPRIMIDO 'Comprimido(s) — conservar carpeta' 'Carpeta — conservar comprimido(s)' || continue
                else
                    ui_elegir DUP_COMPRIMIDO 'Comprimido(s) — conservar archivos sueltos' 'Archivo(s) suelto(s) — conservar comprimido(s)' || continue
                fi
                ejecutar_modo || ui_error 'Operación incompleta.'
                ui_pausa ;;
            '?') ui_cabecera; ui_ayuda; ui_pausa ;;
            '*') return "$VOLVER_EQUIPO" ;;
            0) return 0 ;;
            *) ui_error 'Opción inválida.'; ui_pausa ;;
        esac
    done
}

cli() {
    local -a args=()
    local opcion opciones=1 accion_definida=0 accion_extraida=""
    while (( $# )); do
        opcion=$1; shift
        if (( ! opciones )); then args+=("$opcion"); continue; fi
        case $opcion in
            --literal|--ignorar-mayusculas)
                [[ -z $MODO && $# -gt 0 ]] || { ui_error 'Falta frase o hay más de un modo.'; return 2; }
                MODO=frase; FRASE=$1; shift
                [[ $opcion == --literal ]] || INSENSIBLE=1 ;;
            --unir|--hash|--comprimidos|--extraer-duplicados)
                [[ -z $MODO ]] || { ui_error 'Seleccioná un único modo.'; return 2; }
                MODO=${opcion#--} ;;
            -r|--recursivo) RECURSIVO=1 ;;
            -i) INSENSIBLE=1 ;;
            --por-hash|--por-nombre-o-hash)
                [[ $UNION_CRITERIO == nombre ]] || { ui_error 'Seleccioná un único criterio de unión.'; return 2; }
                UNION_CRITERIO=${opcion#--por-} ;;
            --conflicto-renombrar) UNION_CONFLICTO=renombrar ;;
            --copiar|--mover)
                (( ! accion_definida )) || { ui_error 'Seleccioná copiar o mover, no ambos.'; return 2; }
                accion_definida=1; COPIAR=1
                [[ $opcion == --copiar ]] || COPIAR=0 ;;
            --archivos) TIPO_EXTRAIDO=archivos ;;
            --mover-comprimido|--mover-carpeta|--mover-archivos)
                (( DUP_COMPRIMIDO == -1 )) || { ui_error 'Seleccioná un único tipo de duplicado.'; return 2; }
                DUP_COMPRIMIDO=1
                case $opcion in
                    --mover-carpeta) DUP_COMPRIMIDO=0; accion_extraida=carpetas ;;
                    --mover-archivos) DUP_COMPRIMIDO=0; accion_extraida=archivos; TIPO_EXTRAIDO=archivos ;;
                esac ;;
            --dry-run) SIMULAR=1 ;;
            -y|--yes) CONFIRMADO=1 ;;
            --) opciones=0 ;;
            -*) ui_error "Opción desconocida: $opcion"; return 2 ;;
            *) args+=("$opcion") ;;
        esac
    done
    if [[ $MODO != comprimidos ]] && { (( DUP_COMPRIMIDO != -1 )) || [[ $TIPO_EXTRAIDO == archivos ]]; }; then
        ui_error 'La elección de extraídos/comprimidos solo se admite en --comprimidos.'; return 2
    fi
    if [[ $MODO != unir && ( $UNION_CRITERIO != nombre || $UNION_CONFLICTO != separar ) ]]; then
        ui_error 'El criterio de unión solo se admite en --unir.'; return 2
    fi
    if [[ $UNION_CONFLICTO == renombrar && $UNION_CRITERIO != hash ]]; then
        ui_error '--conflicto-renombrar requiere --por-hash.'; return 2
    fi
    case $MODO in
        comprimidos)
            (( ${#args[@]} <= 1 && ! accion_definida && ! INSENSIBLE && DUP_COMPRIMIDO >= 0 )) ||
                { ui_error 'Uso: --comprimidos [DIRECTORIO] [--archivos] --mover-comprimido|--mover-carpeta|--mover-archivos'; return 2; }
            if [[ -n $accion_extraida && $accion_extraida != "$TIPO_EXTRAIDO" ]]; then
                ui_error 'No se pueden combinar --archivos y --mover-carpeta.'; return 2
            fi
            DIRECTORIO=${args[0]:-.} ;;
        frase|hash)
            (( ${#args[@]} <= 1 )) || { ui_error 'Se admite un directorio.'; return 2; }
            DIRECTORIO=${args[0]:-.}
            [[ $MODO == frase || ( $accion_definida == 0 && $INSENSIBLE == 0 ) ]] ||
                { ui_error 'El hash no admite opciones de frase ni -i.'; return 2; } ;;
        extraer-duplicados)
            (( ${#args[@]} == 2 && ! accion_definida && ! INSENSIBLE )) ||
                { ui_error 'Uso: --extraer-duplicados ORIGEN DESTINO [-r]'; return 2; }
            ORIGEN=${args[0]}; DESTINO=${args[1]} ;;
        unir)
            (( ${#args[@]} == 2 && ! accion_definida )) ||
                { ui_error 'Uso: --unir ORIGEN DESTINO [-i] [--por-hash|--por-nombre-o-hash]'; return 2; }
            ORIGEN=${args[0]}; DESTINO=${args[1]} ;;
        *) ui_error 'Seleccioná un modo (ver --help).'; return 2 ;;
    esac
    ejecutar_modo
}

main() {
    local dep estado
    if [[ ${1:-} == --help || ${1:-} == -h ]]; then ui_ayuda; return 0; fi
    if [[ ${1:-} == --version ]]; then printf '%s\n' "$VERSION"; return 0; fi
    for dep in find sort realpath mktemp rm stat sha256sum cmp mkdir cp mv; do requerir_comando "$dep" || return 127; done
    case ${1:-} in
        --ssh)
            [[ $# == 2 ]] || { ui_error 'Uso: --ssh ALIAS|USUARIO@IP'; return 2; }
            if ssh_sesion "$2"; then return 0; else estado=$?; fi
            if (( estado == VOLVER_EQUIPO )); then ui_inicio; else return "$estado"; fi
            return $? ;;
        --sesion-remota)
            [[ $# == 1 && -t 0 ]] || return 2
            SESION_REMOTA=1
            DIRECTORIO=$(pwd -P) || return 1
            ui_directorio || return "$VOLVER_EQUIPO"
            ui_menu; return $? ;;
    esac
    if (( $# )); then cli "$@"; else
        [[ -t 0 ]] || { ui_error 'Usá --help o ejecutá desde una terminal.'; return 2; }
        ui_inicio
    fi
}

main "$@"

# Catálogo local: datos TSV, nunca se ejecutan como código.
STATE_DIR="$HOME/.eem/config"
STATE_FILE="$STATE_DIR/catalog-v1.tsv"
IDS=()
SAVED_TYPES=()
SAVED_IDS=()
SAVED_NAMES=()

catalog_add() {
    local type="$1" id="$2" name="$3" i
    [[ -n "$id" && "$id" != *[[:cntrl:]]* && -n "$name" && "$name" != *[[:cntrl:]]* ]] || return 0
    for i in "${!IDS[@]}"; do
        [[ "${TYPES[i]}" != "$type" || "${IDS[i]}" != "$id" ]] || return 0
    done
    TYPES+=("$type"); IDS+=("$id"); NAMES+=("$name")
}

catalog_detect() {
    local index name rest path target
    TYPES=(); IDS=(); NAMES=()
    if command -v pactl >/dev/null; then
        while read -r index name rest; do
            [[ -n "$name" && "$name" != *.monitor ]] || continue
            catalog_add ears "$name" "$name"
        done < <(LC_ALL=C pactl list short sources 2>/dev/null)
        while read -r index name rest; do
            [[ -n "$name" ]] || continue
            catalog_add mouth "$name" "$name"
        done < <(LC_ALL=C pactl list short sinks 2>/dev/null)
    fi
    if command -v v4l2-ctl >/dev/null; then
        local -A seen=()
        for path in /dev/v4l/by-id/* /dev/v4l/by-path/* /dev/video*; do
            [[ -c "$path" ]] || continue
            target=$(readlink -f -- "$path") || continue
            [[ ! -v 'seen[$target]' ]] || continue
            LC_ALL=C v4l2-ctl -d "$path" --list-formats 2>/dev/null |
                grep -E '^[[:space:]]*\[[0-9]+\]:' >/dev/null || continue
            seen["$target"]=1
            name=$(cat "/sys/class/video4linux/${target##*/}/name" 2>/dev/null) || name="${path##*/}"
            catalog_add eyes "$path" "$name"
        done
    fi
}

state_load() {
    local kind a b c extra header=0
    [[ -e "$STATE_FILE" ]] || return 0
    [[ -f "$STATE_FILE" && ! -L "$STATE_FILE" ]] || return 1
    while IFS=$'\t' read -r kind a b c extra; do
        [[ -z "$extra" ]] || return 1
        case "$kind" in
            version) [[ "$a" == 1 && "$header" == 0 ]] || return 1; header=1;;
            server) case "$a" in activo|inactivo|ausente) SERVER="$a";; *) return 1;; esac;;
            client) case "$a" in activo|inactivo|ausente) CLIENT="$a";; *) return 1;; esac;;
            profile) case "$a" in interactivo|monitoreo) PROFILE="$a";; *) return 1;; esac;;
            device)
                case "$a" in eyes|ears|mouth) ;; *) return 1;; esac
                [[ -n "$b" && -n "$c" && "$b" != *[[:cntrl:]]* && "$c" != *[[:cntrl:]]* ]] || return 1
                SAVED_TYPES+=("$a"); SAVED_IDS+=("$b"); SAVED_NAMES+=("$c");;
            *) return 1;;
        esac
    done < "$STATE_FILE"
    [[ "$header" == 1 ]]
}

state_save() {
    local tmp i
    umask 077
    [[ ! -L "$HOME/.eem" && ! -L "$STATE_DIR" && ! -L "$STATE_FILE" ]] || return 1
    mkdir -p -- "$STATE_DIR" || return 1
    tmp=$(mktemp "$STATE_DIR/.catalog.XXXXXX") || return 1
    if ! {
        printf 'version\t1\nserver\t%s\nclient\t%s\nprofile\t%s\n' "$SERVER" "$CLIENT" "$PROFILE"
        for i in "${!SAVED_IDS[@]}"; do
            printf 'device\t%s\t%s\t%s\n' "${SAVED_TYPES[i]}" "${SAVED_IDS[i]}" "${SAVED_NAMES[i]}"
        done
    } > "$tmp"; then rm -f -- "$tmp"; return 1; fi
    mv -f -- "$tmp" "$STATE_FILE" || { rm -f -- "$tmp"; return 1; }
}

catalog_select_saved() {
    local i j
    DEVICES=()
    for i in "${!SAVED_IDS[@]}"; do
        for j in "${!IDS[@]}"; do
            if [[ "${SAVED_TYPES[i]}" == "${TYPES[j]}" && "${SAVED_IDS[i]}" == "${IDS[j]}" ]]; then
                DEVICES+=("$j"); break
            fi
        done
    done
}

catalog_store_selection() {
    local i
    SAVED_TYPES=(); SAVED_IDS=(); SAVED_NAMES=()
    for i in "${DEVICES[@]}"; do
        SAVED_TYPES+=("${TYPES[i]}"); SAVED_IDS+=("${IDS[i]}"); SAVED_NAMES+=("${NAMES[i]}")
    done
}

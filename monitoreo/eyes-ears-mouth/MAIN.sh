#!/usr/bin/env bash
set -euo pipefail
VERSION=0.0.3
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../.lib/colores.sh
source "$SCRIPT_DIR/../../.lib/colores.sh"
SERVER=ausente
CLIENT=ausente
PROFILE=interactivo
DEVICES=()
TYPES=()
NAMES=()
# shellcheck source=.lib/catalog.sh
source "$SCRIPT_DIR/.lib/catalog.sh"
save_or_exit() {
    if ! state_save; then printf 'No se pudo guardar el catálogo.\n' >&2; exit 1; fi
}
ui() { printf '%b\n' "$1"; }
screen_clear() {
    if [[ -t 1 && -n "${TERM:-}" && "${TERM}" != dumb ]]; then clear || :; fi
}
pause_screen() { read -r -p '✳️ (continuar) ' _ || :; }
prompt_read() { read -r -p "   🗿${USER:-usuario}⭕ " "$1"; }
help_show() { screen_clear; cat "$SCRIPT_DIR/help.md"; pause_screen; }
select_devices() {
    local mode="$1" input n i all=1 color icon title
    local -a choices=() selected=() kinds=() tokens=()
    if [[ "$mode" == config ]]; then choices=("${!IDS[@]}"); else choices=("${DEVICES[@]}"); fi
    if ((${#choices[@]} == 0)); then ui "${YELLOW}Sin dispositivos configurados.${NC}"; pause_screen; return 1; fi
    for i in "${choices[@]}"; do
        if [[ " ${kinds[*]} " == *" ${TYPES[i]} "* ]]; then all=0; fi
        kinds+=("${TYPES[i]}")
    done
    [[ "$mode" == config ]] && all=1
    while true; do
        screen_clear
        title=FASTSPY
        [[ "$mode" != config ]] || title=CONFIGURACIÓN
        ui "${CYAN}╭━━━━━━━━ EEM / $title ━━━━━━━━╮${NC}"
        for i in "${!choices[@]}"; do
            case "${TYPES[choices[i]]}" in
                eyes) color="$GREEN"; icon='📷';;
                ears) color="$CYAN"; icon='🎙';;
                mouth) color="$WHITE"; icon='🔊';;
            esac
            printf '%b[%d]%b %b%s %s%b\n' "$YELLOW" "$((i+1))" "$NC" "$color" "$icon" "${NAMES[choices[i]]}" "$NC"
            printf '    %s\n' "${IDS[choices[i]]}"
        done
        if ((all)); then ui "${YELLOW}[$((${#choices[@]}+1))]${GREEN} Todos${NC}"; fi
        printf '*) Volver\n?) Ayuda\n0) Salir\n'
        ui "${YELLOW}[TIP]${NC} Puede seleccionar más de uno, separados por espacios."
        prompt_read input || return 1
        case "$input" in 0|\*) return 1;; \?) help_show; continue;; esac
        read -r -a tokens <<< "$input"
        selected=(); kinds=(); local valid=1
        if ((all && ${#tokens[@]} == 1)) && [[ "${tokens[0]}" == "$((${#choices[@]}+1))" ]]; then selected=("${choices[@]}")
        else
            for n in "${tokens[@]}"; do
                if [[ ! "$n" =~ ^[1-9][0-9]{0,5}$ ]] || ((n > ${#choices[@]})); then valid=0; break; fi
                i=${choices[n-1]}
                if [[ " ${selected[*]} " == *" $i "* ]] || { [[ "$mode" == session ]] && [[ " ${kinds[*]} " == *" ${TYPES[i]} "* ]]; }; then valid=0; break; fi
                selected+=("$i"); kinds+=("${TYPES[i]}")
            done
        fi
        if ((valid && ${#selected[@]})); then
            if [[ "$mode" == config ]]; then DEVICES=("${selected[@]}"); else
                for i in "${selected[@]}"; do printf 'Selección (sin captura): %s\n' "${NAMES[i]}"; done
                pause_screen
            fi
            return 0
        fi
        ui "${RED}Selección inválida.${NC}"; pause_screen
    done
}
configure_server() {
    local option profile
    screen_clear
    ui "${CYAN}╭━━━━━━━━ EEM / SERVIDOR ━━━━━━━━╮${NC}"
    printf '1) Interactivo\n2) Monitoreo autorizado (simulado)\n3) Inactivo\n*) Volver\n'
    prompt_read option || return 0
    case "$option" in
        1) profile=interactivo;;
        2) profile=monitoreo;;
        3)
            if [[ "$SERVER" == ausente ]]; then
                ui "${YELLOW}Primero debe configurar el servidor.${NC}"
                pause_screen
            else
                SERVER=inactivo
            fi
            return 0;;
        *) return 0;;
    esac
    catalog_detect
    catalog_select_saved
    if select_devices config; then
        catalog_store_selection
        PROFILE="$profile"; SERVER=activo
    fi
}
show_menu() {
    local eyes=0 ears=0 mouth=0 i
    for i in "${!SAVED_TYPES[@]}"; do case "${SAVED_TYPES[i]}" in eyes) eyes=$((eyes+1));; ears) ears=$((ears+1));; mouth) mouth=$((mouth+1));; esac; done
    ui "${CYAN}╭━━━━━━━━ EYES · EARS · MOUTH ━━━━━━━━╮${NC}"
    ui "${YELLOW} v$VERSION | Catálogo local | sin captura${NC}"
    printf '%-12s %-10s %-10s %s\n' Host Servidor Cliente '📷 🎙 🔊'
    printf '%-12s %-10s %-10s %d  %d  %d\n' "$(hostname)" "$SERVER" "$CLIENT" "$eyes" "$ears" "$mouth"
    printf 'Perfil: %s | disponibles: %s/%s\n' "$PROFILE" "${#DEVICES[@]}" "${#SAVED_IDS[@]}"
    ui "${GREEN}1) Instalar/Modificar servidor\n2) Instalar/Modificar cliente${NC}"
    ui "${CYAN}3) Activar/Inactivar servidor\n4) Activar/Inactivar cliente\n5) Fastspy (simular selección)${NC}"
    ui "${RED}6) Desinstalar rol (simulado)${NC}"
    printf '?) Ayuda\n0) Salir\n'
}
main() {
    local option role before after
    if ! state_load; then printf 'Catálogo inválido; no se modificó.\n' >&2; return 1; fi
    catalog_detect
    catalog_select_saved
    while true; do
        before=$(declare -p SERVER CLIENT PROFILE SAVED_TYPES SAVED_IDS SAVED_NAMES)
        screen_clear
        show_menu
        ui "${CYAN}    ╼─┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈─╾${NC}"
        prompt_read option || return 0
        case "$option" in
            1) configure_server;; 2) CLIENT=activo;;
            3) case "$SERVER" in activo) SERVER=inactivo;; inactivo) SERVER=activo; [[ "$PROFILE" != inactivo ]] || PROFILE=interactivo;; esac;;
            4) case "$CLIENT" in activo) CLIENT=inactivo;; inactivo) CLIENT=activo;; esac;;
            5) if [[ "$SERVER" == activo && "$CLIENT" == activo ]]; then catalog_detect; catalog_select_saved; select_devices session || :; else ui "${YELLOW}Se requieren ambos roles activos para probar la selección local.${NC}"; pause_screen; fi;;
            6) screen_clear; printf '1) Servidor\n2) Cliente\n*) Volver\n'; prompt_read role || return 0; case "$role" in 1) SERVER=ausente; PROFILE=interactivo; DEVICES=(); SAVED_TYPES=(); SAVED_IDS=(); SAVED_NAMES=();; 2) CLIENT=ausente;; esac;;
            \?) help_show;; 0|\*) return 0;; *) ui "${RED}Opción inválida.${NC}"; pause_screen;;
        esac
        after=$(declare -p SERVER CLIENT PROFILE SAVED_TYPES SAVED_IDS SAVED_NAMES)
        if [[ "$before" != "$after" ]]; then save_or_exit; fi
    done
}
main "$@"

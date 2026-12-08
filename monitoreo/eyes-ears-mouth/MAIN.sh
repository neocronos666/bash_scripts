#!/usr/bin/env bash
set -euo pipefail
VERSION=0.0.2
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../.lib/colores.sh
source "$SCRIPT_DIR/../../.lib/colores.sh"
SERVER=ausente
CLIENT=ausente
PROFILE=interactivo
DEVICES=()
TYPES=(ears ears mouth eyes eyes mouth)
NAMES=('Mic interno' 'Mic USB' 'Audio interno' 'Cam interna' 'Cam USB' 'Audio HDMI')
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
    if [[ "$mode" == config ]]; then choices=(0 1 2 3 4 5); else choices=("${DEVICES[@]}"); fi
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
                if [[ ! "$n" =~ ^[1-6]$ ]] || ((n > ${#choices[@]})); then valid=0; break; fi
                i=${choices[n-1]}
                if [[ " ${selected[*]} " == *" $i "* ]] || { [[ "$mode" == session ]] && [[ " ${kinds[*]} " == *" ${TYPES[i]} "* ]]; }; then valid=0; break; fi
                selected+=("$i"); kinds+=("${TYPES[i]}")
            done
        fi
        if ((valid && ${#selected[@]})); then
            if [[ "$mode" == config ]]; then DEVICES=("${selected[@]}"); else printf 'Simulación: %s\n' "${selected[@]/#/dispositivo #}"; pause_screen; fi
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
    if select_devices config; then PROFILE="$profile"; SERVER=activo; fi
}
show_menu() {
    local eyes=0 ears=0 mouth=0 i
    for i in "${DEVICES[@]}"; do case "${TYPES[i]}" in eyes) eyes=$((eyes+1));; ears) ears=$((ears+1));; mouth) mouth=$((mouth+1));; esac; done
    ui "${CYAN}╭━━━━━━━━ EYES · EARS · MOUTH ━━━━━━━━╮${NC}"
    ui "${YELLOW} v$VERSION | DEMO en memoria | sin captura${NC}"
    printf '%-12s %-10s %-10s %s\n' Host Servidor Cliente '📷 🎙 🔊'
    printf '%-12s %-10s %-10s %d  %d  %d\n' demo "$SERVER" "$CLIENT" "$eyes" "$ears" "$mouth"
    printf 'Perfil: %s\n' "$PROFILE"
    ui "${GREEN}1) Instalar/Modificar servidor\n2) Instalar/Modificar cliente${NC}"
    ui "${CYAN}3) Activar/Inactivar servidor\n4) Activar/Inactivar cliente\n5) Fastspy (simular selección)${NC}"
    ui "${RED}6) Desinstalar rol (simulado)${NC}"
    printf '?) Ayuda\n0) Salir\n'
}
main() {
    local option role
    while true; do
        screen_clear
        show_menu
        ui "${CYAN}    ╼─┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈┈─╾${NC}"
        prompt_read option || return 0
        case "$option" in
            1) configure_server;; 2) CLIENT=activo;;
            3) case "$SERVER" in activo) SERVER=inactivo;; inactivo) SERVER=activo; [[ "$PROFILE" != inactivo ]] || PROFILE=interactivo;; esac;;
            4) case "$CLIENT" in activo) CLIENT=inactivo;; inactivo) CLIENT=activo;; esac;;
            5) if [[ "$SERVER" == activo && "$CLIENT" == activo ]]; then select_devices session || :; else ui "${YELLOW}Se requieren ambos roles activos en la demo.${NC}"; pause_screen; fi;;
            6) screen_clear; printf '1) Servidor\n2) Cliente\n*) Volver\n'; prompt_read role || return 0; case "$role" in 1) SERVER=ausente; PROFILE=interactivo; DEVICES=();; 2) CLIENT=ausente;; esac;;
            \?) help_show;; 0|\*) return 0;; *) ui "${RED}Opción inválida.${NC}"; pause_screen;;
        esac
    done
}
main "$@"

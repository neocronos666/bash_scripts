#!/usr/bin/env bash
set -euo pipefail
VERSION=0.0.1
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
help_show() { cat "$SCRIPT_DIR/help.md"; }
select_devices() {
    local mode="$1" input n i all=1
    local -a choices=() selected=() kinds=() tokens=()
    if [[ "$mode" == config ]]; then choices=(0 1 2 3 4 5); else choices=("${DEVICES[@]}"); fi
    if ((${#choices[@]} == 0)); then ui "${YELLOW}Sin dispositivos configurados.${NC}"; return 1; fi
    for i in "${choices[@]}"; do
        if [[ " ${kinds[*]} " == *" ${TYPES[i]} "* ]]; then all=0; fi
        kinds+=("${TYPES[i]}")
    done
    [[ "$mode" == config ]] && all=1
    while true; do
        printf '0) Salir\n*) Volver\n?) Ayuda\n'
        for i in "${!choices[@]}"; do printf '%d) %s [%s]\n' "$((i+1))" "${NAMES[choices[i]]}" "${TYPES[choices[i]]}"; done
        if ((all)); then printf '%d) Todos\n' "$((${#choices[@]}+1))"; fi
        read -r -p '> ' input || return 1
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
            if [[ "$mode" == config ]]; then DEVICES=("${selected[@]}"); else printf 'Simulación: %s\n' "${selected[@]/#/dispositivo #}"; fi
            return 0
        fi
        ui "${RED}Selección inválida.${NC}"
    done
}
configure_server() {
    local option profile
    printf '1) Interactivo\n2) Monitoreo autorizado (simulado)\n3) Inactivo\n*) Volver\n'
    read -r -p '> ' option || return 0
    case "$option" in 1) profile=interactivo;; 2) profile=monitoreo;; 3) profile=inactivo;; *) return 0;; esac
    if select_devices config; then PROFILE="$profile"; SERVER=activo; [[ "$profile" != inactivo ]] || SERVER=inactivo; fi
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
        show_menu
        read -r -p 'EEM > ' option || return 0
        case "$option" in
            1) configure_server;; 2) CLIENT=activo;;
            3) case "$SERVER" in activo) SERVER=inactivo;; inactivo) SERVER=activo; [[ "$PROFILE" != inactivo ]] || PROFILE=interactivo;; esac;;
            4) case "$CLIENT" in activo) CLIENT=inactivo;; inactivo) CLIENT=activo;; esac;;
            5) if [[ "$SERVER" == activo && "$CLIENT" == activo ]]; then select_devices session || :; else ui "${YELLOW}Se requieren ambos roles activos en la demo.${NC}"; fi;;
            6) printf '1) Servidor\n2) Cliente\n*) Volver\n'; read -r -p '> ' role || return 0; case "$role" in 1) SERVER=ausente; PROFILE=interactivo; DEVICES=();; 2) CLIENT=ausente;; esac;;
            \?) help_show;; 0|\*) return 0;; *) ui "${RED}Opción inválida.${NC}";;
        esac
    done
}
main "$@"

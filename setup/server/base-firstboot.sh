#!/usr/bin/env bash
# bash_scripts / Debian first-boot configuration
set -euo pipefail

BASE=/usr/local/lib/bash_scripts
STATE=/var/lib/bash_scripts
SCRIPT=/usr/local/sbin/base-firstboot

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || fail 'Ejecutar con sudo/root.'

install_files() {
  install -d -m 755 "$BASE" "$STATE"
  install -m 755 -- "$(readlink -f -- "$0")" "$SCRIPT"

  cat > "$BASE/shell.sh" <<'SHELL_CODE'
# bash_scripts / global interactive shell (Debian)
[[ $- == *i* ]] || return 0
[[ -n ${BASH_VERSION:-} ]] || return 0
[[ ${BS_GLOBAL_SHELL_LOADED:-} == 1 ]] && return 0
BS_GLOBAL_SHELL_LOADED=1

_bs_color() {
  case ${BS_HOST_COLOR:-2} in
    1) BS_COLOR=34;; 2) BS_COLOR=36;; 3) BS_COLOR=35;; 4) BS_COLOR=33;; 5) BS_COLOR=32;; *) BS_COLOR=36;;
  esac
}
_bs_shorten_ip() {
  case "$1" in
    192.168.0.*) REPLY="⊛${1#192.168.0.}";;
    192.168.*) REPLY="⊛${1#192.168.}";;
    '') REPLY='local';;
    *) REPLY=$1;;
  esac
}
_bs_prompt() {
  local status=$? src='local' dst='local' uc mark mc
  _bs_color
  if (( EUID == 0 )); then uc=31; mark='#'; mc=31; else uc=32; mark='❯'; mc=32; fi
  (( status != 0 && EUID != 0 )) && mc=31
  if [[ -n ${SSH_CONNECTION:-} ]]; then read -r src _ dst _ <<< "$SSH_CONNECTION"; fi
  _bs_shorten_ip "$src"; src=$REPLY
  _bs_shorten_ip "$dst"; dst=$REPLY
  PS1="\[\e[${uc}m\]\\u\[\e[0m\]@\[\e[${BS_COLOR}m\]\\h\[\e[0m\] [\[\e[${uc}m\]${src}\[\e[0m\] ↗ \[\e[${BS_COLOR}m\]${dst}\[\e[0m\]] \[\e[90m\]────────\[\e[0m\] \\w\n\[\e[${mc}m\]${mark}\[\e[0m\] "
}
if [[ ${PROMPT_COMMAND-} != *_bs_prompt* ]]; then
  if declare -p PROMPT_COMMAND 2>/dev/null | grep -q '^declare -a'; then
    PROMPT_COMMAND=(_bs_prompt "${PROMPT_COMMAND[@]}")
  elif [[ -n ${PROMPT_COMMAND:-} ]]; then
    PROMPT_COMMAND="_bs_prompt; $PROMPT_COMMAND"
  else
    PROMPT_COMMAND=_bs_prompt
  fi
fi
if [[ ${BS_WELCOME_SHOWN:-0} != 1 ]]; then
  BS_WELCOME_SHOWN=1
  _bs_color
  [[ -r /etc/os-release ]] && { . /etc/os-release; }
  printf '\n\033[%sm  ◆ BASH SCRIPTS / %s\033[0m\n' "$BS_COLOR" "$(hostname)"
  printf '  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
  printf '  SO: %s  |  Kernel: %s\n' "${PRETTY_NAME:-Linux}" "$(uname -r)"
  printf '  Usuario: %s  |  RAM: ' "${USER:-$(id -un)}"
  free -h | awk '/^Mem:/ {printf "%s usados / %s total\n",$3,$2}'
  printf '  Disco raíz: '; df -hP / | awk 'NR==2 {printf "%s usados / %s total\n",$3,$2}'
  printf '  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n'
fi
SHELL_CODE

  cat > /etc/profile.d/99-base-firstboot.sh <<'FIRST_LOGIN'
# Ejecutar solo al iniciar sesión interactiva, nunca durante el boot.
case "$-" in *i*) ;; *) return 0;; esac
[ -e /var/lib/bash_scripts/configured ] && return 0
[ -t 0 ] || return 0
if [ "$(id -u)" -eq 0 ]; then
  /usr/local/sbin/base-firstboot --configure
else
  printf '\n  ◆ Plantilla pendiente de configurar.\n'
  printf '    Ejecutá: sudo /usr/local/sbin/base-firstboot --configure\n\n'
fi
FIRST_LOGIN
  chmod 644 /etc/profile.d/99-base-firstboot.sh
  local global=/etc/bash.bashrc
  touch "$global"
  if ! grep -Fqx '# >>> bash_scripts global-shell >>>' "$global"; then
    cp -a "$global" "${global}.bak.$(date +%Y%m%d-%H%M%S)"
    cat >> "$global" <<'BASHRC'

# >>> bash_scripts global-shell >>>
if [ -r /etc/bash_scripts/host.conf ] && [ -r /usr/local/lib/bash_scripts/shell.sh ]; then
  . /etc/bash_scripts/host.conf
  . /usr/local/lib/bash_scripts/shell.sh
fi
# <<< bash_scripts global-shell <<<
BASHRC
  fi
  install -d -m 755 /etc/bash_scripts
  if [[ ! -e /etc/bash_scripts/host.conf ]]; then
    printf 'BS_HOST_COLOR=2\n' > /etc/bash_scripts/host.conf
  fi
  chmod 644 /etc/bash_scripts/host.conf
  # During maintenance keep the reminder disabled until template sealing.
  touch "$STATE/configured"
  printf 'Instalado. Antes de convertir en plantilla: base-firstboot --seal\n'
}

configure() {
  [[ -t 0 && -t 1 ]] || fail 'Requiere consola interactiva.'
  printf '\n  ◆ BASH SCRIPTS / FIRST BOOT\n  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
  local name color old current
  current=$(hostname)
  while :; do
    read -r -p "  Nombre de máquina [$current]: " name
    name=${name:-$current}
    if [[ $name =~ ^[a-z][a-z0-9-]{0,62}$ && $name != *- ]]; then break; fi
    printf '  Nombre inválido (usar minúsculas, números y guiones).\n'
  done
  printf '\n  1 Azul     Windows / DOS\n  2 Cian     Linux\n  3 Magenta  Proxmox\n  4 Amarillo Servidor de aplicaciones\n  5 Verde    Laboratorio / Pentesting\n\n'
  while :; do
    read -r -p '  Perfil [1-5]: ' color
    [[ $color =~ ^[1-5]$ ]] && break
  done
  printf '\n  Nombre: %s | Perfil: %s\n' "$name" "$color"
  read -r -p '  ¿Aplicar cambios? [s/N]: ' answer
  [[ $answer == [sS] || $answer == [sS][iI] ]] || { printf '  Cancelado.\n'; return 0; }
  hostnamectl set-hostname "$name"
  old=$(date +%Y%m%d-%H%M%S)
  cp -a /etc/hosts "/etc/hosts.bak.$old"
  local tmp
  tmp=$(mktemp)
  awk -v host="$name" 'BEGIN {found=0} $1=="127.0.1.1" {$0="127.0.1.1 " host;found=1} {print} END {if (!found) print "127.0.1.1 " host}' /etc/hosts > "$tmp"
  cat "$tmp" > /etc/hosts
  rm -f "$tmp"
  printf 'BS_HOST_COLOR=%s\n' "$color" > /etc/bash_scripts/host.conf
  touch "$STATE/configured"
  printf '  ✓ Configuración aplicada. Cerrá e iniciá sesión para ver el prompt.\n'
}

seal() {
  [[ -f "$BASE/shell.sh" ]] || fail 'Instalá primero el asistente.'
  rm -f "$STATE/configured"
  printf 'Plantilla preparada: el próximo login interactivo ofrecerá la configuración.\n'
}

case "${1:-}" in
  --install) install_files;;
  --configure) configure;;
  --seal) seal;;
  *) printf 'Uso: %s --install | --configure | --seal\n' "$0"; exit 2;;
esac

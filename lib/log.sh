# shellcheck shell=bash
# Log no stderr, para o stdout ficar livre para dados.
# Cor quando o stderr é terminal; NO_COLOR desliga, FORCE_COLOR liga (CI), NO_COLOR vence.
# Debug só com SHKIT_DEBUG=1.

[[ -n "${__SHKIT_LOG_LOADED:-}" ]] && return 0
__SHKIT_LOG_LOADED=1

if [[ -z "${NO_COLOR:-}" ]] && { [[ -n "${FORCE_COLOR:-}" && "${FORCE_COLOR:-}" != 0 ]] || [[ -t 2 ]]; }; then
  __SHKIT_C_RESET=$'\033[0m'
  __SHKIT_C_DIM=$'\033[2m'
  __SHKIT_C_BLUE=$'\033[34m'
  __SHKIT_C_GREEN=$'\033[32m'
  __SHKIT_C_YELLOW=$'\033[33m'
  __SHKIT_C_RED=$'\033[31m'
else
  __SHKIT_C_RESET=''
  __SHKIT_C_DIM=''
  __SHKIT_C_BLUE=''
  __SHKIT_C_GREEN=''
  __SHKIT_C_YELLOW=''
  __SHKIT_C_RED=''
fi

log::_print() {
  local color="$1" label="$2"
  shift 2
  printf '%s[%s]%s %s\n' "$color" "$label" "$__SHKIT_C_RESET" "$*" >&2
}

log::debug() {
  [[ "${SHKIT_DEBUG:-0}" == 1 ]] || return 0
  log::_print "$__SHKIT_C_DIM" debug "$@"
}

log::info()    { log::_print "$__SHKIT_C_BLUE" info "$@"; }
log::success() { log::_print "$__SHKIT_C_GREEN" ok "$@"; }
log::warn()    { log::_print "$__SHKIT_C_YELLOW" aviso "$@"; }
log::error()   { log::_print "$__SHKIT_C_RED" erro "$@"; }

# Única função do shkit que encerra o script: use para erro sem recuperação.
log::die() {
  log::error "$@"
  exit 1
}

# shellcheck shell=bash
# Checagem de dependências: binários no PATH e variáveis de ambiente.

[[ -n "${__SHKIT_REQUIRE_LOADED:-}" ]] && return 0
__SHKIT_REQUIRE_LOADED=1

# shellcheck source=lib/log.sh
source "$(dirname "${BASH_SOURCE[0]}")/log.sh"

# Retorna 0 se o comando existe. Não imprime nada.
require::has() {
  command -v "$1" >/dev/null 2>&1
}

# Confere todos os comandos e lista os que faltam antes de falhar.
# Uso: require::cmd jq curl git || exit 1
require::cmd() {
  local cmd missing=()
  for cmd in "$@"; do
    require::has "$cmd" || missing+=("$cmd")
  done
  [[ ${#missing[@]} -eq 0 ]] && return 0
  log::error "comando não encontrado: ${missing[*]}"
  return 1
}

# Confere se as variáveis estão definidas e não vazias.
# Uso: require::env AWS_PROFILE AWS_REGION || exit 1
require::env() {
  local name missing=()
  for name in "$@"; do
    [[ -n "${!name:-}" ]] || missing+=("$name")
  done
  [[ ${#missing[@]} -eq 0 ]] && return 0
  log::error "variável não definida: ${missing[*]}"
  return 1
}

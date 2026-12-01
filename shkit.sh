# shellcheck shell=bash
# Loader do repo, para desenvolvimento e testes: carrega os módulos de lib/ arquivo por arquivo.
# Scripts usam o bundle instalado, pelo cabeçalho do README: ~/.local/lib/shkit/<major>/shkit.sh

[[ -n "${__SHKIT_LOADED:-}" ]] && return 0
__SHKIT_LOADED=1

SHKIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHKIT_VERSION=""
read -r SHKIT_VERSION <"$SHKIT_DIR/VERSION" || true

# shellcheck source=src/core.sh
source "$SHKIT_DIR/src/core.sh"

shkit::use() {
  local mod
  for mod in "$@"; do
    if [[ ! -f "$SHKIT_DIR/lib/$mod.sh" ]]; then
      printf 'shkit: módulo não encontrado: %s\n' "$mod" >&2
      return 1
    fi
    # shellcheck source=/dev/null
    source "$SHKIT_DIR/lib/$mod.sh" || return 1
  done
}

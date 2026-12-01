# shellcheck shell=bash
# Núcleo comum ao loader do repo (shkit.sh) e ao bundle instalado.
# Quem carrega este arquivo já definiu SHKIT_VERSION.

__SHKIT_VERSION_RE='^[0-9]+\.[0-9]+\.[0-9]+$'

shkit::version() {
  printf '%s\n' "$SHKIT_VERSION"
}

# Retorna 0 se a versão $1 >= $2, 1 se menor e 2 se alguma não for X.Y.Z.
shkit::_version_ge() {
  local a1 a2 a3 b1 b2 b3
  [[ "${1:-}" =~ $__SHKIT_VERSION_RE && "${2:-}" =~ $__SHKIT_VERSION_RE ]] || return 2
  IFS=. read -r a1 a2 a3 <<<"$1"
  IFS=. read -r b1 b2 b3 <<<"$2"
  # 10# evita que "08" seja lido como octal.
  if ((10#$a1 != 10#$b1)); then
    ((10#$a1 > 10#$b1)) && return 0
    return 1
  fi
  if ((10#$a2 != 10#$b2)); then
    ((10#$a2 > 10#$b2)) && return 0
    return 1
  fi
  ((10#$a3 >= 10#$b3)) && return 0
  return 1
}

# Uso: shkit::require_version 0.2.0 || exit 1
shkit::require_version() {
  local min="${1:-}"
  if ! [[ "$min" =~ $__SHKIT_VERSION_RE ]]; then
    printf 'shkit: versão inválida: %s (use X.Y.Z)\n' "$min" >&2
    return 2
  fi
  if shkit::_version_ge "$SHKIT_VERSION" "$min"; then
    return 0
  fi
  printf 'shkit: versão %s carregada, o script exige %s ou maior\n' "$SHKIT_VERSION" "$min" >&2
  return 1
}

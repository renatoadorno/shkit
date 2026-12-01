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

# Uso: shkit::require_version 0.4.0 || exit 1
# Aceita a versão carregada se ela for da mesma major e maior ou igual: major nova quebra scripts.
shkit::require_version() {
  local min="${1:-}" loaded="${SHKIT_VERSION:-}"
  if ! [[ "$min" =~ $__SHKIT_VERSION_RE ]]; then
    printf 'shkit: versão inválida: %s (use X.Y.Z)\n' "$min" >&2
    return 2
  fi
  if [[ "$loaded" =~ $__SHKIT_VERSION_RE ]] && ((10#${loaded%%.*} == 10#${min%%.*})) &&
    shkit::_version_ge "$loaded" "$min"; then
    return 0
  fi
  printf 'shkit: o script exige a %s ou outra %s.x mais nova, e a versão carregada é a %s\n' \
    "$min" "${min%%.*}" "${loaded:-desconhecida}" >&2
  printf 'shkit: instale com: curl -fsSL %s/v%s/install.sh | bash -s -- %s\n' \
    "https://github.com/renatoadorno/shkit/releases/download" "$min" "$min" >&2
  return 1
}

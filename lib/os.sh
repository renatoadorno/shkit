# shellcheck shell=bash
# Detecção de sistema e arquitetura.

[[ -n "${__SHKIT_OS_LOADED:-}" ]] && return 0
__SHKIT_OS_LOADED=1

# Imprime macos, linux ou unknown.
os::name() {
  case "$(uname -s)" in
    Darwin) printf 'macos\n' ;;
    Linux) printf 'linux\n' ;;
    *) printf 'unknown\n' ;;
  esac
}

os::is_macos() { [[ "$(uname -s)" == Darwin ]]; }
os::is_linux() { [[ "$(uname -s)" == Linux ]]; }

# Imprime arm64 ou x86_64 (aarch64 e amd64 viram os nomes acima).
os::arch() {
  local arch
  arch="$(uname -m)"
  case "$arch" in
    aarch64 | arm64) printf 'arm64\n' ;;
    x86_64 | amd64) printf 'x86_64\n' ;;
    *) printf '%s\n' "$arch" ;;
  esac
}

# Abre URL ou arquivo no app padrão (macOS, Linux e WSL). Retorna 1 se não houver como abrir.
# xdg-open vem antes de open: no Debian, "open" é o openvt.
os::open() {
  local target="${1:-}"
  [[ -n "$target" ]] || return 1
  if command -v wslview >/dev/null 2>&1; then
    wslview "$target" >/dev/null 2>&1
  elif command -v explorer.exe >/dev/null 2>&1; then
    # explorer.exe retorna 1 mesmo quando abre.
    explorer.exe "$target" >/dev/null 2>&1 || true
  elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$target" >/dev/null 2>&1
  elif command -v open >/dev/null 2>&1; then
    open "$target" >/dev/null 2>&1
  else
    return 1
  fi
}

# Imprime o ID do /etc/os-release (ubuntu, debian...), macos no Mac ou unknown.
os::distro() {
  local file="${SHKIT_OS_RELEASE:-/etc/os-release}" id
  if os::is_macos; then
    printf 'macos\n'
    return 0
  fi
  if [[ ! -r "$file" ]]; then
    printf 'unknown\n'
    return 0
  fi
  id="$(sed -n 's/^ID=//p' "$file" | tr -d '"')"
  printf '%s\n' "${id:-unknown}"
}

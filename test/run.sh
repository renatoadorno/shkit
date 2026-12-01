#!/usr/bin/env bash
# Runner mínimo: carrega test/*_test.sh e roda cada função test_* num subshell.
# Uso: bash test/run.sh [trecho do nome]   |   /bin/bash test/run.sh (bash 3.2 do macOS)

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT

assert_eq() {
  [[ "$1" == "$2" ]] && return 0
  printf '    esperado: %q\n    obtido:   %q\n' "$2" "$1" >&2
  return 1
}

# Use no lugar de "! cmd": comando negado não dispara o set -e.
assert_fails() {
  if "$@"; then
    printf '    deveria falhar: %s\n' "$*" >&2
    return 1
  fi
}

assert_contains() {
  [[ "$1" == *"$2"* ]] && return 0
  printf '    esperado conter: %q\n    obtido: %q\n' "$2" "$1" >&2
  return 1
}

# shellcheck source=test/helpers.sh
source "$ROOT/test/helpers.sh"
for file in "$ROOT"/test/*_test.sh; do
  # shellcheck source=/dev/null
  source "$file"
done

passed=0
failed=0
for t in $(declare -F | sed -n 's/^declare -f \(test_.*\)$/\1/p'); do
  # bash test/run.sh install: só os testes com "install" no nome.
  [[ "$t" == *"${1:-}"* ]] || continue
  # Fora de um if: dentro da condição o bash ignora o set -e do subshell.
  ( set -e; "$t" )
  # shellcheck disable=SC2181
  if [[ $? -eq 0 ]]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FALHOU %s\n' "$t" >&2
  fi
done

printf 'bash %s: %d ok, %d falhas\n' "${BASH_VERSION%%(*}" "$passed" "$failed"
[[ $failed -eq 0 ]]

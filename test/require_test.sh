# shellcheck shell=bash

test_require_loads_log() {
  source "$ROOT/lib/require.sh"
  declare -F log::error >/dev/null
}

test_require_has() {
  source "$ROOT/lib/require.sh"
  require::has sh
  assert_fails require::has comando-que-nao-existe-123
}

test_require_cmd_all_present() {
  source "$ROOT/lib/require.sh"
  assert_eq "$(require::cmd sh ls 2>&1)" ""
}

test_require_cmd_lists_every_missing() {
  source "$ROOT/lib/require.sh"
  local err status=0
  err="$(require::cmd sh faltaA faltaB 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_eq "$err" "[erro] comando não encontrado: faltaA faltaB"
}

test_require_env() {
  source "$ROOT/lib/require.sh"
  local err status=0
  A=1 require::env A
  err="$(A=1 B='' require::env A B C 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_eq "$err" "[erro] variável não definida: B C"
}

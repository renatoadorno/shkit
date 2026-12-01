# shellcheck shell=bash

test_log_writes_to_stderr_only() {
  source "$ROOT/lib/log.sh"
  local out err
  out="$(log::info oi 2>/dev/null)"
  err="$(log::info oi 2>&1 >/dev/null)"
  assert_eq "$out" ""
  assert_eq "$err" "[info] oi"
}

test_log_levels_labels() {
  source "$ROOT/lib/log.sh"
  assert_eq "$(log::success a 2>&1)" "[ok] a"
  assert_eq "$(log::warn a 2>&1)" "[aviso] a"
  assert_eq "$(log::error a b 2>&1)" "[erro] a b"
}

test_log_debug_silent_by_default() {
  source "$ROOT/lib/log.sh"
  assert_eq "$(SHKIT_DEBUG='' log::debug x 2>&1)" ""
}

test_log_debug_enabled() {
  source "$ROOT/lib/log.sh"
  assert_eq "$(SHKIT_DEBUG=1 log::debug x 2>&1)" "[debug] x"
}

# Mesma regra de cor do ui: FORCE_COLOR liga fora de terminal (CI), NO_COLOR vence.
test_log_color_env() {
  local esc=$'\033' out
  # shellcheck disable=SC2016
  out="$(FORCE_COLOR=1 "$BASH" -c 'source "$1/lib/log.sh"; log::error x' _ "$ROOT" 2>&1)"
  assert_eq "$out" "${esc}[31m[erro]${esc}[0m x"
  # shellcheck disable=SC2016
  out="$(NO_COLOR=1 FORCE_COLOR=1 "$BASH" -c 'source "$1/lib/log.sh"; log::error x' _ "$ROOT" 2>&1)"
  assert_eq "$out" "[erro] x"
  # shellcheck disable=SC2016
  out="$(FORCE_COLOR=0 "$BASH" -c 'source "$1/lib/log.sh"; log::error x' _ "$ROOT" 2>&1)"
  assert_eq "$out" "[erro] x"
}

test_log_die_exits_1() {
  source "$ROOT/lib/log.sh"
  local err status=0
  # shellcheck disable=SC2317
  err="$( (log::die fatal; printf 'não deveria chegar') 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_eq "$err" "[erro] fatal"
}

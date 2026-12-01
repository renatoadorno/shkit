# shellcheck shell=bash

# Gera o bundle num arquivo temporário (apagado na saída do subshell do teste).
build_bundle() {
  BUNDLE="$(mktemp)"
  trap 'rm -f "$BUNDLE"' EXIT
  "$BASH" "$ROOT/scripts/build.sh" "$BUNDLE" 2>/dev/null
}

test_bundle_works_in_strict_mode() {
  build_bundle
  local out expected
  read -r expected <"$ROOT/VERSION"
  # shellcheck disable=SC2016
  out="$("$BASH" -c '
    set -euo pipefail
    source "$1"
    shkit::use log os require
    require::cmd sh
    FOO=1 require::env FOO
    shkit::require_version 0.0.1
    os::name >/dev/null
    log::info x 2>/dev/null
    shkit::version
  ' _ "$BUNDLE" 2>&1)"
  assert_eq "$out" "$expected"
}

test_bundle_use_unknown_fails() {
  build_bundle
  # shellcheck source=/dev/null
  source "$BUNDLE"
  local err status=0
  err="$(shkit::use nope 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_contains "$err" "módulo não encontrado: nope"
}

test_bundle_has_no_source_lines() {
  build_bundle
  assert_fails grep -qE '^[[:space:]]*(source|\.)[[:space:]]' "$BUNDLE"
}

test_bundle_loads_all_after_repo_module() {
  build_bundle
  source "$ROOT/lib/log.sh"
  # shellcheck source=/dev/null
  source "$BUNDLE"
  declare -F os::name require::cmd shkit::use >/dev/null
}

test_bundle_is_idempotent() {
  build_bundle
  local second
  second="$(mktemp)"
  "$BASH" "$ROOT/scripts/build.sh" "$second" 2>/dev/null
  local status=0
  cmp -s "$BUNDLE" "$second" || status=$?
  rm -f "$second"
  assert_eq "$status" 0
}

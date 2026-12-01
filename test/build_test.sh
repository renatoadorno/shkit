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

test_bundle_runs_wizard() {
  build_bundle
  local dir out
  dir="$(mktemp -d)"
  # shellcheck disable=SC2016
  out="$(cd "$dir" && "$BASH" -c '
    set -euo pipefail
    source "$1"
    shkit::use wizard
    e1() { wizard::stage "Uma"; wizard::ask K "K:"; wizard::save K; }
    wizard::run "Teste" e1; exit
  ' _ "$BUNDLE" <<<$'\nvalor\n' 2>&1)"
  local env_content
  env_content="$(cat "$dir/.env")"
  rm -rf "$dir"
  assert_contains "$out" "✓ Concluído"
  assert_eq "$env_content" "K='valor'"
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

# A mesma versão de novo não recarrega; outra versão por cima recarrega (o cabeçalho
# carrega a instalada, instala uma mais nova e carrega de novo).
test_bundle_guard_reloads_only_other_version() {
  build_bundle
  local newer="$BUNDLE.newer"
  fake_bundle 99.0.0 "$newer"
  # shellcheck source=/dev/null
  source "$BUNDLE"
  # shellcheck disable=SC2329
  log::info() { printf 'sobrescrita\n'; }
  # shellcheck source=/dev/null
  source "$BUNDLE"
  assert_eq "$(log::info x)" "sobrescrita"
  # shellcheck source=/dev/null
  source "$newer"
  rm -f "$newer"
  assert_eq "$(shkit::version)" "99.0.0"
  assert_eq "$(log::info x 2>&1)" "[info] x"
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

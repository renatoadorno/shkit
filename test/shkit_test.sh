# shellcheck shell=bash

test_use_loads_modules() {
  source "$ROOT/shkit.sh"
  shkit::use log os require
  declare -F log::info os::name require::cmd >/dev/null
}

test_use_unknown_module_fails() {
  source "$ROOT/shkit.sh"
  local err status=0
  err="$(shkit::use nope 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_contains "$err" "módulo não encontrado: nope"
}

test_shkit_dir_points_to_repo() {
  source "$ROOT/shkit.sh"
  assert_eq "$SHKIT_DIR" "$ROOT"
}

test_version_reads_version_file() {
  source "$ROOT/shkit.sh"
  local expected
  read -r expected <"$ROOT/VERSION"
  assert_eq "$(shkit::version)" "$expected"
}

test_version_ge() {
  source "$ROOT/shkit.sh"
  shkit::_version_ge 0.1.0 0.1.0
  shkit::_version_ge 0.1.1 0.1.0
  shkit::_version_ge 1.0.0 0.9.9
  shkit::_version_ge 0.10.0 0.9.0
  shkit::_version_ge 0.8.0 0.08.0
  assert_fails shkit::_version_ge 0.1.0 0.1.1
  assert_fails shkit::_version_ge 0.9.9 1.0.0
  assert_fails shkit::_version_ge 0.9.0 0.10.0
}

test_version_ge_invalid_returns_2() {
  source "$ROOT/shkit.sh"
  local status=0
  shkit::_version_ge 1.0 1.0.0 || status=$?
  assert_eq "$status" 2
}

test_require_version() {
  source "$ROOT/shkit.sh"
  local err status=0
  SHKIT_VERSION=0.2.0
  shkit::require_version 0.1.5
  shkit::require_version 0.2.0
  err="$(shkit::require_version 0.3.0 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_eq "$err" "shkit: o script exige a 0.3.0 ou outra 0.x mais nova, e a versão carregada é a 0.2.0
shkit: instale com: curl -fsSL https://github.com/renatoadorno/shkit/releases/download/v0.3.0/install.sh | bash -s -- 0.3.0"
  status=0
  shkit::require_version v1 2>/dev/null || status=$?
  assert_eq "$status" 2
}

# Major nova quebra scripts: a 1.0.0 não serve a quem pediu 0.4.0, nem o contrário.
test_require_version_same_major() {
  source "$ROOT/shkit.sh"
  local err status=0
  SHKIT_VERSION=1.0.0
  err="$(shkit::require_version 0.4.0 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_contains "$err" "o script exige a 0.4.0 ou outra 0.x mais nova, e a versão carregada é a 1.0.0"
  SHKIT_VERSION=0.9.0
  assert_fails shkit::require_version 1.0.0 2>/dev/null
  SHKIT_VERSION=010.1.0
  shkit::require_version 10.0.0
}

test_guard_avoids_reload() {
  source "$ROOT/lib/log.sh"
  # shellcheck disable=SC2329
  log::info() { printf 'sobrescrita\n'; }
  source "$ROOT/lib/log.sh"
  assert_eq "$(log::info x)" "sobrescrita"
}

test_strict_mode_compatible() {
  local out
  # shellcheck disable=SC2016
  out="$("$BASH" -c '
    set -euo pipefail
    source "$1/shkit.sh"
    shkit::use log os require
    require::cmd sh
    FOO=1 require::env FOO
    os::name >/dev/null
    os::arch >/dev/null
    os::distro >/dev/null
    log::debug x
    log::info x 2>/dev/null
    printf fim
  ' _ "$ROOT" 2>&1)"
  assert_eq "$out" "fim"
}

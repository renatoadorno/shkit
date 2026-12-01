# shellcheck shell=bash

ESC=$'\033'

test_ui_no_color_when_not_tty() {
  source "$ROOT/lib/ui.sh"
  ui::color auto
  assert_eq "$(ui::bold x)" "x"
  assert_eq "$(ui::style 'bold red' 'a b')" "a b"
}

test_ui_color_on() {
  source "$ROOT/lib/ui.sh"
  ui::color on
  assert_eq "$(ui::style 'bold red' x)" "${ESC}[1;31mx${ESC}[0m"
  assert_eq "$(ui::green ok)" "${ESC}[32mok${ESC}[0m"
}

test_ui_env_overrides() {
  source "$ROOT/lib/ui.sh"
  FORCE_COLOR=1 ui::color auto
  assert_eq "$(ui::bold x)" "${ESC}[1mx${ESC}[0m"
  NO_COLOR=1 FORCE_COLOR=1 ui::color auto
  assert_eq "$(ui::bold x)" "x"
  FORCE_COLOR=0 ui::color auto
  assert_eq "$(ui::bold x)" "x"
}

test_ui_unknown_style_fails_even_without_color() {
  source "$ROOT/lib/ui.sh"
  ui::color off
  local err status=0
  err="$(ui::style 'bold pink' x 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_eq "$err" "ui::style: estilo desconhecido: pink"
  assert_fails ui::color sometimes 2>/dev/null
}

test_ui_blocks() {
  source "$ROOT/lib/ui.sh"
  ui::color off
  assert_eq "$(ui::title Deploy)" $'\nDeploy\n──────'
  assert_eq "$(ui::subtitle Pacotes)" $'\n› Pacotes'
  assert_eq "$(ui::item jq)" "  • jq"
  assert_eq "$(ui::kv env prod)" "  env:           prod"
  assert_eq "$(SHKIT_UI_KV_WIDTH=5 ui::kv env prod)" "  env:  prod"
  assert_eq "$(ui::step 2 5 Instalando pacotes)" "[2/5] Instalando pacotes"
  assert_eq "$(ui::rule 3)" "───"
}

test_ui_strict_mode() {
  local out
  # shellcheck disable=SC2016
  out="$("$BASH" -c '
    set -euo pipefail
    source "$1/lib/ui.sh"
    ui::title T; ui::subtitle S; ui::item I; ui::kv k v; ui::step 1 1 P; ui::rule 2
    printf fim
  ' _ "$ROOT" 2>&1)"
  assert_contains "$out" "fim"
}

# shellcheck shell=bash

# PREFIX temporário (apagado na saída do subshell do teste).
install_setup() {
  PREFIX_DIR="$(mktemp -d)"
  trap 'rm -rf "$PREFIX_DIR"' EXIT
  read -r VERSION_NOW <"$ROOT/VERSION"
  DEST="$PREFIX_DIR/lib/shkit"
}

run_install() {
  PREFIX="$PREFIX_DIR" "$BASH" "$ROOT/scripts/install.sh" 2>&1
}

test_install_creates_version_and_link() {
  install_setup
  run_install >/dev/null
  [[ -f "$DEST/$VERSION_NOW/shkit.sh" ]]
  assert_eq "$(readlink "$DEST/shkit.sh")" "$VERSION_NOW/shkit.sh"
  # shellcheck disable=SC2016
  assert_eq "$("$BASH" -c 'source "$1"; shkit::version' _ "$DEST/shkit.sh")" "$VERSION_NOW"
}

test_install_same_content_is_ok() {
  install_setup
  run_install >/dev/null
  run_install >/dev/null
}

test_install_refuses_changed_version() {
  install_setup
  run_install >/dev/null
  printf '# alterado\n' >>"$DEST/$VERSION_NOW/shkit.sh"
  local out status=0
  out="$(run_install)" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "já está instalada com outro conteúdo"
  assert_contains "$(cat "$DEST/$VERSION_NOW/shkit.sh")" "# alterado"
}

test_install_force_overwrites() {
  install_setup
  run_install >/dev/null
  printf '# alterado\n' >>"$DEST/$VERSION_NOW/shkit.sh"
  FORCE=1 run_install >/dev/null
  assert_fails grep -q '# alterado' "$DEST/$VERSION_NOW/shkit.sh"
}

test_install_link_points_to_highest() {
  install_setup
  mkdir -p "$DEST/99.0.0" "$DEST/0.0.1" "$DEST/lixo"
  : >"$DEST/99.0.0/shkit.sh"
  : >"$DEST/0.0.1/shkit.sh"
  : >"$DEST/lixo/shkit.sh"
  run_install >/dev/null
  assert_eq "$(readlink "$DEST/shkit.sh")" "99.0.0/shkit.sh"
}

test_install_link_ignores_lower() {
  install_setup
  mkdir -p "$DEST/0.0.1"
  : >"$DEST/0.0.1/shkit.sh"
  run_install >/dev/null
  assert_eq "$(readlink "$DEST/shkit.sh")" "$VERSION_NOW/shkit.sh"
}

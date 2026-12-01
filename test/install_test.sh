# shellcheck shell=bash
# O install.sh contra uma release falsa servida por file:// e, na proveniência, um gh falso.

# Pasta temporária (apagada na saída do subshell do teste), destino e release falsos.
install_setup() {
  T="$(mktemp -d)"
  trap 'rm -rf "$T"' EXIT
  read -r VNOW <"$ROOT/VERSION"
  MAJOR="${VNOW%%.*}"
  H="$T/home"
  mkdir -p "$T/bin"
  export SHKIT_HOME="$H" SHKIT_RELEASES="file://$T/releases" SHKIT_VERIFY=off
}

run_installer() {
  "$BASH" "$ROOT/install.sh" "$@" 2>&1
}

# gh falso: GH_AUTH e GH_VERIFY são os códigos de saída do login e da verificação.
fake_gh() {
  # shellcheck disable=SC2016
  printf '%s\n' '#!/bin/sh' \
    'printf "%s\n" "$*" >>"$GH_CALLS"' \
    'case "$1" in auth) exit "${GH_AUTH:-0}" ;; attestation) exit "${GH_VERIFY:-0}" ;; esac' \
    'exit 1' >"$T/bin/gh"
  chmod +x "$T/bin/gh"
  export GH_CALLS="$T/gh_calls" PATH="$T/bin:$PATH"
  : >"$GH_CALLS"
}

test_install_from_release() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  run_installer "$VNOW" >/dev/null
  cmp -s "$H/$VNOW/shkit.sh" "$T/releases/download/v$VNOW/shkit.sh"
  assert_eq "$(readlink "$H/$MAJOR")" "$VNOW"
  assert_eq "$(readlink "$H/shkit.sh")" "$MAJOR/shkit.sh"
  assert_eq "$(loaded_version "$H/$MAJOR/shkit.sh")" "$VNOW"
  assert_eq "$(loaded_version "$H/shkit.sh")" "$VNOW"
}

test_install_without_version_takes_latest() {
  install_setup
  fake_release "$T/releases" 0.9.0
  local out
  out="$(run_installer)"
  assert_contains "$out" "/latest/download"
  assert_eq "$(readlink "$H/0")" "0.9.0"
}

test_install_accepts_v_prefix() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  run_installer "v$VNOW" >/dev/null
  [[ -f "$H/$VNOW/shkit.sh" ]]
}

test_install_sha256_mismatch_installs_nothing() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  printf '# adulterado\n' >>"$T/releases/download/v$VNOW/shkit.sh"
  local out status=0
  out="$(run_installer "$VNOW")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "o sha256 do shkit.sh não confere"
  assert_fails test -e "$H"
}

test_install_missing_release_fails() {
  install_setup
  local out status=0
  out="$(run_installer 9.9.9)" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "não consegui baixar file://$T/releases/download/v9.9.9/shkit.sh"
}

test_install_release_with_other_version_fails() {
  install_setup
  fake_release "$T/releases" 0.9.0
  mv "$T/releases/download/v0.9.0" "$T/releases/download/v0.9.1"
  local out status=0
  out="$(run_installer 0.9.1)" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "a release v0.9.1 trouxe o shkit 0.9.0"
}

test_install_invalid_version() {
  install_setup
  local out status=0
  out="$(run_installer 1.0)" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "versão inválida: '1.0'"
}

# Cada major aponta para a maior versão dela, em ordem numérica (0.10.0 > 0.9.0).
test_install_links_per_major() {
  install_setup
  local v
  for v in 0.4.0 0.10.0 1.0.0 0.9.0; do
    fake_release "$T/releases" "$v"
    run_installer "$v" >/dev/null
  done
  assert_eq "$(readlink "$H/0")" "0.10.0"
  assert_eq "$(readlink "$H/1")" "1.0.0"
  assert_eq "$(readlink "$H/shkit.sh")" "1/shkit.sh"
  assert_eq "$(loaded_version "$H/0/shkit.sh")" "0.10.0"
}

test_install_same_content_is_ok() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  run_installer "$VNOW" >/dev/null
  assert_contains "$(run_installer "$VNOW")" "a $VNOW já estava instalada"
}

test_install_refuses_changed_version() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  run_installer "$VNOW" >/dev/null
  printf '# alterado\n' >>"$H/$VNOW/shkit.sh"
  local out status=0
  out="$(run_installer "$VNOW")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "já está instalada com outro conteúdo"
  grep -q '# alterado' "$H/$VNOW/shkit.sh"
}

test_install_force_overwrites() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  run_installer "$VNOW" >/dev/null
  printf '# alterado\n' >>"$H/$VNOW/shkit.sh"
  FORCE=1 run_installer "$VNOW" >/dev/null
  cmp -s "$H/$VNOW/shkit.sh" "$T/releases/download/v$VNOW/shkit.sh"
}

test_install_bundle_mode() {
  install_setup
  "$BASH" "$ROOT/scripts/build.sh" "$T/shkit.sh" 2>/dev/null
  unset SHKIT_RELEASES
  run_installer --bundle "$T/shkit.sh" >/dev/null
  cmp -s "$H/$VNOW/shkit.sh" "$T/shkit.sh"
  assert_eq "$(readlink "$H/$MAJOR")" "$VNOW"
}

test_install_bundle_mode_rejects_other_files() {
  install_setup
  printf 'echo oi\n' >"$T/outro.sh"
  local out status=0
  out="$(run_installer --bundle "$T/outro.sh")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "não é um bundle do shkit"
  status=0
  run_installer --bundle "$T/nada.sh" >/dev/null || status=$?
  assert_eq "$status" 1
}

test_install_refuses_major_that_is_not_link() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  mkdir -p "$H/$MAJOR"
  local out status=0
  out="$(run_installer "$VNOW")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "$H/$MAJOR existe e não é um link"
}

test_install_verify_auto_with_gh_logged_in() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  fake_gh
  local out
  out="$(SHKIT_VERIFY=auto run_installer "$VNOW")"
  assert_contains "$out" "proveniência conferida"
  assert_contains "$(<"$GH_CALLS")" "/shkit.sh --repo renatoadorno/shkit --signer-workflow renatoadorno/shkit/.github/workflows/release.yml --source-ref refs/tags/v$VNOW"
  [[ -f "$H/$VNOW/shkit.sh" ]]
}

test_install_verify_auto_without_login_skips() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  fake_gh
  local out
  out="$(GH_AUTH=1 SHKIT_VERIFY=auto run_installer "$VNOW")"
  assert_contains "$out" "proveniência não conferida: sem o gh logado"
  assert_fails grep -q attestation "$GH_CALLS"
  [[ -f "$H/$VNOW/shkit.sh" ]]
}

test_install_verify_require_without_login_fails() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  fake_gh
  local out status=0
  out="$(GH_AUTH=1 SHKIT_VERIFY=require run_installer "$VNOW")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "SHKIT_VERIFY=require precisa do gh logado"
  assert_fails test -e "$H"
}

test_install_verify_failure_installs_nothing() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  fake_gh
  local out status=0
  out="$(GH_VERIFY=1 SHKIT_VERIFY=auto run_installer "$VNOW")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "a atestação de proveniência do shkit.sh não confere"
  assert_fails test -e "$H"
}

test_install_verify_invalid_mode() {
  install_setup
  fake_release "$T/releases" "$VNOW"
  local status=0
  SHKIT_VERIFY=talvez run_installer "$VNOW" >/dev/null || status=$?
  assert_eq "$status" 1
}

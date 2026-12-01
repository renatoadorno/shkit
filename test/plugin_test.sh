# shellcheck shell=bash
# O plugin acompanha a lib: versão, API documentada, frontmatter e template.

public_functions() {
  grep -hoE '^[a-z_]+::[a-z][a-z_]*\(\)' "$ROOT/shkit.sh" "$ROOT/src/core.sh" "$ROOT"/lib/*.sh |
    sed 's/()$//' | sort -u
}

test_plugin_version_matches_version_file() {
  local version plugin
  read -r version <"$ROOT/VERSION"
  plugin="$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$ROOT/.claude-plugin/plugin.json")"
  assert_eq "$plugin" "$version"
}

test_api_documents_every_public_function() {
  local fn missing=""
  for fn in $(public_functions); do
    grep -qE "\`${fn}[ \`]" "$ROOT/skills/shkit/api.md" || missing="$missing $fn"
  done
  assert_eq "$missing" ""
}

test_api_has_no_stale_function() {
  local fn code stale=""
  code=" $(public_functions | tr '\n' ' ') "
  # shellcheck disable=SC2013  # nomes de função não têm espaço
  for fn in $(grep -oE '[a-z_]+::[a-z][a-z_]*' "$ROOT/skills/shkit/api.md" | sort -u); do
    [[ "$code" == *" $fn "* ]] || stale="$stale $fn"
  done
  assert_eq "$stale" ""
}

# description sem aspas com ": " no meio vira metadata vazia sem erro nenhum.
test_skills_frontmatter() {
  local file dir name desc
  for file in "$ROOT"/skills/*/SKILL.md; do
    dir="$(basename "$(dirname "$file")")"
    assert_eq "$(sed -n 1p "$file")" "---"
    name="$(sed -n '2,/^---$/s/^name: *//p' "$file")"
    desc="$(sed -n '2,/^---$/s/^description: *//p' "$file")"
    assert_eq "$name" "$dir"
    [[ "$desc" == \"*\" && ${#desc} -gt 40 ]] || { printf '    description sem aspas em %s\n' "$file" >&2; return 1; }
    [[ "$(sed -n '2,$p' "$file" | grep -c '^---$')" -ge 1 ]]
  done
}

test_skill_links_exist() {
  local file link dir
  for file in "$ROOT"/skills/*/SKILL.md; do
    dir="$(dirname "$file")"
    # shellcheck disable=SC2013  # caminhos dos links não têm espaço
    for link in $(grep -oE '\]\([^)#:]+\)' "$file" | sed 's/^](//; s/)$//'); do
      [[ -e "$dir/$link" ]] || { printf '    link quebrado em %s: %s\n' "$file" "$link" >&2; return 1; }
    done
  done
}

template_min() {
  sed -n 's/^SHKIT_MIN=//p' "$ROOT/skills/wizard/template.sh"
}

# O cabeçalho da skill e do README é o mesmo do template (que os testes rodam), fora o SHKIT_MIN.
test_skill_header_matches_template() {
  local extract='/^# shkit: carrega a lib/,/^} || { echo "shkit/p'
  local template file
  template="$(sed -n "$extract" "$ROOT/skills/wizard/template.sh" | sed 's/^SHKIT_MIN=.*/SHKIT_MIN=X/')"
  [[ -n "$template" ]]
  for file in "$ROOT/skills/shkit/SKILL.md" "$ROOT/README.md"; do
    assert_eq "$(sed -n "$extract" "$file" | sed 's/^SHKIT_MIN=.*/SHKIT_MIN=X/')" "$template"
  done
}

# curl falso: registra a chamada e troca a URL de releases do GitHub pela release falsa.
header_setup() {
  H_TMP="$(mktemp -d)"
  trap 'rm -rf "$H_TMP"' EXIT
  mkdir -p "$H_TMP/bin" "$H_TMP/releases"
  # shellcheck disable=SC2016
  printf '%s\n' '#!/usr/bin/env bash' \
    'printf "%s\n" "$*" >>"$CURL_CALLS"' \
    'gh="https://github.com/renatoadorno/shkit/releases"' \
    'args=()' \
    'for a in "$@"; do [[ "$a" == "$gh"* ]] && a="file://$FAKE_RELEASES${a#"$gh"}"; args+=("$a"); done' \
    'exec "$REAL_CURL" "${args[@]}"' >"$H_TMP/bin/curl"
  chmod +x "$H_TMP/bin/curl"
  REAL_CURL="$(command -v curl)"
  unset SHKIT
  export REAL_CURL FAKE_RELEASES="$H_TMP/releases" CURL_CALLS="$H_TMP/calls" \
    SHKIT_HOME="$H_TMP/home" SHKIT_VERIFY=off WIZARD_CHECK=1
  : >"$CURL_CALLS"
}

run_template() {
  (cd "$H_TMP" && PATH="$H_TMP/bin:/usr/bin:/bin" "$BASH" "$ROOT/skills/wizard/template.sh" 2>&1)
}

test_template_installs_shkit_on_first_run() {
  header_setup
  local min out
  min="$(template_min)"
  fake_release "$H_TMP/releases" "$min"
  out="$(run_template)"
  assert_contains "$out" "wizard ok: Configuração do Stripe, 1 etapas"
  assert_contains "$out" "shkit $min instalado em $H_TMP/home/$min/shkit.sh"
  assert_contains "$(<"$CURL_CALLS")" "-fsSL https://github.com/renatoadorno/shkit/releases/download/v$min/install.sh"
  assert_eq "$(readlink "$H_TMP/home/${min%%.*}")" "$min"
  # Já instalado: segue sem baixar nada.
  : >"$CURL_CALLS"
  out="$(run_template)"
  assert_eq "$out" "$(printf 'wizard ok: Configuração do Stripe, 1 etapas\n  1. etapa_stripe_chaves')"
  assert_eq "$(<"$CURL_CALLS")" ""
}

test_template_updates_older_shkit() {
  header_setup
  local min old out
  min="$(template_min)"
  old="${min%%.*}.0.0"
  [[ "$old" != "$min" ]]
  fake_bundle "$old" "$H_TMP/old.sh"
  "$BASH" "$ROOT/install.sh" --bundle "$H_TMP/old.sh" 2>/dev/null
  fake_release "$H_TMP/releases" "$min"
  out="$(run_template)"
  assert_contains "$out" "wizard ok"
  assert_eq "$(readlink "$H_TMP/home/${min%%.*}")" "$min"
}

test_template_stops_when_install_fails() {
  header_setup
  local out status=0
  out="$(run_template)" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "shkit $(template_min): não consegui instalar"
  assert_fails grep -q "wizard ok" <<<"$out"
}

# O template roda de ponta a ponta contra o bundle, com stubs de navegador e sem gh.
test_wizard_template_runs() {
  local tmp out
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/bin" "$tmp/proj"
  printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/xdg-open"
  chmod +x "$tmp/bin/xdg-open"
  fake_bundle "$(template_min)" "$tmp/shkit.sh"
  out="$(cd "$tmp/proj" && SHKIT="$tmp/shkit.sh" PATH="$tmp/bin:/usr/bin:/bin" \
    "$BASH" "$ROOT/skills/wizard/template.sh" <<<$'\npk_test_1\nsk_test_1\n' 2>&1)"
  assert_contains "$out" "▸ Etapa 1/1 · Stripe: chaves de API"
  assert_contains "$out" "✓ Concluído"
  assert_contains "$out" "GitHub secret STRIPE_SECRET_KEY (gh secret set STRIPE_SECRET_KEY)"
  assert_eq "$(cat "$tmp/proj/.env")" $'STRIPE_PUBLISHABLE_KEY=\'pk_test_1\'\nSTRIPE_SECRET_KEY=\'sk_test_1\''
}

# --help não inicia o wizard; dentro de um repo, o .env vai para a raiz dele.
test_wizard_template_help_and_repo_root() {
  local tmp out
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/bin" "$tmp/repo/sub/dir"
  printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/xdg-open"
  chmod +x "$tmp/bin/xdg-open"
  fake_bundle "$(template_min)" "$tmp/shkit.sh"
  out="$(SHKIT="$tmp/shkit.sh" "$BASH" "$ROOT/skills/wizard/template.sh" --help </dev/null)"
  assert_contains "$out" "Uso: template.sh [opções]"
  assert_contains "$out" "WIZARD_FROM=N retoma"
  git -C "$tmp/repo" init -q
  (cd "$tmp/repo/sub/dir" && SHKIT="$tmp/shkit.sh" PATH="$tmp/bin:/usr/bin:/bin" \
    "$BASH" "$ROOT/skills/wizard/template.sh" <<<$'\npk\nsk\n' >/dev/null 2>&1)
  [[ -f "$tmp/repo/.env" && ! -e "$tmp/repo/sub/dir/.env" ]]
}

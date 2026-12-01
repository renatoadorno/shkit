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

# O template roda de ponta a ponta contra o bundle, com stubs de navegador e sem gh.
test_wizard_template_runs() {
  local tmp out
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/bin" "$tmp/proj"
  printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/xdg-open"
  chmod +x "$tmp/bin/xdg-open"
  "$BASH" "$ROOT/scripts/build.sh" "$tmp/shkit.sh" 2>/dev/null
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
  "$BASH" "$ROOT/scripts/build.sh" "$tmp/shkit.sh" 2>/dev/null
  out="$(SHKIT="$tmp/shkit.sh" "$BASH" "$ROOT/skills/wizard/template.sh" --help </dev/null)"
  assert_contains "$out" "Uso: template.sh [opções]"
  assert_contains "$out" "WIZARD_FROM=N retoma"
  git -C "$tmp/repo" init -q
  (cd "$tmp/repo/sub/dir" && SHKIT="$tmp/shkit.sh" PATH="$tmp/bin:/usr/bin:/bin" \
    "$BASH" "$ROOT/skills/wizard/template.sh" <<<$'\npk\nsk\n' >/dev/null 2>&1)
  [[ -f "$tmp/repo/.env" && ! -e "$tmp/repo/sub/dir/.env" ]]
}

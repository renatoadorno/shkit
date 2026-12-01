# shellcheck shell=bash
# scripts/release.sh numa cópia do repo, com git descartável e remoto local, sem make check.

# B/repo: cópia do repo com a tag da versão atual; B/remote.git: o remoto, com upstream.
release_setup() {
  B="$(mktemp -d)"
  trap 'rm -rf "$B"' EXIT
  R="$B/repo"
  mkdir -p "$R"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    GIT_AUTHOR_NAME=teste GIT_AUTHOR_EMAIL=teste@example.com \
    GIT_COMMITTER_NAME=teste GIT_COMMITTER_EMAIL=teste@example.com \
    SHKIT_RELEASE_CHECK=true
  cp -R "$ROOT/shkit.sh" "$ROOT/VERSION" "$ROOT/src" "$ROOT/lib" "$ROOT/scripts" "$ROOT/.claude-plugin" "$R/"
  read -r CUR <"$R/VERSION"
  IFS=. read -r MA MI PA <<<"$CUR"
  printf '# Changelog\n\n## Não lançado\n\n- Coisa nova.\n\n## %s\n\n- Antiga.\n' "$CUR" >"$R/CHANGELOG.md"
  git init -q --bare -b main "$B/remote.git"
  git -C "$R" init -q -b main
  git -C "$R" add -A
  git -C "$R" commit -q -m "base"
  git -C "$R" tag -a "v$CUR" -m "shkit $CUR"
  git -C "$R" remote add origin "$B/remote.git"
  git -C "$R" push -q -u origin main
}

run_release() {
  "$BASH" "$R/scripts/release.sh" "$@" </dev/null 2>&1
}

# commit_change ARQUIVO DE PARA: troca o texto no arquivo da cópia e commita.
commit_change() {
  local content
  content="$(<"$R/$1")"
  printf '%s\n' "${content//"$2"/$3}" >"$R/$1"
  git -C "$R" commit -q -am "mudança"
}

test_release_bumps_closes_changelog_and_tags() {
  release_setup
  local new="$MA.$((MI + 1)).0" out
  out="$(run_release "$new")"
  assert_eq "$(<"$R/VERSION")" "$new"
  assert_contains "$(<"$R/.claude-plugin/plugin.json")" "\"version\": \"$new\""
  assert_contains "$(<"$R/CHANGELOG.md")" \
    "$(printf '## Não lançado\n\n## %s (%s)\n\n- Coisa nova.\n\n## %s\n' "$new" "$(date +%Y-%m-%d)" "$CUR")"
  assert_eq "$(git -C "$R" log -1 --format=%s)" "chore(release): lançar a v$new"
  assert_eq "$(git -C "$R" describe --tags --exact-match)" "v$new"
  assert_eq "$(git -C "$R" status --porcelain)" ""
  assert_contains "$out" "para publicar: git push --atomic origin main v$new"
  assert_fails git -C "$B/remote.git" rev-parse -q --verify "refs/tags/v$new"
}

test_release_pushes_when_confirmed() {
  release_setup
  local new="$MA.$MI.$((PA + 1))"
  "$BASH" "$R/scripts/release.sh" "$new" <<<"s" >/dev/null 2>&1
  git -C "$B/remote.git" rev-parse -q --verify "refs/tags/v$new" >/dev/null
  assert_eq "$(git -C "$B/remote.git" rev-parse main)" "$(git -C "$R" rev-parse HEAD)"
}

test_release_refuses_dirty_tree() {
  release_setup
  printf '\n' >>"$R/lib/log.sh"
  local out status=0
  out="$(run_release "$MA.$((MI + 1)).0")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "há mudanças não commitadas"
  assert_eq "$(<"$R/VERSION")" "$CUR"
}

test_release_refuses_empty_unreleased_section() {
  release_setup
  commit_change CHANGELOG.md "- Coisa nova." ""
  local out status=0
  out="$(run_release "$MA.$((MI + 1)).0")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "a seção '## Não lançado' do CHANGELOG.md está vazia"
}

test_release_refuses_version_not_greater() {
  release_setup
  local out status=0
  out="$(run_release "$CUR")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "precisa ser maior que a atual ($CUR)"
  status=0
  run_release 1.0 >/dev/null || status=$?
  assert_eq "$status" 1
}

test_release_refuses_other_branch() {
  release_setup
  git -C "$R" checkout -q -b outra
  local out status=0
  out="$(run_release "$MA.$((MI + 1)).0")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "lance da main"
}

test_release_refuses_main_behind_remote() {
  release_setup
  git clone -q "$B/remote.git" "$B/outro" 2>/dev/null
  git -C "$B/outro" commit -q --allow-empty -m "de outra máquina"
  git -C "$B/outro" push -q origin main
  local out status=0
  out="$(run_release "$MA.$((MI + 1)).0")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "a main está 1 commit(s) atrás do remoto"
}

# Tirar função pública na mesma major quebra scripts: só com major nova.
test_release_removed_function_needs_major() {
  release_setup
  commit_change lib/ui.sh "ui::rule()" "ui::_rule()"
  local out status=0
  out="$(run_release "$MA.$((MI + 1)).0")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "tira funções públicas da $CUR: ui::rule"
  out="$(run_release "$((MA + 1)).0.0")"
  assert_contains "$out" "tira funções públicas (major nova): ui::rule"
  assert_eq "$(<"$R/VERSION")" "$((MA + 1)).0.0"
}

test_release_new_function_needs_minor() {
  release_setup
  commit_change lib/log.sh "log::info()" $'log::novo() { :; }\nlog::info()'
  local out status=0
  out="$(run_release "$MA.$MI.$((PA + 1))")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "adiciona funções: log::novo. Função nova pede MINOR: use a $MA.$((MI + 1)).0"
  run_release "$MA.$((MI + 1)).0" >/dev/null
}

test_release_failed_check_changes_nothing() {
  release_setup
  local new="$MA.$((MI + 1)).0" out status=0
  out="$(SHKIT_RELEASE_CHECK=false run_release "$new")" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "o check falhou: a versão continua $CUR"
  assert_eq "$(<"$R/VERSION")" "$CUR"
  assert_eq "$(git -C "$R" status --porcelain)" ""
  assert_fails git -C "$R" rev-parse -q --verify "refs/tags/v$new"
}

test_dist_creates_release_files() {
  local tmp version
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  read -r version <"$ROOT/VERSION"
  "$BASH" "$ROOT/scripts/dist.sh" --tag "v$version" "$tmp/out" 2>/dev/null
  cmp -s "$tmp/out/install.sh" "$ROOT/install.sh"
  assert_eq "$(cut -c67- "$tmp/out/SHA256SUMS")" $'shkit.sh\ninstall.sh'
  assert_contains "$(<"$tmp/out/notes.md")" "releases/download/v$version/install.sh | bash -s -- $version"
  # O que o dist gera é o que o install.sh aceita.
  mkdir -p "$tmp/releases/download"
  cp -R "$tmp/out" "$tmp/releases/download/v$version"
  SHKIT_HOME="$tmp/home" SHKIT_RELEASES="file://$tmp/releases" SHKIT_VERIFY=off \
    "$BASH" "$ROOT/install.sh" "$version" 2>/dev/null
  cmp -s "$tmp/home/$version/shkit.sh" "$tmp/out/shkit.sh"
}

test_dist_refuses_other_tag() {
  local tmp out status=0
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  out="$("$BASH" "$ROOT/scripts/dist.sh" --tag v99.0.0 "$tmp" 2>&1)" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "a tag v99.0.0 não é a do VERSION"
}

test_changelog_section() {
  # shellcheck source=scripts/changelog.sh
  source "$ROOT/scripts/changelog.sh"
  local f
  f="$(mktemp)"
  trap 'rm -f "$f"' EXIT
  printf '# C\n\n## Não lançado\n\n## 1.1.0 (2026-01-02)\n\n- a\n\n- b\n\n## 1.0.0\n\n- c\n' >"$f"
  assert_eq "$(changelog_section "$f" 1.1.0)" $'- a\n\n- b'
  assert_eq "$(changelog_section "$f" 1.0.0)" "- c"
  assert_fails changelog_section "$f" "Não lançado"
  assert_fails changelog_section "$f" 1.1
}

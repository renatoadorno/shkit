#!/usr/bin/env bash
# Lança uma versão: confere o repo e o semver, sobe o VERSION e o plugin.json, fecha a seção
# "Não lançado" do CHANGELOG, roda o check, faz o commit e a tag e pergunta antes do push.
# O push da tag dispara o workflow de release, que publica os arquivos no GitHub.
# SHKIT_RELEASE_CHECK troca o comando do check (padrão: make check).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=shkit.sh
source "$ROOT/shkit.sh"
# shellcheck source=scripts/changelog.sh
source "$ROOT/scripts/changelog.sh"
shkit::use args log prompt

args::description "Lança a versão X.Y.Z do shkit (make release V=X.Y.Z)."
args::positional versao "Versão nova, X.Y.Z"
args::parse "$@"

cd "$ROOT"
new="${ARG_VERSAO#v}"
cur="$(shkit::version)"
remote=origin

# Funções públicas (sem _ depois do ::) num commit ou tag, separadas por espaço.
public_functions() {
  local fns
  fns="$(git grep -h -o -E '^[a-z_]+::[a-z][a-z_]*\(\)' "$1" -- shkit.sh src/core.sh 'lib/*.sh' |
    sed 's/()$//' | sort -u | tr '\n' ' ')"
  printf ' %s\n' "$fns"
}

# ── Conferências: nada muda antes de todas passarem ──────────────────────────

[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || log::die "versão inválida: $ARG_VERSAO (use X.Y.Z)"
if [[ "$new" == "$cur" ]] || ! shkit::_version_ge "$new" "$cur"; then
  log::die "a versão nova ($new) precisa ser maior que a atual ($cur)"
fi

branch="$(git symbolic-ref --short -q HEAD || true)"
[[ "$branch" == main ]] || log::die "lance da main (o HEAD está em ${branch:-um commit solto})"
[[ -z "$(git status --porcelain)" ]] || log::die "há mudanças não commitadas: commite ou guarde antes de lançar"
if git rev-parse -q --verify "refs/tags/v$new" >/dev/null; then
  log::die "a tag v$new já existe"
fi
if git rev-parse --abbrev-ref '@{u}' >/dev/null 2>&1; then
  git fetch -q "$remote" || log::die "o git fetch falhou: sem ele não dá para saber se a main está em dia"
  behind="$(git rev-list --count 'HEAD..@{u}')"
  [[ "$behind" == 0 ]] || log::die "a main está $behind commit(s) atrás do remoto: rode git pull"
else
  log::warn "a main não tem upstream: não conferi se está em dia com o remoto"
fi

changelog_section CHANGELOG.md "Não lançado" >/dev/null ||
  log::die "a seção '## Não lançado' do CHANGELOG.md está vazia ou não existe: registre o que muda"

# Semver contra a última tag: tirar função pública pede major; função nova pede minor.
last="$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)"
if [[ -n "$last" ]]; then
  lastv="${last#v}"
  IFS=. read -r last_major last_minor _ <<<"$lastv"
  old_fns="$(public_functions "$last")"
  new_fns="$(public_functions HEAD)"
  removed=""
  added=""
  for fn in $old_fns; do
    [[ "$new_fns" == *" $fn "* ]] || removed="$removed $fn"
  done
  for fn in $new_fns; do
    [[ "$old_fns" == *" $fn "* ]] || added="$added $fn"
  done
  if [[ -n "$removed" ]]; then
    if [[ "${new%%.*}" == "$last_major" ]]; then
      log::die "a $new tira funções públicas da $lastv:$removed. Isso quebra scripts: suba para a $((last_major + 1)).0.0 ou mantenha as funções."
    fi
    log::warn "a $new tira funções públicas (major nova):$removed"
  fi
  if [[ -n "$added" && "${new%.*}" == "${lastv%.*}" ]]; then
    log::die "a $new adiciona funções:$added. Função nova pede MINOR: use a $last_major.$((last_minor + 1)).0."
  fi
fi

# ── Versão nova ──────────────────────────────────────────────────────────────

plugin="$(<.claude-plugin/plugin.json)"
from="\"version\": \"$cur\""
to="\"version\": \"$new\""
[[ "$plugin" == *"$from"* ]] || log::die "não achei $from no .claude-plugin/plugin.json"

printf '%s\n' "$new" >VERSION
printf '%s\n' "${plugin/"$from"/$to}" >.claude-plugin/plugin.json
changelog_close CHANGELOG.md "$new" "$(date +%Y-%m-%d)"

check="${SHKIT_RELEASE_CHECK:-make check}"
log::info "rodando $check"
if ! bash -c "$check"; then
  # A árvore estava limpa: voltar estes três arquivos desfaz só o que o release mudou.
  git checkout -q -- VERSION .claude-plugin/plugin.json CHANGELOG.md
  log::die "o check falhou: a versão continua $cur"
fi

git add VERSION .claude-plugin/plugin.json CHANGELOG.md
git commit -q -m "chore(release): lançar a v$new"
git tag -a "v$new" -m "shkit $new"
log::success "commit e tag v$new criados"

if prompt::confirm "Enviar a main e a tag v$new para o GitHub? O push da tag publica a release"; then
  git push -q --atomic "$remote" main "v$new"
  log::success "enviado: o workflow de release publica em https://github.com/renatoadorno/shkit/releases/tag/v$new"
else
  log::info "para publicar: git push --atomic $remote main v$new"
fi

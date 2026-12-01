#!/usr/bin/env bash
# Gera os arquivos de uma release: shkit.sh (o bundle), install.sh, SHA256SUMS e notes.md (a
# seção da versão no CHANGELOG, mais o comando de instalação). O workflow de release roda este
# script com --tag, que confere se a tag que disparou a release é a do VERSION.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=shkit.sh
source "$ROOT/shkit.sh"
# shellcheck source=scripts/changelog.sh
source "$ROOT/scripts/changelog.sh"
shkit::use args log

args::description "Gera em PASTA os arquivos de uma release do shkit."
args::option "--tag" TAG "Tag que disparou a release; precisa ser v<VERSION>"
args::positional pasta "Pasta de saída" --default "$ROOT/dist"
args::parse "$@"

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$@"
  else
    shasum -a 256 "$@"
  fi
}

version="$(shkit::version)"
if [[ -n "$ARG_TAG" && "$ARG_TAG" != "v$version" ]]; then
  log::die "a tag $ARG_TAG não é a do VERSION (v$version)"
fi
notes="$(changelog_section "$ROOT/CHANGELOG.md" "$version")" ||
  log::die "o CHANGELOG.md não tem a seção da $version, ou ela está vazia"

out="$ARG_PASTA"
mkdir -p "$out"
"$BASH" "$ROOT/scripts/build.sh" "$out/shkit.sh"
cp "$ROOT/install.sh" "$out/install.sh"
(cd "$out" && sha256 shkit.sh install.sh >SHA256SUMS)
{
  printf '%s\n\n' "$notes"
  printf '## Instalar\n\n'
  # shellcheck disable=SC2016  # as crases são do bloco de código do Markdown
  printf '```bash\ncurl -fsSL https://github.com/renatoadorno/shkit/releases/download/v%s/install.sh | bash -s -- %s\n```\n' \
    "$version" "$version"
} >"$out/notes.md"
log::success "release $version em $out: shkit.sh, install.sh, SHA256SUMS e notes.md"

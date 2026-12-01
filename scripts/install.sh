#!/usr/bin/env bash
# Gera o bundle e instala em $PREFIX/lib/shkit/<versão>/shkit.sh (PREFIX padrão: ~/.local).
# O link $PREFIX/lib/shkit/shkit.sh aponta para a maior versão instalada.
# Versão instalada é imutável: se o código mudou, suba o VERSION. FORCE=1 sobrescreve.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
dest="$PREFIX/lib/shkit"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
"$BASH" "$ROOT/scripts/build.sh" "$tmp"

# O instalador usa o próprio bundle recém-gerado (log e comparação de versão).
# shellcheck source=/dev/null
source "$tmp"
version="$SHKIT_VERSION"
target="$dest/$version/shkit.sh"

if [[ -f "$target" ]] && ! cmp -s "$tmp" "$target"; then
  if [[ "${FORCE:-0}" != 1 ]]; then
    log::die "a versão $version já está instalada com outro conteúdo. Suba o VERSION ou rode com FORCE=1."
  fi
  log::warn "sobrescrevendo a versão $version (FORCE=1)"
fi

mkdir -p "$dest/$version"
install -m 0644 "$tmp" "$target"

latest="$version"
for dir in "$dest"/*/; do
  v="$(basename "$dir")"
  [[ -f "$dir/shkit.sh" ]] || continue
  if shkit::_version_ge "$v" "$latest"; then
    latest="$v"
  fi
done
ln -sfn "$latest/shkit.sh" "$dest/shkit.sh"

log::success "shkit $version instalado em $target"
log::info "$dest/shkit.sh -> $latest"

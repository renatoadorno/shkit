#!/usr/bin/env bash
# Junta src/core.sh e lib/*.sh num arquivo único, com a versão do VERSION gravada.
# Uso: scripts/build.sh [saída]   (padrão: dist/shkit.sh)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="${1:-$ROOT/dist/shkit.sh}"
version_re='^[0-9]+\.[0-9]+\.[0-9]+$'
module_re='^[a-z][a-z0-9_]*$'

fail() {
  printf 'build: %s\n' "$*" >&2
  exit 1
}

version=""
read -r version <"$ROOT/VERSION" || true
[[ "$version" =~ $version_re ]] || fail "VERSION inválido: '$version' (use X.Y.Z)"

modules=""
for file in "$ROOT"/lib/*.sh; do
  name="$(basename "$file" .sh)"
  [[ "$name" =~ $module_re ]] || fail "nome de módulo inválido: $name (use [a-z0-9_])"
  modules="$modules $name"
done

# Remove o que só faz sentido com arquivos separados: diretivas do shellcheck,
# source entre módulos e os guards por módulo. O guard dá "return" e, no bundle,
# encerraria o arquivo inteiro se o módulo já tivesse sido carregado de outro lugar.
strip() {
  # shellcheck disable=SC2016
  sed -e '/^# shellcheck shell=bash$/d' \
    -e '/^# shellcheck source=/d' \
    -e '/^source "\$(dirname "\${BASH_SOURCE\[0\]}")\/[a-z0-9_]*\.sh"$/d' \
    -e '/^\[\[ -n "\${__SHKIT_[A-Z0-9_]*_LOADED:-}" \]\] && return 0$/d' \
    "$1"
}

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

{
  printf '# shellcheck shell=bash\n'
  printf '# shkit %s, gerado por scripts/build.sh do repo shkit (github.com/renatoadorno/shkit).\n' "$version"
  printf '# Não edite à mão. Scripts carregam com o cabeçalho do README, que instala a versão que falta.\n\n'
  # Carregar de novo a mesma versão não faz nada; outra versão por cima (o cabeçalho, depois
  # de instalar uma mais nova) recarrega tudo.
  # shellcheck disable=SC2016
  printf '[[ "${__SHKIT_BUNDLE_LOADED:-}" == "%s" ]] && return 0\n' "$version"
  printf '__SHKIT_BUNDLE_LOADED="%s"\n\n' "$version"
  printf 'SHKIT_VERSION="%s"\n' "$version"
  printf '__SHKIT_MODULES="%s "\n' "$modules"
  printf '\n# --- core ---\n'
  strip "$ROOT/src/core.sh"
  for file in "$ROOT"/lib/*.sh; do
    printf '\n# --- %s ---\n' "$(basename "$file" .sh)"
    strip "$file"
  done
  cat <<'EOF'

# --- use ---
# No bundle todos os módulos já estão carregados: shkit::use só confere se o módulo existe.
shkit::use() {
  local mod
  for mod in "$@"; do
    if [[ "$__SHKIT_MODULES" != *" $mod "* ]]; then
      printf 'shkit: módulo não encontrado: %s\n' "$mod" >&2
      return 1
    fi
  done
}
EOF
} >"$tmp"

# Travas: nenhum source pode sobrar e só o guard do próprio bundle pode dar return.
if grep -nE '^[[:space:]]*(source|\.)[[:space:]]' "$tmp" >&2; then
  fail "o bundle ainda tem source (acima): módulo dependendo de arquivo externo"
fi
guards="$(grep -c '^\[\[ .* && return 0$' "$tmp" || true)"
[[ "$guards" == 1 ]] || fail "esperado 1 guard com return no bundle, achei $guards"
bash -n "$tmp" || fail "o bundle tem erro de sintaxe"

mkdir -p "$(dirname "$out")"
chmod 0644 "$tmp"
mv "$tmp" "$out"
printf 'build: shkit %s ->%s em %s\n' "$version" "$modules" "$out" >&2

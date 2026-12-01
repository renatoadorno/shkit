#!/usr/bin/env bash
# Instala o shkit em ~/.local/lib/shkit (SHKIT_HOME troca o destino).
#
#   curl -fsSL https://github.com/renatoadorno/shkit/releases/latest/download/install.sh | bash
#   curl -fsSL https://github.com/renatoadorno/shkit/releases/download/v0.4.0/install.sh | bash -s -- 0.4.0
#   ./install.sh --bundle dist/shkit.sh      bundle gerado no repo (make install)
#
# Da release, baixa o shkit.sh e o SHA256SUMS e confere o sha256. Com o gh logado, confere
# também a atestação de proveniência feita pelo workflow de release: SHKIT_VERIFY=auto (padrão),
# require (falha sem o gh logado) ou off.
#
# Versão instalada não muda: reinstalar com outro conteúdo falha, e FORCE=1 sobrescreve (só
# para versão que nunca foi publicada). Depois de instalar, os links apontam para a maior versão:
#   <SHKIT_HOME>/0.4.0/shkit.sh
#   <SHKIT_HOME>/0 -> 0.4.0               maior versão da major 0: o caminho que os scripts carregam
#   <SHKIT_HOME>/shkit.sh -> 0/shkit.sh   maior major, para uso interativo
#
# Tudo roda dentro de main, chamada na última linha: um download cortado não executa metade.
set -euo pipefail

SHKIT_REPO="renatoadorno/shkit"
VERSION_RE='^[0-9]+\.[0-9]+\.[0-9]+$'
INSTALL_TMP=""

say() { printf 'shkit: %s\n' "$*" >&2; }

die() {
  say "$*"
  exit 1
}

usage() {
  printf '%s\n' \
    "Uso: install.sh [X.Y.Z]             instala da release no GitHub (sem versão: a última)" \
    "     install.sh --bundle ARQUIVO    instala um bundle local (make install)" >&2
}

# fetch URL DESTINO
fetch() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 2 -o "$2" "$1"
  elif command -v wget >/dev/null 2>&1; then
    wget -q -O "$2" "$1"
  else
    die "precisa de curl ou wget para baixar"
  fi
}

# Imprime só o hash.
sha256_of() {
  local out
  if command -v sha256sum >/dev/null 2>&1; then
    out="$(sha256sum "$1")"
  elif command -v shasum >/dev/null 2>&1; then
    out="$(shasum -a 256 "$1")"
  else
    die "precisa de sha256sum ou shasum para conferir o download"
  fi
  printf '%s\n' "${out%% *}"
}

# sum_for SHA256SUMS NOME: o hash listado para NOME.
sum_for() {
  local sum name
  while read -r sum name; do
    if [[ "${name#\*}" == "$2" ]]; then
      printf '%s\n' "$sum"
      return 0
    fi
  done <"$1"
  return 1
}

# A versão gravada no bundle pelo build.
bundle_version() {
  local line re='^SHKIT_VERSION="([0-9]+\.[0-9]+\.[0-9]+)"$'
  while IFS= read -r line; do
    if [[ "$line" =~ $re ]]; then
      printf '%s\n' "${BASH_REMATCH[1]}"
      return 0
    fi
  done <"$1"
  return 1
}

# verify_provenance ARQUIVO TAG
verify_provenance() {
  local mode="${SHKIT_VERIFY:-auto}" out
  case "$mode" in
    off) return 0 ;;
    auto | require) ;;
    *) die "SHKIT_VERIFY inválido: $mode (use auto, require ou off)" ;;
  esac
  if ! command -v gh >/dev/null 2>&1 || ! gh auth status --hostname github.com >/dev/null 2>&1; then
    [[ "$mode" == require ]] && die "SHKIT_VERIFY=require precisa do gh logado (gh auth login ou GH_TOKEN)"
    say "proveniência não conferida: sem o gh logado (o sha256 confere)"
    return 0
  fi
  if ! out="$(gh attestation verify "$1" --repo "$SHKIT_REPO" \
    --signer-workflow "$SHKIT_REPO/.github/workflows/release.yml" \
    --source-ref "refs/tags/$2" 2>&1)"; then
    printf '%s\n' "$out" >&2
    die "a atestação de proveniência do shkit.sh não confere com o workflow de release da $2"
  fi
  say "proveniência conferida: gerado pelo workflow de release da $2"
}

# Lista as versões instaladas em ordem crescente.
installed_versions() {
  local path v
  for path in "$1"/*/shkit.sh; do
    v="${path%/shkit.sh}"
    v="${v##*/}"
    if [[ "$v" =~ $VERSION_RE && -f "$path" ]]; then
      printf '%s\n' "$v"
    fi
  done | sort -t. -k1,1n -k2,2n -k3,3n
}

# link_to ALVO LINK: troca o link só se ele aponta para outro lugar.
link_to() {
  if [[ -e "$2" && ! -L "$2" ]]; then
    die "$2 existe e não é um link: mova-o para o shkit poder apontar a versão"
  fi
  [[ "$(readlink "$2" 2>/dev/null)" == "$1" ]] || ln -sfn "$1" "$2"
}

# Cada major aponta para a maior versão dela; shkit.sh para a maior major.
update_links() {
  local home="$1" list v prev=""
  list="$(installed_versions "$home")"
  [[ -n "$list" ]] || return 0
  while IFS= read -r v; do
    if [[ -n "$prev" && "${prev%%.*}" != "${v%%.*}" ]]; then
      link_to "$prev" "$home/${prev%%.*}"
    fi
    prev="$v"
  done <<<"$list"
  link_to "$prev" "$home/${prev%%.*}"
  link_to "${prev%%.*}/shkit.sh" "$home/shkit.sh"
}

# install_bundle ARQUIVO VERSÃO
install_bundle() {
  local file="$1" version="$2" home major target tmp
  home="${SHKIT_HOME:-$HOME/.local/lib/shkit}"
  major="${version%%.*}"
  target="$home/$version/shkit.sh"

  if [[ -f "$target" ]] && cmp -s "$file" "$target"; then
    say "a $version já estava instalada em $target"
  else
    if [[ -f "$target" ]]; then
      [[ "${FORCE:-0}" == 1 ]] ||
        die "a $version já está instalada com outro conteúdo em $target. Versão publicada não muda: confira de onde veio esse arquivo. FORCE=1 sobrescreve (só para versão que nunca foi publicada)."
      say "sobrescrevendo a $version (FORCE=1)"
    fi
    mkdir -p "$home/$version"
    # Cópia na mesma pasta e mv: quem carrega o arquivo nunca vê um pedaço dele.
    tmp="$home/$version/.shkit.sh.$$"
    cp "$file" "$tmp"
    chmod 0644 "$tmp"
    mv -f "$tmp" "$target"
    say "shkit $version instalado em $target"
  fi

  update_links "$home"
  say "$home/$major/shkit.sh -> $(readlink "$home/$major")"
}

main() {
  local version="" bundle="" base url got expected actual
  case "${1:-}" in
    -h | --help)
      usage
      return 0
      ;;
    --bundle)
      [[ -n "${2:-}" ]] || {
        usage
        exit 2
      }
      bundle="$2"
      ;;
    "") ;;
    *) version="${1#v}" ;;
  esac

  if [[ -n "$bundle" ]]; then
    [[ -f "$bundle" ]] || die "bundle não encontrado: $bundle"
    got="$(bundle_version "$bundle")" || die "$bundle não é um bundle do shkit: falta a linha SHKIT_VERSION"
    install_bundle "$bundle" "$got"
    return 0
  fi

  if [[ -n "$version" ]]; then
    [[ "$version" =~ $VERSION_RE ]] || die "versão inválida: '$1' (use X.Y.Z)"
  fi
  base="${SHKIT_RELEASES:-https://github.com/$SHKIT_REPO/releases}"
  if [[ -n "$version" ]]; then
    url="$base/download/v$version"
  else
    url="$base/latest/download"
  fi

  INSTALL_TMP="$(mktemp -d)"
  trap 'rm -rf "$INSTALL_TMP"' EXIT
  say "baixando de $url"
  fetch "$url/shkit.sh" "$INSTALL_TMP/shkit.sh" ||
    die "não consegui baixar $url/shkit.sh: confira a versão em https://github.com/$SHKIT_REPO/releases"
  fetch "$url/SHA256SUMS" "$INSTALL_TMP/SHA256SUMS" || die "não consegui baixar $url/SHA256SUMS"

  expected="$(sum_for "$INSTALL_TMP/SHA256SUMS" shkit.sh)" || die "o SHA256SUMS da release não lista o shkit.sh"
  actual="$(sha256_of "$INSTALL_TMP/shkit.sh")"
  [[ "$actual" == "$expected" ]] ||
    die "o sha256 do shkit.sh não confere: a release lista $expected, o download tem $actual"

  got="$(bundle_version "$INSTALL_TMP/shkit.sh")" || die "o shkit.sh da release não tem a linha SHKIT_VERSION"
  [[ -z "$version" || "$got" == "$version" ]] || die "a release v$version trouxe o shkit $got"

  verify_provenance "$INSTALL_TMP/shkit.sh" "v$got"
  install_bundle "$INSTALL_TMP/shkit.sh" "$got"
}

main "$@"

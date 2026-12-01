# shellcheck shell=bash
# Funções comuns aos testes, carregadas pelo run.sh antes dos *_test.sh.

sha256_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$@"
  else
    shasum -a 256 "$@"
  fi
}

# fake_bundle VERSÃO SAÍDA: o bundle do repo com outra versão gravada.
fake_bundle() {
  local version="$1" out="$2" cur content from to
  read -r cur <"$ROOT/VERSION"
  "$BASH" "$ROOT/scripts/build.sh" "$out.build" 2>/dev/null
  content="$(<"$out.build")"
  rm -f "$out.build"
  from="\"$cur\""
  to="\"$version\""
  printf '%s\n' "${content//"$from"/$to}" >"$out"
}

# fake_release RAIZ VERSÃO: release no formato de URL do GitHub, servida por file://.
# RAIZ/download/vX.Y.Z/{shkit.sh,install.sh,SHA256SUMS}, e RAIZ/latest/download com a mesma.
fake_release() {
  local base="$1" version="$2" dir
  dir="$base/download/v$version"
  mkdir -p "$dir" "$base/latest"
  fake_bundle "$version" "$dir/shkit.sh"
  cp "$ROOT/install.sh" "$dir/install.sh"
  (cd "$dir" && sha256_file shkit.sh install.sh >SHA256SUMS)
  rm -rf "$base/latest/download"
  cp -R "$dir" "$base/latest/download"
}

# Versão carregada pelo arquivo, num bash novo.
loaded_version() {
  # shellcheck disable=SC2016
  "$BASH" -c 'source "$1" && shkit::version' _ "$1"
}

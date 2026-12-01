# shellcheck shell=bash
# shellcheck disable=SC2016  # valores com $ em aspas simples, de propósito

dotenv_setup() {
  source "$ROOT/lib/dotenv.sh"
  TMPD="$(mktemp -d)"
  trap 'rm -rf "$TMPD"' EXIT
  F="$TMPD/.env"
}

# GNU primeiro: o stat -f do GNU (sistema de arquivos) aceita '%Lp' e imprime lixo com saída 0.
file_mode() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"
}

test_dotenv_set_creates_0600() {
  dotenv_setup
  dotenv::set "$F" API_KEY abc
  assert_eq "$(cat "$F")" "API_KEY='abc'"
  assert_eq "$(file_mode "$F")" 600
}

node_has_parse_env() {
  command -v node >/dev/null 2>&1 &&
    [[ "$(node -p 'typeof require("node:util").parseEnv' 2>/dev/null)" == function ]]
}

# O mesmo texto volta pelo dotenv::get, pelo source do shell e pelo parser do Node.
# O phpdotenv (Laravel) segue a mesma regra de aspas: conferido no EntryParser do v5.
test_dotenv_portable_values_roundtrip() {
  dotenv_setup
  local v node=0
  if node_has_parse_env; then node=1; else printf '    (node sem util.parseEnv: parte do Node pulada)\n' >&2; fi
  for v in "simples" "com espaço" "  pontas  " "aspa'simples" "it's ok" \
    'dólar $HOME e "dupla"' 'barra\n e \t' "a=b=c" "#hash" ""; do
    dotenv::set "$F" K "$v"
    assert_eq "$(dotenv::get "$F" K)" "$v"
    # shellcheck source=/dev/null
    assert_eq "$(source "$F"; printf '%s' "$K")" "$v"
    if [[ $node == 1 ]]; then
      node "$ROOT/test/fixtures/parse_env.mjs" "$F" K "$v"
    fi
  done
}

test_dotenv_format_by_content() {
  dotenv_setup
  dotenv::set "$F" A 'sem aspa $x'
  dotenv::set "$F" B "it's"
  assert_eq "$(cat "$F")" $'A=\'sem aspa $x\'\nB="it\'s"'
}

test_dotenv_rejects_unportable_values() {
  dotenv_setup
  printf 'K=antes\n' >"$F"
  local v status err
  for v in "aspa' e \$x" "aspa' e \"" "aspa' e \\" "aspa' e \`" $'linha1\nlinha2'; do
    status=0
    err="$(dotenv::set "$F" K "$v" 2>&1)" || status=$?
    assert_eq "$status" 3
    assert_contains "$err" "não há formato que shell, Node e PHP leiam igual"
  done
  assert_eq "$(cat "$F")" "K=antes"
  assert_fails dotenv::set "$TMPD/novo.env" K $'a\nb' 2>/dev/null
  [[ ! -e "$TMPD/novo.env" ]]
}

test_dotenv_get_rejects_shell_escape() {
  dotenv_setup
  printf "K='it'\\\\''s'\n" >"$F"
  assert_eq "$(cat "$F")" "K='it'\\''s'"
  assert_fails dotenv::get "$F" K
}

test_dotenv_set_replaces_in_place() {
  dotenv_setup
  printf '# topo\nA=1\nB=2\nA=velho\nC=3' >"$F"
  dotenv::set "$F" A novo
  assert_eq "$(cat "$F")" $'# topo\nA=\'novo\'\nB=2\nC=3'
}

test_dotenv_set_keeps_mode_and_symlink() {
  dotenv_setup
  printf 'X=1\n' >"$TMPD/real.env"
  chmod 640 "$TMPD/real.env"
  ln -s "$TMPD/real.env" "$F"
  dotenv::set "$F" Y 2
  [[ -L "$F" ]]
  assert_eq "$(file_mode "$TMPD/real.env")" 640
  assert_eq "$(cat "$TMPD/real.env")" $'X=1\nY=\'2\''
}

test_dotenv_get_formats() {
  dotenv_setup
  printf 'PLAIN=abc\nDQ="x y"\nDQ_ESC="a\\"b"\nSQ=\x27q\x27\nDUP=1\nDUP=2\n' >"$F"
  assert_eq "$(dotenv::get "$F" PLAIN)" abc
  assert_eq "$(dotenv::get "$F" DQ)" "x y"
  assert_eq "$(dotenv::get "$F" SQ)" q
  assert_eq "$(dotenv::get "$F" DUP)" 2
  assert_fails dotenv::get "$F" DQ_ESC
  assert_fails dotenv::get "$F" NOPE
  assert_fails dotenv::get "$TMPD/nao-existe" PLAIN
}

test_dotenv_key_is_not_regex() {
  dotenv_setup
  printf 'AXB=1\n' >"$F"
  local status=0
  dotenv::get "$F" "A.B" 2>/dev/null || status=$?
  assert_eq "$status" 2
  status=0
  dotenv::set "$F" "A.B" x 2>/dev/null || status=$?
  assert_eq "$status" 2
  assert_eq "$(cat "$F")" "AXB=1"
}

test_dotenv_exposed() {
  dotenv_setup
  assert_fails dotenv::exposed "$F"
  git -C "$TMPD" init -q
  dotenv::exposed "$F"
  printf '.env\n' >"$TMPD/.gitignore"
  assert_fails dotenv::exposed "$F"
}

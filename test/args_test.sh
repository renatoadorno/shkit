# shellcheck shell=bash

# Roda um script real em modo estrito: $1 = declarações, o resto = linha de comando.
# Imprime cada ARG_* como NOME=valor e os itens de ARGS_REST, um por linha.
run_args() {
  local decl="$1"
  shift
  # shellcheck disable=SC2016
  "$BASH" -c '
    set -euo pipefail
    source "$1/lib/args.sh"
    args::program demo
    eval "$2"
    shift 2
    args::parse "$@"
    for v in ${!ARG_*}; do printf "%s=%s\n" "$v" "${!v}"; done
    printf "REST_COUNT=%s\n" "${#ARGS_REST[@]}"
    for r in ${ARGS_REST[@]+"${ARGS_REST[@]}"}; do printf "REST=%s\n" "$r"; done
  ' _ "$ROOT" "$decl" "$@" 2>&1
}

SPEC_BASIC='
  args::description "Publica o site"
  args::flag   "-v|--verbose"     "Mostra mais detalhes"
  args::flag   "-q|--quiet"       "Silencioso"
  args::option "-e|--env" ENV     "Ambiente" --default homolog --choices "homolog prod"
  args::option "--name" NAME      "Nome"
  args::positional arquivo        "Arquivo de entrada"
  args::positional destino        "Destino" --default s3
'

test_args_defaults() {
  local out
  out="$(run_args "$SPEC_BASIC" site.zip)"
  assert_contains "$out" "ARG_VERBOSE=0"
  assert_contains "$out" "ARG_ENV=homolog"
  assert_contains "$out" "ARG_NAME="
  assert_contains "$out" "ARG_ARQUIVO=site.zip"
  assert_contains "$out" "ARG_DESTINO=s3"
  assert_contains "$out" "REST_COUNT=0"
}

test_args_value_forms() {
  local form out
  for form in "--env prod" "--env=prod" "-e prod" "-eprod"; do
    # shellcheck disable=SC2086
    out="$(run_args "$SPEC_BASIC" $form x)"
    assert_contains "$out" "ARG_ENV=prod"
  done
}

test_args_flags_and_cluster() {
  local out
  out="$(run_args "$SPEC_BASIC" -vq x)"
  assert_contains "$out" "ARG_VERBOSE=1"
  assert_contains "$out" "ARG_QUIET=1"
  out="$(run_args "$SPEC_BASIC" -veprod x)"
  assert_contains "$out" "ARG_VERBOSE=1"
  assert_contains "$out" "ARG_ENV=prod"
}

test_args_positionals_and_options_mixed() {
  local out
  out="$(run_args "$SPEC_BASIC" a.zip --verbose b)"
  assert_contains "$out" "ARG_ARQUIVO=a.zip"
  assert_contains "$out" "ARG_DESTINO=b"
  assert_contains "$out" "ARG_VERBOSE=1"
}

test_args_value_may_start_with_dash() {
  local out
  out="$(run_args "$SPEC_BASIC" --name -x arq)"
  assert_contains "$out" "ARG_NAME=-x"
}

test_args_double_dash_ends_options() {
  local out
  out="$(run_args "$SPEC_BASIC" -- -arquivo-com-traco)"
  assert_contains "$out" "ARG_ARQUIVO=-arquivo-com-traco"
  assert_contains "$out" "ARG_VERBOSE=0"
}

test_args_rest_keeps_spaces() {
  local out
  out="$(run_args 'args::positional cmd "Comando"; args::rest extras "Extras"' ls "a b" -- -l)"
  assert_contains "$out" "ARG_CMD=ls"
  assert_contains "$out" "REST_COUNT=2"
  assert_contains "$out" "REST=a b"
  assert_contains "$out" "REST=-l"
}

test_args_help() {
  local out status=0
  out="$(run_args "$SPEC_BASIC" --help)" || status=$?
  assert_eq "$status" 0
  assert_contains "$out" "Publica o site"
  assert_contains "$out" "Uso: demo [opções] <arquivo> [destino]"
  assert_contains "$out" $'\nArgumentos:\n  arquivo          Arquivo de entrada\n  destino          Destino (padrão: s3)\n'
  assert_contains "$out" $'\nOpções:\n  -v, --verbose    Mostra mais detalhes\n'
  assert_contains "$out" "  -e, --env ENV    Ambiente (padrão: homolog) (valores: homolog, prod)"
  assert_contains "$out" "      --name NAME  Nome"
  assert_contains "$out" "  -h, --help       Mostra esta ajuda"
  assert_fails grep -q "ARG_" <<<"$out"
}

test_args_help_short_and_required() {
  local out status=0
  out="$(run_args 'args::option "--region" REGION "Região" --required' -h)" || status=$?
  assert_eq "$status" 0
  assert_contains "$out" "--region REGION  Região (obrigatório)"
  assert_fails grep -q "Argumentos:" <<<"$out"
}

# Erros de uso: saída 2, mensagem e a dica do --help.
assert_usage_error() {
  local expected="$1" out status=0
  shift
  out="$(run_args "$@")" || status=$?
  assert_eq "$status" 2
  assert_contains "$out" "[erro] $expected"
  assert_contains "$out" "Use 'demo --help' para ver as opções."
}

test_args_usage_errors() {
  assert_usage_error "opção desconhecida: --nope" "$SPEC_BASIC" --nope x
  assert_usage_error "opção desconhecida: -z" "$SPEC_BASIC" -z x
  assert_usage_error "a opção --name precisa de um valor" "$SPEC_BASIC" x --name
  assert_usage_error "a opção -e precisa de um valor" "$SPEC_BASIC" x -e
  assert_usage_error "a opção --verbose não aceita valor" "$SPEC_BASIC" --verbose=1 x
  assert_usage_error "falta o argumento <arquivo>" "$SPEC_BASIC"
  assert_usage_error "argumento a mais: c" "$SPEC_BASIC" a b c
  assert_usage_error "valor inválido para --env: 'dev' (use: homolog, prod)" "$SPEC_BASIC" --env dev x
  assert_usage_error "a opção --region é obrigatória" 'args::option "--region" REGION "Região" --required'
}

test_args_spec_errors() {
  local out status
  for decl in \
    'args::flag "verbose" "x"' \
    'args::flag "-v" "x"' \
    'args::flag "-h|--hide" "x"' \
    'args::flag "--help" "x"' \
    'args::flag "--a" "x"; args::flag "--a" "y"' \
    'args::option "--env" ENV "x" --default' \
    'args::option "--env" ENV "x" --bogus' \
    'args::positional "Nome" "x"' \
    'args::positional a "x" --optional; args::positional b "y"'; do
    status=0
    out="$(run_args "$decl")" || status=$?
    assert_eq "$status" 1
    assert_contains "$out" "args: "
  done
}

test_args_reset() {
  source "$ROOT/lib/args.sh"
  args::flag "--verbose" "x"
  args::reset
  assert_eq "${#__ARGS_LONG[@]}" 0
  args::flag "--verbose" "x"
  assert_eq "${#__ARGS_LONG[@]}" 1
}

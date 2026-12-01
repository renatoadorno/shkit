# shellcheck shell=bash
# Entrada por here-string: roda no shell atual, então a variável lida fica visível.

test_prompt_ask_reads_value() {
  source "$ROOT/lib/prompt.sh"
  local NAME=""
  prompt::ask NAME "Nome:" <<<"renato"
  assert_eq "$NAME" "renato"
}

# Espaço nas pontas sai (valor colado de painel costuma vir com sobra); barra e espaço do meio ficam.
test_prompt_ask_trims_edges_keeps_backslash() {
  source "$ROOT/lib/prompt.sh"
  local V=""
  prompt::ask V "V:" <<<'  a\b c  '
  assert_eq "$V" 'a\b c'
}

test_prompt_ask_empty_uses_default() {
  source "$ROOT/lib/prompt.sh"
  local ENVIRONMENT=""
  prompt::ask ENVIRONMENT "Ambiente:" homolog <<<""
  assert_eq "$ENVIRONMENT" "homolog"
}

test_prompt_ask_eof_fails() {
  source "$ROOT/lib/prompt.sh"
  local V="antes" status=0
  prompt::ask V "V:" padrao </dev/null || status=$?
  assert_eq "$status" 1
  assert_eq "$V" "antes"
}

test_prompt_ask_last_line_without_newline() {
  source "$ROOT/lib/prompt.sh"
  local V=""
  prompt::ask V "V:" < <(printf 'sem-quebra')
  assert_eq "$V" "sem-quebra"
}

test_prompt_invalid_var() {
  source "$ROOT/lib/prompt.sh"
  local status=0 err
  err="$(prompt::ask "1abc" "x" <<<"v" 2>&1)" || status=$?
  assert_eq "$status" 2
  assert_contains "$err" "nome de variável inválido: 1abc"
}

test_prompt_secret() {
  source "$ROOT/lib/prompt.sh"
  local TOKEN=""
  prompt::secret TOKEN "Token:" <<<"s3cr3t"
  assert_eq "$TOKEN" "s3cr3t"
  prompt::secret TOKEN "Token:" "atual" <<<""
  assert_eq "$TOKEN" "atual"
}

test_prompt_secret_eof_fails() {
  source "$ROOT/lib/prompt.sh"
  local T="" status=0
  prompt::secret T "T:" </dev/null || status=$?
  assert_eq "$status" 1
  assert_eq "$T" ""
}

test_prompt_confirm() {
  source "$ROOT/lib/prompt.sh"
  local answer
  for answer in s S sim y Yes; do
    prompt::confirm "Ok?" <<<"$answer"
  done
  for answer in n N "" nao x; do
    assert_fails prompt::confirm "Ok?" <<<"$answer"
  done
  assert_fails prompt::confirm "Ok?" </dev/null
}

# \001/\002 só fazem sentido para o readline (read -e); no read -p comum saem crus no terminal.
test_prompt_label_readline_markers_only_with_readline() {
  source "$ROOT/lib/prompt.sh"
  ui::color on
  local plain readline
  plain="$(prompt::_label "Ok?" "[s/N]")"
  readline="$(prompt::_label "Ok?" "[s/N]" 1)"
  assert_eq "$plain" $'\033[1mOk?\033[0m \033[2m[s/N]\033[0m '
  assert_eq "$readline" $'\001\033[1m\002Ok?\001\033[0m\002 \001\033[2m\002[s/N]\001\033[0m\002 '
  ui::color off
  assert_eq "$(prompt::_label "Ok?" "[s/N]" 1)" "Ok? [s/N] "
}

# Só o prompt::ask usa readline; as outras não podem pedir os marcadores.
test_prompt_only_ask_uses_readline_label() {
  assert_eq "$(grep -c '_label .* 1)' "$ROOT/lib/prompt.sh")" 1
  assert_eq "$(grep -c 'read -e .*_label .* 1)' "$ROOT/lib/prompt.sh")" 1
}

test_prompt_pause_consumes_one_line() {
  source "$ROOT/lib/prompt.sh"
  local V=""
  {
    prompt::pause
    prompt::ask V "V:"
  } < <(printf '\nsegunda\n')
  assert_eq "$V" "segunda"
}

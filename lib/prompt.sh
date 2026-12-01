# shellcheck shell=bash
# Leitura interativa: pergunta, segredo, confirmação e pausa.
# A pergunta só aparece quando a entrada é um terminal (comportamento do read -p);
# com entrada redirecionada, as funções só leem.
# SHKIT_PROMPT_PREFIX vai antes de cada pergunta (o wizard usa dois espaços).

[[ -n "${__SHKIT_PROMPT_LOADED:-}" ]] && return 0
__SHKIT_PROMPT_LOADED=1

# shellcheck source=lib/ui.sh
source "$(dirname "${BASH_SOURCE[0]}")/ui.sh"

prompt::_check_var() {
  local re='^[A-Za-z_][A-Za-z0-9_]*$'
  [[ "${1:-}" =~ $re ]] && return 0
  printf 'prompt: nome de variável inválido: %s\n' "${1:-}" >&2
  return 2
}

# Código de estilo para o prompt. Com readline (read -e, $2 = 1) os códigos vão entre
# \001 e \002, para ele calcular a posição do cursor; sem readline esses bytes sairiam crus.
prompt::_sgr() {
  [[ "$__SHKIT_UI_COLOR" == 1 ]] || return 0
  if [[ "${2:-0}" == 1 ]]; then
    printf '\001\033[%sm\002' "$1"
  else
    printf '\033[%sm' "$1"
  fi
}

# Uso: prompt::_label "Pergunta" ["dica"] [readline: 0|1]
prompt::_label() {
  local question="$1" hint="${2:-}" rl="${3:-0}" label
  label="${SHKIT_PROMPT_PREFIX-}$(prompt::_sgr 1 "$rl")$question$(prompt::_sgr 0 "$rl")"
  [[ -z "$hint" ]] || label="$label $(prompt::_sgr 2 "$rl")$hint$(prompt::_sgr 0 "$rl")"
  printf '%s ' "$label"
}

# Lê um valor visível para a variável VAR. Enter vazio usa o padrão, mostrado entre colchetes.
# Retorna 1 em fim de entrada (Ctrl-D) sem nada digitado.
# Uso: prompt::ask VAR "Pergunta" [padrão]
prompt::ask() {
  local var="${1:-}" question="${2:-}" default="${3-}" input="" hint="" rc=0
  prompt::_check_var "$var" || return 2
  [[ -z "$default" ]] || hint="[$default]"
  read -e -r -p "$(prompt::_label "$question" "$hint" 1)" input || rc=1
  if [[ $rc == 1 && -z "$input" ]]; then
    return 1
  fi
  [[ -n "$input" ]] || input="$default"
  printf -v "$var" '%s' "$input"
}

# Como prompt::ask, com a digitação oculta. O padrão não é exibido.
# Uso: prompt::secret VAR "Pergunta" [padrão]
prompt::secret() {
  local var="${1:-}" question="${2:-}" default="${3-}" input="" hint="" rc=0
  prompt::_check_var "$var" || return 2
  [[ -z "$default" ]] || hint="[Enter mantém o atual]"
  read -s -r -p "$(prompt::_label "$question" "$hint")" input || rc=1
  # Com -s o Enter não ecoa: a quebra de linha fica por nossa conta.
  [[ ! -t 0 ]] || printf '\n' >&2
  if [[ $rc == 1 && -z "$input" ]]; then
    return 1
  fi
  [[ -n "$input" ]] || input="$default"
  printf -v "$var" '%s' "$input"
}

# Pergunta sim/não com padrão "não". Retorna 0 para s, S, y ou Y.
# Uso: prompt::confirm "Apagar o bucket?" && ...
prompt::confirm() {
  local reply=""
  read -r -p "$(prompt::_label "${1:-Continuar?}" "[s/N]")" reply || true
  [[ "$reply" == [sSyY]* ]]
}

# Espera o Enter. Uso: prompt::pause ["Mensagem"]
prompt::pause() {
  local _discard=""
  read -r -p "$(prompt::_label "${1:-Enter para continuar}")" _discard || true
}

# shellcheck shell=bash
# Argumentos de linha de comando: declare as opções, chame args::parse e leia ARG_<NOME>.
#
#   args::description "Publica o site"
#   args::flag       "-v|--verbose"       "Mostra mais detalhes"
#   args::option     "-e|--env" ENV       "Ambiente" --default homolog --choices "homolog prod"
#   args::option     "--region" REGION    "Região AWS" --required
#   args::positional arquivo              "Arquivo de entrada"
#   args::rest       extras               "Argumentos repassados ao comando"
#   args::parse "$@"
#
# Resultado: ARG_VERBOSE (0 ou 1), ARG_ENV, ARG_REGION, ARG_ARQUIVO e o array ARGS_REST.
# Aceita --opt valor, --opt=valor, -o valor, -ovalor, flags agrupadas (-vq) e -- para encerrar as opções.
# args::parse encerra o script: --help sai com 0 e erro de uso sai com 2.

[[ -n "${__SHKIT_ARGS_LOADED:-}" ]] && return 0
__SHKIT_ARGS_LOADED=1

# shellcheck source=lib/log.sh
source "$(dirname "${BASH_SOURCE[0]}")/log.sh"
# shellcheck source=lib/ui.sh
source "$(dirname "${BASH_SOURCE[0]}")/ui.sh"

# Bash 3.2 não tem array associativo: cada opção é um índice nestes arrays paralelos.
args::reset() {
  __ARGS_PROG=""
  __ARGS_DESC=""
  __ARGS_SHORT=()
  __ARGS_LONG=()
  __ARGS_META=()
  __ARGS_HELP=()
  __ARGS_DEFAULT=()
  __ARGS_REQUIRED=()
  __ARGS_CHOICES=()
  __ARGS_VAR=()
  __ARGS_POS_NAME=()
  __ARGS_POS_HELP=()
  __ARGS_POS_DEFAULT=()
  __ARGS_POS_REQUIRED=()
  __ARGS_POS_VAR=()
  __ARGS_REST_NAME=""
  __ARGS_REST_HELP=""
  __ARGS_IDX=-1
  ARGS_REST=()
}

args::reset

# Nome do programa no --help (padrão: nome do script).
args::program() { __ARGS_PROG="$*"; }

# Texto exibido no topo do --help.
args::description() { __ARGS_DESC="$*"; }

args::_spec_error() {
  printf 'args: %s\n' "$*" >&2
  return 1
}

args::_var_name() {
  local name="${1//-/_}"
  printf 'ARG_%s' "$(printf '%s' "$name" | tr '[:lower:]' '[:upper:]')"
}

args::_add() {
  local spec="$1" meta="$2" help="$3" default="$4" required="$5" choices="$6"
  local first="" second="" part short="" long=""
  local long_re='^--[a-z0-9][a-z0-9-]*$' short_re='^-[a-zA-Z0-9]$'

  IFS='|' read -r first second <<<"$spec"
  for part in "$first" "$second"; do
    if [[ -z "$part" ]]; then
      continue
    elif [[ "$part" =~ $long_re ]]; then
      long="$part"
    elif [[ "$part" =~ $short_re ]]; then
      short="$part"
    else
      args::_spec_error "spec inválida: '$spec' (use \"-e|--env\" ou \"--env\")"
      return 1
    fi
  done
  [[ -n "$long" ]] || { args::_spec_error "spec sem a forma longa: '$spec'"; return 1; }
  if [[ "$long" == --help || "$short" == -h ]]; then
    args::_spec_error "-h e --help são reservados para a ajuda"
    return 1
  fi
  if args::_find_long "$long" || { [[ -n "$short" ]] && args::_find_short "$short"; }; then
    args::_spec_error "opção declarada duas vezes: $spec"
    return 1
  fi

  __ARGS_SHORT+=("$short")
  __ARGS_LONG+=("$long")
  __ARGS_META+=("$meta")
  __ARGS_HELP+=("$help")
  __ARGS_DEFAULT+=("$default")
  __ARGS_REQUIRED+=("$required")
  __ARGS_CHOICES+=("$choices")
  __ARGS_VAR+=("$(args::_var_name "${long#--}")")
}

# Uso: args::flag "-v|--verbose" "Descrição"
args::flag() {
  [[ $# -eq 2 ]] || { args::_spec_error "uso: args::flag SPEC DESCRIÇÃO"; return 1; }
  args::_add "$1" "" "$2" "" 0 ""
}

# Uso: args::option "-e|--env" META "Descrição" [--default V] [--required] [--choices "a b"]
args::option() {
  [[ $# -ge 3 ]] || { args::_spec_error "uso: args::option SPEC META DESCRIÇÃO [atributos]"; return 1; }
  local spec="$1" meta="$2" help="$3" default="" required=0 choices=""
  shift 3
  while (($#)); do
    case "$1" in
      --default | --choices)
        [[ $# -ge 2 ]] || { args::_spec_error "$1 precisa de um valor em $spec"; return 1; }
        if [[ "$1" == --default ]]; then default="$2"; else choices="$2"; fi
        shift 2
        ;;
      --required)
        required=1
        shift
        ;;
      *)
        args::_spec_error "atributo desconhecido em $spec: $1"
        return 1
        ;;
    esac
  done
  [[ -n "$meta" ]] || { args::_spec_error "META vazio em $spec"; return 1; }
  args::_add "$spec" "$meta" "$help" "$default" "$required" "$choices"
}

# Uso: args::positional nome "Descrição" [--optional] [--default V]
args::positional() {
  [[ $# -ge 2 ]] || { args::_spec_error "uso: args::positional NOME DESCRIÇÃO [atributos]"; return 1; }
  local name="$1" help="$2" default="" required=1 name_re='^[a-z][a-z0-9_]*$' n
  shift 2
  while (($#)); do
    case "$1" in
      --optional)
        required=0
        shift
        ;;
      --default)
        [[ $# -ge 2 ]] || { args::_spec_error "--default precisa de um valor em $name"; return 1; }
        default="$2"
        required=0
        shift 2
        ;;
      *)
        args::_spec_error "atributo desconhecido em $name: $1"
        return 1
        ;;
    esac
  done
  [[ "$name" =~ $name_re ]] || { args::_spec_error "nome de argumento inválido: $name (use [a-z0-9_])"; return 1; }
  n=${#__ARGS_POS_NAME[@]}
  if [[ $required == 1 && $n -gt 0 && "${__ARGS_POS_REQUIRED[n - 1]}" == 0 ]]; then
    args::_spec_error "argumento obrigatório '$name' depois de um opcional"
    return 1
  fi
  __ARGS_POS_NAME+=("$name")
  __ARGS_POS_HELP+=("$help")
  __ARGS_POS_DEFAULT+=("$default")
  __ARGS_POS_REQUIRED+=("$required")
  __ARGS_POS_VAR+=("$(args::_var_name "$name")")
}

# Aceita argumentos a mais e guarda em ARGS_REST. Sem isso, argumento a mais é erro.
# Uso: args::rest nome "Descrição"
args::rest() {
  [[ $# -eq 2 ]] || { args::_spec_error "uso: args::rest NOME DESCRIÇÃO"; return 1; }
  __ARGS_REST_NAME="$1"
  __ARGS_REST_HELP="$2"
}

args::_find_long() {
  local i=0
  __ARGS_IDX=-1
  while ((i < ${#__ARGS_LONG[@]})); do
    if [[ "${__ARGS_LONG[i]}" == "$1" ]]; then
      __ARGS_IDX=$i
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

args::_find_short() {
  local i=0
  __ARGS_IDX=-1
  while ((i < ${#__ARGS_SHORT[@]})); do
    if [[ -n "${__ARGS_SHORT[i]}" && "${__ARGS_SHORT[i]}" == "$1" ]]; then
      __ARGS_IDX=$i
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

args::_prog() {
  if [[ -n "$__ARGS_PROG" ]]; then
    printf '%s' "$__ARGS_PROG"
  else
    basename "$0"
  fi
}

# Erro de uso: mensagem, dica do --help e saída com 2.
args::_usage_error() {
  log::error "$*"
  printf "Use '%s --help' para ver as opções.\n" "$(args::_prog)" >&2
  exit 2
}

# Grava o valor da opção de índice __ARGS_IDX, validando --choices.
args::_set() {
  local i=$__ARGS_IDX value="$1" choices
  choices="${__ARGS_CHOICES[i]}"
  if [[ -n "$choices" && " $choices " != *" $value "* ]]; then
    args::_usage_error "valor inválido para ${__ARGS_LONG[i]}: '$value' (use: ${choices// /, })"
  fi
  printf -v "${__ARGS_VAR[i]}" '%s' "$value"
}

args::help() {
  local prog usage="" i=0 n width=0 left suffix
  local -a lefts=() texts=()
  prog="$(args::_prog)"

  usage=" [opções]"
  while ((i < ${#__ARGS_POS_NAME[@]})); do
    if [[ "${__ARGS_POS_REQUIRED[i]}" == 1 ]]; then
      usage="$usage <${__ARGS_POS_NAME[i]}>"
    else
      usage="$usage [${__ARGS_POS_NAME[i]}]"
    fi
    i=$((i + 1))
  done
  [[ -z "$__ARGS_REST_NAME" ]] || usage="$usage [$__ARGS_REST_NAME...]"

  # Coluna da esquerda de argumentos e opções, para alinhar as descrições.
  i=0
  while ((i < ${#__ARGS_POS_NAME[@]})); do
    suffix=""
    [[ -z "${__ARGS_POS_DEFAULT[i]}" ]] || suffix=" (padrão: ${__ARGS_POS_DEFAULT[i]})"
    lefts+=("${__ARGS_POS_NAME[i]}")
    texts+=("${__ARGS_POS_HELP[i]}$suffix")
    i=$((i + 1))
  done
  if [[ -n "$__ARGS_REST_NAME" ]]; then
    lefts+=("$__ARGS_REST_NAME...")
    texts+=("$__ARGS_REST_HELP")
  fi
  n=${#lefts[@]}

  i=0
  while ((i < ${#__ARGS_LONG[@]})); do
    if [[ -n "${__ARGS_SHORT[i]}" ]]; then
      left="${__ARGS_SHORT[i]}, ${__ARGS_LONG[i]}"
    else
      left="    ${__ARGS_LONG[i]}"
    fi
    [[ -z "${__ARGS_META[i]}" ]] || left="$left ${__ARGS_META[i]}"
    suffix=""
    [[ -z "${__ARGS_DEFAULT[i]}" ]] || suffix="$suffix (padrão: ${__ARGS_DEFAULT[i]})"
    [[ "${__ARGS_REQUIRED[i]}" != 1 ]] || suffix="$suffix (obrigatório)"
    [[ -z "${__ARGS_CHOICES[i]}" ]] || suffix="$suffix (valores: ${__ARGS_CHOICES[i]// /, })"
    lefts+=("$left")
    texts+=("${__ARGS_HELP[i]}$suffix")
    i=$((i + 1))
  done
  lefts+=("-h, --help")
  texts+=("Mostra esta ajuda")

  i=0
  while ((i < ${#lefts[@]})); do
    ((${#lefts[i]} <= width)) || width=${#lefts[i]}
    i=$((i + 1))
  done

  [[ -z "$__ARGS_DESC" ]] || printf '%s\n\n' "$__ARGS_DESC"
  printf '%s %s%s\n' "$(ui::bold 'Uso:')" "$prog" "$usage"

  i=0
  while ((i < ${#lefts[@]})); do
    if ((i == 0 && n > 0)); then
      printf '\n%s\n' "$(ui::bold 'Argumentos:')"
    fi
    if ((i == n)); then
      printf '\n%s\n' "$(ui::bold 'Opções:')"
    fi
    printf '  %s  %s\n' "$(ui::cyan "$(printf '%-*s' "$width" "${lefts[i]}")")" "${texts[i]}"
    i=$((i + 1))
  done
}

args::parse() {
  local i arg name value cluster ch
  local -a pos=()

  # Valores iniciais: flag = 0, opção e posicional = padrão (ou vazio).
  i=0
  while ((i < ${#__ARGS_LONG[@]})); do
    if [[ -z "${__ARGS_META[i]}" ]]; then
      printf -v "${__ARGS_VAR[i]}" '%s' 0
    else
      printf -v "${__ARGS_VAR[i]}" '%s' "${__ARGS_DEFAULT[i]}"
    fi
    i=$((i + 1))
  done
  i=0
  while ((i < ${#__ARGS_POS_NAME[@]})); do
    printf -v "${__ARGS_POS_VAR[i]}" '%s' "${__ARGS_POS_DEFAULT[i]}"
    i=$((i + 1))
  done
  ARGS_REST=()

  while (($#)); do
    arg="$1"
    shift
    case "$arg" in
      --)
        if (($#)); then
          pos+=("$@")
        fi
        break
        ;;
      -h | --help)
        args::help
        exit 0
        ;;
      --*=*)
        name="${arg%%=*}"
        value="${arg#*=}"
        args::_find_long "$name" || args::_usage_error "opção desconhecida: $name"
        [[ -n "${__ARGS_META[__ARGS_IDX]}" ]] || args::_usage_error "a opção $name não aceita valor"
        args::_set "$value"
        ;;
      --*)
        args::_find_long "$arg" || args::_usage_error "opção desconhecida: $arg"
        if [[ -z "${__ARGS_META[__ARGS_IDX]}" ]]; then
          args::_set 1
        else
          (($#)) || args::_usage_error "a opção $arg precisa de um valor"
          args::_set "$1"
          shift
        fi
        ;;
      -?*)
        cluster="${arg#-}"
        while [[ -n "$cluster" ]]; do
          ch="-${cluster:0:1}"
          cluster="${cluster:1}"
          if [[ "$ch" == -h ]]; then
            args::help
            exit 0
          fi
          args::_find_short "$ch" || args::_usage_error "opção desconhecida: $ch"
          if [[ -z "${__ARGS_META[__ARGS_IDX]}" ]]; then
            args::_set 1
          elif [[ -n "$cluster" ]]; then
            args::_set "$cluster"
            cluster=""
          else
            (($#)) || args::_usage_error "a opção $ch precisa de um valor"
            args::_set "$1"
            shift
          fi
        done
        ;;
      *)
        pos+=("$arg")
        ;;
    esac
  done

  # Posicionais na ordem declarada; o que sobrar vai para ARGS_REST.
  i=0
  while ((i < ${#__ARGS_POS_NAME[@]})); do
    if ((i < ${#pos[@]})); then
      printf -v "${__ARGS_POS_VAR[i]}" '%s' "${pos[i]}"
    elif [[ "${__ARGS_POS_REQUIRED[i]}" == 1 ]]; then
      args::_usage_error "falta o argumento <${__ARGS_POS_NAME[i]}>"
    fi
    i=$((i + 1))
  done
  while ((i < ${#pos[@]})); do
    [[ -n "$__ARGS_REST_NAME" ]] || args::_usage_error "argumento a mais: ${pos[i]}"
    ARGS_REST+=("${pos[i]}")
    i=$((i + 1))
  done

  local var
  i=0
  while ((i < ${#__ARGS_LONG[@]})); do
    var="${__ARGS_VAR[i]}"
    if [[ "${__ARGS_REQUIRED[i]}" == 1 && -z "${!var:-}" ]]; then
      args::_usage_error "a opção ${__ARGS_LONG[i]} é obrigatória"
    fi
    i=$((i + 1))
  done
}

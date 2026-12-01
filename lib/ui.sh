# shellcheck shell=bash
# Estilização de texto para a saída do script (stdout).
# Cor ligada quando o stdout é terminal. NO_COLOR desliga, FORCE_COLOR liga, NO_COLOR vence.

[[ -n "${__SHKIT_UI_LOADED:-}" ]] && return 0
__SHKIT_UI_LOADED=1

# Uso: ui::color on|off|auto
ui::color() {
  case "${1:-auto}" in
    on) __SHKIT_UI_COLOR=1 ;;
    off) __SHKIT_UI_COLOR=0 ;;
    auto)
      if [[ -n "${NO_COLOR:-}" ]]; then
        __SHKIT_UI_COLOR=0
      elif [[ -n "${FORCE_COLOR:-}" && "${FORCE_COLOR:-}" != 0 ]] || [[ -t 1 ]]; then
        __SHKIT_UI_COLOR=1
      else
        __SHKIT_UI_COLOR=0
      fi
      ;;
    *)
      printf 'ui::color: use on, off ou auto\n' >&2
      return 1
      ;;
  esac
}

ui::color auto

# Aplica estilos a um texto, sem quebra de linha. Para compor: echo "Status: $(ui::green ok)"
# Uso: ui::style "bold red" "texto"
# Estilos: bold dim italic underline red green yellow blue magenta cyan gray
ui::style() {
  local styles="${1:-}" text="${2-}" codes="" style code
  for style in $styles; do
    case "$style" in
      bold) code=1 ;;
      dim) code=2 ;;
      italic) code=3 ;;
      underline) code=4 ;;
      red) code=31 ;;
      green) code=32 ;;
      yellow) code=33 ;;
      blue) code=34 ;;
      magenta) code=35 ;;
      cyan) code=36 ;;
      gray) code=90 ;;
      *)
        printf 'ui::style: estilo desconhecido: %s\n' "$style" >&2
        return 1
        ;;
    esac
    codes="${codes:+$codes;}$code"
  done
  if [[ "$__SHKIT_UI_COLOR" != 1 || -z "$codes" ]]; then
    printf '%s' "$text"
    return 0
  fi
  printf '\033[%sm%s\033[0m' "$codes" "$text"
}

ui::bold()      { ui::style bold "$*"; }
ui::dim()       { ui::style dim "$*"; }
ui::italic()    { ui::style italic "$*"; }
ui::underline() { ui::style underline "$*"; }
ui::red()       { ui::style red "$*"; }
ui::green()     { ui::style green "$*"; }
ui::yellow()    { ui::style yellow "$*"; }
ui::blue()      { ui::style blue "$*"; }
ui::magenta()   { ui::style magenta "$*"; }
ui::cyan()      { ui::style cyan "$*"; }
ui::gray()      { ui::style gray "$*"; }

ui::_repeat() {
  local out="" i=0
  while ((i < $2)); do
    out="$out$1"
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# Título com linha embaixo, precedido de linha em branco.
ui::title() {
  local text="$*"
  printf '\n%s\n%s\n' "$(ui::style 'bold blue' "$text")" "$(ui::style blue "$(ui::_repeat '─' "${#text}")")"
}

# Subtítulo: "› texto", precedido de linha em branco.
ui::subtitle() {
  printf '\n%s\n' "$(ui::style 'bold cyan' "› $*")"
}

# Item de lista: "  • texto".
ui::item() {
  printf '  %s %s\n' "$(ui::style cyan '•')" "$*"
}

# Chave e valor alinhados. Largura da chave: SHKIT_UI_KV_WIDTH (padrão 14).
ui::kv() {
  local key="${1:-}" value="${2-}" width="${SHKIT_UI_KV_WIDTH:-14}" padded
  padded="$(printf '%-*s' "$width" "$key:")"
  printf '  %s %s\n' "$(ui::style dim "$padded")" "$value"
}

# Passo numerado: "[2/5] texto".
# Uso: ui::step 2 5 "Instalando pacotes"
ui::step() {
  local current="${1:-}" total="${2:-}"
  shift 2 || true
  printf '%s %s\n' "$(ui::style 'bold blue' "[$current/$total]")" "$*"
}

# Linha horizontal. Uso: ui::rule [largura]   (padrão 60)
ui::rule() {
  ui::style dim "$(ui::_repeat '─' "${1:-60}")"
  printf '\n'
}

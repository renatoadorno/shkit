# shellcheck shell=bash
# Wizard: guia um humano, etapa por etapa, num procedimento manual (painéis, credenciais,
# segredos de CI, migração). Cada etapa é uma função que começa com wizard::stage.
#
#   etapa_chaves() {
#     wizard::stage "Stripe: chaves de API"
#     wizard::open "https://dashboard.stripe.com/test/apikeys"
#     wizard::step "Copie a Secret key."
#     wizard::ask_secret STRIPE_SECRET_KEY "Cole a secret key:"
#     wizard::save STRIPE_SECRET_KEY
#     wizard::gh_secret STRIPE_SECRET_KEY
#   }
#   wizard::run "Configuração do Stripe" etapa_chaves; exit
#
# WIZARD_ENV_FILE: o .env usado (padrão .env). WIZARD_FROM=N: começa da etapa N.
# Rodar de novo é seguro: wizard::ask oferece o valor já salvo no .env como padrão.

[[ -n "${__SHKIT_WIZARD_LOADED:-}" ]] && return 0
__SHKIT_WIZARD_LOADED=1

# shellcheck source=lib/log.sh
source "$(dirname "${BASH_SOURCE[0]}")/log.sh"
# shellcheck source=lib/ui.sh
source "$(dirname "${BASH_SOURCE[0]}")/ui.sh"
# shellcheck source=lib/os.sh
source "$(dirname "${BASH_SOURCE[0]}")/os.sh"
# shellcheck source=lib/prompt.sh
source "$(dirname "${BASH_SOURCE[0]}")/prompt.sh"
# shellcheck source=lib/dotenv.sh
source "$(dirname "${BASH_SOURCE[0]}")/dotenv.sh"

__WIZARD_INDEX=0
__WIZARD_TOTAL=0
__WIZARD_SAVED=()
__WIZARD_SECRETS=()
__WIZARD_VARS=()
__WIZARD_TODO=()
__WIZARD_ENV_CHECKED=0

wizard::_env_file() { printf '%s' "${WIZARD_ENV_FILE:-.env}"; }

# Limpa a tela para só a etapa atual ficar visível. Sem terminal, não faz nada.
wizard::_clear() {
  [[ -t 1 ]] || return 0
  printf '\033[2J\033[3J\033[H'
}

wizard::say() {
  if [[ -z "$*" ]]; then printf '\n'; else printf '  %s\n' "$*"; fi
}
wizard::step() { printf '  %s %s\n' "$(ui::cyan '•')" "$*"; }
wizard::note() { printf '  %s\n' "$(ui::dim "$*")"; }
wizard::warn() { printf '  %s\n' "$(ui::yellow "⚠ $*")"; }

# Registra algo que ficou para fazer à mão; aparece no resumo final.
wizard::todo() { __WIZARD_TODO+=("$*"); }

# Abre a URL no navegador; se não conseguir, pede para abrir à mão.
wizard::open() {
  local url="${1:-}"
  printf '  %s %s\n' "$(ui::green '↗ abrindo')" "$url"
  os::open "$url" || wizard::warn "não consegui abrir o navegador; abra à mão: $url"
}

wizard::_ask() {
  local reader="$1" key="$2" question="$3" pattern="${4:-}" current=""
  current="$(dotenv::get "$(wizard::_env_file)" "$key" 2>/dev/null)" || current=""
  while :; do
    "$reader" "$key" "$question" "$current" || return 1
    if [[ -z "${!key}" ]]; then
      wizard::warn "valor obrigatório (Ctrl-C sai; rode de novo depois)"
    elif [[ -n "$pattern" && ! "${!key}" =~ $pattern ]]; then
      wizard::warn "formato inválido; esperado: $pattern"
      current=""
    else
      return 0
    fi
  done
}

# Pergunta um valor visível, obrigatório. O valor já salvo no .env vira o padrão (Enter mantém).
# Com REGEX, pergunta de novo até o valor casar. Para valor opcional, use prompt::ask direto.
# Uso: wizard::ask KEY "Pergunta" [REGEX]
wizard::ask() { wizard::_ask prompt::ask "${1:-}" "${2:-${1:-}:}" "${3:-}"; }

# Como wizard::ask, com a digitação oculta.
wizard::ask_secret() { wizard::_ask prompt::secret "${1:-}" "${2:-${1:-}:}" "${3:-}"; }

# Carrega KEY do .env para $KEY: para a etapa que usa valor de uma etapa pulada com WIZARD_FROM.
# Encerra a etapa com erro se a chave não está no .env.
# Uso: wizard::load KEY...
wizard::load() {
  local key value file
  file="$(wizard::_env_file)"
  for key in "$@"; do
    if ! value="$(dotenv::get "$file" "$key" 2>/dev/null)"; then
      log::error "$key não está em $file: rode o wizard de uma etapa anterior (WIZARD_FROM)"
      return 1
    fi
    printf -v "$key" '%s' "$value"
  done
}

wizard::confirm() { prompt::confirm "$@"; }
wizard::pause()   { prompt::pause "$@"; }

# Grava KEY no .env com o valor de $KEY (ou VALUE, se passado).
# Na primeira gravação: sem .env e com .env.example, parte de uma cópia do example; e avisa se
# o .env pode ir para um commit.
# Uso: wizard::save KEY [VALUE]
wizard::save() {
  local key="${1:-}" value file
  file="$(wizard::_env_file)"
  if [[ $# -ge 2 ]]; then value="$2"; else value="${!key-}"; fi
  if [[ $__WIZARD_ENV_CHECKED == 0 ]]; then
    __WIZARD_ENV_CHECKED=1
    if [[ ! -e "$file" && -f "$file.example" ]]; then
      (umask 077 && cp "$file.example" "$file") || return 1
      wizard::note "$file criado a partir de $file.example"
    fi
    if dotenv::exposed "$file"; then
      wizard::warn "$file não está no .gitignore: adicione antes de commitar"
      wizard::todo "adicionar $file ao .gitignore"
    fi
  fi
  printf -v "$key" '%s' "$value"
  local status=0
  dotenv::set "$file" "$key" "$value" 2>/dev/null || status=$?
  if [[ $status == 3 ]]; then
    wizard::warn "$key não foi salvo: o valor tem aspa simples junto de \", \\, \$ ou crase, e não há formato que shell, Node e PHP leiam igual"
    wizard::todo "gravar $key no $file à mão, no formato que o app lê"
    return 0
  fi
  [[ $status == 0 ]] || return "$status"
  __WIZARD_SAVED+=("$key")
  printf '  %s %s → %s\n' "$(ui::green '✓ salvo')" "$key" "$file"
}

# Na primeira gravação no GitHub: confere gh, login e o repo do diretório atual, mostra o repo e
# pede confirmação (gh secret set sobrescreve sem volta). O resultado vale para o resto do run;
# o motivo de não estar pronto fica em __WIZARD_GH_WHY.
__WIZARD_GH_STATE=""
__WIZARD_GH_WHY=""
wizard::_gh_ready() {
  local repo=""
  if [[ -n "$__WIZARD_GH_STATE" ]]; then
    [[ "$__WIZARD_GH_STATE" == ok ]] && return 0
    return 1
  fi
  __WIZARD_GH_STATE=no
  if ! command -v gh >/dev/null 2>&1; then
    __WIZARD_GH_WHY="gh não instalado"
  elif ! gh auth status >/dev/null 2>&1; then
    __WIZARD_GH_WHY="gh sem login (gh auth login)"
  elif ! repo="$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)" || [[ -z "$repo" ]]; then
    __WIZARD_GH_WHY="nenhum repo do GitHub em $PWD"
  elif ! prompt::confirm "Gravar no GitHub Actions do repo $repo?"; then
    __WIZARD_GH_WHY="gravação no $repo recusada"
  else
    __WIZARD_GH_STATE=ok
    return 0
  fi
  return 1
}

# $1 = secret|variable, $2 = nome, $3 = valor
wizard::_gh_set() {
  local kind="$1" name="$2" value="$3" err="" label="GitHub $1 $2"
  if [[ -z "$value" ]]; then
    wizard::warn "$label não gravado: valor vazio"
    wizard::todo "$label (gh $kind set $name)"
    return 0
  fi
  if ! wizard::_gh_ready; then
    wizard::warn "$label não gravado: $__WIZARD_GH_WHY"
    wizard::todo "$label (gh $kind set $name)"
    return 0
  fi
  if [[ "$kind" == secret ]]; then
    err="$(printf '%s' "$value" | gh secret set "$name" 2>&1 >/dev/null)" || {
      wizard::warn "$label não gravado: ${err%%$'\n'*}"
      wizard::todo "$label (gh secret set $name)"
      return 0
    }
    __WIZARD_SECRETS+=("$name")
  else
    err="$(gh variable set "$name" --body "$value" 2>&1 >/dev/null)" || {
      wizard::warn "$label não gravada: ${err%%$'\n'*}"
      wizard::todo "$label (gh variable set $name)"
      return 0
    }
    __WIZARD_VARS+=("$name")
  fi
  printf '  %s %s\n' "$(ui::green '✓ gravado')" "$label"
}

# Grava um secret do GitHub Actions no repo do diretório atual. Sem gh pronto, vira pendência.
# Uso: wizard::gh_secret NAME [VALUE]   (padrão: o valor de $NAME)
wizard::gh_secret() {
  local name="${1:-}" value
  if [[ $# -ge 2 ]]; then value="$2"; else value="${!name-}"; fi
  wizard::_gh_set secret "$name" "$value"
}

# Grava uma variável (não secreta) do GitHub Actions, com as mesmas regras do gh_secret.
# Uso: wizard::gh_var NAME [VALUE]
wizard::gh_var() {
  local name="${1:-}" value
  if [[ $# -ge 2 ]]; then value="$2"; else value="${!name-}"; fi
  wizard::_gh_set variable "$name" "$value"
}

# Abre uma etapa: limpa a tela e mostra o progresso. Primeira linha de toda função de etapa.
wizard::stage() {
  wizard::_clear
  __WIZARD_INDEX=$((__WIZARD_INDEX + 1))
  printf '\n%s\n\n' "$(ui::style 'bold blue' "▸ Etapa $__WIZARD_INDEX/$__WIZARD_TOTAL · $*")"
}

wizard::_banner() {
  wizard::_clear
  printf '\n  %s\n' "$(ui::style 'bold blue' "$1")"
  wizard::note "$__WIZARD_TOTAL etapas · projeto: $PWD · .env: $(wizard::_env_file)"
  printf '\n'
  wizard::note "Você faz a parte manual; o wizard diz exatamente o que fazer e guarda os"
  wizard::note "valores que você copiar. Pode parar com Ctrl-C e rodar de novo depois:"
  wizard::note "os valores já salvos viram o padrão."
  if [[ "$2" -gt 1 ]]; then
    wizard::note "Começando da etapa $2 (WIZARD_FROM)."
  fi
  printf '\n'
  prompt::pause "Pronto para começar?"
}

wizard::_finish() {
  local i=0
  wizard::_clear
  printf '\n  %s\n' "$(ui::style 'bold green' '✓ Concluído')"
  if [[ ${#__WIZARD_SAVED[@]} -gt 0 ]]; then
    wizard::note "salvo em $(wizard::_env_file): ${__WIZARD_SAVED[*]}"
  fi
  if [[ ${#__WIZARD_SECRETS[@]} -gt 0 ]]; then
    wizard::note "GitHub secrets: ${__WIZARD_SECRETS[*]}"
  fi
  if [[ ${#__WIZARD_VARS[@]} -gt 0 ]]; then
    wizard::note "GitHub variables: ${__WIZARD_VARS[*]}"
  fi
  if [[ ${#__WIZARD_TODO[@]} -gt 0 ]]; then
    printf '\n'
    wizard::warn "ainda falta fazer à mão:"
    while ((i < ${#__WIZARD_TODO[@]})); do
      wizard::note "  - ${__WIZARD_TODO[i]}"
      i=$((i + 1))
    done
  fi
  printf '\n'
}

# Entre etapas, com terminal interativo: espera o Enter antes da próxima limpar a tela,
# para o fim da etapa (o "✓ salvo", o resultado do GitHub) ser lido.
wizard::_between() {
  [[ -t 0 && -t 1 ]] || return 0
  printf '\n'
  prompt::pause "Enter para continuar"
}

# Encerra o wizard agora, de propósito: espera longa (TTL, propagação, aprovação de alguém).
# Mostra o resumo, o motivo e como retomar. Sai com 0. Uso: wizard::stop "motivo" [etapa]
# (padrão: retomar da etapa atual).
wizard::stop() {
  local reason="${1:-}" resume="${2:-$__WIZARD_INDEX}"
  ((resume >= 1)) || resume=1
  wizard::_finish
  [[ -z "$reason" ]] || wizard::warn "$reason"
  wizard::say "Para continuar: WIZARD_FROM=$resume $0"
  printf '\n'
  exit 0
}

# Roda as etapas em ordem, com banner no início e resumo no fim.
# WIZARD_CHECK=1 só valida a lista de etapas e imprime, sem perguntar nada.
# Uso: wizard::run "Título" etapa1 etapa2 ...; exit
# O "; exit" na última linha do script garante que o bash leu o arquivo inteiro antes da
# primeira pergunta: editar o script com o wizard aberto não quebra a execução.
wizard::run() {
  local title="${1:-}" from="${WIZARD_FROM:-1}" fn i=0 num_re='^[1-9][0-9]*$'
  shift || true
  if [[ $# -eq 0 ]]; then
    log::error "wizard::run: nenhuma etapa"
    return 2
  fi
  if ! [[ "$from" =~ $num_re ]] || ((from > $#)); then
    log::error "WIZARD_FROM inválido: $from (use de 1 a $#)"
    return 2
  fi
  for fn in "$@"; do
    if ! declare -F "$fn" >/dev/null; then
      log::error "wizard::run: a etapa não é uma função: $fn"
      return 2
    fi
  done

  if [[ "${WIZARD_CHECK:-0}" == 1 ]]; then
    printf 'wizard ok: %s, %s etapas\n' "$title" "$#"
    for fn in "$@"; do
      i=$((i + 1))
      printf '  %s. %s\n' "$i" "$fn"
    done
    return 0
  fi

  __WIZARD_TOTAL=$#
  __WIZARD_INDEX=0
  SHKIT_PROMPT_PREFIX="  "
  wizard::_banner "$title" "$from"

  for fn in "$@"; do
    i=$((i + 1))
    if ((i < from)); then
      __WIZARD_INDEX=$i
      continue
    fi
    "$fn"
    if ((__WIZARD_INDEX != i)); then
      log::error "wizard: a etapa $fn não chamou wizard::stage"
      return 2
    fi
    wizard::_between
  done
  wizard::_finish
}

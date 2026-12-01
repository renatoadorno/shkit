#!/usr/bin/env bash
#
# Configuração do Stripe: guia a criação das chaves de teste e grava no .env e no CI.
# Gerado pela skill shkit:wizard. Rode ./<nome>.sh; WIZARD_FROM=N retoma da etapa N.
# shellcheck disable=SC2329  # as etapas são chamadas pelo wizard::run

set -euo pipefail

# shkit: carrega a lib; se ela faltar ou for antiga, instala a SHKIT_MIN da release no GitHub.
SHKIT_MIN=0.4.0
SHKIT="${SHKIT:-${SHKIT_HOME:-$HOME/.local/lib/shkit}/${SHKIT_MIN%%.*}/shkit.sh}"
# shellcheck source=/dev/null
{ [[ -r "$SHKIT" ]] && source "$SHKIT" && shkit::require_version "$SHKIT_MIN"; } 2>/dev/null || {
  shkit_installer="$(curl -fsSL "https://github.com/renatoadorno/shkit/releases/download/v$SHKIT_MIN/install.sh")" &&
    bash -c "$shkit_installer" install.sh "$SHKIT_MIN" >&2 &&
    source "$SHKIT" && shkit::require_version "$SHKIT_MIN"
} || { echo "shkit $SHKIT_MIN: não consegui instalar (https://github.com/renatoadorno/shkit)" >&2; exit 1; }
shkit::use wizard args

args::description "Configuração do Stripe: guia a criação das chaves de teste e grava no .env e no GitHub Actions. Rode da pasta do projeto; WIZARD_FROM=N retoma da etapa N."
args::parse "$@"

# O .env e o repo do GitHub são os da raiz do projeto (a raiz git do diretório atual).
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"

# ── Etapas: uma função por etapa, e cada uma começa com wizard::stage ─────────

etapa_stripe_chaves() {
  wizard::stage "Stripe: chaves de API"
  wizard::say "Vamos pegar as chaves de teste do Stripe para o .env local e o CI."
  wizard::open "https://dashboard.stripe.com/test/apikeys"
  wizard::step "Na página API keys, copie a Publishable key (começa com pk_test_)."
  wizard::ask STRIPE_PUBLISHABLE_KEY "Cole a publishable key:"
  wizard::step "Clique em 'Reveal test key' na linha Secret key e copie."
  wizard::ask_secret STRIPE_SECRET_KEY "Cole a secret key:"
  wizard::save STRIPE_PUBLISHABLE_KEY
  wizard::save STRIPE_SECRET_KEY
  wizard::gh_secret STRIPE_SECRET_KEY # o CI usa esta
}

# ── Execução: a ordem aqui é a ordem das etapas. O "; exit" fica na última linha ──
wizard::run "Configuração do Stripe" etapa_stripe_chaves; exit

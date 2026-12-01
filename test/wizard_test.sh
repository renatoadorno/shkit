# shellcheck shell=bash
# shellcheck disable=SC2016  # stubs e scripts internos em aspas simples, de propósito
# Roda wizards reais em modo estrito, com stubs de gh e xdg-open que gravam as chamadas.

wizard_setup() {
  WZ="$(mktemp -d)"
  trap 'rm -rf "$WZ"' EXIT
  mkdir -p "$WZ/bin" "$WZ/proj"
  printf '#!/bin/sh\necho "open $*" >>"$GH_CALLS"\n' >"$WZ/bin/xdg-open"
  # GH_MODE: ok (padrão), norepo (diretório sem repo do GitHub) ou fail (gh recusa gravar).
  cat >"$WZ/bin/gh-stub" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "auth status") exit 0 ;;
  "repo view") [ "${GH_MODE:-ok}" = norepo ] && exit 1; echo "dono/app" ;;
  "secret set")
    if [ "${GH_MODE:-ok}" = fail ]; then echo "HTTP 403: Resource not accessible" >&2; exit 1; fi
    echo "secret $3=$(cat)" >>"$GH_CALLS" ;;
  "variable set") echo "variable $3=$5" >>"$GH_CALLS" ;;
esac
EOF
  chmod +x "$WZ/bin/xdg-open" "$WZ/bin/gh-stub"
}

# PATH do sistema sem o gh. No Mac ele vem do Homebrew e /usr/bin:/bin basta; no Ubuntu do CI
# o gh real fica em /usr/bin, e o PATH vira uma pasta com links para tudo de lá menos ele.
system_path_without_gh() {
  if [[ ! -e /usr/bin/gh && ! -e /bin/gh ]]; then
    printf '/usr/bin:/bin\n'
    return 0
  fi
  mkdir -p "$WZ/sys"
  ln -sf /usr/bin/* /bin/* "$WZ/sys/" 2>/dev/null || true
  rm -f "$WZ/sys/gh"
  printf '%s\n' "$WZ/sys"
}

# $1 = corpo do script (etapas + wizard::run). A entrada padrão do wizard vem do stdin do teste.
# GH=1 coloca o stub do gh no PATH. O PATH só tem o necessário, para não achar o gh real.
run_wizard() {
  local body="$1" path
  path="$WZ/bin:$(system_path_without_gh)"
  if [[ "${GH:-0}" == 1 ]]; then
    ln -sf "$WZ/bin/gh-stub" "$WZ/bin/gh"
  else
    rm -f "$WZ/bin/gh"
  fi
  (cd "$WZ/proj" && GH_CALLS="$WZ/calls" PATH="$path" "$BASH" -c '
    set -euo pipefail
    source "$1/shkit.sh"
    shkit::use wizard
    eval "$2"
  ' _ "$ROOT" "$body" 2>&1)
}

STRIPE_WIZARD='
  etapa_chaves() {
    wizard::stage "Stripe: chaves"
    wizard::open "https://example.test/keys"
    wizard::ask PUB "Publishable key:"
    wizard::ask_secret SECRET "Secret key:"
    wizard::save PUB
    wizard::save SECRET
    wizard::gh_secret SECRET
  }
  etapa_webhook() {
    wizard::stage "Stripe: webhook"
    wizard::ask HOOK "Webhook secret:"
    wizard::save HOOK
  }
  wizard::run "Stripe" etapa_chaves etapa_webhook; exit
'

test_wizard_full_run() {
  wizard_setup
  local out
  out="$(GH=1 run_wizard "$STRIPE_WIZARD" <<<$'\npk_1\nsk_1\ns\nwh_1\n')"
  assert_contains "$out" "Stripe"
  assert_contains "$out" "2 etapas · projeto: "
  assert_contains "$out" "▸ Etapa 1/2 · Stripe: chaves"
  assert_contains "$out" "▸ Etapa 2/2 · Stripe: webhook"
  assert_contains "$out" "✓ Concluído"
  assert_contains "$out" "salvo em .env: PUB SECRET HOOK"
  assert_contains "$out" "GitHub secrets: SECRET"
  assert_fails grep -q "ainda falta" <<<"$out"
  assert_eq "$(cat "$WZ/proj/.env")" $'PUB=\'pk_1\'\nSECRET=\'sk_1\'\nHOOK=\'wh_1\''
  assert_eq "$(cat "$WZ/calls")" $'open https://example.test/keys\nsecret SECRET=sk_1'
}

test_wizard_rerun_keeps_saved_values() {
  wizard_setup
  run_wizard "$STRIPE_WIZARD" <<<$'\npk_1\nsk_1\nwh_1\n' >/dev/null
  run_wizard "$STRIPE_WIZARD" <<<$'\n\n\nwh_2\n' >/dev/null
  assert_eq "$(cat "$WZ/proj/.env")" $'PUB=\'pk_1\'\nSECRET=\'sk_1\'\nHOOK=\'wh_2\''
}

test_wizard_from_skips_stages() {
  wizard_setup
  local out
  out="$(WIZARD_FROM=2 run_wizard "$STRIPE_WIZARD" <<<$'\nwh_9\n')"
  assert_contains "$out" "Começando da etapa 2"
  assert_contains "$out" "▸ Etapa 2/2"
  assert_fails grep -q "Etapa 1/2" <<<"$out"
  assert_eq "$(cat "$WZ/proj/.env")" "HOOK='wh_9'"
}

LOAD_WIZARD='
  e1() { wizard::stage "Um"; wizard::ask ORG "Org:"; wizard::save ORG; }
  e2() { wizard::stage "Dois"; wizard::load ORG; wizard::say "org=$ORG"; }
  wizard::run "X" e1 e2; exit
'

test_wizard_load_value_of_skipped_stage() {
  wizard_setup
  run_wizard "$LOAD_WIZARD" <<<$'\nminha-org\n' >/dev/null
  local out
  out="$(WIZARD_FROM=2 run_wizard "$LOAD_WIZARD" <<<$'\n')"
  assert_contains "$out" "org=minha-org"
}

test_wizard_load_missing_key_fails() {
  wizard_setup
  local out status=0
  out="$(WIZARD_FROM=2 run_wizard "$LOAD_WIZARD" <<<$'\n')" || status=$?
  assert_eq "$status" 1
  assert_contains "$out" "ORG não está em .env: rode o wizard de uma etapa anterior"
}

test_wizard_ask_is_required() {
  wizard_setup
  local out
  out="$(run_wizard 'e1() { wizard::stage "S"; wizard::ask_secret T "T:"; wizard::save T; }
    wizard::run "X" e1; exit' <<<$'\n\n\nfinal\n')"
  assert_contains "$out" "valor obrigatório"
  assert_eq "$(cat "$WZ/proj/.env")" "T='final'"
}

test_wizard_env_starts_from_example() {
  wizard_setup
  printf 'NODE_ENV=development\nPUB=\n' >"$WZ/proj/.env.example"
  local out
  out="$(run_wizard "$STRIPE_WIZARD" <<<$'\npk\nsk\nwh\n')"
  assert_contains "$out" ".env criado a partir de .env.example"
  assert_eq "$(cat "$WZ/proj/.env")" $'NODE_ENV=development\nPUB=\'pk\'\nSECRET=\'sk\'\nHOOK=\'wh\''
}

test_wizard_without_gh_lists_todo() {
  wizard_setup
  local out
  out="$(run_wizard "$STRIPE_WIZARD" <<<$'\npk\nsk\nwh\n')"
  assert_contains "$out" "GitHub secret SECRET não gravado: gh não instalado"
  assert_contains "$out" "ainda falta fazer à mão:"
  assert_contains "$out" "GitHub secret SECRET (gh secret set SECRET)"
}

test_wizard_gh_declined() {
  wizard_setup
  local out
  out="$(GH=1 run_wizard "$STRIPE_WIZARD" <<<$'\npk\nsk\nn\nwh\n')"
  assert_contains "$out" "não gravado: gravação no dono/app recusada"
  assert_eq "$(cat "$WZ/calls")" "open https://example.test/keys"
}

test_wizard_gh_without_repo() {
  wizard_setup
  local out
  out="$(GH=1 GH_MODE=norepo run_wizard "$STRIPE_WIZARD" <<<$'\npk\nsk\nwh\n')"
  assert_contains "$out" "não gravado: nenhum repo do GitHub em"
}

test_wizard_gh_error_is_shown() {
  wizard_setup
  local out
  out="$(GH=1 GH_MODE=fail run_wizard "$STRIPE_WIZARD" <<<$'\npk\nsk\ns\nwh\n')"
  assert_contains "$out" "GitHub secret SECRET não gravado: HTTP 403: Resource not accessible"
  assert_contains "$out" "GitHub secret SECRET (gh secret set SECRET)"
}

test_wizard_gh_var_and_single_confirmation() {
  wizard_setup
  local out
  out="$(GH=1 run_wizard 'e1() { wizard::stage "S"; wizard::gh_var ACCOUNT abc; wizard::gh_secret TOKEN xyz; }
    wizard::run "X" e1; exit' <<<$'\ns\n')"
  assert_contains "$out" "GitHub variables: ACCOUNT"
  assert_contains "$out" "GitHub secrets: TOKEN"
  assert_eq "$(cat "$WZ/calls")" $'variable ACCOUNT=abc\nsecret TOKEN=xyz'
}

test_wizard_warns_env_not_ignored() {
  wizard_setup
  git -C "$WZ/proj" init -q
  local out
  out="$(run_wizard "$STRIPE_WIZARD" <<<$'\npk\nsk\nwh\n')"
  assert_contains "$out" ".env não está no .gitignore"
  assert_contains "$out" "adicionar .env ao .gitignore"
  printf '.env\n' >"$WZ/proj/.gitignore"
  out="$(run_wizard "$STRIPE_WIZARD" <<<$'\n\n\n\n')"
  assert_fails grep -q "gitignore" <<<"$out"
}

test_wizard_save_unportable_value_becomes_todo() {
  wizard_setup
  local out
  out="$(run_wizard 'e1() { wizard::stage "S"; wizard::ask P "P:"; wizard::save P; wizard::ask Q "Q:"; wizard::save Q; }
    wizard::run "X" e1; exit' <<<$'\nit\'s $x\nok\n')"
  assert_contains "$out" "P não foi salvo"
  assert_contains "$out" "gravar P no .env à mão"
  assert_contains "$out" "salvo em .env: Q"
  assert_eq "$(cat "$WZ/proj/.env")" "Q='ok'"
}

test_wizard_eof_aborts_without_writing() {
  wizard_setup
  local status=0
  run_wizard "$STRIPE_WIZARD" <<<"" >/dev/null || status=$?
  assert_eq "$status" 1
  [[ ! -e "$WZ/proj/.env" ]]
}

test_wizard_stage_without_header_fails() {
  wizard_setup
  local out status=0
  out="$(run_wizard 'sem_header() { :; }; wizard::run "X" sem_header; exit' <<<$'\n')" || status=$?
  assert_eq "$status" 2
  assert_contains "$out" "a etapa sem_header não chamou wizard::stage"
}

test_wizard_run_validations() {
  wizard_setup
  local out status=0
  out="$(run_wizard 'wizard::run "X"; exit' </dev/null)" || status=$?
  assert_eq "$status" 2
  assert_contains "$out" "nenhuma etapa"
  status=0
  out="$(run_wizard 'wizard::run "X" nao_existe; exit' </dev/null)" || status=$?
  assert_eq "$status" 2
  assert_contains "$out" "não é uma função: nao_existe"
  status=0
  out="$(WIZARD_FROM=5 run_wizard "$STRIPE_WIZARD" </dev/null)" || status=$?
  assert_eq "$status" 2
  assert_contains "$out" "WIZARD_FROM inválido: 5"
}

test_wizard_check_mode_validates_without_asking() {
  wizard_setup
  local out
  out="$(WIZARD_CHECK=1 run_wizard "$STRIPE_WIZARD" </dev/null)"
  assert_eq "$out" $'wizard ok: Stripe, 2 etapas\n  1. etapa_chaves\n  2. etapa_webhook'
  [[ ! -e "$WZ/proj/.env" ]]
  local status=0
  out="$(WIZARD_CHECK=1 run_wizard 'wizard::run "X" nao_existe; exit' </dev/null)" || status=$?
  assert_eq "$status" 2
}

test_wizard_ask_pattern_reasks() {
  wizard_setup
  local out
  out="$(run_wizard 'e1() { wizard::stage "S"; wizard::ask ZONE "Zone ID:" "^[0-9a-f]{32}$"; wizard::save ZONE; }
    wizard::run "X" e1; exit' <<<$'\nabc\n0123456789abcdef0123456789abcdef\n')"
  assert_contains "$out" "formato inválido; esperado: ^[0-9a-f]{32}$"
  assert_eq "$(cat "$WZ/proj/.env")" "ZONE='0123456789abcdef0123456789abcdef'"
}

test_wizard_ask_pattern_rejects_saved_default() {
  wizard_setup
  printf "ZONE='velho'\n" >"$WZ/proj/.env"
  local out
  out="$(run_wizard 'e1() { wizard::stage "S"; wizard::ask ZONE "Zone ID:" "^[0-9a-f]{4}$"; wizard::save ZONE; }
    wizard::run "X" e1; exit' <<<$'\n\nbeef\n')"
  assert_contains "$out" "formato inválido"
  assert_eq "$(cat "$WZ/proj/.env")" "ZONE='beef'"
}

test_wizard_stop_shows_resume() {
  wizard_setup
  local out status=0
  out="$(run_wizard 'e1() { wizard::stage "Um"; wizard::ask A "A:"; wizard::save A; }
    e2() { wizard::stage "Dois"; wizard::stop "espere o TTL de 1 hora"; }
    e3() { wizard::stage "Três"; }
    wizard::run "X" e1 e2 e3; exit' <<<$'\nvalor\n')" || status=$?
  assert_eq "$status" 0
  assert_contains "$out" "✓ Concluído"
  assert_contains "$out" "salvo em .env: A"
  assert_contains "$out" "espere o TTL de 1 hora"
  assert_contains "$out" "Para continuar: WIZARD_FROM=2 "
  assert_fails grep -q "Etapa 3/3" <<<"$out"
}

test_wizard_say_blank_line() {
  source "$ROOT/lib/wizard.sh"
  assert_eq "$(wizard::say ""; printf x)" $'\nx'
  assert_eq "$(wizard::say a b)" "  a b"
}

test_wizard_open_fallback_warns() {
  wizard_setup
  rm -f "$WZ/bin/xdg-open"
  local out
  # Carrega com o PATH normal e chama com um PATH sem abridor (/usr/bin/open existe no macOS).
  out="$("$BASH" -c 'source "$1/lib/wizard.sh"; PATH="$2" wizard::open https://x.test' _ "$ROOT" "$WZ/bin" 2>&1)"
  assert_contains "$out" "não consegui abrir o navegador; abra à mão: https://x.test"
}

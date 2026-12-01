# shellcheck shell=bash
# Leitura e fechamento do CHANGELOG.md, comuns ao dist.sh e ao release.sh.

# changelog_section ARQUIVO TÍTULO: imprime o corpo da seção "## TÍTULO" (ou "## TÍTULO (data)"),
# sem as linhas em branco das pontas. Retorna 1 se a seção não existe ou está vazia.
changelog_section() {
  local file="$1" title="$2" line inside=0 body=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == "## "* ]]; then
      if [[ $inside == 1 ]]; then
        break
      fi
      if [[ "$line" == "## $title" || "$line" == "## $title ("* ]]; then
        inside=1
      fi
      continue
    fi
    if [[ $inside == 1 ]]; then
      body+="$line"$'\n'
    fi
  done <"$file"
  while [[ "$body" == $'\n'* ]]; do
    body="${body#$'\n'}"
  done
  while [[ "$body" == *$'\n' ]]; do
    body="${body%$'\n'}"
  done
  [[ -n "$body" ]] || return 1
  printf '%s\n' "$body"
}

# changelog_close ARQUIVO VERSÃO DATA: o que estava em "## Não lançado" passa para
# "## VERSÃO (DATA)", e a seção "Não lançado" fica vazia no topo para a próxima versão.
changelog_close() {
  local file="$1" version="$2" date="$3" line out="" closed=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    out+="$line"$'\n'
    if [[ $closed == 0 && "$line" == "## Não lançado" ]]; then
      out+=$'\n'"## $version ($date)"$'\n'
      closed=1
    fi
  done <"$file"
  [[ $closed == 1 ]] || return 1
  printf '%s' "$out" >"$file"
}

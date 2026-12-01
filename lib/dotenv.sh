# shellcheck shell=bash
# Arquivo .env: ler e gravar chaves e saber se o arquivo está exposto no git.
#
# O formato gravado é o que shell (source), Node (dotenv, Next.js) e PHP (phpdotenv,
# Laravel) leem igual:
# - valor sem aspa simples: KEY='valor', literal nos três;
# - valor com aspa simples: KEY="valor", desde que não tenha ", \, $ nem crase, que nas
#   aspas duplas o shell e o phpdotenv interpretam.
# O escape do shell ('\'') não serve: o phpdotenv dá erro e o Node lê ao pé da letra.
# Valor com aspa simples junto de ", \, $ ou crase, ou com quebra de linha, não tem
# formato comum: dotenv::set recusa com código 3.

[[ -n "${__SHKIT_DOTENV_LOADED:-}" ]] && return 0
__SHKIT_DOTENV_LOADED=1

dotenv::_check_key() {
  local re='^[A-Za-z_][A-Za-z0-9_]*$'
  [[ "${1:-}" =~ $re ]] && return 0
  printf 'dotenv: chave inválida: %s\n' "${1:-}" >&2
  return 2
}

# Imprime a linha KEY=... no formato comum, ou retorna 3 se não houver formato.
# A aspa vai em variável: no bash 3.2, \' entre aspas duplas mantém a barra.
dotenv::_format() {
  local key="$1" value="$2" q="'" nl=$'\n'
  [[ "$value" != *"$nl"* ]] || return 3
  if [[ "$value" != *"$q"* ]]; then
    printf '%s' "$key=$q$value$q"
    return 0
  fi
  [[ "$value" != *[\"\\\$\`]* ]] || return 3
  printf '%s="%s"' "$key" "$value"
}

# Imprime o valor de KEY (a última ocorrência), sem as aspas. Retorna 1 se a chave não
# existe ou se o valor entre aspas não dá para decodificar com segurança (aspa simples
# dentro de aspas simples; escape, $ ou " dentro de aspas duplas).
# Uso: dotenv::get .env KEY
dotenv::get() {
  local file="${1:-}" key="${2:-}" line="" value q="'"
  dotenv::_check_key "$key" || return 2
  [[ -f "$file" ]] || return 1
  line="$(grep -E "^${key}=" "$file" | tail -n 1)" || true
  [[ -n "$line" ]] || return 1
  value="${line#*=}"
  if [[ ${#value} -ge 2 && "$value" == "$q"*"$q" ]]; then
    value="${value:1:${#value}-2}"
    [[ "$value" != *"$q"* ]] || return 1
  elif [[ ${#value} -ge 2 && "$value" == \"*\" ]]; then
    value="${value:1:${#value}-2}"
    [[ "$value" != *[\\\$\"]* ]] || return 1
  fi
  printf '%s' "$value"
}

# Grava KEY no formato comum. Se a chave existe, troca na mesma linha e remove duplicatas.
# Cria o arquivo com permissão 0600; arquivo existente mantém a permissão e o symlink.
# Retorna 3, sem tocar no arquivo, se o valor não tem formato comum.
# Uso: dotenv::set .env KEY "valor"
dotenv::set() {
  local file="${1:-}" key="${2:-}" value="${3-}" tmp line entry replaced=0
  dotenv::_check_key "$key" || return 2
  if ! entry="$(dotenv::_format "$key" "$value")"; then
    printf 'dotenv: o valor de %s tem aspa simples junto de ", \\, $ ou crase, ou quebra de linha: não há formato que shell, Node e PHP leiam igual\n' "$key" >&2
    return 3
  fi
  if [[ ! -e "$file" ]]; then
    (umask 077 && : >"$file") || return 1
  fi
  tmp="$(mktemp)" || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == "$key="* ]]; then
      [[ $replaced == 1 ]] || printf '%s\n' "$entry"
      replaced=1
    else
      printf '%s\n' "$line"
    fi
  done <"$file" >"$tmp"
  [[ $replaced == 1 ]] || printf '%s\n' "$entry" >>"$tmp"
  # cat > mantém o inode: preserva permissão e escreve através do symlink.
  cat "$tmp" >"$file"
  rm -f "$tmp"
}

# Retorna 0 se o arquivo está dentro de um repositório git e NÃO está no .gitignore,
# ou seja, um segredo gravado nele pode ir para um commit.
# Uso: dotenv::exposed .env && log::warn "adicione o .env ao .gitignore"
dotenv::exposed() {
  local file="${1:-}" dir base
  dir="$(dirname -- "$file")"
  base="$(basename -- "$file")"
  git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  git -C "$dir" check-ignore -q -- "$base" 2>/dev/null && return 1
  return 0
}

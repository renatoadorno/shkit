# shkit

Lib de funções reutilizáveis para scripts bash. Cada versão sai como release no GitHub, num arquivo único (`shkit.sh`), e se instala em `~/.local/lib/shkit`. Os scripts carregam a lib por um cabeçalho que instala a versão que falta, então o mesmo script roda em qualquer máquina com bash e `curl`.

## Uso

```bash
#!/usr/bin/env bash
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
shkit::use log os require

require::cmd jq curl || exit 1
log::info "rodando em $(os::name) $(os::arch)"
```

- O cabeçalho carrega `~/.local/lib/shkit/<major>/shkit.sh`, o link para a maior versão instalada daquela major. Se o arquivo falta ou a versão é menor que o `SHKIT_MIN`, baixa o `install.sh` da release `SHKIT_MIN` e instala. Na segunda execução não baixa nada.
- `SHKIT_MIN` é a maior versão entre as funções que o script usa (o `api.md` diz a de cada uma).
- `shkit::require_version X.Y.Z` falha se a versão carregada for menor ou de outra major.
- `shkit::use` declara os módulos que o script usa e falha se algum não existir. No bundle, todos os módulos já vêm carregados.
- `SHKIT=caminho` força outro arquivo, por exemplo o loader do repo para testar uma mudança na lib.

## Instalar à mão

```bash
curl -fsSL https://github.com/renatoadorno/shkit/releases/latest/download/install.sh | bash
curl -fsSL https://github.com/renatoadorno/shkit/releases/download/v0.4.0/install.sh | bash -s -- 0.4.0
make install    # o bundle gerado neste repo
```

O `install.sh`:

- baixa o `shkit.sh` e o `SHA256SUMS` da release e confere o sha256;
- com o `gh` logado, confere também a atestação de proveniência: o arquivo precisa ter saído do workflow de release desta tag. `SHKIT_VERIFY=require` falha sem o `gh` logado, e `SHKIT_VERIFY=off` pula essa conferência;
- grava em `~/.local/lib/shkit/<versão>/shkit.sh` (`SHKIT_HOME` troca a pasta), num arquivo temporário movido no fim;
- aponta `~/.local/lib/shkit/<major>` para a maior versão de cada major, e `~/.local/lib/shkit/shkit.sh` para a maior major (uso interativo);
- recusa reinstalar uma versão com conteúdo diferente. `FORCE=1` sobrescreve, só para versão que nunca foi publicada.

## Módulos

`args` (argumentos e `--help`), `ui` (cores e títulos), `log`, `os`, `require` (dependências), `prompt` (perguntas), `dotenv` (`.env`) e `wizard` (procedimento manual guiado). A referência completa, com a versão de cada função, está em [skills/shkit/api.md](skills/shkit/api.md): é a mesma que o agente lê.

## Plugin do Claude Code

O repo também é um marketplace com o plugin `shkit`, versionado junto com a lib:

- `shkit:shkit`: escreve scripts bash em cima do shkit, com o cabeçalho acima.
- `shkit:wizard`: gera wizards interativos para passos manuais.

```bash
claude plugin marketplace add ~/work/.tools/shkit
claude plugin install shkit@shkit
```

O marketplace é de caminho local: o plugin carrega direto daqui, e a edição vale na próxima sessão ou com `/reload-plugins`.

## Versões e releases

Semver no arquivo `VERSION`: MAJOR tira ou muda função (quebra scripts), MINOR adiciona função ou módulo, PATCH corrige. Scripts aceitam qualquer versão maior da mesma major, inclusive na major 0.

1. Mude o código, documente no `skills/shkit/api.md` e registre a mudança na seção `## Não lançado` do `CHANGELOG.md`.
2. `make release V=X.Y.Z`. O script:
   - confere que a main está limpa e em dia com o remoto, que a versão é maior que a atual e que a seção "Não lançado" tem conteúdo;
   - compara as funções públicas com as da última tag: tirar função exige major nova, e função nova exige pelo menos minor;
   - sobe o `VERSION` e o `plugin.json` e fecha a seção do CHANGELOG com a data;
   - roda o `make check`, faz o commit e a tag e pergunta antes do push.
3. O push da tag dispara o workflow `release`:
   - roda o CI (shellcheck e testes no Ubuntu e no macOS);
   - gera o `shkit.sh`, o `install.sh` e o `SHA256SUMS` (`scripts/dist.sh`) e atesta a proveniência dos dois primeiros;
   - publica a release, com as notas do CHANGELOG;
   - instala pela URL pública no Ubuntu e no macOS, conferindo a proveniência.

Com releases imutáveis ligadas no repo (Settings → General → Releases), a tag e os arquivos de uma release publicada não mudam mais.

## Estrutura

- `lib/<módulo>.sh`: os módulos.
- `src/core.sh`: `shkit::version` e `shkit::require_version`, comuns ao loader e ao bundle.
- `shkit.sh`: loader do repo, só para desenvolvimento e testes. Carrega `lib/` arquivo por arquivo.
- `install.sh`: o instalador, publicado em cada release.
- `scripts/build.sh`: junta tudo em `dist/shkit.sh`. Remove o `source` entre módulos e os guards por módulo, e falha se sobrar algum.
- `scripts/dist.sh`: os arquivos de uma release. `scripts/release.sh`: o `make release`.
- `.github/workflows/`: `ci.yml` e `release.yml`.
- `.claude-plugin/` e `skills/`: o plugin do Claude Code. `skills/shkit/api.md` é a referência da API.

## Regras para escrever um módulo

- Arquivo em `lib/<nome>.sh`, com nome em `[a-z0-9_]` e guard `[[ -n "${__SHKIT_<NOME>_LOADED:-}" ]] && return 0` no topo, exatamente nesse formato (o build remove essa linha).
- Funções com o prefixo `<nome>::`. Funções internas com `<nome>::_`.
- Use `return`, nunca `exit`. As únicas exceções são `log::die` e `args::parse` (ajuda e erro de uso).
- Não ligue `set -e`, `set -u` nem `pipefail`: isso é escolha do script que carrega o módulo.
- Funcione com `set -u`: use `${VAR:-}` em toda variável que pode não existir.
- Variável global com atribuição simples, sem `declare`. O loader do repo carrega o módulo dentro de uma função, e ali o `declare` cria variável local.
- Compatível com o bash 3.2 do macOS: sem arrays associativos, `${var,,}`, `mapfile` nem `declare -n`.
- Dependência de outro módulo: `source "$(dirname "${BASH_SOURCE[0]}")/<outro>.sh"`, exatamente nesse formato (o build remove essa linha).

## Testes

```bash
make check               # build + shellcheck (inclusive no bundle) + testes no bash 3.2 e no bash do PATH
bash test/run.sh install # só os testes com "install" no nome
```

Cada `test/<nome>_test.sh` define funções `test_*`. O runner roda cada uma num subshell com `set -e`. Para conferir que algo falha, use `assert_fails cmd`, nunca `! cmd`: comando negado não dispara o `set -e`. O instalador e o cabeçalho rodam contra uma release falsa servida por `file://`, sem rede.

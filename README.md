# shkit

Lib de funções reutilizáveis para scripts bash. O repo gera um arquivo único versionado e o instala em `~/.local/lib/shkit`. Os scripts carregam esse arquivo com `source`, nunca o repo.

## Instalar

```bash
make install                 # ~/.local/lib/shkit/<versão>/shkit.sh
make install PREFIX=/opt     # outro prefixo
bash scripts/install.sh      # máquina sem make
```

O install gera o bundle (`make build`, saída em `dist/shkit.sh`) e:

- copia para `~/.local/lib/shkit/<versão>/shkit.sh`;
- aponta o link `~/.local/lib/shkit/shkit.sh` para a **maior** versão instalada;
- recusa reinstalar uma versão já instalada com conteúdo diferente. Suba o `VERSION` ou, em desenvolvimento, use `FORCE=1 make install`.

## Uso

```bash
#!/usr/bin/env bash
set -euo pipefail

source "$HOME/.local/lib/shkit/shkit.sh" || exit 1
shkit::require_version 0.1.0 || exit 1
shkit::use log os require

require::cmd jq curl || exit 1
log::info "rodando em $(os::name) $(os::arch)"
```

- `shkit::require_version X.Y.Z` falha se a versão carregada for menor.
- `shkit::use` declara os módulos que o script usa e falha se algum não existir. No bundle, todos os módulos já vêm carregados.
- Para fixar uma versão, carregue o arquivo dela: `source "$HOME/.local/lib/shkit/0.1.0/shkit.sh"`.
- Script que vai para outra máquina sem shkit: copie o `dist/shkit.sh` junto ou cole o conteúdo dele no script.

## Módulos

`args` (argumentos e `--help`), `ui` (cores e títulos), `log`, `os`, `require` (dependências), `prompt` (perguntas), `dotenv` (`.env`) e `wizard` (procedimento manual guiado). A referência completa, com a versão de cada função, está em [skills/shkit/api.md](skills/shkit/api.md): é a mesma que o agente lê.

## Plugin do Claude Code

O repo também é um marketplace com o plugin `shkit`, versionado junto com a lib:

- `shkit:shkit`: escreve scripts bash em cima do shkit instalado.
- `shkit:wizard`: gera wizards interativos para passos manuais.

```bash
claude plugin marketplace add ~/work/.tools/shkit
claude plugin install shkit@shkit
```

O marketplace é de caminho local: o plugin carrega direto daqui, e a edição vale na próxima sessão ou com `/reload-plugins`.

## Versionamento

Semver no arquivo `VERSION`: MAJOR quebra scripts existentes, MINOR adiciona função ou módulo, PATCH corrige.

1. Mude o código, documente no `skills/shkit/api.md` e rode `make check`. Um teste falha se função pública ficar fora do `api.md` ou se o `api.md` citar função que não existe.
2. Suba o `VERSION` e o `version` do `.claude-plugin/plugin.json` (um teste confere os dois) e registre a mudança no `CHANGELOG.md`.
3. Faça o commit e rode `make tag` (cria `vX.Y.Z`).
4. Rode `make install`.

## Estrutura

- `lib/<módulo>.sh`: os módulos.
- `src/core.sh`: `shkit::version` e `shkit::require_version`, comuns ao loader e ao bundle.
- `shkit.sh`: loader do repo, só para desenvolvimento e testes. Carrega `lib/` arquivo por arquivo.
- `scripts/build.sh`: junta tudo em `dist/shkit.sh`. Remove o `source` entre módulos e os guards por módulo, e falha se sobrar algum.
- `scripts/install.sh`: instala o bundle.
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
- Mudou a API? Suba o `VERSION` conforme o semver.

## Testes

```bash
make check   # build + shellcheck (inclusive no bundle) + testes no bash 3.2 e no bash do PATH
```

Cada `test/<nome>_test.sh` define funções `test_*`. O runner roda cada uma num subshell com `set -e`. Para conferir que algo falha, use `assert_fails cmd`, nunca `! cmd`: comando negado não dispara o `set -e`.

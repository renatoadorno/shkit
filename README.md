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

- `args`: declare os argumentos e chame `args::parse "$@"`. Detalhes abaixo.
- `ui`: estilização da saída (stdout). Detalhes abaixo.
- `log`: `log::debug`, `log::info`, `log::success`, `log::warn`, `log::error` e `log::die`. Escrevem no stderr. Cor só em terminal e sem `NO_COLOR`. O debug só aparece com `SHKIT_DEBUG=1`.
- `os`: `os::name` (`macos`, `linux`, `unknown`), `os::is_macos`, `os::is_linux`, `os::arch` (`arm64`, `x86_64`) e `os::distro` (o `ID` do `/etc/os-release`).
- `require`: `require::has cmd` (só o código de saída), `require::cmd cmd...` e `require::env VAR...`, que listam tudo o que falta antes de falhar.

### args

```bash
shkit::use args

args::description "Publica o site"
args::flag       "-v|--verbose"     "Mostra mais detalhes"
args::option     "-e|--env" ENV     "Ambiente" --default homolog --choices "homolog prod"
args::option     "--region" REGION  "Região AWS" --required
args::positional arquivo            "Arquivo de entrada"
args::positional destino            "Destino" --default s3
args::rest       extras             "Repassados ao comando"
args::parse "$@"

[[ $ARG_VERBOSE == 1 ]] && log::debug "env=$ARG_ENV arquivo=$ARG_ARQUIVO"
```

- Cada valor vira `ARG_<NOME>` em maiúsculas, com `-` trocado por `_`. Flag vale `0` ou `1`.
- Aceita `--env prod`, `--env=prod`, `-e prod`, `-eprod`, flags agrupadas (`-vq`) e `--` para encerrar as opções.
- `-h` e `--help` geram a ajuda a partir das declarações e saem com 0.
- Erro de uso (opção desconhecida, valor faltando, `--choices` violado, obrigatório ausente, argumento a mais) imprime a mensagem e sai com 2.
- Posicional é obrigatório, a menos que tenha `--optional` ou `--default`. Obrigatório não pode vir depois de opcional.
- Sem `args::rest`, argumento a mais é erro. Com ele, os extras vão para o array `ARGS_REST`. No bash 3.2 com `set -u`, array vazio dá erro: expanda com `${ARGS_REST[@]+"${ARGS_REST[@]}"}`.
- `args::program NOME` troca o nome exibido na ajuda (padrão: nome do script). `args::reset` limpa as declarações.

### ui

```bash
shkit::use ui

ui::title "Deploy do site"
ui::step 1 3 "Gerando o build"
ui::subtitle "Configuração"
ui::kv ambiente "$(ui::bold prod)"
ui::item "jq instalado"
ui::rule
echo "Status: $(ui::green ok)"
```

- Inline, sem quebra de linha: `ui::bold`, `ui::dim`, `ui::italic`, `ui::underline`, `ui::red`, `ui::green`, `ui::yellow`, `ui::blue`, `ui::magenta`, `ui::cyan`, `ui::gray` e a genérica `ui::style "bold red" texto`.
- Blocos: `ui::title` (com linha embaixo), `ui::subtitle` (`› texto`), `ui::item` (`  • texto`), `ui::kv chave valor` (largura em `SHKIT_UI_KV_WIDTH`, padrão 14), `ui::step atual total texto` (`[1/3] texto`) e `ui::rule [largura]`.
- Cor ligada quando o stdout é terminal. `NO_COLOR` desliga, `FORCE_COLOR` liga, e o `NO_COLOR` vence. `ui::color on|off|auto` troca na hora.
- O `ui` escreve no stdout, que é a saída do script. Mensagem de status e erro vai pelo `log`, no stderr.

## Versionamento

Semver no arquivo `VERSION`: MAJOR quebra scripts existentes, MINOR adiciona função ou módulo, PATCH corrige.

1. Mude o código e rode `make check`.
2. Suba o `VERSION` e registre a mudança no `CHANGELOG.md`.
3. Faça o commit e rode `make tag` (cria `vX.Y.Z`).
4. Rode `make install`.

## Estrutura

- `lib/<módulo>.sh`: os módulos.
- `src/core.sh`: `shkit::version` e `shkit::require_version`, comuns ao loader e ao bundle.
- `shkit.sh`: loader do repo, só para desenvolvimento e testes. Carrega `lib/` arquivo por arquivo.
- `scripts/build.sh`: junta tudo em `dist/shkit.sh`. Remove o `source` entre módulos e os guards por módulo, e falha se sobrar algum.
- `scripts/install.sh`: instala o bundle.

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

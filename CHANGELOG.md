# Changelog

Versionamento semântico: MAJOR quebra scripts existentes, MINOR adiciona função ou módulo, PATCH corrige.

## Não lançado

## 0.4.0 (2026-12-01)

- Releases no GitHub: cada versão publica `shkit.sh`, `install.sh` e `SHA256SUMS`, com atestação de proveniência. O workflow `release` roda o CI no Ubuntu e no macOS antes de publicar e instala pela URL pública depois.
- `install.sh` na raiz: instala da release conferindo o sha256 (e a proveniência, com o `gh` logado; `SHKIT_VERIFY`) ou um bundle local com `--bundle`, que o `make install` usa. Substitui o `scripts/install.sh`; `SHKIT_HOME` troca o destino no lugar do `PREFIX`.
- Link por major: `~/.local/lib/shkit/<major>/shkit.sh` aponta para a maior versão da major, e é o que os scripts carregam. O `~/.local/lib/shkit/shkit.sh` continua, apontando para a maior major.
- Cabeçalho de carga, no README e nas skills: carrega a lib e, se ela faltar ou for antiga, instala a versão exigida da release. Scripts de equipe e de CI deixam de levar uma cópia da lib.
- `shkit::require_version` recusa versão de outra major e mostra o comando para instalar a exigida.
- O bundle carregado de novo na mesma versão não faz nada; outra versão por cima recarrega tudo.
- `make release V=X.Y.Z`: confere o repo e o semver contra a última tag, sobe a versão, fecha esta seção do CHANGELOG, roda o check, faz commit e tag e pergunta antes do push.

## 0.3.0

- Módulo `prompt`: `ask`, `secret`, `confirm` e `pause`.
- Módulo `dotenv`: `get`, `set` e `exposed`. Grava num formato que shell, Node e PHP (Laravel) leem igual e recusa (código 3) valor sem formato comum.
- Módulo `wizard`: procedimento manual guiado, com etapas contadas sozinhas, retomada por `WIZARD_FROM`, `.env`, secrets do GitHub e resumo de pendências. Substitui a biblioteca embutida no template da `forge:wizard`.
- `os::open`: abre URL ou arquivo no macOS, no Linux e no WSL.
- Plugin do Claude Code no próprio repo (`shkit@shkit`), com as skills `shkit` e `wizard`, e `skills/shkit/api.md` como referência única da API.

## 0.2.0

- Módulo `args`: declaração de flags, opções e posicionais, com `--help` automático, `--default`, `--required`, `--choices` e erro de uso com saída 2.
- Módulo `ui`: estilos inline (`ui::bold`, `ui::red`...), `ui::title`, `ui::subtitle`, `ui::item`, `ui::kv`, `ui::step` e `ui::rule`. Respeita `NO_COLOR` e `FORCE_COLOR`.

## 0.1.0

- Módulos `log`, `os` e `require`.
- `shkit::use`, `shkit::version` e `shkit::require_version`.
- Bundle em arquivo único (`make build`) e instalação versionada em `~/.local/lib/shkit` (`make install`).

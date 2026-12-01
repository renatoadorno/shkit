# Changelog

Versionamento semântico: MAJOR quebra scripts existentes, MINOR adiciona função ou módulo, PATCH corrige.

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

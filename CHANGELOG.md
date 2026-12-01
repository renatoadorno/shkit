# Changelog

Versionamento semântico: MAJOR quebra scripts existentes, MINOR adiciona função ou módulo, PATCH corrige.

## 0.2.0

- Módulo `args`: declaração de flags, opções e posicionais, com `--help` automático, `--default`, `--required`, `--choices` e erro de uso com saída 2.
- Módulo `ui`: estilos inline (`ui::bold`, `ui::red`...), `ui::title`, `ui::subtitle`, `ui::item`, `ui::kv`, `ui::step` e `ui::rule`. Respeita `NO_COLOR` e `FORCE_COLOR`.

## 0.1.0

- Módulos `log`, `os` e `require`.
- `shkit::use`, `shkit::version` e `shkit::require_version`.
- Bundle em arquivo único (`make build`) e instalação versionada em `~/.local/lib/shkit` (`make install`).

.PHONY: build dist install test lint plugin check release

build:
	@bash scripts/build.sh

# Os arquivos de uma release (o workflow de release roda o mesmo script).
dist:
	@bash scripts/dist.sh

# Instala o bundle gerado aqui em ~/.local/lib/shkit (SHKIT_HOME troca o destino).
# FORCE=1 sobrescreve uma versão que ainda não foi publicada.
install: build
	@bash install.sh --bundle dist/shkit.sh

# Roda no bash 3.2 do macOS e no bash do PATH (Homebrew no Mac, sistema no Linux).
test:
	@if [ -x /bin/bash ]; then /bin/bash test/run.sh; fi
	@bash test/run.sh

lint: build
	shellcheck -x shkit.sh install.sh src/*.sh lib/*.sh scripts/*.sh test/*.sh skills/*/*.sh dist/shkit.sh

# Valida o marketplace e o plugin (o validate não lê o frontmatter das skills: isso é do plugin_test).
plugin:
	@if command -v claude >/dev/null 2>&1; then claude plugin validate .; else echo "claude ausente: validate pulado"; fi

check: lint plugin test

# make release V=X.Y.Z: sobe a versão, fecha o CHANGELOG, roda o check, faz commit e tag e
# pergunta antes do push. O push da tag dispara o workflow que publica a release.
release:
	@if [ -z "$(V)" ]; then echo "uso: make release V=X.Y.Z" >&2; exit 2; fi
	@bash scripts/release.sh "$(V)"

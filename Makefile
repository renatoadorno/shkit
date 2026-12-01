PREFIX ?= $(HOME)/.local
VERSION := $(shell cat VERSION)

.PHONY: build install test lint check tag

build:
	@bash scripts/build.sh

install:
	@PREFIX="$(PREFIX)" bash scripts/install.sh

# Roda no bash 3.2 do macOS e no bash do PATH (Homebrew no Mac, sistema no Linux).
test:
	@if [ -x /bin/bash ]; then /bin/bash test/run.sh; fi
	@bash test/run.sh

lint: build
	shellcheck -x shkit.sh src/*.sh lib/*.sh scripts/*.sh test/*.sh dist/shkit.sh

check: lint test

# Tag anotada da versão atual. Rode depois do commit da release.
tag:
	git tag -a "v$(VERSION)" -m "shkit $(VERSION)"

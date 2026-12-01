---
name: shkit
description: "Escreve e altera scripts bash em cima do shkit, a lib instalada em ~/.local/lib/shkit: argumentos com --help, cores e títulos, log, detecção de SO, checagem de dependências, perguntas interativas e .env. Use ao criar ou editar qualquer script .sh ou bash, inclusive quando o pedido não cita o shkit."
---

# shkit

O shkit é a lib de funções bash do usuário. O repo dele (`~/work/.tools/shkit`) gera um arquivo único versionado e o instala em `~/.local/lib/shkit/<versão>/shkit.sh`, com o link `~/.local/lib/shkit/shkit.sh` na maior versão. Os scripts carregam esse arquivo, nunca o repo. O que o shkit já resolve não se reescreve no script: parse de argumento, cor, log, checagem de dependência, pergunta e `.env`.

A API completa, com a versão em que cada função entrou, está em [api.md](api.md). Leia antes de escrever.

## 1. Conferir a versão instalada

```bash
bash -c 'source ~/.local/lib/shkit/shkit.sh && shkit::version'
```

Se falhar, o shkit não está instalado: diga ao usuário e proponha `make -C ~/work/.tools/shkit install`. Use só funções que existem na versão instalada.

## 2. Decidir de onde o script carrega o shkit

- **Roda nesta máquina** (script pessoal, dotfiles, ferramenta local): carrega o instalado.

  ```bash
  # shellcheck source=/dev/null
  source "${SHKIT:-$HOME/.local/lib/shkit/shkit.sh}" || { echo "shkit não encontrado: make -C ~/work/.tools/shkit install" >&2; exit 1; }
  shkit::require_version 0.3.0 || exit 1
  ```

- **Roda em outra máquina ou por outra pessoa** (repo de equipe, CI, servidor, script enviado a alguém): o destino não tem o shkit, e o script leva uma cópia dele.
  - Se o repo já tem uma cópia (`grep -rl "gerado por scripts/build.sh do repo shkit" .`), use essa; a primeira linha diz a versão dela.
  - Senão, pergunte antes de copiar: a cópia põe uma lib pessoal no repo de todos. Se o usuário não quiser, escreva o script em bash puro, sem shkit.
  - Com o ok, copie o bundle da pasta da versão, `~/.local/lib/shkit/<versão>/shkit.sh`, para junto do script (por exemplo `scripts/lib/shkit.sh`) e versione os dois juntos. A cópia é a versão, então o `shkit::require_version` sai; para atualizar, copie de novo a partir de uma versão mais nova.

  ```bash
  # shellcheck source=/dev/null
  source "$(dirname "${BASH_SOURCE[0]}")/lib/shkit.sh" || { echo "lib/shkit.sh não encontrado ao lado do script" >&2; exit 1; }
  ```

  O caminho é relativo ao arquivo do script: chamado por um symlink em outra pasta, ele não acha a lib. Chame pelo caminho real.

Se o pedido não deixa claro onde o script vai rodar, pergunte: a escolha muda o cabeçalho e os arquivos entregues.

## 3. Escrever o script

```bash
#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=/dev/null
source "${SHKIT:-$HOME/.local/lib/shkit/shkit.sh}" || { echo "shkit não encontrado: make -C ~/work/.tools/shkit install" >&2; exit 1; }
shkit::require_version 0.2.0 || exit 1
shkit::use args ui log require

args::description "Sincroniza a pasta com o bucket"
args::flag       "-n|--dry-run"  "Mostra o que faria, sem enviar"
args::option     "-e|--env" ENV  "Ambiente" --default homolog --choices "homolog prod"
args::positional pasta           "Pasta local"
args::parse "$@"

require::cmd aws || exit 1
[[ -d "$ARG_PASTA" ]] || log::die "pasta não encontrada: $ARG_PASTA"

ui::title "Sync $ARG_PASTA → $ARG_ENV"
if [[ $ARG_DRY_RUN == 1 ]]; then
  log::info "simulação: nada será enviado"
fi
```

- **`shkit::require_version`** com a maior versão entre as funções usadas, tirada do `api.md`.
- **`shkit::use`** com todos os módulos usados: documenta a dependência e falha cedo.
- **Argumentos sempre por `args`**, mesmo com um só: o script ganha `--help`, validação e erro de uso com saída 2.
- **stdout ou stderr:** o teste é "se a saída do script fosse redirecionada para um arquivo, esta linha deveria estar no arquivo?". Sim (o resultado, a lista, o resumo, o que o script existe para mostrar): stdout, com `ui` ou `printf`. Não (narração, "nada a fazer", "cancelado", aviso, erro): stderr, com `log`. Erro sem recuperação: `log::die`. Um `--quiet` corta o stdout que não é resultado; o stderr de erro continua.
- **Cor no CI:** `ui` e `log` só colorem em terminal; no CI, a cor vem de `FORCE_COLOR=1` no job, sem código no script.
- **Dependências externas** com `require::cmd` (e `require::env`) logo depois do parse.
- **Ação destrutiva** (apagar, sobrescrever, publicar em prod) passa por `prompt::confirm`, e a lista do que será afetado é filtrada antes: o que nunca pode ser tocado (branch principal, recurso de prod, arquivo do usuário) fica de fora por regra explícita, não por acaso.
- **Procedimento manual guiado por etapas** (painel, credencial, segredo de CI) é trabalho da skill `shkit:wizard`.
- **Bash 3.2:** o shkit roda no `/bin/bash` do macOS; escreva o script compatível também (sem array associativo, `${var,,}`, `mapfile`, `declare -n`) quando ele puder rodar com o `/bin/bash`.
- **Função genérica que o shkit não tem:** escreva no próprio script e, ao entregar, aponte-a como candidata a módulo do shkit. A mudança no shkit acontece no repo dele, com teste e versão nova.

## 4. Verificar

- `bash -n script.sh` e `shellcheck -x script.sh`; `chmod +x script.sh`.
- `./script.sh --help` e um erro de uso (opção inventada), conferindo a saída 2: o parse é a parte que mais quebra por declaração errada.
- Rode também com `/bin/bash script.sh`: o `#!/usr/bin/env bash` pega o bash 5 do Homebrew, e o 3.2 só é exercitado assim.
- Confirmação sem terminal: `printf 's\n' | ./script.sh` testa o sim e `./script.sh </dev/null` testa o não.
- Script que lê ou muda estado (git, arquivos, nuvem): monte uma fixture descartável por script (um repo git temporário, uma pasta com arquivos) e rode ali cada opção, não só o caminho padrão. Variação de opção é onde a ação destrutiva escapa do filtro.

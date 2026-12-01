---
name: shkit
description: "Escreve e altera scripts bash em cima do shkit, a lib do usuário publicada em github.com/renatoadorno/shkit: argumentos com --help, cores e títulos, log, detecção de SO, checagem de dependências, perguntas interativas e .env. Use ao criar ou editar qualquer script .sh ou bash, inclusive quando o pedido não cita o shkit."
---

# shkit

O shkit é a lib de funções bash do usuário. Cada versão sai como release no GitHub (`renatoadorno/shkit`) e se instala em `~/.local/lib/shkit/<versão>/shkit.sh`; o link `~/.local/lib/shkit/<major>/shkit.sh` aponta para a maior versão daquela major. O script carrega a lib por um cabeçalho que instala a versão exigida quando ela falta, então o mesmo script roda nesta máquina, na de um colega e no CI. O que o shkit já resolve não se reescreve no script: parse de argumento, cor, log, checagem de dependência, pergunta e `.env`.

A API completa, com a versão em que cada função entrou, está em [api.md](api.md). Leia antes de escrever.

## 1. Escolher a versão mínima

O `SHKIT_MIN` do cabeçalho é a maior versão entre as funções que o script usa, tirada do `api.md`. Ela precisa existir como release: o cabeçalho baixa exatamente essa versão quando a máquina não tem uma igual ou mais nova da mesma major. A última lançada é a tag mais recente do repo:

```bash
git -C ~/work/.tools/shkit describe --tags --abbrev=0
```

Função marcada no `api.md` com versão maior que essa ainda não saiu: não use. Se o script precisa dela, diga ao usuário que ela depende de lançar a versão nova do shkit (`make release` no repo dele).

## 2. Escrever o script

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

- **O cabeçalho vai inteiro, como está;** só o `SHKIT_MIN` muda. Ele carrega a major do `SHKIT_MIN` e confere a versão; se falta ou é antiga, baixa o `install.sh` daquela release, que confere o sha256 (e a atestação de proveniência, com o `gh` logado) e instala. Na segunda execução não baixa nada. A saída do instalador vai para o stderr, e o stdout do script fica limpo.
- **`SHKIT=caminho`** força outro arquivo (o loader do repo, `~/work/.tools/shkit/shkit.sh`, para testar mudança na lib); **`SHKIT_HOME`** troca a pasta de instalação.
- **Repo de equipe ou CI:** o cabeçalho é o mesmo, e a máquina de quem roda baixa o shkit do GitHub do usuário na primeira execução. Diga isso ao entregar o script. Destino sem acesso ao GitHub (servidor isolado) é a exceção: com o ok do usuário, copie `~/.local/lib/shkit/<versão>/shkit.sh` para junto do script e troque o cabeçalho por `source "$(dirname "${BASH_SOURCE[0]}")/lib/shkit.sh"`.
- **`shkit::use`** com todos os módulos usados: documenta a dependência e falha cedo.
- **Argumentos sempre por `args`**, mesmo com um só: o script ganha `--help`, validação e erro de uso com saída 2.
- **stdout ou stderr:** o teste é "se a saída do script fosse redirecionada para um arquivo, esta linha deveria estar no arquivo?". Sim (o resultado, a lista, o resumo, o que o script existe para mostrar): stdout, com `ui` ou `printf`. Não (narração, "nada a fazer", "cancelado", aviso, erro): stderr, com `log`. Erro sem recuperação: `log::die`. Um `--quiet` corta o stdout que não é resultado; o stderr de erro continua.
- **Cor no CI:** `ui` e `log` só colorem em terminal; no CI, a cor vem de `FORCE_COLOR=1` no job, sem código no script.
- **Dependências externas** com `require::cmd` (e `require::env`) logo depois do parse.
- **Ação destrutiva** (apagar, sobrescrever, publicar em prod) passa por `prompt::confirm`, e a lista do que será afetado é filtrada antes: o que nunca pode ser tocado (branch principal, recurso de prod, arquivo do usuário) fica de fora por regra explícita, não por acaso.
- **Procedimento manual guiado por etapas** (painel, credencial, segredo de CI) é trabalho da skill `shkit:wizard`.
- **Bash 3.2:** o shkit roda no `/bin/bash` do macOS; escreva o script compatível também (sem array associativo, `${var,,}`, `mapfile`, `declare -n`) quando ele puder rodar com o `/bin/bash`.
- **Função genérica que o shkit não tem:** escreva no próprio script e, ao entregar, aponte-a como candidata a módulo do shkit. A mudança no shkit acontece no repo dele, com teste e versão nova.

## 3. Verificar

- `bash -n script.sh` e `shellcheck -x script.sh`; `chmod +x script.sh`.
- `./script.sh --help` e um erro de uso (opção inventada), conferindo a saída 2: o parse é a parte que mais quebra por declaração errada. A primeira execução instala o shkit se ele faltar; a falha de instalação aparece aqui.
- Rode também com `/bin/bash script.sh`: o `#!/usr/bin/env bash` pega o bash 5 do Homebrew, e o 3.2 só é exercitado assim.
- Confirmação sem terminal: `printf 's\n' | ./script.sh` testa o sim e `./script.sh </dev/null` testa o não.
- Script que lê ou muda estado (git, arquivos, nuvem): monte uma fixture descartável por script (um repo git temporário, uma pasta com arquivos) e rode ali cada opção, não só o caminho padrão. Variação de opção é onde a ação destrutiva escapa do filtro.

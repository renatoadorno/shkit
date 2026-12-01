# API do shkit

Referência de todas as funções públicas. Cada módulo diz desde qual versão existe; quando uma função entrou depois do módulo, a versão aparece ao lado dela. Use em `shkit::require_version` a maior versão entre as funções que o script usa.

Convenções que valem para tudo:

- Funções retornam 0 em sucesso, 1 em falha esperada e 2 em erro de uso da função (argumento inválido). Só `log::die` e `args::parse` encerram o script.
- `log` escreve no stderr. `ui` e `wizard` escrevem no stdout.
- Tudo funciona com `set -euo pipefail` e no bash 3.2 do macOS.

## shkit (núcleo, 0.1.0)

- `shkit::use mod...` declara os módulos que o script usa; falha (1) se algum não existir. No bundle instalado todos já vêm carregados.
- `shkit::version` imprime a versão carregada.
- `shkit::require_version X.Y.Z` retorna 1 se a versão carregada for menor ou de outra major (desde 0.4.0: major nova quebra scripts), com o comando para instalar a exigida; 2 se o argumento não for X.Y.Z.
- Carregar de novo o mesmo bundle não faz nada; um bundle de outra versão por cima recarrega tudo (0.4.0). É o que o cabeçalho de carga, descrito na skill `shkit`, faz depois de instalar uma versão mais nova.

## log (0.1.0)

Mensagens de status no stderr: `[info] texto`. Cor quando o stderr é terminal; `NO_COLOR` desliga, `FORCE_COLOR` liga (CI), `NO_COLOR` vence. `FORCE_COLOR` no log desde 0.3.0.

- `log::debug msg` só aparece com `SHKIT_DEBUG=1`.
- `log::info msg`, `log::success msg` (`[ok]`), `log::warn msg` (`[aviso]`), `log::error msg` (`[erro]`).
- `log::die msg` imprime como `log::error` e encerra com `exit 1`.

## os (0.1.0)

- `os::name` imprime `macos`, `linux` ou `unknown`.
- `os::is_macos`, `os::is_linux` só retornam o código.
- `os::arch` imprime `arm64` ou `x86_64` (normaliza `aarch64` e `amd64`).
- `os::distro` imprime o `ID` do `/etc/os-release` (`ubuntu`, `debian`...), `macos` ou `unknown`.
- `os::open alvo` (0.3.0) abre URL ou arquivo no app padrão: `wslview`, `explorer.exe`, `xdg-open` ou `open`, nessa ordem. Retorna 1 se não houver como abrir.

## require (0.1.0)

- `require::has cmd` retorna 0 se o comando existe, sem imprimir nada.
- `require::cmd cmd...` confere todos e, se faltar algum, lista todos os que faltam com `log::error` e retorna 1. Uso: `require::cmd jq aws || exit 1`.
- `require::env VAR...` o mesmo para variáveis de ambiente vazias ou não definidas.

## args (0.2.0)

Declare as opções, chame `args::parse "$@"` e leia `ARG_<NOME>`: nome em maiúsculas, `-` vira `_`. Flag vale `0` ou `1`.

```bash
args::description "Publica o site"
args::flag       "-v|--verbose"     "Mostra mais detalhes"
args::option     "-e|--env" ENV     "Ambiente" --default homolog --choices "homolog prod"
args::option     "--region" REGION  "Região AWS" --required
args::positional arquivo            "Arquivo de entrada"
args::positional destino            "Destino" --default s3
args::rest       extras             "Repassados ao comando"
args::parse "$@"
# ARG_VERBOSE ARG_ENV ARG_REGION ARG_ARQUIVO ARG_DESTINO e o array ARGS_REST
```

- `args::program nome` troca o nome mostrado na ajuda (padrão: nome do script).
- `args::description texto` vai no topo da ajuda.
- `args::flag "-v|--verbose" "descrição"`: forma longa obrigatória, curta opcional.
- `args::option "-e|--env" META "descrição" [--default V] [--required] [--choices "a b"]`.
- `args::positional nome "descrição" [--optional] [--default V]`: obrigatório por padrão; obrigatório não pode vir depois de opcional.
- `args::rest nome "descrição"` aceita argumentos a mais em `ARGS_REST`. Sem ele, argumento a mais é erro.
- `args::parse "$@"` aceita `--opt valor`, `--opt=valor`, `-o valor`, `-ovalor`, flags agrupadas (`-vq`) e `--` para encerrar as opções. `-h`/`--help` imprime a ajuda e sai com 0. Erro de uso imprime a mensagem e a dica do `--help` e sai com 2.
- `args::help` imprime a ajuda sem sair.
- `args::reset` limpa as declarações.
- `-h` e `--help` são reservados. Spec inválida retorna 1 com `args: ...` no stderr.
- No bash 3.2 com `set -u`, expandir `ARGS_REST` vazio dá erro: use `${ARGS_REST[@]+"${ARGS_REST[@]}"}`.

## ui (0.2.0)

Texto para o usuário, no stdout. Cor quando o stdout é terminal; `NO_COLOR` desliga, `FORCE_COLOR` liga, `NO_COLOR` vence.

- `ui::color on|off|auto` troca o modo de cor na hora.
- Inline, sem quebra de linha, para compor: `echo "Status: $(ui::green ok)"`. `ui::bold`, `ui::dim`, `ui::italic`, `ui::underline`, `ui::red`, `ui::green`, `ui::yellow`, `ui::blue`, `ui::magenta`, `ui::cyan`, `ui::gray`.
- `ui::style "bold red" texto` combina estilos; estilo desconhecido retorna 1.
- `ui::title texto`: linha em branco, título em negrito azul e uma linha `─` embaixo.
- `ui::subtitle texto`: linha em branco e `› texto`.
- `ui::item texto`: `  • texto`.
- `ui::kv chave valor`: chave alinhada em `SHKIT_UI_KV_WIDTH` colunas (padrão 14).
- `ui::step atual total texto`: `[2/5] texto`.
- `ui::rule [largura]`: linha horizontal (padrão 60).

## prompt (0.3.0)

Leitura interativa. A pergunta só aparece com a entrada num terminal; com entrada redirecionada as funções só leem. Espaço nas pontas da resposta é removido. `SHKIT_PROMPT_PREFIX` vai antes de cada pergunta.

- `prompt::ask VAR "Pergunta" [padrão]` lê para `VAR`; Enter vazio usa o padrão, mostrado entre colchetes. Retorna 1 em fim de entrada (Ctrl-D) sem nada digitado.
- `prompt::secret VAR "Pergunta" [padrão]` igual, com digitação oculta e o padrão escondido.
- `prompt::confirm "Pergunta"` pergunta `[s/N]`; retorna 0 para s, S, y ou Y. Use antes de ação destrutiva: `prompt::confirm "Apagar o bucket?" || exit 0`.
- `prompt::pause ["Mensagem"]` espera o Enter.

## dotenv (0.3.0)

Arquivo `.env` num formato que shell (`source`), Node (`dotenv`, Next.js) e PHP (`phpdotenv`, Laravel) leem igual: `KEY='valor'`, ou `KEY="valor"` quando o valor tem aspa simples.

- `dotenv::get arquivo KEY` imprime o valor (última ocorrência, sem aspas). Retorna 1 se a chave não existe ou não dá para decodificar com segurança.
- `dotenv::set arquivo KEY valor` grava; chave existente é trocada na mesma linha. Cria o arquivo com 0600 e preserva permissão e symlink de arquivo existente. Retorna 3, sem tocar no arquivo, se o valor tem aspa simples junto de `"`, `\`, `$` ou crase, ou quebra de linha: não há formato comum.
- `dotenv::exposed arquivo` retorna 0 se o arquivo está num repo git e fora do `.gitignore`.
- Chave inválida (fora de `[A-Za-z_][A-Za-z0-9_]*`) retorna 2 nas três.
- Next.js expande `$VAR` também em aspas simples (dotenv-expand): valor com `$` pode chegar diferente lá.

## wizard (0.3.0)

Guia um humano, etapa por etapa, num procedimento manual. Cada etapa é uma função que começa com `wizard::stage`; `wizard::run` conta as etapas, mostra o banner (com a pasta do projeto e o `.env` em uso), roda na ordem e fecha com o resumo. O `.env` e o repo do GitHub são os do diretório atual: o script roda da raiz do projeto. `WIZARD_ENV_FILE` escolhe o `.env` (padrão `.env`); `WIZARD_FROM=N` começa da etapa N.

- `wizard::run "Título" etapa1 etapa2...; exit` roda tudo. Retorna 2 sem etapas, com etapa que não é função, `WIZARD_FROM` fora do intervalo ou etapa que não chamou `wizard::stage`. Com terminal interativo, espera o Enter entre uma etapa e outra, para o fim da etapa não sumir com a tela limpa. `WIZARD_CHECK=1` só valida a lista e imprime as etapas numeradas, sem perguntar nada. O `; exit` na última linha do script faz o bash ler o arquivo inteiro antes da primeira pergunta.
- `wizard::stage "Nome"` limpa a tela e mostra `▸ Etapa i/N · Nome`.
- `wizard::stop "motivo" [etapa]` encerra o wizard de propósito (espera longa: TTL, propagação, aprovação), com o resumo, o motivo e o comando para retomar (`WIZARD_FROM=N`, padrão a etapa atual). Sai com 0.
- `wizard::say texto` (sem texto, linha em branco), `wizard::step texto` (`•`), `wizard::note texto` (apagado), `wizard::warn texto` (`⚠`).
- `wizard::open url` abre no navegador; se não conseguir, pede para abrir à mão.
- `wizard::ask KEY "Pergunta" [regex]` e `wizard::ask_secret KEY "Pergunta" [regex]` leem para `$KEY` um valor obrigatório (resposta vazia pergunta de novo), com o valor já salvo no `.env` como padrão. Com regex, pergunta de novo até casar. Para valor opcional, use `prompt::ask`.
- `wizard::load KEY...` carrega do `.env` para `$KEY` o valor de uma etapa pulada com `WIZARD_FROM`; sem a chave no `.env`, retorna 1 com a mensagem para rodar de uma etapa anterior. Valor que vai só para o CI não tem como ser recarregado.
- `wizard::save KEY [valor]` grava `$KEY` (ou o valor) no `.env`. Na primeira gravação, sem `.env` e com `.env.example`, parte de uma cópia do example; e avisa se o `.env` pode ir para um commit. Valor sem formato comum (ver `dotenv::set`) vira pendência em vez de erro.
- `wizard::gh_secret NAME [valor]` e `wizard::gh_var NAME [valor]` gravam secret e variável do GitHub Actions no repo do diretório atual. Na primeira gravação do run, conferem `gh`, login e repo, mostram o repo e pedem confirmação. Valor vazio, `gh` não pronto, confirmação recusada ou erro do `gh` viram pendência com o motivo.
- `wizard::confirm "Pergunta"` e `wizard::pause ["Mensagem"]` repassam para o `prompt`.
- `wizard::todo texto` registra algo para fazer à mão, listado no resumo.

---
name: wizard
description: "Gera um wizard bash interativo, em cima do módulo wizard do shkit, que guia uma pessoa pelos passos que só ela pode fazer: criar credenciais em painéis de terceiros, configurar segredos de CI, provisionar contas, rodar uma migração ou virada única. Use quando um passo manual trava o trabalho do agente ou quando pedirem um script de setup guiado."
---

# Wizard

Um **wizard** é um script bash que conduz uma pessoa, etapa por etapa, num procedimento manual chato de fazer à mão e chato de reexplicar a uma IA toda vez. Ele abre cada URL, diz exatamente onde clicar e o que copiar, captura e valida os valores, grava onde eles pertencem (`.env`, GitHub Actions), confere o resultado quando dá para conferir, confirma antes de cada ação irreversível e mostra quantas etapas faltam.

A UX já está pronta no módulo `wizard` do shkit (API em [../shkit/api.md](../shkit/api.md), seção wizard): banner, progresso `Etapa i/N` contado sozinho, tela limpa por etapa com pausa entre elas, abertura de URL no macOS, Linux e WSL, valor obrigatório com validação por regex, digitação oculta, `.env` idempotente em formato que shell, Node e Laravel leem igual, aviso de `.env` fora do `.gitignore`, GitHub Actions com confirmação do repo, retomada com `WIZARD_FROM=N`, parada planejada com `wizard::stop` e resumo com as pendências. **O seu trabalho é delimitar o procedimento e escrever as etapas.** O script segue as regras da skill `shkit:shkit`; comportamento novo de UX entra no shkit, com teste e versão nova, e não no script gerado.

## 1. Delimitar o procedimento

Levante cada passo manual e cada valor capturado no caminho, a partir do que dá para ler antes de perguntar:

- **Setup de projeto:** `.env`, `.env.example`, `.env.*`, `README`, `docker-compose*`, a config do framework e o CI (`.github/workflows/*`, `azure-pipelines.yml`, `.gitlab-ci.yml`). Cada `secrets.*` ou `vars.*` do CI é um valor que o wizard produz. Leia também os comandos que o CI roda: a ferramenta pode exigir variáveis que o workflow não passa (o `sentry-cli` precisa de org e projeto, por exemplo). Workflow incompleto vira uma proposta de mudança para o usuário, não uma edição silenciosa.
- **Migração ou virada** (com ou sem repo): o estado atual, o estado de destino e as ações irreversíveis entre os dois. Meça o estado atual com comandos (`dig`, a API do provedor, a CLI) e planeje uma etapa que grava essa foto antes de mudar qualquer coisa; ela é a base para conferir a virada depois. Esperas longas (TTL, propagação, aprovação) dividem o wizard em sessões com `wizard::stop`.

Mostre ao usuário a lista ordenada de etapas e os valores de cada uma, e confirme: ele pode acrescentar, tirar ou reordenar.

**Pronto quando:** cada etapa tem nome e ordem, e para cada valor você sabe (a) onde a pessoa o obtém, (b) o formato dele, se tem um (vira regex no `wizard::ask`), (c) para onde ele vai (`.env`, GitHub Actions, os dois, ou lugar nenhum, porque há etapa que é só ação) e (d) se é segredo (digitação oculta) ou público.

## 2. Mapear o caminho de cada etapa

Para cada etapa, escreva o caminho exato que a pessoa segue: qual URL abrir, o que fazer lá, onde o valor aparece e qual variável ele preenche. Por exemplo: "Dashboard → Developers → API keys → Reveal test key → copiar". Onde você não conhece a tela atual ou o comando exato, consulte a documentação oficial; se ela não estiver acessível, use a melhor fonte que achar, diga ao usuário qual foi e ponha o caminho alternativo num `wizard::note`. Um passo inventado trava a pessoa no meio do wizard.

**Pronto quando:** toda etapa vira instruções concretas que um desconhecido conseguiria seguir.

## 3. Decidir onde o wizard vive e de onde roda

O `.env` e o repo do GitHub são os do diretório onde o wizard roda; o template faz `cd` para a raiz git desse diretório, e o banner mostra a pasta e o `.env` em uso.

- **Uso único, nesta máquina** (o caso padrão): o script fica no scratchpad ou em `scripts/` sem commit e é apagado quando o trabalho termina. Diga ao usuário de qual pasta rodar. Sem repo nenhum (uma migração solta), o `.env` cai na pasta atual: indique a pasta ou defina `WIZARD_ENV_FILE` no topo do script.
- **Caminho de setup repetível no repo,** para outras pessoas: o cabeçalho do template instala o shkit do GitHub na primeira execução, na máquina de quem roda; nada da lib vai para o repo. Diga isso ao usuário. Commite o wizard só quando ele quiser esse caminho no repo, e aponte para ele no README.

## 4. Escrever o wizard

Copie [template.sh](template.sh) para o destino, ajuste o `args::description` e troque a etapa de exemplo pelas suas, uma função por etapa, em ordem de dependência. Liste as funções no `wizard::run` da última linha: a ordem ali é a ordem de execução e o total é contado sozinho. O cabeçalho do template fica como está; suba o `SHKIT_MIN` só se usar função mais nova que ele (passo 1 da skill `shkit:shkit`).

- Cada etapa começa com `wizard::stage` e cuida de uma tarefa só. O `wizard::run` já pausa entre etapas, então a etapa termina na última ação.
- `wizard::open` antes de pedir o valor que está naquela página, fora de qualquer laço.
- `wizard::ask` para valor público e `wizard::ask_secret` para segredo; os dois exigem resposta. Valor com formato conhecido leva regex (`wizard::ask ZONE_ID "Zone ID:" '^[0-9a-f]{32}$'`).
- `wizard::save` para todo valor que precisa persistir, inclusive o que uma etapa seguinte usa. A etapa que depende de valor de outra começa com `wizard::load KEY`, para funcionar também quando foi retomada com `WIZARD_FROM`.
- `wizard::gh_secret`/`wizard::gh_var` só para os valores que o CI usa de fato, com o nome exato do `secrets.*`/`vars.*` do workflow. A lib já confirma o repo antes da primeira gravação.
- `wizard::confirm` antes de qualquer ação irreversível. O Enter responde "não", então formule a pergunta para "não" ser o caminho seguro ("Já removeu o DS no Registro.br?"), e a etapa sai sem agir quando a resposta for não.
- **Conferir em vez de confiar:** quando o resultado de uma ação é observável (uma consulta `dig`, um `GET` na API), a etapa confere num laço: confere, mostra o que falta, pergunta se quer conferir de novo e, na resposta não, chama `wizard::stop` com o motivo. Ponha cada conferência numa função própria, que dá para testar sozinha.
- **Espera longa** (TTL, propagação, aprovação de alguém): `wizard::stop "motivo"`, que mostra como retomar.
- **CI fora do GitHub** (Azure Pipelines, GitLab, AWS SSM ou Secrets Manager): escreva a gravação na própria etapa com a CLI do destino, depois de um `wizard::confirm`, e registre `wizard::todo` se a CLI falhar ou não existir.
- Variável preenchida por `wizard::ask` e lida depois pode gerar SC2154 no shellcheck: declare-a vazia no topo (`ZONE_ID=""`).
- O `; exit` continua na última linha, depois do `wizard::run`.

## 5. Verificar e entregar

- `bash -n` e `/bin/bash -n`, `shellcheck -x` e `chmod +x`.
- `WIZARD_CHECK=1 ./<script>.sh` valida a lista de etapas sem perguntar nada nem abrir navegador.
- As funções de conferência (parse de `dig`, de resposta de API) rodam sozinhas com uma entrada de exemplo: teste-as fora do wizard.
- Não rode o wizard de ponta a ponta: ele abre o navegador e espera uma pessoa. Confira por leitura que cada valor do passo 1 é capturado e chega aonde o passo 1 disse, e que cada `wizard::gh_secret` tem o nome exato de um `secrets.*` do CI.
- Diga ao usuário de onde rodar, como retomar (`WIZARD_FROM=N`) e o que fica pendente se o `gh` não estiver logado.

# Primeiros passos (dia 12)

Siga na ordem. Leva cerca de 40 minutos.

## 1. Rodar no seu computador

Pré-requisitos: **Node 22+**, **Git** e **MySQL 8** (ou MariaDB) instalados.

```bash
cd estoque-ia
git init -b main          # ANTES do npm install, para o Husky ativar os hooks
npm install
cp .env.example .env      # preencha DB_USER e DB_PASSWORD do seu MySQL
npm run db:reset          # cria o banco "estoque_ia" com dados de exemplo
npm run dev               # abra http://localhost:5173
```

A tela deve mostrar "API no ar · banco conectado".

> **Windows:** a pasta `.claude` é um atalho (symlink) para `.agents`. Se o Git no
> Windows transformar em arquivo de texto, apague `.claude` e rode no PowerShell como
> administrador: `New-Item -ItemType SymbolicLink -Path .claude -Target .agents`.
> Ou ative `git config --global core.symlinks true` antes de clonar.

## 2. Primeiro commit e GitHub

```bash
git config user.name "Seu Nome"
git config user.email "seu-email-do-github@exemplo.com"
git add -A
git commit -m "chore: estrutura inicial do projeto"
```

O hook vai rodar lint e type check antes. Se a mensagem não seguir Conventional
Commits, o commit é bloqueado: isso é esperado.

1. Crie um repositório **público** e **vazio** no GitHub chamado `estoque-ia`.
2. Envie:
   ```bash
   git remote add origin https://github.com/SEU_USUARIO/estoque-ia.git
   git push -u origin main
   ```

## 3. Segredos no GitHub

Em **Settings → Secrets and variables → Actions → New repository secret**:

| Nome | Para quê |
|---|---|
| `ANTHROPIC_API_KEY` | agente de revisão de PR (Claude Code Action) |
| `LLM_API_KEY` | evals do agente no CI (pode ser a mesma chave, a partir do dia 14) |

Para o Claude Code Action comentar nos PRs, instale também o app do Claude no
repositório: no terminal do Claude Code, rode `/install-github-app`. Se não der certo,
a alternativa gratuita para repositório público é o **CodeRabbit** (instalar o app do
GitHub em coderabbit.ai). A rubrica aceita qualquer agente de revisão.

## 4. Proteger a main

**Settings → Rules → Rulesets → New branch ruleset**:

- Nome: `proteger-main` · Enforcement: **Active**
- Target branches: **Include default branch**
- Marque:
  - ☑ Restrict deletions
  - ☑ Require a pull request before merging
  - ☑ Require status checks to pass → adicione **"Lint, type check, testes e evals"**
    e **"Segredos e dependências"** (eles aparecem na lista depois que o CI rodar uma vez)
  - ☑ Block force pushes

A partir daqui, nada entra na main sem PR e CI verde.

## 5. Primeiro PR (testa tudo)

```bash
git checkout -b docs/evidencia-da-dor
# coloque o print da conversa com a pessoa em docs/evidencias/ e preencha o README
git add -A
git commit -m "docs: adiciona evidência da dor e quem a sente"
git push -u origin docs/evidencia-da-dor
```

Abra o PR no GitHub usando o template. Confira:
- ☐ o CI rodou e ficou verde;
- ☐ o agente de revisão comentou;
- ☐ responda os comentários com um novo commit (ex.: `docs: ajusta texto conforme revisão`);
- ☐ só então faça o merge.

## 6. Hoje ainda: falar com a pessoa que tem a dor

Sem isso o projeto pode reprovar ("dor não nomeada" é eliminatório). Mensagem sugerida
para WhatsApp:

> Oi, [nome]! Estou fazendo um projeto de curso: um sistema para ajudar comércio a
> não perder produto vencido e a conferir mercadoria. Posso te fazer 4 perguntas
> rápidas? Pode responder por áudio.
> 1. Como você controla hoje o que está perto de vencer?
> 2. Mais ou menos quanto você perde por semana ou mês com produto vencido ou estragado?
> 3. Já aconteceu de o sistema ou caderno dizer que tinha um produto e não ter?
> 4. Quanto tempo leva para conferir uma entrega de fornecedor?
> Posso citar seu comércio no projeto?

Guarde o print (com autorização) em `docs/evidencias/` e coloque nome, evidência e
custo no README. Se a pessoa topar testar o produto no dia 16, vale "Majestoso".

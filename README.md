# Estoque IA

Controle de estoque para pequenos comércios com produtos perecíveis, com alerta de
validade, conferência de recebimento e um assistente de IA que consulta o estoque.

> 🚧 Em construção: entrega em 17/12/2026. Seções marcadas com **TODO** serão preenchidas.

**Produto no ar:** TODO  ·  **Vídeo de pitch:** TODO

---

## O problema

**Quem tem a dor:** TODO: nome do comércio e da pessoa (ex.: "Seu João, dono do
Mercadinho X, em Campinas").

**Evidência:** TODO: print da conversa / depoimento / foto do controle atual
(caderno, planilha). Salvar em `docs/evidencias/`.

**Quanto custa hoje:**
- TODO: número da pessoa (ex.: "joga fora cerca de R$ X por semana em vencidos",
  "gasta X horas por mês contando estoque").
- Contexto do setor: a 9ª Pesquisa Abrappe de Prevenção de Perdas estimou em
  **R$ 42,1 bilhões** as perdas do varejo brasileiro em 2025.
- Estudos com varejistas encontraram divergência entre sistema e estoque físico em
  cerca de **60% a 65% dos registros** (DeHoratius & Raman; ECR Retail Loss).

## A solução

| Dor | O que o Estoque IA faz |
|---|---|
| Produto vence na prateleira | Lista do que vence, sugestão de promoção e saída por FEFO |
| Sistema não bate com o físico | Todo movimento registrado com motivo; estoque nunca fica negativo |
| Nota não bate com o que chegou | IA lê a nota, conferente informa o que chegou, divergência registrada |
| Decidir rápido | Assistente responde em português usando os dados reais |

TODO: GIF ou print do produto.

## Arquitetura

```mermaid
flowchart LR
  U[Gerente<br/>navegador / celular] --> F[Frontend<br/>React + Vite]
  F -- /api --> B[Backend<br/>Express + zod]
  B --> DB[(MySQL<br/>triggers + views)]
  B --> A[Agente<br/>loop.ts]
  A -- tool calls --> T[Tools<br/>consultar_estoque<br/>listar_lotes_vencendo<br/>sugerir_compra<br/>registrar_perda*]
  T --> DB
  A <--> LLM[Provedor de LLM<br/>via variável de ambiente]
  A --> LOG[(agente_execucao<br/>agente_tool_call)]
```

\* ação irreversível: exige confirmação humana.

## Stack

TypeScript · Node 22 · Express 5 · zod · React 19 · Vite · MySQL 8 · Vitest ·
Playwright · ESLint · Husky · commitlint · GitHub Actions · Claude Code Action (revisão)

Decisões registradas em [docs/adr](docs/adr).

## Como rodar

Pré-requisitos: Node 22+ e MySQL 8 (ou MariaDB 10.5+).

```bash
npm install
cp .env.example .env      # preencha banco e chave do LLM
npm run db:reset          # cria o banco com dados de exemplo
npm run dev               # API :3000 · front :5173
```

Testes e qualidade:

```bash
npm run lint && npm run typecheck && npm test && npm run evals
```

## Custo estimado por mês

TODO (dia 16): hospedagem do front, da API, do banco e uso do LLM por pergunta.

## Quem fez o quê

Projeto individual: TODO (seu nome e usuário do GitHub).

## Specs e qualidade

- Critérios de aceite: [specs/](specs) (BDD, com IDs citados pelos testes)
- Guia para agentes de código: [AGENTS.md](AGENTS.md)

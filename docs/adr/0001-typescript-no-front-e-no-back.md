# ADR 0001: TypeScript no frontend e no backend (monorepo)

- **Status**: aceita
- **Data**: 12/12/2026

## Contexto

O projeto é feito por uma pessoa, com 5 dias até a entrega, e precisa de frontend,
backend com API própria, um agente com tools, lint, type check, Husky, CI, evals e e2e.

A primeira ideia foi usar **Python (FastAPI)** no backend, porque a previsão de demanda
com machine learning é mais simples em Python (pandas, scikit-learn).

## Decisão

Usar **TypeScript nas duas pontas**, em um monorepo com npm workspaces:
Express 5 + zod no backend e React + Vite no frontend. A previsão de demanda com ML
sai do escopo; fica a média móvel em SQL (`previsao_demanda`, modelo `media_movel_7d`).

## Motivos

- **Uma linguagem só**: um único conjunto de lint (ESLint), type check (`tsc`) e testes.
  Com Python seriam dois toolchains (ruff/mypy + eslint/tsc) e dois ambientes no CI.
- **Husky e commitlint** são do ecossistema Node; ficam naturais.
- **Tipos compartilhados** entre API e interface (ex.: formato do alerta e do lote).
- **zod** valida a entrada das rotas, os parâmetros das tools e o structured output do
  modelo com o mesmo schema.
- O agente é um loop de chamadas HTTP ao provedor de LLM: não precisa de Python.
- Os SDKs da Anthropic e da OpenAI têm versão oficial em TypeScript.

## Consequências

- (+) Menos configuração e menos tempo de setup, que é o recurso mais escasso.
- (+) O mesmo schema zod garante que o que o modelo devolve vira dado válido no banco.
- (−) Previsão de demanda com ML fica para depois da entrega. Se entrar, será um
  serviço separado em Python que lê `vw_vendas_diarias` e grava em `previsao_demanda`,
  sem mudar o resto do sistema.

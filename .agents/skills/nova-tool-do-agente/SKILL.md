---
name: nova-tool-do-agente
description: Cria uma nova tool para o agente de estoque seguindo o padrão do projeto (arquivo próprio, schema zod, tratamento de erro, log, teste e eval). Use sempre que for adicionar ou alterar uma tool em backend/src/agent/tools/.
---

# Criar uma tool do agente

Siga os passos na ordem. Não pule o teste nem o eval: a rubrica do projeto exige os dois.

## 1. Confirme a spec
Abra `specs/assistente.md` e ache o critério (ID `AST-xx`) que justifica a tool.
Se não existir, pare e proponha o critério antes de escrever código.

## 2. Crie o arquivo
`backend/src/agent/tools/<nome_da_tool>.ts`, um arquivo por tool, exportando um objeto:

```ts
import { z } from 'zod';
import type { Tool } from './tipos.js';

const parametros = z.object({
  dias: z.number().int().min(0).max(60).describe('Janela em dias a partir de hoje'),
});

export const listarLotesVencendo: Tool<typeof parametros> = {
  nome: 'listar_lotes_vencendo',
  descricao:
    'Lista lotes vencidos ou que vencem nos próximos N dias, com quantidade e valor em risco. ' +
    'Use quando o usuário perguntar sobre validade, vencimento ou perdas.',
  parametros,
  irreversivel: false,
  async executar(args, ctx) {
    const [linhas] = await ctx.db.query('SELECT ... WHERE dias_restantes <= ?', [args.dias]);
    return { lotes: linhas };
  },
};
```

Regras:
- `nome` em snake_case; `descricao` diz **quando** usar, não só o que faz.
- Parâmetros sempre com `.describe()`: o modelo lê isso.
- SQL sempre com placeholders `?`. Nunca concatene texto vindo do modelo.
- Tool que altera estoque: `irreversivel: true`. O loop pede confirmação antes de executar.
- Não trate erro dentro da tool só para esconder: lance o erro. O loop captura, grava no log
  e devolve ao modelo como resultado de erro.
- Devolva só os campos necessários (menos tokens, menos superfície de injection).

## 3. Registre
Adicione a tool em `backend/src/agent/tools/index.ts`.

## 4. Teste
Em `backend/test/tools/<nome>.test.ts`:
- caso feliz;
- argumento inválido (o schema zod recusa);
- erro do banco (o loop não cai).
Cite o ID da spec no nome do teste.

## 5. Eval
Em `evals/casos/`, pelo menos um caso em que uma pergunta natural leva o agente a chamar
esta tool com os argumentos certos. Atualize a tabela em `evals/casos/README.md`.

## 6. Verifique
```bash
npm run lint && npm run typecheck && npm test && npm run evals
```

## 7. PR
Commit `feat(agente): adiciona tool <nome>` e PR citando o `AST-xx`.

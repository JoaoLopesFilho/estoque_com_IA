# ADR 0002: Regras de integridade do estoque no banco (triggers)

- **Status**: aceita
- **Data**: 12/12/2026

## Contexto

A dor principal é a diferença entre o estoque do sistema e o físico. Uma causa comum é
o saldo ser alterado por caminhos diferentes (tela, importação, ajuste manual) sem
registro do motivo. Agora também existe um agente de IA que pode pedir alterações.

## Decisão

- O saldo fica em `lote.quantidade_atual` e **só muda por trigger** a partir de uma
  linha em `movimentacao`.
- Um trigger `BEFORE INSERT` impede saldo negativo e lote de outro produto.
- A venda sem lote escolhe o lote por FEFO dentro do banco.
- Erros de regra usam `SIGNAL SQLSTATE '45000'`, que a API converte em HTTP 422.

## Motivos

- Qualquer caminho de escrita (API, agente, script, alguém no cliente SQL) passa pelas
  mesmas regras. O agente não consegue "pular" uma validação.
- Toda alteração tem tipo, usuário, horário e motivo: o histórico explica a divergência.

## Consequências

- (+) Integridade garantida mesmo se o código da API tiver bug.
- (−) Lógica dividida entre TypeScript e SQL; documentada no AGENTS.md.
- (−) Limitação do MySQL: um comando não pode ler `lote` e disparar o trigger que
  atualiza `lote` (erro 1442). Contornado lendo o id antes ou com cursor.
- (−) Alguns bancos gerenciados exigem permissão extra para criar triggers com binlog
  ligado (`log_bin_trust_function_creators`). Checar no deploy.

# Feature: Controle de validade

**Para** não perder dinheiro com produtos vencidos
**Como** gerente de um comércio com perecíveis
**Quero** ver o que está vencendo a tempo de agir

## VAL-01: Listar lotes vencidos e vencendo

```gherkin
Cenário: lote dentro da janela de alerta aparece na lista
  Dado um produto "Leite integral 1L" com dias_alerta_validade = 4
  E um lote desse produto com 103 unidades que vence daqui a 3 dias
  Quando o gerente abre a tela de validade
  Então o lote aparece com situação "ATENÇÃO"
  E mostra 3 dias restantes, a quantidade e o custo em risco

Cenário: lote vencido com saldo aparece como vencido
  Dado um lote que venceu ontem e ainda tem 1,8 kg em estoque
  Quando o gerente abre a tela de validade
  Então o lote aparece no topo com situação "VENCIDO"

Cenário: lote sem saldo não aparece
  Dado um lote que vence amanhã com quantidade 0
  Quando o gerente abre a tela de validade
  Então o lote não aparece na lista
```

## VAL-02: Sugerir promoção quando o lote não vai vender a tempo

```gherkin
Cenário: sobra estimada maior que zero gera sugestão de promover
  Dado um lote com 103 unidades que vence em 3 dias
  E venda média de 13,4 unidades por dia nos últimos 14 dias
  Quando o sistema calcula a sobra estimada
  Então a sobra estimada é cerca de 49,6 unidades
  E a recomendação é "PROMOVER"

Cenário: lote que vende a tempo não gera sugestão
  Dado um lote com 14 unidades que vence em 4 dias
  E venda média de 8,9 unidades por dia
  Quando o sistema calcula a sobra estimada
  Então a recomendação é "vende a tempo"
```

## VAL-03: Saída por FEFO (primeiro que vence, primeiro que sai)

```gherkin
Cenário: venda sem lote informado usa o lote que vence primeiro
  Dado dois lotes válidos de leite, um vence hoje e outro em 3 dias
  Quando uma venda de 2 unidades é registrada sem informar o lote
  Então a baixa acontece no lote que vence hoje

Cenário: lote vencido não é usado na venda
  Dado um único lote de queijo, vencido ontem
  Quando uma venda de queijo é registrada
  Então a venda é recusada com a mensagem "Nenhum lote válido com saldo suficiente"
```

## VAL-04: Alertas diários de validade

```gherkin
Cenário: geração de alertas não duplica alerta aberto
  Dado um lote vencendo em 2 dias com um alerta "VALIDADE_PROXIMA" ainda não resolvido
  Quando a rotina de alertas roda de novo
  Então nenhum alerta novo é criado para esse lote

Cenário: prioridade alta para o que vence em até 2 dias
  Dado um lote que vence em 2 dias
  Quando a rotina de alertas roda
  Então é criado um alerta "VALIDADE_PROXIMA" com prioridade "ALTA"
```

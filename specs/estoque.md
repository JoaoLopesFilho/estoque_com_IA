# Feature: Painel e integridade do estoque

**Para** confiar no número que o sistema mostra
**Como** gerente
**Quero** ver a situação do estoque e registrar perdas com motivo

## EST-01: Painel com a situação do estoque

```gherkin
Cenário: resumo do dia
  Quando o gerente abre o painel
  Então vê: produtos em falta, lotes vencendo com urgência,
    dinheiro em risco por validade, perdas do mês e alertas abertos
  E a lista de produtos com situação "SEM ESTOQUE", "ABAIXO DO MÍNIMO",
    "ACIMA DO MÁXIMO" ou "OK"

Cenário: API fora do ar
  Dado que a API não responde
  Quando o gerente abre o painel
  Então vê uma mensagem de erro clara e um botão para tentar de novo
```

## EST-02: Registrar perda com motivo

```gherkin
Cenário: perda registrada
  Dado um lote com 53 unidades
  Quando o usuário registra perda de 3 com tipo "PERDA_AVARIA" e observação
  Então o saldo do lote passa a 50
  E a perda aparece no relatório de perdas do mês

Cenário: tipo de perda inválido
  Quando o usuário envia um tipo que não existe
  Então a API responde 400
```

## EST-03: Estoque nunca fica negativo

```gherkin
Cenário: saída maior que o saldo
  Dado um lote com 1,8 kg
  Quando alguém tenta registrar saída de 999 kg
  Então a API responde 422 com "Estoque insuficiente no lote"
  E o saldo continua 1,8 kg
```

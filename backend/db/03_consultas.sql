-- =====================================================================
--  ESTOQUE IA - Consultas prontas (uma por dor / tela do sistema)
--  Rode depois do 01_schema.sql e do 02_dados_exemplo.sql.
-- =====================================================================
USE estoque_ia;

-- ---------------------------------------------------------------------
-- TELA INICIAL (dashboard)
-- ---------------------------------------------------------------------

-- 1. Resumo em números
SELECT
  (SELECT COUNT(*) FROM vw_estoque_atual WHERE situacao IN ('SEM ESTOQUE','ABAIXO DO MÍNIMO'))
      AS produtos_em_falta,
  (SELECT COUNT(*) FROM vw_lotes_vencendo WHERE situacao IN ('VENCIDO','URGENTE'))
      AS lotes_vencendo_urgente,
  (SELECT COALESCE(SUM(custo_em_risco), 0) FROM vw_lotes_vencendo)
      AS dinheiro_em_risco_validade,
  (SELECT COALESCE(SUM(valor_custo), 0) FROM vw_perdas_mensais
    WHERE mes = DATE_FORMAT(CURDATE(), '%Y-%m'))
      AS perdas_do_mes,
  (SELECT COUNT(*) FROM alerta WHERE resolvido = FALSE)
      AS alertas_abertos;

-- 2. Alertas em aberto, mais urgentes primeiro
SELECT id, tipo, prioridade, origem, mensagem, criado_em
  FROM alerta
 WHERE resolvido = FALSE
 ORDER BY FIELD(prioridade, 'ALTA', 'MEDIA', 'BAIXA'), criado_em;


-- ---------------------------------------------------------------------
-- DOR 1: DIVERGÊNCIA ENTRE SISTEMA E ESTOQUE FÍSICO
-- ---------------------------------------------------------------------

-- 3. Acurácia de cada inventário
SELECT * FROM vw_acuracia_inventario ORDER BY inventario_id DESC;

-- 4. Itens que divergiram no último inventário
SELECT p.nome AS produto, l.codigo_lote, ii.quantidade_sistema,
       ii.quantidade_contada, ii.diferenca
  FROM inventario_item ii
  JOIN produto p ON p.id = ii.produto_id
  JOIN lote l    ON l.id = ii.lote_id
 WHERE ii.inventario_id = (SELECT MAX(id) FROM inventario)
   AND ii.diferenca <> 0
 ORDER BY ABS(ii.diferenca * l.custo_unitario) DESC;

-- 5. "Extrato" (kardex) de um produto: tudo que entrou e saiu, com saldo.
--    Ajuda a descobrir ONDE a divergência começou. Troque o produto_id.
SELECT m.data_hora, m.tipo, l.codigo_lote,
       IF(m.tipo IN ('ENTRADA','DEVOLUCAO_CLIENTE','AJUSTE_POSITIVO'),
          m.quantidade, -m.quantidade) AS quantidade,
       SUM(IF(m.tipo IN ('ENTRADA','DEVOLUCAO_CLIENTE','AJUSTE_POSITIVO'),
              m.quantidade, -m.quantidade))
           OVER (ORDER BY m.data_hora, m.id) AS saldo,
       u.nome AS usuario, m.observacao
  FROM movimentacao m
  JOIN lote l ON l.id = m.lote_id
  LEFT JOIN usuario u ON u.id = m.usuario_id
 WHERE m.produto_id = 1
 ORDER BY m.data_hora, m.id;

-- 6. Abrir um inventário cíclico (o sistema escolhe os 10 lotes de maior risco)
-- CALL sp_abrir_inventario_ciclico(1, 10);
-- ...a equipe digita as contagens:
-- UPDATE inventario_item SET quantidade_contada = 37 WHERE id = ?;
-- ...e ao finalizar, as diferenças viram ajustes automáticos:
-- CALL sp_finalizar_inventario(<id_do_inventario>, 1);


-- ---------------------------------------------------------------------
-- DOR 2: PRODUTOS COM VALIDADE CURTA
-- ---------------------------------------------------------------------

-- 7. Vencidos e vencendo, com o dinheiro em risco
SELECT * FROM vw_lotes_vencendo ORDER BY dias_restantes, custo_em_risco DESC;

-- 8. Ordem de separação FEFO: de qual lote tirar primeiro (troque o produto)
SELECT l.codigo_lote, l.data_validade, l.quantidade_atual
  FROM lote l
 WHERE l.produto_id = 1 AND l.quantidade_atual > 0
   AND (l.data_validade IS NULL OR l.data_validade >= CURDATE())
 ORDER BY l.data_validade IS NULL, l.data_validade;

-- 9. Sugestão de promoção: o lote vende a tempo no ritmo atual?
--    Se a venda média x dias restantes < saldo, vai sobrar -> promover.
SELECT v.produto, v.codigo_lote, v.dias_restantes, v.quantidade_atual,
       ROUND(d.media_dia, 1) AS venda_media_dia,
       ROUND(GREATEST(v.quantidade_atual - d.media_dia * (v.dias_restantes + 1), 0), 1)
           AS sobra_estimada,
       CASE WHEN v.quantidade_atual > d.media_dia * (v.dias_restantes + 1)
            THEN 'PROMOVER' ELSE 'vende a tempo' END AS recomendacao
  FROM vw_lotes_vencendo v
  JOIN lote l ON l.id = v.lote_id
  JOIN (SELECT produto_id, AVG(quantidade) AS media_dia
          FROM vw_vendas_diarias
         WHERE dia >= CURDATE() - INTERVAL 14 DAY
         GROUP BY produto_id) d ON d.produto_id = l.produto_id
 WHERE v.situacao <> 'VENCIDO'
 ORDER BY sobra_estimada DESC;

-- 10. Produtos que mais vencem (onde a compra está exagerada)
SELECT p.nome AS produto,
       SUM(m.quantidade) AS quantidade_perdida,
       ROUND(SUM(m.quantidade * l.custo_unitario), 2) AS valor_perdido
  FROM movimentacao m
  JOIN lote l    ON l.id = m.lote_id
  JOIN produto p ON p.id = m.produto_id
 WHERE m.tipo = 'PERDA_VENCIMENTO'
   AND m.data_hora >= CURDATE() - INTERVAL 30 DAY
 GROUP BY p.nome
 ORDER BY valor_perdido DESC;


-- ---------------------------------------------------------------------
-- DOR 3: FALTA E EXCESSO (COMPRAS)
-- ---------------------------------------------------------------------

-- 11. Situação do estoque de cada produto
SELECT produto, quantidade_disponivel, estoque_minimo, estoque_maximo, situacao
  FROM vw_estoque_atual
 ORDER BY FIELD(situacao, 'SEM ESTOQUE', 'ABAIXO DO MÍNIMO', 'ACIMA DO MÁXIMO', 'OK');

-- 12. Sugestão de compra:
--     precisa ter = venda média/dia x (prazo do fornecedor + 7 dias de cobertura)
--     sugestão    = precisa ter - o que tem disponível (se positivo)
SELECT e.produto, f.nome AS fornecedor, f.prazo_entrega_dias,
       e.quantidade_disponivel,
       ROUND(d.media_dia, 1) AS venda_media_dia,
       ROUND(e.quantidade_disponivel / NULLIF(d.media_dia, 0), 1) AS dias_de_cobertura,
       GREATEST(CEIL(d.media_dia * (f.prazo_entrega_dias + 7) - e.quantidade_disponivel), 0)
           AS sugestao_compra
  FROM vw_estoque_atual e
  JOIN produto p    ON p.id = e.produto_id
  JOIN fornecedor f ON f.id = p.fornecedor_padrao_id
  JOIN (SELECT produto_id, AVG(quantidade) AS media_dia
          FROM vw_vendas_diarias
         WHERE dia >= CURDATE() - INTERVAL 14 DAY
         GROUP BY produto_id) d ON d.produto_id = e.produto_id
 ORDER BY dias_de_cobertura;

-- 13. Previsão x realizado (para comparar modelos de IA depois)
SELECT p.nome AS produto, pd.data_referencia, pd.modelo,
       pd.quantidade_prevista, vd.quantidade AS realizado,
       ROUND(ABS(pd.quantidade_prevista - vd.quantidade), 2) AS erro
  FROM previsao_demanda pd
  JOIN produto p ON p.id = pd.produto_id
  LEFT JOIN vw_vendas_diarias vd
         ON vd.produto_id = pd.produto_id AND vd.dia = pd.data_referencia
 ORDER BY pd.data_referencia, p.nome;


-- ---------------------------------------------------------------------
-- DOR 4: ENTRADA (RECEBIMENTO)
-- ---------------------------------------------------------------------

-- 14. Notas pendentes de conferência
SELECT n.id, f.nome AS fornecedor, n.numero, n.data_emissao, n.status,
       COUNT(i.id) AS itens
  FROM nota_entrada n
  JOIN fornecedor f ON f.id = n.fornecedor_id
  JOIN nota_entrada_item i ON i.nota_id = n.id
 WHERE n.status = 'PENDENTE'
 GROUP BY n.id, f.nome, n.numero, n.data_emissao, n.status;

-- 15. Divergências no recebimento e ranking de fornecedores
SELECT * FROM vw_divergencias_recebimento;

SELECT fornecedor, COUNT(*) AS itens_com_divergencia,
       SUM(valor_divergencia) AS valor_total
  FROM vw_divergencias_recebimento
 GROUP BY fornecedor
 ORDER BY valor_total;

-- 16. Conferir um item ao receber (quantidade contada, lote e validade)
-- CALL sp_receber_item_nota(<id_item>, <qtd_contada>, 'LOTE123', '2027-01-20', <id_usuario>);


-- ---------------------------------------------------------------------
-- DOR 5: SAÍDA (VENDAS E PERDAS)
-- ---------------------------------------------------------------------

-- 17. Registrar uma venda: basta inserir os itens SEM lote.
--     O banco escolhe o lote por FEFO e dá baixa no estoque sozinho.
-- INSERT INTO venda (usuario_id) VALUES (3);
-- INSERT INTO venda_item (venda_id, produto_id, quantidade, preco_unitario)
-- VALUES (LAST_INSERT_ID(), 1, 2, 5.49);

-- 18. Registrar uma perda (avaria, vencimento, furto, consumo interno)
-- INSERT INTO movimentacao (lote_id, tipo, quantidade, usuario_id, observacao)
-- VALUES (<id_lote>, 'PERDA_AVARIA', 1, 2, 'Embalagem rasgada');

-- 19. Perdas do mês por tipo e categoria
SELECT * FROM vw_perdas_mensais ORDER BY mes DESC, valor_custo DESC;

-- 20. Vendas por dia da semana (mostra o pico de fim de semana)
SELECT ELT(dia_semana, 'Dom','Seg','Ter','Qua','Qui','Sex','Sáb') AS dia,
       ROUND(SUM(faturamento) / COUNT(DISTINCT dia), 2) AS faturamento_medio
  FROM vw_vendas_diarias
 GROUP BY dia_semana
 ORDER BY dia_semana;


-- ---------------------------------------------------------------------
-- IA: DADOS PARA TREINAR E DETECTAR ANOMALIAS
-- ---------------------------------------------------------------------

-- 21. Dataset para previsão de demanda (exporte em CSV para o Python)
SELECT produto_id, dia, dia_semana, quantidade FROM vw_vendas_diarias
 ORDER BY produto_id, dia;

-- 22. Anomalia simples: dias em que a perda de um produto ficou muito
--     acima do normal dele (média + 2 desvios-padrão)
SELECT x.produto, x.dia, x.perda,
       ROUND(s.media, 2) AS media, ROUND(s.desvio, 2) AS desvio
  FROM (SELECT p.nome AS produto, m.produto_id, DATE(m.data_hora) AS dia,
               SUM(m.quantidade) AS perda
          FROM movimentacao m JOIN produto p ON p.id = m.produto_id
         WHERE m.tipo LIKE 'PERDA%' OR m.tipo = 'AJUSTE_NEGATIVO'
         GROUP BY p.nome, m.produto_id, DATE(m.data_hora)) x
  JOIN (SELECT produto_id, AVG(perda) AS media, STDDEV(perda) AS desvio
          FROM (SELECT produto_id, DATE(data_hora) AS dia, SUM(quantidade) AS perda
                  FROM movimentacao
                 WHERE tipo LIKE 'PERDA%' OR tipo = 'AJUSTE_NEGATIVO'
                 GROUP BY produto_id, DATE(data_hora)) t
         GROUP BY produto_id) s ON s.produto_id = x.produto_id
 WHERE x.perda > s.media + 2 * s.desvio;

-- 23. Gerar os alertas do dia (agende para rodar toda manhã)
-- CALL sp_gerar_alertas();

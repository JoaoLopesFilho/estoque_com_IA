-- =====================================================================
--  ESTOQUE IA - Dados de exemplo (mercadinho de bairro fictício)
--  Rode depois do 01_schema.sql.
--
--  As datas são relativas ao dia em que o script roda (CURDATE()),
--  então a demonstração sempre mostra produtos vencendo "hoje".
--  Todos os nomes, CNPJs e e-mails são fictícios.
-- =====================================================================
USE estoque_ia;

-- ---------------------------------------------------------------------
-- Cadastros
-- ---------------------------------------------------------------------
INSERT INTO usuario (nome, email, senha_hash, perfil) VALUES
 ('Ana Gerente',   'ana@mercadinho.exemplo',   '$2b$12$hash_de_exemplo_troque', 'GERENTE'),
 ('Bruno Estoque', 'bruno@mercadinho.exemplo', '$2b$12$hash_de_exemplo_troque', 'OPERADOR'),
 ('Carla Caixa',   'carla@mercadinho.exemplo', '$2b$12$hash_de_exemplo_troque', 'OPERADOR');

INSERT INTO categoria (nome) VALUES
 ('Laticínios'), ('Padaria'), ('Hortifruti'), ('Mercearia'), ('Bebidas'), ('Limpeza');

INSERT INTO fornecedor (nome, cnpj, telefone, email, prazo_entrega_dias) VALUES
 ('Laticínios Vale Verde (fictício)',     '00.000.000/0001-01', '(19) 0000-0001', 'vendas@valeverde.exemplo', 1),
 ('Panificadora Pão Nosso (fictício)',     '00.000.000/0001-02', '(19) 0000-0002', 'pedidos@paonosso.exemplo', 1),
 ('Hortifruti Atacado Região (fictício)', '00.000.000/0001-03', '(19) 0000-0003', 'contato@hortiatacado.exemplo', 1),
 ('Distribuidora Alimentos SP (fictício)', '00.000.000/0001-04', '(19) 0000-0004', 'comercial@distsp.exemplo', 5),
 ('Bebidas & Cia (fictício)',              '00.000.000/0001-05', '(19) 0000-0005', 'pedidos@bebidascia.exemplo', 3);

--                sku      barras           nome                          cat forn un    custo  venda perec alerta min   max
INSERT INTO produto (sku, codigo_barras, nome, categoria_id, fornecedor_padrao_id, unidade,
                     preco_custo, preco_venda, perecivel, dias_alerta_validade,
                     estoque_minimo, estoque_maximo) VALUES
 ('LAT-001', '7890000000011', 'Leite integral 1L',            1, 1, 'UN',  3.90,  5.49, TRUE,  4,  24,  120),
 ('LAT-002', '7890000000028', 'Iogurte natural 170g',         1, 1, 'UN',  1.80,  3.29, TRUE,  5,  16,   80),
 ('LAT-003', '7890000000035', 'Queijo muçarela fatiado (kg)', 1, 1, 'KG', 32.00, 49.90, TRUE,  5,   3,   15),
 ('PAD-001', '7890000000042', 'Pão de forma 500g',            2, 2, 'UN',  5.20,  8.99, TRUE,  2,  10,   50),
 ('HOR-001', '2000000000015', 'Banana prata (kg)',            3, 3, 'KG',  3.10,  6.49, TRUE,  2,  15,   80),
 ('MER-001', '7890000000059', 'Arroz tipo 1 5kg',             4, 4, 'UN', 19.50, 27.90, FALSE, 30, 15,  120),
 ('MER-002', '7890000000066', 'Feijão carioca 1kg',           4, 4, 'UN',  6.10,  8.99, FALSE, 30, 25,  200),
 ('MER-003', '7890000000073', 'Café torrado 500g',            4, 4, 'UN', 14.80, 21.90, FALSE, 30, 30,  150),
 ('BEB-001', '7890000000080', 'Refrigerante cola 2L',         5, 5, 'UN',  6.30,  9.99, FALSE, 30, 40,  300),
 ('LIM-001', '7890000000097', 'Detergente 500ml',             6, 4, 'UN',  1.70,  2.79, FALSE, 30, 20,  150);


-- ---------------------------------------------------------------------
-- Histórico de 30 dias (entradas, vendas e perdas por vencimento)
-- Gerado por uma procedure temporária para ficar realista:
--   * perecíveis chegam a cada 7 dias, compra ~30% acima da demanda
--     (o que sobra vence -> PERDA_VENCIMENTO, como na vida real)
--   * não perecíveis chegam uma vez, em quantidade grande
--   * fim de semana vende ~40% mais
-- ---------------------------------------------------------------------
DELIMITER $$
CREATE PROCEDURE sp_tmp_gerar_historico()
BEGIN
    DECLARE d        INT DEFAULT 31;
    DECLARE v_dia    DATE;
    DECLARE v_venda  INT;
    DECLARE v_lote   INT;
    DECLARE v_qtd    DECIMAL(12,3);
    DECLARE v_fim    BOOLEAN;
    DECLARE v_lid    INT;
    DECLARE v_lqtd   DECIMAL(12,3);

    -- demanda média diária de cada produto
    DROP TEMPORARY TABLE IF EXISTS tmp_demanda;
    CREATE TEMPORARY TABLE tmp_demanda (produto_id INT, base DECIMAL(8,3), validade_dias INT);
    INSERT INTO tmp_demanda VALUES
      (1, 12, 10), (2, 8, 14), (3, 2.2, 12), (4, 6, 8), (5, 9.5, 6),
      (6, 3, NULL), (7, 5, NULL), (8, 4, NULL), (9, 10, NULL), (10, 4, NULL);

    WHILE d >= 1 DO
        SET v_dia = CURDATE() - INTERVAL d DAY;

        -- 1) ENTRADAS -------------------------------------------------
        -- não perecíveis: uma entrada grande no primeiro dia
        IF d = 31 THEN
            INSERT INTO lote (produto_id, codigo_lote, data_validade, custo_unitario)
            SELECT p.id, CONCAT('H', DATE_FORMAT(v_dia, '%y%m%d')),
                   v_dia + INTERVAL 1 YEAR, p.preco_custo
              FROM produto p JOIN tmp_demanda t ON t.produto_id = p.id
             WHERE p.perecivel = FALSE;
        END IF;
        -- perecíveis: nova entrada a cada 7 dias (banana a cada 4 dias)
        INSERT INTO lote (produto_id, codigo_lote, data_validade, custo_unitario)
        SELECT p.id, CONCAT('H', DATE_FORMAT(v_dia, '%y%m%d')),
               v_dia + INTERVAL t.validade_dias DAY, p.preco_custo
          FROM produto p JOIN tmp_demanda t ON t.produto_id = p.id
         WHERE p.perecivel = TRUE
           AND MOD(31 - d, IF(p.id = 5, 4, 7)) = 0;

        -- gera a movimentação de ENTRADA para os lotes criados hoje
        BEGIN
            DECLARE cur_ent CURSOR FOR
                SELECT l.id,
                       ROUND(t.base * IF(p.perecivel, IF(p.id = 5, 4, 7) * 1.30, 40),
                             IF(p.unidade = 'KG', 1, 0))
                  FROM lote l
                  JOIN produto p     ON p.id = l.produto_id
                  JOIN tmp_demanda t ON t.produto_id = p.id
                 WHERE l.codigo_lote = CONCAT('H', DATE_FORMAT(v_dia, '%y%m%d'))
                   AND l.quantidade_atual = 0
                   AND NOT EXISTS (SELECT 1 FROM movimentacao m WHERE m.lote_id = l.id);
            DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim = TRUE;
            SET v_fim = FALSE;
            OPEN cur_ent;
            ent: LOOP
                FETCH cur_ent INTO v_lid, v_lqtd;
                IF v_fim THEN LEAVE ent; END IF;
                INSERT INTO movimentacao (lote_id, tipo, quantidade, data_hora, usuario_id, observacao)
                VALUES (v_lid, 'ENTRADA', v_lqtd, TIMESTAMP(v_dia, '07:30:00'), 2, 'Carga histórica');
            END LOOP;
            CLOSE cur_ent;
        END;

        -- 2) VENDAS DO DIA (uma venda consolidada por dia) -------------
        INSERT INTO venda (data_hora, usuario_id, canal)
        VALUES (TIMESTAMP(v_dia, '18:00:00'), 3, 'LOJA');
        SET v_venda = LAST_INSERT_ID();

        BEGIN
            DECLARE v_pid   INT;
            DECLARE v_base  DECIMAL(8,3);
            DECLARE v_preco DECIMAL(10,2);
            DECLARE v_un    VARCHAR(5);
            DECLARE cur_vd CURSOR FOR
                SELECT p.id, t.base, p.preco_venda, p.unidade
                  FROM produto p JOIN tmp_demanda t ON t.produto_id = p.id;
            DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim = TRUE;
            SET v_fim = FALSE;
            OPEN cur_vd;
            vd: LOOP
                FETCH cur_vd INTO v_pid, v_base, v_preco, v_un;
                IF v_fim THEN LEAVE vd; END IF;

                -- fim de semana +40%, mais uma variação determinística de -2 a +2
                SET v_qtd = v_base * IF(DAYOFWEEK(v_dia) IN (1,7), 1.4, 1.0)
                            + (MOD(d * 7 + v_pid * 3, 5) - 2) * IF(v_un = 'KG', 0.4, 1);
                SET v_qtd = GREATEST(ROUND(v_qtd, IF(v_un = 'KG', 1, 0)), 0);

                -- só vende se houver lote válido com saldo (senão é ruptura)
                SET v_lote = NULL;
                SELECT id INTO v_lote FROM lote
                 WHERE produto_id = v_pid AND quantidade_atual >= v_qtd
                   AND (data_validade IS NULL OR data_validade >= v_dia)
                 LIMIT 1;

                IF v_qtd > 0 AND v_lote IS NOT NULL THEN
                    INSERT INTO venda_item (venda_id, produto_id, quantidade, preco_unitario)
                    VALUES (v_venda, v_pid, v_qtd, v_preco);   -- lote escolhido por FEFO
                END IF;
            END LOOP;
            CLOSE cur_vd;
        END;

        -- 3) FIM DO DIA: o que venceu hoje e sobrou vira perda --------
        BEGIN
            DECLARE cur_pd CURSOR FOR
                SELECT id, quantidade_atual FROM lote
                 WHERE data_validade <= v_dia AND quantidade_atual > 0;
            DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim = TRUE;
            SET v_fim = FALSE;
            OPEN cur_pd;
            pd: LOOP
                FETCH cur_pd INTO v_lid, v_lqtd;
                IF v_fim THEN LEAVE pd; END IF;
                INSERT INTO movimentacao (lote_id, tipo, quantidade, data_hora, usuario_id, observacao)
                VALUES (v_lid, 'PERDA_VENCIMENTO', v_lqtd, TIMESTAMP(v_dia, '21:00:00'), 2,
                        'Retirado da gôndola - vencido');
            END LOOP;
            CLOSE cur_pd;
        END;

        SET d = d - 1;
    END WHILE;

    DROP TEMPORARY TABLE tmp_demanda;
END$$
DELIMITER ;

CALL sp_tmp_gerar_historico();
DROP PROCEDURE sp_tmp_gerar_historico;

-- Algumas perdas avulsas no histórico (avaria e consumo interno)
-- (o id do lote vai para uma variável antes: o MySQL não deixa o mesmo
--  comando ler a tabela lote e disparar o trigger que atualiza lote)
SET @lote_refri = (SELECT id FROM lote WHERE produto_id = 9 ORDER BY id LIMIT 1);
SET @lote_cafe  = (SELECT id FROM lote WHERE produto_id = 8 ORDER BY id LIMIT 1);
INSERT INTO movimentacao (lote_id, tipo, quantidade, data_hora, usuario_id, observacao) VALUES
 (@lote_refri, 'PERDA_AVARIA',    3, NOW() - INTERVAL 12 DAY, 2, 'Fardo caiu no depósito'),
 (@lote_cafe,  'CONSUMO_INTERNO', 2, NOW() - INTERVAL 6 DAY,  1, 'Copa dos funcionários');


-- ---------------------------------------------------------------------
-- Situação de HOJE (para a demonstração)
-- ---------------------------------------------------------------------

-- Nota de ontem do laticínio: chegou MENOS leite do que diz a nota
INSERT INTO nota_entrada (fornecedor_id, numero, chave_acesso, data_emissao, data_recebimento)
VALUES (1, '48213', '35000000000000000000550010000482131000000001',
        CURDATE() - INTERVAL 1 DAY, TIMESTAMP(CURDATE() - INTERVAL 1 DAY, '08:10:00'));
SET @nota1 = LAST_INSERT_ID();

INSERT INTO nota_entrada_item (nota_id, produto_id, quantidade_nota, custo_unitario) VALUES
 (@nota1, 1, 120, 3.90),   -- leite
 (@nota1, 2,  48, 1.80);   -- iogurte
SET @item_leite = (SELECT id FROM nota_entrada_item WHERE nota_id = @nota1 AND produto_id = 1);
SET @item_iog   = (SELECT id FROM nota_entrada_item WHERE nota_id = @nota1 AND produto_id = 2);

CALL sp_receber_item_nota(@item_leite, 108, 'L-48213-A', CURDATE() + INTERVAL 3 DAY,  2);  -- faltaram 12
CALL sp_receber_item_nota(@item_iog,    48, 'L-48213-B', CURDATE() + INTERVAL 12 DAY, 2);

-- Nota da distribuidora ainda não conferida (aparece como PENDENTE)
INSERT INTO nota_entrada (fornecedor_id, numero, data_emissao)
VALUES (4, '99102', CURDATE());
INSERT INTO nota_entrada_item (nota_id, produto_id, quantidade_nota, custo_unitario) VALUES
 (LAST_INSERT_ID(), 8, 60, 14.80),
 (LAST_INSERT_ID(), 6, 40, 19.50);

-- Lote de queijo esquecido no fundo da câmara fria: venceu ontem
INSERT INTO lote (produto_id, codigo_lote, data_validade, custo_unitario)
VALUES (3, 'Q-ESQUECIDO', CURDATE() - INTERVAL 1 DAY, 32.00);
INSERT INTO movimentacao (lote_id, tipo, quantidade, data_hora, usuario_id, observacao)
VALUES (LAST_INSERT_ID(), 'ENTRADA', 1.8, NOW() - INTERVAL 9 DAY, 2, 'Entrada sem conferência');

-- Banana que chegou ontem e vence depois de amanhã
INSERT INTO lote (produto_id, codigo_lote, data_validade, custo_unitario)
VALUES (5, 'B-ONTEM', CURDATE() + INTERVAL 2 DAY, 3.10);
INSERT INTO movimentacao (lote_id, tipo, quantidade, data_hora, usuario_id)
VALUES (LAST_INSERT_ID(), 'ENTRADA', 40, NOW() - INTERVAL 1 DAY, 2);


-- ---------------------------------------------------------------------
-- Inventário cíclico de hoje: a contagem achou diferenças
-- ---------------------------------------------------------------------
CALL sp_abrir_inventario_ciclico(1, 8);
SET @inv = (SELECT MAX(id) FROM inventario);

-- Por padrão, a contagem bate com o sistema...
UPDATE inventario_item SET quantidade_contada = quantidade_sistema WHERE inventario_id = @inv;
-- ...mas em alguns itens não bateu (furto, erro de bipagem, avaria não lançada)
UPDATE inventario_item SET quantidade_contada = GREATEST(quantidade_sistema - 5, 0)
 WHERE inventario_id = @inv AND produto_id = 1;     -- leite: faltam 5
UPDATE inventario_item SET quantidade_contada = GREATEST(quantidade_sistema - 1.2, 0)
 WHERE inventario_id = @inv AND produto_id = 5;     -- banana: perda de peso/avaria
UPDATE inventario_item SET quantidade_contada = quantidade_sistema + 2
 WHERE inventario_id = @inv AND produto_id = 2;     -- iogurte: 2 a mais (entrada lançada errado)

CALL sp_finalizar_inventario(@inv, 1);


-- ---------------------------------------------------------------------
-- Previsão "baseline" (média móvel de 7 dias) para os próximos 7 dias.
-- Depois o modelo de IA grava aqui também, com outro nome em "modelo",
-- e dá para comparar qual acerta mais.
-- ---------------------------------------------------------------------
INSERT INTO previsao_demanda (produto_id, data_referencia, quantidade_prevista, modelo)
SELECT m.produto_id, CURDATE() + INTERVAL n.n DAY, m.media, 'media_movel_7d'
  FROM (SELECT produto_id, ROUND(AVG(quantidade), 3) AS media
          FROM vw_vendas_diarias
         WHERE dia >= CURDATE() - INTERVAL 7 DAY
         GROUP BY produto_id) m
 CROSS JOIN (SELECT 0 AS n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3
             UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6) n;

-- Alertas do dia
CALL sp_gerar_alertas();

-- =====================================================================
--  ESTOQUE IA - Banco de dados
--  Compatível com MySQL 8.0+ e MariaDB 10.5+
--
--  Cada parte do banco resolve uma das dores levantadas na pesquisa:
--    1. Divergência sistema x físico  -> movimentacao (tudo rastreado),
--                                        inventario / inventario_item
--    2. Validade curta (perecíveis)    -> lote (validade por lote) + FEFO
--    3. Falta / excesso de estoque     -> estoque_minimo/maximo,
--                                        previsao_demanda
--    4. Entrada (recebimento)          -> nota_entrada / nota_entrada_item
--                                        (quantidade da nota x recebida)
--    5. Saída (vendas e perdas)        -> venda / venda_item, tipos de
--                                        perda na movimentacao
--    6. IA                             -> alerta, previsao_demanda,
--                                        agente_execucao / agente_tool_call e
--                                        views prontas para treino
-- =====================================================================

DROP DATABASE IF EXISTS estoque_ia;
CREATE DATABASE estoque_ia CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE estoque_ia;

-- ---------------------------------------------------------------------
-- CADASTROS BÁSICOS
-- ---------------------------------------------------------------------

CREATE TABLE usuario (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    nome          VARCHAR(100) NOT NULL,
    email         VARCHAR(150) NOT NULL UNIQUE,
    senha_hash    VARCHAR(255) NOT NULL,          -- nunca guardar senha pura
    perfil        ENUM('ADMIN','GERENTE','OPERADOR') NOT NULL DEFAULT 'OPERADOR',
    ativo         BOOLEAN NOT NULL DEFAULT TRUE,
    criado_em     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE categoria (
    id    INT AUTO_INCREMENT PRIMARY KEY,
    nome  VARCHAR(80) NOT NULL UNIQUE
);

CREATE TABLE fornecedor (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    nome                VARCHAR(150) NOT NULL,
    cnpj                VARCHAR(18) UNIQUE,
    telefone            VARCHAR(20),
    email               VARCHAR(150),
    prazo_entrega_dias  INT NOT NULL DEFAULT 2,   -- usado na sugestão de compra
    ativo               BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE produto (
    id                    INT AUTO_INCREMENT PRIMARY KEY,
    sku                   VARCHAR(30) NOT NULL UNIQUE,
    codigo_barras         VARCHAR(14) UNIQUE,      -- EAN-13 / DUN-14
    nome                  VARCHAR(150) NOT NULL,
    categoria_id          INT NOT NULL,
    fornecedor_padrao_id  INT,
    unidade               ENUM('UN','KG','L','CX','PCT','M') NOT NULL DEFAULT 'UN',
    preco_custo           DECIMAL(10,2) NOT NULL DEFAULT 0,
    preco_venda           DECIMAL(10,2) NOT NULL DEFAULT 0,
    perecivel             BOOLEAN NOT NULL DEFAULT FALSE,
    dias_alerta_validade  INT NOT NULL DEFAULT 7,  -- avisar X dias antes de vencer
    estoque_minimo        DECIMAL(12,3) NOT NULL DEFAULT 0,
    estoque_maximo        DECIMAL(12,3),
    ativo                 BOOLEAN NOT NULL DEFAULT TRUE,
    criado_em             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_produto_categoria  FOREIGN KEY (categoria_id) REFERENCES categoria(id),
    CONSTRAINT fk_produto_fornecedor FOREIGN KEY (fornecedor_padrao_id) REFERENCES fornecedor(id),
    CONSTRAINT ck_produto_precos CHECK (preco_custo >= 0 AND preco_venda >= 0)
);

-- ---------------------------------------------------------------------
-- LOTES: o estoque fica guardado por lote, cada um com sua validade.
-- Produto sem validade usa um lote "PADRAO" com data_validade NULL.
-- ---------------------------------------------------------------------
CREATE TABLE lote (
    id                INT AUTO_INCREMENT PRIMARY KEY,
    produto_id        INT NOT NULL,
    codigo_lote       VARCHAR(40) NOT NULL,
    data_fabricacao   DATE,
    data_validade     DATE,
    quantidade_atual  DECIMAL(12,3) NOT NULL DEFAULT 0,  -- atualizada só por trigger
    custo_unitario    DECIMAL(10,2) NOT NULL DEFAULT 0,
    criado_em         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_lote_produto FOREIGN KEY (produto_id) REFERENCES produto(id),
    CONSTRAINT uq_lote UNIQUE (produto_id, codigo_lote),
    CONSTRAINT ck_lote_qtd CHECK (quantidade_atual >= 0)
);
CREATE INDEX ix_lote_validade ON lote (data_validade);

-- ---------------------------------------------------------------------
-- ENTRADA: nota fiscal do fornecedor x o que realmente chegou
-- ---------------------------------------------------------------------
CREATE TABLE nota_entrada (
    id                INT AUTO_INCREMENT PRIMARY KEY,
    fornecedor_id     INT NOT NULL,
    numero            VARCHAR(20) NOT NULL,
    serie             VARCHAR(5) DEFAULT '1',
    chave_acesso      CHAR(44) UNIQUE,             -- chave da NF-e (leitura do XML/QR)
    data_emissao      DATE NOT NULL,
    data_recebimento  DATETIME,
    usuario_id        INT,
    status            ENUM('PENDENTE','CONFERIDA','COM_DIVERGENCIA') NOT NULL DEFAULT 'PENDENTE',
    observacao        VARCHAR(255),
    CONSTRAINT fk_nota_fornecedor FOREIGN KEY (fornecedor_id) REFERENCES fornecedor(id),
    CONSTRAINT fk_nota_usuario    FOREIGN KEY (usuario_id) REFERENCES usuario(id)
);

CREATE TABLE nota_entrada_item (
    id                   INT AUTO_INCREMENT PRIMARY KEY,
    nota_id              INT NOT NULL,
    produto_id           INT NOT NULL,
    lote_id              INT,                       -- preenchido na conferência
    quantidade_nota      DECIMAL(12,3) NOT NULL,    -- o que a nota diz
    quantidade_recebida  DECIMAL(12,3),             -- o que foi contado na doca
    custo_unitario       DECIMAL(10,2) NOT NULL DEFAULT 0,
    divergencia          DECIMAL(12,3) AS (quantidade_recebida - quantidade_nota) STORED,
    CONSTRAINT fk_nei_nota    FOREIGN KEY (nota_id) REFERENCES nota_entrada(id) ON DELETE CASCADE,
    CONSTRAINT fk_nei_produto FOREIGN KEY (produto_id) REFERENCES produto(id),
    CONSTRAINT fk_nei_lote    FOREIGN KEY (lote_id) REFERENCES lote(id),
    CONSTRAINT ck_nei_qtd CHECK (quantidade_nota > 0)
);

-- ---------------------------------------------------------------------
-- SAÍDA: vendas
-- ---------------------------------------------------------------------
CREATE TABLE venda (
    id           INT AUTO_INCREMENT PRIMARY KEY,
    data_hora    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    usuario_id   INT,
    canal        ENUM('LOJA','ONLINE','TELEFONE') NOT NULL DEFAULT 'LOJA',
    valor_total  DECIMAL(12,2) NOT NULL DEFAULT 0,   -- somado por trigger
    CONSTRAINT fk_venda_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id)
);
CREATE INDEX ix_venda_data ON venda (data_hora);

CREATE TABLE venda_item (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    venda_id        INT NOT NULL,
    produto_id      INT NOT NULL,
    lote_id         INT,        -- se vier NULL, o banco escolhe o lote por FEFO
    quantidade      DECIMAL(12,3) NOT NULL,
    preco_unitario  DECIMAL(10,2) NOT NULL,
    CONSTRAINT fk_vi_venda   FOREIGN KEY (venda_id) REFERENCES venda(id) ON DELETE CASCADE,
    CONSTRAINT fk_vi_produto FOREIGN KEY (produto_id) REFERENCES produto(id),
    CONSTRAINT fk_vi_lote    FOREIGN KEY (lote_id) REFERENCES lote(id),
    CONSTRAINT ck_vi_qtd CHECK (quantidade > 0)
);

-- ---------------------------------------------------------------------
-- INVENTÁRIO: contagem física x sistema
-- ---------------------------------------------------------------------
CREATE TABLE inventario (
    id           INT AUTO_INCREMENT PRIMARY KEY,
    tipo         ENUM('GERAL','CICLICO') NOT NULL DEFAULT 'CICLICO',
    status       ENUM('ABERTO','FINALIZADO') NOT NULL DEFAULT 'ABERTO',
    data_inicio  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    data_fim     DATETIME,
    usuario_id   INT,
    CONSTRAINT fk_inv_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id)
);

CREATE TABLE inventario_item (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    inventario_id       INT NOT NULL,
    produto_id          INT NOT NULL,
    lote_id             INT NOT NULL,
    quantidade_sistema  DECIMAL(12,3) NOT NULL,   -- "foto" do sistema na abertura
    quantidade_contada  DECIMAL(12,3),            -- digitado por quem contou
    diferenca           DECIMAL(12,3) AS (quantidade_contada - quantidade_sistema) STORED,
    CONSTRAINT fk_ii_inv     FOREIGN KEY (inventario_id) REFERENCES inventario(id) ON DELETE CASCADE,
    CONSTRAINT fk_ii_produto FOREIGN KEY (produto_id) REFERENCES produto(id),
    CONSTRAINT fk_ii_lote    FOREIGN KEY (lote_id) REFERENCES lote(id)
);

-- ---------------------------------------------------------------------
-- MOVIMENTAÇÃO: o "extrato" do estoque. Toda entrada, saída, perda e
-- ajuste vira uma linha aqui. É a fonte da verdade e o principal dado
-- para a IA (detecção de anomalias, previsão de demanda).
-- ---------------------------------------------------------------------
CREATE TABLE movimentacao (
    id                  BIGINT AUTO_INCREMENT PRIMARY KEY,
    produto_id          INT,           -- se vier NULL, o trigger copia do lote
    lote_id             INT NOT NULL,
    tipo                ENUM(
                          'ENTRADA',              -- recebimento de fornecedor
                          'DEVOLUCAO_CLIENTE',    -- cliente devolveu
                          'AJUSTE_POSITIVO',      -- inventário achou a mais
                          'SAIDA_VENDA',          -- venda
                          'PERDA_VENCIMENTO',     -- venceu
                          'PERDA_AVARIA',         -- quebrou / estragou
                          'PERDA_FURTO',          -- furto identificado
                          'CONSUMO_INTERNO',      -- uso da própria loja
                          'DEVOLUCAO_FORNECEDOR', -- voltou para o fornecedor
                          'AJUSTE_NEGATIVO'       -- inventário achou a menos
                        ) NOT NULL,
    quantidade          DECIMAL(12,3) NOT NULL,   -- sempre positiva; o tipo define o sinal
    data_hora           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    usuario_id          INT,
    nota_item_id        INT,
    venda_item_id       INT,
    inventario_item_id  INT,
    observacao          VARCHAR(255),
    CONSTRAINT fk_mov_produto FOREIGN KEY (produto_id) REFERENCES produto(id),
    CONSTRAINT fk_mov_lote    FOREIGN KEY (lote_id) REFERENCES lote(id),
    CONSTRAINT fk_mov_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id),
    CONSTRAINT fk_mov_nota    FOREIGN KEY (nota_item_id) REFERENCES nota_entrada_item(id),
    CONSTRAINT fk_mov_venda   FOREIGN KEY (venda_item_id) REFERENCES venda_item(id),
    CONSTRAINT fk_mov_inv     FOREIGN KEY (inventario_item_id) REFERENCES inventario_item(id),
    CONSTRAINT ck_mov_qtd CHECK (quantidade > 0)
);
CREATE INDEX ix_mov_produto_data ON movimentacao (produto_id, data_hora);
CREATE INDEX ix_mov_tipo_data    ON movimentacao (tipo, data_hora);

-- ---------------------------------------------------------------------
-- IA: alertas gerados (por regra ou por modelo) e previsões de demanda
-- ---------------------------------------------------------------------
CREATE TABLE alerta (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    tipo        ENUM('VALIDADE_PROXIMA','VENCIDO','ESTOQUE_BAIXO','DIVERGENCIA',
                     'ANOMALIA','SUGESTAO_COMPRA') NOT NULL,
    prioridade  ENUM('BAIXA','MEDIA','ALTA') NOT NULL DEFAULT 'MEDIA',
    origem      ENUM('REGRA','IA') NOT NULL DEFAULT 'REGRA',
    produto_id  INT,
    lote_id     INT,
    mensagem    VARCHAR(255) NOT NULL,
    resolvido   BOOLEAN NOT NULL DEFAULT FALSE,
    criado_em   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_alerta_produto FOREIGN KEY (produto_id) REFERENCES produto(id),
    CONSTRAINT fk_alerta_lote    FOREIGN KEY (lote_id) REFERENCES lote(id)
);
CREATE INDEX ix_alerta_aberto ON alerta (resolvido, prioridade);

CREATE TABLE previsao_demanda (
    id                   INT AUTO_INCREMENT PRIMARY KEY,
    produto_id           INT NOT NULL,
    data_referencia      DATE NOT NULL,           -- dia previsto
    quantidade_prevista  DECIMAL(12,3) NOT NULL,
    modelo               VARCHAR(50) NOT NULL,    -- ex.: 'media_movel_7d', 'prophet'
    criado_em            DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_prev_produto FOREIGN KEY (produto_id) REFERENCES produto(id),
    CONSTRAINT uq_prev UNIQUE (produto_id, data_referencia, modelo)
);


-- ---------------------------------------------------------------------
-- LOG DO AGENTE: cada execução e cada tool call, com custo e latência.
-- Usado na defesa do Demo Day ("explicar uma execução real pelo log").
-- ---------------------------------------------------------------------
CREATE TABLE agente_execucao (
    id              BIGINT AUTO_INCREMENT PRIMARY KEY,
    usuario_id      INT,
    pergunta        TEXT NOT NULL,
    provedor        VARCHAR(30) NOT NULL,
    modelo          VARCHAR(80) NOT NULL,
    status          ENUM('EM_ANDAMENTO','CONCLUIDA','RECUSADA','LIMITE_ITERACOES',
                         'AGUARDANDO_CONFIRMACAO','ERRO') NOT NULL DEFAULT 'EM_ANDAMENTO',
    iteracoes       INT NOT NULL DEFAULT 0,
    tokens_entrada  INT NOT NULL DEFAULT 0,
    tokens_saida    INT NOT NULL DEFAULT 0,
    custo_usd       DECIMAL(10,6) NOT NULL DEFAULT 0,
    latencia_ms     INT,
    resposta        TEXT,
    criado_em       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_exec_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id)
);

CREATE TABLE agente_tool_call (
    id            BIGINT AUTO_INCREMENT PRIMARY KEY,
    execucao_id   BIGINT NOT NULL,
    iteracao      INT NOT NULL,
    tool          VARCHAR(60) NOT NULL,
    argumentos    JSON,
    resultado     JSON,
    sucesso       BOOLEAN NOT NULL,
    erro          VARCHAR(500),
    latencia_ms   INT,
    criado_em     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_tc_execucao FOREIGN KEY (execucao_id) REFERENCES agente_execucao(id) ON DELETE CASCADE
);
CREATE INDEX ix_tc_execucao ON agente_tool_call (execucao_id, iteracao);


-- =====================================================================
-- TRIGGERS
-- =====================================================================
DELIMITER $$

-- Antes de gravar uma movimentação: valida o lote e impede estoque negativo
CREATE TRIGGER trg_mov_valida BEFORE INSERT ON movimentacao
FOR EACH ROW
BEGIN
    DECLARE v_saldo   DECIMAL(12,3);
    DECLARE v_produto INT;
    DECLARE v_msg     VARCHAR(255);

    SELECT quantidade_atual, produto_id INTO v_saldo, v_produto
      FROM lote WHERE id = NEW.lote_id;

    IF v_produto IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lote inexistente';
    END IF;

    IF NEW.produto_id IS NULL THEN
        SET NEW.produto_id = v_produto;
    ELSEIF NEW.produto_id <> v_produto THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'O lote informado não pertence ao produto';
    END IF;

    IF NEW.tipo NOT IN ('ENTRADA','DEVOLUCAO_CLIENTE','AJUSTE_POSITIVO')
       AND v_saldo < NEW.quantidade THEN
        SET v_msg = CONCAT('Estoque insuficiente no lote ', NEW.lote_id,
                           ': saldo ', v_saldo, ', pedido ', NEW.quantidade);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
END$$

-- Depois de gravar: atualiza o saldo do lote
CREATE TRIGGER trg_mov_atualiza_lote AFTER INSERT ON movimentacao
FOR EACH ROW
BEGIN
    UPDATE lote
       SET quantidade_atual = quantidade_atual +
           CASE WHEN NEW.tipo IN ('ENTRADA','DEVOLUCAO_CLIENTE','AJUSTE_POSITIVO')
                THEN NEW.quantidade ELSE -NEW.quantidade END
     WHERE id = NEW.lote_id;
END$$

-- Item de venda sem lote: escolhe automaticamente o lote que vence
-- primeiro e tem saldo suficiente (FEFO = First Expired, First Out)
CREATE TRIGGER trg_venda_item_fefo BEFORE INSERT ON venda_item
FOR EACH ROW
BEGIN
    DECLARE v_data DATE;
    DECLARE v_lote INT DEFAULT NULL;

    IF NEW.lote_id IS NULL THEN
        SELECT DATE(data_hora) INTO v_data FROM venda WHERE id = NEW.venda_id;

        SELECT id INTO v_lote
          FROM lote
         WHERE produto_id = NEW.produto_id
           AND quantidade_atual >= NEW.quantidade
           AND (data_validade IS NULL OR data_validade >= v_data)
         ORDER BY data_validade IS NULL, data_validade, id
         LIMIT 1;

        IF v_lote IS NULL THEN
            SIGNAL SQLSTATE '45000'
               SET MESSAGE_TEXT = 'Nenhum lote válido com saldo suficiente para este item';
        END IF;
        SET NEW.lote_id = v_lote;
    END IF;
END$$

-- Depois do item de venda: gera a movimentação de saída e soma o total
CREATE TRIGGER trg_venda_item_baixa AFTER INSERT ON venda_item
FOR EACH ROW
BEGIN
    INSERT INTO movimentacao (produto_id, lote_id, tipo, quantidade, data_hora,
                              usuario_id, venda_item_id)
    SELECT NEW.produto_id, NEW.lote_id, 'SAIDA_VENDA', NEW.quantidade,
           v.data_hora, v.usuario_id, NEW.id
      FROM venda v WHERE v.id = NEW.venda_id;

    UPDATE venda
       SET valor_total = valor_total + ROUND(NEW.quantidade * NEW.preco_unitario, 2)
     WHERE id = NEW.venda_id;
END$$


-- =====================================================================
-- PROCEDURES
-- =====================================================================

-- Conferência de um item da nota no recebimento.
-- Cria (ou reaproveita) o lote, registra o que chegou de verdade,
-- gera a ENTRADA e atualiza o status da nota.
CREATE PROCEDURE sp_receber_item_nota(
    IN p_item_id      INT,
    IN p_qtd_recebida DECIMAL(12,3),
    IN p_codigo_lote  VARCHAR(40),
    IN p_validade     DATE,
    IN p_usuario_id   INT
)
BEGIN
    DECLARE v_produto  INT;
    DECLARE v_nota     INT;
    DECLARE v_custo    DECIMAL(10,2);
    DECLARE v_lote     INT DEFAULT NULL;
    DECLARE v_data     DATETIME;
    DECLARE v_pend     INT;
    DECLARE v_diverg   INT;

    SELECT i.produto_id, i.nota_id, i.custo_unitario, COALESCE(n.data_recebimento, NOW())
      INTO v_produto, v_nota, v_custo, v_data
      FROM nota_entrada_item i JOIN nota_entrada n ON n.id = i.nota_id
     WHERE i.id = p_item_id;

    SELECT id INTO v_lote FROM lote
     WHERE produto_id = v_produto AND codigo_lote = p_codigo_lote;

    IF v_lote IS NULL THEN
        INSERT INTO lote (produto_id, codigo_lote, data_validade, custo_unitario)
        VALUES (v_produto, p_codigo_lote, p_validade, v_custo);
        SET v_lote = LAST_INSERT_ID();
    END IF;

    UPDATE nota_entrada_item
       SET quantidade_recebida = p_qtd_recebida, lote_id = v_lote
     WHERE id = p_item_id;

    IF p_qtd_recebida > 0 THEN
        INSERT INTO movimentacao (lote_id, tipo, quantidade, data_hora, usuario_id, nota_item_id)
        VALUES (v_lote, 'ENTRADA', p_qtd_recebida, v_data, p_usuario_id, p_item_id);
    END IF;

    -- status da nota
    SELECT SUM(quantidade_recebida IS NULL), SUM(COALESCE(divergencia,0) <> 0)
      INTO v_pend, v_diverg
      FROM nota_entrada_item WHERE nota_id = v_nota;

    UPDATE nota_entrada
       SET status = CASE WHEN v_pend > 0  THEN 'PENDENTE'
                         WHEN v_diverg > 0 THEN 'COM_DIVERGENCIA'
                         ELSE 'CONFERIDA' END,
           data_recebimento = COALESCE(data_recebimento, NOW()),
           usuario_id = COALESCE(usuario_id, p_usuario_id)
     WHERE id = v_nota;
END$$

-- Abre um inventário cíclico com os N lotes de maior risco de divergência.
-- Critério simples (pode ser trocado por um modelo de IA depois):
-- perecível, muita movimentação nos últimos 30 dias e muitas perdas.
CREATE PROCEDURE sp_abrir_inventario_ciclico(IN p_usuario_id INT, IN p_qtd_lotes INT)
BEGIN
    DECLARE v_inv INT;

    INSERT INTO inventario (tipo, usuario_id) VALUES ('CICLICO', p_usuario_id);
    SET v_inv = LAST_INSERT_ID();

    INSERT INTO inventario_item (inventario_id, produto_id, lote_id, quantidade_sistema)
    SELECT v_inv, l.produto_id, l.id, l.quantidade_atual
      FROM lote l
      JOIN produto p ON p.id = l.produto_id
      LEFT JOIN (
            SELECT lote_id,
                   COUNT(*) AS movs,
                   SUM(tipo LIKE 'PERDA%' OR tipo = 'AJUSTE_NEGATIVO') AS perdas
              FROM movimentacao
             WHERE data_hora >= NOW() - INTERVAL 30 DAY
             GROUP BY lote_id
      ) m ON m.lote_id = l.id
     WHERE l.quantidade_atual > 0
     ORDER BY (p.perecivel * 5 + COALESCE(m.movs,0) * 0.1 + COALESCE(m.perdas,0) * 3) DESC
     LIMIT p_qtd_lotes;

    SELECT v_inv AS inventario_id;
END$$

-- Finaliza o inventário: cada diferença vira um AJUSTE na movimentação,
-- deixando o sistema igual ao físico (e com histórico do porquê).
CREATE PROCEDURE sp_finalizar_inventario(IN p_inventario_id INT, IN p_usuario_id INT)
BEGIN
    DECLARE v_fim     BOOLEAN DEFAULT FALSE;
    DECLARE v_item    INT;
    DECLARE v_lote    INT;
    DECLARE v_dif     DECIMAL(12,3);
    DECLARE cur CURSOR FOR
        SELECT id, lote_id, diferenca FROM inventario_item
         WHERE inventario_id = p_inventario_id
           AND quantidade_contada IS NOT NULL AND diferenca <> 0;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fim = TRUE;

    OPEN cur;
    laco: LOOP
        FETCH cur INTO v_item, v_lote, v_dif;
        IF v_fim THEN LEAVE laco; END IF;

        INSERT INTO movimentacao (lote_id, tipo, quantidade, usuario_id,
                                  inventario_item_id, observacao)
        VALUES (v_lote,
                IF(v_dif > 0, 'AJUSTE_POSITIVO', 'AJUSTE_NEGATIVO'),
                ABS(v_dif), p_usuario_id, v_item,
                CONCAT('Ajuste do inventário #', p_inventario_id));
    END LOOP;
    CLOSE cur;

    UPDATE inventario SET status = 'FINALIZADO', data_fim = NOW()
     WHERE id = p_inventario_id;
END$$

-- Gera alertas por regra (validade, vencidos, estoque baixo).
-- Pode rodar todo dia (EVENT do MySQL ou um agendador no backend).
-- Não duplica alertas que ainda estão em aberto.
CREATE PROCEDURE sp_gerar_alertas()
BEGIN
    -- Lotes vencidos ainda com saldo
    INSERT INTO alerta (tipo, prioridade, produto_id, lote_id, mensagem)
    SELECT 'VENCIDO', 'ALTA', l.produto_id, l.id,
           CONCAT(p.nome, ' - lote ', l.codigo_lote, ' venceu em ',
                  DATE_FORMAT(l.data_validade, '%d/%m/%Y'), ' (',
                  CAST(l.quantidade_atual AS DOUBLE), ' ', p.unidade, ' em estoque)')
      FROM lote l JOIN produto p ON p.id = l.produto_id
     WHERE l.quantidade_atual > 0 AND l.data_validade < CURDATE()
       AND NOT EXISTS (SELECT 1 FROM alerta a WHERE a.resolvido = FALSE
                         AND a.tipo = 'VENCIDO' AND a.lote_id = l.id);

    -- Lotes perto de vencer
    INSERT INTO alerta (tipo, prioridade, produto_id, lote_id, mensagem)
    SELECT 'VALIDADE_PROXIMA',
           IF(DATEDIFF(l.data_validade, CURDATE()) <= 2, 'ALTA', 'MEDIA'),
           l.produto_id, l.id,
           CONCAT(p.nome, ' - lote ', l.codigo_lote,
                  CASE DATEDIFF(l.data_validade, CURDATE())
                       WHEN 0 THEN ' vence HOJE'
                       WHEN 1 THEN ' vence amanhã'
                       ELSE CONCAT(' vence em ', DATEDIFF(l.data_validade, CURDATE()), ' dias') END,
                  ': ', CAST(l.quantidade_atual AS DOUBLE), ' ', p.unidade, '. Avalie promoção.')
      FROM lote l JOIN produto p ON p.id = l.produto_id
     WHERE l.quantidade_atual > 0
       AND l.data_validade BETWEEN CURDATE()
                               AND CURDATE() + INTERVAL p.dias_alerta_validade DAY
       AND NOT EXISTS (SELECT 1 FROM alerta a WHERE a.resolvido = FALSE
                         AND a.tipo = 'VALIDADE_PROXIMA' AND a.lote_id = l.id);

    -- Produtos abaixo do mínimo (considerando só o que não venceu)
    INSERT INTO alerta (tipo, prioridade, produto_id, mensagem)
    SELECT 'ESTOQUE_BAIXO',
           IF(e.quantidade_disponivel = 0, 'ALTA', 'MEDIA'),
           e.produto_id,
           CONCAT(e.produto, ': ', CAST(e.quantidade_disponivel AS DOUBLE), ' ', e.unidade,
                  ' disponível (mínimo ', CAST(e.estoque_minimo AS DOUBLE), ')')
      FROM vw_estoque_atual e
     WHERE e.quantidade_disponivel < e.estoque_minimo
       AND NOT EXISTS (SELECT 1 FROM alerta a WHERE a.resolvido = FALSE
                         AND a.tipo = 'ESTOQUE_BAIXO' AND a.produto_id = e.produto_id);
END$$

DELIMITER ;


-- =====================================================================
-- VIEWS (prontas para telas, dashboard e IA)
-- =====================================================================

-- Estoque atual por produto, separando o que está vencido
CREATE VIEW vw_estoque_atual AS
SELECT p.id   AS produto_id,
       p.sku,
       p.nome AS produto,
       c.nome AS categoria,
       p.unidade,
       COALESCE(SUM(l.quantidade_atual), 0) AS quantidade_total,
       COALESCE(SUM(CASE WHEN l.data_validade < CURDATE() THEN l.quantidade_atual END), 0)
           AS quantidade_vencida,
       COALESCE(SUM(CASE WHEN l.data_validade IS NULL OR l.data_validade >= CURDATE()
                         THEN l.quantidade_atual END), 0) AS quantidade_disponivel,
       p.estoque_minimo,
       p.estoque_maximo,
       ROUND(COALESCE(SUM(l.quantidade_atual * l.custo_unitario), 0), 2) AS valor_em_estoque,
       CASE
         WHEN COALESCE(SUM(CASE WHEN l.data_validade IS NULL OR l.data_validade >= CURDATE()
                                THEN l.quantidade_atual END), 0) = 0 THEN 'SEM ESTOQUE'
         WHEN COALESCE(SUM(CASE WHEN l.data_validade IS NULL OR l.data_validade >= CURDATE()
                                THEN l.quantidade_atual END), 0) < p.estoque_minimo THEN 'ABAIXO DO MÍNIMO'
         WHEN p.estoque_maximo IS NOT NULL
              AND COALESCE(SUM(l.quantidade_atual), 0) > p.estoque_maximo THEN 'ACIMA DO MÁXIMO'
         ELSE 'OK'
       END AS situacao
  FROM produto p
  JOIN categoria c ON c.id = p.categoria_id
  LEFT JOIN lote l ON l.produto_id = p.id
 WHERE p.ativo = TRUE
 GROUP BY p.id, p.sku, p.nome, c.nome, p.unidade, p.estoque_minimo, p.estoque_maximo;

-- Lotes vencidos ou dentro da janela de alerta, com valor em risco
CREATE VIEW vw_lotes_vencendo AS
SELECT l.id AS lote_id,
       p.nome AS produto,
       l.codigo_lote,
       l.data_validade,
       DATEDIFF(l.data_validade, CURDATE()) AS dias_restantes,
       l.quantidade_atual,
       p.unidade,
       ROUND(l.quantidade_atual * l.custo_unitario, 2) AS custo_em_risco,
       ROUND(l.quantidade_atual * p.preco_venda, 2)    AS venda_em_risco,
       CASE WHEN l.data_validade < CURDATE() THEN 'VENCIDO'
            WHEN DATEDIFF(l.data_validade, CURDATE()) <= 2 THEN 'URGENTE'
            ELSE 'ATENÇÃO' END AS situacao
  FROM lote l
  JOIN produto p ON p.id = l.produto_id
 WHERE l.quantidade_atual > 0
   AND l.data_validade IS NOT NULL
   AND l.data_validade <= CURDATE() + INTERVAL p.dias_alerta_validade DAY;

-- Perdas por mês e tipo (quanto dinheiro foi embora)
CREATE VIEW vw_perdas_mensais AS
SELECT DATE_FORMAT(m.data_hora, '%Y-%m') AS mes,
       m.tipo,
       c.nome AS categoria,
       COUNT(*) AS ocorrencias,
       SUM(m.quantidade) AS quantidade,
       ROUND(SUM(m.quantidade * l.custo_unitario), 2) AS valor_custo
  FROM movimentacao m
  JOIN lote l      ON l.id = m.lote_id
  JOIN produto p   ON p.id = m.produto_id
  JOIN categoria c ON c.id = p.categoria_id
 WHERE m.tipo IN ('PERDA_VENCIMENTO','PERDA_AVARIA','PERDA_FURTO',
                  'CONSUMO_INTERNO','AJUSTE_NEGATIVO')
 GROUP BY DATE_FORMAT(m.data_hora, '%Y-%m'), m.tipo, c.nome;

-- Acurácia de cada inventário (% de itens em que sistema = físico)
CREATE VIEW vw_acuracia_inventario AS
SELECT i.id AS inventario_id,
       i.tipo,
       i.status,
       DATE(i.data_inicio) AS data,
       COUNT(ii.quantidade_contada) AS itens_contados,
       SUM(ii.diferenca <> 0) AS itens_divergentes,
       ROUND(100 * SUM(ii.diferenca = 0) / NULLIF(COUNT(ii.quantidade_contada), 0), 1)
           AS acuracia_pct,
       ROUND(SUM(ii.diferenca * l.custo_unitario), 2) AS impacto_financeiro
  FROM inventario i
  JOIN inventario_item ii ON ii.inventario_id = i.id
  JOIN lote l ON l.id = ii.lote_id
 GROUP BY i.id, i.tipo, i.status, DATE(i.data_inicio);

-- Divergências no recebimento (nota x físico), por fornecedor
CREATE VIEW vw_divergencias_recebimento AS
SELECT f.nome AS fornecedor,
       n.numero AS nota,
       DATE(n.data_recebimento) AS data_recebimento,
       p.nome AS produto,
       i.quantidade_nota,
       i.quantidade_recebida,
       i.divergencia,
       ROUND(i.divergencia * i.custo_unitario, 2) AS valor_divergencia
  FROM nota_entrada_item i
  JOIN nota_entrada n ON n.id = i.nota_id
  JOIN fornecedor f   ON f.id = n.fornecedor_id
  JOIN produto p      ON p.id = i.produto_id
 WHERE i.divergencia <> 0;

-- Série de vendas diárias por produto: base para treinar a previsão de demanda
CREATE VIEW vw_vendas_diarias AS
SELECT vi.produto_id,
       p.nome AS produto,
       DATE(v.data_hora) AS dia,
       DAYOFWEEK(v.data_hora) AS dia_semana,     -- 1 = domingo ... 7 = sábado
       SUM(vi.quantidade) AS quantidade,
       ROUND(SUM(vi.quantidade * vi.preco_unitario), 2) AS faturamento
  FROM venda_item vi
  JOIN venda v   ON v.id = vi.venda_id
  JOIN produto p ON p.id = vi.produto_id
 GROUP BY vi.produto_id, p.nome, DATE(v.data_hora), DAYOFWEEK(v.data_hora);

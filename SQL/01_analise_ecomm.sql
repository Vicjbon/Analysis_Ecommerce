-- ============================================
-- Análise E-commerce Olist
-- Autor: Victor Bon
-- Banco: olist_ecommerce
-- ============================================

USE olist_ecommerce;

-- ============================================
-- 1. RECEITA
-- ============================================

-- 1.1 Qual é a receita total do e-commerce?
SELECT
    ROUND(SUM(price), 2) AS receita_total
FROM order_items;

-- 1.2 Qual é a receita mês a mês?
SELECT
    DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS mes,
    ROUND(SUM(oi.price), 2) AS receita
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY mes
ORDER BY mes;

-- 1.3 Qual é a receita por estado do cliente?
SELECT
    c.customer_state AS estado,
    ROUND(SUM(oi.price), 2) AS receita
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN customers c ON c.customer_id = o.customer_id
GROUP BY estado
ORDER BY receita DESC;



-- ============================================
-- 2. VENDEDORES
-- ============================================

-- 2.1 Quais vendedores venderam mais de 100 itens (considerando só itens com preço >= 10)?
SELECT
    seller_id AS vendedor,
    COUNT(*) AS qtd_itens,
    ROUND(SUM(price), 2) AS faturamento
FROM order_items
WHERE price >= 10                  -- filtra linhas antes de agrupar
GROUP BY seller_id
HAVING COUNT(*) > 100              -- filtra grupos depois de contar
ORDER BY faturamento DESC;

-- 2.2 Quais são os 10 vendedores que mais faturaram (só pedidos entregues)
--     e qual é o ticket médio de cada um? Mostre também estado, pedido e itens.
-- Obs.: vendedores com menos de 20 pedidos ficam de fora, para o ticket médio ser confiável.

SELECT
    oi.seller_id AS vendedor,
    s.seller_state AS estado_vendedor,
    COUNT(DISTINCT oi.order_id) AS qtd_pedidos,                          -- pedidos diferentes
    COUNT(*) AS qtd_itens,                                               -- itens vendidos
    ROUND(SUM(oi.price), 2) AS faturamento,                              -- soma dos preços
    ROUND(SUM(oi.price) / COUNT(DISTINCT oi.order_id), 2) AS ticket_medio -- faturamento por pedido
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id
JOIN olist_sellers s ON s.seller_id = oi.seller_id
WHERE o.order_status = 'delivered'                -- filtro de linha: só pedidos entregues
GROUP BY vendedor, estado_vendedor
HAVING COUNT(DISTINCT oi.order_id) >= 20          -- filtro de grupo: mínimo de 20 pedidos
ORDER BY faturamento DESC
LIMIT 10;

-- ============================================
-- 3. CLIENTES
-- ============================================

-- 3.1 Quantos clientes compraram mais de uma vez?
SELECT
    CASE
        WHEN qtd_pedidos > 1 THEN 'Recorrente'
        ELSE 'Compra única'
    END AS tipo_cliente,
    COUNT(*) AS qtd_clientes                      -- conta clientes em cada tipo
FROM (
    -- Subquery: quantos pedidos cada cliente único fez
    SELECT
        c.customer_unique_id AS cliente_unico,
        COUNT(o.order_id) AS qtd_pedidos
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
) t
GROUP BY tipo_cliente;

-- 3.2 Quantos clientes há em cada faixa de gasto?
SELECT
    CASE
        WHEN total_gasto <= 100 THEN 'Até 100'
        WHEN total_gasto <= 500 THEN '100 a 500'
        ELSE 'Acima de 500'
    END AS faixa_gasto,
    COUNT(*) AS qtd_clientes
FROM (
    -- Subquery: quanto gastou cada cliente único
    SELECT
        c.customer_unique_id AS cliente_unico,
        ROUND(SUM(oi.price), 2) AS total_gasto
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY c.customer_unique_id
) t
GROUP BY faixa_gasto
ORDER BY MIN(total_gasto);

-- 3.3 Quantos clientes fizeram 1, 2, 3 ou mais pedidos?
SELECT
    CASE
        WHEN qtd_pedidos = 1 THEN '1 pedido'
        WHEN qtd_pedidos = 2 THEN '2 pedidos'
        WHEN qtd_pedidos = 3 THEN '3 pedidos'
        WHEN qtd_pedidos <= 10 THEN '4 a 10 pedidos'
        ELSE 'Mais de 10 pedidos'
    END AS numero_pedidos,
    COUNT(*) AS qtd_clientes
FROM (
    -- Subquery: quantos pedidos cada cliente único fez
    SELECT
        c.customer_unique_id AS cliente_unico,
        COUNT(o.order_id) AS qtd_pedidos
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    GROUP BY c.customer_unique_id
) t
GROUP BY numero_pedidos
ORDER BY MIN(qtd_pedidos);

-- ============================================
-- 4. PAGAMENTOS
-- ============================================

-- 4.1 Quanto foi pago por tipo de pagamento, em cada faixa de valor do pedido?
-- Obs.: a faixa usa o total dos itens do pedido. O valor pago (payment_value)
-- pode incluir frete, então não é igual à soma dos preços.
-- Cada resumo é feito por pedido antes do JOIN, para não multiplicar linhas.

SELECT
    p.payment_type AS tipo_pagamento,
    CASE
        WHEN i.total_pedido <= 50 THEN 'Até 50'
        WHEN i.total_pedido <= 100 THEN '50 a 100'
        WHEN i.total_pedido <= 200 THEN '100 a 200'
        ELSE 'Acima de 200'
    END AS faixa_preco,
    ROUND(SUM(p.valor_pago), 2) AS total_pago
FROM (
    -- Subquery i: total dos itens por pedido
    SELECT
        order_id,
        SUM(price) AS total_pedido
    FROM order_items
    GROUP BY order_id
) i
JOIN (
    -- Subquery p: valor pago por pedido e tipo de pagamento
    SELECT
        order_id,
        payment_type,
        SUM(payment_value) AS valor_pago
    FROM order_payments
    GROUP BY order_id, payment_type
) p ON p.order_id = i.order_id
GROUP BY p.payment_type, faixa_preco
ORDER BY p.payment_type, MIN(i.total_pedido);

- ============================================
-- 5. ENTREGAS
-- ============================================

-- 5.1 Qual é o tempo médio de entrega (em dias) por estado do cliente?
-- Considera só pedidos entregues, com data de entrega preenchida.

SELECT
    c.customer_state AS estado_cliente,
    ROUND(AVG(DATEDIFF(o.order_delivered_customer_date,
                       o.order_purchase_timestamp)), 1) AS tempo_entrega_dias  -- média de dias entre compra e entrega
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered'                    -- só pedidos entregues
  AND o.order_delivered_customer_date IS NOT NULL     -- ignora pedidos sem data de entrega
GROUP BY c.customer_state                             -- uma linha por estado
ORDER BY tempo_entrega_dias DESC;                     -- estados mais lentos primeiro

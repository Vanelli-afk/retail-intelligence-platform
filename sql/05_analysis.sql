-- análise: Indicadores executivos
WITH orders AS (
    SELECT COUNT(*) AS total_orders,
        COUNT(*) FILTER (WHERE order_status = 'canceled') AS canceled_orders,
        COUNT(*) FILTER (WHERE order_status = 'delivered') AS delivered_orders
    FROM warehouse.fact_deliveries
), sales AS (
    SELECT SUM(item_price) AS gmv_brl,
        COUNT(DISTINCT order_id) AS sold_orders,
        SUM(freight_value) AS freight_brl
    FROM warehouse.fact_order_items
    WHERE order_status = 'delivered'
)
SELECT total_orders, canceled_orders, delivered_orders, sold_orders, gmv_brl,
    ROUND(gmv_brl / NULLIF(sold_orders, 0), 2) AS average_ticket_brl,
    ROUND(100.0 * canceled_orders / NULLIF(total_orders, 0), 2) AS cancellation_pct,
    ROUND(freight_brl / NULLIF(sold_orders, 0), 2) AS average_freight_brl
FROM orders CROSS JOIN sales;

-- análise: Categorias por volume de vendas
SELECT products.category_name, COUNT(*) AS units,
    COUNT(DISTINCT items.order_id) AS orders, SUM(items.item_price) AS gmv_brl
FROM warehouse.fact_order_items AS items
JOIN warehouse.dim_products AS products ON products.product_id = items.product_id
WHERE items.order_status = 'delivered'
GROUP BY products.category_name
ORDER BY units DESC, gmv_brl DESC, products.category_name
LIMIT 10;

-- análise: Categorias por GMV
SELECT products.category_name, SUM(items.item_price) AS gmv_brl
FROM warehouse.fact_order_items AS items
JOIN warehouse.dim_products AS products ON products.product_id = items.product_id
WHERE items.order_status = 'delivered'
GROUP BY products.category_name
ORDER BY gmv_brl DESC, products.category_name
LIMIT 10;

-- análise: Evolução mensal das vendas
WITH order_months AS (
    SELECT DISTINCT dates.year_month
    FROM warehouse.fact_deliveries AS orders
    JOIN warehouse.dim_date AS dates ON dates.calendar_date = orders.purchase_date
), monthly_sales AS (
    SELECT dates.year_month, COUNT(DISTINCT items.order_id) AS sold_orders,
        SUM(items.item_price) AS gmv_brl
    FROM warehouse.fact_order_items AS items
    JOIN warehouse.dim_date AS dates ON dates.calendar_date = items.purchase_date
    WHERE items.order_status = 'delivered'
    GROUP BY dates.year_month
)
SELECT order_months.year_month, COALESCE(monthly_sales.sold_orders, 0) AS sold_orders,
    COALESCE(monthly_sales.gmv_brl, 0) AS gmv_brl
FROM order_months
LEFT JOIN monthly_sales ON monthly_sales.year_month = order_months.year_month
ORDER BY order_months.year_month;

-- análise: Vendas por região de destino
SELECT customers.region, COUNT(*) AS units, SUM(items.item_price) AS gmv_brl
FROM warehouse.fact_order_items AS items
JOIN warehouse.dim_customers AS customers ON customers.customer_id = items.customer_id
WHERE items.order_status = 'delivered'
GROUP BY customers.region
ORDER BY gmv_brl DESC, customers.region;

-- análise: Indicadores logísticos
SELECT
    COUNT(*) FILTER (WHERE order_status = 'delivered') AS delivered_orders,
    COUNT(delivery_days) AS orders_with_delivery_time,
    COUNT(*) FILTER (WHERE delivery_class IN ('Atrasado', 'No prazo')) AS classified_orders,
    COUNT(*) FILTER (WHERE delivery_class = 'Atrasado') AS late_orders,
    COUNT(*) FILTER (WHERE delivery_class = 'No prazo') AS on_time_orders,
    ROUND(AVG(delivery_days), 2) AS average_delivery_days,
    ROUND(100.0 * COUNT(*) FILTER (WHERE delivery_class = 'Atrasado')
        / NULLIF(COUNT(*) FILTER (WHERE delivery_class IN ('Atrasado', 'No prazo')), 0), 2) AS late_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE delivery_class = 'No prazo')
        / NULLIF(COUNT(*) FILTER (WHERE delivery_class IN ('Atrasado', 'No prazo')), 0), 2) AS on_time_pct
FROM warehouse.fact_deliveries;

-- análise: Atrasos por estado
SELECT customers.state, COUNT(*) AS classified_orders,
    COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') AS late_orders,
    ROUND(100.0 * COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') / COUNT(*), 2) AS late_pct
FROM warehouse.fact_deliveries AS orders
JOIN warehouse.dim_customers AS customers ON customers.customer_id = orders.customer_id
WHERE orders.delivery_class IN ('No prazo', 'Atrasado')
GROUP BY customers.state
ORDER BY late_pct DESC, classified_orders DESC, customers.state;

-- análise: Atrasos por região
SELECT customers.region, COUNT(*) AS classified_orders,
    COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') AS late_orders,
    ROUND(100.0 * COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') / COUNT(*), 2) AS late_pct
FROM warehouse.fact_deliveries AS orders
JOIN warehouse.dim_customers AS customers ON customers.customer_id = orders.customer_id
WHERE orders.delivery_class IN ('No prazo', 'Atrasado')
GROUP BY customers.region
ORDER BY late_pct DESC, classified_orders DESC, customers.region;

-- análise: Associação entre atraso e nota
SELECT delivery_class, COUNT(*) AS reviewed_orders,
    COUNT(*) FILTER (WHERE review_score <= 2) AS negative_reviews,
    ROUND(100.0 * COUNT(*) FILTER (WHERE review_score <= 2) / COUNT(*), 2) AS negative_pct,
    ROUND(AVG(review_score), 2) AS average_score
FROM warehouse.fact_reviews
WHERE delivery_class IN ('No prazo', 'Atrasado')
GROUP BY delivery_class
ORDER BY negative_pct DESC;

-- análise: Vendedores por volume e desempenho
SELECT sellers.seller_id, sellers.city, sellers.state, COUNT(*) AS units,
    COUNT(DISTINCT items.order_id) AS sold_orders, SUM(items.item_price) AS gmv_brl,
    COUNT(DISTINCT items.order_id) FILTER (WHERE items.delivery_class = 'Atrasado') AS late_orders,
    COUNT(DISTINCT items.order_id) FILTER (WHERE items.delivery_class IN ('Atrasado', 'No prazo'))
        AS classified_orders,
    ROUND(100.0 * COUNT(DISTINCT items.order_id) FILTER (WHERE items.delivery_class = 'Atrasado')
        / NULLIF(COUNT(DISTINCT items.order_id)
            FILTER (WHERE items.delivery_class IN ('Atrasado', 'No prazo')), 0), 2) AS late_pct
FROM warehouse.fact_order_items AS items
JOIN warehouse.dim_sellers AS sellers ON sellers.seller_id = items.seller_id
WHERE items.order_status = 'delivered'
GROUP BY sellers.seller_id, sellers.city, sellers.state
ORDER BY units DESC, gmv_brl DESC, sellers.seller_id
LIMIT 10;

-- análise: Clientes únicos e recompra
WITH customer_orders AS (
    SELECT customer_unique_id, COUNT(*) AS delivered_orders
    FROM warehouse.fact_deliveries
    WHERE order_status = 'delivered'
    GROUP BY customer_unique_id
)
SELECT COUNT(*) AS unique_customers,
    COUNT(*) FILTER (WHERE delivered_orders >= 2) AS repeat_customers,
    ROUND(100.0 * COUNT(*) FILTER (WHERE delivered_orders >= 2) / NULLIF(COUNT(*), 0), 2)
        AS repeat_rate_pct
FROM customer_orders;

-- análise: Distribuição e média das avaliações
SELECT review_score, COUNT(*) AS reviewed_orders, ROUND(AVG(review_score), 2) AS average_score
FROM warehouse.fact_reviews
GROUP BY ROLLUP (review_score)
ORDER BY review_score NULLS LAST;

-- análise: Histórico de compras dos clientes recorrentes
WITH repeat_customers AS (
    SELECT customer_unique_id, COUNT(*) AS delivered_orders
    FROM warehouse.fact_deliveries
    WHERE order_status = 'delivered'
    GROUP BY customer_unique_id
    HAVING COUNT(*) >= 2
), customer_sales AS (
    SELECT customers.customer_unique_id, SUM(items.item_price) AS historical_gmv_brl
    FROM warehouse.fact_order_items AS items
    JOIN warehouse.dim_customers AS customers ON customers.customer_id = items.customer_id
    WHERE items.order_status = 'delivered'
    GROUP BY customers.customer_unique_id
)
SELECT repeat_customers.customer_unique_id, repeat_customers.delivered_orders,
    customer_sales.historical_gmv_brl
FROM repeat_customers
LEFT JOIN customer_sales ON customer_sales.customer_unique_id = repeat_customers.customer_unique_id
ORDER BY historical_gmv_brl DESC NULLS LAST, repeat_customers.customer_unique_id
LIMIT 10;

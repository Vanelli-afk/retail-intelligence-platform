-- Reconstrói somente as tabelas gerenciadas. Dependências externas impedem o DROP.
DROP TABLE IF EXISTS warehouse.fact_order_items, warehouse.fact_payments,
    warehouse.fact_reviews, warehouse.fact_deliveries;
DROP TABLE IF EXISTS warehouse.dim_customers, warehouse.dim_products,
    warehouse.dim_sellers, warehouse.dim_date, warehouse.dim_order_status;

CREATE TABLE warehouse.dim_customers (
    customer_id text PRIMARY KEY,
    customer_unique_id text NOT NULL,
    zip_prefix text,
    city text NOT NULL,
    state text NOT NULL,
    region text NOT NULL
);
INSERT INTO warehouse.dim_customers
SELECT customer_id, customer_unique_id, zip_prefix, city, state,
    CASE
        WHEN state IN ('AC', 'AP', 'AM', 'PA', 'RO', 'RR', 'TO') THEN 'Norte'
        WHEN state IN ('AL', 'BA', 'CE', 'MA', 'PB', 'PE', 'PI', 'RN', 'SE') THEN 'Nordeste'
        WHEN state IN ('DF', 'GO', 'MT', 'MS') THEN 'Centro-Oeste'
        WHEN state IN ('ES', 'MG', 'RJ', 'SP') THEN 'Sudeste'
        WHEN state IN ('PR', 'RS', 'SC') THEN 'Sul'
        ELSE 'Não informada'
    END
FROM staging.customers;

CREATE TABLE warehouse.dim_products (
    product_id text PRIMARY KEY,
    category_name text NOT NULL,
    category_name_en text
);
INSERT INTO warehouse.dim_products
SELECT products.product_id,
    COALESCE(products.category_name, 'Não informada'),
    translations.category_name_en
FROM staging.products AS products
LEFT JOIN staging.category_translations AS translations
    ON products.category_name = translations.category_name;

CREATE TABLE warehouse.dim_sellers (
    seller_id text PRIMARY KEY,
    zip_prefix text,
    city text NOT NULL,
    state text NOT NULL
);
INSERT INTO warehouse.dim_sellers
SELECT seller_id, zip_prefix, city, state FROM staging.sellers;

CREATE TABLE warehouse.dim_date (
    calendar_date date PRIMARY KEY,
    calendar_year integer NOT NULL,
    month_number integer NOT NULL,
    year_month text NOT NULL
);
INSERT INTO warehouse.dim_date
SELECT
    day::date,
    EXTRACT(YEAR FROM day)::integer,
    EXTRACT(MONTH FROM day)::integer,
    TO_CHAR(day, 'YYYY-MM')
FROM GENERATE_SERIES(
    (SELECT DATE_TRUNC('year', MIN(purchased_at)) FROM staging.orders),
    (SELECT DATE_TRUNC('year', MAX(purchased_at)) + INTERVAL '1 year - 1 day' FROM staging.orders),
    INTERVAL '1 day'
) AS calendar(day);

CREATE TABLE warehouse.dim_order_status (
    order_status text PRIMARY KEY,
    status_label text NOT NULL
);
INSERT INTO warehouse.dim_order_status
SELECT DISTINCT order_status,
    CASE order_status
        WHEN 'delivered' THEN 'Entregue'
        WHEN 'canceled' THEN 'Cancelado'
        WHEN 'shipped' THEN 'Despachado'
        WHEN 'unavailable' THEN 'Indisponível'
        WHEN 'invoiced' THEN 'Faturado'
        WHEN 'processing' THEN 'Em processamento'
        WHEN 'approved' THEN 'Aprovado'
        WHEN 'created' THEN 'Criado'
        ELSE 'Desconhecido'
    END
FROM staging.orders;

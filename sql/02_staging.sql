-- São tabelas físicas. A fotografia bruta continua disponível para auditoria.
DROP TABLE IF EXISTS staging.reviews, staging.payments, staging.order_items,
    staging.orders, staging.customers, staging.products, staging.sellers,
    staging.category_translations;

CREATE TABLE staging.customers AS
SELECT DISTINCT
    NULLIF(TRIM(customer_id), '') AS customer_id,
    NULLIF(TRIM(customer_unique_id), '') AS customer_unique_id,
    NULLIF(TRIM(customer_zip_code_prefix), '') AS zip_prefix,
    COALESCE(NULLIF(LOWER(TRIM(customer_city)), ''), 'Não informado') AS city,
    COALESCE(NULLIF(UPPER(TRIM(customer_state)), ''), 'NI') AS state
FROM raw.customers;
ALTER TABLE staging.customers ADD PRIMARY KEY (customer_id);
ALTER TABLE staging.customers ALTER COLUMN customer_unique_id SET NOT NULL;

CREATE TABLE staging.sellers AS
SELECT DISTINCT
    NULLIF(TRIM(seller_id), '') AS seller_id,
    NULLIF(TRIM(seller_zip_code_prefix), '') AS zip_prefix,
    COALESCE(NULLIF(LOWER(TRIM(seller_city)), ''), 'Não informado') AS city,
    COALESCE(NULLIF(UPPER(TRIM(seller_state)), ''), 'NI') AS state
FROM raw.sellers;
ALTER TABLE staging.sellers ADD PRIMARY KEY (seller_id);

CREATE TABLE staging.category_translations AS
SELECT DISTINCT
    NULLIF(LOWER(TRIM(product_category_name)), '') AS category_name,
    NULLIF(LOWER(TRIM(product_category_name_english)), '') AS category_name_en
FROM raw.category_translations;
ALTER TABLE staging.category_translations ADD PRIMARY KEY (category_name);

CREATE TABLE staging.products AS
SELECT DISTINCT
    NULLIF(TRIM(product_id), '') AS product_id,
    NULLIF(LOWER(TRIM(product_category_name)), '') AS category_name
FROM raw.products;
ALTER TABLE staging.products ADD PRIMARY KEY (product_id);

CREATE TABLE staging.orders AS
WITH typed_orders AS (
    SELECT DISTINCT
        NULLIF(TRIM(order_id), '') AS order_id,
        NULLIF(TRIM(customer_id), '') AS customer_id,
        COALESCE(NULLIF(LOWER(TRIM(order_status)), ''), 'unknown') AS order_status,
        NULLIF(TRIM(order_purchase_timestamp), '')::timestamp AS purchased_at,
        NULLIF(TRIM(order_delivered_customer_date), '')::timestamp AS source_delivered_at,
        NULLIF(TRIM(order_estimated_delivery_date), '')::date AS source_estimated_date
    FROM raw.orders
)
SELECT
    order_id, customer_id, order_status, purchased_at,
    -- Datas impossíveis perdem elegibilidade logística. O pedido permanece contado.
    CASE WHEN source_delivered_at >= purchased_at THEN source_delivered_at END AS delivered_at,
    CASE WHEN source_estimated_date >= purchased_at::date THEN source_estimated_date END AS estimated_date
FROM typed_orders;
ALTER TABLE staging.orders ADD PRIMARY KEY (order_id);
ALTER TABLE staging.orders ALTER COLUMN purchased_at SET NOT NULL;
ALTER TABLE staging.orders ALTER COLUMN customer_id SET NOT NULL;
ALTER TABLE staging.orders ADD FOREIGN KEY (customer_id) REFERENCES staging.customers;

CREATE TABLE staging.order_items AS
SELECT
    NULLIF(TRIM(order_id), '') AS order_id,
    NULLIF(TRIM(order_item_id), '')::integer AS order_item_id,
    NULLIF(TRIM(product_id), '') AS product_id,
    NULLIF(TRIM(seller_id), '') AS seller_id,
    NULLIF(TRIM(shipping_limit_date), '')::timestamp AS shipping_limit_at,
    NULLIF(TRIM(price), '')::numeric(14, 2) AS item_price,
    NULLIF(TRIM(freight_value), '')::numeric(14, 2) AS freight_value
FROM raw.order_items;
ALTER TABLE staging.order_items ADD PRIMARY KEY (order_id, order_item_id);
ALTER TABLE staging.order_items ADD FOREIGN KEY (order_id) REFERENCES staging.orders;
ALTER TABLE staging.order_items ADD FOREIGN KEY (product_id) REFERENCES staging.products;
ALTER TABLE staging.order_items ADD FOREIGN KEY (seller_id) REFERENCES staging.sellers;

CREATE TABLE staging.payments AS
SELECT
    NULLIF(TRIM(order_id), '') AS order_id,
    NULLIF(TRIM(payment_sequential), '')::integer AS payment_sequence,
    COALESCE(NULLIF(LOWER(TRIM(payment_type)), ''), 'unknown') AS payment_type,
    NULLIF(TRIM(payment_installments), '')::integer AS installments,
    NULLIF(TRIM(payment_value), '')::numeric(14, 2) AS payment_value
FROM raw.payments;
ALTER TABLE staging.payments ADD PRIMARY KEY (order_id, payment_sequence);
ALTER TABLE staging.payments ADD FOREIGN KEY (order_id) REFERENCES staging.orders;

CREATE TABLE staging.reviews AS
WITH typed_reviews AS (
    SELECT DISTINCT
        NULLIF(TRIM(order_id), '') AS order_id,
        NULLIF(TRIM(review_id), '') AS review_id,
        NULLIF(TRIM(review_score), '')::integer AS review_score,
        NULLIF(TRIM(review_creation_date), '')::date AS review_created_date,
        NULLIF(TRIM(review_answer_timestamp), '')::timestamp AS answered_at
    FROM raw.reviews
)
-- Uma nota por pedido. A resposta mais recente prevalece e o desempate é estável.
SELECT DISTINCT ON (order_id)
    order_id, review_id, review_score, review_created_date,
    CASE WHEN answered_at::date >= review_created_date THEN answered_at END AS answered_at
FROM typed_reviews
ORDER BY order_id, typed_reviews.answered_at DESC NULLS LAST, review_created_date DESC NULLS LAST,
    review_id, review_score;
ALTER TABLE staging.reviews ADD PRIMARY KEY (order_id);
ALTER TABLE staging.reviews ADD FOREIGN KEY (order_id) REFERENCES staging.orders;

-- Um registro por pedido, inclusive pedidos sem entrega ou sem itens.
CREATE TABLE warehouse.fact_deliveries (
    order_id text PRIMARY KEY,
    customer_id text NOT NULL REFERENCES warehouse.dim_customers,
    customer_unique_id text NOT NULL,
    purchase_date date NOT NULL REFERENCES warehouse.dim_date,
    order_status text NOT NULL REFERENCES warehouse.dim_order_status,
    purchased_at timestamp NOT NULL,
    delivered_at timestamp,
    estimated_date date,
    delivery_days integer CHECK (delivery_days >= 0),
    delivery_class text NOT NULL CHECK (delivery_class IN ('Atrasado', 'No prazo', 'Sem classificação'))
);
INSERT INTO warehouse.fact_deliveries
SELECT
    orders.order_id, orders.customer_id, customers.customer_unique_id,
    orders.purchased_at::date, orders.order_status, orders.purchased_at,
    orders.delivered_at, orders.estimated_date,
    CASE WHEN orders.order_status = 'delivered'
        THEN orders.delivered_at::date - orders.purchased_at::date
    END,
    CASE
        WHEN orders.order_status <> 'delivered' OR orders.delivered_at IS NULL
            OR orders.estimated_date IS NULL THEN 'Sem classificação'
        WHEN orders.delivered_at::date > orders.estimated_date THEN 'Atrasado'
        ELSE 'No prazo'
    END
FROM staging.orders AS orders
JOIN warehouse.dim_customers AS customers ON customers.customer_id = orders.customer_id;

-- Olist registra um produto por posição do pedido. Cada linha vale uma unidade.
CREATE TABLE warehouse.fact_order_items (
    order_id text NOT NULL,
    order_item_id integer NOT NULL,
    customer_id text NOT NULL REFERENCES warehouse.dim_customers,
    product_id text NOT NULL REFERENCES warehouse.dim_products,
    seller_id text NOT NULL REFERENCES warehouse.dim_sellers,
    purchase_date date NOT NULL REFERENCES warehouse.dim_date,
    order_status text NOT NULL REFERENCES warehouse.dim_order_status,
    item_price numeric(14, 2) NOT NULL CHECK (item_price >= 0),
    freight_value numeric(14, 2) NOT NULL CHECK (freight_value >= 0),
    delivery_class text NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
);
INSERT INTO warehouse.fact_order_items
SELECT
    items.order_id, items.order_item_id, orders.customer_id, items.product_id,
    items.seller_id, orders.purchase_date, orders.order_status,
    items.item_price, items.freight_value, orders.delivery_class
FROM staging.order_items AS items
JOIN warehouse.fact_deliveries AS orders ON orders.order_id = items.order_id;

-- Pagamento tem sua própria granularidade. Um pedido pode ter vários meios.
CREATE TABLE warehouse.fact_payments (
    order_id text NOT NULL,
    payment_sequence integer NOT NULL,
    customer_id text NOT NULL REFERENCES warehouse.dim_customers,
    purchase_date date NOT NULL REFERENCES warehouse.dim_date,
    order_status text NOT NULL REFERENCES warehouse.dim_order_status,
    payment_type text NOT NULL,
    installments integer CHECK (installments >= 0),
    payment_value numeric(14, 2) NOT NULL CHECK (payment_value >= 0),
    PRIMARY KEY (order_id, payment_sequence)
);
INSERT INTO warehouse.fact_payments
SELECT
    payments.order_id, payments.payment_sequence, orders.customer_id,
    orders.purchase_date, orders.order_status, payments.payment_type,
    payments.installments, payments.payment_value
FROM staging.payments AS payments
JOIN warehouse.fact_deliveries AS orders ON orders.order_id = payments.order_id;

-- A classe de entrega é um atributo copiado do pedido para cruzar notas sem join no BI.
CREATE TABLE warehouse.fact_reviews (
    order_id text PRIMARY KEY,
    review_id text NOT NULL,
    customer_id text NOT NULL REFERENCES warehouse.dim_customers,
    purchase_date date NOT NULL REFERENCES warehouse.dim_date,
    order_status text NOT NULL REFERENCES warehouse.dim_order_status,
    review_score integer NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_created_date date,
    answered_at timestamp,
    delivery_class text NOT NULL
);
INSERT INTO warehouse.fact_reviews
SELECT
    reviews.order_id, reviews.review_id, orders.customer_id, orders.purchase_date,
    orders.order_status, reviews.review_score, reviews.review_created_date,
    reviews.answered_at, orders.delivery_class
FROM staging.reviews AS reviews
JOIN warehouse.fact_deliveries AS orders ON orders.order_id = reviews.order_id;

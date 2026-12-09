# Dicionário de dados

Os CSVs e seus nomes de tabela estão em [data/README.md](../data/README.md). `raw` conserva todos os cabeçalhos, linhas e valores como texto. Campos vazios viram `NULL`.

## Staging

| Tabela | Campos tratados | Regra de tratamento |
| --- | --- | --- |
| `customers` | `customer_id`, `customer_unique_id`, `zip_prefix`, `city`, `state` | Espaços laterais removidos. Cidade em minúsculas e UF em maiúsculas. Cidade ausente vira “Não informado” e UF ausente vira “NI”. |
| `sellers` | `seller_id`, `zip_prefix`, `city`, `state` | Mesma padronização de localidades. CEP em texto. |
| `products` | `product_id`, `category_name` | Nome de categoria em minúsculas. Categoria vazia vira `NULL`. Peso e dimensões ficam no raw. |
| `category_translations` | `category_name`, `category_name_en` | Chave portuguesa em minúsculas. Tradução ausente é opcional. |
| `orders` | `order_id`, `customer_id`, `order_status`, `purchased_at`, `delivered_at`, `estimated_date` | Compra e entrega em `timestamp`. Promessa em `date`. Compra obrigatória. Entrega anterior à compra e promessa anterior ao dia da compra viram `NULL`. Datas de aprovação e transportadora ficam em raw. |
| `order_items` | `order_id`, `order_item_id`, `product_id`, `seller_id`, `shipping_limit_at`, `item_price`, `freight_value` | Posição inteira, limite de expedição em `timestamp` e valores em `numeric(14,2)`, BRL. |
| `payments` | `order_id`, `payment_sequence`, `payment_type`, `installments`, `payment_value` | Sequência e parcelas inteiras. Meio padronizado e valor em `numeric(14,2)`, BRL. Zero parcelas é permitido pela fonte. |
| `reviews` | `order_id`, `review_id`, `review_score`, `review_created_date`, `answered_at` | Uma linha por pedido. Prioridade para o maior horário de resposta, data de criação mais recente, ID e nota em ordem crescente como desempate. Resposta anterior ao dia de criação vira `NULL`. Textos da avaliação ficam em raw. |

Os cadastros e pedidos eliminam linhas equivalentes nos campos selecionados. Chaves duplicadas remanescentes interrompem a carga. As FKs de staging verificam cliente do pedido, pedidos em todas as transações, produto e vendedor do item. Ausências opcionais permanecem nulas.

## Warehouse

| Tabela | Campos e significado |
| --- | --- |
| `dim_customers` | Identificadores do cadastro e da pessoa, CEP, cidade, UF e `region`, grande região da UF de destino. |
| `dim_products` | `product_id`, `category_name` em português e `category_name_en` quando encontrada. Categoria vazia recebe “Não informada”. |
| `dim_sellers` | `seller_id`, prefixo do CEP, cidade e UF de origem do vendedor. |
| `dim_date` | `calendar_date`, `calendar_year`, `month_number` e `year_month` em ordem lexical YYYY-MM. Inclui todos os dias dos anos de compra observados. |
| `dim_order_status` | `order_status` é o código da fonte. `status_label` é o rótulo em português. |
| `fact_deliveries` | FK comuns, mais `order_id`, `customer_unique_id`, `purchased_at`, `delivered_at`, `estimated_date`, `delivery_days` (dias corridos) e `delivery_class`. |
| `fact_order_items` | FK comuns, mais `order_id`, `order_item_id`, `product_id`, `seller_id`, `item_price`, `freight_value` e a classe de entrega do pedido. |
| `fact_payments` | FK comuns, mais `order_id`, `payment_sequence`, `payment_type`, `installments` e `payment_value`. |
| `fact_reviews` | FK comuns, mais `order_id`, `review_id`, `review_score` de 1 a 5, `review_created_date`, `answered_at` e a classe de entrega do pedido. |

As FK comuns são `customer_id`, `purchase_date` e `order_status`. A classe é “Atrasado” quando o dia da entrega ultrapassa o dia prometido, “No prazo” quando chega antes ou no mesmo dia e “Sem classificação” quando o status ou os dados de entrega impedem a comparação. [Chaves e relacionamentos](architecture.md) · [Regras dos indicadores](kpi_catalog.md).

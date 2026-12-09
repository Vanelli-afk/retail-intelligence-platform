# Arquitetura

1. **Extração.** Pandas lê oito CSVs e mantém os campos como texto, incluindo CEPs com zero inicial.
2. **Carga.** Pandas `to_sql()` grava os dados no schema `raw`, por meio de uma conexão SQLAlchemy.
3. **Transformação.** SQL materializa no schema `staging` os campos necessários, converte números e datas e valida chaves. A carga financeira preserva cada linha e rejeita chaves repetidas. A fato de avaliações mantém uma avaliação por pedido.
4. **Data Warehouse.** O schema `warehouse` contém quatro estrelas com dimensões compartilhadas. O Power BI importa as nove tabelas desse schema. SQL também consulta essas tabelas diretamente.

## Chaves e granularidade

| Tabela | Uma linha representa | Chave primária | Chaves estrangeiras |
| --- | --- | --- | --- |
| `dim_customers` | Cadastro associado à compra | `customer_id` | — |
| `dim_products` | Produto | `product_id` | — |
| `dim_sellers` | Vendedor | `seller_id` | — |
| `dim_date` | Dia do calendário | `calendar_date` | — |
| `dim_order_status` | Situação do pedido | `order_status` | — |
| `fact_deliveries` | Pedido, ainda que sem entrega | `order_id` | `customer_id`, `purchase_date`, `order_status` |
| `fact_order_items` | Posição de item em um pedido | `order_id, order_item_id` | As três comuns mais `product_id` e `seller_id` |
| `fact_payments` | Registro de pagamento no pedido | `order_id, payment_sequence` | `customer_id`, `purchase_date`, `order_status` |
| `fact_reviews` | Pedido com avaliação selecionada | `order_id` | `customer_id`, `purchase_date`, `order_status` |

`purchase_date` aponta para `dim_date.calendar_date`. As outras FKs têm os nomes das PKs das suas dimensões. `customer_unique_id` identifica a pessoa ao longo de várias compras e pode aparecer em vários registros da dimensão. Ele também fica em `fact_deliveries` para a contagem de clientes sob filtros no Power BI.

`order_id` fica disponível nas quatro fatos para auditoria. Em `staging`, itens, pagamentos e avaliações têm FK de pedido. Na construção do warehouse, cada uma dessas fatos busca os atributos em uma única linha de entrega por pedido. O modelo do Power BI usa apenas relações de dimensões para fatos. O diagrama está no [README](../README.md).

## Consistência da carga

O pipeline lê os arquivos antes de abrir a transação. Dentro dela, um bloqueio transacional do PostgreSQL serializa cargas concorrentes do projeto, e os scripts substituem a fotografia completa. Qualquer erro desfaz as mudanças da execução. Recarregar o mesmo conjunto mantém as mesmas chaves e os mesmos valores.

O projeto gerencia as tabelas dos três schemas em um banco dedicado. Objetos externos que dependam delas podem impedir a substituição. Para consumo, use uma conexão de importação do Power BI e atualize o relatório após a carga.

## Valores financeiros em grãos diferentes

Some `item_price` e `freight_value` na fato de itens. Some `payment_value` na fato de pagamentos. Para uma comparação por pedido, calcule um subtotal de cada fato por `order_id` em duas consultas e junte os subtotais. Juntar as linhas primeiro multiplicaria os montantes. Pagamentos são valores registrados na fonte, com diferenças possíveis frente ao valor das mercadorias e do frete.

# `sql/04_facts.sql` — linha a linha

## Contexto antes do código

### Esta é a etapa **T**, parte 3: modelagem dimensional, as **fatos** (camada Gold)

**Quando roda:** `main.py` linha 29, o último passo da transação.
**O que entra:** `staging.*` e as dimensões recém-criadas.
**O que sai:** 4 tabelas `warehouse.fact_*`.
**Por que não há `DROP` aqui?** As fatos já foram apagadas no início de `03_dimensions.sql` (linhas 2–3), porque precisavam sair antes das dimensões.

### O conceito mais importante do projeto: **grão** (granularidade)

**Grão = o que UMA linha da tabela representa.** É a primeira decisão ao desenhar uma fato, e define tudo o que pode ser somado com segurança.

| Fato | 1 linha = | Linhas | Medidas que mora aqui |
|---|---|---|---|
| `fact_deliveries` | 1 **pedido** | 99.441 | total de pedidos, cancelamento, prazo, atraso |
| `fact_order_items` | 1 **item** do pedido | 112.650 | GMV (preço), frete, unidades |
| `fact_payments` | 1 **pagamento** do pedido | 103.886 | valor pago, parcelas, meio |
| `fact_reviews` | 1 **avaliação** (a escolhida do pedido) | 98.673 | nota, % negativas |

### Por que 4 fatos, e não uma "tabelona"?

Imagine o **pedido X** com **2 itens** (R$ 100 e R$ 50) e **3 pagamentos** (R$ 50 cada):

```
Tabelona (join de itens × pagamentos por order_id):
 order_id | item_price | payment_value
 X        | 100        | 50
 X        | 100        | 50
 X        | 100        | 50
 X        |  50        | 50
 X        |  50        | 50
 X        |  50        | 50

SUM(item_price)    = 450   ← errado! o certo é 150
SUM(payment_value) = 300   ← errado! o certo é 150
```
Esse erro clássico se chama **fan-out** (ou "explosão do join"). Juntar duas tabelas de grãos diferentes **multiplica** as linhas. Com uma fato por grão, cada valor é somado **na sua própria tabela**, e o problema não existe.

### Duas técnicas de modelagem usadas aqui
- **Dimensão degenerada:** `order_id` fica nas fatos **sem** uma `dim_orders`. Serve para auditoria e para contar pedidos distintos, mas não tem atributos descritivos próprios (os atributos do pedido estão em `fact_deliveries`).
- **Atributo copiado** (desnormalização): `delivery_class` é calculada **uma vez** em `fact_deliveries` e **copiada** para itens e avaliações. Assim "atraso × nota" e "atraso por vendedor" saem **sem join entre fatos**.

### Ordem de criação
`fact_deliveries` vem **primeiro**, porque as outras 3 fatos fazem join com ela para herdar cliente, data, status e classe de entrega. Calcular uma vez e reaproveitar garante que **todas as fatos concordem** sobre o mesmo pedido.

---

## Linha a linha

### Linha 1 — `-- Um registro por pedido, inclusive pedidos sem entrega ou sem itens.`
Comentário que **declara o grão** de `fact_deliveries`. O "inclusive" importa: pedidos cancelados ou sem itens **também** estão aqui. Por isso o "Total de pedidos" sai desta fato, e não da de itens.

### Linha 2 — `CREATE TABLE warehouse.fact_deliveries (`
Declara a fato de pedidos/entregas.

### Linha 3 — `order_id text PRIMARY KEY,`
Um pedido = uma linha. A PK **garante o grão**: se algo duplicasse pedidos, o `INSERT` falharia.

### Linha 4 — `customer_id text NOT NULL REFERENCES warehouse.dim_customers,`
**Chave estrangeira para a dimensão de clientes**, declarada na própria coluna (forma curta). `REFERENCES tabela` sem coluna aponta para a PK dela. **NOT NULL**: todo pedido tem cliente. É uma das "pontas da estrela".

### Linha 5 — `customer_unique_id text NOT NULL,`
O identificador da **pessoa**, **copiado** da dimensão para a fato. **Por quê**, se já dá para chegar nele via `customer_id`? Para o Power BI contar **pessoas distintas** (`DISTINCTCOUNT(fact_deliveries[customer_unique_id])`) diretamente na fato, respeitando os filtros, sem precisar "subir" até a dimensão. É uma desnormalização pensada para a ferramenta de BI.

### Linha 6 — `purchase_date date NOT NULL REFERENCES warehouse.dim_date,`
**FK para o calendário.** Tipo `date` (só o dia), porque `dim_date.calendar_date` é por dia. Note: o nome na fato (`purchase_date`) é diferente do nome na dimensão (`calendar_date`). Isso é permitido porque a FK liga **valores**, não nomes.

### Linha 7 — `order_status text NOT NULL REFERENCES warehouse.dim_order_status,`
FK para a dimensão de status.

### Linha 8 — `purchased_at timestamp NOT NULL,`
Data e **hora** exatas da compra. Fica **junto** com `purchase_date`: um para ligar ao calendário, outro para análises de horário.

### Linha 9 — `delivered_at timestamp,`
Quando o cliente recebeu. **Pode ser NULL** (pedido não entregue, ou data anulada na staging por ser impossível).

### Linha 10 — `estimated_date date,`
Data prometida. Pode ser NULL.

### Linha 11 — `delivery_days integer CHECK (delivery_days >= 0),`
Dias corridos entre compra e entrega.
- **`CHECK (condição)`** é uma restrição que o banco verifica em cada linha. Se a condição for falsa, o `INSERT` falha.
- Aqui garante que **nunca haja prazo negativo**. A staging já anulou entregas antes da compra; o `CHECK` é uma **segunda camada de defesa** caso alguém altere a staging no futuro.
- Detalhe: `CHECK` com NULL **passa** (NULL não é "falso"). Pedidos não entregues ficam com `delivery_days` NULL sem problema.

### Linha 12 — `delivery_class text NOT NULL CHECK (delivery_class IN ('Atrasado', 'No prazo', 'Sem classificação'))`
A **classificação de prazo** do pedido. O `CHECK ... IN (...)` funciona como uma **lista fechada de valores permitidos** (um "enum"). Um erro de digitação como `'No Prazo'` seria barrado. Isso protege as medidas DAX, que filtram por esses textos exatos.

### Linha 13 — `);`
Fecha a declaração.

### Linha 14 — `INSERT INTO warehouse.fact_deliveries`
Insere, por posição, na ordem das colunas declaradas (linhas 3–12).

### Linha 15 — `SELECT`
Os valores vêm do join das linhas 28–29.

### Linha 16 — `orders.order_id, orders.customer_id, customers.customer_unique_id,`
Posições 1, 2 e 3: `order_id`, `customer_id` (do pedido) e `customer_unique_id` (**da dimensão de clientes**, por isso o prefixo `customers.`).

### Linha 17 — `orders.purchased_at::date, orders.order_status, orders.purchased_at,`
Posições 4, 5 e 6:
- `orders.purchased_at::date`: o timestamp convertido em **dia**, que vai para `purchase_date` (FK para `dim_date`).
- `order_status`.
- `purchased_at`: o timestamp completo.

### Linha 18 — `orders.delivered_at, orders.estimated_date,`
Posições 7 e 8: datas de entrega e promessa (já validadas na staging).

### Linha 19 — `CASE WHEN orders.order_status = 'delivered'`
Começa o cálculo da posição 9 (`delivery_days`). Só faz sentido falar em "dias até a entrega" para pedidos **entregues**.

### Linha 20 — `THEN orders.delivered_at::date - orders.purchased_at::date`
No PostgreSQL, **`date - date` devolve um inteiro**: o número de **dias corridos** entre as duas datas. Ambos são convertidos para `::date` antes, para contar **dias de calendário** e não horas (uma compra às 23h entregue às 8h do dia seguinte conta 1 dia).

Se o pedido é `delivered` mas `delivered_at` é NULL (8 casos na base), a subtração dá NULL, e o pedido fica sem prazo.

### Linha 21 — `END,`
Fecha o `CASE`. Sem `ELSE`, então pedidos não entregues recebem NULL.

### Linha 22 — `CASE`
Começa o cálculo da posição 10 (`delivery_class`), **a regra de atraso do projeto inteiro**. Os `WHEN` são avaliados **na ordem**; o primeiro verdadeiro vence.

### Linha 23 — `WHEN orders.order_status <> 'delivered' OR orders.delivered_at IS NULL`
**Primeiro, exclui o que não dá para classificar.** `<>` significa "diferente de". **`IS NULL`** é o jeito correto de testar nulo. (`= NULL` **não funciona** em SQL: qualquer comparação com NULL dá NULL, nunca verdadeiro.) Continua na linha 24.

### Linha 24 — `OR orders.estimated_date IS NULL THEN 'Sem classificação'`
...ou se não há data prometida. Em qualquer desses casos, não dá para comparar entrega com promessa, e o pedido recebe `'Sem classificação'`.

### Linha 25 — `WHEN orders.delivered_at::date > orders.estimated_date THEN 'Atrasado'`
Chegando aqui, o pedido é entregue e tem as duas datas. Se o **dia** da entrega é **depois** do dia prometido, é **atrasado**.

### Linha 26 — `ELSE 'No prazo'`
Caso contrário (entregou **antes ou no mesmo dia** da promessa), está no prazo. A comparação é por dia (`::date`): **entregar no dia prometido conta como pontual**.

### Linha 27 — `END`
Fecha o `CASE`.

**Por que calcular a classe aqui, e não no Power BI?** **Fonte única da verdade.** O SQL de análise, as medidas DAX e os testes usam **a mesma coluna**. Se cada ferramenta reimplementasse a regra, uma delas eventualmente divergiria (por exemplo, comparando com hora em vez de dia).

### Linha 28 — `FROM staging.orders AS orders`
Tabela principal: os pedidos limpos, com o alias `orders`.

### Linha 29 — `JOIN warehouse.dim_customers AS customers ON customers.customer_id = orders.customer_id;`
**`JOIN`** sozinho é **`INNER JOIN`**: só ficam linhas que casam dos dois lados. Serve para buscar o `customer_unique_id`.

**Um INNER JOIN não poderia perder pedidos?** Poderia, se houvesse pedido sem cliente. Mas a **FK da staging** (`02_staging.sql` linha 60) já garantiu que todo pedido tem cliente existente. Então nenhuma linha se perde, e o teste `test_source_row_coverage` confirma: `fact_deliveries` tem exatamente o mesmo número de linhas que `raw.orders`.

### Linha 30 — *(em branco)*

---

### `fact_order_items` (linhas 31–51): a fato de vendas

### Linha 31 — `-- Olist registra um produto por posição do pedido. Cada linha vale uma unidade.`
**Declara o grão** e uma consequência de negócio: como cada linha é uma unidade, "unidades vendidas" = `COUNT(*)` de linhas. Não existe coluna de quantidade.

### Linha 32 — `CREATE TABLE warehouse.fact_order_items (`
Declara a fato de itens.

### Linha 33 — `order_id text NOT NULL,`
Pedido (dimensão degenerada). Faz parte da PK composta.

### Linha 34 — `order_item_id integer NOT NULL,`
Posição do item no pedido. Também parte da PK.

### Linha 35 — `customer_id text NOT NULL REFERENCES warehouse.dim_customers,`
FK para clientes. É **herdada do pedido** (no `SELECT`, vem de `orders.customer_id`). O item em si não tem cliente na fonte; quem tem é o pedido.

### Linha 36 — `product_id text NOT NULL REFERENCES warehouse.dim_products,`
FK para produtos. **Só esta fato** tem produto, porque produto é atributo do item.

### Linha 37 — `seller_id text NOT NULL REFERENCES warehouse.dim_sellers,`
FK para vendedores. Também só existe no grão de item: um pedido pode ter itens de vendedores diferentes.

### Linha 38 — `purchase_date date NOT NULL REFERENCES warehouse.dim_date,`
FK para o calendário, herdada do pedido.

### Linha 39 — `order_status text NOT NULL REFERENCES warehouse.dim_order_status,`
FK para status, herdada do pedido. É ela que permite o GMV filtrar "só entregues".

### Linha 40 — `item_price numeric(14, 2) NOT NULL CHECK (item_price >= 0),`
Preço: decimal exato, obrigatório, **nunca negativo**.

### Linha 41 — `freight_value numeric(14, 2) NOT NULL CHECK (freight_value >= 0),`
Frete do item: mesmas regras.

### Linha 42 — `delivery_class text NOT NULL,`
**Atributo copiado** do pedido. Permite calcular "% de pedidos atrasados por vendedor" filtrando a própria fato de itens, sem juntar com `fact_deliveries`.

### Linha 43 — `PRIMARY KEY (order_id, order_item_id)`
**PK composta**, declarada no fim (forma de restrição de tabela, necessária quando a chave tem mais de uma coluna). Garante o grão: um item por posição por pedido.

### Linha 44 — `);`
Fecha.

### Linha 45 — `INSERT INTO warehouse.fact_order_items`
Insere por posição.

### Linha 46 — `SELECT`
Valores das linhas 47–49.

### Linha 47 — `items.order_id, items.order_item_id, orders.customer_id, items.product_id,`
Posições 1 a 4. Repare no prefixo: `items.` vem da staging de itens e `orders.` vem de `fact_deliveries` (alias definido na linha 51).

### Linha 48 — `items.seller_id, orders.purchase_date, orders.order_status,`
Posições 5 a 7. Data e status **do pedido**, herdados.

### Linha 49 — `items.item_price, items.freight_value, orders.delivery_class`
Posições 8 a 10. Valores do item e a classe de entrega **do pedido**.

### Linha 50 — `FROM staging.order_items AS items`
Tabela principal: os itens limpos.

### Linha 51 — `JOIN warehouse.fact_deliveries AS orders ON orders.order_id = items.order_id;`
**Junta com a fato de pedidos, e não com `staging.orders`.** **Por quê?** Porque `fact_deliveries` já tem `purchase_date` e `delivery_class` **calculados**. Reaproveitar garante que item e pedido **tenham exatamente a mesma classe**. Se a regra fosse recalculada aqui, uma mudança futura em um lugar e não no outro geraria divergência.

**Isso não causa fan-out?** Não: cada item casa com **exatamente um** pedido (`order_id` é PK em `fact_deliveries`). Juntar "muitos" com "um" não multiplica linhas. O fan-out só acontece em "muitos com muitos".

**INNER JOIN perde itens?** Não: a FK `order_items → orders` da staging garantiu que todo item tem pedido.

### Linha 52 — *(em branco)*

---

### `fact_payments` (linhas 53–71): a fato de pagamentos

### Linha 53 — `-- Pagamento tem sua própria granularidade. Um pedido pode ter vários meios.`
**Declara o grão** e justifica a existência de uma fato separada: um pedido pode ter vários pagamentos (cartão + voucher, por exemplo).

### Linha 54 — `CREATE TABLE warehouse.fact_payments (`
Declara a fato de pagamentos.

### Linha 55 — `order_id text NOT NULL,`
Pedido pago (dimensão degenerada, parte da PK).

### Linha 56 — `payment_sequence integer NOT NULL,`
Número do pagamento no pedido (parte da PK).

### Linha 57 — `customer_id text NOT NULL REFERENCES warehouse.dim_customers,`
FK para cliente, herdada do pedido.

### Linha 58 — `purchase_date date NOT NULL REFERENCES warehouse.dim_date,`
FK para o calendário, herdada do pedido.

### Linha 59 — `order_status text NOT NULL REFERENCES warehouse.dim_order_status,`
FK para status, herdada do pedido.

### Linha 60 — `payment_type text NOT NULL,`
Meio de pagamento. **Não é FK**: não existe `dim_payment_type`. Fica como **atributo direto na fato** (outro caso de dimensão degenerada). Para 4 ou 5 valores sem atributos extras, uma tabela separada não agregaria nada.

### Linha 61 — `installments integer CHECK (installments >= 0),`
Parcelas, nunca negativas. **Zero é permitido**: a fonte tem pagamentos com 0 parcelas, como registra o dicionário de dados.

### Linha 62 — `payment_value numeric(14, 2) NOT NULL CHECK (payment_value >= 0),`
Valor pago: decimal exato, obrigatório, não negativo.

### Linha 63 — `PRIMARY KEY (order_id, payment_sequence)`
PK composta: garante o grão.

### Linha 64 — `);`
Fecha.

### Linha 65 — `INSERT INTO warehouse.fact_payments`
Insere.

### Linha 66 — `SELECT`
Valores das linhas 67–69.

### Linha 67 — `payments.order_id, payments.payment_sequence, orders.customer_id,`
Posições 1 a 3.

### Linha 68 — `orders.purchase_date, orders.order_status, payments.payment_type,`
Posições 4 a 6.

### Linha 69 — `payments.installments, payments.payment_value`
Posições 7 e 8.

### Linha 70 — `FROM staging.payments AS payments`
Tabela principal.

### Linha 71 — `JOIN warehouse.fact_deliveries AS orders ON orders.order_id = payments.order_id;`
Herda cliente, data e status do pedido. Mesmo raciocínio da linha 51: "muitos com um", sem fan-out e sem perda (FK na staging).

### Linha 72 — *(em branco)*

---

### `fact_reviews` (linhas 73–91): a fato de avaliações

### Linha 73 — `-- A classe de entrega é um atributo copiado do pedido para cruzar notas sem join no BI.`
Explica por que `delivery_class` aparece aqui: a pergunta de negócio "**atraso derruba a nota?**" vira um simples `GROUP BY delivery_class` nesta tabela.

### Linha 74 — `CREATE TABLE warehouse.fact_reviews (`
Declara a fato de avaliações.

### Linha 75 — `order_id text PRIMARY KEY,`
**Uma avaliação por pedido.** A deduplicação foi feita na staging (`DISTINCT ON`), e a PK aqui reforça o grão.

### Linha 76 — `review_id text NOT NULL,`
ID da avaliação escolhida, mantido para auditoria.

### Linha 77 — `customer_id text NOT NULL REFERENCES warehouse.dim_customers,`
FK para cliente, herdada.

### Linha 78 — `purchase_date date NOT NULL REFERENCES warehouse.dim_date,`
FK para o calendário. ⚠️ Repare: a data que liga ao calendário é a da **compra**, não a da avaliação. Assim todas as fatos são filtradas pelo **mesmo eixo de tempo** (decisão documentada no `kpi_catalog.md`: "O período padrão é a data de compra").

### Linha 79 — `order_status text NOT NULL REFERENCES warehouse.dim_order_status,`
FK para status, herdada.

### Linha 80 — `review_score integer NOT NULL CHECK (review_score BETWEEN 1 AND 5),`
A nota. **`BETWEEN 1 AND 5`** é inclusivo (equivale a `>= 1 AND <= 5`). Uma nota 0 ou 6 seria barrada.

### Linha 81 — `review_created_date date,`
Dia de criação da pesquisa.

### Linha 82 — `answered_at timestamp,`
Quando o cliente respondeu (pode ser NULL se foi anulado na staging).

### Linha 83 — `delivery_class text NOT NULL`
Classe de entrega **copiada do pedido**.

### Linha 84 — `);`
Fecha.

### Linha 85 — `INSERT INTO warehouse.fact_reviews`
Insere.

### Linha 86 — `SELECT`
Valores das linhas 87–89.

### Linha 87 — `reviews.order_id, reviews.review_id, orders.customer_id, orders.purchase_date,`
Posições 1 a 4.

### Linha 88 — `orders.order_status, reviews.review_score, reviews.review_created_date,`
Posições 5 a 7.

### Linha 89 — `reviews.answered_at, orders.delivery_class`
Posições 8 e 9.

### Linha 90 — `FROM staging.reviews AS reviews`
Tabela principal: as avaliações já deduplicadas.

### Linha 91 — `JOIN warehouse.fact_deliveries AS orders ON orders.order_id = reviews.order_id;`
Herda cliente, data, status e **classe de entrega** do pedido. Relação "um com um" (as duas tabelas têm `order_id` como PK).

---

## O desenho final

```
                       dim_date (calendar_date)
                            │ purchase_date
       ┌──────────────┬─────┴────────┬──────────────┐
       │              │              │              │
fact_deliveries  fact_order_items  fact_payments  fact_reviews
  (1/pedido)       (1/item)        (1/pagamento)  (1/avaliação)
       │              │  │  │           │              │
       └──── dim_customers (customer_id) ─────────────┘
       └──── dim_order_status (order_status) ─────────┘
                      │  │
             dim_products  dim_sellers
```
São 4 estrelas que **compartilham dimensões** (a técnica se chama *conformed dimensions*). Um filtro em `dim_customers[region] = "Nordeste"` atinge as 4 fatos ao mesmo tempo, e cada uma calcula suas medidas no seu próprio grão.

---

## Resumo para defender

| Pergunta | Resposta |
|---|---|
| Por que 4 fatos? | Pedido, item, pagamento e avaliação são grãos diferentes; misturar causa fan-out e infla valores |
| Por que `fact_deliveries` primeiro? | As outras herdam dela data, status, cliente e classe de entrega; uma regra, um lugar |
| Por que copiar `delivery_class`? | Para cruzar atraso com nota e com vendedor sem join entre fatos |
| Por que `CHECK`s se a staging já limpou? | Defesa em profundidade: se alguém mudar a staging, o warehouse ainda barra dados inválidos |
| Como garante que nenhum pedido se perde nos INNER JOINs? | FKs da staging garantem que todas as ligações existem; o teste de cobertura confere as contagens |
| Por que a data de compra em todas as fatos? | Um único eixo de tempo; filtrar "março" significa pedidos comprados em março em todas as páginas |

# `sql/05_analysis.sql` — linha a linha

## Contexto antes do código

### Etapa: **consumo**, fora do ELT
Este arquivo **não faz parte da carga**. Ele **usa** o warehouse para responder às perguntas de negócio. É o que um analista faria.

**Quando roda:** só com `python -m pipeline.main --analysis` (`main.py` linhas 33–43 e 54–55). Não modifica nada, só lê.

### O "formato" do arquivo
Cada consulta começa com um comentário no formato **`-- análise: Título`**. Em `main.py`, a linha 37 corta o arquivo nesse marcador e a linha 38 separa o título do SQL. Se você adicionar uma consulta nova com esse marcador, ela aparece automaticamente no `--analysis`.

### Para que servem essas consultas
1. **Responder às perguntas do README** (GMV, atraso, recompra...).
2. **Conferir o Power BI:** cada consulta tem uma medida DAX equivalente. Se o cartão do Power BI mostra um valor e o SQL mostra outro, um dos dois está com a regra errada. Os números do `docs/executive_report.md` saíram daqui.

### Regras que se repetem em todas as consultas
| Regra | Por quê |
|---|---|
| **GMV** = soma de `item_price` de pedidos **entregues** (`order_status = 'delivered'`) | Definição do `kpi_catalog.md`: venda só conta quando entregue; frete não entra |
| Medidas de **pedido** saem de `fact_deliveries`; de **valor**, de `fact_order_items` | Cada medida no seu grão |
| `NULLIF(denominador, 0)` | Evitar erro de divisão por zero |
| `100.0 * a / b` | O `.0` força divisão decimal; `inteiro / inteiro` trunca no PostgreSQL (`625 / 99441 = 0`) |
| `ROUND(x, 2)` | Duas casas decimais |
| Critérios extras no `ORDER BY` | Desempate: o resultado fica **determinístico** |

### Ferramentas SQL novas neste arquivo
| Recurso | O que faz |
|---|---|
| `COUNT(*)` | Conta linhas |
| `COUNT(coluna)` | Conta linhas onde a coluna **não é NULL** |
| `COUNT(DISTINCT coluna)` | Conta valores diferentes |
| `SUM`, `AVG` | Soma e média (ignoram NULL) |
| `agregação FILTER (WHERE cond)` | Aplica a agregação só às linhas que atendem à condição (recurso do PostgreSQL) |
| `GROUP BY` | Forma grupos; as agregações são calculadas por grupo |
| `HAVING` | Filtra **grupos**, depois da agregação |
| `CROSS JOIN` | Combina todas as linhas de A com todas de B |
| `LIMIT n` | Devolve só as `n` primeiras linhas |
| `ROLLUP` | Acrescenta linhas de subtotal/total ao `GROUP BY` |

---

## Linha a linha

### Linha 1 — `-- análise: Indicadores executivos`
Marcador + título da consulta 1. O `main.py` imprime "Indicadores executivos" como título.

### Linha 2 — `WITH orders AS (`
Começa uma **CTE** chamada `orders`, que vai calcular as **contagens de pedidos**. (O nome `orders` aqui é só um apelido local; não tem relação com `staging.orders`.)

### Linha 3 — `SELECT COUNT(*) AS total_orders,`
**`COUNT(*)`** conta **todas** as linhas de `fact_deliveries`. Como o grão é 1 linha = 1 pedido, isso é o **total de pedidos** (99.441).

### Linha 4 — `COUNT(*) FILTER (WHERE order_status = 'canceled') AS canceled_orders,`
**Contagem condicional:** conta só as linhas canceladas. Equivale a `SUM(CASE WHEN order_status = 'canceled' THEN 1 ELSE 0 END)`, mas é mais legível. Resultado: 625.

### Linha 5 — `COUNT(*) FILTER (WHERE order_status = 'delivered') AS delivered_orders`
Pedidos entregues.

### Linha 6 — `FROM warehouse.fact_deliveries`
Contagens de pedido vêm da fato **de pedidos**. Esta CTE devolve **uma única linha** (não há `GROUP BY`, então a tabela inteira vira um grupo).

### Linha 7 — `), sales AS (`
Fecha a primeira CTE e, depois da vírgula, abre a **segunda**, chamada `sales`. Várias CTEs são separadas por vírgula, com um único `WITH` no começo.

### Linha 8 — `SELECT SUM(item_price) AS gmv_brl,`
**GMV** (*Gross Merchandise Value*, valor bruto de mercadorias): soma dos preços. `_brl` no nome indica a moeda.

### Linha 9 — `COUNT(DISTINCT order_id) AS sold_orders,`
**Pedidos distintos** com venda. `COUNT(*)` contaria **itens** (um pedido com 3 itens contaria 3). `DISTINCT` conta cada pedido uma vez. É o denominador do ticket médio.

### Linha 10 — `SUM(freight_value) AS freight_brl`
Total de frete.

### Linha 11 — `FROM warehouse.fact_order_items`
Valores monetários vêm da fato **de itens**, onde o preço mora.

### Linha 12 — `WHERE order_status = 'delivered'`
Só itens de pedidos **entregues** (definição de GMV). `WHERE` filtra **antes** da agregação.

### Linha 13 — `)`
Fecha a CTE `sales`, que também devolve **uma linha**.

### Linha 14 — `SELECT total_orders, canceled_orders, delivered_orders, sold_orders, gmv_brl,`
A consulta final começa listando colunas das duas CTEs.

### Linha 15 — `ROUND(gmv_brl / NULLIF(sold_orders, 0), 2) AS average_ticket_brl,`
**Ticket médio** = GMV ÷ pedidos com venda.
- **`NULLIF(sold_orders, 0)`**: se `sold_orders` for 0, vira NULL. Dividir por NULL dá NULL (em vez de **erro** de divisão por zero).
- **`ROUND(x, 2)`**: arredonda para 2 casas. Resultado: 137,04.

### Linha 16 — `ROUND(100.0 * canceled_orders / NULLIF(total_orders, 0), 2) AS cancellation_pct,`
**Taxa de cancelamento em %.** O `100.0` (com ponto) é essencial: `canceled_orders` e `total_orders` são inteiros, e no PostgreSQL `625 / 99441 = 0` (divisão inteira trunca). Multiplicando primeiro por um decimal, a conta inteira vira decimal. Resultado: 0,63.

### Linha 17 — `ROUND(freight_brl / NULLIF(sold_orders, 0), 2) AS average_freight_brl`
Frete médio por pedido vendido.

### Linha 18 — `FROM orders CROSS JOIN sales;`
**`CROSS JOIN`** combina cada linha de `orders` com cada linha de `sales`. Como **as duas têm exatamente 1 linha**, o resultado é 1 × 1 = **1 linha** com todas as colunas.

**Este é o padrão "agregue primeiro, junte depois":** cada métrica foi calculada **no seu grão** (pedidos em `fact_deliveries`, valores em `fact_order_items`) e só os **resultados já agregados** são combinados. Juntar as fatos **antes** de agregar causaria fan-out.

### Linha 19 — *(em branco)*

---

### Linha 20 — `-- análise: Categorias por volume de vendas`
Consulta 2: top 10 categorias por unidades.

### Linha 21 — `SELECT products.category_name, COUNT(*) AS units,`
- `products.category_name`: a categoria (da dimensão).
- **`COUNT(*)`**: em `fact_order_items`, cada linha é uma unidade, então isso conta **unidades vendidas**.

### Linha 22 — `COUNT(DISTINCT items.order_id) AS orders, SUM(items.item_price) AS gmv_brl`
Pedidos distintos e GMV da categoria.

### Linha 23 — `FROM warehouse.fact_order_items AS items`
A fato de itens, apelidada `items`.

### Linha 24 — `JOIN warehouse.dim_products AS products ON products.product_id = items.product_id`
**Join fato → dimensão**, o movimento básico do modelo estrela: a fato tem a chave (`product_id`), e a dimensão fornece o atributo (`category_name`). Muitos itens para um produto: não há fan-out.

### Linha 25 — `WHERE items.order_status = 'delivered'`
Só vendas entregues.

### Linha 26 — `GROUP BY products.category_name`
**Agrupa** as linhas por categoria. Cada agregação (`COUNT`, `SUM`) passa a ser calculada **por categoria**. Regra do SQL: toda coluna do `SELECT` que não está dentro de uma agregação **precisa** estar no `GROUP BY`.

### Linha 27 — `ORDER BY units DESC, gmv_brl DESC, products.category_name`
Ordena por unidades (maior primeiro). Em caso de empate, por GMV; depois, alfabeticamente. Os desempates fazem o top 10 ser **sempre o mesmo**, mesmo com empates.

### Linha 28 — `LIMIT 10;`
Só as 10 primeiras. Líder: `cama_mesa_banho` (10.953 unidades).

### Linha 29 — *(em branco)*

---

### Linha 30 — `-- análise: Categorias por GMV`
Consulta 3: top 10 por valor. **Por que duas consultas de categoria?** Volume e valor contam histórias diferentes: `cama_mesa_banho` vende mais unidades, mas `beleza_saude` fatura mais. O relatório executivo usa essa diferença na recomendação 3.

### Linha 31 — `SELECT products.category_name, SUM(items.item_price) AS gmv_brl`
Categoria e GMV.

### Linha 32 — `FROM warehouse.fact_order_items AS items`
Fato de itens.

### Linha 33 — `JOIN warehouse.dim_products AS products ON products.product_id = items.product_id`
Join com a dimensão de produtos.

### Linha 34 — `WHERE items.order_status = 'delivered'`
Só entregues.

### Linha 35 — `GROUP BY products.category_name`
Por categoria.

### Linha 36 — `ORDER BY gmv_brl DESC, products.category_name`
Maior GMV primeiro; desempate alfabético.

### Linha 37 — `LIMIT 10;`
Top 10.

### Linha 38 — *(em branco)*

---

### Linha 39 — `-- análise: Evolução mensal das vendas`
Consulta 4: GMV mês a mês.

### Linha 40 — `WITH order_months AS (`
CTE 1: **a lista de meses** que devem aparecer.

### Linha 41 — `SELECT DISTINCT dates.year_month`
Cada ano-mês uma vez.

### Linha 42 — `FROM warehouse.fact_deliveries AS orders`
A partir de **todos os pedidos** (qualquer status). Isso define o "universo" de meses observados.

### Linha 43 — `JOIN warehouse.dim_date AS dates ON dates.calendar_date = orders.purchase_date`
Pega o `year_month` do calendário. Note a ligação por nomes diferentes: `purchase_date` (fato) = `calendar_date` (dimensão).

### Linha 44 — `), monthly_sales AS (`
CTE 2: **as vendas** de cada mês.

### Linha 45 — `SELECT dates.year_month, COUNT(DISTINCT items.order_id) AS sold_orders,`
Mês e pedidos distintos vendidos.

### Linha 46 — `SUM(items.item_price) AS gmv_brl`
GMV do mês.

### Linha 47 — `FROM warehouse.fact_order_items AS items`
Fato de itens.

### Linha 48 — `JOIN warehouse.dim_date AS dates ON dates.calendar_date = items.purchase_date`
Mês da compra.

### Linha 49 — `WHERE items.order_status = 'delivered'`
Só entregues.

### Linha 50 — `GROUP BY dates.year_month`
Um grupo por mês.

### Linha 51 — `)`
Fecha a CTE.

### Linha 52 — `SELECT order_months.year_month, COALESCE(monthly_sales.sold_orders, 0) AS sold_orders,`
Para cada mês da lista, os pedidos vendidos. **`COALESCE(x, 0)`**: se o mês não tem venda entregue, o `LEFT JOIN` traz NULL, que vira **0**.

### Linha 53 — `COALESCE(monthly_sales.gmv_brl, 0) AS gmv_brl`
Mesmo tratamento para o GMV.

### Linha 54 — `FROM order_months`
Começa pela lista **completa** de meses.

### Linha 55 — `LEFT JOIN monthly_sales ON monthly_sales.year_month = order_months.year_month`
**`LEFT JOIN`** mantém **todos** os meses da esquerda, mesmo sem correspondência em `monthly_sales`. **Por que isso importa?** Setembro e outubro de 2018 têm pedidos, mas nenhum entregue no snapshot. Com `INNER JOIN` esses meses **sumiriam**, e quem lesse acharia que a série termina em agosto. Com `LEFT JOIN` + `COALESCE`, eles aparecem com zero, e a ausência de vendas fica **visível**.

### Linha 56 — `ORDER BY order_months.year_month;`
Ordem cronológica. Funciona com texto porque o formato `'YYYY-MM'` ordena corretamente.

### Linha 57 — *(em branco)*

---

### Linha 58 — `-- análise: Vendas por região de destino`
Consulta 5: GMV por região do **cliente** (destino da entrega).

### Linha 59 — `SELECT customers.region, COUNT(*) AS units, SUM(items.item_price) AS gmv_brl`
Região (atributo **derivado** na `dim_customers`), unidades e GMV.

### Linha 60 — `FROM warehouse.fact_order_items AS items`
Fato de itens.

### Linha 61 — `JOIN warehouse.dim_customers AS customers ON customers.customer_id = items.customer_id`
Join com clientes para obter a região. A fato de itens tem `customer_id` porque ele foi herdado do pedido em `04_facts.sql`.

### Linha 62 — `WHERE items.order_status = 'delivered'`
Só entregues.

### Linha 63 — `GROUP BY customers.region`
Por região.

### Linha 64 — `ORDER BY gmv_brl DESC, customers.region;`
Maior GMV primeiro. Sem `LIMIT`: são só 5 ou 6 regiões.

### Linha 65 — *(em branco)*

---

### Linha 66 — `-- análise: Indicadores logísticos`
Consulta 6: os números de prazo.

### Linha 67 — `SELECT`
Uma linha só, sem `GROUP BY`.

### Linha 68 — `COUNT(*) FILTER (WHERE order_status = 'delivered') AS delivered_orders,`
Pedidos entregues.

### Linha 69 — `COUNT(delivery_days) AS orders_with_delivery_time,`
**`COUNT(coluna)`** conta só as linhas em que a coluna **não é NULL**. Como `delivery_days` só existe para entregues com data válida, isso conta quantos pedidos têm prazo calculável. A diferença para a linha 68 são os 8 entregues sem data de chegada.

### Linha 70 — `COUNT(*) FILTER (WHERE delivery_class IN ('Atrasado', 'No prazo')) AS classified_orders,`
Pedidos **classificáveis** (excluindo "Sem classificação"). É o **denominador** das taxas.

### Linha 71 — `COUNT(*) FILTER (WHERE delivery_class = 'Atrasado') AS late_orders,`
Atrasados.

### Linha 72 — `COUNT(*) FILTER (WHERE delivery_class = 'No prazo') AS on_time_orders,`
No prazo.

### Linha 73 — `ROUND(AVG(delivery_days), 2) AS average_delivery_days,`
**Tempo médio de entrega.** `AVG` **ignora NULLs**, então a média é só sobre os pedidos com prazo válido. Resultado: 12,50 dias.

### Linha 74 — `ROUND(100.0 * COUNT(*) FILTER (WHERE delivery_class = 'Atrasado')`
Começa a **taxa de atraso**: numerador = atrasados × 100. Continua na linha 75.

### Linha 75 — `/ NULLIF(COUNT(*) FILTER (WHERE delivery_class IN ('Atrasado', 'No prazo')), 0), 2) AS late_pct,`
Denominador = **classificados** (não o total de pedidos). **Escolher o denominador é metade de um KPI:** dividir pelo total de pedidos (que inclui cancelados e não entregues) subestimaria o atraso. Resultado: 6,77%.

### Linha 76 — `ROUND(100.0 * COUNT(*) FILTER (WHERE delivery_class = 'No prazo')`
Taxa de pontualidade: numerador.

### Linha 77 — `/ NULLIF(COUNT(*) FILTER (WHERE delivery_class IN ('Atrasado', 'No prazo')), 0), 2) AS on_time_pct`
Mesmo denominador. As duas taxas somam 100%.

### Linha 78 — `FROM warehouse.fact_deliveries;`
Medidas de prazo são do **pedido**, então vêm da fato de pedidos.

### Linha 79 — *(em branco)*

---

### Linha 80 — `-- análise: Atrasos por estado`
Consulta 7: taxa de atraso por UF de destino.

### Linha 81 — `SELECT customers.state, COUNT(*) AS classified_orders,`
UF e quantidade de pedidos classificados (aqui `COUNT(*)` já conta só classificados, por causa do `WHERE` da linha 86).

### Linha 82 — `COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') AS late_orders,`
Atrasados na UF.

### Linha 83 — `ROUND(100.0 * COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') / COUNT(*), 2) AS late_pct`
Taxa de atraso. **Por que sem `NULLIF` aqui?** Um grupo do `GROUP BY` sempre tem **pelo menos uma linha**, então `COUNT(*)` nunca é zero dentro de um grupo.

### Linha 84 — `FROM warehouse.fact_deliveries AS orders`
Fato de pedidos.

### Linha 85 — `JOIN warehouse.dim_customers AS customers ON customers.customer_id = orders.customer_id`
Para obter a UF do cliente.

### Linha 86 — `WHERE orders.delivery_class IN ('No prazo', 'Atrasado')`
**Filtra antes de agrupar:** só pedidos classificáveis entram. Com isso, o `COUNT(*)` das linhas 81 e 83 já é o denominador correto.

### Linha 87 — `GROUP BY customers.state`
Por UF.

### Linha 88 — `ORDER BY late_pct DESC, classified_orders DESC, customers.state;`
Maior taxa primeiro. ⚠️ **Cuidado de interpretação:** AL tem a maior taxa (21,41%) com 397 pedidos, enquanto SP tem 4,49% com 40.494. Por isso a consulta mostra também `classified_orders` e `late_orders`: **taxa sem volume engana**. O relatório executivo recomenda olhar os dois.

### Linha 89 — *(em branco)*

---

### Linha 90 — `-- análise: Atrasos por região`
Consulta 8: a mesma lógica, agrupando por região.

### Linha 91 — `SELECT customers.region, COUNT(*) AS classified_orders,`
### Linha 92 — `COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') AS late_orders,`
### Linha 93 — `ROUND(100.0 * COUNT(*) FILTER (WHERE orders.delivery_class = 'Atrasado') / COUNT(*), 2) AS late_pct`
### Linha 94 — `FROM warehouse.fact_deliveries AS orders`
### Linha 95 — `JOIN warehouse.dim_customers AS customers ON customers.customer_id = orders.customer_id`
### Linha 96 — `WHERE orders.delivery_class IN ('No prazo', 'Atrasado')`
### Linha 97 — `GROUP BY customers.region`
### Linha 98 — `ORDER BY late_pct DESC, classified_orders DESC, customers.region;`
Linhas 91–98: idênticas às linhas 81–88, trocando `state` por `region`. Mesma estrutura, outra **granularidade de análise** (o famoso *drill-up*: de UF para região). Resultado: o Nordeste tem a maior taxa (12,72%).

### Linha 99 — *(em branco)*

---

### Linha 100 — `-- análise: Associação entre atraso e nota`
Consulta 9: **a pergunta de negócio central**: o atraso está associado a notas piores?

### Linha 101 — `SELECT delivery_class, COUNT(*) AS reviewed_orders,`
Classe de entrega e número de avaliações. **Sem join:** `delivery_class` foi **copiada** para `fact_reviews` em `04_facts.sql`, exatamente para isso.

### Linha 102 — `COUNT(*) FILTER (WHERE review_score <= 2) AS negative_reviews,`
Avaliações **negativas** (nota 1 ou 2), a definição do catálogo de KPIs.

### Linha 103 — `ROUND(100.0 * COUNT(*) FILTER (WHERE review_score <= 2) / COUNT(*), 2) AS negative_pct,`
% de negativas **dentro da classe**.

### Linha 104 — `ROUND(AVG(review_score), 2) AS average_score`
Nota média da classe. Como `review_score` é inteiro, `AVG` devolve `numeric` (com casas decimais).

### Linha 105 — `FROM warehouse.fact_reviews`
Fato de avaliações.

### Linha 106 — `WHERE delivery_class IN ('No prazo', 'Atrasado')`
Só pedidos comparáveis.

### Linha 107 — `GROUP BY delivery_class`
Dois grupos: Atrasado e No prazo.

### Linha 108 — `ORDER BY negative_pct DESC;`
Maior % negativa primeiro. Resultado: **62,42%** negativas entre atrasados × **9,27%** no prazo.

⚠️ **Interpretação honesta:** isso mostra **associação**, não **causa**. Outros fatores (região, categoria, época) podem influenciar as duas coisas. O relatório executivo deixa isso explícito.

### Linha 109 — *(em branco)*

---

### Linha 110 — `-- análise: Vendedores por volume e desempenho`
Consulta 10: top 10 vendedores, com a taxa de atraso de cada um.

### Linha 111 — `SELECT sellers.seller_id, sellers.city, sellers.state, COUNT(*) AS units,`
ID, cidade, UF do vendedor e unidades vendidas (linhas de item).

### Linha 112 — `COUNT(DISTINCT items.order_id) AS sold_orders, SUM(items.item_price) AS gmv_brl,`
Pedidos distintos e GMV do vendedor.

### Linha 113 — `COUNT(DISTINCT items.order_id) FILTER (WHERE items.delivery_class = 'Atrasado') AS late_orders,`
**Pedidos distintos** atrasados. Por que `DISTINCT`? Um pedido com 3 itens do mesmo vendedor tem 3 linhas, mas é **um** pedido atrasado, e não três. O PostgreSQL aceita combinar `DISTINCT` e `FILTER` na mesma agregação.

### Linha 114 — `COUNT(DISTINCT items.order_id) FILTER (WHERE items.delivery_class IN ('Atrasado', 'No prazo'))`
Pedidos distintos classificáveis do vendedor. Continua na linha 115.

### Linha 115 — `AS classified_orders,`
Nome da coluna da expressão da linha 114.

### Linha 116 — `ROUND(100.0 * COUNT(DISTINCT items.order_id) FILTER (WHERE items.delivery_class = 'Atrasado')`
Taxa de atraso do vendedor: numerador. Continua.

### Linha 117 — `/ NULLIF(COUNT(DISTINCT items.order_id)`
Denominador, protegido contra zero (um vendedor pode ter **zero** pedidos classificados, então aqui o `NULLIF` é necessário).

### Linha 118 — `FILTER (WHERE items.delivery_class IN ('Atrasado', 'No prazo')), 0), 2) AS late_pct`
Fecha o denominador, o `NULLIF`, o `ROUND` e nomeia a coluna.

### Linha 119 — `FROM warehouse.fact_order_items AS items`
Vendedor é atributo do **item**, então a fato de itens.

### Linha 120 — `JOIN warehouse.dim_sellers AS sellers ON sellers.seller_id = items.seller_id`
Para cidade e UF do vendedor.

### Linha 121 — `WHERE items.order_status = 'delivered'`
Só entregues.

### Linha 122 — `GROUP BY sellers.seller_id, sellers.city, sellers.state`
Agrupa pelo vendedor. `city` e `state` precisam estar no `GROUP BY` porque estão no `SELECT` sem agregação. (Como `seller_id` é PK, isso não cria grupos extras.)

### Linha 123 — `ORDER BY units DESC, gmv_brl DESC, sellers.seller_id`
Maior volume primeiro, com desempates.

### Linha 124 — `LIMIT 10;`
Top 10.

**Limitação documentada:** o atraso é do **pedido**. Num pedido com itens de 2 vendedores, o mesmo atraso conta para os dois.

### Linha 125 — *(em branco)*

---

### Linha 126 — `-- análise: Clientes únicos e recompra`
Consulta 11: quantas **pessoas** compraram mais de uma vez.

### Linha 127 — `WITH customer_orders AS (`
CTE: primeiro passo, **pedidos por pessoa**.

### Linha 128 — `SELECT customer_unique_id, COUNT(*) AS delivered_orders`
Para cada pessoa, quantos pedidos entregues. **`customer_unique_id`**, e não `customer_id`: o `customer_id` muda a cada pedido na Olist, e usá-lo faria **todo mundo** parecer cliente novo (recompra = 0%).

### Linha 129 — `FROM warehouse.fact_deliveries`
Fato de pedidos (1 linha = 1 pedido, então `COUNT(*)` = número de pedidos). É por isso que `customer_unique_id` foi copiado para essa fato.

### Linha 130 — `WHERE order_status = 'delivered'`
Só pedidos entregues contam como compra.

### Linha 131 — `GROUP BY customer_unique_id`
Um grupo por pessoa.

### Linha 132 — `)`
Fecha a CTE. Agora temos uma linha por pessoa, com seu número de pedidos.

### Linha 133 — `SELECT COUNT(*) AS unique_customers,`
Segundo passo, **agregar as pessoas**: `COUNT(*)` na CTE = número de pessoas distintas (93.358).

### Linha 134 — `COUNT(*) FILTER (WHERE delivered_orders >= 2) AS repeat_customers,`
Pessoas com 2 ou mais pedidos: **recorrentes** (2.801).

### Linha 135 — `ROUND(100.0 * COUNT(*) FILTER (WHERE delivered_orders >= 2) / NULLIF(COUNT(*), 0), 2)`
Taxa de recompra = recorrentes ÷ únicos × 100. Continua.

### Linha 136 — `AS repeat_rate_pct`
Nome da coluna. Resultado: 3,00%.

### Linha 137 — `FROM customer_orders;`
Lê da CTE.

**Técnica:** **agregação em dois níveis**. Primeiro por pessoa, depois sobre as pessoas. Não dá para fazer num único `GROUP BY`.

### Linha 138 — *(em branco)*

---

### Linha 139 — `-- análise: Distribuição e média das avaliações`
Consulta 12: quantas notas 1, 2, 3, 4, 5, mais o total.

### Linha 140 — `SELECT review_score, COUNT(*) AS reviewed_orders, ROUND(AVG(review_score), 2) AS average_score`
Nota, quantidade e média. Na linha de cada nota, a média é a própria nota (média de 5s é 5). A média só fica interessante na linha de **total**.

### Linha 141 — `FROM warehouse.fact_reviews`
Fato de avaliações.

### Linha 142 — `GROUP BY ROLLUP (review_score)`
**`ROLLUP`** faz o `GROUP BY` normal (uma linha por nota) **e acrescenta uma linha de total geral**. Nessa linha extra, `review_score` aparece como **NULL** (significando "todas as notas"), `reviewed_orders` = 98.673 e `average_score` = 4,09. Em `main.py` linha 42, esse NULL é impresso como `—`.

### Linha 143 — `ORDER BY review_score NULLS LAST;`
Notas em ordem crescente, com a **linha de total (NULL) no final**.

### Linha 144 — *(em branco)*

---

### Linha 145 — `-- análise: Histórico de compras dos clientes recorrentes`
Consulta 13: os 10 clientes recorrentes que mais gastaram.

### Linha 146 — `WITH repeat_customers AS (`
CTE 1: **quem** é recorrente.

### Linha 147 — `SELECT customer_unique_id, COUNT(*) AS delivered_orders`
Pessoa e número de pedidos entregues.

### Linha 148 — `FROM warehouse.fact_deliveries`
Fato de pedidos.

### Linha 149 — `WHERE order_status = 'delivered'`
Só entregues.

### Linha 150 — `GROUP BY customer_unique_id`
Por pessoa.

### Linha 151 — `HAVING COUNT(*) >= 2`
**`HAVING`** filtra **grupos depois da agregação**. Aqui: mantém só pessoas com 2+ pedidos.

**`WHERE` × `HAVING`:** o `WHERE` (linha 149) roda **antes** de agrupar e filtra **linhas**; ele não pode usar `COUNT(*)`, porque o grupo ainda não existe. O `HAVING` roda **depois** e filtra **grupos**, podendo usar agregações.

### Linha 152 — `), customer_sales AS (`
CTE 2: **quanto** cada pessoa gastou.

### Linha 153 — `SELECT customers.customer_unique_id, SUM(items.item_price) AS historical_gmv_brl`
Pessoa e soma dos preços dos itens comprados.

### Linha 154 — `FROM warehouse.fact_order_items AS items`
Valores vêm da fato de itens.

### Linha 155 — `JOIN warehouse.dim_customers AS customers ON customers.customer_id = items.customer_id`
A fato de itens tem `customer_id` (cadastro do pedido); para chegar na **pessoa** (`customer_unique_id`), passa pela dimensão.

### Linha 156 — `WHERE items.order_status = 'delivered'`
Só entregues.

### Linha 157 — `GROUP BY customers.customer_unique_id`
Por pessoa.

### Linha 158 — `)`
Fecha a CTE 2.

### Linha 159 — `SELECT repeat_customers.customer_unique_id, repeat_customers.delivered_orders,`
Pessoa e número de pedidos (da CTE 1).

### Linha 160 — `customer_sales.historical_gmv_brl`
Valor gasto (da CTE 2).

### Linha 161 — `FROM repeat_customers`
Começa pelos recorrentes.

### Linha 162 — `LEFT JOIN customer_sales ON customer_sales.customer_unique_id = repeat_customers.customer_unique_id`
Junta **subtotais já agregados**, uma linha por pessoa de cada lado. "Agregue primeiro, junte depois" de novo: se o join fosse feito entre `fact_deliveries` e `fact_order_items` **antes** de agregar, a contagem de pedidos seria multiplicada pelo número de itens.

`LEFT` garante que um recorrente apareça mesmo sem itens registrados (com GMV NULL).

### Linha 163 — `ORDER BY historical_gmv_brl DESC NULLS LAST, repeat_customers.customer_unique_id`
Maior gasto primeiro; quem não tem valor (NULL) vai para o fim; desempate por ID.

### Linha 164 — `LIMIT 10;`
Top 10. Líder: R$ 7.388,00 em 2 pedidos.

---

## Resumo para defender

| Padrão | Onde aparece | Por quê |
|---|---|---|
| **Agregue primeiro, junte depois** | consultas 1, 4 e 13 | Evita fan-out entre fatos de grãos diferentes |
| **Cada medida na sua fato** | todas | Pedidos em `fact_deliveries`, valores em `fact_order_items` |
| **Denominador explícito** | taxas de atraso | O % usa só pedidos classificáveis |
| **`LEFT JOIN` + `COALESCE`** | consulta 4 | Meses sem venda aparecem como zero, e não somem |
| **Agregação em dois níveis** | consultas 11 e 13 | Por pessoa, depois sobre pessoas |
| **Desempate no `ORDER BY`** | todas com `LIMIT` | Resultado determinístico |
| **Taxa com volume ao lado** | consultas 7, 8 e 10 | Taxa alta em base pequena engana |

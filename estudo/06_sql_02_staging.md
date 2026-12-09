# `sql/02_staging.sql` — linha a linha

## Contexto antes do código

### Esta é a etapa **T**, parte 1: limpeza e validação (camada Silver)

**Quando roda:** `main.py` linha 27, logo depois da carga em `raw` e dentro da mesma transação.

**O que entra:** `raw.*`, 8 tabelas, todas as colunas `TEXT`, cópia fiel dos CSVs.
**O que sai:** `staging.*`, 8 tabelas com **tipos corretos**, **texto padronizado**, **nulos tratados**, **chaves validadas**.

### Os 6 tipos de tratamento que este arquivo aplica
Guarde esta lista; cada linha do arquivo é um destes:

| # | Tratamento | Como aparece no SQL | Exemplo |
|---|---|---|---|
| 1 | **Seleção de colunas** | só as colunas usadas entram no `SELECT` | peso do produto fica em `raw` |
| 2 | **Padronização de texto** | `TRIM`, `LOWER`, `UPPER` | `" Sp "` vira `"SP"` |
| 3 | **Tratamento de nulos** | `NULLIF(..., '')` e `COALESCE(..., 'padrão')` | cidade vazia vira `"Não informado"` |
| 4 | **Tipagem** | cast `::integer`, `::numeric(14,2)`, `::timestamp`, `::date` | `"58.90"` vira `58.90` decimal |
| 5 | **Regras de consistência** | `CASE WHEN ... THEN ... END` | entrega antes da compra vira `NULL` |
| 6 | **Validação por restrição** | `PRIMARY KEY`, `NOT NULL`, `FOREIGN KEY` | ID duplicado faz a carga falhar |

### Conceito: *schema-on-read* × *schema-on-write*
- Em `raw`, o dado não tem tipo nem regra (tudo texto). Isso é *schema-on-read*: quem lê decide como interpretar.
- Em `staging`, o banco **impõe** tipos e regras ao gravar (*schema-on-write*). Se o dado não cabe, a gravação falha.

### Conceito: falhar alto × descartar em silêncio
Quando o dado viola uma regra, há duas escolhas: (a) descartar a linha e seguir, ou (b) parar a carga. Este arquivo escolhe **(b) para chaves**: PK duplicada ou FK órfã param tudo, porque descartar mudaria os totais sem ninguém saber. E escolhe **anular o campo, mantendo a linha** para datas impossíveis, onde a regra de correção é clara.

### O padrão `CREATE TABLE ... AS SELECT` + `ALTER TABLE`
Cada tabela é feita em dois passos:
1. **CTAS** (`CREATE TABLE x AS SELECT ...`) cria a tabela já com os dados. Os tipos das colunas vêm do resultado do `SELECT`.
2. **`ALTER TABLE ... ADD PRIMARY KEY / FOREIGN KEY / SET NOT NULL`** adiciona as restrições. O CTAS não aceita declarar restrições, por isso esse segundo passo. Ao adicionar, o banco **verifica todas as linhas já existentes**; se alguma violar, o comando falha.

---

## Linha a linha

### Linha 1 — `-- São tabelas físicas. A fotografia bruta continua disponível para auditoria.`
**`--`** inicia um comentário de linha em SQL. O comentário explica uma decisão: a staging é feita de **tabelas físicas** (dados gravados em disco), e não de **views** (consultas salvas, recalculadas a cada leitura). **Por quê?** Uma view não aceita `PRIMARY KEY` nem `FOREIGN KEY`, e são essas restrições que validam os dados. A segunda frase lembra que `raw` continua intacto para auditoria.

### Linha 2 — `DROP TABLE IF EXISTS staging.reviews, staging.payments, staging.order_items,`
- **`DROP TABLE`** apaga a tabela (estrutura e dados).
- **`IF EXISTS`** evita erro na primeira execução, quando as tabelas ainda não existem.
- **Várias tabelas num só comando**, separadas por vírgula. O comando continua nas linhas 3–4.
- **Por que apagar?** É **full refresh**: a staging é reconstruída do zero a cada execução, a partir de `raw`. Sem isso, o `CREATE TABLE` abaixo falharia com "table already exists".
- **Por que a ordem `reviews, payments, order_items` primeiro?** São as tabelas "filhas", que têm FK para `orders`. Como estão no **mesmo comando**, o PostgreSQL apaga o conjunto inteiro sem reclamar das dependências entre elas; listar filhas primeiro deixa a intenção clara.

### Linha 3 — `staging.orders, staging.customers, staging.products, staging.sellers,`
Continuação da lista: as tabelas "mães" (referenciadas por FKs).

### Linha 4 — `staging.category_translations;`
Última tabela da lista. O **`;`** encerra o comando `DROP`.

### Linha 5 — *(em branco)*
Separa visualmente os blocos de cada tabela.

---

### Bloco `staging.customers` (linhas 6–15)

### Linha 6 — `CREATE TABLE staging.customers AS`
Começa um **CTAS**: cria a tabela `customers` no schema `staging` com o resultado do `SELECT` a seguir.

### Linha 7 — `SELECT DISTINCT`
- **`SELECT`** escolhe as colunas do resultado.
- **`DISTINCT`** remove linhas **completamente idênticas** (todas as colunas iguais). Se a fonte tiver o mesmo cliente repetido igualzinho, sobra uma linha.
- ⚠️ `DISTINCT` **não** resolve o caso "mesmo `customer_id` com cidades diferentes". Esse caso é pego pela PK na linha 14.

### Linha 8 — `NULLIF(TRIM(customer_id), '') AS customer_id,`
O padrão mais repetido do arquivo. Leia **de dentro para fora**:
1. **`TRIM(customer_id)`** remove espaços do início e do fim: `" abc "` vira `"abc"`.
2. **`NULLIF(x, '')`** devolve **`NULL` se `x` for igual a `''`**, senão devolve `x`. Ou seja, texto vazio vira NULL.
3. **`AS customer_id`** dá nome à coluna resultante. Sem o alias, a coluna se chamaria `nullif`.

**Por que transformar vazio em NULL?** Para o banco, `''` é um valor (texto de tamanho zero) e `NULL` é "ausente". Restrições como `NOT NULL` e `PRIMARY KEY` só detectam `NULL`. Um ID `''` passaria pela PK como se fosse válido.

### Linha 9 — `NULLIF(TRIM(customer_unique_id), '') AS customer_unique_id,`
Mesmo tratamento para o **identificador da pessoa**. Lembre a diferença:
- `customer_id`: gerado **a cada pedido** na Olist (um cadastro por compra).
- `customer_unique_id`: a **mesma pessoa** em compras diferentes. Necessário para medir recompra.

### Linha 10 — `NULLIF(TRIM(customer_zip_code_prefix), '') AS zip_prefix,`
Prefixo do CEP (5 dígitos). Continua **texto**, para preservar zeros à esquerda (`01310`). Também é **renomeado** para `zip_prefix`, um nome mais curto. Padronizar nomes faz parte da staging.

### Linha 11 — `COALESCE(NULLIF(LOWER(TRIM(customer_city)), ''), 'Não informado') AS city,`
De dentro para fora:
1. `TRIM` tira os espaços.
2. **`LOWER`** passa para minúsculas: `"São Paulo"` e `"SÃO PAULO"` viram `"são paulo"`. Assim a mesma cidade não aparece como duas.
3. `NULLIF(..., '')`: vazio vira NULL.
4. **`COALESCE(a, b)`** devolve **o primeiro valor não nulo** da lista. Se a cidade for NULL, vira `'Não informado'`.

**Por que preencher em vez de deixar NULL?** Num gráfico por cidade, NULL aparece como "(Em branco)" ou some. Um rótulo explícito deixa claro que o dado faltou na fonte.

### Linha 12 — `COALESCE(NULLIF(UPPER(TRIM(customer_state)), ''), 'NI') AS state`
Mesma lógica para a UF, mas com **`UPPER`** (maiúsculas), porque UF é sigla: `"sp"` vira `"SP"`. Ausente vira `'NI'` (não informado), também com 2 letras para manter o padrão. Esta é a última coluna, então **não tem vírgula** no final.

### Linha 13 — `FROM raw.customers;`
**De onde** vêm os dados: a tabela bruta carregada pelo `load.py`. O `;` termina o `CREATE TABLE ... AS SELECT`.

### Linha 14 — `ALTER TABLE staging.customers ADD PRIMARY KEY (customer_id);`
Adiciona a **chave primária**. O banco verifica, em todas as linhas:
- **unicidade:** nenhum `customer_id` repetido;
- **não nulo:** nenhum `customer_id` NULL.

Se houver violação, o comando **falha**, a exceção sobe até o `with engine.begin()` do `main.py`, e **a transação inteira é desfeita**.

**É aqui que a staging "valida".** Exemplo: se a fonte tiver o mesmo `customer_id` com duas cidades diferentes, o `DISTINCT` manteria as duas linhas (elas não são idênticas), e a PK as rejeita. O pipeline para e alguém precisa decidir qual está certa.

Bônus: a PK também cria um **índice**, que acelera os joins por `customer_id` nos próximos scripts.

### Linha 15 — `ALTER TABLE staging.customers ALTER COLUMN customer_unique_id SET NOT NULL;`
Exige que **toda** linha tenha `customer_unique_id`. Sem ele, não dá para medir recompra. Se alguma linha estiver sem, a carga falha.

### Linha 16 — *(em branco)*

---

### Bloco `staging.sellers` (linhas 17–24)

### Linha 17 — `CREATE TABLE staging.sellers AS`
CTAS para vendedores.

### Linha 18 — `SELECT DISTINCT`
Remove linhas idênticas.

### Linha 19 — `NULLIF(TRIM(seller_id), '') AS seller_id,`
ID do vendedor, sem espaços, com vazio virando NULL.

### Linha 20 — `NULLIF(TRIM(seller_zip_code_prefix), '') AS zip_prefix,`
CEP como texto, renomeado para o mesmo nome usado em clientes (`zip_prefix`). **Nomes consistentes** entre tabelas facilitam a vida de quem consulta.

### Linha 21 — `COALESCE(NULLIF(LOWER(TRIM(seller_city)), ''), 'Não informado') AS city,`
Cidade padronizada em minúsculas, com padrão para ausente. É a mesma regra de clientes, aplicada de forma consistente.

### Linha 22 — `COALESCE(NULLIF(UPPER(TRIM(seller_state)), ''), 'NI') AS state`
UF em maiúsculas, `'NI'` se ausente.

### Linha 23 — `FROM raw.sellers;`
Fonte: tabela bruta de vendedores.

### Linha 24 — `ALTER TABLE staging.sellers ADD PRIMARY KEY (seller_id);`
Um vendedor, uma linha. Valida unicidade e não nulo.

### Linha 25 — *(em branco)*

---

### Bloco `staging.category_translations` (linhas 26–31)

### Linha 26 — `CREATE TABLE staging.category_translations AS`
CTAS para a tabela de tradução de categorias.

### Linha 27 — `SELECT DISTINCT`
Remove repetidas.

### Linha 28 — `NULLIF(LOWER(TRIM(product_category_name)), '') AS category_name,`
Nome em português, **em minúsculas**. **Atenção a esse detalhe:** a mesma padronização (`LOWER(TRIM(...))`) é aplicada em `staging.products` (linha 36). Como as duas colunas serão comparadas num `JOIN` (em `03_dimensions.sql`, linha 38), elas **precisam** estar no mesmo formato. Senão, `"Beleza_Saude"` não casaria com `"beleza_saude"`.

### Linha 29 — `NULLIF(LOWER(TRIM(product_category_name_english)), '') AS category_name_en`
Nome em inglês, também padronizado.

### Linha 30 — `FROM raw.category_translations;`
Fonte: o CSV de tradução.

### Linha 31 — `ALTER TABLE staging.category_translations ADD PRIMARY KEY (category_name);`
Cada categoria em português aparece uma vez. Se a fonte tivesse duas traduções diferentes para a mesma categoria, o join posterior **duplicaria produtos**; a PK impede isso logo aqui.

### Linha 32 — *(em branco)*

---

### Bloco `staging.products` (linhas 33–38)

### Linha 33 — `CREATE TABLE staging.products AS`
CTAS para produtos.

### Linha 34 — `SELECT DISTINCT`
Remove repetidas. Como só duas colunas são selecionadas, duas linhas que diferem apenas no peso (coluna não selecionada) viram uma.

### Linha 35 — `NULLIF(TRIM(product_id), '') AS product_id,`
ID do produto.

### Linha 36 — `NULLIF(LOWER(TRIM(product_category_name)), '') AS category_name`
Categoria em minúsculas, a mesma padronização da linha 28. Aqui, vazio **continua NULL** (não recebe padrão). O rótulo "Não informada" só é aplicado na dimensão (`03_dimensions.sql`, linha 34). Na staging se mantém o dado "honesto"; o rótulo de apresentação fica na camada de consumo.

### Linha 37 — `FROM raw.products;`
Fonte. **Tratamento #1, seleção de colunas:** peso, altura, comprimento etc. existem em `raw.products` mas não são usados nas análises, então não entram. Se forem necessários um dia, estão em `raw`.

### Linha 38 — `ALTER TABLE staging.products ADD PRIMARY KEY (product_id);`
Um produto, uma linha.

### Linha 39 — *(em branco)*

---

### Bloco `staging.orders` (linhas 40–60)

### Linha 40 — `CREATE TABLE staging.orders AS`
CTAS para pedidos. Este `SELECT` usa uma CTE.

### Linha 41 — `WITH typed_orders AS (`
**CTE (Common Table Expression):** uma subconsulta **com nome** (`typed_orders`) que pode ser usada logo abaixo como se fosse uma tabela. Ela existe só durante este comando.

**Por que usar CTE aqui?** Para separar a lógica em **dois passos legíveis**: (1) tipar as colunas; (2) aplicar regras usando as colunas já tipadas. Sem a CTE, cada regra teria que repetir o cast inteiro, como `NULLIF(TRIM(order_delivered_customer_date), '')::timestamp >= NULLIF(TRIM(order_purchase_timestamp), '')::timestamp`.

### Linha 42 — `SELECT DISTINCT`
Remove pedidos repetidos idênticos.

### Linha 43 — `NULLIF(TRIM(order_id), '') AS order_id,`
ID do pedido.

### Linha 44 — `NULLIF(TRIM(customer_id), '') AS customer_id,`
Qual cadastro de cliente fez o pedido. Vai virar FK (linha 60).

### Linha 45 — `COALESCE(NULLIF(LOWER(TRIM(order_status)), ''), 'unknown') AS order_status,`
Status em minúsculas (`delivered`, `canceled`, ...). Se ausente vira `'unknown'`, e não NULL, porque o status será FK obrigatória para `dim_order_status` nas fatos (que exige `NOT NULL`).

### Linha 46 — `NULLIF(TRIM(order_purchase_timestamp), '')::timestamp AS purchased_at,`
**Tipagem.** O **`::timestamp`** é o **cast** (conversão) do PostgreSQL: transforma o texto `'2017-10-02 10:56:33'` num valor **de data e hora** de verdade. Com o tipo correto é possível subtrair datas, comparar, agrupar por mês etc.
- Se o texto não for uma data válida, o cast **falha** e a carga para. Não existe conversão silenciosa para "data errada".
- `NULLIF` antes do cast é essencial: `''::timestamp` daria erro, mas `NULL::timestamp` é simplesmente NULL.

### Linha 47 — `NULLIF(TRIM(order_delivered_customer_date), '')::timestamp AS source_delivered_at,`
Data e hora em que o cliente recebeu. O nome tem o prefixo **`source_`** porque este é o valor **como veio da fonte**, ainda não validado. A versão validada (`delivered_at`) é calculada na linha 54.

### Linha 48 — `NULLIF(TRIM(order_estimated_delivery_date), '')::date AS source_estimated_date`
Data **prometida** de entrega. Convertida para **`::date`** (só dia, sem hora), porque a promessa é um dia, não um horário. A comparação de atraso é feita por dia.

### Linha 49 — `FROM raw.orders`
Fonte da CTE.

### Linha 50 — `)`
Fecha a CTE. A partir daqui, `typed_orders` "existe" como tabela para o `SELECT` abaixo.

### Linha 51 — `SELECT`
A consulta principal, que lê da CTE.

### Linha 52 — `order_id, customer_id, order_status, purchased_at,`
Colunas que passam **sem mudança** da CTE para a tabela final.

### Linha 53 — `-- Datas impossíveis perdem elegibilidade logística. O pedido permanece contado.`
Comentário explicando a regra das duas linhas seguintes.

### Linha 54 — `CASE WHEN source_delivered_at >= purchased_at THEN source_delivered_at END AS delivered_at,`
**Regra de consistência.**
- **`CASE WHEN condição THEN valor END`** é o "if" do SQL.
- **Sem `ELSE`**, um `CASE` devolve **NULL** quando a condição é falsa.
- Leitura: *"se a entrega for depois (ou no mesmo instante) da compra, use a data de entrega; senão, NULL"*.

**Por que anular e não apagar a linha?** Uma entrega **antes** da compra é fisicamente impossível, ou seja, erro na fonte. Apagar o pedido **reduziria o total de pedidos** e a receita. Anulando só a data, o pedido continua contado em vendas, mas fica fora do cálculo de prazo (vira "Sem classificação" em `04_facts.sql`).

**Detalhe:** se `source_delivered_at` já for NULL, a comparação `NULL >= x` dá NULL (nem verdadeiro nem falso), o `WHEN` não é satisfeito e o resultado é NULL, como esperado.

### Linha 55 — `CASE WHEN source_estimated_date >= purchased_at::date THEN source_estimated_date END AS estimated_date`
Mesma lógica para a promessa: uma data prometida **anterior ao dia da compra** é inválida e vira NULL. `purchased_at::date` converte o timestamp em data para comparar dia com dia.

### Linha 56 — `FROM typed_orders;`
Lê da CTE. O `;` encerra o `CREATE TABLE ... AS`.

### Linha 57 — `ALTER TABLE staging.orders ADD PRIMARY KEY (order_id);`
Um pedido, uma linha.

### Linha 58 — `ALTER TABLE staging.orders ALTER COLUMN purchased_at SET NOT NULL;`
**Todo pedido precisa ter data de compra.** Ela é o eixo de tempo de todos os relatórios (`purchase_date` em todas as fatos). Um pedido sem data quebraria a ligação com `dim_date`, então a carga falha.

### Linha 59 — `ALTER TABLE staging.orders ALTER COLUMN customer_id SET NOT NULL;`
Todo pedido precisa ter cliente.

### Linha 60 — `ALTER TABLE staging.orders ADD FOREIGN KEY (customer_id) REFERENCES staging.customers;`
**Chave estrangeira (integridade referencial):** todo `customer_id` de pedido **precisa existir** em `staging.customers`. `REFERENCES staging.customers` sem nome de coluna significa "a chave primária de customers".

**Por que isso importa?** Um pedido "órfão" (cliente inexistente) sumiria dos relatórios por região, porque o join com clientes não o encontraria. Com a FK, isso é detectado aqui e a carga para.

**Por que `customers` foi criada antes de `orders`?** Exatamente por esta linha: a FK só pode apontar para uma tabela que já existe.

### Linha 61 — *(em branco)*

---

### Bloco `staging.order_items` (linhas 62–75)

### Linha 62 — `CREATE TABLE staging.order_items AS`
CTAS para itens de pedido.

### Linha 63 — `SELECT`
⚠️ **Repare: SEM `DISTINCT`.** É **intencional e importante**. Na Olist, cada linha de item é **uma unidade vendida**. Duas linhas "iguais" podem ser duas unidades reais. Um `DISTINCT` aqui **apagaria receita**. A unicidade é garantida pela PK composta (linha 72), que usa a posição do item (`order_item_id`).

### Linha 64 — `NULLIF(TRIM(order_id), '') AS order_id,`
Pedido ao qual o item pertence.

### Linha 65 — `NULLIF(TRIM(order_item_id), '')::integer AS order_item_id,`
A **posição** do item dentro do pedido (1, 2, 3...). Convertida para **`::integer`** (número inteiro), o que permite ordenar numericamente (como texto, `"10"` viria antes de `"2"`).

### Linha 66 — `NULLIF(TRIM(product_id), '') AS product_id,`
Qual produto. Vai virar FK (linha 74).

### Linha 67 — `NULLIF(TRIM(seller_id), '') AS seller_id,`
Qual vendedor. Vai virar FK (linha 75).

### Linha 68 — `NULLIF(TRIM(shipping_limit_date), '')::timestamp AS shipping_limit_at,`
Prazo limite para o vendedor despachar, convertido para data e hora. O sufixo `_at` é a convenção do projeto para timestamps; `_date` é para datas.

### Linha 69 — `NULLIF(TRIM(price), '')::numeric(14, 2) AS item_price,`
**Dinheiro.** `numeric(14, 2)` é um **decimal exato**: até 14 dígitos no total, 2 depois da vírgula (até 999.999.999.999,99).

**Por que nunca `float` para dinheiro?** `float` usa representação binária e não representa exatamente valores como 0,10. Em Python, `0.1 + 0.2 == 0.30000000000000004`. Somando 112 mil preços, os erros se acumulam e o total não bate com a contabilidade. `numeric` soma centavo por centavo. É isso que permite ao teste `test_financial_reconciliation` exigir **diferença zero**.

Aqui o CSV é lido como texto e convertido direto para decimal, sem passar por float em momento nenhum. Esse é o motivo do `dtype=str` em `extract.py`.

### Linha 70 — `NULLIF(TRIM(freight_value), '')::numeric(14, 2) AS freight_value`
Frete do item, também decimal exato.

### Linha 71 — `FROM raw.order_items;`
Fonte.

### Linha 72 — `ALTER TABLE staging.order_items ADD PRIMARY KEY (order_id, order_item_id);`
**Chave primária composta:** a **combinação** das duas colunas é única. O item 1 do pedido A é diferente do item 1 do pedido B. Nenhuma das duas colunas sozinha identifica a linha.

### Linha 73 — `ALTER TABLE staging.order_items ADD FOREIGN KEY (order_id) REFERENCES staging.orders;`
Todo item pertence a um pedido existente.

### Linha 74 — `ALTER TABLE staging.order_items ADD FOREIGN KEY (product_id) REFERENCES staging.products;`
Todo item é de um produto existente.

### Linha 75 — `ALTER TABLE staging.order_items ADD FOREIGN KEY (seller_id) REFERENCES staging.sellers;`
Todo item é de um vendedor existente.

### Linha 76 — *(em branco)*

---

### Bloco `staging.payments` (linhas 77–86)

### Linha 77 — `CREATE TABLE staging.payments AS`
CTAS para pagamentos.

### Linha 78 — `SELECT`
**Também sem `DISTINCT`**, pelo mesmo motivo dos itens: dois pagamentos iguais podem ser reais, e apagar um mudaria o total pago.

### Linha 79 — `NULLIF(TRIM(order_id), '') AS order_id,`
Pedido pago.

### Linha 80 — `NULLIF(TRIM(payment_sequential), '')::integer AS payment_sequence,`
Número sequencial do pagamento no pedido (1, 2, ...). Um pedido pode ser pago com cartão + voucher, por exemplo. Inteiro e renomeado para `payment_sequence`.

### Linha 81 — `COALESCE(NULLIF(LOWER(TRIM(payment_type)), ''), 'unknown') AS payment_type,`
Meio de pagamento (`credit_card`, `boleto`, `voucher`, `debit_card`), em minúsculas, `'unknown'` se ausente.

### Linha 82 — `NULLIF(TRIM(payment_installments), '')::integer AS installments,`
Número de parcelas, inteiro.

### Linha 83 — `NULLIF(TRIM(payment_value), '')::numeric(14, 2) AS payment_value`
Valor pago, decimal exato.

### Linha 84 — `FROM raw.payments;`
Fonte.

### Linha 85 — `ALTER TABLE staging.payments ADD PRIMARY KEY (order_id, payment_sequence);`
PK composta: o pagamento N do pedido X é único.

### Linha 86 — `ALTER TABLE staging.payments ADD FOREIGN KEY (order_id) REFERENCES staging.orders;`
Todo pagamento pertence a um pedido existente.

### Linha 87 — *(em branco)*

---

### Bloco `staging.reviews` (linhas 88–106): deduplicação com regra de negócio

**O problema:** a fonte tem **99.224 linhas** de avaliação, mas só **98.673 pedidos distintos** avaliados. Alguns pedidos têm mais de uma avaliação. Para a análise "atraso × nota", queremos **uma nota por pedido**. Precisamos de uma regra para escolher qual.

### Linha 88 — `CREATE TABLE staging.reviews AS`
CTAS para avaliações.

### Linha 89 — `WITH typed_reviews AS (`
CTE: primeiro tipar, depois escolher. Mesmo raciocínio dos pedidos.

### Linha 90 — `SELECT DISTINCT`
Remove linhas totalmente idênticas antes da escolha.

### Linha 91 — `NULLIF(TRIM(order_id), '') AS order_id,`
Pedido avaliado.

### Linha 92 — `NULLIF(TRIM(review_id), '') AS review_id,`
ID da avaliação.

### Linha 93 — `NULLIF(TRIM(review_score), '')::integer AS review_score,`
Nota de 1 a 5, como inteiro (permite média e comparação `<= 2`).

### Linha 94 — `NULLIF(TRIM(review_creation_date), '')::date AS review_created_date,`
Dia em que a pesquisa de avaliação foi criada.

### Linha 95 — `NULLIF(TRIM(review_answer_timestamp), '')::timestamp AS answered_at`
Data e hora em que o cliente respondeu.

### Linha 96 — `FROM raw.reviews`
Fonte. Repare que os campos de texto do comentário (`review_comment_title`, `review_comment_message`) **não são selecionados**: ficam em `raw`.

### Linha 97 — `)`
Fecha a CTE.

### Linha 98 — `-- Uma nota por pedido. A resposta mais recente prevalece e o desempate é estável.`
Comentário que resume a regra de escolha.

### Linha 99 — `SELECT DISTINCT ON (order_id)`
**`DISTINCT ON (coluna)`** é um recurso **exclusivo do PostgreSQL**: devolve **uma linha por valor distinto de `order_id`**, mais precisamente **a primeira linha de cada grupo segundo o `ORDER BY`** (linhas 103–104). Em outros bancos, o mesmo efeito se obtém com `ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY ...) = 1`.

### Linha 100 — `order_id, review_id, review_score, review_created_date,`
Colunas mantidas como estão.

### Linha 101 — `CASE WHEN answered_at::date >= review_created_date THEN answered_at END AS answered_at`
Regra de consistência: uma resposta **antes** da criação da pesquisa é impossível, então a data vira NULL (sem apagar a avaliação). `answered_at::date` compara só o dia.

### Linha 102 — `FROM typed_reviews`
Lê da CTE.

### Linha 103 — `ORDER BY order_id, typed_reviews.answered_at DESC NULLS LAST, review_created_date DESC NULLS LAST,`
Define **qual linha é a "primeira"** de cada pedido, e portanto a escolhida:
1. **`order_id`**: obrigatório vir primeiro; o `ORDER BY` de um `DISTINCT ON` precisa começar pelas mesmas colunas.
2. **`answered_at DESC`**: resposta **mais recente** primeiro (`DESC` = decrescente). A última opinião do cliente prevalece.
3. **`NULLS LAST`**: sem isso, em ordem `DESC` o PostgreSQL coloca os **NULL primeiro**, e escolheria justamente a avaliação **sem data**. `NULLS LAST` empurra os nulos para o fim.
4. **`review_created_date DESC NULLS LAST`**: se duas respostas tiverem o mesmo horário, desempata pela criação mais recente.

**Por que `typed_reviews.answered_at` com o nome da tabela?** Porque a linha 101 criou um alias de saída também chamado `answered_at` (a versão corrigida). Escrevendo `typed_reviews.answered_at`, fica explícito que a ordenação usa a coluna **original** da CTE.

### Linha 104 — `review_id, review_score;`
**Desempate final:** se tudo acima empatar, ordena por `review_id` e depois por `review_score` (ambos crescentes).

**Por que isso é tão importante?** Sem um desempate **total**, quando duas linhas empatam em todos os critérios, o PostgreSQL pode escolher qualquer uma, e **cada execução poderia escolher diferente**. O pipeline deixaria de ser **determinístico**, e o teste de idempotência falharia de vez em quando. Esse detalhe distingue um pipeline confiável.

O `;` termina o `CREATE TABLE ... AS`.

### Linha 105 — `ALTER TABLE staging.reviews ADD PRIMARY KEY (order_id);`
Confirma a regra: **uma avaliação por pedido**. Se a deduplicação tivesse falhado, a PK pegaria.

### Linha 106 — `ALTER TABLE staging.reviews ADD FOREIGN KEY (order_id) REFERENCES staging.orders;`
Toda avaliação é de um pedido existente.

---

## Ordem de criação das tabelas, e por quê

```
customers ─┐
sellers ───┼──────────────┐
category_translations     │
products ──┼──────────┐   │
           ▼          │   │
        orders (FK → customers)
           ▼          ▼   ▼
        order_items (FK → orders, products, sellers)
        payments    (FK → orders)
        reviews     (FK → orders)
```
Uma FK só pode apontar para tabela que já existe. Por isso as "mães" vêm antes das "filhas".

---

## Resumo para defender

| Pergunta | Resposta |
|---|---|
| O que a staging faz? | Tipa, padroniza, trata nulos, aplica regras de consistência e valida chaves |
| Por que tabelas e não views? | Views não aceitam PK/FK, e as restrições são a validação |
| Por que não há `DISTINCT` em itens e pagamentos? | Linhas iguais podem ser unidades ou pagamentos reais; quem garante a unicidade é a PK composta |
| Por que anular datas impossíveis em vez de apagar o pedido? | Para não distorcer contagens e receita; o pedido só sai das métricas de prazo |
| Como escolhe uma avaliação por pedido? | `DISTINCT ON` com resposta mais recente e desempate total, para o resultado ser determinístico |
| Por que `numeric(14,2)`? | Decimal exato; `float` acumula erros de arredondamento em somas de dinheiro |
| O que acontece com um ID duplicado na fonte? | O `ADD PRIMARY KEY` falha, a transação é desfeita e o banco fica como estava |

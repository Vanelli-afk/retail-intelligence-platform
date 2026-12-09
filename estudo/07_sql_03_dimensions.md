# `sql/03_dimensions.sql` — linha a linha

## Contexto antes do código

### Esta é a etapa **T**, parte 2: modelagem dimensional, as **dimensões** (camada Gold)

**Quando roda:** `main.py` linha 28, depois da staging e antes das fatos.
**O que entra:** `staging.*` (dados limpos).
**O que sai:** 5 tabelas `warehouse.dim_*`.

### O que é modelagem dimensional (Kimball)
É uma forma de organizar dados **para análise** (e não para o sistema que registra as vendas). Divide as tabelas em dois papéis:

| Papel | Responde | Exemplo | Características |
|---|---|---|---|
| **Fato** | "O que aconteceu, e quanto?" | um item vendido por R$ 58,90 | muitas linhas, colunas numéricas, chaves para dimensões |
| **Dimensão** | "Quem? O quê? Onde? Quando?" | o produto, o cliente, o dia | poucas linhas, colunas descritivas usadas em filtros e eixos |

O desenho que surge, com a fato no centro e as dimensões em volta, se chama **modelo estrela** (*star schema*):

```
              dim_date
                 │
dim_customers ── fact_order_items ── dim_products
                 │         │
        dim_order_status  dim_sellers
```

**Por que não usar as tabelas da staging direto?** A staging é **normalizada** (parecida com a fonte: a tradução de categoria está numa tabela separada, a região não existe). O modelo estrela é **desnormalizado de propósito**: dimensões "largas" com tudo que um analista quer filtrar já pronto (região, categoria traduzida, ano-mês). Isso significa **menos joins** nas consultas, regras de negócio **definidas uma vez** e um modelo que o Power BI entende nativamente.

### Por que as dimensões são criadas antes das fatos?
As fatos (`04_facts.sql`) têm `REFERENCES warehouse.dim_...` (chaves estrangeiras). Uma FK só pode apontar para uma tabela existente.

### `CREATE TABLE` explícito + `INSERT`, em vez de CTAS
Na staging usamos `CREATE TABLE ... AS SELECT`. Aqui, primeiro se **declara a tabela com tipos e restrições** e depois se insere. **Por quê?** O warehouse é a **interface pública** do projeto: o que o Power BI e os analistas consomem. Declarar o *schema* explicitamente funciona como um **contrato** documentado no código, e as restrições valem desde o primeiro `INSERT`.

---

## Linha a linha

### Linha 1 — `-- Reconstrói somente as tabelas gerenciadas. Dependências externas impedem o DROP.`
Comentário com duas informações:
1. Só as tabelas listadas são apagadas, não o schema inteiro.
2. Se alguém criou algo **fora do projeto** que dependa dessas tabelas (por exemplo, uma view própria), o `DROP` **falha** em vez de apagar o objeto dessa pessoa. Isso acontece porque **não** foi usado `CASCADE`, decisão consciente: é melhor falhar do que destruir trabalho alheio.

### Linha 2 — `DROP TABLE IF EXISTS warehouse.fact_order_items, warehouse.fact_payments,`
Apaga as **fatos** primeiro. Continua na linha 3.

**Por que as fatos estão sendo apagadas no arquivo de dimensões?** Porque as fatos têm FK **para** as dimensões. O PostgreSQL não deixa apagar uma tabela (dimensão) enquanto outras (fatos) a referenciam. Então, para recriar as dimensões, as fatos precisam sair antes. O `04_facts.sql`, por isso, **não tem** `DROP`: quando ele roda, as fatos já foram apagadas aqui.

### Linha 3 — `warehouse.fact_reviews, warehouse.fact_deliveries;`
Restante das fatos. `;` encerra o primeiro `DROP`.

### Linha 4 — `DROP TABLE IF EXISTS warehouse.dim_customers, warehouse.dim_products,`
Agora, sem fatos apontando para elas, as dimensões podem ser apagadas.

### Linha 5 — `warehouse.dim_sellers, warehouse.dim_date, warehouse.dim_order_status;`
Restante das dimensões. Fim do segundo `DROP`.

**Conceito:** isso é **full refresh**. O warehouse inteiro é reconstruído a cada execução. Simples e idempotente. A alternativa, **carga incremental** (só inserir ou atualizar o que mudou), compensa com volumes grandes, mas é muito mais complexa.

### Linha 6 — *(em branco)*

---

### `dim_customers` (linhas 7–25): quem comprou e onde

### Linha 7 — `CREATE TABLE warehouse.dim_customers (`
Declara a tabela. Entre parênteses vem a lista de colunas, no formato `nome tipo restrições`.

### Linha 8 — `customer_id text PRIMARY KEY,`
- **`text`**: tipo texto.
- **`PRIMARY KEY`** declarada **na própria coluna** (forma curta). Única e não nula.
- É a coluna que as fatos vão referenciar.

### Linha 9 — `customer_unique_id text NOT NULL,`
Identificador da **pessoa**. **`NOT NULL`**: obrigatório. Note que **não é único** nesta tabela: a mesma pessoa pode ter vários `customer_id` (um por pedido).

### Linha 10 — `zip_prefix text,`
CEP. Sem `NOT NULL`: pode faltar.

### Linha 11 — `city text NOT NULL,`
Cidade. Obrigatória, o que é garantido porque a staging já preencheu ausentes com "Não informado".

### Linha 12 — `state text NOT NULL,`
UF, obrigatória (ausente já virou "NI").

### Linha 13 — `region text NOT NULL`
Região. **Não existe na fonte**: é **derivada** no `INSERT` abaixo. Última coluna, sem vírgula.

### Linha 14 — `);`
Fecha a declaração da tabela.

### Linha 15 — `INSERT INTO warehouse.dim_customers`
Insere linhas na tabela. **Sem lista de colunas** depois do nome: os valores do `SELECT` são encaixados **pela posição**, na ordem da declaração (`customer_id`, `customer_unique_id`, `zip_prefix`, `city`, `state`, `region`). Por isso a ordem no `SELECT` precisa ser exatamente essa.

### Linha 16 — `SELECT customer_id, customer_unique_id, zip_prefix, city, state,`
As 5 primeiras colunas vêm direto da staging, nas posições 1 a 5.

### Linha 17 — `CASE`
Começa a expressão que calcula a 6ª coluna (`region`). Esta forma é o **CASE "pesquisado"**: cada `WHEN` tem sua própria condição, avaliada **de cima para baixo**; o primeiro verdadeiro vence.

### Linha 18 — `WHEN state IN ('AC', 'AP', 'AM', 'PA', 'RO', 'RR', 'TO') THEN 'Norte'`
**`state IN (lista)`** é verdadeiro se `state` for **igual a algum** valor da lista. Equivale a `state = 'AC' OR state = 'AP' OR ...`. As 7 UFs da região Norte viram `'Norte'`.

### Linha 19 — `WHEN state IN ('AL', 'BA', 'CE', 'MA', 'PB', 'PE', 'PI', 'RN', 'SE') THEN 'Nordeste'`
As 9 UFs do Nordeste.

### Linha 20 — `WHEN state IN ('DF', 'GO', 'MT', 'MS') THEN 'Centro-Oeste'`
As 3 UFs mais o DF do Centro-Oeste.

### Linha 21 — `WHEN state IN ('ES', 'MG', 'RJ', 'SP') THEN 'Sudeste'`
As 4 do Sudeste.

### Linha 22 — `WHEN state IN ('PR', 'RS', 'SC') THEN 'Sul'`
As 3 do Sul.

### Linha 23 — `ELSE 'Não informada'`
Qualquer outro valor (por exemplo `'NI'`, de UF ausente) cai aqui. Como existe `ELSE`, o resultado **nunca é NULL**, o que respeita o `NOT NULL` da linha 13.

### Linha 24 — `END`
Fecha o `CASE`. O valor resultante é a 6ª coluna, `region`.

**Conceito, enriquecimento:** a regra "UF → região" é aplicada **uma vez**, no warehouse. Sem isso, cada relatório, cada analista e cada medida DAX teria que reimplementar a mesma regra, e alguém erraria. Esse é o princípio da **fonte única da verdade**.

### Linha 25 — `FROM staging.customers;`
Fonte: clientes já limpos.

### Linha 26 — *(em branco)*

---

### `dim_products` (linhas 27–38): o que foi vendido

### Linha 27 — `CREATE TABLE warehouse.dim_products (`
Declara a dimensão de produtos.

### Linha 28 — `product_id text PRIMARY KEY,`
Chave do produto.

### Linha 29 — `category_name text NOT NULL,`
Categoria em português, obrigatória (ausente vira "Não informada" no insert).

### Linha 30 — `category_name_en text`
Categoria em inglês, **opcional**: nem toda categoria tem tradução.

### Linha 31 — `);`
Fecha a declaração.

### Linha 32 — `INSERT INTO warehouse.dim_products`
Insere por posição: `product_id`, `category_name`, `category_name_en`.

### Linha 33 — `SELECT products.product_id,`
`products.` é o **alias** da tabela `staging.products` (definido na linha 36). Prefixar a coluna com o alias deixa claro de qual tabela ela vem, o que é essencial quando há join e duas tabelas têm colunas com o mesmo nome (aqui, `category_name` existe nas duas).

### Linha 34 — `COALESCE(products.category_name, 'Não informada'),`
Se o produto não tem categoria (NULL na staging), vira `'Não informada'`. Aqui, na camada de apresentação, o rótulo é aplicado; na staging o dado ficou NULL (honesto).

### Linha 35 — `translations.category_name_en`
A tradução em inglês, vinda da tabela juntada. Se não houver tradução, NULL.

### Linha 36 — `FROM staging.products AS products`
Tabela principal, com o alias `products`. (O alias tem o mesmo nome da tabela sem o schema; é só para escrever menos.)

### Linha 37 — `LEFT JOIN staging.category_translations AS translations`
**Junta** cada produto com sua tradução.

**`LEFT JOIN` × `INNER JOIN`, a decisão crítica desta linha:**
| Tipo | Produto **sem** tradução correspondente |
|---|---|
| `INNER JOIN` | **some** do resultado ❌ |
| `LEFT JOIN` | **permanece**, com `category_name_en = NULL` ✅ |

O `LEFT` mantém **todas** as linhas da tabela da **esquerda** (`products`). Com `INNER`, produtos sem tradução desapareceriam da dimensão, a FK das fatos falharia (ou, sem FK, as vendas desses produtos sumiriam dos relatórios). **Escolher o tipo de join é decidir se você aceita perder linhas.**

**Conceito, desnormalização:** a tradução estava em outra tabela; agora está na mesma linha do produto. No modelo estrela, dimensões são "achatadas" assim.

### Linha 38 — `ON products.category_name = translations.category_name;`
**Condição do join:** casa as linhas em que o nome da categoria é igual. Funciona porque as duas colunas foram padronizadas com `LOWER(TRIM(...))` na staging.

Note também: como `category_translations.category_name` é PK (única), cada produto casa com **no máximo uma** tradução. O join **não duplica** produtos.

### Linha 39 — *(em branco)*

---

### `dim_sellers` (linhas 40–47): quem vendeu

### Linha 40 — `CREATE TABLE warehouse.dim_sellers (`
Declara a dimensão de vendedores.

### Linha 41 — `seller_id text PRIMARY KEY,`
Chave do vendedor.

### Linha 42 — `zip_prefix text,`
CEP, opcional.

### Linha 43 — `city text NOT NULL,`
Cidade do vendedor (origem do envio).

### Linha 44 — `state text NOT NULL`
UF do vendedor.

### Linha 45 — `);`
Fecha.

### Linha 46 — `INSERT INTO warehouse.dim_sellers`
Insere.

### Linha 47 — `SELECT seller_id, zip_prefix, city, state FROM staging.sellers;`
Cópia direta da staging. **Por que ter uma dimensão igual à staging?** Por **consistência de arquitetura**: o Power BI e as análises leem **só** do `warehouse`. Se um dia for preciso enriquecer vendedores (com região, por exemplo), o lugar já existe.

### Linha 48 — *(em branco)*

---

### `dim_date` (linhas 49–65): quando, a dimensão de calendário

### Linha 49 — `CREATE TABLE warehouse.dim_date (`
Declara a dimensão de datas.

### Linha 50 — `calendar_date date PRIMARY KEY,`
Um dia do calendário, tipo `date`. É a chave que as fatos referenciam via `purchase_date`.

### Linha 51 — `calendar_year integer NOT NULL,`
Ano (2016, 2017, 2018).

### Linha 52 — `month_number integer NOT NULL,`
Mês de 1 a 12.

### Linha 53 — `year_month text NOT NULL`
Ano-mês como texto `'2017-03'`. **Por que esse formato?** A **ordem alfabética coincide com a cronológica**: `'2017-02' < '2017-10' < '2018-01'`. Com `'fev/2017'`, a ordem alfabética embaralharia os meses nos gráficos.

### Linha 54 — `);`
Fecha.

### Linha 55 — `INSERT INTO warehouse.dim_date`
Insere.

### Linha 56 — `SELECT`
As colunas vêm de uma série gerada (linhas 61–65), e não de uma tabela.

### Linha 57 — `day::date,`
`day` é a coluna da série gerada (um `timestamp`, como `2016-01-01 00:00:00`). **`::date`** descarta a hora, e o resultado vai para `calendar_date`.

### Linha 58 — `EXTRACT(YEAR FROM day)::integer,`
**`EXTRACT(campo FROM data)`** tira uma parte da data. Aqui, o ano. No PostgreSQL moderno, `EXTRACT` devolve `numeric`; o `::integer` converte para o tipo declarado na linha 51.

### Linha 59 — `EXTRACT(MONTH FROM day)::integer,`
O mês (1–12).

### Linha 60 — `TO_CHAR(day, 'YYYY-MM')`
**`TO_CHAR(data, formato)`** formata a data como texto. `'YYYY-MM'` = ano com 4 dígitos, hífen, mês com 2 dígitos: `'2017-03'`.

### Linha 61 — `FROM GENERATE_SERIES(`
**`GENERATE_SERIES(início, fim, passo)`** é uma função do PostgreSQL que **gera linhas**: uma para cada valor do início ao fim, andando de `passo` em `passo`. Aqui ela cria um calendário sem precisar de nenhuma tabela.

### Linha 62 — `(SELECT DATE_TRUNC('year', MIN(purchased_at)) FROM staging.orders),`
**Início da série.** De dentro para fora:
- **`MIN(purchased_at)`**: a data da **primeira compra** (setembro de 2016).
- **`DATE_TRUNC('year', ...)`**: "trunca" para o **início do ano**, ou seja, `2016-01-01 00:00:00`.
- Entre parênteses, isso é uma **subconsulta escalar**: um `SELECT` que devolve um único valor e pode ser usado como argumento.

### Linha 63 — `(SELECT DATE_TRUNC('year', MAX(purchased_at)) + INTERVAL '1 year - 1 day' FROM staging.orders),`
**Fim da série.**
- `MAX(purchased_at)` é a última compra (outubro de 2018).
- `DATE_TRUNC('year', ...)` dá `2018-01-01`.
- **`+ INTERVAL '1 year - 1 day'`** soma um ano e tira um dia: `2018-12-31`.

**Por que anos completos, e não só do primeiro ao último dia de compra?** (1) O Power BI, para "Marcar como tabela de datas", exige um calendário **contínuo** que cubra anos inteiros. (2) Inteligência de tempo (acumulado no ano, comparação com o ano anterior) funciona melhor com anos completos.

**Por que calcular a partir dos dados, e não escrever `'2016-01-01'` fixo?** Se a fonte ganhar dados de 2019, o calendário se ajusta sozinho.

### Linha 64 — `INTERVAL '1 day'`
**Passo da série:** um dia. Resultado: 1.096 linhas (366 dias de 2016, que é bissexto, mais 365 de 2017 e 365 de 2018).

### Linha 65 — `) AS calendar(day);`
Fecha o `GENERATE_SERIES` e dá **nome** ao resultado: a "tabela" se chama `calendar` e sua única coluna se chama `day`. É por isso que as linhas 57–60 usam `day`.

**Por que uma dimensão de datas, em vez de usar a data da fato direto?**
1. **Dias sem venda aparecem.** Gráficos não "pulam" datas.
2. **Atributos prontos:** ano, mês, ano-mês, sem recalcular em toda consulta.
3. **Exigência do Power BI** para funções de inteligência de tempo.
4. **Uma única dimensão de tempo** para filtrar as 4 fatos ao mesmo tempo.

### Linha 66 — *(em branco)*

---

### `dim_order_status` (linhas 67–84): a situação do pedido

### Linha 67 — `CREATE TABLE warehouse.dim_order_status (`
Declara a dimensão de status.

### Linha 68 — `order_status text PRIMARY KEY,`
O código técnico vindo da fonte (`delivered`, `canceled`...). É a chave que as fatos referenciam.

### Linha 69 — `status_label text NOT NULL`
O rótulo em português para exibir nos relatórios.

### Linha 70 — `);`
Fecha.

### Linha 71 — `INSERT INTO warehouse.dim_order_status`
Insere.

### Linha 72 — `SELECT DISTINCT order_status,`
**Um status por linha**, a partir dos status que **realmente existem** nos pedidos. `DISTINCT` é necessário porque `staging.orders` tem ~99 mil linhas, mas só 8 status distintos.

**Por que gerar a partir dos dados em vez de uma lista fixa?** Se a fonte trouxer um status novo, ele entra automaticamente (com rótulo "Desconhecido"). Com uma lista fixa, as fatos com esse status falhariam na FK.

### Linha 73 — `CASE order_status`
Esta é a outra forma do `CASE`, o **CASE "simples"**: compara **uma expressão** (`order_status`) com cada valor dos `WHEN`. Equivale a `CASE WHEN order_status = 'delivered' THEN ...`.

### Linha 74 — `WHEN 'delivered' THEN 'Entregue'`
### Linha 75 — `WHEN 'canceled' THEN 'Cancelado'`
### Linha 76 — `WHEN 'shipped' THEN 'Despachado'`
### Linha 77 — `WHEN 'unavailable' THEN 'Indisponível'`
### Linha 78 — `WHEN 'invoiced' THEN 'Faturado'`
### Linha 79 — `WHEN 'processing' THEN 'Em processamento'`
### Linha 80 — `WHEN 'approved' THEN 'Aprovado'`
### Linha 81 — `WHEN 'created' THEN 'Criado'`
Linhas 74–81: a **tradução** de cada um dos 8 códigos conhecidos da Olist para português. Funcionam como um "dicionário" dentro do SQL.

### Linha 82 — `ELSE 'Desconhecido'`
Qualquer código não previsto (incluindo o `'unknown'` criado na staging para status ausente). Garante o `NOT NULL` da linha 69.

### Linha 83 — `END`
Fecha o `CASE`. O resultado vai para `status_label`.

### Linha 84 — `FROM staging.orders;`
Fonte: os pedidos da staging.

**Por que uma dimensão só para status?** (1) As medidas filtram por `dim_order_status[order_status] = "delivered"` no DAX, e o filtro em dimensão é o padrão do modelo estrela. (2) O rótulo em português fica num lugar só. (3) Um segmentador de status no Power BI filtra as 4 fatos de uma vez.

---

## Resumo para defender

| Dimensão | Grão (1 linha =) | Valor que agrega |
|---|---|---|
| `dim_customers` | cadastro de cliente por pedido | **região** derivada da UF |
| `dim_products` | produto | categoria **traduzida** (desnormalização via LEFT JOIN) |
| `dim_sellers` | vendedor | consistência de arquitetura |
| `dim_date` | dia | calendário **contínuo**, ano, mês, ano-mês |
| `dim_order_status` | status | **rótulo** em português |

- **Por que apagar as fatos neste arquivo?** As FKs das fatos impedem apagar as dimensões.
- **Por que não `CASCADE`?** Para não destruir objetos externos sem aviso.
- **O que este projeto não tem: SCD.** Se um cliente mudar de cidade, o full refresh sobrescreve. Uma *Slowly Changing Dimension tipo 2* guardaria as versões com datas de validade. É uma boa evolução para citar.

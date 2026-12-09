# `tests/test_data_quality.py` — linha a linha

## Contexto antes do código

### Etapa: **qualidade de dados** (Data Quality)
Os testes não fazem parte do ELT, mas são o que torna o ELT **confiável**. Eles respondem: *"como você sabe que os números estão certos?"*

### Que tipo de teste é este
| Tipo | O que testa | Este arquivo? |
|---|---|---|
| **Unitário** | uma função isolada, sem banco nem arquivos | só `test_missing_source_files` |
| **Integração** | várias partes juntas: arquivos + Python + banco + SQL | **todos os outros** |
| **Qualidade de dados** | se o **dado** resultante obedece às regras | **todos os outros** |

Os testes rodam o **pipeline real**, com os **CSVs reais**, num **PostgreSQL real**, e depois fazem perguntas ao banco.

### As 6 dimensões de qualidade de dados cobertas
| Dimensão | Pergunta | Teste |
|---|---|---|
| **Unicidade** | existe linha duplicada? | `test_no_duplicate_primary_keys` |
| **Completude** | falta valor obrigatório? | `test_required_fields` |
| **Validade** | os valores estão na faixa permitida? | `test_no_negative_money`, `test_date_and_delivery_rules` |
| **Integridade referencial** | toda chave aponta para algo que existe? | `test_fact_relationships` |
| **Cobertura** (completude de volume) | alguma linha se perdeu no caminho? | `test_source_row_coverage` |
| **Exatidão** | os totais batem com a fonte? | `test_financial_reconciliation` |
| (+) **Idempotência** | rodar de novo muda alguma coisa? | `test_pipeline_is_idempotent` |

### Como rodar
```bash
.venv/bin/python -m pytest -v
```
- **`-m pytest`** e não só `pytest`: com `-m`, a pasta atual (raiz do projeto) entra no caminho de busca de módulos, e as linhas 8–10 (`from pipeline...`) funcionam. Sem isso, o pytest colocaria só a pasta `tests/` no caminho e `import pipeline` falharia.
- **`-v`** (*verbose*): mostra o nome e o resultado de cada teste.
- ⚠️ Os testes **recarregam o banco configurado no `.env`**. Use um banco só para o projeto.
- Para usar CSVs de outra pasta: `OLIST_DATA_DIR=/outra/pasta .venv/bin/python -m pytest -v`.

### Como o pytest encontra os testes
- Arquivos que começam com `test_` (`test_data_quality.py`).
- Dentro deles, funções que começam com `test_`. As funções auxiliares (`read_count`, `read_csv_rows`, `warehouse_snapshot`) **não** começam com `test_`, então não são executadas como teste.
- **`assert condição`**: se a condição for falsa, o teste **falha** e o pytest mostra os valores envolvidos.
- Os testes rodam **na ordem em que aparecem** no arquivo.

---

## Linha a linha

### Linha 1 — `import csv`
Módulo **padrão** para ler CSV. **Por que não usar o Pandas aqui também?** Para ter um **controle independente**. Se o teste usasse o mesmo leitor do pipeline e o Pandas tivesse um bug na leitura, o teste herdaria o mesmo erro e passaria sem perceber. Lendo por outro caminho, a comparação é honesta.

### Linha 2 — `import os`
Para ler a variável de ambiente `OLIST_DATA_DIR` (linha 13).

### Linha 3 — `from decimal import Decimal`
**`Decimal`** é o tipo de **número decimal exato** do Python, o equivalente ao `numeric` do PostgreSQL. Usado na reconciliação financeira (linhas 160–169) para somar centavos sem erros de ponto flutuante.

### Linha 4 — `from pathlib import Path`
Para montar caminhos (linha 13).

### Linha 5 — *(em branco)*
Separa a biblioteca padrão da de terceiros.

### Linha 6 — `import pytest`
O framework de testes. Usado no decorator `@pytest.fixture` (linha 28) e no `pytest.raises` (linha 51).

### Linha 7 — *(em branco)*
Separa terceiros dos módulos do projeto.

### Linha 8 — `from pipeline.database import PROJECT_DIR, open_engine`
Reusa a **mesma** conexão e a mesma raiz do pipeline. Os testes conectam ao banco exatamente como o pipeline conecta.

### Linha 9 — `from pipeline.extract import CSV_FILES, extract_csvs`
- `CSV_FILES`: a lista oficial de fontes. Os testes de cobertura iteram sobre ela; adicionando uma fonte nova ao pipeline, ela passa a ser testada automaticamente.
- `extract_csvs`: para o teste de arquivo ausente.

### Linha 10 — `from pipeline.main import run_pipeline`
A função que roda o pipeline inteiro. É **importar** `main.py` que faz o `if __name__ == "__main__"` (linha 62 dele) ser necessário: sem ele, este import dispararia o CLI.

### Linhas 11 e 12 — *(em branco)*
PEP 8.

### Linha 13 — `DATA_DIR = Path(os.environ.get("OLIST_DATA_DIR", PROJECT_DIR / "data"))`
Pasta dos CSVs para os testes:
- **`os.environ.get("OLIST_DATA_DIR", padrão)`**: se a variável de ambiente `OLIST_DATA_DIR` existir, usa o valor dela; senão, `PROJECT_DIR / "data"`.
- **`Path(...)`**: garante que seja um `Path` (a variável de ambiente vem como texto).

É o equivalente, nos testes, ao `--data-dir` do pipeline. **Usado em:** linhas 33, 45 e 194.

### Linha 14 — `PRIMARY_KEYS = {`
Dicionário: **tabela do warehouse → coluna(s) da chave primária**, escritas como texto SQL. Usado em dois lugares: no teste de duplicatas (linha 56) e na foto de idempotência (linha 183, como lista das 9 tabelas).

### Linha 15 — `"dim_customers": "customer_id",`
### Linha 16 — `"dim_products": "product_id",`
### Linha 17 — `"dim_sellers": "seller_id",`
### Linha 18 — `"dim_date": "calendar_date",`
### Linha 19 — `"dim_order_status": "order_status",`
Linhas 15–19: as 5 dimensões e suas PKs de uma coluna.

### Linha 20 — `"fact_deliveries": "order_id",`
Grão de pedido: PK simples.

### Linha 21 — `"fact_order_items": "order_id, order_item_id",`
PK **composta**, escrita como `"col1, col2"` para encaixar direto no SQL `SELECT order_id, order_item_id ... GROUP BY order_id, order_item_id`.

### Linha 22 — `"fact_payments": "order_id, payment_sequence",`
PK composta de pagamentos.

### Linha 23 — `"fact_reviews": "order_id",`
Uma avaliação por pedido.

### Linha 24 — `}`
Fecha o dicionário.

### Linha 25 — `FACTS = ["fact_deliveries", "fact_order_items", "fact_payments", "fact_reviews"]`
Lista das 4 fatos, usada no teste de relacionamentos (linha 100).

### Linhas 26 e 27 — *(em branco)*
PEP 8.

### Linha 28 — `@pytest.fixture(scope="module")`
**Decorator** que transforma a função abaixo numa **fixture**.

**O que é uma fixture?** Uma **preparação compartilhada**. Todo teste que declarar um parâmetro chamado `loaded_engine` recebe automaticamente o que a fixture fornece. O pytest liga as coisas **pelo nome do parâmetro**.

**`scope="module"`**: a fixture roda **uma vez para o arquivo inteiro**, e não uma vez por teste. Sem isso, o pipeline (que leva dezenas de segundos) rodaria 8 vezes.

### Linha 29 — `def loaded_engine():`
O nome da fixture. Significa "uma engine com o banco **já carregado**".

### Linha 30 — `# Os testes de integração recarregam o banco de desenvolvimento com os CSVs reais.`
Comentário de alerta: esta fixture **apaga e recria** as tabelas do banco configurado.

### Linha 31 — `engine = open_engine()`
Cria a engine com a mesma configuração do pipeline (`.env`/terminal).

### Linha 32 — `try:`
Garante a limpeza do `finally` (linha 35), mesmo se o pipeline falhar.

### Linha 33 — `run_pipeline(engine, DATA_DIR)`
**Roda o pipeline completo** (extração, carga, staging, dimensões, fatos). Depois desta linha, o banco está no estado que os testes vão examinar. Se esta linha falhar, todos os testes que usam a fixture são marcados como **erro**.

### Linha 34 — `yield engine`
**`yield`** divide a fixture em duas metades:
- **Antes do `yield`** = *setup* (preparação): roda antes do primeiro teste que pedir a fixture.
- **O valor do `yield`** é o que os testes recebem no parâmetro `loaded_engine`.
- **Depois do `yield`** = *teardown* (limpeza): roda depois que **todos** os testes do módulo terminaram.

### Linha 35 — `finally:`
O bloco abaixo roda sempre: depois dos testes, ou se o pipeline falhar.

### Linha 36 — `engine.dispose()`
Fecha as conexões. É a limpeza.

### Linhas 37 e 38 — *(em branco)*
PEP 8.

### Linha 39 — `def read_count(engine, query):`
**Função auxiliar** (não é teste, pois não começa com `test_`): executa uma consulta que devolve **um único valor** e retorna esse valor. Apesar do nome "count", serve para qualquer valor único (também é usada para `SUM`).

### Linha 40 — `with engine.connect() as connection:`
Abre uma conexão só de leitura; ela é devolvida ao pool ao sair do bloco.

### Linha 41 — `return connection.exec_driver_sql(query).scalar_one()`
- **`exec_driver_sql(query)`**: executa o SQL.
- **`.scalar_one()`**: devolve **o único valor da única linha**. Se vierem zero linhas ou mais de uma, levanta um erro. Isso também é uma **checagem**: a consulta precisa devolver exatamente um valor.
- O tipo do valor depende da coluna: `COUNT` devolve `int`; `SUM` de `numeric` devolve `Decimal`.

### Linhas 42 e 43 — *(em branco)*
PEP 8.

### Linha 44 — `def read_csv_rows(table):`
Função auxiliar que **lê um CSV linha por linha**, direto do arquivo. Recebe o nome lógico da tabela (`"orders"`, `"payments"`...).

### Linha 45 — `path = DATA_DIR / CSV_FILES[table]`
Descobre o arquivo: `CSV_FILES["orders"]` dá `"olist_orders_dataset.csv"`, junto com a pasta.

### Linha 46 — `with path.open(encoding="utf-8-sig", newline="") as csv_file:`
Abre o arquivo para leitura:
- **`encoding="utf-8-sig"`**: o mesmo do extract (aceita BOM).
- **`newline=""`**: recomendação **oficial** da documentação do módulo `csv`. Deixa o leitor de CSV cuidar das quebras de linha. Isso importa porque **comentários de avaliação têm quebras de linha dentro das aspas**. Contar linhas do arquivo com `wc -l` daria um número **errado**; o `csv` entende que aquela quebra faz parte do campo.
- O `with` fecha o arquivo automaticamente no fim.

### Linha 47 — `yield from csv.DictReader(csv_file)`
- **`csv.DictReader`** lê o CSV e devolve cada linha como um **dicionário**: `{"order_id": "abc", "order_status": "delivered", ...}`, com as chaves vindas do cabeçalho.
- **`yield from`** transforma `read_csv_rows` num **gerador**: entrega **uma linha de cada vez** para quem está percorrendo, sem carregar o arquivo inteiro na memória.

### Linhas 48 e 49 — *(em branco)*
PEP 8.

---

### Teste 1: arquivos ausentes

### Linha 50 — `def test_missing_source_files(tmp_path):`
Primeiro teste. Recebe **`tmp_path`**, uma fixture **embutida do pytest** que cria uma **pasta temporária vazia e única** para o teste (e a apaga depois). Ele **não** pede `loaded_engine`; por isso roda **sem banco**, é o único teste unitário do arquivo.

### Linha 51 — `with pytest.raises(FileNotFoundError, match="olist_orders_dataset.csv"):`
**`pytest.raises`** inverte a lógica: o teste **passa** se o bloco abaixo **levantar** a exceção indicada, e **falha** se não levantar.
- **`FileNotFoundError`**: o tipo de erro esperado.
- **`match="..."`**: a mensagem do erro tem que **conter** esse texto (é uma busca por expressão regular). Isso confere que a mensagem **diz qual arquivo** está faltando.

### Linha 52 — `extract_csvs(tmp_path)`
Chama o Extract com a pasta vazia. Como nenhum dos 8 arquivos existe, `extract.py` linha 26 deve levantar `FileNotFoundError` listando todos, inclusive `olist_orders_dataset.csv`.

### Linhas 53 e 54 — *(em branco)*

---

### Teste 2: unicidade das chaves

### Linha 55 — `def test_no_duplicate_primary_keys(loaded_engine):`
Pede `loaded_engine`, então este é o **primeiro** teste a disparar a fixture, e é aqui que o pipeline roda.

**"Mas as tabelas têm PRIMARY KEY, isso não é redundante?"** O teste garante que, se alguém um dia **remover** uma PK do SQL, a duplicação seria pega mesmo assim. O teste verifica o **resultado**, não a implementação.

### Linha 56 — `for table, keys in PRIMARY_KEYS.items():`
Percorre as 9 tabelas. `table` = nome, `keys` = coluna(s) da chave.

### Linha 57 — `query = f"""`
Começa uma **f-string de várias linhas** (aspas triplas). `{keys}` e `{table}` serão substituídos.

### Linha 58 — `SELECT COUNT(*) FROM (`
Consulta externa: **conta quantos grupos duplicados** a subconsulta encontrou.

### Linha 59 — `SELECT {keys} FROM warehouse.{table}`
Subconsulta: seleciona a(s) coluna(s) da chave. Exemplo: `SELECT order_id, order_item_id FROM warehouse.fact_order_items`.

### Linha 60 — `GROUP BY {keys} HAVING COUNT(*) > 1`
Agrupa por chave e **mantém só os grupos com mais de uma linha**, ou seja, as chaves repetidas. Este é o **padrão clássico de detecção de duplicatas** em SQL.

### Linha 61 — `) AS duplicate_keys`
Fecha a subconsulta e dá um nome a ela. No PostgreSQL, toda subconsulta no `FROM` precisa de um alias.

### Linha 62 — `"""`
Fecha a f-string.

### Linha 63 — `assert read_count(loaded_engine, query) == 0, table`
- Exige **zero** grupos duplicados.
- **`, table`** é a **mensagem do assert**: se falhar, o pytest mostra o nome da tabela com problema. Sem isso, você saberia só que "algum" teste do laço falhou.

**Sobre SQL injection:** montar SQL com f-string é perigoso quando o valor vem de um usuário. Aqui os valores vêm de **constantes do próprio código** (`PRIMARY_KEYS`), então não há risco.

### Linhas 64 e 65 — *(em branco)*

---

### Teste 3: campos obrigatórios (completude)

### Linha 66 — `def test_required_fields(loaded_engine):`
Verifica que as colunas essenciais **não estão vazias nem nulas**.

### Linha 67 — `columns_by_table = {`
Dicionário **tabela → lista de colunas obrigatórias**.

### Linha 68 — `"dim_customers": ["customer_id", "customer_unique_id", "region"],`
Clientes: chave, pessoa (para recompra) e região (para análises).

### Linha 69 — `"dim_products": ["product_id", "category_name"],`
Produtos: chave e categoria.

### Linha 70 — `"dim_sellers": ["seller_id", "state"],`
Vendedores: chave e UF.

### Linha 71 — `"dim_date": ["calendar_date", "year_month"],`
Calendário: data e ano-mês (usado nos eixos).

### Linha 72 — `"dim_order_status": ["order_status", "status_label"],`
Status: código e rótulo.

### Linha 73 — `"fact_deliveries": ["order_id", "customer_unique_id", "purchased_at", "delivery_class"],`
Pedidos: chave, pessoa, data de compra e classe de entrega.

### Linha 74 — `"fact_order_items": ["order_id", "order_item_id", "item_price", "freight_value"],`
Itens: chave composta e valores.

### Linha 75 — `"fact_payments": ["order_id", "payment_sequence", "payment_type", "payment_value"],`
Pagamentos: chave, tipo e valor.

### Linha 76 — `"fact_reviews": ["order_id", "review_id", "review_score", "delivery_class"],`
Avaliações: chave, nota e classe.

### Linha 77 — `}`
Fecha.

### Linha 78 — `for table, columns in columns_by_table.items():`
Percorre as 9 tabelas.

### Linha 79 — `checks = [f"({column} IS NULL OR TRIM({column}::text) = '')" for column in columns]`
**List comprehension** que gera **uma condição SQL por coluna**. Para `["customer_id", "region"]`:
```
["(customer_id IS NULL OR TRIM(customer_id::text) = '')",
 "(region IS NULL OR TRIM(region::text) = '')"]
```
- **`IS NULL`**: pega ausentes.
- **`TRIM(coluna::text) = ''`**: pega texto vazio ou só com espaços. O **`::text`** converte colunas numéricas e de data para texto, para que o `TRIM` funcione em qualquer tipo.

### Linha 80 — `condition = " OR ".join(checks)`
Junta as condições com `OR`: a linha é problemática se **qualquer** coluna estiver vazia.

### Linha 81 — `query = f"SELECT COUNT(*) FROM warehouse.{table} WHERE {condition}"`
Monta a consulta: conta linhas com algum campo obrigatório vazio.

### Linha 82 — `assert read_count(loaded_engine, query) == 0, table`
Exige zero, e mostra a tabela se falhar.

### Linhas 83 e 84 — *(em branco)*

---

### Teste 4: dinheiro não negativo (validade)

### Linha 85 — `def test_no_negative_money(loaded_engine):`
Valores monetários nunca podem ser negativos.

### Linha 86 — `assert read_count(loaded_engine, """`
Primeira verificação. O SQL é uma string de aspas triplas **sem `f`** (não há nada a substituir).

### Linha 87 — `SELECT COUNT(*) FROM warehouse.fact_order_items WHERE item_price < 0 OR freight_value < 0`
Conta itens com preço **ou** frete negativo.

### Linha 88 — `""") == 0`
Fecha a string e exige zero.

### Linha 89 — `assert read_count(loaded_engine, """`
Segunda verificação.

### Linha 90 — `SELECT COUNT(*) FROM warehouse.fact_payments WHERE payment_value < 0`
Pagamentos negativos.

### Linha 91 — `""") == 0`
Exige zero.

### Linhas 92 e 93 — *(em branco)*

---

### Teste 5: integridade referencial

### Linha 94 — `def test_fact_relationships(loaded_engine):`
Verifica que **toda chave estrangeira das fatos aponta para algo que existe**, ou seja, não há "órfãos".

### Linha 95 — `common_links = [`
Lista das ligações que **todas** as fatos têm. Cada item é uma tupla de 3 elementos: `(coluna na fato, tabela referenciada, coluna na tabela referenciada)`.

### Linha 96 — `("customer_id", "dim_customers", "customer_id"),`
Fato → clientes.

### Linha 97 — `("purchase_date", "dim_date", "calendar_date"),`
Fato → calendário. Nomes diferentes nos dois lados, por isso a tupla tem 3 elementos e não 2.

### Linha 98 — `("order_status", "dim_order_status", "order_status"),`
Fato → status.

### Linha 99 — `]`
Fecha a lista.

### Linha 100 — `for fact in FACTS:`
Percorre as 4 fatos.

### Linha 101 — `links = common_links.copy()`
**Copia** a lista comum. **Por que `.copy()` é essencial?** As linhas 103 e 106 **adicionam** itens a `links`. Sem a cópia, `links` e `common_links` seriam **a mesma lista na memória**; os itens adicionados para `fact_order_items` "vazariam" para as fatos seguintes, que passariam a ser testadas contra `product_id`, coluna que elas não têm. Em Python, `a = b` **não copia** uma lista, só cria outro nome para ela.

### Linha 102 — `if fact == "fact_order_items":`
Só a fato de itens tem produto e vendedor.

### Linha 103 — `links.extend([("product_id", "dim_products", "product_id"),`
**`.extend(lista)`** adiciona **vários** itens de uma vez (diferente de `.append`, que adiciona um). Primeiro item: item → produto.

### Linha 104 — `("seller_id", "dim_sellers", "seller_id")])`
Segundo item: item → vendedor. Fecha a lista e o `extend`.

### Linha 105 — `if fact != "fact_deliveries":`
Para as 3 fatos que **não** são a de pedidos...

### Linha 106 — `links.append(("order_id", "fact_deliveries", "order_id"))`
... verifica também que **todo `order_id` existe em `fact_deliveries`**. Ou seja, nenhum item, pagamento ou avaliação de um pedido inexistente. (Repare nos parênteses duplos: o externo é do `append`, o interno cria a tupla.)

### Linha 107 — `for foreign_key, reference, key in links:`
Percorre cada ligação, desempacotando a tupla nos três nomes.

### Linha 108 — `query = f"""`
Monta a consulta de "órfãos".

### Linha 109 — `SELECT COUNT(*) FROM warehouse.{fact} AS fact`
Parte da fato.

### Linha 110 — `LEFT JOIN warehouse.{reference} AS reference`
**`LEFT JOIN`** com a tabela referenciada: mantém **todas** as linhas da fato, mesmo as que não encontram par.

### Linha 111 — `ON reference.{key} = fact.{foreign_key}`
Condição de ligação.

### Linha 112 — `WHERE reference.{key} IS NULL`
**O padrão "anti-join":** depois de um `LEFT JOIN`, as linhas **sem par** têm as colunas da direita **NULL**. Filtrar por `IS NULL` encontra exatamente os **órfãos**. É a forma padrão de responder "quais linhas de A **não** existem em B?".

### Linha 113 — `"""`
Fecha a string.

### Linha 114 — `assert read_count(loaded_engine, query) == 0, (fact, foreign_key)`
Exige zero órfãos. A mensagem de erro é uma **tupla** com a fato e a coluna, como `('fact_payments', 'order_id')`, apontando exatamente a ligação quebrada.

### Linhas 115 e 116 — *(em branco)*

---

### Teste 6: regras de datas e de entrega (validade e regra de negócio)

### Linha 117 — `def test_date_and_delivery_rules(loaded_engine):`
Verifica que as regras de negócio foram aplicadas corretamente.

### Linha 118 — `assert read_count(loaded_engine, """`
Primeira verificação, em `fact_deliveries`: conta linhas que violam **qualquer** regra abaixo (cada `OR` é uma regra).

### Linha 119 — `SELECT COUNT(*) FROM warehouse.fact_deliveries`
Na fato de pedidos.

### Linha 120 — `WHERE delivered_at < purchased_at OR estimated_date < purchase_date`
**Regra 1:** entrega antes da compra. **Regra 2:** promessa antes do dia da compra. A staging deveria ter anulado ambos os casos.

### Linha 121 — `OR purchase_date <> purchased_at::date OR delivery_days < 0`
**Regra 3:** `purchase_date` tem que ser o dia de `purchased_at` (coerência entre as duas colunas). **Regra 4:** sem prazo negativo.

### Linha 122 — `OR delivery_days IS DISTINCT FROM CASE WHEN order_status = 'delivered'`
**Regra 5:** **recalcula** `delivery_days` do zero, com a regra oficial, e compara com o valor gravado.

**`IS DISTINCT FROM`** é um "diferente de" **que entende NULL**:
| A | B | `A <> B` | `A IS DISTINCT FROM B` |
|---|---|---|---|
| 5 | 5 | falso | falso |
| 5 | 7 | verdadeiro | verdadeiro |
| NULL | NULL | **NULL** (ignorado pelo WHERE) | **falso** ✅ |
| 5 | NULL | **NULL** (ignorado) | **verdadeiro** ✅ |

Com `<>`, um pedido que deveria ter prazo mas está NULL passaria despercebido. Com `IS DISTINCT FROM`, é pego.

### Linha 123 — `THEN delivered_at::date - purchase_date END`
Fim da regra recalculada: dias entre entrega e compra, só para entregues.

### Linha 124 — `OR delivery_class <> CASE`
**Regra 6:** recalcula a classe de entrega com a **mesma lógica** de `04_facts.sql` e compara com a gravada.

### Linha 125 — `WHEN order_status <> 'delivered' OR delivered_at IS NULL OR estimated_date IS NULL`
Não classificável...

### Linha 126 — `THEN 'Sem classificação'`
... vira "Sem classificação".

### Linha 127 — `WHEN delivered_at::date > estimated_date THEN 'Atrasado'`
Entregue depois do dia prometido: "Atrasado".

### Linha 128 — `ELSE 'No prazo'`
Senão, "No prazo".

### Linha 129 — `END`
Fecha o `CASE`.

**Por que reimplementar a regra no teste?** É uma **especificação independente**: se alguém alterar a regra em `04_facts.sql` sem querer (trocar `>` por `>=`, por exemplo), o teste falha. Mudar a regra passa a exigir uma decisão consciente nos dois lugares.

### Linha 130 — `""") == 0`
Exige zero violações.

### Linha 131 — `assert read_count(loaded_engine, """`
Segunda verificação, em avaliações.

### Linha 132 — `SELECT COUNT(*) FROM warehouse.fact_reviews`
Na fato de avaliações.

### Linha 133 — `WHERE answered_at::date < review_created_date OR review_score NOT BETWEEN 1 AND 5`
Resposta antes da criação da pesquisa, ou nota fora de 1–5.

### Linha 134 — `""") == 0`
Exige zero.

### Linhas 135 e 136 — *(em branco)*

---

### Teste 7: cobertura (nenhuma linha perdida)

### Linha 137 — `def test_source_row_coverage(loaded_engine):`
Confere as **contagens** em cada etapa: CSV → raw → warehouse.

### Linha 138 — `for table in CSV_FILES:`
Percorrer um dicionário diretamente percorre suas **chaves**: `"orders"`, `"customers"`, ... (as 8).

### Linha 139 — `expected_rows = sum(1 for row in read_csv_rows(table))`
**Conta as linhas do CSV** usando o leitor independente. `(1 for row in ...)` é uma **expressão geradora** que produz um `1` por linha, e `sum` soma tudo. É uma forma de contar sem carregar o arquivo na memória.

### Linha 140 — `assert read_count(loaded_engine, f"SELECT COUNT(*) FROM raw.{table}") == expected_rows`
**Primeiro controle:** `raw` tem **exatamente** o mesmo número de linhas do CSV. Prova que o Extract + Load não perdeu nem duplicou nada.

### Linha 141 — `pairs = {`
Dicionário: **tabela raw → (fato correspondente, o que contar na raw)**.

### Linha 142 — `"orders": ("fact_deliveries", "order_id"),`
Pedidos: `COUNT(order_id)` na raw deve ser igual às linhas de `fact_deliveries`. (`COUNT(coluna)` ignora nulos.)

### Linha 143 — `"order_items": ("fact_order_items", "*"),`
Itens: `COUNT(*)`. **Toda** linha de item deve chegar à fato, sem perda nem duplicação.

### Linha 144 — `"payments": ("fact_payments", "*"),`
Pagamentos: idem.

### Linha 145 — `"reviews": ("fact_reviews", "DISTINCT order_id"),`
Avaliações: aqui a expectativa é **`COUNT(DISTINCT order_id)`**, e não o total de linhas, porque a staging escolheu **uma avaliação por pedido** de propósito. É o teste que documenta a deduplicação (99.224 linhas viram 98.673 pedidos).

### Linha 146 — `}`
Fecha.

### Linha 147 — `for raw_table, (fact, field) in pairs.items():`
Desempacotamento **aninhado**: cada item é `("orders", ("fact_deliveries", "order_id"))`; os parênteses `(fact, field)` desempacotam a tupla interna.

### Linha 148 — `expected = read_count(loaded_engine, f"SELECT COUNT({field}) FROM raw.{raw_table}")`
Quantas linhas **deveriam** chegar. Com `field = "*"` vira `COUNT(*)`; com `"DISTINCT order_id"` vira `COUNT(DISTINCT order_id)`.

### Linha 149 — `actual = read_count(loaded_engine, f"SELECT COUNT(*) FROM warehouse.{fact}")`
Quantas **chegaram** à fato.

### Linha 150 — `assert actual == expected, fact`
Têm que ser iguais. **Este teste pega os INNER JOINs que perdem linhas**: se um join em `04_facts.sql` descartasse registros, `actual < expected`.

### Linhas 151 e 152 — *(em branco)*

---

### Teste 8: reconciliação financeira (exatidão)

**O teste mais importante para um time de negócio.** Recalcula os totais em dinheiro **direto dos CSVs**, em Python, e exige que o warehouse bata **ao centavo**.

### Linha 153 — `def test_financial_reconciliation(loaded_engine):`
Define o teste.

### Linha 154 — `# Decimal soma centavos sem erros de ponto flutuante. O CSV é o controle independente.`
Resume as duas ideias: aritmética exata e fonte independente.

### Linha 155 — `delivered_ids = set()`
Cria um **conjunto** vazio. Um `set` guarda valores **sem repetição** e responde "está dentro?" (`in`) muito rápido, mesmo com 96 mil itens. Vai guardar os IDs dos pedidos entregues.

### Linha 156 — `for row in read_csv_rows("orders"):`
Percorre o CSV de pedidos, uma linha (dicionário) por vez.

### Linha 157 — `if row["order_status"].strip().lower() == "delivered":`
Reproduz a **mesma normalização** do SQL (`LOWER(TRIM(...))`) para decidir se o pedido foi entregue.

### Linha 158 — `delivered_ids.add(row["order_id"].strip())`
Guarda o ID (sem espaços) no conjunto.

### Linha 159 — *(em branco)*
Separa a coleta dos IDs das somas.

### Linha 160 — `source_merchandise = Decimal("0")`
Acumulador do **preço de todos os itens**. Começa em `Decimal("0")`; **passar texto** para o `Decimal` é o certo (`Decimal(0.1)`, a partir de um float, já herdaria a imprecisão).

### Linha 161 — `source_freight = Decimal("0")`
Acumulador do frete.

### Linha 162 — `source_gmv = Decimal("0")`
Acumulador do GMV (preço só de pedidos entregues).

### Linha 163 — `for row in read_csv_rows("order_items"):`
Percorre os itens.

### Linha 164 — `price = Decimal(row["price"])`
Converte o preço (texto, como `"58.90"`) direto para `Decimal` exato.

### Linha 165 — `source_merchandise += price`
Soma ao total geral. `+=` é "some e guarde no mesmo nome".

### Linha 166 — `source_freight += Decimal(row["freight_value"])`
Soma o frete.

### Linha 167 — `if row["order_id"].strip() in delivered_ids:`
Se o item é de um pedido entregue (consulta rápida no `set`)...

### Linha 168 — `source_gmv += price`
... entra no GMV.

### Linha 169 — `source_payments = sum(Decimal(row["payment_value"]) for row in read_csv_rows("payments"))`
Total dos pagamentos, numa linha só: expressão geradora de `Decimal`s dentro do `sum`. (O `sum` começa em `0` inteiro, e `0 + Decimal` dá `Decimal`, então o resultado continua exato.)

### Linha 170 — `controls = [`
Lista de **controles**: pares `(consulta no warehouse, valor esperado calculado do CSV)`.

### Linha 171 — `("SELECT SUM(item_price) FROM warehouse.fact_order_items", source_merchandise),`
Preço de todos os itens: R$ 13.591.643,70.

### Linha 172 — `("SELECT SUM(freight_value) FROM warehouse.fact_order_items", source_freight),`
Frete total: R$ 2.251.909,54.

### Linha 173 — `("SELECT SUM(item_price) FROM warehouse.fact_order_items WHERE order_status = 'delivered'", source_gmv),`
GMV: R$ 13.221.498,11. Este controle valida também a **regra de negócio** (filtro de entregues), e não só a cópia dos valores.

### Linha 174 — `("SELECT SUM(payment_value) FROM warehouse.fact_payments", source_payments),`
Pagamentos: R$ 16.008.872,12.

### Linha 175 — `]`
Fecha a lista.

### Linha 176 — `for query, expected in controls:`
Percorre os 4 controles.

### Linha 177 — `assert read_count(loaded_engine, query) == expected, query`
Compara **com `==` exato**. Funciona porque os dois lados são `Decimal`: o `SUM` de uma coluna `numeric` volta do psycopg como `Decimal`. Com `float`, seria preciso uma tolerância (`abs(a - b) < 0.01`), e erros pequenos passariam despercebidos. Se falhar, a mensagem mostra a consulta.

### Linhas 178 e 179 — *(em branco)*

---

### Função auxiliar e teste 9: idempotência

### Linha 180 — `def warehouse_snapshot(engine):`
Função auxiliar que tira uma **"foto"** do warehouse: para cada tabela, o número de linhas e uma **impressão digital** do conteúdo.

### Linha 181 — `snapshot = {}`
Dicionário: tabela → (contagem, soma dos hashes).

### Linha 182 — `with engine.connect() as connection:`
Uma conexão para todas as 9 consultas.

### Linha 183 — `for table in PRIMARY_KEYS:`
Percorre as **chaves** do dicionário, que são os nomes das 9 tabelas do warehouse. (O dicionário é reaproveitado só como lista de tabelas.)

### Linha 184 — `query = f"""`
Monta a consulta.

### Linha 185 — `SELECT COUNT(*), SUM(HASHTEXTEXTENDED(rows::text, 0))`
A técnica:
- **`rows::text`**: `rows` é o alias da tabela (linha 186). No PostgreSQL, usar o **alias da tabela como valor** representa **a linha inteira**. O cast `::text` transforma a linha em texto, como `(abc123,1,2017-10-02,...)`. Qualquer mudança em **qualquer coluna** muda esse texto.
- **`HASHTEXTEXTENDED(texto, 0)`**: função interna do PostgreSQL que gera um **hash** de 64 bits do texto (o `0` é a "semente"). Textos diferentes geram, na prática, números diferentes.
- **`SUM(...)`**: soma os hashes de todas as linhas. A soma **não depende da ordem** das linhas, o que é ótimo, porque tabelas SQL não têm ordem garantida. (Como a soma de inteiros de 64 bits pode passar do limite, o PostgreSQL devolve o `SUM` de `bigint` como `numeric`, sem estouro.)
- **`COUNT(*)`**: o número de linhas.

O par (contagem, soma de hashes) funciona como um **checksum** da tabela inteira.

### Linha 186 — `FROM warehouse.{table} AS rows`
A tabela, com o alias `rows`, que é usado na linha 185.

### Linha 187 — `"""`
Fecha a string.

### Linha 188 — `snapshot[table] = tuple(connection.exec_driver_sql(query).one())`
- **`.one()`**: devolve a única linha do resultado (erro se não for exatamente uma).
- **`tuple(...)`**: converte a linha em tupla, como `(99441, Decimal('123...'))`, para comparar facilmente com `==`.

### Linha 189 — `return snapshot`
Devolve a foto: `{"dim_customers": (99441, ...), ..., "fact_reviews": (98673, ...)}`.

### Linhas 190 e 191 — *(em branco)*

### Linha 192 — `def test_pipeline_is_idempotent(loaded_engine):`
Último teste. **Idempotência:** rodar o pipeline de novo, com a mesma entrada, tem que produzir **exatamente** o mesmo resultado.

### Linha 193 — `before = warehouse_snapshot(loaded_engine)`
Foto **antes**, do estado deixado pela fixture.

### Linha 194 — `run_pipeline(loaded_engine, DATA_DIR)`
Roda o pipeline **uma segunda vez**, com os mesmos CSVs.

### Linha 195 — `assert warehouse_snapshot(loaded_engine) == before`
Foto **depois**, e compara. Comparar dicionários com `==` confere **todas** as 9 tabelas, contagem e hash.

**O que este teste pegaria:**
| Bug | Efeito na foto |
|---|---|
| Carga com `append` em vez de `replace` | contagem dobra |
| `DISTINCT ON` sem desempate total | uma avaliação diferente escolhida, o hash muda |
| Coluna calculada com `NOW()` (data atual) | o hash muda a cada execução |
| Tabela não apagada antes de recriar | erro ou duplicação |

---

## Resumo para defender

| Pergunta | Resposta |
|---|---|
| Como você sabe que os números estão certos? | Reconciliação ao centavo com os CSVs, lidos por um caminho independente do pipeline |
| Por que ler o CSV com `csv` e não com Pandas? | Controle independente; um bug do leitor não contamina o teste |
| Por que `Decimal`? | Aritmética exata; permite comparar com `==` sem tolerância |
| Por que testar PK se a tabela já tem PK? | O teste valida o resultado; se a restrição for removida, ele ainda pega |
| O que é um anti-join? | `LEFT JOIN` + `WHERE direita IS NULL`: encontra registros sem correspondência |
| Como testa idempotência? | Foto (contagem + soma de hashes da linha inteira) antes e depois de rodar de novo |
| Ponto fraco? | Os testes usam o mesmo banco de desenvolvimento. O ideal seria um banco efêmero só para testes (um container criado e destruído a cada execução) |

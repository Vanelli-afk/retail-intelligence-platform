# `pipeline/load.py` — linha a linha

## Contexto antes do código

### Esta é a etapa **L**, de *Load*

**Carregar** é **gravar no destino** o que foi extraído. O destino aqui é o schema **`raw`** do PostgreSQL.

**O que "ser o L num ELT" implica:**
- **Carrega sem transformar.** Os DataFrames chegam do Extract como texto e são gravados como texto (coluna `TEXT`). Nada é convertido, filtrado ou juntado.
- **Cria uma "zona de pouso"** (*landing zone*). A camada `raw` é uma **cópia fiel da fonte dentro do banco**. Em arquiteturas "medallion", ela se chama **Bronze**.

**Por que manter uma cópia bruta?**
1. **Auditoria:** se um número do relatório parecer estranho, você consulta `raw` e vê exatamente o que veio do arquivo.
2. **Reprocessamento:** se uma regra de limpeza mudar, você reroda o SQL a partir de `raw`, sem precisar da fonte original.
3. **Transformar perto dos dados:** com o dado já no banco, o PostgreSQL faz conversões e joins com eficiência. Essa é a vantagem central do **ELT** sobre o ETL.

### ELT × ETL, de forma concreta
```
ETL:  CSV ──► Python converte, limpa, junta ──► banco (só o resultado final)
ELT:  CSV ──► banco (cru, em raw) ──► SQL converte, limpa, junta dentro do banco
                 ▲ este arquivo
```

### Por que um arquivo separado?
- **Responsabilidade única:** só este arquivo sabe *como gravar* no banco. Se você trocasse o `to_sql` por algo mais rápido (como o comando `COPY` do PostgreSQL), mudaria só aqui.
- **Não controla a transação:** ele **recebe** uma conexão pronta em vez de abrir uma. Quem decide onde a transação começa e termina é o orquestrador (`main.py`). Isso permite que a carga e o SQL de transformação façam parte da **mesma transação**, explicada abaixo.

### Onde ele se conecta
```
main.py linha 6:   from pipeline.load import load_raw_tables
main.py linha 19:  tables = extract_csvs(data_dir)         ← o E produz tables
main.py linha 22:  with engine.begin() as connection:      ← transação aberta
main.py linha 25:      01_create_schemas.sql               ← garante que o schema raw existe
main.py linha 26:      load_raw_tables(connection, tables) ← ESTE ARQUIVO
main.py linha 27:      02_staging.sql                      ← o T começa lendo raw.*
```

---

## Linha a linha

### Linha 1 — `from sqlalchemy import Text`
Importa **`Text`** do SQLAlchemy. É a representação, em Python, do **tipo de coluna `TEXT`** do SQL: texto de tamanho ilimitado. Usado na linha 13 para forçar todas as colunas a esse tipo.

**Por que não deixar o Pandas escolher?** Mesmo com `dtype=str` no Extract, o `to_sql` poderia escolher tipos por conta própria. Declarar `Text()` deixa explícito: *a camada raw é toda texto*.

### Linhas 2 e 3 — *(em branco)*
Duas linhas antes da função (PEP 8).

### Linha 4 — `def load_raw_tables(connection, tables):`
Define a função de carga, com **dois parâmetros**:

| Parâmetro | O que é | De onde vem |
|---|---|---|
| `connection` | Uma **conexão SQLAlchemy já dentro de uma transação aberta** | `main.py` linha 22: `with engine.begin() as connection:` |
| `tables` | O dicionário `{"orders": DataFrame, ...}` | `main.py` linha 19: resultado de `extract_csvs` |

A função **não tem `return`**: devolve `None`. O efeito dela é colateral, gravar no banco.

**Por que receber `connection` e não `engine`?** Esta é a decisão de projeto mais importante do arquivo. Com uma **engine**, o `to_sql` abriria sua **própria** conexão e faria **seu próprio** commit. Aí, se o `02_staging.sql` falhasse depois, o `raw` já estaria substituído e o rollback não alcançaria a carga. Recebendo a **conexão da transação**, a carga e o SQL ficam no mesmo "tudo ou nada": se qualquer passo falhar, até as tabelas `raw` voltam ao estado anterior.

### Linha 5 — `for table_name, frame in tables.items():`
Percorre o dicionário recebido. **`.items()`** devolve pares `(chave, valor)`, e cada par é desempacotado em:
- `table_name` → `"orders"`, `"customers"`, ... (o nome da tabela a criar)
- `frame` → o DataFrame correspondente

São 8 voltas, uma por tabela. O bloco das linhas 6–16 roda em cada uma.

### Linha 6 — `# Mantém as colunas como texto. Os tipos analíticos são definidos em SQL.`
Comentário explicando **por que** tudo é `TEXT`: a responsabilidade de tipar é do SQL de staging.

### Linha 7 — `frame.to_sql(`
**`to_sql`** é um método do DataFrame que **grava a tabela num banco SQL**. Por baixo, ele faz:
1. Se a tabela já existir e `if_exists="replace"`: `DROP TABLE raw.orders`.
2. `CREATE TABLE raw.orders (order_id TEXT, customer_id TEXT, ...)`, com uma coluna para cada coluna do DataFrame.
3. `INSERT INTO raw.orders VALUES (...)` em lotes, com todas as linhas.

Os argumentos vêm nas linhas 8–14.

### Linha 8 — `name=table_name,`
O **nome da tabela** no banco. Vem da chave de `CSV_FILES` (em `extract.py`): `"orders"`, `"order_items"` etc.

### Linha 9 — `con=connection,`
**Com que conexão gravar.** É a conexão transacional recebida como parâmetro. Quando a conexão já está numa transação, o Pandas (2.x) **participa dela**, sem abrir outra e sem fazer commit próprio. O commit só acontece quando o `with engine.begin()` do `main.py` termina com sucesso.

### Linha 10 — `schema="raw",`
**Em qual schema** criar a tabela. O resultado é `raw.orders`, e não `public.orders` (o schema padrão do PostgreSQL). O schema `raw` foi criado um passo antes, por `01_create_schemas.sql` (`main.py` linha 25). Por isso **a ordem no `main.py` importa**: inverter as linhas 25 e 26 faria a carga falhar com "schema raw does not exist".

### Linha 11 — `if_exists="replace",`
**O que fazer se a tabela já existir.** As opções do Pandas são:
| Opção | Comportamento |
|---|---|
| `"fail"` (padrão) | dá erro |
| `"append"` | adiciona as linhas às existentes |
| `"replace"` | **apaga a tabela e recria** |

**Por que `replace`?** Porque o projeto faz **full refresh**: cada carga é uma "fotografia" completa da fonte. Com `append`, rodar o pipeline duas vezes **duplicaria** todas as linhas, quebrando a **idempotência** (rodar N vezes = rodar 1 vez). Com `replace`, a segunda execução produz exatamente o mesmo estado da primeira. O teste `test_pipeline_is_idempotent` comprova isso.

**E se der erro no meio?** Como o `DROP` e o `CREATE` acontecem dentro da transação, e o PostgreSQL desfaz até comandos de estrutura (DDL transacional), um erro restaura a tabela antiga.

### Linha 12 — `index=False,`
Todo DataFrame tem um **índice**, a numeração das linhas (0, 1, 2, ...). Por padrão o `to_sql` gravaria esse índice como uma coluna extra chamada `index`. Ela não existe na fonte e não tem significado, então **`index=False`** evita essa coluna. Assim `raw` fica idêntico ao CSV.

### Linha 13 — `dtype=Text(),`
Define o **tipo SQL das colunas**. Passando **um único tipo** (e não um dicionário por coluna), o Pandas aplica `TEXT` a **todas** as colunas. Resultado: `raw.order_items.price` é `TEXT` com o valor `"58.90"`, exatamente como no arquivo.

### Linha 14 — `chunksize=5000,`
Grava em **lotes de 5.000 linhas** por vez, em vez de montar um único `INSERT` com 112 mil linhas. Isso limita o uso de memória e o tamanho de cada comando enviado ao banco. Com `order_items` (112.650 linhas), são cerca de 23 lotes.

### Linha 15 — `)`
Fecha a chamada de `to_sql`. Neste ponto a tabela `raw.<nome>` existe **dentro da transação**. Ela ainda não é visível para outras conexões, porque só fica visível depois do commit.

### Linha 16 — `print(f"raw.{table_name}: {len(frame):,} linhas")`
Mostra o progresso no terminal. Detalhes:
- **`len(frame)`**: número de linhas do DataFrame.
- **`:,`** dentro das chaves da f-string é um **especificador de formato**: separa milhares com vírgula. `99441` vira `99,441`. (É o padrão do Python, em estilo americano.)
- Exemplo de saída: `raw.orders: 99,441 linhas`.

**Por que imprimir?** É **observabilidade** mínima: quem roda o pipeline vê o que foi carregado e quantas linhas. Num projeto maior, isso seria um `logging.info(...)` com data, hora e nível.

---

## Resumo para defender

| Pergunta | Resposta |
|---|---|
| O que o arquivo faz? | Grava cada DataFrame como tabela `TEXT` no schema `raw` |
| Qual etapa? | **L**, Load, da fonte para a zona de pouso (Bronze) |
| Por que receber `connection` e não `engine`? | Para a carga fazer parte da mesma transação que o SQL; erro em qualquer passo desfaz tudo |
| Por que `replace`? | Full refresh e idempotência: rodar duas vezes não duplica |
| Por que tudo `TEXT`? | Fidelidade à fonte; a tipagem é do SQL de staging |
| Melhoria de desempenho possível? | Trocar `to_sql` por `COPY FROM STDIN` do PostgreSQL, que é muito mais rápido para volumes grandes |

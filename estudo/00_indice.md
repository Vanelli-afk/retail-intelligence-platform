# Estudo linha a linha — índice

Esta pasta explica **cada linha** do código Python e SQL do projeto. Abra cada arquivo de estudo lado a lado com o arquivo de código correspondente.

> **Numeração das linhas:** os números seguem a versão do último commit (`git show HEAD:pipeline/database.py`). Se você adicionar comentários aos arquivos enquanto estuda, a numeração no editor vai se deslocar. Para ver a versão original numerada: `git show HEAD:pipeline/database.py | cat -n`.

| Ordem | Arquivo de estudo | Arquivo explicado | Etapa do pipeline |
|---|---|---|---|
| 1 | [01_database.md](01_database.md) | `pipeline/database.py` | Infraestrutura: conexão |
| 2 | [02_extract.md](02_extract.md) | `pipeline/extract.py` | **E**: Extract |
| 3 | [03_load.md](03_load.md) | `pipeline/load.py` | **L**: Load |
| 4 | [04_main.md](04_main.md) | `pipeline/main.py` | Orquestração |
| 5 | [05_sql_01_schemas.md](05_sql_01_schemas.md) | `sql/01_create_schemas.sql` | Preparação das camadas |
| 6 | [06_sql_02_staging.md](06_sql_02_staging.md) | `sql/02_staging.sql` | **T**: limpeza (staging) |
| 7 | [07_sql_03_dimensions.md](07_sql_03_dimensions.md) | `sql/03_dimensions.sql` | **T**: modelagem (dimensões) |
| 8 | [08_sql_04_facts.md](08_sql_04_facts.md) | `sql/04_facts.sql` | **T**: modelagem (fatos) |
| 9 | [09_sql_05_analysis.md](09_sql_05_analysis.md) | `sql/05_analysis.sql` | Consumo: análises |
| 10 | [10_tests.md](10_tests.md) | `tests/test_data_quality.py` | Qualidade de dados |

---

## O mapa: quem chama quem

Antes de ler linha por linha, você precisa ter este mapa na cabeça. Toda vez que eu disser "isso vem de" ou "isso vai para", é este caminho que estou seguindo.

```
Você digita no terminal:
  .venv/bin/python -m pipeline.main [--data-dir PASTA] [--analysis]
                │
                ▼
main.py ── main()                                   (linha 46)
  │
  ├─ argparse lê --data-dir e --analysis            (linhas 47-50)
  │
  ├─ database.py ── open_engine()  ──► engine       (linha 52)
  │      lê o .env e monta o endereço do banco
  │
  ├─ SEM --analysis:  run_pipeline(engine, args.data_dir)       (linha 57)
  │     │
  │     ├─ extract.py ── extract_csvs(data_dir) ──► tables       [E]
  │     │     tables = {"orders": DataFrame, "customers": DataFrame, ...}
  │     │
  │     └─ with engine.begin() as connection:   ◄── INÍCIO DA TRANSAÇÃO
  │           ├─ pg_advisory_xact_lock(50217)                   (trava)
  │           ├─ run_sql_file → sql/01_create_schemas.sql        (cria raw/staging/warehouse)
  │           ├─ load.py ── load_raw_tables(connection, tables)  [L]  CSV → raw.*
  │           ├─ run_sql_file → sql/02_staging.sql               [T]  raw.* → staging.*
  │           ├─ run_sql_file → sql/03_dimensions.sql            [T]  staging.* → warehouse.dim_*
  │           └─ run_sql_file → sql/04_facts.sql                 [T]  staging.* → warehouse.fact_*
  │        ◄── FIM DO with: COMMIT (ou ROLLBACK se der erro)
  │
  ├─ COM --analysis:  show_analysis(engine)
  │        executa cada consulta de sql/05_analysis.sql e imprime
  │
  └─ finally: engine.dispose()   (fecha as conexões)


.venv/bin/python -m pytest -v
  └─ tests/test_data_quality.py
        importa: PROJECT_DIR, open_engine (database.py)
                 CSV_FILES, extract_csvs  (extract.py)
                 run_pipeline             (main.py)
        roda o pipeline inteiro e depois confere o resultado no banco
```

### O caminho de um dado

Siga uma linha do arquivo `olist_orders_dataset.csv`:

1. **Disco:** `data/olist_orders_dataset.csv`, texto puro.
2. **Memória (Python):** `extract_csvs` lê e coloca em `tables["orders"]`, um DataFrame do Pandas em que todas as colunas são texto.
3. **Banco, camada raw:** `load_raw_tables` grava em `raw.orders`, todas as colunas do tipo `TEXT`.
4. **Banco, camada staging:** `02_staging.sql` lê `raw.orders`, limpa, converte datas e grava `staging.orders`.
5. **Banco, camada warehouse:** `04_facts.sql` lê `staging.orders`, calcula atraso e grava `warehouse.fact_deliveries`.
6. **Consumo:** `05_analysis.sql` e o Power BI leem `warehouse.fact_deliveries`.

---

## Mini-glossário de Python usado no projeto

Leia uma vez agora e volte aqui quando aparecer no texto.

| Termo | O que é | Exemplo no projeto |
|---|---|---|
| **Módulo** | Um arquivo `.py`. Pode ser importado por outro | `pipeline/extract.py` é o módulo `pipeline.extract` |
| **Pacote** | Uma pasta de módulos | `pipeline/` |
| **Namespace package** | Pasta **sem** `__init__.py` que o Python 3.3+ aceita como pacote mesmo assim (PEP 420) | `pipeline/` não tem `__init__.py` e funciona |
| **`import x`** | Carrega o módulo `x` inteiro; você usa `x.algo` | `import os` → `os.environ` |
| **`from x import y`** | Traz só o nome `y` para o arquivo atual | `from pathlib import Path` → `Path(...)` |
| **`import x as y`** | Importa com apelido | `import pandas as pd` |
| **Constante** | Variável no nível do módulo, em MAIÚSCULAS, que por convenção não muda | `PROJECT_DIR`, `CSV_FILES` |
| **Função** | Bloco nomeado e reutilizável: `def nome(parâmetros):` | `def extract_csvs(data_dir):` |
| **Parâmetro × argumento** | Parâmetro é o nome na definição; argumento é o valor passado na chamada | `data_dir` é parâmetro; `args.data_dir` é o argumento |
| **`return`** | Devolve um valor para quem chamou | `return tables` |
| **`dict`** | Dicionário: pares chave → valor, `{}` | `{"orders": "olist_orders_dataset.csv"}` |
| **`list`** | Lista ordenada, `[]` | `missing_files = []` |
| **`tuple`** | Lista imutável, `()` | `("customer_id", "dim_customers", "customer_id")` |
| **`for x in coleção:`** | Repete o bloco indentado uma vez para cada item | `for filename in CSV_FILES.values():` |
| **Indentação** | Os 4 espaços no começo da linha definem o que está "dentro" de `def`, `for`, `if`, `with` | Python não usa `{ }` |
| **Truthiness** | Em um `if`, valores "vazios" (`[]`, `{}`, `""`, `0`, `None`) contam como falso | `if missing_files:` |
| **f-string** | Texto com `f` na frente; `{expressão}` é substituído pelo valor | `f"raw.{table_name}"` |
| **Exceção** | Um erro que interrompe a execução e "sobe" até alguém tratar | `raise FileNotFoundError(...)` |
| **`try` / `finally`** | O bloco `finally` roda sempre, com ou sem erro | fechar o banco em `main()` |
| **`with`** (context manager) | Abre um recurso e garante a limpeza ao sair do bloco | `with engine.begin() as connection:` |
| **Desempacotamento** | Atribuir vários nomes de uma vez | `key, value = line.split("=", 1)` |
| **List comprehension** | Cria uma lista em uma linha: `[expr for x in coleção]` | linha 42 de `main.py` |
| **`yield`** | Transforma a função em gerador, que entrega um valor de cada vez | fixture dos testes |
| **Decorator** `@algo` | Modifica a função logo abaixo | `@pytest.fixture` |

## Mini-glossário de SQL usado no projeto

| Termo | O que é |
|---|---|
| **Schema** | "Pasta" de tabelas dentro de um banco. `raw.orders` = tabela `orders` no schema `raw` |
| **DDL** | Comandos que mudam a *estrutura*: `CREATE`, `ALTER`, `DROP` |
| **DML** | Comandos que mudam os *dados*: `INSERT`, `UPDATE`, `DELETE` |
| **DQL** | Consulta: `SELECT` |
| **Constraint** (restrição) | Regra que o banco impõe: `PRIMARY KEY`, `FOREIGN KEY`, `NOT NULL`, `CHECK` |
| **PK** (chave primária) | Coluna(s) que identificam a linha. Única e não nula |
| **FK** (chave estrangeira) | Coluna que precisa existir como PK em outra tabela |
| **NULL** | "Valor desconhecido/ausente". Não é zero nem texto vazio |
| **Cast** `x::tipo` | Converte `x` para outro tipo (sintaxe do PostgreSQL) |
| **CTE** `WITH nome AS (...)` | Subconsulta com nome, usada logo abaixo como se fosse tabela |
| **CTAS** | `CREATE TABLE nome AS SELECT ...`: cria a tabela já com o resultado da consulta |
| **Alias** `AS` | Apelido para coluna ou tabela |
| **Agregação** | Funções que resumem várias linhas em uma: `COUNT`, `SUM`, `AVG` |

### A ordem lógica em que o banco executa um SELECT

Você **escreve** em uma ordem e o banco **executa** em outra. Isso explica muitos "por quês":

```
1. FROM / JOIN    → quais tabelas e como se juntam
2. WHERE          → filtra linhas (antes de agrupar)
3. GROUP BY       → forma os grupos
4. HAVING         → filtra grupos (depois de agrupar)
5. SELECT         → calcula as colunas de saída
6. DISTINCT       → remove repetidas
7. ORDER BY       → ordena
8. LIMIT          → corta
```

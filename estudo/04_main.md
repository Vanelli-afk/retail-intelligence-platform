# `pipeline/main.py` — linha a linha

## Contexto antes do código

### Esta é a **orquestração**

O `main.py` não extrai, não carrega e não transforma nada sozinho. Ele **coordena**: decide **a ordem** dos passos, **onde começa e termina a transação** e **o que fazer** conforme o comando digitado. É o "maestro".

Em empresas, esse papel é feito por **orquestradores** como Apache Airflow, Prefect ou Dagster. Neles, cada passo vira uma "task" e a ordem vira um grafo (DAG). Aqui o grafo é uma sequência simples de chamadas, e isso basta para o tamanho do projeto.

### O que o orquestrador garante
1. **Ordem das dependências:** schemas → raw → staging → dimensões → fatos. Cada passo lê o que o anterior criou.
2. **Atomicidade:** tudo dentro de **uma transação**. Ou a carga inteira entra, ou nada muda.
3. **Exclusão mútua:** duas execuções simultâneas não se atropelam (advisory lock).
4. **Interface de linha de comando:** `--data-dir` e `--analysis`.
5. **Limpeza de recursos:** fecha as conexões no fim, mesmo com erro.

### Por que um arquivo separado?
Separar **o que fazer** (extract, load, SQL) de **quando e em que ordem fazer** (main) é o mesmo princípio dos orquestradores. Os testes reusam `run_pipeline` sem passar pela linha de comando.

### Como este arquivo é executado
```bash
.venv/bin/python -m pipeline.main               # roda o pipeline
.venv/bin/python -m pipeline.main --analysis    # só consulta
.venv/bin/python -m pipeline.main --data-dir /outra/pasta
.venv/bin/python -m pipeline.main --help        # ajuda gerada pelo argparse
```
**Por que `-m pipeline.main` e não `python pipeline/main.py`?** Com `-m`, o Python coloca **a pasta atual** (a raiz do projeto) no caminho de busca de módulos (`sys.path`). Assim ele encontra a pasta `pipeline/` e as linhas 4–6 (`from pipeline.database import ...`) funcionam. Com `python pipeline/main.py`, o caminho de busca seria a pasta `pipeline/`, e `import pipeline` falharia com `ModuleNotFoundError`.

---

## Linha a linha

### Linha 1 — `import argparse`
Importa o **argparse** (biblioteca padrão), que lê os **argumentos da linha de comando** (`--data-dir`, `--analysis`), valida, converte tipos e gera `--help` automaticamente. Usado nas linhas 47–50.

### Linha 2 — `from pathlib import Path`
Importa `Path`. Aqui ele é usado só na linha 48, como `type=Path`, para converter o texto digitado em `--data-dir` num objeto caminho.

### Linha 3 — *(em branco)*
Separa a biblioteca padrão dos módulos do próprio projeto (PEP 8).

### Linha 4 — `from pipeline.database import PROJECT_DIR, open_engine`
Importa do **nosso** módulo `pipeline/database.py`:
- `PROJECT_DIR`: a raiz do projeto (linhas 9 e 48).
- `open_engine`: a função que cria a engine (linha 52).

**`pipeline.database`** significa "módulo `database` dentro do pacote `pipeline`". A pasta `pipeline/` não tem `__init__.py`; desde o Python 3.3 ela funciona como **namespace package** (PEP 420).

### Linha 5 — `from pipeline.extract import extract_csvs`
Importa a função do **E** (usada na linha 19).

### Linha 6 — `from pipeline.load import load_raw_tables`
Importa a função do **L** (usada na linha 26).

### Linhas 7 e 8 — *(em branco)*
Duas linhas antes da constante (PEP 8).

### Linha 9 — `SQL_DIR = PROJECT_DIR / "sql"`
Constante com o caminho da pasta dos scripts SQL: `.../retail-intelligence-platform/sql`. Usada nas linhas 13 e 34. Ancorar em `PROJECT_DIR` faz o projeto achar os `.sql` de qualquer pasta do terminal.

### Linhas 10 e 11 — *(em branco)*
PEP 8.

### Linha 12 — `def run_sql_file(connection, filename):`
Função auxiliar que **executa um arquivo `.sql` inteiro** numa conexão.

| Parâmetro | De onde vem |
|---|---|
| `connection` | a conexão transacional da linha 22 |
| `filename` | o nome do arquivo, passado nas linhas 25, 27, 28 e 29 (ex.: `"02_staging.sql"`) |

**Por que uma função?** São 4 chamadas iguais; sem a função, as linhas 13–15 estariam repetidas 4 vezes (princípio **DRY**, *Don't Repeat Yourself*).

**Este é o T do ELT:** a transformação mora nos arquivos `.sql`, e esta função é o "gatilho" que os manda para o banco.

### Linha 13 — `script = (SQL_DIR / filename).read_text(encoding="utf-8")`
- **`SQL_DIR / filename`** é o caminho completo do arquivo, como `.../sql/02_staging.sql`.
- **`.read_text(encoding="utf-8")`** lê o arquivo inteiro como **um único texto**. UTF-8 porque os comentários têm acentos.
- `script` passa a conter todos os comandos SQL do arquivo, separados por `;`.

### Linha 14 — `connection.exec_driver_sql(script, execution_options={"no_parameters": True})`
Envia o texto ao banco.
- **`exec_driver_sql`** passa o SQL **direto ao driver** (psycopg), sem o SQLAlchemy tentar interpretar ou reescrever o texto. É o certo para scripts SQL escritos à mão.
- **`execution_options={"no_parameters": True}`** diz ao SQLAlchemy: "chame o driver **sem nenhum parâmetro**", ou seja, `cursor.execute(script)` em vez de `cursor.execute(script, ())`. Isso importa por dois motivos:
  1. **O `%` não é interpretado:** quando o psycopg recebe parâmetros, `%s` e `%` têm significado especial. Sem parâmetros, o texto vai literal.
  2. **Vários comandos de uma vez:** o psycopg 3 só aceita **vários comandos separados por `;`** numa única execução quando **não há parâmetros**. Um arquivo como `02_staging.sql` tem dezenas de comandos; sem essa opção, daria erro.

### Linha 15 — `print(f"SQL executado: {filename}")`
Mensagem de progresso, como `SQL executado: 02_staging.sql`. Ela aparece **depois** de o script rodar com sucesso. Se o script falhar, a exceção da linha 14 sobe e esta linha nunca roda.

### Linhas 16 e 17 — *(em branco)*
PEP 8.

### Linha 18 — `def run_pipeline(engine, data_dir):`
**A função principal do pipeline.**

| Parâmetro | De onde vem |
|---|---|
| `engine` | `main()` linha 52 (`open_engine()`), ou a fixture dos testes (linha 31 do teste) |
| `data_dir` | `main()` linha 57 (`args.data_dir`), ou `DATA_DIR` nos testes (linhas 33 e 194) |

**Por que está separada de `main()`?** Para os **testes chamarem diretamente**, passando uma engine e uma pasta, sem simular a linha de comando.

### Linha 19 — `tables = extract_csvs(data_dir)`
**Etapa E.** Chama o Extract, que valida os arquivos e devolve `{"orders": DataFrame, ...}`.

**Por que antes do `with` da linha 22?** Ler CSV não envolve o banco e pode demorar. Fazendo isso fora da transação, se faltar um arquivo o erro acontece **sem abrir conexão nem trava**, e a transação fica aberta pelo menor tempo possível.

### Linha 20 — *(em branco)*
Separa a fase de leitura da fase de banco.

### Linha 21 — `# Um erro reverte toda a fotografia, inclusive a substituição das tabelas raw.`
Comentário explicando a garantia da linha 22. "Fotografia" é o estado completo dos 3 schemas.

### Linha 22 — `with engine.begin() as connection:`
**O coração da confiabilidade do pipeline.**

- **`engine.begin()`** pede uma conexão ao pool e executa `BEGIN` (inicia uma **transação**).
- **`with ... as connection:`** é um **context manager**: o bloco indentado (linhas 23–29) usa essa conexão, e **ao sair do bloco**:
  - **sem erro** → `COMMIT` (as mudanças ficam permanentes e visíveis para todos);
  - **com qualquer exceção** → `ROLLBACK` (tudo que foi feito no bloco é desfeito);
  - em ambos os casos, a conexão volta para o pool.

**O que é uma transação?** Um grupo de operações tratado como **uma só** (propriedades **ACID**: Atomicidade, Consistência, Isolamento, Durabilidade). Aqui interessa principalmente:
- **Atomicidade:** tudo ou nada.
- **Isolamento:** enquanto a transação não termina, quem consulta o banco (o Power BI, por exemplo) **continua vendo a versão anterior completa**. Nunca vê tabelas pela metade.

**Detalhe do PostgreSQL:** nele, até `DROP TABLE` e `CREATE TABLE` (comandos DDL) são desfeitos num rollback. Vários outros bancos (MySQL, Oracle) fazem commit automático de DDL, e lá essa estratégia não funcionaria igual.

### Linha 23 — `# Execuções simultâneas neste banco aguardam a conclusão da carga atual.`
Comentário explicando a linha 24.

### Linha 24 — `connection.exec_driver_sql("SELECT pg_advisory_xact_lock(50217)")`
Pega uma **trava consultiva** (*advisory lock*) do PostgreSQL.
- É um "cadeado" **lógico**, identificado por um número qualquer. **50217** é só um identificador escolhido para este projeto; qualquer código que pedir a trava 50217 **espera** até ela ser liberada.
- O **`_xact_`** no nome significa que a trava é liberada **automaticamente no fim da transação** (commit ou rollback). Não existe risco de esquecer de soltar.

**Problema que resolve:** se você rodar o pipeline e, ao mesmo tempo, os testes (que também rodam o pipeline), as duas execuções tentariam dar `DROP` nas mesmas tabelas ao mesmo tempo e uma quebraria a outra. Com a trava, a segunda **fica na fila** até a primeira terminar.

### Linha 25 — `run_sql_file(connection, "01_create_schemas.sql")`
Cria os schemas `raw`, `staging` e `warehouse` se ainda não existirem. **Precisa vir antes da linha 26**, porque o `to_sql` grava em `raw`.

### Linha 26 — `load_raw_tables(connection, tables)`
**Etapa L.** Grava os 8 DataFrames em `raw.*`, usando **a mesma conexão** (portanto, dentro da transação).

### Linha 27 — `run_sql_file(connection, "02_staging.sql")`
**Etapa T, parte 1:** lê `raw.*`, converte tipos, limpa, valida chaves e grava `staging.*`.

### Linha 28 — `run_sql_file(connection, "03_dimensions.sql")`
**Etapa T, parte 2:** lê `staging.*` e constrói as 5 dimensões em `warehouse.dim_*`.

### Linha 29 — `run_sql_file(connection, "04_facts.sql")`
**Etapa T, parte 3:** constrói as 4 fatos em `warehouse.fact_*`. **Precisa vir depois das dimensões**, porque as fatos têm chaves estrangeiras (`REFERENCES`) que apontam para elas.

### Linha 30 — `print("Pipeline concluído. Os três schemas foram atualizados.")`
Repare na indentação: está **fora** do `with`. Só chega aqui **depois do COMMIT**. Se a mensagem aparece, a carga foi gravada de verdade.

### Linhas 31 e 32 — *(em branco)*
PEP 8.

### Linha 33 — `def show_analysis(engine):`
Função do modo `--analysis`: roda as consultas de negócio de `05_analysis.sql` e imprime os resultados. Recebe a `engine` da linha 52. Não modifica nada no banco, só lê.

### Linha 34 — `script = (SQL_DIR / "05_analysis.sql").read_text(encoding="utf-8")`
Lê o arquivo de análises inteiro como texto.

### Linha 35 — `# Cada consulta do arquivo é delimitada por um título em comentário SQL.`
Explica o "formato" que o arquivo SQL segue: cada consulta começa com `-- análise: Título`.

### Linha 36 — `with engine.connect() as connection:`
Abre uma conexão. Diferente da linha 22, aqui é **`connect()`**, e não `begin()`: não há commit no final (no SQLAlchemy 2.0, ao sair do bloco sem commit, a transação implícita é desfeita). Para consultas só de leitura é o adequado, porque não há nada a confirmar.

### Linha 37 — `for section in script.split("-- análise: ")[1:]:`
Um "parser" simples:
- **`script.split("-- análise: ")`** corta o texto toda vez que aparece o marcador. Resultado: `["", "Indicadores executivos\nWITH orders AS ...", "Categorias por volume de vendas\nSELECT ...", ...]`.
- O **primeiro pedaço** é o que vem **antes** do primeiro marcador. Como o arquivo começa com o marcador, é um texto vazio `""`.
- **`[1:]`** (fatiamento) pega a lista **do índice 1 até o fim**, descartando esse pedaço vazio.
- O `for` percorre as 13 seções, uma por consulta.

### Linha 38 — `title, query = section.split("\n", 1)`
Cada seção começa com o título e uma quebra de linha. **`split("\n", 1)`** corta **só na primeira quebra de linha**:
- `title` → `"Indicadores executivos"`
- `query` → todo o resto (o SQL da consulta)

### Linha 39 — `result = connection.exec_driver_sql(query.strip())`
- **`query.strip()`** remove as linhas em branco do começo e do fim do SQL.
- **`exec_driver_sql`** executa a consulta. O `result` é um objeto que permite ler os nomes das colunas e percorrer as linhas.

### Linha 40 — `print(f"\n{title}\n" + " | ".join(result.keys()))`
Imprime o cabeçalho da tabela:
- `\n` = quebra de linha (deixa uma linha vazia antes do título).
- **`result.keys()`** devolve os **nomes das colunas** do resultado, como `total_orders`, `canceled_orders`...
- **`" | ".join(...)`** cola os nomes com ` | ` entre eles.

Saída:
```

Indicadores executivos
total_orders | canceled_orders | delivered_orders | ...
```

### Linha 41 — `for row in result:`
Percorre as **linhas** do resultado. Cada `row` é uma linha, como uma tupla de valores.

### Linha 42 — `values = ["—" if value is None else str(value) for value in row]`
Uma **list comprehension**, que monta uma lista nova a partir de `row`. Leia como: *"para cada `value` em `row`, se for `None` use `"—"`, senão use `str(value)`"*.
- **`None`** é como o Python representa o **`NULL`** do SQL. Trocar por `—` deixa a saída legível (a linha de total do `ROLLUP` tem `review_score` nulo, por exemplo).
- **`str(value)`** converte números, datas e Decimals em texto, porque o `join` só aceita textos.

### Linha 43 — `print(" | ".join(values))`
Imprime a linha com os valores separados por ` | `.

### Linhas 44 e 45 — *(em branco)*
PEP 8.

### Linha 46 — `def main():`
**Ponto de entrada** do programa: junta linha de comando, conexão e execução.

### Linha 47 — `parser = argparse.ArgumentParser(description="Pipeline ELT da Retail Intelligence Platform")`
Cria o **leitor de argumentos**. O `description` aparece no topo do `--help`.

### Linha 48 — `parser.add_argument("--data-dir", type=Path, default=PROJECT_DIR / "data")`
Declara a opção **`--data-dir`**:
- **`type=Path`**: o texto digitado (`--data-dir /tmp/olist`) é convertido em `Path("/tmp/olist")`.
- **`default=PROJECT_DIR / "data"`**: se você **não** passar a opção, o valor é a pasta `data/` do projeto.
- O argparse transforma o hífen em sublinhado: **`--data-dir` vira `args.data_dir`**.

**É aqui que nasce o `data_dir`** que chega em `extract_csvs` (veja o caminho completo em [02_extract.md](02_extract.md#de-onde-vem-o-valor-de-data_dir-na-execução-real)).

### Linha 49 — `parser.add_argument("--analysis", action="store_true", help="Consulta um warehouse já carregado")`
Declara a opção **`--analysis`** como uma **flag** (liga e desliga, sem valor):
- **`action="store_true"`**: se a flag aparecer no comando, `args.analysis = True`; se não aparecer, `False`.
- **`help`**: o texto mostrado no `--help`.

### Linha 50 — `args = parser.parse_args()`
**Lê de fato** o que foi digitado (o Python guarda isso em `sys.argv`), valida e devolve um objeto `args` com os atributos `args.data_dir` e `args.analysis`. Se você digitar uma opção que não existe, o argparse mostra um erro e encerra.

### Linha 51 — *(em branco)*
Separa a leitura de argumentos da execução.

### Linha 52 — `engine = open_engine()`
Cria a engine (lê `.env` e terminal). Lembre: **ainda não conecta**; a conexão real abre na linha 22 ou 36.

### Linha 53 — `try:`
Começa um bloco cuja **limpeza é garantida** pelo `finally` da linha 58.

### Linha 54 — `if args.analysis:`
Se o usuário passou `--analysis`...

### Linha 55 — `show_analysis(engine)`
... só consulta e imprime (não recarrega nada).

### Linha 56 — `else:`
Caso contrário (uso normal)...

### Linha 57 — `run_pipeline(engine, args.data_dir)`
... roda o pipeline completo, passando a engine e a pasta dos CSVs.

### Linha 58 — `finally:`
O bloco abaixo roda **sempre**: com sucesso, com exceção ou até com Ctrl+C. Repare que **não há `except`**: o erro **não é engolido**. Depois do `finally`, ele continua subindo e aparece no terminal com o *traceback* completo. Isso é intencional: num pipeline, esconder erro é pior do que falhar.

### Linha 59 — `engine.dispose()`
Fecha **todas as conexões do pool**. Sem isso, conexões poderiam ficar penduradas no servidor até o processo terminar.

### Linhas 60 e 61 — *(em branco)*
PEP 8.

### Linha 62 — `if __name__ == "__main__":`
Toda vez que o Python carrega um módulo, ele define a variável `__name__`:
- se o módulo foi **executado** (`python -m pipeline.main`), `__name__ == "__main__"`;
- se foi **importado** (`from pipeline.main import run_pipeline`, nos testes), `__name__ == "pipeline.main"`.

**Por que isso importa?** Os testes importam este arquivo para usar `run_pipeline`. Sem esse `if`, o simples `import` executaria `main()`, que leria os argumentos do pytest e rodaria o pipeline sem querer.

### Linha 63 — `main()`
Chama a função principal, mas só quando o arquivo é executado diretamente.

---

## Resumo para defender

| Pergunta | Resposta |
|---|---|
| O que o arquivo faz? | Orquestra E → L → T na ordem certa, numa única transação, com trava contra execução simultânea |
| Por que extrair fora da transação? | Para não segurar conexão e trava durante a leitura de disco, e falhar antes de tocar no banco |
| O que acontece se o `04_facts.sql` falhar? | ROLLBACK: `raw`, `staging` e `warehouse` voltam exatamente ao estado anterior |
| Por que `exec_driver_sql` com `no_parameters`? | Para executar scripts com vários comandos e sem interpretar `%` |
| Por que separar `run_pipeline` de `main`? | Os testes chamam `run_pipeline` diretamente, sem linha de comando |
| Próximo passo profissional? | Agendar com Airflow/Prefect, usar `logging` em vez de `print` e enviar alertas em caso de falha |

# `pipeline/extract.py` — linha a linha

## Contexto antes do código

### Esta é a etapa **E**, de *Extract*

Num pipeline de dados, **extrair** é **trazer o dado da fonte para dentro do seu processo**, sem mudar o significado dele. A fonte aqui são 8 arquivos CSV no disco. Em empresas, a fonte pode ser uma API, outro banco de dados, um bucket S3 ou um SFTP. A ideia é a mesma.

**O que "ser o E" implica, na prática:**
1. **Fidelidade:** o Extract **não interpreta** o dado. Não converte preço, não corrige data, não junta tabelas. Só lê. Por isso tudo é lido como **texto** (linha 33). Interpretar é trabalho do **T** (Transform), que neste projeto é feito em SQL.
2. **Validar a entrada:** antes de ler, confere se a fonte está completa (linhas 20–26). Se a fonte está quebrada, o pipeline nem começa.
3. **Contrato de saída:** o Extract entrega sempre o **mesmo formato**, um dicionário `{nome_da_tabela: DataFrame}`. Quem vem depois (o Load) só conhece esse contrato.

### Por que um arquivo separado?
- **Trocar a fonte sem mexer no resto:** se amanhã os pedidos vierem de uma API em vez de CSV, você reescreve só `extract_csvs`. Desde que ela continue devolvendo `{nome: DataFrame}`, o `load.py`, o `main.py` e todo o SQL continuam funcionando. Isso é **baixo acoplamento**.
- **Testar isoladamente:** o teste `test_missing_source_files` chama `extract_csvs` sozinha, sem banco nenhum.
- **Ler a etapa = ler o arquivo:** quem abre `extract.py` sabe que só vai encontrar leitura de fonte.

### Onde ele se conecta
```
main.py: run_pipeline(engine, data_dir)
   └── linha 19: tables = extract_csvs(data_dir)   ◄── ESTE ARQUIVO
   └── linha 26: load_raw_tables(connection, tables)   ◄── o resultado vai para o Load
```
**Quem usa este arquivo:**
| Quem | Linha | O que importa | Para quê |
|---|---|---|---|
| `pipeline/main.py` | 5 | `extract_csvs` | rodar o pipeline |
| `tests/test_data_quality.py` | 9 | `CSV_FILES`, `extract_csvs` | saber os nomes dos arquivos e testar a validação |

### Por que a extração roda **fora** da transação do banco?
Em `main.py`, a linha 19 (`extract_csvs`) vem **antes** da linha 22 (`with engine.begin()`). Ler CSV não envolve o banco e pode ser lento. Se faltar um arquivo, o erro aparece **antes** de qualquer conexão ou trava ser aberta, e o banco nem é tocado.

---

## Linha a linha

### Linha 1 — `from pathlib import Path`
Importa a classe `Path` (biblioteca padrão), que representa caminhos de arquivo como objetos. Usada nas linhas 19 (converter o parâmetro), 22 e 32 (montar o caminho de cada CSV com `/`). Explicação completa de `Path` em [01_database.md](01_database.md#linha-2--from-pathlib-import-path).

### Linha 2 — *(em branco)*
Separa a biblioteca padrão (`pathlib`) das de terceiros (`pandas`), conforme a PEP 8.

### Linha 3 — `import pandas as pd`
Importa a biblioteca **Pandas** com o apelido `pd`. Esse apelido é convenção universal; todo mundo escreve `pd`.

**O que é o Pandas?** Uma biblioteca de manipulação de dados tabulares. A estrutura central é o **DataFrame**: uma tabela em memória, com colunas nomeadas e linhas numeradas, parecida com uma planilha. Aqui ele é usado **só para ler CSV** (`pd.read_csv`, linha 31) e depois para gravar no banco (`to_sql`, em `load.py`). Nenhuma transformação de negócio é feita com Pandas; isso é coerente com o ELT.

### Linhas 4 e 5 — *(em branco)*
Duas linhas antes da constante de módulo (PEP 8).

### Linha 6 — `CSV_FILES = {`
Começa um **dicionário constante** (MAIÚSCULAS = constante por convenção). Formato:

```
chave  = nome da tabela que será criada no schema raw
valor  = nome do arquivo CSV em data/
```

É o **contrato de fontes** do projeto: um único lugar que lista tudo que o pipeline espera receber.

**Onde é usado:**
- Linha 21: `.values()`, para verificar se os arquivos existem.
- Linha 29: `.items()`, para ler cada arquivo e saber o nome da tabela.
- `tests/test_data_quality.py` linha 45 (`read_csv_rows`) e linha 138 (`test_source_row_coverage`): o teste reusa a mesma lista. Se alguém adicionar uma fonte aqui, o teste de cobertura passa a checá-la automaticamente.

**Para onde vão as chaves:** `load.py` usa a chave como nome da tabela, então `"orders"` vira a tabela `raw.orders`.

### Linhas 7 a 14 — os 8 pares
| Linha | Chave → tabela `raw.*` | Arquivo | O que tem dentro (grão) |
|---|---|---|---|
| 7 | `"orders"` | `olist_orders_dataset.csv` | 1 linha por **pedido**: status, datas de compra, entrega e promessa |
| 8 | `"customers"` | `olist_customers_dataset.csv` | 1 linha por **cadastro de cliente usado num pedido**: CEP, cidade, UF |
| 9 | `"products"` | `olist_products_dataset.csv` | 1 linha por **produto**: categoria, peso, dimensões |
| 10 | `"order_items"` | `olist_order_items_dataset.csv` | 1 linha por **item de pedido**: produto, vendedor, preço, frete |
| 11 | `"payments"` | `olist_order_payments_dataset.csv` | 1 linha por **pagamento**: tipo, parcelas, valor |
| 12 | `"sellers"` | `olist_sellers_dataset.csv` | 1 linha por **vendedor**: CEP, cidade, UF |
| 13 | `"reviews"` | `olist_order_reviews_dataset.csv` | 1 linha por **avaliação**: nota, datas, comentário |
| 14 | `"category_translations"` | `product_category_name_translation.csv` | 1 linha por **categoria**: nome em português e em inglês |

Cada linha termina com `,`, que separa os itens do dicionário. A vírgula depois do último item (linha 14) é opcional em Python, mas é boa prática: ao adicionar um item novo, o *diff* do Git mostra só uma linha alterada.

### Linha 15 — `}`
Fecha o dicionário.

### Linhas 16 e 17 — *(em branco)*
Duas linhas antes da função (PEP 8).

### Linha 18 — `def extract_csvs(data_dir):`
Define a função de extração. Ela recebe **um parâmetro**, `data_dir`.

#### O que é `data_dir`?
É **a pasta onde estão os CSVs**. A função não decide qual pasta é; quem chama informa. Isso se chama **injeção de dependência** (em versão simples): a função fica reutilizável para qualquer pasta.

#### De onde vem o valor de `data_dir` na execução real?
Há **três caminhos**, e vale segui-los até o fim:

**Caminho 1: rodando o pipeline (`python -m pipeline.main`)**
```
main.py linha 48:  parser.add_argument("--data-dir", type=Path, default=PROJECT_DIR / "data")
                     │  se você NÃO passar --data-dir → vale PROJECT_DIR / "data"
                     │  se passar --data-dir /outra/pasta → vale Path("/outra/pasta")
                     ▼
main.py linha 50:  args = parser.parse_args()      → args.data_dir guarda o valor
main.py linha 57:  run_pipeline(engine, args.data_dir)
main.py linha 18:  def run_pipeline(engine, data_dir):   ← chega como data_dir
main.py linha 19:  tables = extract_csvs(data_dir)       ← ENTRA AQUI
```
Ou seja, no uso normal, `data_dir` vale algo como `/home/vanelli/.../retail-intelligence-platform/data`.

**Caminho 2: testes de integração (`python -m pytest`)**
```
test_data_quality.py linha 13: DATA_DIR = Path(os.environ.get("OLIST_DATA_DIR", PROJECT_DIR / "data"))
test_data_quality.py linha 33: run_pipeline(engine, DATA_DIR)   → chega aqui como data_dir
```

**Caminho 3: teste de arquivo ausente**
```
test_data_quality.py linha 52: extract_csvs(tmp_path)   ← uma pasta temporária VAZIA criada pelo pytest
```
Como a pasta está vazia, a função tem que levantar `FileNotFoundError`, e o teste confere isso.

#### Onde `data_dir` é usado dentro da função?
Linhas 22 e 32 (para montar o caminho de cada arquivo) e linha 26 (na mensagem de erro).

### Linha 19 — `data_dir = Path(data_dir)`
Converte o parâmetro para `Path` e guarda no mesmo nome.

**Por quê, se o argparse já entrega um `Path`?** Programação defensiva: quem chamar a função passando um texto, como `extract_csvs("data")`, também é atendido. `Path(Path(...))` não causa problema: devolve um `Path` equivalente. Depois desta linha, temos certeza de que o operador `/` das linhas 22 e 32 funciona.

### Linha 20 — `missing_files = []`
Cria uma **lista vazia** para **acumular os nomes dos arquivos que não foram encontrados**.

**Para que serve?** Para reportar **todos** os arquivos faltantes **de uma vez**. Sem ela, a função pararia no primeiro arquivo ausente; você baixaria esse arquivo, rodaria de novo, descobriria o segundo, e assim por diante. Esse padrão chama **acumulador**: começa vazio, o laço vai preenchendo, e no fim você decide com base no que acumulou.

### Linha 21 — `for filename in CSV_FILES.values():`
**O que o `for` faz:** repete o bloco indentado logo abaixo (linhas 22–23) **uma vez para cada item** da coleção. A cada volta, a variável `filename` recebe o próximo item.

**Qual coleção?** `CSV_FILES.values()` devolve **só os valores** do dicionário, ou seja, os nomes dos arquivos: `"olist_orders_dataset.csv"`, `"olist_customers_dataset.csv"`, ... São **8 voltas**. As chaves (nomes de tabela) não importam aqui, porque só estamos verificando existência.

| Volta | `filename` |
|---|---|
| 1 | `"olist_orders_dataset.csv"` |
| 2 | `"olist_customers_dataset.csv"` |
| ... | ... |
| 8 | `"product_category_name_translation.csv"` |

### Linha 22 — `if not (data_dir / filename).is_file():`
Lendo de dentro para fora:
- **`data_dir / filename`** junta a pasta e o nome do arquivo num caminho completo: `.../data/olist_orders_dataset.csv`.
- **`.is_file()`** é um método de `Path` que pergunta ao sistema operacional: "existe um **arquivo comum** neste caminho?". Responde `True` se existir e for arquivo. Responde `False` se não existir **ou** se for uma pasta. Ele não abre nem lê o arquivo, só consulta os metadados do sistema de arquivos, então é muito rápido.
- **`not`** inverte: a condição fica verdadeira quando o arquivo **não** existe.
- Os **parênteses** em `(data_dir / filename)` garantem que o caminho seja montado antes de chamar `.is_file()`. Sem eles, o Python tentaria `filename.is_file()` primeiro, e `filename` é texto, não `Path`.

### Linha 23 — `missing_files.append(filename)`
Só roda se o arquivo **não** existir (está dentro do `if`). **`.append(x)`** adiciona `x` ao final da lista. Ao terminar o `for`, `missing_files` tem os nomes de todos os ausentes, ou continua vazia.

### Linha 24 — `if missing_files:`
Repare na **indentação**: esta linha está no mesmo nível do `for`, ou seja, **fora** do laço. Ela só roda **depois** que as 8 voltas terminaram.

**Truthiness:** em Python, uma lista vazia `[]` vale como falso num `if`, e uma lista com itens vale como verdadeiro. Então a linha significa "se algum arquivo faltou".

### Linha 25 — `filenames = ", ".join(missing_files)`
**`", ".join(lista)`** cola os itens da lista num único texto, usando `", "` como separador:
`["a.csv", "b.csv"]` vira `"a.csv, b.csv"`. Serve para montar uma mensagem legível.

### Linha 26 — `raise FileNotFoundError(f"CSV(s) ausentes em {data_dir}: {filenames}")`
- **`raise`** **lança uma exceção**: interrompe a função imediatamente. Nada abaixo desta linha roda, e a exceção "sobe" para quem chamou (`run_pipeline`), depois para `main()`, até chegar ao terminal como mensagem de erro.
- **`FileNotFoundError`** é o tipo de erro padrão do Python para "arquivo não encontrado". Usar o tipo certo permite que quem chama trate esse erro especificamente, e o teste confere exatamente esse tipo (`pytest.raises(FileNotFoundError, ...)`).
- **`f"..."`** é uma f-string: `{data_dir}` e `{filenames}` são substituídos pelos valores. Exemplo de mensagem: `CSV(s) ausentes em /home/.../data: olist_orders_dataset.csv, olist_sellers_dataset.csv`.

**Conceito, *fail fast* (falhar cedo):** é melhor falhar **antes** de ler qualquer coisa, com uma mensagem clara, do que ler 7 arquivos, carregar metade no banco e falhar no meio.

**Testado em:** `test_missing_source_files` (linhas 50–52 dos testes), que exige que a mensagem contenha `olist_orders_dataset.csv`.

### Linha 27 — *(em branco)*
Separa as duas fases da função: **validar** (linhas 20–26) e **ler** (linhas 28–41).

### Linha 28 — `tables = {}`
Cria um **dicionário vazio** que será o **resultado da função**. Ao final terá o formato:
```python
{"orders": <DataFrame>, "customers": <DataFrame>, ..., "category_translations": <DataFrame>}
```

### Linha 29 — `for table_name, filename in CSV_FILES.items():`
Outro `for`, agora sobre **`.items()`**, que devolve **pares** `(chave, valor)`:
`("orders", "olist_orders_dataset.csv")`, `("customers", "olist_customers_dataset.csv")`, ...

**`table_name, filename`** desempacota cada par: o primeiro vai para `table_name` e o segundo para `filename`. Desta vez precisamos dos dois: o arquivo para ler e o nome para guardar no resultado.

### Linha 30 — `# Texto preserva os zeros à esquerda dos CEPs e o valor original em centavos.`
Comentário (começa com `#`; o Python ignora). Explica **o porquê** da decisão da linha 33, que é a mais importante do arquivo.

### Linha 31 — `frame = pd.read_csv(`
Chama a função do Pandas que **lê um CSV e devolve um DataFrame**. O resultado vai para a variável `frame` ("quadro", nome comum para DataFrame). Os argumentos estão nas linhas 32–36, um por linha para legibilidade.

**O que é um CSV?** *Comma-Separated Values*: texto em que cada linha é um registro e as colunas são separadas por vírgula. A primeira linha é o cabeçalho com os nomes das colunas. O `read_csv` usa o cabeçalho como nome das colunas do DataFrame.

### Linha 32 — `data_dir / filename,`
O caminho completo do arquivo (pasta + nome). É o primeiro argumento posicional de `read_csv`: o que ler.

### Linha 33 — `dtype=str,`
**"Leia todas as colunas como texto."**

Por padrão, o Pandas **adivinha** o tipo de cada coluna olhando os valores. Isso causa perdas silenciosas:
| Valor no CSV | Sem `dtype=str` | Com `dtype=str` |
|---|---|---|
| CEP `01310` | número `1310` → **perde o zero** | `"01310"` ✅ |
| Preço `29.90` | `float` `29.9`, binário e impreciso | `"29.90"` ✅ exato |
| Coluna com 1 valor vazio | vira `float` com `NaN`, e IDs numéricos ganham `.0` | texto ✅ |

**Conceito ELT:** o Extract não interpreta tipos. A conversão de tipo acontece **explicitamente** no SQL (`02_staging.sql`, com `::numeric(14,2)`, `::timestamp` etc.), onde está documentada e versionada.

### Linha 34 — `keep_default_na=False,`
Por padrão, o Pandas trata uma lista de textos como "valor ausente" (`NaN`): `"NA"`, `"N/A"`, `"null"`, `"NULL"`, `"nan"`, `"NaN"`, `"None"`, `"#N/A"`, entre outros. Isso é perigoso: se um comentário de avaliação for literalmente `"NA"`, ou uma sigla for `"NA"`, ela viraria ausente sem aviso. **`keep_default_na=False` desliga essa lista.**

### Linha 35 — `na_values=[""],`
Agora definimos **a nossa** lista de "ausente": **só a célula vazia**. Combinado com a linha 34, a regra fica: *vazio vira ausente; qualquer outro texto é mantido como está.*

**Para onde isso vai:** no `to_sql` (em `load.py`), o ausente do Pandas vira **`NULL`** no banco. Por isso o dicionário de dados diz "Campos vazios viram NULL".

### Linha 36 — `encoding="utf-8-sig",`
Diz como transformar bytes em caracteres. UTF-8 cobre acentos (`São Paulo`, `não`); o `-sig` aceita e descarta o **BOM** (marca invisível que alguns programas do Windows colocam no início do arquivo). Sem o `-sig`, a primeira coluna poderia se chamar `"﻿order_id"` em vez de `"order_id"`, e o SQL não encontraria a coluna.

### Linha 37 — `)`
Fecha a chamada do `read_csv`. Agora `frame` é um DataFrame com todas as linhas do arquivo, todas as colunas como texto e vazios como ausentes.

### Linha 38 — `if frame.empty:`
**`.empty`** é uma propriedade do DataFrame: `True` se ele **não tem linhas** (ou não tem colunas). Um CSV só com cabeçalho cai aqui.

### Linha 39 — `raise ValueError(f"CSV sem registros: {filename}")`
Se o arquivo estiver vazio, para tudo com um erro claro. **`ValueError`** é o tipo padrão para "o valor recebido não é aceitável". **Por quê?** Um arquivo vazio quase sempre indica um download corrompido ou uma exportação que falhou. Sem essa checagem, o pipeline **substituiria** dados bons por uma tabela vazia, e os relatórios mostrariam zero sem ninguém perceber. É outra validação de entrada.

### Linha 40 — `tables[table_name] = frame`
Guarda o DataFrame no dicionário de resultado, usando o nome da tabela como chave. Na primeira volta, `tables["orders"] = <DataFrame dos pedidos>`.

### Linha 41 — `return tables`
Repare na indentação: está **fora** do `for`, no nível da função. Roda depois das 8 leituras e **devolve o dicionário** para quem chamou.

**Para onde vai:** `main.py` linha 19 (`tables = extract_csvs(data_dir)`), e de lá para `main.py` linha 26 (`load_raw_tables(connection, tables)`), que é o **L** do ELT.

---

## Resumo para defender

| Pergunta | Resposta |
|---|---|
| O que o arquivo faz? | Confere se os 8 CSVs existem, lê cada um como texto e devolve `{tabela: DataFrame}` |
| Qual etapa? | **E**, Extract |
| Por que tudo como texto? | Para não perder zeros à esquerda nem precisão de centavos; a tipagem fica explícita no SQL |
| Por que validar antes de ler? | *Fail fast*: erro claro, com todos os arquivos faltantes, antes de tocar no banco |
| Por que arquivo separado? | Para trocar a fonte (por API, por exemplo) sem mexer no resto; contrato de saída fixo |
| Limitação? | Lê tudo na memória. Com arquivos de vários GB, eu leria em pedaços (`chunksize` no `read_csv`) ou usaria `COPY` direto no Postgres |

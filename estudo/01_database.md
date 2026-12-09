# `pipeline/database.py` — linha a linha

## Contexto antes do código

**Qual etapa é esta?** Nenhuma letra do ELT. É a **infraestrutura**: este arquivo sabe *como chegar no banco*. Extract, Load e Transform dependem dele, porque sem conexão nada é gravado nem consultado.

**O que ele entrega?** Um objeto chamado **engine** (motor). No SQLAlchemy, a engine é uma "fábrica de conexões": ela guarda o endereço do banco e mantém um **pool**, um conjunto de conexões abertas que são reaproveitadas, porque abrir uma conexão nova é caro.

**Por que um arquivo separado?**
- **Responsabilidade única:** só este arquivo sabe ler a configuração do banco. Se amanhã o projeto trocar para outro banco ou ler a senha de um cofre de segredos, só este arquivo muda.
- **Reuso:** é chamado por `main.py` (para rodar o pipeline) e por `tests/test_data_quality.py` (para os testes). Sem ele, a mesma lógica estaria copiada em dois lugares.
- **Configuração fora do código:** a senha não está escrita no `.py`; ela vem do `.env` ou do terminal. Esse é um dos princípios do *12-Factor App*.

**Quem usa este arquivo:**
| Quem | Linha | O que importa |
|---|---|---|
| `pipeline/main.py` | 4 | `PROJECT_DIR`, `open_engine` |
| `tests/test_data_quality.py` | 8 | `PROJECT_DIR`, `open_engine` |

---

## Linha a linha

### Linha 1 — `import os`
Importa o módulo `os` da **biblioteca padrão** (vem com o Python, sem instalar nada). Ele dá acesso a coisas do sistema operacional. Aqui usamos só **`os.environ`** (linha 21): um dicionário com as **variáveis de ambiente** do terminal. Se você rodar `export POSTGRES_PORT=5433` antes do script, `os.environ["POSTGRES_PORT"]` vale `"5433"`.

### Linha 2 — `from pathlib import Path`
Importa a classe `Path`, também da biblioteca padrão. `Path` representa um **caminho de arquivo ou pasta** como objeto, e não como texto solto. Vantagens:
- O operador `/` junta caminhos: `Path("a") / "b.txt"` vira `a/b.txt`. No Windows vira `a\b.txt` automaticamente.
- Tem métodos prontos: `.is_file()`, `.read_text()`, `.parents`.

Usado nas linhas 7 e 13.

### Linha 3 — *(em branco)*
Separa os **grupos de import**. A convenção do Python (PEP 8) é: primeiro a biblioteca padrão (`os`, `pathlib`), uma linha em branco, depois as bibliotecas de terceiros (`sqlalchemy`), outra linha em branco, depois os módulos do próprio projeto. Assim você vê de relance o que depende de instalação.

### Linha 4 — `from sqlalchemy import URL, create_engine`
Importa dois nomes da biblioteca **SQLAlchemy** (instalada via `requirements.txt`):
- **`URL`** (usado na linha 22): monta o endereço de conexão de forma segura.
- **`create_engine`** (usado na linha 30): cria a engine.

**O que é o SQLAlchemy?** Uma camada entre o Python e o banco. Ele não fala com o PostgreSQL diretamente; quem fala é o **driver** `psycopg`. O SQLAlchemy padroniza a interface (conexão, transação, execução) e o Pandas sabe usar conexões dele no `to_sql`.

### Linhas 5 e 6 — *(em branco)*
A PEP 8 pede **duas linhas em branco** antes de definições no nível do módulo (constantes importantes, funções, classes). É só legibilidade.

### Linha 7 — `PROJECT_DIR = Path(__file__).resolve().parents[1]`
Calcula **a pasta raiz do projeto**. Lendo da esquerda para a direita:

| Parte | Resultado (exemplo) |
|---|---|
| `__file__` | variável que o Python cria em todo módulo com o caminho do próprio arquivo: `pipeline/database.py` (pode vir relativo) |
| `Path(__file__)` | transforma em objeto `Path` |
| `.resolve()` | torna **absoluto** e resolve atalhos: `/home/vanelli/.../retail-intelligence-platform/pipeline/database.py` |
| `.parents[0]` | a pasta que contém o arquivo: `.../pipeline` |
| `.parents[1]` | a pasta acima: `.../retail-intelligence-platform` ← **raiz** |

**Por que isso importa?** Se o código usasse caminhos relativos como `"data"` ou `"sql"`, ele dependeria da pasta em que o terminal está. Rodando de outra pasta, quebraria. Ancorando tudo em `PROJECT_DIR`, o projeto acha seus arquivos de qualquer lugar.

**Nome em MAIÚSCULAS:** convenção de **constante**, um valor calculado uma vez que não deve mudar.

**Onde é usado:**
- Linha 13 deste arquivo (achar o `.env`).
- `main.py` linha 9: `SQL_DIR = PROJECT_DIR / "sql"`.
- `main.py` linha 48: padrão do `--data-dir` = `PROJECT_DIR / "data"`.
- `tests/test_data_quality.py` linha 13: padrão do `DATA_DIR`.

### Linhas 8 e 9 — *(em branco)*
Duas linhas antes da função (PEP 8).

### Linha 10 — `def open_engine():`
Define a função `open_engine`, **sem parâmetros**: ela descobre a configuração sozinha. Retorna uma engine (linha 30).

**Quem chama:** `main.py` linha 52 e a fixture dos testes (`test_data_quality.py` linha 31).

### Linha 11 — `"""Lê o .env local. Variáveis do terminal têm prioridade."""`
Uma **docstring**: o texto entre aspas triplas logo abaixo do `def`. Não é executada; é documentação que aparece em `help(open_engine)` e quando você passa o mouse sobre a função no VS Code. Ela resume a regra principal da função: o terminal vence o `.env`.

### Linha 12 — `settings = {}`
Cria um **dicionário vazio** chamado `settings`. Ele vai acumular a configuração no formato `{"POSTGRES_USER": "retail", "POSTGRES_PORT": "5432", ...}`. Começa vazio porque o `.env` pode nem existir.

### Linha 13 — `env_file = PROJECT_DIR / ".env"`
Monta o caminho do arquivo `.env` na raiz do projeto, usando o operador `/` do `Path`. Ainda **não lê** nada; só guarda o endereço.

**O que é o `.env`?** Um arquivo de texto `CHAVE=valor`, criado por você com `cp .env.example .env`. Ele fica fora do Git (está no `.gitignore`), porque contém a senha.

### Linha 14 — `if env_file.is_file():`
**`.is_file()`** pergunta ao sistema operacional: "existe um **arquivo comum** nesse caminho?". Devolve `True` ou `False`. Retorna `False` se o caminho não existir **ou** se for uma pasta.

**Por que checar?** O `.env` é **opcional**. Num servidor de integração contínua (CI) ou num container, a configuração costuma vir de variáveis de ambiente, sem arquivo. Sem esse `if`, a linha 15 daria `FileNotFoundError`.

### Linha 15 — `for line in env_file.read_text(encoding="utf-8-sig").splitlines():`
Três coisas acontecem aqui:
1. **`env_file.read_text(...)`** lê o arquivo inteiro e devolve **um único texto** (string).
2. **`encoding="utf-8-sig"`** define como interpretar os bytes. É UTF-8 que também aceita o **BOM**, um caractere invisível que alguns editores do Windows colocam no início do arquivo. Sem o `-sig`, a primeira chave viraria `"﻿POSTGRES_HOST"` e não seria encontrada.
3. **`.splitlines()`** quebra o texto em uma **lista de linhas**, sem o `\n` no final. Também entende o `\r\n` do Windows.

O **`for`** percorre essa lista: a cada volta, `line` é uma linha do `.env`. O bloco indentado abaixo (linhas 16–19) roda uma vez por linha.

### Linha 16 — `line = line.strip()`
**`.strip()`** remove espaços, tabs e quebras de linha **das pontas** do texto. `"  POSTGRES_DB=retail  "` vira `"POSTGRES_DB=retail"`. O resultado é guardado de volta em `line`.

### Linha 17 — `if line and not line.startswith("#"):`
Duas condições unidas por `and` (as duas precisam ser verdadeiras):
- **`line`**: um texto vazio `""` é "falso" em Python. Então isso significa "a linha não está vazia". Pula as linhas em branco do `.env`.
- **`not line.startswith("#")`**: "não começa com `#`". Pula os comentários do `.env`.

Se a linha for vazia ou comentário, o `for` passa para a próxima sem executar as linhas 18–19.

### Linha 18 — `key, value = line.split("=", 1)`
- **`line.split("=", 1)`** corta o texto no `=`. O **`1`** significa "corte no **máximo uma vez**, no primeiro `=`".
  - `"POSTGRES_DB=retail"` → `["POSTGRES_DB", "retail"]`
  - `"POSTGRES_PASSWORD=a=b"` → `["POSTGRES_PASSWORD", "a=b"]` ← sem o `1`, a senha seria cortada.
- **`key, value = ...`** é **desempacotamento**: o primeiro item vai para `key` e o segundo para `value`.

⚠️ **Limitação conhecida:** se uma linha não tiver `=` (por exemplo, `POSTGRES_DB` sozinho), o `split` devolve uma lista de **um** item e o desempacotamento falha com `ValueError`. Para um `.env` bem formado, não acontece.

### Linha 19 — `settings[key.strip()] = value.strip().strip("'").strip('"')`
Grava o par no dicionário:
- **`key.strip()`** remove espaços em volta da chave (`"POSTGRES_DB "` vira `"POSTGRES_DB"`).
- **`value.strip()`** remove espaços em volta do valor.
- **`.strip("'")`** remove aspas simples das pontas: `'segredo'` vira `segredo`.
- **`.strip('"')`** remove aspas duplas das pontas: `"segredo"` vira `segredo`.

Os métodos estão **encadeados**: cada um recebe o resultado do anterior. Assim `.env` escritos como `SENHA="x"` ou `SENHA='x'` funcionam igual a `SENHA=x`.

### Linha 20 — *(em branco)*
Separa visualmente a **fase de leitura** do `.env` da **fase de montagem** do endereço.

### Linha 21 — `settings.update(os.environ)`
**`.update(outro_dict)`** copia todos os pares de `outro_dict` para `settings`, **sobrescrevendo** as chaves que já existirem.

**A regra de prioridade nasce aqui:** primeiro o `.env` foi lido (linhas 14–19); agora as variáveis do terminal são despejadas *por cima*. Se o `.env` diz `POSTGRES_PORT=5432` e você rodou `POSTGRES_PORT=5433 python -m pipeline.main`, vale **5433**.

**Por que essa ordem é o padrão da indústria?** Num servidor, você injeta a senha de produção por variável de ambiente sem editar nenhum arquivo. Localmente, o `.env` é a comodidade.

(Efeito colateral inofensivo: `settings` também recebe `PATH`, `HOME` etc. As linhas abaixo só leem as chaves `POSTGRES_*`.)

### Linha 22 — `url = URL.create(`
Começa a montar o **endereço de conexão**. Ele equivale a algo como `postgresql+psycopg://retail:retail_local@127.0.0.1:5432/retail`.

**Por que não montar com f-string?** Se a senha tivesse `@`, `:` ou `/`, como `p@ss`, a string `...retail:p@ss@127.0.0.1...` ficaria ambígua e quebraria. `URL.create` recebe cada parte separada e faz o *escape* correto.

### Linha 23 — `"postgresql+psycopg",`
O **drivername**, no formato `dialeto+driver`:
- **`postgresql`**: o *dialeto*, o "sotaque" de SQL que o SQLAlchemy vai gerar.
- **`psycopg`**: o *driver*, a biblioteca Python que de fato abre a conexão TCP e conversa com o PostgreSQL. É o `psycopg[binary]` (versão 3) do `requirements.txt`.

### Linha 24 — `username=settings.get("POSTGRES_USER", "retail"),`
**`dict.get(chave, padrão)`** devolve o valor da chave ou, se ela não existir, o **padrão**. Aqui: o usuário do `.env`/terminal, ou `"retail"`. Diferente de `settings["POSTGRES_USER"]`, que daria `KeyError` se a chave faltasse.

### Linha 25 — `password=settings.get("POSTGRES_PASSWORD"),`
Sem valor padrão: se não houver senha configurada, vira `None`. **Decisão de segurança:** senha não se inventa no código. Sem senha, a conexão falha na autenticação e você percebe o problema.

### Linha 26 — `host=settings.get("POSTGRES_HOST", "127.0.0.1"),`
O endereço da máquina do banco. `127.0.0.1` é o *localhost*, a sua própria máquina, onde o Docker expõe o Postgres.

### Linha 27 — `port=int(settings.get("POSTGRES_PORT", "5432")),`
A porta. **Variáveis de ambiente são sempre texto**, então `int(...)` converte `"5432"` no número `5432`, que é o tipo que `URL.create` espera. O padrão também está como texto (`"5432"`) para que o `int()` funcione nos dois casos.

### Linha 28 — `database=settings.get("POSTGRES_DB", "retail"),`
O nome do banco dentro do servidor PostgreSQL (um servidor pode ter vários bancos).

### Linha 29 — `)`
Fecha a chamada `URL.create(`. `url` agora é um objeto `URL` completo.

### Linha 30 — `return create_engine(url)`
Cria a engine e a **devolve** para quem chamou.

**Detalhe importante: `create_engine` não conecta ainda.** É *preguiçoso* (lazy). A primeira conexão real só abre quando alguém pede, por exemplo em `engine.begin()` (`main.py` linha 22). Por isso, se a senha estiver errada, o erro só aparece no início do pipeline, e não nesta linha.

---

## Resumo para defender

- **O que faz:** lê a configuração (terminal > `.env` > padrões) e devolve uma engine SQLAlchemy apontando para o PostgreSQL.
- **Conceitos:** configuração externa (12-Factor), separação de responsabilidades, pool de conexões, conexão preguiçosa, driver × dialeto.
- **Por que não usar `python-dotenv`?** Seriam ~8 linhas contra uma dependência a mais. Para um formato simples, ler à mão é aceitável. Num projeto maior, eu usaria a biblioteca.
- **Pergunta de entrevista:** *"Como você trocaria a senha em produção sem mudar código?"* → Definindo `POSTGRES_PASSWORD` como variável de ambiente no servidor; a linha 21 dá prioridade a ela.

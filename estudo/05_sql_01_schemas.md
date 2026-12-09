# `sql/01_create_schemas.sql` — linha a linha

## Contexto antes do código

**Etapa:** preparação. Este arquivo cria as **três camadas** da arquitetura de dados.

**Quando roda:** é o primeiro comando depois da trava, em `main.py` linha 25, **antes** da carga (linha 26), porque o `to_sql` precisa que o schema `raw` exista.

### O que é um schema?
Dentro de um **banco** do PostgreSQL (aqui, o banco `retail`), um **schema** é um **espaço de nomes**, uma "pasta" que agrupa tabelas. A mesma palavra `orders` pode existir em `raw.orders` e `staging.orders` sem conflito. Todo banco já vem com o schema `public`.

### A arquitetura em camadas (o conceito principal deste arquivo)

| Schema | Camada (nome "medallion") | O que guarda | Quem escreve | Quem lê |
|---|---|---|---|---|
| `raw` | Bronze | Cópia fiel dos CSVs, tudo texto | `load.py` | `02_staging.sql`, auditoria, testes |
| `staging` | Silver | Dados limpos, tipados e validados | `02_staging.sql` | `03_dimensions.sql`, `04_facts.sql` |
| `warehouse` | Gold | Modelo estrela para análise | `03` e `04` | `05_analysis.sql`, Power BI, testes |

**Por que separar em camadas?**
- **Clareza para quem consome:** o analista sabe que só deve usar `warehouse`. O que está em `raw` pode ter lixo.
- **Rastreabilidade:** dá para seguir um valor do relatório de volta até a fonte, camada por camada.
- **Permissões:** em produção, você poderia dar ao Power BI acesso só ao schema `warehouse`.
- **Reprocessamento:** cada camada é reconstruída a partir da anterior.

---

## Linha a linha

### Linha 1 — `CREATE SCHEMA IF NOT EXISTS raw;`
- **`CREATE SCHEMA raw`** cria o schema `raw`.
- **`IF NOT EXISTS`** faz o comando **não dar erro** se o schema já existir; ele simplesmente não faz nada. Sem isso, a segunda execução do pipeline falharia com "schema raw already exists".
- **`;`** termina o comando. É o que permite ter vários comandos no mesmo arquivo.

**Conceito, idempotência:** um comando é idempotente quando executá-lo várias vezes dá o mesmo resultado que executar uma vez. `IF NOT EXISTS` é a forma mais simples de tornar DDL idempotente.

**Por que não `DROP SCHEMA ... CASCADE` e recriar?** Seria destrutivo demais: apagaria qualquer outra coisa que alguém tivesse criado no schema. As tabelas são substituídas uma a uma nos scripts seguintes, de forma controlada.

### Linha 2 — `CREATE SCHEMA IF NOT EXISTS staging;`
Mesma coisa, para a camada **staging** (Silver), de dados limpos.

### Linha 3 — `CREATE SCHEMA IF NOT EXISTS warehouse;`
Mesma coisa, para a camada **warehouse** (Gold), do modelo dimensional.

---

## Resumo para defender

- **Por que um arquivo só para isso?** Cada script SQL tem uma responsabilidade, e a ordem numérica (`01`, `02`, ...) documenta a sequência de execução.
- **Por que roda em toda execução?** Por ser idempotente, é seguro. E garante que o pipeline funcione num banco recém-criado, sem passo manual.

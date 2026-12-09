# Retail Intelligence Platform

Projeto de portfólio de BI para uma operação simulada de e-commerce. A plataforma usa dados comerciais anonimizados da Olist para acompanhar vendas, descobrir onde ocorrem mais atrasos e medir recompra e satisfação.

## Objetivos

- Acompanhar GMV, pedidos, ticket médio, cancelamentos e evolução mensal das vendas.
- Identificar categorias, regiões e vendedores de maior volume.
- Medir tempo de entrega e comparar avaliações de pedidos atrasados e no prazo.
- Contar compradores distintos e recorrentes e consultar o histórico por cliente.

**Tecnologias.** Python 3, Pandas, SQLAlchemy com o driver PostgreSQL Psycopg, PostgreSQL 17, SQL, Power BI Desktop, DAX, Docker Compose, Git e Pytest.

## Pipeline e modelo

Os CSVs entram no schema `raw` com Pandas. Os scripts SQL fazem limpeza e validação no `staging` e constroem o modelo dimensional no `warehouse`. A carga substitui a fotografia anterior em uma transação. As quatro fatos compartilham dimensões e cada medida usa o grão adequado.

```mermaid
erDiagram
    dim_customers ||--o{ fact_order_items : customer_id
    dim_customers ||--o{ fact_deliveries : customer_id
    dim_customers ||--o{ fact_payments : customer_id
    dim_customers ||--o{ fact_reviews : customer_id
    dim_date ||--o{ fact_order_items : purchase_date
    dim_date ||--o{ fact_deliveries : purchase_date
    dim_date ||--o{ fact_payments : purchase_date
    dim_date ||--o{ fact_reviews : purchase_date
    dim_order_status ||--o{ fact_order_items : order_status
    dim_order_status ||--o{ fact_deliveries : order_status
    dim_order_status ||--o{ fact_payments : order_status
    dim_order_status ||--o{ fact_reviews : order_status
    dim_products ||--o{ fact_order_items : product_id
    dim_sellers ||--o{ fact_order_items : seller_id
```

[Granularidade, PKs e FKs](docs/architecture.md) · [Dicionário de dados](docs/data_dictionary.md).

## Instalação e execução

Use Python 3.11 ou mais recente, Docker com Compose e, para o dashboard, Power BI Desktop em Windows. Abra o terminal na raiz do projeto. Baixe os oito arquivos conforme [data/README.md](data/README.md).

**Windows PowerShell**

```powershell
Copy-Item .env.example .env
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
docker compose up -d --wait
.\.venv\Scripts\python.exe -m pipeline.main
.\.venv\Scripts\python.exe -m pytest -v
.\.venv\Scripts\python.exe -m pipeline.main --analysis
```

**Linux, Bash**

```bash
cp .env.example .env
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
docker compose up -d --wait
.venv/bin/python -m pipeline.main
.venv/bin/python -m pytest -v
.venv/bin/python -m pipeline.main --analysis
```

Se a porta 5432 estiver ocupada, defina `POSTGRES_PORT=5433` no `.env` antes de subir o Compose. Use a mesma porta no Power BI. Alternativamente, crie um **banco dedicado** no PostgreSQL local e informe host, porta, usuário, senha e banco no `.env`. O usuário precisa poder criar os schemas e tabelas do projeto. Os testes de integração recarregam as tabelas desse banco.

Use `python -m pipeline.main --data-dir CAMINHO` para indicar outra pasta. Para executar o Pytest com a mesma pasta, configure `OLIST_DATA_DIR` no terminal. `docker compose down` para o serviço e preserva os dados no volume.

## Resultados obtidos

Base de compras entre setembro de 2016 e outubro de 2018. O GMV considera itens de pedidos entregues.

| Indicador | Resultado |
| --- | ---: |
| Total de pedidos | 99.441 |
| GMV | R$ 13.221.498,11 |
| Ticket médio | R$ 137,04 |
| Cancelamento | 0,63% |
| Tempo médio de entrega | 12,50 dias |
| Entregas atrasadas | 6,77% |
| Entregas no prazo | 93,23% |
| Clientes únicos com entrega | 93.358 |
| Taxa de recompra na janela | 3,00% |
| Avaliação média | 4,09 / 5 |

A maior categoria por unidades foi `cama_mesa_banho` (10.953). Em pedidos com entrega classificada e avaliação, 62,42% das notas dos atrasados foram negativas, ante 9,27% dos que chegaram no prazo. [Relatório executivo e recomendações](docs/executive_report.md) · [Consultas reproduzíveis](sql/05_analysis.sql).

## Qualidade dos dados

A suíte cobre presença dos arquivos, chaves, preenchimento, valores monetários, integridade referencial, datas, contagens de origem, reconciliação financeira e duas cargas da mesma base. O [relatório de testes](docs/test_report.md) descreve o ambiente usado, os resultados executados e a validação pendente do carregador Python.

## Dashboard

Monte no Power BI Desktop as páginas **Executivo**, **Logístico** e **Clientes**. O [guia de montagem](dashboards/README.md) lista os relacionamentos, medidas, campos de cada visual, filtros e valores de conferência. O [catálogo de KPIs](docs/kpi_catalog.md) define as regras e os denominadores.

## Limitações e melhorias futuras

- Os dados são históricos. Os últimos meses têm cobertura de vendas entregues incompleta, e a recompra depende da janela observada.
- O status é o registrado no snapshot, e os dados de frete e pagamento não trazem custo operacional ou lucro. As notas representam apenas pedidos avaliados.
- A entrega é do pedido. Em pedidos com múltiplos vendedores, o mesmo resultado logístico pode aparecer para mais de um vendedor.
- Com um histórico mensal atualizado, a próxima análise pode acompanhar recompra por coorte e comparar atrasos por rota e transportadora quando houver esses identificadores.

[Guia de estudo e entrevista](LEARNING_GUIDE.md) · [Fonte Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce).

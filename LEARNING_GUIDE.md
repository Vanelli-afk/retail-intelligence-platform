# Guia de estudo

Comece com uma pergunta simples: quanto vendemos em cada mês? Para respondê-la, você precisa saber onde está o preço, qual data agrupa as vendas e quais pedidos entram na conta. Este projeto dá uma resposta para cada uma dessas decisões.

## Por onde ler

| Arquivo ou pasta | O que faz |
| --- | --- |
| `README.md` | Contexto, instalação e resultados. |
| `requirements.txt` | Dependências Python. O driver Psycopg liga o SQLAlchemy ao PostgreSQL. |
| `docker-compose.yml`, `.env.example`, `.gitignore` | Subida do banco, exemplo de configuração e arquivos locais ignorados pelo Git. |
| `data/README.md` | Download e nomes dos oito arquivos esperados. |
| `pipeline/database.py` | Monta o endereço de conexão com o banco. |
| `pipeline/extract.py` | Verifica os arquivos e lê cada CSV em um DataFrame. |
| `pipeline/load.py` | Envia cada DataFrame ao schema raw com `to_sql()`. |
| `pipeline/main.py` | Controla a ordem da execução, a transação e a opção `--analysis`. |
| `sql/01_create_schemas.sql` | Cria os namespaces raw, staging e warehouse. |
| `sql/02_staging.sql` | Converte tipos, normaliza texto, valida chaves e escolhe uma avaliação por pedido. |
| `sql/03_dimensions.sql` | Prepara cadastros do modelo, incluindo calendário e regiões. |
| `sql/04_facts.sql` | Cria e povoa as fatos de pedidos, itens, pagamentos e avaliações. |
| `sql/05_analysis.sql` | Responde às perguntas de negócio e apoia a conferência do Power BI. |
| `tests/test_data_quality.py` | Compara arquivo e warehouse e verifica regras de integridade e reexecução. |
| `dashboards/README.md`, `measures.dax`, `screenshots/` | Montagem no Power BI, fórmulas e pasta para capturas do relatório. |
| `docs/` | Arquitetura, dicionário, catálogo de indicadores e relatórios de negócio e qualidade. |

## Do CSV ao Data Warehouse

Um **pipeline** é uma sequência repetível que leva dados da origem ao consumo. Aqui a sequência é ler os arquivos, carregar as tabelas brutas, tratar os campos no banco e construir tabelas para quem analisa o negócio.

No **ETL**, a transformação ocorre antes da carga no destino. No **ELT**, os dados são carregados primeiro e transformados no banco. Neste ELT, Pandas lê valores como texto e PostgreSQL transforma preço em decimal, datas em tipos temporais e regiões em rótulos de análise. Preservar a fonte em `raw` permite conferir de onde saiu cada valor.

Um **Data Warehouse** organiza dados para consulta. Uma **dimensão** descreve quem, o quê, onde ou quando. Uma **fato** registra um evento, como uma entrega, e pode conter valores que serão somados ou contados. No modelo estrela, as dimensões cercam as fatos e fornecem atributos para os filtros dos relatórios.

**Granularidade** é o que uma linha representa. Em `fact_deliveries`, uma linha representa um pedido. Em `fact_order_items`, uma linha representa uma posição do pedido. Para entender a diferença, imagine um pedido com dois itens e três pagamentos. Um join direto entre as duas fatos produziria seis linhas, repetindo preços e pagamentos. As medidas somam cada valor em sua própria fato. Para cotejar os valores por pedido, agregue primeiro, depois faça o join.

## Leitura das consultas SQL

- **Total e ticket.** As duas CTEs de “Indicadores executivos” calculam contagens dos pedidos e valores de vendas separadamente. Como cada CTE retorna uma única linha, o `CROSS JOIN` combina os indicadores sem multiplicar eventos. `NULLIF` impede divisão por zero.
- **Categorias, regiões e meses.** Joins acrescentam o nome da categoria, região ou mês à linha de item. `WHERE` limita os itens aos pedidos entregues. `GROUP BY` monta um grupo por rótulo. `COUNT(*)` conta itens e `SUM` soma o preço. A consulta mensal lista os meses observados e usa `LEFT JOIN` para preservar meses sem venda entregue.
- **Atrasos por UF e região.** `COUNT(*) FILTER (WHERE ...)` conta somente as linhas atrasadas dentro de cada grupo. O denominador contém todas as entregas com classe válida. `ORDER BY` coloca as maiores taxas no topo.
- **Atraso e avaliação.** A classe de entrega foi gravada na mesma linha da avaliação. Agrupe por classe, conte as notas de 1 a 2 e divida pelo total avaliado daquela classe.
- **Vendedores.** Cada item já tem seu vendedor. Para contagem de pedidos por vendedor use `COUNT(DISTINCT order_id)`. Um pedido com itens de dois vendedores conta uma vez para cada vendedor.
- **Recompra e histórico.** A CTE de compras agrupa os pedidos entregues por `customer_unique_id`. A taxa divide compradores com pelo menos dois pedidos pelos compradores com uma ou mais entregas. A consulta histórica usa `HAVING` para selecionar os recorrentes após agrupar e junta o total de itens já agregado por pessoa.

## Power BI e DAX

O Power BI importa as tabelas e registra relações de um para muitos. Um filtro na região do comprador reduz as linhas relevantes nas fatos. Cada visual calcula as medidas para as linhas que sobreviveram aos filtros de página, segmentação e eixo.

Uma **medida** DAX é um cálculo que muda com esse contexto. `CALCULATE` aplica um filtro ao cálculo, como exigir que o pedido esteja entregue. `KEEPFILTERS` cruza esse requisito com os filtros existentes. `DIVIDE` calcula a razão e retorna vazio quando o denominador não permite resultado. A recompra usa `VALUES` para obter os clientes visíveis e `FILTER` para ficar com as pessoas cujo total de pedidos entregues chega a dois.

**Exercício.** Trace o GMV para uma categoria. Comece na medida em `dashboards/measures.dax`. Encontre `fact_order_items[item_price]`, siga o relacionamento de `dim_products` e compare a soma à consulta SQL por categoria. Em seguida, veja por que a taxa de cancelamento usa `fact_deliveries`.

## Entrevista técnica

| Pergunta | Como responder |
| --- | --- |
| Qual problema este projeto resolve? | Ajuda uma operação de e-commerce a acompanhar vendas, qualidade da entrega e recompra usando os mesmos indicadores em SQL e no Power BI. |
| Por que ELT? | Os CSVs brutos permanecem auditáveis e o PostgreSQL executa as conversões e os joins perto dos dados. |
| Como você evita duplicação ao recarregar? | A carga substitui toda a fotografia dentro de uma transação. Chaves primárias impedem registros repetidos e o teste compara contagens e uma impressão dos valores antes e depois da reexecução. |
| Como você evita inflar receitas? | A granularidade de itens é diferente da de pagamentos. Cada valor é agregado na própria fato e qualquer conciliação por pedido usa subtotais. |
| Como distingue pessoas e compras? | `customer_id` identifica o cadastro usado no pedido. `customer_unique_id` permite juntar as compras da mesma pessoa. |
| Como calcula o atraso? | Compara o dia real da entrega ao dia prometido entre pedidos entregues com datas válidas. A entrega no dia da promessa conta como pontual. |
| O que a comparação de notas permite concluir? | Atrasos e notas baixas apareceram juntos com maior frequência no recorte avaliado. Investigar os motivos exige considerar composição dos pedidos e outras variáveis. |
| O que você faria em uma próxima versão? | Com mais dados históricos, mediria recompra por coorte e compararia rotas com volume e janela semelhantes. |

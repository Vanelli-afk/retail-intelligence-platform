# Relatório no Power BI Desktop

O relatório tem três páginas. O guia usa os nomes das tabelas do warehouse e as [medidas DAX](measures.dax). Confira também o [catálogo de indicadores](../docs/kpi_catalog.md).

## 1. Importar e preparar o modelo

1. Execute o pipeline e confirme que o PostgreSQL está acessível.
2. No Power BI Desktop para Windows, abra **Página Inicial → Obter dados → Banco de dados PostgreSQL**. Informe servidor `127.0.0.1:5432` e banco `retail`, ou use os valores do seu `.env`. Escolha **Importar** e informe as credenciais do banco local.
3. No Navegador, selecione as cinco dimensões e as quatro fatos do schema `warehouse`. Em **Transformar dados**, garanta que os nomes das nove consultas aparecem como no quadro abaixo, sem prefixo de schema. Clique em **Fechar e aplicar**.
4. Na exibição de modelo, revise relações automáticas e remova as que estiverem fora do quadro. Use cardinalidade **um para muitos**, relação ativa e direção de filtro **Única**, das dimensões para as fatos.

| Coluna da dimensão (1) | Coluna das fatos (*) | Tabelas fato |
| --- | --- | --- |
| `dim_customers[customer_id]` | `customer_id` | `fact_order_items`, `fact_deliveries`, `fact_payments`, `fact_reviews` |
| `dim_date[calendar_date]` | `purchase_date` | As quatro fatos |
| `dim_order_status[order_status]` | `order_status` | As quatro fatos |
| `dim_products[product_id]` | `product_id` | `fact_order_items` |
| `dim_sellers[seller_id]` | `seller_id` | `fact_order_items` |

Crie as 14 relações do quadro. O vínculo entre fatos por `order_id` é dispensável, pois cada fato recebe diretamente o filtro das dimensões.

5. Confira os tipos. Use **Data** em `calendar_date`, `purchase_date`, `estimated_date` e `review_created_date`. Use **Data/Hora** em `purchased_at`, `delivered_at` e `answered_at`. Chaves alfanuméricas e CEP ficam como texto. `item_price`, `freight_value` e `payment_value` ficam como decimal fixo. Em `review_score`, use inteiro e selecione **Não resumir**.
6. Selecione `dim_date` e **Marcar como tabela de datas** usando `calendar_date`. Use `year_month` em eixos mensais, ordenado em ordem crescente, e insira o campo `calendar_date` diretamente nos segmentadores de datas.
7. Em **Modelagem → Nova medida**, copie cada bloco de [measures.dax](measures.dax), na ordem do arquivo, um por vez. Você pode usar `fact_deliveries` como tabela inicial de todas as medidas. Formate valores monetários em BRL com duas casas decimais, taxas como percentual com duas casas, notas e médias de dias com duas casas, contagens como inteiros.

[Conector PostgreSQL no Power Query](https://learn.microsoft.com/pt-br/power-query/connectors/postgresql) · [Relacionamentos no Power BI](https://learn.microsoft.com/pt-br/power-bi/transform-model/desktop-create-and-manage-relationships) · [Tabela de datas](https://learn.microsoft.com/pt-br/power-bi/transform-model/desktop-date-tables).

## 2. Adicionar páginas e visuais

Crie as páginas **Executivo**, **Logístico** e **Clientes**. Use tela 16:9, fundo `#F4F6F8`, cartões brancos, texto `#172536` e azul `#176B87` para a série principal. Nas comparações logísticas use laranja `#B45309` para atraso e verde `#147D6F` para entrega no prazo. Mantenha os nomes de grupos nas legendas para a leitura independente de cor.

### Executivo

| Visual | Campos | Configuração |
| --- | --- | --- |
| Quatro cartões | `GMV`, `Total de pedidos`, `Ticket médio`, `Taxa de cancelamento` | Uma medida por cartão. |
| Linha, evolução mensal | X: `dim_date[year_month]`. Y: `GMV`. | Ordenação por ano e mês, ascendente. A série pode ficar vazia em meses sem vendas na seleção. |
| Barras, vendas por categoria | Y: `dim_products[category_name]`. X: `Unidades vendidas`. Dica: `GMV`. | Aplique Top N = 10 por unidades no filtro do visual. |
| Barras, vendas por região | Y: `dim_customers[region]`. X: `GMV`. Dica: `Unidades vendidas`. | Ordene por GMV decrescente. |

### Logístico

| Visual | Campos | Configuração |
| --- | --- | --- |
| Quatro cartões | `Tempo médio de entrega`, `% de entregas atrasadas`, `% de entregas no prazo`, `Frete médio por pedido` | Uma medida por cartão. |
| Barras, atrasos por UF | Y: `dim_customers[state]`. X: `% de entregas atrasadas`. Dicas: `Entregas atrasadas`, `Entregas classificadas`. | Classifique por taxa decrescente. As contagens dão contexto aos estados de menor volume. |
| Tabela, ranking dos vendedores | `dim_sellers[seller_id]`, `dim_sellers[city]`, `Unidades vendidas`, `GMV`, `Pedidos classificados do vendedor`, `% de pedidos atrasados do vendedor` | Aplique Top N = 10 por unidades. |
| Colunas, atraso e avaliação | X: `fact_reviews[delivery_class]`. Y: `% de avaliações negativas`. Dicas: `Avaliações`, `Avaliação média`. | Mantenha apenas “Atrasado” e “No prazo” no filtro do visual. |

### Clientes

| Visual | Campos | Configuração |
| --- | --- | --- |
| Quatro cartões | `Clientes únicos`, `Clientes recorrentes`, `Taxa de recompra`, `Avaliação média` | Uma medida por cartão. |
| Colunas, distribuição de notas | X: `fact_reviews[review_score]`. Y: `Avaliações`. | Eixo categórico ordenado de 1 a 5. |
| Tabela, clientes recorrentes | `dim_customers[customer_unique_id]`, `Pedidos entregues`, `Valor histórico de compras` | Filtre `Pedidos entregues` para valores de pelo menos 2 e ordene por valor histórico decrescente. |

## 3. Configurar filtros e validar

- Em todas as páginas, acrescente os segmentadores de período (`dim_date[calendar_date]`, tipo Entre), região e UF (campos de `dim_customers`). Use **Exibir → Sincronizar segmentações** para manter o mesmo recorte entre páginas.
- No Executivo, o filtro de região chega aos cartões e gráficos. Se adicionar um segmentador de categoria, use **Formatar → Editar interações** e aplique-o à linha, às barras e aos cartões de GMV e ticket. Desative-o sobre Total de pedidos e Taxa de cancelamento, que usam a fato de entregas.
- Use **Editar interações** para que seleções de categoria ou região nos gráficos executivos não façam os cartões de definição global parecerem indicadores por categoria. Na página logística, deixe os três visuais de detalhe independentes entre si. Eles compartilham os segmentadores de data e destino.
- Limpe os segmentadores e compare os cartões aos valores de controle no [relatório executivo](../docs/executive_report.md). Teste a UF RJ na logística e compare com a mesma linha da consulta “Atrasos por estado”. Teste um mês com vendas no Executivo e compare o GMV à consulta de evolução mensal. Altere o mês em Clientes e confira se a mesma pessoa, quando recorrente nos dois recortes, mantém o valor histórico com a mesma seleção geográfica.
- Salve como `Retail Intelligence Platform.pbix`. Após nova carga, clique em **Atualizar**. Guarde capturas reais das páginas em [screenshots/](screenshots/).

O arquivo PBIX é criado nesse último passo no Desktop. A pasta de capturas fica reservada aos visuais que forem efetivamente montados.

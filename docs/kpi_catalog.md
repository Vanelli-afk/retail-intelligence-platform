# Catálogo de indicadores

O período padrão é a **data de compra**. “Entregue” corresponde a `order_status = 'delivered'`. A moeda é BRL. Medidas fracionárias devem ser formatadas como percentual no Power BI. Divisões sem denominador retornam vazio.

| Medida DAX | Regra | Fonte |
| --- | --- | --- |
| GMV | Soma dos preços dos itens de pedidos entregues. Exclui frete. | Itens |
| Unidades vendidas | Cada linha de item de um pedido entregue representa uma unidade. | Itens |
| Total de pedidos | Um por pedido, em qualquer situação. | Entregas |
| Pedidos com venda | Pedidos entregues distintos com pelo menos um item no recorte. | Itens |
| Ticket médio | GMV dividido por Pedidos com venda. | Itens |
| Pedidos cancelados | Pedidos com status `canceled`. | Entregas |
| Taxa de cancelamento | Pedidos cancelados dividido por Total de pedidos. | Entregas |
| Pedidos entregues | Pedidos com status `delivered`. | Entregas |
| Tempo médio de entrega | Média da diferença em dias corridos entre datas de entrega e compra, em entregues com entrega válida. | Entregas |
| Entregas atrasadas | Entregues com datas válidas cujo dia de entrega é posterior ao prometido. | Entregas |
| Entregas no prazo | Entregues com datas válidas cujo dia de entrega é igual ou anterior ao prometido. | Entregas |
| Entregas classificadas | Soma de Entregas atrasadas e Entregas no prazo. | Entregas |
| % de entregas atrasadas | Entregas atrasadas dividido por Entregas classificadas. | Entregas |
| % de entregas no prazo | Entregas no prazo dividido por Entregas classificadas. | Entregas |
| Frete dos pedidos vendidos | Soma do frete dos itens de pedidos entregues. | Itens |
| Frete médio por pedido | Frete dos pedidos vendidos dividido por Pedidos com venda. | Itens |
| Pedidos atrasados do vendedor | Pedidos entregues distintos com ao menos um item do vendedor e classe “Atrasado”. | Itens |
| Pedidos classificados do vendedor | Pedidos entregues distintos com ao menos um item do vendedor e classe “Atrasado” ou “No prazo”. | Itens |
| % de pedidos atrasados do vendedor | Pedidos atrasados do vendedor dividido por Pedidos classificados do vendedor. | Itens |
| Avaliações | Contagem de pedidos com avaliação selecionada. | Avaliações |
| Avaliação média | Média das notas selecionadas por pedido. | Avaliações |
| Avaliações negativas | Avaliações com nota 1 ou 2. | Avaliações |
| % de avaliações negativas | Avaliações negativas dividido por Avaliações dentro do recorte. | Avaliações |
| Clientes únicos | Pessoas distintas com pelo menos um pedido entregue no recorte. | Entregas |
| Clientes recorrentes | Pessoas com dois ou mais pedidos entregues no recorte. | Entregas |
| Taxa de recompra | Clientes recorrentes dividido por Clientes únicos. | Entregas |
| Valor histórico de compras | GMV acumulado no período disponível para o cliente. Ignora filtros de calendário e respeita o filtro de localização. | Itens |

## Interpretação dos recortes

- **Categoria e vendedor.** Os filtros dessas dimensões chegam à fato de itens. A contagem por vendedor é de pedidos distintos com participação do vendedor. Um pedido com dois vendedores entra no recorte de ambos, por isso o total geral usa contagem distinta própria.
- **Estado e região.** A página logística usa o endereço do cliente para representar o destino. O estado do vendedor pode aparecer como coluna descritiva no ranking.
- **Atraso e notas.** Para comparar as taxas de avaliação negativa, a visualização inclui apenas “Atrasado” e “No prazo” e mostra o total avaliado de cada grupo.
- **Histórico e recompra.** A lista exibe pessoas recorrentes no intervalo filtrado. A medida histórica usa as compras entregues de cada uma ao longo do calendário disponível, preservando outros filtros aplicáveis.

[Fórmulas DAX](../dashboards/measures.dax) · [Montagem dos relatórios](../dashboards/README.md).

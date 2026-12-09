# Relatório executivo

## Base e escopo

Análise dos oito CSVs comerciais da Olist, com compras registradas de 4 de setembro de 2016 a 17 de outubro de 2018. O modelo registrou 99.441 pedidos, 112.650 itens e 103.886 linhas de pagamento. A seleção de uma avaliação por pedido produziu 98.673 notas a partir de 99.224 linhas de origem. [Origem e obtenção dos dados](../data/README.md).

## Desempenho comercial

| Indicador | Resultado |
| --- | ---: |
| Pedidos registrados | 99.441 |
| Pedidos entregues com itens | 96.478 |
| Pedidos cancelados | 625 (0,63%) |
| GMV em pedidos entregues | R$ 13.221.498,11 |
| Ticket médio em pedidos entregues com itens | R$ 137,04 |
| Frete médio por pedido entregue com itens | R$ 22,79 |

- **Categorias.** `cama_mesa_banho` liderou em unidades com 10.953, seguida por `beleza_saude` com 9.465 e `esporte_lazer` com 8.431. Por valor, `beleza_saude` liderou com R$ 1.233.131,72, seguida por `relogios_presentes` com R$ 1.166.176,98 e `cama_mesa_banho` com R$ 1.023.434,76.
- **Evolução.** O GMV passou de R$ 111.798,36 em janeiro de 2017 a R$ 987.765,37 em novembro de 2017, o maior mês observado. Em 2018, maio chegou a R$ 977.544,69 e agosto terminou em R$ 838.576,64. Os pedidos de setembro e outubro de 2018 não têm o status entregue neste recorte, então o GMV entregue desses meses fica em zero no SQL.
- **Regiões.** O Sudeste acumulou R$ 8.648.409,57 em GMV, cerca de 65,4% do total. Sul e Nordeste registraram R$ 1.901.973,11 e R$ 1.497.083,78, respectivamente.

### Vendedores com maior volume em unidades

| Vendedor (ID anonimizado) | Cidade | Unidades | GMV | Atraso nos pedidos classificados |
| --- | --- | ---: | ---: | ---: |
| `6560211a19b47992c3666cc44a7e94c0` | São Paulo, SP | 1.996 | R$ 120.702,83 | 5,28% (96 de 1.819) |
| `4a3ca9315b744ce9f8e9374361493884` | Ibitinga, SP | 1.949 | R$ 196.882,12 | 9,71% (172 de 1.772) |
| `1f50f920176fa81dab994f9023523100` | São José do Rio Preto, SP | 1.926 | R$ 106.655,71 | 8,86% (124 de 1.399) |

A taxa por vendedor usa o desfecho de entrega do pedido. A amostra tem 1.275 pedidos entregues com mais de um vendedor, por isso o atraso de um pedido pode entrar no cálculo de mais de um vendedor.

## Logística e satisfação

O tempo médio foi de **12,50 dias corridos**. Oito pedidos com status entregue ficaram sem data de chegada e sem classe de prazo. Dos 96.470 pedidos classificados, 6.534 (6,77%) chegaram atrasados e 89.936 (93,23%) chegaram no prazo.

| Recorte | Entregas classificadas | Atrasadas | Taxa |
| --- | ---: | ---: | ---: |
| Nordeste, maior taxa regional | 9.044 | 1.150 | 12,72% |
| Sudeste, maior volume regional de atrasos | 66.193 | 4.048 | 6,12% |
| Alagoas, maior taxa por UF | 397 | 85 | 21,41% |
| São Paulo, maior volume de atrasos por UF | 40.494 | 1.820 | 4,49% |
| Rio de Janeiro | 12.350 | 1.495 | 12,11% |

| Pedidos avaliados com entrega classificada | Avaliações | Notas 1 ou 2 | % negativas | Nota média |
| --- | ---: | ---: | ---: | ---: |
| Atrasados | 6.381 | 3.983 | 62,42% | 2,27 |
| No prazo | 89.443 | 8.289 | 9,27% | 4,29 |

A diferença é de **53,15 pontos percentuais** entre os grupos. A análise é observacional e pode refletir fatores como região, época, categoria ou composição dos pedidos.

## Clientes

Dos **93.358** compradores com pelo menos uma entrega, **2.801** compraram em duas ou mais ocasiões com entrega, uma taxa de **3,00%** na janela observada. A média das 98.673 avaliações selecionadas foi **4,09**. A distribuição foi 11.363 pedidos com nota 1, 3.131 com nota 2, 8.133 com nota 3, 19.038 com nota 4 e 57.008 com nota 5. Na consulta de histórico, o cliente recorrente com maior GMV observado teve R$ 7.388,00 em mercadorias distribuídas em dois pedidos entregues.

## Recomendações

1. **Priorizar atrasos por impacto e taxa.** Investigar SP e RJ pelo volume de atrasos. Em paralelo, examinar amostras de rotas de AL e MA, que têm taxas altas com base menor. Comparar rotas com janelas e volumes semelhantes.
2. **Testar intervenções antes do atraso.** Medir o efeito de alertas de risco de atraso e de comunicação proativa com clientes. Acompanhar a taxa de notas negativas entre pedidos comparáveis antes e depois do teste.
3. **Separar sortimento de valor.** Usar unidades para dimensionar a capacidade operacional de `cama_mesa_banho` e GMV para monitorar a contribuição de `beleza_saude`. Obter custos e devoluções antes de decidir investimento com base em margem.
4. **Medir retenção com janelas iguais.** Montar coortes pela primeira compra e medir recompra em 30, 60 e 90 dias para clientes com tempo suficiente de observação.

## Limitações

O GMV usa preço de itens entregues, sem frete. Os dados não fornecem uma medida direta de lucro, política de estorno ou motivo de atraso. A data de entrega está no nível do pedido e a geografia é a do cliente. A taxa de recompra usa apenas pedidos observados e entregues. Grupos logísticos se restringem a pedidos com datas classificáveis, e a comparação de notas se restringe aos avaliados. A data que filtra os painéis é a compra.

[Consultas executadas](../sql/05_analysis.sql) · [Definições de indicadores](kpi_catalog.md) · [Qualidade dos dados](test_report.md).

# Relatório de testes

## Execução em 7 de dezembro de 2026

Os oito CSVs reais da Olist vieram da [cópia pública para aulas](https://github.com/labzinho/dataset-olist). A validação usou PostgreSQL 17.11 local, Python 3.15.2 e Pytest 9.2.0. O banco foi iniciado em uma instância isolada.

O terminal não conseguiu baixar as dependências do carregador Python. A validação executou as mesmas nove verificações da suíte por meio de um adaptador local que substituiu a conexão SQLAlchemy e a carga Pandas por `psql` e importação CSV. Os scripts SQL, a base e as asserções de qualidade foram os do projeto. Resultado desse percurso de validação: **9 verificações aprovadas em 59,90 s**. A suíte padrão ainda depende da instalação das bibliotecas e da execução pelo comando documentado.

| Verificação | Resultado observado |
| --- | --- |
| Arquivos ausentes | A validação retornou o nome do CSV esperado. |
| Duplicação de chaves primárias | Zero grupos com chave duplicada nas nove tabelas. |
| Campos obrigatórios | Zero ausências ou campos vazios nas colunas verificadas. |
| Valores monetários negativos | Zero ocorrências em preço, frete e pagamento. |
| Relacionamentos | Zero órfãos nas ligações verificadas. |
| Datas e notas | Zero violações das regras verificadas após tratamento. Oito entregues sem data de chegada ficaram sem classe de prazo. |
| Cobertura | Os oito arquivos tiveram as mesmas contagens em CSV e raw. Pedidos, itens e pagamentos ficaram com 99.441, 112.650 e 103.886 linhas. Das 99.224 linhas de avaliações resultaram 98.673 pedidos avaliados. |
| Reconciliação financeira | Diferença de R$ 0,00 em cada um dos quatro controles. |
| Reexecução | Contagens e impressões dos valores das nove tabelas permaneceram iguais após reconstrução com a mesma origem. |

## Controles financeiros

| Valor | Soma direta nos CSVs | Soma no warehouse | Diferença |
| --- | ---: | ---: | ---: |
| Preço de todos os itens | R$ 13.591.643,70 | R$ 13.591.643,70 | R$ 0,00 |
| Frete de todos os itens | R$ 2.251.909,54 | R$ 2.251.909,54 | R$ 0,00 |
| Pagamentos registrados | R$ 16.008.872,12 | R$ 16.008.872,12 | R$ 0,00 |
| Preço dos itens de pedidos entregues | R$ 13.221.498,11 | R$ 13.221.498,11 | R$ 0,00 |

O controle compara cada métrica com a sua origem, usando centavos exatos. Preço, frete e pagamento têm conceitos e granularidades diferentes.

## Validação por etapa

| Etapa | Evidência |
| --- | --- |
| 1. Ambiente | Conexão estabelecida com PostgreSQL local. Docker Compose preparado para reprodução em ambiente com Docker. |
| 2. Extração e carga | Oito CSVs lidos na auditoria e 550.759 linhas carregadas via `psql`. A entrada padrão com Pandas e SQLAlchemy foi compilada, com teste de execução pendente por dependências. |
| 3. Limpeza e transformação | SQL de staging executado com tipagem, classificação dos dados e restrições validadas. |
| 4. Modelo | Cinco dimensões e quatro fatos construídas no PostgreSQL. Oito status distintos e 1.096 datas no calendário. |
| 5. Análise | As 13 consultas rodaram no PostgreSQL com a base real. Resultados consolidados no [relatório executivo](executive_report.md). |
| 6. Qualidade | Nove verificações passaram no percurso de auditoria, incluindo duas cargas e comparação financeira com os CSVs. |
| 7. Dashboards | Relacionamentos, campos e 27 medidas DAX documentados. A montagem e a conferência dos visuais são feitas no Power BI Desktop. |
| 8. Documentação | Instruções de instalação, definição dos indicadores, dicionário e guia didático incluídos. |

## Reproduzir a suíte padrão

Com os CSVs e as dependências instaladas e o banco dedicado em execução, rode `python -m pytest -v` a partir da raiz do repositório. A suíte começa carregando a base e o teste de reexecução roda o pipeline de novo. [Configuração e comandos completos](../README.md#instalação-e-execução).

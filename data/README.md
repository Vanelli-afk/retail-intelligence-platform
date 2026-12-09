# Dados de entrada

1. Acesse o [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce).
2. Entre em uma conta Kaggle se solicitado. Clique em **Download** e em **Download dataset as zip**.
3. Extraia os oito CSVs abaixo diretamente nesta pasta. Se o extrator criar uma subpasta, mova os arquivos para cá ou indique a subpasta com `--data-dir`.

| Arquivo | Tabela no schema `raw` |
| --- | --- |
| `olist_orders_dataset.csv` | `orders` |
| `olist_customers_dataset.csv` | `customers` |
| `olist_products_dataset.csv` | `products` |
| `olist_order_items_dataset.csv` | `order_items` |
| `olist_order_payments_dataset.csv` | `payments` |
| `olist_sellers_dataset.csv` | `sellers` |
| `olist_order_reviews_dataset.csv` | `reviews` |
| `product_category_name_translation.csv` | `category_translations` |

Na validação deste projeto foi usada a [cópia pública para aulas do labzinho](https://github.com/labzinho/dataset-olist), que distribui os CSVs em `.gz` e atribui a base ao Olist. Para usar essa cópia, baixe o ZIP pelo menu **Code**, descompacte os oito `.gz` em `data/` e preserve os nomes acima. A geolocalização por coordenadas é opcional na fonte e fica fora deste projeto.

Fonte dos dados comerciais anonimizados: Olist. Licença dos dados [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). Os CSVs ficam fora do controle de versão e do ZIP do projeto.

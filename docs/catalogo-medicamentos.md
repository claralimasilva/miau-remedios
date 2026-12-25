# Catálogo de medicamentos (etapa 1)

- **Fonte oficial:** Bulário Eletrônico da Anvisa e dados abertos de
  medicamentos registrados. Não há API estruturada estável para o app, e não
  fazemos scraping em massa.
- **Catálogo inicial versionado:** `lib/catalog/medication_catalog.dart`
  (`medicationCatalogVersion`). Contém poucos medicamentos comuns; nomes,
  princípios ativos e concentrações devem ser conferidos na bula.
- **Bula oficial:** o botão abre a consulta do Bulário pelo nome comercial.
  Nenhum identificador de bula é inventado.
- **O que é preenchido:** nome, tipo/apresentação e uma observação com
  princípio ativo e concentração. **Nunca** dose, frequência ou duração:
  seguem a prescrição e são definidas pelo usuário.
- **Cadastro personalizado:** continua disponível; o catálogo é opcional.
- **Próximas etapas:** importar o recorte dos dados abertos (número de
  registro, fabricante) por script offline, sem consulta em massa ao portal.
